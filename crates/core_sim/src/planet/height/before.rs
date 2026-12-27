//! Le sol fin d'avant les mémoires (26/12/2026, `c41ea05`), pour les tests seulement : le témoin de
//! `Probe::at`. `undug` est l'ancien `Probe::at`, copié mot pour mot, aux noms près (`…_before`) ;
//! `at` y ajoute le creux des vasques. Il ne passe par rien de ce que le
//! lot a récrit : `Octave::at_before`, `Inlets::shift_before` et `wide_mm_before`,
//! `Cutter::cut_before`, `Walls::sight_before` sont l'ancien code, gardé dans leur fichier parce
//! qu'il lit des champs privés. Restent communs, inchangés : la virgule fixe, les tirages, les
//! réglages, la spline, `off_trail`, les profils de paroi ; et, depuis la planète 8, le creux des
//! vasques (`Basins::dig`), né après : il a ses propres épreuves, sur un sol qui n'en a pas
//! (`tests/basins.rs`).
//!
//! Ne pas l'accélérer. Il ne change que si `HEIGHT_VERSION` monte.

use super::*;

/// [`Ground::height_mm`] d'avant.
pub(in crate::planet) fn height_mm<R: Relief>(ground: &Ground<R>, x: i64, y: i64) -> i32 {
    let mut probe = Probe::over(ground, (x, y), (x, y));
    ((probe.at(x, y).height + (1 << (FINE - 1))) >> FINE) as i32
}

impl Gully {
    /// Rayures perpendiculaires à `across` (unitaire) : valeur (1 sur l'arête, -1 au fond) et sinus
    /// de la phase, qui donne la pente du flanc. Seize cases, neuf actives en moyenne.
    #[inline]
    fn at_before(&self, x: i64, y: i64, across: (i64, i64)) -> (i64, i64) {
        let (i, j) = (
            i64::from(x as u32 / self.cell as u32),
            i64::from(y as u32 / self.cell as u32),
        );
        let (fx, fy) = (x - i * self.cell, y - j * self.cell);
        let (mut even, mut odd) = (0, 0);
        for dj in -1..=2_i64 {
            for di in -1..=2_i64 {
                let node = draw(
                    self.salt,
                    (i + di + self.around) as u32 as i64 % self.around,
                    j + dj,
                );
                let shift =
                    |bits: u64| (((bits & 0xFFFF) as i64 * self.cell) >> 16) - self.cell / 2;
                let dx = fx - di * self.cell - shift(node);
                let dy = fy - dj * self.cell - shift(node >> 16);
                let (tx, ty) = (dx * dx, dy * dy);
                // Cloche (1 - t²)³ par axe : nulle, sans cassure, avant la fin des seize cases.
                let bell = |t: i64| {
                    let left = ONE - ((t * self.reach) >> 30);
                    (left > 0).then(|| mul(mul(left, left), left))
                };
                let (Some(wx), Some(wy)) = (bell(tx), bell(ty)) else {
                    continue;
                };
                let weight = mul(wx, wy);
                let along = ((dx * across.0 + dy * across.1) >> 14) * self.turns;
                let phase = ((along >> 14) as u32).wrapping_add((node >> 32) as u32);
                even += mul(weight, cos(phase));
                odd += mul(weight, sin(phase));
            }
        }
        // Là où les rayures voisines s'annulent, la ravine s'efface au lieu de se casser.
        let size = ((even * even + odd * odd + milli(60) * ONE) as u64).isqrt() as i64;
        let inverse = (ONE * ONE) / size;
        (mul(even, inverse), mul(odd, inverse))
    }
}

/// Mémoires des bruits pendant un parcours. N'influence jamais le résultat.
#[derive(Default)]
struct Memos {
    wear: Memo,
    swells: [Memo; 3],
    grains: [Memo; 4],
    crags: [Memo; 3],
}

/// Lecture d'une zone : les nœuds du relief y sont tirés une fois.
pub(super) struct Probe<'a, R> {
    ground: &'a Ground<R>,
    /// Premier nœud, en pas de `LATTICE_MM`, et nœuds par ligne.
    corner: (i64, i64),
    wide: usize,
    nodes: Vec<i64>,
    /// Part des ravines à chaque nœud : nulle sur un chemin garanti.
    open: Vec<i64>,
    memos: Memos,
}

impl<'a, R: Relief> Probe<'a, R> {
    pub(super) fn over(ground: &'a Ground<R>, from: (i64, i64), to: (i64, i64)) -> Self {
        let corner = (
            from.0.div_euclid(LATTICE_MM) - 1,
            clamp_y(from.1).div_euclid(LATTICE_MM) - 1,
        );
        let wide = (to.0.div_euclid(LATTICE_MM) + 3 - corner.0) as usize;
        let tall = (clamp_y(to.1).div_euclid(LATTICE_MM) + 3 - corner.1) as usize;
        let mut nodes = Vec::with_capacity(wide * tall);
        let mut open = Vec::with_capacity(wide * tall);
        let mut memos = Default::default();
        for j in 0..tall as i64 {
            let y = clamp_y((corner.1 + j) * LATTICE_MM) as i32;
            for i in 0..wide as i64 {
                let x = ((corner.0 + i) * LATTICE_MM).rem_euclid(i64::from(WIDTH_MM)) as i32;
                let wide = ground
                    .inlets
                    .wide_mm_before(&ground.relief, &mut memos, x, y);
                nodes.push(i64::from(wide) << 12);
                open.push(off_trail(&ground.relief, x, y));
            }
        }
        Self {
            ground,
            corner,
            wide,
            nodes,
            open,
            memos: Memos::default(),
        }
    }

    /// Le relief lisse : hauteur interne et pente.
    fn base(&self, x: i64, y: i64) -> (i64, (i64, i64)) {
        const CELL: u32 = LATTICE_MM as u32;
        let (u, v) = (
            (x - self.corner.0 * LATTICE_MM) as u32,
            (y - self.corner.1 * LATTICE_MM) as u32,
        );
        let part = |rest: u32| (i64::from(rest) << SHIFT) / LATTICE_MM;
        let (wx, dx) = spline(part(u % CELL));
        let (wy, dy) = spline(part(v % CELL));
        let first = (v / CELL - 1) as usize * self.wide + (u / CELL - 1) as usize;
        let (mut height, mut east, mut south) = (0, 0, 0);
        for (row, (w, d)) in wy.iter().zip(&dy).enumerate() {
            let line = &self.nodes[first + row * self.wide..][..4];
            let sum = |weights: &[i64; 4]| -> i64 {
                let total: i64 = line.iter().zip(weights).map(|(n, w)| n * w).sum();
                total >> SHIFT
            };
            let level = sum(&wx);
            height += level * w;
            south += level * d;
            east += sum(&dx) * w;
        }
        // Les nœuds sont en 1/4 096 de millimètre.
        let slope = |sum: i64| (sum >> 12) / LATTICE_MM;
        (height >> (SHIFT + 12 - FINE), (slope(east), slope(south)))
    }

    /// Part des ravines en un point, entre les quatre nœuds voisins.
    fn off_trail(&self, x: i64, y: i64) -> i64 {
        let (u, v) = (
            x - self.corner.0 * LATTICE_MM,
            y - self.corner.1 * LATTICE_MM,
        );
        let part = |rest: i64| ((rest % LATTICE_MM) << SHIFT) / LATTICE_MM;
        let (tx, ty) = (part(u), part(v));
        let first = (v / LATTICE_MM) as usize * self.wide + (u / LATTICE_MM) as usize;
        let line = |k: usize| self.open[k] + mul(self.open[k + 1] - self.open[k], tx);
        let (top, bottom) = (line(first), line(first + self.wide));
        top + mul(bottom - top, ty)
    }

    /// [`Self::undug`], et le creux des vasques.
    pub(super) fn at(&mut self, x: i64, y: i64) -> Spot {
        let mut spot = self.undug(x, y);
        if let Some(basins) = self.ground.relief.basins() {
            let place = (x.rem_euclid(i64::from(WIDTH_MM)), clamp_y(y));
            spot.height = basins.dig(self.ground, place, spot.height);
        }
        spot
    }

    /// `x` déroulé, dans la zone demandée à `over`.
    pub(super) fn undug(&mut self, x: i64, y: i64) -> Spot {
        let y = clamp_y(y);
        let ground = self.ground;
        let (mut height, mut slope) = self.base(x, y);
        let wide = height;
        let off_trail = self.off_trail(x, y);
        let x = x.rem_euclid(i64::from(WIDTH_MM));
        let mut lift = |wave: Wave, amplitude: i64, part: i64, slope: &mut (i64, i64)| {
            height += (mul(wave.value, part) * amplitude) >> (SHIFT - FINE);
            slope.0 += mul(wave.slope.0, part);
            slope.1 += mul(wave.slope.1, part);
        };
        // Un versant raide se débarrasse de ce qui est meuble : le bruit s'y éteint.
        let damp = |slope: (i64, i64)| {
            let square = mul(slope.0, slope.0) + mul(slope.1, slope.1);
            (ONE * ONE) / (ONE + square)
        };

        let mut steer = slope;
        for (k, octave) in ground.swells.iter().enumerate() {
            let wave = octave.at_before(&ground.directions, &mut self.memos.swells[k], x, y);
            lift(wave, SWELLS[k].2, damp(slope), &mut slope);
            if k == 0 {
                steer = ((steer.0 + slope.0) / 2, (steer.1 + slope.1) / 2);
            }
        }

        // Les ravines suivent les grandes formes seulement : une pente qui tourne en moins d'une
        // case de ravine les tordrait en volutes.
        let mut bed = 0;
        let mut steep = length(steer.0, steer.1);
        if steep > milli(100) {
            let wear = ground
                .wear
                .at_before(&ground.directions, &mut self.memos.wear, x, y);
            let wear = milli(250) + mul(ramp(milli(-450), milli(350), wear.value), milli(750));
            let wear = mul(wear, ramp(0, GULLY_CALM << FINE, wide.abs()));
            let wear = mul(wear, off_trail);
            for gully in &ground.gullies {
                if steep <= milli(100) {
                    break;
                }
                let part = mul(ramp(milli(100), milli(620), steep), wear);
                let inverse = (1_i64 << 58) / steep;
                let across = (-(steer.1 * inverse) >> 30, (steer.0 * inverse) >> 30);
                let (value, odd) = gully.at_before(x, y, across);
                // On creuse seulement : crêtes et pieds de versant gardent leur hauteur.
                let carve = mul((value - ONE) / 2, part);
                height += mul(carve, 2 * gully.depth);
                let flank = mul(mul(odd, part), gully.flank);
                slope.0 -= mul(flank, across.0);
                slope.1 -= mul(flank, across.1);
                // Les ravines plus fines ne tournent qu'à demi vers le flanc de celle-ci.
                steer.0 -= mul(flank, across.0) / 2;
                steer.1 -= mul(flank, across.1) / 2;
                bed = bed.max(mul((ONE - value) / 2, part));
                steep = length(steer.0, steer.1);
            }
        }

        let calm = damp(slope);
        for (k, octave) in ground.grains.iter().enumerate() {
            let wave = octave.at_before(&ground.directions, &mut self.memos.grains[k], x, y);
            height += (mul(wave.value, calm) * GRAINS[k].2) >> (SHIFT - FINE);
        }
        let bare = ramp(milli(560), milli(1_100), length(slope.0, slope.1));
        if bare > 0 {
            for (k, octave) in ground.crags.iter().enumerate() {
                let wave = octave.at_before(&ground.directions, &mut self.memos.crags[k], x, y);
                // Des dos arrondis séparés par des fissures.
                let fold = length(wave.value, milli(120)) - milli(380);
                height += (mul(fold, bare) * CRAGS[k].2) >> (SHIFT - FINE);
            }
        }
        let shore = ramp(0, SHORE_CALM << FINE, wide.abs());
        if shore < ONE {
            height = wide + mul(height - wide, shore);
        }
        if let Some(walls) = ground.relief.walls() {
            let detail = height - wide;
            height = ground
                .cutter
                .cut_before(&ground.directions, walls, (x, y), wide, detail);
        }
        Spot { height, gully: bed }
    }
}
