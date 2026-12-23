//! Marche à travers le monde : qui rejoint qui, sous 30° et par des nages courtes (règle 4).

use super::grid::{around, step_mm, CELLS, INNER};
use super::map::{Water, WorldMap};
use std::cmp::Reverse;
use std::collections::BinaryHeap;

/// Nage la plus longue, en mètres, de rive à rive.
pub const LONGEST_SWIM_M: i32 = 200;
/// Montée admise à pied : tan 30°, en millièmes.
const CLIMB: i64 = 577;
/// Une nage se compte en pas droits (0 à 4) et diagonaux (0 à 2).
const STRAIGHT: usize = 5;
const SWIMS: usize = STRAIGHT * 3;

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

    /// Plus courts chemins à pied depuis `start` (Dijkstra, la nage en cours fait partie de
    /// l'état).
    pub fn walk_from(&self, start: usize) -> Reach {
        let height = self.altitudes_mm();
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
            let ground = self.is_ground(cell);
            for (side, n) in around(cell).into_iter().enumerate() {
                let step = step_mm(side);
                let next_ground = self.is_ground(n);
                let rise = i64::from((height[n] - height[cell]).abs());
                if ground && next_ground && rise * 1000 > i64::from(step) * CLIMB {
                    continue;
                }
                let mut next = 0;
                if !(ground && next_ground) {
                    // De centre à centre : la nage comptée est un peu plus longue que la vraie.
                    let (straight, slanted) = (swim % STRAIGHT, swim / STRAIGHT);
                    let (straight, slanted) = if side < 4 {
                        (straight + 1, slanted)
                    } else {
                        (straight, slanted + 1)
                    };
                    if straight as i32 * 48 + slanted as i32 * 68 > LONGEST_SWIM_M {
                        continue;
                    }
                    if !next_ground {
                        next = slanted * STRAIGHT + straight;
                    }
                }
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
