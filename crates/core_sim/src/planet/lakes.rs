//! Où est l'eau des lacs du vrai sol : la seule règle, lue par les nappes dessinées, les bois et les
//! bêtes. La carte donne les cases d'un lac et son niveau ; le sol fini, plus fin qu'elle, passe sous
//! ce niveau bien au-delà : ravines, seuils entaillés. L'eau se calcule donc sur les hauteurs vraies,
//! au pas de 6 m :
//!
//! - dans les cases du lac, elle est plate, au niveau exact de la carte ;
//! - dehors, elle ne va que là où elle peut couler depuis le lac ; son niveau y descend peu à peu, et
//!   passe sous le sol avant `REACH` : un bras qui s'amincit, jamais un bord suspendu ;
//! - tout sommet du bord de la nappe est sous le sol : la rive est la rencontre des deux surfaces.
//!
//! Tout est en entiers. Une nappe se calcule au premier point lu près de son lac, puis se garde.
//! Pages : `docs/systemes/sol-du-monde.md`, `docs/systemes/arbres-du-monde.md`.

use std::cmp::Reverse;
use std::collections::{BTreeMap, BinaryHeap};
use std::sync::{Arc, Mutex, OnceLock, PoisonError, Weak};

use super::grid::{CELL_MM, COLUMNS, ROWS};
use super::height::Ground;
use super::{WorldMap, WIDTH_MM};

/// Pas de la nappe (mm), et pas par case de la carte.
pub const PITCH_MM: i64 = 6_000;
pub const PER_CELL: i64 = CELL_MM as i64 / PITCH_MM;
/// Cases vues autour du lac : la portée des bras, et une de plus.
const MARGIN: i64 = 5;

// Les longueurs qui suivent, et toutes les hauteurs d'une nappe, sont en micromètres : les moyennes
// y gardent leur précision.
const PITCH: i64 = PITCH_MM * 1_000;
const DIAGONAL: i64 = 8_484_000;
/// Un bras garde le niveau du lac jusque-là, puis descend, et finit ici, au fil de l'eau.
const LEVEL: i64 = 24_000_000;
const REACH: i64 = 192_000_000;
/// Descente d'un bras à son bout.
const FALL: i64 = 2_500_000;
/// Rayon du fond lissé qui porte un bras, en pas.
const BED: i64 = 3;
/// De combien passe sous le sol un sommet du bord qui, sinon, pendrait au-dessus.
const DIVE: i64 = 500_000;
/// Unité des parts.
const ONE: i64 = 1 << 20;
const FAR: i64 = i64::MAX;

/// Un lac de la carte. Colonnes déroulées : un lac à cheval sur la couture est-ouest est d'un seul
/// tenant, ses colonnes peuvent donc sortir de la carte.
#[derive(Debug)]
pub struct Lake {
    pub level_mm: i32,
    pub cells: Vec<(i64, i64)>,
    /// Première case (colonne, rangée) et taille en cases, bras compris.
    pub corner: (i64, i64),
    pub size: (i64, i64),
    sheet: OnceLock<Sheet>,
}

/// La nappe d'un lac : des rangées de `wide` sommets au pas de `PITCH_MM`, d'ouest en est puis du
/// nord au sud, à partir du coin du lac.
#[derive(Debug)]
pub struct Sheet {
    pub wide: usize,
    /// Micromètres au-dessus du niveau du lac, [`Sheet::NONE`] là où il n'y a pas de nappe.
    pub surface: Vec<i32>,
    /// Le carré dont ce sommet est le coin nord-ouest porte-t-il la nappe ? Il se coupe du nord-est
    /// au sud-ouest.
    pub laid: Vec<bool>,
}

impl Sheet {
    pub const NONE: i32 = i32::MIN;
}

/// Tous les lacs d'une carte.
#[derive(Debug)]
pub struct Lakes {
    pub all: Vec<Lake>,
    seed: u64,
    /// Le lac de chaque case de lac.
    of: BTreeMap<(i64, i64), usize>,
    /// Les lacs dont la nappe peut couvrir une case.
    close: BTreeMap<(i64, i64), Vec<usize>>,
}

fn wrapped((column, row): (i64, i64)) -> (i64, i64) {
    (column.rem_euclid(COLUMNS as i64), row)
}

/// Le carré de `reach` cases ou pas autour d'un point, lui compris.
fn square(reach: i64) -> impl Iterator<Item = (i64, i64)> {
    (-reach..=reach).flat_map(move |j| (-reach..=reach).map(move |i| (i, j)))
}

impl Lakes {
    /// Les lacs de cette carte, communs à tous ceux qui les tiennent : une nappe n'est calculée
    /// qu'une fois. À garder par l'appelant ; rendus à la mémoire quand plus personne ne les tient.
    pub fn shared(map: &WorldMap) -> Arc<Lakes> {
        static OPEN: Mutex<Vec<(u64, Weak<Lakes>)>> = Mutex::new(Vec::new());
        let mut open = OPEN.lock().unwrap_or_else(PoisonError::into_inner);
        open.retain(|(_, lakes)| lakes.strong_count() > 0);
        let known = open.iter().find(|(seed, _)| *seed == map.seed());
        if let Some(lakes) = known.and_then(|(_, lakes)| lakes.upgrade()) {
            return lakes;
        }
        let lakes = Arc::new(Lakes::find(map));
        open.push((map.seed(), Arc::downgrade(&lakes)));
        lakes
    }

    fn find(map: &WorldMap) -> Self {
        let level = |cell: (i64, i64)| {
            let (column, row) = wrapped(cell);
            (0..ROWS as i64)
                .contains(&row)
                .then(|| map.lake_level_mm(row as usize * COLUMNS + column as usize))
                .flatten()
        };
        let mut found = Self {
            all: Vec::new(),
            seed: map.seed(),
            of: BTreeMap::new(),
            close: BTreeMap::new(),
        };
        for start in (0..ROWS as i64).flat_map(|row| (0..COLUMNS as i64).map(move |c| (c, row))) {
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
                for near in square(1).map(|(i, j)| (x + i, y + j)) {
                    if level(near) == Some(level_mm) && !found.of.contains_key(&wrapped(near)) {
                        found.of.insert(wrapped(near), number);
                        cells.push(near);
                    }
                }
            }
            for (x, y) in &cells {
                for (i, j) in square(MARGIN) {
                    let lakes = found.close.entry(wrapped((x + i, y + j))).or_default();
                    if lakes.last() != Some(&number) {
                        lakes.push(number);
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
                sheet: OnceLock::new(),
            });
        }
        found
    }

    /// Niveau de l'eau d'un lac en ce point du monde (mm, `x` peut sortir du tour), 0 au niveau de la
    /// mer ; `None` loin de tout lac. Il y a de l'eau là où le sol (`Ground::height_mm`) est plus bas
    /// que ce niveau, et nulle part ailleurs.
    ///
    /// Une fraction de microseconde. Le premier point lu près d'un lac calcule sa nappe (voir
    /// [`Lakes::sheet`]) : la préparer sur un fil si l'on lit depuis le fil principal.
    pub fn level_mm(&self, ground: &Ground<WorldMap>, x: i64, y: i64) -> Option<i32> {
        let cell = i64::from(CELL_MM);
        let lakes = self
            .close
            .get(&wrapped((x.div_euclid(cell), y.div_euclid(cell))))?;
        let levels = lakes
            .iter()
            .filter_map(|number| self.level_of(ground, *number, x, y));
        levels.max()
    }

    fn level_of(&self, ground: &Ground<WorldMap>, number: usize, x: i64, y: i64) -> Option<i32> {
        let sheet = self.sheet(ground, number)?;
        let lake = &self.all[number];
        let cell = i64::from(CELL_MM);
        let x = (x - lake.corner.0 * cell).rem_euclid(i64::from(WIDTH_MM));
        let y = y - lake.corner.1 * cell;
        if x >= lake.size.0 * cell || !(0..lake.size.1 * cell).contains(&y) {
            return None;
        }
        let at = (y / PITCH_MM) as usize * sheet.wide + (x / PITCH_MM) as usize;
        if !sheet.laid[at] {
            return None;
        }
        let (u, v) = (x % PITCH_MM, y % PITCH_MM);
        let [near, right, down, far] = [at, at + 1, at + sheet.wide, at + sheet.wide + 1]
            .map(|corner| i64::from(sheet.surface[corner]));
        let above = if u + v <= PITCH_MM {
            near + ((right - near) * u + (down - near) * v) / PITCH_MM
        } else {
            far + ((down - far) * (PITCH_MM - u) + (right - far) * (PITCH_MM - v)) / PITCH_MM
        };
        Some(lake.level_mm + above.div_euclid(1_000) as i32)
    }

    /// La nappe d'un lac, calculée au premier appel ; les autres fils l'attendent. `ground` est le sol
    /// de la carte de ces lacs.
    pub fn sheet(&self, ground: &Ground<WorldMap>, number: usize) -> Option<&Sheet> {
        assert_eq!(self.seed, ground.map().seed(), "les lacs d'un autre monde");
        let lake = self.all.get(number)?;
        Some(lake.sheet.get_or_init(|| self.pour(ground, number)))
    }

    fn pour(&self, ground: &Ground<WorldMap>, number: usize) -> Sheet {
        let lake = &self.all[number];
        let mut land = Land::new(ground, lake);
        let count = land.heights.len();

        // Les cases du lac, bords compris.
        let mut inside = vec![false; count];
        for (column, row) in &lake.cells {
            let (x, y) = (
                (column - lake.corner.0) * PER_CELL,
                (row - lake.corner.1) * PER_CELL,
            );
            for (i, j) in (0..=PER_CELL).flat_map(|j| (0..=PER_CELL).map(move |i| (i, j))) {
                inside[((y + j) * land.wide + x + i) as usize] = true;
            }
        }
        let basin: Vec<usize> = (0..count).filter(|at| inside[*at]).collect();

        // Chemin de l'eau depuis le lac, par les seuls points plus bas que lui.
        let mut path = vec![FAR; count];
        let mut front = BinaryHeap::new();
        for &at in &basin {
            if land.height(at) < 0 {
                path[at] = 0;
                front.push(Reverse((0, at)));
            }
        }
        while let Some(Reverse((far, at))) = front.pop() {
            if far > path[at] {
                continue;
            }
            for (near, i, j) in land.near(at, 1) {
                let step = if i * j == 0 { PITCH } else { DIAGONAL };
                let way = far + if inside[near] { 0 } else { step };
                if way < path[near].min(REACH) && land.height(near) < 0 {
                    path[near] = way;
                    front.push(Reverse((way, near)));
                }
            }
        }
        let arms: Vec<usize> = (0..count)
            .filter(|at| !inside[*at] && path[*at] != FAR)
            .collect();

        // La surface : celle du lac, puis celle de ses bras. `None` : pas d'eau.
        let mut surface: Vec<Option<i64>> = inside.iter().map(|lake| lake.then_some(0)).collect();
        for &at in &arms {
            let mut t = (path[at] - LEVEL).max(0) * ONE / (REACH - LEVEL);
            // À mi-chemin d'un autre lac, chacun a fini.
            if let Some(other) = self.other(number, land.place(at)) {
                t = t.max(2 * path[at] * ONE / (path[at] + other));
            }
            let fall = -(FALL * t / ONE * t / ONE);
            surface[at] = Some(if t > 0 {
                fall.min(land.bed(at) + 1_500_000 * (ONE - t) / t - 300_000)
            } else {
                fall
            });
        }
        for _ in 0..4 {
            let smooth: Vec<i64> = arms
                .iter()
                .map(|at| {
                    let around = land.near(*at, 1).filter_map(|(n, ..)| surface[n]);
                    mean(around.chain(surface[*at])).unwrap_or(0)
                })
                .collect();
            for (at, level) in arms.iter().zip(smooth) {
                surface[*at] = Some(level);
            }
        }

        // Ce qui est mouillé d'un seul tenant, puis deux rangs autour, sous le sol.
        let mut wet = vec![false; count];
        let mut front: Vec<usize> = (basin.iter().copied())
            .filter(|at| land.height(*at) < 0)
            .collect();
        front.iter().for_each(|at| wet[*at] = true);
        while let Some(at) = front.pop() {
            for (near, ..) in land.near(at, 1).filter(|(_, i, j)| i * j == 0) {
                if !wet[near] && surface[near].is_some_and(|level| level > land.height(near)) {
                    wet[near] = true;
                    front.push(near);
                }
            }
        }
        let mut level: Vec<Option<i64>> = (0..count)
            .map(|at| surface[at].filter(|_| wet[at]))
            .collect();
        for _ in 0..2 {
            let rim: Vec<(usize, i64)> = (0..count)
                .filter(|at| level[*at].is_none())
                .filter_map(|at| {
                    let mean = mean(land.near(at, 1).filter_map(|(n, ..)| level[n]))?;
                    if inside[at] {
                        return Some((at, 0));
                    }
                    let soil = land.height(at);
                    Some((at, if soil < mean { soil - DIVE } else { mean }))
                })
                .collect();
            for (at, height) in rim {
                level[at] = Some(height);
            }
        }

        // Un carré porte la nappe si ses quatre sommets sont tenus et si l'un, au moins, est mouillé
        // ou touche un sommet mouillé.
        let by_water = |at: usize| wet[at] || land.near(at, 1).any(|(n, ..)| wet[n]);
        let wide = land.wide as usize;
        let laid = (0..count)
            .map(|at| {
                let corners = [at, at + 1, at + wide, at + wide + 1];
                at % wide + 1 < wide
                    && at / wide + 1 < land.tall as usize
                    && corners.iter().all(|at| level[*at].is_some())
                    && corners.iter().any(|at| by_water(*at))
            })
            .collect();
        Sheet {
            wide,
            surface: level
                .iter()
                .map(|height| height.map_or(Sheet::NONE, |h| h as i32))
                .collect(),
            laid,
        }
    }

    /// Distance de ce sommet (en pas) à la case la plus proche d'un autre lac, s'il y en a une près.
    fn other(&self, number: usize, (x, y): (i64, i64)) -> Option<i64> {
        let cell = (x.div_euclid(PER_CELL), y.div_euclid(PER_CELL));
        square(MARGIN)
            .map(|(i, j)| (cell.0 + i, cell.1 + j))
            .filter(|near| self.of.get(&wrapped(*near)).is_some_and(|n| *n != number))
            .map(|(column, row)| {
                let off = |at: i64, cell: i64| {
                    let first = cell * PER_CELL;
                    (first - at).max(at - first - PER_CELL).max(0) * PITCH
                };
                let (dx, dy) = (off(x, column), off(y, row));
                (dx * dx + dy * dy).isqrt()
            })
            .min()
    }
}

fn mean(values: impl Iterator<Item = i64>) -> Option<i64> {
    let (sum, count) = values.fold((0, 0), |(sum, count), v| (sum + v, count + 1));
    (count > 0).then(|| sum / count)
}

/// Le sol autour d'un lac, au pas de la nappe. Un point n'est calculé que si on le lit.
struct Land<'a> {
    ground: &'a Ground<WorldMap>,
    /// Premier sommet, en pas depuis l'origine du monde.
    first: (i64, i64),
    level_mm: i32,
    wide: i64,
    tall: i64,
    /// Hauteurs au-dessus du niveau du lac, et le plus bas autour de chaque point ; `FAR` : pas lu.
    heights: Vec<i64>,
    lows: Vec<i64>,
}

impl<'a> Land<'a> {
    fn new(ground: &'a Ground<WorldMap>, lake: &Lake) -> Self {
        let (wide, tall) = (lake.size.0 * PER_CELL + 1, lake.size.1 * PER_CELL + 1);
        Self {
            ground,
            first: (lake.corner.0 * PER_CELL, lake.corner.1 * PER_CELL),
            level_mm: lake.level_mm,
            wide,
            tall,
            heights: vec![FAR; (wide * tall) as usize],
            lows: vec![FAR; (wide * tall) as usize],
        }
    }

    /// Place d'un sommet, en pas depuis l'origine du monde.
    fn place(&self, at: usize) -> (i64, i64) {
        let at = at as i64;
        (self.first.0 + at % self.wide, self.first.1 + at / self.wide)
    }

    fn height(&mut self, at: usize) -> i64 {
        if self.heights[at] == FAR {
            let (x, y) = self.place(at);
            let height = self.ground.height_mm(x * PITCH_MM, y * PITCH_MM);
            self.heights[at] = i64::from(height - self.level_mm) * 1_000;
        }
        self.heights[at]
    }

    /// Les voisins d'un sommet dans la grille, sans lui, et leur écart.
    fn near(&self, at: usize, reach: i64) -> impl Iterator<Item = (usize, i64, i64)> + use<> {
        let (wide, tall) = (self.wide, self.tall);
        let (x, y) = (at as i64 % wide, at as i64 / wide);
        square(reach)
            .filter(move |(i, j)| {
                (0..wide).contains(&(x + i)) && (0..tall).contains(&(y + j)) && (*i, *j) != (0, 0)
            })
            .map(move |(i, j)| (((y + j) * wide + x + i) as usize, i, j))
    }

    /// Le plus bas du voisinage, puis la moyenne de ces fonds : jamais au-dessus du sol, et presque
    /// plat d'une berge à l'autre d'un bras.
    fn bed(&mut self, at: usize) -> i64 {
        let (mut sum, mut count) = (self.low(at), 1);
        for (near, ..) in self.near(at, BED) {
            sum += self.low(near);
            count += 1;
        }
        sum / count
    }

    fn low(&mut self, at: usize) -> i64 {
        if self.lows[at] == FAR {
            let mut low = self.height(at);
            for (near, ..) in self.near(at, BED) {
                low = low.min(self.height(near));
            }
            self.lows[at] = low;
        }
        self.lows[at]
    }
}
