//! Marche à travers le monde : qui rejoint qui, sous une pente donnée et par des nages courtes
//! (règle 4, décision 116).

use super::grid::{around, step_mm, CELLS, COLUMNS, INNER};
use super::map::{Water, WorldMap, PROVINCE_CELLS, PROVINCE_COLUMNS};
use super::trails::slope_pm;
use std::cmp::Reverse;
use std::collections::BinaryHeap;

/// Nage la plus longue, en mètres, de rive à rive.
pub const LONGEST_SWIM_M: i32 = 200;
/// Pente admise entre deux lieux voisins : tan 20°, en millièmes.
pub const EASY_CLIMB: i32 = 363;
/// Pente qu'aucun passage obligé ne dépasse : tan 30°, en millièmes.
pub const HARD_CLIMB: i32 = 577;
/// Une nage se compte en pas droits (0 à 4) et diagonaux (0 à 2).
const STRAIGHT: usize = 5;
pub(super) const SWIMS: usize = STRAIGHT * 3;

/// Nage en cours après un pas vers la voisine de rang `side` ; 0 à pied sec, rien si elle devient
/// trop longue. De centre à centre : la nage comptée est un peu plus longue que la vraie.
pub(super) fn swim_after(swim: usize, side: usize, here: bool, there: bool) -> Option<usize> {
    if here && there {
        return Some(0);
    }
    let next = swim + if side < 4 { 1 } else { STRAIGHT };
    let fits = swim % STRAIGHT + 1 < STRAIGHT || side >= 4;
    (fits && swim_length(next) <= LONGEST_SWIM_M).then_some(if there { 0 } else { next })
}

fn swim_length(swim: usize) -> i32 {
    (swim % STRAIGHT) as i32 * 48 + (swim / STRAIGHT) as i32 * 68
}

/// Deux nages mises bout à bout tiennent-elles dans la plus longue permise ?
pub(super) fn swim_fits(a: usize, b: usize) -> bool {
    swim_length(a) + swim_length(b) <= LONGEST_SWIM_M
}

/// Distance de marche depuis une case, en mètres ; `None` là où l'on n'arrive pas.
pub struct Reach {
    metres: Vec<i32>,
}

impl Reach {
    pub fn to(&self, cell: usize) -> Option<i32> {
        (self.metres[cell] != i32::MAX).then_some(self.metres[cell])
    }
}

impl WorldMap {
    /// On tient debout sur la terre et sur la banquise, pas sur l'eau.
    pub fn is_ground(&self, cell: usize) -> bool {
        match self.waters()[cell] {
            Water::Land | Water::River => true,
            Water::Sea => self.altitudes_mm()[cell] > 0,
            Water::Lake => false,
        }
    }

    /// Plus courts chemins à pied depuis `start`, là où la pente du terrain et celle du pas restent
    /// sous `climb`, une tangente en millièmes ([`EASY_CLIMB`], [`HARD_CLIMB`]) : longer un versant
    /// raide ne le contourne pas (`docs/systemes/pentes.md`). Dijkstra, la nage en cours fait
    /// partie de l'état.
    pub fn walk_from(&self, start: usize, climb: i32) -> Reach {
        let height = self.altitudes_mm();
        let ground: Vec<bool> = (0..CELLS).map(|cell| self.is_ground(cell)).collect();
        let fits: Vec<bool> = (0..CELLS)
            .map(|cell| {
                let steep = |cell| slope_pm(|n| height[n], cell) > i64::from(climb);
                cell == start || !ground[cell] || !INNER.contains(&cell) || !steep(cell)
            })
            .collect();
        let mut best = vec![i32::MAX; CELLS * SWIMS];
        let mut open = BinaryHeap::new();
        best[start * SWIMS] = 0;
        open.push(Reverse((0i32, (start * SWIMS) as u32)));
        while let Some(Reverse((far, state))) = open.pop() {
            let state = state as usize;
            if best[state] < far {
                continue;
            }
            let (cell, swim) = (state / SWIMS, state % SWIMS);
            if !INNER.contains(&cell) {
                continue;
            }
            for (side, n) in around(cell).into_iter().enumerate() {
                let step = step_mm(side);
                let rise = i64::from((height[n] - height[cell]).abs());
                let steep = rise * 1000 > i64::from(step) * i64::from(climb);
                if !fits[n] || (ground[cell] && ground[n] && steep) {
                    continue;
                }
                let Some(next) = swim_after(swim, side, ground[cell], ground[n]) else {
                    continue;
                };
                let to = n * SWIMS + next;
                let total = far + (step + 500) / 1000;
                if total < best[to] {
                    best[to] = total;
                    open.push(Reverse((total, to as u32)));
                }
            }
        }
        Reach {
            metres: best
                .as_chunks::<SWIMS>()
                .0
                .iter()
                .map(|states| states.iter().copied().min().unwrap_or(i32::MAX))
                .collect(),
        }
    }
}

impl WorldMap {
    /// Pour chaque province : passe-t-on à pied chez la voisine de l'est, puis du sud ?
    /// ([`super::Province::by_land`])
    pub(super) fn land_borders(&self) -> [[bool; 2]; 32] {
        let height = self.altitudes_mm();
        let gentle = |cell| slope_pm(|n| height[n], cell) <= i64::from(HARD_CLIMB);
        let firm: Vec<bool> = (0..CELLS)
            .map(|cell| self.is_ground(cell) && INNER.contains(&cell) && gentle(cell))
            .collect();
        let dry: Vec<bool> = (0..CELLS)
            .map(|cell| firm[cell] && self.waters()[cell] != Water::Sea)
            .collect();
        let home: [Option<usize>; 32] = std::array::from_fn(|index| self.largest_land(&dry, index));
        std::array::from_fn(|index| {
            let (column, row) = (index % PROVINCE_COLUMNS, index / PROVINCE_COLUMNS);
            let east = row * PROVINCE_COLUMNS + (column + 1) % PROVINCE_COLUMNS;
            [east, index + PROVINCE_COLUMNS].map(|other| {
                let (Some(from), Some(&Some(to))) = (home[index], home.get(other)) else {
                    return false;
                };
                // Un pied sur le sol, ou une nage en cours dans une eau quelconque.
                let enter = |cell: usize, swim: usize, side: usize, n: usize| {
                    let open = INNER.contains(&n) && (firm[n] || !self.is_ground(n));
                    let inside = [index, other].contains(&province_of(n));
                    let next = swim_after(swim, side, firm[cell], firm[n]);
                    next.filter(|_| open && inside)
                };
                let mut seen = vec![false; CELLS * SWIMS];
                self.spread(from, enter, &mut seen);
                seen[to * SWIMS]
            })
        })
    }

    /// Une case du plus grand morceau de terre d'une province où l'on marche à pied sec.
    fn largest_land(&self, dry: &[bool], index: usize) -> Option<usize> {
        let enter = |_: usize, _: usize, _: usize, n: usize| {
            (dry[n] && province_of(n) == index).then_some(0)
        };
        let mut seen = vec![false; CELLS * SWIMS];
        let mut best = None;
        for cell in (0..CELLS).filter(|&cell| province_of(cell) == index) {
            if dry[cell] && !seen[cell * SWIMS] {
                let size = self.spread(cell, enter, &mut seen);
                if best.is_none_or(|(most, _)| size > most) {
                    best = Some((size, cell));
                }
            }
        }
        best.map(|(_, cell)| cell)
    }

    /// Marque ce qu'on rejoint depuis `start` sous 30° (case et nage en cours), et en rend le
    /// nombre. `enter` dit si l'on passe d'une case à sa voisine, et dans quelle nage.
    fn spread(
        &self,
        start: usize,
        enter: impl Fn(usize, usize, usize, usize) -> Option<usize>,
        seen: &mut [bool],
    ) -> usize {
        let height = self.altitudes_mm();
        let mut found = vec![start * SWIMS];
        seen[start * SWIMS] = true;
        let mut next = 0;
        while let Some(&state) = found.get(next) {
            next += 1;
            let (cell, swim) = (state / SWIMS, state % SWIMS);
            for (side, n) in around(cell).into_iter().enumerate() {
                let Some(after) = enter(cell, swim, side, n) else {
                    continue;
                };
                let rise = i64::from((height[n] - height[cell]).abs());
                let steep = rise * 1000 > i64::from(step_mm(side)) * i64::from(HARD_CLIMB);
                let on_foot = self.is_ground(cell) && self.is_ground(n);
                let to = n * SWIMS + after;
                if !seen[to] && !(on_foot && steep) {
                    seen[to] = true;
                    found.push(to);
                }
            }
        }
        found.len()
    }
}

fn province_of(cell: usize) -> usize {
    let (column, row) = (cell % COLUMNS, cell / COLUMNS);
    row / PROVINCE_CELLS * PROVINCE_COLUMNS + column / PROVINCE_CELLS
}
