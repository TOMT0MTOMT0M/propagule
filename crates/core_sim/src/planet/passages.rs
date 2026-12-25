//! Les liaisons entre les terres (règle 4) : des îlots là où la mer est la plus étroite et la moins
//! profonde, pour que toute grande terre se rejoigne à pied et par des nages courtes.

use super::grid::{around, distance_to, layered, step_mm, CELLS, COLUMNS, INNER, ROWS};
use super::shore::{fill_small_seas, groups, islet, islet_edges};
use crate::Rng;
use std::cmp::Reverse;
use std::collections::BinaryHeap;

/// Une terre de plus de 10 km² est reliée aux autres.
const LARGE: usize = 4_341;
/// Nage la plus longue entre deux îlots, de centre à centre : sous les 200 m de la règle 4.
const SWIM_MM: i32 = 190_000;
/// Aucune liaison à moins de tant de cases des bords nord et sud.
const EDGE: usize = 24;

pub struct Links {
    /// Cases des grandes terres : là seulement naissent les joueurs.
    pub main: Vec<bool>,
    /// Cases de mer de chaque liaison.
    pub seas: Vec<usize>,
}

/// Relie les grandes terres. `field` est le champ de la côte, positif à terre ; il ne peut que
/// monter.
pub fn join_lands(field: &mut [i32], real: &[i32], rng: &mut Rng) -> Links {
    let mut owner = vec![u8::MAX; CELLS];
    let mut lands = groups(|cell| field[cell] > 0);
    lands.retain(|land| land.len() >= LARGE);
    for (rank, land) in lands.iter().enumerate() {
        land.iter().for_each(|&cell| owner[cell] = rank as u8);
    }
    let main: Vec<bool> = owner.iter().map(|&o| o != u8::MAX).collect();
    let paths = crossings(field, real, owner, lands.len(), rng);
    let mut near = vec![false; CELLS];
    for &cell in paths.iter().flatten() {
        near[cell] = true;
    }
    let far = distance_to(|cell| near[cell]);
    strew(field, &far, rng);
    let rough = islet_edges(rng);
    for path in &paths {
        step_stones(field, &rough, path, rng);
    }
    fill_small_seas(field, |cell| far[cell] < 700);
    let seas = paths
        .iter()
        .map(|path| path.iter().filter(|&&c| !main[c]).count());
    Links {
        seas: seas.collect(),
        main,
    }
}

/// Les traversées les moins coûteuses qui relient toutes les terres : un Dijkstra part de toutes à
/// la fois, puis l'arbre couvrant des jonctions (Mehlhorn, 1988).
fn crossings(
    field: &[i32],
    real: &[i32],
    mut owner: Vec<u8>,
    count: usize,
    rng: &mut Rng,
) -> Vec<Vec<usize>> {
    // Un bruit lent courbe le tracé : un arc, pas une ligne droite.
    let curl = layered(rng, &[(56, 70), (24, 50)]);
    let toil = |cell: usize| {
        let deep = -real[cell].clamp(-5_000, 0) / 45;
        if field[cell] > 0 {
            5
        } else {
            100 + deep + (curl[cell] + 4_096).max(0) * 200 / 4_096
        }
    };
    let mut best = vec![i32::MAX; CELLS];
    let mut back = vec![usize::MAX; CELLS];
    let mut open = BinaryHeap::new();
    for cell in INNER {
        if owner[cell] != u8::MAX {
            best[cell] = 0;
            open.push(Reverse((0i32, cell)));
        }
    }
    let mut joins = vec![(i32::MAX, 0, 0); count * count];
    while let Some(Reverse((far, cell))) = open.pop() {
        let row = cell / COLUMNS;
        if best[cell] < far || !(EDGE..ROWS - EDGE).contains(&row) {
            continue;
        }
        for (side, next) in around(cell).into_iter().enumerate() {
            let total = far + toil(next) * (step_mm(side) / 1_000) / 48;
            let (mine, theirs) = (owner[cell], owner[next]);
            if theirs != u8::MAX && theirs != mine {
                let (a, b) = (mine.min(theirs) as usize, mine.max(theirs) as usize);
                let join = (far.saturating_add(best[next]), cell, next);
                joins[a * count + b] = joins[a * count + b].min(join);
            } else if total < best[next] {
                best[next] = total;
                back[next] = cell;
                owner[next] = mine;
                open.push(Reverse((total, next)));
            }
        }
    }
    let mut pairs: Vec<_> = joins
        .iter()
        .enumerate()
        .map(|(pair, &join)| (join, pair))
        .collect();
    pairs.retain(|(join, _)| join.0 != i32::MAX);
    pairs.sort_unstable();
    let mut group: Vec<usize> = (0..count).collect();
    let mut paths = Vec::new();
    for ((_, near, far), pair) in pairs {
        let (keep, drop) = (group[pair / count], group[pair % count]);
        if keep == drop {
            continue;
        }
        group
            .iter_mut()
            .filter(|g| **g == drop)
            .for_each(|g| *g = keep);
        let walk = |mut cell: usize| {
            let mut cells = Vec::new();
            while cell != usize::MAX {
                cells.push(cell);
                cell = back[cell];
            }
            cells
        };
        let mut path = walk(near);
        path.reverse();
        path.extend(walk(far));
        paths.push(path);
    }
    paths
}

/// Un haut-fond le long des traversées : de longues îles, posées d'un côté ou de l'autre, qui en
/// tiennent plus de la moitié.
fn strew(field: &mut [i32], far: &[i32], rng: &mut Rng) {
    let lumps = layered(rng, &[(42, 60), (21, 55), (7, 40)]);
    for cell in INNER {
        if far[cell] < 1_600 {
            let rise = lumps[cell] * 1_100 / 4_096 + 90 - far[cell] * 42 / 100;
            field[cell] = field[cell].max(rise);
        }
    }
}

/// Un îlot partout où la nage resterait trop longue.
fn step_stones(field: &mut [i32], rough: &[i32], path: &[usize], rng: &mut Rng) {
    let mut swim = 0;
    for pair in path.windows(2) {
        let (cell, next) = (pair[0], pair[1]);
        let side = around(cell).iter().position(|&n| n == next).unwrap_or(4);
        let step = step_mm(side);
        if field[cell] > 0 {
            swim = 0;
        } else if swim + step > SWIM_MM {
            islet(field, rough, cell, rng);
            swim = 0;
        }
        swim += step;
    }
}

/// Une île trop petite pour y tenir disparaît : elle ne serait qu'un pixel perdu en mer.
pub fn sink_specks(land: &mut [bool], least: usize) {
    for island in groups(|cell| land[cell]) {
        if island.len() < least {
            for &cell in &island {
                land[cell] = false;
            }
        }
    }
}
