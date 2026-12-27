//! « La rencontre » : une petite session tenue par l'hôte, sur n'importe quel [`Transport`]
//! (spec 038, règles 9 à 19). Elle dit qui est là, avec quel corps, où, et dans quel pays ; elle ne
//! simule rien et ne connaît pas [`crate::Server`].
//!
//! L'hôte est un joueur : son corps et sa place se donnent à [`PartyHost`], sans passer par le
//! réseau. Chacun fait foi pour la place de son corps ; l'hôte en borne la vitesse.
//!
//! Aucune méthode ne bloque ni ne lit l'horloge. L'appelant donne à `update` un temps croissant,
//! depuis l'origine qu'il veut, en principe une fois par image. Tout ce qu'un pair envoie est
//! borné : un envoi en cours par joueur, un nombre de messages par seconde, une file d'événements.

use std::collections::hash_map::RandomState;
use std::collections::{BTreeMap, VecDeque};
use std::fmt;
use std::hash::{BuildHasher, Hasher};
use std::ops::RangeInclusive;
use std::time::Duration;

use core_sim::planet::{grid::unroll, height::HEIGHT_VERSION, DEPTH_MM, PLANET_VERSION, WIDTH_MM};
use core_sim::sites::SITE_KEYS;
use core_sim::{fauna, herds, wild, woods};
use creature_core::cell;
use protocol::party::{
    clean_name, BodyPlace, Chunk, ChunkError, Departure, GuestMessage, HostMessage, Inbox, Outbox,
    PartyBody, PartyMember, PartyRefusal, PartyWelcome, PartyWorld, PlaceReport, Roster,
    WorldStamp, FOUNDER, HOST_PLAYER, MAX_BODY_RECIPE_BYTES, MAX_DEPARTURES, MAX_PARTY,
};
use protocol::{DecodeError, MAX_RECIPE_BYTES, PROTOCOL_VERSION};
use transport::{PeerId, Transport};

/// Silence toléré, d'un côté comme de l'autre, et attente d'une réponse à l'entrée.
pub const SILENCE: Duration = Duration::from_secs(10);
/// Demandes d'entrée en cours, en plus des joueurs présents. Au-delà, la plus vieille cède.
const MAX_PENDING: usize = 8;
/// Fois où l'invité qui entre se redonne [`SILENCE`] : au premier signe de l'hôte, puis si l'hôte
/// l'a oublié.
const MAX_HOLDS: u8 = 2;
/// Entre deux places du même joueur : vingt par seconde.
const PLACE_PERIOD: Duration = Duration::from_millis(50);
/// Entre deux signes de vie.
const BEAT_PERIOD: Duration = Duration::from_secs(1);
/// Avant de répéter ce qui n'est pas acquitté ; double à chaque tour sans acquit, jusqu'à
/// [`MAX_RESEND`].
const RESEND_PERIOD: Duration = Duration::from_millis(250);
const MAX_RESEND: Duration = Duration::from_secs(2);
/// Messages lus par appel, tous pairs confondus.
const MAX_MESSAGES: usize = 1024;
/// Ce qu'un message coûte à son émetteur, et ce qu'il peut avoir d'avance : 200 par seconde, 400
/// d'un coup. Un invité honnête en envoie une trentaine : dix secondes de gel de l'hôte y tiennent.
const PACKET_COST: Duration = Duration::from_millis(5);
const MAX_ALLOWANCE: Duration = Duration::from_secs(2);
/// Hauteurs admises, en mm. Le relief culmine à 700 m et la mer est peu profonde : large exprès.
const HEIGHTS: RangeInclusive<i32> = -1_000_000..=3_000_000;
/// Virage le plus vif admis, en millièmes de radian par seconde : huit tours par seconde.
const MAX_TURN: u32 = 50_000;
/// Après une réapparition, l'hôte l'annonce aux autres avec chaque place pendant ce temps : vingt
/// fois, assez pour qu'aucune perte ordinaire ne la cache.
const LEAP_ECHO: Duration = Duration::from_secs(1);
/// Pendant ce temps, l'invité annonce sa réapparition sans aucune réponse de l'hôte ; au-delà, il
/// reprend ses places ordinaires. Un hôte qui la juge trop proche répond quand même.
const LEAP_PATIENCE: Duration = Duration::from_secs(3);
/// Bornes par défaut de [`PartyLimits`], que [`crate::follow`] partage.
pub(crate) const TOP_SPEED_MM_S: u32 = 120_000;
pub(crate) const SLACK_MM: u32 = 20_000;
/// Événements gardés pour un jeu qui ne les lit pas.
const MAX_EVENTS: usize = 256;

// Une recette que `creature_core` sait écrire doit pouvoir voyager.
const _: () = assert!(creature_core::codec::MAX_ENCODED_BYTES <= MAX_BODY_RECIPE_BYTES);
const _: () = assert!(cell::MAX_ENCODED_BYTES <= MAX_RECIPE_BYTES);

/// L'empreinte du pays de ce programme (règle 9). `species` vaut `SPECIES_VERSION` de
/// `creature_mesh::species`, donné par l'appelant : cette crate ne dépend pas de `creature_mesh`.
pub fn world_stamp(species: u32) -> WorldStamp {
    // Planète, relief, bois, plantes à manger, faune, troupeaux, espèces, corps, cellule, tirage.
    WorldStamp::of([
        PLANET_VERSION,
        HEIGHT_VERSION,
        woods::WOODS_VERSION,
        wild::forage::FORAGE_VERSION,
        fauna::FAUNA_VERSION,
        herds::HERDS_VERSION,
        species,
        creature_core::codec::FORMAT_VERSION.into(),
        cell::codec::FORMAT_VERSION.into(),
        core_sim::RNG_VERSION,
    ])
}

#[derive(Clone, Copy, Debug)]
pub struct PartyLimits {
    /// Hôte compris ; ramené entre 1 et [`MAX_PARTY`].
    pub players: usize,
    /// Vitesse la plus haute admise, en mm/s, toutes directions. Bien au-dessus du corps le plus
    /// rapide : un sprint reste sous 30 m/s, un piqué de faucon approche 100.
    pub speed_mm_s: u32,
    /// Écart pardonné en plus, en mm : retard irrégulier, places arrivées ensemble.
    pub slack_mm: u32,
    /// Entre deux corps acceptés du même invité. Un corps trop tôt n'est pas acquitté : l'invité le
    /// répète, et il passe une fois le délai écoulé.
    pub body_gap: Duration,
    /// Entre deux réapparitions acceptées du même invité : sans elle, s'annoncer sans cesse ferait
    /// sauter n'importe où. Trop tôt, l'invité la répète, et elle passe une fois le délai écoulé.
    pub leap_gap: Duration,
}

impl Default for PartyLimits {
    fn default() -> Self {
        Self {
            players: MAX_PARTY,
            speed_mm_s: TOP_SPEED_MM_S,
            slack_mm: SLACK_MM,
            body_gap: Duration::from_secs(10),
            leap_gap: Duration::from_secs(5),
        }
    }
}

/// Qui je suis.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct Profile {
    pub name: String,
    /// Stable d'une partie à l'autre ; un jour, l'identifiant Steam.
    pub identity: u64,
}

/// Ce que l'hôte donne à tous.
#[derive(Clone, Debug)]
pub struct PartySetup {
    pub stamp: WorldStamp,
    pub world: PartyWorld,
    /// Le corps avec lequel le pays a été ouvert : la taille des espèces en dépend.
    pub founder: PartyBody,
    pub limits: PartyLimits,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum BodyError {
    /// Une recette vide ou trop longue, ou des octets mal rangés.
    Layout,
    Recipe(creature_core::DecodeError),
    Cell(cell::CellDecodeError),
}

impl fmt::Display for BodyError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::Layout => write!(f, "malformed body"),
            Self::Recipe(error) => write!(f, "{error}"),
            Self::Cell(error) => write!(f, "{error}"),
        }
    }
}

impl std::error::Error for BodyError {}

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum SetupError {
    /// Rang de lieu inconnu.
    Site(u8),
    Founder(BodyError),
}

impl fmt::Display for SetupError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::Site(site) => write!(f, "unknown site {site}"),
            Self::Founder(error) => write!(f, "founding body: {error}"),
        }
    }
}

impl std::error::Error for SetupError {}

/// Pourquoi la partie est finie pour un invité.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum EndReason {
    /// Personne n'a répondu à la demande d'entrée.
    NoAnswer,
    Refused(PartyRefusal),
    /// L'hôte a fermé la partie.
    HostLeft,
    /// L'hôte s'est tu [`SILENCE`].
    HostLost,
    /// L'hôte nous a oubliés : il ne nous entendait plus.
    Forgotten,
    /// Nous sommes partis.
    Left,
}

/// Ce que le jeu lit, chez l'hôte comme chez l'invité. Un `Joined` précède tout ce qui parle de ce
/// joueur, un `Left` le clôt.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum PartyEvent {
    /// Chez l'invité : l'entrée est acceptée, le corps fondateur suivra.
    Entered {
        player: u32,
        world: PartyWorld,
        host_place: Option<BodyPlace>,
    },
    /// Chez l'invité : le corps fondateur du pays.
    Founder(PartyBody),
    Joined(PartyMember),
    /// Corps entier et validé ; il remplace le précédent du même joueur.
    Body {
        player: u32,
        body: PartyBody,
    },
    /// `place.x` est ramené dans un tour du monde.
    Place {
        player: u32,
        report: PlaceReport,
    },
    /// Une place, comme `Place`, mais ce joueur vient de réapparaître là : ne pas l'y faire glisser.
    Reappeared {
        player: u32,
        report: PlaceReport,
    },
    Left {
        player: u32,
        reason: Departure,
    },
    /// Chez l'invité : l'hôte n'a pas voulu de notre corps.
    BodyRefused,
    /// Chez l'invité : dernier événement.
    Ended(EndReason),
}

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct PartyStats {
    /// Messages illisibles, incohérents, au mauvais jeton ou venant d'un inconnu.
    pub rejected_messages: u64,
    /// Messages jetés par la limite de débit.
    pub throttled_messages: u64,
    /// Corps arrivés entiers mais invalides.
    pub refused_bodies: u64,
    /// Places plus vieilles que la dernière reçue.
    pub stale_places: u64,
    /// Places plus loin que ne le permet [`PartyLimits`].
    pub jumped_places: u64,
    /// Places d'une réapparition trop proche de la précédente ([`PartyLimits::leap_gap`]).
    pub early_leaps: u64,
    /// Places hors du monde, ou aux vitesses impossibles ; celles de l'hôte comptent aussi.
    pub absurd_places: u64,
    /// Morceaux d'un corps envoyé avant [`PartyLimits::body_gap`].
    pub early_bodies: u64,
    /// Envois abandonnés faute du moindre acquit pendant [`SILENCE`].
    pub abandoned_sends: u64,
    pub timeouts: u64,
    /// Événements perdus parce que le jeu ne les lisait pas.
    pub lost_events: u64,
}

/// Encode un corps après l'avoir validé.
fn seal(body: &PartyBody) -> Result<Vec<u8>, BodyError> {
    check(body)?;
    body.encode().ok_or(BodyError::Layout)
}

/// Lit un corps venu d'un pair, et le valide.
fn unseal(bytes: &[u8]) -> Result<PartyBody, BodyError> {
    let body = PartyBody::decode(bytes).map_err(|_| BodyError::Layout)?;
    check(&body)?;
    Ok(body)
}

fn check(body: &PartyBody) -> Result<(), BodyError> {
    creature_core::decode(&body.recipe).map_err(BodyError::Recipe)?;
    if !body.cell.is_empty() {
        cell::decode(&body.cell).map_err(BodyError::Cell)?;
    }
    Ok(())
}

fn known_site(site: u8) -> bool {
    (1..=SITE_KEYS.len()).contains(&usize::from(site))
}

fn random_token() -> u32 {
    RandomState::new().build_hasher().finish() as u32
}

/// Ramène `x` dans un tour du monde.
fn wrapped(place: BodyPlace) -> BodyPlace {
    BodyPlace {
        x: place.x.rem_euclid(WIDTH_MM),
        ..place
    }
}

pub(crate) fn distance_mm(a: BodyPlace, b: BodyPlace) -> u64 {
    let east = unroll(i64::from(b.x) - i64::from(a.x)).unsigned_abs();
    let square = |v: u64| u128::from(v) * u128::from(v);
    let south = u64::from(b.y.abs_diff(a.y));
    let up = u64::from(b.height.abs_diff(a.height));
    (square(east) + square(south) + square(up)).isqrt() as u64
}

/// Place dans les bornes du monde, à des vitesses possibles. `x` est déjà ramené dans un tour.
fn is_sane(place: &BodyPlace, limits: &PartyLimits) -> bool {
    let slow = |speed: i32| speed.unsigned_abs() <= limits.speed_mm_s;
    (0..=DEPTH_MM).contains(&place.y)
        && HEIGHTS.contains(&place.height)
        && slow(place.speed)
        && slow(place.rise)
        && place.turn.unsigned_abs() <= MAX_TURN
}

/// Rythme d'un envoi. Prêt d'emblée.
#[derive(Clone, Copy, Debug, Default)]
struct Cadence {
    next: Duration,
}

impl Cadence {
    /// Vrai au plus une fois par période, en moyenne : un appel en retard ne décale pas le suivant.
    fn due(&mut self, now: Duration, period: Duration) -> bool {
        if now < self.next {
            return false;
        }
        self.next += period;
        if self.next <= now {
            self.next = now + period;
        }
        true
    }

    fn hurry(&mut self) {
        self.next = Duration::ZERO;
    }
}

/// Répétition d'un envoi pas encore acquitté, de plus en plus espacée. Prête d'emblée.
struct Retry {
    next: Duration,
    wait: Duration,
    /// Début, puis dernier acquit utile.
    since: Duration,
}

impl Retry {
    fn new(now: Duration) -> Self {
        Self {
            next: now,
            wait: RESEND_PERIOD,
            since: now,
        }
    }

    fn due(&mut self, now: Duration) -> bool {
        if now < self.next {
            return false;
        }
        self.next = now + self.wait;
        self.wait = (self.wait * 2).min(MAX_RESEND);
        true
    }

    /// L'autre côté avance : reprendre le rythme du début.
    fn progress(&mut self, now: Duration) {
        self.since = now;
        self.wait = RESEND_PERIOD;
        self.next = self.next.min(now + RESEND_PERIOD);
    }

    fn is_hopeless(&self, now: Duration) -> bool {
        now.saturating_sub(self.since) >= SILENCE
    }
}

/// Dernière réapparition d'un joueur : son numéro, 0 s'il n'y en a pas eu, et quand.
#[derive(Clone, Copy, Default)]
struct Leap {
    number: u32,
    at: Option<Duration>,
}

impl Leap {
    fn is_within(&self, now: Duration, time: Duration) -> bool {
        self.at.is_some_and(|at| now.saturating_sub(at) < time)
    }

    /// Son numéro, tant que l'hôte doit l'annoncer aux autres.
    fn echo(&self, now: Duration) -> Option<u32> {
        self.is_within(now, LEAP_ECHO).then_some(self.number)
    }
}

/// La place de notre propre corps. Elle est datée quand elle part, jamais avant.
#[derive(Default)]
struct OwnTrack {
    place: Option<BodyPlace>,
    fresh: bool,
    seq: u32,
    cadence: Cadence,
}

impl OwnTrack {
    fn set(&mut self, place: BodyPlace) {
        self.place = Some(place);
        self.fresh = true;
    }

    /// `again` : la dernière place repart même si le jeu n'en a pas donné d'autre.
    fn due(&mut self, now: Duration, again: bool) -> Option<PlaceReport> {
        let place = self.place?;
        if !(self.fresh || again) || !self.cadence.due(now, PLACE_PERIOD) {
            return None;
        }
        self.fresh = false;
        self.seq = self.seq.wrapping_add(1);
        Some(PlaceReport {
            seq: self.seq,
            at_ms: now.as_millis() as u32,
            place,
        })
    }
}

/// La place d'un invité, vue de l'hôte.
#[derive(Default)]
struct Track {
    /// La plus récente de cet appel, pas encore jugée, et la réapparition qu'elle annonce, ou 0.
    pending: Option<(PlaceReport, u32)>,
    /// Dernière acceptée, quand elle l'a été, et l'écart pardonné qui reste.
    last: Option<PlaceReport>,
    at: Duration,
    slack: u64,
    leap: Leap,
    fresh: bool,
    cadence: Cadence,
}

/// Pourquoi une place est ignorée.
enum Misplaced {
    /// Plus loin que ne le permet la vitesse.
    TooFar,
    /// Réapparition trop proche de la précédente.
    TooSoon,
}

impl Track {
    /// Faux si on en a déjà une plus récente. Sinon elle remplace celle qui attendait.
    fn hear(&mut self, report: PlaceReport, leap: u32) -> bool {
        let latest = self.pending.map(|(report, _)| report).or(self.last);
        if latest.is_some_and(|latest| report.seq <= latest.seq) {
            return false;
        }
        // L'annonce ne se perd pas si une place ordinaire, plus récente, est lue dans le même appel.
        let told = self.pending.map_or(0, |(_, leap)| leap);
        self.pending = Some((report, leap.max(told)));
        true
    }

    /// Juge la place en attente, une fois tout lu : après un gel, celles du même paquet ne se
    /// comparent pas entre elles, seule la dernière compte, avec tout le temps écoulé. La première
    /// est libre, celle d'une nouvelle réapparition aussi : `true` avec elle.
    fn judge(
        &mut self,
        now: Duration,
        limits: &PartyLimits,
    ) -> Result<Option<(PlaceReport, bool)>, Misplaced> {
        let Some((report, leap)) = self.pending.take() else {
            return Ok(None);
        };
        let leaps = leap > self.leap.number;
        if leaps && self.leap.is_within(now, limits.leap_gap) {
            return Err(Misplaced::TooSoon);
        }
        let most = u64::from(limits.slack_mm);
        self.slack = match self.last {
            Some(last) if !leaps => {
                let elapsed = now.saturating_sub(self.at).as_millis() as u64;
                let reach = self.slack + u64::from(limits.speed_mm_s) * elapsed / 1_000;
                let spare = reach.checked_sub(distance_mm(last.place, report.place));
                spare.ok_or(Misplaced::TooFar)?.min(most)
            }
            _ => most,
        };
        if leaps {
            self.leap = Leap {
                number: leap,
                at: Some(now),
            };
        }
        self.last = Some(report);
        self.at = now;
        self.fresh = true;
        Ok(Some((report, leaps)))
    }

    fn due(&mut self, now: Duration) -> Option<PlaceReport> {
        let again = self.leap.echo(now).is_some();
        if !(self.fresh || again) || !self.cadence.due(now, PLACE_PERIOD) {
            return None;
        }
        self.fresh = false;
        self.last
    }
}

/// Événements pour le jeu. Pleine, la file perd d'abord ses places, puis ses corps, les plus vieux
/// en tête. Une place ou un corps ne chasse jamais rien de plus important que lui.
#[derive(Default)]
struct Events {
    queue: VecDeque<PartyEvent>,
    lost: u64,
}

impl Events {
    fn push(&mut self, event: PartyEvent) {
        let weight = |event: &PartyEvent| match event {
            PartyEvent::Place { .. } => 0,
            PartyEvent::Body { .. } | PartyEvent::Reappeared { .. } => 1,
            _ => 2,
        };
        if self.queue.len() >= MAX_EVENTS {
            self.lost += 1;
            let mut lighter = 0..=weight(&event);
            let victim = lighter.find_map(|w| self.queue.iter().position(|e| weight(e) == w));
            let Some(victim) = victim else {
                return;
            };
            self.queue.remove(victim);
        }
        self.queue.push_back(event);
    }

    fn take(&mut self) -> Vec<PartyEvent> {
        std::mem::take(&mut self.queue).into()
    }
}

/// Un corps en route vers un invité.
struct Outgoing {
    owner: u32,
    outbox: Outbox,
    retry: Retry,
}

/// Un invité, vu de l'hôte.
struct Session {
    member: PartyMember,
    token: u32,
    /// L'invité a répondu avec son jeton : il existe à cette adresse.
    confirmed: bool,
    last_heard: Duration,
    /// Messages qu'il peut encore envoyer, à [`PACKET_COST`] pièce.
    allowance: Duration,
    inbox: Inbox,
    ack_due: bool,
    /// Envoi arrivé entier mais invalide ; 0 s'il n'y en a pas.
    refused: u32,
    /// Quand son dernier corps a été accepté.
    body_at: Option<Duration>,
    outgoing: Vec<Outgoing>,
    roster_acked: u32,
    roster: Retry,
    beat: Cadence,
    track: Track,
    /// Il a parlé d'une réapparition : lui redire la dernière acceptée.
    leap_ack_due: bool,
}

impl Session {
    fn new(member: PartyMember, now: Duration) -> Self {
        Self {
            member,
            token: random_token(),
            confirmed: false,
            last_heard: now,
            allowance: MAX_ALLOWANCE,
            inbox: Inbox::default(),
            ack_due: false,
            refused: 0,
            body_at: None,
            outgoing: Vec::new(),
            roster_acked: 0,
            roster: Retry::new(now),
            beat: Cadence::default(),
            track: Track::default(),
            leap_ack_due: false,
        }
    }

    /// Commence l'envoi d'un corps ; il remplace celui du même joueur.
    fn offer(&mut self, owner: u32, transfer: u32, payload: &[u8], now: Duration) {
        self.outgoing.retain(|o| o.owner != owner);
        if let Some(outbox) = Outbox::new(transfer, payload.to_vec()) {
            self.outgoing.push(Outgoing {
                owner,
                outbox,
                retry: Retry::new(now),
            });
        }
    }
}

fn to_guest<T: Transport>(transport: &mut T, peer: PeerId, message: &HostMessage) {
    // Un échec est une perte de plus : ce qui compte est répété.
    let _ = transport.send(peer, &message.encode());
}

/// La partie, chez celui qui l'héberge.
pub struct PartyHost<T: Transport> {
    transport: T,
    stamp: WorldStamp,
    world: PartyWorld,
    limits: PartyLimits,
    me: PartyMember,
    track: OwnTrack,
    leap: Leap,
    /// Réapparition demandée, à dater au prochain `update`.
    leap_due: bool,
    sessions: BTreeMap<PeerId, Session>,
    /// Corps par joueur, fondateur compris : numéro d'envoi et charge encodée.
    bodies: BTreeMap<u32, (u32, Vec<u8>)>,
    last_transfer: u32,
    last_player: u32,
    revision: u32,
    departures: Vec<(u32, Departure)>,
    now: Duration,
    /// Le temps a avancé depuis l'appel d'avant : les messages se paient.
    ticking: bool,
    events: Events,
    stats: PartyStats,
}

impl<T: Transport> PartyHost<T> {
    pub fn new(transport: T, me: &Profile, setup: PartySetup) -> Result<Self, SetupError> {
        if !known_site(setup.world.site) {
            return Err(SetupError::Site(setup.world.site));
        }
        let founder = seal(&setup.founder).map_err(SetupError::Founder)?;
        Ok(Self {
            transport,
            stamp: setup.stamp,
            world: setup.world,
            limits: PartyLimits {
                players: setup.limits.players.clamp(1, MAX_PARTY),
                ..setup.limits
            },
            me: PartyMember {
                player: HOST_PLAYER,
                name: clean_name(&me.name),
                identity: me.identity,
            },
            track: OwnTrack::default(),
            leap: Leap::default(),
            leap_due: false,
            sessions: BTreeMap::new(),
            bodies: BTreeMap::from([(FOUNDER, (1, founder))]),
            last_transfer: 1,
            last_player: HOST_PLAYER,
            revision: 1,
            departures: Vec::new(),
            now: Duration::ZERO,
            ticking: false,
            events: Events::default(),
            stats: PartyStats::default(),
        })
    }

    pub fn transport(&self) -> &T {
        &self.transport
    }

    pub fn stats(&self) -> PartyStats {
        PartyStats {
            lost_events: self.events.lost,
            ..self.stats
        }
    }

    /// Les présents, l'hôte en tête.
    pub fn members(&self) -> Vec<PartyMember> {
        let guests = self.sessions.values().filter(|s| s.confirmed);
        let guests = guests.map(|s| s.member.clone());
        std::iter::once(self.me.clone()).chain(guests).collect()
    }

    /// Événements depuis le dernier appel, chacun une seule fois.
    pub fn take_events(&mut self) -> Vec<PartyEvent> {
        self.events.take()
    }

    /// Le corps de l'hôte, à donner une fois, puis à chaque changement.
    pub fn set_body(&mut self, body: &PartyBody) -> Result<(), BodyError> {
        let payload = seal(body)?;
        self.publish(HOST_PLAYER, payload);
        Ok(())
    }

    /// La place du corps de l'hôte ; à appeler aussi souvent qu'on veut, juste avant `update`, qui la
    /// date. Hors bornes, elle est ignorée et comptée, comme celle d'un invité.
    pub fn set_place(&mut self, place: BodyPlace) {
        let place = wrapped(place);
        if is_sane(&place, &self.limits) {
            self.track.set(place);
        } else {
            self.stats.absurd_places += 1;
        }
    }

    /// Comme `set_place`, quand le corps de l'hôte réapparaît au loin : chez les autres, il y sera
    /// d'un coup.
    pub fn reappear(&mut self, place: BodyPlace) {
        self.leap_due = true;
        self.set_place(place);
    }

    /// Lit ce qui est arrivé, oublie les muets, envoie ce qui est dû. `now` doit croître : tant qu'il
    /// n'avance pas, les messages sont lus sans rien coûter à leurs émetteurs ([`MAX_MESSAGES`] au
    /// plus), mais ni répétition ni délai n'avance.
    pub fn update(&mut self, now: Duration) {
        let now = now.max(self.now);
        let elapsed = now - self.now;
        self.ticking = !elapsed.is_zero();
        self.now = now;
        // Datée d'ici et non de l'appel à `reappear` : l'image du voyage peut durer des secondes.
        if std::mem::take(&mut self.leap_due) {
            self.leap = Leap {
                number: self.leap.number + 1,
                at: Some(now),
            };
        }
        for session in self.sessions.values_mut() {
            session.allowance = (session.allowance + elapsed).min(MAX_ALLOWANCE);
        }
        for _ in 0..MAX_MESSAGES {
            let Some((peer, bytes)) = self.transport.recv() else {
                break;
            };
            self.receive(peer, &bytes);
        }
        self.judge_places();
        self.drop_silent();
        self.send_due();
    }

    /// Ferme la partie pour tous et rend le transport. Si le message se perd, chaque invité s'en
    /// aperçoit au bout de [`SILENCE`].
    pub fn end(mut self) -> T {
        for &peer in self.sessions.keys() {
            to_guest(&mut self.transport, peer, &HostMessage::Ended);
        }
        self.transport
    }

    fn receive(&mut self, peer: PeerId, bytes: &[u8]) {
        let payer = self.sessions.get_mut(&peer).filter(|_| self.ticking);
        if let Some(session) = payer {
            let Some(rest) = session.allowance.checked_sub(PACKET_COST) else {
                self.stats.throttled_messages += 1;
                return;
            };
            session.allowance = rest;
        }
        match GuestMessage::decode(bytes) {
            Ok(GuestMessage::Join {
                stamp,
                name,
                identity,
            }) => self.join(peer, &stamp, name, identity),
            Ok(GuestMessage::Beat { token, roster }) => {
                let (now, revision) = (self.now, self.revision);
                if let Some(session) = self.authenticate(peer, token) {
                    let acked = roster.min(revision);
                    if acked > session.roster_acked {
                        session.roster_acked = acked;
                        session.roster.progress(now);
                    }
                }
            }
            Ok(GuestMessage::Chunk { token, chunk }) => {
                if self.authenticate(peer, token).is_some() {
                    self.receive_chunk(peer, &chunk);
                }
            }
            Ok(GuestMessage::ChunkAck {
                token,
                transfer,
                have,
            }) => {
                let now = self.now;
                if let Some(session) = self.authenticate(peer, token) {
                    session.outgoing.retain_mut(|o| {
                        if o.outbox.acknowledge(transfer, have) {
                            o.retry.progress(now);
                        }
                        !o.outbox.is_done()
                    });
                }
            }
            Ok(GuestMessage::Place { token, report }) => {
                if self.authenticate(peer, token).is_some() {
                    self.receive_place(peer, report, 0);
                }
            }
            Ok(GuestMessage::Reappear {
                token,
                leap,
                report,
            }) => {
                if let Some(session) = self.authenticate(peer, token) {
                    session.leap_ack_due = true;
                    self.receive_place(peer, report, leap);
                }
            }
            Ok(GuestMessage::Leave { token }) => match self.sessions.get(&peer) {
                Some(session) if session.token == token => self.remove(peer, Departure::Left),
                Some(_) => self.stats.rejected_messages += 1,
                // Départ répété, ou d'un invité déjà oublié.
                None => self.transport.forget(peer),
            },
            Err(error) => {
                self.stats.rejected_messages += 1;
                if !self.sessions.contains_key(&peer) {
                    if matches!(error, DecodeError::WrongVersion(_)) {
                        self.refuse(
                            peer,
                            PartyRefusal::WrongVersion {
                                host: PROTOCOL_VERSION,
                            },
                        );
                    } else {
                        self.transport.forget(peer);
                    }
                }
            }
        }
    }

    fn refuse(&mut self, peer: PeerId, refusal: PartyRefusal) {
        to_guest(&mut self.transport, peer, &HostMessage::Refused(refusal));
        self.transport.forget(peer);
    }

    /// Toutes les places sont prises par des joueurs confirmés.
    fn is_full(&self) -> bool {
        let seated = self.sessions.values().filter(|s| s.confirmed).count();
        seated + 1 >= self.limits.players
    }

    fn join(&mut self, peer: PeerId, stamp: &WorldStamp, name: String, identity: u64) {
        if !self.sessions.contains_key(&peer) {
            if *stamp != self.stamp {
                let host = self.stamp.clone();
                return self.refuse(peer, PartyRefusal::OtherWorld { host });
            }
            if self.is_full() {
                return self.refuse(peer, PartyRefusal::Full);
            }
            let pending = self.sessions.iter().filter(|(_, s)| !s.confirmed);
            if pending.clone().count() >= MAX_PENDING {
                let oldest = pending.min_by_key(|(_, s)| s.member.player);
                if let Some(oldest) = oldest.map(|(&peer, _)| peer) {
                    self.remove(oldest, Departure::Silent);
                }
            }
            self.last_player += 1;
            let member = PartyMember {
                player: self.last_player,
                name,
                identity,
            };
            self.sessions.insert(peer, Session::new(member, self.now));
        }
        let roster = self.roster();
        let Some(session) = self.sessions.get_mut(&peer) else {
            return;
        };
        // Il redemande : il est là, même s'il n'a pas encore lu la réponse.
        session.last_heard = self.now;
        let welcome = PartyWelcome {
            token: session.token,
            player: session.member.player,
            world: self.world,
            host_place: self.track.place,
            roster,
        };
        to_guest(&mut self.transport, peer, &HostMessage::Welcome(welcome));
    }

    /// Session de `peer` si le jeton est le bon. Le premier message valide fait entrer le joueur, s'il
    /// reste une place.
    fn authenticate(&mut self, peer: PeerId, token: u32) -> Option<&mut Session> {
        let full = self.is_full();
        let Some(session) = self.sessions.get_mut(&peer) else {
            // Session expirée : prévenir l'invité plutôt que le laisser attendre.
            self.stats.rejected_messages += 1;
            to_guest(&mut self.transport, peer, &HostMessage::Unknown);
            self.transport.forget(peer);
            return None;
        };
        if session.token != token {
            self.stats.rejected_messages += 1;
            return None;
        }
        session.last_heard = self.now;
        if !session.confirmed {
            if full {
                self.sessions.remove(&peer);
                self.refuse(peer, PartyRefusal::Full);
                return None;
            }
            session.confirmed = true;
            for (&owner, (transfer, payload)) in &self.bodies {
                session.offer(owner, *transfer, payload, self.now);
            }
            self.events.push(PartyEvent::Joined(session.member.clone()));
            self.change_roster();
        }
        self.sessions.get_mut(&peer)
    }

    fn receive_chunk(&mut self, peer: PeerId, chunk: &Chunk) {
        let Some(session) = self.sessions.get_mut(&peer) else {
            return;
        };
        let (current, _) = session.inbox.progress();
        let rested = |at: Duration| self.now.saturating_sub(at) >= self.limits.body_gap;
        if chunk.transfer > current && !session.body_at.is_none_or(rested) {
            self.stats.early_bodies += 1;
            return;
        }
        let whole = match session.inbox.accept(chunk) {
            Ok(whole) => whole,
            Err(ChunkError::Stale) => return,
            Err(ChunkError::Incoherent) => {
                self.stats.rejected_messages += 1;
                return;
            }
        };
        session.ack_due = true;
        let Some(payload) = whole else {
            return;
        };
        match unseal(&payload) {
            Ok(body) => {
                let player = session.member.player;
                session.body_at = Some(self.now);
                self.events.push(PartyEvent::Body { player, body });
                self.publish(player, payload);
            }
            Err(_) => {
                session.refused = chunk.transfer;
                self.stats.refused_bodies += 1;
            }
        }
    }

    fn receive_place(&mut self, peer: PeerId, report: PlaceReport, leap: u32) {
        let Some(session) = self.sessions.get_mut(&peer) else {
            return;
        };
        let report = PlaceReport {
            place: wrapped(report.place),
            ..report
        };
        if !is_sane(&report.place, &self.limits) {
            self.stats.absurd_places += 1;
        } else if !session.track.hear(report, leap) {
            self.stats.stale_places += 1;
        }
    }

    fn judge_places(&mut self) {
        for session in self.sessions.values_mut() {
            let player = session.member.player;
            match session.track.judge(self.now, &self.limits) {
                Ok(Some((report, true))) => {
                    self.events.push(PartyEvent::Reappeared { player, report });
                }
                Ok(Some((report, false))) => {
                    self.events.push(PartyEvent::Place { player, report });
                }
                Ok(None) => {}
                Err(Misplaced::TooFar) => self.stats.jumped_places += 1,
                Err(Misplaced::TooSoon) => self.stats.early_leaps += 1,
            }
        }
    }

    /// Garde un corps validé et l'envoie à tous les autres.
    fn publish(&mut self, owner: u32, payload: Vec<u8>) {
        self.last_transfer += 1;
        let transfer = self.last_transfer;
        let others = self.sessions.values_mut();
        for session in others.filter(|s| s.confirmed && s.member.player != owner) {
            session.offer(owner, transfer, &payload, self.now);
        }
        self.bodies.insert(owner, (transfer, payload));
    }

    fn roster(&self) -> Roster {
        Roster {
            revision: self.revision,
            members: self.members(),
            departures: self.departures.clone(),
        }
    }

    fn change_roster(&mut self) {
        self.revision += 1;
        for session in self.sessions.values_mut() {
            session.roster = Retry::new(self.now);
        }
    }

    fn remove(&mut self, peer: PeerId, reason: Departure) {
        let Some(gone) = self.sessions.remove(&peer) else {
            return;
        };
        if reason == Departure::Silent {
            to_guest(&mut self.transport, peer, &HostMessage::Unknown);
        }
        self.transport.forget(peer);
        if !gone.confirmed {
            return;
        }
        let player = gone.member.player;
        self.bodies.remove(&player);
        for session in self.sessions.values_mut() {
            session.outgoing.retain(|o| o.owner != player);
        }
        if self.departures.len() == MAX_DEPARTURES {
            self.departures.remove(0);
        }
        self.departures.push((player, reason));
        self.events.push(PartyEvent::Left { player, reason });
        self.change_roster();
    }

    fn drop_silent(&mut self) {
        let silent = |s: &Session| self.now.saturating_sub(s.last_heard) >= SILENCE;
        let sessions = self.sessions.iter();
        let gone: Vec<PeerId> = sessions
            .filter(|(_, s)| silent(s))
            .map(|(&peer, _)| peer)
            .collect();
        for peer in gone {
            self.stats.timeouts += 1;
            self.remove(peer, Departure::Silent);
        }
    }

    fn send_due(&mut self) {
        let now = self.now;
        let mut places = Vec::new();
        let leap = self.leap.echo(now);
        let own = self.track.due(now, leap.is_some());
        places.extend(own.map(|report| (HOST_PLAYER, leap, report)));
        for session in self.sessions.values_mut() {
            let player = session.member.player;
            let leap = session.track.leap.echo(now);
            places.extend(session.track.due(now).map(|report| (player, leap, report)));
        }
        let roster = self.roster();
        for (&peer, session) in &mut self.sessions {
            let transport = &mut self.transport;
            if std::mem::take(&mut session.ack_due) {
                let (transfer, have) = session.inbox.progress();
                let answer = if session.refused == transfer {
                    HostMessage::BodyRefused { transfer }
                } else {
                    HostMessage::ChunkAck { transfer, have }
                };
                to_guest(transport, peer, &answer);
            }
            if !session.confirmed {
                continue;
            }
            let leap = session.track.leap.number;
            if std::mem::take(&mut session.leap_ack_due) && leap > 0 {
                to_guest(transport, peer, &HostMessage::ReappearAck { leap });
            }
            if session.roster_acked < roster.revision && session.roster.due(now) {
                to_guest(transport, peer, &HostMessage::Roster(roster.clone()));
            }
            let before = session.outgoing.len();
            session.outgoing.retain(|o| !o.retry.is_hopeless(now));
            self.stats.abandoned_sends += (before - session.outgoing.len()) as u64;
            for outgoing in &mut session.outgoing {
                if outgoing.retry.due(now) {
                    let player = outgoing.owner;
                    for chunk in outgoing.outbox.missing() {
                        to_guest(transport, peer, &HostMessage::Chunk { player, chunk });
                    }
                }
            }
            for &(player, leap, report) in &places {
                if player == session.member.player {
                    continue;
                }
                let message = match leap {
                    None => HostMessage::Place { player, report },
                    Some(leap) => HostMessage::Reappear {
                        player,
                        leap,
                        report,
                    },
                };
                to_guest(transport, peer, &message);
            }
            if session.beat.due(now, BEAT_PERIOD) {
                to_guest(transport, peer, &HostMessage::Beat);
            }
        }
    }
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum GuestState {
    /// Jusqu'à ce que l'hôte ait confirmé l'entrée.
    Joining,
    /// En jeu, avec ce numéro de joueur.
    Joined(u32),
    Ended(EndReason),
}

/// Un autre présent, vu d'un invité.
struct Friend {
    member: PartyMember,
    last_place: u32,
    /// Sa dernière réapparition connue.
    leap: u32,
}

/// Un corps en route vers nous.
#[derive(Default)]
struct Incoming {
    inbox: Inbox,
    ack_due: bool,
}

/// La partie, chez celui qui rejoint.
pub struct PartyGuest<T: Transport> {
    transport: T,
    stamp: WorldStamp,
    me: Profile,
    state: GuestState,
    /// Accueil reçu, pas encore confirmé : l'hôte peut encore nous avoir oubliés.
    welcome: Option<PartyWelcome>,
    /// Sursis déjà pris, [`MAX_HOLDS`] au plus.
    holds: u8,
    token: u32,
    now: Duration,
    /// Premier `update`, puis dernier message de l'hôte.
    last_heard: Option<Duration>,
    friends: BTreeMap<u32, Friend>,
    /// Par joueur présent, et [`FOUNDER`].
    incoming: BTreeMap<u32, Incoming>,
    roster_revision: u32,
    outbox: Option<Outbox>,
    last_transfer: u32,
    track: OwnTrack,
    /// Nos réapparitions, et la dernière que l'hôte a acceptée.
    leap: u32,
    leap_acked: u32,
    /// Depuis quand l'annonce en cours reste sans aucune réponse.
    leap_unheard: Option<Duration>,
    join: Cadence,
    beat: Cadence,
    resend: Retry,
    events: Events,
    invalid: u64,
}

impl<T: Transport> PartyGuest<T> {
    pub fn new(transport: T, me: Profile, stamp: WorldStamp) -> Self {
        Self {
            transport,
            stamp,
            me,
            state: GuestState::Joining,
            welcome: None,
            holds: 0,
            token: 0,
            now: Duration::ZERO,
            last_heard: None,
            friends: BTreeMap::new(),
            incoming: BTreeMap::new(),
            roster_revision: 0,
            outbox: None,
            last_transfer: 0,
            track: OwnTrack::default(),
            leap: 0,
            leap_acked: 0,
            leap_unheard: None,
            join: Cadence::default(),
            beat: Cadence::default(),
            resend: Retry::new(Duration::ZERO),
            events: Events::default(),
            invalid: 0,
        }
    }

    pub fn state(&self) -> &GuestState {
        &self.state
    }

    pub fn transport(&self) -> &T {
        &self.transport
    }

    /// Les autres présents, hôte compris.
    pub fn friends(&self) -> impl Iterator<Item = &PartyMember> + '_ {
        self.friends.values().map(|friend| &friend.member)
    }

    /// Messages illisibles ou corps invalides venus de l'hôte. Doit rester à 0.
    pub fn invalid_messages(&self) -> u64 {
        self.invalid
    }

    /// Événements depuis le dernier appel, chacun une seule fois.
    pub fn take_events(&mut self) -> Vec<PartyEvent> {
        self.events.take()
    }

    /// Notre corps, à donner une fois, même avant d'être entré, puis à chaque changement.
    pub fn set_body(&mut self, body: &PartyBody) -> Result<(), BodyError> {
        let payload = seal(body)?;
        self.last_transfer += 1;
        self.outbox = Outbox::new(self.last_transfer, payload);
        self.resend = Retry::new(self.now);
        Ok(())
    }

    /// La place de notre corps ; à appeler aussi souvent qu'on veut, juste avant `update`, qui la
    /// date.
    pub fn set_place(&mut self, place: BodyPlace) {
        self.track.set(wrapped(place));
    }

    /// Comme `set_place`, quand notre corps réapparaît au loin (gîte, mort) : sans cette annonce,
    /// l'hôte prendrait la place pour un saut interdit. À appeler une fois ; la suite par `set_place`.
    pub fn reappear(&mut self, place: BodyPlace) {
        self.leap += 1;
        self.leap_unheard = None;
        self.set_place(place);
    }

    /// Lit ce qui est arrivé, puis envoie ce qui est dû. `now` doit croître.
    pub fn update(&mut self, now: Duration) {
        self.now = self.now.max(now);
        self.last_heard.get_or_insert(self.now);
        for _ in 0..MAX_MESSAGES {
            let Some((_, bytes)) = self.transport.recv() else {
                break;
            };
            self.receive(&bytes);
        }
        let silence = (self.last_heard).map_or(Duration::ZERO, |at| self.now.saturating_sub(at));
        if silence >= SILENCE {
            match self.state {
                GuestState::Joining => self.finish(EndReason::NoAnswer),
                GuestState::Joined(_) => self.finish(EndReason::HostLost),
                GuestState::Ended(_) => {}
            }
        }
        self.send_due();
    }

    /// Quitte la partie. Si le message se perd, l'hôte nous oublie au bout de [`SILENCE`].
    pub fn leave(&mut self) {
        let token = match self.state {
            GuestState::Joining => self.welcome.as_ref().map(|welcome| welcome.token),
            GuestState::Joined(_) => Some(self.token),
            GuestState::Ended(_) => None,
        };
        if let Some(token) = token {
            self.send(&GuestMessage::Leave { token });
        }
        if !matches!(self.state, GuestState::Ended(_)) {
            self.finish(EndReason::Left);
        }
    }

    fn send(&mut self, message: &GuestMessage) {
        // Un échec est une perte de plus : ce qui compte est répété.
        let _ = self.transport.send(PeerId::SERVER, &message.encode());
    }

    fn finish(&mut self, reason: EndReason) {
        self.state = GuestState::Ended(reason.clone());
        self.welcome = None;
        self.friends.clear();
        self.incoming.clear();
        self.outbox = None;
        self.events.push(PartyEvent::Ended(reason));
    }

    fn receive(&mut self, bytes: &[u8]) {
        let message = HostMessage::decode(bytes);
        match self.state {
            GuestState::Joining => match message {
                Ok(HostMessage::Welcome(welcome)) if known_site(welcome.world.site) => {
                    if self.welcome.is_none() {
                        self.hold_on();
                        self.beat.hurry();
                    }
                    self.welcome = Some(welcome);
                }
                Ok(HostMessage::Welcome(_)) => self.invalid += 1,
                Ok(HostMessage::Refused(refusal)) => self.finish(EndReason::Refused(refusal)),
                Ok(HostMessage::Ended) => self.finish(EndReason::HostLeft),
                // Oublié avant d'avoir pu confirmer (notre jeu s'est figé) : tout reprendre.
                Ok(HostMessage::Unknown) => {
                    if self.welcome.take().is_some() {
                        self.hold_on();
                        self.join.hurry();
                    }
                }
                // Un hôte d'une autre version : son refus lui-même ne se lit pas.
                Err(DecodeError::WrongVersion(host)) => {
                    let refusal = PartyRefusal::WrongVersion { host };
                    self.finish(EndReason::Refused(refusal));
                }
                // Tout le reste n'est envoyé qu'à un joueur confirmé : nous y sommes.
                Ok(message) => {
                    if let Some(welcome) = self.welcome.take() {
                        let player = welcome.player;
                        self.enter(welcome);
                        self.heed(player, message);
                    }
                }
                Err(_) => self.invalid += 1,
            },
            GuestState::Joined(player) => match message {
                Ok(message) => {
                    self.last_heard = Some(self.now);
                    self.heed(player, message);
                }
                Err(_) => self.invalid += 1,
            },
            GuestState::Ended(_) => {}
        }
    }

    /// L'hôte répond : lui laisser de nouveau [`SILENCE`] pour finir l'entrée.
    fn hold_on(&mut self) {
        if self.holds < MAX_HOLDS {
            self.holds += 1;
            self.last_heard = Some(self.now);
        }
    }

    fn enter(&mut self, welcome: PartyWelcome) {
        self.state = GuestState::Joined(welcome.player);
        self.token = welcome.token;
        self.last_heard = Some(self.now);
        self.incoming.insert(FOUNDER, Incoming::default());
        self.events.push(PartyEvent::Entered {
            player: welcome.player,
            world: welcome.world,
            host_place: welcome.host_place.map(wrapped),
        });
        self.meet(welcome.player, welcome.roster);
    }

    fn heed(&mut self, me: u32, message: HostMessage) {
        match message {
            HostMessage::Roster(roster) => {
                self.meet(me, roster);
                // L'acquit part avec le prochain signe de vie : tout de suite.
                self.beat.hurry();
            }
            HostMessage::Chunk { player, chunk } => self.receive_chunk(player, &chunk),
            HostMessage::ChunkAck { transfer, have } => {
                if let Some(outbox) = &mut self.outbox {
                    if outbox.acknowledge(transfer, have) {
                        self.resend.progress(self.now);
                    }
                }
                self.outbox.take_if(|outbox| outbox.is_done());
            }
            HostMessage::BodyRefused { transfer } => {
                let ours = |outbox: &mut Outbox| outbox.transfer() == transfer;
                if self.outbox.take_if(ours).is_some() {
                    self.events.push(PartyEvent::BodyRefused);
                }
            }
            HostMessage::Place { player, report } => self.receive_place(player, report, 0),
            HostMessage::Reappear {
                player,
                leap,
                report,
            } => self.receive_place(player, report, leap),
            HostMessage::ReappearAck { leap } => {
                self.leap_acked = self.leap_acked.max(leap.min(self.leap));
                self.leap_unheard = None;
            }
            HostMessage::Ended => self.finish(EndReason::HostLeft),
            HostMessage::Unknown => self.finish(EndReason::Forgotten),
            // Le `Welcome` se répète tant que l'hôte reçoit nos demandes d'entrée.
            HostMessage::Welcome(_) | HostMessage::Refused(_) | HostMessage::Beat => {}
        }
    }

    fn receive_place(&mut self, player: u32, report: PlaceReport, leap: u32) {
        let Some(friend) = self.friends.get_mut(&player) else {
            return;
        };
        if report.seq <= friend.last_place {
            return;
        }
        friend.last_place = report.seq;
        let report = PlaceReport {
            place: wrapped(report.place),
            ..report
        };
        self.events.push(if leap > friend.leap {
            friend.leap = leap;
            PartyEvent::Reappeared { player, report }
        } else {
            PartyEvent::Place { player, report }
        });
    }

    /// Déduit de la liste des présents qui est arrivé et qui est parti.
    fn meet(&mut self, me: u32, roster: Roster) {
        if roster.revision <= self.roster_revision {
            return;
        }
        self.roster_revision = roster.revision;
        let here = |player: u32| roster.members.iter().any(|m| m.player == player);
        let friends = self.friends.keys().copied();
        let gone: Vec<u32> = friends.filter(|&player| !here(player)).collect();
        for player in gone {
            self.friends.remove(&player);
            self.incoming.remove(&player);
            let told = roster.departures.iter().find(|(who, _)| *who == player);
            let reason = told.map_or(Departure::Silent, |&(_, reason)| reason);
            self.events.push(PartyEvent::Left { player, reason });
        }
        for member in roster.members {
            let player = member.player;
            if player == me || self.friends.contains_key(&player) {
                continue;
            }
            self.events.push(PartyEvent::Joined(member.clone()));
            self.incoming.insert(player, Incoming::default());
            self.friends.insert(
                player,
                Friend {
                    member,
                    last_place: 0,
                    leap: 0,
                },
            );
        }
    }

    fn receive_chunk(&mut self, player: u32, chunk: &Chunk) {
        // Un joueur pas encore annoncé : l'hôte répétera.
        let Some(incoming) = self.incoming.get_mut(&player) else {
            return;
        };
        let whole = match incoming.inbox.accept(chunk) {
            Ok(whole) => whole,
            Err(ChunkError::Stale) => return,
            Err(ChunkError::Incoherent) => {
                self.invalid += 1;
                return;
            }
        };
        incoming.ack_due = true;
        let Some(payload) = whole else {
            return;
        };
        match unseal(&payload) {
            Ok(body) if player == FOUNDER => self.events.push(PartyEvent::Founder(body)),
            Ok(body) => self.events.push(PartyEvent::Body { player, body }),
            Err(_) => self.invalid += 1,
        }
    }

    fn send_due(&mut self) {
        let (now, token) = (self.now, self.token);
        let mut due = Vec::new();
        match self.state {
            GuestState::Joining => {
                if let Some(welcome) = &self.welcome {
                    if self.beat.due(now, RESEND_PERIOD) {
                        due.push(GuestMessage::Beat {
                            token: welcome.token,
                            roster: 0,
                        });
                    }
                } else if self.join.due(now, RESEND_PERIOD) {
                    due.push(GuestMessage::Join {
                        stamp: self.stamp.clone(),
                        name: self.me.name.clone(),
                        identity: self.me.identity,
                    });
                }
            }
            GuestState::Joined(_) => {
                if self.beat.due(now, BEAT_PERIOD) {
                    let roster = self.roster_revision;
                    due.push(GuestMessage::Beat { token, roster });
                }
                for incoming in self.incoming.values_mut() {
                    if std::mem::take(&mut incoming.ack_due) {
                        let (transfer, have) = incoming.inbox.progress();
                        due.push(GuestMessage::ChunkAck {
                            token,
                            transfer,
                            have,
                        });
                    }
                }
                if let Some(outbox) = &self.outbox {
                    if self.resend.due(now) {
                        let chunks = outbox.missing();
                        due.extend(chunks.map(|chunk| GuestMessage::Chunk { token, chunk }));
                    }
                }
                let leap = self.leap;
                if leap != self.leap_acked {
                    let since = *self.leap_unheard.get_or_insert(now);
                    if now.saturating_sub(since) >= LEAP_PATIENCE {
                        self.leap_acked = leap;
                    }
                }
                let announced = leap == self.leap_acked;
                let report = self.track.due(now, !announced);
                due.extend(report.map(|report| match announced {
                    true => GuestMessage::Place { token, report },
                    false => GuestMessage::Reappear {
                        token,
                        leap,
                        report,
                    },
                }));
            }
            GuestState::Ended(_) => {}
        }
        for message in &due {
            self.send(message);
        }
    }
}
