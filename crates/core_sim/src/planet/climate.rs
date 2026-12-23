//! Température, eau et lumière de chaque case (règle 6 de la spec 017).
//!
//! Tout vient de la vraie Terre : latitude, altitude réelle avant condensation, distance à la mer
//! et vents dominants. Le climat est donc le même pour toutes les graines.

use super::grid::{blur, column_gap, curve, disc, layered, lower_envelope, CELLS, COLUMNS, ROWS};
use super::places::{cell_of, row_latitude};
use super::relief::Continents;
use crate::Rng;

/// Température annuelle au niveau de la mer (dixièmes de °C) selon la latitude (centièmes de
/// degré, nord positif). Un peu plus chaud qu'en l'an 2000 : la mer a monté de 9 m.
const WARMTH: &[(i32, i32)] = &[
    (-9_000, -340),
    (-8_000, -260),
    (-7_000, -130),
    (-6_000, -5),
    (-5_000, 70),
    (-4_000, 130),
    (-3_000, 195),
    (-2_000, 245),
    (-1_000, 270),
    (1_000, 280),
    (2_000, 270),
    (3_000, 215),
    (4_000, 150),
    (5_000, 85),
    (6_000, 15),
    (7_000, -75),
    (8_000, -160),
    (9_000, -200),
];
/// Glace revenue autour de l'Atlantique nord, comme sur le globe (`ICE` de `bake_globe.py`) :
/// longitude, latitude (centièmes de degré), rayon en cases, froid en dixièmes de °C.
const RETURNED_ICE: &[(i32, i32, i32, i32)] = &[
    (800, 6_130, 18, 40),
    (1_350, 6_500, 16, 60),
    (1_850, 6_800, 17, 60),
    (-480, 5_720, 9, 60),
    (-1_850, 6_460, 13, 55),
];
/// Deux lieux plus doux que leur altitude : longitude, latitude (centièmes de degré), rayon en
/// cases, chaleur en dixièmes de °C.
const MILD_PLACES: &[(i32, i32, i32, i32)] = &[
    (830, 6_160, 12, 98),     // La Mare de Fonte : la glace y fond
    (-1_820, 6_610, 10, 110), // Les Cheminées : chaleur de la dorsale
];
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

/// Ce que quatre vents moyens ne voient pas : courants froids et vents secs (négatif), moussons
/// et courants chauds (positif). Longitude, latitude (centièmes de degré), rayon en cases, écart
/// au centre en millièmes.
const REGIONS: &[(i32, i32, i32, i32)] = &[
    (4_700, 600, 46, -620),     // Corne de l'Afrique
    (3_600, -400, 26, -330),    // Afrique de l'Est
    (900, 3_850, 52, -330),     // Bassin méditerranéen
    (-660, 3_770, 16, -120),    // Collines Rouges
    (2_100, 0, 40, 330),        // Bassin du Congo
    (11_500, 6_000, 60, 170),   // Sibérie
    (4_950, 4_000, 16, -300),   // Rive ouest de la Caspienne
    (4_800, 2_300, 52, -260),   // Arabie
    (1_900, -2_400, 40, -260),  // Kalahari, Namib
    (-7_000, -2_200, 24, -330), // Atacama
    (-6_800, -4_500, 26, -330), // Patagonie
    (-11_300, 3_300, 36, -270), // Sonora, Mojave
    (8_500, 4_000, 60, -240),   // Taklamakan
    (10_500, 4_300, 44, -230),  // Gobi
    (6_000, 4_000, 44, -240),   // Karakoum
    (6_800, 2_700, 36, -200),   // Thar, Baloutchistan
    (13_000, -2_500, 62, -190), // Australie centrale
    (-4_000, -900, 24, -330),   // Nordeste
    (11_300, 2_700, 48, 300),   // Chine du Sud
    (12_800, 3_600, 30, 200),   // Corée
    (9_700, 2_100, 44, 330),    // Birmanie, Bengale
    (-8_500, 3_300, 48, 300),   // Sud-est des États-Unis
    (-5_100, -2_600, 34, 250),  // Brésil du Sud
];
const CLIMATE_SHAPE: u64 = 0x434C_494D;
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

pub fn weather(world: &Continents) -> Weather {
    let mut real: Vec<i32> = world
        .real
        .iter()
        .zip(&world.land)
        .map(|(&metres, &dry)| if dry { metres.max(0) } else { 0 })
        .collect();
    blur(&mut real, 1);
    let mut temperature: Vec<i32> = (0..CELLS)
        .map(|cell| curve(WARMTH, row_latitude(cell / COLUMNS)) - real[cell] * 65 / 1000)
        .collect();
    for &(lon, lat, radius, cold) in RETURNED_ICE {
        swell(&mut temperature, (lon, lat), radius, -cold);
    }
    for &(lon, lat, radius, heat) in MILD_PLACES {
        swell(&mut temperature, (lon, lat), radius, heat);
    }
    // Ondulation fixe des climats : sans elle, les limites suivraient les parallèles.
    let sway = layered(&mut Rng::new(CLIMATE_SHAPE), &[(192, 50), (84, 50)]);
    for (value, sway) in temperature.iter_mut().zip(&sway) {
        *value += sway * 45 / 4_096;
    }
    ease(&mut temperature, TEMPERATURE_STEP);
    let mut water = moisture(world, &real, &temperature);
    for &(lon, lat, radius, change) in REGIONS {
        swell(&mut water, (lon, lat), radius, change);
    }
    for value in &mut water {
        *value = (*value).clamp(0, 1_000);
    }
    blur(&mut water, 5);
    ease(&mut water, WATER_STEP);
    Weather { temperature, water }
}

/// Ajoute `change` au centre d'une région, et de moins en moins jusqu'à son bord.
fn swell(values: &mut [i32], (lon, lat): (i32, i32), radius: i32, change: i32) {
    let whole = radius * radius;
    for (cell, far) in disc(cell_of(lon, lat), radius) {
        values[cell] += change * (whole - far) / whole;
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
fn moisture(world: &Continents, real: &[i32], temperature: &[i32]) -> Vec<i32> {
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
            let latitude = row_latitude(cell / COLUMNS);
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

/// Régions volcaniques réelles : longitude, latitude (centièmes de degré), rayon en cases.
pub const VOLCANOES: &[(i32, i32, i32)] = &[
    (-1_850, 6_520, 9),   // Islande
    (16_000, 5_600, 10),  // Kamtchatka
    (13_860, 3_640, 7),   // Fuji, Honshu
    (13_090, 3_250, 5),   // Kyushu
    (11_250, -790, 8),    // Java
    (10_050, -80, 6),     // Sumatra
    (12_360, 1_330, 6),   // Luçon
    (3_680, -270, 9),     // Kilimandjaro
    (2_930, -140, 7),     // Virunga
    (4_050, 1_270, 9),    // Afar
    (920, 420, 6),        // Cameroun
    (1_750, 2_000, 8),    // Tibesti
    (1_480, 3_780, 5),    // Etna
    (-15_550, 1_960, 5),  // Hawaï
    (-11_060, 4_440, 10), // Yellowstone
    (-12_170, 4_520, 8),  // Cascades
    (-9_870, 1_910, 9),   // Mexique
    (-8_650, 1_240, 7),   // Nicaragua
    (-7_830, -70, 8),     // Équateur
    (-6_880, -1_900, 10), // Andes centrales
    (-7_150, -3_900, 9),  // Chili
    (17_570, -3_900, 6),  // Nouvelle-Zélande
    (15_000, -600, 6),    // Nouvelle-Bretagne
    (4_430, 3_970, 8),    // Ararat
];

/// Grands deltas affaissés, comme sur le globe (`DELTAS` de `bake_globe.py`) : longitude, latitude
/// (centièmes de degré), rayon en cases.
pub const DELTAS: &[(i32, i32, i32)] = &[
    (-9_080, 3_020, 9), // Mississippi
    (8_950, 2_330, 8),  // Gange
    (10_580, 1_030, 6), // Mékong
    (10_050, 1_450, 5), // Chao Phraya
    (3_100, 3_080, 6),  // Nil
    (600, 510, 6),      // Niger
    (9_530, 1_680, 6),  // Irrawaddy
    (-5_050, -80, 7),   // Amazone
    (-6_120, 880, 6),   // Orénoque
    (4_780, 3_110, 6),  // Tigre et Euphrate
];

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
