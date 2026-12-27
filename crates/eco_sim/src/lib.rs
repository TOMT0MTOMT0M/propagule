//! eco_sim — populations, niches et évolution à basse fréquence (niveau L2). Rust pur.
//!
//! Le milieu est une grille de zones (colonnes d'ouest en est, rangées de la surface au fond).
//! Tout ce qui vit est fait de matière, qui circule sans jamais se créer ni se perdre :
//! nutriments dissous → vivants → restes et matière organique → nutriments. Les seuls échanges
//! avec l'extérieur sont l'apport, le lessivage et le prélèvement du joueur, tenus dans un bilan
//! ([`World::matter_balance`]).
//!
//! Le lieu de départ est une donnée, [`Site`] : sel, acidité, oxygène, trouble, polluants,
//! rayonnement et courant décident de ce qui peut y vivre.
//!
//! À côté de l'eau, [`land`] fait vivre un pays : les espèces de terre, province par province.
//!
//! Tout est en entiers ou en virgule fixe Q16 : même graine et mêmes appels, même
//! [`World::state_hash`] partout.
//!
//! ```
//! use eco_sim::{Params, World};
//! let mut world = World::new(42, Params::default());
//! world.advance();
//! assert_eq!(world.generation(), 1);
//! assert!(world.living_species().count() >= 3);
//! ```

#![forbid(unsafe_code)]

// The test data of `tests/data` name the crate from outside.
#[cfg(test)]
extern crate self as eco_sim;

mod evolution;
pub mod fixed;
pub mod genome;
mod hash;
pub mod land;
pub mod rng;
pub mod site;
mod step;
pub mod tree;
pub mod world;

pub use genome::{Feeding, Genome};
pub use site::Site;
pub use tree::{SpeciesId, SpeciesRecord};
pub use world::{Params, World, Zone};

/// À incrémenter dès qu'une règle ou une constante change le déroulement d'une graine.
pub const MODEL_VERSION: u32 = 2;
