use core_sim::{
    Action, RejectReason, Rng, SimEvent, World, WorldConfig, EAT_RANGE, MAX_ENERGY, RESPAWN_DELAY,
};

/// Joue `ticks` pas avec 12 joueurs aux commandes tirées d'une graine.
fn scripted_run(seed: u64, ticks: u32) -> World {
    let mut world = World::new(seed, WorldConfig::default());
    let mut script = Rng::new(seed ^ 0xABCD);
    for id in 1..=12 {
        world.join(id);
    }
    for tick in 0..ticks {
        for id in 1..=12 {
            if (tick + u32::from(id)) % 7 == 0 {
                let dx = script.range(-127, 127) as i8;
                let dy = script.range(-127, 127) as i8;
                let _ = world.apply(id, Action::Move { dx, dy });
            }
            let me = world.player(id).unwrap().last_pos;
            let near = world.food().iter().find(|f| {
                (f.pos.x - me.x).abs() < EAT_RANGE / 2 && (f.pos.y - me.y).abs() < EAT_RANGE / 2
            });
            if let Some(food) = near.map(|f| f.id) {
                let _ = world.apply(id, Action::Eat { food });
            }
        }
        world.step();
    }
    world
}

#[test]
fn same_seed_same_hash_after_10_000_steps() {
    let a = scripted_run(42, 10_000);
    let b = scripted_run(42, 10_000);
    assert_eq!(a.state_hash(), b.state_hash());
    assert_eq!(a, b);
    assert_ne!(a.state_hash(), scripted_run(43, 10_000).state_hash());
    // Valeur figée : si elle change, les règles ont changé pour tout le monde
    // (sauvegardes, graines partagées). Debug et release doivent la donner.
    assert_eq!(a.state_hash(), GOLDEN, "got {:#018x}", a.state_hash());
}

const GOLDEN: u64 = 0xC780_9B85_E2E9_EED7;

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
    let wild = world.creatures().iter().filter(|c| c.owner.is_none());
    let count = wild.count() as u32;
    assert!(
        count >= config.wild / 4 && count <= config.wild * 2,
        "{count}"
    );
    assert!(world.food().len() as u32 <= config.food);
    assert!(world.creatures().iter().all(|c| c.energy <= MAX_ENERGY));
    assert!(world.creatures().windows(2).all(|w| w[0].id < w[1].id));
    assert!(world.food().windows(2).all(|w| w[0].id < w[1].id));
}

#[test]
fn energy_drops_and_a_starved_player_respawns() {
    let config = WorldConfig {
        wild: 0,
        food: 0,
        ..WorldConfig::default()
    };
    let mut world = World::new(3, config);
    world.join(1);
    let first = world.player(1).unwrap().creature;
    let start = world.creature(first).unwrap().energy;
    world.step();
    assert!(world.creature(first).unwrap().energy < start);
    while world.creature(first).is_some() {
        world.step();
    }
    assert!(world.drain_events().contains(&SimEvent::Died { player: 1 }));
    assert_eq!(
        world.apply(1, Action::Move { dx: 1, dy: 1 }),
        Err(RejectReason::NoCreature)
    );
    for _ in 0..RESPAWN_DELAY {
        world.step();
    }
    assert_ne!(world.player(1).unwrap().creature, 0);
    assert_ne!(world.player(1).unwrap().creature, first);
}

#[test]
fn eating_is_checked_and_gives_energy() {
    let config = WorldConfig {
        size_m: 8,
        wild: 0,
        food: 60,
        food_per_tick: 0,
    };
    let mut world = World::new(5, config);
    world.join(1);
    let me = world.creature(world.player(1).unwrap().creature).unwrap();
    let (near, far): (Vec<_>, Vec<_>) = world
        .food()
        .iter()
        .partition(|f| f.pos.dist_sq(me.pos) <= i64::from(EAT_RANGE).pow(2));
    let (a, b, far) = (near[0].id, near[1].id, far[0].id);
    let before = me.energy;
    assert_eq!(
        world.apply(1, Action::Eat { food: 999_999 }),
        Err(RejectReason::UnknownTarget)
    );
    assert_eq!(
        world.apply(1, Action::Eat { food: far }),
        Err(RejectReason::OutOfRange)
    );
    assert_eq!(world.apply(1, Action::Eat { food: a }), Ok(()));
    world.step();
    assert!(world.food().iter().all(|f| f.id != a));
    assert!(world.creatures()[0].energy > before);
    assert_eq!(
        world.apply(1, Action::Eat { food: b }),
        Err(RejectReason::Cooldown)
    );
}
