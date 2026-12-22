//! Serveur autoritaire et client de référence.
//!
//! Le serveur reçoit des `Command`, les valide, avance `core_sim` et envoie à
//! chacun un `Snapshot` de sa zone d'intérêt. Le solo est ce même serveur sur
//! le canal mémoire.

mod bot;
mod client;
mod interest;
mod pacer;
mod server;

pub use bot::Bot;
pub use client::{Client, ClientState};
pub use interest::{interest_radius, observe};
pub use pacer::Pacer;
pub use server::{Server, ServerConfig, ServerStats};
