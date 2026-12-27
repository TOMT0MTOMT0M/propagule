//! Simulation autoritaire de la phase cellule : nage, nourriture, croissance, prédation.
//!
//! Tout est en entiers (1 µm = `UNITS_PER_UM` unités) et avance à pas fixe (`TICK_HZ`). Même
//! graine et mêmes commandes donnent la même `state_hash`.
//!
//! Le stockage est en `Vec` triés par identifiant et non en `bevy_ecs` : l'ordre
//! d'itération d'un ECS à archétypes change à chaque apparition ou disparition
//! (`swap_remove`), il faudrait donc trier chaque requête pour rester
//! déterministe. Avec deux types d'entités, les `Vec` donnent cet ordre
//! gratuitement. À réévaluer quand le nombre de composants grandira.

mod behavior;
pub mod bestiary;
pub mod clock;
mod complements;
pub mod country;
pub mod deal;
mod draft;
pub mod fauna;
mod forage;
mod grid;
pub mod herds;
pub mod hunt;
mod motion;
pub mod planet;
pub mod pond;
mod rng;
pub mod rules;
pub mod shore;
pub mod sites;
pub mod slope;
pub mod trame;
mod vec2;
pub mod vitals;
pub mod wild;
pub mod woods;
mod world;

pub use behavior::{Grouping, Manner, Temperament};
pub use complements::{Complements, Death, Experience, Report, SiteModifiers};
pub use creature_core::cell::CellRecipe;
pub use draft::Draft;
pub use motion::Body;
pub use rng::{Rng, RNG_VERSION};
pub use rules::MealRefusal;
pub use vec2::Vec2;
pub use world::{
    Action, Cell, Food, Player, PlayerId, RejectReason, SimEvent, Species, SpeciesConfig, World,
    WorldConfig,
};

/// À incrémenter quand une règle change : entre dans `World::state_hash`.
pub const RULES_VERSION: u32 = 3;
/// Pas de simulation par seconde.
pub const TICK_HZ: u32 = 30;
/// Unités de virgule fixe par micromètre.
pub const UNITS_PER_UM: i32 = 1024;
/// Pas entre la mort d'un joueur et sa réapparition.
pub const RESPAWN_DELAY: u32 = 45;
/// Répit d'un joueur qui (re)naît, en pas : personne ne peut le manger et les prédateurs
/// s'écartent de lui.
pub const BIRTH_SHIELD: u32 = 8 * TICK_HZ;
