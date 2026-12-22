//! La rive : froid, chasseurs justes, première mort offerte, chute, chaleur, maladie, sauvegarde.

use core_sim::deal::{Candidates, Deal, Event, Ground, Hunter, Watch};
use core_sim::shore::{
    speed_bounds, Cast, Cause, Kind, Mood, Phase, Senses, Shore, ShoreConfig, ShoreEvent, Source,
    Temper, NIGHT, SICK_LIMIT, WARNING,
};
use core_sim::sites::SITE_KEYS;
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
        Mood::Roam if shore.hunter_eager() => 3_000,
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

/// Une journée entière, jouée par un marcheur qui va boire, manger, bondir et voler un peu.
/// Rend la somme de contrôle de l'état final.
fn day_print(shore: &mut Shore) -> i64 {
    let mut s = Senses {
        hunter: Vec2 { x: 0, y: 60_000 },
        ..Senses::default()
    };
    for tick in 0..600 * TICK_HZ {
        let turn = tick % 1_800;
        s.player = Vec2 {
            x: (turn as i32 - 900).abs() * 40,
            y: (tick as i32 / 1_800) * 500,
        };
        s.speed = 1_200;
        s.at_water = s.player.x < 3_000;
        s.acting = turn % 300 < 60;
        s.flying = turn > 1_600;
        s.airborne = s.flying;
        s.altitude = if s.flying { 9_000 } else { 0 };
        s.hunter = walk_hunter(shore, s.hunter);
        shore.step(&s);
        if shore.outcome().is_some() && !shore.retry() {
            break;
        }
    }
    let bytes = shore.save();
    i64::from_le_bytes(bytes[bytes.len() - 8..].try_into().unwrap())
}

/// Témoins pris sans la Donne : sans elle, rien ne doit changer. Repris le 22/12 quand la
/// Coureuse s'est mise à voir (règle changée exprès).
#[test]
fn without_a_deal_the_days_are_what_they_were() {
    let mut prints = Vec::new();
    for (seed, day) in [(1, 1), (2, 2), (3, 3), (4, 5)] {
        for temper in [Temper::Calm, Temper::Brisk, Temper::Harsh] {
            let mut shore = Shore::new(ShoreConfig {
                day,
                temper,
                open_sky: true,
                pools: (-20..20).map(|i| Vec2 { x: 0, y: i * 3_000 }).collect(),
                ..config(seed)
            });
            prints.push(day_print(&mut shore));
        }
    }
    let known = [
        8077418199498589778,
        8013971437890530347,
        4924966734675585959,
        884684637736032356,
        9061743581355417543,
        -3598433319930656879,
        -2034029915924475159,
        -4659581611170070928,
        7948217866537615051,
        6019844081098609053,
        -8012825070985182345,
        -3124463684859140687,
    ];
    assert_eq!(prints, known);
}

/// La rive d'une Donne, les deux chasseurs muets dessinés, chaque terrain garni.
fn dealt(deal: &Deal, day: u32, event: Option<Event>) -> Shore {
    let mut shore = Shore::new(ShoreConfig {
        day,
        temper: deal.temper,
        pools: (-20..20).map(|i| Vec2 { x: 0, y: i * 3_000 }).collect(),
        ..config(deal.seed + u64::from(day))
    });
    let row = |x: i32| (0..8).map(|i| Vec2 { x, y: i * 9_000 }).collect();
    shore.set_cast(Cast {
        drawn: [true; 2],
        grounds: [row(0), row(12_000), row(22_000), row(30_000)],
        ..Cast::of(deal, event)
    });
    shore
}

/// Un marcheur qui va et vient entre l'eau et les hauteurs, en flânant. Rend, pour chaque
/// morsure ou annonce, le chasseur, l'heure, et le temps passé depuis l'annonce.
fn stroll(shore: &mut Shore, ticks: u32) -> Vec<(Kind, u32, Option<u32>)> {
    let mut s = Senses {
        hunter: Vec2 { x: 0, y: 60_000 },
        ..Senses::default()
    };
    let (mut told, mut warned) = (Vec::new(), [0; 3]);
    for tick in 0..ticks {
        let turn = tick as i32 % 3_600;
        s.player = Vec2 {
            x: ((turn - 1_800).abs() - 300).max(0) * 20,
            y: (tick / 1_800 % 6) as i32 * 9_000 + 2_000,
        };
        s.speed = 1_200;
        s.at_water = s.player.x < 3_000;
        s.hunter = walk_hunter(shore, s.hunter);
        shore.step(&s);
        let hunters = shore.beasts().iter().filter(|b| b.pressing()).count()
            + usize::from(matches!(
                shore.mood(),
                Mood::Follow | Mood::Warn | Mood::Charge
            ));
        assert!(hunters <= 2, "{hunters} at {tick}");
        for event in shore.drain_events() {
            match event {
                ShoreEvent::Warned { by } => {
                    warned[by as usize] = tick;
                    told.push((by, shore.clock(), None));
                }
                ShoreEvent::Charged { by } | ShoreEvent::Bitten { by } => {
                    told.push((by, shore.clock(), Some(tick - warned[by as usize])));
                }
                _ => {}
            }
        }
        if shore.outcome().is_some() && !shore.retry() {
            break;
        }
    }
    told
}

#[test]
fn dealt_hunters_keep_their_day_their_hours_and_their_warning() {
    let mut met = [0; 3];
    // L'Affût annonce rarement : moins de graines, et le compte tient au hasard.
    for seed in 0..90 {
        let temper = [Temper::Calm, Temper::Brisk][seed as usize % 2];
        let site = ["low_streets", "red_pit", "two_water_lake"][seed as usize % 3];
        let deal = Deal::draw(seed, site, temper, seed % 7 == 0).unwrap();
        for day in 1..=4 {
            for (by, clock, since) in stroll(&mut dealt(&deal, day, None), 600 * TICK_HZ) {
                if let Some(since) = since {
                    // 1,5 s, soit 45 pas.
                    assert!(since >= WARNING, "seed {seed}, day {day}, {by:?}");
                    continue;
                }
                let hunter = deal.hunters.iter().find(|h| h.kind == by).unwrap();
                assert!(day >= hunter.enters, "seed {seed}, day {day}, {by:?}");
                // L'horloge avance avant la chasse : un pas d'écart est admis.
                assert!(hunter.on_duty(clock), "seed {seed}, {hunter:?}");
                met[by as usize] += 1;
            }
        }
    }
    assert!(met.iter().all(|count| *count >= 30), "{met:?}");
}

/// Deux cents graines, cinq jours : jamais plus de 120 s sans chasseur en garde, même quand
/// l'affichage ne sait montrer que la Coureuse et quel que soit l'événement tiré.
#[test]
fn some_hunter_is_always_about() {
    let mut herds = 0;
    for seed in 0..200 {
        let site = SITE_KEYS[seed as usize % SITE_KEYS.len()];
        let temper = [Temper::Calm, Temper::Brisk, Temper::Harsh][seed as usize % 3];
        let deal = Deal::draw(seed, site, temper, seed % 7 == 0).unwrap();
        for day in 1..=5 {
            let event = deal.day(day, &Candidates::default()).event;
            herds += u32::from(event == Event::Herd);
            for drawn in [[false; 2], [true; 2]] {
                let mut shore = dealt(&deal, day, Some(event));
                let cast = shore.cast().unwrap().clone();
                shore.set_cast(Cast { drawn, ..cast });
                let mut alone = 0;
                for second in 0..600 {
                    shore.force_clock(second * TICK_HZ);
                    let about = [Kind::Runner, Kind::Ambush, Kind::Sky];
                    let about = about.into_iter().any(|kind| shore.awake(kind));
                    assert!(
                        about || second > 0,
                        "seed {seed}, day {day}: asleep at dawn"
                    );
                    alone = if about { 0 } else { alone + 1 };
                    assert!(
                        alone <= 120,
                        "seed {seed}, day {day}, {event:?} at {second}"
                    );
                }
            }
        }
    }
    assert!(herds > 0);
}

/// Au premier jour de deux cents graines, qui va au-devant de la Coureuse est averti avant 90 s ;
/// qui file dès l'annonce n'est pas mordu.
#[test]
fn the_first_meeting_comes_early_and_can_be_fled() {
    for seed in 0..200 {
        let temper = [Temper::Calm, Temper::Brisk, Temper::Harsh][seed as usize % 3];
        let deal = Deal::draw(seed, "low_streets", temper, seed % 7 == 0).unwrap();
        let mut shore = dealt(&deal, 1, None);
        // Gîte de la Coureuse à la distance de la vraie rive : une cinquantaine de mètres.
        let mut s = Senses {
            hunter: Vec2 { x: 0, y: 50_000 },
            ..Senses::default()
        };
        let mut warned = None;
        for tick in 0..120 * TICK_HZ {
            let fleeing = warned.is_some();
            s.speed = if fleeing { 8_000 } else { 3_000 };
            s.running = fleeing;
            let gap = s.hunter.to(s.player);
            let step = gap.with_length(s.speed / TICK_HZ as i32);
            if fleeing {
                s.player.x += step.x;
                s.player.y += step.y;
            } else if gap.length() > 10_000 {
                s.player.x -= step.x;
                s.player.y -= step.y;
            }
            // En charge, à la plus haute pointe admise pour son corps.
            s.hunter = match shore.mood() {
                Mood::Charge => {
                    let top = speed_bounds(Kind::Runner, 8_000).1;
                    let step = s.hunter.to(s.player).with_length(top / TICK_HZ as i32);
                    Vec2 {
                        x: s.hunter.x + step.x,
                        y: s.hunter.y + step.y,
                    }
                }
                _ => walk_hunter(&shore, s.hunter),
            };
            shore.step(&s);
            for event in shore.drain_events() {
                match event {
                    ShoreEvent::Warned { .. } => warned = warned.or(Some(tick)),
                    ShoreEvent::Bitten { .. } => panic!("seed {seed}: bitten at {tick}"),
                    _ => {}
                }
            }
        }
        let met = warned.unwrap_or_else(|| panic!("seed {seed}: no warning"));
        assert!(met < 90 * TICK_HZ, "seed {seed}: {met}");
    }
}

#[test]
fn a_dealt_day_repeats_and_survives_a_save_whatever_its_event() {
    let deal = Deal::draw(11, "low_streets", Temper::Brisk, false).unwrap();
    let calm = [
        Event::ShootingStar,
        Event::StarShower,
        Event::Meteorite,
        Event::Halo,
        Event::Rainbow,
    ];
    let play = |event| {
        let mut shore = dealt(&deal, 3, event);
        let mut told = stroll(&mut shore, 200 * TICK_HZ);
        let config = ShoreConfig {
            day: 3,
            temper: deal.temper,
            pools: (-20..20).map(|i| Vec2 { x: 0, y: i * 3_000 }).collect(),
            ..config(deal.seed + 3)
        };
        let mut back = Shore::load(config, &shore.save()).unwrap();
        // Redonner deux fois le même jour ne double rien.
        back.set_cast(shore.cast().unwrap().clone());
        back.set_cast(shore.cast().unwrap().clone());
        let rest = stroll(&mut shore, 300 * TICK_HZ);
        assert_eq!(rest, stroll(&mut back, 300 * TICK_HZ), "{event:?}");
        assert_eq!(shore.save(), back.save(), "{event:?}");
        // Aucun événement ne raccourcit une annonce.
        assert!(rest.iter().all(|(_, _, s)| s.is_none_or(|s| s >= WARNING)));
        told.extend(rest);
        (told, shore.save())
    };
    let plain = play(None);
    for event in Event::ALL {
        let day = play(Some(event));
        assert_eq!(day, play(Some(event)), "{event:?}");
        if calm.contains(&event) {
            assert_eq!(day, plain, "{event:?}");
        }
    }
}

/// Une rive de plein jour (jour 4) qui ne connaît que cet événement, sans chasseur.
fn under(event: Option<Event>) -> Shore {
    let mut shore = wild(1, 4);
    shore.set_cast(Cast {
        event,
        ..Cast::default()
    });
    shore
}

#[test]
fn water_events_move_the_level_the_swim_and_the_foul_pools() {
    let [none, flood, low] = [None, Some(Event::Flood), Some(Event::LowWater)].map(under);
    assert_eq!(
        [&none, &flood, &low].map(Shore::water_shift),
        [0, 300, -300]
    );
    let swum = |mut shore: Shore| {
        let s = Senses {
            swimming: true,
            depth: 2_000,
            ..Senses::default()
        };
        let before = shore.reserves()[0];
        (0..30 * TICK_HZ).for_each(|_| shore.step(&s));
        before - shore.reserves()[0]
    };
    let [none, flood, low] = [none, flood, low].map(swum);
    assert!(low < none && none < flood, "{low} {none} {flood}");

    let foul = |event| {
        let mut shore = Shore::new(ShoreConfig {
            foul: vec![(Vec2::default(), 3_000)],
            ..config(1)
        });
        shore.set_cast(Cast {
            event,
            ..Cast::default()
        });
        shore.foul_at(&Senses::default())
    };
    assert!(foul(None) && foul(Some(Event::LowWater)) && !foul(Some(Event::Flood)));
}

#[test]
fn low_water_keeps_the_ambusher_away_from_the_bank() {
    // Au bord, à 4,5 m de la cachette : à portée d'ordinaire, plus à l'étiage.
    let warned = |event| {
        let mut shore = alone(Kind::Ambush, 100, true);
        let cast = shore.cast().unwrap().clone();
        shore.set_cast(Cast { event, ..cast });
        // Il s'installe loin des yeux : on n'arrive au bord qu'ensuite, juste en face de lui.
        for tick in 0..100 * TICK_HZ {
            let lurks = shore.beasts()[0].phase == Phase::Lurk;
            let x = if lurks { 4_500 } else { 30_000 };
            let y = if lurks { shore.beasts()[0].at.y } else { 0 };
            shore.step(&Senses {
                player: Vec2 { x, y },
                at_water: true,
                hunter: Vec2 {
                    x: -800_000,
                    y: -800_000,
                },
                ..Senses::default()
            });
            let warned = ShoreEvent::Warned { by: Kind::Ambush };
            if shore.drain_events().contains(&warned) {
                return true;
            }
            assert!(tick < 10 * TICK_HZ || shore.beasts()[0].phase != Phase::Away);
        }
        false
    };
    assert!(warned(None) && !warned(Some(Event::LowWater)));
}

#[test]
fn mist_storm_and_herd_hold_hunters_back_and_change_what_is_heard() {
    let noise = |event, clock: u32, speed: i32| {
        let mut shore = under(event);
        shore.force_clock(clock);
        shore.noise(&Senses {
            speed,
            running: speed > 4_000,
            ..Senses::default()
        })
    };
    let noon = 150 * TICK_HZ;
    let plain = noise(None, noon, 6_000);
    assert_eq!(noise(Some(Event::DryStorm), noon, 6_000), plain * 3 / 4);
    assert_eq!(noise(Some(Event::Herd), noon, 6_000), plain / 2);
    assert_eq!(noise(Some(Event::Herd), 300 * TICK_HZ, 6_000), plain);
    assert_eq!(noise(Some(Event::Rockfall), noon, 6_000), plain * 5 / 4);
    let walk = noise(None, noon, 700);
    assert_eq!(noise(Some(Event::Rockfall), noon, 700), walk);

    let awake = |kind, event, clock| {
        let mut shore = alone(kind, 100, true);
        let cast = shore.cast().unwrap().clone();
        shore.set_cast(Cast { event, ..cast });
        shore.force_clock(clock);
        shore.awake(kind)
    };
    for event in [Event::ThickMist, Event::DryStorm] {
        assert!(!awake(Kind::Sky, Some(event), noon) && awake(Kind::Runner, Some(event), noon));
    }
    for kind in [Kind::Runner, Kind::Ambush, Kind::Sky] {
        assert!(awake(kind, None, noon) && !awake(kind, Some(Event::Herd), noon));
        assert!(awake(kind, Some(Event::Herd), 300 * TICK_HZ));
    }
    let sight = |event| under(event).sight(Kind::Runner);
    assert_eq!(
        (sight(None), sight(Some(Event::ThickMist))),
        (50_000, 15_000)
    );
}

#[test]
fn an_early_frost_bites_sooner_and_harder() {
    let left = |event, until: u32| {
        let mut shore = under(event);
        shore.force_clock(350 * TICK_HZ);
        while shore.clock() < until {
            shore.step(&Senses::default());
        }
        shore.reserves()[2]
    };
    let frost = Some(Event::EarlyFrost);
    let dusk = 389 * TICK_HZ;
    assert!(left(None, dusk) == 10_000 && left(frost, dusk) < 10_000);
    // Dure, mais qui rentre au tout début de la nuit vit encore.
    let night = left(frost, NIGHT);
    assert!(
        night > 2_000 && night + 1_500 < left(None, NIGHT),
        "{night}"
    );
}

/// Un seul chasseur, à toute heure du jour, d'une patience donnée.
fn alone(kind: Kind, patience: i32, drawn: bool) -> Shore {
    let mut shore = wild(1, 4);
    shore.set_cast(Cast {
        hunters: vec![Hunter {
            kind,
            body_seed: 0,
            watch: Watch::Day,
            patience,
            ground: Ground::Bank,
            enters: 1,
        }],
        drawn: [drawn; 2],
        ..Cast::default()
    });
    shore
}

#[test]
fn a_hunter_gives_up_sooner_when_less_patient_and_sleeps_undrawn() {
    // À sec, à 20 m de l'eau : ni l'un ni l'autre ne peut frapper, chacun finit par partir.
    let wait = |kind: Kind, patience: i32| {
        let mut shore = alone(kind, patience, true);
        let s = Senses {
            player: Vec2 { x: 20_000, y: 0 },
            cover: true,
            ..Senses::default()
        };
        let mut waited = 0;
        while shore.beasts()[kind as usize - 1].phase != Phase::Spent {
            shore.step(&s);
            waited += 1;
            assert!(waited < 120 * TICK_HZ, "{kind:?} never leaves");
        }
        waited
    };
    for kind in [Kind::Ambush, Kind::Sky] {
        let (short, long) = (wait(kind, 70), wait(kind, 130));
        assert_eq!(long - short, 36 * TICK_HZ, "{kind:?}");
        let mut asleep = alone(kind, 100, false);
        stroll(&mut asleep, 300 * TICK_HZ);
        assert_eq!(asleep.beasts()[kind as usize - 1].phase, Phase::Away);
    }
    // La Coureuse, devant une proie qu'elle ne rattrape pas.
    let chase = |patience: i32| {
        let mut shore = alone(Kind::Runner, patience, false);
        let s = Senses {
            hunter: Vec2 { x: 9_000, y: 0 },
            running: true,
            speed: 8_000,
            ..Senses::default()
        };
        let mut charging = 0;
        while shore.mood() != Mood::Retreat {
            shore.step(&s);
            charging += u32::from(shore.mood() == Mood::Charge);
        }
        charging
    };
    assert!(chase(70) * 3 < chase(130) * 2);
}

/// La Coureuse voit : une proie immobile à découvert, à dix mètres, est repérée ; sous un couvert
/// ou baissée dans l'herbe haute, elle ne l'est pas, et une piste suivie se perd.
#[test]
fn the_runner_sees_a_still_prey_in_the_open_and_loses_a_hidden_one() {
    let start = |cover: bool, crouching: bool, grass: i32| {
        let mut shore = Shore::new(config(3));
        shore.force_prowl();
        let mut s = Senses {
            player: Vec2 { x: 0, y: 0 },
            hunter: Vec2 { x: 10_000, y: 0 },
            cover,
            crouching,
            ..Senses::default()
        };
        let mut moods = Vec::new();
        for _ in 0..20 * TICK_HZ {
            shore.look(Vec2 { x: 1, y: 0 }, grass);
            // Elle ne bouge que si elle chasse : on regarde ce qu'elle décide, pas où elle rôde.
            if shore.mood() != Mood::Roam {
                s.hunter = walk_hunter(&shore, s.hunter);
            }
            shore.step(&s);
            if moods.last() != Some(&shore.mood()) {
                moods.push(shore.mood());
            }
        }
        moods
    };
    let open = start(false, false, 0);
    assert!(open.contains(&Mood::Warn), "{open:?}");
    assert_eq!(start(true, false, 0), [Mood::Roam]);
    assert_eq!(start(false, true, 400), [Mood::Roam]);
    // Baissée sur un sol ras, à dix mètres, elle se voit encore de huit mètres seulement.
    assert_eq!(start(false, true, 0), [Mood::Roam]);

    // Suivie, puis cachée : elle va au dernier endroit vu, ne trouve rien, et s'en va.
    let mut shore = Shore::new(config(3));
    shore.force_prowl();
    let mut s = Senses {
        hunter: Vec2 { x: 15_500, y: 0 },
        ..Senses::default()
    };
    let mut warned = false;
    for tick in 0..60 * TICK_HZ {
        // Vue à découvert, elle se glisse six mètres plus loin sous un couvert et ne bouge plus.
        s.cover = tick > 2 * TICK_HZ + 5;
        s.player.y = if s.cover { 6_000 } else { 0 };
        s.hunter = if shore.mood() == Mood::Roam {
            s.hunter
        } else {
            walk_hunter(&shore, s.hunter)
        };
        shore.step(&s);
        warned |= shore
            .drain_events()
            .iter()
            .any(|e| matches!(e, ShoreEvent::Warned { .. }));
    }
    assert!(!warned);
    assert!(matches!(shore.mood(), Mood::Retreat | Mood::Roam));
    assert!(s.hunter.to(s.player).length() > 20_000, "{:?}", s.hunter);
}
