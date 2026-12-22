//! Virgule fixe Q16 : `ONE` vaut 1. Les quantités de matière sont des `i64` positifs.

pub const ONE: i64 = 1 << 16;

/// `value * factor`, `factor` en Q16.
pub fn mul(value: i64, factor: i64) -> i64 {
    (value * factor) >> 16
}

/// `a / b` en Q16 (0 si `b` est nul).
pub fn ratio(a: i64, b: i64) -> i64 {
    if b <= 0 {
        0
    } else {
        (a << 16) / b
    }
}

/// Fraction `num / den` en Q16, pour écrire les constantes du modèle.
pub const fn frac(num: i64, den: i64) -> i64 {
    num * ONE / den
}

/// `2^(-k/16)` en Q16, pour `k` dans `0..16`.
const INVERSE_ROOTS: [i64; 16] = [
    65536, 62757, 60097, 57549, 55109, 52773, 50535, 48393, 46341, 44376, 42495, 40693, 38968,
    37316, 35734, 34219,
];

/// `2^(-k/16)` en Q16.
pub fn inverse_root(k: u32) -> i64 {
    INVERSE_ROOTS[(k % 16) as usize] >> (k / 16)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn root_table_is_right() {
        for k in 0..16 {
            let exact = 65536.0 * 2f64.powf(-f64::from(k) / 16.0);
            assert!((inverse_root(k) as f64 - exact).abs() <= 1.0, "k = {k}");
        }
        assert_eq!(inverse_root(16), ONE / 2);
    }
}
