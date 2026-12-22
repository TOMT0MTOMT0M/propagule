//! Outils en entiers des capacités : racine cubique et puissances fractionnaires de la masse.

/// Racine cubique entière, arrondie vers le bas.
pub(crate) fn icbrt(value: u128) -> u64 {
    let mut root = 0u128;
    // 42 bits suffisent : au-delà, le cube ne tient plus dans un u128.
    for bit in (0..42).rev() {
        let candidate = root | (1 << bit);
        if candidate * candidate * candidate <= value {
            root = candidate;
        }
    }
    root as u64
}

/// Longueur d'un vecteur unitaire.
pub(crate) const UNIT: i64 = 1 << 14;

/// Sinus en [`UNIT`], l'angle étant compté en `half` pas pour un demi-tour. Formule de Bhaskara :
/// erreur sous 0,002, et une symétrie exacte.
pub(crate) fn sin_turn(step: i64, half: i64) -> i64 {
    let step = step.rem_euclid(2 * half);
    if step > half {
        return -sin_turn(step - half, half);
    }
    let p = step * (half - step);
    UNIT * 16 * p / (5 * half * half - 4 * p)
}

pub(crate) fn cos_turn(step: i64, half: i64) -> i64 {
    // `half` est pair partout où on s'en sert.
    sin_turn(step + half / 2, half)
}

/// Masses couvertes par les tables : 2^0 à 2^27 g, soit 134 t.
const OCTAVES: usize = 28;

/// `65536 · M^-0,17`, M en kg, aux masses `2^k` grammes. Table figée, version 1.
const MASS_POW_017: [u32; OCTAVES] = [
    212070, 188497, 167544, 148921, 132367, 117653, 104575, 92951, 82619, 73435, 65272, 58017,
    51568, 45836, 40741, 36212, 32187, 28609, 25429, 22602, 20090, 17857, 15872, 14108, 12539,
    11146, 9907, 8805,
];

/// `65536 · M^-0,32`, mêmes masses. Table figée, version 1.
const MASS_POW_032: [u32; OCTAVES] = [
    597695, 478796, 383549, 307249, 246128, 197166, 157944, 126524, 101355, 81192, 65041, 52102,
    41737, 33435, 26783, 21455, 17187, 13768, 11029, 8835, 7078, 5670, 4542, 3638, 2915, 2335,
    1870, 1498,
];

/// `65536 · M^-0,17` (M en kg).
pub(crate) fn mass_pow_017(mass_g: u64) -> u64 {
    interpolate(&MASS_POW_017, mass_g)
}

/// `65536 · M^-0,32` (M en kg).
pub(crate) fn mass_pow_032(mass_g: u64) -> u64 {
    interpolate(&MASS_POW_032, mass_g)
}

/// Linéaire entre deux octaves ; erreur sous 3 % (la corde passe un peu au-dessus de la courbe).
fn interpolate(table: &[u32; OCTAVES], mass_g: u64) -> u64 {
    let mass = mass_g.clamp(1, 1 << (OCTAVES - 1));
    let k = mass.ilog2() as usize;
    let here = u64::from(table[k]);
    let next = u64::from(table[(k + 1).min(OCTAVES - 1)]);
    here - (((here - next) * (mass - (1 << k))) >> k)
}

/// Logarithme de base 2 en 1/256, linéaire dans chaque octave.
pub(crate) fn log2_q8(value: u64) -> u64 {
    let value = value.max(1);
    let k = value.ilog2();
    (u64::from(k) << 8) + ((u128::from(value - (1 << k)) << 8) >> k) as u64
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn matches_floating_point() {
        for value in [0u128, 1, 7, 8, 26, 27, 1_000_000, 1 << 100] {
            let root = u128::from(icbrt(value));
            assert!(root.pow(3) <= value && (root + 1).pow(3) > value);
        }
        for mass in [3u64, 47, 300, 1_000, 25_000, 600_000, 9_000_000] {
            let real = |p: f64| (mass as f64 / 1000.0).powf(p) * 65_536.0;
            assert!((mass_pow_017(mass) as f64 / real(-0.17) - 1.0).abs() < 0.015);
            assert!((mass_pow_032(mass) as f64 / real(-0.32) - 1.0).abs() < 0.03);
        }
    }
}
