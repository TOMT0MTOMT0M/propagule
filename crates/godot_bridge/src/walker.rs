//! Déplacement au sol d'un corps : position, cap, vitesse, saut, souffle. Toutes les limites
//! viennent de [`Capabilities`]. Tient la place de la simulation du serveur ; flottants admis
//! pour le mouvement.

use creature_core::Capabilities;

const GRAVITY: f32 = 9.81;
/// Travail mécanique tiré de la nourriture (même rendement que `creature_core::tuning`).
const EFFICIENCY: f32 = creature_core::tuning::MUSCLE_EFFICIENCY_PM as f32 / 1_000.0;
/// Ce que le sol laisse passer avant de déraper, en accélération.
const GRIP: f32 = 0.7 * GRAVITY;
/// À bout de souffle, on ne repart qu'avec cette part de la réserve.
const RECOVERED: f32 = 0.2;
/// Eau, en longueurs de patte : le courant prend au genou, on nage au ventre.
const WADE: f32 = 0.35;
const FLOAT: f32 = 0.75;
/// Nager vide le souffle en tant de secondes ; provisoire.
const SWIM_SECONDS: f32 = 40.0;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Air {
    Ground = 0,
    Coil = 1,
    Flight = 2,
}

/// Limites du corps, en unités SI.
#[derive(Clone, Copy, Debug)]
pub struct Limits {
    pub mass: f32,
    pub cruise: f32,
    pub sprint: f32,
    pub jump_speed: f32,
    /// Joules de travail.
    pub breath: f32,
    /// Puissance de pointe, watts.
    pub power: f32,
    /// Énergie de nourriture par mètre, puis par saut.
    pub run_cost: f32,
    pub jump_cost: f32,
    /// Dépense tenable au-delà du repos, watts de nourriture.
    pub spare: f32,
    pub leg: f32,
    /// Nage en surface.
    pub swim: f32,
}

impl Limits {
    pub fn of(c: &Capabilities) -> Self {
        let si = |v: u64| v as f32 / 1_000.0;
        let breath = si(c.endurance.breath_mj);
        Self {
            mass: si(c.mass_g),
            cruise: si(c.ground.cruise_mm_s),
            sprint: si(c.ground.sprint_mm_s),
            jump_speed: si(c.jump.speed_mm_s),
            breath,
            power: breath / creature_core::tuning::BREATH_SECONDS as f32,
            run_cost: si(c.costs.run_mj_per_m),
            jump_cost: si(c.costs.jump_mj),
            spare: si(c.endurance.aerobic_mw.saturating_sub(c.endurance.rest_mw)),
            leg: si(c.ground.leg_length_mm).max(0.02),
            swim: si(c.swim.surface_mm_s),
        }
    }
}

#[derive(Clone, Copy, Debug)]
pub struct Walker {
    pub limits: Limits,
    /// Plan (x, z), en mètres.
    pub position: [f32; 2],
    /// Autour de +Y ; 0 regarde +Z.
    pub heading: f32,
    pub speed: f32,
    pub turn_rate: f32,
    pub acceleration: f32,
    pub air: Air,
    pub height: f32,
    pub rise: f32,
    pub floor: f32,
    /// Armement du saut, de 0 à 1.
    pub coil: f32,
    /// Souffle restant, de 0 à 1.
    pub breath: f32,
    pub winded: bool,
    /// Eau sous le corps, en mètres.
    pub depth: f32,
}

impl Walker {
    pub fn new(limits: Limits) -> Self {
        Self {
            limits,
            position: [0.0; 2],
            heading: 0.0,
            speed: 0.0,
            turn_rate: 0.0,
            acceleration: 0.0,
            air: Air::Ground,
            height: 0.0,
            rise: 0.0,
            floor: 0.0,
            coil: 0.0,
            breath: 1.0,
            winded: false,
            depth: 0.0,
        }
    }

    pub fn swimming(&self) -> bool {
        self.depth > self.limits.leg * FLOAT
    }

    /// Le courant emporte selon l'immersion ; au sec ou en l'air, rien.
    pub fn drift(&mut self, flow: [f32; 2], delta: f32) {
        if self.air == Air::Flight {
            return;
        }
        let sunk = self.depth / self.limits.leg;
        let hold = ((sunk - WADE) / (FLOAT - WADE)).clamp(0.0, 1.0);
        self.position[0] += flow[0] * hold * delta;
        self.position[1] += flow[1] * hold * delta;
    }

    /// Un grand corps s'arme et tourne plus lentement.
    fn slowness(&self) -> f32 {
        self.limits.leg.sqrt()
    }

    pub fn coil_time(&self) -> f32 {
        0.24 * self.slowness()
    }

    /// Faux si ce corps ne saute pas, n'est pas au sol ou manque de souffle.
    pub fn jump(&mut self) -> bool {
        let cost = self.jump_effort();
        let ready =
            self.air == Air::Ground && !self.winded && !self.swimming() && self.breath >= cost;
        if !ready || self.limits.jump_speed <= 0.0 {
            return false;
        }
        self.breath -= cost;
        self.air = Air::Coil;
        self.coil = 0.0;
        true
    }

    fn jump_effort(&self) -> f32 {
        self.limits.jump_cost * EFFICIENCY / self.limits.breath.max(1.0)
    }

    /// `wish` : direction voulue, nulle pour s'arrêter. `floor` : sol sous le corps.
    pub fn advance(&mut self, wish: [f32; 2], wish_speed: f32, floor: f32, delta: f32) {
        self.floor = floor;
        let top = if self.swimming() {
            self.limits.swim
        } else if self.winded {
            self.limits.cruise
        } else {
            self.limits.sprint
        };
        let (mut goal, mut turn) = (0.0, 0.0);
        if wish[0].hypot(wish[1]) > 0.05 {
            let error = wrap(wish[0].atan2(wish[1]) - self.heading);
            // On ralentit pour tourner court au lieu de pivoter à pleine vitesse.
            goal = wish_speed.min(top) * (1.15 - error.abs() / 1.7).clamp(0.12, 1.0);
            let limit = (1.9 / self.slowness()).min(GRIP / self.speed.max(0.5));
            turn = (error * 2.6).clamp(-limit, limit);
        }
        if self.air == Air::Flight {
            // Sans appui, ni accélération ni virage.
            (goal, turn) = (self.speed, 0.0);
        }
        let push = self.limits.power / (self.limits.mass * self.speed.max(1.0));
        let rate = if goal > self.speed {
            push.min(GRIP)
        } else {
            GRIP
        };
        let before = self.speed;
        self.speed += (goal - self.speed).clamp(-rate * delta, rate * delta);
        let blend = |k: f32| 1.0 - (-k * delta).exp();
        self.acceleration += ((self.speed - before) / delta - self.acceleration) * blend(8.0);
        self.turn_rate += (turn - self.turn_rate) * blend(5.0);
        self.heading = wrap(self.heading + self.turn_rate * delta);
        self.position[0] += self.heading.sin() * self.speed * delta;
        self.position[1] += self.heading.cos() * self.speed * delta;
        self.breathe(delta);
        self.fly(delta);
    }

    /// Au-dessus de la croisière, tout le travail est pris sur le souffle ; en dessous, ce qui
    /// reste de la dépense tenable le refait.
    fn breathe(&mut self, delta: f32) {
        if self.swimming() {
            self.breath = (self.breath - delta / SWIM_SECONDS).max(0.0);
            self.winded = self.breath <= 0.0;
            return;
        }
        let l = &self.limits;
        let spent = l.run_cost * self.speed;
        let work = if self.speed > l.cruise {
            -spent
        } else {
            l.spare - spent
        };
        self.breath = (self.breath + work * EFFICIENCY * delta / l.breath.max(1.0)).clamp(0.0, 1.0);
        self.winded = self.breath <= 0.0 || (self.winded && self.breath < RECOVERED);
    }

    fn fly(&mut self, delta: f32) {
        match self.air {
            Air::Ground => {
                self.height = self.floor;
                self.rise = 0.0;
            }
            Air::Coil => {
                self.height = self.floor;
                self.coil += delta / self.coil_time();
                if self.coil >= 1.0 {
                    self.air = Air::Flight;
                    self.rise = self.limits.jump_speed;
                }
            }
            Air::Flight => {
                self.rise -= GRAVITY * delta;
                self.height += self.rise * delta;
                if self.rise < 0.0 && self.height <= self.floor {
                    self.air = Air::Ground;
                    self.height = self.floor;
                }
            }
        }
    }
}

fn wrap(angle: f32) -> f32 {
    use std::f32::consts::{PI, TAU};
    (angle + PI).rem_euclid(TAU) - PI
}

#[cfg(test)]
mod tests {
    use super::*;
    use creature_mesh::samples;

    const STEP: f32 = 1.0 / 60.0;

    #[test]
    fn deep_water_carries_and_slows() {
        let recipe = &samples::all().unwrap()[0];
        let mut w = Walker::new(Limits::of(&Capabilities::of(recipe)));
        w.drift([0.0, 1.0], 1.0);
        assert_eq!(w.position, [0.0, 0.0]);
        w.depth = w.limits.leg;
        for _ in 0..120 {
            w.advance([1.0, 0.0], 100.0, 0.0, STEP);
            w.drift([0.0, 1.0], STEP);
        }
        assert!(w.position[1] > 1.5 && w.speed <= w.limits.swim + 0.01);
        assert!(w.breath < 1.0 && !w.jump());
    }

    #[test]
    fn motion_reaches_what_the_body_allows() {
        for recipe in samples::all().unwrap() {
            let c = Capabilities::of(&recipe);
            let mut w = Walker::new(Limits::of(&c));
            let (mut fastest, mut tired) = (0.0f32, None);
            for i in 0..60 * 120 {
                w.advance([0.0, 1.0], 100.0, 0.0, STEP);
                fastest = fastest.max(w.speed);
                if w.winded && tired.is_none() {
                    tired = Some(i as f32 * STEP * 1_000.0);
                }
            }
            let sprint = c.ground.sprint_mm_s as f32 / 1_000.0;
            assert!((fastest - sprint).abs() < 0.05, "{fastest} {sprint}");
            // L'élan allonge un peu la durée de sprint annoncée, jamais du simple au double.
            let promised = c.ground.sprint_ms.unwrap() as f32;
            let lasted = tired.unwrap();
            assert!(lasted > promised * 0.9 && lasted < promised * 2.0);

            let mut w = Walker::new(Limits::of(&c));
            assert!(w.jump());
            let mut top = 0.0f32;
            for _ in 0..180 {
                w.advance([0.0; 2], 0.0, 0.0, STEP);
                top = top.max(w.height);
            }
            let height = c.jump.height_mm as f32 / 1_000.0;
            assert!((top - height).abs() < 0.05, "{top} {height}");
            assert_eq!(w.air, Air::Ground);
        }
    }
}
