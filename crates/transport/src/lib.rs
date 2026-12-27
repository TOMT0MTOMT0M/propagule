//! Transport de messages entre clients et serveur.
//!
//! Le contrat est celui d'un lien non fiable : un message arrive entier ou pas
//! du tout, éventuellement en double ou dans le désordre. La fiabilité (deltas
//! acquittés, commandes et événements répétés) est l'affaire du protocole.
//!
//! - [`memory`] : canal mémoire, pour le solo.
//! - [`udp`] : UDP, pour les tests et le serveur dédié, avec latence et perte
//!   simulées en option.
//! - [`both`] : deux transports réunis sous un seul serveur.
//! - [`steam`] : emplacement réservé.

pub mod both;
pub mod memory;
pub mod steam;
pub mod udp;

use std::fmt;

/// Interlocuteur, numéroté par le transport local. Pour un client, le serveur
/// est toujours [`PeerId::SERVER`].
#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord, Hash)]
pub struct PeerId(pub u32);

impl PeerId {
    pub const SERVER: PeerId = PeerId(0);
}

/// Octets de messages (en-têtes de fragment compris, en-têtes IP exclus).
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct LinkStats {
    pub sent_bytes: u64,
    pub sent_datagrams: u64,
    pub received_bytes: u64,
    pub received_datagrams: u64,
}

#[derive(Debug)]
pub enum SendError {
    UnknownPeer,
    TooLarge,
    /// L'autre extrémité n'existe plus.
    Closed,
    Io(std::io::Error),
}

impl fmt::Display for SendError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::UnknownPeer => write!(f, "unknown peer"),
            Self::TooLarge => write!(f, "message too large"),
            Self::Closed => write!(f, "link closed"),
            Self::Io(error) => write!(f, "{error}"),
        }
    }
}

impl std::error::Error for SendError {}

/// Aucune méthode ne bloque.
pub trait Transport {
    /// `Ok` ne garantit pas la livraison.
    fn send(&mut self, peer: PeerId, message: &[u8]) -> Result<(), SendError>;

    /// Prochain message reçu, s'il y en a un.
    fn recv(&mut self) -> Option<(PeerId, Vec<u8>)>;

    /// Libère ce qui est retenu pour cet interlocuteur. S'il réécrit, il peut
    /// revenir sous un autre `PeerId`.
    fn forget(&mut self, peer: PeerId);

    fn stats(&self, peer: PeerId) -> LinkStats;
}
