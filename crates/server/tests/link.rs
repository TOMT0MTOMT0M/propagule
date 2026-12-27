//! Le lien (spec 038, règles 1 à 6) : arriver, partir, se perdre, être refusé. Le temps est
//! simulé, sauf dans l'essai qui mêle mémoire et UDP. Le banc de `common` tient un serveur et des
//! robots qu'on ne peut pas séparer : il ne sert pas ici.

use std::net::{Ipv4Addr, UdpSocket};
use std::time::{Duration, Instant};

use core_sim::{World, WorldConfig, TICK_HZ};
use protocol::{
    ClientMessage, Event, Refusal, SelfState, ServerMessage, SnapshotEncoder, View,
    PROTOCOL_VERSION,
};
use server::{Client, ClientLink, ClientState, Loss, Server, ServerConfig, ServerLink};
use transport::both::Both;
use transport::memory::{memory_link, MemoryClient, MemoryConnector, MemoryServer};
use transport::udp::UdpTransport;
use transport::{PeerId, Transport};

const TEN_SECONDS: u32 = 10 * TICK_HZ;

fn host(max_clients: u8) -> (Server<MemoryServer>, MemoryConnector) {
    let (transport, connector) = memory_link();
    let config = ServerConfig {
        max_clients,
        ..ServerConfig::default()
    };
    let world = World::new(7, WorldConfig::default());
    (Server::new(world, transport, config), connector)
}

fn play(server: &mut Server<MemoryServer>, client: &mut Client<MemoryClient>, steps: u32) {
    for _ in 0..steps {
        client.send();
        server.tick();
        client.receive(|_| {});
    }
}

/// Un hôte et un invité déjà en jeu, premiers événements lus.
fn in_game() -> (
    Server<MemoryServer>,
    MemoryConnector,
    Client<MemoryClient>,
    PeerId,
) {
    let (mut server, connector) = host(12);
    let mut client = Client::new(connector.connect());
    play(&mut server, &mut client, 10);
    let events = server.take_link_events();
    let [ServerLink::Joined { player: 1, peer }] = events[..] else {
        panic!("{events:?}");
    };
    assert_eq!(
        client.take_link_events(),
        [ClientLink::Joined { player: 1 }]
    );
    (server, connector, client, peer)
}

/// Fait avancer un client sans hôte ; rend le nombre de pas avant la fin du lien.
fn steps_until_lost<T: Transport>(client: &mut Client<T>) -> u32 {
    (1..=2 * TEN_SECONDS)
        .find(|_| {
            client.receive(|_| {});
            client.send();
            matches!(client.state(), ClientState::Lost(_))
        })
        .expect("the client never noticed")
}

#[test]
fn a_guest_knows_within_ten_seconds_that_the_host_is_gone() {
    let (server, _connector, mut client, _) = in_game();
    drop(server);
    let steps = steps_until_lost(&mut client);
    assert!(
        (TEN_SECONDS - TICK_HZ..=TEN_SECONDS).contains(&steps),
        "{steps} steps"
    );
    assert_eq!(client.state(), ClientState::Lost(Loss::HostSilent));
    assert_eq!(
        client.take_link_events(),
        [ClientLink::Lost(Loss::HostSilent)]
    );
    // Quitter après coup n'efface pas la raison.
    client.leave();
    assert_eq!(client.state(), ClientState::Lost(Loss::HostSilent));
    assert!(client.take_link_events().is_empty());
}

#[test]
fn a_silent_address_ends_with_no_answer() {
    let mute = UdpSocket::bind((Ipv4Addr::LOCALHOST, 0)).unwrap();
    let transport = UdpTransport::client(mute.local_addr().unwrap(), None).unwrap();
    let mut client = Client::new(transport);
    assert_eq!(steps_until_lost(&mut client), TEN_SECONDS);
    assert_eq!(client.state(), ClientState::Lost(Loss::NoAnswer));
    assert_eq!(
        client.take_link_events(),
        [ClientLink::Lost(Loss::NoAnswer)]
    );
}

/// Un hôte qui parle sans jamais laisser entrer ne retient pas l'invité.
#[test]
fn chatter_without_a_welcome_is_no_answer() {
    let (mut host, connector) = memory_link();
    let mut client = Client::new(connector.connect());
    client.send();
    let (peer, _) = host.recv().unwrap();
    let view = View {
        tick: 1,
        entities: Vec::new(),
    };
    let snapshot = SnapshotEncoder::default().encode(view, SelfState::default(), 1, Vec::new());
    let chatter = ServerMessage::Snapshot(snapshot).encode();
    for _ in 1..TEN_SECONDS {
        assert_eq!(client.state(), ClientState::Connecting);
        host.send(peer, &chatter).unwrap();
        client.receive(|_| {});
        client.send();
    }
    assert_eq!(client.state(), ClientState::Lost(Loss::NoAnswer));
}

#[test]
fn the_host_tells_a_departure_from_a_loss() {
    let (mut server, _connector, mut client, peer) = in_game();
    client.leave();
    server.tick();
    assert_eq!(
        server.take_link_events(),
        [ServerLink::Left { player: 1, peer }]
    );
    assert_eq!(client.take_link_events(), [ClientLink::Left]);

    let (mut server, _connector, _client, peer) = in_game();
    for _ in 0..=TEN_SECONDS {
        server.tick();
    }
    assert_eq!(
        server.take_link_events(),
        [ServerLink::Lost { player: 1, peer }]
    );
}

#[test]
fn closing_the_host_is_told_at_once() {
    let (mut server, _connector, mut client, _) = in_game();
    server.shutdown();
    client.receive(|_| {});
    assert_eq!(client.state(), ClientState::Closed);
    assert_eq!(client.take_link_events(), [ClientLink::ClosedByHost]);
    assert_eq!(server.players().count(), 0);
}

#[test]
fn a_refusal_keeps_its_reason() {
    let (mut server, connector) = host(1);
    let mut first = Client::new(connector.connect());
    play(&mut server, &mut first, 10);
    server.take_link_events();

    let mut second = Client::new(connector.connect());
    play(&mut server, &mut second, TEN_SECONDS + TICK_HZ);
    second.leave();
    assert_eq!(second.state(), ClientState::Refused(Refusal::Full));
    assert_eq!(
        second.take_link_events(),
        [ClientLink::Refused(Refusal::Full)]
    );
    let full = |event: &ServerLink| {
        matches!(
            event,
            ServerLink::Refused {
                reason: Refusal::Full,
                ..
            }
        )
    };
    assert!(server.take_link_events().iter().any(full));
}

#[test]
fn another_version_is_refused_on_both_sides() {
    let other = PROTOCOL_VERSION.wrapping_add(1);

    let (mut server, connector) = host(12);
    let mut stranger = connector.connect();
    let mut hello = ClientMessage::Hello.encode();
    hello[0] = other;
    stranger.send(PeerId::SERVER, &hello).unwrap();
    server.tick();
    let events = server.take_link_events();
    let [ServerLink::Refused { reason, .. }] = events[..] else {
        panic!("{events:?}");
    };
    assert_eq!(reason, Refusal::WrongVersion);

    // Un hôte d'une autre version répond avec la sienne en tête.
    let (mut old_host, connector) = memory_link();
    let mut client = Client::new(connector.connect());
    client.send();
    let (peer, _) = old_host.recv().unwrap();
    let mut answer = ServerMessage::Refused(Refusal::WrongVersion).encode();
    answer[0] = other;
    old_host.send(peer, &answer).unwrap();
    client.receive(|_| {});
    assert_eq!(client.state(), ClientState::Refused(Refusal::WrongVersion));
    assert_eq!(client.invalid_messages(), 0);
}

/// L'hôte joue par le canal mémoire, son ami par une vraie prise UDP, sur un seul serveur.
#[test]
fn a_memory_player_and_a_udp_player_share_one_server() {
    let (memory, connector) = memory_link();
    let udp = UdpTransport::server((Ipv4Addr::LOCALHOST, 0).into(), None).unwrap();
    let address = udp.local_addr().unwrap();
    let world = World::new(7, WorldConfig::default());
    let mut server = Server::new(world, Both::new(memory, udp), ServerConfig::default());
    let mut owner = Client::new(connector.connect());
    let mut friend = Client::new(UdpTransport::client(address, None).unwrap());

    let end = Instant::now() + Duration::from_secs(20);
    while owner.me().cell == 0 || friend.me().cell == 0 {
        assert!(Instant::now() < end, "they never entered");
        owner.send();
        friend.send();
        server.tick();
        std::thread::sleep(Duration::from_millis(5));
        owner.receive(|_| {});
        friend.receive(|_| {});
    }
    let (ClientState::Connected(o), ClientState::Connected(f)) = (owner.state(), friend.state())
    else {
        panic!("{:?} {:?}", owner.state(), friend.state());
    };
    assert_ne!(o.player, f.player);
    assert_ne!(owner.me().cell, friend.me().cell);
    let players: Vec<_> = server.players().collect();
    assert_eq!(players.len(), 2);
    assert_ne!(players[0].1, players[1].1);
    for (_, peer) in players {
        assert!(server.transport().stats(peer).sent_bytes > 0);
    }

    server.take_link_events();
    owner.take_events();
    friend.leave();
    let left = Event::PlayerLeft { player: f.player };
    while !owner.take_events().contains(&left) {
        assert!(Instant::now() < end, "the owner never heard of it");
        owner.send();
        server.tick();
        std::thread::sleep(Duration::from_millis(5));
        owner.receive(|_| {});
    }
    let events = server.take_link_events();
    let [ServerLink::Left { player, .. }] = events[..] else {
        panic!("{events:?}");
    };
    assert_eq!(player, f.player);
    assert!(matches!(owner.state(), ClientState::Connected(_)));
}
