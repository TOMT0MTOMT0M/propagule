//! Marche à travers le monde : qui rejoint qui, sous une pente donnée et par des nages courtes
//! (règle 4, décision 116).

use super::grid::{around, step_mm, CELLS, INNER};
use super::map::{Water, WorldMap};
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
