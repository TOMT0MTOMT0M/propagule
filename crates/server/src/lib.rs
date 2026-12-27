//! Serveur autoritaire et client de référence.
//!
//! Le serveur reçoit des `Command`, les valide, avance `core_sim` et envoie à
//! chacun un `Snapshot` de sa zone d'intérêt. Le solo est ce même serveur sur
//! le canal mémoire.

mod bot;
mod client;
pub mod follow;
mod interest;
mod pacer;
pub mod party;
mod server;

pub use bot::Bot;
pub use client::{Client, ClientLink, ClientState, Loss};
pub use interest::{interest_radius, observe};
pub use pacer::Pacer;
pub use server::{Server, ServerConfig, ServerLink, ServerStats};
