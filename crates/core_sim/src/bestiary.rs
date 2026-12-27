//! Le bestiaire (spec 035, règles 1 à 17) : ce que le joueur a vraiment vu des bêtes d'un monde.
//!
//! - [`Gaze`] cumule le regard, relevé après relevé, et dit ce qu'il apprend ([`Noted`]) ;
//! - [`Journey`], « un voyage », garde une fiche par espèce rencontrée ([`Entry`]) ;
//! - [`Bestiary`] tient le voyage de la partie et son fichier (`bestiary/save.rs`) : c'est par lui
//!   seul qu'on écrit.
//!
//! Rien d'ici n'entre dans l'empreinte de la simulation ni n'influence une règle. Le corps d'une bête
//! (`creature_mesh::sheet`) n'est ici qu'une suite d'octets, copiée et jamais lue.
//!
//! Les seuils sont à régler en jouant.

mod save;

pub use save::{Header, ReadError, ENTRY_VERSION, JOURNEY_VERSION};

use crate::fauna::{Diet, Species, SpeciesTraits, Temperament, FAUNA_VERSION, MOST_GAP};
use crate::herds::Posture;
use crate::planet::PLANET_VERSION;
use crate::vitals::{DAWN, NIGHT};
use std::collections::{BTreeMap, BTreeSet};

/// Regard qu'il faut, et fenêtre où il se cumule (règle 1).
pub const ENOUGH_MS: u32 = 2_000;
pub const WINDOW_MS: u32 = 10_000;
/// Plus petite taille qui compte, en millièmes de la hauteur de l'écran, le jour et la nuit.
pub const LEAST_PM: u32 = 30;
pub const LEAST_PM_NIGHT: u32 = 60;
/// Une bête est approchée après tant de temps à cette distance ou moins (règle 7).
pub const NEAR_MM: i32 = 12_000;
pub const NEAR_ENOUGH_MS: u32 = 3_000;
/// Un relevé ne vaut pas plus : quatre par seconde sont attendus, et une image gelée n'est pas un
/// regard.
pub const MOST_READING_MS: u32 = 500;
/// Fiches d'un voyage (règle 17).
pub const MOST_ENTRIES: usize = 256;
/// Octets d'un nom, et de la clé d'un lieu, au plus.
pub const MOST_NAME: usize = 12;
const MOST_SITE: usize = 64;
/// Octets d'un corps ou d'une recette : leur longueur s'écrit sur deux octets.
const MOST_BYTES: usize = u16::MAX as usize;

/// Une bête posée et dans le cadre, au moment d'un relevé (règle 6).
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Sight {
    pub species: u32,
    pub diet: Diet,
    /// Hauteur à l'écran, en millièmes.
    pub size_pm: u32,
    /// Derrière le relief ou un tronc.
    pub hidden: bool,
    pub distance_mm: i32,
    /// `None`, ou [`Posture::Down`] : morte.
    pub posture: Option<Posture>,
    /// Elle vient voir le joueur. La posture ne le dit pas : « marche » vaut aussi pour une bête qui
    /// s'écarte.
    pub comes: bool,
}

/// Ce qui vient d'arriver avec une espèce.
#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord)]
pub enum Sign {
    /// Regardée assez longtemps (règle 1).
    Watched,
    /// Elle a frappé ou tué le joueur, ou il l'a tuée (règle 3).
    Fought,
    /// Il a touché son corps mort (règle 3).
    Touched,
    /// Aperçue vivante, si peu que ce soit (règle 9).
    Alive,
    Approached,
    /// Vue à table.
    Fed,
    /// Vue fuir, menacer, charger ou venir voir le joueur.
    Mood,
}

impl Sign {
    /// Fait entrer l'espèce au bestiaire. Les autres signes complètent une fiche, sans en ouvrir.
    fn meets(self) -> bool {
        matches!(self, Self::Watched | Self::Fought | Self::Touched)
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord)]
pub struct Noted {
    pub species: u32,
    pub sign: Sign,
}

/// Ce que le regard a déjà appris d'une espèce, pour la fiche qui s'ouvrira peut-être (règle 7).
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Memory {
    pub alive: bool,
    pub approached: bool,
    pub fed: bool,
    pub mood: bool,
}

/// Le regard du joueur, le temps d'une séance : rien ne s'en garde.
#[derive(Clone, Debug, Default)]
pub struct Gaze {
    now_ms: u64,
    regards: BTreeMap<u32, Regard>,
}

#[derive(Clone, Debug, Default)]
struct Regard {
    glances: Vec<Glance>,
    near_ms: u32,
    memory: Memory,
}

/// Un relevé qui a compté : `ms` millisecondes finies à `until_ms`.
#[derive(Clone, Copy, Debug)]
struct Glance {
    until_ms: u64,
    ms: u32,
}

impl Gaze {
    pub fn new() -> Self {
        Self::default()
    }

    /// Un relevé, `elapsed_ms` après le précédent. `clock` : l'heure de `Wild::clock`. L'ordre de
    /// `sights` ne change rien. Un signe revient à chaque relevé où il est vrai : [`Bestiary::note`] ne
    /// le retient qu'une fois.
    pub fn look(&mut self, elapsed_ms: u32, clock: u32, sights: &[Sight]) -> Vec<Noted> {
        let mut noted = Vec::new();
        if elapsed_ms == 0 {
            return noted;
        }
        self.now_ms = self.now_ms.saturating_add(elapsed_ms.into());
        let since = self.now_ms.saturating_sub(WINDOW_MS.into());
        for regard in self.regards.values_mut() {
            regard.glances.retain(|glance| glance.until_ms > since);
        }
        let ms = elapsed_ms.min(MOST_READING_MS);
        let least = if clock >= NIGHT {
            LEAST_PM_NIGHT
        } else {
            LEAST_PM
        };
        let visible = || sights.iter().filter(|s| !s.hidden);
        let kinds: BTreeSet<u32> = visible().map(|s| s.species).collect();
        // Espèce par espèce : une géante déjà connue n'empêche pas une nouvelle d'entrer, et deux
        // bêtes de la même espèce ne comptent pas double.
        for species in kinds {
            let regard = self.regards.entry(species).or_default();
            let mut signs = BTreeSet::new();
            let own = || visible().filter(move |s| s.species == species);
            let clear = || own().filter(move |s| s.size_pm >= least);
            if clear().next().is_some() {
                let until_ms = self.now_ms;
                regard.glances.push(Glance { until_ms, ms });
                if regard.seen_ms(since) >= u64::from(ENOUGH_MS) {
                    signs.insert(Sign::Watched);
                }
            }
            if own().any(|s| s.distance_mm <= NEAR_MM) {
                regard.near_ms = regard.near_ms.saturating_add(ms);
                if regard.near_ms >= NEAR_ENOUGH_MS {
                    signs.insert(Sign::Approached);
                }
            }
            for s in clear() {
                signs.extend(shown(s));
            }
            regard.memory.keep(&signs);
            noted.extend(signs.into_iter().map(|sign| Noted { species, sign }));
        }
        noted
    }

    /// À joindre à chaque [`Meeting`] : ce qui a été vu avant la rencontre ne se perd pas.
    pub fn memory(&self, species: u32) -> Memory {
        let regard = self.regards.get(&species);
        regard.map(|regard| regard.memory).unwrap_or_default()
    }
}

/// Ce qu'une bête bien en vue montre d'elle. Une morte ne montre rien.
fn shown(sight: &Sight) -> Vec<Sign> {
    let alive = sight.posture.filter(|posture| *posture != Posture::Down);
    let Some(posture) = alive else {
        return Vec::new();
    };
    let mut signs = vec![Sign::Alive];
    // Une chasseuse calme guette : seule la chasse montre ce qu'elle mange (règle 8).
    let table = if sight.diet == Diet::Hunter {
        Posture::Hunt
    } else {
        Posture::Graze
    };
    if posture == table {
        signs.push(Sign::Fed);
    }
    let told = matches!(posture, Posture::Flee | Posture::Threaten | Posture::Charge);
    if told || sight.comes {
        signs.push(Sign::Mood);
    }
    signs
}

impl Regard {
    /// Temps regardé depuis `since`. Un relevé à cheval sur le bord n'y compte que pour sa part.
    fn seen_ms(&self, since: u64) -> u64 {
        let part = |g: &Glance| u64::from(g.ms).min(g.until_ms.saturating_sub(since));
        self.glances.iter().map(part).sum()
    }
}

impl Memory {
    fn keep(&mut self, signs: &BTreeSet<Sign>) {
        self.alive |= signs.contains(&Sign::Alive);
        self.approached |= signs.contains(&Sign::Approached);
        self.fed |= signs.contains(&Sign::Fed);
        self.mood |= signs.contains(&Sign::Mood);
    }
}

/// Ce que le tirage a demandé : dans un voyage, c'est cela, une espèce (règle 13). Ni le numéro ni la
/// graine ne suffisent : une autre planète les redonne à une autre bête.
///
/// Un champ de plus change qui est qui : augmenter [`ENTRY_VERSION`].
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Identity {
    pub number: u32,
    /// La graine demandée, avant tout saut de graine.
    pub asked: u64,
    /// Milieu, graisse, fourrure, extrémités.
    pub climate: [u8; 4],
    pub traits: SpeciesTraits,
    /// De -1 à 1 : le corps ne garde qu'un cran de l'écart au joueur.
    level: i32,
}

impl Identity {
    pub fn new(number: u32, asked: u64, climate: [u8; 4], gap: i32, traits: SpeciesTraits) -> Self {
        Self {
            number,
            asked,
            climate,
            traits,
            level: gap.clamp(-1, 1),
        }
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Kind {
    pub identity: Identity,
    pub diet: Diet,
    pub temperament: Temperament,
    /// Écart au joueur, de -2 à +2.
    pub gap: i32,
}

impl Kind {
    /// `player_g` : la masse du joueur de référence de la partie, celle qui a donné ses traits au corps.
    pub fn of(species: &Species, gap: i32, player_g: u64) -> Self {
        let climate = [species.habitat, species.fat, species.fur, species.limbs];
        let traits = species.traits(gap, player_g);
        Self {
            identity: Identity::new(species.number, species.body_seed, climate, gap, traits),
            diet: species.diet,
            temperament: species.temperament,
            gap,
        }
    }
}

/// Où, quand, et qui était le joueur.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Moment {
    /// Jour de partie, à partir de 1.
    pub day: u32,
    /// Heure, en millièmes de la journée : voir [`hour_pm`].
    pub hour_pm: u16,
    pub province: u8,
    /// Le paysage, dans l'ordre de `planet::Biome`.
    pub biome: u8,
    /// Date réelle, en jours, donnée par Godot.
    pub date: u32,
    /// Hauteur et masse du joueur.
    pub height_mm: u32,
    pub mass_g: u64,
}

/// La plus tardive qui s'écrive.
const LAST_HOUR_PM: u16 = 999;

/// L'heure de `Wild::clock` en millièmes de la journée.
pub fn hour_pm(clock: u32) -> u16 {
    (clock.min(DAWN - 1) * 1_000 / DAWN) as u16
}

/// Une espèce sous les yeux du joueur : tout ce que sa fiche peut en retenir.
#[derive(Clone, Copy, Debug)]
pub struct Meeting<'a> {
    pub kind: Kind,
    pub name: &'a str,
    /// Les octets de sa fiche d'espèce, copiés tels quels.
    pub sheet: &'a [u8],
    /// L'empreinte de cette fiche **sans** son `SPECIES_VERSION` : la même bête, relue par un autre
    /// jeu, n'est pas une forme nouvelle. Gardée dans le fichier : son calcul ne change plus.
    pub look: u64,
    /// Ce que [`Gaze::memory`] en sait déjà.
    pub memory: Memory,
    pub mother: Option<Identity>,
    pub moment: Moment,
}

/// Une observation, acquise une fois pour toutes (règle 7).
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Lesson {
    Met = 0,
    Approached = 1,
    Fed = 2,
    Mood = 3,
}

const LESSONS: usize = 4;

/// Un corps vu : sa fiche d'espèce, et l'empreinte qui le reconnaît ([`Meeting::look`]).
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Form {
    pub look: u64,
    pub sheet: Vec<u8>,
}

/// Ce que le joueur a vu d'une espèce.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Entry {
    pub kind: Kind,
    /// Celui du premier jour, pour toujours (règle 15).
    pub name: String,
    pub first: Moment,
    /// `PLANET_VERSION` et `FAUNA_VERSION` de ce jour-là : la province ne se lit qu'avec la sienne.
    pub planet_version: u32,
    pub fauna_version: u32,
    /// Vue vivante au moins une fois.
    pub alive: bool,
    pub mother: Option<Identity>,
    /// Le jour où l'espèce a disparu, si la partie l'a su. La revoir vivante l'efface (règle 10).
    pub extinct: Option<u32>,
    /// La première forme vue.
    pub first_form: Form,
    /// La dernière forme différente de la première, et le jour où elle est apparue (règle 14).
    pub last_form: Option<(u32, Form)>,
    learned: [Option<u32>; LESSONS],
}

impl Entry {
    /// Le jour où cette observation a été acquise.
    pub fn learned(&self, lesson: Lesson) -> Option<u32> {
        self.learned[lesson as usize]
    }

    /// Sa voix se réécoute : approchée, et vue autrement que morte (règle 9).
    pub fn has_voice(&self) -> bool {
        self.alive && self.learned(Lesson::Approached).is_some()
    }

    /// La forme à montrer d'abord.
    pub fn form(&self) -> &Form {
        match &self.last_form {
            Some((_, form)) => form,
            None => &self.first_form,
        }
    }

    fn learn(&mut self, lesson: Lesson, day: u32) -> bool {
        let slot = &mut self.learned[lesson as usize];
        let is_new = slot.is_none();
        if is_new {
            *slot = Some(day);
        }
        is_new
    }

    fn revive(&mut self) -> bool {
        let is_new = !self.alive || self.extinct.is_some();
        self.alive = true;
        self.extinct = None;
        is_new
    }

    /// Une bête qui se montre est vivante.
    fn learn_alive(&mut self, lesson: Lesson, day: u32) -> bool {
        let revived = self.revive();
        self.learn(lesson, day) || revived
    }

    /// Une forme du milieu se perd ; revoir la première ne fait pas perdre la dernière.
    fn reshape(&mut self, met: &Meeting) -> bool {
        let is_known = met.look == self.first_form.look || met.look == self.form().look;
        if is_known || !is_storable(met.sheet) {
            return false;
        }
        self.last_form = Some((met.moment.day, Form::of(met)));
        true
    }
}

impl Form {
    fn of(met: &Meeting) -> Self {
        Self {
            look: met.look,
            sheet: met.sheet.to_vec(),
        }
    }
}

fn is_storable(bytes: &[u8]) -> bool {
    (1..=MOST_BYTES).contains(&bytes.len())
}

/// Ce qu'un signe a changé au voyage.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Change {
    Nothing,
    /// Une fiche s'est complétée, sans rien à dire à l'écran.
    Learned,
    /// Une bête est entrée : la phrase et le son sont pour elle.
    Entered,
    /// Le voyage est plein : rien ne s'efface, rien n'entre plus (règle 17).
    Full,
    /// La fiche d'espèce est vide ou démesurée : une faute de l'appelant.
    NoBody,
}

/// La parente d'une fiche (règle 11).
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Kin<'a> {
    None,
    /// Elle a une mère que le joueur n'a jamais vue.
    Unseen,
    Known(&'a Entry),
}

/// La clé d'un monde (règle 12), qui nomme son fichier : même graine, même lieu et même corps de
/// naissance, même voyage. `birth` : les octets de ce corps tels que la partie les garde, jamais
/// réécrits dans un autre format. Ce calcul ne change plus : il perdrait tous les voyages.
pub fn world_key(seed: u64, site: &str, birth: &[u8]) -> u64 {
    let mut bytes = seed.to_le_bytes().to_vec();
    bytes.extend((site.len() as u64).to_le_bytes());
    bytes.extend(site.as_bytes());
    bytes.extend(birth);
    save::sum(&bytes)
}

/// Le bestiaire de la partie en cours : son voyage, **ouvert** ou **scellé**. Un voyage scellé vient
/// d'un jeu plus récent ou d'un autre monde : rien ne le change, et [`Bestiary::save`] rend les octets
/// reçus. On ne peut donc pas écraser ce qu'on n'a pas su lire.
///
/// À l'appelant :
/// - ouvrir avec les octets du fichier, ou aucun **si le fichier n'existe pas** : un fichier présent
///   mais vide est abîmé, il ne s'ouvre pas ainsi ;
/// - à [`Damaged`], essayer la copie `.bak`, puis mettre le fichier de côté, et alors seulement ouvrir
///   sans octets ;
/// - juste après l'ouverture, lire la version des fiches d'espèce de [`Bestiary::journey`], que
///   `core_sim` ne lit pas : si l'une vient d'un jeu plus récent, appeler [`Bestiary::seal`].
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Bestiary {
    state: State,
}

#[derive(Clone, Debug, PartialEq, Eq)]
enum State {
    Open(Journey),
    Sealed(Vec<u8>),
}

/// Des octets tronqués, abîmés, ou qui ne sont pas un voyage.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Damaged;

impl Bestiary {
    /// `file` : le fichier du monde ; `None` s'il n'existe pas, et le voyage est neuf. Présent mais vide,
    /// il est abîmé. Le reste : comme [`world_key`].
    pub fn open(file: Option<&[u8]>, seed: u64, site: &str, birth: &[u8]) -> Result<Self, Damaged> {
        let fresh = Journey::new(seed, site, birth);
        let state = match file.map(|bytes| (Journey::load(bytes), bytes)) {
            None => State::Open(fresh),
            Some((Ok(journey), _)) if journey.key == fresh.key => State::Open(journey),
            Some((Ok(_) | Err(ReadError::Newer), bytes)) => State::Sealed(bytes.to_vec()),
            Some((Err(ReadError::Damaged), _)) => return Err(Damaged),
        };
        Ok(Self { state })
    }

    /// Scelle le voyage dans l'état où il est.
    pub fn seal(&mut self) {
        if let State::Open(journey) = &self.state {
            self.state = State::Sealed(journey.save());
        }
    }

    pub fn is_sealed(&self) -> bool {
        matches!(self.state, State::Sealed(_))
    }

    /// `None` : scellé.
    pub fn journey(&self) -> Option<&Journey> {
        match &self.state {
            State::Open(journey) => Some(journey),
            State::Sealed(_) => None,
        }
    }

    fn journey_mut(&mut self) -> Option<&mut Journey> {
        match &mut self.state {
            State::Open(journey) => Some(journey),
            State::Sealed(_) => None,
        }
    }

    /// Retient ce signe. Un même signe redit ne change plus rien.
    pub fn note(&mut self, sign: Sign, met: &Meeting) -> Change {
        (self.journey_mut()).map_or(Change::Nothing, |journey| journey.note(sign, met))
    }

    /// La recette du joueur, pour sa silhouette. Vrai si le voyage a changé.
    pub fn set_player(&mut self, recipe: &[u8]) -> bool {
        (self.journey_mut()).is_some_and(|journey| journey.set_player(recipe))
    }

    /// Cette partie sait que l'espèce a disparu ce jour-là (règle 10). Vrai si le voyage a changé.
    pub fn mark_extinct(&mut self, identity: &Identity, day: u32) -> bool {
        (self.journey_mut()).is_some_and(|journey| journey.mark_extinct(identity, day))
    }

    /// Les octets du fichier.
    pub fn save(&self) -> Vec<u8> {
        match &self.state {
            State::Open(journey) => journey.save(),
            State::Sealed(bytes) => bytes.clone(),
        }
    }
}

/// Un voyage : un monde, et les bêtes que le joueur y a vues, dans l'ordre des rencontres. Lu seul
/// ([`Journey::load`], pour le menu), il ne se change ni ne s'écrit : voir [`Bestiary`].
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Journey {
    key: u64,
    seed: u64,
    site: String,
    last_date: u32,
    player: Vec<u8>,
    entries: Vec<Entry>,
}

impl Journey {
    fn new(seed: u64, site: &str, birth: &[u8]) -> Self {
        Self {
            key: world_key(seed, site, birth),
            seed,
            site: cut(site, MOST_SITE).to_owned(),
            last_date: 0,
            player: Vec::new(),
            entries: Vec::new(),
        }
    }

    pub fn key(&self) -> u64 {
        self.key
    }

    pub fn seed(&self) -> u64 {
        self.seed
    }

    pub fn site(&self) -> &str {
        &self.site
    }

    /// Date réelle, en jours, de la dernière bête ou de la dernière forme rencontrée.
    pub fn last_date(&self) -> u32 {
        self.last_date
    }

    /// La recette du joueur la plus récente ; vide si elle n'a pas été donnée.
    pub fn player(&self) -> &[u8] {
        &self.player
    }

    pub fn entries(&self) -> &[Entry] {
        &self.entries
    }

    pub fn is_full(&self) -> bool {
        self.entries.len() >= MOST_ENTRIES
    }

    /// Le lien se complète seul : il se cherche à chaque lecture.
    pub fn mother_of(&self, entry: &Entry) -> Kin<'_> {
        let Some(mother) = entry.mother else {
            return Kin::None;
        };
        let found = self.entries.iter().find(|e| e.kind.identity == mother);
        found.map_or(Kin::Unseen, Kin::Known)
    }

    fn set_player(&mut self, recipe: &[u8]) -> bool {
        let is_new = is_storable(recipe) && self.player != recipe;
        if is_new {
            self.player = recipe.to_vec();
        }
        is_new
    }

    fn note(&mut self, sign: Sign, met: &Meeting) -> Change {
        let same = |entry: &Entry| entry.kind.identity == met.kind.identity;
        let Some(at) = self.entries.iter().position(same) else {
            return if sign.meets() {
                self.enter(sign, met)
            } else {
                Change::Nothing
            };
        };
        let entry = &mut self.entries[at];
        let day = met.moment.day;
        let changed = match sign {
            Sign::Watched => {
                let reshaped = entry.reshape(met);
                if reshaped {
                    self.last_date = self.last_date.max(met.moment.date);
                }
                reshaped
            }
            Sign::Fought | Sign::Alive => entry.revive(),
            Sign::Touched => false,
            Sign::Approached => entry.learn(Lesson::Approached, day),
            Sign::Fed => entry.learn_alive(Lesson::Fed, day),
            Sign::Mood => entry.learn_alive(Lesson::Mood, day),
        };
        if changed {
            Change::Learned
        } else {
            Change::Nothing
        }
    }

    fn enter(&mut self, sign: Sign, met: &Meeting) -> Change {
        if self.is_full() {
            return Change::Full;
        }
        if !is_storable(met.sheet) {
            return Change::NoBody;
        }
        self.last_date = self.last_date.max(met.moment.date);
        let Memory {
            alive,
            approached,
            fed,
            mood,
        } = met.memory;
        let day = |is_learned: bool| is_learned.then_some(met.moment.day);
        self.entries.push(Entry {
            kind: Kind {
                gap: met.kind.gap.clamp(-MOST_GAP, MOST_GAP),
                ..met.kind
            },
            name: cut(met.name, MOST_NAME).to_owned(),
            first: Moment {
                hour_pm: met.moment.hour_pm.min(LAST_HOUR_PM),
                ..met.moment
            },
            planet_version: PLANET_VERSION,
            fauna_version: FAUNA_VERSION,
            alive: alive || sign == Sign::Fought,
            mother: met.mother,
            extinct: None,
            first_form: Form::of(met),
            last_form: None,
            // Dans l'ordre de `Lesson`.
            learned: [day(true), day(approached), day(fed), day(mood)],
        });
        Change::Entered
    }

    fn mark_extinct(&mut self, identity: &Identity, day: u32) -> bool {
        let mut entries = self.entries.iter_mut();
        let found = entries.find(|e| e.kind.identity == *identity);
        let Some(entry) = found.filter(|e| e.extinct.is_none()) else {
            return false;
        };
        entry.extinct = Some(day);
        true
    }
}

/// Le début d'un texte, sans couper une lettre.
fn cut(text: &str, most: usize) -> &str {
    let end = (0..=most.min(text.len()))
        .rev()
        .find(|end| text.is_char_boundary(*end));
    &text[..end.unwrap_or(0)]
}
