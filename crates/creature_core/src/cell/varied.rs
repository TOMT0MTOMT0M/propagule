//! Cellules plus variées que [`super::random_cell`], pour la mare d'une partie (spec 021) :
//! rondes, allongées, lobées ou en goutte, sans catalogue, tout est tiré en continu.
//! Toujours symétriques, l'avant vers +X.

use super::angle::{cos, sin, UNIT};
use super::presets::{mirrored_rim, organelle, pair};
use super::{
    CellRecipe, Organelle, OrganelleKind, FULL_RADIUS, MAX_ORGANELLES, MAX_RADIUS_STEP, MIN_RADIUS,
    RIM_KNOTS, SIZE_RANGE,
};
use crate::random::SplitMix64;

const HALF: usize = RIM_KNOTS / 2 + 1;

/// Largeur sur longueur, en pour cent : d'un fuseau à un corps plus large que long.
const GIRTH: (i32, i32) = (40, 122);
/// Un côté plus large que l'autre, avant (positif) ou arrière, en pour cent.
const TAPER: (i32, i32) = (-34, 34);
/// Nombre de lobes sur le tour et leur relief, en pour cent.
const LOBES: (i32, i32) = (3, 6);
const RELIEF: (i32, i32) = (0, 13);

/// Cellule valide tirée d'une graine. Ne pas changer : les mares des parties en dépendent.
pub fn varied_cell(seed: u64) -> CellRecipe {
    let mut rng = SplitMix64::new(seed);
    // Un tirage refusé (organites qui se chevauchent) est recommencé.
    loop {
        if let Some(recipe) = attempt(&mut rng) {
            return recipe;
        }
    }
}

/// Écart entre deux contours, tous deux vers l'avant et de même plus grand rayon : moyenne des
/// écarts de rayon, en millièmes du rayon unité. 0 pour le même contour, 647 au plus.
pub fn rim_distance(a: &CellRecipe, b: &CellRecipe) -> u32 {
    let pairs = a.rim().iter().zip(b.rim());
    let total: u32 = pairs.map(|(a, b)| u32::from(a.abs_diff(*b))).sum();
    total * 1_000 / (RIM_KNOTS as u32 * u32::from(FULL_RADIUS))
}

fn attempt(rng: &mut SplitMix64) -> Option<CellRecipe> {
    let half = half_rim(rng);
    let rim = mirrored_rim(half);
    // Un organite ne dépasse pas du flanc d'un corps étroit.
    let narrow = i32::from(half.iter().copied().min().unwrap_or(MIN_RADIUS));
    let mut size = |low: i32, high: i32| rng.range(low, high).min(narrow * 3 / 4) as u8;
    let (ember, retort) = (size(44, 74), size(36, 58));
    let mut organelles = vec![organelle(OrganelleKind::Ember, 0, 0, ember, 0)];
    // La grande cornue est devant ou derrière.
    let bearing = if rng.chance(50) { 0 } else { 128 };
    organelles.push(organelle(
        OrganelleKind::Retort,
        bearing,
        130,
        retort,
        bearing,
    ));
    for _ in 0..rng.range(1, 2) {
        let bearing = rng.range(80, 118);
        // Entre la direction sortante et l'arrière.
        let angle = rng.range((bearing + 128) / 2, 126);
        organelles.extend(pair(organelle(
            OrganelleKind::Beater,
            bearing as u8,
            FULL_RADIUS,
            rng.range(48, 90) as u8,
            angle as u8,
        )));
    }
    let mut recipe = CellRecipe::new(rim, organelles.clone()).ok()?;

    // Chaque paire qui tient est gardée, les autres sont oubliées.
    for _ in 0..rng.range(1, 8) {
        let kind = if rng.chance(40) {
            OrganelleKind::Retort
        } else {
            OrganelleKind::Garner
        };
        let bearing = rng.range(8, 120) as u8;
        let depth = rng.range(90, 190) as u8;
        let size = rng.range(24, 52) as u8;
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

/// La même cellule, tous les organites d'une sorte mis à l'échelle (en pour mille), dans les
/// bornes du format. `None` s'ils ne tiennent plus.
pub fn resized(recipe: &CellRecipe, kind: OrganelleKind, permille: i32) -> Option<CellRecipe> {
    let mut organelles = recipe.organelles().to_vec();
    for o in organelles.iter_mut().filter(|o| o.kind == kind) {
        let size = i32::from(o.size) * permille / 1_000;
        o.size = size.clamp(SIZE_RANGE.0.into(), SIZE_RANGE.1.into()) as u8;
    }
    CellRecipe::new(*recipe.rim(), organelles).ok()
}

/// Ellipse d'allongement tiré, plus large d'un bout que de l'autre, puis ondulée.
fn half_rim(rng: &mut SplitMix64) -> [u8; HALF] {
    let girth = rng.range(GIRTH.0, GIRTH.1);
    let taper = rng.range(TAPER.0, TAPER.1);
    let lobes = rng.range(LOBES.0, LOBES.1);
    let relief = rng.range(RELIEF.0, RELIEF.1);
    let unit = i64::from(UNIT);
    let raw: [i64; HALF] = std::array::from_fn(|i| {
        let angle = (i * 65_536 / RIM_KNOTS) as i32;
        let (c, s) = (i64::from(cos(angle as u16)), i64::from(sin(angle as u16)));
        // Demi-largeur dans cette direction, pour une demi-longueur de 1.
        let wide = i64::from(girth) * (100 * unit + i64::from(taper) * c) / 10_000;
        let ellipse = wide * unit / ((wide * c / unit).pow(2) + s * s).isqrt().max(1);
        let wave = i64::from(relief) * i64::from(cos((angle * lobes) as u16));
        ellipse * (100 * unit + wave) / (100 * unit)
    });
    let peak = raw.iter().copied().max().unwrap_or(unit);
    let mut rim = raw.map(|r| (r * i64::from(FULL_RADIUS) / peak).max(MIN_RADIUS.into()) as u8);
    // Pas de pente trop forte, sans toucher au maximum.
    for i in 1..HALF {
        rim[i] = rim[i].max(rim[i - 1].saturating_sub(MAX_RADIUS_STEP));
    }
    for i in (1..HALF).rev() {
        rim[i - 1] = rim[i - 1].max(rim[i].saturating_sub(MAX_RADIUS_STEP));
    }
    rim
}
