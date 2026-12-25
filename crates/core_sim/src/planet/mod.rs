//! Carte du monde : une planète condensée, praticable à pied (spec 017, lot 1).
//!
//! Tout est tiré par la graine : continents, massifs, climat, rivières, biomes, dix lieux. Tout est
//! en entiers : même graine, même planète, au bit près.

mod biome;
mod births;
mod climate;
mod flow;
pub mod grid;
pub mod heard;
pub mod height;
mod map;
mod passages;
mod places;
mod relief;
mod shore;
pub mod tectonics;
mod trails;
mod walk;
mod walls;
mod water;

pub use biome::Biome;
pub use map::{Climate, Province, Water, WorldMap};
pub use places::{cell_at, center_of, globe_from_world, world_from_globe, LonLat};
pub use trails::Trail;
pub use walk::{Reach, EASY_CLIMB, HARD_CLIMB, LONGEST_SWIM_M};
pub use walls::{Post, Shape, Wall, WallKind};
pub use water::Fields;

/// Monte à chaque changement de la carte.
pub const PLANET_VERSION: u32 = 6;
/// Largeur est-ouest, en millimètres : l'est rejoint l'ouest.
pub const WIDTH_MM: i32 = 64_512_000;
/// Profondeur nord-sud, en millimètres : bornée.
pub const DEPTH_MM: i32 = 32_256_000;
