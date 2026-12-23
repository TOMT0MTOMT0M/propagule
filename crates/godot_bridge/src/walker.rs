//! Déplacement d'un corps : position, cap, vitesse, saut, vol, nage et plongée, souffle. Toutes les limites
//! viennent de [`Capabilities`]. Tient la place de la simulation du serveur ; flottants admis
//! pour le mouvement.

use creature_core::capabilities::Buoyancy;
use creature_core::Capabilities;

use crate::aloft::{Aloft, Motion, Order, Wings};

const GRAVITY: f32 = 9.81;
/// Travail mécanique tiré de la nourriture (même rendement que `creature_core::tuning`).
const EFFICIENCY: f32 = creature_core::tuning::MUSCLE_EFFICIENCY_PM as f32 / 1_000.0;
/// Ce que le sol laisse passer avant de déraper, en accélération.
const GRIP: f32 = 0.7 * GRAVITY;
/// Surcoût du vol battu par le plus gros temps. À régler.
const WET_FLIGHT: f32 = 1.2;
/// À bout de souffle, on ne repart qu'avec cette part de la réserve.
const RECOVERED: f32 = 0.2;
/// Eau, en longueurs de patte : le courant prend au genou, on nage au ventre.
const WADE: f32 = 0.35;
const FLOAT: f32 = 0.75;
/// Nager vide le souffle en tant de secondes ; provisoire.
const SWIM_SECONDS: f32 = 40.0;
/// Immobile à flot, le souffle se refait en tant de secondes ; provisoire.
const REST_SECONDS: f32 = 25.0;
/// Dans l'eau, un corps à bout de souffle ne l'est plus à partir de cette part.
const AFLOAT: f32 = 0.1;
/// Air des poumons sous lequel le corps remonte de lui-même, puis d'où il peut replonger.
const SURFACE_AT: f32 = 0.2;
const DIVE_FROM: f32 = 0.7;
/// Pieds sous la surface quand on flotte, en longueurs de patte (comme le fond posé par la rive).
const DRAFT: f32 = 0.95;
/// Coup de pouce de jeu sur la vitesse sous l'eau (`docs/references/vol-et-nage.md`).
const WATER_GAME: f32 = 1.25;
/// Un corps qui trébuche en se posant reste au sol ce temps-là.
const STUMBLE: f32 = 0.8;
/// Un sol qui se dérobe d'autant de longueurs de patte en un pas : on tombe au lieu de le suivre.
const EDGE: f32 = 0.55;
/// Vitesse d'où l'on s'arrache à l'eau en battant, en part de la vitesse de décrochage.
const LIFT_OFF: f32 = 0.8;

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
    /// Nage en surface, puis sous l'eau.
    pub swim: f32,
    pub dive: f32,
    /// Pieds sous la surface quand on flotte, en mètres.
    pub draft: f32,
    /// Apnée en secondes ; infinie avec des branchies.
    pub lungs: f32,
    /// Vitesse verticale d'un corps immobile sous l'eau.
    pub buoyancy: f32,
    pub wings: Option<Wings>,
}

impl Limits {
    pub fn of(c: &Capabilities) -> Self {
        let si = |v: u64| v as f32 / 1_000.0;
        let breath = si(c.endurance.breath_mj);
        let buoyancy = match c.swim.buoyancy {
            Buoyancy::Floats => 0.35,
            Buoyancy::Neutral => 0.0,
            Buoyancy::Sinks => -0.22,
        };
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
            dive: si(c.swim.dive_mm_s) * WATER_GAME,
            draft: DRAFT * si(c.ground.leg_length_mm),
            lungs: c.swim.breath_hold_ms.map_or(f32::INFINITY, si),
            buoyancy,
            wings: Wings::of(c),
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
    pub order: Order,
    /// Voiles ouvertes : le corps est porté. `air` vaut alors toujours [`Air::Flight`].
    pub aloft: Option<Aloft>,
    /// Vitesse verticale de l'air autour du corps.
    pub updraft: f32,
    /// Hauteur de la surface et du fond, si l'appelant les connaît : sans elles, pas de plongée.
    pub water: Option<[f32; 2]>,
    /// Sous la surface.
    pub under: bool,
    /// Inclinaison du corps sous l'eau.
    pub tilt: f32,
    /// Air des poumons, de 0 à 1.
    pub lungs: f32,
    /// Temps restant au sol après une mauvaise arrivée.
    pub stumble: f32,
    /// Gêne du temps en vol (pluie, vent), de 0 à 1.
    pub burden: f32,
    /// Vitesse du dernier choc au sol, vers le bas, en m/s ; remise à zéro par qui la lit.
    pub impact: f32,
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
            order: Order::default(),
            aloft: None,
            updraft: 0.0,
            water: None,
            under: false,
            tilt: 0.0,
            lungs: 1.0,
            stumble: 0.0,
            burden: 0.0,
            impact: 0.0,
        }
    }

    /// Choc en vol : une part de l'élan est perdue ; le sol donné n'est jamais traversé.
    pub fn bump(&mut self, keep: f32, floor: f32) {
        if self.aloft.is_none() {
            return;
        }
        self.speed *= keep.clamp(0.0, 1.0);
        self.rise = self.rise.min(0.0);
        if self.height < floor {
            self.height = floor;
            self.rise = 1.0;
        }
    }

    /// Hauteur dont le dernier choc vaut la chute, en mètres. Une seule lecture par choc.
    pub fn take_fall(&mut self) -> f32 {
        let hit = std::mem::take(&mut self.impact);
        hit * hit / (2.0 * GRAVITY)
    }

    /// Pieds d'un corps qui flotte : jamais plus bas que le fond.
    fn afloat(&self) -> Option<f32> {
        (self.water).map(|[top, bed]| (top - self.limits.draft).max(bed))
    }

    /// Hauteur au-dessus du sol, ou de l'eau si elle est plus haute.
    pub fn altitude(&self) -> f32 {
        let below = self.afloat().map_or(self.floor, |y| y.max(self.floor));
        self.height - below
    }

    pub fn swimming(&self) -> bool {
        self.air != Air::Flight && self.deep()
    }

    /// Assez d'eau pour flotter.
    fn deep(&self) -> bool {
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
        self.stumble = (self.stumble - delta).max(0.0);
        if let Some([top, bed]) = self.water {
            self.depth = (top - bed).max(0.0);
        }
        if self.aloft.is_some() {
            self.soar(wish, delta);
            return;
        }
        if self.dives(delta) {
            self.sink(wish, wish_speed, delta);
            return;
        }
        let splashing = self.runs_on_water();
        let top = if self.stumble > 0.0 {
            0.3 * self.limits.cruise
        } else if splashing {
            self.limits.wings.map_or(0.0, |w| w.stall_speed)
        } else if self.swimming() {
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
            goal = if splashing { top } else { wish_speed.min(top) };
            goal *= (1.15 - error.abs() / 1.7).clamp(0.12, 1.0);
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
        if splashing {
            let wings = self.limits.wings.map_or(0.0, |w| w.peak);
            self.breath = (self.breath - wings * delta / self.limits.breath.max(1.0)).max(0.0);
        }
        self.fly(delta);
        self.open_wings();
    }

    /// Courir sur l'eau en battant, pour s'envoler d'un lac.
    fn runs_on_water(&self) -> bool {
        self.swimming()
            && self.air == Air::Ground
            && self.order.flap
            && !self.winded
            && self.limits.wings.is_some_and(|w| w.flaps)
    }

    /// Les voiles s'ouvrent en l'air, à la demande ; ou sur l'eau, assez vite.
    fn open_wings(&mut self) {
        let Some(wings) = self.limits.wings.filter(|_| self.order.flap) else {
            return;
        };
        if self.runs_on_water() && self.speed > LIFT_OFF * wings.stall_speed {
            self.air = Air::Flight;
            self.rise = 1.6;
            self.height += 0.05;
        } else if self.air != Air::Flight || self.rise > 0.75 * self.limits.jump_speed {
            return;
        }
        self.aloft = Some(Aloft {
            phase: 0.2,
            ..Aloft::default()
        });
    }

    fn soar(&mut self, wish: [f32; 2], delta: f32) {
        let (Some(wings), Some(mut aloft)) = (self.limits.wings, self.aloft) else {
            return;
        };
        let asked = wish[0].hypot(wish[1]) > 0.05;
        let mut m = Motion {
            mass: self.limits.mass,
            speed: self.speed,
            rise: self.rise,
            altitude: self.altitude(),
            updraft: self.updraft,
            error: if asked {
                wrap(wish[0].atan2(wish[1]) - self.heading)
            } else {
                0.0
            },
            winded: self.winded,
            turn: 0.0,
            spent: 0.0,
        };
        let before = self.speed;
        aloft.step(&wings, &self.order, &mut m, delta);
        (self.speed, self.rise) = (m.speed, m.rise);
        self.acceleration = (self.speed - before) / delta;
        self.turn_rate = m.turn;
        self.heading = wrap(self.heading + m.turn * delta);
        self.position[0] += self.heading.sin() * self.speed * delta;
        self.position[1] += self.heading.cos() * self.speed * delta;
        self.height += self.rise * delta;
        self.lungs = (self.lungs + delta * 0.7).min(1.0);
        // Voiles trempées, air haché : battre coûte plus, planer repose moins.
        if m.spent > 0.0 {
            m.spent *= 1.0 + WET_FLIGHT * self.burden;
        } else {
            m.spent *= 1.0 - 0.7 * self.burden;
        }
        self.breath = (self.breath - m.spent * delta / self.limits.breath.max(1.0)).clamp(0.0, 1.0);
        self.winded = self.breath <= 0.0 || (self.winded && self.breath < RECOVERED);
        self.aloft = Some(aloft);
        let wet = self.deep() && self.afloat().is_some_and(|y| self.height <= y);
        if wet {
            // Un piqué entre dans l'eau ; sinon on s'y pose.
            self.aloft = None;
            self.air = Air::Ground;
            let steep = -self.rise > 0.5 * self.speed && self.water.is_some();
            self.under = steep || aloft.tuck > 0.5;
            self.tilt = if self.under { -0.8 } else { 0.0 };
            self.speed = 0.6
                * self
                    .speed
                    .hypot(self.rise)
                    .min(4.0 * self.limits.dive.max(1.0));
            if !self.under {
                self.rise = 0.0;
            }
        } else if self.height <= self.floor && self.rise <= 0.0 {
            let clean = aloft.lands_well(self.rise, self.speed, self.limits.sprint);
            self.impact = self.impact.max(-self.rise);
            self.aloft = None;
            self.air = Air::Ground;
            self.height = self.floor;
            self.rise = 0.0;
            if clean {
                self.speed = self.speed.min(1.1 * self.limits.sprint);
            } else {
                self.stumble = STUMBLE;
                self.breath = (self.breath - 0.15).max(0.0);
                self.speed *= 0.35;
            }
        }
    }

    /// Vrai tant que le corps est sous l'eau ; décide d'y entrer et d'en sortir.
    fn dives(&mut self, delta: f32) -> bool {
        let Some(float) = self.afloat().filter(|_| self.deep()) else {
            self.under = false;
            self.lungs = (self.lungs + delta * 0.7).min(1.0);
            return false;
        };
        if self.air != Air::Ground {
            return false;
        }
        if !self.under && self.order.climb < -0.3 && self.lungs > DIVE_FROM && !self.winded {
            self.under = true;
            self.height = float;
            self.tilt = -0.3;
        }
        if self.under && self.height >= float - 0.01 && self.tilt > -0.05 {
            self.under = false;
            self.tilt = 0.0;
            if self.rise > 1.6 && self.order.climb > 0.3 {
                // Assez d'élan : le corps sort de l'eau d'un bond.
                self.air = Air::Flight;
                self.rise *= 1.25;
            } else {
                self.rise = 0.0;
            }
        }
        if !self.under {
            self.lungs = (self.lungs + delta * 0.8).min(1.0);
        }
        self.under
    }

    /// Nage sous la surface : longue glisse après l'effort, corps qui suit son nez.
    fn sink(&mut self, wish: [f32; 2], wish_speed: f32, delta: f32) {
        let ease = |k: f32| 1.0 - (-k * delta).exp();
        self.lungs = (self.lungs - delta / self.limits.lungs).max(0.0);
        let choking = self.lungs <= 0.0;
        let short = self.lungs < SURFACE_AT || self.winded;
        let climb = if short { 1.0 } else { self.order.climb };
        let asked = wish[0].hypot(wish[1]) > 0.05;
        let mut turn = 0.0;
        if asked {
            let error = wrap(wish[0].atan2(wish[1]) - self.heading);
            let limit = 2.0 / self.slowness();
            turn = (error * 2.4).clamp(-limit, limit);
        }
        let effort = if asked {
            (wish_speed / self.limits.cruise.max(0.1)).clamp(0.45, 1.0)
        } else {
            0.7 * climb.abs()
        };
        let goal = self.limits.dive * effort;
        let rate = if goal > self.speed {
            1.1 * self.limits.dive
        } else {
            // Traînée en carré de la vitesse.
            0.12 * self.speed + 0.45 * self.speed * self.speed / self.limits.dive.max(0.1)
        };
        let before = self.speed;
        self.speed += (goal - self.speed).clamp(-rate * delta, rate * delta);
        self.acceleration = (self.speed - before) / delta;
        self.turn_rate += (turn - self.turn_rate) * ease(4.0);
        self.heading = wrap(self.heading + self.turn_rate * delta);
        self.tilt += (climb * 1.0 - self.tilt) * ease(2.8);
        let flat = self.speed * self.tilt.cos();
        self.position[0] += self.heading.sin() * flat * delta;
        self.position[1] += self.heading.cos() * flat * delta;
        let still = 1.0 - (self.speed / self.limits.dive.max(0.1)).clamp(0.0, 1.0);
        self.rise = self.speed * self.tilt.sin() + self.limits.buoyancy * (0.3 + 0.7 * still);
        self.height += self.rise * delta;
        let (float, bed) = (
            self.afloat().unwrap_or(self.height),
            self.water.map_or(self.floor, |w| w[1]),
        );
        if self.height < bed {
            self.height = bed;
            self.tilt = self.tilt.max(0.0);
        }
        self.height = self.height.min(float.max(bed));
        let work = if goal > 0.8 * self.limits.dive {
            -delta / SWIM_SECONDS
        } else {
            0.4 * delta / SWIM_SECONDS
        };
        self.breath = (self.breath + work).clamp(0.0, 1.0);
        self.winded = choking || self.breath <= 0.0 || (self.winded && self.breath < AFLOAT);
    }

    /// Au-dessus de la croisière, tout le travail est pris sur le souffle ; en dessous, ce qui
    /// reste de la dépense tenable le refait.
    fn breathe(&mut self, delta: f32) {
        if self.swimming() {
            // Nager use le souffle ; faire la planche le refait.
            let change = if self.speed < 0.25 * self.limits.swim {
                delta / REST_SECONDS
            } else {
                -delta / SWIM_SECONDS
            };
            self.breath = (self.breath + change).clamp(0.0, 1.0);
            self.winded = self.breath <= 0.0 || (self.winded && self.breath < AFLOAT);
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

    /// Le sol vient de se dérober : un aplomb, et non une pente qu'on descend.
    fn edge(&self, delta: f32) -> bool {
        let steep = self.speed * delta * 1.5;
        let drop = self.height - self.floor;
        self.speed > 0.5 && !self.deep() && drop > steep + EDGE * self.limits.leg && drop < 60.0
    }

    fn fly(&mut self, delta: f32) {
        match self.air {
            Air::Ground if self.edge(delta) => self.air = Air::Flight,
            Air::Ground => {
                let float = self.afloat().filter(|_| self.swimming());
                self.height = float.map_or(self.floor, |y| y.max(self.floor));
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
                let float = self.afloat().filter(|_| self.deep());
                let low = float.map_or(self.floor, |y| y.max(self.floor));
                if self.height <= low {
                    // Une pente qui monte plus vite que le saut porte le corps ; il ne se pose
                    // qu'en redescendant.
                    self.height = low;
                    if self.rise < 0.0 {
                        if float.is_none() {
                            self.impact = self.impact.max(-self.rise);
                        }
                        self.air = Air::Ground;
                    }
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
    use creature_mesh::{families, samples};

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

    /// Course, saut, battement : l'éventail quitte le sol, gagne de la hauteur, plane loin et se
    /// pose debout. À court de muscles, le même corps ne monte pas.
    #[test]
    fn the_fan_takes_off_glides_and_lands() {
        let c = Capabilities::of(&families::fan_wing().unwrap());
        let mut w = Walker::new(Limits::of(&c));
        let run = |w: &mut Walker, seconds: f32| {
            for _ in 0..(seconds / STEP) as usize {
                w.advance([0.0, 1.0], 100.0, 0.0, STEP);
            }
        };
        run(&mut w, 6.0);
        assert!(w.jump());
        w.order.flap = true;
        w.order.climb = 1.0;
        run(&mut w, 12.0);
        let top = w.height;
        assert!(w.aloft.is_some() && top > 5.0, "{top} {:?}", w.aloft);
        assert!(w.breath < 1.0);
        w.order = Order::default();
        let from = w.position[1];
        let mut time = 0.0;
        while w.aloft.is_some() && time < 90.0 {
            run(&mut w, 0.1);
            time += 0.1;
        }
        let far = (w.position[1] - from) / top;
        assert!(far > 5.0 && far < 20.0, "{far}");
        assert_eq!((w.air, w.stumble), (Air::Ground, 0.0));

        // Mêmes voiles, muscles coupés : elles s'ouvrent, mais ne font que planer.
        let mut limits = Limits::of(&c);
        limits.wings.as_mut().unwrap().flaps = false;
        let mut w = Walker::new(limits);
        run(&mut w, 6.0);
        w.jump();
        w.order.flap = true;
        let mut highest = 0.0f32;
        for _ in 0..100 {
            run(&mut w, 0.1);
            highest = highest.max(w.height);
        }
        assert!(highest < 1.5 && w.aloft.is_none(), "{highest}");
    }

    /// Un pas dans le vide : le corps tombe, et le choc vaut la hauteur de la marche.
    #[test]
    fn stepping_off_a_ledge_is_a_fall() {
        let c = Capabilities::of(&families::stilts().unwrap());
        let mut w = Walker::new(Limits::of(&c));
        for i in 0..240 {
            let floor = if i < 60 { 0.0 } else { -4.0 };
            w.advance([0.0, 1.0], 100.0, floor, STEP);
        }
        let fall = w.take_fall();
        assert!((fall - 4.0).abs() < 0.4 && w.air == Air::Ground, "{fall}");
        assert!(w.take_fall() == 0.0 && c.safe_fall_mm() < 5_000);
    }

    /// Un saut en courant vers le haut d'une pente ne passe jamais dessous, et finit au sol.
    #[test]
    fn a_jump_up_a_slope_stays_above_it() {
        let c = Capabilities::of(&families::slab().unwrap());
        for slope in [0.6f32, 1.2, 2.1] {
            let mut w = Walker::new(Limits::of(&c));
            let (mut flown, mut landed) = (0, false);
            for i in 0..60 * 6 {
                if i == 120 {
                    assert!(w.jump());
                }
                let floor = w.position[1] * slope;
                w.advance([0.0, 1.0], 100.0, floor, STEP);
                assert!(w.height >= floor, "{slope} {i}: {} < {floor}", w.height);
                flown += usize::from(w.air == Air::Flight);
                landed = flown > 0 && w.air == Air::Ground;
            }
            assert!(flown > 0 && landed, "{slope}: {flown}");
        }
    }

    #[test]
    fn a_dive_costs_air_and_comes_back_up() {
        let c = Capabilities::of(&families::slab().unwrap());
        let mut w = Walker::new(Limits::of(&c));
        w.water = Some([0.0, -6.0]);
        w.order.climb = -1.0;
        for _ in 0..60 * 4 {
            w.advance([0.0, 1.0], 100.0, -6.0, STEP);
        }
        assert!(w.under && w.height < -3.0 && w.lungs < 1.0, "{w:?}");
        w.limits.lungs = 2.0;
        for _ in 0..60 * 12 {
            w.advance([0.0, 1.0], 100.0, -6.0, STEP);
            if !w.under {
                break;
            }
        }
        assert!(!w.under && w.height > -2.0, "{w:?}");
    }

    #[test]
    fn a_spent_swimmer_floats_and_gets_its_breath_back() {
        let c = Capabilities::of(&families::slab().unwrap());
        let mut w = Walker::new(Limits::of(&c));
        w.water = Some([0.0, -6.0]);
        (w.breath, w.winded) = (0.0, true);
        for _ in 0..60 * 4 {
            w.advance([0.0; 2], 0.0, -6.0, STEP);
        }
        assert!(w.swimming() && !w.winded && w.breath > AFLOAT, "{w:?}");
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
