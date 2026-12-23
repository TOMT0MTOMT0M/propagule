//! La faune d'une planète (spec 018, règles 16 à 18, 21, 23 à 29, 37 et 38).

use core_sim::fauna::{
    gap_at, mass_g, may_press, react, trust_after, Deed, Diet, Fauna, Province, Reaction, Scene,
    Species, Temperament, COLD_BELOW, HOT_ABOVE, ICE_BELOW, MOST_SPECIES, PROVINCES,
};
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
fn map(rows: [&str; 4], seed: u64) -> Provinces {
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
        }
    })
}

fn lands(map: &Provinces) -> Vec<usize> {
    (0..PROVINCES).filter(|p| map[*p].land > 0).collect()
}

fn drawn(rows: [&str; 4], seed: u64) -> (Provinces, Fauna) {
    let map = map(rows, seed);
    let lands = lands(&map);
    let birth = lands[seed as usize % lands.len()];
    let fauna = Fauna::draw(seed, &map, birth).expect("a birthplace on land");
    (map, fauna)
}

fn neighbours(a: usize, b: usize) -> bool {
    let across = (a % 8).abs_diff(b % 8);
    across.min(8 - across) + (a / 8).abs_diff(b / 8) == 1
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

/// Ce qui tient sur toute carte : plafond, aires d'un seul tenant et supportables, foyer.
fn check_ranges(map: &Provinces, fauna: &Fauna) {
    assert!(fauna.species.len() <= MOST_SPECIES);
    for (rank, species) in fauna.species.iter().enumerate() {
        assert_eq!(species.number as usize, rank);
        let next = fauna.species[0].body_seed.wrapping_add(rank as u64);
        assert_eq!(species.body_seed, next);
        let provinces = provinces_of(species);
        assert!((1..=4).contains(&provinces.len()));
        assert!(provinces.iter().all(|p| map[*p].land > 0));
        assert!(species.lives_in(species.cradle));
        assert_eq!(species.habitat, map[species.cradle].biome);
        let mut reached = vec![provinces[0]];
        for _ in 0..3 {
            for p in &provinces {
                if !reached.contains(p) && reached.iter().any(|r| neighbours(*r, *p)) {
                    reached.push(*p);
                }
            }
        }
        assert_eq!(reached.len(), provinces.len(), "seed {}", fauna.seed);
        for a in &provinces {
            assert!(provinces.iter().all(|b| bearable(&map[*a], &map[*b])));
        }
    }
}

/// Planchers et voisinages (règles 17, 18 et 23). Rend les paires de voisines, et celles que leur
/// climat sépare au point qu'aucune espèce ne peut les partager.
fn check_floors(map: &Provinces, fauna: &Fauna) -> (u32, u32) {
    let (mut pairs, mut barriers) = (0, 0);
    for p in lands(map) {
        let living: Vec<&Species> = fauna.living_in(p).collect();
        let at = |fits: &dyn Fn(i32) -> bool| living.iter().filter(|s| fits(s.start)).count();
        if map[p].temperature < ICE_BELOW && p != fauna.birth {
            assert!(living.len() >= 2);
        } else {
            for diet in [Diet::Grazer, Diet::SmallPrey, Diet::Hunter] {
                assert!(living.iter().any(|s| s.diet == diet), "{diet:?}");
            }
            assert_eq!(at(&|gap| gap < 0), 2);
            assert!((1..=2).contains(&at(&|gap| gap == 0)));
            assert_eq!(at(&|gap| gap > 0), 1);
        }
        for q in lands(map)
            .into_iter()
            .filter(|q| *q > p && neighbours(p, *q))
        {
            let both = fauna
                .species
                .iter()
                .filter(|s| s.lives_in(p) && s.lives_in(q));
            let shared = both.count();
            let apart = living.len() + fauna.living_in(q).count() - 2 * shared;
            assert!(apart >= 2, "seed {} {p} {q}", fauna.seed);
            pairs += 1;
            if bearable(&map[p], &map[q]) {
                assert!(shared >= 1, "seed {} {p} {q}", fauna.seed);
            } else {
                barriers += 1;
            }
        }
    }
    (pairs, barriers)
}

/// Les trois garanties du lieu de naissance, à tout cran du joueur (règle 21).
fn check_birth(fauna: &Fauna) {
    let living: Vec<&Species> = fauna.living_in(fauna.birth).collect();
    assert!(living.iter().all(|s| s.start < 2));
    let paced: Vec<&Species> = fauna.species.iter().filter(|s| s.paced).collect();
    assert_eq!(paced.len(), 3);
    assert!(paced.iter().all(|s| s.lives_in(fauna.birth)));
    for rung in 0..=30 {
        let gap = |s: &Species| gap_at(fauna.seed, s, rung);
        assert!(paced.iter().all(|s| gap(s) == s.start));
        let sociable = |s: &Species| s.temperament == Temperament::Sociable;
        // Trois espèces distinctes : la sociable ne tient pas aussi le rôle de la plus faible.
        assert!(living.iter().any(|s| sociable(s)));
        assert!(paced.iter().filter(|s| gap(s) < 0).count() >= 1);
        // La plus forte est un danger, pas une bête qui fuit.
        let danger = |s: &Species| {
            matches!(
                s.temperament,
                Temperament::Hunting | Temperament::Territorial
            )
        };
        assert!(paced.iter().any(|s| gap(s) == 1 && danger(s)));
    }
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
            check_ranges(&map, &fauna);
            check_floors(&map, &fauna);
            check_birth(&fauna);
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
        check_ranges(&map, &fauna);
        check_birth(&fauna);
        if fauna.strained {
            strained += 1;
        } else {
            let (all, cut) = check_floors(&map, &fauna);
            pairs += all;
            barriers += cut;
        }
    }
    println!("strained {strained}/{SEEDS}, climate barriers {barriers}/{pairs} pairs");
    assert!(strained <= SEEDS / 20, "{strained}");
}

/// Seize îles : 64 espèces pour tenir les planchers. Le plafond l'emporte, et la faune le dit.
#[test]
fn too_many_isles_break_the_floor_openly() {
    let (mut fewest, mut poor) = (usize::MAX, 0);
    for seed in 0..SEEDS {
        let (map, fauna) = drawn(CHECKERS, seed);
        check_ranges(&map, &fauna);
        check_birth(&fauna);
        for p in lands(&map) {
            let count = fauna.living_in(p).count();
            fewest = fewest.min(count);
            poor += u32::from(count < 4 && map[p].temperature >= ICE_BELOW);
        }
        assert!(fauna.strained);
    }
    println!("fewest species on an isle: {fewest}; isles under four: {poor}");
    assert!(fewest >= 2);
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
    let map = map(ORDINARY, 0);
    let draw = |seed| Fauna::draw(seed, &map, 9).expect("land");
    for seed in 0..SEEDS {
        let (one, other) = (draw(seed), draw(seed + 1_000));
        assert_eq!(one, draw(seed));
        assert_ne!(faces(&one), faces(&other), "seed {seed}");
    }
    // Valeur témoin : si elle change, les parties en cours changent. Le vouloir, monter
    // `FAUNA_VERSION`, puis la remplacer.
    let print = draw(7).fingerprint();
    assert_eq!(print, 0xb412_e89a_30ea_2616, "{print:#018x}");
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
    let bands = [(20, 50), (50, 80), (80, 125), (125, 200), (200, 400)];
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
