//! Les chemins garantis : neuf liaisons entre les dix lieux, sur un sol sous 20° (décision 116).
//!
//! On cherche d'abord la marche la plus douce, puis on abaisse le sol le long d'elle : un col ou un
//! vallon, jamais un remblai qui barrerait l'eau. Les parois et les lacs s'en tiennent à l'écart.

use super::grid::{around, distance_to, round_envelope, step_mm, CELLS, CELL_MM, INNER};
use super::walk::{swim_after, swim_fits, SWIMS};
use std::cmp::Reverse;
use std::collections::BinaryHeap;

/// Une liaison entre deux lieux, par leur rang dans `birthplaces`.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Trail {
    pub from: usize,
    pub to: usize,
    /// Cases du chemin, voisines deux à deux, les deux lieux compris. Celles en mer se nagent.
    pub cells: Vec<u32>,
}

/// Pente que l'on donne au chemin, et pente à partir de laquelle un détour vaut mieux (millièmes).
const TRAIL_PM: i32 = 230;
const EASY_PM: i64 = 260;
/// Pente admise en travers, à une, deux, trois cases du chemin et au-delà (millièmes).
const SIDES_PM: [i32; 5] = [110, 210, 330, 480, 1_000];
const ROUNDS: usize = 3;

/// Trace les neuf chemins et adoucit le sol sous eux. `closed` : cases où un chemin ne passe pas.
pub fn open_trails(
    height: &mut [i32],
    land: &[bool],
    hard: &[i32],
    births: &[usize; 10],
    closed: &[usize],
) -> Vec<Trail> {
    let mut trails = Vec::new();
    for _ in 0..ROUNDS {
        trails = trace(height, land, hard, births, closed);
        lower(height, land, &trails);
    }
    trails
}

/// Distance au chemin le plus proche, en centièmes de case. `lanes` : cases dégagées devant les
/// lieux de naissance, traitées comme un chemin.
pub fn distance_to_trails(trails: &[Trail], lanes: &[usize], land: &[bool]) -> Vec<i32> {
    let mut on = vec![false; CELLS];
    lanes.iter().for_each(|&cell| on[cell] = land[cell]);
    for &cell in trails.iter().flat_map(|trail| &trail.cells) {
        on[cell as usize] = land[cell as usize];
    }
    distance_to(|cell| on[cell])
}

/// Pente du terrain à une case, en millièmes : différences centrées, la mer au niveau 0.
pub fn slope_pm(height: impl Fn(usize) -> i32, cell: usize) -> i64 {
    let sides = around(cell);
    let across = i64::from(height(sides[2]).max(0) - height(sides[1]).max(0));
    let down = i64::from(height(sides[3]).max(0) - height(sides[0]).max(0));
    (across * across + down * down).isqrt() * 500 / i64::from(CELL_MM)
}

/// L'arbre des marches les moins coûteuses entre les dix lieux : un seul Dijkstra part de tous à la
/// fois, et les liaisons se lisent là où deux domaines se touchent (Mehlhorn, 1988).
fn trace(
    height: &[i32],
    land: &[bool],
    hard: &[i32],
    births: &[usize; 10],
    closed: &[usize],
) -> Vec<Trail> {
    const NONE: u32 = u32::MAX;
    let mut dry = land.to_vec();
    closed.iter().for_each(|&cell| dry[cell] = false);
    let shut: Vec<bool> = {
        let mut shut = vec![false; CELLS];
        closed.iter().for_each(|&cell| shut[cell] = true);
        shut
    };
    let toil: Vec<i32> = (0..CELLS)
        .map(|cell| {
            if !INNER.contains(&cell) || !dry[cell] {
                return 3_000;
            }
            let slope = slope_pm(|n| height[n], cell);
            // Un chemin suit la roche tendre : il serpente au lieu de filer sur la grille.
            let rock = i64::from(hard[cell]) * 3 / 2;
            (600 + rock + slope + (slope - EASY_PM).max(0) * 25) as i32
        })
        .collect();
    let mut best = vec![i32::MAX; CELLS * SWIMS];
    let mut back = vec![NONE; CELLS * SWIMS];
    let mut owner = vec![u8::MAX; CELLS];
    let mut open = BinaryHeap::new();
    for (rank, &cell) in births.iter().enumerate() {
        best[cell * SWIMS] = 0;
        owner[cell] = rank as u8;
        open.push(Reverse((0i32, (cell * SWIMS) as u32)));
    }
    // Meilleure jonction de chaque couple de lieux : coût, puis les deux états qui se touchent.
    let mut joins = [[(i32::MAX, NONE, NONE); 10]; 10];
    while let Some(Reverse((far, state))) = open.pop() {
        let at = state as usize;
        let (cell, swim) = (at / SWIMS, at % SWIMS);
        if best[at] < far || !INNER.contains(&cell) {
            continue;
        }
        let mine = owner[cell];
        for (side, n) in around(cell).into_iter().enumerate() {
            if shut[n] {
                continue;
            }
            let Some(next) = swim_after(swim, side, dry[cell], dry[n]) else {
                continue;
            };
            let price = i64::from(step_mm(side)) * i64::from(toil[cell] + toil[n]) / 2_000_000;
            let total = far + price as i32;
            let to = n * SWIMS + next;
            let theirs = owner[n];
            if theirs != u8::MAX && theirs != mine {
                // Deux domaines se touchent : à terre, ou au milieu d'une nage encore assez courte.
                for other in 0..SWIMS {
                    let meet = best[n * SWIMS + other];
                    if meet == i32::MAX || !swim_fits(next, other) {
                        continue;
                    }
                    let (a, b) = (usize::from(mine), usize::from(theirs));
                    let join = (total + meet, state, (n * SWIMS + other) as u32);
                    if a < b {
                        joins[a][b] = joins[a][b].min(join);
                    } else {
                        joins[b][a] = joins[b][a].min((join.0, join.2, join.1));
                    }
                }
                continue;
            }
            if total < best[to] {
                best[to] = total;
                back[to] = state;
                owner[n] = mine;
                open.push(Reverse((total, to as u32)));
            }
        }
    }
    let mut pairs: Vec<_> = (0..10)
        .flat_map(|a| (a + 1..10).map(move |b| (a, b)))
        .map(|(a, b)| (joins[a][b], a, b))
        .filter(|(join, _, _)| join.0 != i32::MAX)
        .collect();
    pairs.sort_unstable();
    let mut group: [usize; 10] = std::array::from_fn(|rank| rank);
    let mut trails = Vec::new();
    for ((_, near, far), from, to) in pairs {
        let (keep, drop) = (group[from], group[to]);
        if keep == drop {
            continue;
        }
        group
            .iter_mut()
            .filter(|g| **g == drop)
            .for_each(|g| *g = keep);
        let walk = |mut state: u32| {
            let mut cells = Vec::new();
            while state != NONE {
                cells.push(state / SWIMS as u32);
                state = back[state as usize];
            }
            cells
        };
        let mut cells = walk(near);
        cells.reverse();
        cells.extend(walk(far));
        trails.push(Trail { from, to, cells });
    }
    trails
}

/// Abaisse le sol sous les chemins, puis raccorde les versants.
fn lower(height: &mut [i32], land: &[bool], trails: &[Trail]) {
    const HIGH: i32 = 1 << 28;
    let mut roof = vec![HIGH; CELLS];
    for trail in trails {
        let mut line: Vec<i32> = trail
            .cells
            .iter()
            .map(|&cell| height[cell as usize].min(roof[cell as usize]).max(0))
            .collect();
        let climb = |k: usize| {
            let (a, b) = (trail.cells[k] as usize, trail.cells[k + 1] as usize);
            let side = around(a).iter().position(|&n| n == b).unwrap_or(0);
            step_mm(side) / 1_000 * TRAIL_PM
        };
        for k in 1..line.len() {
            line[k] = line[k].min(line[k - 1] + climb(k - 1));
        }
        for k in (1..line.len()).rev() {
            line[k - 1] = line[k - 1].min(line[k] + climb(k - 1));
        }
        for (&cell, &level) in trail.cells.iter().zip(&line) {
            let cell = cell as usize;
            if land[cell] {
                roof[cell] = roof[cell].min(level.max(20));
            }
        }
    }
    let far = distance_to_trails(trails, &[], land);
    let slope: Vec<i32> = far
        .iter()
        .map(|&far| {
            let k = (far / 100).clamp(0, 5) as usize;
            let (a, b) = (SIDES_PM[k.saturating_sub(1).min(4)], SIDES_PM[k.min(4)]);
            (a + (b - a) * (far % 100) / 100) * (CELL_MM / 1_000)
        })
        .collect();
    for _ in 0..2 {
        round_envelope(&mut roof, land, &slope);
    }
    for cell in INNER {
        if land[cell] {
            height[cell] = height[cell].min(roof[cell]).max(20);
        }
    }
}
