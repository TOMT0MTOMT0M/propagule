use core_sim::rules::{
    can_eat, tier_radius, FOOD_MATTER, MAX_TIER, PLAYER_MIN_TIER, PLAYER_START_TIER,
};
use core_sim::{
    Action, Body, CellRecipe, RejectReason, Rng, SimEvent, SpeciesConfig, Vec2, World, WorldConfig,
    RESPAWN_DELAY, TICK_HZ, UNITS_PER_UM,
};
use creature_core::cell::{presets, random_cell, CellStats};

/// Joue `ticks` pas avec 12 joueurs aux commandes tirées d'une graine.
fn scripted_run(seed: u64, ticks: u32) -> World {
    let mut world = World::new(seed, WorldConfig::default());
    let mut script = Rng::new(seed ^ 0xABCD);
    for id in 1..=12 {
        world.join(id);
    }
    for tick in 0..ticks {
        for id in 1..=12 {
            if (tick + u32::from(id)) % 37 == 0 {
                let dx = script.range(-127, 127) as i8;
                let dy = script.range(-127, 127) as i8;
                world.apply(id, Action::Move { dx, dy }).unwrap();
            }
        }
        world.step();
    }
    world
}

/// Un joueur seul au milieu de rien.
fn alone(recipe: CellRecipe) -> WorldConfig {
    WorldConfig {
        size_um: 20_000,
        food: 0,
        wild: vec![],
        player_recipe: recipe,
        ..WorldConfig::default()
    }
}

/// Trajectoire d'une recette à commande constante, sans monde autour : position et tours
/// accumulés (en radians) à chaque pas.
struct Track {
    pos: Vec<Vec2>,
    turned: Vec<f64>,
}

fn swim(recipe: &CellRecipe, tier: u8, wish: Vec2, ticks: usize) -> Track {
    let stats = CellStats::of(recipe);
    let mut body = Body {
        radius: tier_radius(tier),
        ..Body::default()
    };
    let (mut pos, mut turned, mut total) = (vec![], vec![], 0.0);
    for _ in 0..ticks {
        body.swim(&stats, wish, 4096);
        // Loin des bords : on intègre ici plutôt que d'arrêter la cellule au mur.
        body.pos.x += body.vel.x;
        body.pos.y += body.vel.y;
        total += f64::from(body.spin) / 2f64.powi(32) * std::f64::consts::TAU;
        pos.push(body.pos);
        turned.push(total);
    }
    Track { pos, turned }
}

const AHEAD: Vec2 = Vec2 { x: 127, y: 0 };

/// Vitesse de croisière en µm/s, sur la dernière seconde.
fn cruise(recipe: &CellRecipe, tier: u8) -> f64 {
    let track = swim(recipe, tier, AHEAD, 200);
    f64::from(track.pos[169].to(track.pos[199]).length()) / f64::from(UNITS_PER_UM)
}

#[test]
fn an_offset_beater_turns_the_cell_and_a_balanced_one_goes_straight() {
    let straight = swim(&presets::player(), 3, AHEAD, 300);
    assert!(straight.turned.iter().all(|t| *t == 0.0));
    assert!(straight.pos.iter().all(|p| p.y == 0));
    assert!(straight.pos[299].x > 300 * UNITS_PER_UM);

    let skewed = swim(&presets::lopsided_player(), 3, AHEAD, 300);
    let most = skewed.turned.iter().fold(0f64, |m, t| m.max(t.abs()));
    assert!(most > 1.0, "turned at most {most} rad");
    let drift = skewed.pos.iter().map(|p| p.y.abs()).max().unwrap();
    assert!(drift > 5 * UNITS_PER_UM, "drifted {drift}");
    // Elle progresse quand même du bon côté, en tournoyant, bien moins vite à puissance égale.
    let progress = swim(&presets::lopsided_player(), 3, AHEAD, 900).pos[899].x;
    assert!(progress > 20 * UNITS_PER_UM && progress < straight.pos[299].x / 2);

    // Même constat dans le vrai monde, par une vraie commande.
    for (recipe, turns) in [
        (presets::player(), false),
        (presets::lopsided_player(), true),
    ] {
        let mut world = World::new(1, alone(recipe));
        world.join(1);
        // La cellule naît avec un cap quelconque : la laisser s'aligner.
        world.apply(1, Action::Move { dx: 127, dy: 0 }).unwrap();
        (0..150).for_each(|_| world.step());
        let mut widest = 0;
        for _ in 0..60 {
            world.step();
            let angle = world.cells()[0].body.angle() as i16;
            widest = widest.max(angle.unsigned_abs());
        }
        // Un degré = 182.
        assert_eq!(widest > 5 * 182, turns, "off course by {}°", widest / 182);
    }
}

#[test]
fn different_shapes_cruise_at_different_speeds() {
    let speeds = [
        cruise(&presets::player(), 3),
        cruise(&presets::small(), 3),
        cruise(&presets::large(), 3),
    ];
    println!("cruise at tier 3: {speeds:?} um/s");
    for (i, a) in speeds.iter().enumerate() {
        assert!(*a > 20.0 && *a < 200.0, "{speeds:?}");
        for b in &speeds[..i] {
            assert!((a - b).abs() / b > 0.02, "{speeds:?}");
        }
    }
    // Et le calcul reste déterministe, forme par forme.
    for recipe in [presets::player(), presets::large()] {
        let run = || {
            let mut world = World::new(4, alone(recipe.clone()));
            world.join(1);
            world.apply(1, Action::Move { dx: 90, dy: -30 }).unwrap();
            (0..500).for_each(|_| world.step());
            world.state_hash()
        };
        assert_eq!(run(), run());
    }
}

/// Chiffres du rapport, et garde-fou : chaque recette sait se retourner.
#[test]
fn every_preset_can_turn_around() {
    let cases = [
        ("player", presets::player(), 3),
        ("small", presets::small(), 1),
        ("large", presets::large(), 5),
        ("seeded rival", random_cell(11), 3),
        ("seeded giant", random_cell(23), 7),
    ];
    for (name, recipe, tier) in cases {
        let back = swim(&recipe, tier, Vec2 { x: -127, y: 0 }, 300);
        let half_turn = back.turned.iter().position(|t| t.abs() > 3.0);
        let fastest = (1..300)
            .map(|i| (back.turned[i] - back.turned[i - 1]).abs())
            .fold(0.0, f64::max)
            * f64::from(TICK_HZ);
        println!(
            "{name}: tier {tier}, {:.0} um/s, {fastest:.1} rad/s, half turn in {half_turn:?} ticks",
            cruise(&recipe, tier)
        );
        assert!(
            half_turn.is_some_and(|t| t < 3 * TICK_HZ as usize),
            "{name}"
        );
        // Et tient ensuite son cap.
        let end = back.turned[299].abs();
        assert!((end - std::f64::consts::PI).abs() < 0.1, "{name}: {end}");
    }
}

#[test]
fn a_heavier_push_goes_faster_and_no_push_stops() {
    let half = swim(&presets::player(), 3, Vec2 { x: 60, y: 0 }, 200);
    let full = swim(&presets::player(), 3, AHEAD, 200);
    assert!(half.pos[199].x * 3 < full.pos[199].x * 2);

    let stats = CellStats::of(&presets::player());
    let mut body = Body {
        radius: tier_radius(3),
        ..Body::default()
    };
    (0..60).for_each(|_| _ = body.swim(&stats, Vec2 { x: 127, y: 90 }, 4096));
    assert!(body.vel != Vec2::default());
    (0..300).for_each(|_| _ = body.swim(&stats, Vec2::default(), 4096));
    assert_eq!((body.vel, body.spin), (Vec2::default(), 0));
}

#[test]
fn same_seed_same_hash_after_10_000_steps() {
    let other = std::thread::spawn(|| scripted_run(42, 10_000));
    let a = scripted_run(42, 10_000);
    let b = other.join().unwrap();
    assert_eq!(a.state_hash(), b.state_hash());
    assert_eq!(a, b);
    assert_ne!(a.state_hash(), scripted_run(43, 2_000).state_hash());
    // Valeur figée : si elle change, les règles ont changé pour tout le monde
    // (sauvegardes, graines partagées). Debug et release doivent la donner.
    assert_eq!(a.state_hash(), GOLDEN, "got {:#018x}", a.state_hash());
}

const GOLDEN: u64 = 0x85F9_6F63_4E1D_241D;

#[test]
fn hash_depends_on_commands() {
    let mut a = World::new(1, WorldConfig::default());
    a.join(1);
    let mut b = a.clone();
    b.apply(1, Action::Move { dx: 100, dy: 0 }).unwrap();
    a.step();
    b.step();
    assert_ne!(a.state_hash(), b.state_hash());
}

#[test]
fn ecosystem_neither_dies_out_nor_explodes() {
    let config = WorldConfig::default();
    let world = scripted_run(7, 10_000);
    for (index, wild) in config.wild.iter().enumerate() {
        let of_species = |c: &&core_sim::Cell| usize::from(c.species) == index + 1;
        let count = world.cells().iter().filter(of_species).count() as u32;
        println!("species {}: {count} of {}", index + 1, wild.count);
        assert!(count >= wild.count * 3 / 4 && count <= wild.count);
    }
    println!("food: {} of {}", world.food().len(), config.food);
    // Le milieu n'est ni vidé ni noyé de nourriture.
    assert!(world.food().len() as u32 >= config.food / 4);
    assert!(world.food().len() as u32 <= config.food);
    for c in world.cells() {
        assert!((0..=world.energy_capacity(c)).contains(&c.energy));
        assert!(c.tier <= MAX_TIER);
        let inside = 0..world.size();
        assert!(inside.contains(&c.body.pos.x) && inside.contains(&c.body.pos.y));
    }
    assert!(world.cells().windows(2).all(|w| w[0].id < w[1].id));
    assert!(world.food().windows(2).all(|w| w[0].id < w[1].id));
}

/// Les autres espèces vivent leur vie sans joueur : elles bougent, mangent et grandissent.
#[test]
fn wild_cells_live_without_a_player() {
    let mut world = World::new(3, WorldConfig::default());
    let before = world.clone();
    (0..3_000).for_each(|_| world.step());
    for species in 1..=4 {
        let moved = before.cells().iter().filter(|c| c.species == species);
        let moved = moved.filter_map(|c| Some((c, world.cell(c.id)?)));
        let far = moved
            .filter(|(a, b)| a.body.pos.to(b.body.pos).length() > 20 * UNITS_PER_UM)
            .count();
        assert!(far > 0, "species {species} does not move");
    }
    let ate = world.cells().iter().filter(|c| c.growth > 0 || c.gut > 0);
    assert!(ate.count() > 100);
    assert!(world.cells().iter().any(|c| c.species == 1 && c.tier == 2));
}

#[test]
fn eating_feeds_and_grows_the_player_by_tiers() {
    let config = WorldConfig {
        size_um: 400,
        food: 300,
        wild: vec![],
        ..WorldConfig::default()
    };
    let mut world = World::new(5, config);
    world.join(1);
    let start = world.cells()[0].clone();
    let mut script = Rng::new(8);
    let mut meals = 0;
    let mut ticks = 0;
    while world.cells()[0].tier < PLAYER_START_TIER + 2 {
        if ticks % 40 == 0 {
            let (dx, dy) = (script.range(-127, 127) as i8, script.range(-127, 127) as i8);
            world.apply(1, Action::Move { dx, dy }).unwrap();
        }
        world.step();
        ticks += 1;
        for event in world.drain_events() {
            if let SimEvent::Ate { gained, .. } = event {
                assert!((0..=FOOD_MATTER).contains(&gained));
                meals += 1;
            }
        }
        assert!(ticks < 20_000, "never grew");
    }
    println!("two tiers in {ticks} ticks and {meals} meals");
    (0..120).for_each(|_| world.step());
    let grown = &world.cells()[0];
    assert_eq!(grown.id, start.id);
    assert_eq!(grown.body.radius, tier_radius(grown.tier));
    assert!(world.energy_capacity(grown) > world.energy_capacity(&start));
}

#[test]
fn swimming_costs_energy_and_an_exhausted_player_survives() {
    let mut world = World::new(3, alone(presets::player()));
    world.join(1);
    let start = world.cells()[0].energy;
    let mut resting = world.clone();
    world.apply(1, Action::Move { dx: 127, dy: 0 }).unwrap();
    for _ in 0..30 {
        world.step();
        resting.step();
    }
    let spent = |w: &World| start - w.cells()[0].energy;
    assert!(spent(&resting) > 0 && spent(&world) > spent(&resting));
    println!(
        "energy lasts {} s resting, {} s swimming",
        2 * start / spent(&resting),
        2 * start / spent(&world)
    );
    // Le cap de naissance est quelconque : la laisser s'aligner.
    (0..60).for_each(|_| world.step());
    let cruise = world.cells()[0].body.vel.length();
    while world.cells()[0].energy > 0 {
        world.step();
    }
    (0..60).for_each(|_| world.step());
    let slow = world.cells()[0].body.vel.length();
    assert!(slow > 0 && slow < cruise * 2 / 3, "{slow} vs {cruise}");
}

#[test]
fn a_larger_cell_eats_the_player_who_comes_back_smaller() {
    let hunter = SpeciesConfig {
        recipe: presets::large(),
        tier: 5,
        count: 3,
    };
    let config = WorldConfig {
        size_um: 300,
        food: 0,
        wild: vec![hunter],
        ..WorldConfig::default()
    };
    let mut world = World::new(9, config);
    world.join(1);
    let mut tier = PLAYER_START_TIER;
    for _ in 0..4 {
        let cell = world.player(1).unwrap().cell;
        assert_eq!(world.cell(cell).unwrap().tier, tier);
        world.drain_events();
        for _ in 0..6_000 {
            if world.cell(cell).is_none() {
                break;
            }
            world.step();
        }
        let died = SimEvent::Died { player: 1, by: 1 };
        assert!(world.drain_events().contains(&died), "nobody hunts");
        assert_eq!(world.player(1).unwrap().cell, 0);
        // La direction voulue reste réglable pendant l'attente.
        world.apply(1, Action::Move { dx: 0, dy: 0 }).unwrap();
        (0..RESPAWN_DELAY).for_each(|_| world.step());
        let reborn = world.player(1).unwrap();
        assert!(reborn.cell > cell);
        tier = (tier - 1).max(PLAYER_MIN_TIER);
        assert_eq!(reborn.tier, tier);
    }
}

#[test]
fn only_a_clearly_larger_cell_can_eat() {
    for tier in 1..=MAX_TIER {
        assert!(can_eat(tier_radius(tier), tier_radius(tier - 1)));
        assert!(!can_eat(tier_radius(tier), tier_radius(tier)));
        assert!(!can_eat(tier_radius(tier - 1), tier_radius(tier)));
    }
    assert!(!can_eat(1_200, 1_000));
}

#[test]
fn commands_are_checked() {
    let mut world = World::new(1, alone(presets::player()));
    assert_eq!(
        world.apply(1, Action::Move { dx: 1, dy: 1 }),
        Err(RejectReason::UnknownPlayer)
    );
    world.join(1);
    assert_eq!(
        world.apply(1, Action::Move { dx: -128, dy: 0 }),
        Err(RejectReason::OutOfBounds)
    );
    // Le coin du carré ne va pas plus vite que l'axe.
    world.apply(1, Action::Move { dx: 127, dy: 127 }).unwrap();
    world.step();
    assert!(world.cells()[0].wish.length() <= 127);
}
