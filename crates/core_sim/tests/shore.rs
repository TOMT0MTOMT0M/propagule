//! La rive : froid, chasseurs justes, première mort offerte, chute, chaleur, maladie, sauvegarde.

use core_sim::shore::{
    Cause, Kind, Mood, Phase, Senses, Shore, ShoreConfig, ShoreEvent, Source, Temper, NIGHT,
    SICK_LIMIT, WARNING,
};
use core_sim::{Vec2, TICK_HZ};

fn config(seed: u64) -> ShoreConfig {
    ShoreConfig {
        seed,
        den: Vec2 { x: 90_000, y: 0 },
        lair: Vec2 { x: 0, y: 60_000 },
        plants: vec![(Vec2 { x: 500, y: 0 }, 0)],
        cold: 100,
        walk: 800,
        cruise: 3_500,
        safe_fall: 2_000,
        ..ShoreConfig::default()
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
                    ShoreEvent::Warned { .. } => warned = Some(tick),
                    ShoreEvent::Bitten { .. } => hurt = true,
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

/// Un jour de chasse, la Coureuse mise à l'écart.
fn wild(seed: u64, day: u32) -> Shore {
    let mut shore = Shore::new(ShoreConfig {
        day,
        open_sky: true,
        lair: Vec2 {
            x: -800_000,
            y: -800_000,
        },
        pools: (-20..20).map(|i| Vec2 { x: 0, y: i * 3_000 }).collect(),
        ..config(seed)
    });
    shore.force_prowl();
    shore
}

/// Joue jusqu'à la morsure ou l'esquive de `kind`. `walk` rend la place au pas donné, sachant si
/// le chasseur est en train d'avertir ou de frapper.
fn meet(shore: &mut Shore, kind: Kind, mut walk: impl FnMut(u32, Phase, &mut Senses)) -> bool {
    let mut s = Senses {
        hunter: Vec2 {
            x: -800_000,
            y: -800_000,
        },
        ..Senses::default()
    };
    let mut warned = None;
    for tick in 0..200 * TICK_HZ {
        walk(tick, shore.beasts()[kind as usize - 1].phase, &mut s);
        shore.step(&s);
        for event in shore.drain_events() {
            match event {
                ShoreEvent::Warned { by } if by == kind => warned = Some(tick),
                ShoreEvent::Bitten { by } if by == kind => {
                    assert!(tick - warned.expect("no warning") >= WARNING);
                    return true;
                }
                ShoreEvent::Escaped { by } if by == kind => return false,
                _ => {}
            }
        }
    }
    panic!("{kind:?} never came");
}

#[test]
fn the_ambusher_catches_who_stays_and_misses_who_steps_aside() {
    // On arrive de loin, on boit au bord.
    let drink = |s: &mut Senses, tick: u32| {
        s.player = Vec2 {
            x: (40_000 - tick as i32 * 100).max(2_500),
            y: 0,
        };
        s.at_water = s.player.x < 3_500;
    };
    let mut bitten = 0;
    for seed in 0..20 {
        // Il se couche où il veut près de là : on s'arrête à sa hauteur.
        let still = |tick: u32, _: Phase, s: &mut Senses| drink(s, tick);
        let mut shore = wild(seed, 2);
        shore.step(&Senses {
            player: Vec2 { x: 40_000, y: 0 },
            ..Senses::default()
        });
        if shore.beasts()[0].at.y.abs() > 3_000 {
            continue;
        }
        assert!(meet(&mut shore.clone(), Kind::Ambush, still), "seed {seed}");
        bitten += 1;
        let mut aside = 0;
        let dodge = |tick: u32, phase: Phase, s: &mut Senses| {
            drink(s, tick);
            aside += if phase == Phase::Warn { 60 } else { 0 };
            s.player.x += aside;
        };
        assert!(!meet(&mut shore, Kind::Ambush, dodge), "seed {seed}");
    }
    assert!(bitten >= 5, "{bitten}");
}

#[test]
fn the_plunger_strikes_walkers_and_flyers_who_hold_their_course() {
    for altitude in [0, 12_000] {
        let speed = if altitude > 0 { 360 } else { 110 };
        let mut shore = wild(4, 3);
        let steady = |tick: u32, _: Phase, s: &mut Senses| {
            s.player.x = 9_000 + tick as i32 * speed;
            s.speed = speed * TICK_HZ as i32;
            (s.altitude, s.flying) = (altitude, altitude > 0);
        };
        assert!(meet(&mut shore.clone(), Kind::Sky, steady), "{altitude}");
        // Le même, qui tourne court et accélère quand il pique.
        let mut aside = 0;
        let turning = |tick: u32, phase: Phase, s: &mut Senses| {
            steady(tick, phase, s);
            aside += if phase == Phase::Strike { 240 } else { 0 };
            s.player.y = aside;
        };
        assert!(!meet(&mut shore, Kind::Sky, turning), "{altitude}");
    }
}

#[test]
fn the_first_death_is_spared_once() {
    let mut shore = Shore::new(ShoreConfig {
        mercy: true,
        ..config(2)
    });
    let crash = Senses {
        fall: 9_000,
        ..Senses::default()
    };
    shore.step(&crash);
    assert!(shore.outcome().is_none() && !shore.mercy());
    let spared = ShoreEvent::Spared { cause: Cause::Fall };
    assert!(shore.drain_events().contains(&spared));
    shore.step(&crash);
    assert_eq!(shore.outcome(), Some(Some(Cause::Fall)));
}

#[test]
fn a_fall_hurts_only_beyond_what_the_body_takes() {
    let mut shore = Shore::new(config(2));
    let mut fall = |height: i32| {
        shore.step(&Senses {
            fall: height,
            ..Senses::default()
        });
        shore.wounded()
    };
    assert!(!fall(1_900));
    assert!(fall(2_600));
}

#[test]
fn the_sun_kills_in_the_open_and_shade_heals() {
    let mut shore = Shore::new(ShoreConfig {
        day: 3,
        ..config(2)
    });
    let desert = Senses {
        player: Vec2 { x: 9_000, y: 0 },
        warmth: 410,
        sun: 1_000,
        speed: 3_000,
        ..Senses::default()
    };
    while shore.stew() < 800 {
        shore.step(&desert);
    }
    assert!(shore.pace() < 100);
    let shade = Senses {
        cover: true,
        ..desert
    };
    for _ in 0..40 * TICK_HZ {
        shore.step(&shade);
    }
    assert_eq!(shore.stew(), 0);
    while shore.outcome().is_none() {
        shore.step(&desert);
    }
    assert_eq!(shore.outcome(), Some(Some(Cause::Heat)));
}

#[test]
fn foul_water_sickens_and_bitter_shoots_cure() {
    let place = Vec2 { x: 20_000, y: 0 };
    let ill = || {
        let mut shore = Shore::new(ShoreConfig {
            day: 2,
            foul: vec![(place, 2_000)],
            plants: vec![(Vec2 { x: 30_000, y: 0 }, 1)],
            ..config(2)
        });
        let sip = Senses {
            player: place,
            at_water: true,
            acting: true,
            ..Senses::default()
        };
        for _ in 0..3 * TICK_HZ {
            shore.step(&sip);
        }
        let told = shore.drain_events();
        let from = Source::Water;
        assert!(told.contains(&ShoreEvent::Foul) && told.contains(&ShoreEvent::Sickened { from }));
        shore
    };
    let mut cured = ill();
    let graze = Senses {
        player: Vec2 { x: 30_000, y: 0 },
        acting: true,
        ..Senses::default()
    };
    for _ in 0..3 * TICK_HZ {
        cured.step(&graze);
    }
    assert!(!cured.sick() && cured.tally().cures == 1);
    let mut left = ill();
    let idle = Senses {
        player: Vec2 {
            x: 30_000,
            y: 9_000,
        },
        ..Senses::default()
    };
    for _ in 0..SICK_LIMIT {
        left.step(&idle);
    }
    assert_eq!(left.outcome(), Some(Some(Cause::Sick)));
}

#[test]
fn each_gait_costs_and_carries_more_than_the_last() {
    let shore = Shore::new(config(2));
    let paces = [0, 900, 3_000, 8_000].map(|speed| Senses {
        speed,
        ..Senses::default()
    });
    let heard = paces.map(|s| shore.noise(&s));
    assert!(heard.is_sorted() && heard[1] < heard[2] && heard[2] < heard[3]);
    let left = paces.map(|s| {
        let mut shore = shore.clone();
        (0..60 * TICK_HZ).for_each(|_| shore.step(&s));
        -shore.reserves()[0]
    });
    assert!(left.is_sorted() && left[2] < left[3], "{left:?}");
}

#[test]
fn days_bring_one_new_thing_at_a_time_and_never_a_short_warning() {
    let on = |day| core_sim::shore::Pressure::of(day, Temper::Brisk);
    assert!(!on(1).ambush && !on(1).sky && !on(1).sickness);
    assert!(on(2).ambush && !on(2).sky && on(3).sky);
    for temper in [Temper::Calm, Temper::Brisk, Temper::Harsh] {
        for day in 1..9 {
            assert!(core_sim::shore::Pressure::of(day, temper).warning >= WARNING);
        }
    }
}
