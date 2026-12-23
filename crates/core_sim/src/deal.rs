//! La Donne (spec 012) : ce qui change d'une partie à l'autre, tiré de la graine de la partie.
//!
//! Module pur ; la rive en reçoit les chasseurs par [`crate::shore::Cast`]. Le pont l'appellera
//! ainsi :
//! - une fois par partie, [`Deal::draw`] avec la graine (64 bits), la clé du site, l'allure et
//!   « profil vierge » ; il garde le [`Deal`] tant que dure la partie ;
//! - à chaque aube, [`Deal::day`] avec le jour (à partir de 1) et les [`Candidates`] du site :
//!   listes ordonnées et stables, places en décimètres entiers. Il en sort des INDICES dans ces
//!   listes, l'événement du jour et celui du lendemain, et de quoi diriger la météo ;
//! - la sauvegarde ne garde que la graine, [`DEAL_VERSION`] et ces quatre entrées : tout se
//!   redéduit. Les empreintes servent à vérifier qu'une reprise retrouve la même Donne.
//!
//! Tout est en entiers. Chaque domaine a sa propre suite ([`seed_for`]) : ajouter un tirage dans
//! l'un ne décale pas les autres. Toutes les valeurs sont provisoires, à régler en jouant.

use crate::shore::{plenty, Kind, Temper, BITES_PER_PLANT, DAY_HUNGER, MEALS};
use crate::sites::site_number;
use crate::Rng;

/// À incrémenter dès qu'un tirage ou une table change : une partie en cours garde sa version.
pub const DEAL_VERSION: u32 = 2;

/// Les suites de nombres, une par domaine.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Domain {
    Species,
    Hunters,
    Bodies,
    Calendar,
    Weather,
    Food,
    Shelter,
    Finds,
    Pond,
}

impl Domain {
    const fn name(self) -> &'static str {
        match self {
            Self::Species => "species",
            Self::Hunters => "hunters",
            Self::Bodies => "bodies",
            Self::Calendar => "calendar",
            Self::Weather => "weather",
            Self::Food => "food",
            Self::Shelter => "shelter",
            Self::Finds => "finds",
            Self::Pond => "pond",
        }
    }
}

/// Graine d'un domaine. Mélange figé : FNV-1a 64 du nom du domaine, OU exclusif avec la graine de
/// partie, un tour de SplitMix64, OU exclusif avec le jour, un second tour.
///
/// `day` vaut 0 pour ce qui se tire une fois par partie. Deux domaines s'en servent comme d'un
/// rang : `Bodies` (rang du genre) et `Calendar` (tour du paquet).
pub fn seed_for(seed: u64, domain: Domain, day: u32) -> u64 {
    let mut tag = Fingerprint::new();
    for byte in domain.name().bytes() {
        tag.byte(byte);
    }
    let first = Rng::new(seed ^ tag.0).next_u64();
    Rng::new(first ^ u64::from(day)).next_u64()
}

/// L'année de la partie.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Year {
    Dry = 0,
    Wet = 1,
    Cold = 2,
    Mild = 3,
}

impl Year {
    /// Pousse des plantes, en pour cent.
    pub fn growth(self) -> i32 {
        match self {
            Self::Dry => 75,
            Self::Wet => 120,
            Self::Cold => 85,
            Self::Mild => 110,
        }
    }

    /// Écart de température, en dixièmes de degré, et poids des temps, en pour cent, dans l'ordre
    /// de `weather/climate.gd` : clair, nuageux, couvert, précipitation, tempête, orage, brouillard.
    fn weather(self) -> (i32, [i32; 7]) {
        match self {
            Self::Dry => (10, [140, 100, 70, 40, 70, 100, 60]),
            Self::Wet => (-5, [65, 100, 130, 180, 120, 130, 130]),
            Self::Cold => (-40, [100, 100, 110, 110, 120, 60, 110]),
            Self::Mild => (15, [110, 120, 100, 90, 50, 60, 90]),
        }
    }
}

/// Ce qui peut arriver un jour. Les effets sur la rive sont dans `shore/omens.rs`.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Event {
    // Le ciel.
    Aurora = 0,
    ShootingStar = 1,
    StarShower = 2,
    Meteorite = 3,
    Halo = 4,
    Rainbow = 5,
    ThickMist = 6,
    MoonlessNight = 7,
    DryStorm = 8,
    // L'eau.
    Flood = 9,
    LowWater = 10,
    // Le vivant.
    Bloom = 11,
    Herd = 12,
    Carcass = 13,
    InsectHatch = 14,
    // Le sol.
    EarlyFrost = 15,
    Rockfall = 16,
}

impl Event {
    pub const ALL: [Self; 17] = [
        Self::Aurora,
        Self::ShootingStar,
        Self::StarShower,
        Self::Meteorite,
        Self::Halo,
        Self::Rainbow,
        Self::ThickMist,
        Self::MoonlessNight,
        Self::DryStorm,
        Self::Flood,
        Self::LowWater,
        Self::Bloom,
        Self::Herd,
        Self::Carcass,
        Self::InsectHatch,
        Self::EarlyFrost,
        Self::Rockfall,
    ];

    /// Rend la journée plus dangereuse.
    pub fn is_hard(self) -> bool {
        matches!(
            self,
            Self::ThickMist
                | Self::MoonlessNight
                | Self::DryStorm
                | Self::Flood
                | Self::Carcass
                | Self::EarlyFrost
                | Self::Rockfall
        )
    }

    /// Ouvre ou ferme un passage.
    pub fn is_terrain(self) -> bool {
        matches!(self, Self::Flood | Self::LowWater | Self::Rockfall)
    }

    /// Admis dans la Donne d'accueil : beau ou généreux, rien qui dérange.
    fn is_welcoming(self) -> bool {
        !self.is_hard() && !matches!(self, Self::Meteorite | Self::Herd)
    }

    pub fn allowed_at(self, site: &str) -> bool {
        rules_of(site).is_some_and(|rules| !rules.no_events.contains(&self))
    }
}

/// Ce qu'un site refuse.
struct SiteRules {
    no_hunters: &'static [Kind],
    no_events: &'static [Event],
}

/// Table par site. Aurore au-dessus de 55° de latitude seulement ; pas de crue sans rivière, pas
/// d'éboulis sans pente, pas de halo ni de gel sous un climat chaud.
fn rules_of(site: &str) -> Option<SiteRules> {
    use Event::*;
    let (no_hunters, no_events): (&[Kind], &[Event]) = match site {
        "low_streets" => (&[], &[Aurora, Halo, EarlyFrost]),
        // Toujours gelée : le gel n'y est pas un événement, l'orage n'y vient pas.
        "meltwater_pool" => (&[], &[DryStorm, EarlyFrost]),
        // Ni couvert ni bête au bord d'une eau acide : rien où se tapir.
        "red_pit" => (&[Kind::Ambush], &[Aurora, Halo]),
        "chimneys" => (&[], &[DryStorm]),
        // Ni pluie, ni eau libre, ni pousse ; pas de couvert pour l'Affût.
        "brine" => (
            &[Kind::Ambush],
            &[
                Rainbow,
                DryStorm,
                Flood,
                LowWater,
                Bloom,
                Herd,
                InsectHatch,
                EarlyFrost,
            ],
        ),
        "sunken_marsh" => (&[], &[Aurora, Halo, EarlyFrost, Rockfall]),
        "white_lagoon" => (&[], &[Aurora, Halo, Flood, EarlyFrost, Rockfall]),
        "iridescent_slick" => (&[], &[Aurora, Rockfall]),
        // Haute forêt : pas de ciel ouvert pour l'Aplomb.
        "two_water_lake" => (&[Kind::Sky], &[Aurora, Halo, EarlyFrost]),
        // Un lac rond, sans rivière.
        "silent_ring" => (&[], &[Flood, LowWater, Herd]),
        _ => return None,
    };
    Some(SiteRules {
        no_hunters,
        no_events,
    })
}

/// Heures où un chasseur est le plus actif.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Watch {
    Day = 0,
    Dusk = 1,
    Night = 2,
    Dawn = 3,
}

/// Où il se tient de préférence.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Ground {
    Bank = 0,
    Thicket = 1,
    Open = 2,
    Height = 3,
}

impl Watch {
    /// Dans l'ordre de leurs codes.
    pub const ALL: [Self; 4] = [Self::Day, Self::Dusk, Self::Night, Self::Dawn];
}

impl Ground {
    /// Dans l'ordre de leurs codes.
    pub const ALL: [Self; 4] = [Self::Bank, Self::Thicket, Self::Open, Self::Height];
}

/// Un chasseur de la partie.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Hunter {
    pub kind: Kind,
    /// Pour le tirage du corps : ne dépend que de la graine de partie et du genre.
    pub body_seed: u64,
    pub watch: Watch,
    /// Durée de sa poursuite ou de son attente, en pour cent.
    pub patience: i32,
    pub ground: Ground,
    /// Premier jour où il chasse.
    pub enters: u32,
}

/// Ce qui est tiré une fois pour toute la partie.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Deal {
    pub version: u32,
    pub seed: u64,
    /// Rang du site, voir [`crate::sites`].
    pub site: u8,
    pub temper: Temper,
    /// Donne d'accueil.
    pub welcome: bool,
    pub year: Year,
    /// Deux ou trois, dans l'ordre d'entrée.
    pub hunters: Vec<Hunter>,
    /// Paquet d'événements, dans l'ordre des premiers jours. Épuisé, il est rebattu.
    pub pack: Vec<Event>,
}

/// Une place candidate : sa position ne sert qu'aux planchers.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Candidate {
    /// (x, z) en décimètres.
    pub at: [i32; 2],
    /// S'atteint depuis le départ sans traverser d'eau profonde.
    pub reachable: bool,
}

/// Les places du site, listes ordonnées et stables. Une liste vide ne rend aucun indice.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct Candidates {
    /// Départ du joueur, en décimètres.
    pub start: [i32; 2],
    /// Course que le corps tient sans s'essouffler, en décimètres par seconde.
    pub pace: i32,
    /// Baies, pousses, champignons : les sortes 0 à 2 de `ShoreConfig::plants`.
    pub plants: [Vec<Candidate>; 3],
    /// Mottes à tubercules.
    pub mounds: Vec<Candidate>,
    /// Mares croupies.
    pub foul: Vec<Candidate>,
    pub nests: Vec<Candidate>,
    /// Points d'eau sûrs.
    pub springs: Vec<Candidate>,
    /// Gîtes.
    pub dens: Vec<Candidate>,
}

/// De quoi diriger la météo du jour.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct DayWeather {
    pub seed: u64,
    /// À ajouter à la température du climat, en dixièmes de degré.
    pub warmth: i32,
    /// Multiplie les poids du climat, en pour cent, dans l'ordre de `weather/climate.gd`.
    pub weights: [i32; 7],
}

/// Une journée. Les listes portent des indices croissants dans celles de [`Candidates`].
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct DayDeal {
    pub day: u32,
    pub weather: DayWeather,
    pub event: Event,
    /// Pour l'annoncer la veille.
    pub tomorrow: Event,
    pub plants: [Vec<u32>; 3],
    pub mounds: Vec<u32>,
    pub foul: Vec<u32>,
    pub nests: Vec<u32>,
    pub springs: Vec<u32>,
    pub dens: Vec<u32>,
    /// Le gîte garanti atteignable.
    pub safe_den: Option<u32>,
    /// Planchers tenus : nourriture, eau sûre, gîte. Faux si les candidats du site n'y suffisent pas.
    pub floors: [bool; 3],
}

/// Longueur du paquet.
const PACK: usize = 8;
/// Plantes d'un premier jour, année neutre, allure Vive (la preuve en pose 130) ; et part de chaque sorte, en pour cent.
const PLANTS: i32 = 90;
const SHARES: [i32; 3] = [40, 35, 25];
/// Le premier jour, de quoi manger à moins de tant de secondes de course. Les distances sont à vol
/// d'oiseau : seuls trois quarts du rayon comptent, le reste va aux détours.
const NEAR_SECONDS: i32 = 40;
/// Faim que les plantes garanties couvrent. `DAY_HUNGER` est celle d'un corps qui marche à peine :
/// le trot coûte 110 %, la course 220 %, et le mêle-tout ne tire que 80 % d'une plante. Deux
/// journées, soit dix plantes, couvrent un effort moyen de 160 % chez le mêle-tout.
const RATION: i32 = DAY_HUNGER * 2;
/// Course supposée quand le corps n'est pas donné, en dm/s.
const PACE: i32 = 35;

impl Deal {
    /// La Donne d'une partie ; rien si la clé du site est inconnue.
    pub fn draw(seed: u64, site: &str, temper: Temper, welcome: bool) -> Option<Self> {
        let rules = rules_of(site)?;
        let mut allowed = Event::ALL.to_vec();
        allowed.retain(|event| !rules.no_events.contains(event));
        Self::draw_from(seed, site, temper, welcome, &allowed)
    }

    fn draw_from(
        seed: u64,
        site: &str,
        temper: Temper,
        welcome: bool,
        allowed: &[Event],
    ) -> Option<Self> {
        let rules = rules_of(site)?;
        // L'année d'abord : elle ne dépend pas du paquet.
        let mut rng = Rng::new(seed_for(seed, Domain::Calendar, 0));
        let year = if welcome {
            [Year::Wet, Year::Mild][rng.below(2) as usize]
        } else {
            [Year::Dry, Year::Wet, Year::Cold, Year::Mild][rng.below(4) as usize]
        };
        let mut deal = Self {
            version: DEAL_VERSION,
            seed,
            site: site_number(site)?,
            temper,
            welcome,
            year,
            hunters: hunters(seed, &rules, temper, welcome),
            pack: pack(&mut rng, temper, welcome, allowed),
        };
        deal.pack = deal.shuffled(0, None);
        Some(deal)
    }

    /// Le paquet battu pour un tour donné. Il commence par un événement doux, qui n'est pas
    /// `last` ; hors allure Rude, chaque événement dur vient juste après un doux.
    fn shuffled(&self, round: u32, last: Option<Event>) -> Vec<Event> {
        // La composition seule compte, pas l'ordre où elle est rangée.
        let mut cards = self.pack.clone();
        cards.sort_by_key(|event| *event as u8);
        let (hard, mut soft): (Vec<_>, Vec<_>) = cards.into_iter().partition(|e| e.is_hard());
        let mut rng = Rng::new(seed_for(self.seed, Domain::Calendar, round + 1));
        shuffle(&mut rng, &mut soft);
        if soft.len() > 1 && last == Some(soft[0]) {
            soft.swap(0, 1);
        }
        if self.temper == Temper::Harsh {
            let mut rest = soft.split_off(1);
            rest.extend(hard);
            shuffle(&mut rng, &mut rest);
            soft.extend(rest);
            return soft;
        }
        // Une place après chaque doux ; les durs en prennent chacun une.
        let mut slots: Vec<Option<Event>> = hard.into_iter().map(Some).collect();
        slots.resize(soft.len(), None);
        shuffle(&mut rng, &mut slots);
        soft.into_iter()
            .zip(slots)
            .flat_map(|(gentle, rough)| [Some(gentle), rough])
            .flatten()
            .collect()
    }

    /// Événements d'un jour et du lendemain, sans remise dans chaque tour du paquet.
    fn events(&self, day: u32) -> [Event; 2] {
        let whole = self.pack.len();
        let first = day as usize - 1;
        let mut order = self.pack.clone();
        for round in 1..=first / whole {
            order = self.shuffled(round as u32, order.last().copied());
        }
        let today = order[first % whole];
        let next = first + 1;
        if next.is_multiple_of(whole) {
            order = self.shuffled((next / whole) as u32, order.last().copied());
        }
        [today, order[next % whole]]
    }

    /// Une journée, à partir de 1 (0 compte pour 1).
    pub fn day(&self, day: u32, places: &Candidates) -> DayDeal {
        let day = day.clamp(1, 100_000);
        let [event, tomorrow] = self.events(day);
        let (warmth, mut weights) = self.year.weather();
        if tomorrow == Event::Flood {
            // La crue suit un jour de pluie.
            weights = [20, 60, 150, 500, 200, weights[5], weights[6]];
        }
        let weather = DayWeather {
            seed: seed_for(self.seed, Domain::Weather, day),
            warmth,
            weights,
        };

        let pace = if places.pace > 0 { places.pace } else { PACE };
        let radius = i64::from(pace.min(1_000) * NEAR_SECONDS * 3 / 4);
        let near = |c: &Candidate| {
            let [dx, dz] = [0, 1].map(|i| i64::from(c.at[i]) - i64::from(places.start[i]));
            // `i32` au carré, deux fois : tient dans un `i128`.
            i128::from(dx).pow(2) + i128::from(dz).pow(2) <= i128::from(radius).pow(2)
        };

        // Chaque genre a sa propre suite, dans un ordre figé : en ajouter un se fait à la fin.
        let mut food = Rng::new(seed_for(self.seed, Domain::Food, day));
        let mut own = || Rng::new(food.next_u64());
        let growth = self.year.growth();
        let plenty = plenty(day, self.temper);
        let total = PLANTS * growth * plenty / 10_000;
        let mut orders = [0, 1, 2].map(|kind| order(&mut own(), places.plants[kind].len()));
        let mut close = |ok: &dyn Fn(&Candidate) -> bool| ration(&mut orders, &places.plants, ok);
        let (needed, fed) = if day == 1 {
            close(&|c| c.reachable && near(c))
        } else {
            close(&|c| c.reachable)
        };
        let plants = [0, 1, 2].map(|kind| {
            let wanted = (total * SHARES[kind] / 100).max(1) as usize;
            taken(&orders[kind], wanted.max(needed[kind]))
        });

        let scaled = |base: i32| (base * growth * plenty / 10_000).max(1) as usize;
        let mounds = taken(&order(&mut own(), places.mounds.len()), scaled(8));
        // La maladie est une leçon du deuxième jour.
        let foul = match (day, self.year) {
            (1, _) => 0,
            (_, Year::Dry) => 4,
            _ => 2,
        };
        let foul = taken(&order(&mut own(), places.foul.len()), foul);
        let nests = taken(&order(&mut own(), places.nests.len()), scaled(4));
        let mut wells = order(&mut own(), places.springs.len());
        let sure = |c: &Candidate| c.reachable;
        let handy = |c: &Candidate| c.reachable && near(c);
        let watered = (day == 1 && lead(&mut wells, &places.springs, handy))
            || lead(&mut wells, &places.springs, sure);
        let springs = match self.year {
            Year::Dry => 2,
            Year::Wet => 4,
            _ => 3,
        };

        let mut shelter = Rng::new(seed_for(self.seed, Domain::Shelter, day));
        let count = shelter.range(2, 3) as usize;
        let mut dens = order(&mut shelter, places.dens.len());
        let housed = lead(&mut dens, &places.dens, sure);

        DayDeal {
            day,
            weather,
            event,
            tomorrow,
            plants,
            mounds,
            foul,
            nests,
            springs: taken(&wells, springs),
            safe_den: dens.first().copied().filter(|_| housed),
            dens: taken(&dens, count),
            floors: [fed, watered, housed],
        }
    }

    /// Empreinte stable de la Donne.
    pub fn fingerprint(&self) -> u64 {
        let mut print = Fingerprint::new();
        print.add(u64::from(self.version));
        print.add(self.seed);
        for value in [
            u64::from(self.site),
            self.temper as u64,
            u64::from(self.welcome),
            self.year as u64,
            self.hunters.len() as u64,
        ] {
            print.add(value);
        }
        for hunter in &self.hunters {
            print.add(hunter.kind as u64);
            print.add(hunter.body_seed);
            print.add(hunter.watch as u64);
            print.add(hunter.patience as u64);
            print.add(hunter.ground as u64);
            print.add(u64::from(hunter.enters));
        }
        print.list(self.pack.iter().map(|event| *event as u64));
        print.0
    }
}

impl DayDeal {
    /// Empreinte stable de la journée.
    pub fn fingerprint(&self) -> u64 {
        let mut print = Fingerprint::new();
        print.add(u64::from(self.day));
        print.add(self.weather.seed);
        print.add(self.weather.warmth as u64);
        print.list(self.weather.weights.iter().map(|w| *w as u64));
        print.add(self.event as u64);
        print.add(self.tomorrow as u64);
        let [a, b, c] = &self.plants;
        for list in [
            a,
            b,
            c,
            &self.mounds,
            &self.foul,
            &self.nests,
            &self.springs,
            &self.dens,
        ] {
            print.list(list.iter().map(|index| u64::from(*index)));
        }
        print.add(self.safe_den.map_or(u64::MAX, u64::from));
        print.list(self.floors.iter().map(|held| u64::from(*held)));
        print.0
    }
}

/// Qui chasse dans cette partie. La Coureuse ouvre toujours : c'est la seule qui soit à pied et
/// s'annonce de loin (décision 63).
fn hunters(seed: u64, rules: &SiteRules, temper: Temper, welcome: bool) -> Vec<Hunter> {
    let mut rng = Rng::new(seed_for(seed, Domain::Hunters, 0));
    let roll = rng.below(3);
    let gentle = welcome || temper == Temper::Calm;
    let open = |kind| !rules.no_hunters.contains(&kind);
    let kinds: &[Kind] = match (open(Kind::Ambush), open(Kind::Sky)) {
        (true, true) if gentle || roll == 0 => &[Kind::Runner, Kind::Ambush],
        (true, true) if roll == 1 => &[Kind::Runner, Kind::Sky],
        (true, true) => &[Kind::Runner, Kind::Ambush, Kind::Sky],
        (true, false) => &[Kind::Runner, Kind::Ambush],
        _ => &[Kind::Runner, Kind::Sky],
    };
    kinds
        .iter()
        .map(|&kind| {
            // Une suite par genre : le nombre de chasseurs ne change pas le penchant d'un autre.
            let mut rng = Rng::new(seed_for(seed, Domain::Hunters, 1 + kind as u32));
            let (watches, grounds, enters) = match kind {
                Kind::Runner => (
                    [Watch::Dusk, Watch::Night, Watch::Dawn],
                    [Ground::Bank, Ground::Thicket, Ground::Open],
                    1,
                ),
                Kind::Ambush => (
                    [Watch::Dusk, Watch::Night, Watch::Dawn],
                    [Ground::Bank, Ground::Bank, Ground::Thicket],
                    2,
                ),
                // Il ne chasse pas de nuit (`shore/beasts.rs`).
                Kind::Sky => (
                    [Watch::Day, Watch::Dusk, Watch::Dawn],
                    [Ground::Open, Ground::Height, Ground::Bank],
                    if gentle { 4 } else { 3 },
                ),
            };
            Hunter {
                kind,
                body_seed: seed_for(seed, Domain::Bodies, kind as u32),
                watch: watches[rng.below(3) as usize],
                patience: rng.range(70, if gentle { 100 } else { 130 }),
                ground: grounds[rng.below(3) as usize],
                enters,
            }
        })
        .collect()
}

/// Compose le paquet de la partie, sans l'ordonner.
fn pack(rng: &mut Rng, temper: Temper, welcome: bool, allowed: &[Event]) -> Vec<Event> {
    let (mut hard, mut soft): (Vec<Event>, Vec<Event>) = allowed.iter().partition(|e| e.is_hard());
    let most = match temper {
        _ if welcome => 0,
        Temper::Calm => 2,
        Temper::Brisk => 3,
        Temper::Harsh => 4,
    };
    if welcome {
        soft.retain(|event| event.is_welcoming());
    }
    shuffle(rng, &mut hard);
    shuffle(rng, &mut soft);
    hard.truncate(most);
    soft.truncate(PACK - hard.len());
    hard.extend(soft);
    hard
}

/// Mélange de Fisher-Yates.
fn shuffle<T>(rng: &mut Rng, list: &mut [T]) {
    for last in (1..list.len()).rev() {
        list.swap(last, rng.below(last as u32 + 1) as usize);
    }
}

/// Tous les indices d'une liste, battus.
fn order(rng: &mut Rng, count: usize) -> Vec<u32> {
    let mut all: Vec<u32> = (0..count as u32).collect();
    shuffle(rng, &mut all);
    all
}

/// Les premiers indices battus, remis en ordre croissant.
fn taken(order: &[u32], count: usize) -> Vec<u32> {
    let mut kept = order[..count.min(order.len())].to_vec();
    kept.sort_unstable();
    kept
}

/// Met en tête le premier candidat qui convient ; faux s'il n'y en a pas.
fn lead(order: &mut [u32], list: &[Candidate], fits: impl Fn(&Candidate) -> bool) -> bool {
    let found = order.iter().position(|i| fits(&list[*i as usize]));
    if let Some(place) = found {
        order[..=place].rotate_right(1);
    }
    found.is_some()
}

/// Met en tête de chaque sorte, à tour de rôle, assez de plantes qui conviennent pour manger une
/// journée ([`RATION`]). Rend combien par sorte, et si cela suffit.
fn ration(
    orders: &mut [Vec<u32>; 3],
    plants: &[Vec<Candidate>; 3],
    fits: &dyn Fn(&Candidate) -> bool,
) -> ([usize; 3], bool) {
    let mut counts = [0; 3];
    let mut food = 0;
    loop {
        let before = food;
        for kind in 0..3 {
            if food >= RATION {
                return (counts, true);
            }
            if lead(&mut orders[kind][counts[kind]..], &plants[kind], fits) {
                counts[kind] += 1;
                food += MEALS[kind].0 * i32::from(BITES_PER_PLANT);
            }
        }
        if food == before {
            return (counts, false);
        }
    }
}

/// FNV-1a 64, octets de poids faible d'abord.
struct Fingerprint(u64);

impl Fingerprint {
    fn new() -> Self {
        Self(0xCBF2_9CE4_8422_2325)
    }

    fn byte(&mut self, byte: u8) {
        self.0 = (self.0 ^ u64::from(byte)).wrapping_mul(0x0100_0000_01B3);
    }

    fn add(&mut self, value: u64) {
        value.to_le_bytes().into_iter().for_each(|b| self.byte(b));
    }

    fn list(&mut self, values: impl ExactSizeIterator<Item = u64>) {
        self.add(values.len() as u64);
        values.for_each(|value| self.add(value));
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::sites::SITE_KEYS;

    /// Un site d'essai : 60 à 200 places par genre sur 400 m de côté, un quart hors d'atteinte.
    fn places(site: u64) -> Candidates {
        let mut rng = Rng::new(site);
        let mut list = |count: u32| -> Vec<Candidate> {
            (0..count)
                .map(|_| Candidate {
                    at: [rng.range(-2_000, 2_000), rng.range(-2_000, 2_000)],
                    reachable: rng.below(4) > 0,
                })
                .collect()
        };
        Candidates {
            start: [0, 0],
            pace: 35,
            plants: [list(200), list(150), list(120)],
            mounds: list(60),
            foul: list(30),
            nests: list(60),
            springs: list(12),
            dens: list(8),
        }
    }

    const TEMPERS: [Temper; 3] = [Temper::Calm, Temper::Brisk, Temper::Harsh];

    #[test]
    fn same_seed_same_deal() {
        let run = || {
            let deal = Deal::draw(7, "sunken_marsh", Temper::Brisk, false).unwrap();
            let day = deal.day(3, &places(6));
            [deal.fingerprint(), day.fingerprint()]
        };
        let first = run();
        assert_eq!(first, run());
        // Valeurs témoins : si elles changent, les parties en cours changent. Le vouloir, monter
        // `DEAL_VERSION`, puis les remplacer.
        assert_eq!(
            first,
            [0xeec4_7348_3d4e_79a8, 0x9724_d616_2684_6427],
            "{first:#018x?}"
        );
        assert!(Deal::draw(7, "nowhere", Temper::Brisk, false).is_none());
    }

    #[test]
    fn every_site_keeps_its_floors_and_its_lessons() {
        for (rank, site) in SITE_KEYS.into_iter().enumerate() {
            let places = places(rank as u64);
            for seed in 0..200 {
                let temper = TEMPERS[seed as usize % 3];
                let welcome = seed % 5 == 0;
                let deal = Deal::draw(seed, site, temper, welcome).unwrap();
                assert!((2..=3).contains(&deal.hunters.len()));
                assert_eq!(
                    (deal.hunters[0].kind, deal.hunters[0].enters),
                    (Kind::Runner, 1)
                );
                assert!(deal.hunters[1..].iter().all(|h| h.enters > 1));
                let banned = rules_of(site).unwrap().no_hunters;
                assert!(deal.hunters.iter().all(|h| !banned.contains(&h.kind)));
                assert!(deal.pack.len() >= 3, "{site}: {:?}", deal.pack);

                let mut before: Option<DayDeal> = None;
                for day in 1..=20 {
                    let now = deal.day(day, &places);
                    let told = format!("{site}, seed {seed}, day {day}");
                    assert_eq!(now.floors, [true; 3], "{told}");
                    assert!(now.event.allowed_at(site), "{told}");
                    assert!(!(now.event.is_hard() && (day == 1 || welcome)), "{told}");
                    if let Some(before) = before {
                        assert_eq!(before.tomorrow, now.event, "{told}");
                        assert_ne!(before.event, now.event, "{told}");
                        let twice = before.event.is_hard() && now.event.is_hard();
                        assert!(!twice || temper == Temper::Harsh, "{told}");
                    }
                    // Les planchers, recomptés sur ce qui est vraiment retenu.
                    let mut food = 0;
                    for kind in 0..3 {
                        for index in &now.plants[kind] {
                            let c = places.plants[kind][*index as usize];
                            let [x, z] = c.at.map(i64::from);
                            let far = x * x + z * z > (35 * 40i64).pow(2);
                            if c.reachable && (day > 1 || !far) {
                                food += MEALS[kind].0 * 3;
                            }
                        }
                    }
                    assert!(food >= RATION, "{told}: {food}");
                    let sure = |i: &u32| places.springs[*i as usize].reachable;
                    assert!(now.springs.iter().any(sure), "{told}");
                    assert!((2..=3).contains(&now.dens.len()), "{told}");
                    let den = now.safe_den.unwrap();
                    assert!(now.dens.contains(&den) && places.dens[den as usize].reachable);
                    before = Some(now);
                }
            }
        }
    }

    /// Autant de plantes que la vraie rive (346), deux cents graines, cinq jours, l'allure la plus
    /// maigre : il en reste au moins 34, et de quoi manger cinq journées même au mêle-tout.
    #[test]
    fn the_leanest_day_still_feeds() {
        let mut places = places(1);
        for (list, count) in places.plants.iter_mut().zip([116, 115, 115]) {
            list.truncate(count);
        }
        let (mut fewest, mut leanest) = (usize::MAX, i32::MAX);
        for seed in 0..200 {
            let deal = Deal::draw(seed, "low_streets", Temper::Harsh, false).unwrap();
            for day in 1..=5 {
                let plants = deal.day(day, &places).plants;
                let food = |kind: usize| plants[kind].len() as i32 * MEALS[kind].0 * 3;
                fewest = fewest.min(plants.iter().map(Vec::len).sum());
                leanest = leanest.min((0..3).map(food).sum());
            }
        }
        assert!(fewest >= 34, "{fewest} plants");
        assert!(leanest * 80 / 100 >= DAY_HUNGER * 5, "{leanest}");
    }

    #[test]
    fn neighbour_seeds_differ() {
        let places = places(1);
        let draw = |seed| {
            let deal = Deal::draw(seed, "low_streets", Temper::Brisk, false).unwrap();
            let day = deal.day(1, &places);
            // Sans la graine de corps, qui diffère toujours : on compare ce qui se joue.
            let hunters = deal.hunters.iter();
            let hunters: Vec<_> = hunters
                .map(|h| (h.kind, h.watch, h.patience, h.ground))
                .collect();
            (hunters, (deal.year, deal.pack), day)
        };
        for seed in 0..200 {
            let (a, b) = (draw(seed), draw(seed + 1));
            let changes = [
                a.0 != b.0,
                a.1 != b.1,
                a.2.weather.seed != b.2.weather.seed,
                a.2.plants != b.2.plants,
                a.2.dens != b.2.dens,
            ];
            let count = changes.iter().filter(|c| **c).count();
            assert!(count >= 3, "seed {seed}: {changes:?}");
        }
    }

    /// La crue ne vient jamais dans la Saumure : elle joue l'événement ajouté.
    #[test]
    fn one_more_event_moves_neither_food_nor_hunters() {
        let places = places(5);
        let known: Vec<Event> = (Event::ALL.into_iter())
            .filter(|event| event.allowed_at("brine"))
            .collect();
        let more = [&known[..], &[Event::Flood]].concat();
        let mut moved = 0;
        for seed in 0..50 {
            let draw = |events: &[Event]| {
                Deal::draw_from(seed, "brine", Temper::Harsh, false, events).unwrap()
            };
            let (a, b) = (draw(&known), draw(&more));
            assert_eq!((a.year, &a.hunters), (b.year, &b.hunters));
            moved += u32::from(a.pack != b.pack);
            for day in 1..=5 {
                let (a, b) = (a.day(day, &places), b.day(day, &places));
                assert_eq!((a.plants, a.mounds, a.foul), (b.plants, b.mounds, b.foul));
                assert_eq!((a.springs, a.nests, a.dens), (b.springs, b.nests, b.dens));
                assert_eq!(a.weather.seed, b.weather.seed);
            }
        }
        assert!(moved > 0);
    }

    #[test]
    fn site_keys_and_numbers_match() {
        use crate::sites::{site_key, site_number};
        for (index, key) in SITE_KEYS.into_iter().enumerate() {
            assert_eq!(site_number(key), Some(index as u8 + 1));
            assert_eq!(site_key(index as u8 + 1), Some(key));
        }
        assert_eq!(
            (site_key(0), site_key(11), site_number("")),
            (None, None, None)
        );
    }
}
