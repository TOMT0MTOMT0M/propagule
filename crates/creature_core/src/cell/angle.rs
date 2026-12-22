//! Trigonométrie en entiers. Un tour vaut 65 536, `UNIT` vaut 1.

/// 1 en virgule fixe.
pub const UNIT: i32 = 4096;

/// Sinus en [`UNIT`], erreur sous 0,001. Symétries exactes : `sin(-a) == -sin(a)`.
pub fn sin(angle: u16) -> i32 {
    // Polynôme impair de degré 5, exact en 0 et au quart de tour, en 16384e.
    const A: i64 = 25_736;
    const B: i64 = 10_512;
    const C: i64 = 1_160;
    let half = i64::from(angle & 0x7FFF);
    let z = half.min(0x8000 - half);
    let z2 = (z * z) >> 14;
    let inner = B - ((z2 * C) >> 14);
    let value = (z * (A - ((z2 * inner) >> 14))) >> 14;
    let value = ((value + 2) >> 2) as i32;
    if angle < 0x8000 {
        value
    } else {
        -value
    }
}

/// Cosinus en [`UNIT`]. `cos(-a) == cos(a)` exactement.
pub fn cos(angle: u16) -> i32 {
    sin(angle.wrapping_add(0x4000))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn matches_the_real_sine_and_keeps_its_symmetries() {
        for a in 0..=u16::MAX {
            let real = (f64::from(a) / 65_536.0 * std::f64::consts::TAU).sin();
            let error = f64::from(sin(a)) / f64::from(UNIT) - real;
            assert!(error.abs() < 1e-3, "{a}: {error}");
            assert_eq!(sin(a.wrapping_neg()), -sin(a));
            assert_eq!(cos(a.wrapping_neg()), cos(a));
        }
    }
}
