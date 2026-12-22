//! Banc commun aux tests et à l'exemple `load_bots` : fait tourner un serveur et
//! des robots, et compare chaque vue reconstruite à la vérité du serveur.

// Compilé deux fois ; ni les tests ni l'exemple n'utilisent tout.
#![allow(dead_code)]

use std::collections::BTreeMap;
use std::net::Ipv4Addr;
use std::time::{Duration, Instant};

use core_sim::{rules, World, WorldConfig, TICK_HZ, UNITS_PER_UM};
use protocol::{EntityKind, EntityState, Identity, View};
use server::{Bot, ClientState, Pacer, Server, ServerConfig};
use transport::udp::{LinkConditions, UdpTransport};
use transport::Transport;

/// IPv4 (20) + UDP (8).
const IP_UDP_HEADER: u64 = 28;

/// Zone d'un joueur relue directement dans le monde, sans passer par
/// `server::observe` : une erreur de filtrage ne peut pas se masquer elle-même.
/// `radii` : `ServerConfig::interest_radii`.
pub fn truth(world: &World, player: u8, radii: i32) -> View {
    let me = world.player(player).expect("player in world");
    let center = me.last_pos;
    let radius = 40 * UNITS_PER_UM + radii * rules::tier_radius(me.tier);
    let inside = |x: i32, y: i32| {
        let (dx, dy) = (i64::from(x - center.x), i64::from(y - center.y));
        dx * dx + dy * dy <= i64::from(radius).pow(2)
    };
    // 1 024 unités par micromètre dans la simulation, 16 dans le protocole.
    let shrink = |v: i32| v >> 6;
    let round = |v: i32| (v + 32) >> 6;
    let mut all = BTreeMap::new();
    for c in world.cells() {
        if inside(c.body.pos.x, c.body.pos.y) {
            let state = EntityState {
                id: c.id,
                identity: Identity {
                    kind: EntityKind::Cell,
                    owner: c.owner.unwrap_or(0),
                    species: c.species,
                },
                x: shrink(c.body.pos.x),
                y: shrink(c.body.pos.y),
                vx: round(c.body.vel.x),
                vy: round(c.body.vel.y),
                heading: (c.body.heading >> 22) as u16,
                tier: c.tier,
                radius: shrink(c.body.radius) as u16,
            };
            all.insert(c.id, state);
        }
    }
    for f in world.food() {
        if inside(f.pos.x, f.pos.y) {
            let state = EntityState {
                x: shrink(f.pos.x),
                y: shrink(f.pos.y),
                ..EntityState::blank(f.id, Identity::food(f.kind))
            };
            all.insert(f.id, state);
        }
    }
    View {
        tick: world.tick(),
        entities: all.into_values().collect(),
    }
}

pub struct Rig<S: Transport, C: Transport> {
    pub server: Server<S>,
    pub bots: Vec<Bot<C>>,
    radii: i32,
    /// Empreinte de la zone de chaque joueur à chaque pas.
    history: BTreeMap<(u8, u32), u64>,
    /// Vues comparées, et parmi elles les différentes.
    pub checked: u64,
    pub mismatches: u64,
    /// Retard maximal d'une vue sur le serveur, en pas, et le minimal.
    pub lag: (u32, u32),
    pub visible_max: usize,
    pub step_times: Vec<Duration>,
    /// Octets sur le fil par joueur, cumulés à chaque pas.
    down: BTreeMap<u8, Vec<u64>>,
}

impl<S: Transport, C: Transport> Rig<S, C> {
    pub fn new(server: Server<S>, bots: Vec<Bot<C>>, radii: i32) -> Self {
        Self {
            server,
            bots,
            radii,
            history: BTreeMap::new(),
            checked: 0,
            mismatches: 0,
            lag: (u32::MAX, 0),
            visible_max: 0,
            step_times: Vec::new(),
            down: BTreeMap::new(),
        }
    }

    pub fn frame(&mut self) {
        let before = self.server.world().tick();
        let start = Instant::now();
        self.server.tick();
        self.step_times.push(start.elapsed());

        let now = self.server.world().tick();
        let players: Vec<_> = self.server.players().collect();
        for (player, peer) in players {
            let hash = truth(self.server.world(), player, self.radii).hash();
            self.history.insert((player, now), hash);
            let link = self.server.transport().stats(peer);
            let wire = link.sent_bytes + IP_UDP_HEADER * link.sent_datagrams;
            self.down.entry(player).or_default().push(wire);
        }
        // En pause, le retard retombe à zéro : ne le mesurer qu'en jeu.
        let running = now != before;
        for bot in &mut self.bots {
            let player = match bot.client.state() {
                ClientState::Connected(w) => w.player,
                _ => 0,
            };
            bot.update(|view| {
                self.checked += 1;
                let same = self.history.get(&(player, view.tick)) == Some(&view.hash());
                self.mismatches += u64::from(!same);
                if running {
                    let lag = now - view.tick;
                    self.lag = (self.lag.0.min(lag), self.lag.1.max(lag));
                }
                self.visible_max = self.visible_max.max(view.entities.len());
            });
        }
    }

    /// Chaque robot a exactement la vue actuelle du serveur.
    pub fn converged(&self) -> bool {
        self.bots.iter().all(|bot| {
            let ClientState::Connected(welcome) = bot.client.state() else {
                return false;
            };
            let truth = truth(self.server.world(), welcome.player, self.radii);
            bot.client.view().map(View::hash) == Some(truth.hash())
        })
    }

    pub fn assert_clean(&self) {
        assert!(self.checked > 0, "no snapshot was ever applied");
        assert_eq!(self.mismatches, 0, "of {} views", self.checked);
        for bot in &self.bots {
            assert!(matches!(bot.client.state(), ClientState::Connected(_)));
            assert_eq!(bot.client.invalid_messages(), 0);
        }
        assert_eq!(self.server.stats().rejected_messages, 0);
        assert_eq!(self.server.stats().timeouts, 0);
    }

    /// Débit descendant sur le fil, en octets/s : moyenne de tous les clients,
    /// puis pire seconde glissante du pire client (entrée en jeu comprise).
    pub fn downstream(&self) -> (u64, u64) {
        let second = TICK_HZ as usize;
        let (mut total, mut frames, mut worst) = (0, 0, 0);
        for samples in self.down.values() {
            total += samples.last().copied().unwrap_or(0);
            frames += samples.len() as u64;
            for (i, &end) in samples.iter().enumerate() {
                let start = if i < second { 0 } else { samples[i - second] };
                worst = worst.max(end - start);
            }
        }
        (total * u64::from(TICK_HZ) / frames.max(1), worst)
    }

    /// Médiane, 99e centile et maximum du temps de pas du serveur.
    pub fn step_summary(&self) -> [Duration; 3] {
        let mut times = self.step_times.clone();
        times.sort_unstable();
        let at = |pct: usize| times[(times.len() - 1) * pct / 100];
        [at(50), at(99), at(100)]
    }
}

pub type UdpRig = Rig<UdpTransport, UdpTransport>;

/// Un serveur et `count` robots sur de vraies sockets UDP locales.
pub fn udp_rig(count: usize, config: WorldConfig, link: Option<LinkConditions>) -> UdpRig {
    let reseed = |n: u64| {
        link.map(|l| LinkConditions {
            seed: l.seed + n,
            ..l
        })
    };
    let bind = (Ipv4Addr::LOCALHOST, 0).into();
    let transport = UdpTransport::server(bind, reseed(0)).expect("bind server");
    let addr = transport.local_addr().expect("server address");
    let bots = (1..=count as u64)
        .map(|n| Bot::new(UdpTransport::client(addr, reseed(n)).expect("bind bot"), n))
        .collect();
    let settings = ServerConfig::default();
    let radii = settings.interest_radii;
    Rig::new(
        Server::new(World::new(2026, config), transport, settings),
        bots,
        radii,
    )
}

/// Joue `seconds` en temps réel, fige le monde, puis attend au plus 15 s que tous
/// les clients aient l'état final. Rend le temps de convergence.
/// Le délai est large exprès : le test tourne en temps réel sur de vraies prises UDP, et une
/// machine chargée (compilations, fenêtres Godot) le faisait échouer à 5 s.
pub fn play_then_settle(rig: &mut UdpRig, seconds: u32) -> Option<Duration> {
    let mut pacer = Pacer::new(TICK_HZ);
    for _ in 0..seconds * TICK_HZ {
        rig.frame();
        pacer.wait();
    }
    rig.server.set_paused(true);
    let start = Instant::now();
    while !rig.converged() {
        if start.elapsed() > Duration::from_secs(15) {
            return None;
        }
        rig.frame();
        pacer.wait();
    }
    Some(start.elapsed())
}
