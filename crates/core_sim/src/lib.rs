//! Simulation autoritaire minimale : créatures, énergie, nourriture.
//!
//! Tout est en entiers (1 m = `UNITS_PER_METER` unités) et avance à pas fixe
//! (`TICK_HZ`). Même graine et mêmes commandes donnent la même `state_hash`.
//!
//! Le stockage est en `Vec` triés par identifiant et non en `bevy_ecs` : l'ordre
//! d'itération d'un ECS à archétypes change à chaque apparition ou disparition
//! (`swap_remove`), il faudrait donc trier chaque requête pour rester
//! déterministe. Avec deux types d'entités, les `Vec` donnent cet ordre
//! gratuitement. À réévaluer quand le nombre de composants grandira.

mod rng;
mod world;

pub use rng::{Rng, RNG_VERSION};
pub use world::{
    Action, Creature, Food, Player, PlayerId, RejectReason, SimEvent, Vec2, World, WorldConfig,
};

/// Pas de simulation par seconde.
pub const TICK_HZ: u32 = 30;
/// Unités de virgule fixe par mètre.
pub const UNITS_PER_METER: i32 = 256;
/// Énergie maximale d'une créature.
pub const MAX_ENERGY: i32 = 100_000;
/// Portée à laquelle une créature peut manger.
pub const EAT_RANGE: i32 = 3 * UNITS_PER_METER / 2;
/// Vitesse maximale d'un joueur, en unités par pas (environ 6 m/s).
pub const PLAYER_SPEED: i32 = 51;
/// Pas à attendre entre deux repas d'un joueur.
pub const EAT_COOLDOWN: u32 = 10;
/// Pas entre la mort d'un joueur et sa réapparition.
pub const RESPAWN_DELAY: u32 = 60;
