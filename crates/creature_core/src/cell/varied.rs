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

/// Plans de corps franchement différents, à lire de loin (spec 021, règle 4).
#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord)]
pub enum BodyPlan {
    Disc,
    Rod,
    Spindle,
    /// Tête ronde et queue.
    Drop,
    /// Plus large que longue, creusée devant ou derrière.
    Crescent,
    /// Deux bouts ronds, une taille.
    Dumbbell,
    Trefoil,
    /// Cinq ou six lobes.
    Star,
}

impl BodyPlan {
    pub const ALL: [Self; 8] = [
        Self::Disc,
        Self::Rod,
        Self::Spindle,
        Self::Drop,
        Self::Crescent,
        Self::Dumbbell,
        Self::Trefoil,
        Self::Star,
    ];

    /// Rayons d'une moitié, d'un bout à l'autre, en pour cent. Le bout qui est devant est tiré.
    fn half(self, rng: &mut SplitMix64) -> [i32; HALF] {
        let mut half = match self {
            Self::Disc => [100; HALF],
            Self::Rod => [
                100, 97, 88, 72, 57, 48, 43, 41, 40, 41, 43, 48, 57, 72, 88, 97, 100,
            ],
            Self::Spindle => [
                100, 81, 63, 51, 45, 42, 40, 39, 39, 39, 40, 42, 45, 51, 63, 81, 100,
            ],
            Self::Drop => [
                100, 82, 65, 54, 49, 48, 49, 51, 53, 55, 56, 57, 58, 58, 58, 58, 58,
            ],
            Self::Crescent => [
                36, 42, 56, 74, 90, 99, 100, 97, 91, 84, 77, 71, 66, 62, 60, 58, 58,
            ],
            Self::Dumbbell => [
                97, 98, 97, 92, 84, 70, 53, 40, 36, 40, 53, 70, 84, 92, 97, 98, 97,
            ],
            Self::Trefoil => lobed(3, rng.range(24, 31)),
            Self::Star => lobed(rng.range(5, 6), rng.range(14, 18)),
        };
        if rng.chance(50) {
            half.reverse();
        }
        half
    }
}

/// Lobes réguliers, creusés de deux fois `relief` pour cent.
fn lobed(lobes: i32, relief: i32) -> [i32; HALF] {
    std::array::from_fn(|i| {
        let angle = (i * 65_536 / RIM_KNOTS) as i32 * lobes;
        100 - relief + relief * cos(angle as u16) / UNIT
    })
}

/// Creux du plan, en pour cent, puis largeur et effilement tirés autour de lui.
const HOLLOW: (i32, i32) = (85, 110);
const LEAN: (i32, i32) = (-10, 10);

/// Cellule valide de ce plan, tirée d'une graine. Ne pas changer : les mares en dépendent.
pub fn planned_cell(plan: BodyPlan, seed: u64) -> CellRecipe {
    let mut rng = SplitMix64::new(seed);
    loop {
        let half = planned_half(plan, &mut rng);
        if let Some(recipe) = attempt(&mut rng, half, 50) {
            return recipe;
        }
    }
}

fn planned_half(plan: BodyPlan, rng: &mut SplitMix64) -> [u8; HALF] {
    let half = plan.half(rng);
    let hollow = rng.range(HOLLOW.0, HOLLOW.1);
    let (wide, taper) = (rng.range(LEAN.0, LEAN.1), rng.range(LEAN.0, LEAN.1));
    let unit = i64::from(UNIT);
    settled(std::array::from_fn(|i| {
        let angle = (i * 65_536 / RIM_KNOTS) as u16;
        let (c, s) = (i64::from(cos(angle)), i64::from(sin(angle)));
        let radius = i64::from(100 * 100 - (100 - half[i]) * hollow);
        let lean = 100 * unit + i64::from(wide) * s * s / unit + i64::from(taper) * c;
        radius * lean / 1_000_000
    }))
}

/// Cellule valide tirée d'une graine. Ne pas changer : les mares des parties en dépendent.
pub fn varied_cell(seed: u64) -> CellRecipe {
    let mut rng = SplitMix64::new(seed);
    // Un tirage refusé (organites qui se chevauchent) est recommencé.
    loop {
        let half = half_rim(&mut rng);
        if let Some(recipe) = attempt(&mut rng, half, 75) {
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

/// `fill` : taille des organites du milieu, au plus, en pour cent de la demi-largeur la plus fine.
/// L'affichage les déplace un peu d'un individu à l'autre.
fn attempt(rng: &mut SplitMix64, half: [u8; HALF], fill: i32) -> Option<CellRecipe> {
    let rim = mirrored_rim(half);
    // Un organite ne dépasse pas du flanc d'un corps étroit.
    let narrow = i32::from(half.iter().copied().min().unwrap_or(MIN_RADIUS));
    let mut size = |low: i32, high: i32| rng.range(low, high).min(narrow * fill / 100) as u8;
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
    settled(raw)
}

/// Rayons mis dans les bornes du format : le plus grand à [`FULL_RADIUS`], pentes adoucies.
fn settled(raw: [i64; HALF]) -> [u8; HALF] {
    let peak = raw.iter().copied().max().unwrap_or(1).max(1);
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
