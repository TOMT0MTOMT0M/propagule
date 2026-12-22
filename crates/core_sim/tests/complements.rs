//! Règles de la spec 009.

use core_sim::rules::{
    digestion_rate, energy_from, swim_cost, tier_radius, too_small, touch_cost, upkeep, MAX_TIER,
    PHASE_GOAL_TIER, PLAYER_START_TIER,
};
use core_sim::{
    Action, CellRecipe, Complements, MealRefusal, SimEvent, SiteModifiers, SpeciesConfig,
    Temperament, World, WorldConfig,
};
use creature_core::cell::{presets, CellStats, OrganelleKind, SIZE_RANGE};

fn full(site: u8) -> WorldConfig {
    WorldConfig {
        complements: Complements::ALL,
        site: SiteModifiers::for_site(site),
        ..WorldConfig::default()
    }
}

/// Un joueur, qui nage en rond, se divise et choisit dès qu'il le peut.
fn play(mut world: World, ticks: u32) -> World {
    world.join(1);
    for tick in 0..ticks {
        let (dx, dy) = [(127, 0), (0, 127), (-127, 0), (0, -127)][tick as usize / 60 % 4];
        world.apply(1, Action::Move { dx, dy }).unwrap();
        let _ = world.apply(1, Action::Divide);
        let _ = world.apply(1, Action::Choose { index: 0 });
        world.step();
    }
    world
}

#[test]
fn all_rules_on_a_site_stay_deterministic() {
    let run = || play(World::new(11, full(4)), 1_500);
    assert_eq!(run().state_hash(), run().state_hash());
    let world = World::new(11, full(0));
    let drawn: Vec<_> = (1..=4).map(|s| world.temperament(s)).collect();
    assert!(!drawn.contains(&Temperament::Plain));
    assert!((1..4).all(|i| !drawn[..i].contains(&drawn[i])), "{drawn:?}");
    let rich = World::new(11, full(6)).food().len();
    assert!(rich > World::new(11, full(5)).food().len() * 2);
}

#[test]
fn a_giant_cannot_eat_the_tiny_and_a_touch_costs_energy() {
    assert!(too_small(tier_radius(7), tier_radius(1)));
    // L'espèce la plus nombreuse (palier 1) reste mangeable jusqu'au bout de la phase.
    assert!(!too_small(tier_radius(PHASE_GOAL_TIER), tier_radius(1)));
    // Sans la fenêtre, le géant finit par gober le tout petit ; avec, jamais.
    let hunter = SpeciesConfig {
        recipe: presets::large(),
        tier: MAX_TIER,
        count: 3,
    };
    for window in [false, true] {
        let config = WorldConfig {
            size_um: 400,
            food: 0,
            player_tier: 1,
            wild: vec![hunter.clone()],
            complements: Complements {
                mouth_window: window,
                ..Complements::default()
            },
            ..WorldConfig::default()
        };
        let mut world = World::new(9, config);
        world.join(1);
        (0..3_000).for_each(|_| world.step());
        let dead = !world.report(1).unwrap().deaths.is_empty();
        assert_eq!(dead, !window);
    }
    assert_eq!(touch_cost(2_000), 300);
}

/// Même la plus petite cornue permise par l'éditeur nourrit une cellule qui nage sans arrêt.
#[test]
fn a_full_gut_always_pays_for_swimming() {
    let mut organelles = presets::player().organelles().to_vec();
    let retort = organelles
        .iter()
        .position(|o| o.kind == OrganelleKind::Retort);
    organelles.remove(retort.unwrap());
    let last = organelles
        .iter_mut()
        .find(|o| o.kind == OrganelleKind::Retort);
    last.unwrap().size = SIZE_RANGE.0;
    let lean = CellRecipe::new(*presets::player().rim(), organelles).unwrap();
    for recipe in [presets::player(), lean] {
        let stats = CellStats::of(&recipe);
        let effort = stats.beaters.iter().map(|b| i64::from(b.strength)).sum();
        for tier in PLAYER_START_TIER..=MAX_TIER {
            let radius = tier_radius(tier);
            let gain = energy_from(digestion_rate(&stats, radius), true);
            let cost = upkeep(&stats, radius) + swim_cost(&stats, radius, effort);
            assert!(gain > cost, "tier {tier}: {gain} for {cost}");
        }
    }
}

#[test]
fn a_refused_meal_says_why() {
    let config = WorldConfig {
        wild: vec![],
        food: 0,
        complements: Complements::ALL,
        ..WorldConfig::default()
    };
    let mut world = World::new(1, config);
    world.join(1);
    world.join(2);
    let cell = |w: &World, p| w.player(p).unwrap().cell;
    let (a, b) = (cell(&world, 1), cell(&world, 2));
    assert_eq!(world.meal_refusal(a, b), Some(MealRefusal::TooBig));
    world.force_tier(1, 5);
    assert_eq!(world.meal_refusal(a, b), Some(MealRefusal::Shielded));
    (0..300).for_each(|_| world.step());
    assert_eq!(world.meal_refusal(a, b), None);
    world.force_tier(1, MAX_TIER);
    world.force_tier(2, 1);
    assert_eq!(world.meal_refusal(a, b), Some(MealRefusal::TooSmall));
    world.apply(1, Action::Divide).unwrap();
    let sister = world.cells().last().unwrap().id;
    assert_eq!(world.meal_refusal(a, sister), Some(MealRefusal::Kin));
    assert_eq!(MealRefusal::TooBig as u8, 1);
}

#[test]
fn dividing_fills_the_report_and_ends_the_phase() {
    let config = WorldConfig {
        size_um: 20_000,
        food: 0,
        wild: vec![],
        complements: Complements::ALL,
        ..WorldConfig::default()
    };
    let mut world = World::new(5, config);
    world.join(1);
    world.force_tier(1, 6);
    assert!(!world.phase_complete(1));
    world.apply(1, Action::Divide).unwrap();
    world.apply(1, Action::Choose { index: 0 }).unwrap();
    assert!(world.phase_complete(1));
    let offered = world
        .drain_events()
        .iter()
        .any(|e| matches!(e, SimEvent::Offered { drafts, .. } if drafts.len() == 3));
    let report = world.report(1).unwrap();
    assert!(offered);
    assert_eq!((report.divisions, report.organelles.len()), (1, 1));
    (0..30).for_each(|_| world.step());
    assert_eq!(world.report(1).unwrap().ticks, report.ticks);
    assert_eq!(world.ranking(), vec![(1, 100)]);
}
