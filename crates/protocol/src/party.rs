//! « La rencontre » : qui est là, avec quel corps, où, dans quel pays (spec 038, règles 9 à 19).
//!
//! Même enveloppe que les messages de la cellule (octet de version, octet de type, varints), avec
//! des types à part : un message de l'une n'est jamais lu comme un message de l'autre. Tout
//! décodage est borné et rend une [`DecodeError`].
//!
//! Le lien peut perdre, doubler et mélanger. Ce qui doit arriver est répété jusqu'à l'acquit : un
//! corps, en morceaux ([`Outbox`], [`Inbox`]), et la liste des présents ([`Roster`]), entière et
//! numérotée, dont le destinataire déduit les arrivées et les départs. Une place n'est jamais
//! répétée : la suivante la remplace.
//!
//! Une réapparition au loin (gîte, mort) a son message, `Reappear` : une place, avec un numéro qui
//! croît à chaque réapparition. L'invité l'envoie à la place de `Place` jusqu'à l'acquit de l'hôte.

use std::fmt;

use crate::wire::{DecodeError, Reader, Writer};
use crate::{MAX_CLIENT_MESSAGE, MAX_RECIPE_BYTES, PROTOCOL_VERSION};

/// Joueurs d'une partie, hôte compris.
pub const MAX_PARTY: usize = 4;
/// Numéro de l'hôte. Les invités reçoivent 2, 3… dans l'ordre d'entrée ; un numéro ne ressert
/// jamais dans la même partie.
pub const HOST_PLAYER: u32 = 1;
/// À la place d'un numéro de joueur : le corps fondateur du pays.
pub const FOUNDER: u32 = 0;
/// Octets UTF-8 d'un nom.
pub const MAX_NAME_BYTES: usize = 32;
/// Numéros d'une empreinte de pays.
pub const MAX_STAMP: usize = 16;
/// Recette d'un corps. La crate `server` vérifie que le format de `creature_core` y tient.
pub const MAX_BODY_RECIPE_BYTES: usize = 2_488;
/// Un [`PartyBody`] encodé : deux longueurs de deux octets, les recettes, la robe.
pub const MAX_TRANSFER_BYTES: usize = 2 + MAX_BODY_RECIPE_BYTES + 2 + MAX_RECIPE_BYTES + COAT_BYTES;
/// Octets utiles d'un morceau ; tous sont pleins, sauf le dernier.
pub const CHUNK_BYTES: usize = 448;
/// Départs rappelés dans une liste des présents.
pub const MAX_DEPARTURES: usize = 8;
/// Taille maximale d'un message de l'hôte : un seul datagramme, sans fragment.
pub const MAX_HOST_MESSAGE: usize = 1_100;
/// Choix de robe : teinte, motif, duvet, iris ; 0 = hérité.
pub const COAT_BYTES: usize = 4;

const MAX_CHUNKS: usize = MAX_TRANSFER_BYTES.div_ceil(CHUNK_BYTES);
// Les morceaux reçus tiennent dans un masque de 32 bits ; l'en-tête d'un morceau fait 18 octets.
const _: () = assert!(MAX_CHUNKS < 32 && CHUNK_BYTES + 18 < MAX_CLIENT_MESSAGE);

/// Empreinte du pays : les numéros de version de tout ce qui tire le monde, dans un ordre fixé par
/// l'appelant. Deux empreintes différentes ne donnent pas le même pays.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct WorldStamp(Vec<u32>);

impl WorldStamp {
    /// `None` au-delà de [`MAX_STAMP`] numéros.
    pub fn new(versions: &[u32]) -> Option<Self> {
        (versions.len() <= MAX_STAMP).then(|| Self(versions.to_vec()))
    }

    /// Empreinte d'une liste de longueur connue ; trop longue, elle ne compile pas.
    pub fn of<const N: usize>(versions: [u32; N]) -> Self {
        const { assert!(N <= MAX_STAMP) };
        Self(versions.to_vec())
    }

    pub fn versions(&self) -> &[u32] {
        &self.0
    }

    /// Rang du premier numéro qui diffère ou qui manque à l'une des deux.
    pub fn first_difference(&self, other: &Self) -> Option<usize> {
        let longest = self.0.len().max(other.0.len());
        (0..longest).find(|&i| self.0.get(i) != other.0.get(i))
    }

    fn write(&self, w: &mut Writer) {
        w.var(self.0.len() as u32);
        for &version in &self.0 {
            w.var(version);
        }
    }

    fn read(r: &mut Reader) -> Result<Self, DecodeError> {
        let count = r.count(MAX_STAMP, 1)?;
        let mut versions = Vec::with_capacity(count);
        for _ in 0..count {
            versions.push(r.var()?);
        }
        Ok(Self(versions))
    }
}

impl fmt::Display for WorldStamp {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        for (i, version) in self.0.iter().enumerate() {
            let dot = if i == 0 { "" } else { "." };
            write!(f, "{dot}{version}")?;
        }
        Ok(())
    }
}

/// Nom tel qu'il voyage : sans caractère de contrôle, coupé à [`MAX_NAME_BYTES`].
pub fn clean_name(name: &str) -> String {
    let mut out = String::new();
    for c in name.trim().chars().filter(|c| !c.is_control()) {
        if out.len() + c.len_utf8() > MAX_NAME_BYTES {
            break;
        }
        out.push(c);
    }
    out
}

fn write_name(w: &mut Writer, name: &str) {
    let name = clean_name(name);
    w.var(name.len() as u32);
    w.bytes.extend_from_slice(name.as_bytes());
}

fn read_name(r: &mut Reader) -> Result<String, DecodeError> {
    let name = std::str::from_utf8(r.bytes(MAX_NAME_BYTES)?);
    match name {
        Ok(name) if !name.chars().any(char::is_control) => Ok(name.to_owned()),
        _ => Err(DecodeError::Invalid("name")),
    }
}

fn write_u16(w: &mut Writer, v: u16) {
    w.bytes.extend_from_slice(&v.to_le_bytes());
}

fn read_u16(r: &mut Reader) -> Result<u16, DecodeError> {
    Ok(u16::from_le_bytes([r.u8()?, r.u8()?]))
}

fn write_u64(w: &mut Writer, v: u64) {
    w.bytes.extend_from_slice(&v.to_le_bytes());
}

fn read_u64(r: &mut Reader) -> Result<u64, DecodeError> {
    let (low, high) = (r.u32_fixed()?, r.u32_fixed()?);
    Ok(u64::from(low) | u64::from(high) << 32)
}

/// Où est un corps et comment il bouge. Rien que des entiers.
///
/// `x` vers l'est et `y` vers le sud sont les millimètres de `core_sim::Vec2`. Le monde se referme
/// d'est en ouest : l'écart entre deux `x` se prend par le plus court tour.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct BodyPlace {
    pub x: i32,
    pub y: i32,
    /// Hauteur des appuis dans le monde, en millimètres.
    pub height: i32,
    /// Cap en 65536e de tour autour de +Y ; 0 regarde +Z (le sud).
    pub heading: u16,
    /// Assiette (nez en haut) et inclinaison (vers les caps croissants), en 65536e de tour.
    pub pitch: i16,
    pub bank: i16,
    /// Vitesse le long du cap et vitesse verticale, en mm/s.
    pub speed: i32,
    pub rise: i32,
    /// Virage, en millièmes de radian par seconde.
    pub turn: i32,
    /// Somme des signes ci-dessous.
    pub signs: u8,
}

impl BodyPlace {
    /// À flot.
    pub const SWIMMING: u8 = 1;
    /// Sous la surface.
    pub const UNDER: u8 = 2;
    /// Voiles ouvertes : le corps est porté.
    pub const FLYING: u8 = 4;
    /// Le corps s'arme pour sauter.
    pub const COILING: u8 = 8;
    /// En l'air après un saut ou une chute, sans être porté.
    pub const JUMPING: u8 = 16;
    const SIGNS: u8 = 31;

    fn write(&self, w: &mut Writer) {
        w.point((self.x, self.y));
        w.var_signed(self.height);
        for v in [self.heading, self.pitch as u16, self.bank as u16] {
            write_u16(w, v);
        }
        for v in [self.speed, self.rise, self.turn] {
            w.var_signed(v);
        }
        w.u8(self.signs & Self::SIGNS);
    }

    fn read(r: &mut Reader) -> Result<Self, DecodeError> {
        let (x, y) = r.point()?;
        Ok(Self {
            x,
            y,
            height: r.var_signed()?,
            heading: read_u16(r)?,
            pitch: read_u16(r)? as i16,
            bank: read_u16(r)? as i16,
            speed: r.var_signed()?,
            rise: r.var_signed()?,
            turn: r.var_signed()?,
            signs: match r.u8()? {
                signs if signs <= Self::SIGNS => signs,
                _ => return Err(DecodeError::Invalid("signs")),
            },
        })
    }
}

/// Une place, datée par celui dont c'est le corps ; l'hôte la relaie telle quelle.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct PlaceReport {
    /// Croît à chaque envoi du même joueur, à partir de 1.
    pub seq: u32,
    /// Horloge de l'émetteur, en millisecondes : seuls les écarts ont un sens.
    pub at_ms: u32,
    pub place: BodyPlace,
}

impl PlaceReport {
    fn write(&self, w: &mut Writer) {
        w.var(self.seq);
        w.var(self.at_ms);
        self.place.write(w);
    }

    fn read(r: &mut Reader) -> Result<Self, DecodeError> {
        Ok(Self {
            seq: r.var()?,
            at_ms: r.var()?,
            place: BodyPlace::read(r)?,
        })
    }
}

/// Ce qui décrit un corps : des recettes, opaques ici, et un choix de robe. C'est la charge d'un
/// envoi en morceaux.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct PartyBody {
    pub recipe: Vec<u8>,
    /// Recette de la cellule d'où vient la robe ; vide si le corps n'en a pas.
    pub cell: Vec<u8>,
    pub coat: [u8; COAT_BYTES],
}

impl PartyBody {
    /// `None` si une recette est trop longue, ou celle du corps vide.
    pub fn encode(&self) -> Option<Vec<u8>> {
        let fits = (1..=MAX_BODY_RECIPE_BYTES).contains(&self.recipe.len())
            && self.cell.len() <= MAX_RECIPE_BYTES;
        if !fits {
            return None;
        }
        let mut w = Writer::default();
        for part in [&self.recipe, &self.cell] {
            w.var(part.len() as u32);
            w.bytes.extend_from_slice(part);
        }
        w.bytes.extend_from_slice(&self.coat);
        Some(w.bytes)
    }

    pub fn decode(bytes: &[u8]) -> Result<Self, DecodeError> {
        if bytes.len() > MAX_TRANSFER_BYTES {
            return Err(DecodeError::TooLarge);
        }
        let mut r = Reader::new(bytes);
        let recipe = r.bytes(MAX_BODY_RECIPE_BYTES)?.to_vec();
        if recipe.is_empty() {
            return Err(DecodeError::Invalid("body recipe"));
        }
        let body = Self {
            recipe,
            cell: r.bytes(MAX_RECIPE_BYTES)?.to_vec(),
            coat: [r.u8()?, r.u8()?, r.u8()?, r.u8()?],
        };
        r.finish()?;
        Ok(body)
    }
}

/// Morceau d'un envoi. Le rang et le total suffisent à savoir où il va et combien il pèse.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Chunk {
    /// Numéro de l'envoi chez son émetteur, à partir de 1 ; le plus grand est le plus récent.
    pub transfer: u32,
    pub index: u8,
    /// Octets de l'envoi entier.
    pub total: u16,
    pub bytes: Vec<u8>,
}

impl Chunk {
    /// Début du morceau dans l'envoi, si le rang, le total et la longueur s'accordent.
    fn offset(&self) -> Option<usize> {
        let total = usize::from(self.total);
        let start = usize::from(self.index) * CHUNK_BYTES;
        let sound = self.transfer > 0
            && total <= MAX_TRANSFER_BYTES
            && start < total
            && self.bytes.len() == CHUNK_BYTES.min(total - start);
        sound.then_some(start)
    }

    fn write(&self, w: &mut Writer) {
        debug_assert!(self.offset().is_some());
        w.var(self.transfer);
        w.u8(self.index);
        w.var(self.total.into());
        w.var(self.bytes.len() as u32);
        w.bytes.extend_from_slice(&self.bytes);
    }

    fn read(r: &mut Reader) -> Result<Self, DecodeError> {
        let chunk = Self {
            transfer: r.var()?,
            index: r.u8()?,
            total: u16::try_from(r.var()?).map_err(|_| DecodeError::TooLarge)?,
            bytes: r.bytes(CHUNK_BYTES)?.to_vec(),
        };
        match chunk.offset() {
            Some(_) => Ok(chunk),
            None => Err(DecodeError::Invalid("chunk")),
        }
    }
}

/// Masque de tous les morceaux d'un envoi de `total` octets.
fn full_mask(total: usize) -> u32 {
    (1u32 << total.div_ceil(CHUNK_BYTES)) - 1
}

/// Découpeur : garde un envoi jusqu'à ce que tous ses morceaux soient acquittés.
#[derive(Clone, Debug)]
pub struct Outbox {
    transfer: u32,
    bytes: Vec<u8>,
    acked: u32,
}

impl Outbox {
    /// `None` si l'envoi est vide, trop gros, ou numéroté 0.
    pub fn new(transfer: u32, bytes: Vec<u8>) -> Option<Self> {
        let fits = (1..=MAX_TRANSFER_BYTES).contains(&bytes.len());
        (transfer > 0 && fits).then_some(Self {
            transfer,
            bytes,
            acked: 0,
        })
    }

    pub fn transfer(&self) -> u32 {
        self.transfer
    }

    /// Morceaux pas encore acquittés, à renvoyer tant qu'il en reste.
    pub fn missing(&self) -> impl Iterator<Item = Chunk> + '_ {
        let chunks = self.bytes.chunks(CHUNK_BYTES).enumerate();
        chunks
            .filter(move |(i, _)| self.acked & (1u32 << *i) == 0)
            .map(move |(i, bytes)| Chunk {
                transfer: self.transfer,
                index: i as u8,
                total: self.bytes.len() as u16,
                bytes: bytes.to_vec(),
            })
    }

    /// `have` : masque des morceaux reçus. Vrai s'il en acquitte de nouveaux ; l'acquit d'un autre
    /// envoi est sans effet.
    pub fn acknowledge(&mut self, transfer: u32, have: u32) -> bool {
        let fresh = have & full_mask(self.bytes.len()) & !self.acked;
        if transfer != self.transfer || fresh == 0 {
            return false;
        }
        self.acked |= fresh;
        true
    }

    pub fn is_done(&self) -> bool {
        let full = full_mask(self.bytes.len());
        self.acked & full == full
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum ChunkError {
    /// Morceau d'un envoi déjà remplacé par un plus récent.
    Stale,
    /// Rang, total et longueur ne s'accordent pas, entre eux ou avec les morceaux d'avant.
    Incoherent,
}

/// Assembleur : un seul envoi à la fois, donc au plus [`MAX_TRANSFER_BYTES`] retenus par émetteur.
#[derive(Clone, Debug, Default)]
pub struct Inbox {
    /// 0 avant le premier morceau.
    transfer: u32,
    total: usize,
    have: u32,
    /// Vide une fois l'envoi rendu.
    bytes: Vec<u8>,
}

impl Inbox {
    /// Rend l'envoi quand il est entier, une seule fois. Un numéro plus grand abandonne l'envoi en
    /// cours ; doublons et désordre sont sans effet.
    pub fn accept(&mut self, chunk: &Chunk) -> Result<Option<Vec<u8>>, ChunkError> {
        let start = chunk.offset().ok_or(ChunkError::Incoherent)?;
        let total = usize::from(chunk.total);
        if chunk.transfer < self.transfer {
            return Err(ChunkError::Stale);
        }
        if chunk.transfer > self.transfer {
            *self = Self {
                transfer: chunk.transfer,
                total,
                have: 0,
                bytes: vec![0; total],
            };
        }
        if total != self.total {
            return Err(ChunkError::Incoherent);
        }
        let bit = 1u32 << chunk.index;
        if self.have & bit != 0 {
            return Ok(None);
        }
        let Some(target) = self.bytes.get_mut(start..start + chunk.bytes.len()) else {
            return Err(ChunkError::Incoherent);
        };
        target.copy_from_slice(&chunk.bytes);
        self.have |= bit;
        let whole = self.have == full_mask(self.total);
        Ok(whole.then(|| std::mem::take(&mut self.bytes)))
    }

    /// Envoi en cours ou fini, et masque des morceaux reçus : de quoi l'acquitter.
    pub fn progress(&self) -> (u32, u32) {
        (self.transfer, self.have)
    }
}

/// Un présent.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct PartyMember {
    pub player: u32,
    pub name: String,
    /// Identité stable d'une partie à l'autre (plus tard, celle de Steam). Annoncée par le joueur,
    /// jamais prouvée par ce protocole.
    pub identity: u64,
}

impl PartyMember {
    fn write(&self, w: &mut Writer) {
        w.var(self.player);
        write_name(w, &self.name);
        write_u64(w, self.identity);
    }

    fn read(r: &mut Reader) -> Result<Self, DecodeError> {
        let player = r.var()?;
        if player == FOUNDER {
            return Err(DecodeError::Invalid("player"));
        }
        Ok(Self {
            player,
            name: read_name(r)?,
            identity: read_u64(r)?,
        })
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Departure {
    /// Parti de lui-même.
    Left,
    /// Muet trop longtemps.
    Silent,
}

/// Liste des présents, hôte compris. Envoyée entière à chaque changement, jusqu'à l'acquit.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct Roster {
    /// Croît à chaque changement, à partir de 1.
    pub revision: u32,
    pub members: Vec<PartyMember>,
    /// Les derniers départs et leur raison, [`MAX_DEPARTURES`] au plus.
    pub departures: Vec<(u32, Departure)>,
}

impl Roster {
    fn write(&self, w: &mut Writer) {
        debug_assert!(self.members.len() <= MAX_PARTY && self.departures.len() <= MAX_DEPARTURES);
        w.var(self.revision);
        w.var(self.members.len() as u32);
        for member in &self.members {
            member.write(w);
        }
        w.var(self.departures.len() as u32);
        for &(player, reason) in &self.departures {
            w.var(player);
            w.u8(reason as u8);
        }
    }

    fn read(r: &mut Reader) -> Result<Self, DecodeError> {
        let revision = r.var()?;
        // Numéro, longueur du nom, identité.
        let count = r.count(MAX_PARTY, 10)?;
        let mut members = Vec::with_capacity(count);
        for _ in 0..count {
            members.push(PartyMember::read(r)?);
        }
        let count = r.count(MAX_DEPARTURES, 2)?;
        let mut departures = Vec::with_capacity(count);
        for _ in 0..count {
            let player = r.var()?;
            let reason = match r.u8()? {
                0 => Departure::Left,
                1 => Departure::Silent,
                _ => return Err(DecodeError::Invalid("departure")),
            };
            departures.push((player, reason));
        }
        Ok(Self {
            revision,
            members,
            departures,
        })
    }
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum PartyRefusal {
    /// Autre version du protocole : celle de l'hôte.
    WrongVersion {
        host: u8,
    },
    /// Autre pays : l'empreinte de l'hôte.
    OtherWorld {
        host: WorldStamp,
    },
    Full,
}

impl fmt::Display for PartyRefusal {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::WrongVersion { host } => write!(f, "host speaks protocol version {host}"),
            Self::OtherWorld { host } => write!(f, "host world is {host}"),
            Self::Full => write!(f, "party is full"),
        }
    }
}

/// De quoi refaire le pays, avec le corps fondateur qui suit en morceaux ([`FOUNDER`]).
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct PartyWorld {
    pub seed: u64,
    /// Rang du lieu de naissance, de 1 à 10 (`core_sim::sites`).
    pub site: u8,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct PartyWelcome {
    /// À rappeler dans chaque message.
    pub token: u32,
    pub player: u32,
    pub world: PartyWorld,
    pub host_place: Option<BodyPlace>,
    pub roster: Roster,
}

/// De l'invité à l'hôte. Toujours moins de [`MAX_CLIENT_MESSAGE`].
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum GuestMessage {
    /// Demande d'entrée, répétée jusqu'à la réponse.
    Join {
        stamp: WorldStamp,
        name: String,
        identity: u64,
    },
    /// Je suis là ; `roster` : dernière liste des présents reçue.
    Beat {
        token: u32,
        roster: u32,
    },
    /// Morceau de mon corps.
    Chunk {
        token: u32,
        chunk: Chunk,
    },
    /// Morceaux reçus d'un envoi de l'hôte.
    ChunkAck {
        token: u32,
        transfer: u32,
        have: u32,
    },
    Place {
        token: u32,
        report: PlaceReport,
    },
    /// Une place, la mienne depuis ma réapparition `leap` : elle peut être loin de la précédente.
    /// Tient lieu de `Place` jusqu'au [`HostMessage::ReappearAck`].
    Reappear {
        token: u32,
        /// À partir de 1 ; croît à chaque réapparition.
        leap: u32,
        report: PlaceReport,
    },
    Leave {
        token: u32,
    },
}

/// De l'hôte à l'invité. Toujours moins de [`MAX_HOST_MESSAGE`].
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum HostMessage {
    Welcome(PartyWelcome),
    Refused(PartyRefusal),
    Beat,
    Roster(Roster),
    /// Morceau du corps de `player`, ou du corps fondateur ([`FOUNDER`]).
    Chunk {
        player: u32,
        chunk: Chunk,
    },
    /// Morceaux reçus de l'envoi `transfer` du destinataire.
    ChunkAck {
        transfer: u32,
        have: u32,
    },
    /// L'envoi `transfer` est arrivé entier, mais ce n'est pas un corps valide.
    BodyRefused {
        transfer: u32,
    },
    Place {
        player: u32,
        report: PlaceReport,
    },
    /// Une place de `player`, depuis sa réapparition `leap`. Tient lieu de `Place` un moment : en
    /// perdre un ne perd pas la nouvelle.
    Reappear {
        player: u32,
        leap: u32,
        report: PlaceReport,
    },
    /// La dernière réapparition acceptée du destinataire.
    ReappearAck {
        leap: u32,
    },
    /// L'hôte ferme la partie.
    Ended,
    /// L'hôte ne connaît pas, ou plus, ce destinataire.
    Unknown,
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

// Types de message : 64 et plus pour l'invité, 96 et plus pour l'hôte. La cellule est sous 64.
const JOIN: u8 = 64;
const GUEST_BEAT: u8 = 65;
const GUEST_CHUNK: u8 = 66;
const GUEST_ACK: u8 = 67;
const GUEST_PLACE: u8 = 68;
const LEAVE: u8 = 69;
const GUEST_REAPPEAR: u8 = 70;
const WELCOME: u8 = 96;
const REFUSED: u8 = 97;
const HOST_BEAT: u8 = 98;
const ROSTER: u8 = 99;
const HOST_CHUNK: u8 = 100;
const HOST_ACK: u8 = 101;
const BODY_REFUSED: u8 = 102;
const HOST_PLACE: u8 = 103;
const ENDED: u8 = 104;
const UNKNOWN: u8 = 105;
const HOST_REAPPEAR: u8 = 106;
const REAPPEAR_ACK: u8 = 107;

fn read_leap(r: &mut Reader) -> Result<u32, DecodeError> {
    match r.var()? {
        0 => Err(DecodeError::Invalid("leap")),
        leap => Ok(leap),
    }
}

impl GuestMessage {
    pub fn encode(&self) -> Vec<u8> {
        let with_token = |kind: u8, token: u32| {
            let mut w = header(kind);
            w.u32_fixed(token);
            w
        };
        let w = match self {
            Self::Join {
                stamp,
                name,
                identity,
            } => {
                let mut w = header(JOIN);
                stamp.write(&mut w);
                write_name(&mut w, name);
                write_u64(&mut w, *identity);
                w
            }
            Self::Beat { token, roster } => {
                let mut w = with_token(GUEST_BEAT, *token);
                w.var(*roster);
                w
            }
            Self::Chunk { token, chunk } => {
                let mut w = with_token(GUEST_CHUNK, *token);
                chunk.write(&mut w);
                w
            }
            Self::ChunkAck {
                token,
                transfer,
                have,
            } => {
                let mut w = with_token(GUEST_ACK, *token);
                w.var(*transfer);
                w.var(*have);
                w
            }
            Self::Place { token, report } => {
                let mut w = with_token(GUEST_PLACE, *token);
                report.write(&mut w);
                w
            }
            Self::Reappear {
                token,
                leap,
                report,
            } => {
                let mut w = with_token(GUEST_REAPPEAR, *token);
                w.var(*leap);
                report.write(&mut w);
                w
            }
            Self::Leave { token } => with_token(LEAVE, *token),
        };
        debug_assert!(w.bytes.len() < MAX_CLIENT_MESSAGE);
        w.bytes
    }

    pub fn decode(bytes: &[u8]) -> Result<Self, DecodeError> {
        let (kind, mut r) = open(bytes, MAX_CLIENT_MESSAGE)?;
        let message = match kind {
            JOIN => Self::Join {
                stamp: WorldStamp::read(&mut r)?,
                name: read_name(&mut r)?,
                identity: read_u64(&mut r)?,
            },
            GUEST_BEAT => Self::Beat {
                token: r.u32_fixed()?,
                roster: r.var()?,
            },
            GUEST_CHUNK => Self::Chunk {
                token: r.u32_fixed()?,
                chunk: Chunk::read(&mut r)?,
            },
            GUEST_ACK => Self::ChunkAck {
                token: r.u32_fixed()?,
                transfer: r.var()?,
                have: r.var()?,
            },
            GUEST_PLACE => Self::Place {
                token: r.u32_fixed()?,
                report: PlaceReport::read(&mut r)?,
            },
            GUEST_REAPPEAR => Self::Reappear {
                token: r.u32_fixed()?,
                leap: read_leap(&mut r)?,
                report: PlaceReport::read(&mut r)?,
            },
            LEAVE => Self::Leave {
                token: r.u32_fixed()?,
            },
            _ => return Err(DecodeError::Invalid("message type")),
        };
        r.finish()?;
        Ok(message)
    }
}

impl HostMessage {
    pub fn encode(&self) -> Vec<u8> {
        let w = match self {
            Self::Welcome(welcome) => {
                let mut w = header(WELCOME);
                w.u32_fixed(welcome.token);
                w.var(welcome.player);
                write_u64(&mut w, welcome.world.seed);
                w.u8(welcome.world.site);
                w.u8(welcome.host_place.is_some().into());
                if let Some(place) = &welcome.host_place {
                    place.write(&mut w);
                }
                welcome.roster.write(&mut w);
                w
            }
            Self::Refused(refusal) => {
                let mut w = header(REFUSED);
                match refusal {
                    PartyRefusal::WrongVersion { host } => {
                        w.u8(0);
                        w.u8(*host);
                    }
                    PartyRefusal::OtherWorld { host } => {
                        w.u8(1);
                        host.write(&mut w);
                    }
                    PartyRefusal::Full => w.u8(2),
                }
                w
            }
            Self::Beat => header(HOST_BEAT),
            Self::Roster(roster) => {
                let mut w = header(ROSTER);
                roster.write(&mut w);
                w
            }
            Self::Chunk { player, chunk } => {
                let mut w = header(HOST_CHUNK);
                w.var(*player);
                chunk.write(&mut w);
                w
            }
            Self::ChunkAck { transfer, have } => {
                let mut w = header(HOST_ACK);
                w.var(*transfer);
                w.var(*have);
                w
            }
            Self::BodyRefused { transfer } => {
                let mut w = header(BODY_REFUSED);
                w.var(*transfer);
                w
            }
            Self::Place { player, report } => {
                let mut w = header(HOST_PLACE);
                w.var(*player);
                report.write(&mut w);
                w
            }
            Self::Reappear {
                player,
                leap,
                report,
            } => {
                let mut w = header(HOST_REAPPEAR);
                w.var(*player);
                w.var(*leap);
                report.write(&mut w);
                w
            }
            Self::ReappearAck { leap } => {
                let mut w = header(REAPPEAR_ACK);
                w.var(*leap);
                w
            }
            Self::Ended => header(ENDED),
            Self::Unknown => header(UNKNOWN),
        };
        debug_assert!(w.bytes.len() < MAX_HOST_MESSAGE);
        w.bytes
    }

    pub fn decode(bytes: &[u8]) -> Result<Self, DecodeError> {
        let (kind, mut r) = open(bytes, MAX_HOST_MESSAGE)?;
        let message = match kind {
            WELCOME => Self::Welcome(PartyWelcome {
                token: r.u32_fixed()?,
                player: r.var()?,
                world: PartyWorld {
                    seed: read_u64(&mut r)?,
                    site: r.u8()?,
                },
                host_place: if r.flag()? {
                    Some(BodyPlace::read(&mut r)?)
                } else {
                    None
                },
                roster: Roster::read(&mut r)?,
            }),
            REFUSED => Self::Refused(match r.u8()? {
                0 => PartyRefusal::WrongVersion { host: r.u8()? },
                1 => PartyRefusal::OtherWorld {
                    host: WorldStamp::read(&mut r)?,
                },
                2 => PartyRefusal::Full,
                _ => return Err(DecodeError::Invalid("refusal")),
            }),
            HOST_BEAT => Self::Beat,
            ROSTER => Self::Roster(Roster::read(&mut r)?),
            HOST_CHUNK => Self::Chunk {
                player: r.var()?,
                chunk: Chunk::read(&mut r)?,
            },
            HOST_ACK => Self::ChunkAck {
                transfer: r.var()?,
                have: r.var()?,
            },
            BODY_REFUSED => Self::BodyRefused { transfer: r.var()? },
            HOST_PLACE => Self::Place {
                player: r.var()?,
                report: PlaceReport::read(&mut r)?,
            },
            HOST_REAPPEAR => Self::Reappear {
                player: r.var()?,
                leap: read_leap(&mut r)?,
                report: PlaceReport::read(&mut r)?,
            },
            REAPPEAR_ACK => Self::ReappearAck {
                leap: read_leap(&mut r)?,
            },
            ENDED => Self::Ended,
            UNKNOWN => Self::Unknown,
            _ => return Err(DecodeError::Invalid("message type")),
        };
        r.finish()?;
        Ok(message)
    }
}
