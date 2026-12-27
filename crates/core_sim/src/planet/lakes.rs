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

#[cfg(test)]
mod before;

use std::cmp::Reverse;
use std::collections::BinaryHeap;
use std::sync::{Arc, Mutex, OnceLock, PoisonError, Weak};

use super::grid::{CELL_MM, COLUMNS, ROWS};
use super::height::{Ground, Zone};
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
    /// Le lac de chaque case, `NOBODY` sinon. Rangs : [`rank`].
    of: Vec<u32>,
    /// `close[first[rank]..first[rank + 1]]` : les lacs dont la nappe peut couvrir une case.
    first: Vec<u32>,
    close: Vec<u32>,
}

const NOBODY: u32 = u32::MAX;
/// Cases de la carte, et `MARGIN` rangées de plus au nord et au sud : un bras peut y être cherché.
const RANKS: usize = COLUMNS * (ROWS + 2 * MARGIN as usize);

/// Rang d'une case, colonne déroulée ; `None` loin au nord ou au sud de la carte.
fn rank((column, row): (i64, i64)) -> Option<usize> {
    let row = usize::try_from(row + MARGIN).ok()?;
    let rank = row * COLUMNS + column.rem_euclid(COLUMNS as i64) as usize;
    (rank < RANKS).then_some(rank)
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
        let level = |(column, row): (i64, i64)| {
            let column = column.rem_euclid(COLUMNS as i64) as usize;
            (0..ROWS as i64)
                .contains(&row)
                .then(|| map.lake_level_mm(row as usize * COLUMNS + column))
                .flatten()
        };
        let mut found = Self {
            all: Vec::new(),
            seed: map.seed(),
            of: vec![NOBODY; RANKS],
            first: vec![0; RANKS + 1],
            close: Vec::new(),
        };
        // Une case et un lac qui la voit, une seule fois chacun ; le dernier lac noté par case.
        let mut pairs: Vec<(usize, u32)> = Vec::new();
        let mut last = vec![NOBODY; RANKS];
        for start in (0..ROWS as i64).flat_map(|row| (0..COLUMNS as i64).map(move |c| (c, row))) {
            let Some(level_mm) = level(start) else {
                continue;
            };
            if found.owner(start) != NOBODY {
                continue;
            }
            let number = found.all.len() as u32;
            found.claim(start, number);
            let mut cells = vec![start];
            let mut next = 0;
            while next < cells.len() {
                let (x, y) = cells[next];
                next += 1;
                for near in square(1).map(|(i, j)| (x + i, y + j)) {
                    if level(near) == Some(level_mm) && found.owner(near) == NOBODY {
                        found.claim(near, number);
                        cells.push(near);
                    }
                }
            }
            for (x, y) in &cells {
                for at in square(MARGIN).filter_map(|(i, j)| rank((x + i, y + j))) {
                    if last[at] != number {
                        last[at] = number;
                        pairs.push((at, number));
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
        for (at, _) in &pairs {
            found.first[at + 1] += 1;
        }
        for at in 0..RANKS {
            found.first[at + 1] += found.first[at];
        }
        let mut next = found.first.clone();
        found.close = vec![0; pairs.len()];
        for (at, number) in pairs {
            found.close[next[at] as usize] = number;
            next[at] += 1;
        }
        found
    }

    fn claim(&mut self, cell: (i64, i64), number: u32) {
        if let Some(at) = rank(cell) {
            self.of[at] = number;
        }
    }

    /// Le lac de cette case, ou `NOBODY`.
    fn owner(&self, cell: (i64, i64)) -> u32 {
        rank(cell).map_or(NOBODY, |at| self.of[at])
    }

    /// Les lacs à `MARGIN` cases au plus de celle-ci, du plus petit numéro au plus grand.
    fn close(&self, cell: (i64, i64)) -> &[u32] {
        rank(cell).map_or(&[], |at| {
            &self.close[self.first[at] as usize..self.first[at + 1] as usize]
        })
    }

    /// Niveau de l'eau d'un lac en ce point du monde (mm, `x` peut sortir du tour), 0 au niveau de la
    /// mer ; `None` loin de tout lac. Il y a de l'eau là où le sol (`Ground::height_mm`) est plus bas
    /// que ce niveau, et nulle part ailleurs.
    ///
    /// Une fraction de microseconde. Le premier point lu près d'un lac calcule sa nappe (voir
    /// [`Lakes::sheet`]) : la préparer sur un fil si l'on lit depuis le fil principal.
    pub fn level_mm(&self, ground: &Ground<WorldMap>, x: i64, y: i64) -> Option<i32> {
        let cell = i64::from(CELL_MM);
        let lakes = self.close((x.div_euclid(cell), y.div_euclid(cell)));
        let levels = lakes
            .iter()
            .filter_map(|number| self.level_of(ground, *number as usize, x, y));
        levels.max()
    }

    /// Le même niveau, pour ce seul lac.
    pub(crate) fn level_of(
        &self,
        ground: &Ground<WorldMap>,
        number: usize,
        x: i64,
        y: i64,
    ) -> Option<i32> {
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
        // Presque toujours, aucun autre lac ne voit cette case.
        let number = number as u32;
        if self.close(cell).iter().all(|n| *n == number) {
            return None;
        }
        square(MARGIN)
            .map(|(i, j)| (cell.0 + i, cell.1 + j))
            .filter(|near| ![NOBODY, number].contains(&self.owner(*near)))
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
    ground: Zone<'a, WorldMap>,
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
        let first = (lake.corner.0 * PER_CELL, lake.corner.1 * PER_CELL);
        let last = (first.0 + wide - 1, first.1 + tall - 1);
        let world = |(x, y): (i64, i64)| (x * PITCH_MM, y * PITCH_MM);
        Self {
            ground: ground.zone(world(first), world(last)),
            first,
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

#[cfg(test)]
mod tests {
    use super::super::height::tests as worlds;
    use super::*;

    /// Les tableaux denses et la zone disent ce que disaient les arbres de recherche et les hauteurs
    /// lues une à une ([`before`]) : lacs, voisins, distance à un autre lac, nappes entières, niveaux.
    #[test]
    fn lakes_are_the_old_lakes() {
        for seed in 1..=worlds::SEEDS {
            let ground = worlds::world(seed);
            let (new, old) = (Lakes::find(ground.map()), before::Lakes::find(ground.map()));
            assert!(!new.all.is_empty() && new.all.len() == old.all.len());
            for (new, old) in new.all.iter().zip(&old.all) {
                assert_eq!(
                    (new.level_mm, &new.cells, new.corner, new.size),
                    (old.level_mm, &old.cells, old.corner, old.size)
                );
            }
            // Chaque case, deux rangées de plus que les tableaux au nord et au sud.
            let mut shared = 0;
            for row in -MARGIN - 2..ROWS as i64 + MARGIN + 2 {
                for cell in (0..COLUMNS as i64).map(|column| (column, row)) {
                    let owner = old.of.get(&cell).map_or(NOBODY, |n| *n as u32);
                    assert_eq!(new.owner(cell), owner);
                    let close = old.close.get(&cell).map_or(&[][..], |lakes| lakes);
                    assert!(new
                        .close(cell)
                        .iter()
                        .map(|n| *n as usize)
                        .eq(close.iter().copied()));
                    for &number in close {
                        let at = (cell.0 * PER_CELL + 3, cell.1 * PER_CELL + 5);
                        let far = new.other(number, at);
                        assert_eq!(far, old.other(number, at));
                        shared += u32::from(far.is_some());
                    }
                }
            }
            assert!(shared > 0, "aucun lac n'en voit un autre");
            // Des nappes entières : les plus petits lacs, et le plus petit qui en voit un autre.
            let mut order: Vec<usize> = (0..new.all.len()).collect();
            order.sort_by_key(|n| (new.all[*n].size.0 * new.all[*n].size.1, *n));
            let twin = order.iter().copied().find(|n| {
                let near = |cell: &(i64, i64)| new.close(*cell).len() > 1;
                new.all[*n].cells.iter().any(near)
            });
            let most = if cfg!(debug_assertions) { 1 } else { 6 };
            let mut chosen: Vec<usize> = order.into_iter().take(most).collect();
            chosen.extend(twin.filter(|n| !chosen.contains(n)));
            for &number in &chosen {
                let sheet = new.sheet(ground, number).expect("une nappe");
                let was = old.sheet(ground, number).expect("une nappe");
                assert_eq!(sheet.wide, was.wide);
                assert!(sheet.surface == was.surface && sheet.laid == was.laid);
                assert!(sheet.laid.contains(&true), "une nappe vide ne prouve rien");
                // Le niveau, autour des seuls lacs dont la nappe est faite : une autre se calculerait.
                let (lake, cell) = (&new.all[number], i64::from(CELL_MM));
                for k in 0..500_i64 {
                    let x = lake.corner.0 * cell + k * 7_919_333 % (lake.size.0 * cell);
                    let y = lake.corner.1 * cell + k * 3_571_117 % (lake.size.1 * cell);
                    let made = new.close((x.div_euclid(cell), y.div_euclid(cell)));
                    if made.iter().all(|n| chosen.contains(&(*n as usize))) {
                        let level = new.level_mm(ground, x, y);
                        assert_eq!(level, old.level_mm(ground, x, y));
                    }
                }
            }
            println!(
                "graine {seed} : {} nappes, {shared} cases vues de deux lacs",
                chosen.len()
            );
        }
    }
}
