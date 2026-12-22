//! Tirage figé et versionné, propre à la crate. Changer l'algorithme impose de monter
//! [`RNG_VERSION`] : les graines et les sauvegardes en dépendent.

use crate::fixed::ONE;

pub const RNG_VERSION: u32 = 1;

/// SplitMix64 (Sebastiano Vigna, domaine public).
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Rng {
    state: u64,
}

impl Rng {
    pub fn new(seed: u64) -> Self {
        Self { state: seed }
    }

    pub fn state(&self) -> u64 {
        self.state
    }

    pub fn next_u64(&mut self) -> u64 {
        self.state = self.state.wrapping_add(0x9E37_79B9_7F4A_7C15);
        let mut z = self.state;
        z = (z ^ (z >> 30)).wrapping_mul(0xBF58_476D_1CE4_E5B9);
        z = (z ^ (z >> 27)).wrapping_mul(0x94D0_49BB_1331_11EB);
        z ^ (z >> 31)
    }

    /// Entier dans `0..bound` (0 si `bound` vaut 0).
    pub fn below(&mut self, bound: u32) -> u32 {
        (((self.next_u64() >> 32) * u64::from(bound)) >> 32) as u32
    }

    /// Entier dans `min..=max`.
    pub fn range(&mut self, min: i32, max: i32) -> i32 {
        debug_assert!(min <= max);
        min + self.below((max - min + 1) as u32) as i32
    }

    /// Arrondi au hasard d'une valeur Q16, juste en moyenne.
    pub fn round_q16(&mut self, value: i64) -> i64 {
        value / ONE + i64::from(i64::from(self.below(ONE as u32)) < value % ONE)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn matches_the_reference_sequence() {
        // Vecteur de référence publié pour SplitMix64, graine 1234567.
        let mut rng = Rng::new(1_234_567);
        assert_eq!(rng.next_u64(), 6_457_827_717_110_365_317);
        assert_eq!(rng.next_u64(), 3_203_168_211_198_807_973);
    }

    #[test]
    fn rounding_is_fair() {
        let mut rng = Rng::new(3);
        let sum: i64 = (0..10_000).map(|_| rng.round_q16(ONE * 5 / 4)).sum();
        assert!((12_200..12_800).contains(&sum), "{sum}");
    }
}
