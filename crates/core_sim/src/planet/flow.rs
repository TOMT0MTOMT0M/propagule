//! Écoulement de l'eau : inondation depuis la mer, sens des eaux, débit.
//!
//! L'inondation par file de priorité est écrite d'après Barnes, Lehman et Mulla (2014) : on part
//! de la mer et on avance toujours par la case la plus basse. Chaque case reçoit le niveau à
//! partir duquel elle se vide ; ce niveau monte d'un millimètre au moins par case, donc l'eau a
//! toujours un chemin qui descend.

use super::grid::{around, CELLS, COLUMNS, INNER};
use std::cmp::Reverse;
use std::collections::BinaryHeap;

pub struct Flow {
    /// Cases de terre, l'aval toujours avant l'amont.
    pub order: Vec<u32>,
    /// Case où va l'eau ; une case de mer se vide en elle-même.
    pub receiver: Vec<u32>,
    /// Niveau de l'eau une fois les cuvettes pleines, en millimètres (0 en mer).
    pub level: Vec<i32>,
}

/// `height` en millimètres. Les cases hors de `land` sont la mer, au niveau 0.
pub fn flood(height: &[i32], land: &[bool]) -> Flow {
    let mut level = vec![0i32; CELLS];
    let mut seen: Vec<bool> = land.iter().map(|&dry| !dry).collect();
    let mut order = Vec::with_capacity(CELLS / 3);
    // Clé : niveau puis indice, ce qui départage les égalités.
    let mut open: BinaryHeap<Reverse<u64>> = BinaryHeap::with_capacity(CELLS / 16);
    let key = |level: i32, cell: usize| Reverse((level as u64) << 32 | cell as u64);
    for cell in INNER {
        if land[cell] && around(cell).iter().any(|&n| !land[n]) {
            seen[cell] = true;
            level[cell] = height[cell].max(1);
            open.push(key(level[cell], cell));
        }
    }
    while let Some(Reverse(next)) = open.pop() {
        let cell = (next & 0xFFFF_FFFF) as usize;
        order.push(cell as u32);
        let floor = level[cell] + 1;
        for n in around(cell) {
            if !seen[n] {
                seen[n] = true;
                level[n] = height[n].max(floor);
                open.push(key(level[n], n));
            }
        }
    }
    let receiver = receivers(&level, land);
    Flow {
        order,
        receiver,
        level,
    }
}

/// La plus forte descente sur la surface inondée.
fn receivers(level: &[i32], land: &[bool]) -> Vec<u32> {
    let mut receiver: Vec<u32> = (0..CELLS as u32).collect();
    for cell in INNER {
        if !land[cell] {
            continue;
        }
        let mut best = 0i64;
        for (side, n) in around(cell).into_iter().enumerate() {
            // Le côté se tire au hasard, à la mesure de la pente (méthode Rho8, Fairfield et
            // Leymarie, 1991) : l'eau suit en moyenne la vraie pente, pas les huit directions.
            let luck = waver(cell, side);
            let weight = if side < 4 {
                256 - luck
            } else {
                128 * 256 / (256 - 2 * luck)
            };
            let drop = i64::from(level[cell] - level[n]) * weight;
            if drop > best {
                best = drop;
                receiver[cell] = n as u32;
            }
        }
    }
    receiver
}

/// De 0 à 63, figé pour un couple case et côté.
fn waver(cell: usize, side: usize) -> i64 {
    let mixed = (cell * 8 + side) as u64;
    (mixed.wrapping_mul(0x9E37_79B9_7F4A_7C15) >> 58) as i64
}

impl Flow {
    /// Somme de `source` sur tout l'amont, la case comprise.
    pub fn gather(&self, source: impl Fn(usize) -> i32) -> Vec<i32> {
        let mut total = vec![0i32; CELLS];
        for &cell in self.order.iter().rev() {
            let cell = cell as usize;
            total[cell] += source(cell);
            let below = self.receiver[cell] as usize;
            total[below] += total[cell];
        }
        total
    }
}

/// Une case de terre est-elle à l'intérieur de la grille ? Les bords sont toujours en mer.
pub fn borders_are_sea(land: &[bool]) -> bool {
    land[..COLUMNS].iter().all(|&dry| !dry) && land[CELLS - COLUMNS..].iter().all(|&dry| !dry)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_basin_fills_to_its_lowest_outlet_and_drains_to_the_sea() {
        // Île de 9 × 9 cases, plateau à 50 m, cuvette au centre, une encoche à 20 m.
        let at = |x: usize, y: usize| (100 + y) * COLUMNS + 200 + x;
        let mut land = vec![false; CELLS];
        let mut height = vec![-5_000; CELLS];
        for y in 0..9 {
            for x in 0..9 {
                land[at(x, y)] = true;
                let inside = (2..7).contains(&x) && (2..7).contains(&y);
                height[at(x, y)] = if inside { 5_000 } else { 50_000 };
            }
        }
        height[at(4, 0)] = 20_000;
        height[at(4, 1)] = 20_000;
        let flow = flood(&height, &land);
        assert!((20_000..20_010).contains(&flow.level[at(4, 4)]));
        assert_eq!(flow.order.len(), 81);
        let mut cell = at(6, 6);
        while land[cell] {
            let below = flow.receiver[cell] as usize;
            assert!(flow.level[below] < flow.level[cell]);
            cell = below;
        }
    }
}
