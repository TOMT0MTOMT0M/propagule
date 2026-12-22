//! Critères de la spec 002 : déterminisme, conservation, stabilité, écologie, évolution.

use std::thread;

use eco_sim::{Feeding, Params, Site, SpeciesId, World};

const LONG_RUN: u32 = 5_000;
const SEEDS: u64 = 20;

/// Lance un monde par graine, en parallèle, et rend les résultats dans l'ordre des graines.
fn for_seeds<T: Send>(seeds: u64, job: impl Fn(u64) -> T + Sync) -> Vec<T> {
    thread::scope(|scope| {
        let handles: Vec<_> = (0..seeds)
            .map(|seed| {
                let job = &job;
                scope.spawn(move || job(seed))
            })
            .collect();
        handles
            .into_iter()
            .map(|handle| handle.join().expect("a seed panicked"))
            .collect()
    })
}

fn advance(world: &mut World, generations: u32) {
    for _ in 0..generations {
        world.advance();
    }
}

fn without_evolution() -> Params {
    Params {
        evolution_interval: 0,
        ..Params::default()
    }
}

fn of_role(world: &World, role: Feeding) -> Vec<SpeciesId> {
    world
        .living_species()
        .filter(|&s| world.genome(s).is_some_and(|g| g.role() == role))
        .collect()
}

fn role_biomass(world: &World, role: Feeding) -> i64 {
    of_role(world, role).iter().map(|&s| world.biomass(s)).sum()
}

fn nutrients(world: &World) -> i64 {
    world.zones().iter().map(|z| z.nutrients).sum()
}

fn harvest_share(world: &mut World, species: SpeciesId, percent: u64) -> u64 {
    (0..world.zones().len())
        .map(|zone| {
            let wanted = (world.population(species, zone) * percent).div_ceil(100);
            world.harvest(species, zone, wanted)
        })
        .sum()
}

#[test]
fn same_seed_same_history() {
    let run = |seed| {
        let mut world = World::new(seed, Params::default());
        advance(&mut world, LONG_RUN);
        world.state_hash()
    };
    let (first, second) = (for_seeds(3, run), for_seeds(3, run));
    assert_eq!(first, second);
    assert!(first[0] != first[1] && first[1] != first[2]);
    // Valeur témoin : si elle change, le déroulement des graines a changé. Le vouloir, monter
    // `MODEL_VERSION`, puis la remplacer.
    assert_eq!(first[0], 0xca38_9059_655c_586d, "{first:016x?}");
}

/// Sert surtout en mode debug, où un dépassement d'entier arrête le test.
#[test]
fn the_largest_capacity_does_not_overflow() {
    let params = Params {
        capacity: 1 << 28,
        ..Params::default()
    };
    let mut world = World::new(1, params);
    advance(&mut world, 1_000);
    assert_eq!(world.total_matter(), world.matter_balance());
}

#[test]
fn the_hash_sees_a_single_missing_individual() {
    let mut world = World::new(5, Params::default());
    let copy = world.clone();
    assert_eq!(world.state_hash(), copy.state_hash());
    assert_eq!(world.harvest(SpeciesId(0), 0, 1), 1);
    assert_ne!(world.state_hash(), copy.state_hash());
}

#[test]
fn matter_is_neither_created_nor_lost() {
    for_seeds(4, |seed| {
        let mut world = World::new(seed, Params::default());
        for generation in 0..2_000u32 {
            world.advance();
            if generation % 100 == 50 {
                let species = world.living_species().next().expect("life");
                harvest_share(&mut world, species, 30);
            }
            assert_eq!(world.total_matter(), world.matter_balance());
            for zone in world.zones() {
                assert!(zone.nutrients >= 0 && zone.organics >= 0 && zone.detritus >= 0);
            }
        }
    });
}

#[test]
fn twenty_seeds_stay_alive_bounded_and_diverse() {
    let results = for_seeds(SEEDS, |seed| {
        let mut world = World::new(seed, Params::default());
        let capacity: i64 = world.zones().iter().map(|z| z.capacity).sum();
        for _ in 0..LONG_RUN {
            world.advance();
            let living: i64 = world.living_species().map(|s| world.biomass(s)).sum();
            assert!(living > 0, "seed {seed}: everything died");
            assert!(living < capacity, "seed {seed}: explosion");
        }
        world.living_species().count()
    });
    println!("living species per seed: {results:?}");
    assert!(results.iter().filter(|&&n| n >= 3).count() > SEEDS as usize / 2);
}

#[test]
fn evolution_grows_a_consistent_tree() {
    for_seeds(6, |seed| {
        let mut world = World::new(seed, Params::default());
        let founders = world.tree().len();
        advance(&mut world, LONG_RUN);
        let tree = world.tree();
        assert!(tree.len() > founders, "seed {seed}: no speciation");
        for (index, record) in tree.iter().enumerate() {
            assert_eq!(record.id.0 as usize, index);
            assert!(record.founder.is_valid());
            assert!(record.born <= world.generation());
            assert!(record.extinct.is_none_or(|end| end >= record.born));
            assert_eq!(
                record.extinct.is_none(),
                world.total_population(record.id) > 0
            );
            match record.parent {
                None => assert!(index < founders && record.born == 0),
                Some(parent) => {
                    assert!(parent.0 < record.id.0, "a parent comes first");
                    let parent = &tree[parent.0 as usize];
                    assert!(parent.born < record.born);
                    assert!(parent.extinct.is_none_or(|end| end >= record.born));
                    assert!(
                        parent.founder.distance(&record.founder)
                            > world.params().speciation_distance
                    );
                }
            }
        }
        assert!(tree.windows(2).all(|pair| pair[0].born <= pair[1].born));
    });
}

#[test]
fn producers_fade_in_the_dark() {
    for_seeds(5, |seed| {
        let dark = Site {
            surface_light: 0,
            ..Site::reference()
        };
        let mut lit = World::new(seed, without_evolution());
        let mut night = World::at_site(seed, without_evolution(), &dark);
        let start = role_biomass(&night, Feeding::Photosynthesis);
        advance(&mut lit, 300);
        advance(&mut night, 300);
        let left = role_biomass(&night, Feeding::Photosynthesis);
        assert!(left * 100 < start, "seed {seed}: {left} of {start}");
        assert!(role_biomass(&lit, Feeding::Photosynthesis) * 4 > start);
    });
}

#[test]
fn removing_predators_frees_prey_which_drain_nutrients() {
    let effects = for_seeds(SEEDS, |seed| {
        let mut control = World::new(seed, without_evolution());
        advance(&mut control, 600);
        let hunters = of_role(&control, Feeding::Predation);
        if hunters.is_empty() {
            return None;
        }
        let mut freed = control.clone();
        for hunter in hunters {
            harvest_share(&mut freed, hunter, 100);
        }
        assert_eq!(role_biomass(&freed, Feeding::Predation), 0);
        // Moyenne sur deux années, pour ne pas comparer deux phases d'un même cycle.
        let (mut prey, mut water) = ([0i64; 2], [0i64; 2]);
        for _ in 0..240 {
            for (i, world) in [&mut control, &mut freed].into_iter().enumerate() {
                world.advance();
                prey[i] += role_biomass(world, Feeding::Photosynthesis) / 240;
                water[i] += nutrients(world) / 240;
            }
        }
        Some((prey[1] * 100 / prey[0], water[1] * 100 / water[0]))
    });
    println!("(prey %, nutrients %) against control: {effects:?}");
    let tested: Vec<_> = effects.into_iter().flatten().collect();
    assert!(
        tested.len() * 2 > SEEDS as usize,
        "predators rarely survive"
    );
    for (prey, water) in tested {
        assert!(prey > 110, "prey only reached {prey} %");
        assert!(water < 100, "nutrients stayed at {water} %");
    }
}

#[test]
fn a_massive_harvest_causes_a_collapse_then_recovery_or_extinction() {
    let outcomes = for_seeds(SEEDS, |seed| {
        let mut world = World::new(seed, without_evolution());
        advance(&mut world, 600);
        let prey = of_role(&world, Feeding::Photosynthesis)
            .into_iter()
            .max_by_key(|&s| world.biomass(s))
            .expect("producers");
        let mut control = world.clone();
        let before = world.total_population(prey);
        let taken = harvest_share(&mut world, prey, 98);
        assert_eq!(world.total_population(prey), before - taken);
        assert!(world.total_population(prey) * 20 < before, "no collapse");
        for wait in 1..=2_000u32 {
            world.advance();
            control.advance();
            if world.total_population(prey) == 0 {
                assert!(world.tree()[prey.0 as usize].extinct.is_some());
                return "extinct".to_string();
            }
            if world.total_population(prey) * 5 >= control.total_population(prey) * 4 {
                assert!(wait > 5, "seed {seed}: nothing visible");
                return format!("back after {wait}");
            }
        }
        "stuck".to_string()
    });
    println!("{outcomes:?}");
    assert!(outcomes.iter().all(|outcome| outcome != "stuck"));
}

#[test]
fn hunting_a_species_to_the_last_records_its_extinction() {
    let mut world = World::new(2, Params::default());
    advance(&mut world, 20);
    let target = SpeciesId(4);
    assert!(harvest_share(&mut world, target, 100) > 0);
    assert_eq!(world.total_population(target), 0);
    assert_eq!(world.tree()[4].extinct, Some(20));
    assert_eq!(world.harvest(target, 0, 10), 0);
    assert_eq!(world.harvest(SpeciesId(0), 9_999, 10), 0);
    assert_eq!(world.total_matter(), world.matter_balance());
}

/// Les cycles proie-prédateur viennent du modèle, pas seulement des saisons.
#[test]
fn populations_cycle_without_seasons() {
    let swings = for_seeds(SEEDS, |seed| {
        let steady = Params {
            year: 0,
            ..without_evolution()
        };
        let mut world = World::new(seed, steady);
        advance(&mut world, 1_000);
        let (mut low, mut high) = (i64::MAX, 0);
        for _ in 0..500 {
            world.advance();
            let hunters = role_biomass(&world, Feeding::Predation);
            low = low.min(hunters);
            high = high.max(hunters);
        }
        high * 100 / low.max(1)
    });
    println!("predator max/min (%) without seasons: {swings:?}");
    assert!(swings.iter().filter(|&&swing| swing > 120).count() >= 3);
}

/// Spec 002, section « Lieux de départ » : la graine ne change pas, le lieu décide.
#[test]
fn the_same_seed_gives_another_ecosystem_elsewhere() {
    // Les clés du jeu (`godot/globe/sites.gd`), dans son ordre, puis le lieu caché.
    let keys: Vec<String> = Site::presets().into_iter().map(|s| s.id).collect();
    assert_eq!(
        keys,
        [
            "low_streets",
            "meltwater_pool",
            "red_pit",
            "chimneys",
            "brine",
            "sunken_marsh",
            "white_lagoon",
            "iridescent_slick",
            "two_water_lake",
            "silent_ring",
        ]
    );
    let run = |id: &str| {
        let site = Site::presets().into_iter().find(|s| s.id == id);
        let site = site.expect("a known site");
        // Le site passe par son format texte : ce qu'on enregistre rejoue la même histoire.
        let site = Site::from_text(&site.to_text()).expect("a readable site");
        let mut world = World::at_site(7, Params::default(), &site);
        advance(&mut world, 3_000);
        assert_eq!(world.total_matter(), world.matter_balance());
        world
    };
    let (streets, vents) = (run("low_streets"), run("chimneys"));
    assert_eq!(streets.state_hash(), run("low_streets").state_hash());
    assert_eq!(vents.state_hash(), run("chimneys").state_hash());
    let share = |world: &World, mode: Feeding| {
        let diets = world.biomass_by_feeding();
        diets[mode as usize] * 100 / diets.iter().sum::<i64>().max(1)
    };
    assert!(share(&streets, Feeding::Photosynthesis) > 40);
    assert_eq!(share(&streets, Feeding::Chemosynthesis), 0);
    assert!(share(&vents, Feeding::Chemosynthesis) > 40);
    assert_eq!(share(&vents, Feeding::Photosynthesis), 0);
}
