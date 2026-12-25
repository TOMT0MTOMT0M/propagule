//! Correspondance entre le globe et le monde, et choix des dix lieux de naissance.

use super::climate::Weather;
use super::grid::{distance_to, CELLS, CELL_MM, COLUMNS, ROWS};
use super::relief::Continents;
use super::{DEPTH_MM, WIDTH_MM};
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

/// Ce qu'un lieu demande : température (dixièmes de °C), eau (millièmes), distance à la côte (cases)
/// et, pour deux d'entre eux, un volcan à moins de tant de cases.
struct Wish {
    rank: usize,
    warmth: (i32, i32),
    water: (i32, i32),
    coast: (i32, i32),
    volcano: Option<i32>,
}

const fn wish(rank: usize, warmth: (i32, i32), water: (i32, i32), coast: (i32, i32)) -> Wish {
    Wish {
        rank,
        warmth,
        water,
        coast,
        volcano: None,
    }
}

/// Un lieu par ligne, du plus difficile à placer au plus facile. `rank` : son rang dans
/// [`crate::sites::SITE_KEYS`].
const WISHES: [Wish; 10] = [
    Wish {
        volcano: Some(12),
        ..wish(3, (-20, 60), (300, 1_000), (3, 7))
    },
    Wish {
        volcano: Some(20),
        ..wish(8, (200, 270), (480, 1_000), (22, 200))
    },
    wish(4, (-250, -115), (0, 450), (4, 14)),
    wish(7, (120, 180), (120, 290), (3, 6)),
    wish(6, (220, 300), (0, 190), (3, 6)),
    wish(5, (220, 285), (560, 1_000), (3, 6)),
    wish(2, (140, 200), (240, 420), (22, 90)),
    wish(1, (-40, 5), (300, 1_000), (7, 50)),
    wish(0, (150, 210), (540, 760), (3, 7)),
    wish(9, (50, 90), (280, 700), (40, 400)),
];
/// Écart entre deux lieux, en cases : 3 km.
const APART: i32 = 63;

/// Les cases des dix lieux, dans l'ordre de [`crate::sites::SITE_KEYS`] : pour chacun, celle qui s'écarte le moins
/// de ce qu'il demande, sur une grande terre et loin des autres.
pub fn choose_births(world: &Continents, weather: &Weather, rng: &mut Rng) -> [usize; 10] {
    let fire = distance_to(|cell| world.volcanoes.iter().any(|v| v.0 == cell));
    let mut births = [usize::MAX; 10];
    for (step, wish) in WISHES.iter().enumerate() {
        let mut best = (i32::MAX, 0);
        for cell in (40 * COLUMNS..CELLS - 40 * COLUMNS).step_by(3) {
            if !world.main[cell] || world.reach[cell] < 3 * CELL_MM {
                continue;
            }
            let near = WISHES[..step].iter().map(|other| {
                let other = births[other.rank];
                let dx = super::grid::column_gap(cell % COLUMNS, other % COLUMNS);
                let dy = (cell / COLUMNS) as i32 - (other / COLUMNS) as i32;
                (dx * dx + dy * dy).isqrt()
            });
            let near = near.min().unwrap_or(1_000);
            if near < APART {
                continue;
            }
            let out = |(low, high): (i32, i32), value: i32| (low - value).max(value - high).max(0);
            let mut fault = out(wish.warmth, weather.temperature[cell]) * 2
                + out(wish.water, weather.water[cell])
                + out(wish.coast, world.reach[cell] / CELL_MM) * 30
                + (world.real[cell] - 700).max(0) / 4;
            if let Some(most) = wish.volcano {
                fault += (fire[cell] / 100 - most).max(0) * 8 + (6 - fire[cell] / 100).max(0) * 40;
            }
            // L'Anneau Muet se tient à l'écart ; les autres se répartissent.
            let lonely = if wish.rank == 9 { 260 } else { 120 };
            fault += (lonely - near).max(0) / 2 + rng.below(12) as i32;
            best = best.min((fault, cell));
        }
        births[wish.rank] = best.1;
    }
    births
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn globe_and_world_convert_both_ways() {
        for cell in (0..CELLS).step_by(77_777) {
            let at = center_of(cell);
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
