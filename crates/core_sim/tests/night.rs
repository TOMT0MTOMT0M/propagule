//! La nuit loin du gîte (spec 050, règles 1 à 10), sans carte ; et cent nuits avec de vrais troupeaux.

mod solo;

use core_sim::fauna::{births, gap_at, provinces, Diet as Feeds, Fauna, Province, Temperament};
use core_sim::herds::{apart, squares_around, Build, Group, Herds, Load, Posture, Sowing, Terrain};
use core_sim::planet::height::Ground;
use core_sim::planet::{WorldMap, WIDTH_MM};
use core_sim::shore::{Target, Temper};
use core_sim::vitals::{Body, Cause, DAWN, DUSK, FULL, NIGHT};
use core_sim::wild::{
    late, leaps, tick, Blow, Grade, Home, Meal, Outlook, Rouser, Senses, Water, Why, Wild,
    WildConfig, WildEvent, LATE,
};
use core_sim::{Rng, Vec2, TICK_HZ};
use creature_core::{Diet, Senses as BodySenses};
use solo::Solo;
use std::collections::BTreeMap;

const HOME: Vec2 = Vec2 { x: 1_000, y: 0 };
const AWAY: Vec2 = Vec2 {
    x: 400_000,
    y: 900_000,
};
const NIGHT_LONG: u32 = DAWN - DUSK;
const BY_BEAST: WildEvent = WildEvent::Roused { by: Rouser::Beast };
const BY_COLD: WildEvent = WildEvent::Roused { by: Rouser::Cold };
const SOAKING: i32 = 151;

fn config() -> WildConfig {
    WildConfig {
        home: HOME,
        body: Body {
            walk: 800,
            cruise: 3_500,
            safe_fall: 2_000,
            senses: Some(BodySenses {
                bite_pm: 24,
                diet: Some(Diet::Omnivore),
                ..BodySenses::default()
            }),
            ..Body::default()
        },
        ..WildConfig::default()
    }
}

/// Debout, loin du gîte ; puis la même, l'action tenue.
fn up(cold: i32) -> Senses {
    Senses {
        player: AWAY,
        warmth: 150,
        cold,
        ..Senses::default()
    }
}

fn lie(cold: i32) -> Senses {
    Senses {
        acting: true,
        ..up(cold)
    }
}

fn play(wild: &mut Solo, s: &Senses, ticks: u32) -> Vec<WildEvent> {
    (0..ticks).for_each(|_| wild.step(s));
    wild.drain_events()
}

const HUNGER: i64 = 20;
const THIRST: i64 = 21;
const HEAT: i64 = 22;
const SICK: i64 = 35;

/// La même vie, un besoin réglé à la main : champ de la sauvegarde, et valeur.
fn with(wild: &Solo, config: WildConfig, fields: &[(i64, i64)]) -> Solo {
    let [country, life] = wild.save();
    let (words, _) = life.as_chunks::<8>();
    let mut words: Vec<i64> = words.iter().map(|w| i64::from_le_bytes(*w)).collect();
    words.pop();
    for pair in words[1..].as_chunks_mut::<2>().0 {
        if let Some((_, value)) = fields.iter().find(|(key, _)| *key == pair[0]) {
            pair[1] = *value;
        }
    }
    let mut hash = 0xCBF2_9CE4_8422_2325u64;
    for byte in words.iter().flat_map(|v| v.to_le_bytes()) {
        hash = (hash ^ u64::from(byte)).wrapping_mul(0x0100_0000_01B3);
    }
    words.push(hash as i64);
    let life = words.iter().flat_map(|v| v.to_le_bytes()).collect();
    Solo::load(config, &[country, life]).expect("sound fields")
}

/// Une vie neuve au dernier pas avant le crépuscule, rassasiée, à cette chaleur en pour cent.
fn evening(config: WildConfig, heat: i64) -> Solo {
    let mut wild = Solo::new(config.clone());
    wild.force_clock(DUSK - 2);
    wild.step(&up(100));
    wild.drain_events();
    let sated = [(HUNGER, 900_000), (THIRST, 900_000), (HEAT, heat * 10_000)];
    with(&wild, config, &sated)
}

/// Une nuit du tableau de la spec : secondes depuis le crépuscule, comme lui.
#[derive(Clone, Default)]
struct Case {
    late: u32,
    rain: Option<[u32; 2]>,
    cover: bool,
    heat: Option<i64>,
    soaked: bool,
    alarms: &'static [u32],
    stands: bool,
    /// De l'eau à portée de bouche, sans source connue, et la soif à 80 %.
    water: Option<Water>,
}

/// Chaleur au dernier pas de la nuit, en pour cent, ou seconde de la mort, l'action toujours tenue.
fn spend(config: &WildConfig, case: &Case, cold: i32) -> Result<f64, f64> {
    let mut wild = evening(config.clone(), case.heat.unwrap_or(100));
    if case.water.is_some() {
        wild = with(&wild, config.clone(), &[(THIRST, 800_000)]);
    }
    if case.soaked {
        wild.force_clock(DUSK - 2);
        let wet = Senses {
            depth: SOAKING,
            ..up(cold)
        };
        wild.step(&wet);
    }
    let second = |step: u32| f64::from(step) / f64::from(TICK_HZ);
    for step in 0..NIGHT_LONG {
        let now = step as f64 / f64::from(TICK_HZ);
        let within = |from: f64, to: f64| (from..to).contains(&now);
        let s = Senses {
            acting: !case.stands && now >= f64::from(case.late),
            cover: case.cover,
            raining: (case.rain).is_some_and(|[a, b]| within(f64::from(a), f64::from(b))),
            threatened: (case.alarms.iter()).any(|a| within(f64::from(*a), f64::from(*a) + 1.6)),
            water: case.water,
            ..up(cold)
        };
        wild.step(&s);
        if let Some((cause, _)) = wild.death() {
            assert_eq!(cause, Cause::Cold);
            return Err(second(step));
        }
    }
    assert_eq!((wild.day(), wild.clock()), (1, DAWN - 1));
    Ok(f64::from(wild.vitals().reserves()[2]) * 100.0 / f64::from(FULL))
}

/// « La chaleur au réveil » : chaque case du tableau, à un point près.
#[test]
fn every_cell_of_the_table_comes_out() {
    let plain = Case::default();
    let late = |late| Case {
        late,
        ..Case::default()
    };
    let covered = |case: Case| Case {
        cover: true,
        ..case
    };
    let rain = |case: Case, from, to| Case {
        rain: Some([from, to]),
        ..case
    };
    let alarms = |alarms| Case {
        alarms,
        ..Case::default()
    };
    let by_water = |water| Case {
        water: Some(water),
        ..alarms(&[100])
    };
    type Row = (&'static str, Case, [Result<i32, i32>; 3]);
    let table: [Row; 15] = [
        ("au crépuscule", plain.clone(), [Ok(63), Ok(47), Ok(20)]),
        (
            "sous un couvert",
            covered(plain.clone()),
            [Ok(63), Ok(47), Ok(47)],
        ),
        (
            "averse de 60 s",
            rain(plain.clone(), 90, 150),
            [Ok(55), Ok(39), Ok(17)],
        ),
        (
            "pluie toute la nuit",
            rain(plain.clone(), 0, 210),
            [Ok(40), Ok(24), Ok(10)],
        ),
        ("30 s de retard", late(30), [Ok(59), Ok(41), Ok(12)]),
        ("60 s de retard", late(60), [Ok(48), Ok(26), Err(184)]),
        (
            "60 s, sous un couvert",
            covered(late(60)),
            [Ok(48), Ok(26), Ok(11)],
        ),
        (
            "60 s et averse",
            rain(late(60), 90, 150),
            [Ok(41), Ok(18), Err(177)],
        ),
        (
            "trempé",
            Case {
                soaked: true,
                ..plain.clone()
            },
            [Ok(61), Ok(44), Ok(16)],
        ),
        (
            "transi",
            Case {
                heat: Some(50),
                ..plain.clone()
            },
            [Ok(13), Err(198), Err(142)],
        ),
        ("une alerte", alarms(&[100]), [Ok(60), Ok(43), Ok(14)]),
        (
            "une alerte près d'une eau douce",
            by_water(Water::Fresh),
            [Ok(60), Ok(43), Ok(14)],
        ),
        (
            "une alerte près de la mer",
            by_water(Water::Salt),
            [Ok(60), Ok(43), Ok(14)],
        ),
        (
            "trois alertes",
            alarms(&[80, 120, 160]),
            [Ok(55), Ok(36), Ok(4)],
        ),
        (
            "debout",
            Case {
                stands: true,
                ..plain
            },
            [Err(173), Err(130), Err(97)],
        ),
    ];
    let mut wrong = Vec::new();
    for (name, case, cells) in table {
        for (cold, cell) in [70, 100, 150].into_iter().zip(cells) {
            let found = spend(&config(), &case, cold);
            println!("{name}, {cold} % : {found:.1?}, attendu {cell:?}");
            let near = match (found, cell) {
                (Ok(found), Ok(cell)) | (Err(found), Err(cell)) => {
                    (found - f64::from(cell)).abs() <= 1.0
                }
                _ => false,
            };
            if !near {
                wrong.push(format!("{name}, {cold} % : {found:.1?}, attendu {cell:?}"));
            }
        }
    }
    assert!(wrong.is_empty(), "{wrong:#?}");
    // Réveillé la touche tenue, l'eau d'à côté ne change rien du tout : on ne se met pas à boire.
    for cold in [70, 100, 150] {
        let dry = spend(&config(), &alarms(&[100]), cold);
        for water in [Water::Fresh, Water::Foul, Water::Salt] {
            assert_eq!(spend(&config(), &by_water(water), cold), dry, "{water:?}");
        }
    }
}

/// Couché au crépuscule, au chaud et au sec, on voit l'aube partout ; le poids du corps n'y change rien.
#[test]
fn one_sees_the_dawn_everywhere_whatever_the_body() {
    let body = |walk, bite_pm, mouth_reach_mm| WildConfig {
        body: Body {
            walk,
            cruise: walk * 4,
            safe_fall: walk,
            senses: Some(BodySenses {
                bite_pm,
                mouth_reach_mm,
                ..BodySenses::default()
            }),
            ..Body::default()
        },
        ..config()
    };
    // Trois kilos et quatre cents : tout ce que la règle sait d'un corps.
    let (light, heavy) = (body(400, 6, 60), body(1_800, 72, 2_000));
    let mut heats = Vec::new();
    for cold in [25, 100, 110, 300] {
        let heat = spend(&light, &Case::default(), cold).expect("the dawn");
        assert_eq!(spend(&heavy, &Case::default(), cold), Ok(heat));
        heats.push(heat);
    }
    assert!(heats.windows(2).all(|h| h[0] > h[1]), "{heats:?}");
    // Plafond : au-delà, plus rien ne mord.
    assert_eq!(
        spend(&light, &Case::default(), 167),
        spend(&light, &Case::default(), 300)
    );
    assert!(heats[3] > 8.0, "{heats:?}");
}

/// Les trois façons : au gîte rien, à la halte sa chaleur, debout la vie.
#[test]
fn the_den_keeps_its_worth() {
    let mut wild = evening(config(), 100);
    let bed = Senses {
        player: HOME,
        ..lie(150)
    };
    play(&mut wild, &bed, NIGHT_LONG);
    assert!(wild.resting() && !wild.camping());
    assert_eq!(wild.vitals().reserves()[2], FULL);
    let camp = spend(&config(), &Case::default(), 150).expect("the dawn");
    assert!((15.0..30.0).contains(&camp));
    let stands = Case {
        stands: true,
        ..Case::default()
    };
    assert!(spend(&config(), &stands, 150).is_err());
}

/// Règle 1, où et quand : chaque condition à sa borne, et son contraire.
#[test]
fn one_lies_down_still_on_dry_ground_at_dusk_and_unthreatened() {
    type Change = fn(&mut Senses);
    let cases: [(&str, bool, Change); 16] = [
        ("rien", true, |_| {}),
        ("le manche poussé", false, |s| s.moving = true),
        ("à 300 mm/s", true, |s| s.speed = 300),
        ("en marche", false, |s| s.speed = 301),
        ("en course", false, |s| s.running = true),
        ("les pattes mouillées", true, |s| s.depth = 150),
        ("dans l'eau", false, |s| s.depth = 151),
        ("à la nage", false, |s| s.swimming = true),
        ("en plongée", false, |s| s.under = true),
        ("en l'air", false, |s| s.airborne = true),
        ("en vol", false, |s| s.flying = true),
        ("menacé", false, |s| s.threatened = true),
        ("chassé", false, |s| s.chased = true),
        ("sous la pluie", true, |s| s.raining = true),
        ("tapi", true, |s| s.crouching = true),
        ("au gîte", false, |s| s.player = HOME),
    ];
    for (name, lies, change) in cases {
        let mut s = lie(100);
        change(&mut s);
        let mut wild = evening(config(), 100);
        wild.force_clock(DUSK);
        assert_eq!(wild.camp_offered(&s, &wild.country), lies, "{name}");
        wild.step(&s);
        assert_eq!(wild.camping(), lies, "{name}");
        assert_eq!(wild.last_outlook().is_some(), lies, "{name}");
        if lies {
            assert!(wild.resting() && leaps([&wild.life]) && !wild.sheltered());
            assert_eq!(wild.target(&s), Target::Rest);
            // Se lever se peut à chaque instant.
            s.acting = false;
            wild.step(&s);
            assert!(!wild.camping() && !wild.resting() && !leaps([&wild.life]));
        }
    }
    // Le jour, rien ; le pas du crépuscule, oui.
    let mut wild = evening(config(), 100);
    assert!(wild.clock() == DUSK - 1 && wild.target(&lie(100)) == Target::None);
    wild.step(&lie(100));
    assert!(wild.clock() == DUSK && wild.camping());
    // Mort, non.
    wild.force_clock(NIGHT);
    for _ in 0..2 {
        wild.strike(Blow { species: 1, gap: 1 });
        play(&mut wild, &up(100), 2 * TICK_HZ);
    }
    assert!(wild.death().is_some() && !wild.camp_offered(&lie(100), &wild.country));
}

const CARRION: Meal = Meal {
    kind: 4,
    food: 900,
    water: 0,
    plant: None,
};

/// Règle 1 : un repas ou de l'eau ne passe avant que si ce besoin est sous 50 %.
#[test]
fn only_a_real_need_comes_before_lying_down() {
    let berries = Meal { kind: 0, ..CARRION };
    let (eat, drink, rest) = (Target::Eat, Target::Drink, Target::Rest);
    let fresh = Some(Water::Fresh);
    for (hunger, thirst, meal, water, expected) in [
        (5_000, 5_000, Some(CARRION), None, rest),
        (5_000, 5_000, Some(berries), fresh, rest),
        (4_999, 5_000, Some(CARRION), None, eat),
        (4_999, 5_000, Some(berries), fresh, eat),
        (5_000, 4_999, Some(CARRION), fresh, drink),
        (4_000, 3_000, Some(CARRION), fresh, drink),
        (3_000, 4_000, Some(CARRION), fresh, eat),
        // Un besoin pressant sans rien à portée n'empêche pas de dormir ; la mer ne désaltère pas.
        (1_000, 1_000, None, None, rest),
        (9_000, 1_000, None, Some(Water::Salt), rest),
        (9_000, 1_000, None, Some(Water::Foul), drink),
    ] {
        let wild = evening(config(), 100);
        let needs = [(HUNGER, hunger * 100), (THIRST, thirst * 100)];
        let mut wild = with(&wild, config(), &needs);
        wild.force_clock(NIGHT);
        let s = Senses {
            meal,
            water,
            ..up(100)
        };
        assert_eq!(wild.target(&s), expected, "{hunger} {thirst} {s:?}");
        // En marche, rien n'a changé : un repas se mange rassasié. Le manche lâché, on freine déjà pour se
        // coucher.
        let brakes = Senses { speed: 1_000, ..s };
        let soon = if expected == rest {
            Target::None
        } else {
            expected
        };
        assert_eq!(wild.target(&brakes), soon, "{hunger} {thirst} {s:?}");
        let walks = Senses {
            moving: true,
            ..brakes
        };
        let usual = if meal.is_some() && !(water == fresh && thirst < hunger) {
            eat
        } else if water.is_some() {
            drink
        } else {
            Target::None
        };
        assert_eq!(wild.target(&walks), usual, "{hunger} {thirst} {s:?}");
    }
    // La bouchée commencée au-dessous se finit au-dessus : on ne s'endort pas la bouche pleine.
    let mut wild = with(&evening(config(), 100), config(), &[(HUNGER, 499_000)]);
    let s = Senses {
        meal: Some(CARRION),
        ..lie(100)
    };
    play(&mut wild, &s, 5 * TICK_HZ);
    assert!(wild.vitals().reserves()[0] > 5_500 && !wild.camping());
    assert!(wild.target(&s) == eat && wild.target(&Senses { acting: false, ..s }) == rest);
    // La dernière bouchée avalée la touche tenue, on ne s'endort pas : il faut un appui neuf.
    play(&mut wild, &lie(100), 60);
    assert!(!wild.camping() && wild.target(&lie(100)) == Target::None);
    play(&mut wild, &up(100), 1);
    play(&mut wild, &lie(100), 1);
    assert!(wild.camping());
}

/// Règle 1 : couché, on le reste, poussé ou affamé, tant qu'on tient l'action au sol et au sec.
#[test]
fn once_down_one_stays_down() {
    let hungry = [(HUNGER, 200_000), (THIRST, 200_000)];
    type Change = fn(&mut Senses);
    let cases: [(bool, Change); 11] = [
        (false, |s| s.moving = true),
        (true, |s| s.speed = 2_000),
        (true, |s| s.running = true),
        (true, |s| s.meal = Some(CARRION)),
        (true, |s| s.water = Some(Water::Fresh)),
        (true, |s| s.raining = true),
        (true, |s| s.depth = 150),
        (false, |s| s.depth = 151),
        (false, |s| s.airborne = true),
        (false, |s| s.swimming = true),
        (false, |s| s.acting = false),
    ];
    for (rank, (stays, change)) in cases.into_iter().enumerate() {
        let mut wild = with(&evening(config(), 100), config(), &hungry);
        play(&mut wild, &lie(100), 20);
        assert!(wild.camping());
        let mut s = lie(100);
        change(&mut s);
        for _ in 0..16 {
            wild.step(&s);
            assert_eq!(wild.camping(), stays, "{rank}");
        }
    }
    // Le manche lâché, on se recouche : c'est toujours le même appui.
    let mut wild = evening(config(), 100);
    play(&mut wild, &lie(100), 20);
    let walks = Senses {
        moving: true,
        ..lie(100)
    };
    play(&mut wild, &walks, 20);
    assert!(!wild.camping() && !wild.resting() && wild.target(&walks) == Target::None);
    play(&mut wild, &lie(100), 1);
    assert!(wild.camping());
    // Au gîte, le manche ne change rien.
    let den = Senses {
        player: HOME,
        ..walks
    };
    play(&mut wild, &den, 1);
    assert!(wild.resting() && wild.sheltered());
}

/// Règle 1 : pris pour se coucher, l'appui ne fait que cela. Réveillé affamé, assoiffé, un repas et de l'eau
/// sous la bouche, on n'y touche pas tant qu'on n'a pas relâché ; et l'on se recouche dès que c'est permis.
#[test]
fn a_press_made_to_lie_down_does_nothing_else() {
    for water in [Water::Fresh, Water::Foul, Water::Salt] {
        let needs = [(HUNGER, 400_000), (THIRST, 400_000)];
        let mut wild = with(&evening(config(), 100), config(), &needs);
        play(&mut wild, &lie(100), 20);
        let near = Senses {
            meal: Some(CARRION),
            water: Some(water),
            ..lie(100)
        };
        let threat = Senses {
            threatened: true,
            ..near
        };
        assert_eq!(play(&mut wild, &threat, 10), [BY_BEAST]);
        let up = Senses {
            acting: false,
            ..near
        };
        for _ in 1..10 * TICK_HZ {
            wild.step(&near);
            assert_eq!(wild.target(&near), Target::None);
            // Lâchée, l'action dirait ce que ferait un appui neuf.
            assert!(matches!(wild.target(&up), Target::Eat | Target::Drink));
        }
        wild.step(&near);
        assert!(wild.camping() && wild.target(&near) == Target::Rest);
        // Emporté par l'eau, pas une gorgée non plus.
        let swims = Senses {
            swimming: true,
            depth: 2_000,
            ..near
        };
        assert!(play(&mut wild, &swims, 30).is_empty());
        assert!(!wild.camping() && wild.target(&swims) == Target::None);
    }
}

/// Règle 1, l'inverse : l'appui qui a servi à autre chose ne couche plus jamais dehors.
#[test]
fn a_press_that_served_never_lies_down() {
    type Change = fn(&mut Senses);
    let starts: [(&str, Change); 3] = [
        ("un repas", |s| s.meal = Some(CARRION)),
        ("une gorgée", |s| s.water = Some(Water::Fresh)),
        ("au gîte", |s| s.player = HOME),
    ];
    for (name, change) in starts {
        let needs = [(HUNGER, 450_000), (THIRST, 450_000)];
        let mut wild = with(&evening(config(), 100), config(), &needs);
        wild.force_clock(NIGHT);
        let mut s = lie(100);
        change(&mut s);
        play(&mut wild, &s, 5);
        for _ in 0..90 {
            wild.step(&lie(100));
            assert!(!wild.camping() && !wild.resting(), "{name}");
            assert!(wild.target(&lie(100)) == Target::None, "{name}");
        }
        assert_eq!(wild.target(&up(100)), Target::Rest, "{name}");
        play(&mut wild, &up(100), 1);
        play(&mut wild, &lie(100), 1);
        assert!(wild.camping(), "{name}");
    }
}

/// Règle 1 : tant qu'il n'a pas servi, l'appui attend. Pris trop tôt, il couche dès que c'est permis.
#[test]
fn a_press_taken_too_soon_lies_down_as_soon_as_it_may() {
    type Change = fn(&mut Senses);
    let starts: [(&str, Change); 7] = [
        ("en marche", |s| s.speed = 1_000),
        ("le manche poussé", |s| s.moving = true),
        ("dans l'eau", |s| s.depth = SOAKING),
        ("à la nage", |s| s.swimming = true),
        ("en l'air", |s| s.airborne = true),
        ("devant une menace", |s| s.threatened = true),
        ("en courant au bord d'un lac", |s| {
            (s.speed, s.running, s.water) = (5_000, true, Some(Water::Fresh));
        }),
    ];
    for (name, change) in starts {
        let needs = [(HUNGER, 450_000), (THIRST, 450_000)];
        let mut wild = with(&evening(config(), 100), config(), &needs);
        wild.force_clock(NIGHT);
        let mut s = lie(100);
        change(&mut s);
        play(&mut wild, &s, 5);
        assert!(!wild.camping(), "{name}");
        play(&mut wild, &lie(100), 1);
        assert!(wild.camping(), "{name}");
    }
    // Avant l'heure, pour rien : au pas même du crépuscule.
    let mut wild = evening(config(), 100);
    wild.force_clock(DUSK - 10);
    play(&mut wild, &lie(100), 9);
    assert!(!wild.camping() && wild.clock() == DUSK - 1);
    play(&mut wild, &lie(100), 1);
    assert!(wild.camping());
    // Tenu en marchant, il mange la plante où l'on arrive ; et, servi, il ne couche plus.
    let mut wild = evening(config(), 100);
    wild.force_clock(DUSK - 10 * TICK_HZ);
    let walks = Senses {
        speed: 1_000,
        moving: true,
        ..lie(100)
    };
    play(&mut wild, &walks, 30);
    let near = Senses {
        meal: Some(Meal { kind: 0, ..CARRION }),
        ..lie(100)
    };
    assert_eq!(wild.target(&near), Target::Eat);
    assert!(play(&mut wild, &near, 5 * TICK_HZ).contains(&WildEvent::Ate { kind: 0 }));
    wild.force_clock(NIGHT);
    play(&mut wild, &lie(100), 60);
    assert!(!wild.camping());
}

/// Règle 1 : l'appui pris en courant, en freinant ou devant une bête n'est pas volé par ce qu'on a à portée.
/// Rassasié, on se couche une fois arrêté et la bête partie ; sous 50 %, on mange ou on boit.
#[test]
fn what_one_passes_by_does_not_steal_the_press() {
    let berries = Some(Meal { kind: 0, ..CARRION });
    let (fresh, salt) = (Some(Water::Fresh), Some(Water::Salt));
    for (meal, water) in [
        (berries, None),
        (None, fresh),
        (None, salt),
        (berries, fresh),
    ] {
        for (pushes, threatened) in [(0, false), (1, false), (20, false), (5, true)] {
            let played = |need: i64| {
                let needs = [(HUNGER, need), (THIRST, need)];
                let mut wild = with(&evening(config(), 100), config(), &needs);
                wild.force_clock(NIGHT);
                let held = Senses {
                    meal,
                    water,
                    threatened,
                    ..lie(100)
                };
                // Le manche poussé, puis lâché : le corps ralentit encore quelques pas, l'action tenue.
                let pushed = Senses {
                    speed: 1_000,
                    moving: true,
                    ..held
                };
                play(&mut wild, &pushed, pushes);
                let mut told = Vec::new();
                for speed in [1_400, 1_000, 600, 400] {
                    told.extend(play(&mut wild, &Senses { speed, ..held }, 2));
                }
                // Une bête menace encore un peu, le corps arrêté.
                told.extend(play(&mut wild, &held, if threatened { 10 } else { 0 }));
                let stands = Senses {
                    threatened: false,
                    ..held
                };
                told.extend(play(&mut wild, &stands, 30));
                (wild.camping(), told)
            };
            let name = format!("{meal:?} {water:?} {pushes} {threatened}");
            let (camps, told) = played(900_000);
            assert!(camps, "{name}");
            if !threatened && pushes == 0 {
                assert!(!told.contains(&WildEvent::Salted), "{name}");
            }
            if water != salt {
                assert!(!played(450_000).0, "{name}");
            }
        }
    }
}

/// Règles 1 et 5 : réveillé, on s'écarte, puis on rappuie avant la fin de l'alerte, ou devant la bête encore. La
/// touche tenue attend, puis couche ; mais qui mange ne se couche pas.
#[test]
fn a_press_taken_back_during_the_alarm_waits_then_lies_down() {
    let threat = Senses {
        threatened: true,
        ..lie(100)
    };
    let flees = Senses {
        acting: false,
        ..threat
    };
    let woken = |hunger: i64| {
        let mut wild = with(&evening(config(), 100), config(), &[(HUNGER, hunger)]);
        play(&mut wild, &lie(100), 20);
        assert_eq!(play(&mut wild, &threat, 1), [BY_BEAST]);
        play(&mut wild, &flees, 5);
        wild
    };
    // Pas devant la bête l'action reprise, puis pas de calme avant de la reprendre.
    for (facing, calm) in [(0, TICK_HZ), (0, 9 * TICK_HZ), (30, 0)] {
        let mut wild = woken(900_000);
        play(&mut wild, &threat, facing);
        play(&mut wild, &up(100), calm);
        for _ in 1..10 * TICK_HZ - calm {
            wild.step(&lie(100));
            assert!(!wild.camping() && wild.target(&lie(100)) == Target::None);
        }
        wild.step(&lie(100));
        assert!(wild.camping() && wild.resting(), "{facing} {calm}");
    }
    // Affamé, une plante à portée : le même appui la mange, et ne couche pas ensuite.
    let mut wild = woken(450_000);
    play(&mut wild, &up(100), TICK_HZ);
    let near = Senses {
        meal: Some(Meal { kind: 0, ..CARRION }),
        ..lie(100)
    };
    assert!(play(&mut wild, &near, 5 * TICK_HZ).contains(&WildEvent::Ate { kind: 0 }));
    for _ in 0..10 * TICK_HZ {
        wild.step(&lie(100));
        assert!(!wild.camping());
    }
    // Rappuyé en marche, dans l'eau ou en l'air, cinq pas : on se couche à l'heure, comme les autres.
    type Change = fn(&mut Senses);
    let elsewhere: [(&str, Change); 5] = [
        ("en marche", |s| s.speed = 1_000),
        ("le manche poussé", |s| s.moving = true),
        ("dans l'eau", |s| s.depth = SOAKING),
        ("à la nage", |s| s.swimming = true),
        ("en l'air", |s| s.airborne = true),
    ];
    for (name, change) in elsewhere {
        let mut wild = woken(900_000);
        let mut s = lie(100);
        change(&mut s);
        play(&mut wild, &s, 5);
        for _ in 1..10 * TICK_HZ - 5 {
            wild.step(&lie(100));
            assert!(!wild.camping(), "{name}");
        }
        wild.step(&lie(100));
        assert!(wild.camping(), "{name}");
    }
}

/// Règles 1 et 5 : une petite soif ou une plante à portée ne détourne pas l'appui repris pendant l'attente. On se
/// recouche à l'heure, et l'aube donne la chaleur d'une nuit sans rien autour.
#[test]
fn a_small_want_does_not_steal_the_press_of_the_sleeper() {
    let berries = Some(Meal { kind: 0, ..CARRION });
    let (fresh, salt) = (Some(Water::Fresh), Some(Water::Salt));
    let night = |cold, meal, water| {
        let needs = [(HUNGER, 800_000), (THIRST, 800_000)];
        let mut wild = with(&evening(config(), 100), config(), &needs);
        let held = Senses {
            meal,
            water,
            ..lie(cold)
        };
        let up = Senses {
            acting: false,
            ..held
        };
        let threat = Senses {
            threatened: true,
            ..held
        };
        play(&mut wild, &held, 100 * TICK_HZ);
        assert!(wild.camping());
        assert!(play(&mut wild, &threat, 1).contains(&BY_BEAST));
        // Devant la bête comme après elle, l'action ne propose ni repas ni eau.
        assert_eq!(
            wild.target(&Senses {
                acting: false,
                ..threat
            }),
            Target::None
        );
        play(&mut wild, &up, TICK_HZ);
        assert_eq!(wild.target(&up), Target::None);
        play(&mut wild, &held, 9 * TICK_HZ - 1);
        assert!(!wild.camping());
        wild.step(&held);
        assert!(wild.camping());
        while wild.clock() < DAWN - 1 && wild.death().is_none() {
            wild.step(&held);
        }
        let told = wild.drain_events();
        assert!(!told.iter().any(|e| matches!(
            e,
            WildEvent::Ate { .. } | WildEvent::Drank | WildEvent::Salted
        )));
        (wild.camping(), wild.vitals().reserves()[2])
    };
    for cold in [70, 100, 150] {
        let bare = night(cold, None, None);
        assert!(bare.0 && bare.1 > 0);
        for (meal, water) in [
            (None, fresh),
            (None, salt),
            (berries, None),
            (berries, fresh),
        ] {
            assert_eq!(night(cold, meal, water), bare, "{cold} {meal:?} {water:?}");
        }
    }

    // Menacé sans avoir été réveillé, rien n'a changé : on mange et on boit sous ses yeux.
    for (meal, water, usual) in [
        (berries, None, Target::Eat),
        (None, fresh, Target::Drink),
        (None, salt, Target::Drink),
    ] {
        let mut wild = with(&evening(config(), 100), config(), &[(THIRST, 800_000)]);
        play(&mut wild, &up(100), 30);
        let s = Senses {
            threatened: true,
            meal,
            water,
            ..lie(100)
        };
        assert_eq!(wild.target(&Senses { acting: false, ..s }), usual);
        play(&mut wild, &s, 30);
        assert_eq!(wild.target(&s), usual);
    }
}

/// L'aube met fin à la halte, menace ou non, et le soir suivant n'en sait rien. L'appui, lui, lui survit : la
/// touche encore tenue ne se met pas à manger.
#[test]
fn the_dawn_ends_the_camp_even_under_a_threat() {
    let dawn = [WildEvent::Dawn { day: 2 }, WildEvent::Unmarked];
    let hungry = [(HUNGER, 400_000)];
    let near = Senses {
        meal: Some(CARRION),
        ..lie(100)
    };
    let threat = Senses {
        threatened: true,
        ..near
    };
    for before in [0, 1] {
        let mut wild = with(&evening(config(), 100), config(), &hungry);
        play(&mut wild, &lie(100), 20);
        assert!(wild.camping());
        wild.force_clock(DAWN - 1 - before);
        // Un pas avant l'aube, la menace réveille ; au pas de l'aube, il n'y a plus de dormeur à réveiller.
        let roused: &[WildEvent] = if before == 1 { &[BY_BEAST] } else { &[] };
        assert_eq!(play(&mut wild, &threat, before), roused);
        assert_eq!(play(&mut wild, &threat, 1), dawn);
        assert!(!wild.camping() && !wild.resting());
        assert!(play(&mut wild, &near, 60).is_empty() && wild.target(&near) == Target::None);
        let up = Senses {
            acting: false,
            ..near
        };
        play(&mut wild, &up, 1);
        assert_eq!(wild.target(&near), Target::Eat);
        // Le soir même, rien à attendre de la menace de l'aube.
        wild.force_clock(DUSK);
        play(&mut wild, &up, 1);
        play(&mut wild, &lie(100), 1);
        assert!(wild.camping());
    }
    // Rappuyé après l'alerte, l'appui n'a pas eu le temps de recoucher : il ne mange pas non plus.
    let mut wild = with(&evening(config(), 100), config(), &hungry);
    play(&mut wild, &lie(100), 20);
    wild.force_clock(DAWN - 60);
    play(&mut wild, &threat, 1);
    play(&mut wild, &up(100), 10);
    let told = play(&mut wild, &lie(100), 49);
    assert!(told == dawn && !wild.camping());
    assert!(play(&mut wild, &near, 60).is_empty() && wild.target(&near) == Target::None);
    play(&mut wild, &up(100), 1);
    assert_eq!(wild.target(&near), Target::Eat);
    // Qui a marché jusqu'à l'aube, la touche tenue, mange la plante où il arrive.
    let mut wild = with(&evening(config(), 100), config(), &hungry);
    wild.force_clock(DAWN - 10);
    let walks = Senses {
        speed: 1_000,
        ..lie(100)
    };
    play(&mut wild, &walks, 20);
    assert_eq!(wild.target(&near), Target::Eat);
    play(&mut wild, &near, 1);
    assert_eq!(wild.target(&near), Target::Eat);
}

/// Du gîte à la halte, la même nuit : il faut un appui neuf, et le froid reprend au pas où l'on sort.
#[test]
fn one_may_leave_the_den_and_camp_the_same_night() {
    let mut wild = evening(config(), 100);
    let den = Senses {
        player: HOME,
        ..lie(100)
    };
    play(&mut wild, &den, 70 * TICK_HZ);
    assert!(wild.resting() && wild.sheltered() && !wild.camping());
    assert_eq!(wild.vitals().reserves()[2], FULL);
    play(&mut wild, &lie(100), 30);
    assert!(!wild.camping() && !wild.resting() && !wild.sheltered());
    play(&mut wild, &up(100), 1);
    play(&mut wild, &lie(100), 30);
    assert!(wild.camping() && wild.resting() && !wild.sheltered());
    assert!(wild.vitals().reserves()[2] < FULL);
    // L'aube la trouve dehors : ni nuit au gîte, ni gîte neuf.
    wild.force_clock(DAWN - 1);
    let told = play(&mut wild, &lie(100), 1);
    assert_eq!(told, [WildEvent::Dawn { day: 2 }, WildEvent::Unmarked]);
    assert_eq!(wild.den(), HOME);
}

/// Deux vies dans un pays, une au gîte et une à la halte : la nuit va vite tant que les deux dorment, et
/// chacune garde son froid, son réveil et son aube.
#[test]
fn a_den_and_a_camp_share_one_night() {
    let Solo {
        mut country,
        life: mut inside,
    } = evening(config(), 50);
    let mut outside = evening(config(), 100).life;
    let den = Senses {
        player: HOME,
        ..lie(100)
    };
    let (camp, threat) = (
        lie(100),
        Senses {
            threatened: true,
            ..lie(100)
        },
    );
    for _ in 0..30 * TICK_HZ {
        tick(
            &mut country,
            &mut [(&mut inside, &den), (&mut outside, &camp)],
        );
        assert!(leaps([&inside, &outside]));
    }
    assert!(!inside.camping() && outside.camping());
    assert!(inside.vitals().reserves()[2] > 5_000);
    assert!(outside.vitals().reserves()[2] < FULL);
    inside.drain_events();
    outside.drain_events();
    tick(
        &mut country,
        &mut [(&mut inside, &den), (&mut outside, &threat)],
    );
    assert_eq!(outside.drain_events(), [BY_BEAST]);
    assert!(inside.drain_events().is_empty() && inside.resting());
    assert!(!outside.resting() && !leaps([&inside, &outside]));
    while country.clock().day() == 1 {
        tick(
            &mut country,
            &mut [(&mut inside, &den), (&mut outside, &camp)],
        );
    }
    let woke = |life: &mut Wild| life.drain_events().contains(&WildEvent::Woke);
    assert!(woke(&mut inside) && !woke(&mut outside));
    assert!(inside.death().is_none() && outside.death().is_none());
}

/// La première mort offerte pendant une halte : de froid, on reste couché ; d'une bête, on est réveillé.
#[test]
fn the_first_death_is_spared_in_a_camp_too() {
    let merciful = WildConfig {
        mercy: true,
        ..config()
    };
    let mut wild = evening(merciful.clone(), 20);
    let mut told = Vec::new();
    for _ in 1..NIGHT_LONG {
        told.extend(play(&mut wild, &lie(300), 1));
        assert!(wild.camping());
    }
    told.retain(|e| !matches!(e, WildEvent::Dusk | WildEvent::Night));
    let cause = Cause::Cold;
    assert_eq!(told, [BY_COLD, WildEvent::Spared { cause, by: None }]);
    assert!(wild.death().is_none() && !wild.vitals().mercy());

    let mut wild = evening(merciful, 100);
    let blow = Blow { species: 3, gap: 1 };
    wild.strike(blow);
    play(&mut wild, &up(100), 3 * TICK_HZ);
    play(&mut wild, &lie(100), 20);
    assert!(wild.camping() && wild.vitals().wounded());
    wild.strike(blow);
    let (cause, by) = (Cause::Beast, Some(3));
    let told = play(&mut wild, &lie(100), 1);
    assert_eq!(told, [WildEvent::Spared { cause, by }, BY_BEAST]);
    assert!(wild.death().is_none() && !wild.camping());
}

/// Règle 2 : le corps vit un pas sur huit, le froid et le séchage à chaque pas ; et le gîte seul soigne.
#[test]
fn hunger_slows_down_and_neither_cold_nor_drying_does() {
    let start = evening(config(), 100);
    let after = |s: &Senses, ticks| {
        let mut wild = start.clone();
        play(&mut wild, &up(100), 2);
        let before = wild.vitals().reserves();
        play(&mut wild, s, ticks);
        let now = wild.vitals().reserves();
        [0, 1, 2].map(|k| before[k] - now[k])
    };
    let (camp, awake) = (after(&lie(100), 4_800), after(&up(100), 4_800 / 8));
    for need in [0, 1] {
        assert!(
            (camp[need] - awake[need]).abs() <= 2,
            "{camp:?} {awake:?}, besoin {need}"
        );
        assert!(camp[need] > 100);
    }
    // Trempé, on est sec trente secondes plus tard, pas deux cent quarante.
    let mut wild = start.clone();
    let wet = Senses {
        depth: SOAKING,
        ..up(100)
    };
    play(&mut wild, &wet, 1);
    play(&mut wild, &lie(100), 30 * TICK_HZ - 1);
    assert!(wild.camping() && wild.vitals().soaked());
    play(&mut wild, &lie(100), 1);
    assert!(wild.camping() && !wild.vitals().soaked());
    // La pluie ne trempe pas un corps couché ; debout, si.
    let rain = |s: Senses| Senses { raining: true, ..s };
    play(&mut wild, &rain(lie(100)), 30);
    assert!(wild.camping() && !wild.vitals().soaked());
    play(&mut wild, &rain(up(100)), 1);
    assert!(wild.vitals().soaked());

    // Cent secondes de sommeil guérissent au gîte, pas à la halte.
    let ill = with(&start, config(), &[(SICK, 1)]);
    let sick_after = |s: &Senses| {
        let mut wild = ill.clone();
        play(&mut wild, s, 110 * TICK_HZ);
        assert!(wild.resting());
        wild.vitals().sick()
    };
    let den = Senses {
        player: HOME,
        ..lie(100)
    };
    assert!(sick_after(&lie(100)) && !sick_after(&den));
}

/// Règle 3 : le froid réveille sous 15 %, une fois ; qui ne fait rien meurt, et sa mort est dite.
#[test]
fn the_cold_wakes_once_before_it_kills() {
    let mut wild = evening(config(), 50);
    let s = lie(150);
    let mut told = Vec::new();
    while !told.contains(&BY_COLD) {
        assert!(wild.vitals().reserves()[2] >= 1_500);
        told = play(&mut wild, &s, 1);
        assert!(wild.death().is_none());
    }
    assert!((1_490..1_500).contains(&wild.vitals().reserves()[2]));
    // Éveillé, en boule : la nuit reprend son allure dix secondes, et la chaleur ne part pas plus vite.
    assert!(wild.camping() && told.len() == 1);
    let before = wild.vitals().reserves()[2];
    for _ in 1..10 * TICK_HZ {
        assert!(!wild.resting() && !leaps([&wild.life]));
        wild.step(&s);
    }
    wild.step(&s);
    assert!(wild.camping() && wild.resting());
    assert!((446..=450).contains(&(before - wild.vitals().reserves()[2])));
    // Qui ne fait rien meurt, et rien ne réveille plus.
    let cause = Cause::Cold;
    let told = play(&mut wild.clone(), &s, 30 * TICK_HZ);
    assert_eq!(told, [WildEvent::Died { cause, by: None }]);
    // Sous un couvert, il tient plus longtemps.
    let under = Senses { cover: true, ..s };
    assert!(play(&mut wild, &under, 30 * TICK_HZ).is_empty());

    // Le soir d'après, il réveille de nouveau.
    let mut wild = evening(config(), 15);
    wild.force_clock(NIGHT);
    assert!(play(&mut wild, &lie(300), TICK_HZ).contains(&BY_COLD));
    let den = Senses { player: HOME, ..s };
    play(&mut wild, &den, DAWN);
    wild.force_clock(NIGHT);
    play(&mut wild, &up(300), 28 * TICK_HZ);
    assert!(play(&mut wild, &lie(300), 5 * TICK_HZ).contains(&BY_COLD));
}

/// Règle 4 : ni abri, ni silence de plus qu'un corps tapi, et les coups portent.
#[test]
fn a_camp_is_no_shelter() {
    let mut wild = evening(config(), 100);
    play(&mut wild, &lie(100), 9);
    let pushed = Senses {
        running: true,
        speed: 6_000,
        ..lie(100)
    };
    let crawl = Senses {
        crouching: true,
        ..up(100)
    };
    assert_eq!(wild.noise(&pushed), 2_000);
    let prey = wild.prey(&pushed, 600);
    assert!(!prey.sheltered && prey.crouched());
    let quiet = prey.noise_mm;
    play(&mut wild, &up(100), 1);
    assert_eq!(wild.prey(&crawl, 600).noise_mm, quiet);
    assert!(wild.prey(&up(100), 600).noise_mm > quiet);

    // Un coup que rien n'annonçait porte, et l'on ne dort pas dessous.
    play(&mut wild, &lie(100), 9);
    let by = Blow { species: 3, gap: 1 };
    wild.strike(by);
    let told = play(&mut wild, &lie(100), 1);
    assert_eq!(told, [WildEvent::Bitten { by }, BY_BEAST]);
    assert!(wild.vitals().wounded() && !wild.camping());
}

/// Règle 5 : réveillé au pas même de la menace, donc avant tout coup ; dix secondes sans menace avant de se
/// recoucher.
#[test]
fn a_threat_wakes_and_ten_quiet_seconds_let_sleep_again() {
    for sense in [
        |s: &mut Senses| s.threatened = true,
        |s: &mut Senses| {
            s.chased = true;
        },
    ] {
        let mut wild = evening(config(), 100);
        play(&mut wild, &lie(100), 11);
        let calm = lie(100);
        let mut threat = calm;
        sense(&mut threat);
        let by = Blow { species: 3, gap: 1 };
        wild.strike(by);
        let told = play(&mut wild, &threat, 1);
        assert_eq!(told, [BY_BEAST, WildEvent::Bitten { by }]);
        assert!(!wild.resting() && !leaps([&wild.life]));
        assert!(play(&mut wild, &threat, 60).is_empty());
        // Neuf secondes de calme, une alerte : le compte repart.
        play(&mut wild, &calm, 9 * TICK_HZ);
        play(&mut wild, &threat, 1);
        for _ in 1..10 * TICK_HZ {
            wild.step(&calm);
            assert!(!wild.camping() && !wild.camp_offered(&calm, &wild.country));
        }
        wild.step(&calm);
        assert!(wild.camping());
    }
    // Une menace vue debout n'impose pas d'attendre, et l'appui pris devant elle couche dès qu'elle part.
    let mut wild = evening(config(), 100);
    let threat = Senses {
        threatened: true,
        ..lie(100)
    };
    play(&mut wild, &threat, 30);
    assert!(!wild.camping());
    play(&mut wild, &lie(100), 1);
    assert!(wild.camping());
    // Au gîte, les bêtes s'arrêtent dehors : on dort.
    let mut wild = evening(config(), 100);
    let den = Senses {
        player: HOME,
        ..threat
    };
    let told = play(&mut wild, &den, 30);
    assert!(wild.resting() && !told.contains(&BY_BEAST));
}

/// Règle 5 : vingt secondes de froid réduit après l'alerte, qu'on fuie ou non, puis le froid entier.
#[test]
fn an_alarm_costs_warmth_and_not_the_night() {
    let mut wild = evening(config(), 100);
    wild.force_clock(NIGHT);
    play(&mut wild, &lie(150), 10);
    let flees = Senses {
        speed: 5_000,
        running: true,
        chased: true,
        ..up(150)
    };
    let mut lost = Vec::new();
    for _ in 0..21 {
        let before = wild.vitals().reserves()[2];
        play(&mut wild, &flees, TICK_HZ);
        lost.push(before - wild.vitals().reserves()[2]);
    }
    // 90 % puis 150 % d'un centième de la réserve par seconde.
    assert!(lost[..20].iter().all(|l| (88..=91).contains(l)), "{lost:?}");
    assert!((148..=151).contains(&lost[20]), "{lost:?}");
    // En pays doux sous la pluie, la boule perdrait plus que debout : on garde le moindre.
    let drizzle = |chased| {
        let mut wild = evening(config(), 100);
        wild.force_clock(NIGHT);
        if chased {
            play(&mut wild, &lie(25), 1);
        }
        let s = Senses {
            raining: true,
            chased,
            ..up(25)
        };
        play(&mut wild, &s, 300);
        wild.vitals().reserves()[2]
    };
    assert!((drizzle(true) - drizzle(false)).abs() <= 1);
}

/// Règle 6 : ni gîte où se relever, ni « premier gîte » ; un jour sans morsure s'y gagne.
#[test]
fn a_camp_is_no_den() {
    let mut wild = evening(config(), 100);
    let told = play(&mut wild, &lie(70), NIGHT_LONG + 1);
    let dawn = WildEvent::Dawn { day: 2 };
    let expected = [WildEvent::Dusk, WildEvent::Night, dawn, WildEvent::Unmarked];
    assert_eq!(told, expected);
    assert!(wild.den() == HOME && !wild.resting());
    // Une nuit presque entière dehors ne compte pas pour celle du gîte.
    let mut wild = evening(config(), 100);
    play(&mut wild, &lie(70), 100 * TICK_HZ);
    let den = Senses {
        player: HOME,
        ..lie(70)
    };
    wild.force_clock(DAWN - 50 * TICK_HZ);
    let told = play(&mut wild, &den, 51 * TICK_HZ);
    assert!(told.contains(&dawn) && !told.contains(&WildEvent::Woke));
    // Mort à la halte, on se relève au gîte.
    let mut wild = evening(config(), 30);
    play(&mut wild, &lie(300), NIGHT_LONG - 10);
    assert!(wild.death().is_some() && wild.retry() == Some(HOME));
}

/// Règle 7 : la chaleur annoncée est celle de l'aube, si le temps ne change pas.
#[test]
fn the_outlook_is_the_warmth_of_the_dawn() {
    let mut deaths = 0;
    for (late, cold, cover, raining, soaked, heat) in [
        (0, 100, false, false, false, 100),
        (0, 150, false, false, false, 100),
        (0, 150, true, true, false, 100),
        (30, 70, false, true, false, 100),
        (45, 150, false, false, true, 90),
        (60, 100, false, false, false, 100),
        (100, 100, false, true, true, 80),
        (0, 300, false, true, false, 40),
        (150, 110, true, false, false, 100),
    ] {
        let here = |acting| Senses {
            acting,
            cover,
            raining,
            ..up(cold)
        };
        let mut wild = evening(config(), heat);
        wild.force_clock(DUSK + late * TICK_HZ);
        if soaked {
            let wet = Senses {
                depth: SOAKING,
                ..here(false)
            };
            play(&mut wild, &wet, 1);
        }
        // La pluie trempe qui attend debout : on lit la prévision avant tout pas.
        let told = (wild.outlook(&here(true), &wild.country)).expect("the camp is offered");
        while wild.clock() < DAWN - 1 && wild.death().is_none() {
            wild.step(&here(true));
        }
        let case = format!("{late} s, {cold} %, {cover} {raining} {soaked} {heat} : {told:?}");
        if wild.death().is_some() {
            deaths += 1;
            assert!(told.grade() == Grade::Deadly, "{case}");
        } else {
            let heat = wild.vitals().reserves()[2];
            assert!((heat - told.heat).abs() <= FULL / 100, "{case}, {heat}");
        }
    }
    assert!((1..6).contains(&deaths), "{deaths}");
}

/// Une première mort offerte n'adoucit pas la prévision.
#[test]
fn mercy_is_no_warmth() {
    let merciful = WildConfig {
        mercy: true,
        ..config()
    };
    let mut wild = evening(merciful, 50);
    wild.force_clock(DUSK);
    let told = wild.outlook(&up(150), &wild.country).expect("offered");
    assert_eq!((told.heat, told.grade()), (0, Grade::Deadly));
}

/// Règle 7 : trois crans, et la première cause qui vaut. Une prévision sert une seconde, pas plus.
#[test]
fn the_danger_is_told_with_its_first_cause() {
    let grade = |heat| {
        let why = Why::Nothing;
        Outlook { heat, why }.grade()
    };
    assert_eq!(
        [0, 1, 2_499, 2_500].map(grade),
        [Grade::Deadly, Grade::Harsh, Grade::Harsh, Grade::Quiet]
    );

    let look = |heat, late, soaked, change: fn(&mut Senses)| {
        let mut wild = evening(config(), heat);
        let mut s = up(100);
        change(&mut s);
        if soaked {
            wild.force_clock(DUSK + late - 1);
            let wet = Senses {
                depth: SOAKING,
                ..s
            };
            play(&mut wild, &wet, 1);
        }
        wild.force_clock(DUSK + late);
        let told = wild.outlook(&s, &wild.country).expect("offered");
        (told.grade(), told.why)
    };
    let all: fn(&mut Senses) = |s| (s.raining, s.cold) = (true, 150);
    let rain: fn(&mut Senses) = |s| s.raining = true;
    let harsh: fn(&mut Senses) = |s| s.cold = 150;
    let under: fn(&mut Senses) = |s| (s.raining, s.cold, s.cover) = (true, 150, true);
    let (quiet, rough, deadly) = (Grade::Quiet, Grade::Harsh, Grade::Deadly);
    assert_eq!(look(100, 0, false, |_| {}), (quiet, Why::Nothing));
    assert_eq!(look(100, 0, true, |_| {}), (quiet, Why::Nothing));
    assert_eq!(look(59, 60 * TICK_HZ, true, all), (deadly, Why::Soaked));
    assert_eq!(look(59, 0, false, all), (deadly, Why::Numb));
    assert_eq!(look(60, 0, false, all), (deadly, Why::Rain));
    assert_eq!(look(100, 0, false, rain), (rough, Why::Rain));
    assert_eq!(look(100, 0, false, harsh), (rough, Why::ColdPlace));
    // Sous un couvert, ni la pluie ni le pays n'y sont pour rien.
    assert_eq!(look(100, 0, false, under), (quiet, Why::Nothing));
    // Dans les dix premières secondes, on n'est pas en retard : c'est qu'on avait déjà froid.
    let prompt = 10 * TICK_HZ;
    for late in [0, 1, prompt] {
        assert_eq!(look(70, late, false, under), (rough, Why::Numb), "{late}");
    }
    assert_eq!(look(70, prompt + 1, false, under), (rough, Why::Late));
    assert_eq!(look(59, prompt + 1, false, under).1, Why::Numb);

    // L'averse s'arrête : l'écran l'apprend dans la seconde, pas au pas même.
    let mut wild = evening(config(), 100);
    let mut s = up(100);
    wild.step(&s);
    let dry = wild.last_outlook().expect("offered");
    assert_eq!(wild.outlook(&s, &wild.country), Some(dry));
    s.raining = true;
    play(&mut wild, &s, TICK_HZ - 1);
    assert_eq!(wild.last_outlook(), Some(dry));
    play(&mut wild, &s, 1);
    assert_eq!(wild.last_outlook().map(|o| o.grade()), Some(rough));
    // L'invite partie, plus rien ne se dit.
    s.speed = 1_000;
    play(&mut wild, &s, 1);
    assert!(wild.last_outlook().is_none() && wild.outlook(&s, &wild.country).is_none());
}

/// Règle 7 : « froid et à découvert » se dit dès la fin d'après-midi, avant toute prévision.
#[test]
fn a_cold_bare_place_is_told_before_dusk() {
    let see = |clock: u32, cold, cover| {
        let mut wild = Solo::new(config());
        wild.force_clock(clock - 1);
        let s = Senses { cover, ..up(cold) };
        wild.step(&s);
        let told = wild.cold_place(&s, &wild.country);
        assert_eq!(told, wild.last_cold_place());
        (wild.last_cold_place(), wild.last_outlook().is_some())
    };
    assert_eq!(see(LATE - 1, 101, false), (false, false));
    assert_eq!(see(LATE, 101, false), (true, false));
    assert_eq!(see(LATE, 100, false), (false, false));
    assert_eq!(see(LATE, 101, true), (false, false));
    assert_eq!(see(NIGHT, 101, false), (true, true));
    assert_eq!(see(NIGHT, 101, true), (false, true));
    // L'aube passée, plus rien à craindre.
    assert_eq!(see(DAWN, 101, false), (false, false));
}

/// Règle 8 : rien de la halte ne se sauve ; on reprend debout, puis tout recommence pareil.
#[test]
fn one_wakes_up_standing_after_a_reload() {
    let mut wild = evening(config(), 100);
    play(&mut wild, &lie(100), 100);
    let bytes = wild.save();
    let mut back = Solo::load(config(), &bytes).expect("sound save");
    assert!(wild.camping() && !back.camping() && !back.resting());
    assert!(back.home() == Home::Quiet && back.last_outlook().is_none());
    back.step(&lie(100));
    assert!(back.camping() && back.home() == Home::Far);
}

/// Règles 9 et 10, aux bornes : 30 % de détour, au trot, avant la nuit noire.
#[test]
fn home_is_near_as_long_as_one_can_trot_there_before_night() {
    let fast = |trot| WildConfig { trot, ..config() };
    let see = |config: WildConfig, clock: u32, far: i32| {
        let mut wild = Solo::new(config);
        wild.force_clock(clock - 1);
        let s = Senses {
            player: Vec2 {
                x: HOME.x - far,
                ..HOME
            },
            ..up(100)
        };
        wild.step(&s);
        wild.home()
    };
    // 157,5 s de trot à 3 m/s, moins le détour.
    let edge = 363_461;
    assert_eq!(see(fast(3_000), LATE - 1, edge * 9), Home::Quiet);
    assert_eq!(see(fast(3_000), LATE, edge), Home::Near);
    assert_eq!(see(fast(3_000), LATE, edge + 1), Home::Far);
    assert_eq!(see(fast(3_000), LATE, 1_000), Home::Quiet);
    // Sans trot dit, celui du corps (3,5 m/s) ; sans corps, 3 m/s.
    let edge = 424_038;
    assert_eq!(see(config(), LATE, edge), Home::Near);
    assert_eq!(see(config(), LATE, edge + 1), Home::Far);
    let bare = WildConfig {
        body: Body::default(),
        ..config()
    };
    assert_eq!(see(bare.clone(), LATE, 363_461), Home::Near);
    assert_eq!(see(bare, LATE, 363_462), Home::Far);
    // La nuit venue, et la minute d'avant, soixante secondes de trot.
    for clock in [NIGHT - 60 * TICK_HZ, NIGHT, DAWN - 1] {
        assert_eq!(see(fast(10_000), clock, 461_538), Home::Near);
        assert_eq!(see(fast(10_000), clock, 461_539), Home::Far);
    }
    // À moins de 200 m, un corps lent est arrivé, lui aussi.
    assert_eq!(see(fast(500), NIGHT, 199_999), Home::Near);

    // Le gîte le plus proche est celui qui compte, même par l'ouest.
    let mut wild = Solo::new(fast(3_000));
    wild.force_clock(LATE);
    let mut s = up(100);
    s.player.x = HOME.x + WIDTH_MM - 100_000;
    s.player.y = HOME.y;
    wild.step(&s);
    assert_eq!(wild.home(), Home::Near);
    let mut wild = Solo::new(fast(3_000));
    wild.force_clock(LATE);
    wild.step(&up(100));
    assert_eq!(wild.home(), Home::Far);
    let mut wild = Solo::new(fast(3_000));
    wild.force_clock(LATE);
    let den = Some(Vec2 {
        x: AWAY.x + 300_000,
        ..AWAY
    });
    wild.step(&Senses { den, ..up(100) });
    assert_eq!(wild.home(), Home::Near);
    // « Il se fait tard » : de la fin d'après-midi à l'aube.
    for (clock, told) in [
        (0, false),
        (LATE - 1, false),
        (LATE, true),
        (DAWN - 1, true),
    ] {
        wild.force_clock(clock);
        assert_eq!(late(&wild.country), told);
    }
}

/// Règle 10 : « trop loin » tient jusqu'à l'aube, à moins d'arriver ou de mourir, et rien ne danse au bord.
#[test]
fn too_far_holds_until_dawn() {
    let mut wild = Solo::new(config());
    wild.force_clock(NIGHT);
    let at = |far: i32| Senses {
        player: Vec2 {
            x: HOME.x + far,
            ..HOME
        },
        ..up(100)
    };
    let mut see = |far| {
        wild.step(&at(far));
        wild.home()
    };
    assert_eq!(see(250_001), Home::Far);
    assert_eq!(see(200_000), Home::Far);
    assert_eq!(see(199_999), Home::Near);
    // Cinquante mètres d'un bord à l'autre.
    for _ in 0..3 {
        assert_eq!(see(201_000), Home::Near);
        assert_eq!(see(199_000), Home::Near);
    }
    assert_eq!(see(250_000), Home::Near);
    for _ in 0..3 {
        assert_eq!(see(250_001), Home::Far);
        assert_eq!(see(249_000), Home::Far);
    }
    // L'aube efface tout : le soir d'après, la même place est à portée.
    wild.force_clock(DAWN - 1);
    wild.step(&at(300_000));
    assert_eq!(wild.home(), Home::Quiet);
    wild.force_clock(LATE);
    wild.step(&at(300_000));
    assert_eq!(wild.home(), Home::Near);
    // Une mort aussi.
    wild.force_clock(NIGHT);
    wild.step(&at(300_000));
    assert_eq!(wild.home(), Home::Far);
    for _ in 0..2 {
        wild.strike(Blow { species: 1, gap: 1 });
        play(&mut wild, &at(300_000), 2 * TICK_HZ);
    }
    assert_eq!((wild.home(), wild.retry()), (Home::Quiet, Some(HOME)));
    wild.step(&at(300_000));
    assert_eq!(wild.home(), Home::Near);
}

/// Les mêmes sens, rejoués, rendent les mêmes faits et la même vie.
#[test]
fn the_same_senses_tell_the_same_story() {
    let mut roused = [0, 0];
    for seed in 0..12 {
        let tell = || {
            let mut rng = Rng::new(seed);
            let mut wild = evening(config(), 60 + rng.range(0, 40) as i64);
            let mut told = Vec::new();
            for _ in 0..90 {
                let s = Senses {
                    acting: rng.below(5) > 0,
                    threatened: rng.below(12) == 0,
                    moving: rng.below(12) == 0,
                    water: (rng.below(4) == 0).then_some(Water::Fresh),
                    cover: rng.below(3) == 0,
                    raining: rng.below(3) == 0,
                    speed: if rng.below(6) == 0 { 2_000 } else { 0 },
                    depth: if rng.below(9) == 0 { 300 } else { 0 },
                    ..up(rng.range(70, 150))
                };
                told.extend(play(&mut wild, &s, 1 + rng.below(140)));
                told.extend(wild.last_outlook().map(|_| WildEvent::Drank));
            }
            (told, wild)
        };
        let (told, wild) = tell();
        for (count, event) in roused.iter_mut().zip([BY_BEAST, BY_COLD]) {
            *count += told.iter().filter(|e| **e == event).count();
        }
        assert_eq!((told, wild), tell());
    }
    assert!(roused[0] > 9 && roused[1] > 3, "{roused:?}");
}

// ------------------------------------------------------------ le robot

/// Le vrai sol, lu comme le pont le lit : des hauteurs au pas de 0,75 m, droites entre elles.
struct Laid<'a> {
    ground: &'a Ground<WorldMap>,
    kept: BTreeMap<(i64, i64), i32>,
}

impl Terrain for Laid<'_> {
    fn height_mm(&mut self, x: i64, y: i64) -> i32 {
        const CELL: i64 = 750;
        let (i, j) = (x.div_euclid(CELL), y.div_euclid(CELL));
        let (u, v) = (x - i * CELL, y - j * CELL);
        let mut at = |i: i64, j: i64| {
            let height = || self.ground.height_mm(i * CELL, j * CELL);
            i64::from(*self.kept.entry((i, j)).or_insert_with(height))
        };
        let near = at(i, j) * (CELL - u) + at(i + 1, j) * u;
        let far = at(i, j + 1) * (CELL - u) + at(i + 1, j + 1) * u;
        ((near * (CELL - v) + far * v) / (CELL * CELL)) as i32
    }

    fn depth_mm(&mut self, x: i64, y: i64) -> i32 {
        -self.height_mm(x, y)
    }
}

/// Ce que fait le robot quand une bête menace.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum Nerve {
    /// Il reste debout, l'action tenue.
    Stays,
    /// Il court à l'opposé tant qu'on le menace, puis reprend l'action dès qu'elle est proposée.
    Flees,
}

/// La plus lente des quatre lignées que l'on joue (« héritière dalle », 20 kg, dans
/// `docs/systemes/creatures-pose-et-allures.md`) : pas, croisière et sprint en mm/s, et secondes de sprint.
const WALK: i32 = 1_100;
const CRUISE: i32 = 3_600;
const SPRINT: i32 = 5_500;
const SPRINT_FOR: f64 = 70.0;

/// Son souffle, compté comme `Walker::breathe` du pont : au-dessus de la croisière tout l'effort est pris
/// dessus, en dessous ce qui reste de la dépense tenable le refait ; vide, on trotte jusqu'à un cinquième.
struct Lungs {
    breath: f64,
    winded: bool,
}

impl Lungs {
    /// L'allure de ce pas, en mm/s.
    fn run(&mut self, flees: bool) -> i32 {
        let speed = match (flees, self.winded) {
            (false, _) => 0,
            (true, true) => CRUISE,
            (true, false) => SPRINT,
        };
        let spare = if speed > CRUISE { 0 } else { CRUISE };
        let work = f64::from(spare - speed) / f64::from(SPRINT);
        let share = work / (SPRINT_FOR * f64::from(TICK_HZ));
        self.breath = (self.breath + share).clamp(0.0, 1.0);
        self.winded = self.breath <= 0.0 || self.winded && self.breath < 0.2;
        speed
    }
}

#[derive(Debug, Default)]
struct Tally {
    nights: u32,
    beasts: u32,
    cold: u32,
    wounds: u32,
    /// Réveils par une bête, par le froid ; et nuits où une bête au moins a menacé.
    roused: [u32; 2],
    alarmed: u32,
    asleep_hit: u32,
    /// Pas entre un réveil par une bête et le premier coup qui le suit, au plus court.
    soonest: Option<u32>,
    /// Nuits où il a couru jusqu'au bout de son souffle.
    spent: u32,
    /// Somme des chaleurs à l'aube de qui la voit.
    heat: i32,
}

/// Où se passe une nuit : ses bêtes, son sol et son air.
struct Scene<'a, T> {
    herds: Herds,
    fauna: &'a Fauna,
    land: T,
    /// Sème les carrés qui manquent.
    sow: &'a dyn Fn(u32) -> Option<Group>,
    place: Vec2,
    warmth: i32,
    cold: i32,
}

fn all_awake(fauna: &Fauna) -> Herds {
    let mut herds = Herds::new(fauna, 0, Temper::Brisk, Load::default());
    for species in 0..fauna.species.len() {
        let build = Build {
            leg: 0.6,
            sprint: 8.0,
            radius: 0.7,
            mass_g: 20_000,
        };
        herds.embody(species as u32, build);
    }
    herds
}

/// Une nuit dehors, couché dès le crépuscule, au quatrième jour de la vie : les bêtes ne se retiennent plus.
/// `loud` : couché, elles l'entendent comme un corps debout, ce que fait le jeu tant que `HerdSim` ne sait pas
/// qu'on est à la halte.
fn robot_night<T: Terrain>(scene: Scene<T>, nerve: Nerve, loud: bool, tally: &mut Tally) {
    let Scene {
        mut herds,
        fauna,
        mut land,
        sow,
        place,
        warmth,
        cold,
    } = scene;
    let mut body = config();
    (body.body.walk, body.body.cruise) = (WALK, CRUISE);
    let mut wild = Solo::new(body);
    for _ in 0..3 {
        wild.force_clock(DAWN - 1);
        play(&mut wild, &up(100), 1);
    }
    wild.refill();
    wild.force_clock(DUSK - 1);
    assert_eq!(wild.life.day(), 4);
    let mut s = Senses {
        player: place,
        warmth,
        ..up(cold)
    };
    let standing = wild.prey(&s, 600).noise_mm;
    let mut lungs = Lungs {
        breath: 1.0,
        winded: false,
    };
    let (mut now, mut roused_at, mut spent) = (0_u32, None::<u32>, false);
    let mut bodies: Vec<(u32, Vec2, f32, f32)> = Vec::new();
    let mut alarmed = false;
    let dt = 1.0 / TICK_HZ as f32;
    tally.nights += 1;
    while wild.clock() < DAWN - 1 {
        let mut prey = [wild.prey(&s, 600)];
        if loud && wild.camping() {
            prey[0].noise_mm = standing;
        }
        for square in herds.lacking(&prey) {
            herds.lay(square, sow(square));
        }
        for (id, at, heading, speed) in bodies.drain(..) {
            herds.moved(id, at, heading, speed);
        }
        let (mut near, mut chased) = (None, false);
        for beast in herds.step(dt, &prey, &mut land) {
            let speed = beast.pace * 8.0;
            let step = speed * dt * 1_000.0;
            let at = Vec2 {
                x: beast.at.x + (beast.heading.sin() * step) as i32,
                y: beast.at.y + (beast.heading.cos() * step) as i32,
            };
            bodies.push((beast.id, at, beast.heading, speed));
            let presses = matches!(beast.posture, Posture::Charge | Posture::Hunt);
            chased |= presses;
            if presses || beast.posture == Posture::Threaten {
                let gap = apart(beast.at, s.player);
                let far = f64::from(gap.x).hypot(f64::from(gap.y));
                if near.is_none_or(|(least, _)| far < least) {
                    near = Some((far, gap));
                }
            }
            if beast.strikes {
                let species = beast.species;
                let gap = gap_at(fauna.seed, &fauna.species[species as usize], 0);
                wild.strike(Blow { species, gap });
                if let Some(at) = roused_at.take() {
                    let wait = now - at;
                    tally.soonest = Some(tally.soonest.map_or(wait, |least| least.min(wait)));
                }
            }
        }
        // Comme Godot : la posture rendue par ce pas des bêtes est lue au pas de la vie qui suit.
        (s.threatened, s.chased) = (near.is_some(), chased);
        alarmed |= near.is_some();
        let flight = near.filter(|_| nerve == Nerve::Flees);
        let held = s.acting && flight.is_none();
        s.speed = lungs.run(flight.is_some());
        (s.running, s.winded) = (s.speed > CRUISE, lungs.winded);
        spent |= lungs.winded;
        // L'action se prend quand on la propose, et se tient ; fuir la lâche.
        s.acting = false;
        s.acting = held || flight.is_none() && wild.camp_offered(&s, &wild.country);
        if let Some((far, gap)) = flight {
            let step = f64::from(s.speed) / f64::from(TICK_HZ) / far.max(1.0);
            let by = [gap.x, gap.y].map(|v| (f64::from(v) * step) as i32);
            let next = Vec2 {
                x: s.player.x + by[0],
                y: s.player.y + by[1],
            };
            // On ne fuit pas dans l'eau.
            if land.depth_mm(next.x.into(), next.y.into()) < 0 {
                s.player = next;
            }
        }
        let slept = wild.resting();
        let told = play(&mut wild, &s, 1);
        // La morsure dite avant le réveil : il dormait encore.
        let bitten = |e: &WildEvent| matches!(e, WildEvent::Bitten { .. });
        tally.asleep_hit += u32::from(slept && told.first().is_some_and(bitten));
        if told.contains(&BY_BEAST) {
            roused_at = Some(now);
        }
        now += 1;
        for event in told {
            match event {
                WildEvent::Roused { by } => tally.roused[by as usize] += 1,
                WildEvent::Bitten { .. } => tally.wounds += 1,
                WildEvent::Died { cause, .. } => match cause {
                    Cause::Beast => tally.beasts += 1,
                    Cause::Cold => tally.cold += 1,
                    _ => panic!("{cause:?}"),
                },
                _ => {}
            }
        }
        if wild.death().is_some() {
            break;
        }
    }
    tally.alarmed += u32::from(alarmed);
    tally.spent += u32::from(spent);
    if wild.death().is_none() {
        tally.heat += wild.vitals().reserves()[2] / 100;
    }
}

/// Les mêmes nuits, aux mêmes endroits, d'une série à l'autre : on peut les comparer.
fn robot(nights: usize, nerve: Nerve, loud: bool) -> Tally {
    let ground = Ground::world(1);
    let map = ground.map();
    let sites: Vec<_> = (map.birthplaces().into_iter())
        .zip(births(map))
        .map(|((_, near), (_, province))| (ground.landing(near), province))
        .collect();
    let (count, mut rng) = (sites.len(), Rng::new(50));
    let mut tally = Tally::default();
    for night in 0..nights {
        let (home, province) = sites[night % count];
        let fauna = Fauna::draw(1, &provinces(map), province).expect("a birthplace");
        let sowing = Sowing::new(&fauna).around_birth(&ground, home);
        // Loin du gîte, sur la terre ferme.
        let place = (0..500)
            .map(|_| Vec2 {
                x: (home.x + rng.range(-4_000_000, 4_000_000)).rem_euclid(WIDTH_MM),
                y: home.y + rng.range(-3_000_000, 3_000_000),
            })
            .find(|at| {
                apart(*at, home).length() > 1_200_000
                    && ground.height_mm(at.x.into(), at.y.into()) > 2_000
            })
            .expect("dry land");
        let warmth = map.climate_at(place).temperature * 8 - 200;
        let scene = Scene {
            herds: all_awake(&fauna),
            fauna: &fauna,
            land: Laid {
                ground: &ground,
                kept: BTreeMap::new(),
            },
            sow: &|square| sowing.sow(&ground, square),
            place,
            warmth,
            cold: (100 + (120 - warmth) / 4).clamp(70, 150),
        };
        robot_night(scene, nerve, loud, &mut tally);
    }
    let deaths = tally.beasts + tally.cold;
    let seen = (tally.nights - deaths).max(1) as i32;
    println!(
        "{nerve:?}, entendu debout : {loud} ; {deaths} morts et {} nuits alarmées sur {}, chaleur moyenne à \
         l'aube {} % ; {tally:?}",
        tally.alarmed,
        tally.nights,
        tally.heat / seen
    );
    assert!(tally.alarmed > 0 && tally.asleep_hit == 0, "{tally:?}");
    assert!(tally.soonest.is_none_or(|wait| wait >= WARNED), "{tally:?}");
    tally
}

/// L'annonce d'une bête, 1,6 s au moins : entière après le réveil, avant tout coup.
const WARNED: u32 = TICK_HZ * 8 / 5;

struct Flat;

impl Terrain for Flat {
    fn height_mm(&mut self, _: i64, _: i64) -> i32 {
        5_000
    }

    fn depth_mm(&mut self, _: i64, _: i64) -> i32 {
        -5_000
    }
}

/// Une territoriale ou une chasseuse plus forte que nous, de plus en plus près, avec un vrai `Herds` : elle
/// vient, et aucun coup ne surprend un dormeur.
#[test]
fn a_real_beast_wakes_the_sleeper_before_it_strikes() {
    let land = Province {
        land: 60,
        temperature: 45,
        water: 50,
        light: 50,
        altitude: 3,
        biome: 3,
        by_land: [true; 2],
    };
    let mut fauna = Fauna::draw(1, &[land; 32], 9).expect("land everywhere");
    let manners = [
        (Temperament::Territorial, Feeds::Grazer),
        (Temperament::Hunting, Feeds::Hunter),
    ];
    for (species, manner) in fauna.species.iter_mut().zip(manners) {
        (species.temperament, species.diet) = manner;
        (species.start, species.paced) = (1, true);
    }
    let place = Vec2 {
        x: 20_000_000,
        y: 16_000_000,
    };
    let mut tally = Tally::default();
    for species in [0, 1] {
        for far in [3_000, 8_000, 15_000, 30_000] {
            let at = Vec2 {
                y: place.y + far,
                ..place
            };
            let home = squares_around(at, 0)[0].1;
            let group = Group {
                id: home,
                species,
                seed: 77,
                at,
                places: vec![at],
                instead: vec![],
                sheltered: false,
                stays: false,
            };
            for nerve in [Nerve::Stays, Nerve::Flees] {
                let scene = Scene {
                    herds: all_awake(&fauna),
                    fauna: &fauna,
                    land: Flat,
                    sow: &|square| (square == home).then(|| group.clone()),
                    place,
                    warmth: 120,
                    cold: 100,
                };
                robot_night(scene, nerve, false, &mut tally);
            }
        }
    }
    println!("{tally:?}");
    assert!(tally.roused[0] >= 4 && tally.wounds > 0, "{tally:?}");
    assert_eq!(tally.asleep_hit, 0, "{tally:?}");
    // Réveillé, on a toute l'annonce pour partir.
    let soonest = tally.soonest.expect("a blow after a waking");
    assert!(soonest >= WARNED, "{tally:?}");
}

// Cent nuits par série, une série par essai pour qu'aucune ne soit longue :
// `bash scripts/rust.sh test --release -p core_sim --test night hundred_hushed_nights_staying -- --ignored --nocapture`.

#[test]
#[ignore = "cent nuits"]
fn hundred_hushed_nights_staying() {
    let tally = robot(100, Nerve::Stays, false);
    assert!(tally.beasts + tally.cold <= 10, "{tally:?}");
}

#[test]
#[ignore = "cent nuits"]
fn hundred_hushed_nights_fleeing() {
    let tally = robot(100, Nerve::Flees, false);
    assert_eq!(tally.beasts + tally.cold, 0, "{tally:?}");
}

/// Ce que coûte le bruit que le jeu prête aujourd'hui à un corps couché. Le défaut est connu (spec 050,
/// « Fichiers et agents ») : on lit le compte, on ne le borne pas.
#[test]
#[ignore = "cent nuits"]
fn hundred_loud_nights_staying() {
    robot(100, Nerve::Stays, true);
}

#[test]
#[ignore = "cent nuits"]
fn hundred_loud_nights_fleeing() {
    robot(100, Nerve::Flees, true);
}
