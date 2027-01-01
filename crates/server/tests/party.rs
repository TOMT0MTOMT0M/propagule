//! La rencontre (spec 038, M3) : un hôte et ses invités, en mémoire puis en UDP dégradé.

use std::net::Ipv4Addr;
use std::time::{Duration, Instant};

use core_sim::planet::{DEPTH_MM, WIDTH_MM};
use creature_core::codec::MAX_ENCODED_BYTES;
use creature_core::part::MAX_PARTS;
use creature_core::recipe::MAX_SEGMENTS;
use creature_core::{
    cell, random_recipe, Diet, Direction, HeadGene, HeadType, Part, PartKind, Place, Recipe,
    Segment, SegmentKind, Tissue,
};
use protocol::party::{
    BodyPlace, Departure, GuestMessage, HostMessage, Outbox, PartyBody, PartyMember, PartyRefusal,
    PartyWelcome, PartyWorld, PlaceReport, Roster, WorldStamp, FOUNDER, HOST_PLAYER, MAX_STAMP,
};
use protocol::PROTOCOL_VERSION;
use server::party::{
    world_stamp, BodyError, EndReason, GuestState, PartyEvent, PartyGuest, PartyHost, PartyLimits,
    PartySetup, PartyStats, Profile, SetupError, SILENCE,
};
use transport::memory::{memory_link, MemoryClient, MemoryConnector, MemoryServer};
use transport::udp::{LinkConditions, UdpTransport};
use transport::{PeerId, Transport};

/// Un pas d'image, à 60 par seconde.
const FRAME: Duration = Duration::from_nanos(16_666_667);
const WORLD: PartyWorld = PartyWorld {
    seed: 0xFEED_0000_0000_2026,
    site: 2,
};

/// L'empreinte de ce programme. Le numéro des espèces vit dans `creature_mesh`, hors d'atteinte ici.
fn stamp() -> WorldStamp {
    world_stamp(3)
}

/// La même, avec le numéro de rang `at` changé.
fn other_stamp(at: usize) -> WorldStamp {
    let mut versions = stamp().versions().to_vec();
    versions[at] += 1;
    WorldStamp::new(&versions).unwrap()
}

fn profile(name: &str, identity: u64) -> Profile {
    Profile {
        name: name.into(),
        identity,
    }
}

fn body(seed: u64) -> PartyBody {
    let recipe = random_recipe(seed, creature_core::Profile::Plausible);
    PartyBody {
        recipe: creature_core::encode(&recipe),
        cell: cell::encode(&cell::presets::player()),
        coat: [seed as u8, 1, 2, 3],
    }
}

/// Le plus gros corps que le format permette : tous les segments, toutes les pièces.
fn heaviest_body() -> PartyBody {
    let segment = |parent: Option<u8>, kind, direction| Segment {
        parent,
        kind,
        mirrored: false,
        attach: if parent.is_some() { 255 } else { 0 },
        direction: Direction::from_vector(direction).unwrap(),
        length: 400,
        radius_start: 100,
        radius_end: 80,
        tissue: Tissue::default_for(kind),
    };
    let mut segments = vec![segment(None, SegmentKind::Axis, [0, 0, 1])];
    segments.resize(
        MAX_SEGMENTS,
        segment(Some(0), SegmentKind::Limb, [30, -127, 0]),
    );
    let eye = Part {
        kind: PartKind::Eye,
        place: Place {
            segment: 0,
            attach: 100,
            angle: 48,
        },
        size: 30,
        mirrored: true,
    };
    let fox = HeadGene {
        kind: HeadType::Fox,
        nuance: 1,
    };
    let recipe = Recipe::with_parts(segments, vec![eye; MAX_PARTS], Some(Diet::Grazer))
        .unwrap()
        .with_head(Some(fox));
    let recipe = creature_core::encode(&recipe);
    assert_eq!(recipe.len(), MAX_ENCODED_BYTES);
    PartyBody { recipe, ..body(1) }
}

fn setup() -> PartySetup {
    PartySetup {
        stamp: stamp(),
        world: WORLD,
        founder: body(100),
        limits: PartyLimits::default(),
    }
}

/// Un corps qui court vers l'est à 10 m/s.
fn running(start: i32, at: Duration) -> BodyPlace {
    BodyPlace {
        x: start + at.as_millis() as i32 * 10,
        y: 16_000_000,
        height: 1_200,
        speed: 10_000,
        ..BodyPlace::default()
    }
}

/// Un hôte, ses invités, et tout ce que chacun a appris.
struct Party<S: Transport, C: Transport> {
    host: PartyHost<S>,
    guests: Vec<PartyGuest<C>>,
    now: Duration,
    host_log: Vec<PartyEvent>,
    logs: Vec<Vec<PartyEvent>>,
}

impl<S: Transport, C: Transport> Party<S, C> {
    fn new(transport: S) -> Self {
        Self {
            host: PartyHost::new(transport, &profile("Host", 1_000), setup()).unwrap(),
            guests: Vec::new(),
            now: Duration::ZERO,
            host_log: Vec::new(),
            logs: Vec::new(),
        }
    }

    fn invite(&mut self, transport: C, name: &str, stamp: WorldStamp) -> usize {
        let identity = 1_001 + self.guests.len() as u64;
        let guest = PartyGuest::new(transport, profile(name, identity), stamp);
        self.guests.push(guest);
        self.logs.push(Vec::new());
        self.guests.len() - 1
    }

    fn step(&mut self, now: Duration) {
        self.now = now;
        self.host.update(now);
        self.host_log.extend(self.host.take_events());
        for (guest, log) in self.guests.iter_mut().zip(&mut self.logs) {
            guest.update(now);
            log.extend(guest.take_events());
        }
    }

    fn run(&mut self, time: Duration) {
        let end = self.now + time;
        while self.now < end {
            self.step(self.now + FRAME);
        }
    }

    /// Tout le monde court pendant `time`.
    fn run_moving(&mut self, time: Duration) {
        let end = self.now + time;
        while self.now < end {
            self.host.set_place(running(0, self.now));
            for (i, guest) in self.guests.iter_mut().enumerate() {
                guest.set_place(running(5_000 * (i as i32 + 1), self.now));
            }
            self.step(self.now + FRAME);
        }
    }

    fn player(&self, guest: usize) -> u32 {
        match self.guests[guest].state() {
            GuestState::Joined(player) => *player,
            other => panic!("guest {guest} is {other:?}"),
        }
    }
}

type MemoryParty = Party<MemoryServer, MemoryClient>;

fn memory_party(guests: usize) -> (MemoryParty, MemoryConnector) {
    let (server, connector) = memory_link();
    let mut party = Party::new(server);
    for i in 0..guests {
        party.invite(connector.connect(), &format!("Guest {i}"), stamp());
    }
    (party, connector)
}

fn bodies_of(log: &[PartyEvent], player: u32) -> Vec<&PartyBody> {
    let body = |e| match e {
        &PartyEvent::Body {
            player: owner,
            ref body,
        } if owner == player => Some(body),
        _ => None,
    };
    log.iter().filter_map(body).collect()
}

fn places_of(log: &[PartyEvent], player: u32) -> Vec<PlaceReport> {
    let place = |e: &PartyEvent| match *e {
        PartyEvent::Place {
            player: owner,
            report,
        } if owner == player => Some(report),
        _ => None,
    };
    log.iter().filter_map(place).collect()
}

fn departure_of(log: &[PartyEvent], player: u32) -> Option<Departure> {
    log.iter().find_map(|e| match *e {
        PartyEvent::Left {
            player: gone,
            reason,
        } if gone == player => Some(reason),
        _ => None,
    })
}

/// Entre à la main, sans `PartyGuest` : de quoi envoyer n'importe quoi.
fn raw_join(party: &mut MemoryParty, connector: &MemoryConnector) -> (MemoryClient, u32, u32) {
    let mut client = connector.connect();
    let join = GuestMessage::Join {
        stamp: stamp(),
        name: "Raw".into(),
        identity: 666,
    };
    client.send(PeerId::SERVER, &join.encode()).unwrap();
    party.run(FRAME);
    let (_, answer) = client.recv().expect("an answer");
    let HostMessage::Welcome(welcome) = HostMessage::decode(&answer).unwrap() else {
        panic!("not welcome");
    };
    (client, welcome.token, welcome.player)
}

fn received(client: &mut MemoryClient) -> Vec<HostMessage> {
    std::iter::from_fn(|| client.recv())
        .map(|(_, bytes)| HostMessage::decode(&bytes).unwrap())
        .collect()
}

#[test]
fn guests_meet_and_learn_the_country_and_the_bodies() {
    let (mut party, _connector) = memory_party(3);
    party.host.set_body(&heaviest_body()).unwrap();
    party.host.set_place(running(0, Duration::ZERO));
    for (i, guest) in party.guests.iter_mut().enumerate() {
        guest.set_body(&body(i as u64)).unwrap();
    }
    party.run(Duration::from_secs(2));

    let players: Vec<u32> = (0..3).map(|i| party.player(i)).collect();
    assert_eq!(players, [2, 3, 4]);
    let names: Vec<String> = party.host.members().into_iter().map(|m| m.name).collect();
    assert_eq!(names, ["Host", "Guest 0", "Guest 1", "Guest 2"]);
    for (i, log) in party.logs.iter().enumerate() {
        let entered = PartyEvent::Entered {
            player: players[i],
            world: WORLD,
            host_place: Some(running(0, Duration::ZERO)),
        };
        assert_eq!(log[0], entered);
        assert!(log.contains(&PartyEvent::Founder(body(100))));
        assert_eq!(bodies_of(log, HOST_PLAYER), [&heaviest_body()]);
        for (j, &player) in players.iter().enumerate() {
            let member = PartyMember {
                player,
                name: format!("Guest {j}"),
                identity: 1_001 + j as u64,
            };
            let joined = log.contains(&PartyEvent::Joined(member));
            assert_eq!(joined, i != j, "guest {i} about guest {j}");
            let expected = if i == j { vec![] } else { vec![body(j as u64)] };
            assert!(bodies_of(log, player).into_iter().eq(&expected));
        }
        assert_eq!(party.guests[i].friends().count(), 3);
        assert_eq!(party.guests[i].invalid_messages(), 0);
    }
    for (j, &player) in players.iter().enumerate() {
        assert_eq!(bodies_of(&party.host_log, player), [&body(j as u64)]);
    }

    // Un corps changé en route remplace le premier, une fois passé le délai entre deux corps.
    party.guests[0].set_body(&body(50)).unwrap();
    party.run(Duration::from_secs(1));
    assert_eq!(bodies_of(&party.logs[1], players[0]), [&body(0)]);
    party.run(Duration::from_secs(12));
    let seen = bodies_of(&party.logs[1], players[0]);
    assert_eq!(seen, [&body(0), &body(50)]);
    let stats = party.host.stats();
    assert!(stats.early_bodies > 0);
    let expected = PartyStats {
        early_bodies: stats.early_bodies,
        ..PartyStats::default()
    };
    assert_eq!(stats, expected);
}

#[test]
fn places_are_followed_at_twenty_per_second() {
    let (mut party, _connector) = memory_party(2);
    party.run(Duration::from_secs(1));
    party.run_moving(Duration::from_secs(5));
    party.run(Duration::from_millis(200));
    let first = party.player(0);
    for (log, player) in [
        (&party.host_log, first),
        (&party.logs[1], first),
        (&party.logs[1], HOST_PLAYER),
    ] {
        let places = places_of(log, player);
        assert!((90..=102).contains(&places.len()), "{}", places.len());
        assert!(places.is_sorted_by(|a, b| a.seq < b.seq && a.place.x < b.place.x));
        let last = places[places.len() - 1].place;
        assert!(last.x > 10 * 5_800, "{last:?}");
    }
    assert!(places_of(&party.logs[0], first).is_empty(), "no echo");
    assert_eq!(party.host.stats(), PartyStats::default());
}

#[test]
fn old_and_impossible_places_are_ignored() {
    let (mut party, connector) = memory_party(1);
    party.run(Duration::from_secs(1));
    let (mut raw, token, player) = raw_join(&mut party, &connector);
    let mut tell = |party: &mut MemoryParty, seq: u32, x: i32| {
        let place = BodyPlace {
            x,
            ..running(0, Duration::ZERO)
        };
        let report = PlaceReport {
            seq,
            at_ms: 0,
            place,
        };
        let message = GuestMessage::Place { token, report };
        raw.send(PeerId::SERVER, &message.encode()).unwrap();
        party.run(Duration::from_millis(100));
    };
    // Le monde se referme : 1 500 mm, et non un tour.
    tell(&mut party, 5, WIDTH_MM - 1_000);
    tell(&mut party, 6, WIDTH_MM + 500);
    tell(&mut party, 6, 600);
    tell(&mut party, 4, 600);
    tell(&mut party, 7, 1_000_000);
    tell(&mut party, 8, 700);
    let seen: Vec<i32> = places_of(&party.logs[0], player)
        .iter()
        .map(|report| report.place.x)
        .collect();
    assert_eq!(seen, [WIDTH_MM - 1_000, 500, 700]);
    let stats = party.host.stats();
    assert_eq!((stats.stale_places, stats.jumped_places), (2, 1));
}

/// Un corps immobile, à `x` mm.
fn standing(x: i32) -> BodyPlace {
    BodyPlace {
        x,
        speed: 0,
        ..running(0, Duration::ZERO)
    }
}

/// Où `player` a réapparu, d'après ce journal.
fn leaps_of(log: &[PartyEvent], player: u32) -> Vec<i32> {
    let leap = |e: &PartyEvent| match *e {
        PartyEvent::Reappeared {
            player: owner,
            report,
        } if owner == player => Some(report.place.x),
        _ => None,
    };
    log.iter().filter_map(leap).collect()
}

#[test]
fn a_body_may_reappear_far_away() {
    let (mut party, _connector) = memory_party(2);
    party.run(Duration::from_secs(1));
    let player = party.player(0);
    party.guests[0].set_place(standing(0));
    party.host.set_place(standing(0));
    party.run(Duration::from_secs(1));

    // Une seule annonce, une seule fois lue par chacun ; la suite est une place ordinaire.
    party.guests[0].reappear(standing(5_000_000));
    party.host.reappear(standing(9_000_000));
    party.run(Duration::from_millis(100));
    party.guests[0].set_place(standing(5_001_000));
    party.run(Duration::from_secs(2));
    party.guests[0].set_place(standing(5_002_000));
    party.run(Duration::from_secs(1));
    for log in [&party.host_log, &party.logs[1]] {
        assert_eq!(leaps_of(log, player), [5_000_000]);
        let last = places_of(log, player).last().map(|r| r.place.x);
        assert_eq!(last, Some(5_002_000));
    }
    for log in &party.logs {
        assert_eq!(leaps_of(log, HOST_PLAYER), [9_000_000]);
    }
    assert_eq!(party.host.stats(), PartyStats::default());

    // Trop tôt après la première, la suivante attend, puis passe sans être redemandée.
    party.guests[0].reappear(standing(1_000_000));
    party.run(Duration::from_secs(1));
    assert_eq!(leaps_of(&party.logs[1], player), [5_000_000]);
    party.run(Duration::from_secs(2));
    assert_eq!(leaps_of(&party.logs[1], player), [5_000_000, 1_000_000]);
    let stats = party.host.stats();
    assert!(stats.early_leaps > 0);
    let expected = PartyStats {
        early_leaps: stats.early_leaps,
        ..PartyStats::default()
    };
    assert_eq!(stats, expected);
}

#[test]
fn a_host_reappearance_survives_a_long_frame() {
    let (mut party, _connector) = memory_party(1);
    party.run(Duration::from_secs(1));
    party.host.set_place(standing(0));
    party.run(Duration::from_secs(1));
    // Le voyage de l'hôte tient dans une seule image de deux secondes.
    party.host.reappear(standing(9_000_000));
    party.step(party.now + Duration::from_secs(2));
    party.run(Duration::from_millis(100));
    assert_eq!(leaps_of(&party.logs[0], HOST_PLAYER), [9_000_000]);
}

#[test]
fn a_frozen_host_still_learns_of_a_reappearance() {
    let (mut party, _connector) = memory_party(2);
    party.run(Duration::from_secs(1));
    party.guests[0].set_place(standing(0));
    party.run(Duration::from_secs(1));
    // Cinq secondes de gel : l'invité a renoncé à l'annonce, et tout est lu d'un coup.
    party.guests[0].reappear(standing(5_000_000));
    let end = party.now + Duration::from_secs(5);
    while party.now < end {
        party.now += FRAME;
        party.guests[0].set_place(standing(5_000_000));
        party.guests.iter_mut().for_each(|g| g.update(party.now));
    }
    party.run(Duration::from_secs(1));
    assert_eq!(leaps_of(&party.logs[1], party.player(0)), [5_000_000]);
    assert_eq!(party.host.stats().jumped_places, 0);
}

#[test]
fn a_reappearance_nobody_answers_gives_way_to_places() {
    let (mut server, connector) = memory_link();
    let mut guest = PartyGuest::new(connector.connect(), profile("Ada", 1), stamp());
    let mut now = Duration::ZERO;
    guest.update(now);
    let (peer, _) = server.recv().unwrap();
    let welcome = HostMessage::Welcome(PartyWelcome {
        token: 7,
        player: 2,
        world: WORLD,
        host_place: None,
        roster: Roster::default(),
    });
    server.send(peer, &welcome.encode()).unwrap();
    server.send(peer, &HostMessage::Beat.encode()).unwrap();
    guest.reappear(standing(5_000_000));
    // Un hôte qui vit, mais ne répond pas à l'annonce.
    let mut sent = Vec::new();
    for _ in 0..60 * 5 {
        now += FRAME;
        server.send(peer, &HostMessage::Beat.encode()).unwrap();
        guest.set_place(standing(5_000_000));
        guest.update(now);
        while let Some((_, bytes)) = server.recv() {
            match GuestMessage::decode(&bytes).unwrap() {
                GuestMessage::Reappear { .. } => sent.push((now, true)),
                GuestMessage::Place { .. } => sent.push((now, false)),
                _ => {}
            }
        }
    }
    let told = sent.iter().take_while(|(_, leap)| *leap).count();
    assert!((55..=62).contains(&told), "{told}");
    let places = &sent[told..];
    assert!(places.len() > 30 && places.iter().all(|(_, leap)| !leap));
    assert!(places[0].0 < Duration::from_millis(3_200));
}

#[test]
fn announcing_a_leap_again_does_not_allow_another() {
    let (mut party, connector) = memory_party(1);
    party.run(Duration::from_secs(1));
    let (mut raw, token, player) = raw_join(&mut party, &connector);
    // Le même numéro sert trois fois : seule la première est libre.
    for (seq, x) in [(1, 0), (2, 5_000_000), (3, 9_000_000)] {
        let report = PlaceReport {
            seq,
            at_ms: seq * 100,
            place: standing(x),
        };
        let leap = 1;
        let message = GuestMessage::Reappear {
            token,
            leap,
            report,
        };
        raw.send(PeerId::SERVER, &message.encode()).unwrap();
        party.run(Duration::from_millis(100));
    }
    assert_eq!(leaps_of(&party.logs[0], player), [0]);
    assert!(places_of(&party.logs[0], player).is_empty());
    assert_eq!(party.host.stats().jumped_places, 2);
    let acks = received(&mut raw).into_iter();
    let acks = acks.filter(|m| *m == HostMessage::ReappearAck { leap: 1 });
    assert_eq!(acks.count(), 3);
}

#[test]
fn a_reappearance_survives_losses() {
    let conditions = LinkConditions {
        latency: Duration::from_millis(20),
        jitter: Duration::from_millis(20),
        loss_per_mille: 300,
        seed: 11,
    };
    let bind = (Ipv4Addr::LOCALHOST, 0).into();
    let server = UdpTransport::server(bind, Some(conditions)).unwrap();
    let address = server.local_addr().unwrap();
    let mut party = Party::new(server);
    for seed in [12, 13] {
        let link = LinkConditions { seed, ..conditions };
        let transport = UdpTransport::client(address, Some(link)).unwrap();
        party.invite(transport, "Guest", stamp());
    }
    let origin = Instant::now();
    let mut leapt = None;
    let done = |party: &Party<_, _>, player| {
        let host = leaps_of(&party.host_log, player);
        host == [5_000_000] && leaps_of(&party.logs[1], player) == [5_000_000]
    };
    while !leapt.is_some_and(|player| done(&party, player)) {
        assert!(origin.elapsed() < Duration::from_secs(20), "never told");
        let met = party.guests.iter().all(|g| g.friends().count() == 2);
        if leapt.is_none() && met && !places_of(&party.logs[1], party.player(0)).is_empty() {
            party.guests[0].reappear(standing(5_000_000));
            leapt = Some(party.player(0));
        } else {
            let x = if leapt.is_some() { 5_000_000 } else { 0 };
            party.guests[0].set_place(standing(x));
        }
        party.step(origin.elapsed());
        std::thread::sleep(Duration::from_millis(5));
    }
    assert_eq!(party.host.stats().jumped_places, 0);
}

#[test]
fn departures_are_told_with_their_reason() {
    let (mut party, _connector) = memory_party(3);
    party.run(Duration::from_secs(1));
    let players = [0, 1].map(|i| party.player(i));
    party.guests[0].leave();
    party.run(Duration::from_millis(500));
    let left = &GuestState::Ended(EndReason::Left);
    assert_eq!(party.guests[0].state(), left);

    // Le deuxième se tait : retiré de la boucle, donc plus jamais mis à jour.
    let _silent = party.guests.remove(1);
    party.logs.remove(1);
    party.run(SILENCE - Duration::from_secs(1));
    assert_eq!(departure_of(&party.host_log, players[1]), None);
    party.run(Duration::from_millis(1_500));
    for log in [&party.host_log, &party.logs[1]] {
        assert_eq!(departure_of(log, players[0]), Some(Departure::Left));
        assert_eq!(departure_of(log, players[1]), Some(Departure::Silent));
    }
    assert_eq!(party.host.members().len(), 2);
    assert_eq!(party.guests[1].friends().count(), 1);
}

#[test]
fn strangers_are_refused_with_the_reason() {
    let (mut party, connector) = memory_party(0);
    let lost = party.invite(connector.connect(), "Lost", other_stamp(0));
    party.run(Duration::from_millis(100));
    let refusal = PartyRefusal::OtherWorld { host: stamp() };
    let refused = GuestState::Ended(EndReason::Refused(refusal));
    assert_eq!(party.guests[lost].state(), &refused);

    for i in 0..3 {
        party.invite(connector.connect(), &format!("Guest {i}"), stamp());
    }
    party.run(Duration::from_secs(1));
    let fifth = party.invite(connector.connect(), "Fifth", stamp());
    party.run(Duration::from_secs(1));
    let full = GuestState::Ended(EndReason::Refused(PartyRefusal::Full));
    assert_eq!(party.guests[fifth].state(), &full);
    assert_eq!(party.host.members().len(), 4);

    // Une place libérée se reprend.
    party.guests[1].leave();
    party.run(Duration::from_millis(100));
    let sixth = party.invite(connector.connect(), "Sixth", stamp());
    party.run(Duration::from_secs(1));
    assert_eq!(party.player(sixth), 5);
}

#[test]
fn another_protocol_version_is_refused_on_both_sides() {
    let (mut party, connector) = memory_party(0);
    let mut old = connector.connect();
    old.send(PeerId::SERVER, &[PROTOCOL_VERSION + 1, 64])
        .unwrap();
    party.run(FRAME);
    let host = PROTOCOL_VERSION;
    let refused = HostMessage::Refused(PartyRefusal::WrongVersion { host });
    assert_eq!(received(&mut old), [refused]);

    // L'invité face à un hôte plus récent, dont il ne sait lire que la version.
    let (mut server, connector) = memory_link();
    let mut guest = PartyGuest::new(connector.connect(), profile("Ada", 1), stamp());
    guest.update(Duration::ZERO);
    let (peer, _) = server.recv().unwrap();
    let host = PROTOCOL_VERSION + 1;
    server.send(peer, &[host, 97, 0, host]).unwrap();
    guest.update(FRAME);
    let refusal = PartyRefusal::WrongVersion { host };
    let refused = GuestState::Ended(EndReason::Refused(refusal));
    assert_eq!(guest.state(), &refused);
}

#[test]
fn a_silent_host_is_noticed_in_ten_seconds() {
    let (mut party, _connector) = memory_party(2);
    party.run(Duration::from_secs(2));
    party.player(0);
    let Party {
        host,
        mut guests,
        mut now,
        ..
    } = party;
    drop(host);
    let cut = now;
    while now < cut + SILENCE - Duration::from_millis(1_100) {
        now += FRAME;
        guests.iter_mut().for_each(|g| g.update(now));
    }
    for guest in &guests {
        assert!(matches!(guest.state(), GuestState::Joined(_)));
    }
    while now < cut + SILENCE + FRAME {
        now += FRAME;
        guests.iter_mut().for_each(|g| g.update(now));
    }
    for guest in &mut guests {
        assert_eq!(guest.state(), &GuestState::Ended(EndReason::HostLost));
        let events = guest.take_events();
        assert_eq!(events.last(), Some(&PartyEvent::Ended(EndReason::HostLost)));
    }
}

#[test]
fn an_ended_party_and_a_missing_host_are_told_apart() {
    let (mut party, _connector) = memory_party(1);
    party.run(Duration::from_secs(1));
    let Party {
        host,
        mut guests,
        now,
        ..
    } = party;
    let _transport = host.end();
    guests[0].update(now + FRAME);
    let left = GuestState::Ended(EndReason::HostLeft);
    assert_eq!(guests[0].state(), &left);

    // Une horloge qui ne part pas de zéro, et personne en face.
    let (_server, connector) = memory_link();
    let mut alone = PartyGuest::new(connector.connect(), profile("Ada", 1), stamp());
    let start = Duration::from_secs(5_000);
    alone.update(start);
    alone.update(start + SILENCE - FRAME);
    assert_eq!(alone.state(), &GuestState::Joining);
    alone.update(start + SILENCE);
    assert_eq!(alone.state(), &GuestState::Ended(EndReason::NoAnswer));
}

#[test]
fn invalid_bodies_are_refused_and_never_relayed() {
    let mut newer = body(3);
    newer.recipe[4] = 9;
    let mut bad_cell = body(3);
    bad_cell.cell[0] = b'X';
    let noise = PartyBody {
        recipe: vec![7; 1_000],
        ..body(3)
    };

    let (mut party, connector) = memory_party(1);
    assert!(matches!(
        party.guests[0].set_body(&newer),
        Err(BodyError::Recipe(_))
    ));
    assert!(matches!(
        party.host.set_body(&bad_cell),
        Err(BodyError::Cell(_))
    ));
    let bad_setup = PartySetup {
        founder: noise.clone(),
        ..setup()
    };
    let (server, _) = memory_link();
    let refused = PartyHost::new(server, &profile("Host", 1), bad_setup);
    assert!(matches!(refused, Err(SetupError::Founder(_))));

    let (mut raw, token, player) = raw_join(&mut party, &connector);
    for (transfer, bad) in (1..).zip([&newer, &bad_cell, &noise]) {
        let outbox = Outbox::new(transfer, bad.encode().unwrap()).unwrap();
        for chunk in outbox.missing() {
            let message = GuestMessage::Chunk { token, chunk };
            raw.send(PeerId::SERVER, &message.encode()).unwrap();
        }
        party.run(Duration::from_millis(100));
        let refused = HostMessage::BodyRefused { transfer };
        assert!(received(&mut raw).contains(&refused), "body {transfer}");
    }
    assert_eq!(party.host.stats().refused_bodies, 3);
    assert!(bodies_of(&party.host_log, player).is_empty());
    assert!(bodies_of(&party.logs[0], player).is_empty());
}

#[test]
fn a_hostile_peer_disturbs_nobody() {
    let (mut party, connector) = memory_party(1);
    party.host.set_body(&body(1)).unwrap();
    let (mut raw, token, player) = raw_join(&mut party, &connector);
    let chunk_of = |transfer: u32, len: usize| {
        let outbox = Outbox::new(transfer, vec![0; len]).unwrap();
        let chunk = outbox.missing().next().unwrap();
        GuestMessage::Chunk { token, chunk }.encode()
    };
    let mut bent = chunk_of(1, 2_000);
    // Version, type, jeton (4), envoi, puis le rang.
    bent[7] = 200;
    let mut step = 0;
    for _ in 0..60 {
        for _ in 0..10 {
            step += 1;
            for bytes in [
                chunk_of(step, 2_000),
                chunk_of(step, 1_000),
                bent.clone(),
                vec![],
                vec![0xFF; 600],
            ] {
                raw.send(PeerId::SERVER, &bytes).unwrap();
            }
        }
        party.run_moving(FRAME);
        while raw.recv().is_some() {}
    }
    let stats = party.host.stats();
    assert!(stats.rejected_messages > 100, "{stats:?}");
    assert!(stats.throttled_messages > 1_000, "{stats:?}");
    assert_eq!(stats.lost_events, 0);
    assert!(bodies_of(&party.host_log, player).is_empty());

    let honest = party.player(0);
    assert_eq!(bodies_of(&party.logs[0], HOST_PLAYER), [&body(1)]);
    assert!(places_of(&party.host_log, honest).len() > 10);
    assert_eq!(party.guests[0].invalid_messages(), 0);

    // Muet, il s'en va ; un inconnu qui n'a jamais confirmé aussi, mais personne n'en sait rien.
    let (_ghost, _, unseen) = raw_join(&mut party, &connector);
    party.run(Duration::from_secs(8));
    assert_eq!(party.host.stats().timeouts, 0);
    party.run(Duration::from_secs(3));
    assert_eq!(party.host.stats().timeouts, 2);
    assert_eq!(departure_of(&party.host_log, unseen), None);
    let gone = departure_of(&party.host_log, player);
    assert_eq!(gone, Some(Departure::Silent));
    assert_eq!(party.host.members().len(), 2);
}

#[test]
fn unread_events_stay_bounded() {
    let (party, _connector) = memory_party(1);
    let Party {
        mut host,
        mut guests,
        mut now,
        ..
    } = party;
    guests[0].set_body(&body(1)).unwrap();
    for _ in 0..60 * 30 {
        now += FRAME;
        guests[0].set_place(running(0, now));
        guests[0].update(now);
        host.update(now);
    }
    assert!(host.stats().lost_events > 100);
    let events = host.take_events();
    assert!(events.len() <= 256);
    // Les places se perdent, jamais une présence ni, ici, un corps.
    assert!(matches!(events[0], PartyEvent::Joined(_)));
    assert_eq!(bodies_of(&events, 2), [&body(1)]);
}

#[test]
fn the_world_stamp_follows_every_version() {
    let count = stamp().versions().len();
    assert!((8..=MAX_STAMP).contains(&count));
    assert_ne!(world_stamp(3), world_stamp(4));
    for at in 0..count {
        assert_eq!(stamp().first_difference(&other_stamp(at)), Some(at));
    }
}

fn beat(token: u32) -> Vec<u8> {
    GuestMessage::Beat { token, roster: 0 }.encode()
}

/// Un corps qui file vers l'est à `speed` mm/s depuis `at` = 0.
fn dashing(seq: u32, speed: i32, at: Duration) -> PlaceReport {
    let at_ms = at.as_millis() as u32;
    let place = BodyPlace {
        x: 1_000 + (i64::from(speed) * i64::from(at_ms) / 1_000) as i32,
        speed,
        ..running(0, Duration::ZERO)
    };
    PlaceReport { seq, at_ms, place }
}

#[test]
fn places_piled_up_while_the_host_froze_are_no_jump() {
    let tick = Duration::from_millis(50);
    for speed in [28_000, 100_000] {
        let (mut party, connector) = memory_party(0);
        let (mut raw, token, player) = raw_join(&mut party, &connector);
        let start = party.now;
        // Une seconde normale, deux de gel lues d'un coup, puis une seconde normale.
        for seq in 1..=80u32 {
            let report = dashing(seq, speed, tick * seq);
            let message = GuestMessage::Place { token, report };
            raw.send(PeerId::SERVER, &message.encode()).unwrap();
            if !(21..60).contains(&seq) {
                party.step(start + tick * seq);
            }
        }
        let stats = party.host.stats();
        assert_eq!((stats.jumped_places, stats.stale_places), (0, 0), "{speed}");
        let places = places_of(&party.host_log, player);
        assert_eq!(places.len(), 41, "the frozen batch counts once");
        assert_eq!(places.last(), Some(&dashing(80, speed, tick * 80)));
    }
}

#[test]
fn places_out_of_the_world_are_ignored() {
    let (mut party, connector) = memory_party(0);
    let (mut raw, token, player) = raw_join(&mut party, &connector);
    let good = running(0, Duration::ZERO);
    let absurd = [
        BodyPlace { y: -1, ..good },
        BodyPlace {
            y: DEPTH_MM + 1,
            ..good
        },
        BodyPlace {
            height: i32::MAX,
            ..good
        },
        BodyPlace {
            speed: i32::MIN,
            ..good
        },
        BodyPlace {
            rise: 200_000,
            ..good
        },
        BodyPlace {
            turn: -60_000,
            ..good
        },
    ];
    // La première place est libre, mais pas hors du monde ; la bonne passe, même dans le même lot.
    for (seq, place) in (1..).zip([good].into_iter().chain(absurd)) {
        let report = PlaceReport {
            seq,
            at_ms: 0,
            place,
        };
        let message = GuestMessage::Place { token, report };
        raw.send(PeerId::SERVER, &message.encode()).unwrap();
        party.host.set_place(place);
    }
    party.run(Duration::from_millis(100));
    assert_eq!(party.host.stats().absurd_places, 2 * absurd.len() as u64);
    let seen = places_of(&party.host_log, player);
    assert_eq!(seen.len(), 1);
    assert_eq!(seen[0].place, good);
}

#[test]
fn a_place_is_dated_when_it_leaves() {
    let (mut party, _connector) = memory_party(2);
    party.run(Duration::from_secs(1));
    for frame in 0..60 {
        let long = Duration::from_millis(200);
        let now = party.now + if frame == 30 { long } else { FRAME };
        party.guests[0].set_place(running(0, now));
        party.step(now);
    }
    let places = places_of(&party.logs[1], party.player(0));
    assert!(places.len() > 15);
    // `running` avance de 10 mm par milliseconde : la place dit elle-même son heure.
    for report in &places {
        assert_eq!(report.place.x, report.at_ms as i32 * 10);
    }
    assert!(places.windows(2).any(|p| p[1].at_ms - p[0].at_ms >= 200));
}

#[test]
fn a_guest_frozen_while_entering_still_gets_in() {
    let (mut party, _connector) = memory_party(1);
    party.run(FRAME);
    let end = party.now + Duration::from_secs(4);
    while party.now < end {
        party.now += FRAME;
        party.host.update(party.now);
    }
    party.run(Duration::from_secs(1));
    party.player(0);
    assert_eq!(party.host.members().len(), 2);
}

#[test]
fn a_guest_forgotten_before_confirming_asks_again() {
    let (mut server, connector) = memory_link();
    let mut guest = PartyGuest::new(connector.connect(), profile("Ada", 1), stamp());
    let mut now = Duration::from_secs(1);
    guest.update(now);
    let (peer, _) = server.recv().unwrap();
    let welcome = |token| {
        HostMessage::Welcome(PartyWelcome {
            token,
            player: token,
            world: WORLD,
            host_place: None,
            roster: Roster::default(),
        })
        .encode()
    };
    // Neuf secondes de gel, puis l'accueil et l'oubli lus ensemble.
    now += Duration::from_secs(9);
    server.send(peer, &welcome(7)).unwrap();
    let unknown = HostMessage::Unknown.encode();
    server.send(peer, &unknown).unwrap();
    guest.update(now);
    assert_eq!(guest.state(), &GuestState::Joining);
    let (_, again) = server.recv().unwrap();
    let again = GuestMessage::decode(&again);
    assert!(matches!(again, Ok(GuestMessage::Join { .. })));

    now += Duration::from_secs(5);
    server.send(peer, &welcome(8)).unwrap();
    guest.update(now);
    let (_, confirm) = server.recv().unwrap();
    assert_eq!(confirm, beat(8));
    server.send(peer, &HostMessage::Beat.encode()).unwrap();
    guest.update(now + FRAME);
    assert_eq!(guest.state(), &GuestState::Joined(8));
    // Une seule entrée pour le jeu.
    assert_eq!(guest.take_events().len(), 1);

    // Un hôte qui accueille et oublie sans fin ne retient personne.
    let (mut server, connector) = memory_link();
    let mut guest = PartyGuest::new(connector.connect(), profile("Ada", 1), stamp());
    guest.update(Duration::ZERO);
    let (peer, _) = server.recv().unwrap();
    for second in 1..=30 {
        server.send(peer, &welcome(9)).unwrap();
        server.send(peer, &unknown).unwrap();
        guest.update(Duration::from_secs(second));
    }
    let ended = GuestState::Ended(EndReason::NoAnswer);
    assert_eq!(guest.state(), &ended);
}

#[test]
fn a_stopped_clock_costs_nobody_their_messages() {
    let (mut party, connector) = memory_party(0);
    let (mut raw, token, player) = raw_join(&mut party, &connector);
    for _ in 0..100 {
        for _ in 0..10 {
            raw.send(PeerId::SERVER, &beat(token)).unwrap();
        }
        party.host.update(party.now);
    }
    let report = dashing(1, 1_000, Duration::ZERO);
    let message = GuestMessage::Place { token, report };
    raw.send(PeerId::SERVER, &message.encode()).unwrap();
    party.run(FRAME);
    assert_eq!(party.host.stats().throttled_messages, 0);
    assert_eq!(places_of(&party.host_log, player), [report]);
}

#[test]
fn a_flood_of_bodies_passes_once() {
    let (mut party, connector) = memory_party(1);
    party.run(Duration::from_secs(1));
    let (mut raw, token, player) = raw_join(&mut party, &connector);
    for transfer in 1..=20u32 {
        let payload = body(transfer.into()).encode().unwrap();
        for chunk in Outbox::new(transfer, payload).unwrap().missing() {
            let message = GuestMessage::Chunk { token, chunk };
            raw.send(PeerId::SERVER, &message.encode()).unwrap();
        }
        party.run(Duration::from_millis(50));
    }
    party.run(Duration::from_secs(1));
    assert_eq!(bodies_of(&party.host_log, player), [&body(1)]);
    assert_eq!(bodies_of(&party.logs[0], player), [&body(1)]);
    assert!(party.host.stats().early_bodies >= 19);
}

#[test]
fn a_transfer_never_acknowledged_slows_down_then_stops() {
    let (mut party, connector) = memory_party(0);
    let (mut raw, token, _) = raw_join(&mut party, &connector);
    let mut rounds = 0;
    let mut late = 0;
    for second in 0..20 {
        raw.send(PeerId::SERVER, &beat(token)).unwrap();
        party.run(Duration::from_secs(1));
        let first = |m: &HostMessage| matches!(m, HostMessage::Chunk { player: FOUNDER, chunk } if chunk.index == 0);
        let seen = received(&mut raw).iter().filter(|m| first(m)).count();
        rounds += seen;
        if second > 11 {
            late += seen;
        }
    }
    assert!((5..=9).contains(&rounds), "{rounds} rounds");
    assert_eq!(late, 0);
    assert_eq!(party.host.stats().abandoned_sends, 1);
    assert_eq!(party.host.members().len(), 2);
}

#[test]
fn requests_in_progress_do_not_fill_the_party() {
    let (mut party, connector) = memory_party(0);
    let mut raws: Vec<_> = (0..9).map(|_| raw_join(&mut party, &connector)).collect();
    // Huit demandes au plus : la première a cédé.
    assert!(received(&mut raws[0].0).contains(&HostMessage::Unknown));
    assert!(received(&mut raws[1].0).is_empty());

    let honest = party.invite(connector.connect(), "Ada", stamp());
    party.run(Duration::from_millis(500));
    party.player(honest);

    // Il reste deux places pour trois demandes.
    for (raw, token, _) in &mut raws[2..5] {
        raw.send(PeerId::SERVER, &beat(*token)).unwrap();
        party.run(Duration::from_millis(50));
    }
    assert_eq!(party.host.members().len(), 4);
    let full = HostMessage::Refused(PartyRefusal::Full);
    assert!(received(&mut raws[4].0).contains(&full));
}

/// Vraies prises UDP locales, donc en temps réel : 75 ms de retard, 30 de désordre, 2 % de perte.
fn udp_party(count: usize) {
    let link = |seed| LinkConditions {
        latency: Duration::from_millis(75),
        jitter: Duration::from_millis(30),
        loss_per_mille: 20,
        seed,
    };
    let bind = (Ipv4Addr::LOCALHOST, 0).into();
    let server = UdpTransport::server(bind, Some(link(1))).unwrap();
    let addr = server.local_addr().unwrap();
    let mut party = Party::new(server);
    party.host.set_body(&heaviest_body()).unwrap();
    for i in 0..count {
        let client = UdpTransport::client(addr, Some(link(2 + i as u64))).unwrap();
        party.invite(client, &format!("Guest {i}"), stamp());
        party.guests[i].set_body(&heaviest_body()).unwrap();
    }

    let start = Instant::now();
    let frame = |party: &mut Party<UdpTransport, UdpTransport>| {
        std::thread::sleep(Duration::from_millis(5));
        let now = start.elapsed();
        party.host.set_place(running(0, now));
        for guest in &mut party.guests {
            guest.set_place(running(5_000, now));
        }
        party.step(now);
    };
    let everyone = 1..=count as u32 + 1;
    let met = |party: &Party<UdpTransport, UdpTransport>| {
        party.guests.iter().zip(&party.logs).all(|(guest, log)| {
            let GuestState::Joined(me) = *guest.state() else {
                return false;
            };
            let mut others = everyone.clone().filter(|&player| player != me);
            log.iter().any(|e| matches!(e, PartyEvent::Founder(_)))
                && others.all(|player| bodies_of(log, player).len() == 1)
        })
    };
    while !met(&party) || start.elapsed() < Duration::from_secs(5) {
        assert!(start.elapsed() < Duration::from_secs(20), "bodies missing");
        frame(&mut party);
    }
    for i in 0..count {
        let (me, log) = (party.player(i), &party.logs[i]);
        for player in everyone.clone().filter(|&player| player != me) {
            assert_eq!(bodies_of(log, player), [&heaviest_body()]);
            let places = places_of(log, player);
            assert!(places.len() > 20, "{} places", places.len());
            assert!(places.is_sorted_by(|a, b| a.seq < b.seq));
        }
        assert_eq!(party.guests[i].invalid_messages(), 0);
    }
    let stats = party.host.stats();
    assert_eq!((stats.rejected_messages, stats.jumped_places), (0, 0));
    // Plus de six cents datagrammes à 2 % : la perte simulée a bien eu lieu.
    let guests = party.guests.iter().map(|g| g.transport().simulated_drops());
    let drops = guests.sum::<u64>() + party.host.transport().simulated_drops();
    assert!(drops > 0, "no packet was dropped");

    // Le dernier s'en va. Si son message se perd, les autres l'apprennent par son silence.
    let gone = party.player(count - 1);
    party.guests[count - 1].leave();
    let leaving = Instant::now();
    while departure_of(&party.logs[0], gone).is_none() {
        assert!(leaving.elapsed() < Duration::from_secs(13), "still there");
        frame(&mut party);
    }
    assert!(departure_of(&party.host_log, gone).is_some());
}

#[test]
fn two_udp_guests_meet_despite_loss_and_delay() {
    udp_party(2);
}

#[test]
fn three_udp_guests_meet_despite_loss_and_delay() {
    udp_party(3);
}
