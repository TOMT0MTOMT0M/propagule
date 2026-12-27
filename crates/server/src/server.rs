use std::collections::hash_map::RandomState;
use std::collections::{BTreeMap, VecDeque};
use std::hash::{BuildHasher, Hasher};

use core_sim::{rules, Action, PlayerId, SimEvent, Vec2, World, TICK_HZ, UNITS_PER_UM};
use creature_core::cell;
use protocol::{
    ClientMessage, Command, DecodeError, Draft, Event, Refusal, RejectReason, SelfState,
    ServerMessage, SnapshotEncoder, Welcome, FULL, MAX_EVENTS_PER_PACKET, PREY, WIRE_UNITS_PER_UM,
};
use transport::{PeerId, Transport};

use crate::{interest_radius, observe};

/// Messages lus par pas, tous clients confondus.
const MAX_MESSAGES_PER_TICK: usize = 1024;
/// Messages traités par pas et par client.
const MAX_PACKETS_PER_CLIENT: u32 = 8;
/// Commandes admises d'un coup ; ensuite une par pas.
const COMMAND_BURST: u32 = 15;
/// Événements gardés pour un client qui n'acquitte pas.
const MAX_QUEUED_EVENTS: usize = 256;
/// Événements de lien gardés si le jeu ne les lit pas.
const MAX_LINK_EVENTS: usize = 256;
/// Les refus, que n'importe quel inconnu provoque, n'occupent pas plus que cette part.
const MAX_QUEUED_REFUSALS: usize = MAX_LINK_EVENTS / 2;
/// Silence toléré, en pas.
const TIMEOUT: u32 = 10 * TICK_HZ;
/// Délai pour prouver, par un premier `Input`, qu'on a reçu le `Welcome`.
const CONFIRM_TIMEOUT: u32 = 3 * TICK_HZ;

#[derive(Clone, Debug)]
pub struct ServerConfig {
    pub max_clients: u8,
    /// Un instantané par client tous les `snapshot_every` pas (2 = 15 Hz).
    pub snapshot_every: u8,
    /// Rayon de la zone d'intérêt, en rayons de la cellule du joueur à son palier.
    pub interest_radii: i32,
    /// Plafond d'entités par zone ; borne la taille d'un instantané complet.
    pub max_visible: usize,
}

impl Default for ServerConfig {
    fn default() -> Self {
        Self {
            max_clients: 12,
            snapshot_every: 2,
            interest_radii: 12,
            max_visible: 2048,
        }
    }
}

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct ServerStats {
    /// Messages illisibles, au mauvais jeton ou venant d'un inconnu.
    pub rejected_messages: u64,
    /// Messages jetés par la limite de débit.
    pub throttled_messages: u64,
    pub accepted_commands: u64,
    pub rejected_commands: u64,
    pub timeouts: u64,
}

/// Ce qui arrive au lien, vu de l'hôte.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum ServerLink {
    Joined {
        player: PlayerId,
        peer: PeerId,
    },
    /// Parti de lui-même.
    Left {
        player: PlayerId,
        peer: PeerId,
    },
    /// Muet trop longtemps.
    Lost {
        player: PlayerId,
        peer: PeerId,
    },
    /// Peut se répéter pour un même invité, qui redemande tant que le refus n'est pas arrivé.
    Refused {
        peer: PeerId,
        reason: Refusal,
    },
}

struct Session {
    player: PlayerId,
    token: u32,
    /// Le client a répondu avec son jeton : il existe à cette adresse.
    confirmed: bool,
    last_heard: u32,
    packets_this_tick: u32,
    command_budget: u32,
    last_command: u32,
    encoder: SnapshotEncoder,
    events: VecDeque<Event>,
    /// Numéro du premier événement de `events`.
    first_event: u32,
    /// Espèces dont la recette a déjà été mise en file.
    species_told: usize,
}

impl Session {
    fn push_event(&mut self, event: Event) {
        if self.events.len() == MAX_QUEUED_EVENTS {
            self.events.pop_front();
            self.first_event += 1;
        }
        self.events.push_back(event);
    }

    fn acknowledge_events(&mut self, last: u32) {
        while self.first_event <= last && self.events.pop_front().is_some() {
            self.first_event += 1;
        }
    }
}

pub struct Server<T: Transport> {
    world: World,
    transport: T,
    config: ServerConfig,
    sessions: BTreeMap<PeerId, Session>,
    /// Pas du serveur : avance même quand le monde est en pause.
    clock: u32,
    paused: bool,
    stats: ServerStats,
    links: VecDeque<ServerLink>,
}

impl<T: Transport> Server<T> {
    pub fn new(world: World, transport: T, config: ServerConfig) -> Self {
        assert!(config.snapshot_every > 0, "snapshot_every");
        assert!(config.max_visible <= protocol::MAX_ENTITIES / 2);
        Self {
            world,
            transport,
            config,
            sessions: BTreeMap::new(),
            clock: 0,
            paused: false,
            stats: ServerStats::default(),
            links: VecDeque::new(),
        }
    }

    pub fn world(&self) -> &World {
        &self.world
    }

    pub fn transport(&self) -> &T {
        &self.transport
    }

    pub fn stats(&self) -> ServerStats {
        self.stats
    }

    /// Ce qui est arrivé au lien depuis le dernier appel. Les plus anciens faits se perdent si
    /// personne ne les lit.
    pub fn take_link_events(&mut self) -> Vec<ServerLink> {
        self.links.drain(..).collect()
    }

    /// Ferme la partie : chaque client l'apprend tout de suite, ou par le silence de l'hôte si
    /// le message se perd. Ne produit pas d'événement de lien.
    pub fn shutdown(&mut self) {
        let peers: Vec<PeerId> = self.sessions.keys().copied().collect();
        for peer in peers {
            self.close(peer);
        }
    }

    /// Joueurs dont la session est établie.
    pub fn players(&self) -> impl Iterator<Item = (PlayerId, PeerId)> + '_ {
        let confirmed = self.sessions.iter().filter(|(_, s)| s.confirmed);
        confirmed.map(|(&peer, s)| (s.player, peer))
    }

    /// Change le palier d'un joueur sans jouer : captures et tests seulement. Aucun message
    /// réseau n'y mène.
    pub fn force_tier(&mut self, player: PlayerId, tier: u8) {
        self.world.force_tier(player, tier);
    }

    /// En pause, le monde n'avance plus mais les clients restent servis.
    pub fn set_paused(&mut self, paused: bool) {
        self.paused = paused;
    }

    /// Un pas complet : réception, simulation, envoi. À appeler `TICK_HZ` fois
    /// par seconde.
    pub fn tick(&mut self) {
        self.clock = self.clock.wrapping_add(1);
        for session in self.sessions.values_mut() {
            session.packets_this_tick = 0;
            session.command_budget = (session.command_budget + 1).min(COMMAND_BURST);
        }
        for _ in 0..MAX_MESSAGES_PER_TICK {
            let Some((peer, bytes)) = self.transport.recv() else {
                break;
            };
            self.receive(peer, &bytes);
        }
        self.drop_silent_clients();
        if !self.paused {
            self.world.step();
        }
        self.dispatch_events();
        self.send_snapshots();
    }

    fn receive(&mut self, peer: PeerId, bytes: &[u8]) {
        if let Some(session) = self.sessions.get_mut(&peer) {
            session.packets_this_tick += 1;
            if session.packets_this_tick > MAX_PACKETS_PER_CLIENT {
                self.stats.throttled_messages += 1;
                return;
            }
        }
        match ClientMessage::decode(bytes) {
            Ok(ClientMessage::Hello) => self.hello(peer),
            Ok(ClientMessage::Input {
                token,
                ack_snapshot,
                ack_event,
                first_seq,
                commands,
            }) => {
                let Some(session) = self.authenticate(peer, token) else {
                    return;
                };
                session.encoder.acknowledge(ack_snapshot);
                session.acknowledge_events(ack_event);
                self.run_commands(peer, first_seq, &commands);
            }
            Ok(ClientMessage::Bye { token }) => {
                if self.authenticate(peer, token).is_some() {
                    if let Some(player) = self.close(peer) {
                        self.note(ServerLink::Left { player, peer });
                    }
                }
            }
            Err(error) => {
                self.stats.rejected_messages += 1;
                if !self.sessions.contains_key(&peer) {
                    if matches!(error, DecodeError::WrongVersion(_)) {
                        self.refuse(peer, Refusal::WrongVersion);
                    }
                    self.transport.forget(peer);
                }
            }
        }
    }

    fn hello(&mut self, peer: PeerId) {
        if !self.sessions.contains_key(&peer) {
            let taken = |id: &PlayerId| self.sessions.values().any(|s| s.player == *id);
            let Some(player) = (1..=self.config.max_clients).find(|id| !taken(id)) else {
                self.refuse(peer, Refusal::Full);
                self.transport.forget(peer);
                return;
            };
            let session = Session {
                player,
                token: random_token(),
                confirmed: false,
                last_heard: self.clock,
                packets_this_tick: 1,
                command_budget: COMMAND_BURST,
                last_command: 0,
                encoder: SnapshotEncoder::default(),
                events: VecDeque::new(),
                first_event: 1,
                species_told: 0,
            };
            self.sessions.insert(peer, session);
        }
        let session = &self.sessions[&peer];
        let welcome = Welcome {
            token: session.token,
            player: session.player,
            tick_hz: TICK_HZ as u8,
            snapshot_every: self.config.snapshot_every,
            world_size: self.world.size() / (UNITS_PER_UM / WIRE_UNITS_PER_UM),
        };
        self.send(peer, &ServerMessage::Welcome(welcome));
    }

    /// Session de `peer` si le jeton est le bon. Le premier message valide fait
    /// entrer le joueur dans le monde.
    fn authenticate(&mut self, peer: PeerId, token: u32) -> Option<&mut Session> {
        let Some(session) = self.sessions.get_mut(&peer) else {
            // Session expirée : prévenir le client plutôt que le laisser attendre.
            self.stats.rejected_messages += 1;
            self.send(peer, &ServerMessage::Closed);
            self.transport.forget(peer);
            return None;
        };
        if session.token != token {
            self.stats.rejected_messages += 1;
            return None;
        }
        session.last_heard = self.clock;
        if !session.confirmed {
            session.confirmed = true;
            let player = session.player;
            tell_species(session, &self.world);
            self.world.join(player);
            self.broadcast(peer, Event::PlayerJoined { player });
            self.note(ServerLink::Joined { player, peer });
        }
        self.sessions.get_mut(&peer)
    }

    fn run_commands(&mut self, peer: PeerId, first_seq: u32, commands: &[Command]) {
        let Some(session) = self.sessions.get_mut(&peer) else {
            return;
        };
        let mut told_too_fast = false;
        for (seq, command) in (first_seq..).zip(commands) {
            // Déjà traitée : le client répète jusqu'à l'acquit.
            if seq <= session.last_command {
                continue;
            }
            session.last_command = seq;
            if session.command_budget == 0 {
                self.stats.rejected_commands += 1;
                if !told_too_fast {
                    told_too_fast = true;
                    let reason = RejectReason::TooFast;
                    session.push_event(Event::CommandRejected { seq, reason });
                }
                continue;
            }
            session.command_budget -= 1;
            let action = match *command {
                Command::Move { dx, dy } => Action::Move { dx, dy },
                Command::Burst { active } => Action::Burst { active },
                Command::Divide => Action::Divide,
                Command::Choose { index } => Action::Choose { index },
            };
            match self.world.apply(session.player, action) {
                Ok(()) => self.stats.accepted_commands += 1,
                Err(reason) => {
                    self.stats.rejected_commands += 1;
                    let reason = match reason {
                        core_sim::RejectReason::UnknownPlayer => RejectReason::UnknownPlayer,
                        core_sim::RejectReason::OutOfBounds => RejectReason::OutOfBounds,
                        core_sim::RejectReason::NotReady => RejectReason::NotReady,
                    };
                    session.push_event(Event::CommandRejected { seq, reason });
                }
            }
        }
    }

    fn drop_silent_clients(&mut self) {
        let silent: Vec<PeerId> = self
            .sessions
            .iter()
            .filter(|(_, s)| {
                let limit = if s.confirmed {
                    TIMEOUT
                } else {
                    CONFIRM_TIMEOUT
                };
                self.clock.wrapping_sub(s.last_heard) > limit
            })
            .map(|(&peer, _)| peer)
            .collect();
        for peer in silent {
            self.stats.timeouts += 1;
            if let Some(player) = self.close(peer) {
                self.note(ServerLink::Lost { player, peer });
            }
        }
    }

    /// Rend le joueur qui quitte le monde, s'il y était entré.
    fn close(&mut self, peer: PeerId) -> Option<PlayerId> {
        let session = self.sessions.remove(&peer)?;
        self.send(peer, &ServerMessage::Closed);
        self.transport.forget(peer);
        if session.confirmed {
            let player = session.player;
            self.world.leave(player);
            self.broadcast(peer, Event::PlayerLeft { player });
        }
        session.confirmed.then_some(session.player)
    }

    fn refuse(&mut self, peer: PeerId, reason: Refusal) {
        self.send(peer, &ServerMessage::Refused(reason));
        if self.links.len() < MAX_QUEUED_REFUSALS {
            self.note(ServerLink::Refused { peer, reason });
        }
    }

    fn note(&mut self, event: ServerLink) {
        if self.links.len() == MAX_LINK_EVENTS {
            self.links.pop_front();
        }
        self.links.push_back(event);
    }

    fn broadcast(&mut self, except: PeerId, event: Event) {
        for (&peer, session) in &mut self.sessions {
            if peer != except && session.confirmed {
                session.push_event(event.clone());
            }
        }
    }

    fn dispatch_events(&mut self) {
        // Avant les faits du pas : une forme nouvelle est connue avant d'être vue.
        for session in self.sessions.values_mut().filter(|s| s.confirmed) {
            tell_species(session, &self.world);
        }
        for event in self.world.drain_events() {
            let (player, event) = translate(event);
            if let Some(s) = self.sessions.values_mut().find(|s| s.player == player) {
                s.push_event(event);
            }
        }
    }

    fn send_snapshots(&mut self) {
        let every = u32::from(self.config.snapshot_every);
        for (&peer, session) in &mut self.sessions {
            // Décalage par joueur : les envois se répartissent entre les pas.
            let phase = self.clock.wrapping_add(u32::from(session.player));
            if !session.confirmed || !phase.is_multiple_of(every) {
                continue;
            }
            let view = observe(
                &self.world,
                session.player,
                interest_radius(&self.world, session.player, self.config.interest_radii),
                self.config.max_visible,
            );
            let cell = self
                .world
                .player(session.player)
                .and_then(|p| self.world.cell(p.cell));
            let mut me = SelfState {
                last_command: session.last_command,
                ..SelfState::default()
            };
            if let Some(p) = self.world.player(session.player) {
                me.streak = p.streak;
                me.lineage_tier = p.lineage_tier;
                me.drafts_open = p.drafts.len() as u8;
                me.drafts_ready = self.world.drafts_ready(p.id);
            }
            if let Some(c) = cell {
                me.cell = c.id;
                me.energy = c.energy.max(0) as u32;
                me.energy_max = self.world.energy_capacity(c).max(0) as u32;
                me.progress = gauge(c.growth, rules::growth_needed(c.tier));
                me.gut = gauge(c.gut, self.world.gut_capacity(c));
                (me.shield, me.burst, me.recharge) = (c.shield, c.burst, c.recharge);
            }
            let events = session.events.iter().take(MAX_EVENTS_PER_PACKET);
            let events = events.cloned().collect();
            let snapshot = session
                .encoder
                .encode(view, me, session.first_event, events);
            let bytes = ServerMessage::Snapshot(snapshot).encode();
            // Un envoi manqué vaut une perte : le prochain delta la couvre.
            let _ = self.transport.send(peer, &bytes);
        }
    }

    fn send(&mut self, peer: PeerId, message: &ServerMessage) {
        let _ = self.transport.send(peer, &message.encode());
    }
}

/// Met en file les recettes que ce client ne connaît pas encore, une seule fois chacune : les
/// vues ne citent ensuite que le numéro d'espèce.
fn tell_species(session: &mut Session, world: &World) {
    let species = world.species();
    for (number, s) in species.iter().enumerate().skip(session.species_told) {
        session.push_event(Event::Species {
            species: number as u8,
            recipe: cell::encode(&s.recipe),
        });
    }
    session.species_told = species.len();
}

fn gauge(value: i32, full: i32) -> u16 {
    let share = i64::from(value) * i64::from(FULL) / i64::from(full.max(1));
    share.clamp(0, FULL.into()) as u16
}

/// Du fait de la simulation au message, avec son destinataire.
fn translate(event: SimEvent) -> (PlayerId, Event) {
    let point = |pos: Vec2| {
        let shrink = UNITS_PER_UM / WIRE_UNITS_PER_UM;
        (pos.x.div_euclid(shrink), pos.y.div_euclid(shrink))
    };
    let amount = |v: i32| v.max(0) as u32;
    match event {
        SimEvent::Spawned {
            player,
            cell,
            sister,
            pos,
        } => {
            let pos = point(pos);
            (player, Event::Spawned { cell, sister, pos })
        }
        SimEvent::Ate {
            player,
            target,
            food,
            value,
            gained,
            streak,
            pos,
        } => {
            let ate = Event::Ate {
                target,
                kind: food.unwrap_or(PREY),
                value: amount(value),
                gained: amount(gained),
                streak,
                pos: point(pos),
            };
            (player, ate)
        }
        SimEvent::TierUp { player, tier, pos } => {
            let pos = point(pos);
            (player, Event::TierUp { tier, pos })
        }
        SimEvent::Touched {
            player,
            hunter,
            by,
            pos,
        } => {
            let pos = point(pos);
            (player, Event::Touched { hunter, by, pos })
        }
        SimEvent::Grazed {
            player,
            hunter,
            gained,
            pos,
        } => {
            let grazed = Event::Grazed {
                hunter,
                gained: amount(gained),
                pos: point(pos),
            };
            (player, grazed)
        }
        SimEvent::Died {
            player,
            hunter,
            by,
            lost,
            pos,
        } => {
            let died = Event::Died {
                hunter,
                by,
                lost,
                pos: point(pos),
            };
            (player, died)
        }
        SimEvent::Divided {
            player,
            sister,
            tier,
            pos,
        } => {
            let pos = point(pos);
            (player, Event::Divided { sister, tier, pos })
        }
        SimEvent::Offered { player, drafts } => {
            let drafts = drafts.iter().map(|d| Draft {
                kind: d.kind as u8,
                recipe: cell::encode(&d.recipe),
            });
            let drafts = drafts.collect();
            (player, Event::Offered { drafts })
        }
        SimEvent::Drafted { player, kind } => (player, Event::Drafted { kind: kind as u8 }),
    }
}

/// Jeton imprévisible pour qui ne voit pas le trafic. Pas une primitive
/// cryptographique : suffisant contre l'usurpation d'adresse à l'aveugle.
fn random_token() -> u32 {
    RandomState::new().build_hasher().finish() as u32
}
