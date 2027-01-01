//! Écriture et lecture d'une vie dans le monde ouvert : un en-tête, des paires (numéro de champ,
//! valeur), une somme de contrôle, tout en `i64` petit-boutistes. Le pays s'écrit de la même façon, à
//! part ([`crate::country`]) : ni l'heure, ni le jour, ni les plantes ne sont ici.
//!
//! Un champ absent garde sa valeur de départ et un numéro inconnu est ignoré : on ajoute un champ
//! sans changer de version. Une exception : `MARKED` absent veut dire « marqué ». Seule la version en
//! cours se relit (décision 214).

use super::*;
use crate::shore::checksum;
use crate::vitals::{CURE, FINE, FULL, HUSH, WOUND};

/// À augmenter dès que le sens d'un champ change.
pub const WILD_VERSION: i64 = 2;
/// « WILD », pour ne pas prendre la sauvegarde d'une rive pour celle-ci.
const HEADER: i64 = 0x5749_4C44 << 32;
/// Aucun compteur ne se relit au-delà : une valeur folle ne déborde pas au pas suivant.
pub(crate) const MOST: u32 = 1 << 24;

/// `header` porte la version dans ses 32 bits du bas.
pub(crate) fn seal(header: i64, pairs: Vec<[i64; 2]>) -> Vec<u8> {
    let mut values = vec![header];
    values.extend(pairs.into_iter().flatten());
    values.push(checksum(&values));
    values.iter().flat_map(|v| v.to_le_bytes()).collect()
}

/// Les paires, ou `None` si les octets sont abîmés, tronqués, ou sous un autre en-tête.
pub(crate) fn unseal(header: i64, bytes: &[u8]) -> Option<Vec<[i64; 2]>> {
    let (chunks, rest) = bytes.as_chunks::<8>();
    let values: Vec<i64> = chunks.iter().map(|c| i64::from_le_bytes(*c)).collect();
    let (sum, values) = values.split_last()?;
    if !rest.is_empty() || *sum != checksum(values) {
        return None;
    }
    let (found, fields) = values.split_first()?;
    let (pairs, odd) = fields.as_chunks::<2>();
    (*found == header && odd.is_empty()).then(|| pairs.to_vec())
}

mod key {
    pub const PLACE_X: i64 = 3;
    pub const PLACE_Y: i64 = 4;
    pub const DEN_X: i64 = 5;
    pub const DEN_Y: i64 = 6;
    pub const SHELTERED: i64 = 7;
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
    pub const DAWNS: i64 = 41;
    pub const MARKED: i64 = 42;
}

impl Wild {
    /// État complet, sauf le décor (`WildConfig`), que l'appelant redonne à la lecture, une poursuite,
    /// une nage et une nuit en cours, et le sommeil : on reprend debout. Qui rejoint un pays n'y compte
    /// donc comme dormeur qu'une fois recouché.
    pub fn save(&self) -> Vec<u8> {
        let v = &self.vitals;
        let mut pairs: Vec<[i64; 2]> = vec![
            [key::DAWNS, self.dawns.into()],
            [key::DEN_X, self.den.x.into()],
            [key::DEN_Y, self.den.y.into()],
            [key::SHELTERED, self.sheltered.into()],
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
            [key::MARKED, self.deeds.marked.into()],
        ];
        if let Some(place) = self.place {
            pairs.push([key::PLACE_X, place.x.into()]);
            pairs.push([key::PLACE_Y, place.y.into()]);
        }
        if let Some((cause, by)) = self.death() {
            pairs.push([key::CAUSE, cause as i64]);
            pairs.extend(by.map(|species| [key::KILLER, species.into()]));
        }
        seal(HEADER | WILD_VERSION, pairs)
    }

    /// `None` si les octets sont abîmés, tronqués, ou d'une autre version.
    pub fn load(config: WildConfig, bytes: &[u8]) -> Option<Self> {
        let pairs = unseal(HEADER | WILD_VERSION, bytes)?;
        let mut wild = Self::new(config);
        let respite = wild.whole_respite();
        // Une vie écrite avant ce champ ne sait pas si sa journée fut calme : elle ne la gagne pas.
        wild.deeds.marked = true;
        let (mut x, mut y) = (None, None);
        let v = &mut wild.vitals;
        for [key, value] in &pairs {
            let whole = || i32::try_from(*value).ok();
            let store = || Some(whole()?.clamp(0, FULL * FINE));
            let up_to = |most: u32| Some(u32::try_from(*value).ok()?.min(most));
            let flag = *value != 0;
            match *key {
                key::PLACE_X => x = Some(whole()?),
                key::PLACE_Y => y = Some(whole()?),
                key::DAWNS => wild.dawns = up_to(MOST)?,
                // Hors des 32 bits, un gîte perdu et non une vie perdue : [`Wild::leave_lost_den`].
                key::DEN_X => wild.den.x = whole().unwrap_or(i32::MAX),
                key::DEN_Y => wild.den.y = whole().unwrap_or(i32::MAX),
                key::SHELTERED => wild.sheltered = flag,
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
                key::MARKED => wild.deeds.marked = flag,
                _ => {}
            }
        }
        wild.live_the_day();
        wild.place = x.zip(y).map(|(x, y)| Vec2 { x, y });
        Some(wild)
    }
}
