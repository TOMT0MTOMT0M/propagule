//! Bruit à gradients en entiers, périodique sur le tour du monde, avec sa pente exacte.
//!
//! Chaque octave tourne sa grille d'un angle de Pythagore (3-4-5, 5-12-13, 8-15-17) : les nœuds
//! de deux octaves ne se superposent pas, et la grille tournée retombe quand même sur elle-même
//! après un tour du monde.

use creature_core::cell::angle;

use super::fixed::{mul, ONE, SHIFT};
use crate::planet::WIDTH_MM;
use crate::Rng;

/// Tirage d'un nœud de grille.
#[inline(always)]
pub fn draw(salt: u64, i: i64, j: i64) -> u64 {
    let key = (i as u64)
        .wrapping_mul(0xC2B2_AE3D_27D4_EB4F)
        .wrapping_add((j as u64).wrapping_mul(0x1656_67B1_9E37_79F9));
    Rng::new(salt ^ key).next_u64()
}

/// Graine d'un domaine : deux bruits ne partagent jamais leurs tirages.
pub fn salt(seed: u64, domain: u64) -> u64 {
    Rng::new(seed ^ domain.wrapping_mul(0x9E37_79B9_7F4A_7C15)).next_u64()
}

/// Les 256 directions possibles d'un gradient, de longueur 1,5 (le bruit remplit alors -1 à 1).
pub struct Directions([(i64, i64); 256]);

impl Directions {
    pub fn new() -> Self {
        let long = 3 * ONE / (2 * i64::from(angle::UNIT));
        Self(std::array::from_fn(|k| {
            let turn = (k as u16) << 8;
            (
                i64::from(angle::cos(turn)) * long,
                i64::from(angle::sin(turn)) * long,
            )
        }))
    }
}

/// Gradients de la dernière case lue : une simple mémoire, jamais un état.
#[derive(Clone, Copy)]
pub struct Memo {
    cell: (u32, u32),
    corners: [(i64, i64); 4],
}

impl Default for Memo {
    fn default() -> Self {
        Self {
            cell: (u32::MAX, u32::MAX),
            corners: [(0, 0); 4],
        }
    }
}

/// Valeur (-1 à 1) et pente, en 2^28.
#[derive(Clone, Copy, Default)]
pub struct Wave {
    pub value: i64,
    pub slope: (i64, i64),
}

#[derive(Clone, Copy)]
pub struct Octave {
    turn: (i64, i64),
    cell: u32,
    /// Cases par tour du monde, le long de la grille tournée.
    around: i64,
    /// Décalage qui garde la seconde coordonnée positive ; multiple entier de la case.
    lift: i64,
    reciprocal: i64,
    /// Hauteur sur case, 2^20.
    steep: i64,
    salt: u64,
}

impl Octave {
    /// `turn` = (a, b) d'un triplet de Pythagore (a, b, c), ou (1, 0). La case mesure `cell / c`
    /// millimètres ; `amplitude` (millimètres) ne sert qu'à la pente rendue.
    pub fn new(salt: u64, turn: (i64, i64), cell: i64, amplitude: i64) -> Self {
        assert!(
            i64::from(WIDTH_MM) % cell == 0,
            "case sans période : {cell}"
        );
        Self {
            turn,
            cell: cell as u32,
            around: turn.0 * (i64::from(WIDTH_MM) / cell),
            lift: turn.1 * i64::from(WIDTH_MM),
            reciprocal: (1 << 52) / cell,
            steep: (amplitude << 20) / cell,
            salt,
        }
    }

    /// Place dans la case, de 0 à 1 sur chaque axe ; `memo` porte ensuite les gradients de ses coins.
    #[inline(always)]
    fn enter(&self, directions: &Directions, memo: &mut Memo, x: i64, y: i64) -> (i64, i64) {
        let (a, b) = self.turn;
        let u = (a * x + b * y) as u32;
        let v = (a * y - b * x + self.lift) as u32;
        let cell = (u / self.cell, v / self.cell);
        if memo.cell != cell {
            memo.cell = cell;
            memo.corners = std::array::from_fn(|k| {
                let i = i64::from(cell.0) + (k as i64 & 1);
                let j = i64::from(cell.1) + (k as i64 >> 1);
                // Les deux clés ne changent pas quand `x` fait un tour, et ne confondent aucun nœud.
                let node = draw(self.salt, i % self.around, b * i + a * j);
                directions.0[(node >> 56) as usize]
            });
        }
        let fx = (i64::from(u - cell.0 * self.cell) * self.reciprocal) >> 24;
        let fy = (i64::from(v - cell.1 * self.cell) * self.reciprocal) >> 24;
        (fx, fy)
    }

    /// La valeur seule, au bit près celle de [`Octave::at`], quand la pente ne sert pas.
    #[inline]
    pub fn value(&self, directions: &Directions, memo: &mut Memo, x: i64, y: i64) -> i64 {
        let (fx, fy) = self.enter(directions, memo, x, y);
        let (ux, uy) = (fade(fx).0, fade(fy).0);
        let [n0, n1, n2, n3] = pulls(&memo.corners, fx, fy);
        n0 + mul(ux, n1 - n0) + mul(uy, n2 - n0) + mul(mul(ux, uy), n0 - n1 - n2 + n3)
    }

    /// `x` dans le tour du monde, `y` dans la carte.
    #[inline]
    pub fn at(&self, directions: &Directions, memo: &mut Memo, x: i64, y: i64) -> Wave {
        let (a, b) = self.turn;
        let (fx, fy) = self.enter(directions, memo, x, y);
        let (ux, dux) = fade(fx);
        let (uy, duy) = fade(fy);
        let g = &memo.corners;
        let [n0, n1, n2, n3] = pulls(g, fx, fy);
        let cross = n0 - n1 - n2 + n3;
        let uxy = mul(ux, uy);
        let value = n0 + mul(ux, n1 - n0) + mul(uy, n2 - n0) + mul(uxy, cross);
        let blend = |c: [i64; 4]| {
            c[0] + mul(ux, c[1] - c[0]) + mul(uy, c[2] - c[0]) + mul(uxy, c[0] - c[1] - c[2] + c[3])
        };
        let du = blend([g[0].0, g[1].0, g[2].0, g[3].0]) + mul(dux, n1 - n0 + mul(uy, cross));
        let dv = blend([g[0].1, g[1].1, g[2].1, g[3].1]) + mul(duy, n2 - n0 + mul(ux, cross));
        Wave {
            value,
            slope: (
                ((a * du - b * dv) * self.steep) >> 20,
                ((b * du + a * dv) * self.steep) >> 20,
            ),
        }
    }

    /// [`Octave::at`] d'avant le 26/12/2026, mot pour mot : témoin des tests.
    #[cfg(test)]
    #[inline]
    pub fn at_before(&self, directions: &Directions, memo: &mut Memo, x: i64, y: i64) -> Wave {
        let (a, b) = self.turn;
        let u = (a * x + b * y) as u32;
        let v = (a * y - b * x + self.lift) as u32;
        let cell = (u / self.cell, v / self.cell);
        if memo.cell != cell {
            memo.cell = cell;
            memo.corners = std::array::from_fn(|k| {
                let i = i64::from(cell.0) + (k as i64 & 1);
                let j = i64::from(cell.1) + (k as i64 >> 1);
                // Les deux clés ne changent pas quand `x` fait un tour, et ne confondent aucun nœud.
                let node = draw(self.salt, i % self.around, b * i + a * j);
                directions.0[(node >> 56) as usize]
            });
        }
        let fx = (i64::from(u - cell.0 * self.cell) * self.reciprocal) >> 24;
        let fy = (i64::from(v - cell.1 * self.cell) * self.reciprocal) >> 24;
        let (ux, dux) = fade(fx);
        let (uy, duy) = fade(fy);
        let g = &memo.corners;
        let dot = |k: usize, px: i64, py: i64| (g[k].0 * px + g[k].1 * py) >> SHIFT;
        let n0 = dot(0, fx, fy);
        let n1 = dot(1, fx - ONE, fy);
        let n2 = dot(2, fx, fy - ONE);
        let n3 = dot(3, fx - ONE, fy - ONE);
        let cross = n0 - n1 - n2 + n3;
        let uxy = mul(ux, uy);
        let value = n0 + mul(ux, n1 - n0) + mul(uy, n2 - n0) + mul(uxy, cross);
        let blend = |c: [i64; 4]| {
            c[0] + mul(ux, c[1] - c[0]) + mul(uy, c[2] - c[0]) + mul(uxy, c[0] - c[1] - c[2] + c[3])
        };
        let du = blend([g[0].0, g[1].0, g[2].0, g[3].0]) + mul(dux, n1 - n0 + mul(uy, cross));
        let dv = blend([g[0].1, g[1].1, g[2].1, g[3].1]) + mul(duy, n2 - n0 + mul(ux, cross));
        Wave {
            value,
            slope: (
                ((a * du - b * dv) * self.steep) >> 20,
                ((b * du + a * dv) * self.steep) >> 20,
            ),
        }
    }
}

/// Ce que tire chaque coin sur un point de la case.
#[inline(always)]
fn pulls(g: &[(i64, i64); 4], fx: i64, fy: i64) -> [i64; 4] {
    let dot = |k: usize, px: i64, py: i64| (g[k].0 * px + g[k].1 * py) >> SHIFT;
    [
        dot(0, fx, fy),
        dot(1, fx - ONE, fy),
        dot(2, fx, fy - ONE),
        dot(3, fx - ONE, fy - ONE),
    ]
}

/// Fondu de degré 5 et sa dérivée.
#[inline(always)]
fn fade(f: i64) -> (i64, i64) {
    let f2 = mul(f, f);
    let value = mul(mul(f2, f), mul(f, 6 * f - 15 * ONE) + 10 * ONE);
    let back = f - ONE;
    (value, 30 * mul(f2, mul(back, back)))
}
