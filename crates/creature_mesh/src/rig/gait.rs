//! Allure déduite du nombre de pattes et de la vitesse. Une seule loi pour tous les corps : une
//! vague qui remonte de l'arrière vers l'avant de chaque flanc, les deux flancs en opposition.
//! Le retard entre deux pattes voisines d'un même flanc passe de 1/(2n) à basse vitesse à 1/2 à
//! haute vitesse (n = nombre de paires). Portage de `godot/locomotion/gait.gd`.

use super::math::{clamp, ease, lerp, smoothstep, wrap, wrap_unit};
use std::f64::consts::PI;

pub const GRAVITY: f64 = 9.81;

#[derive(Clone, Copy, Debug)]
pub struct Gait {
    pub pairs: usize,
    pub hip_height: f64,
    pub reach: f64,
    /// Écart latéral du pied à la hanche : il mange une part de la portée.
    pub spread: f64,
    /// Hauteur de marche, en part de la hauteur debout.
    pub low: f64,
    /// Vitesse à partir de laquelle ce corps galope ; infinie s'il ne galope pas.
    pub gallop_from: f64,
    /// Position dans le cycle, de 0 à 1.
    pub cycle: f64,
    /// Part du cycle pendant laquelle une patte est au sol.
    pub duty: f64,
    /// Cycles par seconde.
    pub frequency: f64,
    pub stride: f64,
    pub froude: f64,
    /// 0 au pas, 1 à la course.
    pub run: f64,
    /// 0 sauf chez les quadrupèdes lancés.
    pub gallop: f64,
    lag: f64,
    /// Retard du flanc droit, train arrière puis train avant.
    flank: [f32; 2],
}

impl Gait {
    pub fn new(pairs: usize, hip_height: f64, reach: f64, spread: f64, gallop_from: f64) -> Self {
        let room = (reach * 0.96).powi(2) - spread * spread - (0.55 * hip_height).powi(2);
        Self {
            pairs,
            hip_height,
            reach,
            spread,
            low: clamp(room.max(0.0).sqrt() / hip_height, 0.78, 0.89),
            gallop_from,
            cycle: 0.55,
            duty: 0.7,
            frequency: 0.0,
            stride: 0.0,
            froude: 0.0,
            run: 0.0,
            gallop: 0.0,
            lag: 0.5 / pairs as f64,
            flank: [0.5; 2],
        }
    }

    /// Pattes écartées sur le côté, genoux plus hauts que le corps.
    pub fn sprawled(&self) -> bool {
        self.spread > 0.5 * self.hip_height
    }

    /// Vitesse qui donne un nombre de Froude, donc la même allure à toutes les tailles.
    pub fn speed_at(&self, froude: f64) -> f64 {
        (froude * GRAVITY * self.hip_height).sqrt()
    }

    pub fn advance(&mut self, speed: f64, delta: f64) {
        let pairs = self.pairs as f64;
        let froude = speed * speed / (GRAVITY * self.hip_height);
        self.froude = froude;
        let quick = smoothstep(0.12, 0.62, froude);
        let mut duty;
        if self.pairs >= 3 {
            duty = lerp(1.0 - 0.8 / pairs, 0.54, smoothstep(0.02, 0.6, froude));
            // Lancé, chaque appui se raccourcit : sans cela les pattes s'affolent.
            duty = lerp(duty, 0.38, smoothstep(0.6, 3.0, froude));
        } else {
            let trot = if self.pairs == 1 { 0.60 } else { 0.56 };
            duty = lerp(0.70, trot, smoothstep(0.03, 0.4, froude));
            duty = lerp(duty, 0.42, smoothstep(0.4, 1.0, froude));
            duty = lerp(duty, 0.32, smoothstep(1.0, 3.2, froude));
        }
        // Galop : les postérieurs presque ensemble, puis les antérieurs, et deux temps de vol.
        duty = lerp(duty, 0.21, self.gallop);
        let blend = ease(5.0, delta);
        self.duty = lerp(self.duty, duty, blend);
        let run = if self.pairs < 3 {
            smoothstep(0.4, 1.0, froude)
        } else {
            0.0
        };
        self.run = lerp(self.run, run, blend);
        let bound = if self.pairs == 2 && self.gallop_from < f64::INFINITY {
            smoothstep(0.82 * self.gallop_from, 1.05 * self.gallop_from, speed)
        } else {
            0.0
        };
        self.gallop = lerp(self.gallop, bound, blend * 0.6);
        // Au-delà de trois paires, l'onde reste lisible à toute vitesse.
        let tight = if self.pairs <= 3 { 0.5 } else { 0.32 };
        let lag = lerp(lerp(0.5 / pairs, tight, quick), 0.45, self.gallop);
        self.lag = lerp(self.lag, lag, blend);
        self.flank = [0.09, 0.17].map(|side| lerp(0.5, side, self.gallop) as f32);
        // Longueur de foulée selon le nombre de Froude (Alexander), bornée par la portée.
        let stride = 2.3 * self.hip_height * froude.max(0.01).powf(0.3);
        let room = (self.reach * 0.96).powi(2)
            - (self.hip_height * self.low).powi(2)
            - self.spread * self.spread;
        let travel = 1.65 * room.max(0.01 * self.reach * self.reach).sqrt();
        self.stride = stride.min(travel.min(1.25 * self.reach) / self.duty);
        self.frequency = speed / self.stride.max(0.0001);
        self.cycle = wrap_unit(self.cycle + self.frequency * delta);
    }

    /// 0 quand un pied porte, jusqu'à 1 au milieu d'un temps de vol du galop.
    pub fn flight(&self) -> f64 {
        let [rear, front] = self.flank.map(f64::from);
        let gathered = self.lag + front + self.duty;
        let stretched = rear + self.duty;
        let tucked = self.bump((gathered + 1.0) * 0.5, (1.0 - gathered).max(0.02) * 0.75);
        let long = self.bump(
            (stretched + self.lag) * 0.5,
            (self.lag - stretched).max(0.02),
        );
        self.gallop * tucked.max(0.4 * long)
    }

    fn bump(&self, center: f64, half: f64) -> f64 {
        let away = wrap(self.cycle - center, -0.5, 0.5).abs();
        (PI * 0.5 * (away / half).min(1.0)).cos().powi(2)
    }

    /// Phase d'une patte : 0 à la pose, `duty` au lever. `side` positif : flanc gauche.
    pub fn phase(&self, pair: usize, side: f64) -> f64 {
        let across = if side > 0.0 {
            0.0
        } else {
            f64::from(self.flank[pair.min(1)])
        };
        wrap_unit(self.cycle - pair as f64 * self.lag - across)
    }

    pub fn swing_time(&self) -> f64 {
        let scale = self.hip_height.sqrt();
        let time = (1.0 - self.duty) / self.frequency.max(0.05);
        clamp(time, 0.16 * scale, 0.55 * scale)
    }

    pub fn stance_time(&self) -> f64 {
        self.duty / self.frequency.max(0.05)
    }

    /// Nom de l'allure, pour les bancs.
    pub fn name(&self) -> &'static str {
        match self.pairs {
            1 if self.run > 0.5 => "course",
            1 => "marche",
            2 if self.gallop > 0.5 => "galop",
            2 if self.lag > 0.42 => "trot",
            2 => "pas",
            _ if self.lag > 0.45 => "tripode",
            _ if self.lag < 0.25 => "vague",
            _ => "intermédiaire",
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn at_speed(pairs: usize, speed: f64) -> Gait {
        let mut gait = Gait::new(pairs, 0.8, 0.95, 0.05, 6.0);
        for _ in 0..600 {
            gait.advance(speed, 1.0 / 60.0);
        }
        gait
    }

    #[test]
    fn four_legs_walk_then_trot_then_gallop() {
        let names = [0.6, 2.4, 8.0].map(|speed| at_speed(2, speed).name());
        assert_eq!(names, ["pas", "trot", "galop"]);
        assert_eq!(at_speed(1, 5.0).name(), "course");
        assert_eq!(at_speed(3, 3.0).name(), "tripode");
    }

    #[test]
    fn a_walk_never_leaves_the_ground() {
        let mut gait = at_speed(2, 0.6);
        for _ in 0..200 {
            gait.advance(0.6, 1.0 / 60.0);
            let down = |(pair, side)| gait.phase(pair, side) < gait.duty;
            let legs = [(0, 1.0), (0, -1.0), (1, 1.0), (1, -1.0)];
            assert!(legs.into_iter().filter(|leg| down(*leg)).count() >= 2);
            assert!(gait.flight() < 1e-6);
        }
    }
}
