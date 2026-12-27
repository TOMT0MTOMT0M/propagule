use protocol::party::*;
use protocol::{
    ClientMessage, DecodeError, ServerMessage, MAX_CLIENT_MESSAGE, MAX_RECIPE_BYTES,
    PROTOCOL_VERSION,
};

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

    fn below(&mut self, n: usize) -> usize {
        self.next() as usize % n
    }
}

fn stamp() -> WorldStamp {
    WorldStamp::new(&[7, 4, 2, 1, 4, 2, 3, 3]).unwrap()
}

fn report() -> PlaceReport {
    PlaceReport {
        seq: 300,
        at_ms: 1_000_000,
        place: BodyPlace {
            x: 64_511_999,
            y: 31_000_000,
            height: -12_345,
            heading: 65_535,
            pitch: -900,
            bank: 1_200,
            speed: 12_400,
            rise: -3_000,
            turn: -1_570,
            signs: BodyPlace::SWIMMING | BodyPlace::UNDER,
        },
    }
}

fn roster(members: u32) -> Roster {
    let member = |player| PartyMember {
        player,
        name: "é".repeat(MAX_NAME_BYTES / 2),
        identity: u64::MAX - u64::from(player),
    };
    Roster {
        revision: 9,
        members: (1..=members).map(member).collect(),
        departures: vec![(5, Departure::Left), (6, Departure::Silent)],
    }
}

fn chunks(transfer: u32, len: usize) -> Vec<Chunk> {
    let bytes = (0..len).map(|i| (i % 251) as u8).collect();
    let outbox = Outbox::new(transfer, bytes).unwrap();
    outbox.missing().collect()
}

fn guest_messages() -> Vec<GuestMessage> {
    let token = 0xDEAD_BEEF;
    let mut all = vec![
        GuestMessage::Join {
            stamp: stamp(),
            name: "Ada".into(),
            identity: 76_561_197_960_287_930,
        },
        GuestMessage::Beat { token, roster: 12 },
        GuestMessage::ChunkAck {
            token,
            transfer: 3,
            have: 0b101,
        },
        GuestMessage::Place {
            token,
            report: report(),
        },
        GuestMessage::Reappear {
            token,
            leap: 3,
            report: report(),
        },
        GuestMessage::Leave { token },
    ];
    let chunks = chunks(u32::MAX, MAX_TRANSFER_BYTES).into_iter();
    all.extend(chunks.map(|chunk| GuestMessage::Chunk { token, chunk }));
    all
}

fn host_messages() -> Vec<HostMessage> {
    let welcome = |host_place, members| {
        HostMessage::Welcome(PartyWelcome {
            token: 1,
            player: 4,
            world: PartyWorld {
                seed: u64::MAX - 1,
                site: 2,
            },
            host_place,
            roster: roster(members),
        })
    };
    let mut all = vec![
        welcome(Some(report().place), 4),
        welcome(None, 0),
        HostMessage::Refused(PartyRefusal::WrongVersion { host: 9 }),
        HostMessage::Refused(PartyRefusal::OtherWorld { host: stamp() }),
        HostMessage::Refused(PartyRefusal::Full),
        HostMessage::Beat,
        HostMessage::Roster(roster(3)),
        HostMessage::ChunkAck {
            transfer: 3,
            have: 0b11,
        },
        HostMessage::BodyRefused { transfer: 8 },
        HostMessage::Place {
            player: 2,
            report: report(),
        },
        HostMessage::Reappear {
            player: 2,
            leap: u32::MAX,
            report: report(),
        },
        HostMessage::ReappearAck { leap: 3 },
        HostMessage::Ended,
        HostMessage::Unknown,
    ];
    let chunks = chunks(7, 1_000).into_iter();
    all.extend(chunks.map(|chunk| HostMessage::Chunk { player: 2, chunk }));
    all
}

#[test]
fn every_message_round_trips_and_stays_in_its_limit() {
    for message in guest_messages() {
        let bytes = message.encode();
        assert!(bytes.len() < MAX_CLIENT_MESSAGE, "{message:?}");
        assert_eq!(GuestMessage::decode(&bytes), Ok(message));
    }
    for message in host_messages() {
        let bytes = message.encode();
        assert!(bytes.len() < MAX_HOST_MESSAGE, "{message:?}");
        assert_eq!(HostMessage::decode(&bytes), Ok(message));
    }
    let token = 1;
    let place = GuestMessage::Place {
        token,
        report: report(),
    };
    assert!(place.encode().len() <= 48, "{}", place.encode().len());
}

#[test]
fn cut_or_padded_messages_are_refused() {
    let guests = guest_messages().into_iter().map(|m| m.encode());
    let hosts = host_messages().into_iter().map(|m| m.encode());
    for bytes in guests {
        for len in 0..bytes.len() {
            assert!(GuestMessage::decode(&bytes[..len]).is_err());
        }
        let longer = [&bytes[..], &[0]].concat();
        assert!(GuestMessage::decode(&longer).is_err());
    }
    for bytes in hosts {
        for len in 0..bytes.len() {
            assert!(HostMessage::decode(&bytes[..len]).is_err());
        }
        let longer = [&bytes[..], &[0]].concat();
        assert!(HostMessage::decode(&longer).is_err());
    }
    let huge = vec![PROTOCOL_VERSION; MAX_HOST_MESSAGE + 1];
    assert_eq!(GuestMessage::decode(&huge), Err(DecodeError::TooLarge));
    assert_eq!(HostMessage::decode(&huge), Err(DecodeError::TooLarge));
}

#[test]
fn a_reappearance_is_numbered_from_one() {
    let refused = DecodeError::Invalid("leap");
    let guest = GuestMessage::Reappear {
        token: 1,
        leap: 0,
        report: report(),
    };
    assert_eq!(GuestMessage::decode(&guest.encode()), Err(refused));
    let host = HostMessage::ReappearAck { leap: 0 };
    assert_eq!(HostMessage::decode(&host.encode()), Err(refused));
}

#[test]
fn hostile_bytes_never_panic() {
    let mut rng = Lcg(5);
    let mut seeds: Vec<Vec<u8>> = guest_messages().iter().map(GuestMessage::encode).collect();
    seeds.extend(host_messages().iter().map(HostMessage::encode));
    for _ in 0..40_000 {
        let mut bytes = seeds[rng.below(seeds.len())].clone();
        for _ in 0..=rng.below(3) {
            let at = rng.below(bytes.len());
            bytes[at] = rng.next() as u8;
        }
        let mut inbox = Inbox::default();
        if let Ok(GuestMessage::Chunk { chunk, .. }) = GuestMessage::decode(&bytes) {
            let _ = inbox.accept(&chunk);
        }
        if let Ok(HostMessage::Chunk { chunk, .. }) = HostMessage::decode(&bytes) {
            let _ = inbox.accept(&chunk);
        }
        let _ = PartyBody::decode(&bytes);
    }
}

#[test]
fn another_version_and_another_phase_are_told_apart() {
    let mut join = guest_messages()[0].encode();
    join[0] = PROTOCOL_VERSION + 1;
    let other = Err(DecodeError::WrongVersion(PROTOCOL_VERSION + 1));
    assert_eq!(GuestMessage::decode(&join), other);

    assert!(GuestMessage::decode(&ClientMessage::Hello.encode()).is_err());
    assert!(HostMessage::decode(&ServerMessage::Closed.encode()).is_err());
    for message in guest_messages() {
        assert!(ClientMessage::decode(&message.encode()).is_err());
    }
    for message in host_messages() {
        assert!(ServerMessage::decode(&message.encode()).is_err());
    }
}

#[test]
fn stamps_compare_and_read_well() {
    let other = WorldStamp::new(&[7, 5, 2, 1, 4, 2, 3, 3]).unwrap();
    let short = WorldStamp::new(&[7, 4]).unwrap();
    assert_eq!(stamp().first_difference(&stamp()), None);
    assert_eq!(stamp().first_difference(&other), Some(1));
    assert_eq!(stamp().first_difference(&short), Some(2));
    assert_eq!(stamp().to_string(), "7.4.2.1.4.2.3.3");
    assert_eq!(WorldStamp::new(&[0; MAX_STAMP + 1]), None);
}

#[test]
fn names_are_cleaned_on_the_way_out_and_checked_on_the_way_in() {
    assert_eq!(clean_name("  A\u{7}da\n "), "Ada");
    assert_eq!(clean_name(&"é".repeat(40)), "é".repeat(MAX_NAME_BYTES / 2));

    let join = GuestMessage::Join {
        stamp: WorldStamp::new(&[]).unwrap(),
        name: "Ada".into(),
        identity: 0,
    };
    let bytes = join.encode();
    // Version, type, zéro numéro, longueur du nom, puis le nom.
    assert_eq!(&bytes[4..7], b"Ada");
    for bad in [0x07, 0xFF] {
        let mut hostile = bytes.clone();
        hostile[5] = bad;
        let refused = Err(DecodeError::Invalid("name"));
        assert_eq!(GuestMessage::decode(&hostile), refused);
    }
}

#[test]
fn bodies_round_trip_within_their_limits() {
    let body = PartyBody {
        recipe: vec![7; MAX_BODY_RECIPE_BYTES],
        cell: vec![9; MAX_RECIPE_BYTES],
        coat: [1, 2, 3, 4],
    };
    let bytes = body.encode().unwrap();
    assert_eq!(bytes.len(), MAX_TRANSFER_BYTES);
    assert_eq!(PartyBody::decode(&bytes).as_ref(), Ok(&body));
    for len in 0..bytes.len() {
        assert!(PartyBody::decode(&bytes[..len]).is_err());
    }

    let heavy = PartyBody {
        recipe: vec![7; MAX_BODY_RECIPE_BYTES + 1],
        ..body.clone()
    };
    let empty = PartyBody {
        recipe: Vec::new(),
        ..body
    };
    assert_eq!(heavy.encode(), None);
    assert_eq!(empty.encode(), None);
}

#[test]
fn a_transfer_survives_loss_duplicates_and_disorder() {
    let mut rng = Lcg(11);
    for (transfer, len) in [
        (1, 1),
        (2, CHUNK_BYTES),
        (3, 1_000),
        (4, MAX_TRANSFER_BYTES),
    ] {
        let bytes: Vec<u8> = (0..len).map(|_| rng.next() as u8).collect();
        let mut outbox = Outbox::new(transfer, bytes.clone()).unwrap();
        let mut inbox = Inbox::default();
        let mut received = Vec::new();
        for _ in 0..200 {
            if outbox.is_done() {
                break;
            }
            // Un morceau sur trois se perd, un sur deux arrive en double, le tout mélangé.
            let mut flight: Vec<Chunk> = outbox.missing().filter(|_| rng.below(3) > 0).collect();
            let twins: Vec<Chunk> = flight
                .iter()
                .filter(|_| rng.below(2) == 0)
                .cloned()
                .collect();
            flight.extend(twins);
            for i in (1..flight.len()).rev() {
                flight.swap(i, rng.below(i + 1));
            }
            for chunk in &flight {
                received.extend(inbox.accept(chunk).unwrap());
            }
            let (current, have) = inbox.progress();
            if rng.below(3) > 0 {
                outbox.acknowledge(current, have);
            }
        }
        assert!(outbox.is_done(), "transfer of {len} bytes");
        assert_eq!(received, [bytes], "delivered once, whole");
    }
}

#[test]
fn incoherent_chunks_are_refused() {
    let good = chunks(5, 1_000);
    let mut inbox = Inbox::default();
    assert_eq!(inbox.accept(&good[0]), Ok(None));

    let other_total = &chunks(5, 1_001)[1];
    assert_eq!(inbox.accept(other_total), Err(ChunkError::Incoherent));
    let outside = Chunk {
        index: 200,
        ..good[0].clone()
    };
    assert_eq!(inbox.accept(&outside), Err(ChunkError::Incoherent));
    let short = Chunk {
        bytes: vec![0; 3],
        ..good[1].clone()
    };
    assert_eq!(inbox.accept(&short), Err(ChunkError::Incoherent));
    let heavy = Chunk {
        total: u16::MAX,
        ..good[0].clone()
    };
    assert_eq!(inbox.accept(&heavy), Err(ChunkError::Incoherent));
    assert_eq!(inbox.accept(&chunks(4, 10)[0]), Err(ChunkError::Stale));

    // Rien de tout cela n'a gêné l'envoi en cours.
    assert_eq!(inbox.accept(&good[2]), Ok(None));
    assert!(matches!(inbox.accept(&good[1]), Ok(Some(bytes)) if bytes.len() == 1_000));
    assert_eq!(inbox.accept(&good[1]), Ok(None));

    // Un envoi plus récent remplace le précédent.
    assert!(matches!(inbox.accept(&chunks(6, 10)[0]), Ok(Some(_))));
    assert_eq!(inbox.progress(), (6, 1));

    assert!(Outbox::new(0, vec![1]).is_none());
    assert!(Outbox::new(1, Vec::new()).is_none());
    assert!(Outbox::new(1, vec![0; MAX_TRANSFER_BYTES + 1]).is_none());
}
