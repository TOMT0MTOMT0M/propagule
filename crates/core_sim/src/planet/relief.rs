//! Du globe à un relief praticable à pied (spec 017, étape 0).
//!
//! L'altitude réelle n'est jamais recopiée : la condensation multiplie les pentes par 50. Elle
//! ne donne que les continents et la place des massifs, sous la forme d'une hauteur visée. Le
//! relief naît de l'équilibre entre une poussée vers cette hauteur, l'érosion par les cours
//! d'eau (loi de puissance, schéma implicite de Braun et Willett, 2013) et un angle de talus.

use super::flow::flood;
use super::grid::{
    around, blur, curve, disc, layered, limit_slopes, lower_envelope, noise, step_mm, CELLS,
    CELL_MM, COLUMNS, INNER, ROWS,
};
use super::places::{birth_cells, cell_of, raise_passages, row_latitude};
use super::shore::{distance_mm, lay_shore, lowest_mm, outline};
use crate::Rng;

/// Relief réel réduit, voir `godot/globe/tools/export_relief.gd`.
static GLOBE: &[u8] = include_bytes!("../../data/globe_relief.bin");
/// Montée de la mer en l'an 6200, en mètres : `SEA` de `godot/globe/tools/bake_globe.py`.
const SEA_RISE_M: i32 = 9;
/// Mers reliées à l'océan par un détroit plus fin qu'une case (centièmes de degré).
const SEAS: &[(i32, i32)] = &[
    (-3_000, 0),
    (3_500, 4_300),
    (1_800, 3_500),
    (3_800, 2_000),
    (1_950, 5_750),
    (5_100, 2_750),
    (-8_500, 6_000),
    (13_500, 4_000),
];
/// Mer intérieure rétrécie, la Caspienne : tout ce qui reste sous cette altitude.
const INNER_SEA: ((i32, i32), i32) = ((5_050, 4_200), -60);
/// Au sud de cette latitude l'Antarctique est noyé : la mer libre ferme le monde (règle 1).
const SOUTH_END: i32 = -8_000;
const SOUTH_SHAPE: u64 = 0x50_4F_4C_45;

/// Hauteur visée (m) selon l'altitude réelle lissée (m) : plaines presque plates, massifs qui
/// montent surtout en leur centre.
const HEIGHTS: &[(i32, i32)] = &[
    (0, 5),
    (150, 14),
    (400, 30),
    (800, 62),
    (1_500, 140),
    (2_500, 330),
    (4_000, 760),
    (5_500, 1_000),
];
/// Profondeur (m) selon la profondeur réelle (m).
const DEPTHS: &[(i32, i32)] = &[(0, 2), (200, 22), (3_000, 90), (6_000, 150), (11_000, 260)];

/// Montée admise par pas de 48 m (mm) pour l'ensemble d'un massif.
const FLANK: i32 = 13_500;

/// Entaille la plus profonde à la sortie d'une cuvette.
const DEEPEST_NOTCH_MM: i32 = 14_000;
const EROSION_STEPS: usize = 12;
/// Force du courant, en 1 024es, pour une case drainée.
const STREAM_POWER: i64 = 240;

/// Continents et mers, avant toute hauteur jouable.
pub struct Continents {
    pub land: Vec<bool>,
    /// Distance à la côte en millimètres, positive à terre, négative en mer.
    pub reach: Vec<i32>,
    /// Altitude réelle en mètres au-dessus de la mer nouvelle.
    pub real: Vec<i32>,
}

pub fn continents(rng: &mut Rng) -> Continents {
    let mut real: Vec<i32> = GLOBE
        .as_chunks::<2>()
        .0
        .iter()
        .map(|pair| i32::from(i16::from_le_bytes(*pair)) - SEA_RISE_M)
        .collect();
    assert_eq!(real.len(), CELLS);
    // Côte australe : la même pour toutes les graines, comme le reste des continents.
    let edge = layered(&mut Rng::new(SOUTH_SHAPE), &[(96, 60), (32, 40)]);
    for (cell, height) in real.iter_mut().enumerate() {
        let row = cell / COLUMNS;
        let south = row_latitude(row) < SOUTH_END + edge[cell] / 30;
        if south || row == 0 || row == ROWS - 1 {
            *height = (*height).min(-3_000);
        } else if *height > 0 {
            // La calotte s'abaisse vers cette nouvelle côte au lieu de finir en mur.
            let inland = (row_latitude(row) - SOUTH_END).clamp(50, 500);
            *height = *height * inland / 500;
        }
    }
    let mut land = vec![true; CELLS];
    for &(lon, lat) in SEAS {
        drown(&mut land, cell_of(lon, lat), |cell| real[cell] < 0);
    }
    let ((lon, lat), shore) = INNER_SEA;
    drown(&mut land, cell_of(lon, lat), |cell| real[cell] < shore);
    let mut field = outline(&real, &land);
    raise_passages(&mut field, rng);
    let land: Vec<bool> = field.iter().map(|&value| value > 0).collect();
    debug_assert!(super::flow::borders_are_sea(&land));
    let reach = distance_mm(&field);
    Continents { land, reach, real }
}

/// Met en mer toutes les cases basses reliées à `seed`.
fn drown(land: &mut [bool], seed: usize, low: impl Fn(usize) -> bool) {
    if !land[seed] || !low(seed) {
        return;
    }
    let mut open = vec![seed];
    land[seed] = false;
    while let Some(cell) = open.pop() {
        if !INNER.contains(&cell) {
            // Rangée du bord : seulement ses voisines d'est, d'ouest et de l'intérieur.
            let row = cell / COLUMNS;
            let column = cell % COLUMNS;
            let inward = if row == 0 { 1 } else { row - 1 };
            for next in [
                row * COLUMNS + (column + 1) % COLUMNS,
                row * COLUMNS + (column + COLUMNS - 1) % COLUMNS,
                inward * COLUMNS + column,
            ] {
                if land[next] && low(next) {
                    land[next] = false;
                    open.push(next);
                }
            }
            continue;
        }
        for next in around(cell) {
            if land[next] && low(next) {
                land[next] = false;
                open.push(next);
            }
        }
    }
}

/// Le relief en construction, en millimètres.
pub struct Relief {
    pub height: Vec<i32>,
    /// Matière tombée au pied des pentes.
    pub scree: Vec<i32>,
}

/// Relief érodé. `runoff` : part de pluie qui ruisselle sur chaque case, de 1 à 100.
pub fn sculpt(world: &Continents, runoff: &[i32], rng: &mut Rng) -> Relief {
    let land = &world.land;
    let target = wanted_height(world, rng);
    let talus = rock(&target, rng);
    let mut height: Vec<i32> = target
        .iter()
        .zip(land)
        .map(|(&target, &dry)| if dry { target / 2 } else { 0 })
        .collect();
    let ground: Vec<u32> = (0..CELLS as u32)
        .filter(|&cell| land[cell as usize])
        .collect();
    for _ in 0..EROSION_STEPS {
        erode(&mut height, &target, land, runoff);
        limit_slopes(&mut height, &ground, &talus);
    }
    limit_slopes(&mut height, &ground, &talus);
    level_places(&mut height, world);
    let scree = settle(&mut height, land, &talus);
    round_off(&mut height, land);
    lay_shore(&mut height, &world.reach, &open_sea(world));
    breach(&mut height, land);
    for (height, &reach) in height.iter_mut().zip(&world.reach) {
        if reach > 0 {
            *height = (*height).max(lowest_mm(reach)).max(20);
        }
    }
    Relief { height, scree }
}

/// Adoucit le sol autour des dix lieux. Ceux qui sont au ras de la mer sur la vraie carte le
/// restent : delta, lagon, rive.
fn level_places(height: &mut [i32], world: &Continents) {
    for center in birth_cells() {
        let shore = world.real[center] < 60;
        let middle = if shore {
            3_000
        } else {
            height[center].max(8_000)
        };
        for (cell, far) in disc(center, 5) {
            if world.land[cell] {
                height[cell] += (middle - height[cell]) * (30 - far) / 32;
            }
        }
        // Une butte au centre : on ne naît pas dans le lit d'une rivière.
        for (cell, far) in disc(center, 2) {
            height[cell] += 3_000 - far * 600;
        }
    }
}

/// Hauteur vers laquelle le sol est poussé : massifs du globe, collines et rides de la graine.
fn wanted_height(world: &Continents, rng: &mut Rng) -> Vec<i32> {
    let mut massif: Vec<i32> = world.real.iter().map(|&m| m.max(0)).collect();
    blur(&mut massif, 2);
    let mut broad: Vec<i32> = massif.iter().map(|&m| curve(HEIGHTS, m) * 1000).collect();
    // Le pied des massifs s'étale en contreforts, puis tout est raboté à 14° au plus depuis la
    // mer et les plaines : les versants raides viendront des vallées, pas des massifs.
    let mut foot: Vec<i32> = broad.iter().map(|&h| -h).collect();
    lower_envelope(&mut foot, 2 * FLANK);
    for (cell, height) in broad.iter_mut().enumerate() {
        *height = if world.land[cell] {
            (*height * 2 - foot[cell]) / 3
        } else {
            0
        };
    }
    // Les plus hauts massifs, larges, montent plus fort : ce sont eux qui portent les sommets.
    let mut high = broad.clone();
    lower_envelope(&mut high, FLANK * 4 / 3);
    lower_envelope(&mut broad, FLANK);
    for (cell, height) in broad.iter_mut().enumerate() {
        let part = (massif[cell] - 2_500).clamp(0, 1_500);
        *height += (high[cell] - *height) / 1_500 * part;
    }
    blur(&mut broad, 2);
    let hills = layered(rng, &[(32, 35), (16, 40), (8, 45), (4, 35)]);
    let ridges = layered(rng, &[(28, 35), (16, 35), (8, 30)]);
    let shore = noise(rng, 24);
    (0..CELLS)
        .map(|cell| {
            if !world.land[cell] {
                return 0;
            }
            let base = broad[cell];
            // Rides : hautes là où le bruit passe par zéro.
            let ridge = 4096 - (ridges[cell].abs() * 3).min(8192);
            let rough = 15_000 + (base * 11 / 20).min(160_000);
            let shape = base + (rough / 64) * (hills[cell] + ridge) / 64;
            // Rivage : les rides s'abaissent vers la mer, vite au droit des caps, lentement
            // derrière les plages.
            let reach = 250 + 900 * (shore[cell] + 2_048).clamp(0, 4_096) / 4_096;
            let near = (world.reach[cell] / (CELL_MM / 100)).min(reach);
            let fade = near * (2 * reach - near) / (reach * reach / 1024);
            1_500 + (i64::from(shape.max(0)) * i64::from(fade) / 1024) as i32
        })
        .collect()
}

/// Angle de talus : 19 à 33° selon la roche, jusqu'à 48° dans les barres dures des massifs.
fn rock(target: &[i32], rng: &mut Rng) -> Vec<i32> {
    let soft = layered(rng, &[(48, 45), (8, 50), (4, 45)]);
    let hard = layered(rng, &[(28, 70), (12, 30)]);
    (0..CELLS)
        .map(|cell| {
            let plain = 24_500 + soft[cell] * 6;
            let cliff = (hard[cell] - 900).clamp(0, 1_000) * 26;
            let high = (target[cell] / 1000 - 60).clamp(0, 120);
            plain.clamp(17_000, 31_000) + cliff * high / 120
        })
        .collect()
}

/// Un pas : poussée vers la hauteur visée, puis incision implicite de l'aval vers l'amont.
fn erode(height: &mut [i32], target: &[i32], land: &[bool], runoff: &[i32]) {
    let flow = flood(height, land);
    let water = flow.gather(|cell| runoff[cell]);
    for &cell in &flow.order {
        let cell = cell as usize;
        let below = flow.receiver[cell] as usize;
        let floor = if land[below] { height[below] } else { 0 };
        let diagonal = cell % COLUMNS != below % COLUMNS && cell / COLUMNS != below / COLUMNS;
        let mut power = STREAM_POWER * i64::from((water[cell] * 2).isqrt()) / 10;
        if diagonal {
            power = power * 181 / 256;
        }
        let pushed = i64::from(height[cell] + (target[cell] - height[cell]) / 5);
        let cut = (pushed * 1024 + power * i64::from(floor)) / (1024 + power);
        // Une cuvette se comble : l'eau repart toujours vers l'aval.
        height[cell] = (cut as i32).max(floor + 1);
    }
}

/// Fait glisser ce qui dépasse l'angle de repos, et garde l'épaisseur déposée.
fn settle(height: &mut [i32], land: &[bool], talus: &[i32]) -> Vec<i32> {
    let mut scree = vec![0i32; CELLS];
    for _ in 0..3 {
        let before = height.to_vec();
        for cell in INNER {
            if !land[cell] {
                continue;
            }
            // Repos des éboulis : 31°, plus haut dans les barres dures.
            let rest = 28_800.max(talus[cell] * 9 / 10);
            for (side, n) in around(cell).into_iter().enumerate() {
                let limit =
                    (i64::from(rest) * i64::from(step_mm(side)) / i64::from(CELL_MM)) as i32;
                let slide = (before[cell] - before[n] - limit) / 8;
                if slide > 0 && land[n] {
                    height[cell] -= slide;
                    height[n] += slide;
                    scree[n] += slide;
                }
            }
        }
    }
    scree
}

/// Adoucit crêtes et ruptures de pente, sans toucher à la côte.
fn round_off(height: &mut [i32], land: &[bool]) {
    let before = height.to_vec();
    for cell in INNER {
        let sides = around(cell);
        if land[cell] && sides.iter().all(|&n| land[n]) {
            let mean =
                (before[sides[0]] + before[sides[1]] + before[sides[2]] + before[sides[3]]) / 4;
            height[cell] = (before[cell] + (mean - before[cell]) / 3).max(1_000);
        }
    }
}

/// Entaille la sortie des cuvettes au lieu de les remplir, pour ne pas noyer les cols. Les lacs
/// sont creusés ensuite, là où il pleut.
fn breach(height: &mut [i32], land: &[bool]) {
    let flow = flood(height, land);
    for &cell in flow.order.iter().rev() {
        let cell = cell as usize;
        let below = flow.receiver[cell] as usize;
        if land[below] && height[below] > height[cell] {
            height[below] = height[cell].max(height[below] - DEEPEST_NOTCH_MM);
        }
    }
}

/// Profondeur du large, en millimètres : la profondeur réelle condensée.
fn open_sea(world: &Continents) -> Vec<i32> {
    let mut deep: Vec<i32> = world
        .real
        .iter()
        .map(|&m| curve(DEPTHS, (-m).max(0)) * 1000)
        .collect();
    blur(&mut deep, 2);
    deep
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::planet::on_passage;

    #[test]
    fn continents_are_the_same_for_every_seed() {
        let (one, two) = (continents(&mut Rng::new(1)), continents(&mut Rng::new(2)));
        assert_eq!(one.real, two.real);
        let differ: Vec<usize> = (0..CELLS)
            .filter(|&cell| one.land[cell] != two.land[cell])
            .collect();
        assert!(!differ.is_empty(), "passages follow the seed");
        assert!(differ.into_iter().all(on_passage));
    }
}
