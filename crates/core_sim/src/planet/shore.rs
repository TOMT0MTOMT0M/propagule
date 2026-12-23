//! Le rivage : un trait de côte lisse, puis une bande en pente douce de part et d'autre.
//!
//! La vraie côte n'est connue qu'à une case près (48 m). On en tire un champ continu, positif à
//! terre, déplacé par un bruit fixe : baies et caps sont les mêmes pour toutes les graines, hors
//! des passages. La distance à sa ligne zéro donne ensuite l'altitude du rivage, donc le niveau 0
//! passe là où passe cette ligne, entre les centres des cases.

use super::grid::{
    around, blur, curve, disc, layered, noise, CELLS, CELL_MM, COLUMNS, INNER, ROWS,
};
use super::places::birth_cells;
use crate::Rng;
use creature_core::cell::angle::{cos, sin, UNIT};

/// Tirage du trait de côte, le même pour toutes les graines.
const COAST_SHAPE: u64 = 0x43_4F_41_53_54;
/// Baies et caps : maille en cases, écart de la côte en centièmes de case.
const BAYS: &[(usize, i32)] = &[(16, 70), (8, 110), (4, 85)];
/// Au-delà de cette altitude ou profondeur réelle (m), une case compte comme pleine terre ou
/// pleine mer ; en deçà, la côte passe plus près de la case basse.
const FULL_M: i32 = 150;
/// Une île réelle plus petite que cela garde sa place, quel que soit le bruit.
const SMALL_ISLAND: usize = 12;
/// Une mer fermée plus petite que cela devient de la terre.
const SMALL_SEA: usize = 80;

/// Pente du rivage, en millièmes, selon l'avancée de la côte en mer (mètres) : baies, côtes
/// droites, caps.
const BEACHES: &[(i32, i32)] = &[(-30, 38), (0, 55), (14, 85), (40, 190)];
/// Haut de la plage et pied de la pente douce sous l'eau, en millimètres.
const BEACH_TOP: i32 = 3_500;
const BEACH_FOOT: i32 = 3_000;
/// Largeur (mm) sur laquelle le relief reprend derrière la plage.
const BACKSHORE: i32 = 170_000;
/// Pente du fond au-delà de la pente douce, en millièmes.
const SEA_BED: i32 = 94;

/// Champ de la côte, en centièmes de case, positif à terre.
pub fn outline(real: &[i32], land: &[bool]) -> Vec<i32> {
    let mut field: Vec<i32> = real
        .iter()
        .zip(land)
        .map(|(&metres, &dry)| {
            let much = metres.abs().clamp(FULL_M / 2, FULL_M) * 100;
            if dry {
                much
            } else {
                -much
            }
        })
        .collect();
    soften(&mut field);
    field = distance_mm(&field);
    let bays = layered(&mut Rng::new(COAST_SHAPE), BAYS);
    for (value, bay) in field.iter_mut().zip(&bays) {
        *value = *value / (CELL_MM / 100) + bay * 100 / 4_096;
    }
    let raise = |field: &mut [i32], center: usize, reach: i32| {
        for (cell, far) in disc(center, reach / 100 + 2) {
            let edge = reach + bays[cell] * 12 / 4_096;
            field[cell] = field[cell].max(edge - (far * 10_000).isqrt());
        }
    };
    for island in groups(|cell| land[cell]) {
        if island.len() <= SMALL_ISLAND {
            for cell in island {
                raise(&mut field, cell, 85);
            }
        }
    }
    for center in birth_cells() {
        raise(&mut field, center, 460);
    }
    fill_small_seas(&mut field, |_| true);
    for x in 0..COLUMNS {
        field[x] = -100;
        field[CELLS - COLUMNS + x] = -100;
    }
    field
}

/// Comble les petites mers fermées dont toutes les cases vérifient `allowed`.
pub fn fill_small_seas(field: &mut [i32], allowed: impl Fn(usize) -> bool) {
    for sea in groups(|cell| field[cell] <= 0) {
        let closed = |&cell: &usize| {
            let row = cell / COLUMNS;
            row > 1 && row < ROWS - 2 && allowed(cell)
        };
        if sea.len() < SMALL_SEA && sea.iter().all(closed) {
            for cell in sea {
                field[cell] = 30;
            }
        }
    }
}

/// Îlot en deux lobes allongés, tournés au hasard, au bord irrégulier. Sa case centrale est
/// toujours à terre, et il ne dépasse pas six cases.
pub fn islet(field: &mut [i32], rough: &[i32], center: usize, rng: &mut Rng) {
    let turn = |rng: &mut Rng| {
        let angle = (rng.next_u64() >> 48) as u16;
        (cos(angle), sin(angle))
    };
    let lobes: [_; 2] = std::array::from_fn(|k| {
        let long = rng.range(130, 260) - 40 * k as i32;
        let short = (long * rng.range(40, 65) / 100).max(75);
        // Le second lobe part du bord du premier.
        let (away, far) = (turn(rng), 150 * k as i32);
        let shift = (away.0 * far / UNIT, away.1 * far / UNIT);
        (long, short, shift, turn(rng))
    });
    for (cell, _) in disc(center, 6) {
        let x = super::grid::column_gap(center % COLUMNS, cell % COLUMNS) * 100;
        let y = ((cell / COLUMNS) as i32 - (center / COLUMNS) as i32) * 100;
        let mut inside = if cell == center { 40 } else { i32::MIN };
        for (long, short, shift, (c, s)) in lobes {
            let (x, y) = (x - shift.0, y - shift.1);
            // Écarts le long du lobe et en travers, en millièmes de ses demi-axes.
            let along = (x * c + y * s) / UNIT * 1_000 / long;
            let across = (y * c - x * s) / UNIT * 1_000 / short;
            let far = (along * along + across * across).isqrt();
            inside = inside.max((1_000 - far) * short / 1_000 + rough[cell] * 80 / 4_096);
        }
        field[cell] = field[cell].max(inside);
    }
}

/// Bruit du bord des îlots, tiré par la graine.
pub fn islet_edges(rng: &mut Rng) -> Vec<i32> {
    noise(rng, 4)
}

/// Distance signée à la ligne zéro de `field`, en millimètres, positive à terre. Exacte entre deux
/// cases de signe contraire, puis propagée par balayages (équation eikonale, Zhao, 2005) : ses
/// lignes de niveau sont rondes autour d'un cap, sans pans coupés.
pub fn distance_mm(field: &[i32]) -> Vec<i32> {
    const FAR: i32 = i32::MAX / 4;
    let mut far = vec![FAR; CELLS];
    let mut fixed = vec![false; CELLS];
    let dry = |cell: usize| field[cell] > 0;
    for cell in INNER {
        let sides = around(cell);
        if !sides[..4].iter().any(|&n| dry(n) != dry(cell)) {
            continue;
        }
        // Descente du champ vers la côte, sur chaque axe ; la distance est la valeur sur la pente.
        let here = i64::from(field[cell].abs());
        let fall = |n: usize| {
            let there = i64::from(field[n].abs());
            here + if dry(n) == dry(cell) { -there } else { there }
        };
        let across = fall(sides[1]).max(fall(sides[2])).max(0);
        let down = fall(sides[0]).max(fall(sides[3])).max(0);
        let slope = (across * across + down * down).isqrt().max(1);
        let near = here * i64::from(CELL_MM) / slope;
        far[cell] = near.max(1) as i32;
        fixed[cell] = true;
    }
    let step = i64::from(CELL_MM);
    let mut relax = |cell: usize| {
        if fixed[cell] {
            return;
        }
        let sides = around(cell);
        let a = i64::from(far[sides[1]].min(far[sides[2]]));
        let b = i64::from(far[sides[0]].min(far[sides[3]]));
        let gap = (a - b).abs();
        let next = if gap >= step {
            a.min(b) + step
        } else {
            (a + b + (2 * step * step - gap * gap).isqrt()) / 2
        };
        far[cell] = far[cell].min(next as i32);
    };
    for _ in 0..2 {
        INNER.for_each(&mut relax);
        INNER.rev().for_each(&mut relax);
        for y in 1..ROWS - 1 {
            (0..COLUMNS).rev().for_each(|x| relax(y * COLUMNS + x));
        }
        for y in (1..ROWS - 1).rev() {
            (0..COLUMNS).for_each(|x| relax(y * COLUMNS + x));
        }
    }
    let last = CELLS - COLUMNS;
    for x in 0..COLUMNS {
        far[x] = far[x + COLUMNS];
        far[last + x] = far[last + x - COLUMNS];
    }
    for (cell, value) in far.iter_mut().enumerate() {
        if !dry(cell) {
            *value = -*value;
        }
    }
    far
}

/// Pose le rivage sur le relief érodé : plage, puis reprise du relief à terre, et pente douce sous
/// l'eau jusqu'à −3 m environ. `reach` vient de [`distance_mm`], `deep` est la profondeur du large.
pub fn lay_shore(height: &mut [i32], reach: &[i32], deep: &[i32]) {
    // Avancée en mer : la distance à la côte moins sa moyenne alentour, nulle sur une côte droite.
    let bound = 8 * CELL_MM;
    let mut mean: Vec<i32> = reach
        .iter()
        .map(|d| d.clamp(&-bound, &bound) / 16)
        .collect();
    blur(&mut mean, 3);
    let hard = noise(&mut Rng::new(COAST_SHAPE ^ 1), 24);
    for cell in 0..CELLS {
        let far = i64::from(reach[cell]);
        let juts = (reach[cell].clamp(-bound, bound) - mean[cell] * 16) / 1_000;
        let slope = i64::from(curve(BEACHES, juts + hard[cell] * 14 / 4_096));
        let gentle = (far.abs() * slope / 1_000).min(1 << 20) as i32;
        height[cell] = if far > 0 {
            let over = (gentle - BEACH_TOP).max(0);
            let beach = gentle.min(BEACH_TOP) + (over / 4).min(2_500);
            let start = i64::from(BEACH_TOP) * 1_000 / slope;
            let part =
                ((far - start).clamp(0, BACKSHORE.into()) * 1_024 / i64::from(BACKSHORE)) as i32;
            let part = part * part / 1_024 * (3 * 1_024 - 2 * part) / 1_024;
            let rise = i64::from((height[cell] - beach).max(0));
            (beach + (rise * i64::from(part) / 1_024) as i32).max(20)
        } else {
            let foot = i64::from(BEACH_FOOT) * 1_000 / slope;
            let bed = BEACH_FOOT + ((-far - foot).max(0) * i64::from(SEA_BED) / 1_000) as i32;
            -gentle.min(bed).min(deep[cell].max(BEACH_FOOT)).max(20)
        };
    }
}

/// Altitude la plus basse d'une case de terre à `reach` millimètres de la côte : une vallée ou un
/// lit débouche un peu au-dessus de la mer, sans laisser de flaque derrière la plage.
pub fn lowest_mm(reach: i32) -> i32 {
    (reach / 80).clamp(0, 2_400) + (reach / 40).clamp(0, 500)
}

/// Moyenne avec les huit voisines, plus lourde au centre. Les rangées du bord ne bougent pas.
fn soften(values: &mut [i32]) {
    let before = values.to_vec();
    for cell in INNER {
        let sides = around(cell).map(|n| i64::from(before[n]));
        let straight: i64 = sides[..4].iter().sum();
        let slanted: i64 = sides[4..].iter().sum();
        values[cell] = ((4 * i64::from(before[cell]) + 2 * straight + slanted) / 16) as i32;
    }
}

/// Groupes de cases intérieures voisines, par leurs quatre côtés, qui vérifient `kind`.
fn groups(kind: impl Fn(usize) -> bool) -> Vec<Vec<usize>> {
    let mut seen = vec![false; CELLS];
    let mut found = Vec::new();
    for start in INNER {
        if seen[start] || !kind(start) {
            continue;
        }
        seen[start] = true;
        let mut group = vec![start];
        let mut next = 0;
        while next < group.len() {
            for &n in &around(group[next])[..4] {
                if INNER.contains(&n) && !seen[n] && kind(n) {
                    seen[n] = true;
                    group.push(n);
                }
            }
            next += 1;
        }
        found.push(group);
    }
    found
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn distance_is_round_and_signed() {
        let center = 300 * COLUMNS + 5;
        let mut field = vec![-100; CELLS];
        // Un disque de 20 cases, à cheval sur la couture.
        for (cell, far) in disc(center, 40) {
            field[cell] = 2_000 - (far * 10_000).isqrt();
        }
        let reach = distance_mm(&field);
        for (cell, far) in disc(center, 38) {
            let true_mm = 20 * CELL_MM - (i64::from(far) * 48_000 * 48_000).isqrt() as i32;
            let gap = (reach[cell] - true_mm).abs();
            // Là où sert le rivage : à huit cases de la côte, 10 m d'erreur au plus.
            assert!(true_mm.abs() > 8 * CELL_MM || gap < 10_000, "{far}: {gap}");
        }
    }
}
