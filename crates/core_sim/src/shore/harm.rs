//! Chute, chaleur, maladie : trois dangers du lieu et du corps, chacun avec son signe et sa parade.
//!
//! Tout est provisoire (spec 010).

use super::{Cause, Senses, Shore, ShoreEvent, Target, COLD_STEP, FINE, FULL, SECOND, WOUND};

/// Une chute blesse au-delà de ce que le corps encaisse, et tue au-delà de tant de fois.
const FALL_DEADLY: i32 = 3;
/// Température ressentie, en dixièmes de degré, d'où le corps ne se refroidit plus.
const STIFLING: i32 = 340;
const SUN: i32 = 70;
const EFFORT: [i32; 4] = [0, 10, 30, 80];
const WET_RELIEF: i32 = 160;
/// À dix degrés de trop, on passe de frais à brûlant en tant de secondes.
const STEW_SECONDS: i32 = 90;
const COOL_STEP: i32 = COLD_STEP * 3;
/// Au-delà, le corps souffre : il ralentit et boit deux fois plus.
pub(super) const SCORCHED: i32 = FULL * FINE * 7 / 10;
/// Brûlant, il reste tant de pas pour trouver l'ombre ou l'eau.
pub const STROKE_LIMIT: u32 = 25 * SECOND;
/// Boire tant de pas d'eau croupie rend malade ; trois fois plus pour une lignée endurcie.
pub(super) const TAINT_LIMIT: u32 = 45;
/// Maladie sans soin.
pub const SICK_LIMIT: u32 = 240 * SECOND;
/// Bouchées de pousses amères qui guérissent.
const CURE: u8 = 2;
/// Sorte de plante qui soigne : les pousses.
pub(super) const BITTER: u8 = 1;
/// Le repos au gîte vaut un soin aussi long.
const REST_CURE: u32 = 12 * SECOND;

/// D'où vient la maladie.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Source {
    Water = 0,
    Wound = 1,
    Carrion = 2,
}

/// Ce que ces trois dangers gardent d'un pas à l'autre.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub(super) struct Harm {
    /// Chaleur accumulée, de 0 à `FULL * FINE`.
    pub stew: i32,
    pub stroke: u32,
    pub taint: u32,
    /// Pas de maladie, 0 en bonne santé.
    pub sick: u32,
    pub cure: u8,
    pub rested: u32,
    /// Plaie pas encore lavée.
    pub dirty: bool,
}

impl Shore {
    /// Part de la réserve de fraîcheur entamée, en pour mille.
    pub fn stew(&self) -> i32 {
        self.harm.stew / (FULL * FINE / 1_000)
    }

    pub fn sick(&self) -> bool {
        self.harm.sick > 0
    }

    /// Part de la maladie déjà courue, en pour mille.
    pub fn illness(&self) -> u32 {
        self.harm.sick.min(SICK_LIMIT) * 1_000 / SICK_LIMIT
    }

    pub fn unwashed(&self) -> bool {
        self.wound > 0 && self.harm.dirty
    }

    /// L'eau à portée est-elle croupie ?
    pub fn foul_at(&self, s: &Senses) -> bool {
        let mut pools = self.config.foul.iter();
        !self.rinsed() && pools.any(|(at, reach)| super::within(s.player, *at, *reach))
    }

    pub(super) fn hurt_by_the_land(&mut self, s: &Senses) {
        self.land_hard(s);
        self.stew_in_the_sun(s);
        self.sicken(s);
    }

    /// `s.fall` : hauteur dont ce choc vaut la chute ; le corps dit ce qu'il encaisse.
    fn land_hard(&mut self, s: &Senses) {
        let safe = self.config.safe_fall;
        if safe <= 0 || s.fall <= safe {
            return;
        }
        if s.fall > safe.saturating_mul(FALL_DEADLY) {
            self.die(Cause::Fall);
            return;
        }
        // Une entorse n'est pas une morsure : elle ralentit, elle ne s'infecte pas.
        self.wound = self.wound.max(WOUND);
        self.tally.falls += 1;
        self.events.push(ShoreEvent::Fell);
    }

    fn stew_in_the_sun(&mut self, s: &Senses) {
        let shade = s.cover || self.sheltered;
        let mut felt = s.warmth + EFFORT[self.gait(s) as usize];
        if !shade {
            felt += SUN * s.sun.clamp(0, 1_000) / 1_000;
        }
        if s.depth > 150 {
            felt -= 2 * WET_RELIEF;
        } else if self.soaked > 0 {
            felt -= WET_RELIEF;
        }
        let before = self.harm.stew;
        let excess = felt - STIFLING;
        if excess > 0 && !shade && self.pressure.heat {
            let step = FULL * FINE / (STEW_SECONDS * SECOND as i32);
            self.harm.stew = (before + step * excess.min(250) / 100).min(FULL * FINE);
        } else {
            self.harm.stew = (before - COOL_STEP).max(0);
        }
        if before < SCORCHED && self.harm.stew >= SCORCHED {
            self.events.push(ShoreEvent::Scorched);
        }
        if self.harm.stew < FULL * FINE {
            self.harm.stroke = 0;
            return;
        }
        self.harm.stroke += 1;
        if self.harm.stroke > STROKE_LIMIT {
            self.die(Cause::Heat);
        }
    }

    fn sicken(&mut self, s: &Senses) {
        let foul = self.foul_at(s);
        if self.drinking && foul {
            if self.harm.taint == 0 {
                self.events.push(ShoreEvent::Foul);
            }
            self.harm.taint += 1;
            let limit = TAINT_LIMIT * if self.config.hardy { 3 } else { 1 };
            if self.harm.taint == limit && self.pressure.sickness {
                self.fall_ill(Source::Water);
            }
        } else if !s.at_water {
            self.harm.taint = 0;
        }
        // L'eau vive lave une plaie, qu'on y marche ou qu'on y boive.
        if self.harm.dirty && !foul && (s.depth > 150 || self.drinking) {
            self.harm.dirty = false;
            self.events.push(ShoreEvent::Washed);
        }
        if self.harm.dirty && self.wound == 0 {
            self.harm.dirty = false;
            if self.pressure.sickness && !self.config.hardy {
                self.fall_ill(Source::Wound);
            }
        }
        if self.harm.sick == 0 {
            return;
        }
        self.harm.sick += 1;
        if self.resting {
            self.harm.rested += 1;
        }
        if self.harm.cure >= CURE || self.harm.rested > REST_CURE {
            (self.harm.sick, self.harm.cure, self.harm.rested) = (0, 0, 0);
            self.tally.cures += 1;
            self.events.push(ShoreEvent::Cured);
        } else if self.harm.sick > SICK_LIMIT {
            self.die(Cause::Sick);
        }
    }

    pub(super) fn fall_ill(&mut self, from: Source) {
        if self.harm.sick == 0 {
            self.harm.sick = 1;
            self.harm.cure = 0;
            self.harm.rested = 0;
            self.events.push(ShoreEvent::Sickened { from });
        }
    }

    pub(super) fn taste(&mut self, kind: u8) {
        if self.harm.sick > 0 && kind == BITTER {
            self.harm.cure += 1;
        }
    }

    /// Creuser : tenir l'action sur une motte. Le temps vient des griffes et du corps.
    pub(super) fn dig(&mut self, s: &Senses) {
        let near = self.mound_near(s.player);
        let digs = s.acting && self.target(s) == Target::Dig;
        let Some(mound) = near.filter(|_| digs) else {
            // La terre remuée le reste un moment.
            self.digging = self.digging.saturating_sub(2);
            return;
        };
        self.digging += 1;
        if self.digging < self.dig_time() {
            return;
        }
        self.digging = 0;
        self.dug[mound] = true;
        self.tally.dug += 1;
        self.hunger = (self.hunger + super::TUBER.0 * FINE).min(FULL * FINE);
        self.thirst = (self.thirst + super::TUBER.1 * FINE).min(FULL * FINE);
        self.events.push(ShoreEvent::Dug);
    }
}
