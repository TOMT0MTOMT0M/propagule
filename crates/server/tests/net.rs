mod common;

use std::time::Duration;

use common::{play_then_settle, udp_rig, Rig};
use core_sim::{Rng, World, WorldConfig, TICK_HZ};
use protocol::{ClientMessage, Command, Event, Refusal, RejectReason, PROTOCOL_VERSION};
use server::{Bot, Client, ClientState, Server, ServerConfig};
use transport::memory::{memory_link, MemoryClient, MemoryConnector, MemoryServer};
use transport::udp::LinkConditions;
use transport::{PeerId, Transport};

fn memory_server(config: WorldConfig) -> (Server<MemoryServer>, MemoryConnector) {
    let (transport, connector) = memory_link();
    let server = Server::new(World::new(7, config), transport, ServerConfig::default());
    (server, connector)
}

/// Une session en mémoire déjà établie.
fn connected() -> (
    Server<MemoryServer>,
    MemoryConnector,
    Client<MemoryClient>,
    u32,
) {
    let (mut server, connector) = memory_server(WorldConfig::default());
    let mut client = Client::new(connector.connect());
    for _ in 0..10 {
        client.send();
        server.tick();
        client.receive(|_| {});
    }
    let ClientState::Connected(welcome) = client.state() else {
        panic!("not connected: {:?}", client.state());
    };
    (server, connector, client, welcome.token)
}

#[test]
fn solo_memory_client_sees_the_server_state() {
    let (server, connector) = memory_server(WorldConfig::default());
    let bot = Bot::new(connector.connect(), 1);
    let mut rig = Rig::new(server, vec![bot], ServerConfig::default().interest_radii);
    for _ in 0..3_000 {
        rig.frame();
    }
    rig.assert_clean();
    assert!(rig.checked > 1_400, "{} views", rig.checked);
    assert!(rig.bots[0].meals > 3, "{} meals", rig.bots[0].meals);
    rig.server.set_paused(true);
    for _ in 0..4 {
        rig.frame();
    }
    assert!(rig.converged());
}

#[test]
fn udp_two_clients_converge_with_150ms_and_2_percent_loss() {
    let link = LinkConditions {
        latency: Duration::from_millis(150),
        jitter: Duration::from_millis(20),
        loss_per_mille: 20,
        seed: 99,
    };
    let mut rig = udp_rig(2, WorldConfig::default(), Some(link));
    let settled = play_then_settle(&mut rig, 12);
    assert!(settled.is_some(), "clients did not converge");
    rig.assert_clean();

    // Les défauts simulés ont bien eu lieu : des vues en retard d'au moins 150 ms (4,5 pas).
    // On regarde le plus grand retard et non le plus petit : sur une machine chargée, un pas
    // qui traîne plus de 150 ms laisse une vue arriver avec un seul pas de retard. Le retard
    // en temps réel est prouvé par `transport::udp::latency_and_loss_are_really_applied`.
    assert!(rig.lag.1 >= 4, "lag {:?}", rig.lag);
    let bots = rig.bots.iter().map(|b| b.client.transport());
    let drops: u64 =
        bots.map(|t| t.simulated_drops()).sum::<u64>() + rig.server.transport().simulated_drops();
    assert!(drops > 0, "no packet was dropped");
    assert!(rig.bots.iter().all(|b| b.meals > 0), "a bot never ate");
}

#[test]
fn udp_twelve_bots_stay_in_sync_within_budget() {
    let mut rig = udp_rig(12, WorldConfig::default(), None);
    assert!(play_then_settle(&mut rig, 6).is_some());
    rig.assert_clean();
    assert_eq!(rig.server.players().count(), 12);
    // Garde-fou large ; les vraies mesures viennent de l'exemple `load_bots`.
    let (average, _) = rig.downstream();
    assert!(average > 0 && average < 16_000, "{average} bytes/s");
}

#[test]
fn a_thirteenth_client_is_refused_and_a_slot_is_freed_on_leave() {
    let (mut server, connector) = memory_server(WorldConfig::default());
    let mut clients: Vec<_> = (0..13).map(|_| Client::new(connector.connect())).collect();
    let mut run = |clients: &mut Vec<Client<MemoryClient>>| {
        for _ in 0..12 {
            clients.iter_mut().for_each(Client::send);
            server.tick();
            clients.iter_mut().for_each(|c| c.receive(|_| {}));
        }
        server.players().count()
    };
    assert_eq!(run(&mut clients), 12);
    assert_eq!(clients[12].state(), ClientState::Refused(Refusal::Full));
    clients[3].leave();
    assert_eq!(run(&mut clients), 11);
    let left = |e: &Event| matches!(e, Event::PlayerLeft { .. });
    assert_eq!(
        clients[0].take_events().iter().filter(|e| left(e)).count(),
        1
    );
    clients[12] = Client::new(connector.connect());
    assert_eq!(run(&mut clients), 12);
}

#[test]
fn a_silent_client_times_out() {
    let (mut server, _connector, _client, _) = connected();
    for _ in 0..TICK_HZ * 11 {
        server.tick();
    }
    assert_eq!(server.stats().timeouts, 1);
    assert_eq!(server.players().count(), 0);
    assert!(server.world().cells().iter().all(|c| c.owner.is_none()));
}

#[test]
fn commands_are_rate_limited_and_validated() {
    let (mut server, _connector, mut client, _) = connected();
    client.take_events();
    for i in 0..100 {
        client.command(Command::Move { dx: i, dy: 0 });
    }
    let before = server.stats().accepted_commands;
    for _ in 0..8 {
        client.send();
        server.tick();
        client.receive(|_| {});
    }
    let stats = server.stats();
    // 15 d'avance, puis une par pas.
    assert!(stats.accepted_commands - before <= 15 + 8);
    assert!(stats.rejected_commands >= 60, "{stats:?}");
    let reasons = |client: &mut Client<MemoryClient>| -> Vec<RejectReason> {
        let events = client.take_events().into_iter();
        events
            .filter_map(|e| match e {
                Event::CommandRejected { reason, .. } => Some(reason),
                _ => None,
            })
            .collect()
    };
    assert!(reasons(&mut client).contains(&RejectReason::TooFast));

    for _ in 0..30 {
        client.send();
        server.tick();
        client.receive(|_| {});
    }
    client.take_events();
    client.command(Command::Move { dx: -128, dy: 0 });
    client.command(Command::Move { dx: 5, dy: -5 });
    for _ in 0..8 {
        client.send();
        server.tick();
        client.receive(|_| {});
    }
    assert_eq!(reasons(&mut client), [RejectReason::OutOfBounds]);
}

/// 10 000 paquets de bruit, puis 10 000 paquets valides abîmés et munis du bon
/// jeton : ils atteignent les règles, pas seulement le décodeur.
#[test]
fn hostile_packets_never_crash_the_server() {
    let (mut server, connector, mut client, token) = connected();
    let mut attacker = connector.connect();
    let mut rng = Rng::new(666);
    for i in 0..10_000 {
        let len = rng.below(600) as usize;
        let mut bytes: Vec<u8> = (0..len).map(|_| rng.next_u64() as u8).collect();
        if len > 2 && i % 2 == 0 {
            bytes[0] = PROTOCOL_VERSION;
            // Pas de `Hello` valide ici : il ouvrirait une vraie session.
            bytes[1] = 1 + bytes[1] % 3;
        }
        attacker.send(PeerId::SERVER, &bytes).unwrap();
        if i % 100 == 99 {
            client.send();
            server.tick();
            client.receive(|_| {});
        }
    }
    assert_eq!(server.stats().rejected_messages, 10_000);
    assert_eq!(server.players().count(), 1);

    // Le membre légitime devient hostile : même adresse, bon jeton.
    let mut link = connector.connect();
    link.send(PeerId::SERVER, &ClientMessage::Hello.encode())
        .unwrap();
    server.tick();
    let mut insider = Client::new(link);
    insider.receive(|_| {});
    let ClientState::Connected(welcome) = insider.state() else {
        panic!("insider not connected");
    };
    assert_ne!(welcome.token, token);
    let mut link = insider.into_transport();
    for i in 0..10_000 {
        let command = |rng: &mut Rng| Command::Move {
            dx: rng.next_u64() as i8,
            dy: rng.next_u64() as i8,
        };
        let message = ClientMessage::Input {
            token: welcome.token,
            ack_snapshot: rng.next_u64() as u32 >> rng.below(32),
            ack_event: rng.next_u64() as u32 >> rng.below(32),
            first_seq: 1 + i / 4,
            commands: (0..rng.below(33)).map(|_| command(&mut rng)).collect(),
        };
        let mut bytes = message.encode();
        // Une fois sur deux, un octet de la liste de commandes est abîmé. Pas le
        // numéro de séquence : un saut géant ferait ignorer tout le reste.
        if i % 2 == 0 && bytes.len() > 24 {
            let at = 24 + rng.below(bytes.len() as u32 - 24) as usize;
            bytes[at] = rng.next_u64() as u8;
        }
        link.send(PeerId::SERVER, &bytes).unwrap();
        if i % 5 == 4 {
            client.send();
            server.tick();
            client.receive(|_| {});
            while link.recv().is_some() {}
        }
    }
    let stats = server.stats();
    assert!(stats.accepted_commands > 100, "{stats:?}");
    assert!(stats.rejected_commands > 100, "{stats:?}");

    // Le client honnête n'a rien senti.
    assert!(matches!(client.state(), ClientState::Connected(_)));
    assert_eq!(client.invalid_messages(), 0);
    assert!(server.world().tick() - client.view().unwrap().tick <= 2);
}

/// Bout en bout : le client grandit en mangeant, sa zone d'intérêt s'agrandit, et chaque
/// espèce visible a sa recette, reçue une seule fois.
#[test]
fn the_client_sees_its_player_grow() {
    let config = WorldConfig {
        wild: WorldConfig::default().wild[..1].to_vec(),
        food: 6_000,
        ..WorldConfig::default()
    };
    let (server, connector) = memory_server(config);
    let bot = Bot::new(connector.connect(), 3);
    let mut rig = Rig::new(server, vec![bot], ServerConfig::default().interest_radii);
    let me = |rig: &Rig<MemoryServer, MemoryClient>| {
        let client = &rig.bots[0].client;
        client.view()?.get(client.me().cell).copied()
    };
    let furthest = |rig: &Rig<MemoryServer, MemoryClient>| {
        let (view, me) = (rig.bots[0].client.view().unwrap(), me(rig).unwrap());
        let gaps = view.entities.iter();
        gaps.map(|e| (e.x - me.x).abs().max((e.y - me.y).abs()))
            .max()
    };
    while me(&rig).is_none() {
        rig.frame();
    }
    let (born, near) = (me(&rig).unwrap(), furthest(&rig));
    let mut ticks = 0;
    while me(&rig).unwrap().tier < born.tier + 2 {
        rig.frame();
        ticks += 1;
        assert!(ticks < 6_000, "never grew: {:?}", me(&rig));
    }
    (0..90).for_each(|_| rig.frame());
    let grown = me(&rig).unwrap();
    println!("tier {} to {} in {ticks} ticks", born.tier, grown.tier);
    assert_eq!(grown.id, born.id);
    assert!(grown.radius > born.radius * 3 / 2);
    assert!(furthest(&rig) > near);
    rig.assert_clean();

    let client = &rig.bots[0].client;
    let energy = client.me();
    assert!(energy.energy > 0 && energy.energy <= energy.energy_max);
    let species = rig.server.world().species();
    for (number, s) in (0..).zip(species) {
        let expected = creature_core::cell::encode(&s.recipe);
        assert_eq!(client.recipe(number), Some(expected.as_slice()));
    }
}

/// Tout le trajet d'une division : intentions du client, faits et jauges en retour, forme
/// nouvelle connue du client.
#[test]
fn a_division_and_its_draft_reach_the_client() {
    let (mut server, _connector, mut client, _) = connected();
    let run = |client: &mut Client<MemoryClient>, server: &mut Server<MemoryServer>| {
        for _ in 0..8 {
            client.send();
            server.tick();
            client.receive(|_| {});
        }
        client.take_events()
    };
    let born = client.me();
    assert!(born.shield > 0 && born.drafts_ready == 0);
    client.command(Command::Divide);
    let refused = run(&mut client, &mut server);
    assert!(refused.iter().any(|e| matches!(
        e,
        Event::CommandRejected {
            reason: RejectReason::NotReady,
            ..
        }
    )));
    server.force_tier(1, 4);
    run(&mut client, &mut server);
    assert_eq!((client.me().lineage_tier, client.me().drafts_ready), (3, 2));
    client.command(Command::Divide);
    let events = run(&mut client, &mut server);
    let offered = events.iter().find_map(|e| match e {
        Event::Offered { drafts } => Some(drafts.clone()),
        _ => None,
    });
    let offered = offered.expect("drafts");
    assert_eq!((offered.len(), client.me().drafts_open), (2, 2));
    assert_eq!(client.me().lineage_tier, 4);
    client.command(Command::Choose { index: 1 });
    run(&mut client, &mut server);
    let me = client.view().unwrap().get(client.me().cell).unwrap();
    let recipe = client.recipe(me.identity.species);
    assert_eq!(recipe, Some(offered[1].recipe.as_slice()));
    assert_eq!(client.invalid_messages(), 0);
}

#[test]
fn each_recipe_is_delivered_once() {
    let (mut server, _connector, mut client, _) = connected();
    for _ in 0..300 {
        client.send();
        server.tick();
        client.receive(|_| {});
    }
    let events = client.take_events();
    let recipes = events
        .iter()
        .filter(|e| matches!(e, Event::Species { .. }))
        .count();
    assert_eq!(recipes, server.world().species().len());
}
