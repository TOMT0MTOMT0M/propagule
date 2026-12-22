use protocol::*;

/// Petit générateur de test, sans rapport avec le tirage du jeu.
struct Lcg(u64);

impl Lcg {
    fn next(&mut self) -> u32 {
        self.0 = self
            .0
            .wrapping_mul(6_364_136_223_846_793_005)
            .wrapping_add(1_442_695_040_888_963_407);
        (self.0 >> 33) as u32
    }

    fn below(&mut self, n: u32) -> u32 {
        self.next() % n
    }
}

fn entity(id: u32, rng: &mut Lcg) -> EntityState {
    let food = id.is_multiple_of(3);
    let coord = |rng: &mut Lcg| rng.below(131_072) as i32;
    let speed = |rng: &mut Lcg| {
        if food {
            0
        } else {
            rng.below(103) as i32 - 51
        }
    };
    EntityState {
        id,
        kind: if food {
            EntityKind::Food
        } else {
            EntityKind::Creature
        },
        owner: if id.is_multiple_of(10) && !food { 3 } else { 0 },
        x: coord(rng),
        y: coord(rng),
        vx: speed(rng),
        vy: speed(rng),
        energy: rng.below(16) as u8,
    }
}

/// Fait vivre une vue : déplacements, virages, apparitions, disparitions.
fn evolve(view: &mut View, next_id: &mut u32, rng: &mut Lcg) {
    view.tick += 2;
    view.entities.retain(|_| rng.below(50) != 0);
    for e in &mut view.entities {
        e.x += e.vx * 2;
        e.y += e.vy * 2;
        if e.kind == EntityKind::Creature && rng.below(8) == 0 {
            (e.vx, e.vy) = (rng.below(50) as i32, -(rng.below(50) as i32));
            e.energy = rng.below(16) as u8;
        }
    }
    for _ in 0..rng.below(4) {
        *next_id += 1;
        view.entities.push(entity(*next_id, rng));
    }
}

#[test]
fn deltas_rebuild_every_view_despite_heavy_loss() {
    let mut rng = Lcg(1);
    let mut encoder = SnapshotEncoder::default();
    let mut replica = Replica::default();
    let mut world = View::default();
    let (mut next_id, mut applied, mut full) = (0, 0, 0);
    for round in 0..5_000 {
        evolve(&mut world, &mut next_id, &mut rng);
        let me = SelfState::default();
        let snapshot = encoder.encode(world.clone(), me, 0, Vec::new());
        let bytes = ServerMessage::Snapshot(snapshot).encode();
        // 40 % de perte, plus une coupure qui dépasse l'historique.
        if rng.below(100) < 40 || (2_000..2_100).contains(&round) {
            continue;
        }
        let Ok(ServerMessage::Snapshot(snapshot)) = ServerMessage::decode(&bytes) else {
            panic!("snapshot did not round-trip");
        };
        full += u32::from(snapshot.baseline.is_none());
        replica.apply(&snapshot).unwrap();
        assert_eq!(replica.view(), Some(&world));
        applied += 1;
        if rng.below(100) >= 40 {
            encoder.acknowledge(replica.ack());
        }
    }
    assert!(applied > 2_500);
    assert!((2..20).contains(&full), "full snapshots: {full}");
}

#[test]
fn a_straight_line_costs_nothing() {
    let mut rng = Lcg(4);
    let mut view = View {
        tick: 10,
        entities: (1..60).map(|id| entity(id, &mut rng)).collect(),
    };
    let mut encoder = SnapshotEncoder::default();
    encoder.encode(view.clone(), SelfState::default(), 0, vec![]);
    encoder.acknowledge(1);
    view.tick += 6;
    for e in &mut view.entities {
        e.x += e.vx * 6;
        e.y += e.vy * 6;
    }
    let snapshot = encoder.encode(view, SelfState::default(), 0, vec![]);
    assert!(snapshot.changed.is_empty() && snapshot.removed.is_empty());
}

#[test]
fn stale_unknown_and_corrupted_snapshots_are_refused() {
    let mut rng = Lcg(8);
    let view = |tick, rng: &mut Lcg| View {
        tick,
        entities: (1..9).map(|id| entity(id, rng)).collect(),
    };
    let mut encoder = SnapshotEncoder::default();
    let first = encoder.encode(view(1, &mut rng), SelfState::default(), 0, vec![]);
    encoder.acknowledge(1);
    let second = encoder.encode(view(2, &mut rng), SelfState::default(), 0, vec![]);

    assert_eq!(
        Replica::default().apply(&second),
        Err(ApplyError::UnknownBaseline)
    );
    let mut replica = Replica::default();
    replica.apply(&first).unwrap();
    assert_eq!(replica.apply(&first), Err(ApplyError::Stale));
    let mut corrupted = second.clone();
    corrupted.checksum ^= 1;
    assert_eq!(replica.apply(&corrupted), Err(ApplyError::Mismatch));
    // Après une erreur, le client redemande un instantané complet.
    assert_eq!(replica.ack(), 0);
}

fn samples() -> (Vec<ClientMessage>, Vec<ServerMessage>) {
    let mut rng = Lcg(2);
    let view = View {
        tick: 77,
        entities: (1..40).map(|id| entity(id, &mut rng)).collect(),
    };
    let events = vec![
        Event::Spawned { creature: 9 },
        Event::Ate {
            food: 1_000_000,
            gained: 25_000,
        },
        Event::Died,
        Event::PlayerJoined { player: 2 },
        Event::PlayerLeft { player: 2 },
        Event::CommandRejected {
            seq: 5,
            reason: RejectReason::TooFast,
        },
    ];
    let me = SelfState {
        creature: 9,
        energy: 50_000,
        last_command: 12,
    };
    let snapshot = SnapshotEncoder::default().encode(view, me, 4, events);
    let client = vec![
        ClientMessage::Hello,
        ClientMessage::Input {
            token: 0xDEAD_BEEF,
            ack_snapshot: 300,
            ack_event: 2,
            first_seq: 7,
            commands: vec![
                Command::Move { dx: -127, dy: 127 },
                Command::Eat { food: u32::MAX },
            ],
        },
        ClientMessage::Bye { token: 1 },
    ];
    let server = vec![
        ServerMessage::Welcome(Welcome {
            token: 5,
            player: 12,
            tick_hz: 30,
            snapshot_every: 2,
            world_size: 131_072,
            interest_radius: 16_384,
        }),
        ServerMessage::Refused(Refusal::Full),
        ServerMessage::Snapshot(snapshot),
        ServerMessage::Closed,
    ];
    (client, server)
}

#[test]
fn messages_round_trip_and_reject_bad_framing() {
    let (client, server) = samples();
    for m in client {
        let mut bytes = m.encode();
        assert_eq!(ClientMessage::decode(&bytes), Ok(m));
        for len in 0..bytes.len() {
            assert!(ClientMessage::decode(&bytes[..len]).is_err());
        }
        bytes.push(0);
        assert_eq!(
            ClientMessage::decode(&bytes),
            Err(DecodeError::TrailingBytes)
        );
        bytes[0] = 99;
        assert_eq!(
            ClientMessage::decode(&bytes),
            Err(DecodeError::WrongVersion(99))
        );
    }
    for m in server {
        let bytes = m.encode();
        assert_eq!(ServerMessage::decode(&bytes), Ok(m));
        for len in 0..bytes.len() {
            assert!(ServerMessage::decode(&bytes[..len]).is_err());
        }
    }
    assert_eq!(
        ClientMessage::decode(&[PROTOCOL_VERSION; MAX_CLIENT_MESSAGE + 1]),
        Err(DecodeError::TooLarge)
    );
}

#[test]
fn hostile_bytes_never_panic() {
    let mut rng = Lcg(3);
    let (client, server) = samples();
    let valid: Vec<Vec<u8>> = client
        .iter()
        .map(ClientMessage::encode)
        .chain(server.iter().map(ServerMessage::encode))
        .collect();
    let mut accepted = 0;
    for round in 0..200_000 {
        let mut bytes = if round % 2 == 0 {
            let mut noise: Vec<u8> = (0..rng.below(80)).map(|_| rng.next() as u8).collect();
            // Version et type valides : le bruit atteint les décodeurs du corps.
            if noise.len() > 2 {
                noise[0] = PROTOCOL_VERSION;
                noise[1] %= 4;
            }
            noise
        } else {
            valid[rng.below(valid.len() as u32) as usize].clone()
        };
        for _ in 0..rng.below(4) {
            if !bytes.is_empty() {
                let at = rng.below(bytes.len() as u32) as usize;
                bytes[at] = rng.next() as u8;
            }
        }
        accepted += u32::from(ClientMessage::decode(&bytes).is_ok());
        if let Ok(ServerMessage::Snapshot(s)) = ServerMessage::decode(&bytes) {
            accepted += 1;
            let _ = Replica::default().apply(&s);
        }
    }
    assert!(accepted > 1_000, "the fuzzer must get past the header");
}
