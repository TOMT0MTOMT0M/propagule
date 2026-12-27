//! Deux transports sous un seul : l'hôte joue par le canal mémoire, ses amis par le réseau, et un
//! seul serveur les sert tous.
//!
//! Partage des numéros : l'interlocuteur `n` du premier transport devient `2n`, celui du second
//! `2n + 1`. Le bit de poids faible dit donc à qui rendre un message, sans table à tenir. Un
//! `Both` peut en contenir un autre.
//!
//! Côté serveur seulement : [`PeerId::SERVER`] n'a pas de sens ici.

use crate::{LinkStats, PeerId, SendError, Transport};

/// Messages sans numéro possible sautés par appel à `recv`, pour toujours rendre la main.
const MAX_SKIPPED: usize = 64;

pub struct Both<A: Transport, B: Transport> {
    first: A,
    second: B,
    /// À qui le tour d'être lu : un côté inondé n'affame pas l'autre.
    second_next: bool,
}

/// Interlocuteur tel que son propre transport le connaît.
enum Inner {
    First(PeerId),
    Second(PeerId),
}

fn inner(peer: PeerId) -> Inner {
    let id = PeerId(peer.0 / 2);
    if peer.0.is_multiple_of(2) {
        Inner::First(id)
    } else {
        Inner::Second(id)
    }
}

/// Prochain message d'un côté, sous son numéro commun. Un numéro trop grand pour être partagé est
/// oublié plutôt que confondu avec un autre.
fn read<T: Transport>(link: &mut T, side: u32) -> Option<(PeerId, Vec<u8>)> {
    for _ in 0..MAX_SKIPPED {
        let (peer, message) = link.recv()?;
        if let Some(double) = peer.0.checked_mul(2) {
            return Some((PeerId(double + side), message));
        }
        link.forget(peer);
    }
    None
}

impl<A: Transport, B: Transport> Both<A, B> {
    pub fn new(first: A, second: B) -> Self {
        Self {
            first,
            second,
            second_next: false,
        }
    }

    pub fn first(&self) -> &A {
        &self.first
    }

    pub fn second(&self) -> &B {
        &self.second
    }
}

impl<A: Transport, B: Transport> Transport for Both<A, B> {
    fn send(&mut self, peer: PeerId, message: &[u8]) -> Result<(), SendError> {
        match inner(peer) {
            Inner::First(id) => self.first.send(id, message),
            Inner::Second(id) => self.second.send(id, message),
        }
    }

    fn recv(&mut self) -> Option<(PeerId, Vec<u8>)> {
        let second_first = self.second_next;
        self.second_next = !second_first;
        if second_first {
            read(&mut self.second, 1).or_else(|| read(&mut self.first, 0))
        } else {
            read(&mut self.first, 0).or_else(|| read(&mut self.second, 1))
        }
    }

    fn forget(&mut self, peer: PeerId) {
        match inner(peer) {
            Inner::First(id) => self.first.forget(id),
            Inner::Second(id) => self.second.forget(id),
        }
    }

    fn stats(&self, peer: PeerId) -> LinkStats {
        match inner(peer) {
            Inner::First(id) => self.first.stats(id),
            Inner::Second(id) => self.second.stats(id),
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::memory::memory_link;

    #[test]
    fn the_same_number_on_both_sides_stays_two_peers() {
        let (first, to_first) = memory_link();
        let (second, to_second) = memory_link();
        let mut both = Both::new(first, second);
        let (mut a, mut b) = (to_first.connect(), to_second.connect());
        a.send(PeerId::SERVER, b"from a").unwrap();
        b.send(PeerId::SERVER, b"from b").unwrap();
        let (peer_a, message) = both.recv().unwrap();
        assert_eq!(message, b"from a");
        let (peer_b, message) = both.recv().unwrap();
        assert_eq!(message, b"from b");
        assert_ne!(peer_a, peer_b);

        both.send(peer_b, b"to b").unwrap();
        assert!(a.recv().is_none());
        assert_eq!(b.recv(), Some((PeerId::SERVER, b"to b".to_vec())));
        assert_eq!(both.stats(peer_a).sent_bytes, 0);
        assert_eq!(both.stats(peer_b).sent_bytes, 4);

        both.forget(peer_b);
        assert!(matches!(
            both.send(peer_b, b"x"),
            Err(SendError::UnknownPeer)
        ));
        both.send(peer_a, b"to a").unwrap();
    }

    #[test]
    fn a_flooded_side_does_not_starve_the_other() {
        let (first, to_first) = memory_link();
        let (second, to_second) = memory_link();
        let mut both = Both::new(first, second);
        let (mut a, mut b) = (to_first.connect(), to_second.connect());
        for _ in 0..100 {
            a.send(PeerId::SERVER, b"noise").unwrap();
        }
        b.send(PeerId::SERVER, b"friend").unwrap();
        let early: Vec<_> = (0..2).filter_map(|_| both.recv()).collect();
        assert!(early.iter().any(|(_, message)| message == b"friend"));
        assert_eq!(std::iter::from_fn(|| both.recv()).count(), 99);
    }
}
