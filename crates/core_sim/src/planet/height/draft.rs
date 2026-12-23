//! Relief provisoire du ruban (spec 020), en attendant la carte du monde de la spec 017 :
//! continents, plaines, collines et massifs, sans rivière ni climat. Tout dépend de la graine.

use super::fixed::{length, milli, mix, mul, ramp, ONE};
use super::noise::{draw, salt, Directions, Memo, Octave};
use super::Relief;
use crate::planet::{DEPTH_MM, WIDTH_MM};
use crate::Vec2;

/// Rayon du massif placé d'office au nord de la plaine, et sa distance au parallèle du milieu.
const MASSIF_REACH: i64 = 5_200_000;
const MASSIF_NORTH: i64 = 4_300_000;

/// Une plaine d'un tenant suit le parallèle du milieu sur tout le tour du monde : la marche
/// d'essai y trouve toujours une terre continue, passage est-ouest compris.
pub struct DraftRelief {
    directions: Directions,
    /// Méridien du massif, tiré de la graine, assez loin de la couture.
    massif: i64,
    lands: [Octave; 3],
    ranges: Octave,
    downs: Octave,
    hills: [Octave; 3],
    crests: [Octave; 4],
}

impl DraftRelief {
    pub fn new(seed: u64) -> Self {
        let octave = |domain, turn, cell| Octave::new(salt(seed, domain), turn, cell, 1);
        let width = i64::from(WIDTH_MM);
        Self {
            directions: Directions::new(),
            massif: width / 8 + (draw(salt(seed, 13), 0, 0) >> 32) as i64 % (width * 3 / 4),
            lands: [
                octave(1, (1, 0), 8_064_000),
                octave(2, (3, 4), 21_504_000),
                octave(3, (12, 5), 21_504_000),
            ],
            ranges: octave(4, (4, 3), 32_256_000),
            downs: octave(5, (3, 4), 16_128_000),
            hills: [
                octave(6, (3, 4), 5_376_000),
                octave(7, (12, 5), 7_168_000),
                octave(8, (1, 0), 288_000),
            ],
            crests: [
                octave(9, (4, 3), 10_752_000),
                octave(10, (5, 12), 16_128_000),
                octave(11, (3, 4), 2_688_000),
                octave(12, (8, 15), 4_608_000),
            ],
        }
    }

    fn noise(&self, octave: &Octave, x: i64, y: i64) -> i64 {
        octave
            .at(&self.directions, &mut Memo::default(), x, y)
            .value
    }

    /// Crêtes, de 0 à 1 : chaque octave ne se découpe que sur les hauteurs de la précédente.
    fn crest(&self, x: i64, y: i64) -> i64 {
        let (mut sum, mut share, mut keep) = (0, milli(460), ONE);
        for octave in &self.crests {
            // Valeur absolue adoucie : une crête nette, jamais une lame.
            let fold = length(self.noise(octave, x, y), milli(60));
            let ridge = (ONE - fold).max(0);
            let ridge = mul(mul(ridge, ridge), keep);
            sum += mul(ridge, share);
            share = mul(share, milli(560));
            keep = mix(milli(300), ONE, (2 * ridge).min(ONE));
        }
        sum
    }
}

impl Relief for DraftRelief {
    fn altitude_mm(&self, at: Vec2) -> i32 {
        let x = i64::from(at.x.rem_euclid(WIDTH_MM));
        let y = i64::from(at.y.clamp(0, DEPTH_MM));
        let middle = i64::from(DEPTH_MM) / 2;
        let n = self.lands.each_ref().map(|o| self.noise(o, x, y));
        let land = mul(n[0], milli(600)) + mul(n[1], milli(300)) + mul(n[2], milli(150));

        // Part « loin de la plaine du milieu » ; sa lisière ondule.
        let off = (y - middle).abs();
        let away = ramp(700_000, 2_000_000, off + ((n[2] * 400_000) >> 28));
        let pole = (off << 28) / middle;
        let open = milli(550) + land - mul(mul(pole, pole), milli(1_700));
        let height = mix(milli(520) + mul(land, milli(150)), open, away);
        let shore = ramp(milli(-50), milli(250), height);

        let h = self.hills.each_ref().map(|o| self.noise(o, x, y));
        let hill = mul(h[0], milli(560)) + mul(h[1], milli(290)) + mul(h[2], milli(130));
        let rough = ramp(milli(-450), milli(450), self.noise(&self.downs, x, y));
        let hill = mul(
            mul(hill, milli(300) + mul(rough, milli(700))),
            mix(milli(400), ONE, away),
        );

        let (dx, dy) = ((x - self.massif) >> 8, (y - middle + MASSIF_NORTH) >> 8);
        let reach = MASSIF_REACH >> 8;
        let far = (((dx * dx + dy * dy) << 14) / (reach * reach)) << 14;
        let near = ramp(0, ONE, ONE - far);
        let range = ramp(milli(300), milli(850), self.noise(&self.ranges, x, y));
        let massif = mul(near.max(range), mul(away, shore));
        let massif = if massif > 0 {
            mul(massif, milli(230) + self.crest(x, y))
        } else {
            0
        };

        let mm = height * 60_000 + mul(hill, shore) * 52_000 + massif * 470_000;
        (mm >> 28) as i32
    }
}
