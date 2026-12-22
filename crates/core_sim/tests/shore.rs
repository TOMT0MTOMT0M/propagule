//! « La première nuit » : froid, chasseuse juste, sauvegarde.

use core_sim::shore::{Cause, Mood, Senses, Shore, ShoreConfig, ShoreEvent, NIGHT, WARNING};
use core_sim::{Vec2, TICK_HZ};

fn config(seed: u64) -> ShoreConfig {
    ShoreConfig {
        seed,
        den: Vec2 { x: 90_000, y: 0 },
        lair: Vec2 { x: 0, y: 60_000 },
        plants: vec![(Vec2 { x: 500, y: 0 }, 0)],
        cold: 100,
    }
}

/// Déplace la chasseuse comme le ferait le mouvement : tout droit, à l'allure de son humeur.
fn walk_hunter(shore: &Shore, at: Vec2) -> Vec2 {
    let speed = match shore.mood() {
        Mood::Roam => 1_500,
        Mood::Sniff | Mood::Warn => 0,
        Mood::Follow | Mood::Retreat => 3_400,
        Mood::Charge => 12_000,
    };
    let to = at.to(shore.hunter_goal());
    let step = to.with_length((speed / TICK_HZ as i32).min(to.length()));
    Vec2 {
        x: at.x + step.x,
        y: at.y + step.y,
    }
}

#[test]
fn a_night_outside_kills_and_the_den_saves() {
    let mut outside = Shore::new(config(1));
    outside.force_clock(NIGHT);
    let far = Senses {
        player: Vec2 { x: 10_000, y: 0 },
        hunter: Vec2 {
            x: -900_000,
            y: -900_000,
        },
        ..Senses::default()
    };
    let mut lasted = 0;
    while outside.outcome().is_none() {
        outside.step(&far);
        lasted += 1;
    }
    assert_eq!(outside.outcome(), Some(Some(Cause::Cold)));
    assert!((90..=110).contains(&(lasted / TICK_HZ)), "{lasted}");

    let mut inside = Shore::new(config(1));
    inside.force_clock(NIGHT);
    let home = Senses {
        player: Vec2 { x: 90_000, y: 0 },
        acting: true,
        ..far
    };
    for _ in 0..25 * TICK_HZ {
        inside.step(&home);
    }
    assert_eq!(inside.outcome(), Some(None));
}

#[test]
fn the_hunter_always_warns_first_and_a_straight_walker_gets_bitten() {
    let mut bitten = 0;
    for seed in 0..60 {
        let mut shore = Shore::new(config(seed));
        let mut s = Senses {
            hunter: Vec2 { x: 0, y: 60_000 },
            speed: 1_100,
            ..Senses::default()
        };
        let mut warned = None;
        for tick in 0..300 * TICK_HZ {
            s.player.x = (tick * 37 % 60_000) as i32;
            s.hunter = walk_hunter(&shore, s.hunter);
            shore.step(&s);
            let mut hurt = false;
            for event in shore.drain_events() {
                match event {
                    ShoreEvent::Warned => warned = Some(tick),
                    ShoreEvent::Bitten => hurt = true,
                    _ => {}
                }
            }
            if hurt {
                assert!(tick - warned.expect("no warning") >= WARNING, "seed {seed}");
                bitten += 1;
                break;
            }
        }
    }
    assert!(bitten >= 30, "{bitten} of 60");
}

#[test]
fn the_same_steps_and_a_saved_game_give_the_same_night() {
    let play = |shore: &mut Shore, from: u32| {
        let mut s = Senses {
            acting: true,
            ..Senses::default()
        };
        for tick in from..from + 3_000 {
            s.player.x = (tick % 2_000) as i32;
            s.hunter = Vec2 {
                x: (tick * 3 % 50_000) as i32,
                y: 9_000,
            };
            shore.step(&s);
        }
        shore.save()
    };
    let (mut a, mut b) = (Shore::new(config(5)), Shore::new(config(5)));
    let saved = play(&mut a, 0);
    assert_eq!(saved, play(&mut b, 0));
    assert!(a.tally().bites > 0);
    let mut back = Shore::load(config(5), &saved).expect("sound save");
    assert_eq!(back.save(), saved);
    assert_eq!(play(&mut a, 3_000), play(&mut back, 3_000));

    assert!(Shore::load(config(5), &saved[..saved.len() - 8]).is_none());
    let mut broken = saved;
    broken[40] ^= 1;
    assert!(Shore::load(config(5), &broken).is_none());
    assert!(Shore::load(config(5), &[]).is_none());
}

#[test]
fn a_flyer_is_not_chased_but_waited_for_at_the_water() {
    let mut shore = Shore::new(config(3));
    shore.force_prowl();
    let bank = Vec2 { x: 7_000, y: 3_000 };
    let s = Senses {
        hunter: Vec2 { x: 0, y: 5_000 },
        speed: 9_000,
        airborne: true,
        flying: true,
        bank,
        ..Senses::default()
    };
    for _ in 0..10 * TICK_HZ {
        shore.step(&s);
    }
    assert_eq!(shore.mood(), Mood::Roam);
    assert_eq!(shore.hunter_goal(), bank);
}

#[test]
fn drowning_leaves_a_margin_and_heals() {
    let mut shore = Shore::new(config(1));
    let sinking = Senses {
        player: Vec2 { x: 10_000, y: 0 },
        swimming: true,
        winded: true,
        hunter: Vec2 {
            x: -900_000,
            y: -900_000,
        },
        ..Senses::default()
    };
    for _ in 0..10 * TICK_HZ {
        shore.step(&sinking);
    }
    assert!(shore.outcome().is_none() && shore.drowning() > 600);
    let afloat = Senses {
        winded: false,
        ..sinking
    };
    for _ in 0..5 * TICK_HZ {
        shore.step(&afloat);
    }
    assert_eq!(shore.drowning(), 0);
    for _ in 0..16 * TICK_HZ {
        shore.step(&sinking);
    }
    assert_eq!(shore.outcome(), Some(Some(Cause::Drowned)));
}
