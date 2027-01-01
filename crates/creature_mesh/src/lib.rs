//! Du génome au maillage : squelette, anatomie, champ implicite, surface nets, affinage et poids
//! de skinning.
//!
//! Rust pur, sans Godot, sans état global : un appel se lance tel quel dans une tâche de fond.
//! Les flottants sont admis ici, deux machines peuvent donc donner des maillages très légèrement
//! différents ; seules la recette et les statistiques de `creature_core` font foi.
//!
//! Unités en mètres, Y vers le haut, Z vers l'avant. Triangles en sens antihoraire vus de
//! l'extérieur (Godot attend le sens horaire : le pont devra inverser l'ordre).

#![forbid(unsafe_code)]

pub mod anatomy;
pub mod brood;
pub mod coat;
pub mod families;
pub mod fauna;
pub mod feet;
pub mod field;
mod fronts;
pub mod habitat;
pub mod heads;
pub mod horn;
pub mod lod;
pub mod looks;
pub mod mammals;
pub mod markings;
mod masses;
pub mod mesher;
pub mod outline;
pub mod refine;
pub mod rig;
pub mod robe;
pub mod samples;
pub mod shape;
pub mod sheet;
pub mod skeleton;
pub mod skin;
pub mod species;
pub mod supports;
pub mod tail;
pub mod trame;
pub mod veil;
pub mod veil_cloth;

pub use coat::{dress, face, grow, grow_marked, grow_until, Coat, Dressed, Grown, Pattern};
pub use fast_surface_nets::glam;
pub use heads::{Form as HeadForm, HeadKind};
pub use lod::Level;
pub use markings::Marks;
pub use mesher::{build, build_until, build_with_head, CreatureMesh, MeshError, Quality, Stop};
pub use shape::{Brawn, Flesh, Leather, Legs, Shape, Size};
pub use skeleton::{Bone, Skeleton};
pub use skin::{SkinWeights, INFLUENCES};
pub use supports::Supports;
pub use tail::{Carriage, Tail};
pub use trame::{compose, compose_kept, mouth_most, paid_mouth, TrameChoices};
