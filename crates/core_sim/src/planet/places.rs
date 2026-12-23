//! Correspondance entre le globe et le monde, dix lieux et passages entre les terres.

use super::grid::{CELL_MM, COLUMNS, DIAGONAL_MM, ROWS};
use super::shore::{fill_small_seas, islet, islet_edges};
use super::{DEPTH_MM, WIDTH_MM};
use crate::sites::SITE_KEYS;
use crate::{Rng, Vec2};

/// Point du globe, en millionièmes de degré : longitude vers l'est, latitude vers le nord.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct LonLat {
    pub lon: i32,
    pub lat: i32,
}

const TURN: i64 = 360_000_000;

/// Point du monde d'un point du globe (règle 2 : la seule fonction qui fait ce passage).
pub fn world_from_globe(at: LonLat) -> Vec2 {
    let east = (i64::from(at.lon) + TURN / 2).rem_euclid(TURN);
    let south = TURN / 4 - i64::from(at.lat).clamp(-TURN / 4, TURN / 4);
    Vec2 {
        x: (east * i64::from(WIDTH_MM) / TURN) as i32,
        y: (south * i64::from(DEPTH_MM) / (TURN / 2)) as i32,
    }
}

/// L'inverse de [`world_from_globe`], à un millimètre près.
pub fn globe_from_world(at: Vec2) -> LonLat {
    let round = |value: i64, whole: i64, turn: i64| (value * turn + whole / 2) / whole;
    let east = round(
        i64::from(at.x.rem_euclid(WIDTH_MM)),
        i64::from(WIDTH_MM),
        TURN,
    );
    let south = round(
        i64::from(at.y.clamp(0, DEPTH_MM)),
        i64::from(DEPTH_MM),
        TURN / 2,
    );
    LonLat {
        lon: (east - TURN / 2) as i32,
        lat: (TURN / 4 - south) as i32,
    }
}

/// Positions des lieux, dans l'ordre de [`SITE_KEYS`] : celles de `godot/globe/sites.gd`, et
/// celle du lieu caché. En centièmes de degré.
const PLACES: [(i32, i32); 10] = [
    (12_100, 3_100),
    (830, 6_160),
    (-660, 3_770),
    (-1_820, 6_610),
    (16_190, -7_740),
    (-9_100, 3_040),
    (5_230, 2_400),
    (4_990, 4_040),
    (2_920, -200),
    (-9_350, 5_230),
];

/// Les dix lieux de naissance : clé et position dans le monde.
pub fn birthplaces() -> [(&'static str, Vec2); 10] {
    std::array::from_fn(|i| {
        let (lon, lat) = PLACES[i];
        (SITE_KEYS[i], world_from_globe(hundredths(lon, lat)))
    })
}

fn hundredths(lon: i32, lat: i32) -> LonLat {
    LonLat {
        lon: lon * 10_000,
        lat: lat * 10_000,
    }
}

/// Case qui contient un point du monde.
pub fn cell_at(at: Vec2) -> usize {
    let column = (at.x.rem_euclid(WIDTH_MM) / CELL_MM) as usize;
    let row = (at.y.clamp(0, DEPTH_MM - 1) / CELL_MM) as usize;
    row * COLUMNS + column
}

/// Centre d'une case.
pub fn center_of(cell: usize) -> Vec2 {
    Vec2 {
        x: (cell % COLUMNS) as i32 * CELL_MM + CELL_MM / 2,
        y: (cell / COLUMNS) as i32 * CELL_MM + CELL_MM / 2,
    }
}

/// Latitude du centre d'une rangée, en centièmes de degré.
pub fn row_latitude(row: usize) -> i32 {
    9_000 - (2 * row as i32 + 1) * 9_000 / ROWS as i32
}

/// Case d'un point du globe donné en centièmes de degré.
pub fn cell_of(lon: i32, lat: i32) -> usize {
    cell_at(world_from_globe(hundredths(lon, lat)))
}

/// Passages de la règle 4, en centièmes de degré : chapelets d'îlots posés là où la vraie carte
/// coupe. Ils suivent les îles et les seuils réels.
const PASSAGES: &[&[(i32, i32)]] = &[
    // Béring, par les Diomède.
    &[(-16_750, 6_560), (-16_895, 6_577), (-17_050, 6_620)],
    // Norvège, Shetland, Féroé, Islande ; puis Shetland, Orcades, Écosse.
    &[
        (560, 6_120),
        (-120, 6_040),
        (-700, 6_210),
        (-1_440, 6_480),
        (-1_600, 6_490),
    ],
    &[(-120, 6_040), (-300, 5_900), (-400, 5_820)],
    // Islande, Groenland, terre de Baffin, Labrador.
    &[(-2_250, 6_600), (-2_600, 6_720), (-3_250, 6_830)],
    &[(-5_250, 6_680), (-5_700, 6_660), (-6_250, 6_650)],
    &[(-6_600, 6_250), (-6_480, 6_090), (-6_500, 5_980)],
    // Danemark et Suède, Pas-de-Calais.
    &[(930, 5_600), (1_060, 5_540), (1_200, 5_550), (1_390, 5_580)],
    &[(80, 5_120), (210, 5_050)],
    // Gibraltar, Suez.
    &[(-540, 3_640), (-540, 3_540)],
    &[(3_160, 3_000), (3_310, 3_010)],
    // Drake : Terre de Feu, îlots, Shetland du Sud, péninsule Antarctique.
    &[
        (-6_720, -5_480),
        (-6_450, -5_720),
        (-6_260, -5_950),
        (-5_950, -6_210),
        (-5_800, -6_360),
    ],
    // Malaisie, Sumatra, Java, petites îles de la Sonde, Timor, Australie.
    &[(10_200, 270), (10_130, 150)],
    &[(10_530, -560), (10_640, -640)],
    &[
        (11_400, -790),
        (11_600, -850),
        (11_830, -860),
        (12_050, -860),
        (12_330, -850),
        (12_480, -920),
        (12_680, -870),
        (12_880, -1_050),
        (13_080, -1_260),
    ],
    // Détroit de Torres, Bornéo.
    &[(14_240, -1_120), (14_240, -900)],
    &[(10_580, -290), (10_770, -280), (11_050, -220)],
    // Corée, Kyushu, Honshu, Hokkaido, Sakhaline, continent.
    &[(12_880, 3_530), (12_940, 3_440), (13_050, 3_340)],
    &[(13_060, 3_330), (13_160, 3_420)],
    &[(14_060, 4_100), (14_050, 4_190)],
    &[(14_190, 4_510), (14_250, 4_670)],
    &[(14_170, 5_210), (14_080, 5_230)],
    // Mozambique, Comores, Madagascar.
    &[(4_050, -1_250), (4_430, -1_220), (4_870, -1_350)],
];

/// La case est-elle sur le tracé d'un passage, à six cases près ? Là seulement, la terre
/// dépend de la graine.
pub fn on_passage(cell: usize) -> bool {
    let near = |other: usize| {
        let dx = super::grid::column_gap(cell % COLUMNS, other % COLUMNS);
        let dy = (cell / COLUMNS) as i32 - (other / COLUMNS) as i32;
        dx * dx + dy * dy <= 40
    };
    PASSAGES.iter().flat_map(|p| p.windows(2)).any(|leg| {
        let target = cell_of(leg[1].0, leg[1].1);
        let mut at = cell_of(leg[0].0, leg[0].1);
        loop {
            if near(at) {
                return true;
            }
            if at == target {
                return false;
            }
            at = toward(at, target);
        }
    })
}

/// Nage la plus longue entre deux îlots, de centre à centre : sous les 200 m de la règle 4.
const GAP_MM: i32 = 190_000;

/// Relève des îlots le long des passages. `field` est le champ de la côte, positif à terre ; il ne
/// peut que monter, à six cases du tracé au plus.
pub fn raise_passages(field: &mut [i32], rng: &mut Rng) {
    let rough = islet_edges(rng);
    for passage in PASSAGES {
        for leg in passage.windows(2) {
            let from = cell_of(leg[0].0, leg[0].1);
            raise_leg(field, &rough, from, leg[1], rng);
        }
    }
    fill_small_seas(field, on_passage);
}

fn raise_leg(field: &mut [i32], rough: &[i32], from: usize, to: (i32, i32), rng: &mut Rng) {
    let target = cell_of(to.0, to.1);
    // Case du tracé et longueur de nage depuis la dernière terre.
    let (mut cell, mut swim) = (from, 0);
    loop {
        let next = toward(cell, target);
        let diagonal = next % COLUMNS != cell % COLUMNS && next / COLUMNS != cell / COLUMNS;
        let step = if diagonal { DIAGONAL_MM } else { CELL_MM };
        if field[cell] <= 0 && (swim + step > GAP_MM || cell == target) {
            islet(field, rough, cell, rng);
        }
        if cell == target {
            return;
        }
        swim = if field[cell] > 0 { step } else { swim + step };
        cell = next;
    }
}

/// Une case de plus vers `target`, en gardant la direction générale de la droite.
fn toward(cell: usize, target: usize) -> usize {
    let dx = super::grid::column_gap(cell % COLUMNS, target % COLUMNS);
    let dy = (target / COLUMNS) as i32 - (cell / COLUMNS) as i32;
    let (far, near) = (dx.abs().max(dy.abs()), dx.abs().min(dy.abs()));
    // Pas diagonal quand le petit côté reste au moins la moitié du grand, à l'arrondi près.
    let slanted = 2 * near > far || (near > 0 && far % (far / near).max(1) == 0);
    let step_x = if dx.abs() == far || slanted {
        dx.signum()
    } else {
        0
    };
    let step_y = if dy.abs() == far || slanted {
        dy.signum()
    } else {
        0
    };
    let column = (cell as i32 % COLUMNS as i32 + step_x).rem_euclid(COLUMNS as i32);
    let row = (cell / COLUMNS) as i32 + step_y;
    row as usize * COLUMNS + column as usize
}

/// Case d'un lieu, d'après son rang dans [`SITE_KEYS`].
pub fn birth_cells() -> [usize; 10] {
    PLACES.map(|(lon, lat)| cell_of(lon, lat))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn globe_and_world_convert_both_ways() {
        for (_, at) in birthplaces() {
            let back = world_from_globe(globe_from_world(at));
            assert!((back.x - at.x).abs() <= 1 && (back.y - at.y).abs() <= 1);
            assert_eq!(cell_at(center_of(cell_at(at))), cell_at(at));
        }
        let west = LonLat {
            lon: -180_000_000,
            lat: 0,
        };
        let east = LonLat {
            lon: 180_000_000,
            lat: 0,
        };
        assert_eq!(world_from_globe(west), world_from_globe(east));
    }
}
