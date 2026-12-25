//! La rive au bit près : des vies tirées au hasard, dont la sauvegarde, l'état lu par l'affichage et
//! les événements donnent chaque seconde la même empreinte. Relevé sur `Shore` avant que ses besoins
//! passent dans `core_sim::vitals` (spec 026, lot V1). Une règle changée exprès refait ces nombres.

use std::collections::BTreeSet;

use core_sim::deal::{Deal, Event};
use core_sim::shore::{Build, Cast, Mood, Phase, Senses, Shore, ShoreConfig, Temper, NIGHT};
use core_sim::{Rng, Vec2, TICK_HZ};
use creature_core::{Diet, Senses as BodySenses};

const DEN: Vec2 = Vec2 { x: 90_000, y: 0 };
const FOUL: Vec2 = Vec2 { x: 40_000, y: 0 };
const NEST: Vec2 = Vec2 { x: 20_000, y: 0 };
const CARCASS: Vec2 = Vec2 { x: 26_000, y: 0 };
const MOUND: Vec2 = Vec2 { x: 32_000, y: 0 };

#[derive(Clone, Copy, Debug, PartialEq)]
enum Act {
    Walk,
    Run,
    Drink,
    DrinkFoul,
    Plant,
    Nest,
    Carcass,
    Dig,
    Wade,
    Swim,
    Drown,
    Fly,
    Trip,
    Crash,
    Sun,
    Hide,
    Rest,
}
use Act::*;

/// Ce qu'une vie fait, à tour de rôle au hasard ; chacune vise un danger.
const HABITS: [&[Act]; 13] = [
    &[
        Walk, Run, Drink, Plant, Nest, Carcass, Dig, Wade, Swim, Fly, Trip, Hide, Rest,
    ],
    &[Walk, Drown, Swim, Drink, Plant, Rest],
    &[DrinkFoul, Walk, Walk, Hide, Plant],
    &[DrinkFoul, Hide, Hide, Wade],
    &[Trip, Crash, Walk, Drink, Plant],
    &[Sun, Sun, Run, Drink, Wade],
    &[Drink, Drink, Plant, Walk, Rest, Rest],
    &[Fly, Walk, Drink, Carcass, Carcass, Nest],
    &[Plant, Dig, Nest, Walk, Walk, Run],
    &[Sun],
    &[Walk, Run, Hide],
    &[Carcass, Crash, Trip],
    &[Carcass, Dig, Drown, Run],
];

fn config(life: u64) -> ShoreConfig {
    ShoreConfig {
        seed: life,
        den: DEN,
        lair: Vec2 { x: 0, y: 60_000 },
        plants: (0..12)
            .map(|i| {
                (
                    Vec2 {
                        x: 500,
                        y: i * 3_000,
                    },
                    i as u8 % 4,
                )
            })
            .collect(),
        cold: 80 + 30 * (life % 3) as i32,
        day: 1 + (life % 4) as u32,
        temper: [Temper::Calm, Temper::Brisk, Temper::Harsh][(life / 3 % 3) as usize],
        walk: 800,
        cruise: 3_500,
        safe_fall: 2_000,
        dig: 150,
        pools: (-20..20).map(|i| Vec2 { x: 0, y: i * 3_000 }).collect(),
        foul: vec![(FOUL, 2_000)],
        open_sky: true,
        mounds: vec![MOUND, Vec2 { x: 33_000, y: 0 }],
        mercy: life.is_multiple_of(2),
        hardy: life % 5 == 4,
    }
}

/// Le décor que la sauvegarde ne porte pas : chasseurs de la Donne, corps composé.
fn dress(shore: &mut Shore, life: u64) {
    if life % 3 == 1 {
        let deal = Deal::draw(life, "low_streets", Temper::Brisk, false).unwrap();
        let event = Event::ALL[life as usize % Event::ALL.len()];
        shore.set_cast(Cast {
            drawn: [true; 2],
            ..Cast::of(&deal, Some(event))
        });
    }
    let diet = [None, Some(Diet::Omnivore), Some(Diet::Grazer)][(life / 2 % 3) as usize];
    if !life.is_multiple_of(4) {
        shore.set_build(Build {
            senses: BodySenses {
                field_deg: 291,
                overlap_deg: 27,
                blind_rear: 69,
                eye_height_mm: 472,
                night_pm: 507,
                mouth_reach_mm: 351,
                bite_pm: [10, 24, 60][(life % 3) as usize],
                head_down: true,
                diet,
            },
            upkeep: (life % 7) as i32 * 5,
            nests: vec![NEST],
            carrion: vec![CARCASS],
        });
    }
}

fn senses(act: Act, tick: u32, pick: i32) -> Senses {
    let t = tick as i32;
    let (mut s, first) = (Senses::default(), tick == 0);
    (s.warmth, s.sun) = (180, 600);
    match act {
        Walk => {
            (s.player.x, s.player.y) = (3_000 + t * 30, pick * 2_000);
            s.speed = 900;
        }
        Run => {
            (s.player.x, s.player.y) = (3_000 + t * 200, pick * 2_000);
            (s.speed, s.running, s.leapt) = (6_000, pick % 2 == 0, t % 40 == 0);
        }
        Drink => {
            s.player = Vec2 {
                x: 2_500,
                y: pick * 3_000 + 1_500,
            };
            (s.at_water, s.acting) = (true, t % 200 < 90);
            s.speed = if t % 200 < 15 { 1_600 } else { 0 };
        }
        DrinkFoul => (s.player, s.at_water, s.acting) = (FOUL, true, t % 150 > 20),
        Plant => {
            s.player.y = pick * 3_000;
            s.acting = t % 100 < 80;
        }
        Nest => (s.player, s.acting) = (NEST, true),
        Carcass => (s.player, s.acting) = (CARCASS, true),
        Dig => (s.player, s.acting) = (MOUND, t % 300 < 200),
        Wade => {
            (s.player.x, s.depth, s.at_water) = (-3_000, 300, true);
            (s.speed, s.raining) = (700, pick % 2 == 0);
        }
        Swim | Drown => {
            (s.player.x, s.depth, s.swimming) = (-9_000, 2_000, true);
            (s.speed, s.under) = (1_500, pick % 3 == 0);
            s.winded = act == Drown || t % 200 < 100;
        }
        Fly => {
            (s.player.x, s.player.y) = (6_000 + t * 120, pick * 2_000);
            (s.speed, s.altitude) = (3_600, 9_000);
            (s.flying, s.airborne) = (true, true);
        }
        Trip => {
            (s.player.x, s.speed) = (12_000 + t * 25, 750);
            s.fall = if first { 1_500 + pick * 250 } else { 0 };
        }
        Crash => {
            s.player.x = 14_000;
            s.fall = if first { 4_500 + pick * 500 } else { 0 };
        }
        Sun => {
            (s.player.x, s.speed) = (15_000 + t * 60, 1_800);
            (s.warmth, s.sun, s.cover) = (400, 1_000, pick == 0 && t > 600);
        }
        Hide => {
            (s.player.x, s.player.y) = (17_000, 9_000);
            (s.crouching, s.raining, s.cover) = (true, pick % 2 == 0, pick % 3 == 0);
        }
        Rest => (s.player, s.acting) = (DEN, t % 400 < 370),
    }
    s.bank = Vec2 {
        x: 2_000,
        y: s.player.y,
    };
    s
}

/// La chasseuse, menée comme par le mouvement.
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

struct Print(u64);

impl Print {
    fn add(&mut self, bytes: &[u8]) {
        for byte in bytes {
            self.0 = (self.0 ^ u64::from(*byte)).wrapping_mul(0x0100_0000_01B3);
        }
    }
}

/// Tout ce que l'affichage lit et que la sauvegarde ne porte pas forcément.
fn read(shore: &Shore, s: &Senses) -> String {
    format!(
        "{:?} {:?} {} {} {} {} {} {} {} {} {} {} {} {} {:?} {:?} {} {} {} {:?} {} {} {:?} {} {} {:?}",
        shore.outcome(),
        shore.reserves(),
        shore.pressing(),
        shore.drowning(),
        shore.pace(),
        shore.sheltered(),
        shore.resting(),
        shore.soaked(),
        shore.wounded(),
        shore.stew(),
        shore.illness(),
        shore.unwashed(),
        shore.mercy(),
        shore.noise(s),
        shore.gait(s),
        shore.target(s),
        shore.foul_at(s),
        shore.digging(),
        shore.hunter_sight(s),
        shore.refused(s),
        shore.field(),
        shore.mouth_reach(),
        shore.sightings(),
        shore.bite_pace(),
        shore.bites_per_plant(),
        shore.tally(),
    )
}

/// Une vie de quinze minutes au plus. Rend son empreinte et ajoute ce qui lui est arrivé.
fn live(life: u64, told: &mut BTreeSet<String>) -> u64 {
    let habits = HABITS[life as usize % HABITS.len()];
    let mut rng = Rng::new(life + 1_000);
    let mut shore = Shore::new(config(life));
    dress(&mut shore, life);
    shore.stock((life % 4) as i32 * 10);
    if life % 6 == 5 {
        shore.force_clock(NIGHT - 900);
    }
    let mut print = Print(0xCBF2_9CE4_8422_2325);
    let (mut act, mut since, mut until, mut pick) = (habits[0], 0, 0, 0);
    let (mut hunter, mut aside) = (Vec2 { x: 0, y: 60_000 }, 0);
    for tick in 0..900 * TICK_HZ {
        if since >= until {
            act = habits[rng.below(habits.len() as u32) as usize];
            (since, pick) = (0, rng.below(12) as i32);
            until = TICK_HZ * (4 + rng.below(28));
        }
        hunter = walk_hunter(&shore, hunter);
        let mut s = Senses {
            hunter,
            hunter_winded: tick % 700 > 660,
            ..senses(act, since, pick)
        };
        // Une fois sur deux, on s'écarte de l'Affût qui s'annonce.
        let ambush = shore.beasts()[0].phase;
        let dodges = matches!(ambush, Phase::Warn | Phase::Strike) && pick % 2 == 0;
        aside = if dodges { aside + 60 } else { 0 };
        s.player.x += aside;
        since += 1;
        let grass = if act == Hide { 400 } else { 100 };
        shore.look(Vec2 { x: 1, y: pick }, grass);
        shore.step(&s);
        for event in shore.drain_events() {
            let event = format!("{event:?}");
            print.add(&tick.to_le_bytes());
            print.add(event.as_bytes());
            told.insert(event);
        }
        for sighting in shore.drain_sightings() {
            print.add(format!("{sighting:?}").as_bytes());
        }
        if tick % TICK_HZ == 0 || shore.outcome().is_some() {
            print.add(&shore.save());
            print.add(read(&shore, &s).as_bytes());
        }
        if tick % (97 * TICK_HZ) == 96 * TICK_HZ {
            shore = Shore::load(config(life), &shore.save()).expect("sound save");
            dress(&mut shore, life);
        }
        if shore.outcome().is_some() && !shore.retry() {
            break;
        }
    }
    print.add(&shore.save());
    print.0
}

#[test]
fn every_life_on_the_shore_is_what_it_was() {
    let mut told = BTreeSet::new();
    let prints: Vec<u64> = (0..KNOWN.len() as u64)
        .map(|life| live(life, &mut told))
        .collect();
    // Une épreuve qui ne croise pas un danger ne le garde pas.
    let causes = [
        "Hunter", "Hunger", "Thirst", "Cold", "Drowned", "Ambush", "Sky", "Fall", "Heat", "Sick",
    ];
    let mut all: Vec<String> = [
        "Drank",
        "Dusk",
        "Night",
        "Sheltered",
        "Dawn",
        "Fell",
        "Scorched",
        "Foul",
        "Cured",
        "Washed",
        "Dug",
    ]
    .map(String::from)
    .to_vec();
    all.extend((0..5).map(|kind| format!("Ate {{ kind: {kind} }}")));
    all.extend(causes.map(|c| format!("Died {{ cause: {c} }}")));
    for source in ["Water", "Wound", "Carrion"] {
        all.push(format!("Sickened {{ from: {source} }}"));
    }
    for by in ["Runner", "Ambush", "Sky"] {
        for what in ["Warned", "Charged", "Escaped", "Bitten"] {
            all.push(format!("{what} {{ by: {by} }}"));
        }
    }
    let missing: Vec<_> = all.iter().filter(|e| !told.contains(*e)).collect();
    let spared = told.iter().filter(|e| e.starts_with("Spared")).count();
    assert!(missing.is_empty() && spared >= 4, "{missing:?} {spared}");
    assert_eq!(prints, KNOWN, "{prints:#x?}");
}

const KNOWN: [u64; 130] = [
    0x1e76280efab568d6,
    0x29ef6d060fa5989e,
    0xc93513f92217ecf0,
    0xbb5628d5ae7048bc,
    0xa9a9fa0e21108cb8,
    0x8c5ba895ce0ca1d4,
    0x29d27962707b2287,
    0x179b0aa985aca299,
    0x6b570af500765c95,
    0x4a67d123a22780b9,
    0x2e31a946ac8a5692,
    0x5c1079acb3c762e8,
    0xb8551a4523d7f6ff,
    0xe4f317d8ed4e8b03,
    0xf823d250320de050,
    0x229fdfc107d20645,
    0xae0d362a6ae052f4,
    0xe7d3559cbc93b781,
    0x5c812b54e0f0485e,
    0xe5993d23c2007335,
    0xb3ac42b7811c4720,
    0xfa89ae3c94b5375e,
    0x658faa7821865bac,
    0xb565a3e31dc587da,
    0xdd7216f67d9e32cd,
    0xa7d943786a226b9c,
    0x44f459d111cf71b8,
    0x4150569acaf5c90a,
    0x7e448067176831ce,
    0x9ccaf2f1b5fe7f62,
    0x3884a7c86b9d8a64,
    0x816321da95b4d0af,
    0xfa6b9796d9bbb242,
    0xab671f02facd3440,
    0x182277c461ab690d,
    0x5040198a73f96b59,
    0x69cde64497906099,
    0x7ec2cbf7af4a35d5,
    0xac7fc5012e2bbed8,
    0xe7396f4449670dbc,
    0x5f3abcdd322b9fc3,
    0xfc2e76e528ccc107,
    0x55a97e25158ec5f1,
    0x6ed6a5648b91bdda,
    0x3b7882d0280e75a1,
    0xc6081fdb6790753c,
    0x8fb614d2c99a9e68,
    0x7061bfe35a46827d,
    0x32625415b690d7a1,
    0x233cba165e762d64,
    0x89a6b911b3ee77b3,
    0x6b6317f7f622d5fb,
    0x8f3a0270ad28975f,
    0x5b7354a2fa4d6e5a,
    0x45d8b262ea51a595,
    0x125178c593e438a8,
    0x88dfda0747c10585,
    0xefd1d15097db6883,
    0xf4964b2abca0a2d6,
    0x61cbaf2929900dc4,
    0x3405ac107f25e724,
    0xecf85bf7c3a9e265,
    0x216ccb97a480e7d3,
    0x71df9a10a0a120f8,
    0xedd8f383ef0661c2,
    0x93816ff43226f6f1,
    0xea89e168359e4893,
    0x6a44d9fd089af637,
    0x4dbe8888c4dd2917,
    0xae558b813e531f0f,
    0x791b7e8fbb09b2ea,
    0xb755182c3128ac06,
    0x51bef765570c23d2,
    0xbc271c1773bb3ea6,
    0x3a99594798c2a244,
    0x1706b2edaf164fc1,
    0x8539bdf6817eb1ff,
    0xf798fe255698f608,
    0x53d769424496ddba,
    0xb3cfa5e62acb61cc,
    0x1605fa082edd7ede,
    0x930e79c2815e0ca1,
    0x487d3b9ec7469704,
    0x3048e7ff8912be77,
    0x15f07a9fd8715fa7,
    0x68a85fb4465cef8f,
    0xcbc68647145c7594,
    0x2f662f071e68a3e8,
    0xde291035d580e8d3,
    0x6072cc0c7cedf234,
    0x7f5ce4e18c8b04b8,
    0x6aa8206d34228d29,
    0xadab119d02a761ea,
    0x710c5f61fdc6cfe7,
    0xfca3f434041ea5b3,
    0xcaa6b61363731612,
    0x97b5e699a10fd5e8,
    0x90eb1d1fc11bc331,
    0x798a506923ea29a0,
    0xa6a969bc6a7e8b44,
    0xead5b0bb32b6e9e6,
    0xee7539d326ec5af7,
    0x103ec60998e40e24,
    0x905bc86021e5b2ad,
    0xad04cf67965654c2,
    0x3c79873563c97cd7,
    0xbfe82559c82c2583,
    0x20da365e364ca409,
    0xd1370d8e2667aa38,
    0xd9ea8662bc47a61c,
    0x17e839a4f11792fe,
    0x41cd9bcaac315c6d,
    0x38ff2429b45fe6c9,
    0x75e3cc9b7885138d,
    0x6ed66872a0bab502,
    0x5a217cc5bb2d67e9,
    0x92c91af4c6b5520a,
    0xf15b991e96695cfa,
    0xf8c030f3e510459e,
    0xd9d22bc807d7d9f0,
    0x7e871b43a14d21a4,
    0x18ef88b814207b3b,
    0x9dd58945e89dcbbb,
    0x7fefdd990dc3e3da,
    0x22445521bd94be98,
    0xdb13b957d6d39fc2,
    0x64712b285bf77fed,
    0xc6ac3d6e457c326d,
    0xef0b018b577d118f,
    0x6469530a1e0df278,
];
