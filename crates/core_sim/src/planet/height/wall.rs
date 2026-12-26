//! Dresse au mètre les parois que la carte a placées ([`crate::planet::Wall`]) : lèvre nette, roche
//! nue en bancs, talus d'éboulis au pied. Chaque point se calcule seul, depuis sa distance au tracé.
//!
//! La paroi rassemble la descente du versant : de part et d'autre, le sol est relevé ou abaissé, et
//! cet écart s'éteint à `SPREAD_MM`. Longueurs en 1/256 de millimètre (`Q`), pentes en millièmes.

use super::fixed::{milli, mix, mul, ramp, ONE, SHIFT};
use super::noise::{salt, Directions, Memo, Octave};
use super::FINE;
use crate::planet::cell_at;
use crate::planet::walls::{Reads, Shape, WallKind, Walls, GORGE_SPREAD_MM, Q, SPREAD_MM};
use crate::Vec2;

/// Écarts du tracé, vers l'est puis vers le sud : angle de la grille, case tournée, portée (mm).
/// Cases de 100, 34 et 13 m. Leur somme reste sous `WANDER_MM`.
const WANDER: [((i64, i64), i64, i64); 3] = [
    ((4, 3), 504_000, 11_000),
    ((12, 5), 448_000, 4_500),
    ((8, 15), 224_000, 1_300),
];
/// Pente du talus : 34°. Celle de la roche nue, ajoutée au versant : 71°.
const TALUS_PM: i64 = 675;
const ROCK_PM: i64 = 2_900;
/// Part de la hauteur que prend le talus, en millièmes ; un bruit la fait varier.
const TALUS_SHARE: i64 = 270;
const GORGE_TALUS_SHARE: i64 = 160;
/// Largeur au plus d'un banc (mm), et hauteurs de roche (mm) entre lesquelles les deux bancs s'ouvrent.
const BENCH_MM: i64 = 3_600;
const BENCHES: [(i64, i64); 2] = [(7_000, 10_000), (12_000, 16_000)];
/// Ce qui reste du détail du sol sur la paroi, et largeur (mm) où il revient.
const CALM: i64 = milli(300);
const CALM_MM: i64 = 25_000;

/// Creux du fond d'une gorge, du milieu à la rive (mm).
const DISH_MM: i64 = 700;
/// Distance de l'eau à la lèvre d'une gorge (mm), d'où le détail revient.
const LIP_MM: i64 = 15_000;
/// Distance de l'eau (mm) où la face d'une gorge s'efface devant le versant.
const GORGE_FACE_MM: (i64, i64) = (35_000, 75_000);

/// Mémoires d'un parcours : les écarts du tracé, par axe, dont la case change rarement d'un point à
/// l'autre, et la place de travail de `Walls::sight`.
#[derive(Default)]
pub struct Memos {
    wander: [[Memo; 3]; 2],
    links: Reads,
}

pub struct Cutter {
    wander: [[Octave; 3]; 2],
}

const fn q(millimetres: i64) -> i64 {
    millimetres << Q
}

/// 1 au tracé, 0 à `reach` : pente presque constante, et aucune cassure au bout.
fn fade(far: i64, reach: i64) -> i64 {
    let left = ONE - ((far.clamp(0, reach) << SHIFT) / reach);
    mul(mul(left, left), 2 * ONE - left)
}

/// Le profil d'une face, du pied vers le haut : talus, puis roche coupée de bancs.
struct Face {
    /// (largeur, hauteur) de chaque morceau.
    parts: [(i64, i64); 6],
    talus: i64,
    long: i64,
}

impl Face {
    /// `high` : hauteur de la face ; `share` : part du talus ; `lean` : pente qui s'y ajoute déjà ;
    /// `sway` : trois bruits de −1 à 1, qui font monter, descendre, s'ouvrir et se perdre les bancs.
    fn new(high: i64, share: i64, lean: i64, sway: [i64; 3]) -> Face {
        let talus = high * share / 1_000;
        let foot = talus * 1_000 / (TALUS_PM - lean).clamp(200, TALUS_PM);
        let bare = high - talus;
        let open = [sway[1] + sway[2] / 2, sway[2] / 2 - sway[1]];
        let bench = [0, 1].map(|k| {
            let (low, full) = BENCHES[k];
            let wide = mul(
                ramp(q(low), q(full), bare),
                ramp(milli(-450), milli(450), open[k]),
            );
            mul(q(BENCH_MM), wide)
        });
        let lift = bench.map(|wide| wide / 8);
        let rock = bare - lift[0] - lift[1];
        let first = rock * (400 + ((sway[0] * 170) >> SHIFT)) / 1_000;
        let second = rock * (310 - ((sway[1] * 130) >> SHIFT)) / 1_000;
        let wall = |high: i64| (high * 1_000 / ROCK_PM, high);
        let parts = [
            (foot, talus),
            wall(first),
            (bench[0], lift[0]),
            wall(second),
            (bench[1], lift[1]),
            wall(rock - first - second),
        ];
        Face {
            parts,
            talus: foot,
            long: parts.iter().map(|part| part.0).sum(),
        }
    }

    /// Hauteur à `at` du pied, bornée aux deux bouts.
    fn rise(&self, at: i64) -> i64 {
        let (mut left, mut rise) = (at.max(0), 0);
        for (wide, high) in self.parts {
            if left < wide {
                return rise + high * left / wide;
            }
            left -= wide;
            rise += high;
        }
        rise
    }
}

impl Cutter {
    pub fn new(seed: u64) -> Self {
        Self {
            wander: std::array::from_fn(|axis| {
                std::array::from_fn(|k| {
                    let (turn, cell, _) = WANDER[k];
                    Octave::new(salt(seed, 170 + (axis * 3 + k) as u64), turn, cell, 1)
                })
            }),
        }
    }

    /// Hauteur interne du sol, parois comprises. `wide` : les grandes formes ; `detail` : ce que le
    /// détail y ajoute.
    pub fn cut(
        &self,
        directions: &Directions,
        memos: &mut Memos,
        walls: &Walls,
        (x, y): (i64, i64),
        wide: i64,
        detail: i64,
    ) -> i64 {
        let plain = wide + detail;
        let cell = cell_at(Vec2 {
            x: x as i32,
            y: y as i32,
        });
        if !walls.touch(cell) {
            return plain;
        }
        let mut at = [q(x), q(y)];
        // Deux bruits de 100 m et un de 34 m, relus pour la forme : bancs, largeur des deux rives.
        let mut sway = [0; 3];
        for (axis, (octaves, memos)) in self.wander.iter().zip(&mut memos.wander).enumerate() {
            for (k, (octave, memo)) in octaves.iter().zip(memos).enumerate() {
                let wave = octave.at(directions, memo, x, y).value;
                at[axis] += (wave * q(WANDER[k].2)) >> SHIFT;
                match (axis, k) {
                    (0, 0) => sway[0] = wave.clamp(-ONE, ONE),
                    (1, 0) => sway[1] = wave.clamp(-ONE, ONE),
                    (1, 1) => sway[2] = wave.clamp(-ONE, ONE),
                    _ => {}
                }
            }
        }
        let Some(sight) = walls.sight(cell, at, &mut memos.links) else {
            return plain;
        };
        match sight.kind {
            WallKind::Scarp => scarp(sight.far, &sight.shape, sway, wide, detail),
            WallKind::Gorge => gorge(sight.far, &sight.shape, sway, wide, detail),
        }
    }

    /// [`Cutter::cut`] d'avant le 26/12/2026, mot pour mot : témoin des tests.
    #[cfg(test)]
    pub fn cut_before(
        &self,
        directions: &Directions,
        walls: &Walls,
        (x, y): (i64, i64),
        wide: i64,
        detail: i64,
    ) -> i64 {
        let plain = wide + detail;
        let cell = cell_at(Vec2 {
            x: x as i32,
            y: y as i32,
        });
        if !walls.touch(cell) {
            return plain;
        }
        let mut at = [q(x), q(y)];
        // Deux bruits de 100 m et un de 34 m, relus pour la forme : bancs, largeur des deux rives.
        let mut sway = [0; 3];
        for (axis, octaves) in self.wander.iter().enumerate() {
            for (k, octave) in octaves.iter().enumerate() {
                let wave = octave
                    .at_before(directions, &mut Memo::default(), x, y)
                    .value;
                at[axis] += (wave * q(WANDER[k].2)) >> SHIFT;
                match (axis, k) {
                    (0, 0) => sway[0] = wave.clamp(-ONE, ONE),
                    (1, 0) => sway[1] = wave.clamp(-ONE, ONE),
                    (1, 1) => sway[2] = wave.clamp(-ONE, ONE),
                    _ => {}
                }
            }
        }
        let Some(sight) = walls.sight_before(cell, at) else {
            return plain;
        };
        match sight.kind {
            WallKind::Scarp => scarp(sight.far, &sight.shape, sway, wide, detail),
            WallKind::Gorge => gorge(sight.far, &sight.shape, sway, wide, detail),
        }
    }
}

const TO_FINE: u32 = FINE - Q;

/// Le détail se calme sur la paroi : son pied et sa lèvre se lisent, et ses brèches se passent à
/// pied. `out` : distance à la face ; `hold` : 0 aux deux bouts du tracé, en 1/1 000.
fn calm(out: i64, hold: i64) -> i64 {
    let far = mix(CALM, ONE, ramp(0, q(CALM_MM), out));
    mix(ONE, far, (hold << SHIFT) / 1_000)
}

fn scarp(far: i64, shape: &Shape, sway: [i64; 3], wide: i64, detail: i64) -> i64 {
    let high = shape.raise[0];
    // Pente qui reste au versant une fois la descente rassemblée.
    let lean = (shape.lean >> Q) - high * 500 / q(SPREAD_MM);
    let share = TALUS_SHARE + ((sway[2] * 110) >> SHIFT);
    let face = Face::new(high, share, lean.max(0), sway);
    // Le tracé passe au milieu de la roche nue.
    let foot = -(face.long - face.talus) / 2 - face.talus;
    let lift = mul(
        face.rise(far - foot) - high / 2,
        fade(far.abs(), q(SPREAD_MM)),
    );
    let out = (foot - far).max(far - foot - face.long);
    wide + (lift << TO_FINE) + mul(detail, calm(out, shape.hold))
}

fn gorge(far: i64, shape: &Shape, sway: [i64; 3], wide: i64, detail: i64) -> i64 {
    // Des deux rives, celle où l'on est ; elles se rejoignent sur le lit.
    let side = usize::from(far >= 0);
    // Chaque rive a son bruit : hauteur (de 70 à 100 %), recul (de −27 à +38 %).
    let own = if side == 1 { sway[1] } else { -sway[0] };
    let raise = mul(shape.raise[side], milli(850) + mul(own, milli(150)));
    let recess = mul(own, milli(300)) + mul(sway[2], milli(200));
    let recess = recess.clamp(milli(-270), milli(380));
    let half = shape.half + mul(shape.half, recess);
    let up = far.abs() - half;
    // Le fond remonte un peu vers les rives : l'eau tient au milieu.
    let across = (far.abs().min(half) << SHIFT) / half.max(1);
    let bed = shape.bed + mul(q(DISH_MM), mul(across, across));
    // Vers les bouts, une bosse du détail en travers du lit y ferait une mare : il ne garde que ses
    // creux, sauf au tout dernier point, où le sol du dehors reprend tel quel.
    let clear = mul(
        ONE - ramp(half, 2 * half, far.abs()),
        ramp(0, 400, shape.hold),
    );
    let detail = detail - mul(detail.max(0), clear);
    // Le pays au-dessus, relevé ; la face monte du lit jusqu'à lui, à ses propres pentes.
    let top = (wide >> TO_FINE)
        + mul(raise, fade(up.max(0), q(GORGE_SPREAD_MM)))
        + (mul(detail, calm(up - q(LIP_MM), shape.hold)) >> TO_FINE);
    // Un creux du détail au bord de l'eau la ferait sortir du lit : la rive garde un mètre.
    let high = (top - bed).max(q(1_000));
    // Dans une brèche, toute la hauteur est en talus : on descend à l'eau.
    let bare = (1_000 - GORGE_TALUS_SHARE - ((sway[2] * 60) >> SHIFT)) * shape.firm.min(1_000);
    let face = Face::new(high, 1_000 - bare / 1_000, 0, sway);
    // Plus loin que la lèvre, le pays reprend, même là où il monte plus vite que le talus.
    let near = ONE - ramp(q(GORGE_FACE_MM.0), q(GORGE_FACE_MM.1), up);
    let part = mul(near, (shape.hold << SHIFT) / 1_000);
    (top + mul(bed + face.rise(up) - top, part)) << TO_FINE
}
