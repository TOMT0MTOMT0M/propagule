//! Écriture et lecture d'un voyage (spec 035, règles 26, 27 et 35).
//!
//! ```text
//! "PPBJ" | version u16 | clé u64 | graine u64 | lieu : longueur u8, octets
//! date de la dernière rencontre u32 | recette du joueur : longueur u16, octets | nombre de fiches u16
//! par fiche :
//!   version u16 | identité, 23 octets | nom : longueur u8, octets
//!   régime u8 | tempérament u8 | écart i8
//!   première rencontre : jour u32 | heure u16 | province u8 | paysage u8 | date u32
//!   PLANET_VERSION u32 | FAUNA_VERSION u32
//!   bits u8 : quatre observations, vue vivante, a une mère
//!   jour de chaque observation 4 x u32 | hauteur u32 et masse u64 du joueur
//!   mère : identité, 23 octets | éteinte u8, jour u32 | dernière forme présente u8, jour u32
//!   première forme | dernière forme, si présente
//! identité : numéro u32 | graine demandée u64 | climat 4 x u8 | niveau i8 | traits 6 x u8
//! forme : empreinte u64 | longueur u16 | octets
//! somme u64 : FNV-1a de tout ce qui précède
//! ```
//! Petit-boutiste. Ce qui est absent s'écrit à zéro. Dans toute version à venir, la somme reste au bout
//! et le numéro de version à sa place : on distingue ainsi un voyage plus récent d'un voyage abîmé.
//!
//! L'identité double une part de la fiche d'espèce : `core_sim` ne la lit pas, et il la faut pour
//! reconnaître une bête (règle 13).

use super::*;

/// À n'augmenter que si l'en-tête change de forme ; l'ancien se relit toujours.
pub const JOURNEY_VERSION: u16 = 1;
/// À augmenter si une fiche change de forme, si un code ou un bit s'ajoute, ou si la règle qui
/// reconnaît une espèce ([`Identity`]) change. L'ancienne se relit toujours : garder sa lecture, et
/// comparer ses octets à une écriture dans sa version ([`Journey::load`]).
pub const ENTRY_VERSION: u16 = 1;
const MAGIC: [u8; 4] = *b"PPBJ";

/// Bits d'une fiche, après ceux des observations.
const ALIVE: u8 = 1 << LESSONS;
const HAS_MOTHER: u8 = 1 << (LESSONS + 1);

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum ReadError {
    /// Écrit par un jeu plus récent : garder le fichier intact.
    Newer,
    /// Tronqué, abîmé, ou pas un voyage.
    Damaged,
}

/// Un code ne se réutilise jamais.
fn diet_code(diet: Diet) -> u8 {
    match diet {
        Diet::Grazer => 0,
        Diet::SmallPrey => 1,
        Diet::Hunter => 2,
        Diet::Scavenger => 3,
        Diet::Omnivore => 4,
    }
}

fn temperament_code(temperament: Temperament) -> u8 {
    match temperament {
        Temperament::Fearful => 0,
        Temperament::Territorial => 1,
        Temperament::Hunting => 2,
        Temperament::Sociable => 3,
    }
}

const DIETS: [Diet; 5] = [
    Diet::Grazer,
    Diet::SmallPrey,
    Diet::Hunter,
    Diet::Scavenger,
    Diet::Omnivore,
];
const TEMPERAMENTS: [Temperament; 4] = [
    Temperament::Fearful,
    Temperament::Territorial,
    Temperament::Hunting,
    Temperament::Sociable,
];

/// L'en-tête d'un voyage : ce que le menu montre sans ouvrir ses fiches (règle 34).
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Header {
    pub key: u64,
    pub seed: u64,
    pub site: String,
    pub last_date: u32,
    pub player: Vec<u8>,
    /// Nombre de fiches.
    pub count: usize,
}

impl Header {
    /// La somme se vérifie sur tout le fichier, mais aucune fiche n'est lue : un voyage qui s'annonce
    /// ici peut encore se refuser à [`Journey::load`].
    pub fn load(bytes: &[u8]) -> Result<Self, ReadError> {
        let mut from = unseal(bytes)?;
        Self::read(&mut from).ok_or(ReadError::Newer)
    }

    fn read(from: &mut Reader) -> Option<Self> {
        let header = Self {
            key: from.long()?,
            seed: from.long()?,
            site: from.text()?,
            last_date: from.whole()?,
            player: from.bytes()?,
            count: from.short()?.into(),
        };
        (header.count <= MOST_ENTRIES).then_some(header)
    }
}

impl Journey {
    pub(super) fn save(&self) -> Vec<u8> {
        let mut out = MAGIC.to_vec();
        out.extend(JOURNEY_VERSION.to_le_bytes());
        out.extend(self.key.to_le_bytes());
        out.extend(self.seed.to_le_bytes());
        push_text(&mut out, &self.site);
        out.extend(self.last_date.to_le_bytes());
        push_bytes(&mut out, &self.player);
        out.extend((self.entries.len() as u16).to_le_bytes());
        for entry in &self.entries {
            entry.write(&mut out);
        }
        out.extend(sum(&out).to_le_bytes());
        out
    }

    /// Lit une entrée non fiable, sans jamais paniquer. Pour la partie en cours, passer par
    /// [`Bestiary::open`].
    ///
    /// Sous une somme et une version justes, un contenu impossible vient d'un jeu plus récent, pas d'un
    /// fichier abîmé. Et ce qu'on ne saurait pas récrire au bit près ne se lit pas à peu près : un code,
    /// un bit ou un champ inconnu se perdrait à la prochaine écriture.
    pub fn load(bytes: &[u8]) -> Result<Self, ReadError> {
        let mut from = unseal(bytes)?;
        let read = Self::read(&mut from);
        let exact = read.filter(|journey| journey.save() == bytes);
        exact.ok_or(ReadError::Newer)
    }

    fn read(from: &mut Reader) -> Option<Self> {
        let Header {
            key,
            seed,
            site,
            last_date,
            player,
            count,
        } = Header::read(from)?;
        let mut entries: Vec<Entry> = Vec::new();
        for _ in 0..count {
            let entry = Entry::read(from)?;
            let twin = |e: &Entry| e.kind.identity == entry.kind.identity;
            if entries.iter().any(twin) {
                return None;
            }
            entries.push(entry);
        }
        Some(Self {
            key,
            seed,
            site,
            last_date,
            player,
            entries,
        })
    }
}

/// Ce qui suit la version, une fois la somme, la marque et la version vérifiées.
fn unseal(bytes: &[u8]) -> Result<Reader<'_>, ReadError> {
    let (body, told) = bytes.split_last_chunk::<8>().ok_or(ReadError::Damaged)?;
    if u64::from_le_bytes(*told) != sum(body) {
        return Err(ReadError::Damaged);
    }
    let mut from = Reader(body);
    if from.take::<4>() != Some(MAGIC) {
        return Err(ReadError::Damaged);
    }
    match from.short() {
        None | Some(0) => Err(ReadError::Damaged),
        Some(JOURNEY_VERSION) => Ok(from),
        Some(_) => Err(ReadError::Newer),
    }
}

impl Entry {
    fn write(&self, out: &mut Vec<u8>) {
        // Sans `..` : un champ ajouté ne passe pas inaperçu.
        let Self {
            kind,
            name,
            first,
            planet_version,
            fauna_version,
            alive,
            mother,
            extinct,
            first_form,
            last_form,
            learned,
        } = self;
        let Kind {
            identity,
            diet,
            temperament,
            gap,
        } = *kind;
        let Moment {
            day,
            hour_pm,
            province,
            biome,
            date,
            height_mm,
            mass_g,
        } = *first;
        out.extend(ENTRY_VERSION.to_le_bytes());
        identity.write(out);
        push_text(out, name);
        out.push(diet_code(diet));
        out.push(temperament_code(temperament));
        out.push(gap as i8 as u8);
        out.extend(day.to_le_bytes());
        out.extend(hour_pm.to_le_bytes());
        out.extend([province, biome]);
        out.extend(date.to_le_bytes());
        out.extend(planet_version.to_le_bytes());
        out.extend(fauna_version.to_le_bytes());
        let mut bits = 0u8;
        for (k, day) in learned.iter().enumerate() {
            bits |= u8::from(day.is_some()) << k;
        }
        bits |= if *alive { ALIVE } else { 0 };
        bits |= if mother.is_some() { HAS_MOTHER } else { 0 };
        out.push(bits);
        for day in learned {
            out.extend(day.unwrap_or(0).to_le_bytes());
        }
        out.extend(height_mm.to_le_bytes());
        out.extend(mass_g.to_le_bytes());
        mother.unwrap_or_default().write(out);
        push_day(out, *extinct);
        push_day(out, last_form.as_ref().map(|(day, _)| *day));
        first_form.write(out);
        if let Some((_, form)) = last_form {
            form.write(out);
        }
    }

    fn read(from: &mut Reader) -> Option<Self> {
        if from.short()? != ENTRY_VERSION {
            return None;
        }
        let identity = Identity::read(from)?;
        let name = from.text()?;
        let code = from.byte()?;
        let diet = DIETS.into_iter().find(|d| diet_code(*d) == code)?;
        let code = from.byte()?;
        let mut temperaments = TEMPERAMENTS.into_iter();
        let temperament = temperaments.find(|t| temperament_code(*t) == code)?;
        // Ramené : hors bornes, il ne se récrit pas pareil et le voyage est refusé.
        let gap = i32::from(from.byte()? as i8).clamp(-MOST_GAP, MOST_GAP);
        let mut first = Moment {
            day: from.whole()?,
            hour_pm: Some(from.short()?).filter(|hour| *hour <= LAST_HOUR_PM)?,
            province: from.byte()?,
            biome: from.byte()?,
            date: from.whole()?,
            ..Moment::default()
        };
        let planet_version = from.whole()?;
        let fauna_version = from.whole()?;
        let bits = from.byte()?;
        let mut learned = [None; LESSONS];
        for (k, slot) in learned.iter_mut().enumerate() {
            let day = from.whole()?;
            *slot = (bits & (1 << k) != 0).then_some(day);
        }
        // Une fiche s'ouvre toujours par une rencontre.
        learned[Lesson::Met as usize]?;
        first.height_mm = from.whole()?;
        first.mass_g = from.long()?;
        let mother = Identity::read(from)?;
        let extinct = from.day()?;
        let last_day = from.day()?;
        let first_form = Form::read(from)?;
        let last_form = match last_day {
            Some(day) => Some((day, Form::read(from)?)),
            None => None,
        };
        Some(Self {
            kind: Kind {
                identity,
                diet,
                temperament,
                gap,
            },
            name,
            first,
            planet_version,
            fauna_version,
            alive: bits & ALIVE != 0,
            mother: (bits & HAS_MOTHER != 0).then_some(mother),
            extinct,
            first_form,
            last_form,
            learned,
        })
    }
}

impl Identity {
    fn write(&self, out: &mut Vec<u8>) {
        let Self {
            number,
            asked,
            climate,
            traits,
            level,
        } = *self;
        let SpeciesTraits {
            size,
            speed,
            defence,
            tempo,
            flesh,
            light,
        } = traits;
        out.extend(number.to_le_bytes());
        out.extend(asked.to_le_bytes());
        out.extend(climate);
        out.push(level as i8 as u8);
        out.extend([size, speed, defence, tempo, flesh, light]);
    }

    fn read(from: &mut Reader) -> Option<Self> {
        let number = from.whole()?;
        let asked = from.long()?;
        let climate = from.take::<4>()?;
        let level = i32::from(from.byte()? as i8);
        let [size, speed, defence, tempo, flesh, light] = from.take::<6>()?;
        let traits = SpeciesTraits {
            size,
            speed,
            defence,
            tempo,
            flesh,
            light,
        };
        Some(Self::new(number, asked, climate, level, traits))
    }
}

impl Form {
    fn write(&self, out: &mut Vec<u8>) {
        out.extend(self.look.to_le_bytes());
        push_bytes(out, &self.sheet);
    }

    fn read(from: &mut Reader) -> Option<Self> {
        Some(Self {
            look: from.long()?,
            // Aucune fiche ne s'ouvre sans corps.
            sheet: Some(from.bytes()?).filter(|sheet| !sheet.is_empty())?,
        })
    }
}

/// Un texte de 255 octets au plus : [`cut`] y a veillé.
fn push_text(out: &mut Vec<u8>, text: &str) {
    out.push(text.len() as u8);
    out.extend(text.as_bytes());
}

/// Une longueur sur deux octets : [`is_storable`] y a veillé.
fn push_bytes(out: &mut Vec<u8>, bytes: &[u8]) {
    out.extend((bytes.len() as u16).to_le_bytes());
    out.extend(bytes);
}

fn push_day(out: &mut Vec<u8>, day: Option<u32>) {
    out.push(day.is_some().into());
    out.extend(day.unwrap_or(0).to_le_bytes());
}

/// Ce qui reste à lire. `None` : les octets manquent.
struct Reader<'a>(&'a [u8]);

impl Reader<'_> {
    fn take<const N: usize>(&mut self) -> Option<[u8; N]> {
        let (head, rest) = self.0.split_first_chunk()?;
        self.0 = rest;
        Some(*head)
    }

    fn byte(&mut self) -> Option<u8> {
        self.take().map(|[byte]| byte)
    }

    fn short(&mut self) -> Option<u16> {
        self.take().map(u16::from_le_bytes)
    }

    fn whole(&mut self) -> Option<u32> {
        self.take().map(u32::from_le_bytes)
    }

    fn long(&mut self) -> Option<u64> {
        self.take().map(u64::from_le_bytes)
    }

    fn slice(&mut self, len: usize) -> Option<Vec<u8>> {
        let (head, rest) = self.0.split_at_checked(len)?;
        self.0 = rest;
        Some(head.to_vec())
    }

    fn bytes(&mut self) -> Option<Vec<u8>> {
        let len = self.short()?;
        self.slice(len.into())
    }

    fn text(&mut self) -> Option<String> {
        let len = self.byte()?;
        String::from_utf8(self.slice(len.into())?).ok()
    }

    fn day(&mut self) -> Option<Option<u32>> {
        let is_there = self.byte()? != 0;
        let day = self.whole()?;
        Some(is_there.then_some(day))
    }
}

/// FNV-1a. Il nomme aussi les fichiers ([`world_key`]) : figé.
pub(super) fn sum(bytes: &[u8]) -> u64 {
    bytes.iter().fold(0xCBF2_9CE4_8422_2325, |sum, byte| {
        (sum ^ u64::from(*byte)).wrapping_mul(0x0000_0100_0000_01B3)
    })
}
