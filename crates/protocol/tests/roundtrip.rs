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
    let speed = |rng: &mut Lcg| rng.below(103) as i32 - 51;
    let still = EntityState {
        x: coord(rng),
        y: coord(rng),
        ..EntityState::blank(id, Identity::food(id as u8 % 4))
    };
    if food {
        return still;
    }
    EntityState {
        identity: Identity {
            kind: EntityKind::Cell,
            owner: if id.is_multiple_of(10) { 3 } else { 0 },
            species: rng.below(5) as u8,
        },
        vx: speed(rng),
        vy: speed(rng),
        heading: rng.below(HEADING_STEPS.into()) as u16,
        tier: rng.below(16) as u8,
        radius: rng.below(2_000) as u16,
        ..still
    }
}

/// Fait vivre une vue : déplacements, virages, apparitions, disparitions.
fn evolve(view: &mut View, next_id: &mut u32, rng: &mut Lcg) {
    view.tick += 2;
    view.entities.retain(|_| rng.below(50) != 0);
    for e in &mut view.entities {
        e.x += e.vx * 2;
        e.y += e.vy * 2;
        if e.identity.kind == EntityKind::Cell && rng.below(8) == 0 {
            (e.vx, e.vy) = (rng.below(50) as i32, -(rng.below(50) as i32));
            e.heading = rng.below(HEADING_STEPS.into()) as u16;
            e.radius = rng.below(2_000) as u16;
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
        Event::Spawned {
            cell: 9,
            sister: true,
            pos: (-5, 90_000),
        },
        Event::Ate {
            target: 1_000_000,
            kind: PREY,
            value: 45_000,
            gained: 25_000,
            streak: 7,
            pos: (1, 2),
        },
        Event::TierUp {
            tier: 4,
            pos: (3, 4),
        },
        Event::Touched {
            hunter: 70_000,
            by: 2,
            pos: (5, 6),
        },
        Event::Grazed {
            hunter: 70_000,
            gained: 40_000,
            pos: (7, 8),
        },
        Event::Died {
            hunter: 70_000,
            by: 2,
            lost: 1,
            pos: (9, 10),
        },
        Event::Divided {
            sister: 12,
            tier: 4,
            pos: (11, 12),
        },
        Event::Offered {
            drafts: (0..3)
                .map(|kind| Draft {
                    kind,
                    recipe: vec![kind; 90],
                })
                .collect(),
        },
        Event::Drafted { kind: 1 },
        Event::Species {
            species: 1,
            recipe: (0..MAX_RECIPE_BYTES).map(|b| b as u8).collect(),
        },
        Event::PlayerJoined { player: 2 },
        Event::PlayerLeft { player: 2 },
        Event::CommandRejected {
            seq: 5,
            reason: RejectReason::NotReady,
        },
    ];
    let me = SelfState {
        cell: 9,
        energy: 50_000,
        energy_max: 80_000,
        last_command: 12,
        progress: FULL,
        gut: 1,
        streak: 7,
        shield: 240,
        burst: 45,
        recharge: 90,
        lineage_tier: 3,
        drafts_ready: 2,
        drafts_open: 3,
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
                Command::Move { dx: 0, dy: -128 },
                Command::Burst { active: true },
                Command::Divide,
                Command::Choose { index: 2 },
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

#[test]
fn an_oversized_recipe_is_refused() {
    let event = |len| Event::Species {
        species: 1,
        recipe: vec![7; len],
    };
    let bytes = |len| {
        let snapshot = SnapshotEncoder::default().encode(
            View::default(),
            SelfState::default(),
            1,
            vec![event(len)],
        );
        ServerMessage::Snapshot(snapshot).encode()
    };
    let mut bytes = bytes(MAX_RECIPE_BYTES);
    assert!(ServerMessage::decode(&bytes).is_ok());
    // Longueur annoncée (varint sur deux octets, 256 = 0x80 0x02) portée à 257.
    let at = bytes.len() - MAX_RECIPE_BYTES - 2;
    assert_eq!(bytes[at..at + 2], [0x80, 0x02]);
    bytes[at] = 0x81;
    bytes.push(7);
    assert_eq!(ServerMessage::decode(&bytes), Err(DecodeError::TooLarge));
}

#[test]
fn headings_wrap_the_short_way() {
    let cell = |heading| View {
        tick: 1,
        entities: vec![EntityState {
            heading,
            ..entity(1, &mut Lcg(5))
        }],
    };
    let mut encoder = SnapshotEncoder::default();
    let mut replica = Replica::default();
    for (seq, heading) in [1_020, 4, 516, 1_020, 0].into_iter().enumerate() {
        let snapshot = encoder.encode(cell(heading), SelfState::default(), 0, vec![]);
        if seq == 1 {
            assert_eq!(snapshot.changed[0].heading, Some(8));
        }
        replica.apply(&snapshot).unwrap();
        assert_eq!(replica.view(), Some(&cell(heading)));
        encoder.acknowledge(replica.ack());
    }
}
