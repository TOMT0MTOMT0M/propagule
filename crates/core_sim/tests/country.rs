//! Le pays et ceux qui y vivent (spec 018, règle 81 ; spec 038, règles 1, 2 et 5) : son horloge, ses
//! plantes, sa sauvegarde, et l'essai de dix minutes.

mod solo;

use core_sim::clock::{Clock, Turn};
use core_sim::country::{Country, COUNTRY_VERSION};
use core_sim::fauna::{Diet, Fauna, Province, Temperament};
use core_sim::herds::{self, squares_around, Group, Herds, Load, Terrain, SIDE_MM};
use core_sim::shore::Temper;
use core_sim::vitals::{Body, DAWN, DUSK, NIGHT, WOUND};
use core_sim::wild::{leaps, tick, Blow, Meal, Senses, Water, Wild, WildConfig, WildEvent};
use core_sim::{Rng, Vec2, TICK_HZ};
use creature_core::Senses as BodySenses;
use solo::Solo;

const SEED: u64 = solo::SEED;
const HOME: Vec2 = Vec2 {
    x: 20_000_000,
    y: 16_000_000,
};
const NAP: u32 = DAWN - DUSK;

fn config() -> WildConfig {
    WildConfig {
        home: HOME,
        body: Body {
            walk: 800,
            cruise: 3_500,
            safe_fall: 2_000,
            ..Body::default()
        },
        ..WildConfig::default()
    }
}

fn at(player: Vec2) -> Senses {
    Senses {
        player,
        warmth: 150,
        cold: 100,
        ..Senses::default()
    }
}

fn off(x: i32, y: i32) -> Vec2 {
    Vec2 {
        x: HOME.x + x * 1_000,
        y: HOME.y + y * 1_000,
    }
}

fn bed() -> Senses {
    Senses {
        acting: true,
        ..at(HOME)
    }
}

/// L'horloge dit une fois chaque jour passé, et les plantes repoussent avec elle.
#[test]
fn the_country_tells_each_dawn_once() {
    let mut country = Country::new(SEED);
    let mut told = Vec::new();
    for step in 1..=3 * DAWN {
        told.extend(country.step().map(|turn| (step, turn)));
    }
    let expected: Vec<_> = (0..3)
        .flat_map(|n| {
            [
                (n * DAWN + DUSK, Turn::Dusk),
                (n * DAWN + NIGHT, Turn::Night),
                ((n + 1) * DAWN, Turn::Dawn { day: n + 2 }),
            ]
        })
        .collect();
    assert_eq!(told, expected);
}

/// Joue des images de `pace` pas au plus, jusqu'à ce que `there` dise vrai ; rend leur nombre. `step` joue
/// un pas entier et dit si l'image peut continuer : c'est la boucle de `open_night.gd`.
fn frames<T>(
    world: &mut T,
    pace: u32,
    mut step: impl FnMut(&mut T) -> bool,
    there: impl Fn(&T) -> bool,
) -> u32 {
    let mut count = 0;
    while !there(world) {
        count += 1;
        assert!(count < 2 * DAWN);
        for _ in 0..pace {
            if !step(world) {
                break;
            }
        }
    }
    count
}

/// Tous dorment : les pas s'enchaînent. Un seul veille, ou est mort, ou personne n'est là : non. Le
/// jour, on ne dort pas.
#[test]
fn the_night_leaps_only_when_all_who_are_there_sleep() {
    let mut country = Country::new(SEED);
    let [mut one, mut two, mut dead] = [(); 3].map(|()| Wild::new(config()));
    let (bed, up) = (bed(), at(HOME));
    let crash = Senses {
        fall: 9_000,
        ..at(off(400, 0))
    };
    tick(&mut country, &mut [(&mut one, &bed), (&mut two, &bed)]);
    assert!(!leaps([&one, &two]));
    country.force_time(DUSK);
    let there = &mut [(&mut one, &bed), (&mut two, &up), (&mut dead, &crash)];
    tick(&mut country, there);
    assert!(leaps([&one]) && !leaps([&one, &two]) && !leaps([&one, &dead]) && !leaps([]));
    tick(&mut country, &mut [(&mut one, &bed), (&mut two, &bed)]);
    assert!(leaps([&one, &two]) && !leaps([&two, &one, &dead]));
}

/// Précisions 2 et 3, avec deux vraies vies : un dort, l'autre veille, la nuit garde sa vitesse et le
/// dormeur peut se lever ; les deux dorment, elle passe ; l'un se lève, elle s'arrête. Les deux lisent
/// la même heure et entendent la même aube.
#[test]
fn two_lives_share_one_night() {
    let mut country = Country::new(SEED);
    let [mut one, mut two] = [(); 2].map(|()| Wild::new(config()));
    let (bed, up) = (bed(), at(HOME));
    country.force_time(DUSK);
    let play = |lives: [(&mut Wild, &Senses); 2], steps: u32, country: &mut Country| {
        let mut lives = lives;
        let before = country.clock().time();
        (0..steps).for_each(|_| tick(country, &mut lives));
        country.clock().time().wrapping_sub(before)
    };
    assert_eq!(
        play([(&mut one, &bed), (&mut two, &up)], 300, &mut country),
        300
    );
    assert!(one.resting() && !two.resting());
    // Elle se lève quand elle veut.
    play([(&mut one, &up), (&mut two, &up)], 1, &mut country);
    assert!(!one.resting());
    // Les deux couchés, huit pas par image ; le second se lève au troisième pas : l'image s'arrête là.
    play([(&mut one, &bed), (&mut two, &bed)], 1, &mut country);
    let mut image = |rises: u32| {
        let before = country.clock().time();
        for step in 1..=8 {
            let second = if step == rises { &up } else { &bed };
            tick(&mut country, &mut [(&mut one, &bed), (&mut two, second)]);
            if !leaps([&one, &two]) {
                break;
            }
        }
        country.clock().time() - before
    };
    assert_eq!([image(0), image(3), image(1)], [8, 3, 1]);
    one.drain_events();
    two.drain_events();
    play([(&mut one, &bed), (&mut two, &bed)], NAP, &mut country);
    assert_eq!(country.clock().day(), 2);
    for wild in [&mut one, &mut two] {
        let told = wild.drain_events();
        let dawns = told.iter().filter(|e| matches!(e, WildEvent::Dawn { .. }));
        assert_eq!(dawns.collect::<Vec<_>>(), [&WildEvent::Dawn { day: 2 }]);
    }
}

/// Précision 2 : se relever ne ramène l'heure que pour qui est seul. Quand tous sont morts, le pays
/// attend ; un seul debout, il avance, et le mort ne compte pas parmi les dormeurs.
#[test]
fn a_death_moves_nobody_elses_clock() {
    let crash = Senses {
        fall: 9_000,
        ..at(off(400, 0))
    };
    let mut country = Country::new(SEED);
    let [mut one, mut two] = [(); 2].map(|()| Wild::new(config()));
    country.force_time(NIGHT);
    tick(&mut country, &mut [(&mut one, &crash), (&mut two, &bed())]);
    assert!(one.death().is_some() && two.death().is_none());
    let before = country.clock().time();
    for _ in 0..100 {
        tick(&mut country, &mut [(&mut one, &crash), (&mut two, &bed())]);
    }
    assert_eq!(country.clock().time(), before + 100);
    let still = *country.clock();
    tick(&mut country, &mut [(&mut one, &crash)]);
    assert_eq!(*country.clock(), still);
    one.retry().unwrap();
    country.turn_back(2);
    assert_eq!(*country.clock(), still);
    country.turn_back(1);
    assert!(country.clock().time() < DUSK && country.clock().day() == still.day());
}

/// Passe à l'aube suivante, en un pas.
fn dawn(country: &mut Country, lives: &mut [(&mut Wild, &Senses)]) {
    country.force_time(DAWN - 1);
    tick(country, lives);
}

/// Une vie compte les aubes où elle était là, morte ou vive, et s'en souvient ; ni celles d'avant sa
/// naissance, ni ses absences. C'est cet âge qui la protège, et que les bêtes regardent.
#[test]
fn a_life_counts_its_own_days() {
    let foul = Senses {
        water: Some(Water::Foul),
        acting: true,
        ..at(off(30, 0))
    };
    let crash = Senses {
        fall: 9_000,
        ..at(off(400, 0))
    };
    let mut country = Country::new(SEED);
    let [mut old, mut dead, mut away] = [(); 3].map(|()| Wild::new(config()));
    let bed = bed();
    dawn(&mut country, &mut [(&mut old, &bed), (&mut away, &bed)]);
    for _ in 0..8 {
        dawn(&mut country, &mut [(&mut old, &bed), (&mut dead, &crash)]);
    }
    assert!(dead.death().is_some());
    let young = Wild::new(config());
    assert_eq!(country.clock().day(), 10);
    for (mut wild, day) in [(old, 10), (dead, 9), (away, 2), (young, 1)] {
        wild = Wild::load(config(), &wild.save()).unwrap();
        assert_eq!(wild.day(), day);
        assert_eq!(wild.prey(&foul, &country, 640).day, day);
        if wild.death().is_none() {
            let mut there = country.clone();
            (0..90).for_each(|_| tick(&mut there, &mut [(&mut wild, &foul)]));
            assert_eq!(wild.vitals().sick(), day > 1, "jour {day}");
        }
    }
}

/// Seule dans un pays entamé, une vie neuve naît à l'aube suivante, plantes comprises ; à plusieurs elle
/// arrive à l'heure des autres.
#[test]
fn a_lone_newborn_begins_at_dawn() {
    let mut country = Country::from_day(SEED, 12);
    country.dawn_for_newborn(1);
    assert_eq!((country.clock().day(), country.clock().time()), (12, 0));
    country.force_time(NIGHT);
    let before = country.clone();
    country.dawn_for_newborn(2);
    assert_eq!(country, before);
    country.dawn_for_newborn(1);
    assert_eq!((country.clock().day(), country.clock().time()), (13, 0));
}

/// On rejoint un pays debout, même si l'on s'était couché avant de le quitter : la nuit de l'hôte ne
/// saute pas tant que l'arrivant ne s'est pas recouché.
#[test]
fn who_joins_is_awake() {
    let (bed, up) = (bed(), at(HOME));
    let mut country = Country::new(SEED);
    country.force_time(NIGHT);
    let mut host = Wild::new(config());
    tick(&mut country, &mut [(&mut host, &bed)]);
    assert!(host.resting());
    let mut guest = Wild::load(config(), &host.save()).unwrap();
    assert!(leaps([&host]) && !leaps([&host, &guest]));
    tick(&mut country, &mut [(&mut host, &bed), (&mut guest, &up)]);
    assert!(!leaps([&host, &guest]));
}

/// Deux bouches à la même plante : elle se vide pour les deux, au bout d'une plante mangée en tout. Tous
/// l'apprennent, celui qui n'y a pas mordu et le mort compris, qui entendra aussi l'aube.
#[test]
fn two_mouths_empty_the_same_plant() {
    let small = WildConfig {
        body: Body {
            senses: Some(BodySenses {
                bite_pm: 6,
                ..BodySenses::default()
            }),
            ..config().body
        },
        ..config()
    };
    let mut country = Country::new(SEED);
    let mut big = Wild::new(config());
    let mut small = Wild::new(small);
    let whole = [&big, &small].map(|wild| wild.bites_left(&country, 7));
    assert!(whole == [3, 4], "{whole:?}");
    let eat = Senses {
        meal: Some(Meal {
            kind: 0,
            food: 1,
            water: 1,
            plant: Some(7),
        }),
        acting: true,
        ..at(off(30, 0))
    };
    let idle = at(off(30, 0));
    let mut dead = Wild::new(config());
    let crash = Senses {
        fall: 9_000,
        ..idle
    };
    let (mut eaten, mut told) = ([0, 0], [0; 3]);
    while big.bites_left(&country, 7) > 0 {
        // Chacune sa bouchée : la grande d'abord.
        let who = usize::from(eaten[0] > 0);
        let senses = if who == 0 {
            [&eat, &idle]
        } else {
            [&idle, &eat]
        };
        let mut lives = [
            (&mut big, senses[0]),
            (&mut small, senses[1]),
            (&mut dead, &crash),
        ];
        tick(&mut country, &mut lives);
        for (k, wild) in [&mut big, &mut small, &mut dead].into_iter().enumerate() {
            for event in wild.drain_events() {
                match event {
                    WildEvent::Ate { .. } => eaten[k] += 1,
                    WildEvent::Emptied { plant: 7 } => told[k] += 1,
                    _ => {}
                }
            }
        }
    }
    assert_eq!(small.bites_left(&country, 7), 0);
    // Un tiers à la grande ; le reste, plus de deux quarts, en vaut trois à la petite.
    assert_eq!(eaten, [1, 3]);
    assert!(dead.death().is_some() && told == [1; 3], "{told:?}");
    dawn(&mut country, &mut [(&mut big, &idle), (&mut dead, &idle)]);
    assert_eq!(dead.drain_events(), [WildEvent::Dawn { day: 2 }]);
}

/// Une plante entamée se refait à la relecture : c'est la seule chose que le pays n'écrit pas.
#[test]
fn a_reload_forgets_only_the_plants_half_eaten() {
    let mut wild = Solo::new(config());
    let eat = |plant| Senses {
        meal: Some(Meal {
            kind: 0,
            food: 900,
            water: 500,
            plant: Some(plant),
        }),
        acting: true,
        ..at(off(30, 0))
    };
    while wild.bites_left(1) > 0 {
        wild.step(&eat(1));
    }
    while wild.bites_left(2) == 3 {
        wild.step(&eat(2));
    }
    let back = Country::load(SEED, &wild.country.save()).unwrap();
    let left = |country: &Country| [1, 2].map(|plant| wild.life.bites_left(country, plant));
    assert_eq!((left(&wild.country), left(&back)), ([0, 2], [0, 3]));
    assert_eq!(back.clock(), wild.country.clock());
}

fn sealed(mut values: Vec<i64>) -> Vec<u8> {
    values.push(hash(values.iter().flat_map(|v| v.to_le_bytes())) as i64);
    values.iter().flat_map(|v| v.to_le_bytes()).collect()
}

fn hash(bytes: impl IntoIterator<Item = u8>) -> u64 {
    bytes.into_iter().fold(0xCBF2_9CE4_8422_2325, |hash, byte| {
        (hash ^ u64::from(byte)).wrapping_mul(0x0100_0000_01B3)
    })
}

/// Abîmé, trop court, d'une autre version, d'une autre graine, ou une vie prise pour un pays :
/// refusé. Une valeur folle sous une somme juste : refusée ou ramenée, jamais de panique ensuite.
#[test]
fn broken_countries_are_refused_and_wild_values_never_panic() {
    let mut wild = Solo::new(config());
    wild.country.force_time(NIGHT);
    let [bytes, life] = wild.save();
    assert_eq!(Country::load(SEED, &bytes), Some(wild.country.clone()));
    assert_eq!(Country::load(SEED + 1, &bytes), None);
    assert_eq!(Country::load(SEED, &life), None);
    assert_eq!(Wild::load(config(), &bytes), None);
    for length in 0..bytes.len() {
        assert_eq!(Country::load(SEED, &bytes[..length]), None, "{length}");
    }
    for place in 0..bytes.len() {
        let mut broken = bytes.clone();
        broken[place] ^= 0x10;
        assert_eq!(Country::load(SEED, &broken), None, "{place}");
    }
    let (words, _) = bytes.as_chunks::<8>();
    let mut whole: Vec<i64> = words.iter().map(|w| i64::from_le_bytes(*w)).collect();
    whole.pop();
    assert_eq!(whole[0] & 0xFFFF_FFFF, COUNTRY_VERSION);
    for other in [-1, 1] {
        let mut version = whole.clone();
        version[0] += other;
        assert_eq!(Country::load(SEED, &sealed(version)), None);
    }
    let mut read = 0;
    for key in 0..6 {
        for value in [i64::MIN, -1, 5, 1 << 31, (1 << 32) - 1, i64::MAX] {
            let mut odd = whole.clone();
            odd.extend([key, value]);
            let Some(mut country) = Country::load(SEED, &sealed(odd)) else {
                continue;
            };
            read += 1;
            for _ in 0..DAWN {
                country.step();
            }
            assert!(country.clock().time() < DAWN);
            assert!(Country::load(SEED, &country.save()).is_some());
        }
    }
    assert!(read > 5, "{read}");
}

// --- L'essai de dix minutes ---

struct Flat;

impl Terrain for Flat {
    fn height_mm(&mut self, _: i64, _: i64) -> i32 {
        5_000
    }

    fn depth_mm(&mut self, _: i64, _: i64) -> i32 {
        -5_000
    }
}

/// Un pays de plaine : ses bêtes, ses plantes en ligne, les vies qui y marchent.
struct Game {
    country: Country,
    lives: Vec<Wild>,
    herds: Herds,
    bodies: Vec<(u32, Vec2, f32, f32)>,
    /// Empreinte de tout ce qu'on a vu passer, pas après pas.
    seen: u64,
    strikes: u32,
    deaths: u32,
}

impl Game {
    fn new(country: Country, lives: Vec<Wild>) -> Self {
        Self {
            herds: Self::herds(country.seed(), country.clock().day() > 4),
            country,
            lives,
            bodies: Vec::new(),
            seen: 0,
            strikes: 0,
            deaths: 0,
        }
    }

    fn born(seed: u64) -> Self {
        Self::new(Country::new(seed), vec![Wild::new(config())])
    }

    /// Au cinquième jour du pays et de la vie : les bêtes ne se retiennent plus.
    fn aged(seed: u64) -> Self {
        let mut game = Self::born(seed);
        let bed = bed();
        for _ in 0..4 {
            dawn(&mut game.country, &mut [(&mut game.lives[0], &bed)]);
        }
        Self::new(game.country, game.lives)
    }

    /// Le soir du cinquième jour, une espèce qui chasse et une territoriale à moins de 60 m du gîte.
    fn beset(seed: u64) -> Self {
        let mut game = Self::aged(seed);
        game.country.force_time(DUSK - 20 * TICK_HZ);
        let mut rng = Rng::new(seed);
        for (species, (_, id)) in (0..2).zip(squares_around(HOME, SIDE_MM)) {
            let place = off(rng.range(15, 40), rng.range(-40, 40));
            let group = Group {
                id,
                species,
                seed: rng.next_u64(),
                at: place,
                places: vec![place, place],
                instead: vec![],
                sheltered: false,
                stays: false,
            };
            game.herds.lay(id, Some(group));
        }
        game
    }

    /// Les bêtes telles que l'ouverture les pose : la sauvegarde n'en garde rien. `hunted` : une espèce
    /// qui chasse tient la moitié des places, la partie n'est pas une promenade.
    fn herds(seed: u64, hunted: bool) -> Herds {
        let land = Province {
            land: 60,
            temperature: 45,
            water: 50,
            light: 50,
            altitude: 3,
            biome: 3,
            by_land: [true; 2],
        };
        let mut fauna = Fauna::draw(seed, &[land; 32], 9).expect("land everywhere");
        let hunter = &mut fauna.species[0];
        (hunter.temperament, hunter.diet) = (Temperament::Hunting, Diet::Hunter);
        (hunter.start, hunter.paced) = (1, false);
        fauna.species[1].temperament = Temperament::Territorial;
        let mut herds = Herds::new(&fauna, 0, Temper::Brisk, Load::default());
        let mut rng = Rng::new(seed);
        let kinds = fauna.species.len() as u32;
        for (_, id) in squares_around(HOME, 3 * SIDE_MM) {
            let place = off(rng.range(-160, 160), rng.range(-160, 160));
            herds.lay(
                id,
                Some(Group {
                    id,
                    species: rng.below(kinds) * if hunted { rng.below(2) } else { 1 },
                    seed: rng.next_u64(),
                    at: place,
                    places: vec![place, place],
                    instead: vec![],
                    sheltered: false,
                    stays: false,
                }),
            );
        }
        for species in 0..kinds {
            herds.embody(
                species,
                herds::Build {
                    leg: 0.6,
                    sprint: 8.0,
                    radius: 0.7,
                    mass_g: 20_000,
                },
            );
        }
        herds
    }

    /// Les commandes de ce pas : manger de plante en plante, boire, rentrer dormir au soir. Elles ne
    /// dépendent que de l'heure du pays et du rang de la vie, jamais de l'écran.
    fn command(&self, rank: usize) -> Senses {
        let time = self.country.clock().time();
        if time >= DUSK - 30 * TICK_HZ {
            return bed();
        }
        let leg = time / (20 * TICK_HZ);
        let turn = time % (20 * TICK_HZ);
        let mut s = at(off(
            10 + leg as i32 * 4,
            (turn / 60) as i32 + 3 * rank as i32,
        ));
        s.speed = 1_500;
        s.water = (leg % 3 == 2).then_some(Water::Fresh);
        s.meal = (leg % 3 != 2).then_some(Meal {
            kind: 0,
            food: 900,
            water: 500,
            plant: Some(100 + leg),
        });
        s.acting = turn > 5 * TICK_HZ;
        s
    }

    /// Un pas du pays, des vies et des bêtes ; vrai si tous dorment encore.
    fn step(&mut self) -> bool {
        let senses: Vec<Senses> = (0..self.lives.len()).map(|k| self.command(k)).collect();
        for (id, at, heading, speed) in &self.bodies {
            self.herds.moved(*id, *at, *heading, *speed);
        }
        self.herds.set_day(self.country.clock().day());
        let prey = |(k, wild): (usize, &Wild)| herds::Player {
            id: herds::PLAYER - k as u32,
            ..wild.prey(&senses[k], &self.country, 640)
        };
        let preys: Vec<herds::Player> = self.lives.iter().enumerate().map(prey).collect();
        let dt = 1.0 / TICK_HZ as f32;
        self.bodies.clear();
        let mut seen = Vec::new();
        for beast in self.herds.step(dt, &preys, &mut Flat) {
            let speed = beast.pace * 8.0;
            let step = speed * dt * 1_000.0;
            let at = Vec2 {
                x: beast.at.x + (beast.heading.sin() * step) as i32,
                y: beast.at.y + (beast.heading.cos() * step) as i32,
            };
            self.bodies.push((beast.id, at, beast.heading, speed));
            seen.extend([beast.id, at.x as u32, at.y as u32, beast.heading.to_bits()]);
            if beast.strikes {
                self.strikes += 1;
                let species = beast.species;
                let far = |k: &usize| herds::apart(at, senses[*k].player).length();
                let near = (0..senses.len()).min_by_key(far).expect("a life");
                self.lives[near].strike(Blow { species, gap: 1 });
            }
        }
        let mut there: Vec<_> = self.lives.iter_mut().zip(&senses).collect();
        tick(&mut self.country, &mut there);
        let present = self.lives.len() as u32;
        let mut state = self.country.save();
        for wild in &mut self.lives {
            if wild.retry().is_some() {
                self.deaths += 1;
                self.country.turn_back(present);
            }
            state.extend(wild.save());
            state.extend(format!("{:?}", wild.drain_events()).into_bytes());
        }
        let bytes = seen.into_iter().flat_map(u32::to_le_bytes).chain(state);
        self.seen = hash(self.seen.to_le_bytes().into_iter().chain(bytes));
        leaps(&self.lives)
    }

    fn play(&mut self, minutes: u32) {
        for _ in 0..minutes * 60 * TICK_HZ {
            self.step();
        }
    }

    /// Joue jusque-là, un quart d'heure au plus.
    fn until(&mut self, there: impl Fn(&Clock) -> bool) {
        let mut left = 15 * 60 * TICK_HZ;
        while !there(self.country.clock()) {
            self.step();
            left -= 1;
            assert!(left > 0, "{:?}", self.country.clock());
        }
    }
}

/// Point 600 de la liste : même graine, mêmes commandes, dix minutes, même empreinte ; une autre
/// graine en donne une autre. Écrit juste après une aube puis relu, rien ne manque, et
/// douze minutes de plus, une nuit comprise, finissent comme sans relecture. Les bêtes, que rien ne garde, sont refaites dans
/// les deux parties comparées.
#[test]
fn ten_minutes_play_the_same_twice_and_across_a_save() {
    let whole = |seed| {
        let mut game = Game::aged(seed);
        game.play(10);
        (game.seen, game.country, game.lives, game.strikes)
    };
    let (first, other) = (whole(7), whole(8));
    assert_eq!(first, whole(7));
    assert_ne!(first.0, other.0);
    assert!(first.3 + other.3 > 0, "{} {}", first.3, other.3);

    let mut game = Game::aged(7);
    game.until(|clock| clock.day() == 6 && clock.time() > 50);
    let emptied = |plant: &u32| game.lives[0].bites_left(&game.country, *plant) == 0;
    assert!((100..130).filter(emptied).count() > 3 && !game.bodies.is_empty());
    let country = Country::load(7, &game.country.save()).expect("sound country");
    let life = Wild::load(config(), &game.lives[0].save()).expect("sound life");
    let mut back = Game::new(country, vec![life]);
    let mut straight = Game::new(game.country, game.lives);
    assert_eq!(
        (&back.country, &back.lives),
        (&straight.country, &straight.lives)
    );
    back.play(12);
    straight.play(12);
    println!(
        "{:?}, {} coups, {} morts",
        back.country.clock(),
        back.strikes,
        back.deaths
    );
    assert_eq!(back.seen, straight.seen);
    assert_eq!(
        (&back.country, &back.lives),
        (&straight.country, &straight.lives)
    );
    assert!(back.country.clock().day() >= 7 && back.lives[0].day() >= 7);
}

/// La nuit dormie va plus vite parce qu'une image joue plus de pas, pas parce qu'un pas compte plus : à un,
/// trois ou huit pas par image, l'aube trouve le même pays, la même vie et les mêmes bêtes.
#[test]
fn a_night_is_the_same_at_one_three_or_eight_steps_an_image() {
    let night = |pace| {
        let mut game = Game::beset(7);
        game.lives[0].strike(Blow { species: 0, gap: 0 });
        game.until(|clock| clock.time() > DUSK);
        let there = |game: &Game| game.country.clock().day() == 6;
        let count = frames(&mut game, pace, Game::step, there);
        assert_eq!(*game.country.clock(), *Country::from_day(7, 6).clock());
        let state = (game.country.save(), game.lives[0].save(), game.bodies);
        (count, (state, game.seen))
    };
    let [(one, slow), (three, brisk), (eight, fast)] = [1, 3, 8].map(night);
    assert_eq!(slow, brisk);
    assert_eq!(slow, fast);
    let whole = NAP - 1;
    let awaited = [whole, whole.div_ceil(3), whole.div_ceil(8)];
    assert_eq!([one, three, eight], awaited);
}

/// Au gîte, rien de ce qui rôde dehors n'arrête la nuit : elle dure 26 s vue du joueur, à huit pas par
/// image. Une espèce qui chasse et une territoriale vivent à moins de 60 m, et un coup part vers lui à
/// chaque pas. Trente nuits en `--release`.
#[test]
fn no_beast_outside_the_den_slows_the_night() {
    let mut longest = 0;
    for seed in 0..if cfg!(debug_assertions) { 4 } else { 30 } {
        let mut game = Game::beset(seed);
        game.until(|clock| clock.time() > DUSK);
        let mut near = 0;
        let step = |game: &mut Game| {
            let close =
                |body: &&(u32, Vec2, f32, f32)| herds::apart(body.1, HOME).length() < 60_000;
            near += game.bodies.iter().filter(close).count();
            game.lives[0].strike(Blow { species: 0, gap: 2 });
            game.step()
        };
        let there = |game: &Game| game.country.clock().day() == 6;
        longest = frames(&mut game, 8, step, there).max(longest);
        assert!(near as u32 > NAP, "{seed}: {near}");
    }
    println!("{longest} images au plus");
    assert!(longest <= 27 * TICK_HZ, "{longest}");
}

/// Endormi, le corps vit huit fois moins vite, à toute vitesse d'affichage : une nuit de 210 s l'use de
/// 26 s. Une plaie d'une minute se referme donc une demi-minute après l'aube.
#[test]
fn a_night_asleep_wears_the_body_an_eighth() {
    let mut wild = Solo::new(config());
    let out = at(off(400, 0));
    while !wild.vitals().wounded() {
        wild.strike(Blow { species: 1, gap: 0 });
        wild.step(&out);
    }
    wild.force_clock(DUSK);
    (0..NAP).for_each(|_| wild.step(&bed()));
    assert_eq!((wild.day(), wild.clock()), (2, 0));
    assert!(wild.vitals().wounded());
    let mut left = 0_u32;
    while wild.vitals().wounded() {
        wild.step(&at(HOME));
        left += 1;
    }
    let awaited = WOUND - NAP / 8;
    assert!(left.abs_diff(awaited) <= 2, "{left}, {awaited}");
}

/// La même chose à deux : une seconde vie arrive en pleine nuit, passe l'aube, puis repart.
#[test]
fn a_guest_comes_by_night_and_goes_the_same_twice() {
    let whole = |seed| {
        let mut game = Game::born(seed);
        game.until(|clock| clock.is_night());
        let night = *game.country.clock();
        game.country.dawn_for_newborn(2);
        assert_eq!(*game.country.clock(), night);
        game.lives.push(Wild::new(config()));
        game.until(|clock| clock.day() == night.day() + 1 && clock.time() > 3_000);
        let guest = game.lives.pop().expect("the guest");
        assert_eq!((guest.day(), game.lives[0].day()), (2, 2));
        game.play(5);
        (game.seen, game.country, game.lives, guest)
    };
    let first = whole(7);
    assert_eq!(first, whole(7));
    assert_ne!(first.0, whole(8).0);
}

/// Règle 82 : les octets d'un pays joué sans bêtes, des entiers seulement, ne changent ni d'une machine à
/// l'autre ni d'un jour à l'autre. S'ils changent exprès, `COUNTRY_VERSION` aussi.
#[test]
fn the_bytes_of_a_played_country_are_frozen() {
    let mut game = Game::born(7);
    for _ in 0..DAWN + 1_500 {
        let s = game.command(0);
        tick(&mut game.country, &mut [(&mut game.lives[0], &s)]);
    }
    let bytes = game.country.save();
    assert!(game.country.clock().day() == 2 && bytes.len() > 100);
    assert_eq!((COUNTRY_VERSION, hash(bytes)), (1, 15646376758320662707));
}
