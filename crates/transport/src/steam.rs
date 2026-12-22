//! Emplacement réservé au transport Steam. Rien n'est codé.
//!
//! Prévu : `SteamTransport` met en œuvre [`crate::Transport`] sur
//! `ISteamNetworkingSockets` (crate `steamworks`), relais Steam compris.
//!
//! - `send` : messages non fiables sans Nagle. Steam fragmente lui-même, donc
//!   pas l'en-tête de fragment de [`crate::udp`].
//! - `recv` : messages d'un groupe d'interrogation, `PeerId` tiré de la connexion.
//! - `forget` : fermeture de la connexion.
//!
//! Seule cette crate initialisera Steam. Lier le SDK Steamworks (propriétaire) à
//! du code GPL demande d'abord l'ADR sur l'exception de licence (jalon 0).
