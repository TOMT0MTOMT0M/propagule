//! La grille du monde (1 344 × 672 cases de 48 m) et ses outils : voisines, bruit, distances.
//!
//! L'est rejoint l'ouest. Les rangées du bord nord et du bord sud sont toujours en mer : les
//! passes de voisinage ne parcourent que les rangées intérieures, où les huit voisines existent.

use super::{DEPTH_MM, WIDTH_MM};
use crate::Rng;
use creature_core::cell::angle::{cos, sin};

pub const COLUMNS: usize = 1344;
pub const ROWS: usize = 672;
pub const CELLS: usize = COLUMNS * ROWS;
/// Côté d'une case, en millimètres.
pub const CELL_MM: i32 = 48_000;
/// Pas en diagonale : 48 m × √2.
pub const DIAGONAL_MM: i32 = 67_882;

const _: () = assert!(COLUMNS as i32 * CELL_MM == WIDTH_MM && ROWS as i32 * CELL_MM == DEPTH_MM);

/// Première et dernière case des rangées intérieures.
pub const INNER: std::ops::Range<usize> = COLUMNS..CELLS - COLUMNS;

/// Les huit voisines d'une case intérieure : quatre côtés, puis quatre diagonales.
#[inline]
pub fn around(cell: usize) -> [usize; 8] {
    let column = cell % COLUMNS;
    let west = if column == 0 {
        cell + COLUMNS - 1
    } else {
        cell - 1
    };
    let east = if column == COLUMNS - 1 {
        cell + 1 - COLUMNS
    } else {
        cell + 1
    };
    [
        cell - COLUMNS,
        west,
        east,
        cell + COLUMNS,
        west - COLUMNS,
        east - COLUMNS,
        west + COLUMNS,
        east + COLUMNS,
    ]
}

/// Longueur du pas vers la voisine de rang `side` dans [`around`].
#[inline]
pub fn step_mm(side: usize) -> i32 {
    if side < 4 {
        CELL_MM
    } else {
        DIAGONAL_MM
    }
}

/// Écart est-ouest le plus court entre deux colonnes, signé.
pub fn column_gap(from: usize, to: usize) -> i32 {
    let half = COLUMNS as i32 / 2;
    (to as i32 - from as i32 + half).rem_euclid(COLUMNS as i32) - half
}

/// Distance entre deux cases, en cases, par le plus court.
pub fn gap(from: usize, to: usize) -> i32 {
    let dx = column_gap(from % COLUMNS, to % COLUMNS);
    let dy = (to / COLUMNS) as i32 - (from / COLUMNS) as i32;
    (dx * dx + dy * dy).isqrt()
}

/// Écart vers l'est (mm) ramené au plus court tour.
pub fn unroll(x: i64) -> i64 {
    let turn = i64::from(WIDTH_MM);
    (x + turn / 2).rem_euclid(turn) - turn / 2
}

/// Un segment entier, dans la place rendue par [`foot`].
pub const FOOT_ONE: i64 = 4_096;

/// D'un point au pied qu'il a sur un segment (mm), et place de ce pied, de 0 à [`FOOT_ONE`].
pub fn foot([x, y]: [i64; 2], [a, b]: [[i64; 2]; 2]) -> ([i64; 2], i64) {
    let (ex, ey) = (b[0] - a[0], b[1] - a[1]);
    let (px, py) = (x - a[0], y - a[1]);
    let long = (ex * ex + ey * ey).max(1);
    let along = ((px * ex + py * ey) * FOOT_ONE / long).clamp(0, FOOT_ONE);
    let to = [ex * along / FOOT_ONE - px, ey * along / FOOT_ONE - py];
    (to, along)
}

/// Cases à `radius` au plus d'un centre, dans l'ordre des indices de rangée, avec leur
/// distance au carré. Les rangées du bord sont exclues.
pub fn disc(center: usize, radius: i32) -> impl Iterator<Item = (usize, i32)> {
    let (row, column) = ((center / COLUMNS) as i32, (center % COLUMNS) as i32);
    (-radius..=radius).flat_map(move |dy| {
        (-radius..=radius).filter_map(move |dx| {
            let (y, far) = (row + dy, dx * dx + dy * dy);
            let inside = far <= radius * radius && y > 0 && y < ROWS as i32 - 1;
            let x = (column + dx).rem_euclid(COLUMNS as i32);
            inside.then(|| (y as usize * COLUMNS + x as usize, far))
        })
    })
}

/// Fonction en segments : `points` triés par abscisse, bornée aux deux bouts.
pub fn curve(points: &[(i32, i32)], at: i32) -> i32 {
    let Some(next) = points.iter().position(|p| p.0 > at) else {
        return points[points.len() - 1].1;
    };
    if next == 0 {
        return points[0].1;
    }
    let ((x0, y0), (x1, y1)) = (points[next - 1], points[next]);
    y0 + (i64::from(at - x0) * i64::from(y1 - y0) / i64::from(x1 - x0)) as i32
}

/// Moyenne glissante carrée, répétée deux fois (noyau en tente), circulaire d'est en ouest.
pub fn blur(values: &mut [i32], radius: usize) {
    let span = 2 * radius as i64 + 1;
    let mut line = vec![0i32; COLUMNS.max(ROWS)];
    for _ in 0..2 {
        for row in values.as_chunks_mut::<COLUMNS>().0 {
            line[..COLUMNS].copy_from_slice(row);
            let mut sum: i64 = 0;
            for offset in 0..=2 * radius {
                sum += i64::from(line[(offset + COLUMNS - radius) % COLUMNS]);
            }
            for (x, value) in row.iter_mut().enumerate() {
                *value = sum.div_euclid(span) as i32;
                sum += i64::from(line[(x + radius + 1) % COLUMNS]);
                sum -= i64::from(line[(x + COLUMNS - radius) % COLUMNS]);
            }
        }
        for x in 0..COLUMNS {
            for y in 0..ROWS {
                line[y] = values[y * COLUMNS + x];
            }
            let mut sum: i64 = i64::from(line[0]) * radius as i64;
            for &value in &line[..=radius] {
                sum += i64::from(value);
            }
            for y in 0..ROWS {
                values[y * COLUMNS + x] = sum.div_euclid(span) as i32;
                sum += i64::from(line[(y + radius + 1).min(ROWS - 1)]);
                sum -= i64::from(line[y.saturating_sub(radius)]);
            }
        }
    }
}

/// Plus grand champ sous `values` dont l'écart entre voisines ne dépasse pas `slope` par pas de
/// 48 m. Quatre balayages, est-ouest circulaire.
pub fn lower_envelope(values: &mut [i32], slope: i32) {
    let diagonal = (i64::from(slope) * 181 / 128) as i32;
    // `back` : décalage vers la rangée déjà vue ; `ahead` et `behind` : colonnes voisines.
    let relax =
        |values: &mut [i32], row: usize, back: usize, x: usize, behind: usize, ahead: usize| {
            let straight = values[row + behind].min(values[back + x]);
            let slanted = values[back + behind].min(values[back + ahead]);
            let limit = (straight + slope).min(slanted + diagonal);
            if values[row + x] > limit {
                values[row + x] = limit;
            }
        };
    let last = COLUMNS - 1;
    for _ in 0..2 {
        for y in 1..ROWS - 1 {
            let row = y * COLUMNS;
            relax(values, row, row - COLUMNS, 0, last, 1);
            for x in 1..last {
                relax(values, row, row - COLUMNS, x, x - 1, x + 1);
            }
            relax(values, row, row - COLUMNS, last, last - 1, 0);
        }
        for y in (1..ROWS - 1).rev() {
            let row = y * COLUMNS;
            relax(values, row, row + COLUMNS, last, 0, last - 1);
            for x in (1..last).rev() {
                relax(values, row, row + COLUMNS, x, x + 1, x - 1);
            }
            relax(values, row, row + COLUMNS, 0, 1, last);
        }
    }
}

/// Même limite, propre à chaque case de terre (`slope` de la case haute), mais ronde : un cône reste
/// un cône, sans pans coupés le long de la grille (équation eikonale, quatre balayages).
pub fn round_envelope(values: &mut [i32], land: &[bool], slope: &[i32]) {
    let relax = |values: &mut [i32], cell: usize| {
        if !land[cell] {
            return;
        }
        let column = cell % COLUMNS;
        let west = if column == 0 {
            cell + COLUMNS - 1
        } else {
            cell - 1
        };
        let east = if column == COLUMNS - 1 {
            cell + 1 - COLUMNS
        } else {
            cell + 1
        };
        let a = values[west].min(values[east]);
        let b = values[cell - COLUMNS].min(values[cell + COLUMNS]);
        let (step, gap) = (slope[cell], (a - b).abs());
        if values[cell] <= a.min(b) {
            return;
        }
        let limit = if gap >= step {
            a.min(b) + step
        } else {
            let square = 2 * i64::from(step).pow(2) - i64::from(gap).pow(2);
            (a + b + square.isqrt() as i32) / 2
        };
        values[cell] = values[cell].min(limit);
    };
    INNER.for_each(|cell| relax(values, cell));
    INNER.rev().for_each(|cell| relax(values, cell));
    for y in 1..ROWS - 1 {
        (0..COLUMNS)
            .rev()
            .for_each(|x| relax(values, y * COLUMNS + x));
    }
    for y in (1..ROWS - 1).rev() {
        (0..COLUMNS).for_each(|x| relax(values, y * COLUMNS + x));
    }
}

/// Distance à la case semée la plus proche, en centièmes de case (99 999 s'il n'y en a pas).
pub fn distance_to(seeds: impl Fn(usize) -> bool) -> Vec<i32> {
    let mut far: Vec<i32> = (0..CELLS)
        .map(|cell| if seeds(cell) { 0 } else { 99_999 })
        .collect();
    lower_envelope(&mut far, 100);
    far
}

/// Bruit de gradient, de −4 096 à 4 096 environ, dont la maille `period` divise 1 344 : l'est
/// rejoint l'ouest exactement.
pub fn noise(rng: &mut Rng, period: usize) -> Vec<i32> {
    assert!(COLUMNS.is_multiple_of(period));
    let (wide, tall) = (COLUMNS / period, ROWS / period + 2);
    let gradients: Vec<(i32, i32)> = (0..wide * tall)
        .map(|_| {
            let angle = (rng.next_u64() >> 48) as u16;
            (cos(angle), sin(angle))
        })
        .collect();
    let span = period as i32;
    // Position dans la maille, au centre des cases, et poids adouci, en 4 096es.
    let place: Vec<(i32, i32)> = (0..span)
        .map(|i| {
            let t = (2 * i + 1) * 2048 / span;
            let smooth = i64::from(t) * i64::from(t) * i64::from(3 * 4096 - 2 * t);
            (t, (smooth >> 24) as i32)
        })
        .collect();
    let mut out = Vec::with_capacity(CELLS);
    for y in 0..ROWS {
        let (row, (ty, sy)) = (y / period * wide, place[y % period]);
        for x in 0..COLUMNS {
            let (left, (tx, sx)) = (x / period, place[x % period]);
            let right = if left + 1 == wide { 0 } else { left + 1 };
            let (a, b) = (gradients[row + left], gradients[row + right]);
            let (c, d) = (gradients[row + wide + left], gradients[row + wide + right]);
            let (ux, uy) = (tx - 4096, ty - 4096);
            let a = (a.0 * tx + a.1 * ty) >> 12;
            let b = (b.0 * ux + b.1 * ty) >> 12;
            let c = (c.0 * tx + c.1 * uy) >> 12;
            let d = (d.0 * ux + d.1 * uy) >> 12;
            let top = a + (((b - a) * sx) >> 12);
            let bottom = c + (((d - c) * sx) >> 12);
            out.push((top + (((bottom - top) * sy) >> 12)) * 3 / 2);
        }
    }
    out
}

/// Somme de bruits : (maille en cases, poids en centièmes).
pub fn layered(rng: &mut Rng, layers: &[(usize, i32)]) -> Vec<i32> {
    let mut sum = vec![0i32; CELLS];
    for &(period, weight) in layers {
        for (total, value) in sum.iter_mut().zip(noise(rng, period)) {
            *total += value * weight / 100;
        }
    }
    sum
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn distances_and_noise_cross_the_seam() {
        let seed = 100 * COLUMNS;
        let far = distance_to(|cell| cell == seed);
        assert_eq!(far[seed + 3], far[seed + COLUMNS - 3]);
        assert_eq!(column_gap(1340, 4), 8);
        let field = noise(&mut Rng::new(3), 64);
        let jump = |a: usize, b: usize| (field[a] - field[b]).abs();
        assert!((100..500).all(|y| jump(y * COLUMNS, (y + 1) * COLUMNS - 1) < 400));
    }
}
