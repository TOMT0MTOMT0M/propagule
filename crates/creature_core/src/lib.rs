//! Génome d'une créature : recette quantifiée, format binaire canonique, pose de repos et
//! statistiques tirées de la morphologie.
//!
//! [`Capabilities`] déduit du corps ce que la créature sait faire : courir, sauter, voler, nager,
//! creuser, grimper.
//!
//! Tout est en entiers : la recette, la pose et les statistiques sont identiques sur toutes les
//! machines. La géométrie visible (flottants) vit dans `creature_mesh`.
//!
//! Repère : Y vers le haut, Z vers l'avant, X vers la gauche ; plan de symétrie `x = 0`.
//! Longueurs en millimètres.
//!
//! Le module [`cell`] a son propre format et son propre repère : c'est la recette, plus simple,
//! d'une cellule de la première phase.

#![forbid(unsafe_code)]

pub mod body;
pub mod capabilities;
pub mod carrion;
pub mod cell;
pub mod codec;
mod fixed;
pub mod head;
pub mod layout;
pub mod part;
pub mod plan;
pub mod random;
pub mod recipe;
pub mod senses;
pub mod stats;
pub mod tissue;
pub mod trame;
pub mod tuning;

pub use body::Body;
pub use capabilities::Capabilities;
pub use codec::{decode, encode, DecodeError};
pub use head::{HeadGene, HeadType};
pub use layout::{Layout, PlacedSegment, Side};
pub use part::{Diet, Part, PartKind, Place};
pub use plan::random_creature;
pub use random::{random_recipe, Profile, SplitMix64};
pub use recipe::{Direction, Recipe, RecipeError, Segment, SegmentKind};
pub use senses::Senses;
pub use stats::Stats;
pub use tissue::Tissue;
pub use trame::{trame_lines, trame_spot, trame_spots, Line, LineKind, LinePoint, TrameSpot};
