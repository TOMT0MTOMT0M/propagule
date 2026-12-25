//! Température, eau et lumière de chaque case (règle 6 de la spec 017).
//!
//! Tout vient de causes : latitude, altitude naturelle avant condensation, vents dominants, façade
//! du continent (courants froids ou chauds, mousson) et distance à la mer.

use super::grid::{
    blur, column_gap, curve, layered, lower_envelope, CELLS, CELL_MM, COLUMNS, ROWS,
};
use super::places::row_latitude;
use super::relief::Continents;
use crate::Rng;

/// Température annuelle au niveau de la mer (dixièmes de °C) selon la latitude (centièmes de
/// degré), la même au nord et au sud. Un peu plus chaud qu'aujourd'hui.
const WARMTH: &[(i32, i32)] = &[
    (0, 280),
    (1_000, 276),
    (2_000, 260),
    (3_000, 208),
    (4_000, 144),
    (5_000, 80),
    (6_000, 6),
    (7_000, -88),
    (8_000, -175),
    (9_000, -215),
];
/// Un pôle entouré de terres se refroidit, un pôle en pleine mer reste plus doux : écart (dixièmes
/// de °C) selon la part de terre au-delà de 55° (millièmes).
const POLAR: &[(i32, i32)] = &[(40, 34), (220, 0), (420, -34), (600, -50)];
/// Écart le plus fort entre la latitude d'un lieu et celle de son climat, en centièmes de degré :
/// les vents et les courants font onduler les ceintures.
const BELT_SWAY: i32 = 2_700;
/// Pluie de plus ou de moins d'une région à l'autre, en millièmes.
const RAIN_SWAY: i32 = 170;
/// Pluie permise par la circulation des vents (centièmes) selon la latitude : pluies de
/// l'équateur, air sec des tropiques, dépressions des latitudes moyennes.
const RAIN_BELT: &[(i32, i32)] = &[
    (-9_000, 60),
    (-7_000, 80),
    (-5_500, 105),
    (-4_000, 90),
    (-3_000, 62),
    (-2_200, 55),
    (-1_200, 95),
    (-500, 125),
    (500, 125),
    (1_200, 95),
    (2_000, 52),
    (2_700, 48),
    (3_500, 72),
    (4_500, 95),
    (5_500, 110),
    (7_000, 90),
    (9_000, 60),
];
/// Part de l'air venue de l'ouest, de l'est, du nord et du sud (centièmes) selon la latitude.
const WINDS: &[(i32, [i32; 4])] = &[
    (-6_000, [60, 10, 20, 10]),
    (-4_000, [55, 20, 20, 5]),
    (-2_500, [10, 60, 25, 5]),
    (0, [10, 50, 20, 20]),
    (2_500, [10, 35, 5, 50]),
    (4_000, [50, 15, 5, 30]),
    (6_000, [55, 10, 10, 25]),
    (8_000, [30, 30, 20, 20]),
];
/// Eau demandée par la chaleur (centièmes) selon la température : l'eau rare suffit au froid.
const THIRST: &[(i32, i32)] = &[(-150, 48), (0, 58), (100, 76), (200, 100), (280, 118)];

/// Ce que quatre vents moyens ne voient pas, en millièmes d'eau selon la latitude, nord ou sud.
/// Façade ouest : le courant froid des tropiques l'assèche, le vent d'ouest l'arrose plus haut.
const WEST_SHORE: &[(i32, i32)] = &[
    (500, 0),
    (1_400, -260),
    (2_300, -400),
    (3_200, -270),
    (4_000, 0),
    (5_000, 90),
    (6_500, 60),
];
/// Façade est : courant chaud et mousson.
const EAST_SHORE: &[(i32, i32)] = &[
    (0, 60),
    (1_000, 170),
    (2_200, 290),
    (3_300, 210),
    (4_500, 60),
    (6_000, 0),
];
/// Cœur des continents, loin de toute mer. Près de l'équateur, la forêt y garde sa pluie.
const HEARTLAND: &[(i32, i32)] = &[
    (0, 260),
    (600, 200),
    (1_300, -80),
    (2_500, -190),
    (4_500, -190),
    (6_000, -60),
];
/// Écart de température (dixièmes de °C) sur les mêmes façades et au cœur des terres.
const WEST_WARMTH: &[(i32, i32)] = &[
    (1_000, 0),
    (2_200, -28),
    (3_300, -12),
    (4_500, 18),
    (6_000, 38),
    (7_500, 10),
];
const EAST_WARMTH: &[(i32, i32)] = &[(3_000, 0), (4_500, -14), (6_000, -24), (7_500, 0)];
const HEART_WARMTH: &[(i32, i32)] = &[
    (1_500, 8),
    (2_800, 6),
    (4_000, -14),
    (6_000, -42),
    (8_000, -20),
];
/// Portée d'une façade vers l'intérieur, et mer qu'il faut au large pour qu'elle joue (cases).
const SHORE_REACH: i32 = 62;
const SHORE_FETCH: i32 = 50;
/// Recyclage de la pluie par la forêt équatoriale : l'air s'y vide plus lentement (centièmes).
const RECYCLING: &[(i32, i32)] = &[(-1_300, 100), (-700, 350), (700, 350), (1_200, 100)];

/// Écart le plus fort entre cases voisines : un climat change en marchant, jamais d'un pas à
/// l'autre. C'est ce qui sépare le désert de la taïga (règle 9).
const TEMPERATURE_STEP: i32 = 10;
const WATER_STEP: i32 = 35;

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Weather {
    /// Dixièmes de degré Celsius.
    pub temperature: Vec<i32>,
    /// Eau disponible, en millièmes : 0 sec, 1 000 détrempé.
    pub water: Vec<i32>,
}

pub fn weather(world: &Continents, rng: &mut Rng) -> Weather {
    let mut real: Vec<i32> = world
        .real
        .iter()
        .zip(&world.land)
        .map(|(&metres, &dry)| if dry { metres.max(0) } else { 0 })
        .collect();
    blur(&mut real, 1);
    let sides = facades(world);
    // Sans cette ondulation, les climats suivraient les parallèles.
    let sway = layered(rng, &[(224, 45), (112, 55), (56, 25)]);
    let belt: Vec<i32> = (0..CELLS)
        .map(|cell| row_latitude(cell / COLUMNS) + sway[cell] * BELT_SWAY / 4_096)
        .map(|latitude| latitude.clamp(-9_000, 9_000))
        .collect();
    let poles = polar_warmth(world);
    let influence = |cell: usize, tables: [&[(i32, i32)]; 3]| -> i32 {
        let latitude = belt[cell].abs();
        (0..3)
            .map(|k| curve(tables[k], latitude) * sides[k][cell])
            .sum::<i32>()
            / 1_024
    };
    let mut temperature: Vec<i32> = (0..CELLS)
        .map(|cell| {
            let latitude = belt[cell];
            let pole = poles[usize::from(latitude < 0)] * (latitude.abs() - 4_500).clamp(0, 2_000);
            let level = curve(WARMTH, latitude.abs()) + pole / 2_000 - real[cell] * 65 / 1000;
            level + influence(cell, [WEST_WARMTH, EAST_WARMTH, HEART_WARMTH])
        })
        .collect();
    ease(&mut temperature, TEMPERATURE_STEP);
    let mut water = moisture(world, &real, &temperature, &belt);
    let spells = layered(rng, &[(112, 60), (48, 50)]);
    for (cell, value) in water.iter_mut().enumerate() {
        *value += influence(cell, [WEST_SHORE, EAST_SHORE, HEARTLAND]);
        *value += spells[cell] * RAIN_SWAY / 4_096;
        *value = (*value).clamp(0, 1_000);
    }
    blur(&mut water, 5);
    ease(&mut water, WATER_STEP);
    Weather { temperature, water }
}

/// Écart de température des deux pôles, nord puis sud, selon les terres qui les entourent.
fn polar_warmth(world: &Continents) -> [i32; 2] {
    let rows = ROWS * 35 / 180;
    let share = |cells: std::ops::Range<usize>| {
        let land = world.land[cells].iter().filter(|&&dry| dry).count();
        curve(POLAR, (land * 1_000 / (rows * COLUMNS)) as i32)
    };
    [
        share(0..rows * COLUMNS),
        share(CELLS - rows * COLUMNS..CELLS),
    ]
}

/// Part de façade ouest, de façade est et de cœur de continent en chaque case (0 à 1 024). Une
/// façade joue d'autant plus que la mer est large devant elle, et s'efface vers l'intérieur.
fn facades(world: &Continents) -> [Vec<i32>; 3] {
    let mut out: [Vec<i32>; 3] = std::array::from_fn(|_| vec![0; CELLS]);
    for start in (0..CELLS).step_by(COLUMNS) {
        let mut air = [0i32; 2];
        for step in 0..2 * COLUMNS {
            let x = step % COLUMNS;
            for (side, column) in [x, COLUMNS - 1 - x].into_iter().enumerate() {
                let cell = start + column;
                let toward = if world.land[cell] { 0 } else { 16_384 };
                let pace = if world.land[cell] {
                    SHORE_REACH
                } else {
                    SHORE_FETCH
                };
                air[side] += (toward - air[side]) / pace;
                out[side][cell] = air[side] / 16;
            }
        }
    }
    // Étalé du nord au sud : une façade ne change pas d'une rangée à l'autre.
    blur(&mut out[0], 9);
    blur(&mut out[1], 9);
    for cell in 0..CELLS {
        let (west, east) = (out[0][cell], out[1][cell]);
        let inland = (world.reach[cell] / CELL_MM - 14).clamp(0, 70) * 1_024 / 70;
        out[2][cell] = inland;
        // Une île ou une péninsule étroite a la mer des deux côtés : elle n'est ni l'une ni l'autre.
        out[0][cell] = (west - east / 2).max(0) * 3 / 2;
        out[1][cell] = (east - west / 2).max(0) * 3 / 2;
    }
    out
}

/// La planète entière un peu plus chaude ou plus humide.
pub fn shift(weather: &mut Weather, warmer: i32, wetter: i32) {
    weather.temperature.iter_mut().for_each(|t| *t += warmer);
    for water in &mut weather.water {
        *water = (*water + wetter).clamp(0, 1_000);
    }
}

/// Ramène l'écart entre voisines à `step` : moyenne des deux enveloppes, sans parti pris.
fn ease(values: &mut [i32], step: i32) {
    let mut above: Vec<i32> = values.iter().map(|&v| -v).collect();
    lower_envelope(values, step);
    lower_envelope(&mut above, step);
    for (low, high) in values.iter_mut().zip(&above) {
        *low = (*low - high) / 2;
    }
}

/// Air qui se charge sur la mer et se vide sur les terres, surtout en montant : l'ombre des
/// reliefs vient de là. Quatre vents, mêlés selon la latitude.
fn moisture(world: &Continents, real: &[i32], temperature: &[i32], belt: &[i32]) -> Vec<i32> {
    let carry = |air: i32, from: usize, to: usize, loss: i32| -> i32 {
        if !world.land[to] {
            let full = (700 + temperature[to] * 3 / 2).clamp(300, 1_000);
            return air + (full - air) / 8;
        }
        let climb = (real[to] - real[from]).max(0);
        (air - air / loss - air * climb.min(2_000) / 6_500).max(0)
    };
    let mut winds: [Vec<i32>; 4] = std::array::from_fn(|_| vec![0; CELLS]);
    for row in 0..ROWS {
        let start = row * COLUMNS;
        let keep = curve(RECYCLING, row_latitude(row));
        let (mut west, mut east) = (500, 500);
        // Deux tours : le premier ne sert qu'à charger l'air avant la couture.
        for step in 0..2 * COLUMNS {
            let x = step % COLUMNS;
            let (to, from) = (start + x, start + (x + COLUMNS - 1) % COLUMNS);
            west = carry(west, from, to, 130 * keep / 100);
            winds[0][to] = west;
            let x = COLUMNS - 1 - x;
            let (to, from) = (start + x, start + (x + 1) % COLUMNS);
            east = carry(east, from, to, 95 * keep / 100);
            winds[1][to] = east;
        }
    }
    for column in 0..COLUMNS {
        let (mut north, mut south) = (300, 300);
        for step in 1..ROWS {
            let to = step * COLUMNS + column;
            north = carry(north, to - COLUMNS, to, 60);
            winds[2][to] = north;
            let to = (ROWS - 1 - step) * COLUMNS + column;
            south = carry(south, to + COLUMNS, to, 75);
            winds[3][to] = south;
        }
    }
    (0..CELLS)
        .map(|cell| {
            let latitude = belt[cell];
            let mix = wind_mix(latitude);
            let air: i32 = (0..4)
                .map(|side| winds[side][cell] * mix[side])
                .sum::<i32>()
                / 100;
            let rain = air * curve(RAIN_BELT, latitude) / 100;
            (rain * 100 / curve(THIRST, temperature[cell])).clamp(0, 1_000)
        })
        .collect()
}

fn wind_mix(latitude: i32) -> [i32; 4] {
    std::array::from_fn(|side| {
        let points: [(i32, i32); 8] = std::array::from_fn(|i| (WINDS[i].0, WINDS[i].1[side]));
        curve(&points, latitude)
    })
}

/// Lumière de surface, de 0 à 100 : hauteur du soleil, puis nuages des climats humides.
pub fn surface_light(row: usize, water: i32) -> i32 {
    const SUN: &[(i32, i32)] = &[
        (0, 98),
        (2_300, 100),
        (4_000, 88),
        (6_000, 66),
        (7_500, 48),
        (9_000, 38),
    ];
    curve(SUN, row_latitude(row).abs()) - water * 22 / 1_000
}

/// Une case est-elle dans une de ces régions ? `bump` déforme le bord (−4 096 à 4 096).
pub fn in_region(cell: usize, bump: i32, centers: &[(usize, i32)]) -> bool {
    centers.iter().any(|&(center, radius)| {
        let dx = column_gap(center % COLUMNS, cell % COLUMNS);
        let dy = (cell / COLUMNS) as i32 - (center / COLUMNS) as i32;
        let reach = radius * 100 + radius * 75 * bump / 4_096;
        dx.abs().max(dy.abs()) < 40 && (dx * dx + dy * dy) * 10_000 <= reach * reach
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn winds_always_add_up_and_the_equator_is_warmer() {
        assert!(WINDS.iter().all(|row| row.1.iter().sum::<i32>() == 100));
        for latitude in (-9_000..=9_000).step_by(250) {
            // Entre deux lignes de la table, chaque part est arrondie à l'unité.
            let whole: i32 = wind_mix(latitude).iter().sum();
            assert!((97..=103).contains(&whole), "{latitude}: {whole}");
        }
        assert!(curve(WARMTH, 0) > curve(WARMTH, 4_500));
    }
}
