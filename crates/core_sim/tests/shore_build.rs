//! Le corps composé dans la Trame change la rive : vue, bouche, régime (spec 011, tranche 1).

use core_sim::deal::{Event, Ground, Hunter, Watch};
use core_sim::shore::{
    Build, Cast, Cause, Kind, Notice, Senses, Shore, ShoreConfig, ShoreEvent, Sighting, Source,
    Target, CARRION, EGGS, NIGHT, WARNING,
};
use core_sim::{Vec2, TICK_HZ};
use creature_core::{Diet, Senses as BodySenses};

const FAR_AWAY: Vec2 = Vec2 {
    x: -900_000,
    y: -900_000,
};
const NEST: Vec2 = Vec2 { x: 20_000, y: 0 };
const CARCASS: Vec2 = Vec2 { x: 40_000, y: 0 };

fn config() -> ShoreConfig {
    ShoreConfig {
        seed: 7,
        day: 2,
        den: Vec2 { x: 90_000, y: 0 },
        lair: Vec2 { x: 0, y: 60_000 },
        plants: vec![(Vec2::default(), 0)],
        cold: 100,
        walk: 800,
        cruise: 3_500,
        ..ShoreConfig::default()
    }
}

/// Le corps hérité ordinaire, yeux sur les côtés.
fn heir() -> BodySenses {
    BodySenses {
        field_deg: 291,
        overlap_deg: 27,
        blind_rear: 69,
        eye_height_mm: 472,
        night_pm: 507,
        mouth_reach_mm: 351,
        bite_pm: 24,
        head_down: true,
        diet: None,
    }
}

fn forward_eyes() -> BodySenses {
    BodySenses {
        field_deg: 171,
        overlap_deg: 99,
        blind_rear: 189,
        ..heir()
    }
}

fn shore(senses: BodySenses) -> Shore {
    let mut shore = Shore::new(config());
    shore.set_build(Build {
        senses,
        upkeep: 0,
        nests: vec![NEST],
        carrion: vec![CARCASS],
    });
    shore
}

fn eats(diet: Diet) -> BodySenses {
    BodySenses {
        diet: Some(diet),
        ..heir()
    }
}

fn at(player: Vec2) -> Senses {
    Senses {
        player,
        hunter: FAR_AWAY,
        acting: true,
        ..Senses::default()
    }
}

/// La Coureuse arrive par le flanc arrière d'une marcheuse. Rend le premier signalement, et tous les
/// événements, avec leur pas.
fn stalked(senses: BodySenses) -> ((u32, Sighting), Vec<(u32, ShoreEvent)>) {
    let mut shore = shore(senses);
    shore.force_prowl();
    let (mut first, mut told) = (None, Vec::new());
    for tick in 0..60 * TICK_HZ {
        let x = 10_000 + tick as i32 * 40;
        // À 120° du cap : sur le flanc, un peu en arrière.
        let gap = (60_000 - tick as i32 * 60).max(4_000);
        let s = Senses {
            player: Vec2 { x, y: 5_000 },
            hunter: Vec2 {
                x: x - gap / 2,
                y: 5_000 + gap * 866 / 1_000,
            },
            speed: 1_200,
            ..Senses::default()
        };
        shore.look(Vec2 { x: 1, y: 0 }, 0);
        shore.step(&s);
        told.extend(shore.drain_events().into_iter().map(|e| (tick, e)));
        for sighting in shore.drain_sightings() {
            first.get_or_insert((tick, sighting));
        }
    }
    (first.expect("never told"), told)
}

#[test]
fn side_eyes_tell_of_the_hunter_sooner_and_the_warning_is_the_same_for_all() {
    let ((side, seen), told) = stalked(heir());
    let ((front, heard), told_too) = stalked(forward_eyes());
    assert_eq!((seen.how, heard.how), (Notice::Seen, Notice::Heard));
    assert!(seen.toward.x < 0, "{seen:?}");
    assert!(side + 3 * TICK_HZ < front, "{side} {front}");
    // Les yeux ne changent rien à ce que fait la chasseuse.
    assert_eq!(told, told_too);
    let when = |wanted: fn(&ShoreEvent) -> bool| told.iter().find(|(_, e)| wanted(e)).unwrap().0;
    let warned = when(|e| matches!(e, ShoreEvent::Warned { .. }));
    let charged = when(|e| matches!(e, ShoreEvent::Charged { .. }));
    assert!(front < warned && charged - warned >= WARNING);
}

#[test]
fn an_unseen_unheard_hunter_that_warns_is_still_shown() {
    let blind = BodySenses {
        field_deg: 0,
        blind_rear: 360,
        ..heir()
    };
    let mut shore = Shore::new(ShoreConfig {
        pools: vec![Vec2 { x: 18_000, y: 0 }],
        ..config()
    });
    shore.set_build(Build {
        senses: blind,
        ..Build::default()
    });
    shore.force_prowl();
    for tick in 0..60 * TICK_HZ as i32 {
        let x = (tick * 100).min(17_000);
        shore.step(&Senses {
            at_water: x > 14_000,
            acting: false,
            ..at(Vec2 { x, y: 0 })
        });
        let warned = ShoreEvent::Warned { by: Kind::Ambush };
        if shore.drain_events().contains(&warned) {
            let shown = shore.sightings()[Kind::Ambush as usize].unwrap();
            assert_eq!((shown.how, shown.lost), (Notice::Warned, 0));
            return;
        }
        assert_eq!(shore.sightings()[Kind::Ambush as usize], None);
    }
    panic!("never warned");
}

#[test]
fn night_grass_and_overlap_change_how_far_one_sees() {
    let mut night = shore(heir());
    let day = night.sight(Kind::Runner);
    night.force_clock(NIGHT);
    assert_eq!(night.sight(Kind::Runner), day * 507 / 1_000);
    assert!(shore(heir()).spotting() < 100 && shore(forward_eyes()).spotting() > 130);

    let ahead = Senses {
        hunter: Vec2 { x: 30_000, y: 0 },
        ..at(Vec2::default())
    };
    let shown = |grass: i32| {
        let mut shore = shore(heir());
        shore.look(Vec2 { x: 1, y: 0 }, grass);
        shore.step(&Senses {
            acting: false,
            ..ahead
        });
        shore.sightings()[0].is_some()
    };
    assert!(shown(300) && !shown(900));
}

#[test]
fn eyes_above_the_grass_keep_the_whole_view() {
    // Par-dessus une herbe de 60 cm, de près puis de loin.
    let told = |eye_height_mm: u64, grass: i32, gap: i32| {
        let mut shore = shore(BodySenses {
            eye_height_mm,
            ..heir()
        });
        shore.look(Vec2 { x: 1, y: 0 }, grass);
        shore.step(&Senses {
            acting: false,
            hunter: Vec2 { x: gap, y: 0 },
            ..at(Vec2::default())
        });
        shore.sightings()[0].map(|s| s.how)
    };
    let seen = Some(Notice::Seen);
    assert_eq!(
        (told(700, 600, 45_000), told(500, 600, 45_000)),
        (seen, None)
    );
    assert_eq!(
        (told(700, 600, 11_000), told(500, 600, 11_000)),
        (seen, seen)
    );
    assert_eq!(told(500, 0, 45_000), seen);
}

#[test]
fn cloth_left_over_fills_the_first_morning_once() {
    let morning = |day: u32, spare: i32| {
        let mut shore = Shore::new(ShoreConfig { day, ..config() });
        shore.stock(spare);
        shore.stock(spare);
        shore.reserves()
    };
    let plain = Shore::new(config()).reserves();
    assert_eq!(morning(1, 0), plain);
    assert_eq!(
        morning(1, 15),
        [plain[0] + 1_500, plain[1] + 1_500, plain[2]]
    );
    assert_eq!(morning(1, 90), morning(1, 15));
    assert_eq!(morning(2, 15), plain);
}

#[test]
fn a_grazer_and_an_omnivore_do_not_live_on_the_same_food() {
    let gain = |diet: Diet, place: Vec2| {
        let mut shore = shore(eats(diet));
        let before = shore.reserves()[0];
        (0..3 * TICK_HZ).for_each(|_| shore.step(&at(place)));
        (shore.reserves()[0] - before, shore)
    };
    let (grazer, bare) = gain(Diet::Grazer, Vec2::default());
    let (omnivore, _) = gain(Diet::Omnivore, Vec2::default());
    assert!(bare.is_bare(0));
    // 130 contre 80 %, à la faim de trois secondes près.
    assert!(grazer * 10 > omnivore * 15, "{grazer} {omnivore}");

    let (grazer, refused) = gain(Diet::Grazer, NEST);
    assert!(grazer < 0 && refused.refused(&at(NEST)) == Some(EGGS));
    assert_eq!(refused.target(&at(NEST)), Target::None);
    let (omnivore, mut fed) = gain(Diet::Omnivore, NEST);
    assert!(omnivore > 3_000 && fed.refused(&at(NEST)).is_none());
    assert!((fed.drain_events()).contains(&ShoreEvent::Ate { kind: EGGS }));

    let idle = |diet: Diet| {
        let mut shore = shore(eats(diet));
        let still = Senses {
            acting: false,
            ..at(Vec2 { x: 9_000, y: 0 })
        };
        (0..60 * TICK_HZ).for_each(|_| shore.step(&still));
        6_000 - shore.reserves()[0]
    };
    let (slow, usual) = (idle(Diet::Grazer), idle(Diet::Omnivore));
    assert!((86..=92).contains(&(slow * 100 / usual)), "{slow} {usual}");
}

#[test]
fn carrion_feeds_and_sickens_who_insists() {
    let mut shore = shore(eats(Diet::Omnivore));
    (0..TICK_HZ).for_each(|_| shore.step(&at(CARCASS)));
    let told = shore.drain_events();
    assert!(told.contains(&ShoreEvent::Ate { kind: CARRION }) && told.contains(&ShoreEvent::Foul));
    assert!(!shore.sick());
    (0..3 * TICK_HZ).for_each(|_| shore.step(&at(CARCASS)));
    let from = Source::Carrion;
    assert!((shore.drain_events()).contains(&ShoreEvent::Sickened { from }));
    assert_ne!(shore.outcome(), Some(Some(Cause::Sick)));
}

#[test]
fn a_low_mouth_keeps_the_view_and_a_forward_one_reaches_further() {
    let low = BodySenses {
        mouth_reach_mm: 208,
        head_down: false,
        ..heir()
    };
    let field = |senses: BodySenses| {
        let mut shore = shore(senses);
        let whole = shore.field();
        // Deux secondes : le champ ne se rouvre pas entre deux bouchées.
        let least = (0..2 * TICK_HZ).map(|_| {
            shore.step(&at(Vec2::default()));
            shore.field()
        });
        (whole, least.min().unwrap(), shore.field())
    };
    assert_eq!(field(low), (291, 291, 291));
    assert_eq!(field(heir()), (291, 145, 145));
    let (near, far) = (shore(low), shore(heir()));
    let edge = at(Vec2 { x: 1_430, y: 0 });
    assert_eq!(near.target(&edge), Target::None);
    assert_eq!(far.target(&edge), Target::Eat);
}

#[test]
fn a_big_mouth_empties_a_plant_and_a_mound_faster_for_the_same_food() {
    let empty = |bite_pm: u64| {
        let mut shore = shore(BodySenses { bite_pm, ..heir() });
        let mut ticks = 0;
        while !shore.is_bare(0) {
            shore.step(&at(Vec2::default()));
            ticks += 1;
        }
        (ticks, shore.reserves()[0], shore.bites_per_plant())
    };
    let (small, usual, big) = (empty(5), empty(24), empty(90));
    assert_eq!([small.2, usual.2, big.2], [4, 3, 2]);
    assert_eq!([small.0, usual.0, big.0], [128, 90, 64]);
    assert!((small.1 - big.1).abs() < 60, "{small:?} {big:?}");
}

/// Le corps composé, un jour marqué par cet événement.
fn marked(senses: BodySenses, event: Option<Event>) -> Shore {
    let mut shore = shore(senses);
    shore.set_cast(Cast {
        event,
        ..Cast::default()
    });
    shore
}

#[test]
fn bloom_feeds_all_and_hatching_insects_only_the_omnivore() {
    let gain = |diet: Diet, event| {
        let mut shore = marked(eats(diet), event);
        let before = shore.reserves()[0];
        // Une seule bouchée : trois rempliraient la réserve et cacheraient l'écart.
        (0..TICK_HZ).for_each(|_| shore.step(&at(Vec2::default())));
        shore.reserves()[0] - before
    };
    for diet in [Diet::Grazer, Diet::Omnivore] {
        let plain = gain(diet, None);
        assert!(gain(diet, Some(Event::Bloom)) * 10 > plain * 13);
        let hatched = gain(diet, Some(Event::InsectHatch));
        assert_eq!(hatched > plain, diet == Diet::Omnivore);
    }
}

#[test]
fn the_moonless_night_hides_and_the_aurora_shows() {
    let sight = |event| {
        let mut shore = marked(heir(), event);
        let day = shore.sight(Kind::Runner);
        shore.force_clock(NIGHT);
        (day, shore.sight(Kind::Runner))
    };
    let (day, night) = sight(None);
    let (day_too, dark) = sight(Some(Event::MoonlessNight));
    let (_, bright) = sight(Some(Event::Aurora));
    assert_eq!(day, day_too);
    assert!(dark < night && night < bright && bright < day);
}

#[test]
fn a_stranded_carcass_draws_the_runner() {
    // Pas où elle veut aller à la carcasse, en cinq minutes de ronde.
    let visits = |event| {
        let mut shore = shore(heir());
        shore.set_cast(Cast {
            hunters: vec![Hunter {
                kind: Kind::Runner,
                body_seed: 0,
                watch: Watch::Day,
                patience: 100,
                ground: Ground::Open,
                enters: 1,
            }],
            event,
            ..Cast::default()
        });
        let mut hits = 0;
        for _ in 0..300 * TICK_HZ {
            shore.step(&Senses {
                acting: false,
                hunter: Vec2 {
                    x: 40_000,
                    y: 70_000,
                },
                ..at(Vec2 { x: 9_000, y: 0 })
            });
            let goal = shore.hunter_goal();
            hits += u32::from((goal.x - CARCASS.x).abs() <= 4_000 && goal.y.abs() <= 4_000);
        }
        hits
    };
    let (usual, drawn) = (visits(None), visits(Some(Event::Carcass)));
    assert!(drawn > 60 * TICK_HZ && drawn > usual * 3, "{usual} {drawn}");
}

#[test]
fn a_composed_body_survives_a_save() {
    let play = |shore: &mut Shore, from: u32| {
        for tick in from..from + 2_000 {
            let mut s = at(if tick % 500 < 250 { NEST } else { CARCASS });
            s.hunter = Vec2 {
                x: 30_000,
                y: (tick * 20 % 60_000) as i32,
            };
            shore.step(&s);
        }
        shore.save()
    };
    let mut whole = shore(eats(Diet::Omnivore));
    let saved = play(&mut whole, 0);
    assert!(whole.picked()[1][0] > 0);
    let mut back = Shore::load(config(), &saved).expect("sound save");
    back.set_build(whole.build().unwrap().clone());
    assert_eq!(back.save(), saved);
    assert_eq!(back.sightings(), whole.sightings());
    assert_eq!(play(&mut whole, 2_000), play(&mut back, 2_000));
    assert!(Shore::load(config(), &saved[..saved.len() - 8]).is_none());
}
