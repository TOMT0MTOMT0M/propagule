//! La planète : une carte plate qui boucle d'est en ouest (`docs/adr/0005-monde-continu.md`).
//! `x` croît vers l'est, `y` vers le sud, en millimètres ; 0 au niveau de la mer.

pub mod height;

/// Monte à chaque changement de la carte.
pub const PLANET_VERSION: u32 = 1;
/// Tour du monde, d'ouest en est. La carte boucle.
pub const WIDTH_MM: i32 = 64_512_000;
/// Du bord nord au bord sud. La carte s'arrête là.
pub const DEPTH_MM: i32 = 32_256_000;
