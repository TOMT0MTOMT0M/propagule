//! Un morceau d'avant le 26/12/2026, mot pour mot, aux noms près : témoin de [`Ground::square`],
//! cartes du shader comprises. Voir `height/before.rs`.

use super::super::before::Probe;
use super::super::clamp_y;
use super::*;

impl<R: Relief> Ground<R> {
    /// Un carré de `points` par côté à partir d'un coin posé sur le pas large.
    pub(in crate::planet::height) fn square_before(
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
                shades.push(self.shade_before(&broad, i, j, at, &mut memos));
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
                    let edge = self.tone_before(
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
    fn tone_before(&self, octaves: &[Octave], memos: &mut [Memo], (x, y): (i64, i64)) -> f32 {
        let x = x.rem_euclid(i64::from(WIDTH_MM));
        let y = clamp_y(y);
        let mut sum = 0;
        for (k, (octave, memo)) in octaves.iter().zip(memos).enumerate() {
            sum += octave.at_before(&self.directions, memo, x, y).value >> (k + 1);
        }
        part(sum)
    }

    /// Occlusion, humidité, ruissellement et taches d'un point du pas large. Mêmes échelles que
    /// `derive` dans `glsl_terrain.gd`, le shader du sol est réglé dessus.
    fn shade_before(
        &self,
        field: &Field,
        i: i64,
        j: i64,
        at: (i64, i64),
        memos: &mut [Memo; 8],
    ) -> Shade {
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
            + self.tone_before(&self.tones.moist, wet, at) * 0.7
            + 0.12;
        Shade {
            moist: moist.clamp(0.0, 1.0),
            flow,
            light: (1.0 - hidden / 8.0).clamp(0.0, 1.0),
            patch: (0.5 + self.tone_before(&self.tones.patch, dots, at) * 1.5).clamp(0.0, 1.0),
        }
    }
}
