//! Correspondance entre le globe et le monde.

use super::grid::{CELL_MM, COLUMNS, ROWS};
use super::{DEPTH_MM, WIDTH_MM};
use crate::Vec2;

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

#[cfg(test)]
mod tests {
    use super::*;
    use crate::planet::grid::CELLS;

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
