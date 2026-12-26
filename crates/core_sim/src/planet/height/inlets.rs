//! Découpe fine du rivage : la carte y est lue un peu à côté, donc la côte ondule sans qu'aucune
//! flaque ni aucun îlot n'apparaisse. La même pour toutes les graines.

use std::sync::LazyLock;

use super::fixed::{milli, mul, ramp, ONE, SHIFT};
use super::noise::{salt, Directions, Memo, Octave};
use super::{clamp_y, off_trail, Relief};
use crate::planet::WIDTH_MM;
use crate::Vec2;

/// Angle de la grille, case tournée (mm), portée du décalage (mm).
const INLETS: [((i64, i64), i64, i64); 3] = [
    ((3, 4), 672_000, 40_000),
    ((8, 15), 768_000, 11_000),
    ((12, 5), 288_000, 4_000),
];
/// Altitude ou profondeur (mm) où cette découpe commence à s'effacer, puis disparaît.
const INLETS_FADE: (i32, i32) = (3_000, 22_000);

/// Mémoires des bruits : le décalage, par axe, et la part découpée.
#[derive(Default)]
pub struct Memos {
    shift: [[Memo; 3]; 2],
    rugged: Memo,
}

pub struct Inlets {
    directions: Directions,
    /// Écart vers l'est, puis vers le sud.
    octaves: [[Octave; 3]; 2],
    /// Côtes découpées et longues plages.
    rugged: Octave,
}

/// Aucune graine n'y entre : une seule découpe sert partout.
pub fn shared() -> &'static Inlets {
    static SHARED: LazyLock<Inlets> = LazyLock::new(Inlets::new);
    &SHARED
}

impl Inlets {
    fn new() -> Self {
        Self {
            directions: Directions::new(),
            octaves: std::array::from_fn(|axis| {
                std::array::from_fn(|k| {
                    let (turn, cell, amplitude) = INLETS[k];
                    let salt = salt(0, 150 + (axis * 3 + k) as u64);
                    Octave::new(salt, turn, cell, amplitude)
                })
            }),
            rugged: Octave::new(salt(0, 160), (4, 3), 4_032_000, 1),
        }
    }

    /// De combien (mm, vers l'est et vers le sud) la carte est lue à côté du point `x`, `y`, quand
    /// elle y donne l'altitude `plain`. À `plain` = 0 : le décalage du trait de côte.
    pub fn shift(
        &self,
        relief: &impl Relief,
        memos: &mut Memos,
        (x, y): (i32, i32),
        plain: i32,
    ) -> [i64; 2] {
        let (near, far) = INLETS_FADE;
        let rugged = self
            .rugged
            .at(&self.directions, &mut memos.rugged, x.into(), y.into());
        let part = mul(
            ONE - ramp(near.into(), far.into(), plain.abs().into()),
            milli(450) + mul(milli(550), ramp(milli(-350), milli(250), rugged.value)),
        );
        let part = mul(part, off_trail(relief, x, y));
        let mut to = [0; 2];
        for ((shift, octaves), memos) in to.iter_mut().zip(&self.octaves).zip(&mut memos.shift) {
            for ((octave, memo), (_, _, reach)) in octaves.iter().zip(memos).zip(INLETS) {
                let wave = octave.at(&self.directions, memo, x.into(), y.into());
                *shift += (mul(wave.value, part) * reach) >> SHIFT;
            }
        }
        to
    }

    /// Altitude des grandes formes, en millimètres, rivage découpé. `x` dans le tour du monde.
    pub fn wide_mm(&self, relief: &impl Relief, memos: &mut Memos, x: i32, y: i32) -> i32 {
        let plain = relief.altitude_mm(Vec2 { x, y });
        if plain.abs() >= INLETS_FADE.1 {
            return plain;
        }
        let [east, south] = self.shift(relief, memos, (x, y), plain);
        relief.altitude_mm(Vec2 {
            x: (i64::from(x) + east).rem_euclid(i64::from(WIDTH_MM)) as i32,
            y: clamp_y(i64::from(y) + south) as i32,
        })
    }

    /// [`Inlets::shift`] d'avant le 26/12/2026, mot pour mot : témoin des tests.
    #[cfg(test)]
    fn shift_before(
        &self,
        relief: &impl Relief,
        memos: &mut [[Memo; 3]; 2],
        (x, y): (i32, i32),
        plain: i32,
    ) -> [i64; 2] {
        let (near, far) = INLETS_FADE;
        let rugged =
            self.rugged
                .at_before(&self.directions, &mut Memo::default(), x.into(), y.into());
        let part = mul(
            ONE - ramp(near.into(), far.into(), plain.abs().into()),
            milli(450) + mul(milli(550), ramp(milli(-350), milli(250), rugged.value)),
        );
        let part = mul(part, off_trail(relief, x, y));
        let mut to = [0; 2];
        for ((shift, octaves), memos) in to.iter_mut().zip(&self.octaves).zip(memos) {
            for ((octave, memo), (_, _, reach)) in octaves.iter().zip(memos).zip(INLETS) {
                let wave = octave.at_before(&self.directions, memo, x.into(), y.into());
                *shift += (mul(wave.value, part) * reach) >> SHIFT;
            }
        }
        to
    }

    /// [`Inlets::wide_mm`] d'avant, de même.
    #[cfg(test)]
    pub fn wide_mm_before(
        &self,
        relief: &impl Relief,
        memos: &mut [[Memo; 3]; 2],
        x: i32,
        y: i32,
    ) -> i32 {
        let plain = relief.altitude_mm(Vec2 { x, y });
        if plain.abs() >= INLETS_FADE.1 {
            return plain;
        }
        let [east, south] = self.shift_before(relief, memos, (x, y), plain);
        relief.altitude_mm(Vec2 {
            x: (i64::from(x) + east).rem_euclid(i64::from(WIDTH_MM)) as i32,
            y: clamp_y(i64::from(y) + south) as i32,
        })
    }
}
