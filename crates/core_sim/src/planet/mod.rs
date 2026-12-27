//! Carte du monde : une planÃ¨te condensÃ©e, praticable Ã  pied (spec 017, lot 1).
//!
//! Tout est tirÃ© par la graine : continents, massifs, climat, riviÃ¨res, biomes, dix lieux. Tout est
//! en entiers : mÃªme graine, mÃªme planÃ¨te, au bit prÃ¨s.

mod basins;
mod biome;
mod births;
mod climate;
mod cones;
mod flow;
pub mod grid;
pub mod heard;
pub mod height;
pub mod lakes;
mod map;
mod mend;
mod passages;
mod places;
mod relief;
mod shore;
pub mod sky;
pub mod tectonics;
mod trails;
mod view;
mod walk;
mod walls;
mod water;

pub use basins::{basin_at, basins_near, fresh_level_mm, ponds, served, Basin, Pond, WIDEST_MM};
pub use biome::Biome;
pub use map::{Climate, Province, Refusal, Water, WorldMap};
pub use places::{cell_at, center_of, globe_from_world, world_from_globe, LonLat};
pub use trails::Trail;
pub use view::{Outlook, Subject};
pub use walk::{Reach, EASY_CLIMB, HARD_CLIMB, LONGEST_SWIM_M};
pub use walls::{Post, Shape, Wall, WallKind, Walls};
pub use water::Fields;

/// Monte Ã  chaque changement de la carte.
pub const PLANET_VERSION: u32 = 8;
/// Largeur est-ouest, en millimÃ¨tres : l'est rejoint l'ouest.
pub const WIDTH_MM: i32 = 64_512_000;
/// Profondeur nord-sud, en millimÃ¨tres : bornÃ©e.
pub const DEPTH_MM: i32 = 32_256_000;
