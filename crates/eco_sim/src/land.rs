//! Land mode: the wild beasts of a planet, province by province (spec 018, section 5 bis).
//!
//! The caller founds a [`Country`] with its provinces ([`Ground`]) and the species it drew
//! ([`Settler`]), then calls [`Country::dawn`] once per day of play. It reads back, for each species
//! and province, an [`index`](Country::index): the present number against the usual one, in
//! thousandths.
//!
//! Matter goes round: soil → grass → beasts → carrion → soil. Traits drive every rate through the
//! same genome and phenotype as the water. What differs from the water:
//! - the species are given, not selected. Founding balances the food web around them, as a
//!   mass-balance model does (Polovina 1984; Christensen and Pauly 1992): each species gets the
//!   foraging skill that lets it live where it was drawn. Everything after that is dynamics;
//! - each species limits itself (territories, disease), which leaves room for the others;
//! - grass grows more or less over a lap of 8 to 16 days, each province its own.
//!
//! After founding, the only draws are the length and strength of each lap, from the seed, the province
//! and the lap's rank. Every province is computed from the state at the start of the generation, so the
//! order of deaths never matters, nor that of species but for one thing: at equal index, the refuge goes
//! to the lowest number, and a band comes back from the lowest province.
//!
//! ```
//! use eco_sim::land::{Country, Diet, Floor, Ground, Settler};
//! let ground = Ground { land: 60, temperature: 45, water: 60, light: 60, next: 0, floor: Floor::Quarry };
//! let grazer = Settler {
//!     diet: Diet::Grazer, size: 18, speed: 20, defence: 20, tempo: 12, flesh: 0, light: 60,
//!     range: 1, kept: 0,
//! };
//! let mut country = Country::found(7, &[ground], &[grazer]).unwrap();
//! country.dawn(&[]);
//! assert!(country.index(0, 0) > 0);
//! ```

use crate::fixed::{frac, mul, ratio, ONE};
use crate::genome::{
    armour, bell, chase, Feeding, Genome, Phenotype, FEEDING_TOTAL, MAX_ABILITY, MAX_CLIMATE,
    MAX_DEFENCE, MAX_SPEED, MAX_TEMPO, MODES,
};
use crate::hash::{Fnv, FNV_START};
use crate::rng::{Rng, RNG_VERSION};

/// To raise as soon as a rule or a constant changes what a seed becomes.
pub const LAND_VERSION: u32 = 1;

/// Provinces and species of a country, at most.
pub const MOST_PROVINCES: usize = 32;
pub const MOST_SPECIES: usize = 64;
/// Largest `size`, in quarter octaves of mass: beasts grow bigger than cells.
pub const MOST_SIZE: u8 = 48;
/// Generations of one day of play. A body lives at a pace that falls with mass^1/4 (Kleiber): around a
/// big player, a fauna of giants would hardly change while he looks. So a generation is never longer than
/// that of the median beast around a player of 18 kg ([`MEDIAN_SIZE`]). Inside a fauna, the small still
/// live faster than the big, and a fauna of small beasts keeps its own faster pace.
pub const GENERATIONS_PER_DAWN: u32 = 10;
/// Thousandths of its norm that one species loses to the player in one province and one dawn, at most.
pub const MOST_TOLL: u32 = 200;
/// Highest index, in thousandths.
pub const MOST_INDEX: u32 = 3_000;
/// Index under which a sheltered species never falls.
pub const REFUGE: u32 = 50;

/// Founding runs rounds of this many generations, the longest grass cycle. Means are taken over whole
/// cycles, at the end of a round.
const ROUND: u32 = CYCLE[1] as u32;
/// First rounds, after which each skill is corrected towards the number the province was balanced
/// for; then rounds left alone, the last of which gives the norms.
const TUNING_ROUNDS: u32 = 4;
const CALM_ROUNDS: u32 = 4;
/// A species held under this index for this many dawns leaves the province.
const LEAN: u32 = 20;
const LEAN_DAWNS: u32 = 3;
/// It comes back after this many dawns at least, from a neighbour at least this thriving, as a band
/// of this many thousandths of the norm.
const AWAY_DAWNS: u32 = 5;
const THRIVING: u32 = 500;
const BAND: i64 = 100;

/// Grass a whole province of the best land can hold, in units of matter.
const PASTURE: i64 = 1 << 26;
/// Grass grows in laps: fat years, then lean ones. Length of a lap in generations, and strength in per
/// cent, drawn anew for each. While the country settles, laps are all alike, so that the norm is fair.
const CYCLE: [i32; 2] = [80, 160];
const SWING: [i32; 2] = [30, 40];
const SETTLING_SWING: i32 = 35;
/// Size of the median beast of the faunas the rates below were set on, around a player of 18 kg.
const MEDIAN_SIZE: u8 = 20;
/// Grass renewed per generation on bare ground, as a share of the pasture.
const GROWTH: i64 = frac(1, 6);
/// Grass that withers, carrion that rots, soil renewed by rain and dust, per generation.
const WITHERING: i64 = 64;
const ROT: i64 = 16;
const WEATHERING: i64 = 1_024;
/// This part of the pasture is out of reach of any mouth.
const STUBBLE: i64 = 16;
/// Part of the food that becomes flesh.
const ASSIMILATION: i64 = frac(72, 100);
/// Deaths of age per generation, and those a species inflicts on itself at its usual number. Both
/// follow the pace of its metabolism.
const AGEING: i64 = frac(1, 100);
const CROWDING: i64 = frac(3, 100);
/// Neither a stock nor a population loses more than this part in one go.
const MAX_REMOVAL: i64 = ONE / 2;
/// Bounds of the foraging skill set at founding.
const SKILL: [i64; 2] = [ONE / 8, 8 * ONE];
/// Whatever its size, a prey has its young and its sick.
const LEAST_CATCH: i64 = ONE / 32;

/// Grazing and scavenging borrow the slots of the water modes they resemble.
const GRASS: usize = Feeding::Absorption as usize;
const FLESH: usize = Feeding::Predation as usize;
const CARRION: usize = Feeding::Scavenging as usize;

#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord)]
pub enum Diet {
    Grazer = 0,
    SmallPrey = 1,
    Hunter = 2,
    Scavenger = 3,
    Omnivore = 4,
}

impl Diet {
    /// Share of the food it finds, against a grazer's, in per cent. At equal shares, bigger beasts are
    /// fewer but weigh more together (Damuth 1981).
    fn portion(self) -> i64 {
        match self {
            Diet::Grazer | Diet::SmallPrey => 100,
            Diet::Omnivore => 70,
            Diet::Hunter => 50,
            Diet::Scavenger => 25,
        }
    }

    /// Where the flesh in its food comes from.
    fn flesh_mode(self) -> usize {
        match self {
            Diet::Hunter | Diet::Omnivore => FLESH,
            Diet::Grazer | Diet::SmallPrey | Diet::Scavenger => CARRION,
        }
    }
}

/// What a province never loses, whatever happens (rules 17 and 61).
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Floor {
    /// Something that grazes, a small prey, something that hunts.
    Full,
    /// Something to hunt: a grazer or a small prey.
    Quarry,
}

impl Floor {
    /// Each set of diets must keep one species.
    fn needs(self) -> &'static [&'static [Diet]] {
        match self {
            Floor::Full => &[&[Diet::Grazer], &[Diet::SmallPrey], &[Diet::Hunter]],
            Floor::Quarry => &[&[Diet::Grazer, Diet::SmallPrey]],
        }
    }
}

/// A province, on the scales of `core_sim::fauna::Province` (0 to 100; anything else is clamped).
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Ground {
    /// Share of land; at 0, nothing lives there.
    pub land: i32,
    pub temperature: i32,
    pub water: i32,
    pub light: i32,
    /// Provinces a species can walk to and bear, one bit each. One way is enough.
    pub next: u32,
    pub floor: Floor,
}

/// A species as it was drawn. Its number is its rank in the list given to [`Country::found`].
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Settler {
    pub diet: Diet,
    /// Same scales as [`Genome`]; `size` up to [`MOST_SIZE`], `flesh` out of 64.
    pub size: u8,
    pub speed: u8,
    pub defence: u8,
    pub tempo: u8,
    pub flesh: u8,
    pub light: u8,
    /// Provinces it lives in, one bit each. It never settles elsewhere.
    pub range: u32,
    /// Provinces where it always finds refuge, required or not (the companions of rule 21).
    pub kept: u32,
}

/// Beasts killed by the player since the last dawn, in thousandths of the norm.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Toll {
    pub species: u32,
    pub province: usize,
    pub thousandths: u32,
}

#[derive(Clone, Debug, PartialEq, Eq)]
struct Species {
    settler: Settler,
    genome: Genome,
    phenotype: Phenotype,
}

#[derive(Clone, Debug, PartialEq, Eq)]
struct Province {
    ground: Ground,
    /// Grass at its fullest.
    pasture: i64,
    /// Where its laps are drawn from.
    seed: u64,
    /// The present lap: rank, generations gone, length, strength in per cent.
    lap: u32,
    turn: u32,
    length: u32,
    swing: i32,
    soil: i64,
    grass: i64,
    carrion: i64,
    /// Carrion at which a scavenger eats half its fill.
    carrion_half: i64,
}

/// One species in one province.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
struct Population {
    matter: i64,
    /// Mean matter once settled.
    norm: i64,
    /// Matter the province was balanced for.
    target: i64,
    /// Foraging skill, Q16.
    skill: i64,
    /// Reachable prey at which it eats half its fill.
    prey_half: i64,
    /// Dawns in a row spent under [`LEAN`].
    lean: u32,
    /// Dawns since it left; 0 while it is there.
    away: u32,
}

/// The state of the wild populations.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Country {
    generation: u64,
    dawns: u32,
    provinces: Vec<Province>,
    species: Vec<Species>,
    /// `populations[species * provinces + province]`; a population is real where the range says so.
    populations: Vec<Population>,
    imported: i64,
    exported: i64,
    /// Part of the imports that came as beasts from beyond the map, for want of anything to feed a refuge.
    strayed: i64,
    /// `catch[hunter * species + prey]`, from the genomes.
    catch: Vec<i64>,
    /// Species drawn in each province, in order, from the ranges.
    residents: Vec<Vec<usize>>,
    /// Size of the median species given at founding: it sets the pace of all, for good.
    median: u8,
}

impl Settler {
    fn genome(&self, home: [i64; 2]) -> Genome {
        let flesh = self.flesh.min(FEEDING_TOTAL);
        let mut feeding = [0; MODES];
        feeding[GRASS] = FEEDING_TOTAL - flesh;
        feeding[self.diet.flesh_mode()] += flesh;
        Genome {
            size: self.size.min(MOST_SIZE),
            speed: self.speed.min(MAX_SPEED),
            defence: self.defence.min(MAX_DEFENCE),
            tempo: self.tempo.min(MAX_TEMPO),
            feeding,
            temperature: home[0] as u8,
            temperature_tolerance: 25,
            light: self.light.min(MAX_CLIMATE),
            light_tolerance: 40,
            // The salt axis stands for the water a species needs.
            salinity: home[1] as u8,
            acidity: 50,
            respiration: MAX_ABILITY,
            scent: 0,
            detox: 0,
            repair: 0,
            anchor: 0,
        }
    }
}

impl Species {
    /// `median`: size of the median species of its fauna, whose generation is the unit of time.
    fn new(settler: Settler, home: [i64; 2], median: u8) -> Self {
        let genome = settler.genome(home);
        let paced = genome
            .size
            .saturating_sub(median.saturating_sub(MEDIAN_SIZE));
        let phenotype = Phenotype {
            mass: Phenotype::new(&genome).mass,
            ..Phenotype::new(&Genome {
                size: paced,
                // Drinking is free, salt was not.
                salinity: 0,
                ..genome.clone()
            })
        };
        Self {
            settler,
            genome,
            phenotype,
        }
    }

    fn lives_in(&self, province: usize) -> bool {
        (self.settler.range >> province) & 1 == 1
    }

    /// How well a province suits it, Q16. Its foraging skill makes up for the rest.
    fn fit(&self, ground: &Ground) -> i64 {
        let g = &self.genome;
        let width = |tolerance: u8| 15 + i64::from(tolerance);
        let heat = bell(
            g.temperature,
            width(g.temperature_tolerance),
            i64::from(ground.temperature),
        );
        let water = bell(g.salinity, 60, i64::from(ground.water));
        let light = bell(g.light, width(g.light_tolerance), i64::from(ground.light));
        mul(mul(heat, water), light).max(ONE / 4)
    }

    /// Losses per unit of matter: upkeep and deaths, Q16. `crowd` is its matter against its target.
    fn losses(&self, crowd: i64) -> [i64; 2] {
        let deaths = mul(
            self.phenotype.pace,
            AGEING + mul(CROWDING, crowd.min(8 * ONE)),
        );
        let scale = ratio(MAX_REMOVAL, self.phenotype.upkeep + deaths).min(ONE);
        [mul(self.phenotype.upkeep, scale), mul(deaths, scale)]
    }
}

/// How easily `hunter` takes `prey`, Q16: at best a prey about its own mass.
fn catchability(hunter: &Genome, prey: &Genome) -> i64 {
    if hunter.feeding[FLESH] == 0 {
        return 0;
    }
    let gap = i64::from(hunter.size) - i64::from(prey.size);
    // A bigger prey is soon out of the question, a smaller one is just a smaller meal.
    let reach = if gap < 0 { 10 } else { 40 };
    let off = gap.abs().min(reach);
    let fit = ONE - off * off * ONE / (reach * reach);
    mul(mul(fit.max(LEAST_CATCH), chase(hunter, prey)), armour(prey))
}

impl Province {
    fn new(ground: Ground, seed: u64, rank: usize) -> Self {
        let mut rng = Rng::new(seed ^ (rank as u64 + 1).wrapping_mul(0x9E6D_62D0_6F6A_9A9B));
        // Mix once: neighbouring seeds must not give neighbouring draws.
        let seed = rng.next_u64();
        let mut rng = Rng::new(seed);
        let length = rng.range(CYCLE[0], CYCLE[1]) as u32;
        let turn = rng.below(length);
        // Poor land feeds a fifth of the best one.
        let wealth = i64::from(ground.water.min(60) * ground.temperature.min(50))
            * i64::from(50 + ground.light / 2);
        let wealth = 20 + 80 * wealth / 300_000;
        let pasture = PASTURE * i64::from(ground.land) / 100 * wealth / 100;
        Self {
            ground,
            pasture,
            seed,
            lap: 0,
            turn,
            length,
            swing: SETTLING_SWING,
            soil: pasture,
            grass: pasture / 2,
            carrion: 0,
            carrion_half: 1,
        }
    }

    /// One generation further in the lap. Once the country is `settled`, each new lap is drawn from its
    /// rank alone.
    fn turn(&mut self, settled: bool) {
        self.turn += 1;
        if self.turn < self.length {
            return;
        }
        self.turn = 0;
        self.lap = self.lap.wrapping_add(1);
        if settled {
            let rank = u64::from(self.lap).wrapping_mul(0xD1B5_4A32_D192_ED03);
            let mut rng = Rng::new(self.seed ^ rank);
            let mut rng = Rng::new(rng.next_u64());
            self.length = rng.range(CYCLE[0], CYCLE[1]) as u32;
            self.swing = rng.range(SWING[0], SWING[1]);
        }
    }

    /// Fat and lean years: growth of the moment, Q16, 1 on average.
    fn season(&self) -> i64 {
        let gone = 400 * i64::from(self.turn) / i64::from(self.length);
        // Lean at both ends of the lap, fat in the middle, half of it on these plateaus.
        let wave = (2 * (100 - (gone - 200).abs())).clamp(-100, 100);
        ONE * (10_000 + i64::from(self.swing) * wave) / 10_000
    }

    /// Grass that grows this generation.
    fn growth(&self, season: i64) -> i64 {
        let bare = (self.pasture - self.grass).max(0);
        let fertile = ratio(self.soil, self.soil + self.pasture / 8);
        mul(mul(mul(bare, GROWTH), season), fertile).min(mul(self.soil, MAX_REMOVAL))
    }

    /// Grass within reach, and the amount at which a mouth takes half its fill.
    fn reachable_grass(&self) -> i64 {
        (self.grass - self.pasture / STUBBLE).max(0)
    }

    fn grass_half(&self) -> i64 {
        (self.pasture / 2 - self.pasture / STUBBLE).max(1)
    }
}

/// Provinces of a set, in order.
fn each(set: u32) -> impl Iterator<Item = usize> {
    (0..MOST_PROVINCES).filter(move |p| (set >> p) & 1 == 1)
}

/// `amount * part / whole`, without the rounding of a Q16 ratio: small shares of small groups count.
fn share_of(amount: i64, part: i64, whole: i64) -> i64 {
    (i128::from(amount) * i128::from(part) / i128::from(whole.max(1))) as i64
}

/// Part of a prey in sight: a rare one finds refuge, Q16.
fn exposure(matter: i64, target: i64) -> i64 {
    ratio(matter, matter + target / 4)
}

impl Country {
    /// Founds the country and lets it settle. `None` without a province, or beyond
    /// [`MOST_PROVINCES`] or [`MOST_SPECIES`]. Anything else out of scale is clamped, and a range over
    /// the sea ignored.
    pub fn found(seed: u64, grounds: &[Ground], settlers: &[Settler]) -> Option<Self> {
        if grounds.is_empty() || grounds.len() > MOST_PROVINCES || settlers.len() > MOST_SPECIES {
            return None;
        }
        let bits = |fits: &dyn Fn(usize) -> bool| -> u32 {
            (0..grounds.len())
                .filter(|&p| fits(p))
                .fold(0, |set, p| set | (1 << p))
        };
        let dry = bits(&|p| grounds[p].land > 0);
        let provinces: Vec<Province> = (0..grounds.len())
            .map(|p| {
                let given = grounds[p];
                let next = given.next | bits(&|q| (grounds[q].next >> p) & 1 == 1);
                let ground = Ground {
                    land: given.land.clamp(0, 100),
                    temperature: given.temperature.clamp(0, 100),
                    water: given.water.clamp(0, 100),
                    light: given.light.clamp(0, 100),
                    next: next & dry & !(1 << p),
                    floor: given.floor,
                };
                Province::new(ground, seed, p)
            })
            .collect();
        let mut sizes: Vec<u8> = settlers.iter().map(|s| s.size.min(MOST_SIZE)).collect();
        sizes.sort_unstable();
        let median = sizes.get(sizes.len() / 2).copied().unwrap_or(0);
        let species: Vec<Species> = settlers
            .iter()
            .map(|settler| {
                let range = settler.range & dry;
                let mean = |field: fn(&Ground) -> i32| {
                    let sum: i64 = (0..provinces.len())
                        .filter(|p| (range >> p) & 1 == 1)
                        .map(|p| i64::from(field(&provinces[p].ground)))
                        .sum();
                    sum / i64::from(range.count_ones().max(1))
                };
                let home = [mean(|g| g.temperature), mean(|g| g.water)];
                let kept = settler.kept & range;
                Species::new(
                    Settler {
                        range,
                        kept,
                        ..*settler
                    },
                    home,
                    median,
                )
            })
            .collect();
        let mut catch = Vec::with_capacity(species.len() * species.len());
        for (h, hunter) in species.iter().enumerate() {
            for (j, prey) in species.iter().enumerate() {
                // No species lives off itself.
                let catch_it = catchability(&hunter.genome, &prey.genome);
                catch.push(if h == j { 0 } else { catch_it });
            }
        }
        let residents = (0..provinces.len())
            .map(|p| {
                (0..species.len())
                    .filter(|&s| species[s].lives_in(p))
                    .collect()
            })
            .collect();
        let mut country = Self {
            generation: 0,
            dawns: 0,
            populations: vec![Population::default(); species.len() * provinces.len()],
            provinces,
            species,
            imported: 0,
            exported: 0,
            strayed: 0,
            catch,
            residents,
            median,
        };
        for p in 0..country.provinces.len() {
            country.balance(p);
        }
        country.imported = country.total_matter();
        country.settle();
        Some(country)
    }

    /// Sizes the populations of a province so that the grass feeds them all, and gives each species
    /// the skill that keeps it there.
    fn balance(&mut self, p: usize) {
        const UNIT: i64 = 1 << 24;
        let present = self.residents[p].clone();
        let n = present.len();
        let of = |i: usize| &self.species[present[i]];
        let ground = self.provinces[p].ground;
        // Matter before scaling, and share of each food.
        let stock: Vec<i64> = (0..n)
            .map(|i| {
                let portion = UNIT * of(i).settler.diet.portion() / 100;
                ratio(mul(portion, of(i).fit(&ground)), of(i).phenotype.pace)
            })
            .collect();
        let appetite: Vec<i64> = (0..n)
            .map(|i| of(i).phenotype.intake.iter().sum::<i64>().max(1))
            .collect();
        let part = |i: usize, mode: usize, food: i64| {
            mul(food, ratio(of(i).phenotype.intake[mode], appetite[i]))
        };
        let sight: Vec<i64> = stock.iter().map(|&b| mul(b, exposure(b, b))).collect();
        let bite = |i: usize, j: usize| {
            let row = present[i] * self.species.len();
            mul(sight[j], self.catch[row + present[j]])
        };
        let reach: Vec<i64> = (0..n).map(|i| (0..n).map(|j| bite(i, j)).sum()).collect();
        let losses: Vec<i64> = (0..n)
            .map(|i| mul(stock[i], of(i).losses(ONE).iter().sum()))
            .collect();
        // Food each species needs, which depends on who eats it.
        let mut hunted = vec![0_i64; n];
        let mut food = vec![0_i64; n];
        for _ in 0..16 {
            for i in 0..n {
                food[i] = ratio(losses[i] + hunted[i], ASSIMILATION);
            }
            hunted.fill(0);
            for i in 0..n {
                let share = ratio(part(i, FLESH, food[i]), reach[i]);
                for (j, eaten) in hunted.iter_mut().enumerate() {
                    *eaten += mul(bite(i, j), share);
                }
            }
            for i in 0..n {
                hunted[i] = hunted[i].min(2 * losses[i]);
            }
        }
        let grazed: i64 = (0..n).map(|i| part(i, GRASS, food[i])).sum();
        let province = &self.provinces[p];
        let yielded = (province.growth(ONE) - province.grass / WITHERING).max(0);
        // One unit of the web is worth this much of this pasture. No species is founded heavier than all
        // its grass; if one had to be, the whole web shrinks with it.
        let heaviest = stock.iter().copied().max().unwrap_or(0).max(1);
        let (mut worth, mut unit) = (yielded, grazed.max(1));
        if share_of(heaviest, worth, unit) > province.pasture {
            (worth, unit) = (province.pasture, heaviest);
        }
        let scaled = |amount: i64| share_of(amount, worth, unit);
        let carrion: i64 = (0..n)
            .map(|i| {
                let dead = mul(stock[i], of(i).losses(ONE)[1]);
                let scraps = part(i, FLESH, food[i]) * 28 / 100;
                dead + scraps - part(i, CARRION, food[i])
            })
            .sum();
        let dead: i64 = (0..n).map(|i| mul(stock[i], of(i).losses(ONE)[1])).sum();
        let carrion = scaled(carrion.max(dead / 4)) * ROT;
        let founded: Vec<Population> = (0..n)
            .map(|i| {
                let target = scaled(stock[i]).max(1);
                let skill = ratio(2 * food[i], mul(stock[i], appetite[i]));
                Population {
                    matter: target,
                    norm: target,
                    target,
                    skill: skill.clamp(SKILL[0], SKILL[1]),
                    prey_half: scaled(reach[i]).max(1),
                    lean: 0,
                    away: 0,
                }
            })
            .collect();
        for (s, population) in present.into_iter().zip(founded) {
            let at = self.at(s, p);
            self.populations[at] = population;
        }
        self.provinces[p].carrion = carrion;
        self.provinces[p].carrion_half = carrion.max(1);
    }

    /// Runs to a steady regime, then takes the norms.
    fn settle(&mut self) {
        for _ in 0..TUNING_ROUNDS {
            let means = self.round();
            for (one, mean) in self.populations.iter_mut().zip(means) {
                if one.target > 0 {
                    // The balance ignores the seasons: some would slowly fade, others swell.
                    let short = (one.target - mean) * ONE / (one.target + mean);
                    let skill = one.skill + mul(one.skill, short / 8);
                    one.skill = skill.clamp(SKILL[0], SKILL[1]);
                }
            }
        }
        let mut means = Vec::new();
        for _ in 0..CALM_ROUNDS {
            means = self.round();
        }
        for (one, mean) in self.populations.iter_mut().zip(means) {
            if one.target > 0 {
                one.norm = mean.max(1);
            }
        }
        // Where the land cannot feed one whole beast, the species does not live, unless it is all the
        // province has for a need.
        for p in 0..self.provinces.len() {
            let sheltered = self.sheltered(p, &|s| self.population(s, p).matter);
            for s in self.present(p) {
                if !self.holds_one(self.at(s, p)) && !sheltered.contains(&s) {
                    self.send_away(s, p);
                }
            }
        }
        self.shelter();
    }

    /// One round, and the mean matter of each population over whole cycles of its province.
    fn round(&mut self) -> Vec<i64> {
        let spans: Vec<u32> = (self.provinces.iter())
            .map(|province| ROUND / province.length * province.length)
            .collect();
        let mut sums = vec![0_i64; self.populations.len()];
        for left in (0..ROUND).rev() {
            self.advance(false);
            for (at, sum) in sums.iter_mut().enumerate() {
                if left < spans[at % spans.len()] {
                    *sum += self.populations[at].matter;
                }
            }
        }
        for (at, sum) in sums.iter_mut().enumerate() {
            *sum /= i64::from(spans[at % spans.len()].max(1));
        }
        sums
    }

    fn at(&self, species: usize, province: usize) -> usize {
        species * self.provinces.len() + province
    }

    fn population(&self, species: usize, province: usize) -> &Population {
        &self.populations[species * self.provinces.len() + province]
    }

    /// Species of a province at the moment, in order.
    fn present(&self, p: usize) -> Vec<usize> {
        (self.residents[p].iter().copied())
            .filter(|&s| self.population(s, p).away == 0)
            .collect()
    }

    fn advance(&mut self, settled: bool) {
        self.generation += 1;
        for p in 0..self.provinces.len() {
            self.provinces[p].turn(settled);
            self.live_in(p);
        }
        self.wander();
        self.shelter();
    }

    /// Meals, deaths and births of a province, all from its state at the start.
    fn live_in(&mut self, p: usize) {
        let present = self.present(p);
        let n = present.len();
        let province = &self.provinces[p];
        let folk: Vec<&Population> = present.iter().map(|&s| self.population(s, p)).collect();
        let kinds: Vec<&Species> = present.iter().map(|&s| &self.species[s]).collect();

        let lawn = province.reachable_grass();
        let filled = [
            ratio(lawn, lawn + province.grass_half()),
            ratio(province.carrion, province.carrion + province.carrion_half),
        ];
        let sight: Vec<i64> = folk
            .iter()
            .map(|one| mul(one.matter, exposure(one.matter, one.target)))
            .collect();
        // What each would take of grass and carrion, then of each prey.
        let mut wanted = vec![[0_i64; 2]; n];
        let mut bites = vec![0_i64; n * n];
        for i in 0..n {
            let hunger = mul(folk[i].matter, folk[i].skill);
            let intake = &kinds[i].phenotype.intake;
            wanted[i] = [
                mul(mul(hunger, intake[GRASS]), filled[0]),
                mul(mul(hunger, intake[CARRION]), filled[1]),
            ];
            let row = &self.catch[present[i] * self.species.len()..];
            let within = |j: usize| mul(sight[j], row[present[j]]);
            let reach: i64 = (0..n).map(within).sum();
            let eaten = mul(
                mul(hunger, intake[FLESH]),
                ratio(reach, reach + folk[i].prey_half),
            );
            for j in 0..n {
                bites[i * n + j] = share_of(within(j), eaten, reach);
            }
        }
        let ration = |stock: i64, wanted: i64| ratio(mul(stock, MAX_REMOVAL), wanted).min(ONE);
        let total = |food: usize| wanted.iter().map(|w| w[food]).sum::<i64>();
        let supply = [ration(lawn, total(0)), ration(province.carrion, total(1))];
        let mut net = vec![0_i64; n];
        let (mut soil, mut grass, mut carrion) = (0_i64, 0_i64, 0_i64);
        for i in 0..n {
            for (food, stock) in [&mut grass, &mut carrion].into_iter().enumerate() {
                let taken = mul(wanted[i][food], supply[food]);
                let kept = mul(taken, ASSIMILATION);
                *stock -= taken;
                soil += taken - kept;
                net[i] += kept;
            }
            let crowd = ratio(folk[i].matter, folk[i].target);
            let [burnt, dead] = kinds[i].losses(crowd).map(|loss| mul(folk[i].matter, loss));
            soil += burnt;
            carrion += dead;
            net[i] -= burnt + dead;
        }
        for j in 0..n {
            let bitten = (0..n).map(|i| bites[i * n + j]).sum();
            let supply = ration(folk[j].matter, bitten);
            for i in 0..n {
                let taken = mul(bites[i * n + j], supply);
                let kept = mul(taken, ASSIMILATION);
                net[j] -= taken;
                net[i] += kept;
                carrion += taken - kept;
            }
        }

        let grown = province.growth(province.season());
        let withered = province.grass / WITHERING;
        let rotten = province.carrion / ROT;
        let washed = province.soil / WEATHERING;
        let blown = province.pasture / WEATHERING;
        for (&s, change) in present.iter().zip(net) {
            let at = self.at(s, p);
            self.populations[at].matter += change;
        }
        let province = &mut self.provinces[p];
        // Each stock gives at most half of itself to mouths, and a sliver to decay.
        province.soil += soil - grown + withered + rotten - washed + blown;
        province.grass += grass + grown - withered;
        province.carrion += carrion - rotten;
        self.imported += blown;
        self.exported += washed;
    }

    /// A few beasts go to live next door. At equal index, as many come as go.
    fn wander(&mut self) {
        let provinces = self.provinces.len();
        for (kind, folk) in self
            .species
            .iter()
            .zip(self.populations.chunks_mut(provinces))
        {
            let mut change = [0_i64; MOST_PROVINCES];
            let settled = |p: usize| folk[p].away == 0;
            for a in each(kind.settler.range).filter(|&a| settled(a)) {
                let here = folk[a];
                let doors = kind.settler.range & self.provinces[a].ground.next;
                for b in each(doors).filter(|&b| settled(b)) {
                    let width = ratio(here.target.min(folk[b].target), here.target);
                    let movers = mul(mul(here.matter, kind.phenotype.dispersal), width);
                    change[a] -= movers;
                    change[b] += movers;
                }
            }
            for (one, change) in folk.iter_mut().zip(change) {
                one.matter += change;
            }
        }
    }

    /// Species of a province that may not fall under [`REFUGE`], given what is left of each: for each
    /// need the one that fares best, and those always kept. A species whose norm is under one beast only
    /// comes for want of others: one straggler would pass for a thriving species.
    fn sheltered(&self, p: usize, left: &dyn Fn(usize) -> i64) -> Vec<usize> {
        let present = self.present(p);
        let mut chosen: Vec<usize> = present
            .iter()
            .copied()
            .filter(|&s| (self.species[s].settler.kept >> p) & 1 == 1)
            .collect();
        for need in self.provinces[p].ground.floor.needs() {
            let best = present
                .iter()
                .copied()
                .filter(|&s| need.contains(&self.species[s].settler.diet))
                // The lowest number wins a tie.
                .rev()
                .max_by_key(|&s| {
                    let fares = ratio(left(s), self.population(s, p).norm);
                    (self.holds_one(self.at(s, p)), fares)
                });
            chosen.extend(best);
        }
        chosen.sort_unstable();
        chosen.dedup();
        chosen
    }

    /// What a sheltered species never goes below: a twentieth of its norm, and one whole beast.
    fn refuge(&self, at: usize) -> i64 {
        let few = self.populations[at].norm * i64::from(REFUGE) / 1_000 + 1;
        few.max(self.beast(at))
    }

    /// Matter of one beast of a population.
    fn beast(&self, at: usize) -> i64 {
        let species = &self.species[at / self.provinces.len()];
        species.phenotype.mass.max(1)
    }

    /// True if the usual number is one whole beast at least.
    fn holds_one(&self, at: usize) -> bool {
        self.populations[at].norm >= self.beast(at)
    }

    /// Feeds the sheltered species up to their refuge, one beast at least: from the soil, the carrion, the
    /// grass, half of each at most, and only then from beyond the map.
    fn shelter(&mut self) {
        for p in 0..self.provinces.len() {
            let mut short = 0;
            for s in self.sheltered(p, &|s| self.population(s, p).matter) {
                let at = self.at(s, p);
                let missing = (self.refuge(at) - self.populations[at].matter).max(0);
                self.populations[at].matter += missing;
                short += missing;
            }
            let province = &mut self.provinces[p];
            for stock in [
                &mut province.soil,
                &mut province.carrion,
                &mut province.grass,
            ] {
                let found = short.min(*stock / 2);
                *stock -= found;
                short -= found;
            }
            self.imported += short;
            self.strayed += short;
        }
    }

    /// One day passes: the dead are taken away, then the country lives [`GENERATIONS_PER_DAWN`]
    /// generations, then groups too thin leave and others come back. Deaths add up; their order does not
    /// matter, those of a species that is not there are ignored, and those beyond [`MOST_TOLL`] too.
    pub fn dawn(&mut self, tolls: &[Toll]) {
        self.pass(tolls, MOST_TOLL);
    }

    fn pass(&mut self, tolls: &[Toll], most: u32) {
        self.take(tolls, most);
        for _ in 0..GENERATIONS_PER_DAWN {
            self.advance(true);
        }
        self.leave();
        self.come_back();
        self.dawns = self.dawns.saturating_add(1);
    }

    fn take(&mut self, tolls: &[Toll], most: u32) {
        let mut killed = vec![0_u32; self.populations.len()];
        for toll in tolls {
            let s = toll.species as usize;
            if s < self.species.len() && toll.province < self.provinces.len() {
                let sum = &mut killed[s * self.provinces.len() + toll.province];
                *sum = sum.saturating_add(toll.thousandths).min(most);
            }
        }
        let mut left: Vec<i64> = self
            .populations
            .iter()
            .zip(&killed)
            .map(|(one, &killed)| {
                (one.matter - share_of(one.norm, i64::from(killed), 1_000)).max(0)
            })
            .collect();
        for p in 0..self.provinces.len() {
            for s in self.sheltered(p, &|s| left[self.at(s, p)]) {
                let at = self.at(s, p);
                left[at] = left[at].max(self.refuge(at).min(self.populations[at].matter));
            }
        }
        for (one, left) in self.populations.iter_mut().zip(left) {
            self.exported += one.matter - left;
            one.matter = left;
        }
    }

    /// A species too thin for too long leaves the province.
    fn leave(&mut self) {
        for p in 0..self.provinces.len() {
            for s in self.present(p) {
                let at = self.at(s, p);
                let thin =
                    self.index(s as u32, p) < LEAN || self.populations[at].matter < self.beast(at);
                let one = &mut self.populations[at];
                one.lean = if thin { one.lean + 1 } else { 0 };
                if one.lean >= LEAN_DAWNS {
                    self.send_away(s, p);
                }
            }
        }
    }

    /// The species is gone from the province, and its matter goes to the carrion.
    fn send_away(&mut self, s: usize, p: usize) {
        let at = self.at(s, p);
        let one = &mut self.populations[at];
        self.provinces[p].carrion += one.matter;
        one.matter = 0;
        one.lean = 0;
        one.away = 1;
    }

    /// A band returns from the most thriving neighbour of the same species, never where the land cannot
    /// feed one whole beast.
    fn come_back(&mut self) {
        let before = self.indices();
        let provinces = self.provinces.len();
        for s in 0..self.species.len() {
            for p in 0..provinces {
                let at = self.at(s, p);
                if self.populations[at].away == 0 {
                    continue;
                }
                if self.populations[at].away <= AWAY_DAWNS {
                    self.populations[at].away += 1;
                    continue;
                }
                if !self.holds_one(at) {
                    continue;
                }
                let next = self.provinces[p].ground.next;
                let source = (0..provinces)
                    .filter(|q| (next >> q) & 1 == 1 && before[self.at(s, *q)] >= THRIVING)
                    .rev()
                    .max_by_key(|&q| before[self.at(s, q)]);
                if let Some(q) = source {
                    let from = self.at(s, q);
                    let band = (self.populations[at].norm * BAND / 1_000)
                        .max(self.beast(at))
                        .min(self.populations[from].matter / 10);
                    if band < self.beast(at) {
                        continue;
                    }
                    self.populations[from].matter -= band;
                    self.populations[at].matter += band;
                    self.populations[at].away = 0;
                }
            }
        }
    }

    fn indices(&self) -> Vec<u32> {
        (0..self.populations.len())
            .map(|at| {
                self.index(
                    (at / self.provinces.len()) as u32,
                    at % self.provinces.len(),
                )
            })
            .collect()
    }

    /// Present number of a species in a province against the usual one, in thousandths, up to
    /// [`MOST_INDEX`]. 0 where it does not live, or no longer.
    pub fn index(&self, species: u32, province: usize) -> u32 {
        match self.peek(species, province) {
            Some(one) if one.norm > 0 => (i128::from(one.matter) * 1_000 / i128::from(one.norm))
                .min(MOST_INDEX.into()) as u32,
            _ => 0,
        }
    }

    /// Whole beasts of a species in a province.
    pub fn number(&self, species: u32, province: usize) -> u64 {
        self.heads(species, province, |one| one.matter)
    }

    /// Its usual number there: the norm.
    pub fn norm(&self, species: u32, province: usize) -> u64 {
        self.heads(species, province, |one| one.norm)
    }

    fn heads(&self, species: u32, province: usize, matter: fn(&Population) -> i64) -> u64 {
        self.peek(species, province).map_or(0, |one| {
            let mass = self.species[species as usize].phenotype.mass.max(1);
            matter(one).max(0).unsigned_abs() / mass.unsigned_abs()
        })
    }

    fn peek(&self, species: u32, province: usize) -> Option<&Population> {
        let s = species as usize;
        (s < self.species.len() && province < self.provinces.len())
            .then(|| self.population(s, province))
    }

    /// True if the species is in the province at the moment, with one whole beast at least.
    pub fn lives_in(&self, species: u32, province: usize) -> bool {
        self.number(species, province) > 0
    }

    /// True if it is gone from every province where it was drawn. One day under one beast is not enough.
    pub fn is_extinct(&self, species: u32) -> bool {
        let s = species as usize;
        let drawn = |p: usize| s < self.species.len() && self.species[s].lives_in(p);
        !(0..self.provinces.len()).any(|p| drawn(p) && self.population(s, p).away == 0)
    }

    /// Species given at founding, extinct ones included.
    pub fn species_count(&self) -> usize {
        self.species.len()
    }

    pub fn province_count(&self) -> usize {
        self.provinces.len()
    }

    /// Dawns since the founding.
    pub fn dawns(&self) -> u32 {
        self.dawns
    }

    /// Grass of a province, in thousandths of what it can hold.
    pub fn grass(&self, province: usize) -> u32 {
        self.provinces.get(province).map_or(0, |one| {
            (one.grass * 1_000 / one.pasture.max(1)).clamp(0, 1_000) as u32
        })
    }

    pub fn total_matter(&self) -> i64 {
        let ground: i64 = self
            .provinces
            .iter()
            .map(|one| one.soil + one.grass + one.carrion)
            .sum();
        ground + self.populations.iter().map(|one| one.matter).sum::<i64>()
    }

    /// Matter come in since the founding, initial stock included, minus what went out. Always equal
    /// to [`Country::total_matter`].
    pub fn matter_balance(&self) -> i64 {
        self.imported - self.exported
    }

    /// Matter that came as beasts from beyond the map because nothing here could feed a refuge.
    pub fn strayed(&self) -> i64 {
        self.strayed
    }

    /// Fingerprint of the whole state: two countries with the same one have the same future.
    pub fn state_hash(&self) -> u64 {
        let mut hash = Fnv(FNV_START);
        for value in [LAND_VERSION, RNG_VERSION, self.dawns] {
            hash.add(u64::from(value));
        }
        hash.add(self.generation);
        hash.add(u64::from(self.median));
        hash.add_signed(self.imported);
        hash.add_signed(self.exported);
        hash.add_signed(self.strayed);
        hash.add(self.provinces.len() as u64);
        for one in &self.provinces {
            let ground = &one.ground;
            for value in [ground.land, ground.temperature, ground.water, ground.light] {
                hash.add_signed(i64::from(value));
            }
            for value in [
                ground.next,
                ground.floor as u32,
                one.lap,
                one.turn,
                one.length,
                one.swing as u32,
            ] {
                hash.add(u64::from(value));
            }
            hash.add(one.seed);
            for value in [
                one.pasture,
                one.soil,
                one.grass,
                one.carrion,
                one.carrion_half,
            ] {
                hash.add_signed(value);
            }
        }
        hash.add(self.species.len() as u64);
        for one in &self.species {
            hash.add(one.settler.diet as u64);
            hash.add(u64::from(one.settler.range));
            hash.add(u64::from(one.settler.kept));
            hash.add_genome(&one.genome);
        }
        for one in &self.populations {
            for value in [
                one.matter,
                one.norm,
                one.target,
                one.skill,
                one.prey_half,
                i64::from(one.lean),
                i64::from(one.away),
            ] {
                hash.add_signed(value);
            }
        }
        hash.0
    }
}

#[cfg(test)]
#[path = "../tests/data/mod.rs"]
mod data;

/// What only the inside can tell: whether the populations the country was balanced for are the ones
/// that settled.
#[cfg(test)]
mod tests {
    use super::data::{faunas, TOO_BIG_FOR_THEIR_ISLET};
    use super::*;

    /// Least, tenths and most of a list, for the log.
    fn spread(mut values: Vec<i64>) -> String {
        values.sort_unstable();
        let at = |pc: usize| values[(values.len() - 1) * pc / 100];
        let parts = [0, 1, 5, 10, 20, 30, 50, 80, 95, 100].map(|pc| format!("{pc} % {}", at(pc)));
        parts.join(", ")
    }

    /// A norm is taken after the opening: it would hide a species that collapsed during it. So norms
    /// are held against the targets, which the draw sets.
    #[test]
    fn nobody_collapses_while_the_country_settles() {
        const DAYS: u32 = 100;
        let mut shares: Vec<i64> = Vec::new();
        // At 18 kg, nobody but the species too big for their islet.
        let mut strangers = Vec::new();
        let mut by_diet = [[0_u32; 2]; 5];
        let (mut stuck, mut low_start, mut low_ever, mut left) = (0, 0, 0, 0);
        let (mut under_one, mut ever_under_one) = (0, 0);
        for fauna in faunas() {
            let mut country = fauna.country();
            let homes = fauna.homes();
            let whole = |country: &Country, s: usize, p: usize| {
                country.population(s, p).matter >= country.species[s].phenotype.mass
            };
            let mut lowest = vec![u32::MAX; homes.len()];
            let mut thinned = vec![false; homes.len()];
            for (k, &(s, p)) in homes.iter().enumerate() {
                let one = country.population(s as usize, p);
                let share = one.norm * 1_000 / one.target;
                let settler = &fauna.settlers[s as usize];
                let bound = one.skill <= SKILL[0] || one.skill >= SKILL[1];
                shares.push(share);
                stuck += u32::from(bound);
                by_diet[settler.diet as usize][0] += 1;
                lowest[k] = country.index(s, p);
                low_start += u32::from(lowest[k] < 60);
                let whole = whole(&country, s as usize, p);
                under_one += u32::from(!whole);
                thinned[k] = !whole;
                if (bound || !whole)
                    && !TOO_BIG_FOR_THEIR_ISLET.contains(&(fauna.planet, fauna.seed, s))
                {
                    let skill = one.skill * 100 / ONE;
                    strangers.push((fauna.planet, fauna.seed, s, p, skill, country.index(s, p)));
                }
                if share < 250 {
                    by_diet[settler.diet as usize][1] += 1;
                    let ground = &country.provinces[p].ground;
                    println!(
                        "    planet {}, fauna {}, n{s} in {p}: {:?}, size {}, flesh {}, norm {share} of \
                         target, {} beasts, skill {}, {} species there, land {}, {:?}",
                        fauna.planet,
                        fauna.seed,
                        settler.diet,
                        settler.size,
                        settler.flesh,
                        country.norm(s, p),
                        one.skill * 100 / ONE,
                        country.present(p).len(),
                        ground.land,
                        ground.floor
                    );
                }
            }
            let start = country.strayed;
            for _ in 0..DAYS {
                let there: Vec<bool> = homes.iter().map(|h| country.lives_in(h.0, h.1)).collect();
                country.dawn(&[]);
                for (k, &(s, p)) in homes.iter().enumerate() {
                    lowest[k] = lowest[k].min(country.index(s, p));
                    left += u32::from(there[k] && !country.lives_in(s, p));
                    thinned[k] |= !whole(&country, s as usize, p);
                }
            }
            assert_eq!(country.strayed, start, "nothing strays in a calm country");
            for (&(s, p), _) in homes.iter().zip(&thinned).filter(|(_, thin)| **thin) {
                let (one, kind) = (
                    country.population(s as usize, p),
                    &country.species[s as usize],
                );
                println!(
                    "    under one beast: planet {}, fauna {}, n{s} in {p}: {:?}, size {}, norm {} \
                     hundredths of a beast, {} provinces, land {}",
                    fauna.planet,
                    fauna.seed,
                    kind.settler.diet,
                    kind.settler.size,
                    one.norm * 100 / kind.phenotype.mass,
                    kind.settler.range.count_ones(),
                    country.provinces[p].ground.land
                );
            }
            low_ever += lowest.iter().filter(|low| **low < 60).count();
            ever_under_one += thinned.iter().filter(|thin| **thin).count();
        }
        shares.sort_unstable();
        let at = |thousandth: usize| shares[(shares.len() - 1) * thousandth / 1_000];
        let quarter = shares.iter().filter(|share| **share < 250).count();
        println!(
            "norm on target, thousandths: least {}, 1 % {}, 2 % {}, 5 % {}, 10 % {}, half {}, 90 % {}, \
             99 % {}, most {}",
            at(0), at(10), at(20), at(50), at(100), at(500), at(900), at(990), at(1_000)
        );
        println!(
            "under a quarter: {quarter} of {}; by diet (all, under) {by_diet:?}",
            shares.len()
        );
        println!(
            "under a half: {}",
            shares.iter().filter(|share| **share < 500).count()
        );
        println!("skill at a bound: {stuck}");
        println!(
            "index under 60: {low_start} on day 1, {low_ever} at some dawn; departures {left}"
        );
        println!("less than one beast: {under_one} on day 1, {ever_under_one} at some dawn");
        assert!(quarter * 50 < shares.len(), "{quarter} collapsed");
        assert_eq!(left, 0, "departures in a calm country");
        assert!(
            strangers.is_empty(),
            "skill at a bound, or less than one beast on day 1 (planet, fauna, species, province, skill in \
             hundredths, index): {strangers:?}"
        );
    }

    /// The numbers of the spec, written as numbers: changing one is a decision, not a slip.
    #[test]
    fn numbers_of_the_spec() {
        assert_eq!(REFUGE, 50);
        assert_eq!(MOST_TOLL, 200);
        assert_eq!(LEAN, 20);
        assert_eq!((LEAN_DAWNS, AWAY_DAWNS), (3, 5));
        assert_eq!(GENERATIONS_PER_DAWN, 10);
    }

    /// A species with less than one beast as its norm must not take the refuge from a healthy one, nor
    /// come back once gone.
    #[test]
    fn a_healthy_species_is_sheltered_first() {
        let ground = |next| Ground {
            land: 100,
            temperature: 45,
            water: 60,
            light: 60,
            next,
            floor: Floor::Quarry,
        };
        let grazer = |size| Settler {
            diet: Diet::Grazer,
            size,
            speed: 20,
            defence: 20,
            tempo: 12,
            flesh: 0,
            light: 60,
            range: 0b11,
            kept: 0,
        };
        let grounds = [ground(0b10), ground(0b01)];
        let mut country =
            Country::found(3, &grounds, &[grazer(40), grazer(16)]).expect("a small country");
        let (big, healthy) = (country.at(0, 0), country.at(1, 0));
        country.populations[big].norm = 5_000;
        country.populations[big].matter = 5_000;
        country.populations[healthy].matter = country.populations[healthy].norm / 2;
        let matter = |s: usize| country.population(s, 0).matter;
        assert_eq!(country.sheltered(0, &matter), [1]);
        // For want of another, it is sheltered all the same.
        country.send_away(1, 0);
        let matter = |s: usize| country.population(s, 0).matter;
        assert_eq!(country.sheltered(0, &matter), [0]);

        country.send_away(0, 0);
        for _ in 0..20 {
            country.dawn(&[]);
        }
        assert!(country.index(0, 1) >= THRIVING, "a neighbour could send it");
        assert_eq!(country.index(0, 0), 0, "never back where it cannot live");
        assert!(country.lives_in(1, 0), "the other is back");
        assert!(!country.is_extinct(0));
    }

    /// Rule 61: a species that nothing requires leaves after three thin dawns, comes back on the fifth
    /// dawn after that from a neighbour where it thrives, and never settles where it was not drawn.
    #[test]
    fn a_species_leaves_then_comes_back() {
        let ground = |next| Ground {
            land: 100,
            temperature: 45,
            water: 60,
            light: 60,
            next,
            floor: Floor::Quarry,
        };
        let beast = |diet, flesh, range| Settler {
            diet,
            size: 20,
            speed: 0,
            defence: 20,
            tempo: 12,
            flesh,
            light: 60,
            range,
            kept: 0,
        };
        let grounds = [ground(0b110), ground(0b101), ground(0b011)];
        let folk = [
            beast(Diet::Grazer, 0, 0b111),
            beast(Diet::Omnivore, 20, 0b011),
        ];
        let mut country = Country::found(3, &grounds, &folk).expect("a small country");
        let kill = [Toll {
            species: 1,
            province: 0,
            thousandths: MOST_INDEX,
        }];
        let mut story = Vec::new();
        for _ in 0..LEAN_DAWNS {
            assert!(!story.contains(&0), "gone too soon: {story:?}");
            country.pass(&kill, MOST_INDEX);
            story.push(country.index(1, 0));
        }
        assert!(story.iter().all(|&index| index < LEAN), "{story:?}");
        assert!(!country.lives_in(1, 0), "three thin dawns: it leaves");
        for _ in 1..AWAY_DAWNS {
            country.dawn(&[]);
            assert_eq!(country.number(1, 0), 0, "still away");
        }
        assert!(country.index(1, 1) >= THRIVING);
        country.dawn(&[]);
        assert!(country.lives_in(1, 0), "back from next door");
        let band = country.index(1, 0);
        for _ in 0..60 {
            country.dawn(&[]);
            assert!(country.lives_in(1, 0) && !country.lives_in(1, 2));
        }
        let later = country.index(1, 0);
        println!("gone at {story:?}, back at {band}, at {later} sixty days later");
        assert!(later > 500);
        assert_eq!(country.total_matter(), country.matter_balance());
        // Without a neighbour, it does not come back.
        let folk = [folk[0], beast(Diet::Omnivore, 20, 1)];
        let mut alone = Country::found(3, &[ground(0)], &folk).expect("an island");
        // One day under one beast is not an extinction.
        let mut thin = alone.clone();
        let at = thin.at(1, 0);
        thin.populations[at].matter = thin.beast(at) - 1;
        assert!(!thin.lives_in(1, 0) && !thin.is_extinct(1));
        thin.pass(&kill, MOST_INDEX);
        assert!(!thin.lives_in(1, 0) && !thin.is_extinct(1));
        for _ in 0..20 {
            alone.pass(&kill, MOST_INDEX);
        }
        assert!(alone.is_extinct(1) && !alone.is_extinct(0));
    }

    /// One province of the best floor whose hunters are held down to their refuge.
    struct Tale {
        omnivore: bool,
        /// Prey and grass, day by day, in thousandths of the same country left alone.
        days: Vec<(i64, i64)>,
    }

    impl Tale {
        fn prey(&self, days: std::ops::Range<usize>) -> i64 {
            let many = days.len() as i64;
            self.days[days].iter().map(|day| day.0).sum::<i64>() / many
        }

        /// First day, from 0, on which prey clearly exceed their usual number, within ten.
        fn swell(&self) -> Option<usize> {
            self.days[..10].iter().position(|day| day.0 > 1_050)
        }

        /// Lowest grass from the day after to the twentieth, in thousandths of that day's.
        fn grazed(&self) -> i64 {
            let Some(day) = self.swell() else {
                return 1_000;
            };
            let after = self.days[day + 1..20].iter().map(|day| day.1).min();
            after.unwrap_or_default() * 1_000 / self.days[day].1.max(1)
        }

        /// Prey over the last sixteen days against the sixteen before, in thousandths.
        fn steadiness(&self) -> i64 {
            self.prey(24..40) * 1_000 / self.prey(8..24).max(1)
        }
    }

    const LONG: usize = 40;

    fn hunters_held_down() -> Vec<Tale> {
        let mut tales = Vec::new();
        for fauna in faunas() {
            let diet = |s: u32| fauna.settlers[s as usize].diet;
            let homes = fauna.homes().into_iter();
            let kill: Vec<Toll> = homes
                .filter(|h| diet(h.0) == Diet::Hunter)
                .map(|h| Toll {
                    species: h.0,
                    province: h.1,
                    thousandths: MOST_INDEX,
                })
                .collect();
            let first = tales.len();
            let full: Vec<usize> = (0..fauna.grounds.len())
                .filter(|&p| fauna.grounds[p].floor == Floor::Full)
                .filter(|&p| !fauna.living_in(p).is_empty())
                .collect();
            tales.extend(full.iter().map(|&p| {
                Tale {
                    omnivore: fauna
                        .living_in(p)
                        .iter()
                        .any(|&s| diet(s) == Diet::Omnivore),
                    days: Vec::new(),
                }
            }));
            let mut calm = fauna.country();
            let mut held = calm.clone();
            for _ in 0..LONG {
                calm.dawn(&[]);
                held.pass(&kill, MOST_INDEX);
                for (&p, tale) in full.iter().zip(&mut tales[first..]) {
                    let folk = fauna.living_in(p).into_iter();
                    let prey: Vec<u32> = folk
                        .filter(|&s| matches!(diet(s), Diet::Grazer | Diet::SmallPrey))
                        .collect();
                    let sum = |country: &Country| -> i64 {
                        prey.iter().map(|&s| i64::from(country.index(s, p))).sum()
                    };
                    let grass = |country: &Country| i64::from(country.grass(p));
                    tale.days.push((
                        sum(&held) * 1_000 / sum(&calm).max(1),
                        grass(&held) * 1_000 / grass(&calm).max(1),
                    ));
                }
            }
        }
        tales
    }

    /// Rule 70: prey swell within ten days, then the grass falls within twenty, then prey settle, neither
    /// climbing nor collapsing; higher than before where no omnivore lives. Means over sixteen days, the
    /// longest lap, so that fat and lean years do not count as a fall.
    ///
    /// Measured before the bars were set, 1 112 provinces, a player of 18 kg:
    /// - the grass loses a tenth or more in 90 % of them; 80 % asked, ten points of margin;
    /// - prey settle between 900 and 1 050 thousandths in 98 %; 90 % asked, eight points;
    /// - they end above 1 050 in 99 % of those without an omnivore; 90 % asked, nine points.
    #[test]
    fn with_few_hunters_prey_settle_at_a_new_number() {
        let tales = hunters_held_down();
        let share = |name: &str, tales: &[&Tale], tenths: usize, holds: &dyn Fn(&Tale) -> bool| {
            let (many, all) = (tales.iter().filter(|t| holds(t)).count(), tales.len());
            println!("{name}: {many} of {all}");
            assert!(many * 10 >= all * tenths, "{name}: {many} of {all}");
        };
        let all: Vec<&Tale> = tales.iter().collect();
        let (with, without): (Vec<&Tale>, Vec<&Tale>) = all.iter().partition(|t| t.omnivore);
        let lower = with.iter().filter(|t| t.prey(24..40) < 1_000).count();
        println!(
            "with an omnivore, prey end lower than before: {lower} of {}",
            with.len()
        );
        let print = |name: &str, of: &dyn Fn(&Tale) -> i64| {
            println!("{name}: {}", spread(tales.iter().map(of).collect()));
        };
        print(
            "lowest grass after prey exceed 1050, thousandths of that day's",
            &|t| t.grazed(),
        );
        print("prey of days 25 to 40, thousandths of days 9 to 24", &|t| {
            t.steadiness()
        });
        share("prey swell, then the grass falls", &all, 8, &|t| {
            t.grazed() < 900
        });
        share("prey settle", &all, 9, &|t| {
            (900..=1_050).contains(&t.steadiness())
        });
        share(
            "higher than before, without an omnivore",
            &without,
            9,
            &|t| t.prey(24..40) > 1_050,
        );
    }
}
