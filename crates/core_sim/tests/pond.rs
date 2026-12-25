//! La mare tirée (spec 021), règles 1 à 10.

use std::collections::{BTreeMap, BTreeSet};
use std::ops::RangeInclusive;

use core_sim::pond::{
    compared, holds_roles, Pond, WildSpecies, HUES, LEAST_APART, MATTERS, RIVAL_GAP_PC, SMALL_TIER,
};
use core_sim::rules::{size_refusal, tier_radius, TIER_RADIUS_UM};
use core_sim::{
    Action, Complements, Grouping, SiteModifiers, Temperament, World, WorldConfig, UNITS_PER_UM,
};
use creature_core::cell::{encode, presets, rim_distance};

const SEEDS: u64 = 200;
const SETTINGS: RangeInclusive<i32> = 85..=115;

fn pond(seed: u64, site: u8, rivals: u8) -> Pond {
    let site = SiteModifiers::for_site(site);
    Pond::draw(seed, site, &presets::player(), rivals)
}

fn config(seed: u64, site: u8) -> WorldConfig {
    let mut config = WorldConfig {
        complements: Complements::ALL,
        site: SiteModifiers::for_site(site),
        ..WorldConfig::default()
    };
    pond(seed, site, 3).furnish(&mut config);
    config
}

/// Matière des cellules sauvages à la naissance, à un facteur près.
fn matter(herds: impl Iterator<Item = (u8, u32)>) -> i64 {
    let of = |tier: u8| i64::from(TIER_RADIUS_UM[usize::from(tier)]).pow(2);
    herds.map(|(tier, count)| of(tier) * i64::from(count)).sum()
}

/// Avance droit devant puis fait demi-tour ; rend l'allure de croisière et le demi-tour.
fn swims(recipe: &core_sim::CellRecipe, tier: u8, wish: i32) -> (i32, bool) {
    let stats = creature_core::cell::CellStats::of(recipe);
    let mut body = core_sim::Body {
        radius: tier_radius(tier),
        ..core_sim::Body::default()
    };
    let mut push = |x: i32, ticks: u32| {
        (0..ticks).for_each(|_| _ = body.swim(&stats, core_sim::Vec2 { x, y: 0 }, 4_096));
        (body.vel.length(), body.angle())
    };
    let (speed, _) = push(wish, 150);
    let (_, angle) = push(-127, 150);
    (speed, angle.abs_diff(1 << 15) < 15 * 182)
}

#[test]
fn species_hold_every_role_in_every_pond() {
    let fixed = matter(
        WorldConfig::default()
            .wild
            .iter()
            .map(|s| (s.tier, s.count)),
    );
    let (mut tiers_seen, mut closest) = (BTreeMap::new(), u32::MAX);
    let (player, _) = swims(&presets::player(), 3, 127);
    for seed in 0..SEEDS {
        let site = SiteModifiers::for_site((seed % 9) as u8 + 1);
        let pond = pond(seed, (seed % 9) as u8 + 1, 0);
        let species = &pond.species;
        // Règles 1 et 2.
        let tiers: Vec<u8> = species.iter().map(|s| s.tier).collect();
        assert!((4..=5).contains(&tiers.len()) && tiers.is_sorted());
        assert_eq!((tiers[0], tiers[tiers.len() - 1]), (1, 7));
        assert!(tiers[1..tiers.len() - 1]
            .iter()
            .all(|t| (2..=6).contains(t)));
        assert!(holds_roles(&tiers), "{seed}: {tiers:?}");
        *tiers_seen.entry(tiers).or_insert(0) += 1;
        // Règle 3.
        let total = matter(species.iter().map(|s| (s.tier, s.count)));
        assert!((total - fixed).abs() * 5 <= fixed, "{seed}: {total}");
        for (i, s) in species.iter().enumerate() {
            // Règle 4.
            let (_, turns) = swims(&s.recipe, s.tier, 127);
            assert!(turns, "{seed}: species {i} cannot turn around");
            let rim = s.recipe.rim();
            assert!((1..32).all(|k| rim[k] == rim[32 - k]));
            for other in &species[..i] {
                closest = closest.min(rim_distance(&s.recipe, &other.recipe));
                assert_ne!(s.matter, other.matter);
            }
            // Règle 5.
            assert!((1..=MATTERS).contains(&s.matter) && s.shade <= 1_000);
            // Règle 6 : 100 est la fuite ordinaire, 65 la chasse, 127 celle de l'embusquée.
            let m = s.manner;
            for v in [m.vigilance, m.reach, m.pace] {
                assert!(SETTINGS.contains(&v));
            }
            let hunt = if m.temperament == Temperament::Ambusher {
                127
            } else {
                65
            };
            let at = |wish: i32| swims(&s.recipe, s.tier, (wish * m.pace / 100).min(127)).0;
            assert!(
                at(100) * 100 < player * 80,
                "{seed}: {i} outruns the player"
            );
            assert!(at(hunt) * 100 < player * 92, "{seed}: {i} cannot be outrun");
            // Règle 7.
            match m.temperament {
                Temperament::Plain => panic!("{seed}: no temperament"),
                Temperament::Ambusher => assert!(site.light < 130),
                Temperament::Gregarious => assert!(site.light > 60 && site.richness > 60),
                Temperament::Shy | Temperament::Opportunist => {}
            }
        }
        // Règles 3 et 6 bis.
        let swarm = &species[0];
        assert!(swarm.elders == Some(0) || swarm.elders == Some(swarm.count));
        assert!(swarm.elders == Some(0) || species[1].tier > 2, "{seed}");
        for (i, s) in species.iter().enumerate() {
            let grouping = s.manner.grouping;
            assert_eq!(s.tier > SMALL_TIER, grouping == Grouping::Alone);
            assert!(species[..i].iter().all(|o| o.plan != s.plan));
            if s.tier <= SMALL_TIER {
                assert!(species[..i].iter().all(|o| o.manner.grouping != grouping));
                let gregarious = s.manner.temperament == Temperament::Gregarious;
                assert!(!(gregarious && grouping == Grouping::Loose));
            }
            assert!(grouping != Grouping::Packs || site.light > 60 && site.richness > 60);
        }
        assert!(
            ![1, 4].contains(&species[0].matter),
            "{seed}: swarm like its food"
        );
        let kinds = species.iter().map(|s| s.manner.temperament);
        assert!(kinds.clone().any(|t| Some(t) != kinds.clone().next()));
    }
    println!("closest outlines: {closest}; tiers: {tiers_seen:?}");
    assert!(closest >= LEAST_APART, "{closest}");
    assert!(tiers_seen.len() >= 5);
}

#[test]
fn rivals_are_fair_and_told_apart() {
    let (mut names, mut least) = (Vec::new(), i32::MAX);
    let mut like_a_species = Vec::new();
    for seed in 0..SEEDS {
        let Pond {
            rivals, species, ..
        } = pond(seed, (seed % 9) as u8 + 1, 3);
        for h in species.iter().filter_map(WildSpecies::hue) {
            like_a_species.extend(rivals.iter().map(|r| (i32::from(r.hue) - h).abs()));
        }
        assert_eq!(rivals.len(), 3);
        for (i, r) in rivals.iter().enumerate() {
            // Règle 8.
            for v in compared(&r.recipe, &presets::player()) {
                assert!(
                    (v - 100).abs() <= RIVAL_GAP_PC,
                    "{seed}: rival {i} at {v} %"
                );
            }
            assert!(swims(&r.recipe, 3, 127).1);
            assert_ne!(r.recipe, presets::player());
            // Règle 9.
            assert!((HUES.0..=HUES.1).contains(&i32::from(r.hue)) && r.depth <= 1_000);
            // Règle 10.
            assert!((4..=8).contains(&r.name.len()), "{}", r.name);
            assert!(r.name.bytes().all(|b| b.is_ascii_alphabetic()));
            for other in &rivals[..i] {
                least = least.min((i32::from(r.hue) - i32::from(other.hue)).abs());
                assert_ne!(r.name.as_bytes()[0], other.name.as_bytes()[0]);
            }
            names.push(r.name.clone());
        }
    }
    println!("closest hues: {least}\n{}", names[..120].join(" "));
    assert!(least >= 40, "{least}");
    let near = like_a_species.iter().filter(|gap| **gap < 25).count();
    let closest = like_a_species.iter().min();
    println!(
        "near a species: {near} of {}, {closest:?}",
        like_a_species.len()
    );
    assert!(near * 100 <= like_a_species.len() * 6 && closest >= Some(&15));
    let all = names.len();
    let unique: BTreeSet<_> = names.into_iter().collect();
    assert!(unique.len() * 100 > all * 85, "{} of {all}", unique.len());
    // Une partie peut en compter onze.
    assert_eq!(pond(1, 1, 11).rivals.len(), 11);
}

#[test]
fn a_seed_and_a_place_give_one_pond_and_no_two_alike() {
    for site in 1..=9 {
        assert_eq!(pond(5, site, 3), pond(5, site, 3));
    }
    let look = |p: &Pond| -> Vec<Vec<u8>> { p.species.iter().map(|s| encode(&s.recipe)).collect() };
    for seed in 0..SEEDS {
        let (a, b) = (pond(seed, 1, 3), pond(seed + 1_000, 1, 3));
        assert_ne!(a.fingerprint(), b.fingerprint());
        assert!(look(&a).iter().all(|body| !look(&b).contains(body)));
        assert_ne!(a.rivals[0].recipe, b.rivals[0].recipe);
    }
    let print = pond(42, 3, 3).fingerprint();
    // Figée : si elle change, `POND_VERSION` doit changer aussi.
    assert_eq!(print, 0x59E2_CBD3_9D59_F279, "got {print:#018x}");
}

/// Deux mares se distinguent par leur essaim : son plan de corps ou sa façon de se grouper.
#[test]
fn two_swarms_seldom_look_alike() {
    let swarm = |seed: u64| pond(seed, 1, 0).species[0].clone();
    let swarms: Vec<_> = (0..SEEDS).map(swarm).collect();
    let (mut told, mut pairs, mut same_plan) = (0, 0, 0);
    for (i, a) in swarms.iter().enumerate() {
        for b in &swarms[..i] {
            pairs += 1;
            same_plan += u32::from(a.plan == b.plan);
            told += u32::from(a.plan != b.plan || a.manner.grouping != b.manner.grouping);
        }
    }
    let stout = swarms.iter().filter(|s| s.elders != Some(0)).count();
    println!("told apart: {told} of {pairs}, same plan {same_plan}; stout: {stout} of {SEEDS}");
    assert!(told * 100 >= pairs * 95);
}

/// Les groupes se tiennent pendant que la mare vit : après une minute et demie, la plupart des
/// suiveuses sont à quelques rayons d'une autre de leur groupe.
#[test]
fn groups_hold_together_as_the_pond_lives() {
    for grouping in [Grouping::Pairs, Grouping::Files, Grouping::Packs] {
        let drawn = |seed: &u64| pond(*seed, 1, 3).species[0].manner.grouping == grouping;
        let seed = (1..).find(drawn).unwrap();
        let mut world = World::new(seed, config(seed, 1));
        for second in 1..=90 {
            (0..30).for_each(|_| world.step());
            if second % 30 != 0 {
                continue;
            }
            let own: Vec<_> = world.cells().iter().filter(|c| c.species == 1).collect();
            let group = |c: &core_sim::Cell| c.place.unwrap() / grouping.size();
            let (mut held, mut followers) = (0, 0);
            for c in &own {
                let mates = own.iter().filter(|o| o.id != c.id && group(o) == group(c));
                let gap = |o: &&&core_sim::Cell| c.body.pos.to(o.body.pos).length();
                if let Some(nearest) = mates.min_by_key(gap) {
                    followers += 1;
                    held += i32::from(gap(&nearest) < 4 * c.body.radius);
                }
            }
            println!("{grouping:?}, seed {seed}, {second} s: {held} of {followers} together");
            assert!(held * 10 >= followers * 7);
        }
    }
}

/// Le premier entré garde son corps, les suivants prennent celui des rivales.
#[test]
fn players_enter_with_their_own_bodies() {
    let config = config(7, 1);
    let mut world = World::new(7, config.clone());
    for id in [4, 9, 2, 6, 1] {
        world.join(id);
    }
    let body = |id: u8| &world.species()[usize::from(world.player(id).unwrap().species)].recipe;
    assert_eq!(*body(4), config.player_recipe);
    for (id, rival) in [9, 2, 6].into_iter().zip(&config.rivals) {
        assert_eq!(body(id), rival);
    }
    assert_eq!(*body(1), config.player_recipe);
    let wild = world.temperament(1);
    assert_eq!(wild, config.manners[0].temperament);
}

/// Sans joueur, une mare tirée ne se vide pas et n'explose pas.
#[test]
fn drawn_ponds_stay_populated() {
    let grown = std::thread::scope(|scope| {
        let runs: Vec<_> = (1..=9_u8)
            .map(|site| {
                scope.spawn(move || {
                    let mut world = World::new(site.into(), config(site.into(), site));
                    (0..3_000).for_each(|_| world.step());
                    world
                })
            })
            .collect();
        runs.into_iter()
            .map(|r| r.join().unwrap())
            .collect::<Vec<_>>()
    });
    for (site, world) in (1..=9_u8).zip(grown) {
        for (index, wild) in config(site.into(), site).wild.iter().enumerate() {
            let own = |c: &&core_sim::Cell| usize::from(c.species) == index + 1;
            let count = world.cells().iter().filter(own).count() as u32;
            println!("site {site}, tier {}: {count} of {}", wild.tier, wild.count);
            assert!(count <= wild.count && count * 4 >= wild.count * 3);
        }
        assert!(world.size() == 2_048 * UNITS_PER_UM && !world.food().is_empty());
    }
}

/// Une rivale garde son corps à la renaissance ; après une division, ses ébauches et sa sœur
/// partent de lui, et elle renaît avec la forme choisie.
#[test]
fn a_rival_keeps_her_body_through_death_and_division() {
    let mut config = config(3, 1);
    config.size_um = 512;
    config.wild.iter_mut().for_each(|s| s.count = 0);
    let own = config.rivals[0].clone();
    let mut world = World::new(3, config);
    world.join(1);
    world.join(2);
    let body = |world: &World, species: u8| world.species()[usize::from(species)].recipe.clone();
    // Le joueur, au plus haut palier, va avaler la rivale, qui ne bouge pas.
    let swallow = |world: &mut World| {
        world.force_tier(1, 7);
        let deaths = world.report(2).unwrap().deaths.len();
        for _ in 0..3_000 {
            let cell = |id: u8| world.cell(world.player(id).unwrap().cell);
            if let (Some(me), Some(prey)) = (cell(1), cell(2)) {
                let to = me.body.pos.to(prey.body.pos).with_length(120);
                let (dx, dy) = (to.x as i8, to.y as i8);
                world.apply(1, Action::Move { dx, dy }).unwrap();
            }
            world.step();
            let dead = world.report(2).unwrap().deaths.len() > deaths;
            if dead && world.player(2).unwrap().cell != 0 {
                return;
            }
        }
        panic!("never swallowed");
    };
    swallow(&mut world);
    let reborn = world.player(2).unwrap();
    assert_eq!(reborn.rival, Some(0));
    assert_eq!(body(&world, world.cell(reborn.cell).unwrap().species), own);

    world.force_tier(2, 5);
    world.apply(2, Action::Divide).unwrap();
    let sister = world.cells().iter().find(|c| c.sister_of == Some(2));
    assert_eq!(body(&world, sister.unwrap().species), own);
    let drafts = world.player(2).unwrap().drafts.clone();
    assert!(drafts.iter().all(|d| d.recipe != own));
    // Même contour, un organite de plus ou changé : une ébauche de son corps, pas du nôtre.
    assert!(drafts.iter().all(|d| rim_distance(&d.recipe, &own) == 0));
    world.apply(2, Action::Choose { index: 0 }).unwrap();
    swallow(&mut world);
    let reborn = world.player(2).unwrap();
    assert_eq!((reborn.rival, reborn.lineage_tier), (Some(0), 5));
    let species = world.cell(reborn.cell).unwrap().species;
    assert_eq!(body(&world, species), drafts[0].recipe);
}

/// Règle 2 en partie : à chaque seconde, chaque palier du joueur a sa proie, sa menace et sa
/// concurrente, alors que les cellules mangent, grandissent et meurent. Une absence de quelques
/// secondes est permise : le temps qu'une aînée avalée soit remplacée.
#[test]
fn every_role_stays_filled_as_the_pond_lives() {
    // Des paliers de naissance où la concurrente du 3, du 4, du 5 ou du 6 est une aînée.
    let ponds = [(1, 1), (5, 2), (7, 5), (1, 3)];
    std::thread::scope(|scope| {
        for (site, seed) in ponds {
            scope.spawn(move || {
                let mut world = World::new(seed, config(seed, site));
                let mut absent = [0; 4];
                for second in 0..240 {
                    (0..30).for_each(|_| world.step());
                    for (me, absent) in (3..=6_u8).zip(&mut absent) {
                        let rank = |c: &core_sim::Cell| c.tier;
                        let takes = |eater: u8, prey: u8| {
                            size_refusal(true, tier_radius(eater), tier_radius(prey)).is_none()
                        };
                        let cells = world.cells();
                        let filled = cells.iter().map(rank).any(|t| takes(me, t))
                            && cells.iter().map(rank).any(|t| takes(t, me))
                            && cells.iter().map(rank).any(|t| t == me);
                        *absent = if filled { 0 } else { *absent + 1 };
                        assert!(*absent <= 10, "seed {seed}, tier {me}, second {second}");
                    }
                }
            });
        }
    });
}
