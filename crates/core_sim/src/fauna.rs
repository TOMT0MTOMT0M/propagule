//! La faune d'une planète (spec 018, sections 3 et 5) : quelles espèces vivent dans quelle
//! province, de quel niveau face au joueur, et comment elles réagissent à lui.
//!
//! Module pur, tout en entiers :
//! - [`Fauna::draw`], une fois par partie, avec la graine, les 32 provinces et celle où l'on naît ;
//! - [`gap_at`] et [`Species::traits`], à chaque cran du joueur ;
//! - [`react`], [`may_press`] et [`trust_after`], pendant la partie.
//!
//! Rien n'est écrit à la main pour un lieu : la graine et le climat décident de tout, y compris de
//! qui tient les trois garanties du lieu de naissance. Tirage provisoire : `eco_sim` remplacera la
//! source (lot E7d), pas l'interface. Toutes les valeurs sont à régler en jouant.

mod atlas;
mod names;
mod react;
mod spread;

pub use atlas::{births, province_at, provinces};
pub use react::{may_press, react, trust_after, Deed, Reaction, Scene, TRUST_HUNTER_CAP};

use crate::deal::{seed_for, Domain, Watch};
use crate::Rng;
use spread::Spot;

/// À incrémenter dès qu'un tirage ou une table change : une partie en cours garde sa version.
pub const FAUNA_VERSION: u32 = 4;

pub const COLUMNS: usize = 8;
pub const ROWS: usize = 4;
pub const PROVINCES: usize = COLUMNS * ROWS;

/// Espèces sur la planète, au plus (règle 12).
pub const MOST_SPECIES: usize = 56;
/// Places gardées tant que c'est possible : notre espèce et les trois rivales (règles 32 et 33).
pub const RESERVED: usize = 4;
/// Provinces d'une espèce, au plus (règle 18).
pub const MOST_PROVINCES: u32 = 4;

// Seuils calés sur les moyennes par province de dix planètes générées : le tableau est dans
// `docs/systemes/especes-du-monde.md`.

/// En dessous, la province est une glace (-5 °C de moyenne) : deux espèces y suffisent (règle 17).
pub const ICE_BELOW: i32 = 19;
/// Part de terre, en pour cent, sous laquelle deux espèces suffisent aussi.
pub const LEAST_LAND: i32 = 5;
/// Froid sous 8 °C, chaud au-dessus de 20 °C (°C = 0,8 x valeur - 20).
pub const COLD_BELOW: i32 = 35;
pub const HOT_ABOVE: i32 = 50;
/// Sec, humide, en altitude (7 vaut 49 m de moyenne sur la province : la plus haute est à 24).
pub const DRY_BELOW: i32 = 37;
pub const WET_ABOVE: i32 = 70;
pub const HIGH_ABOVE: i32 = 7;
/// Écart de température (24 °C), d'eau et d'altitude qu'une même espèce supporte d'une de ses
/// provinces à l'autre (règle 38).
pub const BEARS_HEAT: i32 = 30;
pub const BEARS_WATER: i32 = 50;
pub const BEARS_HEIGHT: i32 = 50;

/// Écart au joueur, au plus, dans les deux sens.
pub const MOST_GAP: i32 = 2;
/// Chances, en pour cent, de rester sur place et d'avancer de deux crans ; sinon un cran.
const STAYS_PC: u32 = 15;
const LEAPS_PC: u32 = 15;
/// Chance de départ à +2 pour l'espèce la plus forte, en pour cent par province d'éloignement
/// au-delà de la voisine, et son plafond : le danger grandit en s'éloignant (règle 23).
const FAR_DANGER_PC: u32 = 20;
const MOST_DANGER_PC: u32 = 60;
/// Masse face au joueur, en pour cent, de l'écart -2 à +2 (règle 7) : ce que pèse une bête dont la
/// taille se lit à l'œil. Les deux bouts sont provisoires (lot E5).
const MASS_PC: [(u64, u64); 5] = [(5, 20), (20, 60), (70, 180), (250, 800), (800, 1_600)];
/// Plus grande valeur de `size`, en quarts d'octave.
pub const MOST_SIZE: u8 = 48;
/// Décalage du rythme au sec et à l'humide, sur 31.
const PACE_SHIFT: i32 = 5;
/// Une espèce de nuit vit dans moins de lumière.
const NIGHT_SHADE: i32 = 30;

/// Une province, aux champs et aux échelles de `planet::Province` (0 à 100).
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Province {
    /// Part de terre. À 0, rien n'y vit.
    pub land: i32,
    pub temperature: i32,
    pub water: i32,
    pub light: i32,
    pub altitude: i32,
    /// 0 à 11, dans l'ordre des douze biomes de la règle 7 de la spec 017. Rendu tel quel dans
    /// [`Species::habitat`] ; seul le climat borne les traits.
    pub biome: u8,
    /// On passe à pied chez la voisine de l'est, puis chez celle du sud. Une espèce de terre ne
    /// traverse pas la mer.
    pub by_land: [bool; 2],
}

/// Climat du foyer d'une espèce : la moyenne de ses provinces.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Climate {
    pub temperature: i32,
    pub water: i32,
    pub light: i32,
    pub altitude: i32,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord)]
pub enum Diet {
    Grazer = 0,
    SmallPrey = 1,
    Hunter = 2,
    Scavenger = 3,
    Omnivore = 4,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord)]
pub enum Temperament {
    Fearful = 0,
    Territorial = 1,
    Hunting = 2,
    Sociable = 3,
}

/// Mêmes noms et mêmes échelles que `creature_mesh::fauna::SpeciesTraits`.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct SpeciesTraits {
    /// Quarts d'octave de masse, 0 à 48 : +4 double la masse.
    pub size: u8,
    /// 0 à 63.
    pub speed: u8,
    /// 0 à 63.
    pub defence: u8,
    /// Rythme du métabolisme, 0 à 31.
    pub tempo: u8,
    /// Part de chair dans la nourriture, 0 à 64.
    pub flesh: u8,
    /// Lumière où l'espèce vit, 0 à 100.
    pub light: u8,
}

/// Masse d'une taille en quarts d'octave : de 0,6 à 2 457 kg.
pub fn mass_g(size: u8) -> u64 {
    let size = u32::from(size.min(MOST_SIZE));
    (600 << (size / 4)) * [1_000, 1_189, 1_414, 1_682][size as usize % 4] / 1_000
}

/// Une espèce, telle que la partie la tire. Son numéro ne dit rien de son rôle.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Species {
    pub number: u32,
    /// Pour le tirage du corps ; se suit d'un numéro à l'autre.
    pub body_seed: u64,
    pub diet: Diet,
    pub temperament: Temperament,
    /// Écart au joueur au départ, de -2 à +2.
    pub start: i32,
    /// Avance toujours d'un cran, comme le joueur (règle 21).
    pub paced: bool,
    /// Provinces occupées, un bit chacune.
    pub range: u32,
    /// Province où elle est fondée, l'une des siennes, et le biome de celle-ci.
    pub cradle: usize,
    pub habitat: u8,
    pub home: Climate,
    /// Heures où elle est la plus active.
    pub active: Watch,
    /// De 0 à 3 : graisse, fourrure, longueur des extrémités (règle 37).
    pub fat: u8,
    pub fur: u8,
    pub limbs: u8,
    /// Place dans la fourchette de masse de son niveau, en pour mille.
    pub build: u32,
    /// Traits sans la taille, qui dépend du niveau : voir [`Species::traits`].
    pub nature: SpeciesTraits,
}

impl Species {
    /// Son nom, unique dans son monde. Se recalcule, jamais sauvegardé.
    pub fn name(&self) -> String {
        name_of(self.body_seed, self.number)
    }

    pub fn lives_in(&self, province: usize) -> bool {
        (self.range >> province) & 1 == 1
    }

    /// Traits complets à cet écart, face à un joueur de cette masse.
    pub fn traits(&self, gap: i32, player_g: u64) -> SpeciesTraits {
        SpeciesTraits {
            size: self.size(gap, player_g),
            ..self.nature
        }
    }

    /// Le niveau donne la fourchette (règle 7), l'espèce y garde sa place. Hors de l'échelle des
    /// tailles, la plus proche.
    fn size(&self, gap: i32, player_g: u64) -> u8 {
        let (low, high) = MASS_PC[(gap.clamp(-MOST_GAP, MOST_GAP) + MOST_GAP) as usize];
        let fits: Vec<u8> = (0..=MOST_SIZE)
            .filter(|size| (low * player_g..=high * player_g).contains(&(mass_g(*size) * 100)))
            .collect();
        match fits.len() {
            0 if mass_g(MOST_SIZE) * 100 < low * player_g => MOST_SIZE,
            0 => 0,
            count => fits[self.build as usize * count / 1_000],
        }
    }
}

/// Le nom de l'espèce `number`, dont le corps se tire avec `body_seed` : de quoi retrouver la graine
/// des corps de son monde, d'où partent tous ses noms.
pub fn name_of(body_seed: u64, number: u32) -> String {
    names::draw(body_seed.wrapping_sub(u64::from(number)), number)
}

/// La faune d'une partie.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Fauna {
    pub version: u32,
    pub seed: u64,
    /// Province de naissance.
    pub birth: usize,
    /// Rangées par numéro, à partir de 0.
    pub species: Vec<Species>,
    /// Vrai si la carte n'a pas permis de tenir toutes les règles sous [`MOST_SPECIES`].
    pub strained: bool,
}

/// Ce qui se tire, chacun avec sa suite.
#[derive(Clone, Copy)]
enum Topic {
    Spread = 1,
    Diets = 2,
    Birth = 3,
    Bodies = 4,
    Nature = 5,
    Drift = 6,
    Names = 7,
}

fn topic_seed(seed: u64, topic: Topic, number: u32) -> u64 {
    seed_for(seed, Domain::Species, ((topic as u32) << 16) | number)
}

impl Fauna {
    /// `None` si la province de naissance n'existe pas ou n'a pas de terre.
    pub fn draw(seed: u64, provinces: &[Province; PROVINCES], birth: usize) -> Option<Self> {
        if provinces.get(birth)?.land <= 0 {
            return None;
        }
        let mut rng = Rng::new(topic_seed(seed, Topic::Spread, 0));
        let (spots, settled) = spread::draw(&mut rng, provinces, birth);
        let mut rng = Rng::new(topic_seed(seed, Topic::Diets, 0));
        let full = spread::Tables::of(provinces, birth).full;
        let (diets, all_fed) = diets(&mut rng, &spots, full, birth);

        let first_body = topic_seed(seed, Topic::Bodies, 0);
        let mut species: Vec<Species> = spots
            .iter()
            .zip(diets)
            .zip(0..)
            .map(|((spot, diet), number)| {
                let mut rng = Rng::new(topic_seed(seed, Topic::Nature, number));
                Species {
                    number,
                    body_seed: first_body.wrapping_add(u64::from(number)),
                    ..shape(&mut rng, spot, diet, provinces)
                }
            })
            .collect();
        let mut rng = Rng::new(topic_seed(seed, Topic::Birth, 0));
        keep_pace(&mut rng, &mut species, birth);
        Some(Self {
            version: FAUNA_VERSION,
            seed,
            birth,
            species,
            strained: !(settled && all_fed),
        })
    }

    pub fn living_in(&self, province: usize) -> impl Iterator<Item = &Species> {
        self.species.iter().filter(move |s| s.lives_in(province))
    }

    pub fn fingerprint(&self) -> u64 {
        let mut print = Rng::new(self.seed ^ u64::from(self.version)).next_u64();
        let mut add = |value: u64| print = Rng::new(print ^ value).next_u64();
        add(self.birth as u64);
        add(u64::from(self.strained));
        for s in &self.species {
            add(s.body_seed);
            for value in [
                s.number as i32,
                s.diet as i32,
                s.temperament as i32,
                s.start,
                i32::from(s.paced),
                s.range as i32,
                s.cradle as i32,
                i32::from(s.habitat),
                s.home.temperature,
                s.home.water,
                s.home.light,
                s.home.altitude,
                s.active as i32,
                i32::from(s.fat),
                i32::from(s.fur),
                i32::from(s.limbs),
                s.build as i32,
                i32::from(s.nature.speed),
                i32::from(s.nature.defence),
                i32::from(s.nature.tempo),
                i32::from(s.nature.flesh),
                i32::from(s.nature.light),
            ] {
                add(value as u64);
            }
        }
        print
    }
}

/// Écart d'une espèce au joueur, au cran `rung` de celui-ci : on rejoue ses pas (règle 21). Une
/// petite proie reste toujours plus faible que lui : c'est ce qui la définit.
pub fn gap_at(seed: u64, species: &Species, rung: u32) -> i32 {
    if species.paced {
        return species.start;
    }
    let most = if species.diet == Diet::SmallPrey {
        -1
    } else {
        MOST_GAP
    };
    let mut rng = Rng::new(topic_seed(seed, Topic::Drift, species.number));
    (0..rung).fold(species.start, |gap, _| {
        let step = match rng.below(100) {
            roll if roll < STAYS_PC => 0,
            roll if roll < STAYS_PC + LEAPS_PC => 2,
            _ => 1,
        };
        (gap + step - 1).clamp(-MOST_GAP, most)
    })
}

const DIETS: [Diet; 5] = [
    Diet::Grazer,
    Diet::SmallPrey,
    Diet::Hunter,
    Diet::Scavenger,
    Diet::Omnivore,
];
/// Poids de chaque régime dans le tirage, dans l'ordre de [`DIETS`].
const DIET_WEIGHTS: [u32; 5] = [35, 20, 20, 10, 15];
/// Tirages de régime par espèce. Chacun est refusé s'il ôte à une province son plancher.
const DIET_TURNS: usize = 25;

/// Un régime par espèce. Chaque province de `full` garde de quoi brouter, une petite proie et un
/// chasseur, les autres une bête à chasser (règle 17) ; faux si l'un manque quelque part. On part
/// d'une répartition qui tient, puis on la bat au hasard sans jamais la casser.
fn diets(rng: &mut Rng, spots: &[Spot], full: u32, birth: usize) -> (Vec<Diet>, bool) {
    let prey_layer = rng.below(2) as usize;
    let mut others = [1 - prey_layer, 2, 3];
    shuffle(rng, &mut others);
    let mut diets: Vec<Diet> = spots
        .iter()
        .map(|spot| match spot.layer {
            layer if layer == prey_layer => Diet::SmallPrey,
            layer if layer == others[0] => Diet::Hunter,
            _ => Diet::Grazer,
        })
        .collect();
    // Régimes absents dans ces provinces ; la province de naissance passe avant tout.
    let lacking = |diets: &[Diet], range: u32| -> u32 {
        spread::each(range)
            .map(|p| {
                let mut seen = 0_u32;
                for (spot, diet) in spots.iter().zip(diets) {
                    seen |= ((spot.range >> p) & 1) << *diet as u32;
                }
                let missing = if (full >> p) & 1 == 1 {
                    3 - (seen & 0b111).count_ones()
                } else {
                    u32::from(seen & 0b11 == 0)
                };
                missing * if p == birth { 100 } else { 1 }
            })
            .sum()
    };
    for _ in 0..spots.len() * DIET_TURNS {
        let one = rng.below(spots.len() as u32) as usize;
        let diet = DIETS[weighted(rng, &DIET_WEIGHTS)];
        // Une petite proie est plus faible que le joueur, au départ du moins.
        if diet == diets[one] || (diet == Diet::SmallPrey && spots[one].start >= 0) {
            continue;
        }
        let before = lacking(&diets, spots[one].range);
        let old = std::mem::replace(&mut diets[one], diet);
        if lacking(&diets, spots[one].range) > before {
            diets[one] = old;
        }
    }
    let peopled = spots.iter().fold(0, |set, spot| set | spot.range);
    let fed = lacking(&diets, peopled | full) == 0;
    (diets, fed)
}

/// Bornes des traits d'un régime : vitesse, défense, rythme, chair.
fn bounds(diet: Diet) -> [(i32, i32); 4] {
    match diet {
        Diet::Grazer => [(10, 42), (10, 48), (4, 18), (0, 4)],
        Diet::SmallPrey => [(28, 56), (0, 16), (15, 31), (0, 16)],
        Diet::Hunter => [(30, 60), (8, 36), (10, 26), (48, 64)],
        Diet::Scavenger => [(15, 45), (6, 30), (8, 20), (40, 60)],
        Diet::Omnivore => [(12, 46), (8, 40), (8, 24), (16, 40)],
    }
}

/// Poids des tempéraments d'un régime : craintive, territoriale, chasseuse, sociable (règle 26).
/// Seul un chasseur chasse, et il n'est jamais sociable.
fn manners(diet: Diet) -> [u32; 4] {
    match diet {
        Diet::Grazer => [40, 35, 0, 25],
        Diet::SmallPrey => [84, 0, 0, 16],
        Diet::Hunter => [0, 20, 80, 0],
        Diet::Scavenger => [42, 40, 0, 18],
        Diet::Omnivore => [27, 45, 0, 28],
    }
}

const TEMPERAMENTS: [Temperament; 4] = [
    Temperament::Fearful,
    Temperament::Territorial,
    Temperament::Hunting,
    Temperament::Sociable,
];

fn climate_of(provinces: &[Province; PROVINCES], range: u32) -> Climate {
    let mean = |field: fn(&Province) -> i32| {
        let total: i32 = spread::each(range).map(|p| field(&provinces[p])).sum();
        total / range.count_ones().max(1) as i32
    };
    Climate {
        temperature: mean(|p| p.temperature),
        water: mean(|p| p.water),
        light: mean(|p| p.light),
        altitude: mean(|p| p.altitude),
    }
}

/// Tire le caractère et les traits d'une espèce dans les bornes de son régime et de son climat
/// (règle 37). Le numéro et la graine du corps sont posés par l'appelant.
fn shape(rng: &mut Rng, spot: &Spot, diet: Diet, provinces: &[Province; PROVINCES]) -> Species {
    let home = climate_of(provinces, spot.range);
    let cold = home.temperature < COLD_BELOW;
    let hot = home.temperature > HOT_ABOVE;
    let dry = i32::from(home.water < DRY_BELOW);
    let wet = i32::from(home.water > WET_ABOVE);
    let high = i32::from(home.altitude > HIGH_ABOVE);
    // Au froid, au tempéré, au chaud.
    let by_heat = |values: [i32; 3]| values[if cold { 0 } else { 1 + usize::from(hot) }];
    // Deux valeurs possibles, de 0 à 3, à partir de la plus basse.
    let mut two = |lowest: i32| (lowest + rng.range(0, 1)).clamp(0, 3) as u8;
    let fat = two(by_heat([2, 1, 0]) + dry);
    let fur = two(by_heat([2, 1, 0]) + high - wet);
    let limbs = two(by_heat([0, 1, 2]) - high);

    let lightest = by_heat([500, 250, 0]);
    let build = rng.range(lightest, lightest + 499) as u32;
    // Jour, crépuscule, nuit, aube.
    let hours = if dry == 1 {
        [15, 35, 35, 15]
    } else {
        [55, 15, 15, 15]
    };
    let active = Watch::ALL[weighted(rng, &hours)];
    let temperament = TEMPERAMENTS[weighted(rng, &manners(diet))];
    let [speed, defence, tempo, flesh] = bounds(diet).map(|(low, high)| rng.range(low, high));
    let shade = if active == Watch::Night {
        NIGHT_SHADE
    } else {
        0
    };
    let light = home.light - shade + rng.range(-8, 8);
    let cradle = spread::each(spot.range)
        .nth(rng.below(spot.range.count_ones()) as usize)
        .unwrap_or_default();
    Species {
        number: 0,
        body_seed: 0,
        diet,
        temperament,
        start: spot.start,
        paced: false,
        range: spot.range,
        cradle,
        habitat: provinces[cradle].biome,
        home,
        active,
        fat,
        fur,
        limbs,
        build,
        nature: SpeciesTraits {
            size: 0,
            speed: speed as u8,
            defence: defence as u8,
            tempo: (tempo + (wet - dry) * PACE_SHIFT).clamp(0, 31) as u8,
            flesh: flesh as u8,
            light: light.clamp(0, 100) as u8,
        },
    }
}

/// Tire, parmi les espèces du lieu de naissance, les trois qui avancent comme nous (règle 21) :
/// une sociable d'abord, qui ne chasse pas, puis une plus faible et une plus forte. La plus forte
/// est un danger : chasseuse ou territoriale, jamais une bête qui fuit.
fn keep_pace(rng: &mut Rng, species: &mut [Species], birth: usize) {
    let fits: [fn(&Species) -> bool; 3] = [
        |s| s.start <= 0 && s.diet != Diet::Hunter,
        |s| s.start < 0,
        |s| s.start > 0,
    ];
    for (role, fits) in fits.into_iter().enumerate() {
        let mut able: Vec<&mut Species> = species
            .iter_mut()
            .filter(|s| s.lives_in(birth) && !s.paced && fits(s))
            .collect();
        let pick = rng.below(able.len() as u32) as usize;
        if let Some(chosen) = able.get_mut(pick) {
            chosen.paced = true;
            chosen.temperament = match (role, chosen.temperament) {
                (0, _) => Temperament::Sociable,
                (2, Temperament::Fearful | Temperament::Sociable) => Temperament::Territorial,
                (_, kept) => kept,
            };
        }
    }
}

/// Rang tiré selon des poids.
fn weighted(rng: &mut Rng, weights: &[u32]) -> usize {
    let mut roll = rng.below(weights.iter().sum());
    for (rank, weight) in weights.iter().enumerate() {
        if roll < *weight {
            return rank;
        }
        roll -= weight;
    }
    0
}

/// Mélange de Fisher-Yates.
fn shuffle<T>(rng: &mut Rng, list: &mut [T]) {
    for last in (1..list.len()).rev() {
        list.swap(last, rng.below(last as u32 + 1) as usize);
    }
}
