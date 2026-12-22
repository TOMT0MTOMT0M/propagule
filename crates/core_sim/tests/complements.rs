//! Règles de la spec 009.

use core_sim::rules::{tier_radius, too_small, touch_cost, MAX_TIER};
use core_sim::{
    Action, Complements, SimEvent, SiteModifiers, SpeciesConfig, Temperament, World, WorldConfig,
};
use creature_core::cell::presets;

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
    assert!(too_small(tier_radius(7), tier_radius(3)));
    assert!(!too_small(tier_radius(3), tier_radius(0)));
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
