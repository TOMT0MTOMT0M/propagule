//! Carte du monde : la Terre de l'an 6200, condensée, praticable à pied (spec 017, lot 1).
//!
//! Fixe : continents, côtes, massifs, dix lieux, climat. Tiré par la graine : vallées, rivières,
//! lacs, crêtes, éboulis, forme des passages, limites fines des biomes. Tout est en entiers :
//! même graine, même carte, au bit près.

mod biome;
mod climate;
mod flow;
pub mod grid;
pub mod height;
mod map;
mod places;
mod relief;
mod shore;
mod trails;
mod walk;
mod walls;
mod water;

pub use biome::Biome;
pub use map::{Climate, Province, Water, WorldMap};
pub use places::{
    birthplaces, cell_at, center_of, globe_from_world, on_passage, world_from_globe, LonLat,
};
pub use trails::Trail;
pub use walk::{Reach, EASY_CLIMB, HARD_CLIMB, LONGEST_SWIM_M};
pub use walls::{Post, Shape, Wall, WallKind};
pub use water::Fields;

/// Monte à chaque changement de la carte.
pub const PLANET_VERSION: u32 = 4;
/// Largeur est-ouest, en millimètres : l'est rejoint l'ouest.
pub const WIDTH_MM: i32 = 64_512_000;
/// Profondeur nord-sud, en millimètres : bornée.
pub const DEPTH_MM: i32 = 32_256_000;
