//! Écriture et lecture d'une vie dans le monde ouvert : un en-tête, des paires (numéro de champ,
//! valeur), une somme de contrôle, tout en `i64` petit-boutistes.
//!
//! Un champ absent garde sa valeur de départ et un numéro inconnu est ignoré : on ajoute un champ
//! sans changer de version. Un numéro ne se réutilise jamais.

use super::forage::PLANTS;
use super::*;
use crate::shore::checksum;
use crate::vitals::{CURE, FINE, FULL, HUSH, WOUND};

/// À n'augmenter que si le sens d'un champ change.
pub const WILD_VERSION: i64 = 1;
/// « WILD », pour ne pas prendre la sauvegarde d'une rive pour celle-ci.
const HEADER: i64 = 0x5749_4C44 << 32;
/// Aucun compteur ne se relit au-delà : une valeur folle ne déborde pas au pas suivant.
const MOST: u32 = 1 << 24;

mod key {
    pub const CLOCK: i64 = 1;
    pub const DAY: i64 = 2;
    pub const PLACE_X: i64 = 3;
    pub const PLACE_Y: i64 = 4;
    pub const DEN_X: i64 = 5;
    pub const DEN_Y: i64 = 6;
    pub const SHELTERED: i64 = 7;
    pub const RESTING: i64 = 8;
    pub const RESPITE: i64 = 9;
    pub const LIMP: i64 = 10;
    pub const BRINE: i64 = 11;
    pub const KNOWS_SALT: i64 = 12;
    pub const CAUSE: i64 = 13;
    pub const KILLER: i64 = 14;
    pub const STAGGER: i64 = 15;
    pub const HUNGER: i64 = 20;
    pub const THIRST: i64 = 21;
    pub const HEAT: i64 = 22;
    pub const STARVING: i64 = 23;
    pub const SOAKED: i64 = 24;
    pub const DROWNING: i64 = 25;
    pub const WOUND: i64 = 26;
    pub const DIRTY: i64 = 27;
    pub const CHEWING: i64 = 28;
    pub const EATING: i64 = 29;
    pub const DRINKING: i64 = 30;
    pub const STEW: i64 = 31;
    pub const STROKE: i64 = 32;
    pub const TAINT: i64 = 33;
    pub const ROT: i64 = 34;
    pub const SICK: i64 = 35;
    pub const CURE: i64 = 36;
    pub const RESTED: i64 = 37;
    pub const HUSH: i64 = 38;
    pub const MERCY: i64 = 39;
    /// Une plante vidée : son numéro, et le jour au-dessus de 32 bits. Autant de paires que de plantes.
    pub const EMPTIED: i64 = 40;
}

impl Wild {
    /// État complet, sauf le décor (`WildConfig`), que l'appelant redonne à la lecture.
    pub fn save(&self) -> Vec<u8> {
        let v = &self.vitals;
        let mut pairs: Vec<[i64; 2]> = vec![
            [key::CLOCK, self.clock.into()],
            [key::DAY, self.day.into()],
            [key::DEN_X, self.den.x.into()],
            [key::DEN_Y, self.den.y.into()],
            [key::SHELTERED, self.sheltered.into()],
            [key::RESTING, self.resting.into()],
            [key::RESPITE, self.respite.into()],
            [key::STAGGER, self.stagger.into()],
            [key::LIMP, self.limp.into()],
            [key::BRINE, self.brine.into()],
            [key::KNOWS_SALT, self.knows_salt.into()],
            [key::HUNGER, v.hunger.into()],
            [key::THIRST, v.thirst.into()],
            [key::HEAT, v.heat.into()],
            [key::STARVING, v.starving.into()],
            [key::SOAKED, v.soaked.into()],
            [key::DROWNING, v.drowning.into()],
            [key::WOUND, v.wound.into()],
            [key::DIRTY, v.dirty.into()],
            [key::CHEWING, v.chewing.into()],
            [key::EATING, v.eating.into()],
            [key::DRINKING, v.drinking.into()],
            [key::STEW, v.stew.into()],
            [key::STROKE, v.stroke.into()],
            [key::TAINT, v.taint.into()],
            [key::ROT, v.rot.into()],
            [key::SICK, v.sick.into()],
            [key::CURE, v.cure.into()],
            [key::RESTED, v.rested.into()],
            [key::HUSH, v.hush.into()],
            [key::MERCY, v.mercy.into()],
        ];
        if let Some(place) = self.place {
            pairs.push([key::PLACE_X, place.x.into()]);
            pairs.push([key::PLACE_Y, place.y.into()]);
        }
        if let Some((cause, by)) = self.death() {
            pairs.push([key::CAUSE, cause as i64]);
            pairs.extend(by.map(|species| [key::KILLER, species.into()]));
        }
        pairs.extend(self.emptied.iter().map(|(plant, day)| {
            let day = i64::from(*day) << 32;
            [key::EMPTIED, day | i64::from(*plant)]
        }));
        let mut values = vec![HEADER | WILD_VERSION];
        values.extend(pairs.into_iter().flatten());
        values.push(checksum(&values));
        values.iter().flat_map(|v| v.to_le_bytes()).collect()
    }

    /// `None` si les octets sont abîmés, tronqués, ou d'une version plus récente.
    pub fn load(config: WildConfig, bytes: &[u8]) -> Option<Self> {
        let (chunks, rest) = bytes.as_chunks::<8>();
        let values: Vec<i64> = chunks.iter().map(|c| i64::from_le_bytes(*c)).collect();
        let (sum, values) = values.split_last()?;
        if !rest.is_empty() || *sum != checksum(values) {
            return None;
        }
        let (header, fields) = values.split_first()?;
        let (pairs, odd) = fields.as_chunks::<2>();
        if !(1..=WILD_VERSION).contains(&(header ^ HEADER)) || !odd.is_empty() {
            return None;
        }
        let mut wild = Self::new(config);
        let respite = wild.whole_respite();
        let (mut x, mut y) = (None, None);
        let v = &mut wild.vitals;
        for [key, value] in pairs {
            let whole = || i32::try_from(*value).ok();
            let store = || Some(whole()?.clamp(0, FULL * FINE));
            let up_to = |most: u32| Some(u32::try_from(*value).ok()?.min(most));
            let flag = *value != 0;
            match *key {
                key::CLOCK => wild.clock = up_to(DAWN - 1)?,
                key::DAY => wild.day = up_to(MOST)?.max(1),
                key::PLACE_X => x = Some(whole()?),
                key::PLACE_Y => y = Some(whole()?),
                key::DEN_X => wild.den.x = whole()?,
                key::DEN_Y => wild.den.y = whole()?,
                key::SHELTERED => wild.sheltered = flag,
                key::RESTING => wild.resting = flag,
                key::RESPITE => wild.respite = up_to(respite)?,
                key::STAGGER => wild.stagger = up_to(STAGGER)?,
                key::LIMP => wild.limp = up_to(LIMP)?,
                key::BRINE => wild.brine = up_to(BRINE)?,
                key::KNOWS_SALT => wild.knows_salt = flag,
                key::CAUSE => {
                    let code = usize::try_from(*value).ok()?;
                    v.over = Some(Some(*Cause::ALL.get(code)?));
                }
                key::KILLER => wild.killer = Some(u32::try_from(*value).ok()?),
                key::HUNGER => v.hunger = store()?,
                key::THIRST => v.thirst = store()?,
                key::HEAT => v.heat = whole()?.clamp(-FULL * FINE, FULL * FINE),
                key::STARVING => v.starving = up_to(MOST)?,
                key::SOAKED => v.soaked = up_to(MOST)?,
                key::DROWNING => v.drowning = up_to(MOST)?,
                key::WOUND => v.wound = up_to(WOUND)?,
                key::DIRTY => v.dirty = flag,
                key::CHEWING => v.chewing = up_to(MOST)?,
                key::EATING => v.eating = flag,
                key::DRINKING => v.drinking = flag,
                key::STEW => v.stew = store()?,
                key::STROKE => v.stroke = up_to(MOST)?,
                key::TAINT => v.taint = up_to(MOST)?,
                key::ROT => v.rot = up_to(MOST)?,
                key::SICK => v.sick = up_to(MOST)?,
                key::CURE => v.cure = up_to(CURE.into())? as u8,
                key::RESTED => v.rested = up_to(MOST)?,
                key::HUSH => v.hush = up_to(HUSH)?,
                key::MERCY => v.mercy = flag,
                key::EMPTIED => {
                    let day = u32::try_from(*value >> 32).ok()?;
                    let plant = (*value & 0xFFFF_FFFF) as u32;
                    if plant >= PLANTS {
                        return None;
                    }
                    wild.emptied.insert(plant, day);
                }
                _ => {}
            }
        }
        wild.place = x.zip(y).map(|(x, y)| Vec2 { x, y });
        wild.wake_up();
        // Un jour à venir n'a rien vidé ; ce qui a repoussé s'oublie.
        let today = wild.day;
        wild.emptied.retain(|_, day| *day <= today);
        wild.regrow();
        Some(wild)
    }
}
