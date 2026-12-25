//! Les nappes des lacs du monde ouvert. La carte (`core_sim::planet`) donne les cases d'un lac et
//! son niveau ; le vrai sol, plus fin qu'elle, passe sous ce niveau bien au-delà : ravines, seuils
//! entaillés. Une nappe est donc bâtie sur les hauteurs vraies, au pas de 6 m :
//!
//! - dans les cases du lac, elle est plate, au niveau exact de la carte ;
//! - dehors, l'eau ne va que là où elle peut couler depuis le lac ; son niveau y descend peu à peu,
//!   et passe sous le sol avant `REACH_M` : un bras qui s'amincit, jamais un bord suspendu ;
//! - tout sommet du bord de la nappe est sous le sol : la rive est la rencontre des deux surfaces.

use std::cmp::Reverse;
use std::collections::{BTreeMap, BinaryHeap};
use std::sync::atomic::AtomicBool;

use core_sim::planet::grid::{COLUMNS, ROWS};
use core_sim::planet::height::{Ground, Ring, POINTS};
use core_sim::planet::WorldMap;

/// Pas de la nappe (m), et pas par case de la carte.
pub const PITCH_M: f32 = 6.0;
const PER_CELL: i64 = 8;
/// Cases vues autour du lac : la portée des bras, et une de plus.
const MARGIN: i64 = 5;
/// Pas de la nappe par morceau moyen, et points du morceau par pas.
const PER_TILE: i64 = 128;
const STRIDE: usize = (POINTS - 1) / PER_TILE as usize;
/// Un bras garde le niveau du lac jusque-là, puis descend, et finit ici (m, au fil de l'eau).
const LEVEL_M: f32 = 24.0;
const REACH_M: f32 = 192.0;
/// Descente d'un bras à son bout (m).
const FALL_M: f32 = 2.5;
/// Rayon du fond lissé qui porte un bras, en pas.
const BED: i64 = 3;
/// De combien passe sous le sol un sommet du bord qui, sinon, pendrait au-dessus (m).
const DIVE_M: f32 = 0.5;
/// Sommet sans eau.
pub const NONE: f32 = -10_000.0;

/// Un lac de la carte. Colonnes déroulées : un lac à cheval sur la couture est-ouest est d'un seul
/// tenant, ses colonnes peuvent donc sortir de la carte.
pub struct Lake {
    pub level_mm: i32,
    pub cells: Vec<(i64, i64)>,
    /// Première case (colonne, rangée) et taille en cases, bras compris.
    pub corner: (i64, i64),
    pub size: (i64, i64),
}

/// Tous les lacs de la carte, et le lac de chaque case.
pub struct Lakes {
    pub all: Vec<Lake>,
    of: BTreeMap<(i64, i64), usize>,
}

fn wrapped((column, row): (i64, i64)) -> (i64, i64) {
    (column.rem_euclid(COLUMNS as i64), row)
}

impl Lakes {
    pub fn find(map: &WorldMap) -> Self {
        let level = |cell: (i64, i64)| {
            let (column, row) = wrapped(cell);
            (0..ROWS as i64)
                .contains(&row)
                .then(|| map.lake_level_mm(row as usize * COLUMNS + column as usize))
                .flatten()
        };
        let mut found = Self {
            all: Vec::new(),
            of: BTreeMap::new(),
        };
        for row in 0..ROWS as i64 {
            for column in 0..COLUMNS as i64 {
                let start = (column, row);
                let Some(level_mm) = level(start) else {
                    continue;
                };
                if found.of.contains_key(&start) {
                    continue;
                }
                let number = found.all.len();
                found.of.insert(start, number);
                let mut cells = vec![start];
                let mut next = 0;
                while next < cells.len() {
                    let (x, y) = cells[next];
                    next += 1;
                    for (i, j) in (-1..=1).flat_map(|j| (-1..=1).map(move |i| (i, j))) {
                        let near = (x + i, y + j);
                        if level(near) == Some(level_mm) && !found.of.contains_key(&wrapped(near)) {
                            found.of.insert(wrapped(near), number);
                            cells.push(near);
                        }
                    }
                }
                let span = |axis: fn(&(i64, i64)) -> i64| {
                    let values = cells.iter().map(axis);
                    let low = values.clone().min().unwrap_or(0) - MARGIN;
                    (low, values.max().unwrap_or(0) + MARGIN + 1 - low)
                };
                let (across, down) = (span(|c| c.0), span(|c| c.1));
                found.all.push(Lake {
                    level_mm,
                    cells,
                    corner: (across.0, down.0),
                    size: (across.1, down.1),
                });
            }
        }
        found
    }
}

/// La nappe d'un lac : des rangées de `wide` sommets au pas de `PITCH_M`, d'ouest en est puis du nord au
/// sud. Hauteurs en mètres au-dessus du niveau du lac, `NONE` là où il n'y a pas de nappe.
pub struct Sheet {
    pub wide: usize,
    pub surface: Vec<f32>,
    /// Trois sommets par triangle, dans l'ordre de `open_ground.gd` : la diagonale va du nord-est
    /// au sud-ouest.
    pub triangles: Vec<i32>,
}

/// Grille de travail : le sol, et les voisins d'un sommet.
struct Grid {
    wide: i64,
    tall: i64,
    /// Hauteurs du sol au-dessus du niveau du lac (m).
    ground: Vec<f32>,
}

impl Grid {
    fn near(&self, at: usize, reach: i64) -> impl Iterator<Item = (usize, i64, i64)> {
        let (wide, tall) = (self.wide, self.tall);
        let (x, y) = (at as i64 % wide, at as i64 / wide);
        (-reach..=reach)
            .flat_map(move |j| (-reach..=reach).map(move |i| (i, j)))
            .filter(move |(i, j)| {
                (0..wide).contains(&(x + i)) && (0..tall).contains(&(y + j)) && (*i, *j) != (0, 0)
            })
            .map(move |(i, j)| (((y + j) * wide + x + i) as usize, i, j))
    }

    fn sides(&self, at: usize) -> impl Iterator<Item = usize> {
        self.near(at, 1)
            .filter(|(_, i, j)| i * j == 0)
            .map(|(n, ..)| n)
    }

    /// Le plus bas du voisinage, puis la moyenne de ces fonds : jamais au-dessus du sol, et presque
    /// plat d'une berge à l'autre d'un bras.
    fn bed(&self) -> Vec<f32> {
        let low: Vec<f32> = (0..self.ground.len())
            .map(|at| {
                let around = self.near(at, BED).map(|(n, ..)| self.ground[n]);
                around.fold(self.ground[at], f32::min)
            })
            .collect();
        (0..low.len())
            .map(|at| {
                let (sum, count) = self
                    .near(at, BED)
                    .fold((low[at], 1.0), |(sum, count), (n, ..)| {
                        (sum + low[n], count + 1.0)
                    });
                sum / count
            })
            .collect()
    }
}

/// Distance d'un sommet (en pas) au carré d'une case, en mètres.
fn gap((x, y): (i64, i64), (column, row): (i64, i64)) -> f32 {
    let off = |at: i64, cell: i64| {
        (cell * PER_CELL - at)
            .max(at - (cell + 1) * PER_CELL)
            .max(0)
    };
    let (dx, dy) = (off(x, column) as f32, off(y, row) as f32);
    dx.hypot(dy) * PITCH_M
}

impl Lakes {
    /// Bâtit la nappe d'un lac ; quelques secondes sur un fil. `None` si `stop` est levé en route.
    pub fn sheet(
        &self,
        ground: &Ground<WorldMap>,
        number: usize,
        stop: &AtomicBool,
    ) -> Option<Sheet> {
        let lake = self.all.get(number)?;
        let grid = self.survey(ground, lake, stop)?;
        let count = grid.ground.len();
        let first = (lake.corner.0 * PER_CELL, lake.corner.1 * PER_CELL);
        let place = |at: usize| {
            (
                first.0 + at as i64 % grid.wide,
                first.1 + at as i64 / grid.wide,
            )
        };

        // Dans le lac, et distance (m) aux cases d'un autre lac, là où l'on est près d'une.
        let mut inside = vec![false; count];
        let mut other = vec![f32::INFINITY; count];
        for at in 0..count {
            let spot = place(at);
            let cell = (spot.0.div_euclid(PER_CELL), spot.1.div_euclid(PER_CELL));
            for (i, j) in (-MARGIN..=MARGIN).flat_map(|j| (-MARGIN..=MARGIN).map(move |i| (i, j))) {
                let near = (cell.0 + i, cell.1 + j);
                match self.of.get(&wrapped(near)) {
                    Some(n) if *n == number => inside[at] |= gap(spot, near) == 0.0,
                    Some(_) => other[at] = other[at].min(gap(spot, near)),
                    None => {}
                }
            }
        }

        // Chemin de l'eau depuis le lac (m), par les seuls points plus bas que lui.
        let mut path = vec![f32::INFINITY; count];
        let mut front = BinaryHeap::new();
        for at in 0..count {
            if inside[at] && grid.ground[at] < 0.0 {
                path[at] = 0.0;
                front.push(Reverse((0, at)));
            }
        }
        while let Some(Reverse((far, at))) = front.pop() {
            if far as f32 / 1_000.0 > path[at] + 0.001 {
                continue;
            }
            for (near, i, j) in grid.near(at, 1) {
                let step = PITCH_M * if i * j == 0 { 1.0 } else { 1.414 };
                let way = path[at] + if inside[near] { 0.0 } else { step };
                if grid.ground[near] < 0.0 && way < path[near].min(REACH_M) {
                    path[near] = way;
                    front.push(Reverse(((way * 1_000.0) as i64, near)));
                }
            }
        }

        // La surface : celle du lac, puis celle de ses bras.
        let bed = grid.bed();
        let mut surface = vec![NONE; count];
        for at in 0..count {
            if inside[at] {
                surface[at] = 0.0;
            } else if path[at].is_finite() {
                let far = (path[at] - LEVEL_M).max(0.0) / (REACH_M - LEVEL_M);
                // À mi-chemin d'un autre lac, chacun a fini.
                let shared = 2.0 * path[at] / (path[at] + other[at]);
                let t = if other[at].is_finite() {
                    far.max(shared)
                } else {
                    far
                };
                let film = if t > 0.0 {
                    1.5 * (1.0 - t) / t - 0.3
                } else {
                    f32::INFINITY
                };
                surface[at] = (-FALL_M * t * t).min(bed[at] + film);
            }
        }
        for _ in 0..4 {
            let before = surface.clone();
            for at in 0..count {
                if inside[at] || before[at] == NONE {
                    continue;
                }
                let (sum, parts) = grid
                    .near(at, 1)
                    .filter(|(n, ..)| before[*n] != NONE)
                    .fold((before[at], 1.0), |(sum, parts), (n, ..)| {
                        (sum + before[n], parts + 1.0)
                    });
                surface[at] = sum / parts;
            }
        }

        // Ce qui est mouillé d'un seul tenant, puis deux rangs autour, sous le sol.
        let mut wet = vec![false; count];
        let mut front: Vec<usize> = (0..count)
            .filter(|at| inside[*at] && grid.ground[*at] < 0.0)
            .collect();
        front.iter().for_each(|at| wet[*at] = true);
        while let Some(at) = front.pop() {
            for near in grid.sides(at) {
                if !wet[near] && surface[near] != NONE && surface[near] > grid.ground[near] {
                    wet[near] = true;
                    front.push(near);
                }
            }
        }
        let mut kept: Vec<bool> = wet.clone();
        let mut level = surface;
        (0..count)
            .filter(|at| !wet[*at] && !inside[*at])
            .for_each(|at| level[at] = NONE);
        for _ in 0..2 {
            let (before, known) = (level.clone(), kept.clone());
            for at in 0..count {
                if known[at] {
                    continue;
                }
                let around: Vec<f32> = grid
                    .near(at, 1)
                    .filter(|(n, ..)| known[*n])
                    .map(|(n, ..)| before[n])
                    .collect();
                if around.is_empty() {
                    continue;
                }
                kept[at] = true;
                if !inside[at] {
                    let mean = around.iter().sum::<f32>() / around.len() as f32;
                    level[at] = mean.min(if grid.ground[at] < mean {
                        grid.ground[at] - DIVE_M
                    } else {
                        mean
                    });
                }
            }
        }
        (0..count)
            .filter(|at| !kept[*at])
            .for_each(|at| level[at] = NONE);
        let triangles = weave(&grid, &level, &wet);
        Some(Sheet {
            wide: grid.wide as usize,
            surface: level,
            triangles,
        })
    }

    /// Hauteurs vraies autour d'un lac, un point sur quatre des morceaux moyens ; loin de lui,
    /// l'infini.
    fn survey(&self, ground: &Ground<WorldMap>, lake: &Lake, stop: &AtomicBool) -> Option<Grid> {
        let (wide, tall) = (lake.size.0 * PER_CELL + 1, lake.size.1 * PER_CELL + 1);
        let first = (lake.corner.0 * PER_CELL, lake.corner.1 * PER_CELL);
        let mut heights = vec![f32::INFINITY; (wide * tall) as usize];
        let level = lake.level_mm as f32 / 1_000.0;
        let last = (first.0 + wide - 1, first.1 + tall - 1);
        for cy in first.1.div_euclid(PER_TILE)..=last.1.div_euclid(PER_TILE) {
            for cx in first.0.div_euclid(PER_TILE)..=last.0.div_euclid(PER_TILE) {
                let (left, top) = (cx * PER_TILE, cy * PER_TILE);
                let reach = MARGIN * PER_CELL;
                let touched = lake.cells.iter().any(|(column, row)| {
                    let (x, y) = (column * PER_CELL, row * PER_CELL);
                    (left - reach..left + PER_TILE + reach).contains(&x)
                        && (top - reach..top + PER_TILE + reach).contains(&y)
                });
                if !touched {
                    continue;
                }
                let tile = ground.tile(Ring::Middle, cx, cy, stop)?;
                for y in top.max(first.1)..=(top + PER_TILE).min(last.1) {
                    for x in left.max(first.0)..=(left + PER_TILE).min(last.0) {
                        let from =
                            (y - top) as usize * STRIDE * POINTS + (x - left) as usize * STRIDE;
                        heights[((y - first.1) * wide + x - first.0) as usize] =
                            tile.heights[from] - level;
                    }
                }
            }
        }
        Some(Grid {
            wide,
            tall,
            ground: heights,
        })
    }
}

/// Deux triangles par carré dont les quatre sommets sont tenus et dont un, au moins, est mouillé ou
/// touche un sommet mouillé.
fn weave(grid: &Grid, level: &[f32], wet: &[bool]) -> Vec<i32> {
    let wide = grid.wide as usize;
    let by_water = |at: usize| wet[at] || grid.near(at, 1).any(|(n, ..)| wet[n]);
    let mut out = Vec::new();
    for y in 0..grid.tall as usize - 1 {
        for x in 0..wide - 1 {
            let a = y * wide + x;
            let square = [a, a + 1, a + wide, a + wide + 1];
            if square.iter().all(|at| level[*at] != NONE) && square.iter().any(|at| by_water(*at)) {
                let [a, b, c, d] = square.map(|at| at as i32);
                out.extend([a, b, c, b, d, c]);
            }
        }
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::sync::OnceLock;

    fn world() -> &'static (Ground<WorldMap>, Lakes) {
        static WORLD: OnceLock<(Ground<WorldMap>, Lakes)> = OnceLock::new();
        WORLD.get_or_init(|| {
            let ground = Ground::world(1);
            let lakes = Lakes::find(ground.map());
            (ground, lakes)
        })
    }

    #[test]
    fn every_lake_cell_is_in_one_lake() {
        let (ground, lakes) = world();
        let map = ground.map();
        let wet = (0..COLUMNS * ROWS).filter(|cell| map.lake_level_mm(*cell).is_some());
        assert_eq!(
            wet.count(),
            lakes.all.iter().map(|l| l.cells.len()).sum::<usize>()
        );
        for (number, lake) in lakes.all.iter().enumerate() {
            for cell in &lake.cells {
                let (column, row) = wrapped(*cell);
                assert_eq!(lakes.of[&(column, row)], number);
                let level = map.lake_level_mm(row as usize * COLUMNS + column as usize);
                assert_eq!(level, Some(lake.level_mm));
            }
        }
    }

    /// Plate au niveau du lac dans ses cases, jamais au-dessus dehors, et aucun bord suspendu.
    fn check(number: usize) {
        let (ground, lakes) = world();
        let lake = &lakes.all[number];
        let still = AtomicBool::new(false);
        let sheet = lakes.sheet(ground, number, &still).unwrap();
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
