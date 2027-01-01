//! L'allure du joueur n'a pas bougé d'un bit avec la décision 325, qui ne redresse que la faune.
//! Ses constantes, `Span` et `advance` du commit `4cd4071b`, recopiés tels quels : ne pas les corriger. Une constante
//! changée dans `gait.rs` seul fait donc tomber l'essai. N'y sont pas : `gait.gd`, la copie du jeu, et la levée du pied
//! (`feet.rs`). Restent communs, et se contrôlent ailleurs (pose entière) : `math`, la lecture du squelette et `phase`. Le
//! jour où la marche redressée s'ouvre au joueur, ce fichier se supprime.

use super::*;
use crate::rig::{Ability, BodyPlan, Flesh, Rig};
use crate::{families, samples, Skeleton};
use creature_core::Capabilities;
use std::sync::Arc;

const GRAVITY: f64 = 9.81;
const HIGHEST: f64 = 0.97;
const LOWEST: f64 = 0.86;
const PASSAGE: [f64; 2] = [4.19, -0.15];
const BRIEFEST: [f64; 2] = [0.17, 0.24];
const BRISK: f64 = 0.4;
const COLUMN_PATH: f64 = 0.92;

fn farthest_before(square: f64, height: f64, grade: f64) -> f64 {
    let whole = 1.0 + grade * grade;
    ((square * whole - height * height).max(0.0).sqrt() - grade * height) / whole
}

impl Span {
    fn half_before(self, low: f64, grade: f64) -> f64 {
        let square = self.reach.powi(2) - self.spread.powi(2);
        farthest_before(square, self.height * low, grade).max(0.1 * self.reach)
    }

    fn travel_before(self, low: f64, grade: f64, centred: f64) -> f64 {
        let half = self.half_before(low, grade) - self.ahead.abs() * (1.0 - centred) + self.slide;
        2.0 * half.max(0.1 * self.reach)
    }

    fn low_before(self, travel: f64, grade: f64, centred: f64) -> f64 {
        let half = travel * 0.5 + self.ahead.abs() * (1.0 - centred) - self.slide;
        let half = half.max(0.0);
        let square = self.reach.powi(2) - self.spread.powi(2) - half.powi(2);
        (square.max(0.0).sqrt() - grade * half) / self.height
    }

    fn floor_before(self, froude: f64, grade: f64, centred: f64, path: f64) -> f64 {
        let slack = self.column * (1.0 - smoothstep(0.25, 0.9, froude));
        let slack = slack * (1.0 - smoothstep(0.0, 0.2, grade));
        let enough = self.low_before(COLUMN_PATH * path, grade, centred);
        lerp(LOWEST, HIGHEST, slack).min(enough.max(LOWEST))
    }
}

impl Gait {
    fn passage_before(mass: f64) -> f64 {
        PASSAGE[0] * mass.max(0.001).powf(PASSAGE[1])
    }

    fn room_before(&self, pair: usize) -> f64 {
        self.fit.map_or(f64::INFINITY, |fit| {
            let travel = fit.spans[pair.min(1)].travel_before(self.low, self.grade, self.centred);
            (travel - self.stride * self.duty).max(0.0) * 0.5
        })
    }

    fn advance_before(&mut self, speed: f64, delta: f64) {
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
        // Longueur de foulée selon le nombre de Froude (Alexander).
        let law = 2.3 * self.hip_height * froude.max(0.01).powf(0.3);
        let wish = self
            .fit
            .map_or(law, |fit| law.max(speed / Self::passage_before(fit.mass)));
        self.centred = lerp(self.centred, smoothstep(0.005, 0.08, froude), blend);
        let (grade, centred, path) = (self.grade, self.centred, law * duty);
        let floor = |span: Span| span.floor_before(froude, grade, centred, path);
        let most = self.fit.map(|fit| {
            let [rear, front] = fit
                .spans
                .map(|span| span.travel_before(floor(span), grade, centred));
            rear.min(front)
        });
        if let Some(most) = most {
            // Une foulée plus longue que ce que la patte balaie : l'appui raccourcit, le corps vole.
            let (least, fast) = if self.pairs == 1 {
                (BRIEFEST[1], smoothstep(1.0, 3.2, froude))
            } else {
                (BRIEFEST[0], self.gallop.max(BRISK * self.run))
            };
            duty = clamp(most / wish, lerp(duty, least.min(duty), fast), duty);
        }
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
        // Bornée par ce que la patte atteint.
        if let (Some(most), Some(fit)) = (most, self.fit) {
            self.stride = wish.min(most / self.duty);
            let travel = self.stride * self.duty;
            let low = fit
                .spans
                .map(|span| span.low_before(travel, self.grade, self.centred));
            let floor = floor(fit.spans[0]).min(floor(fit.spans[1]));
            let low = clamp(low[0].min(low[1]), floor, HIGHEST);
            self.low = lerp(self.low, low, blend);
            self.frequency = speed / self.stride.max(0.0001);
            self.cycle = wrap_unit(self.cycle + self.frequency * delta);
            return;
        }
        let room = (self.reach * 0.96).powi(2)
            - (self.hip_height * self.low).powi(2)
            - self.spread * self.spread;
        let travel = 1.65 * room.max(0.01 * self.reach * self.reach).sqrt();
        self.stride = law.min(travel.min(1.25 * self.reach) / self.duty);
        self.frequency = speed / self.stride.max(0.0001);
        self.cycle = wrap_unit(self.cycle + self.frequency * delta);
    }
}

/// Des Froude de l'arrêt au galop, par à-coups : chaque valeur lissée passe par tous ses régimes.
pub(in crate::rig) const PACES: [f64; 10] = [0.0, 0.05, 0.095, 0.2, 0.53, 0.9, 1.6, 4.0, 0.3, 0.0];
pub(in crate::rig) const GRADES: [f64; 4] = [0.0, 0.07, 0.14, 0.28];

/// Les deux lois côte à côte, une seconde par allure sur chaque pente, et combien d'images les séparent.
pub(in crate::rig) fn apart(mut now: Gait, paces: &[f64], grades: &[f64]) -> usize {
    let mut before = now;
    if before.fit.is_some() {
        before.low = HIGHEST;
    }
    let mut apart = 0;
    for &grade in grades {
        for &froude in paces {
            let speed = now.speed_at(froude);
            for _ in 0..60 {
                (now.grade, before.grade) = (grade, grade);
                now.advance(speed, 1.0 / 60.0);
                before.advance_before(speed, 1.0 / 60.0);
                // `{:?}` écrit un flottant sans perte : même texte, mêmes bits, champ par champ.
                let own = (Gait { tall: false, ..now }, [0, 1].map(|k| now.room(k)));
                let theirs = (before, [0, 1].map(|k| before.room_before(k)));
                let theirs = (
                    Gait {
                        tall: false,
                        ..theirs.0
                    },
                    theirs.1,
                );
                apart += usize::from(format!("{own:?}") != format!("{theirs:?}"));
            }
        }
    }
    apart
}

/// Les quatre corps du joueur, puis ceux de banc : la même allure qu'avant, au bit près. Redressés, ceux à
/// quatre pattes dressées s'en écartent : la comparaison voit bien la loi neuve.
#[test]
fn the_player_walks_as_before_to_the_bit() {
    let bodies = families::all().unwrap().into_iter();
    let mut risen = 0;
    for (k, recipe) in bodies.chain(samples::all().unwrap()).enumerate() {
        let plan = BodyPlan::read(&recipe, &Skeleton::of(&recipe)).unwrap();
        let capsules = Flesh::bare(&plan);
        let able = Ability::of(&Capabilities::of(&recipe));
        let mut rig = Rig::new(Arc::new(plan), able, capsules).unwrap();
        let gait = *rig.gait();
        assert!(!gait.tall, "body {k}: nobody stands tall unasked");
        assert_eq!(apart(gait, &PACES, &GRADES), 0, "body {k}");
        rig.stand_tall(true);
        risen += usize::from(apart(*rig.gait(), &PACES, &GRADES) > 0);
    }
    assert!(risen > 0, "the new law never shows");
}
