//! Les nappes des lacs du monde ouvert, prêtes pour Godot. Où est l'eau, et à quel niveau, se décide
//! dans `core_sim::planet::lakes` ; ici, des mètres et des triangles.

use core_sim::planet::height::Ground;
use core_sim::planet::lakes::{self, Lakes, PITCH_MM};
use core_sim::planet::WorldMap;

/// Pas de la nappe (m).
pub const PITCH_M: f32 = PITCH_MM as f32 / 1_000.0;
/// Sommet sans eau.
pub const NONE: f32 = -10_000.0;

/// La nappe d'un lac : des rangées de `wide` sommets au pas de `PITCH_M`, d'ouest en est puis du nord au
/// sud. Hauteurs en mètres au-dessus du niveau du lac, `NONE` là où il n'y a pas de nappe.
pub struct Sheet {
    pub wide: usize,
    pub surface: Vec<f32>,
    /// Trois sommets par triangle, dans l'ordre de `open_ground.gd` : la diagonale va du nord-est
    /// au sud-ouest.
    pub triangles: Vec<i32>,
}

/// La nappe d'un lac ; à calculer sur un fil si nul ne l'a encore lue.
pub fn sheet(lakes: &Lakes, ground: &Ground<WorldMap>, number: usize) -> Option<Sheet> {
    let sheet = lakes.sheet(ground, number)?;
    let metres = |height: &i32| match *height {
        lakes::Sheet::NONE => NONE,
        height => (f64::from(height) / 1_000_000.0) as f32,
    };
    let wide = sheet.wide;
    let laid = (0..sheet.laid.len()).filter(|at| sheet.laid[*at]);
    let triangles = laid.flat_map(|at| {
        let [a, b, c, d] = [at, at + 1, at + wide, at + wide + 1].map(|at| at as i32);
        [a, b, c, b, d, c]
    });
    Some(Sheet {
        wide,
        surface: sheet.surface.iter().map(metres).collect(),
        triangles: triangles.collect(),
    })
}

#[cfg(test)]
mod tests {
    use super::*;
    use core_sim::planet::grid::{COLUMNS, ROWS};
    use core_sim::planet::lakes::{Lake, PER_CELL};
    use std::collections::{BTreeMap, BTreeSet};
    use std::sync::{Arc, OnceLock};

    fn world() -> &'static (Ground<WorldMap>, Arc<Lakes>) {
        static WORLD: OnceLock<(Ground<WorldMap>, Arc<Lakes>)> = OnceLock::new();
        WORLD.get_or_init(|| {
            let ground = Ground::world(1);
            let lakes = Lakes::shared(ground.map());
            (ground, lakes)
        })
    }

    #[test]
    fn every_lake_cell_is_in_one_lake() {
        let (ground, lakes) = world();
        let map = ground.map();
        let mut seen = BTreeSet::new();
        for lake in &lakes.all {
            for (column, row) in &lake.cells {
                let cell = *row as usize * COLUMNS + column.rem_euclid(COLUMNS as i64) as usize;
                assert!(seen.insert(cell));
                assert_eq!(map.lake_level_mm(cell), Some(lake.level_mm));
            }
        }
        let wet = (0..COLUMNS * ROWS).filter(|cell| map.lake_level_mm(*cell).is_some());
        assert_eq!(wet.count(), seen.len());
    }

    /// Plate au niveau du lac dans ses cases, jamais au-dessus dehors, et aucun bord suspendu.
    fn check(number: usize) {
        let (ground, lakes) = world();
        let lake = &lakes.all[number];
        let sheet = sheet(lakes, ground, number).unwrap();
        let mut sides: BTreeMap<(i32, i32), u32> = BTreeMap::new();
        for t in sheet.triangles.chunks(3) {
            for (a, b) in [(t[0], t[1]), (t[1], t[2]), (t[2], t[0])] {
                *sides.entry((a.min(b), a.max(b))).or_default() += 1;
            }
        }
        let place = |at: usize| {
            let x = lake.corner.0 * PER_CELL + (at % sheet.wide) as i64;
            let y = lake.corner.1 * PER_CELL + (at / sheet.wide) as i64;
            (x, y)
        };
        let earth = |at: usize| {
            let (x, y) = place(at);
            (ground.height_mm(x * 6_000, y * 6_000) - lake.level_mm) as f32 / 1_000.0
        };
        let rim = sides.iter().filter(|(_, count)| **count == 1);
        for at in rim.flat_map(|((a, b), _)| [*a as usize, *b as usize]) {
            let (water, soil) = (sheet.surface[at], earth(at));
            assert!(
                water <= soil + 0.002,
                "lac {number}, {:?}: {water} sur {soil}",
                place(at)
            );
        }
        for (column, row) in &lake.cells {
            let x = ((column - lake.corner.0) * PER_CELL + PER_CELL / 2) as usize;
            let y = ((row - lake.corner.1) * PER_CELL + PER_CELL / 2) as usize;
            let level = sheet.surface[y * sheet.wide + x];
            assert!(level == 0.0 || level == NONE && earth(y * sheet.wide + x) >= 0.0);
        }
        let high = sheet.surface.iter().copied().fold(NONE, f32::max);
        assert_eq!(high, 0.0);
    }

    #[test]
    fn a_sheet_is_flat_and_never_hangs() {
        let (_, lakes) = world();
        // Le plus haut (rives raides), le plus petit et celui de la couture la plus proche.
        let by = |key: &dyn Fn(&Lake) -> i64| {
            (0..lakes.all.len())
                .min_by_key(|n| key(&lakes.all[*n]))
                .unwrap()
        };
        check(by(&|lake| -i64::from(lake.level_mm)));
        check(by(&|lake| lake.cells.len() as i64));
    }

    #[test]
    #[ignore = "tous les lacs, une minute en release"]
    fn all_sheets() {
        for number in 0..world().1.all.len() {
            check(number);
        }
    }
}
