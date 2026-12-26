//! Un morceau de sol prêt à afficher : hauteurs, et les deux cartes que lit le shader
//! (`godot/landscape/shaders/ground.gdshaderinc`). La hauteur reste en entiers jusqu'au bout ; les
//! autres canaux sont des couleurs, en flottants.

#[cfg(test)]
mod before;

use std::sync::atomic::{AtomicBool, Ordering};

use super::fixed::ONE;
use super::noise::{salt, Memo, Octave};
use super::{Ground, Probe, Relief, Spot, FINE};
use crate::planet::WIDTH_MM;

/// Points par côté ; le dernier est le premier du voisin.
pub const POINTS: usize = 513;

/// Pas commun aux deux anneaux pour tout ce qui n'est ni la hauteur ni la pente : les teintes ne
/// changent pas d'un anneau à l'autre.
const BROAD_MM: i64 = 1_500;
/// Portées de l'horizon, en pas de `BROAD_MM`.
const REACHES: [i64; 6] = [1, 2, 3, 5, 8, 13];
const APRON: i64 = 13;
const AROUND: [(i64, i64); 8] = [
    (1, 0),
    (1, 1),
    (0, 1),
    (-1, 1),
    (-1, 0),
    (-1, -1),
    (0, -1),
    (1, -1),
];

#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord)]
pub enum Ring {
    /// 192 m, un point tous les 0,375 m.
    Fine,
    /// 768 m, un point tous les 1,5 m.
    Middle,
}

impl Ring {
    pub const fn step_mm(self) -> i64 {
        match self {
            Ring::Fine => 375,
            Ring::Middle => BROAD_MM,
        }
    }

    pub const fn side_mm(self) -> i64 {
        self.step_mm() * (POINTS as i64 - 1)
    }
}

pub struct Tile {
    /// Mètres, ligne par ligne vers le sud.
    pub heights: Vec<f32>,
    /// Hauteur, humidité, ruissellement, roche : flottants de 32 bits, petit boutiste.
    pub map_a: Vec<u8>,
    /// Pente x, pente z, occlusion, taches : flottants de 16 bits, petit boutiste.
    pub map_b: Vec<u8>,
    pub low: f32,
    pub high: f32,
}

/// Bruits des teintes : humidité, taches, bord de la roche.
pub struct Tones {
    moist: [Octave; 4],
    patch: [Octave; 4],
    rock: [Octave; 3],
}

impl Tones {
    pub fn new(seed: u64) -> Self {
        let octave = |domain, turn, cell| Octave::new(salt(seed, domain), turn, cell, 1);
        Self {
            moist: [
                octave(200, (3, 4), 112_000),
                octave(201, (1, 0), 10_500),
                octave(202, (12, 5), 72_000),
                octave(203, (4, 3), 14_000),
            ],
            patch: [
                octave(210, (12, 5), 224_000),
                octave(211, (3, 4), 42_000),
                octave(212, (1, 0), 4_000),
                octave(213, (8, 15), 36_000),
            ],
            rock: [
                octave(220, (3, 4), 24_000),
                octave(221, (5, 12), 32_000),
                octave(222, (4, 3), 6_000),
            ],
        }
    }
}

/// Une teinte par point du pas large.
#[derive(Clone, Copy, Default)]
struct Shade {
    moist: f32,
    flow: f32,
    light: f32,
    patch: f32,
}

impl Shade {
    fn mix(self, other: Shade, part: f32) -> Shade {
        let m = |a: f32, b: f32| a + (b - a) * part;
        Shade {
            moist: m(self.moist, other.moist),
            flow: m(self.flow, other.flow),
            light: m(self.light, other.light),
            patch: m(self.patch, other.patch),
        }
    }
}

fn smoothstep(low: f32, high: f32, x: f32) -> f32 {
    let t = ((x - low) / (high - low)).clamp(0.0, 1.0);
    t * t * (3.0 - 2.0 * t)
}

fn part(value: i64) -> f32 {
    value as f32 / ONE as f32
}

fn metres(height: i64) -> f32 {
    (height as f64 / f64::from(1_000 << FINE)) as f32
}

/// Écart de hauteur interne, en mètres.
fn rise(a: i64, b: i64) -> f32 {
    (a - b) as f32 / (1_000 << FINE) as f32
}

/// Flottant de 16 bits le plus proche. Les valeurs rangées ici restent loin de l'infini.
fn half(value: f32) -> u16 {
    let bits = value.to_bits();
    let sign = ((bits >> 16) & 0x8000) as u16;
    let size = value.abs().min(65_504.0);
    if size < 6.103_515_6e-5 {
        // Sous le plus petit nombre normal : pas de 2^-24.
        return sign | (size * 16_777_216.0).round_ties_even() as u16;
    }
    let bits = size.to_bits() - (112 << 23);
    let rest = bits & 0x1FFF;
    let up = rest > 0x1000 || (rest == 0x1000 && bits & 0x2000 != 0);
    sign | ((bits >> 13) + u32::from(up)) as u16
}

/// Grille de points calculés, avec sa marge.
struct Field {
    spots: Vec<Spot>,
    wide: i64,
    margin: i64,
}

impl Field {
    fn at(&self, i: i64, j: i64) -> &Spot {
        &self.spots[((j + self.margin) * self.wide + i + self.margin) as usize]
    }
}

impl<R: Relief> Ground<R> {
    /// Un morceau d'un anneau ; `cx` croît sans fin vers l'est. `None` si `stop` est levé en route.
    pub fn tile(&self, ring: Ring, cx: i64, cy: i64, stop: &AtomicBool) -> Option<Tile> {
        let side = ring.side_mm();
        self.square(cx * side, cy * side, ring.step_mm(), POINTS, stop)
    }

    /// Un carré de `points` par côté à partir d'un coin posé sur le pas large.
    pub(super) fn square(
        &self,
        left: i64,
        top: i64,
        step: i64,
        points: usize,
        stop: &AtomicBool,
    ) -> Option<Tile> {
        // Même tour pour tous : le résultat ne dépend pas du numéro du tour.
        let left = left.rem_euclid(i64::from(WIDTH_MM));
        let ratio = BROAD_MM / step;
        let count = points as i64;
        let broad_count = (count - 1) / ratio + 1;
        let apron = APRON * BROAD_MM;
        let long = (count - 1) * step;
        let mut probe = Probe::over(
            self,
            (left - apron, top - apron),
            (left + long + apron, top + long + apron),
        );
        let halted = || stop.load(Ordering::Relaxed);

        let mut broad = Field {
            wide: broad_count + 2 * APRON,
            margin: APRON,
            spots: Vec::new(),
        };
        broad.spots.reserve((broad.wide * broad.wide) as usize);
        for j in -APRON..broad_count + APRON {
            if halted() {
                return None;
            }
            for i in -APRON..broad_count + APRON {
                broad
                    .spots
                    .push(probe.at(left + i * BROAD_MM, top + j * BROAD_MM));
            }
        }

        let mut shades = Vec::with_capacity((broad_count * broad_count) as usize);
        let mut memos = [Memo::default(); 8];
        for j in 0..broad_count {
            if halted() {
                return None;
            }
            for i in 0..broad_count {
                let at = (left + i * BROAD_MM, top + j * BROAD_MM);
                shades.push(self.shade(&broad, i, j, at, &mut memos));
            }
        }

        // L'anneau moyen a déjà tous ses points ; le fin reprend ceux du pas large.
        let fine = if ratio == 1 {
            None
        } else {
            let mut fine = Field {
                wide: count + 2 * ratio,
                margin: ratio,
                spots: Vec::new(),
            };
            fine.spots.reserve((fine.wide * fine.wide) as usize);
            for j in -ratio..count + ratio {
                if halted() {
                    return None;
                }
                for i in -ratio..count + ratio {
                    fine.spots.push(if i % ratio == 0 && j % ratio == 0 {
                        *broad.at(i / ratio, j / ratio)
                    } else {
                        probe.at(left + i * step, top + j * step)
                    });
                }
            }
            Some(fine)
        };
        let field = fine.as_ref().unwrap_or(&broad);

        let area = points * points;
        let mut tile = Tile {
            heights: Vec::with_capacity(area),
            map_a: Vec::with_capacity(area * 16),
            map_b: Vec::with_capacity(area * 8),
            low: f32::INFINITY,
            high: f32::NEG_INFINITY,
        };
        let run = 2.0 * step as f32 / 1_000.0;
        let broad_run = 2.0 * BROAD_MM as f32 / 1_000.0;
        let mut memos = [Memo::default(); 3];
        for j in 0..count {
            if halted() {
                return None;
            }
            for i in 0..count {
                let height = metres(field.at(i, j).height);
                let lean = |k: i64, run: f32| {
                    (
                        rise(field.at(i + k, j).height, field.at(i - k, j).height) / run,
                        rise(field.at(i, j + k).height, field.at(i, j - k).height) / run,
                    )
                };
                let slope = lean(1, run);
                let wide = lean(ratio, broad_run);
                let steep = (wide.0 * wide.0 + wide.1 * wide.1).sqrt();
                let rock = if steep > 0.05 {
                    let edge = self.tone(
                        &self.tones.rock,
                        &mut memos,
                        (left + i * step, top + j * step),
                    );
                    smoothstep(0.62, 1.05, steep + edge * 0.45)
                } else {
                    0.0
                };

                let (bi, bj) = (
                    (i / ratio).min(broad_count - 1),
                    (j / ratio).min(broad_count - 1),
                );
                let shade = |di: i64, dj: i64| {
                    let (i, j) = (
                        (bi + di).min(broad_count - 1),
                        (bj + dj).min(broad_count - 1),
                    );
                    shades[(j * broad_count + i) as usize]
                };
                let (u, v) = (
                    (i - bi * ratio) as f32 / ratio as f32,
                    (j - bj * ratio) as f32 / ratio as f32,
                );
                let shade = if ratio == 1 {
                    shade(0, 0)
                } else {
                    let north = shade(0, 0).mix(shade(1, 0), u);
                    north.mix(shade(0, 1).mix(shade(1, 1), u), v)
                };

                tile.low = tile.low.min(height);
                tile.high = tile.high.max(height);
                tile.heights.push(height);
                for value in [height, shade.moist, shade.flow, rock] {
                    tile.map_a.extend_from_slice(&value.to_le_bytes());
                }
                for value in [slope.0, slope.1, shade.light, shade.patch] {
                    tile.map_b.extend_from_slice(&half(value).to_le_bytes());
                }
            }
        }
        Some(tile)
    }

    /// Somme d'octaves de poids 1/2, 1/4, 1/8...
    fn tone(&self, octaves: &[Octave], memos: &mut [Memo], (x, y): (i64, i64)) -> f32 {
        let x = x.rem_euclid(i64::from(WIDTH_MM));
        let y = super::clamp_y(y);
        let mut sum = 0;
        for (k, (octave, memo)) in octaves.iter().zip(memos).enumerate() {
            sum += octave.at(&self.directions, memo, x, y).value >> (k + 1);
        }
        part(sum)
    }

    /// Occlusion, humidité, ruissellement et taches d'un point du pas large. Mêmes échelles que
    /// `derive` dans `glsl_terrain.gd`, le shader du sol est réglé dessus.
    fn shade(&self, field: &Field, i: i64, j: i64, at: (i64, i64), memos: &mut [Memo; 8]) -> Shade {
        let here = *field.at(i, j);
        let (mut hidden, mut hollow) = (0.0, 0.0);
        for (dx, dy) in AROUND {
            let unit = if dx != 0 && dy != 0 {
                std::f32::consts::SQRT_2
            } else {
                1.0
            };
            let mut horizon = 0.0_f32;
            for (k, reach) in REACHES.iter().enumerate() {
                let up = rise(field.at(i + dx * reach, j + dy * reach).height, here.height);
                let tilt = up / (unit * (reach * BROAD_MM) as f32 / 1_000.0);
                horizon = horizon.max(tilt);
                if k == 2 {
                    hollow += tilt;
                }
            }
            hidden += horizon / (1.0 + horizon * horizon).sqrt();
        }
        let (wet, dots) = memos.split_at_mut(4);
        let flow =
            (0.22 + (hollow / 8.0).clamp(-0.2, 0.4) + 0.65 * part(here.gully)).clamp(0.0, 1.0);
        // Près de la mer, le sol boit ; 1 / (1 + o + o²/2 + o³/6) suit l'exponentielle d'assez près.
        let over = metres(here.height).max(0.0) / 1.6;
        let sea = 1.0 / (1.0 + over * (1.0 + over * (0.5 + over / 6.0)));
        let moist = 0.75 * sea
            + 0.35 * flow
            + (hollow / 8.0).clamp(-0.3, 0.5) * 0.9
            + self.tone(&self.tones.moist, wet, at) * 0.7
            + 0.12;
        Shade {
            moist: moist.clamp(0.0, 1.0),
            flow,
            light: (1.0 - hidden / 8.0).clamp(0.0, 1.0),
            patch: (0.5 + self.tone(&self.tones.patch, dots, at) * 1.5).clamp(0.0, 1.0),
        }
    }
}
