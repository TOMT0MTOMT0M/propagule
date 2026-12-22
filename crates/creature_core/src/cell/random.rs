//! Cellules viables tirées d'une graine : symétriques, battants à l'arrière. Ce n'est pas
//! l'évolution des espèces, seulement de la variété.

use super::angle::{cos, UNIT};
use super::presets::{mirrored_rim, organelle, pair};
use super::{
    CellRecipe, Organelle, OrganelleKind, FULL_RADIUS, MAX_ORGANELLES, MAX_RADIUS_STEP, MIN_RADIUS,
};
use crate::random::SplitMix64;

const HALF: usize = super::RIM_KNOTS / 2 + 1;

pub fn random_cell(seed: u64) -> CellRecipe {
    let mut rng = SplitMix64::new(seed);
    // Un tirage peut être invalide (battants qui se chevauchent, pente trop forte) : on
    // recommence. La forme la plus sage passe toujours, la boucle finit.
    loop {
        if let Some(recipe) = attempt(&mut rng) {
            return recipe;
        }
    }
}

fn attempt(rng: &mut SplitMix64) -> Option<CellRecipe> {
    let rim = mirrored_rim(half_rim(rng));
    let mut organelles = Vec::new();
    for _ in 0..rng.range(1, 2) {
        let bearing = rng.range(84, 118);
        // Entre la direction sortante et l'arrière.
        let angle = rng.range((bearing + 128) / 2, 126);
        organelles.extend(pair(organelle(
            OrganelleKind::Beater,
            bearing as u8,
            FULL_RADIUS,
            rng.range(60, 90) as u8,
            angle as u8,
        )));
    }
    let size = rng.range(44, 74) as u8;
    organelles.push(organelle(OrganelleKind::Ember, 0, 0, size, 0));
    let size = rng.range(36, 58) as u8;
    organelles.push(organelle(OrganelleKind::Retort, 0, 130, size, 0));
    let mut recipe = CellRecipe::new(rim, organelles.clone()).ok()?;

    // Chaque paire qui tient est gardée, les autres sont oubliées.
    for _ in 0..rng.range(2, 8) {
        let kind = if rng.chance(40) {
            OrganelleKind::Retort
        } else {
            OrganelleKind::Garner
        };
        let bearing = rng.range(8, 120) as u8;
        let depth = rng.range(90, 190) as u8;
        let size = rng.range(26, 52) as u8;
        let mut more: Vec<Organelle> = organelles.clone();
        more.extend(pair(organelle(kind, bearing, depth, size, bearing)));
        if more.len() > MAX_ORGANELLES {
            break;
        }
        if let Ok(larger) = CellRecipe::new(rim, more.clone()) {
            (recipe, organelles) = (larger, more);
        }
    }
    Some(recipe)
}

/// Ellipse plus ou moins allongée, déformée par deux ondulations.
fn half_rim(rng: &mut SplitMix64) -> [u8; HALF] {
    let stretch = rng.range(0, 45);
    let taper = rng.range(-18, 18);
    let lobes = rng.range(3, 5);
    let wave = rng.range(0, 9);
    let raw: [i32; HALF] = std::array::from_fn(|i| {
        let angle = (i * 65_536 / super::RIM_KNOTS) as i32;
        let harmonic = |n: i32| cos((angle * n) as u16);
        UNIT + (stretch * harmonic(2) / 2 + taper * harmonic(1) + wave * harmonic(lobes)) / 100
    });
    let peak = raw.iter().copied().max().unwrap_or(UNIT);
    let mut rim = raw.map(|r| (r * i32::from(FULL_RADIUS) / peak).max(MIN_RADIUS.into()) as u8);
    // Garantit une membrane valide quelle que soit la forme tirée, sans toucher au maximum.
    for i in 1..HALF {
        rim[i] = rim[i].max(rim[i - 1].saturating_sub(MAX_RADIUS_STEP));
    }
    for i in (1..HALF).rev() {
        rim[i - 1] = rim[i - 1].max(rim[i].saturating_sub(MAX_RADIUS_STEP));
    }
    rim
}
