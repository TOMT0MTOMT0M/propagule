//! Tirages et bruits du semis, en entiers, périodiques sur le tour du monde.
//!
//! Même construction que `planet/height/noise.rs`, fermé hors de `planet` : tirage par nœud, grilles
//! tournées d'un angle de Pythagore pour qu'aucun axe ne se voie. Sans la pente, dont un semis n'a
//! que faire. Une part vaut [`ONE`].

use crate::planet::WIDTH_MM;
use crate::Rng;

pub const ONE: i64 = 4_096;

const AROUND: i64 = WIDTH_MM as i64;

pub fn mul(a: i64, b: i64) -> i64 {
    (a * b) >> 12
}

/// 0 à `from`, 1 à `to`, droit entre les deux ; `from` peut être le plus grand.
pub fn ramp(from: i64, to: i64, x: i64) -> i64 {
    ((x - from) * ONE / (to - from)).clamp(0, ONE)
}

/// Tirage d'une case de grille.
#[inline]
pub fn draw(salt: u64, i: i64, j: i64) -> u64 {
    let key = (i as u64)
        .wrapping_mul(0xC2B2_AE3D_27D4_EB4F)
        .wrapping_add((j as u64).wrapping_mul(0x1656_67B1_9E37_79F9));
    Rng::new(salt ^ key).next_u64()
}

/// Graine d'un domaine : deux tirages ne partagent jamais leurs nombres.
pub fn salt(seed: u64, domain: u64) -> u64 {
    Rng::new(seed ^ domain.wrapping_mul(0x9E37_79B9_7F4A_7C15)).next_u64()
}

/// Seize directions, de longueur `ONE`.
const COMPASS: [(i64, i64); 16] = [
    (4_096, 0),
    (3_784, 1_567),
    (2_896, 2_896),
    (1_567, 3_784),
    (0, 4_096),
    (-1_567, 3_784),
    (-2_896, 2_896),
    (-3_784, 1_567),
    (-4_096, 0),
    (-3_784, -1_567),
    (-2_896, -2_896),
    (-1_567, -3_784),
    (0, -4_096),
    (1_567, -3_784),
    (2_896, -2_896),
    (3_784, -1_567),
];

/// Bruit à gradients.
#[derive(Clone, Debug)]
pub struct Wave {
    salt: u64,
    turn: (i64, i64),
    cell: i64,
    /// Cases par tour du monde le long de la grille tournée.
    around: i64,
}

impl Wave {
    /// `turn` : (a, b) d'un triplet de Pythagore (a, b, c), ou (1, 0) ; la case mesure `cell / c` mm.
    pub fn new(salt: u64, turn: (i64, i64), cell: i64) -> Self {
        assert!(AROUND % cell == 0, "case sans période : {cell}");
        Self {
            salt,
            turn,
            cell,
            around: turn.0 * (AROUND / cell),
        }
    }

    /// De −1 à 1, le plus souvent entre −0,5 et 0,5. `x` dans le tour du monde, `y` dans la carte.
    pub fn at(&self, x: i64, y: i64) -> i64 {
        let (a, b) = self.turn;
        let (u, v) = (a * x + b * y, a * y - b * x + b * AROUND);
        let (i, j) = (u / self.cell, v / self.cell);
        let part = |rest: i64| (rest << 16) / self.cell;
        let (fx, fy) = (part(u - i * self.cell), part(v - j * self.cell));
        let corner = |di: i64, dj: i64| {
            let (i, j) = (i + di, j + dj);
            // Les deux clés ne changent pas quand `x` fait un tour.
            let node = draw(self.salt, i % self.around, b * i + a * j);
            let (gx, gy) = COMPASS[(node >> 60) as usize];
            (gx * (fx - (di << 16)) + gy * (fy - (dj << 16))) >> 16
        };
        let mix = |a: i64, b: i64, t: i64| a + (((b - a) * t) >> 16);
        let (tx, ty) = (fade(fx), fade(fy));
        let north = mix(corner(0, 0), corner(1, 0), tx);
        let south = mix(corner(0, 1), corner(1, 1), tx);
        mix(north, south, ty)
    }
}

/// Fondu de degré 5, en 65 536es.
fn fade(t: i64) -> i64 {
    let t3 = (((t * t) >> 16) * t) >> 16;
    let curve = ((t * (6 * t - (15 << 16))) >> 16) + (10 << 16);
    (t3 * curve) >> 16
}

/// Une somme de bruits rendue uniforme : la part du monde où elle vaut moins que `p` est `p`. Un
/// seuil donne donc directement une part de terrain.
#[derive(Clone, Debug)]
pub struct Cover {
    waves: Vec<(Wave, i64)>,
    /// Les 257 valeurs qui coupent les tirages en parts égales.
    marks: Vec<i64>,
}

impl Cover {
    const PARTS: usize = 256;
    const SAMPLES: usize = 64 * Self::PARTS;

    /// Chaque bruit : angle, case tournée (mm), poids.
    pub fn new(seed: u64, domain: u64, waves: &[((i64, i64), i64, i64)]) -> Self {
        let waves = waves
            .iter()
            .enumerate()
            .map(|(k, &(turn, cell, weight))| {
                let salt = salt(seed, domain + k as u64);
                (Wave::new(salt, turn, cell), weight)
            })
            .collect();
        let mut cover = Self {
            waves,
            marks: Vec::new(),
        };
        let mut rng = Rng::new(salt(seed, domain + 90));
        let mut samples: Vec<i64> = (0..Self::SAMPLES)
            .map(|_| {
                let x = i64::from(rng.below(WIDTH_MM as u32));
                cover.sum(x, i64::from(rng.below(crate::planet::DEPTH_MM as u32)))
            })
            .collect();
        samples.sort_unstable();
        let last = samples.len() - 1;
        cover.marks = (0..=Self::PARTS)
            .map(|k| samples[k * last / Self::PARTS])
            .collect();
        cover
    }

    fn sum(&self, x: i64, y: i64) -> i64 {
        self.waves
            .iter()
            .map(|(wave, weight)| wave.at(x, y) * weight)
            .sum()
    }

    /// De 0 à `ONE`.
    pub fn at(&self, x: i64, y: i64) -> i64 {
        let value = self.sum(x, y);
        let above = self.marks.partition_point(|mark| *mark <= value);
        if above == 0 {
            return 0;
        }
        if above > Self::PARTS {
            return ONE;
        }
        let (low, high) = (self.marks[above - 1], self.marks[above]);
        const STEP: i64 = ONE / Cover::PARTS as i64;
        (above as i64 - 1) * STEP + (value - low) * STEP / (high - low).max(1)
    }
}
