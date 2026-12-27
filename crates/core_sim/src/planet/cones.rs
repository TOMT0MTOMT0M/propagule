//! Les volcans sur le relief : un socle en pente douce, un cône de scories à son sommet, et des
//! coulées qui suivent la pente. Le pays volcanique est leur empreinte, pas un disque.

use super::grid::{around, disc, layered, step_mm, CELLS, CELL_MM, COLUMNS, INNER, ROWS};
use super::relief::Continents;
use crate::Rng;

/// Pente du cône (28°, près du repos des scories) et du socle, en millièmes.
const CINDER_PM: i32 = 530;
const APRON_PM: i32 = 95;
/// Bord du cratère, en centièmes de case, et sa profondeur.
const RIM: i32 = 100;
const CRATER_MM: i32 = 9_000;
/// Coulées par volcan, et leur portée en centièmes de son rayon.
const FLOWS: usize = 5;
const FLOW_REACH: i32 = 165;

/// Pied du cône d'un volcan de tel rayon, en centièmes de case.
pub fn foot(wide: i32) -> i32 {
    RIM + 46 * wide
}

/// Lève les cônes sur le relief érodé, et la pente que leurs versants peuvent tenir.
pub fn raise(height: &mut [i32], talus: &mut [i32], world: &Continents, rng: &mut Rng) {
    let shape = layered(rng, &[(8, 60), (4, 40)]);
    let mut lift = vec![0; CELLS];
    for &(center, wide) in &world.volcanoes {
        let (foot, apron) = (foot(wide), 130 * wide);
        for (cell, far) in disc(center, apron / 100 + 1) {
            let far = (far * 10_000).isqrt();
            // Un bord inégal, sauf au cratère.
            let far = far + (far - RIM).max(0) * shape[cell] / 4_096 / 4;
            let base = (apron - far).max(0) * (CELL_MM / 1_000) * APRON_PM / 100;
            let cone = (foot - far.max(RIM)).max(0) * (CELL_MM / 1_000) * CINDER_PM / 100;
            let crater = if cell == center { CRATER_MM } else { 0 };
            // Les volcans d'un même arc ne s'empilent pas.
            lift[cell] = lift[cell].max(base + cone - crater);
            if cone > 0 {
                talus[cell] = talus[cell].max(CELL_MM / 1_000 * (CINDER_PM + 60));
            }
        }
    }
    for cell in (0..CELLS).filter(|&cell| world.land[cell]) {
        // Au bord de la mer, le cône s'efface sur deux cases.
        let part = (world.reach[cell] / (CELL_MM / 100)).clamp(0, 200);
        height[cell] += lift[cell] / 200 * part;
    }
    for &(center, wide) in &world.volcanoes {
        rest(height, &world.land, center, foot(wide) / 100 + 3);
    }
}

/// Le cône s'ajoute à un versant déjà penché : ce qui dépasse le repos des scories s'éboule.
fn rest(height: &mut [i32], land: &[bool], center: usize, reach: i32) {
    const SWEEPS: usize = 8;
    for _ in 0..SWEEPS {
        for (cell, _) in disc(center, reach).filter(|&(cell, _)| land[cell]) {
            let sides = around(cell).into_iter().enumerate();
            let most = sides.map(|(side, n)| height[n].max(0) + step_mm(side) / 1_000 * CINDER_PM);
            height[cell] = height[cell].min(most.min().unwrap_or(i32::MAX));
        }
    }
}

/// Le pays volcanique : le cône et ses cendres, puis les coulées jusqu'où la pente les mène.
/// `damp` : le bruit qui déforme le bord des cendres.
pub fn lava(world: &Continents, height: &[i32], damp: &[i32]) -> Vec<bool> {
    let mut hot = vec![false; CELLS];
    for &(center, wide) in &world.volcanoes {
        for (cell, far) in disc(center, wide * 13 / 10) {
            let edge = wide * 92 + wide * 38 * damp[cell] / 4_096;
            hot[cell] |= far * 10_000 <= edge.max(wide * 75 + 25).pow(2);
        }
        for turn in 0..FLOWS {
            flow_down(&mut hot, height, damp, center, wide, turn);
        }
    }
    hot
}

/// Une coulée : du bord du cratère vers le bas, large de deux ou trois cases, plus mince au bout.
fn flow_down(
    hot: &mut [bool],
    height: &[i32],
    damp: &[i32],
    center: usize,
    wide: i32,
    turn: usize,
) {
    let angle = (turn * 65_536 / FLOWS) as u16;
    let angle = angle.wrapping_add((damp[center] * 4) as i16 as u16);
    let mut at = super::view::beyond(center, angle, foot(wide));
    let away = |cell: usize| {
        let dx = super::grid::column_gap(center % COLUMNS, cell % COLUMNS);
        let dy = (cell / COLUMNS) as i32 - (center / COLUMNS) as i32;
        ((dx * dx + dy * dy) * 10_000).isqrt()
    };
    let limit = wide * FLOW_REACH;
    loop {
        let far = away(at);
        if far >= limit || !INNER.contains(&at) || !(2..ROWS - 2).contains(&(at / COLUMNS)) {
            return;
        }
        hot[at] = true;
        if far * 4 < limit * 3 {
            around(at)[..4]
                .iter()
                .for_each(|&n| hot[n] |= away(n) < limit);
        }
        // Toujours plus loin du cratère : la coulée ne tourne pas en rond.
        let next = around(at).into_iter().filter(|&n| away(n) > far);
        match next.min_by_key(|&n| (height[n], n)) {
            Some(n) if height[n] <= height[at] => at = n,
            _ => return,
        }
    }
}
