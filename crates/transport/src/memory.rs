//! Canal mémoire : le solo, et les tests sans horloge.

use std::collections::BTreeMap;
use std::sync::atomic::{AtomicU32, Ordering};
use std::sync::mpsc::{sync_channel, Receiver, SyncSender, TrySendError};
use std::sync::{Arc, Mutex, MutexGuard};

use crate::{LinkStats, PeerId, SendError, Transport};

/// Messages en attente par sens. Au-delà, le message est perdu, comme sur UDP.
const QUEUE: usize = 1024;

type Outboxes = BTreeMap<PeerId, SyncSender<Vec<u8>>>;

/// Crée l'extrémité serveur et de quoi y connecter des clients.
pub fn memory_link() -> (MemoryServer, MemoryConnector) {
    let (to_server, inbox) = sync_channel(QUEUE);
    let outboxes = Arc::new(Mutex::new(Outboxes::new()));
    let server = MemoryServer {
        inbox,
        outboxes: Arc::clone(&outboxes),
        stats: BTreeMap::new(),
    };
    let connector = MemoryConnector {
        to_server,
        outboxes,
        next_peer: Arc::new(AtomicU32::new(1)),
    };
    (server, connector)
}

fn lock(outboxes: &Mutex<Outboxes>) -> MutexGuard<'_, Outboxes> {
    // Un fil qui a paniqué ne laisse pas la table dans un état incohérent.
    outboxes.lock().unwrap_or_else(|e| e.into_inner())
}

fn push<T>(queue: &SyncSender<T>, message: T) -> Result<(), SendError> {
    match queue.try_send(message) {
        Ok(()) | Err(TrySendError::Full(_)) => Ok(()),
        Err(TrySendError::Disconnected(_)) => Err(SendError::Closed),
    }
}

#[derive(Clone)]
pub struct MemoryConnector {
    to_server: SyncSender<(PeerId, Vec<u8>)>,
    outboxes: Arc<Mutex<Outboxes>>,
    next_peer: Arc<AtomicU32>,
}

impl MemoryConnector {
    pub fn connect(&self) -> MemoryClient {
        let id = PeerId(self.next_peer.fetch_add(1, Ordering::Relaxed));
        let (outbox, inbox) = sync_channel(QUEUE);
        lock(&self.outboxes).insert(id, outbox);
        MemoryClient {
            id,
            to_server: self.to_server.clone(),
            inbox,
            stats: LinkStats::default(),
        }
    }
}

pub struct MemoryServer {
    inbox: Receiver<(PeerId, Vec<u8>)>,
    outboxes: Arc<Mutex<Outboxes>>,
    stats: BTreeMap<PeerId, LinkStats>,
}

impl Transport for MemoryServer {
    fn send(&mut self, peer: PeerId, message: &[u8]) -> Result<(), SendError> {
        let outboxes = lock(&self.outboxes);
        let outbox = outboxes.get(&peer).ok_or(SendError::UnknownPeer)?;
        push(outbox, message.to_vec())?;
        let stats = self.stats.entry(peer).or_default();
        stats.sent_bytes += message.len() as u64;
        stats.sent_datagrams += 1;
        Ok(())
    }

    fn recv(&mut self) -> Option<(PeerId, Vec<u8>)> {
        let (peer, message) = self.inbox.try_recv().ok()?;
        let stats = self.stats.entry(peer).or_default();
        stats.received_bytes += message.len() as u64;
        stats.received_datagrams += 1;
        Some((peer, message))
    }

    fn forget(&mut self, peer: PeerId) {
        lock(&self.outboxes).remove(&peer);
        self.stats.remove(&peer);
    }

    fn stats(&self, peer: PeerId) -> LinkStats {
        self.stats.get(&peer).copied().unwrap_or_default()
    }
}

pub struct MemoryClient {
    id: PeerId,
    to_server: SyncSender<(PeerId, Vec<u8>)>,
    inbox: Receiver<Vec<u8>>,
    stats: LinkStats,
}

impl Transport for MemoryClient {
    fn send(&mut self, peer: PeerId, message: &[u8]) -> Result<(), SendError> {
        if peer != PeerId::SERVER {
            return Err(SendError::UnknownPeer);
        }
        push(&self.to_server, (self.id, message.to_vec()))?;
        self.stats.sent_bytes += message.len() as u64;
        self.stats.sent_datagrams += 1;
        Ok(())
    }

    fn recv(&mut self) -> Option<(PeerId, Vec<u8>)> {
        let message = self.inbox.try_recv().ok()?;
        self.stats.received_bytes += message.len() as u64;
        self.stats.received_datagrams += 1;
        Some((PeerId::SERVER, message))
    }

    fn forget(&mut self, _peer: PeerId) {}

    fn stats(&self, _peer: PeerId) -> LinkStats {
        self.stats
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn messages_reach_the_right_peer() {
        let (mut server, connector) = memory_link();
        let (mut a, mut b) = (connector.connect(), connector.connect());
        a.send(PeerId::SERVER, b"from a").unwrap();
        b.send(PeerId::SERVER, b"from b").unwrap();
        let (peer_a, message) = server.recv().unwrap();
        assert_eq!(message, b"from a");
        let (peer_b, _) = server.recv().unwrap();
        assert_ne!(peer_a, peer_b);
        server.send(peer_b, b"to b").unwrap();
        assert!(a.recv().is_none());
        assert_eq!(b.recv(), Some((PeerId::SERVER, b"to b".to_vec())));
        server.forget(peer_b);
        assert!(matches!(
            server.send(peer_b, b"x"),
            Err(SendError::UnknownPeer)
        ));
    }

    #[test]
    fn a_full_queue_drops_instead_of_blocking() {
        let (mut server, connector) = memory_link();
        let mut client = connector.connect();
        for _ in 0..QUEUE + 10 {
            client.send(PeerId::SERVER, b"x").unwrap();
        }
        assert_eq!(std::iter::from_fn(|| server.recv()).count(), QUEUE);
    }
}
