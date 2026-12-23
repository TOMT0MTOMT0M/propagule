//! Virgule fixe du relief. Une part ou une pente vaut `ONE` = 2^28 : assez fin pour qu'aucun
//! arrondi ne se voie au pas de 0,375 m, assez petit pour qu'un produit tienne dans 64 bits.

pub const SHIFT: u32 = 28;
pub const ONE: i64 = 1 << SHIFT;

#[inline(always)]
pub fn mul(a: i64, b: i64) -> i64 {
    (a * b) >> SHIFT
}

/// Constante écrite en millièmes.
pub const fn milli(value: i64) -> i64 {
    (value << SHIFT) / 1_000
}

#[inline(always)]
pub fn mix(a: i64, b: i64, part: i64) -> i64 {
    a + mul(b - a, part)
}

/// 0 sous `low`, 1 au-dessus de `high`, sans cassure de pente entre les deux.
#[inline(always)]
pub fn ramp(low: i64, high: i64, x: i64) -> i64 {
    let t = ((x.clamp(low, high) - low) << SHIFT) / (high - low);
    mul(mul(t, t), 3 * ONE - 2 * t)
}

/// Longueur d'un vecteur dont les composantes restent sous 5.
#[inline(always)]
pub fn length(x: i64, y: i64) -> i64 {
    ((x * x + y * y) as u64).isqrt() as i64
}

/// Sinus d'un angle où un tour vaut 2^32. Polynôme impair, exact en 0 et au quart de tour, où sa
/// dérivée s'annule : la courbe et sa pente n'ont aucune cassure.
#[inline(always)]
pub fn sin(turn: u32) -> i64 {
    const A: i64 = 421_657_428; // pi / 2
    const C: i64 = 19_004_255; // A - 3 B + 5 C = 0 et A - B + C = 1
    const B: i64 = A + C - ONE;
    let half = i64::from(turn & 0x7FFF_FFFF);
    let z = half.min((1 << 31) - half) >> 2;
    let z2 = mul(z, z);
    let value = mul(z, A - mul(z2, B - mul(z2, C)));
    if turn < 0x8000_0000 {
        value
    } else {
        -value
    }
}

#[inline(always)]
pub fn cos(turn: u32) -> i64 {
    sin(turn.wrapping_add(0x4000_0000))
}
