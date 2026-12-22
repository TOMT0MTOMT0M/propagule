//! UDP non bloquant. Les messages plus longs qu'un datagramme sûr sont coupés
//! en fragments ; un fragment perdu perd le message.
//!
//! Aucun chiffrement ni authentification : tests, réseau local et serveur dédié
//! de confiance. Le jeu en ligne passera par Steam.

use std::collections::{BTreeMap, VecDeque};
use std::io::{self, ErrorKind};
use std::net::{Ipv4Addr, Ipv6Addr, SocketAddr, UdpSocket};
use std::time::{Duration, Instant};

use crate::{LinkStats, PeerId, SendError, Transport};

/// Octets utiles par datagramme : passe sur tout chemin Internet courant.
const MAX_PAYLOAD: usize = 1200;
const MAX_FRAGMENTS: usize = 64;
/// Messages en cours de réassemblage, chez le client seulement.
const MAX_PARTIAL: usize = 4;
/// Adresses suivies par un serveur. Les suivantes sont ignorées.
const MAX_PEERS: usize = 256;
/// Datagrammes inutilisables sautés par appel à `recv`, pour toujours rendre la main.
const MAX_SKIPPED: usize = 64;

const WHOLE: u8 = 0;
const FRAGMENT: u8 = 1;

/// Défauts simulés, appliqués à l'émission, datagramme par datagramme.
#[derive(Clone, Copy, Debug)]
pub struct LinkConditions {
    /// Délai dans un sens.
    pub latency: Duration,
    /// Délai aléatoire ajouté, entre 0 et cette valeur (crée du désordre).
    pub jitter: Duration,
    /// Perte en pour mille.
    pub loss_per_mille: u16,
    pub seed: u64,
}

struct SimulatedLink {
    conditions: LinkConditions,
    rng: u64,
    /// Clé : échéance puis ordre d'émission.
    delayed: BTreeMap<(Instant, u64), (SocketAddr, Vec<u8>)>,
    order: u64,
    dropped: u64,
}

impl SimulatedLink {
    fn random(&mut self) -> u64 {
        // SplitMix64 : le même tirage que core_sim, sans en dépendre.
        self.rng = self.rng.wrapping_add(0x9E37_79B9_7F4A_7C15);
        let mut z = self.rng;
        z = (z ^ (z >> 30)).wrapping_mul(0xBF58_476D_1CE4_E5B9);
        z = (z ^ (z >> 27)).wrapping_mul(0x94D0_49BB_1331_11EB);
        z ^ (z >> 31)
    }

    fn push(&mut self, to: SocketAddr, datagram: Vec<u8>) {
        if self.random() % 1000 < u64::from(self.conditions.loss_per_mille) {
            self.dropped += 1;
            return;
        }
        let jitter = self.conditions.jitter.as_micros() as u64;
        let jitter = Duration::from_micros(self.random() % (jitter + 1));
        let due = Instant::now() + self.conditions.latency + jitter;
        self.order += 1;
        self.delayed.insert((due, self.order), (to, datagram));
    }

    fn pop_due(&mut self) -> Option<(SocketAddr, Vec<u8>)> {
        let first = self.delayed.first_entry()?;
        (first.key().0 <= Instant::now()).then(|| first.remove())
    }
}

enum Role {
    Server {
        by_addr: BTreeMap<SocketAddr, PeerId>,
        addrs: BTreeMap<PeerId, SocketAddr>,
        next_peer: u32,
    },
    Client {
        server: SocketAddr,
        partial: VecDeque<Partial>,
    },
}

struct Partial {
    id: u16,
    missing: usize,
    parts: Vec<Option<Vec<u8>>>,
}

pub struct UdpTransport {
    socket: UdpSocket,
    role: Role,
    stats: BTreeMap<PeerId, LinkStats>,
    next_message: u16,
    link: Option<SimulatedLink>,
}

impl UdpTransport {
    /// `bind` avec le port 0 laisse le système choisir ; voir [`Self::local_addr`].
    pub fn server(bind: SocketAddr, conditions: Option<LinkConditions>) -> io::Result<Self> {
        let role = Role::Server {
            by_addr: BTreeMap::new(),
            addrs: BTreeMap::new(),
            next_peer: 1,
        };
        Self::open(bind, role, conditions)
    }

    pub fn client(server: SocketAddr, conditions: Option<LinkConditions>) -> io::Result<Self> {
        let bind: SocketAddr = if server.is_ipv4() {
            (Ipv4Addr::UNSPECIFIED, 0).into()
        } else {
            (Ipv6Addr::UNSPECIFIED, 0).into()
        };
        let role = Role::Client {
            server,
            partial: VecDeque::new(),
        };
        Self::open(bind, role, conditions)
    }

    fn open(bind: SocketAddr, role: Role, conditions: Option<LinkConditions>) -> io::Result<Self> {
        let socket = UdpSocket::bind(bind)?;
        socket.set_nonblocking(true)?;
        Ok(Self {
            socket,
            role,
            stats: BTreeMap::new(),
            next_message: 0,
            link: conditions.map(|conditions| SimulatedLink {
                conditions,
                rng: conditions.seed,
                delayed: BTreeMap::new(),
                order: 0,
                dropped: 0,
            }),
        })
    }

    pub fn local_addr(&self) -> io::Result<SocketAddr> {
        self.socket.local_addr()
    }

    /// Datagrammes jetés par la perte simulée.
    pub fn simulated_drops(&self) -> u64 {
        self.link.as_ref().map_or(0, |l| l.dropped)
    }

    fn flush_delayed(&mut self) {
        while let Some((to, datagram)) = self.link.as_mut().and_then(SimulatedLink::pop_due) {
            // Un échec ici est une perte de plus.
            let _ = self.socket.send_to(&datagram, to);
        }
    }

    fn send_datagram(&mut self, peer: PeerId, to: SocketAddr, data: Vec<u8>) -> io::Result<()> {
        let stats = self.stats.entry(peer).or_default();
        stats.sent_bytes += data.len() as u64;
        stats.sent_datagrams += 1;
        if let Some(link) = &mut self.link {
            link.push(to, data);
            return Ok(());
        }
        match self.socket.send_to(&data, to) {
            Ok(_) => Ok(()),
            // Tampon plein, ou refus signalé par un envoi précédent : une perte.
            Err(e) if is_transient(&e) => Ok(()),
            Err(e) => Err(e),
        }
    }

    /// Interlocuteur d'une adresse, créé au besoin côté serveur.
    fn peer_of(&mut self, from: SocketAddr) -> Option<PeerId> {
        match &mut self.role {
            Role::Client { server, .. } => (from == *server).then_some(PeerId::SERVER),
            Role::Server {
                by_addr,
                addrs,
                next_peer,
            } => {
                if let Some(&peer) = by_addr.get(&from) {
                    return Some(peer);
                }
                if by_addr.len() >= MAX_PEERS {
                    return None;
                }
                let peer = PeerId(*next_peer);
                *next_peer = next_peer.checked_add(1)?;
                by_addr.insert(from, peer);
                addrs.insert(peer, from);
                Some(peer)
            }
        }
    }

    /// Message complet porté ou terminé par ce datagramme.
    fn accept(&mut self, datagram: &[u8]) -> Option<Vec<u8>> {
        match (datagram.split_first()?, &mut self.role) {
            ((&WHOLE, body), _) => Some(body.to_vec()),
            // Les messages client tiennent dans un datagramme : le serveur refuse
            // les fragments et ne retient donc rien pour un inconnu.
            ((&FRAGMENT, body), Role::Client { partial, .. }) => reassemble(partial, body),
            _ => None,
        }
    }
}

fn reassemble(partial: &mut VecDeque<Partial>, body: &[u8]) -> Option<Vec<u8>> {
    let (&[id_lo, id_hi, index, count], data) = body.split_first_chunk::<4>()?;
    let id = u16::from_le_bytes([id_lo, id_hi]);
    let (index, count) = (usize::from(index), usize::from(count));
    if index >= count || count > MAX_FRAGMENTS || data.is_empty() {
        return None;
    }
    let at = match partial.iter().position(|p| p.id == id) {
        Some(at) => at,
        None => {
            if partial.len() == MAX_PARTIAL {
                partial.pop_front();
            }
            partial.push_back(Partial {
                id,
                missing: count,
                parts: vec![None; count],
            });
            partial.len() - 1
        }
    };
    let entry = &mut partial[at];
    if entry.parts.len() != count {
        return None;
    }
    if entry.parts[index].is_none() {
        entry.parts[index] = Some(data.to_vec());
        entry.missing -= 1;
    }
    if entry.missing > 0 {
        return None;
    }
    let done = partial.remove(at)?;
    Some(done.parts.into_iter().flatten().flatten().collect())
}

fn is_transient(error: &io::Error) -> bool {
    matches!(
        error.kind(),
        ErrorKind::WouldBlock
            | ErrorKind::Interrupted
            | ErrorKind::ConnectionReset
            | ErrorKind::ConnectionRefused
    )
}

impl Transport for UdpTransport {
    fn send(&mut self, peer: PeerId, message: &[u8]) -> Result<(), SendError> {
        let to = match &self.role {
            Role::Client { server, .. } if peer == PeerId::SERVER => *server,
            Role::Client { .. } => return Err(SendError::UnknownPeer),
            Role::Server { addrs, .. } => *addrs.get(&peer).ok_or(SendError::UnknownPeer)?,
        };
        self.flush_delayed();
        if message.len() < MAX_PAYLOAD {
            let mut datagram = Vec::with_capacity(message.len() + 1);
            datagram.push(WHOLE);
            datagram.extend_from_slice(message);
            return self
                .send_datagram(peer, to, datagram)
                .map_err(SendError::Io);
        }
        let chunks = message.chunks(MAX_PAYLOAD - 5);
        let count = chunks.len();
        if count > MAX_FRAGMENTS {
            return Err(SendError::TooLarge);
        }
        self.next_message = self.next_message.wrapping_add(1);
        let [lo, hi] = self.next_message.to_le_bytes();
        for (index, chunk) in chunks.enumerate() {
            let mut datagram = vec![FRAGMENT, lo, hi, index as u8, count as u8];
            datagram.extend_from_slice(chunk);
            self.send_datagram(peer, to, datagram)
                .map_err(SendError::Io)?;
        }
        Ok(())
    }

    fn recv(&mut self) -> Option<(PeerId, Vec<u8>)> {
        self.flush_delayed();
        // Un octet de plus que permis : un datagramme trop long se reconnaît.
        let mut buffer = [0u8; MAX_PAYLOAD + 1];
        for _ in 0..MAX_SKIPPED {
            let (len, from) = match self.socket.recv_from(&mut buffer) {
                Ok(received) => received,
                Err(e) if e.kind() == ErrorKind::WouldBlock => return None,
                // Windows rend ici les refus ICMP et les datagrammes trop longs.
                Err(_) => continue,
            };
            if len > MAX_PAYLOAD {
                continue;
            }
            let Some(peer) = self.peer_of(from) else {
                continue;
            };
            let stats = self.stats.entry(peer).or_default();
            stats.received_bytes += len as u64;
            stats.received_datagrams += 1;
            match self.accept(&buffer[..len]) {
                Some(message) => return Some((peer, message)),
                // Côté serveur, rendre un message vide : l'appelant le refusera et
                // oubliera l'adresse, qui sinon occuperait une place pour rien.
                None if matches!(self.role, Role::Server { .. }) => {
                    return Some((peer, Vec::new()));
                }
                None => {}
            }
        }
        None
    }

    fn forget(&mut self, peer: PeerId) {
        self.stats.remove(&peer);
        if let Role::Server { by_addr, addrs, .. } = &mut self.role {
            if let Some(addr) = addrs.remove(&peer) {
                by_addr.remove(&addr);
            }
        }
    }

    fn stats(&self, peer: PeerId) -> LinkStats {
        self.stats.get(&peer).copied().unwrap_or_default()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    const LOCAL: (Ipv4Addr, u16) = (Ipv4Addr::LOCALHOST, 0);

    fn pair(conditions: Option<LinkConditions>) -> (UdpTransport, UdpTransport) {
        let server = UdpTransport::server(LOCAL.into(), None).unwrap();
        let client = UdpTransport::client(server.local_addr().unwrap(), conditions).unwrap();
        (server, client)
    }

    fn wait(
        receiver: &mut UdpTransport,
        sender: &mut UdpTransport,
        limit: Duration,
    ) -> Option<(PeerId, Vec<u8>)> {
        let end = Instant::now() + limit;
        while Instant::now() < end {
            sender.flush_delayed();
            if let Some(message) = receiver.recv() {
                return Some(message);
            }
            std::thread::sleep(Duration::from_millis(1));
        }
        None
    }

    #[test]
    fn large_messages_are_fragmented_and_rebuilt() {
        let (mut server, mut client) = pair(None);
        let second = Duration::from_secs(2);
        client.send(PeerId::SERVER, b"hi").unwrap();
        let (peer, _) = wait(&mut server, &mut client, second).unwrap();
        let big: Vec<u8> = (0..20_000u32).map(|i| i as u8).collect();
        server.send(peer, &big).unwrap();
        let (_, got) = wait(&mut client, &mut server, second).unwrap();
        assert_eq!(got, big);
        assert!(matches!(
            server.send(peer, &vec![0; 100_000]),
            Err(SendError::TooLarge)
        ));
    }

    #[test]
    fn latency_and_loss_are_really_applied() {
        let (mut server, mut client) = pair(Some(LinkConditions {
            latency: Duration::from_millis(100),
            jitter: Duration::ZERO,
            loss_per_mille: 0,
            seed: 1,
        }));
        let start = Instant::now();
        client.send(PeerId::SERVER, b"slow").unwrap();
        wait(&mut server, &mut client, Duration::from_secs(2)).unwrap();
        assert!(start.elapsed() >= Duration::from_millis(100));

        let (_server, mut client) = pair(Some(LinkConditions {
            latency: Duration::ZERO,
            jitter: Duration::ZERO,
            loss_per_mille: 200,
            seed: 1,
        }));
        for _ in 0..1000 {
            client.send(PeerId::SERVER, b"x").unwrap();
        }
        assert!((150..250).contains(&client.simulated_drops()));
    }

    #[test]
    fn hostile_fragments_are_bounded() {
        let mut partial = VecDeque::new();
        assert_eq!(reassemble(&mut partial, &[0, 0, 5, 3, 1]), None);
        assert_eq!(reassemble(&mut partial, &[0, 0, 0, 0, 1]), None);
        assert_eq!(reassemble(&mut partial, &[0, 0, 0, 255, 1]), None);
        assert_eq!(reassemble(&mut partial, &[0]), None);
        assert!(partial.is_empty());
        for id in 0..100 {
            assert_eq!(reassemble(&mut partial, &[id, 0, 0, 2, 1]), None);
        }
        assert_eq!(partial.len(), MAX_PARTIAL);
        // Même identifiant, nombre de fragments différent : ignoré.
        assert_eq!(reassemble(&mut partial, &[99, 0, 2, 3, 1]), None);
        assert_eq!(
            reassemble(&mut partial, &[99, 0, 1, 2, 7]),
            Some(vec![1, 7])
        );
    }
}
