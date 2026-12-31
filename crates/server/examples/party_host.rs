//! Hôte d'une partie entre amis (« la rencontre »), sans affichage, en UDP : une ligne par
//! événement. `host` tient la phase cellule, celui-ci le monde ouvert.
//!
//! `party_host <adresse:port> [secondes] [version des espèces]` : port 0, le système choisit ; la
//! ligne `LISTENING` dit lequel. Son corps attend, immobile, au milieu du pays.
//!
//! Codes de sortie : 0 durée écoulée, 2 mauvais argument ou adresse prise.

use std::collections::BTreeMap;
use std::net::SocketAddr;
use std::process::ExitCode;
use std::time::{Duration, Instant};

use core_sim::planet::{grid::unroll, DEPTH_MM, WIDTH_MM};
use protocol::party::{BodyPlace, PartyBody, PartyWorld};
use server::follow::{Followers, Shown};
use server::party::{world_stamp, PartyEvent, PartyHost, PartyLimits, PartySetup, Profile};
use server::Pacer;
use transport::udp::UdpTransport;

const DEFAULT_SECONDS: u64 = 60;
/// Version des espèces du jeu : lue dans `creature_mesh`, jamais recopiée.
const SPECIES: u32 = creature_mesh::species::SPECIES_VERSION;
const FRAMES: u32 = 60;

/// Un ami, tel que l'hôte l'a vu marcher.
#[derive(Default)]
struct Walk {
    places: u32,
    /// Dernière place reçue, et la plus longue attente entre deux, en ms : gels des deux jeux et
    /// pertes compris.
    heard: Option<Duration>,
    longest_gap: u128,
    frames: u32,
    /// Fois où une place aurait pu arriver : une image, 50 ms au moins après la précédente.
    slots: u32,
    next_slot: Duration,
    last: Option<(Duration, Shown)>,
    /// Entre deux images, hors réapparition : vitesse la plus haute, en mm/s, et attente la plus
    /// longue, en ms. Une longue attente dit une machine chargée, pas un mouvement saccadé.
    fastest: u128,
    slowest_frame: u128,
}

impl Walk {
    fn hear(&mut self, now: Duration) {
        self.places += 1;
        if let Some(before) = self.heard.replace(now) {
            self.longest_gap = self.longest_gap.max((now - before).as_millis());
        }
    }

    fn see(&mut self, now: Duration, shown: Shown) {
        self.frames += 1;
        if now >= self.next_slot {
            self.slots += 1;
            self.next_slot = now + Duration::from_millis(50);
        }
        // Deux images collées après un retard : le millimètre d'arrondi y ferait une vitesse absurde.
        let glued = |(before, _): &(Duration, Shown)| now - *before < Duration::from_millis(5);
        if self.last.as_ref().is_some_and(glued) {
            return;
        }
        if let Some((before, last)) = self.last.replace((now, shown)) {
            let wait = (now - before).as_micros().max(1);
            self.slowest_frame = self.slowest_frame.max(wait / 1_000);
            if last.leaps == shown.leaps {
                let (a, b) = (last.place, shown.place);
                let east = unroll(i64::from(a.x) - i64::from(b.x)) as f64;
                let stride = east.hypot(f64::from(a.y - b.y));
                self.fastest = self.fastest.max(stride as u128 * 1_000_000 / wait);
            }
        }
    }
}

fn arguments() -> Option<(SocketAddr, u64, u32)> {
    let mut args = std::env::args().skip(1);
    let address = args.next()?.parse().ok()?;
    let seconds = args
        .next()
        .map_or(Some(DEFAULT_SECONDS), |s| s.parse().ok());
    let species = args.next().map_or(Some(SPECIES), |s| s.parse().ok());
    Some((address, seconds?, species?))
}

fn open(address: SocketAddr, species: u32) -> Result<PartyHost<UdpTransport>, String> {
    let transport = UdpTransport::server(address, None).map_err(|e| e.to_string())?;
    let recipe = creature_core::random_recipe(1, creature_core::Profile::Plausible);
    let body = PartyBody {
        recipe: creature_core::encode(&recipe),
        ..PartyBody::default()
    };
    let setup = PartySetup {
        stamp: world_stamp(species),
        world: PartyWorld {
            seed: 2026,
            site: 1,
        },
        founder: body.clone(),
        limits: PartyLimits::default(),
    };
    let me = Profile {
        name: "Host".into(),
        identity: 1,
    };
    let mut host = PartyHost::new(transport, &me, setup).map_err(|e| e.to_string())?;
    host.set_body(&body).map_err(|e| e.to_string())?;
    Ok(host)
}

fn main() -> ExitCode {
    let Some((address, seconds, species)) = arguments() else {
        eprintln!("usage: party_host <address:port> [seconds] [species version]");
        return ExitCode::from(2);
    };
    let opened = open(address, species).and_then(|host| {
        let local = host.transport().local_addr().map_err(|e| e.to_string())?;
        Ok((host, local))
    });
    let (mut host, local) = match opened {
        Ok(opened) => opened,
        Err(error) => {
            eprintln!("cannot host on {address}: {error}");
            return ExitCode::from(2);
        }
    };
    println!("LISTENING {local}");

    let place = BodyPlace {
        x: WIDTH_MM / 2,
        y: DEPTH_MM / 2,
        ..BodyPlace::default()
    };
    let mut friends = Followers::default();
    let mut walks: BTreeMap<u32, Walk> = BTreeMap::new();
    let start = Instant::now();
    let mut pacer = Pacer::new(FRAMES);
    while start.elapsed().as_secs() < seconds {
        let now = start.elapsed();
        host.set_place(place);
        host.update(now);
        for event in host.take_events() {
            friends.heed(&event, now);
            match event {
                PartyEvent::Joined(member) => {
                    println!("JOINED player={} name={}", member.player, member.name);
                }
                PartyEvent::Body { player, body } => {
                    println!("BODY player={player} bytes={}", body.recipe.len());
                }
                PartyEvent::Place { player, .. } => walks.entry(player).or_default().hear(now),
                PartyEvent::Reappeared { player, report } => {
                    walks.entry(player).or_default().hear(now);
                    let BodyPlace { x, y, .. } = report.place;
                    println!("REAPPEARED player={player} at={x},{y}");
                }
                PartyEvent::Left { player, reason } => {
                    let walk = walks.remove(&player).unwrap_or_default();
                    println!(
                        "WALKED player={player} places={} frames={} leaps={} fastest_mm_s={} \
                         slowest_frame_ms={} longest_gap_ms={} slots={}",
                        walk.places,
                        walk.frames,
                        walk.last.map_or(0, |(_, shown)| shown.leaps),
                        walk.fastest,
                        walk.slowest_frame,
                        walk.longest_gap,
                        walk.slots
                    );
                    let stats = host.stats();
                    println!(
                        "STATS jumped={} absurd={} rejected={}",
                        stats.jumped_places, stats.absurd_places, stats.rejected_messages
                    );
                    println!("LEFT player={player} reason={reason:?}");
                }
                _ => {}
            }
        }
        for (player, shown) in friends.show(now) {
            walks.entry(player).or_default().see(now, shown);
        }
        pacer.wait();
    }
    host.end();
    println!("STOPPED");
    ExitCode::SUCCESS
}
