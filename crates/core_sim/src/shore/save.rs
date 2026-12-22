//! Écriture et lecture d'une journée : des entiers, une somme de contrôle, deux versions lues.

use super::*;

/// Valeurs écrites dans une sauvegarde, avant les plantes : celles de la version 1, puis la suite.
const SAVED: usize = 24;
const MORE: usize = 18 + 2 * STRIDE as usize + 2 * Beast::SAVED;

/// Un corps composé ajoute sa suite après les plantes ; sans lui, rien ne change.
const BUILT_VERSION: i64 = 3;

impl Shore {
    /// État complet, sauf le décor (`ShoreConfig`), que l'appelant redonne à la lecture.
    pub fn save(&self) -> Vec<u8> {
        let t = &self.tally;
        let mut values = vec![
            if self.build.is_some() {
                BUILT_VERSION
            } else {
                SHORE_VERSION
            },
            self.rng.state() as i64,
            self.clock.into(),
            self.since.into(),
            self.hunger.into(),
            self.thirst.into(),
            self.heat.into(),
            self.starving.into(),
            self.soaked.into(),
            self.wound.into(),
            self.mood as i64,
            self.mood_time.into(),
            self.goal.x.into(),
            self.goal.y.into(),
            t.bites.into(),
            t.drinks.into(),
            t.wounds.into(),
            t.escapes.into(),
            t.deaths.into(),
            t.distance,
            self.chewing.into(),
            i64::from(self.last.is_some()),
            self.last.unwrap_or_default().x.into(),
            self.last.unwrap_or_default().y.into(),
        ];
        let h = &self.harm;
        values.extend([
            i64::from(h.stew),
            h.stroke.into(),
            h.taint.into(),
            h.sick.into(),
            h.cure.into(),
            h.rested.into(),
            h.dirty.into(),
            self.quiet.into(),
            self.mercy.into(),
            self.hush.into(),
            self.digging.into(),
            t.falls.into(),
            t.cures.into(),
            t.dug.into(),
            t.ran.into(),
            t.swam.into(),
            t.flew.into(),
            t.leaps.into(),
        ]);
        values.extend(
            self.trail
                .iter()
                .flat_map(|p| [i64::from(p.x), i64::from(p.y)]),
        );
        for beast in &self.beasts {
            values.extend(beast.save());
        }
        values.extend(self.dug.iter().map(|d| i64::from(*d)));
        values.extend(self.eaten.iter().map(|b| i64::from(*b)));
        if self.build.is_some() {
            values.extend(self.save_wits());
        }
        values.push(checksum(&values));
        values.iter().flat_map(|v| v.to_le_bytes()).collect()
    }

    /// `None` si les octets sont abîmés, d'une autre version ou d'un autre décor.
    pub fn load(config: ShoreConfig, bytes: &[u8]) -> Option<Self> {
        let (chunks, rest) = bytes.as_chunks::<8>();
        let values: Vec<i64> = chunks.iter().map(|c| i64::from_le_bytes(*c)).collect();
        let (sum, values) = values.split_last()?;
        let plants = config.plants.len();
        let mounds = config.mounds.len();
        // La version 1 ne connaissait ni les autres chasseurs ni les mottes.
        let more = match values.first()? {
            1 => 0,
            &SHORE_VERSION | &BUILT_VERSION => MORE + mounds,
            _ => return None,
        };
        let sound = rest.is_empty() && *sum == checksum(values);
        let built = values.first() == Some(&BUILT_VERSION);
        let (values, wits) = values.split_at_checked(SAVED + more + plants)?;
        if !sound || wits.is_empty() == built {
            return None;
        }
        let count = |i: usize| u32::try_from(values[i]).ok();
        let whole = |i: usize| i32::try_from(values[i]).ok();
        let mut shore = Self::new(config);
        shore.rng = Rng::new(values[1] as u64);
        shore.clock = count(2)?.min(DAWN - 1);
        shore.since = count(3)?;
        shore.hunger = whole(4)?.clamp(0, FULL * FINE);
        shore.thirst = whole(5)?.clamp(0, FULL * FINE);
        shore.heat = whole(6)?.clamp(1, FULL * FINE);
        shore.starving = count(7)?;
        shore.soaked = count(8)?;
        shore.wound = count(9)?;
        shore.mood = match values[10] {
            0 => Mood::Roam,
            1 => Mood::Sniff,
            2 => Mood::Follow,
            3 => Mood::Warn,
            4 => Mood::Charge,
            5 => Mood::Retreat,
            _ => return None,
        };
        shore.mood_time = count(11)?;
        shore.goal = Vec2 {
            x: whole(12)?,
            y: whole(13)?,
        };
        shore.tally = Tally {
            bites: count(14)?,
            drinks: count(15)?,
            wounds: count(16)?,
            escapes: count(17)?,
            deaths: count(18)?,
            distance: values[19],
            ..Tally::default()
        };
        shore.chewing = count(20)?;
        if values[21] != 0 {
            shore.last = Some(Vec2 {
                x: whole(22)?,
                y: whole(23)?,
            });
        }
        if more > 0 {
            let v = |i: usize| values[SAVED + i];
            let count = |i: usize| u32::try_from(v(i)).ok();
            shore.harm = Harm {
                stew: i32::try_from(v(0)).ok()?.clamp(0, FULL * FINE),
                stroke: count(1)?,
                taint: count(2)?,
                sick: count(3)?,
                cure: u8::try_from(v(4)).ok()?,
                rested: count(5)?,
                dirty: v(6) != 0,
            };
            shore.quiet = count(7)?;
            shore.mercy = v(8) != 0;
            shore.hush = count(9)?;
            shore.digging = count(10)?;
            shore.tally.falls = count(11)?;
            shore.tally.cures = count(12)?;
            shore.tally.dug = count(13)?;
            shore.tally.ran = count(14)?;
            shore.tally.swam = count(15)?;
            shore.tally.flew = count(16)?;
            shore.tally.leaps = count(17)?;
            let mut at = SAVED + MORE - 2 * Beast::SAVED;
            for beast in &mut shore.beasts {
                *beast = Beast::load(beast.kind, &values[at..at + Beast::SAVED])?;
                at += Beast::SAVED;
            }
            for (dug, value) in shore.dug.iter_mut().zip(&values[SAVED + MORE..]) {
                *dug = *value != 0;
            }
            for (i, place) in shore.trail.iter_mut().enumerate() {
                *place = Vec2 {
                    x: i32::try_from(v(18 + 2 * i)).ok()?,
                    y: i32::try_from(v(19 + 2 * i)).ok()?,
                };
            }
        }
        for (eaten, value) in shore.eaten.iter_mut().zip(&values[SAVED + more..]) {
            *eaten = u8::try_from(*value).ok()?;
        }
        if built {
            shore.load_wits(wits)?;
        }
        Some(shore)
    }
}

/// FNV-1a 64 des valeurs.
fn checksum(values: &[i64]) -> i64 {
    let mut hash = 0xCBF2_9CE4_8422_2325u64;
    for byte in values.iter().flat_map(|v| v.to_le_bytes()) {
        hash = (hash ^ u64::from(byte)).wrapping_mul(0x0100_0000_01B3);
    }
    hash as i64
}
