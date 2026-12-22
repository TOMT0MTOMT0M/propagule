//! Messages entre client et serveur : `Command`, `Snapshot`, `Event`.
//!
//! Un message = un octet de version, un octet de type, puis un corps binaire en
//! varints. Tout décodage est borné et rend une `DecodeError` au lieu de
//! paniquer. Les instantanés sont des deltas contre le dernier que le client a
//! acquitté, avec une position prédite (`position + vitesse × pas`) : une
//! créature qui va tout droit ne coûte rien.

mod messages;
mod replica;
mod view;
mod wire;

pub use messages::{
    ClientMessage, Command, Event, Refusal, RejectReason, SelfState, ServerMessage, Snapshot,
    Welcome, MAX_COMMANDS_PER_PACKET, MAX_EVENTS_PER_PACKET,
};
pub use replica::{ApplyError, Replica, SnapshotEncoder, HISTORY};
pub use view::{EntityDelta, EntityKind, EntityState, View, MAX_ENTITIES};
pub use wire::DecodeError;

/// À incrémenter à chaque changement du format.
pub const PROTOCOL_VERSION: u8 = 1;
/// Taille maximale d'un message client accepté par le serveur.
pub const MAX_CLIENT_MESSAGE: usize = 512;
/// Taille maximale d'un message serveur accepté par le client.
pub const MAX_SERVER_MESSAGE: usize = 64 * 1024;
