//! La faune d'une planète (spec 018, règles 16 à 18, 21, 23 à 29, 37 et 38).

use core_sim::fauna::{
    births, gap_at, mass_g, may_press, provinces, react, trust_after, Deed, Diet, Fauna, Province,
    Reaction, Scene, Species, Temperament, COLD_BELOW, DRY_BELOW, HIGH_ABOVE, HOT_ABOVE, ICE_BELOW,
    LEAST_LAND, MOST_SPECIES, PROVINCES, RESERVED, WET_ABOVE,
};
use core_sim::planet::WorldMap;
use core_sim::shore::Temper;
use core_sim::Rng;

const SEEDS: u64 = 200;
const PLAYER_G: u64 = 18_000;

const ALL_LAND: [&str; 4] = ["########"; 4];
const ORDINARY: [&str; 4] = ["##..###.", "###.####", ".##..##.", ".#....#."];
/// Huit îles, puis seize : à quatre espèces chacune, seize îles en demandent 64.
const ISLES: [&str; 4] = ["#...#...", "..#...#.", "#...#...", "..#...#."];
const CHECKERS: [&str; 4] = ["#.#.#.#.", ".#.#.#.#", "#.#.#.#.", ".#.#.#.#"];

type Provinces = [Province; PROVINCES];

/// Une carte d'essai : glace au nord, chaud au sud, froid tout au sud, un massif et des côtes.
fn map_of(rows: [&str; 4], seed: u64) -> Provinces {
    let mut rng = Rng::new(seed ^ 0xCA57);
    std::array::from_fn(|p| {
        let (row, column) = (p / 8, p % 8);
        let mut near = |value: i32| value + rng.range(-5, 5);
        Province {
            land: if rows[row].as_bytes()[column] == b'#' {
                60
            } else {
                0
            },
            temperature: near([14, 45, 68, 34][row]),
            water: near([20, 35, 60, 80, 75, 55, 40, 22][column]),
            light: near([35, 55, 75, 45][row]),
            altitude: near([10, 20, 45, 70, 40, 20, 10, 10][column]),
            biome: (p % 12) as u8,
            by_land: [true; 2],
        }
    })
}

fn lands(map: &Provinces) -> Vec<usize> {
    (0..PROVINCES).filter(|p| map[*p].land > 0).collect()
}

fn drawn(rows: [&str; 4], seed: u64) -> (Provinces, Fauna) {
    let map = map_of(rows, seed);
    let lands = lands(&map);
    let birth = lands[seed as usize % lands.len()];
    let fauna = Fauna::draw(seed, &map, birth).expect("a birthplace on land");
    (map, fauna)
}

/// On va de l'une à l'autre à pied.
fn neighbours(map: &Provinces, a: usize, b: usize) -> bool {
    let next = |a: usize, b: usize| {
        let east = a / 8 * 8 + (a + 1) % 8;
        (b == east && map[a].by_land[0]) || (b == a + 8 && map[a].by_land[1])
    };
    map[a].land > 0 && map[b].land > 0 && (next(a, b) || next(b, a))
}

fn alone(map: &Provinces, p: usize) -> bool {
    !(0..PROVINCES).any(|q| neighbours(map, p, q))
}

/// Trois voisines au climat proche du sien, mais trop différentes entre elles pour partager.
fn crossroads(map: &Provinces, p: usize) -> bool {
    let near: Vec<usize> = (0..PROVINCES)
        .filter(|q| neighbours(map, p, *q) && bearable(&map[p], &map[*q]))
        .collect();
    let apart = |a: &usize, b: &usize| !bearable(&map[*a], &map[*b]);
    near.iter().any(|a| {
        near.iter()
            .any(|b| apart(a, b) && near.iter().any(|c| apart(a, c) && apart(b, c)))
    })
}

fn provinces_of(species: &Species) -> Vec<usize> {
    (0..PROVINCES).filter(|p| species.lives_in(*p)).collect()
}

/// La même espèce peut vivre dans ces deux provinces (règle 38).
fn bearable(a: &Province, b: &Province) -> bool {
    (a.temperature - b.temperature).abs() <= 30
        && (a.water - b.water).abs() <= 50
        && (a.altitude - b.altitude).abs() <= 50
}

/// Un manquement : la garantie, puis où.
type Fault = (&'static str, String);

/// Les garanties, dans l'ordre du tableau de [`real_maps_ten_seeds`].
const PROMISES: [&str; 11] = [
    "tirage impossible",
    "carte signalée « strained »",
    "plus de 56 espèces",
    "plus de 52 : une rivale sans place",
    "aire de plus de quatre provinces, ou en morceaux",
    "espèce hors de ce qu'elle supporte",
    "province sous son plancher",
    "niveaux d'une province (deux dessous, une ou deux égales, une dessus)",
    "voisines sans espèce commune, sans excuse",
    "voisines à moins de deux espèces d'écart",
    "les trois compagnes du lieu de naissance",
];

/// Ce qui tient sur toute carte : plafond, aires d'un seul tenant et supportables, foyer.
fn range_faults(map: &Provinces, fauna: &Fauna) -> Vec<Fault> {
    let mut faults = Vec::new();
    if fauna.species.len() > MOST_SPECIES {
        faults.push((PROMISES[2], format!("{}", fauna.species.len())));
    }
    for (rank, species) in fauna.species.iter().enumerate() {
        assert_eq!(species.number as usize, rank);
        let next = fauna.species[0].body_seed.wrapping_add(rank as u64);
        assert_eq!(species.body_seed, next);
        assert!(species.lives_in(species.cradle));
        assert_eq!(species.habitat, map[species.cradle].biome);
        let provinces = provinces_of(species);
        let mut reached = vec![provinces[0]];
        for _ in 0..3 {
            for p in &provinces {
                if !reached.contains(p) && reached.iter().any(|r| neighbours(map, *r, *p)) {
                    reached.push(*p);
                }
            }
        }
        if provinces.len() > 4 || reached.len() != provinces.len() {
            faults.push((PROMISES[4], format!("{provinces:?}")));
        }
        let stands = |a: &usize| {
            let mut all = provinces.iter();
            map[*a].land > 0 && all.all(|b| bearable(&map[*a], &map[*b]))
        };
        if !provinces.iter().all(stands) {
            faults.push((PROMISES[5], format!("{provinces:?}")));
        }
    }
    faults
}

/// Paires de voisines de terre, et celles que leur climat sépare au point qu'aucune espèce ne peut
/// les partager.
#[derive(Default)]
struct Pairs {
    all: u32,
    barriers: u32,
}

/// Planchers et voisinages (règles 17, 18 et 23).
fn floor_faults(map: &Provinces, fauna: &Fauna) -> (Vec<Fault>, Pairs) {
    let (mut faults, mut pairs) = (Vec::new(), Pairs::default());
    for p in lands(map) {
        let living: Vec<&Species> = fauna.living_in(p).collect();
        let at = |fits: &dyn Fn(i32) -> bool| living.iter().filter(|s| fits(s.start)).count();
        let eats = |diet| living.iter().any(|s| s.diet == diet);
        let scant = map[p].temperature < ICE_BELOW || map[p].land < LEAST_LAND || alone(map, p);
        if scant && p != fauna.birth && !crossroads(map, p) {
            // Deux suffisent, dont une à chasser.
            if living.len() < 2 || !(eats(Diet::Grazer) || eats(Diet::SmallPrey)) {
                faults.push((PROMISES[6], format!("scant {p}")));
            }
        } else {
            let table = [Diet::Grazer, Diet::SmallPrey, Diet::Hunter];
            if living.len() < 4 || !table.into_iter().all(eats) {
                faults.push((PROMISES[6], format!("{p}")));
            }
            let levels = [at(&|gap| gap < 0), at(&|gap| gap == 0), at(&|gap| gap > 0)];
            if !matches!(levels, [2, 1 | 2, 1]) {
                faults.push((PROMISES[7], format!("{p}: {levels:?}")));
            }
        }
        for q in (p + 1..PROVINCES).filter(|q| neighbours(map, p, *q)) {
            let shared = living.iter().filter(|s| s.lives_in(q)).count();
            pairs.all += 1;
            if !bearable(&map[p], &map[q]) {
                pairs.barriers += 1;
            } else if shared == 0 {
                faults.push((PROMISES[8], format!("{p} {q}")));
            }
            if living.len() + fauna.living_in(q).count() - 2 * shared < 2 {
                faults.push((PROMISES[9], format!("{p} {q}")));
            }
        }
    }
    (faults, pairs)
}

/// Les trois garanties du lieu de naissance, à tout cran du joueur (règle 21) : trois espèces
/// distinctes, une sociable, une plus faible, une plus forte qui est un danger et non une bête qui
/// fuit.
fn birth_faults(fauna: &Fauna) -> Vec<Fault> {
    use Temperament::{Hunting, Sociable, Territorial};
    let born = |s: &&Species| s.lives_in(fauna.birth);
    let paced: Vec<&Species> = fauna.species.iter().filter(|s| s.paced).collect();
    let holds = |rung: u32| {
        let gap = |s: &Species| gap_at(fauna.seed, s, rung);
        let friend = |s: &Species| s.temperament == Sociable && s.diet != Diet::Hunter;
        let danger = |s: &Species| gap(s) == 1 && matches!(s.temperament, Hunting | Territorial);
        // Trois rôles, trois bêtes : la sociable ne tient pas aussi le rôle de la plus faible.
        let pair = |f: &Species| {
            let mut others = paced.iter().filter(|w| w.number != f.number);
            friend(f) && others.any(|w| gap(w) < 0)
        };
        paced.len() == 3
            && paced.iter().all(born)
            && paced.iter().any(|s| danger(s))
            && paced.iter().any(|s| pair(s))
    };
    let mut faults = Vec::new();
    if fauna.species.iter().filter(born).any(|s| s.start > 1) {
        faults.push((PROMISES[7], "+2 at the birthplace".to_owned()));
    }
    if !(0..=30).all(holds) {
        faults.push((PROMISES[10], format!("{}", fauna.birth)));
    }
    faults
}

fn assert_none(seed: u64, faults: &[Fault]) {
    assert!(faults.is_empty(), "seed {seed}: {faults:?}");
}

/// Ce que donnent les vraies cartes : manquements par garantie, et ce qui est permis mais compté.
#[derive(Default)]
struct Census {
    draws: u32,
    species: Vec<usize>,
    faults: Vec<Fault>,
    pairs: Pairs,
    isles: u32,
    /// Espèces au froid, au chaud, au sec, à l'humide, en altitude.
    climates: [u32; 5],
    /// Tirages où chacun de ces climats a au moins une espèce.
    present: [u32; 5],
    /// Craintives, territoriales, chasseuses, sociables.
    manners: [u32; 4],
    /// Provinces d'après leur nombre de caractères différents, de un à quatre.
    mixes: [u32; 4],
    /// Les provinces de terre de toutes les cartes.
    lands: Vec<Province>,
}

impl Census {
    /// La carte de cette graine, et une faune pour chacun des dix lieux de naissance.
    fn of(seed: u64) -> Self {
        let world = WorldMap::generate(seed);
        let map = provinces(&world);
        let isles = lands(&map).iter().filter(|p| alone(&map, **p)).count() as u32;
        let mut census = Self {
            lands: lands(&map).into_iter().map(|p| map[p]).collect(),
            ..Self::default()
        };
        for (key, birth) in births(&world) {
            let mut found: Vec<Fault> = Vec::new();
            census.draws += 1;
            census.isles += isles;
            if let Some(fauna) = Fauna::draw(seed, &map, birth) {
                let count = fauna.species.len();
                census.species.push(count);
                if fauna.strained {
                    found.push((PROMISES[1], String::new()));
                }
                if count > MOST_SPECIES - RESERVED {
                    found.push((PROMISES[3], format!("{count}")));
                }
                found.extend(range_faults(&map, &fauna));
                let (floors, pairs) = floor_faults(&map, &fauna);
                found.extend(floors);
                census.pairs.all += pairs.all;
                census.pairs.barriers += pairs.barriers;
                found.extend(birth_faults(&fauna));
                for species in &fauna.species {
                    census.manners[species.temperament as usize] += 1;
                }
                for p in lands(&map) {
                    let kinds = fauna
                        .living_in(p)
                        .fold(0_u32, |set, s| set | 1 << s.temperament as u32);
                    census.mixes[kinds.count_ones() as usize - 1] += 1;
                }
                let mut here = [0; 5];
                for home in fauna.species.iter().map(|s| s.home) {
                    let is = [
                        home.temperature < COLD_BELOW,
                        home.temperature > HOT_ABOVE,
                        home.water < DRY_BELOW,
                        home.water > WET_ABOVE,
                        home.altitude > HIGH_ABOVE,
                    ];
                    here.iter_mut()
                        .zip(is)
                        .for_each(|(n, is)| *n += u32::from(is));
                }
                for (climate, count) in here.into_iter().enumerate() {
                    census.climates[climate] += count;
                    census.present[climate] += u32::from(count > 0);
                }
            } else {
                found.push((PROMISES[0], String::new()));
            }
            let at = |(promise, place)| (promise, format!("seed {seed} {key} {place}"));
            census.faults.extend(found.into_iter().map(at));
        }
        census
    }

    /// Une carte est longue à faire : quatre fils au plus.
    fn over(seeds: std::ops::RangeInclusive<u64>) -> Self {
        let mut whole = Self::default();
        std::thread::scope(|scope| {
            let threads: Vec<_> = (0..4)
                .map(|rank| {
                    let mine = seeds.clone().skip(rank).step_by(4);
                    scope.spawn(move || mine.map(Self::of).collect::<Vec<_>>())
                })
                .collect();
            for part in threads.into_iter().flat_map(|t| t.join().expect("a map")) {
                whole.draws += part.draws;
                whole.species.extend(part.species);
                whole.faults.extend(part.faults);
                whole.pairs.all += part.pairs.all;
                whole.pairs.barriers += part.pairs.barriers;
                whole.isles += part.isles;
                for climate in 0..5 {
                    whole.climates[climate] += part.climates[climate];
                    whole.present[climate] += part.present[climate];
                }
                for rank in 0..4 {
                    whole.manners[rank] += part.manners[rank];
                    whole.mixes[rank] += part.mixes[rank];
                }
                whole.lands.extend(part.lands);
            }
        });
        whole
    }

    fn print(&self) {
        println!(
            "| Garantie | Manquements | Tirages touchés sur {} |",
            self.draws
        );
        println!("|---|---|---|");
        for promise in PROMISES {
            let mine: Vec<&Fault> = self.faults.iter().filter(|f| f.0 == promise).collect();
            // « seed N lieu … » : les deux mots qui suivent disent le tirage.
            let mut draws: Vec<Vec<&str>> = mine
                .iter()
                .map(|f| f.1.split(' ').skip(1).take(2).collect())
                .collect();
            draws.sort();
            draws.dedup();
            println!("| {promise} | {} | {} |", mine.len(), draws.len());
        }
        let (least, most) = (self.species.iter().min(), self.species.iter().max());
        println!("\nspecies: {least:?} to {most:?}");
        println!(
            "neighbours: {}, kept apart by climate (allowed): {}; provinces without neighbour: {}",
            self.pairs.all, self.pairs.barriers, self.isles
        );
        println!(
            "fearful, territorial, hunting, sociable: {:?}",
            self.manners
        );
        println!("provinces with 1, 2, 3, 4 temperaments: {:?}", self.mixes);
        self.print_climates();
        for (promise, place) in self.faults.iter().take(40) {
            println!("- {promise}: {place}");
        }
    }
}

impl Census {
    /// Ce que valent les provinces, et ce que chaque seuil en retient.
    fn print_climates(&self) {
        let all: usize = self.species.iter().sum();
        let count =
            |fits: &dyn Fn(&Province) -> bool| self.lands.iter().filter(|p| fits(p)).count();
        type Field = fn(&Province) -> i32;
        let fields: [(&str, Field); 4] = [
            ("land", |p| p.land),
            ("temperature", |p| p.temperature),
            ("water", |p| p.water),
            ("altitude", |p| p.altitude),
        ];
        for (name, field) in fields {
            let mut values: Vec<i32> = self.lands.iter().map(field).collect();
            values.sort_unstable();
            let at = |part: usize| values[(values.len() - 1) * part / 10];
            println!(
                "{name}: {} to {}, tenths 1 5 9: {} {} {}",
                at(0),
                at(10),
                at(1),
                at(5),
                at(9)
            );
        }
        println!(
            "of {} provinces: ice {}, too little land {}",
            self.lands.len(),
            count(&|p| p.temperature < ICE_BELOW),
            count(&|p| p.land < LEAST_LAND)
        );
        let kept = [
            ("cold", count(&|p| p.temperature < COLD_BELOW)),
            ("hot", count(&|p| p.temperature > HOT_ABOVE)),
            ("dry", count(&|p| p.water < DRY_BELOW)),
            ("wet", count(&|p| p.water > WET_ABOVE)),
            ("high", count(&|p| p.altitude > HIGH_ABOVE)),
        ];
        for ((name, provinces), (species, draws)) in kept
            .into_iter()
            .zip(self.climates.into_iter().zip(self.present))
        {
            println!("{name}: {provinces} provinces, {species}/{all} species, in {draws} draws");
        }
    }
}

/// Les vraies cartes tiennent toutes les garanties, d'où que l'on parte. Trois minutes sans
/// optimisation : ce test ne tourne tout seul qu'en `--release`, en une demi-minute.
#[test]
#[cfg_attr(debug_assertions, ignore = "two maps: run in release")]
fn real_maps_hold_every_rule() {
    let census = Census::over(1..=2);
    census.print();
    assert_eq!(census.draws, 20);
    assert!(census.faults.is_empty());
}

/// Le compte entier, dix graines et dix lieux de naissance :
/// `cargo test --release -p core_sim --test fauna -- --ignored --nocapture real_maps`.
#[test]
#[ignore = "ten maps: run in release"]
fn real_maps_ten_seeds() {
    let census = Census::over(1..=10);
    census.print();
    assert_eq!(census.draws, 100);
    assert!(census.faults.is_empty());
}

#[test]
fn ordinary_maps_hold_every_rule() {
    let (mut provinces, mut living) = (0, 0);
    for rows in [ORDINARY, ISLES] {
        for seed in 0..SEEDS {
            let (map, fauna) = drawn(rows, seed);
            assert!(!fauna.strained, "seed {seed}");
            for p in lands(&map).into_iter().filter(|_| rows == ORDINARY) {
                let prey = |s: &Species| s.diet == Diet::SmallPrey && gap_at(seed, s, 8) < 0;
                provinces += 1;
                living += fauna.living_in(p).count();
                // Sur la glace, deux espèces suffisent, sans petite proie.
                let ice = map[p].temperature < ICE_BELOW;
                assert!(
                    ice || fauna.living_in(p).any(prey),
                    "seed {seed}, province {p}"
                );
            }
            assert_none(seed, &range_faults(&map, &fauna));
            assert_none(seed, &floor_faults(&map, &fauna).0);
            assert_none(seed, &birth_faults(&fauna));
        }
    }
    println!("{living} homes in {provinces} provinces");
}

/// Tout en terre, la carte la plus dure : 32 provinces, 40 espèces.
#[test]
fn a_world_without_sea_is_tight_but_fair() {
    let (mut strained, mut pairs, mut barriers) = (0, 0, 0);
    for seed in 0..SEEDS {
        let (map, fauna) = drawn(ALL_LAND, seed);
        assert_none(seed, &range_faults(&map, &fauna));
        assert_none(seed, &birth_faults(&fauna));
        if fauna.strained {
            strained += 1;
        } else {
            let (faults, met) = floor_faults(&map, &fauna);
            assert_none(seed, &faults);
            pairs += met.all;
            barriers += met.barriers;
        }
    }
    println!("strained {strained}/{SEEDS}, climate barriers {barriers}/{pairs} pairs");
    assert!(strained <= SEEDS / 20, "{strained}");
}

/// Seize îles tiennent sous le plafond, à deux espèces au moins. Trente-deux n'y tiennent pas : le
/// plafond l'emporte, aucune n'est déserte, et la faune le dit.
#[test]
fn isles_make_do_with_two_and_too_many_say_so() {
    for seed in 0..SEEDS {
        let (map, fauna) = drawn(CHECKERS, seed);
        assert!(!fauna.strained, "seed {seed}");
        assert_none(seed, &range_faults(&map, &fauna));
        assert_none(seed, &floor_faults(&map, &fauna).0);
        assert_none(seed, &birth_faults(&fauna));

        let mut map = map_of(ALL_LAND, seed);
        map.iter_mut().for_each(|p| p.by_land = [false; 2]);
        let fauna = Fauna::draw(seed, &map, 9).expect("land");
        assert!(fauna.strained);
        assert_none(seed, &range_faults(&map, &fauna));
        assert_none(seed, &birth_faults(&fauna));
        assert!((0..PROVINCES).all(|p| fauna.living_in(p).count() >= 1));
    }
}

/// Une glace entre trois voisines sans espèce possible en commun : deux espèces n'y suffisent pas.
#[test]
fn a_crossroads_feeds_every_neighbour() {
    for seed in 0..SEEDS {
        let mut map = map_of(ALL_LAND, seed);
        let climates = [(11, 18, 59), (10, 33, 100), (12, 7, 34), (19, 43, 38)];
        for (p, province) in map.iter_mut().enumerate() {
            province.by_land = [p == 10 || p == 11, p == 11];
        }
        for (p, temperature, water) in climates {
            (map[p].temperature, map[p].water, map[p].altitude) = (temperature, water, 3);
        }
        assert!(crossroads(&map, 11));
        // Les autres sont des îles : trop pour le plafond, mais le carrefour passe d'abord.
        for p in (0..PROVINCES).filter(|p| !climates.iter().any(|c| c.0 == *p) && p % 3 > 0) {
            map[p].land = 0;
        }
        let birth = 19;
        let fauna = Fauna::draw(seed, &map, birth).expect("land");
        assert!(!fauna.strained, "seed {seed}");
        assert_none(seed, &range_faults(&map, &fauna));
        assert_none(seed, &floor_faults(&map, &fauna).0);
    }
}

/// Aucune aire ne traverse la mer, même entre deux provinces qui se touchent. Partout le même
/// climat, pour ne juger que la mer : deux terres à l'ouest, une à l'est, et une île, la 12.
#[test]
fn no_range_crosses_the_sea() {
    for seed in 0..SEEDS {
        let map: Provinces = std::array::from_fn(|p| {
            let (row, column) = (p / 8, p % 8);
            let isle = p == 12;
            Province {
                land: 60,
                temperature: 45,
                water: 50,
                light: 60,
                altitude: 5,
                biome: 3,
                by_land: [
                    !isle && p != 11 && column != 3 && column != 7,
                    !isle && p != 4 && (row != 1 || column > 3),
                ],
            }
        });
        assert!(alone(&map, 12));
        let fauna = Fauna::draw(seed, &map, seed as usize % PROVINCES).expect("land");
        assert!(!fauna.strained, "seed {seed}");
        assert_none(seed, &range_faults(&map, &fauna));
        assert_none(seed, &floor_faults(&map, &fauna).0);
        assert_none(seed, &birth_faults(&fauna));
    }
}

#[test]
fn same_seed_same_fauna_other_seed_other_fauna() {
    // La province de naissance, sans les numéros ni les graines de corps.
    let faces = |fauna: &Fauna| {
        let mut list: Vec<String> = fauna
            .living_in(fauna.birth)
            .map(|s| {
                let traits = s.traits(s.start, PLAYER_G);
                format!(
                    "{:?} {:?} {traits:?} {} {} {}",
                    s.diet, s.temperament, s.fat, s.fur, s.limbs
                )
            })
            .collect();
        list.sort();
        list
    };
    let map = map_of(ORDINARY, 0);
    let draw = |seed| Fauna::draw(seed, &map, 9).expect("land");
    for seed in 0..SEEDS {
        let (one, other) = (draw(seed), draw(seed + 1_000));
        assert_eq!(one, draw(seed));
        assert_ne!(faces(&one), faces(&other), "seed {seed}");
    }
    // Valeur témoin : si elle change, les parties en cours changent. Le vouloir, monter
    // `FAUNA_VERSION`, puis la remplacer.
    let print = draw(7).fingerprint();
    assert_eq!(print, 0x7be2_44f3_8707_a3c2, "{print:#018x}");
    assert!(Fauna::draw(7, &map, 2).is_none(), "born at sea");
    assert!(Fauna::draw(7, &map, PROVINCES).is_none());
}

/// Une espèce sur six environ est sociable (règle 26) ; seul un chasseur chasse.
#[test]
fn temperaments_fit_diets() {
    let (mut all, mut sociable) = (0, 0);
    for seed in 0..SEEDS {
        for s in drawn(ORDINARY, seed).1.species {
            all += 1;
            sociable += u32::from(s.temperament == Temperament::Sociable);
            if s.temperament == Temperament::Hunting {
                assert_eq!(s.diet, Diet::Hunter);
            }
            assert!(s.diet != Diet::Hunter || s.temperament != Temperament::Sociable);
        }
    }
    assert!(
        (13..=20).contains(&(sociable * 100 / all)),
        "{sociable}/{all}"
    );
}

/// Règle 21 : l'écart reste dans ses bornes et ne penche d'aucun côté à la longue.
#[test]
fn gaps_stay_bounded_and_even() {
    let mut counts = [0_i32; 5];
    for seed in 0..SEEDS {
        let fauna = drawn(ORDINARY, seed).1;
        for species in fauna.species.iter().filter(|s| !s.paced) {
            for rung in 0..=30 {
                let gap = gap_at(seed, species, rung);
                assert!((-2..=2).contains(&gap));
                // Une petite proie ne nous rattrape jamais : elle est comptée à part.
                if species.diet == Diet::SmallPrey {
                    assert!(gap <= -1);
                } else if rung == 30 {
                    counts[(gap + 2) as usize] += 1;
                }
            }
        }
    }
    let all: i32 = counts.iter().sum();
    assert!(
        counts.iter().all(|c| (15..=25).contains(&(c * 100 / all))),
        "{counts:?}"
    );
    let lean = (counts[3] + counts[4] - counts[0] - counts[1]).abs();
    assert!(lean * 100 / all <= 8, "{counts:?}");
}

/// Règle 7 : la masse reste dans la fourchette du niveau, quel que soit le climat.
#[test]
fn mass_follows_the_level() {
    let bands = [(5, 20), (20, 60), (70, 180), (250, 800), (800, 1_600)];
    for species in &drawn(ORDINARY, 3).1.species {
        for player in [5_000, PLAYER_G, 100_000] {
            for (gap, (low, high)) in (-2..=2).zip(bands) {
                let mass = mass_g(species.traits(gap, player).size) * 100;
                assert!(
                    (low * player..=high * player).contains(&mass),
                    "{gap} {mass}"
                );
            }
        }
    }
}

/// Règle 37 : plus gras, plus velu, plus court et plus lourd au froid qu'au chaud, à niveau égal ;
/// plus lent au sec qu'à l'humide.
#[test]
fn climate_shapes_the_species() {
    // Graisse, fourrure, extrémités, masse à niveau égal (en millièmes du joueur), nombre.
    let (mut cold, mut hot) = ([0_u64; 5], [0_u64; 5]);
    let (mut dry, mut wet) = ([0_u64; 2], [0_u64; 2]);
    for seed in 0..SEEDS {
        for s in drawn(ALL_LAND, seed).1.species {
            let add = |sums: &mut [u64; 5]| {
                let mass = mass_g(s.traits(0, PLAYER_G).size) * 1_000 / PLAYER_G;
                let values = [s.fat.into(), s.fur.into(), s.limbs.into(), mass, 1];
                sums.iter_mut().zip(values).for_each(|(sum, v)| *sum += v);
            };
            if s.home.temperature < COLD_BELOW {
                add(&mut cold);
            } else if s.home.temperature > HOT_ABOVE {
                add(&mut hot);
            }
            let tempo = [s.nature.tempo.into(), 1];
            if s.home.water < 30 {
                dry.iter_mut().zip(tempo).for_each(|(sum, v)| *sum += v);
            } else if s.home.water > 70 {
                wet.iter_mut().zip(tempo).for_each(|(sum, v)| *sum += v);
            }
        }
    }
    let mean = |sums: &[u64; 5]| [0, 1, 2, 3].map(|i| sums[i] * 1_000 / sums[4]);
    let (cold, hot) = (mean(&cold), mean(&hot));
    println!("cold {cold:?} hot {hot:?} (fat, fur, limbs, mass)");
    assert!(cold[0] > hot[0] + 1_000 && cold[1] > hot[1] + 1_000);
    assert!(hot[2] > cold[2] + 1_000);
    assert!(cold[3] > hot[3]);
    assert!(wet[0] * dry[1] > dry[0] * wet[1]);
}

/// Règle 24, une assertion par case, puis les règles 26, 28 et 29.
#[test]
fn reactions_follow_the_table() {
    use Reaction::*;
    use Temperament::*;
    let day = Scene {
        distance_mm: 5_000,
        ..Scene::default()
    };
    let far = |distance_mm| Scene { distance_mm, ..day };
    let night = Scene { night: true, ..day };
    let wounded = Scene {
        wounded: true,
        ..day
    };
    let young = Scene { young: true, ..day };
    let hidden = Scene {
        sheltered: true,
        ..day
    };
    let swims = Scene {
        in_water: true,
        ..day
    };
    let again = Scene {
        charged: true,
        ..day
    };
    let struck = Scene {
        attacked: true,
        ..day
    };
    let heard = Scene { heard: true, ..day };

    // Chasseuse.
    for gap in [-2, -1] {
        let seen = [night, wounded, young].map(|scene| react(Hunting, gap, 0, &scene));
        assert_eq!(seen, [Ignore, Ignore, Hunt]);
    }
    let even = [day, night, wounded].map(|scene| react(Hunting, 0, 0, &scene));
    assert_eq!(even, [Ignore, Hunt, Hunt]);
    let above = [day, hidden, swims].map(|scene| react(Hunting, 1, 0, &scene));
    assert_eq!(above, [Hunt, Ignore, Ignore]);
    let top = [day, hidden, swims].map(|scene| react(Hunting, 2, 0, &scene));
    assert_eq!(top, [Hunt, Ignore, Hunt]);
    assert_eq!(react(Hunting, 2, 0, &far(60_000)), Ignore);

    // Territoriale : ignore, menace, puis cède, charge une fois, ou va jusqu'à sa limite.
    for gap in -2..=2 {
        assert_eq!(react(Territorial, gap, 0, &far(16_000)), Ignore);
        assert_eq!(react(Territorial, gap, 0, &far(15_000)), Threaten);
    }
    for gap in [-2, -1] {
        assert_eq!(react(Territorial, gap, 0, &day), Flee);
    }
    assert_eq!(react(Territorial, 0, 0, &day), Charge);
    assert_eq!(react(Territorial, 0, 0, &again), Threaten);
    for gap in [1, 2] {
        assert_eq!(react(Territorial, gap, 0, &day), Charge);
        let chase = |distance_mm| Scene {
            distance_mm,
            ..again
        };
        assert_eq!(react(Territorial, gap, 0, &chase(39_000)), Charge);
        assert_eq!(react(Territorial, gap, 0, &chase(41_000)), Ignore);
    }

    // Si le joueur attaque.
    for temperament in [Territorial, Hunting, Sociable] {
        assert_eq!(react(temperament, -2, 0, &struck), Flee);
        assert_eq!(react(temperament, -1, 0, &struck), Charge);
        assert_eq!(react(temperament, 0, 0, &struck), Charge);
    }
    assert_eq!(react(Hunting, 1, 0, &struck), Hunt);
    assert_eq!(react(Hunting, 2, 0, &struck), Hunt);
    assert_eq!(react(Territorial, 1, 0, &struck), Charge);
    assert_eq!(react(Territorial, 2, 0, &struck), Charge);

    // Au gîte, et dans l'eau jusqu'à +1 : menacer au plus, même provoquée, lancée ou attaquée.
    for (gap, trust, scene) in (-2..=2)
        .flat_map(|gap| [-50, 0, 50].map(|trust| (gap, trust)))
        .flat_map(|(gap, trust)| [day, again, struck].map(|scene| (gap, trust, scene)))
    {
        let inside = Scene {
            sheltered: true,
            ..scene
        };
        let wet = Scene {
            in_water: true,
            ..scene
        };
        for temperament in [Territorial, Hunting, Sociable, Fearful] {
            let held = |scene| !matches!(react(temperament, gap, trust, &scene), Charge | Hunt);
            assert!(held(inside), "{temperament:?} {gap} {trust}");
            assert!(gap == 2 || held(wet), "{temperament:?} {gap} {trust}");
        }
    }
    assert_eq!(react(Territorial, 1, 0, &hidden), Threaten);
    assert_eq!(react(Territorial, 1, 0, &swims), Threaten);
    assert_eq!(react(Territorial, 2, 0, &swims), Charge);

    // Craintive et sociable, puis les paliers de la confiance.
    assert_eq!(react(Fearful, 0, 0, &day), Ignore);
    assert_eq!(react(Fearful, 0, 0, &heard), Flee);
    assert_eq!(react(Fearful, 0, 30, &heard), Ignore);
    assert_eq!(react(Fearful, 0, -31, &far(28_000)), Flee);
    assert_eq!(react(Sociable, 0, 0, &far(20_000)), Approach);
    assert_eq!(react(Sociable, 0, 0, &heard), Flee);
    assert_eq!(react(Sociable, 0, 30, &heard), Ignore);
    assert_eq!(react(Sociable, 0, 60, &heard), Approach);
    assert_eq!(react(Territorial, 0, -31, &far(12_000)), Charge);
    assert_eq!(react(Territorial, 2, 30, &day), Threaten);
    assert_eq!(react(Hunting, 2, 30, &day), Ignore);

    // Règle 25 : deux au plus, sauf en allure Rude.
    let pack = [Hunt, Flee, Charge, Threaten, Hunt];
    let calm = may_press(Temper::Brisk, &pack);
    assert_eq!(calm, [true, false, true, false, false]);
    let harsh = may_press(Temper::Harsh, &pack);
    assert_eq!(harsh, [true, false, true, true, true]);
}

#[test]
fn trust_moves_by_deeds_within_bounds() {
    use Temperament::*;
    let deeds = [
        (Deed::StayedCalm, 4),
        (Deed::LeftFood, 8),
        (Deed::DroveHunterOff, 15),
        (Deed::RanThrough, -5),
        (Deed::Wounded, -20),
        (Deed::Killed, -40),
    ];
    for (deed, change) in deeds {
        assert_eq!(trust_after(Sociable, 10, deed), 10 + change);
    }
    assert_eq!(trust_after(Fearful, 95, Deed::LeftFood), 100);
    assert_eq!(trust_after(Fearful, -90, Deed::Killed), -100);
    assert_eq!(trust_after(Hunting, 25, Deed::DroveHunterOff), 30);
    assert_eq!(trust_after(Hunting, -90, Deed::Killed), -100);
}

/// Le nom part de la graine du monde et du numéro ; le tirage de la faune n'en sait rien.
#[test]
fn every_species_of_a_world_has_its_own_name() {
    for seed in 1..=20 {
        let names = |fauna: &Fauna| fauna.species.iter().map(Species::name).collect::<Vec<_>>();
        let (map, fauna) = drawn(ORDINARY, seed);
        let first = names(&fauna);
        let again = Fauna::draw(seed, &map, fauna.birth).unwrap();
        assert_eq!(first, names(&again));
        println!("{seed}: {}", first.join(" "));
        let mut heads: Vec<_> = first.iter().map(|n| &n[..3]).collect();
        heads.sort_unstable();
        heads.dedup();
        assert_eq!(heads.len(), first.len(), "{seed}: {first:?}");
    }
}
