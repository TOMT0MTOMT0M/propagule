//! Vivre dans le monde ouvert (spec 026, règles 1, 2, 8 à 15 et 17), sans carte.

mod solo;

use core_sim::country::Country;
use core_sim::fauna::{Diet as Feeds, Fauna, Province, Temperament};
use core_sim::herds::{self, squares_around, Group, Herds, Load, Posture, Terrain, SIDE_MM};
use core_sim::planet::{DEPTH_MM, WIDTH_MM};
use core_sim::shore::{self, Shore, ShoreConfig, Target, Temper};
use core_sim::vitals::{Body, Cause, Source, DAWN, DUSK, FULL, NIGHT, WOUND};
use core_sim::wild::{
    Blow, Meal, Senses, Water, Wild, WildConfig, WildEvent, BRINE, LIMP, PAST_POLE, STAGGER,
    WILD_VERSION,
};
use core_sim::{Rng, Vec2, TICK_HZ};
use creature_core::{Diet, Senses as BodySenses};
use solo::Solo;

const HOME: Vec2 = Vec2 { x: 1_000, y: 0 };
const AWAY: Vec2 = Vec2 {
    x: 400_000,
    y: 90_000,
};
const OTHER: Vec2 = Vec2 {
    x: 800_000,
    y: 5_000,
};
const RESPITE: u32 = 30 * TICK_HZ;
const BERRIES: Meal = Meal {
    kind: 0,
    food: 900,
    water: 500,
    plant: None,
};

fn config() -> WildConfig {
    WildConfig {
        home: HOME,
        body: Body {
            walk: 800,
            cruise: 3_500,
            safe_fall: 2_000,
            ..Body::default()
        },
        ..WildConfig::default()
    }
}

fn eats(diet: Diet) -> WildConfig {
    let mut config = config();
    config.body.senses = Some(BodySenses {
        bite_pm: 24,
        diet: Some(diet),
        ..BodySenses::default()
    });
    config
}

fn at(player: Vec2) -> Senses {
    Senses {
        player,
        warmth: 150,
        cold: 100,
        ..Senses::default()
    }
}

/// Joue tant de pas et rend ce qui est arrivé.
fn play(wild: &mut Solo, s: &Senses, ticks: u32) -> Vec<WildEvent> {
    (0..ticks).for_each(|_| wild.step(s));
    wild.drain_events()
}

fn hit(wild: &mut Solo, s: &Senses, gap: i32) -> Vec<WildEvent> {
    wild.strike(Blow { species: 7, gap });
    play(wild, s, 1)
}

/// Deux coups, l'un dès que l'autre laisse la place.
fn kill(wild: &mut Solo, s: &Senses, gap: i32) -> Vec<WildEvent> {
    hit(wild, s, gap);
    play(wild, s, STAGGER);
    hit(wild, s, gap)
}

/// Règle 1 : une seule règle. Le même corps, sans rien autour, a les mêmes besoins des deux côtés.
#[test]
fn the_body_needs_the_same_here_and_on_the_shore() {
    // La première mort rattrapée des deux côtés : sans manger, on ne verrait pas la nuit.
    let mut wild = Solo::new(WildConfig {
        mercy: true,
        ..config()
    });
    let mut shore = Shore::new(ShoreConfig {
        mercy: true,
        den: HOME,
        lair: Vec2 {
            x: -9_000_000,
            y: 0,
        },
        cold: 100,
        day: 1,
        walk: 800,
        cruise: 3_500,
        safe_fall: 2_000,
        ..ShoreConfig::default()
    });
    for tick in 0..DAWN - 1 {
        let turn = tick % 900;
        let mut s = at(AWAY);
        s.speed = [6_000, 900, 3_000, 0][(turn / 225) as usize];
        s.depth = if turn > 800 { 400 } else { 0 };
        s.fall = if turn == 100 { 2_500 } else { 0 };
        s.water = (turn > 700).then_some(Water::Fresh);
        (s.acting, s.crouching) = (turn > 850, tick > DUSK);
        wild.step(&s);
        shore.step(&shore::Senses {
            player: s.player,
            speed: s.speed,
            depth: s.depth,
            fall: s.fall,
            at_water: s.water.is_some(),
            acting: s.acting,
            crouching: s.crouching,
            warmth: s.warmth,
            hunter: Vec2 {
                x: -9_000_000,
                y: 0,
            },
            ..shore::Senses::default()
        });
        assert_eq!(wild.vitals().reserves(), shore.reserves(), "{tick}");
        assert_eq!(wild.vitals().wounded(), shore.wounded(), "{tick}");
        assert_eq!(wild.death().map(|d| d.0), shore.outcome().flatten());
    }
    assert!(!wild.vitals().mercy() && wild.vitals().reserves()[2] < FULL);
}

/// Règle 2 : dix minutes en tout, puis le jour d'après, sans rien arrêter.
#[test]
fn the_clock_goes_round_and_counts_the_days() {
    let mut wild = Solo::new(config());
    let mut told = Vec::new();
    for tick in 1..=3 * DAWN {
        // Au gîte, sans dormir ; de l'eau et des baies le jour.
        let mut s = at(if wild.clock() < DUSK { AWAY } else { HOME });
        s.acting = wild.clock() < DUSK;
        (s.meal, s.water) = (Some(BERRIES), Some(Water::Fresh));
        if tick % 60 < 30 {
            s.meal = None;
        }
        for event in play(&mut wild, &s, 1) {
            if matches!(
                event,
                WildEvent::Dusk | WildEvent::Night | WildEvent::Dawn { .. }
            ) {
                told.push((tick, event));
            }
        }
        assert!(wild.clock() < DAWN && wild.death().is_none());
    }
    let expected: Vec<_> = (0..3)
        .flat_map(|n| {
            [
                (n * DAWN + DUSK, WildEvent::Dusk),
                (n * DAWN + NIGHT, WildEvent::Night),
                ((n + 1) * DAWN, WildEvent::Dawn { day: n + 2 }),
            ]
        })
        .collect();
    assert_eq!(told, expected);
    assert_eq!((wild.day(), wild.clock()), (4, 0));
}

#[test]
fn sleeping_in_the_den_lasts_the_night_and_starts_a_new_day() {
    let mut wild = Solo::new(config());
    let bed = Senses {
        acting: true,
        ..at(HOME)
    };
    play(&mut wild, &bed, 60);
    assert!(wild.sheltered() && !wild.resting() && wild.clock() == 60);
    wild.force_clock(DUSK);
    let told = play(&mut wild, &bed, DAWN - DUSK + TICK_HZ);
    assert!(told.contains(&WildEvent::Night) && told.contains(&WildEvent::Dawn { day: 2 }));
    assert!(wild.day() == 2 && !wild.resting() && wild.clock() < 3 * TICK_HZ);
    // Dehors, la même action ne fait rien passer.
    wild.force_clock(DUSK);
    let awake = Senses {
        acting: true,
        ..at(AWAY)
    };
    play(&mut wild, &awake, 28 * TICK_HZ);
    assert_eq!((wild.day(), wild.clock()), (2, DUSK + 28 * TICK_HZ));
}

/// Règle 9.
#[test]
fn a_first_blow_wounds_and_a_second_before_it_closes_kills() {
    let s = at(AWAY);
    let by = Blow { species: 7, gap: 1 };
    let mut wild = Solo::new(config());
    assert_eq!(hit(&mut wild, &s, 1), [WildEvent::Bitten { by }]);
    assert!(wild.vitals().wounded() && !wild.limping());
    let mut healed = wild.clone();
    let (cause, by) = (Cause::Beast, Some(7));
    play(&mut wild, &s, WOUND / 2);
    assert_eq!(hit(&mut wild, &s, 1), [WildEvent::Died { cause, by }]);
    assert_eq!(wild.death(), Some((Cause::Beast, Some(7))));
    play(&mut healed, &s, WOUND);
    hit(&mut healed, &s, 1);
    assert!(healed.death().is_none() && healed.vitals().wounded());
}

#[test]
fn a_much_stronger_beast_also_lames_for_twenty_seconds() {
    let s = at(AWAY);
    let (mut lamed, mut wounded) = (Solo::new(config()), Solo::new(config()));
    hit(&mut lamed, &s, 2);
    hit(&mut wounded, &s, 1);
    assert!(lamed.limping() && lamed.pace() < wounded.pace());
    play(&mut lamed, &s, LIMP - 1);
    assert!(lamed.limping());
    play(&mut lamed, &s, 1);
    assert!(!lamed.limping() && lamed.vitals().wounded());
}

/// Règle 11, et la règle 24 de la spec 018 ; un coup en l'air ne porte pas non plus.
#[test]
fn no_blow_lands_in_the_den_in_the_air_or_in_water_from_who_avoids_it() {
    let swim = Senses {
        swimming: true,
        depth: 2_000,
        ..at(AWAY)
    };
    let wade = |depth| Senses { depth, ..at(AWAY) };
    // Un petit corps perd pied avant 55 cm.
    let paddle = Senses {
        swimming: true,
        depth: 400,
        ..at(AWAY)
    };
    let jump = Senses {
        airborne: true,
        ..at(AWAY)
    };
    for (s, gap, lands) in [
        (at(AWAY), 0, true),
        (at(HOME), 2, false),
        (jump, 2, false),
        (swim, 1, false),
        (swim, 2, true),
        (wade(300), 1, true),
        (wade(550), 1, true),
        (wade(551), 1, false),
        (wade(551), 2, true),
        (paddle, 1, false),
    ] {
        let mut wild = Solo::new(config());
        hit(&mut wild, &s, gap);
        assert_eq!(wild.vitals().wounded(), lands, "{s:?} {gap}");
    }
}

/// Un bond garde l'eau d'où il part, même au-dessus de la rive ou d'un creux ; un vol n'en a aucune, et
/// refermer ses voiles au-dessus d'un lac n'en rend pas.
#[test]
fn a_leap_keeps_the_water_it_left_and_a_flight_has_none() {
    let stands = |depth| Senses { depth, ..at(AWAY) };
    let leaps = |depth| Senses {
        airborne: true,
        ..stands(depth)
    };
    let flies = |depth| Senses {
        flying: true,
        ..leaps(depth)
    };
    for (what, turns, told) in [
        ("sur place", vec![stands(600), leaps(600)], true),
        (
            "vers la rive",
            vec![stands(600), leaps(300), leaps(0)],
            true,
        ),
        (
            "retombé au sec",
            vec![stands(600), leaps(0), stands(0)],
            false,
        ),
        ("par-dessus une mare", vec![stands(0), leaps(2_000)], false),
        (
            "les pieds dans l'eau",
            vec![stands(300), leaps(0), leaps(900)],
            false,
        ),
        ("en vol", vec![stands(600), flies(2_000)], false),
        (
            "voiles refermées",
            vec![stands(600), flies(2_000), leaps(2_000)],
            false,
        ),
    ] {
        let mut wild = Solo::new(config());
        for s in &turns {
            wild.step(s);
        }
        let last = turns.last().expect("one turn at least");
        assert_eq!(wild.prey(last, 1).in_water, told, "{what}");
        // Et l'on ne mord pas d'un bond là où l'on ne mordait pas debout.
        let bites = !told && !last.flying;
        assert_eq!(wild.may_bite(last), bites, "{what}");
    }
}

/// Règle 9 : deux bêtes au contact blessent un corps intact, lui laissent deux secondes, puis tuent.
#[test]
fn two_beasts_at_once_leave_two_seconds_to_go() {
    let s = at(AWAY);
    let mut wild = Solo::new(config());
    let mut told = Vec::new();
    for tick in 0..=STAGGER {
        for species in [3, 4] {
            wild.strike(Blow { species, gap: 1 });
        }
        told.extend(play(&mut wild, &s, 1).into_iter().map(|e| (tick, e)));
    }
    let by = Blow { species: 3, gap: 1 };
    let (cause, killer) = (Cause::Beast, Some(3));
    let expected = [
        (0, WildEvent::Bitten { by }),
        (STAGGER, WildEvent::Died { cause, by: killer }),
    ];
    assert_eq!((STAGGER, told), (2 * TICK_HZ, expected.to_vec()));
}

#[test]
fn every_blow_between_two_steps_counts() {
    // La première ne va pas dans l'eau ; la seconde, si.
    let swim = Senses {
        swimming: true,
        depth: 2_000,
        ..at(AWAY)
    };
    for gaps in [[2, 1], [1, 2]] {
        let mut wild = Solo::new(config());
        for gap in gaps {
            wild.strike(Blow { species: 3, gap });
        }
        wild.step(&swim);
        assert!(wild.vitals().wounded(), "{gaps:?}");
    }
}

const STAGE: Vec2 = Vec2 {
    x: 20_000_000,
    y: 16_000_000,
};

struct Flat;

impl Terrain for Flat {
    fn height_mm(&mut self, _: i64, _: i64) -> i32 {
        5_000
    }

    fn depth_mm(&mut self, _: i64, _: i64) -> i32 {
        -5_000
    }
}

fn beside(x: i32, y: i32) -> Vec2 {
    Vec2 {
        x: STAGE.x + x * 1_000,
        y: STAGE.y + y * 1_000,
    }
}

/// Un vrai troupeau autour d'une vraie vie : une territoriale au milieu, une chasseuse à trente
/// mètres, toutes deux à +1.
struct Meeting {
    herds: Herds,
    wild: Solo,
    /// Place, cap, vitesse de chaque bête.
    bodies: Vec<(u32, Vec2, f32, f32)>,
    charged: bool,
    hunted: bool,
}

impl Meeting {
    fn new(home: Vec2) -> Self {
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
        let mut herds = Herds::new(&fauna, 0, Temper::Brisk, Load::default());
        let near = [herds::Player {
            at: STAGE,
            ..herds::Player::default()
        }];
        for square in herds.lacking(&near) {
            herds.lay(square, None);
        }
        let squares = squares_around(STAGE, SIDE_MM);
        for (species, place) in [beside(0, 0), beside(0, 30)].into_iter().enumerate() {
            let id = squares[species].1;
            let group = Group {
                id,
                species: species as u32,
                seed: 77,
                at: place,
                places: vec![place],
                instead: vec![],
                sheltered: false,
                stays: false,
            };
            herds.lay(id, Some(group));
            let build = herds::Build {
                leg: 0.6,
                sprint: 8.0,
                radius: 0.7,
                mass_g: 20_000,
            };
            herds.embody(species as u32, build);
        }
        Self {
            herds,
            wild: Solo::new(WildConfig { home, ..config() }),
            bodies: Vec::new(),
            charged: false,
            hunted: false,
        }
    }

    /// Un pas des deux, comme le pont le fera. Rend si une bête pressait, et ce qui est arrivé.
    fn tick(&mut self, s: &Senses) -> (bool, Vec<WildEvent>) {
        for (id, at, heading, speed) in &self.bodies {
            self.herds.moved(*id, *at, *heading, *speed);
        }
        let prey = self.wild.prey(s, 700);
        let dt = 1.0 / TICK_HZ as f32;
        self.bodies.clear();
        let (mut charges, mut hunts) = (false, false);
        for beast in self.herds.step(dt, &[prey], &mut Flat) {
            let speed = beast.pace * 8.0;
            let step = speed * dt * 1_000.0;
            let at = Vec2 {
                x: beast.at.x + (beast.heading.sin() * step) as i32,
                y: beast.at.y + (beast.heading.cos() * step) as i32,
            };
            self.bodies.push((beast.id, at, beast.heading, speed));
            charges |= beast.posture == Posture::Charge;
            hunts |= beast.posture == Posture::Hunt;
            if beast.strikes {
                let species = beast.species;
                self.wild.strike(Blow { species, gap: 1 });
            }
        }
        self.charged |= charges;
        self.hunted |= hunts;
        self.wild.step(s);
        (charges || hunts, self.wild.drain_events())
    }

    /// Reste là jusqu'à la mort ; rend quand il a été blessé, puis tué.
    fn stand_until_death(&mut self, s: &Senses) -> [u32; 2] {
        let mut wounded = None;
        for tick in 0..180 * TICK_HZ {
            for event in self.tick(s).1 {
                match event {
                    WildEvent::Bitten { .. } => wounded = Some(tick),
                    WildEvent::Died { cause, by } => {
                        assert!(cause == Cause::Beast && by.is_some_and(|by| by < 2));
                        return [wounded.expect("a wound first"), tick];
                    }
                    _ => {}
                }
            }
        }
        panic!("still alive, wounded at {wounded:?}");
    }
}

/// Règles 9 à 13 avec un vrai `Herds` : blessé, tué, relevé, trente secondes tranquille, puis le
/// danger revient ; au gîte, à quatre mètres de la territoriale, personne ne touche.
#[test]
fn two_strong_beasts_and_a_life_play_together() {
    let home = beside(4, 0);
    let outside = at(beside(-4, 0));
    let mut met = Meeting::new(home);
    let [wounded, killed] = met.stand_until_death(&outside);
    assert!(killed - wounded >= STAGGER);
    assert!(met.charged && met.hunted, "{} {}", met.charged, met.hunted);

    assert_eq!(met.wild.retry(), Some(home));
    for tick in 1..RESPITE {
        let (pressed, told) = met.tick(&outside);
        assert!(!pressed && told.is_empty(), "{tick} {told:?}");
        assert_eq!(met.bodies.len(), 2);
    }
    let [wounded, killed] = met.stand_until_death(&outside);
    println!("après le répit : blessé en {wounded} pas, tué en {killed}");

    met.wild.retry().unwrap();
    for tick in 0..RESPITE + 90 * TICK_HZ {
        let (pressed, _) = met.tick(&at(home));
        assert!(!pressed && !met.wild.vitals().wounded(), "{tick}");
    }
    assert!(met.wild.sheltered() && met.wild.respite() == 0);
}

#[test]
fn the_beasts_are_told_what_they_can_perceive() {
    let mut wild = Solo::new(WildConfig {
        temper: Temper::Calm,
        ..config()
    });
    let run = Senses {
        speed: 6_000,
        ..at(AWAY)
    };
    let crawl = Senses {
        crouching: true,
        speed: 500,
        depth: 900,
        ..at(AWAY)
    };
    let (loud, hushed) = (wild.prey(&run, 640), wild.prey(&crawl, 640));
    assert_eq!((loud.day, wild.day()), (1, 1));
    // Vingt-cinq mètres et deux mètres, 80 % en allure Calme.
    assert_eq!((loud.noise_mm, hushed.noise_mm), (20_000, 1_600));
    assert!(loud.radius_mm == 640 && loud.at == AWAY && !loud.in_water && hushed.in_water);
    assert!(!loud.night && !loud.wounded && !loud.sheltered && wild.prey(&at(HOME), 1).sheltered);
    // À 55 cm, il a pied ; au-delà, ou dès qu'il nage, il est à l'abri : la même limite qu'un coup.
    for (depth, swimming, told) in [(550, false, false), (551, false, true), (400, true, true)] {
        let s = Senses {
            depth,
            swimming,
            ..at(AWAY)
        };
        let prey = wild.prey(&s, 1);
        assert_eq!((prey.in_water, prey.water_mm), (told, depth), "{swimming}");
    }
    wild.force_clock(NIGHT);
    hit(&mut wild, &run, 0);
    let dark = wild.prey(&run, 640);
    assert!(dark.night && dark.wounded);
}

/// Règle 6 : ce que le corps mange vient de lui, à son rythme ; l'appelant ne donne qu'une valeur.
#[test]
fn a_meal_at_hand_feeds_who_can_digest_it() {
    let carrion = Meal {
        kind: 4,
        food: 1_300,
        water: 0,
        plant: None,
    };
    let fed = |config: WildConfig, meal| {
        let mut wild = Solo::new(config);
        let s = Senses {
            meal: Some(meal),
            acting: true,
            ..at(AWAY)
        };
        let target = wild.target(&s);
        let before = wild.vitals().reserves()[0];
        let told = play(&mut wild, &s, TICK_HZ);
        let ate = told.contains(&WildEvent::Ate { kind: meal.kind });
        assert_eq!(ate, target == Target::Eat);
        (ate, wild.vitals().reserves()[0] - before)
    };
    let (grazer, omnivore) = (eats(Diet::Grazer), eats(Diet::Omnivore));
    assert!(fed(grazer.clone(), BERRIES).1 > fed(omnivore.clone(), BERRIES).1);
    assert!(fed(omnivore, carrion).1 > 1_000);
    assert!(!fed(grazer, carrion).0 && !fed(config(), carrion).0);
    // Rien à portée, pas même le geste.
    let mut idle = Solo::new(config());
    let s = Senses {
        acting: true,
        ..at(AWAY)
    };
    assert_eq!(idle.target(&s), Target::None);
    assert!(play(&mut idle, &s, 90).is_empty());
}

/// Règle 8.
#[test]
fn the_sea_makes_thirsty_for_a_minute_and_says_so_once() {
    let sip = |water| Senses {
        water: Some(water),
        acting: true,
        ..at(AWAY)
    };
    let idle = at(AWAY);
    let lost = |wild: &mut Solo, ticks| {
        let before = wild.vitals().reserves()[1];
        play(wild, &idle, ticks);
        before - wild.vitals().reserves()[1]
    };
    let mut wild = Solo::new(config());
    let ordinary = lost(&mut wild.clone(), BRINE);
    let before = wild.vitals().reserves()[1];
    let told = play(&mut wild, &sip(Water::Salt), 30);
    assert_eq!(told, [WildEvent::Salted]);
    assert!(wild.vitals().reserves()[1] < before && wild.salted());
    let salted = lost(&mut wild, BRINE);
    assert!((2 * ordinary - 60..=2 * ordinary).contains(&salted));
    assert!(!wild.salted());
    let after = lost(&mut wild, BRINE);
    assert!((ordinary - 2..=ordinary + 2).contains(&after));
    assert!(play(&mut wild, &sip(Water::Salt), 30).is_empty());
    let told = play(&mut wild, &sip(Water::Fresh), 60);
    assert!(told == [WildEvent::Drank] && wild.vitals().reserves()[1] > before);
}

/// Au gîte : le jour, manger et boire d'abord ; dès le crépuscule, dormir. À l'abri dans les deux cas.
#[test]
fn in_the_den_food_and_water_come_first_by_day_and_sleep_by_night() {
    let bare = Senses {
        acting: true,
        ..at(HOME)
    };
    let drink = Senses {
        water: Some(Water::Fresh),
        ..bare
    };
    let eat = Senses {
        meal: Some(BERRIES),
        ..bare
    };
    let mut wild = Solo::new(config());
    let targets = [bare, drink, eat].map(|s| wild.target(&s));
    assert_eq!(targets, [Target::Rest, Target::Drink, Target::Eat]);
    let told = play(&mut wild, &eat, TICK_HZ);
    assert_eq!(told, [WildEvent::Sheltered, WildEvent::Ate { kind: 0 }]);
    assert!(wild.sheltered() && !wild.resting());
    wild.force_clock(DUSK);
    for s in [bare, drink, eat] {
        assert_eq!(wild.target(&s), Target::Rest);
        assert!(play(&mut wild, &s, 5).is_empty() && wild.resting() && wild.sheltered());
    }
}

/// Dans un lac, ou au milieu d'une vasque profonde, on n'a plus pied : on boit à la surface. Pas sous l'eau, pas en
/// vol, et jamais la mer sans le vouloir.
#[test]
fn a_swimmer_drinks_fresh_water_at_the_surface() {
    let float = Senses {
        water: Some(Water::Fresh),
        swimming: true,
        depth: 400,
        acting: true,
        ..at(AWAY)
    };
    let mut wild = Solo::new(config());
    assert_eq!(wild.target(&float), Target::Drink);
    let before = wild.vitals().reserves()[1];
    let told = play(&mut wild, &float, 60);
    assert!(told.contains(&WildEvent::Drank) && wild.vitals().reserves()[1] > before);
    let (salt, foul) = (Some(Water::Salt), Some(Water::Foul));
    let other = |change: &dyn Fn(&mut Senses)| {
        let mut s = float;
        change(&mut s);
        wild.target(&s)
    };
    assert_eq!(other(&|s| s.water = foul), Target::Drink);
    assert_eq!(other(&|s| s.water = salt), Target::None);
    assert_eq!(other(&|s| s.under = true), Target::None);
    assert_eq!(other(&|s| s.airborne = true), Target::None);
}

/// Désaltéré, on ne se remet pas à boire : sous 95 % à pied, sous 70 % à la nage, où l'eau est toujours à
/// portée. La gorgée tenue, elle, ne s'arrête pas là. L'état dit le besoin suivant.
#[test]
fn one_drinks_again_only_once_thirsty() {
    for (swimming, most) in [(false, 9_500), (true, 7_000)] {
        let near = Senses {
            water: Some(Water::Fresh),
            swimming,
            depth: if swimming { 400 } else { 0 },
            ..at(AWAY)
        };
        let held = Senses {
            acting: true,
            ..near
        };
        let mut wild = Solo::new(config());
        assert!(wild.needs_water());
        while wild.vitals().reserves()[1] < 9_900 {
            assert_eq!(wild.target(&held), Target::Drink);
            play(&mut wild, &held, 1);
        }
        assert_eq!(wild.target(&held), Target::Drink);
        assert!(!wild.needs_water());
        play(&mut wild, &near, 1);
        // Lâchée puis reprise : la réserve descend jusqu'au seuil avant que « Boire » revienne.
        for s in [near, held] {
            assert_eq!(wild.target(&s), Target::None);
        }
        while wild.target(&near) == Target::None {
            assert!(wild.vitals().reserves()[1] >= most && wild.death().is_none());
            play(&mut wild, &near, 1);
        }
        let thirst = wild.vitals().reserves()[1];
        assert!((most - 50..most).contains(&thirst), "{thirst}");
        // Un repas à portée ne se perd pas pour une eau dont on n'a pas soif.
        wild.refill();
        let both = Senses {
            meal: Some(BERRIES),
            swimming: false,
            ..near
        };
        assert_eq!(wild.target(&both), Target::Eat);
    }
}

/// Un repas et de l'eau douce à portée : le besoin le plus bas, à égalité manger ; l'action tenue finit
/// ce qu'elle a commencé, sans aller de l'un à l'autre à chaque pas.
#[test]
fn between_food_and_water_the_lowest_need_comes_first() {
    let both = Senses {
        water: Some(Water::Fresh),
        meal: Some(BERRIES),
        ..at(AWAY)
    };
    let sip = Senses {
        water: Some(Water::Fresh),
        acting: true,
        ..at(AWAY)
    };
    let dry = Meal {
        water: 0,
        ..BERRIES
    };
    let bite = Senses {
        meal: Some(dry),
        acting: true,
        ..at(AWAY)
    };
    let mut wild = Solo::new(config());
    // Désaltérée, elle a surtout faim ; repue, surtout soif.
    play(&mut wild, &sip, 20 * TICK_HZ);
    let [hunger, thirst, _] = wild.vitals().reserves();
    assert!(hunger < thirst);
    assert_eq!(wild.target(&both), Target::Eat);
    // Qu'elle ait de nouveau assez soif pour boire.
    play(&mut wild, &at(AWAY), 40 * TICK_HZ);
    let salt = Some(Water::Salt);
    while wild.vitals().reserves()[0] <= wild.vitals().reserves()[1] + 100 {
        play(&mut wild, &bite, 1);
    }
    play(&mut wild, &at(AWAY), 1);
    assert_eq!(wild.target(&both), Target::Drink);
    assert_eq!(
        wild.target(&Senses {
            water: salt,
            ..both
        }),
        Target::Eat
    );
    // La mer : bue faute de mieux, plus proposée dès qu'on connaît de l'eau douce.
    let shore = Senses {
        water: salt,
        ..at(AWAY)
    };
    assert_eq!(wild.target(&shore), Target::Drink);
    let known = Senses {
        spring: true,
        ..shore
    };
    assert_eq!(wild.target(&known), Target::None);
    // Tenue une minute : elle change d'avis deux fois au plus.
    let held = Senses {
        acting: true,
        ..both
    };
    let (mut changes, mut last) = (0, Target::Drink);
    for _ in 0..60 * TICK_HZ {
        play(&mut wild, &held, 1);
        let now = wild.target(&held);
        changes += u32::from(now != last);
        last = now;
    }
    assert!(changes <= 2, "{changes}");
}

#[test]
fn foul_water_sickens_from_the_second_day_on() {
    let sip = Senses {
        water: Some(Water::Foul),
        acting: true,
        ..at(AWAY)
    };
    let mut wild = Solo::new(config());
    let told = play(&mut wild, &sip, 90);
    assert!(told.contains(&WildEvent::Foul) && !wild.vitals().sick());
    wild.force_clock(DAWN - 1);
    // Le temps d'avoir soif de nouveau.
    play(&mut wild, &at(AWAY), 30 * TICK_HZ);
    let from = Source::Water;
    assert!(play(&mut wild, &sip, 90).contains(&WildEvent::Sickened { from }));
}

/// Règles 12 et 13.
#[test]
fn one_wakes_in_the_last_den_slept_in_not_the_last_one_seen() {
    let mut wild = Solo::new(config());
    let visit = Senses {
        den: Some(OTHER),
        ..at(OTHER)
    };
    let crash = Senses {
        fall: 9_000,
        ..at(AWAY)
    };
    let slept = Senses {
        acting: true,
        ..visit
    };
    // L'aube y passe, sans qu'on y ait dormi.
    wild.force_clock(DAWN - 30);
    let told = play(&mut wild, &visit, 60);
    let dawn = WildEvent::Dawn { day: 2 };
    assert_eq!(told, [WildEvent::Sheltered, dawn, WildEvent::Unmarked]);
    assert_eq!(wild.retry(), None);
    play(&mut wild, &crash, 1);
    assert_eq!(wild.retry(), Some(HOME));

    wild.force_clock(NIGHT);
    let told = play(&mut wild, &slept, DAWN - NIGHT);
    assert!(told.contains(&WildEvent::Settled) && wild.den() == OTHER);
    // On le reconnaît ensuite sans que l'appelant le redise, un tour du monde plus loin compris.
    let round = Vec2 {
        x: OTHER.x + WIDTH_MM,
        ..OTHER
    };
    assert_eq!(wild.target(&at(round)), Target::Rest);

    // Plus tard, en pleine nuit, à sec.
    wild.force_clock(NIGHT + 100);
    let day = wild.day();
    while wild.death().is_none() {
        wild.step(&at(AWAY));
    }
    // Aucune bête ne s'acharne sur un mort.
    assert!(wild.prey(&at(AWAY), 500).sheltered);
    assert_eq!(wild.retry(), Some(OTHER));
    assert_eq!((wild.place(), wild.day()), (Some(OTHER), day));
    assert!(wild.clock() < DUSK && wild.death().is_none());
    let [hunger, thirst, heat] = wild.vitals().reserves();
    assert!(hunger >= FULL / 2 && thirst >= FULL / 2 && heat == FULL);
}

/// Règle 10 : trente secondes où rien ne frappe, puis le monde reprend.
#[test]
fn a_retry_gives_thirty_seconds_without_a_blow() {
    let s = at(AWAY);
    let mut wild = Solo::new(config());
    kill(&mut wild, &s, 2);
    wild.retry().unwrap();
    assert!(!wild.limping() && wild.respite() == RESPITE);
    for _ in 1..RESPITE {
        assert!(hit(&mut wild, &s, 2).is_empty());
    }
    let by = Blow { species: 7, gap: 2 };
    assert_eq!(hit(&mut wild, &s, 2), [WildEvent::Bitten { by }]);
}

/// Les trois allures : trente secondes de plus en Calme, gardées par la sauvegarde.
#[test]
fn a_calm_life_gets_a_longer_respite() {
    for (temper, seconds) in [(Temper::Calm, 60), (Temper::Brisk, 30), (Temper::Harsh, 30)] {
        let told = WildConfig { temper, ..config() };
        let mut wild = Solo::new(told.clone());
        kill(&mut wild, &at(AWAY), 2);
        wild.retry().unwrap();
        assert_eq!(wild.respite(), seconds * TICK_HZ, "{temper:?}");
        let mut back = Solo::load(told, &wild.save()).unwrap();
        assert_eq!(back.respite(), wild.respite(), "{temper:?}");
        back.resettle();
        assert_eq!(back.respite(), seconds * TICK_HZ, "{temper:?}");
    }
}

/// Les trois allures : le bruit porte à 80, 100 et 125 %.
#[test]
fn the_pace_of_the_game_sets_how_far_we_are_heard() {
    let run = Senses {
        speed: 6_000,
        ..at(AWAY)
    };
    let heard = [Temper::Calm, Temper::Brisk, Temper::Harsh].map(|temper| {
        let wild = Solo::new(WildConfig { temper, ..config() });
        wild.prey(&run, 640).noise_mm
    });
    assert_eq!(heard, [20_000, 25_000, 31_250]);
}

/// Les trois allures : une plante rend un cinquième de bouchées de plus en Calme, de moins en Rude, et
/// chacune toujours le même nombre. En Vive, `bites_per_plant()`, sans exception.
#[test]
fn a_plant_feeds_a_fifth_more_or_less() {
    for (temper, least, most, awaited) in [
        (Temper::Calm, 3, 4, 36_000),
        (Temper::Brisk, 3, 3, 30_000),
        (Temper::Harsh, 2, 3, 24_000),
    ] {
        let wild = Solo::new(WildConfig { temper, ..config() });
        let bites: Vec<u8> = (0..10_000).map(|plant| wild.bites_left(plant)).collect();
        assert!(
            bites.iter().all(|b| (least..=most).contains(b)),
            "{temper:?}"
        );
        let total: i32 = bites.iter().map(|b| i32::from(*b)).sum();
        assert!(
            (total - awaited).abs() <= awaited / 100,
            "{temper:?} : {total}"
        );
    }
}

#[test]
fn the_first_death_is_caught_once_and_gives_the_same_respite() {
    let s = at(AWAY);
    let mut wild = Solo::new(WildConfig {
        mercy: true,
        ..config()
    });
    let (cause, by) = (Cause::Beast, Some(7));
    assert_eq!(kill(&mut wild, &s, 2), [WildEvent::Spared { cause, by }]);
    assert!(wild.death().is_none() && !wild.vitals().mercy() && !wild.limping());
    assert_eq!(wild.respite(), RESPITE);
    play(&mut wild, &s, RESPITE);
    assert_eq!(kill(&mut wild, &s, 2), [WildEvent::Died { cause, by }]);
}

/// Règle 14 : une cause, dite une fois ; l'espèce, seulement quand une bête a tué.
#[test]
fn no_death_goes_without_its_cause() {
    let away = at(AWAY);
    let ways: [(Cause, u32, Senses); 7] = [
        (
            Cause::Drowned,
            0,
            Senses {
                swimming: true,
                winded: true,
                depth: 2_000,
                ..away
            },
        ),
        (
            Cause::Fall,
            0,
            Senses {
                fall: 9_000,
                ..away
            },
        ),
        (Cause::Cold, NIGHT, away),
        (Cause::Thirst, 0, away),
        (
            Cause::Hunger,
            0,
            Senses {
                water: Some(Water::Fresh),
                acting: true,
                ..away
            },
        ),
        (
            Cause::Sick,
            0,
            Senses {
                water: Some(Water::Foul),
                acting: true,
                ..away
            },
        ),
        (
            Cause::Heat,
            0,
            Senses {
                warmth: 450,
                sun: 1_000,
                ..away
            },
        ),
    ];
    for (cause, clock, s) in ways {
        let mut wild = Solo::new(config());
        // Le soleil n'accable qu'à partir du troisième jour, l'eau croupie qu'au deuxième.
        let days = match cause {
            Cause::Heat => 2,
            Cause::Sick => 1,
            _ => 0,
        };
        for _ in 0..days {
            wild.force_clock(DAWN - 1);
            play(&mut wild, &at(HOME), 1);
        }
        wild.force_clock(clock);
        let mut told = Vec::new();
        for _ in 0..3 * DAWN {
            if wild.death().is_none() {
                // Le froid ne doit pas devancer la faim : le jour recommence.
                if clock == 0 {
                    wild.force_clock(0);
                }
                told.extend(play(&mut wild, &s, 1));
            }
        }
        assert_eq!(wild.death(), Some((cause, None)));
        told.extend(play(&mut wild, &s, 60));
        let died = |e: &&WildEvent| matches!(e, WildEvent::Died { .. });
        let died: Vec<_> = told.iter().filter(died).collect();
        assert_eq!(died, [&WildEvent::Died { cause, by: None }]);
    }
}

/// Règle 15 : tapi au sec sous un couvert, on passe la nuit de justesse ; debout, ou mouillé, non.
#[test]
fn a_night_outside_can_be_survived_under_cover_at_a_price() {
    let night = |crouching, cover, depth, raining, cold| {
        let mut wild = Solo::new(config());
        wild.force_clock(DUSK - 1);
        let s = Senses {
            crouching,
            cover,
            depth,
            raining,
            cold,
            ..at(AWAY)
        };
        let (mut coldest, mut lasted) = (FULL, 0);
        while wild.day() == 1 && wild.death().is_none() {
            wild.step(&s);
            coldest = coldest.min(wild.vitals().reserves()[2]);
            lasted += 1;
        }
        (wild.death().map(|d| d.0), coldest, lasted)
    };
    // Au plus froid des lieux comme ailleurs, même s'il pleut autour.
    let mild = night(true, true, 0, true, 100);
    assert!(mild.0.is_none() && mild.1 < FULL / 4, "{mild:?}");
    assert_eq!(night(true, true, 0, true, 300), mild);
    // Debout, à découvert ou les pattes dans l'eau, rien n'est plafonné.
    for (crouching, cover, depth) in [(false, true, 0), (true, false, 0), (true, true, 200)] {
        let [mild, harsh] = [100, 300].map(|cold| night(crouching, cover, depth, false, cold));
        assert_eq!(harsh.0, Some(Cause::Cold), "{crouching} {cover} {depth}");
        // Au froid ordinaire, seul un corps tapi au sec, même à découvert, tient la nuit.
        let kept = crouching && depth == 0;
        assert_eq!(mild.0.is_none(), kept, "{crouching} {cover} {depth}");
        assert!(harsh.2 < mild.2 * 3 / 4, "{mild:?} {harsh:?}");
    }
    // Trempé par la pluie, tapi ne suffit pas, même au froid ordinaire.
    assert_eq!(night(true, false, 0, true, 100).0, Some(Cause::Cold));
}

/// Un pas d'une vie quelconque, tirée au hasard.
fn anything(rng: &mut Rng) -> Senses {
    let places = [HOME, AWAY, OTHER];
    let mut s = at(places[rng.below(3) as usize]);
    s.speed = rng.range(0, 6_000);
    s.crouching = rng.below(3) == 0;
    s.swimming = rng.below(6) == 0;
    s.winded = rng.below(2) == 0;
    s.depth = if s.swimming { 2_000 } else { rng.range(0, 400) };
    s.acting = rng.below(3) > 0;
    s.fall = if rng.below(12) == 0 { 2_500 } else { 0 };
    s.warmth = rng.range(50, 450);
    s.sun = rng.range(0, 1_000);
    s.den = (s.player == OTHER).then_some(OTHER);
    s.meal = (rng.below(2) == 0).then_some(Meal {
        kind: rng.below(6) as u8,
        ..BERRIES
    });
    s.water = [
        None,
        Some(Water::Fresh),
        Some(Water::Foul),
        Some(Water::Salt),
    ][rng.below(4) as usize];
    s
}

/// Règle 17 : relue, une vie est la même et continue pareil, morte comprise. Seuls le sommeil, une fuite et
/// une nage en cours ne se gardent pas : qui dormait se lève d'abord, et ces comptes repartent de zéro.
#[test]
fn a_saved_life_comes_back_whole() {
    let (mut dead, mut lame, mut salted, mut ill) = (0, 0, 0, 0);
    for life in 0..12 {
        let config = WildConfig {
            mercy: life % 2 == 0,
            ..eats(Diet::Omnivore)
        };
        let mut rng = Rng::new(life);
        let mut wild = Solo::new(config.clone());
        assert_eq!(Solo::load(config.clone(), &wild.save()).unwrap(), wild);
        for step in 0..400 {
            let s = anything(&mut rng);
            if rng.below(12) == 0 {
                let gap = rng.range(-2, 2);
                wild.strike(Blow { species: 9, gap });
            }
            if step % 40 == 0 {
                wild.force_clock(DAWN - 60);
            }
            play(&mut wild, &s, 1 + rng.below(150));
            if wild.resting() {
                let up = Senses { acting: false, ..s };
                play(&mut wild, &up, 1);
            }
            wild.forget_unsaved();
            let mut back = Solo::load(config.clone(), &wild.save()).expect("sound save");
            assert_eq!(back, wild);
            dead += u32::from(wild.death().is_some());
            lame += u32::from(wild.limping());
            salted += u32::from(wild.salted());
            ill += u32::from(wild.vitals().sick());
            assert_eq!(back.retry(), wild.retry());
            assert_eq!(play(&mut back, &s, 30), play(&mut wild, &s, 30));
            assert_eq!(back, wild);
        }
        assert!(wild.day() > 2);
    }
    assert!(
        dead > 10 && lame > 10 && salted > 10 && ill > 10,
        "{dead} {lame} {salted} {ill}"
    );
}

/// Sur une autre planète, une vie garde tout sauf ce qui tient au lieu, soit ces champs de sa
/// sauvegarde : 3 à 9 (place, gîte, à l'abri, au repos, répit), 14 (l'espèce qui a tué), 22, 24, 25,
/// 31 et 32 (chaleur, mouillé, noyade, soleil), et les plantes vidées du pays. Morte, elle reprend à la
/// naissance.
#[test]
fn on_a_new_planet_a_life_keeps_its_days_and_needs_but_nothing_of_the_old_ground() {
    let kept = |wild: &Solo| -> Vec<[i64; 2]> {
        let words = words(&wild.life.save());
        let (pairs, _) = words[1..].as_chunks::<2>();
        let stays = |pair: &&[i64; 2]| !matches!(pair[0], 3..=9 | 14 | 22 | 24 | 25 | 31 | 32);
        pairs.iter().filter(stays).copied().collect()
    };
    let (mut dead, mut moved, mut inside, mut emptied) = (0, 0, 0, 0);
    let (mut killed, mut wet, mut chilled) = (0, 0, 0);
    for life in 0..12 {
        let config = WildConfig {
            mercy: life % 2 == 0,
            ..eats(Diet::Omnivore)
        };
        let whole = Solo::new(config.clone()).bites_left(0);
        let mut rng = Rng::new(life);
        let mut wild = Solo::new(config.clone());
        for step in 0..400 {
            let mut s = anything(&mut rng);
            if let Some(meal) = &mut s.meal {
                meal.plant = Some(rng.below(4));
            }
            if step % 8 == 0 {
                wild.force_clock(DAWN - 60);
            }
            if rng.below(12) == 0 {
                let gap = rng.range(-2, 2);
                wild.strike(Blow { species: 9, gap });
            }
            play(&mut wild, &s, 1 + rng.below(150));
            dead += u32::from(wild.death().is_some());
            moved += u32::from(wild.den() != HOME);
            inside += u32::from(wild.sheltered() || wild.resting());
            killed += u32::from(wild.death().is_some_and(|(_, by)| by.is_some()));
            wet += u32::from(wild.vitals().soaked());
            chilled += u32::from(wild.vitals().reserves()[2] < FULL);
            emptied += u32::from((0..4).any(|plant| wild.bites_left(plant) == 0));

            let mut back = Solo::load(config.clone(), &wild.save()).expect("sound save");
            back.resettle();
            assert_eq!(kept(&back), kept(&wild));
            let cause = wild.death().map(|(cause, _)| (cause, None));
            assert_eq!((back.death(), back.respite()), (cause, RESPITE));
            let [hunger, thirst, _] = wild.vitals().reserves();
            let body = back.vitals();
            assert_eq!(body.reserves(), [hunger, thirst, FULL]);
            assert_eq!((body.soaked(), body.drowning(), body.stew()), (false, 0, 0));
            assert_eq!((back.place(), back.den()), (None, HOME));
            assert!(!back.sheltered() && !back.resting());
            assert!((0..4).all(|plant| back.bites_left(plant) == whole));
            assert_eq!(Solo::load(config.clone(), &back.save()).unwrap(), back);
            let again = wild.retry().map(|_| HOME);
            assert_eq!((back.retry(), back.death()), (again, None));
            assert_eq!(back.day(), wild.day());
        }
    }
    assert!(
        dead > 0 && moved > 0 && inside > 0 && emptied > 0,
        "{dead} {moved} {inside} {emptied}"
    );
    assert!(
        killed > 0 && wet > 0 && chilled > 0,
        "{killed} {wet} {chilled}"
    );
}

/// Des octets refaits avec une somme juste, pour éprouver la lecture elle-même.
fn sealed(mut values: Vec<i64>) -> Vec<u8> {
    let mut hash = 0xCBF2_9CE4_8422_2325u64;
    for byte in values.iter().flat_map(|v| v.to_le_bytes()) {
        hash = (hash ^ u64::from(byte)).wrapping_mul(0x0100_0000_01B3);
    }
    values.push(hash as i64);
    values.iter().flat_map(|v| v.to_le_bytes()).collect()
}

fn words(bytes: &[u8]) -> Vec<i64> {
    let (words, _) = bytes.as_chunks::<8>();
    let mut words: Vec<i64> = words.iter().map(|w| i64::from_le_bytes(*w)).collect();
    words.pop();
    words
}

fn load(bytes: &[u8]) -> Option<Wild> {
    Wild::load(config(), bytes)
}

/// Un gîte gardé qui n'est nulle part redevient celui de la naissance, et rien d'autre ne change dans la
/// vie, morte ou non. Un gîte que le jeu a pu écrire reste au millimètre.
#[test]
fn a_lost_den_gives_way_to_the_birthplace_and_nothing_else_changes() {
    let mut alive = Solo::new(config());
    play(&mut alive, &at(AWAY), 5_000);
    hit(&mut alive, &at(AWAY), 1);
    let mut dead = alive.clone();
    kill(&mut dead, &at(AWAY), 2);
    assert!(alive.death().is_none() && dead.death().is_some());

    let (south, east) = (DEPTH_MM + PAST_POLE, i32::MAX - WIDTH_MM);
    let sound = [
        (OTHER.x, OTHER.y),
        (-1, 0),
        (WIDTH_MM + 1, DEPTH_MM),
        (east, south),
        (-east, -PAST_POLE),
    ];
    let lost: [(i64, i64); 10] = [
        (i32::MIN.into(), 0),
        (i32::MAX.into(), 0),
        (0, i32::MIN.into()),
        (0, i32::MAX.into()),
        (i32::MIN.into(), i32::MIN.into()),
        (i64::from(east) + 1, 0),
        (-i64::from(east) - 1, 0),
        (0, i64::from(south) + 1),
        (0, -i64::from(PAST_POLE) - 1),
        (i64::MIN, i64::MAX),
    ];
    for wild in [alive, dead] {
        let whole = words(&wild.life.save());
        let with_den = |x: i64, y: i64| {
            let mut told = whole.clone();
            told.extend([5, x, 6, y]);
            load(&sealed(told)).expect("the life itself is sound")
        };
        let born = with_den(HOME.x.into(), HOME.y.into());
        assert_eq!(born, wild.life);
        for (x, y) in sound {
            let mut back = with_den(x.into(), y.into());
            let kept = back.clone();
            assert_eq!(back.leave_lost_den(|_| false), None, "{x} {y}");
            assert_eq!((&back, back.den()), (&kept, Vec2 { x, y }));
            // Le même, au fond de l'eau.
            assert_eq!(back.leave_lost_den(|_| true), Some(Vec2 { x, y }));
            assert_eq!(back, born);
        }
        for (x, y) in lost {
            let mut back = with_den(x, y);
            let refused = back.leave_lost_den(|_| unreachable!("nowhere is not read on the map"));
            assert!(refused.is_some(), "{x} {y}");
            assert_eq!(back, born, "{x} {y}");
            assert_eq!(back.retry(), wild.life.clone().retry());
            assert_eq!(back.den(), HOME);
        }
        // Le gîte de naissance n'est jamais refusé, où que la carte l'ait posé.
        assert_eq!(born.clone().leave_lost_den(|_| true), None);
    }
}

#[test]
fn a_save_short_of_a_field_still_reads() {
    let mut wild = Solo::new(config());
    play(&mut wild, &at(AWAY), 500);
    let whole = words(&wild.life.save());
    assert_eq!(whole[0] & 0xFFFF_FFFF, WILD_VERSION);
    // Rien que l'en-tête : une vie qui commence, mais au jour marqué (spec 049, règle 1).
    let bare = load(&sealed(vec![whole[0]])).unwrap();
    assert_ne!(bare, Solo::new(config()).life);
    let unmarked = load(&sealed(vec![whole[0], MARKED, 0])).unwrap();
    assert_eq!(unmarked, Solo::new(config()).life);
    let marked = load(&sealed(vec![whole[0], MARKED, 1])).unwrap();
    assert_eq!(bare, marked);
    // Un champ de moins à la fois, et un numéro que cette version ne connaît pas.
    for field in 0..(whole.len() - 1) / 2 {
        let mut less = whole.clone();
        less.drain(1 + 2 * field..3 + 2 * field);
        less.extend([9_999, -1]);
        assert!(load(&sealed(less)).is_some(), "{field}");
    }
    let mut same = whole.clone();
    same.extend([9_999, -1]);
    assert_eq!(load(&sealed(same)).unwrap(), wild.life);
}

#[test]
fn broken_bytes_are_refused_and_wild_values_never_panic() {
    let mut wild = Solo::new(config());
    play(&mut wild, &at(AWAY), 500);
    hit(&mut wild, &at(AWAY), 2);
    let bytes = wild.life.save();
    for length in 0..bytes.len() {
        assert!(load(&bytes[..length]).is_none(), "{length}");
    }
    for place in 0..bytes.len() {
        let mut broken = bytes.clone();
        broken[place] ^= 0x10;
        assert!(load(&broken).is_none(), "{place}");
    }
    let whole = words(&bytes);
    for other in [-1, 1] {
        let mut version = whole.clone();
        version[0] += other;
        assert!(load(&sealed(version)).is_none());
    }
    let shore = Shore::new(ShoreConfig::default()).save();
    assert!(load(&shore).is_none());

    // Toute valeur folle sous une somme juste : refusée ou ramenée, jamais de panique ensuite.
    let mut read = 0;
    for key in 0..45 {
        for value in [
            i64::MIN,
            -1,
            1 << 31,
            (1 << 32) - 1,
            i64::MAX,
            i32::MIN.into(),
        ] {
            let mut odd = whole.clone();
            odd.extend([key, value]);
            if let Some(life) = load(&sealed(odd)) {
                let country = Country::new(solo::SEED);
                let mut wild = Solo { country, life };
                read += 1;
                let mut rng = Rng::new(key as u64);
                for _ in 0..40 {
                    let s = anything(&mut rng);
                    play(&mut wild, &s, 5);
                    wild.prey(&s, 500);
                    wild.retry();
                }
                assert!(load(&wild.life.save()).is_some());
            }
        }
    }
    assert!(read > 50, "{read}");
}

#[test]
fn debug_refill_heals_everything_but_death() {
    let (mut wild, s) = (Solo::new(config()), at(AWAY));
    play(&mut wild, &s, 60 * TICK_HZ);
    hit(&mut wild, &s, 2);
    assert!(wild.vitals().wounded() && wild.limping());
    wild.refill();
    assert_eq!(wild.vitals().reserves(), [FULL; 3]);
    assert!(!wild.vitals().wounded() && !wild.limping());
    let mut frail = Solo::new(WildConfig {
        mercy: false,
        ..config()
    });
    kill(&mut frail, &s, 0);
    assert!(frail.death().is_some());
    frail.refill();
    assert!(frail.death().is_some());
}

// Spec 049 : les quatre faits que la Strate compte.

/// Le champ de la sauvegarde qui porte la marque du jour.
const MARKED: i64 = 42;
const NIGHT_SLEPT: u32 = 60 * TICK_HZ;
const SWIM: u32 = 5 * TICK_HZ;
const CALM: u32 = 2 * TICK_HZ;

fn deeds(told: Vec<WildEvent>) -> Vec<WildEvent> {
    use WildEvent::{Crossed, Escaped, Unmarked, Woke};
    let counts = |e: &WildEvent| matches!(e, Unmarked | Woke | Escaped | Crossed);
    told.into_iter().filter(counts).collect()
}

/// Passe à l'aube suivante, en un pas.
fn dawn(wild: &mut Solo, s: &Senses) -> Vec<WildEvent> {
    wild.drain_events();
    wild.force_clock(DAWN - 1);
    play(wild, s, 1)
}

fn bed(den: Vec2) -> Senses {
    Senses {
        acting: true,
        den: Some(den),
        ..at(den)
    }
}

/// Règle 1 : une blessure de bête marque le jour jusqu'à l'aube, et lui seul. Un coup qui ne porte pas, ou
/// une chute, non.
#[test]
fn a_day_is_unmarked_when_no_beast_wounded() {
    let s = at(AWAY);
    let mut wild = Solo::new(config());
    assert_eq!(deeds(dawn(&mut wild, &s)), [WildEvent::Unmarked]);
    hit(&mut wild, &s, 1);
    wild.force_clock(NIGHT);
    play(&mut wild, &at(HOME), DAWN - NIGHT - 1);
    let told = play(&mut wild, &at(HOME), 1);
    assert_eq!(told, [WildEvent::Dawn { day: 3 }]);
    assert_eq!(deeds(dawn(&mut wild, &at(HOME))), [WildEvent::Unmarked]);

    let jump = Senses {
        airborne: true,
        ..s
    };
    let wade = Senses { depth: 2_000, ..s };
    for (parried, gap) in [(at(HOME), 2), (jump, 2), (wade, 1)] {
        hit(&mut wild, &parried, gap);
        assert_eq!(deeds(dawn(&mut wild, &s)), [WildEvent::Unmarked]);
    }
    let told = play(&mut wild, &Senses { fall: 2_500, ..s }, 1);
    assert!(told.contains(&WildEvent::Fell), "{told:?}");
    assert_eq!(deeds(dawn(&mut wild, &s)), [WildEvent::Unmarked]);

    // Un coup au pas même de l'aube compte pour le jour qui commence.
    play(&mut wild, &s, WOUND);
    let strike = Blow { species: 7, gap: 1 };
    wild.strike(strike);
    let told = dawn(&mut wild, &s);
    assert_eq!(deeds(told.clone()), [WildEvent::Unmarked]);
    assert_eq!(told.last(), Some(&WildEvent::Bitten { by: strike }));
    assert_eq!(deeds(dawn(&mut wild, &s)), []);

    // Le répit d'une reprise pare aussi ; la mort d'avant, elle, compte.
    kill(&mut wild, &s, 1);
    wild.retry().unwrap();
    assert_eq!(deeds(dawn(&mut wild, &s)), []);
    assert!(wild.respite() > 1 && hit(&mut wild, &s, 2).is_empty());
    assert_eq!(deeds(dawn(&mut wild, &s)), [WildEvent::Unmarked]);
}

/// Règle 1 : mourir de froid compte, que l'on se relève ou que la première mort soit rattrapée.
#[test]
fn a_death_marks_the_day_even_without_a_beast() {
    for mercy in [false, true] {
        let mut wild = Solo::new(WildConfig { mercy, ..config() });
        wild.force_clock(NIGHT);
        let (cause, by) = (Cause::Cold, None);
        let ends = [
            WildEvent::Died { cause, by },
            WildEvent::Spared { cause, by },
        ];
        let mut left = DAWN - NIGHT - 1;
        while !(play(&mut wild, &at(AWAY), 1).iter()).any(|e| ends.contains(e)) {
            left -= 1;
            assert!(left > 0, "no cold death");
        }
        assert_eq!(wild.retry().is_some(), !mercy);
        assert_eq!(deeds(dawn(&mut wild, &at(AWAY))), [], "{mercy}");
        assert_eq!(deeds(dawn(&mut wild, &at(AWAY))), [WildEvent::Unmarked]);
    }
}

/// Règle 1 : quitter et reprendre n'efface pas la marque. Une vie écrite avant ce champ n'a pas un jour
/// intact, et le suivant l'est.
#[test]
fn a_reload_keeps_the_mark_of_the_day() {
    let s = at(AWAY);
    let whole = Solo::new(config());
    let mut bitten = whole.clone();
    hit(&mut bitten, &s, 1);
    let mut dead = whole.clone();
    kill(&mut dead, &s, 1);
    let kept = |wild: &Solo| Solo::load(config(), &wild.save()).unwrap();
    let mut before = whole.clone();
    let mut words = words(&whole.life.save());
    let field = (1..words.len()).step_by(2).find(|k| words[*k] == MARKED);
    let field = field.expect("the mark is written");
    words.drain(field..field + 2);
    before.life = load(&sealed(words)).expect("an older life reads");
    for (name, mut wild, intact) in [
        ("whole", kept(&whole), true),
        ("bitten", kept(&bitten), false),
        ("dead", kept(&dead), false),
        ("older", before, false),
    ] {
        wild.retry();
        let told = deeds(dawn(&mut wild, &s));
        assert_eq!(told == [WildEvent::Unmarked], intact, "{name} {told:?}");
        let next = deeds(dawn(&mut wild, &s));
        assert_eq!(next, [WildEvent::Unmarked], "{name}");
    }
    let mut moved = kept(&bitten);
    moved.resettle();
    assert_eq!(deeds(dawn(&mut moved, &s)), []);
}

/// Règle 2 : l'aube trouve endormi dans un gîte, celui de la naissance ou un autre, même après une morsure,
/// qui y a dormi une minute au moins cette nuit, en tout. Debout à l'aube, dehors, ou la nuit d'avant, non.
#[test]
fn a_night_slept_in_a_den_is_told_at_dawn() {
    use WildEvent::{Settled, Unmarked, Woke};
    let up = |den| Senses {
        acting: false,
        ..bed(den)
    };
    let outside = Senses {
        den: None,
        ..bed(AWAY)
    };
    let asleep = bed(HOME);
    // Ce qu'on fait jusqu'à l'aube, et combien de temps.
    for (name, night, expected) in [
        ("home", vec![(asleep, NIGHT_SLEPT)], vec![Unmarked, Woke]),
        ("short", vec![(asleep, NIGHT_SLEPT - 1)], vec![Unmarked]),
        ("a second", vec![(asleep, TICK_HZ)], vec![Unmarked]),
        (
            "elsewhere",
            vec![(bed(OTHER), NIGHT_SLEPT)],
            vec![Settled, Unmarked, Woke],
        ),
        (
            "in two parts",
            vec![(asleep, 1_000), (up(HOME), 500), (asleep, 800)],
            vec![Unmarked, Woke],
        ),
        (
            "up at dawn",
            vec![(asleep, NIGHT_SLEPT), (up(HOME), 1)],
            vec![Unmarked],
        ),
        ("outside", vec![(outside, NIGHT_SLEPT)], vec![Unmarked]),
    ] {
        let mut wild = Solo::new(config());
        let length: u32 = night.iter().map(|(_, ticks)| ticks).sum();
        wild.force_clock(DAWN - 1 - length);
        for (s, ticks) in &night {
            play(&mut wild, s, *ticks);
        }
        let last = night.last().unwrap().0;
        let told = play(&mut wild, &last, 1);
        assert_eq!(told[0], WildEvent::Dawn { day: 2 }, "{name}");
        assert_eq!(told[1..], expected, "{name}");
    }
    // Mordue le soir : la nuit dormie compte, le jour non.
    let mut wild = Solo::new(config());
    hit(&mut wild, &at(AWAY), 1);
    wild.force_clock(DAWN - 1 - NIGHT_SLEPT);
    play(&mut wild, &asleep, NIGHT_SLEPT);
    assert_eq!(deeds(play(&mut wild, &asleep, 1)), [Woke]);
    // Rien ne passe d'une nuit à l'autre, ni par une relecture.
    wild.force_clock(DAWN - 2);
    play(&mut wild, &asleep, 1);
    assert_eq!(deeds(play(&mut wild, &asleep, 1)), [Unmarked]);
    wild.force_clock(DAWN - 2 - NIGHT_SLEPT);
    play(&mut wild, &asleep, NIGHT_SLEPT);
    let mut back = Solo::load(config(), &wild.save()).unwrap();
    for (wild, expected) in [
        (&mut wild, vec![Unmarked, Woke]),
        (&mut back, vec![Unmarked]),
    ] {
        play(wild, &asleep, 1);
        assert_eq!(deeds(play(wild, &asleep, 1)), expected);
    }
}

/// Ce que font les bêtes : rien, menacer, ou charger.
#[derive(Clone, Copy, Debug, PartialEq)]
enum Press {
    Calm,
    Threat,
    Charge,
}

/// Une rencontre, tant de pas à la fois.
fn meet(wild: &mut Solo, s: &Senses, turns: &[(Press, u32)]) -> Vec<WildEvent> {
    let mut told = Vec::new();
    for (press, ticks) in turns {
        let s = Senses {
            chased: *press == Press::Charge,
            threatened: *press != Press::Calm,
            ..*s
        };
        told.extend(play(wild, &s, *ticks));
    }
    deeds(told)
}

/// Une seconde de charge, puis le calme.
const FLIGHT: [(Press, u32); 2] = [(Press::Charge, TICK_HZ), (Press::Calm, CALM)];

/// Règle 3 : une seconde de charge en tout, puis deux secondes sans menace, au pas près. Interrompue moins
/// de deux secondes, ou par une menace, c'est la même rencontre.
#[test]
fn beasts_that_give_up_make_one_escape() {
    use Press::{Calm, Charge, Threat};
    let one = TICK_HZ;
    for (turns, escapes) in [
        (vec![(Charge, one), (Calm, CALM)], 1),
        (vec![(Charge, one), (Calm, CALM - 1)], 0),
        (vec![(Charge, one - 1), (Calm, CALM)], 0),
        (vec![(Charge, one * 9 / 10), (Calm, CALM)], 0),
        // Suspendue 1,9 s puis reprise.
        (
            vec![(Charge, one), (Calm, 57), (Charge, one), (Calm, CALM)],
            1,
        ),
        (
            vec![(Charge, 15), (Calm, CALM - 1), (Charge, 15), (Calm, CALM)],
            1,
        ),
        // 0,9 s le matin, 0,1 s le soir.
        (
            vec![(Charge, 27), (Calm, CALM), (Charge, 3), (Calm, CALM)],
            0,
        ),
        // Elle charge, menace, puis recharge.
        (
            vec![
                (Charge, one),
                (Threat, 10 * one),
                (Charge, one),
                (Calm, CALM),
            ],
            1,
        ),
        (vec![(Charge, one), (Threat, 10 * one)], 0),
        (
            vec![(Charge, one), (Calm, CALM - 1), (Threat, 1), (Calm, 59)],
            0,
        ),
        (vec![(Threat, 10 * one), (Calm, 10 * CALM)], 0),
        (
            vec![(Charge, one), (Calm, CALM), (Charge, one), (Calm, 600)],
            2,
        ),
    ] {
        let mut wild = Solo::new(config());
        let told = meet(&mut wild, &at(AWAY), &turns);
        assert_eq!(told, vec![WildEvent::Escaped; escapes], "{turns:?}");
    }
    // Se mettre à l'abri, à l'eau ou en l'air, c'est fuir aussi, une fois la menace passée.
    let fly = Senses {
        airborne: true,
        flying: true,
        ..at(AWAY)
    };
    for (from, to) in [
        (at(HOME), at(HOME)),
        (at(AWAY), afloat(AWAY)),
        (at(AWAY), fly),
    ] {
        let mut wild = Solo::new(config());
        meet(&mut wild, &from, &FLIGHT[..1]);
        assert_eq!(meet(&mut wild, &to, &[(Threat, CALM)]), []);
        assert_eq!(meet(&mut wild, &to, &FLIGHT[1..]), [WildEvent::Escaped]);
    }
}

/// Règle 3 : tout ce qui blesse, chute et mort rattrapée comprises, gâte la rencontre entière, même si elle
/// continue ; un coup paré, non. La suivante compte.
#[test]
fn a_wound_spoils_the_escape() {
    let s = at(AWAY);
    let pressed = Senses {
        chased: true,
        threatened: true,
        ..s
    };
    let parry = Senses {
        airborne: true,
        ..pressed
    };
    // Blessé au dernier pas du calme, la rencontre finit là, gâtée ; la charge d'après en est une autre.
    for (during, calm_first, escapes) in [
        (pressed, 0, 0),
        (s, 0, 0),
        (s, CALM - 2, 0),
        (s, CALM - 1, 1),
        (parry, 0, 1),
    ] {
        let mut wild = Solo::new(config());
        let first = [(Press::Charge, TICK_HZ), (Press::Calm, calm_first)];
        assert_eq!(meet(&mut wild, &s, &first), []);
        assert_eq!(deeds(hit(&mut wild, &during, 1)), []);
        let told = meet(&mut wild, &s, &FLIGHT);
        assert_eq!(told.len(), escapes, "{during:?} {calm_first}");
        assert_eq!(meet(&mut wild, &s, &FLIGHT), [WildEvent::Escaped]);
    }
    // Blessé dès le premier pas de la charge ; blessé avant elle.
    for (start, escapes) in [(pressed, 0), (s, 1)] {
        let mut wild = Solo::new(config());
        hit(&mut wild, &start, 1);
        assert_eq!(meet(&mut wild, &s, &FLIGHT).len(), escapes);
    }
    let mut lame = Solo::new(config());
    meet(&mut lame, &s, &FLIGHT[..1]);
    let drop = Senses { fall: 2_500, ..s };
    assert_eq!(play(&mut lame, &drop, 1), [WildEvent::Fell]);
    assert_eq!(meet(&mut lame, &s, &FLIGHT[1..]), []);
    // Mort rattrapée, puis calme : d'une bête, ou d'une chute.
    let crash = Senses { fall: 9_000, ..s };
    for beast in [true, false] {
        let mut spared = Solo::new(merciful());
        if beast {
            hit(&mut spared, &s, 1);
            play(&mut spared, &s, STAGGER);
        }
        meet(&mut spared, &s, &FLIGHT[..1]);
        let told = if beast {
            hit(&mut spared, &pressed, 1)
        } else {
            play(&mut spared, &crash, 1)
        };
        assert!(matches!(told[..], [WildEvent::Spared { .. }]), "{told:?}");
        assert_eq!(meet(&mut spared, &s, &FLIGHT), [], "{beast}");
    }
}

fn off(mm: i32) -> Vec2 {
    Vec2 {
        x: AWAY.x + mm,
        ..AWAY
    }
}

fn afloat(player: Vec2) -> Senses {
    Senses {
        swimming: true,
        depth: 2_000,
        ..at(player)
    }
}

/// Nage de l'un à l'autre en tant de pas, sans y reprendre pied.
fn swim(wild: &mut Solo, from: Vec2, to: Vec2, ticks: u32) -> Vec<WildEvent> {
    let part = |a: i32, b: i32, k: u32| a + (b - a) * k as i32 / ticks as i32;
    let mut told = Vec::new();
    for k in 1..=ticks {
        let there = Vec2 {
            x: part(from.x, to.x, k),
            y: part(from.y, to.y, k),
        };
        told.extend(play(wild, &afloat(there), 1));
    }
    deeds(told)
}

/// Règle 4 : trente mètres à vol d'oiseau et cinq secondes de nage, au plus juste, de la place où l'on perd
/// pied à celle où on le reprend. Par-dessus la couture du monde aussi.
#[test]
fn another_bank_is_thirty_metres_and_five_seconds_away() {
    let seam = |x: i32| Vec2 { x, y: 90_000 };
    for (from, to, ticks, crosses) in [
        (off(0), off(30_000), SWIM, true),
        (off(0), off(29_999), SWIM, false),
        (off(0), off(29_000), SWIM, false),
        (off(0), off(30_000), SWIM - 1, false),
        (off(30_000), off(0), SWIM, true),
        (seam(-10_000), seam(WIDTH_MM + 20_000), SWIM, true),
        (seam(-10_000), seam(WIDTH_MM + 19_000), SWIM, false),
    ] {
        let mut wild = Solo::new(config());
        play(&mut wild, &at(from), 1);
        // On nage dans le tour du départ ; seule la berge est dite dans un autre.
        let near = Vec2 {
            x: from.x + herds::apart(from, to).x,
            y: to.y,
        };
        assert_eq!(swim(&mut wild, from, near, ticks), []);
        let told = deeds(play(&mut wild, &at(to), 30));
        let expected = vec![WildEvent::Crossed; usize::from(crosses)];
        assert_eq!(told, expected, "{from:?} {to:?} {ticks}");
    }
    // Le temps passé en l'air n'est pas de la nage.
    let jump = Senses {
        airborne: true,
        ..at(off(30_000))
    };
    let mut wild = Solo::new(config());
    play(&mut wild, &at(off(0)), 1);
    swim(&mut wild, off(0), off(30_000), SWIM - 1);
    play(&mut wild, &jump, 5);
    assert_eq!(deeds(play(&mut wild, &at(off(30_000)), 1)), []);
}

/// Règle 4 : marcher dans l'eau, c'est avoir pied. Nager en rond puis gagner l'autre bord à pied ne compte
/// pas ; un îlot ou un haut-fond coupe la traversée en deux ; marcher d'abord loin dans l'eau n'allonge rien.
#[test]
fn wading_is_no_crossing() {
    let wade = |mm| Senses {
        depth: 1_000,
        ..at(off(mm))
    };
    let mut round = Solo::new(config());
    play(&mut round, &at(off(0)), 1);
    swim(&mut round, off(0), off(15_000), SWIM);
    swim(&mut round, off(15_000), off(0), SWIM);
    let mut told = Vec::new();
    for mm in (0..=40_000).step_by(100) {
        told.extend(play(&mut round, &wade(mm), 1));
    }
    assert_eq!(deeds(told), []);

    let mut shoal = Solo::new(config());
    play(&mut shoal, &at(off(0)), 1);
    swim(&mut shoal, off(0), off(15_000), SWIM);
    play(&mut shoal, &wade(15_000), 1);
    swim(&mut shoal, off(15_000), off(30_000), SWIM);
    assert_eq!(deeds(play(&mut shoal, &wade(30_000), 1)), []);

    let mut far = Solo::new(config());
    for mm in (0..=15_000).step_by(100) {
        play(&mut far, &wade(mm), 1);
    }
    swim(&mut far, off(15_000), off(44_000), SWIM);
    assert_eq!(deeds(play(&mut far, &wade(44_000), 1)), []);
    // Reprendre pied les pattes dans l'eau suffit.
    swim(&mut far, off(44_000), off(74_000), SWIM);
    assert_eq!(
        deeds(play(&mut far, &wade(74_000), 1)),
        [WildEvent::Crossed]
    );
}

type Twist = fn(&mut Solo);

fn merciful() -> WildConfig {
    WildConfig {
        mercy: true,
        ..config()
    }
}

/// Règles 4 et 5 : voler, mourir, reprendre la partie, être reposé ailleurs, changer de planète ou s'aider du
/// debug annule la traversée, jusqu'à ce que l'on reprenne pied. Sauter, plonger ou être blessé, non.
#[test]
fn a_crossing_is_swum_from_bank_to_bank() {
    const BANK: i32 = 30_000;
    let cases: [(&str, bool, Twist); 11] = [
        ("nothing", true, |_| {}),
        ("jumped", true, |wild| {
            let jump = Senses {
                airborne: true,
                ..at(off(BANK))
            };
            play(wild, &jump, 5);
        }),
        ("dived", true, |wild| {
            let under = Senses {
                under: true,
                swimming: false,
                ..afloat(off(BANK))
            };
            play(wild, &under, 5);
        }),
        ("wounded", true, |wild| {
            hit(wild, &afloat(off(BANK)), 2);
            assert!(wild.vitals().wounded());
        }),
        ("20 m in a step", true, |wild| {
            play(wild, &afloat(off(BANK + 20_000)), 1);
        }),
        ("set down elsewhere", false, |wild| {
            play(wild, &afloat(off(BANK + 20_001)), 1);
        }),
        ("flew", false, |wild| {
            let fly = Senses {
                airborne: true,
                flying: true,
                ..at(off(BANK))
            };
            play(wild, &fly, 1);
        }),
        ("died, caught", false, |wild| {
            kill(wild, &afloat(off(BANK)), 2);
            assert!(wild.death().is_none() && !wild.vitals().mercy());
        }),
        ("reloaded", false, |wild| {
            *wild = Solo::load(merciful(), &wild.save()).unwrap();
        }),
        ("on a new planet", false, |wild| wild.resettle()),
        ("untouchable", false, |wild| wild.refill()),
    ];
    for (name, crosses, twist) in cases {
        let mut wild = Solo::new(merciful());
        play(&mut wild, &at(off(0)), 1);
        swim(&mut wild, off(0), off(BANK), SWIM);
        twist(&mut wild);
        wild.drain_events();
        let there = wild.place().unwrap_or(off(BANK));
        let mut on = wild.clone();
        let told = deeds(play(&mut wild, &at(there), 1));
        assert_eq!(told == [WildEvent::Crossed], crosses, "{name} {told:?}");
        // Nager encore autant sans avoir repris pied ne rattrape rien ; relue, une partie repart de zéro.
        let far = Vec2 {
            x: there.x + BANK + 1_000,
            ..there
        };
        swim(&mut on, there, far, SWIM);
        let told = deeds(play(&mut on, &at(far), 1));
        let anew = ["reloaded", "on a new planet"].contains(&name);
        let counts = crosses || anew;
        assert_eq!(told == [WildEvent::Crossed], counts, "{name} {told:?}");
    }
}

/// Règle 5 : une reprise, un voyage, une autre planète ou le debug ne font pas lâcher prise.
#[test]
fn a_chase_cut_short_by_the_game_is_no_escape() {
    let cases: [(&str, bool, Twist); 6] = [
        ("nothing", true, |_| {}),
        ("killed", false, |wild| {
            kill(wild, &at(AWAY), 2);
            wild.retry().unwrap();
        }),
        ("reloaded", false, |wild| {
            *wild = Solo::load(config(), &wild.save()).unwrap();
        }),
        ("set down elsewhere", false, |wild| {
            play(wild, &at(OTHER), 1);
        }),
        ("on a new planet", false, |wild| wild.resettle()),
        ("untouchable", false, |wild| wild.refill()),
    ];
    for (name, escapes, twist) in cases {
        let mut wild = Solo::new(config());
        meet(&mut wild, &at(AWAY), &FLIGHT[..1]);
        twist(&mut wild);
        let there = wild.place().unwrap_or(AWAY);
        let told = deeds(play(&mut wild, &at(there), CALM));
        assert_eq!(told == [WildEvent::Escaped], escapes, "{name} {told:?}");
    }
}

/// Règle 6 : endormi, le corps vit un pas sur huit, mais une fuite dure autant ; et le premier pas de nage
/// d'un dormeur compte, quelle que soit l'heure.
#[test]
fn sleep_changes_neither_the_lengths_nor_the_deeds() {
    let far = Vec2 {
        x: HOME.x + 30_000,
        ..HOME
    };
    for phase in 0..8 {
        for acting in [false, true] {
            let den = Senses {
                acting,
                ..bed(HOME)
            };
            let mut wild = Solo::new(config());
            wild.force_clock(DUSK + phase);
            play(&mut wild, &den, 2);
            let told = meet(&mut wild, &den, &[FLIGHT[0], (Press::Calm, CALM - 1)]);
            assert_eq!(told, []);
            assert_eq!(wild.resting(), acting);
            assert_eq!(deeds(play(&mut wild, &den, 1)), [WildEvent::Escaped]);
            assert_eq!(swim(&mut wild, HOME, far, SWIM), []);
            let told = deeds(play(&mut wild, &at(far), 1));
            assert_eq!(told, [WildEvent::Crossed], "{phase} {acting}");
        }
    }
}
