use crate::view::{EntityDelta, MAX_ENTITIES};
use crate::wire::{DecodeError, Reader, Writer};
use crate::{MAX_CLIENT_MESSAGE, MAX_SERVER_MESSAGE, PROTOCOL_VERSION};

pub const MAX_COMMANDS_PER_PACKET: usize = 32;
pub const MAX_EVENTS_PER_PACKET: usize = 32;
/// Taille maximale d'une recette d'espèce. Son contenu est opaque pour le protocole.
pub const MAX_RECIPE_BYTES: usize = 256;

/// Ébauches proposées au plus à une division.
pub const MAX_DRAFTS: usize = 4;
/// `Event::Ate::kind` d'une cellule avalée ; en dessous, une sorte de nourriture.
pub const PREY: u8 = u8::MAX;
/// Valeur des jauges pleines de `SelfState`.
pub const FULL: u16 = 10_000;

/// Intention d'un joueur. Jamais un résultat : le serveur tranche.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Command {
    /// Direction voulue, chaque axe dans -127..=127.
    Move { dx: i8, dy: i8 },
    /// Effort tenu ou relâché.
    Burst { active: bool },
    /// Se diviser.
    Divide,
    /// Garder l'ébauche de ce rang dans la dernière `Event::Offered`.
    Choose { index: u8 },
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum RejectReason {
    UnknownPlayer,
    OutOfBounds,
    TooFast,
    /// Division impossible, ou pas d'ébauche à choisir.
    NotReady,
}

/// Variante du corps proposée à la division.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Draft {
    /// Type de l'organite ajouté ou agrandi, comme dans une recette.
    pub kind: u8,
    pub recipe: Vec<u8>,
}

/// Fait ponctuel, livré une fois et dans l'ordre (renvoyé jusqu'à l'acquit). `pos` : où il a
/// lieu, en unités du protocole.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum Event {
    /// `sister` : le joueur reprend une sœur vivante.
    Spawned {
        cell: u32,
        sister: bool,
        pos: (i32, i32),
    },
    Ate {
        target: u32,
        /// Sorte de nourriture, ou [`PREY`].
        kind: u8,
        /// Matière de la bouchée, et ce que la panse en a gardé.
        value: u32,
        gained: u32,
        /// Rang dans la série, à partir de 1.
        streak: u32,
        pos: (i32, i32),
    },
    TierUp {
        tier: u8,
        pos: (i32, i32),
    },
    /// Un prédateur a touché la membrane du joueur.
    Touched {
        hunter: u32,
        by: u8,
        pos: (i32, i32),
    },
    /// Prédateur frôlé et évité. `gained` : énergie rendue.
    Grazed {
        hunter: u32,
        gained: u32,
        pos: (i32, i32),
    },
    /// Mangé par la cellule `hunter`, de l'espèce `by`. `lost` : paliers non transmis.
    Died {
        hunter: u32,
        by: u8,
        lost: u8,
        pos: (i32, i32),
    },
    Divided {
        sister: u32,
        tier: u8,
        pos: (i32, i32),
    },
    /// Au plus [`MAX_DRAFTS`].
    Offered {
        drafts: Vec<Draft>,
    },
    /// Ébauche gardée : type de l'organite.
    Drafted {
        kind: u8,
    },
    /// Recette d'une espèce, envoyée à l'entrée en jeu, ou quand une ébauche la crée.
    Species {
        species: u8,
        recipe: Vec<u8>,
    },
    PlayerJoined {
        player: u8,
    },
    PlayerLeft {
        player: u8,
    },
    CommandRejected {
        seq: u32,
        reason: RejectReason,
    },
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum ClientMessage {
    /// Demande d'entrée, répétée jusqu'au `Welcome`.
    Hello,
    Input {
        /// Jeton reçu dans `Welcome`.
        token: u32,
        /// Dernier instantané appliqué, 0 pour demander un instantané complet.
        ack_snapshot: u32,
        /// Dernier événement reçu.
        ack_event: u32,
        /// Numéro de la première commande ; les suivantes se suivent.
        first_seq: u32,
        /// Toutes les commandes non acquittées : la perte d'un paquet est
        /// couverte par le suivant.
        commands: Vec<Command>,
    },
    Bye {
        token: u32,
    },
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Refusal {
    Full,
    WrongVersion,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Welcome {
    pub token: u32,
    pub player: u8,
    pub tick_hz: u8,
    /// Un instantané tous les `snapshot_every` pas.
    pub snapshot_every: u8,
    /// Côté du monde, en unités du protocole.
    pub world_size: i32,
}

/// État exact du joueur destinataire.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct SelfState {
    /// 0 si le joueur attend sa réapparition.
    pub cell: u32,
    pub energy: u32,
    pub energy_max: u32,
    /// Dernière commande traitée : base de la future prédiction locale.
    pub last_command: u32,
    /// Matière digérée vers le palier suivant, de 0 à [`FULL`].
    pub progress: u16,
    /// Remplissage de la panse, de 0 à [`FULL`].
    pub gut: u16,
    /// Bouchées enchaînées.
    pub streak: u32,
    /// Pas restants : répit de naissance, effort en cours, attente avant le prochain effort.
    pub shield: u32,
    pub burst: u32,
    pub recharge: u32,
    /// Palier mis à l'abri.
    pub lineage_tier: u8,
    /// Ébauches que donnerait une division maintenant ; 0 si elle est impossible.
    pub drafts_ready: u8,
    /// Ébauches qui attendent un choix.
    pub drafts_open: u8,
}

impl SelfState {
    fn write(&self, w: &mut Writer) {
        for v in [
            self.cell,
            self.energy,
            self.energy_max,
            self.last_command,
            self.progress.into(),
            self.gut.into(),
            self.streak,
            self.shield,
            self.burst,
            self.recharge,
        ] {
            w.var(v);
        }
        for v in [self.lineage_tier, self.drafts_ready, self.drafts_open] {
            w.u8(v);
        }
    }

    fn read(r: &mut Reader) -> Result<Self, DecodeError> {
        let gauge = |r: &mut Reader| match r.var()? {
            v if v <= u32::from(FULL) => Ok(v as u16),
            _ => Err(DecodeError::Invalid("gauge")),
        };
        Ok(Self {
            cell: r.var()?,
            energy: r.var()?,
            energy_max: r.var()?,
            last_command: r.var()?,
            progress: gauge(r)?,
            gut: gauge(r)?,
            streak: r.var()?,
            shield: r.var()?,
            burst: r.var()?,
            recharge: r.var()?,
            lineage_tier: r.u8()?,
            drafts_ready: r.u8()?,
            drafts_open: r.u8()?,
        })
    }
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Snapshot {
    /// Commence à 1.
    pub seq: u32,
    pub tick: u32,
    /// Instantané de référence ; `None` = complet.
    pub baseline: Option<u32>,
    pub me: SelfState,
    /// Empreinte de la vue reconstruite attendue.
    pub checksum: u32,
    /// Identifiants strictement croissants.
    pub removed: Vec<u32>,
    /// Identifiants strictement croissants.
    pub changed: Vec<EntityDelta>,
    /// Numéro du premier événement ; les suivants se suivent.
    pub first_event: u32,
    pub events: Vec<Event>,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum ServerMessage {
    Welcome(Welcome),
    Refused(Refusal),
    Snapshot(Snapshot),
    /// Le serveur a fermé la session.
    Closed,
}

fn header(kind: u8) -> Writer {
    let mut w = Writer::default();
    w.u8(PROTOCOL_VERSION);
    w.u8(kind);
    w
}

fn open(bytes: &[u8], max: usize) -> Result<(u8, Reader<'_>), DecodeError> {
    if bytes.len() > max {
        return Err(DecodeError::TooLarge);
    }
    let mut r = Reader::new(bytes);
    let version = r.u8()?;
    if version != PROTOCOL_VERSION {
        return Err(DecodeError::WrongVersion(version));
    }
    Ok((r.u8()?, r))
}

impl ClientMessage {
    pub fn encode(&self) -> Vec<u8> {
        match self {
            Self::Hello => header(0).bytes,
            Self::Input {
                token,
                ack_snapshot,
                ack_event,
                first_seq,
                commands,
            } => {
                debug_assert!(commands.len() <= MAX_COMMANDS_PER_PACKET);
                let mut w = header(1);
                w.u32_fixed(*token);
                w.var(*ack_snapshot);
                w.var(*ack_event);
                w.var(*first_seq);
                w.var(commands.len() as u32);
                for command in commands {
                    match *command {
                        Command::Move { dx, dy } => {
                            w.u8(0);
                            w.u8(dx as u8);
                            w.u8(dy as u8);
                        }
                        Command::Burst { active } => {
                            w.u8(1);
                            w.u8(active.into());
                        }
                        Command::Divide => w.u8(2),
                        Command::Choose { index } => {
                            w.u8(3);
                            w.u8(index);
                        }
                    }
                }
                w.bytes
            }
            Self::Bye { token } => {
                let mut w = header(2);
                w.u32_fixed(*token);
                w.bytes
            }
        }
    }

    pub fn decode(bytes: &[u8]) -> Result<Self, DecodeError> {
        let (kind, mut r) = open(bytes, MAX_CLIENT_MESSAGE)?;
        let message = match kind {
            0 => Self::Hello,
            1 => {
                let token = r.u32_fixed()?;
                let ack_snapshot = r.var()?;
                let ack_event = r.var()?;
                let first_seq = r.var()?;
                let count = r.count(MAX_COMMANDS_PER_PACKET, 1)?;
                if first_seq == 0 || first_seq.checked_add(count as u32).is_none() {
                    return Err(DecodeError::Invalid("command sequence"));
                }
                let mut commands = Vec::with_capacity(count);
                for _ in 0..count {
                    commands.push(match r.u8()? {
                        0 => Command::Move {
                            dx: r.u8()? as i8,
                            dy: r.u8()? as i8,
                        },
                        1 => Command::Burst { active: r.flag()? },
                        2 => Command::Divide,
                        3 => Command::Choose { index: r.u8()? },
                        _ => return Err(DecodeError::Invalid("command")),
                    });
                }
                Self::Input {
                    token,
                    ack_snapshot,
                    ack_event,
                    first_seq,
                    commands,
                }
            }
            2 => Self::Bye {
                token: r.u32_fixed()?,
            },
            _ => return Err(DecodeError::Invalid("message type")),
        };
        r.finish()?;
        Ok(message)
    }
}

impl Event {
    fn write(&self, w: &mut Writer) {
        match *self {
            Self::Spawned { cell, sister, pos } => {
                w.u8(0);
                w.var(cell);
                w.u8(sister.into());
                w.point(pos);
            }
            Self::Ate {
                target,
                kind,
                value,
                gained,
                streak,
                pos,
            } => {
                w.u8(1);
                w.var(target);
                w.u8(kind);
                w.var(value);
                w.var(gained);
                w.var(streak);
                w.point(pos);
            }
            Self::Died {
                hunter,
                by,
                lost,
                pos,
            } => {
                w.u8(2);
                w.var(hunter);
                w.u8(by);
                w.u8(lost);
                w.point(pos);
            }
            Self::TierUp { tier, pos } => {
                w.u8(7);
                w.u8(tier);
                w.point(pos);
            }
            Self::Touched { hunter, by, pos } => {
                w.u8(8);
                w.var(hunter);
                w.u8(by);
                w.point(pos);
            }
            Self::Grazed {
                hunter,
                gained,
                pos,
            } => {
                w.u8(9);
                w.var(hunter);
                w.var(gained);
                w.point(pos);
            }
            Self::Divided { sister, tier, pos } => {
                w.u8(10);
                w.var(sister);
                w.u8(tier);
                w.point(pos);
            }
            Self::Offered { ref drafts } => {
                debug_assert!(drafts.len() <= MAX_DRAFTS);
                w.u8(11);
                w.var(drafts.len() as u32);
                for d in drafts {
                    w.u8(d.kind);
                    w.var(d.recipe.len() as u32);
                    w.bytes.extend_from_slice(&d.recipe);
                }
            }
            Self::Drafted { kind } => {
                w.u8(12);
                w.u8(kind);
            }
            Self::PlayerJoined { player } => {
                w.u8(3);
                w.u8(player);
            }
            Self::PlayerLeft { player } => {
                w.u8(4);
                w.u8(player);
            }
            Self::CommandRejected { seq, reason } => {
                w.u8(5);
                w.var(seq);
                w.u8(reason as u8);
            }
            Self::Species {
                species,
                ref recipe,
            } => {
                debug_assert!(recipe.len() <= MAX_RECIPE_BYTES);
                w.u8(6);
                w.u8(species);
                w.var(recipe.len() as u32);
                w.bytes.extend_from_slice(recipe);
            }
        }
    }

    fn read(r: &mut Reader) -> Result<Self, DecodeError> {
        Ok(match r.u8()? {
            0 => Self::Spawned {
                cell: r.var()?,
                sister: r.flag()?,
                pos: r.point()?,
            },
            1 => Self::Ate {
                target: r.var()?,
                kind: r.u8()?,
                value: r.var()?,
                gained: r.var()?,
                streak: r.var()?,
                pos: r.point()?,
            },
            2 => Self::Died {
                hunter: r.var()?,
                by: r.u8()?,
                lost: r.u8()?,
                pos: r.point()?,
            },
            3 => Self::PlayerJoined { player: r.u8()? },
            4 => Self::PlayerLeft { player: r.u8()? },
            5 => Self::CommandRejected {
                seq: r.var()?,
                reason: match r.u8()? {
                    0 => RejectReason::UnknownPlayer,
                    1 => RejectReason::OutOfBounds,
                    2 => RejectReason::TooFast,
                    3 => RejectReason::NotReady,
                    _ => return Err(DecodeError::Invalid("reject reason")),
                },
            },
            6 => Self::Species {
                species: r.u8()?,
                recipe: r.bytes(MAX_RECIPE_BYTES)?.to_vec(),
            },
            7 => Self::TierUp {
                tier: r.u8()?,
                pos: r.point()?,
            },
            8 => Self::Touched {
                hunter: r.var()?,
                by: r.u8()?,
                pos: r.point()?,
            },
            9 => Self::Grazed {
                hunter: r.var()?,
                gained: r.var()?,
                pos: r.point()?,
            },
            10 => Self::Divided {
                sister: r.var()?,
                tier: r.u8()?,
                pos: r.point()?,
            },
            11 => {
                let count = r.count(MAX_DRAFTS, 2)?;
                let mut drafts = Vec::with_capacity(count);
                for _ in 0..count {
                    drafts.push(Draft {
                        kind: r.u8()?,
                        recipe: r.bytes(MAX_RECIPE_BYTES)?.to_vec(),
                    });
                }
                Self::Offered { drafts }
            }
            12 => Self::Drafted { kind: r.u8()? },
            _ => return Err(DecodeError::Invalid("event")),
        })
    }
}

/// Écrit des identifiants strictement croissants par écarts.
struct IdWriter(u32);

impl IdWriter {
    fn write(&mut self, w: &mut Writer, id: u32) {
        debug_assert!(id > self.0);
        w.var(id - self.0);
        self.0 = id;
    }
}

struct IdReader(u32);

impl IdReader {
    fn read(&mut self, r: &mut Reader) -> Result<u32, DecodeError> {
        let step = r.var()?;
        self.0 = match self.0.checked_add(step) {
            Some(id) if step > 0 => id,
            _ => return Err(DecodeError::Invalid("entity order")),
        };
        Ok(self.0)
    }
}

impl Snapshot {
    fn write(&self, w: &mut Writer) {
        w.var(self.seq);
        w.var(self.tick);
        w.var(self.baseline.map_or(0, |b| self.seq - b));
        self.me.write(w);
        w.u32_fixed(self.checksum);
        w.var(self.removed.len() as u32);
        let mut ids = IdWriter(0);
        for &id in &self.removed {
            ids.write(w, id);
        }
        w.var(self.changed.len() as u32);
        let mut ids = IdWriter(0);
        for delta in &self.changed {
            ids.write(w, delta.id);
            delta.write(w);
        }
        w.var(self.events.len() as u32);
        if !self.events.is_empty() {
            w.var(self.first_event);
            for event in &self.events {
                event.write(w);
            }
        }
    }

    fn read(r: &mut Reader) -> Result<Self, DecodeError> {
        let seq = r.var()?;
        let tick = r.var()?;
        let baseline = match r.var()? {
            0 => None,
            age if age < seq => Some(seq - age),
            _ => return Err(DecodeError::Invalid("baseline")),
        };
        let me = SelfState::read(r)?;
        let checksum = r.u32_fixed()?;
        let count = r.count(MAX_ENTITIES, 1)?;
        let mut removed = Vec::with_capacity(count);
        let mut ids = IdReader(0);
        for _ in 0..count {
            removed.push(ids.read(r)?);
        }
        let count = r.count(MAX_ENTITIES, 2)?;
        let mut changed = Vec::with_capacity(count);
        let mut ids = IdReader(0);
        for _ in 0..count {
            let id = ids.read(r)?;
            changed.push(EntityDelta::read(id, r)?);
        }
        let count = r.count(MAX_EVENTS_PER_PACKET, 1)?;
        let first_event = if count > 0 { r.var()? } else { 0 };
        if first_event.checked_add(count as u32).is_none() {
            return Err(DecodeError::Invalid("event sequence"));
        }
        let mut events = Vec::with_capacity(count);
        for _ in 0..count {
            events.push(Event::read(r)?);
        }
        Ok(Self {
            seq,
            tick,
            baseline,
            me,
            checksum,
            removed,
            changed,
            first_event,
            events,
        })
    }
}

impl ServerMessage {
    pub fn encode(&self) -> Vec<u8> {
        match self {
            Self::Welcome(m) => {
                let mut w = header(0);
                w.u32_fixed(m.token);
                w.u8(m.player);
                w.u8(m.tick_hz);
                w.u8(m.snapshot_every);
                w.var_signed(m.world_size);
                w.bytes
            }
            Self::Refused(reason) => {
                let mut w = header(1);
                w.u8(*reason as u8);
                w.bytes
            }
            Self::Snapshot(snapshot) => {
                let mut w = header(2);
                snapshot.write(&mut w);
                w.bytes
            }
            Self::Closed => header(3).bytes,
        }
    }

    pub fn decode(bytes: &[u8]) -> Result<Self, DecodeError> {
        let (kind, mut r) = open(bytes, MAX_SERVER_MESSAGE)?;
        let message = match kind {
            0 => {
                let welcome = Welcome {
                    token: r.u32_fixed()?,
                    player: r.u8()?,
                    tick_hz: r.u8()?,
                    snapshot_every: r.u8()?,
                    world_size: r.var_signed()?,
                };
                if welcome.tick_hz == 0 || welcome.snapshot_every == 0 {
                    return Err(DecodeError::Invalid("rate"));
                }
                Self::Welcome(welcome)
            }
            1 => Self::Refused(match r.u8()? {
                0 => Refusal::Full,
                1 => Refusal::WrongVersion,
                _ => return Err(DecodeError::Invalid("refusal")),
            }),
            2 => Self::Snapshot(Snapshot::read(&mut r)?),
            3 => Self::Closed,
            _ => return Err(DecodeError::Invalid("message type")),
        };
        r.finish()?;
        Ok(message)
    }
}
