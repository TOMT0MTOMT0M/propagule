//! La carcasse entamée (spec 054 et son annexe) : la bouchée, les grammes, la maigreur, la prise, la faim.
//! Sur la table à trois os de `creature_core::carrion`, écrite à la main.

mod solo;

use core_sim::herds::{Player, PLAYER};
use core_sim::hunt::flesh::{bare_factor_pm, FACTOR_PM, MOST_MOUTHFULS};
use core_sim::hunt::grip::{MEAL_PPM, SWALLOW, TUG};
use core_sim::hunt::{
    Carcass, Eater, End, Fate, Feeder, Flesh, Hunt, Layer, Mouthful, Place, Shape, Sight, Which,
    Why,
};
use core_sim::vitals::{Body, FLESH, FULL};
use core_sim::wild::{Blow, Meal, Senses, WildConfig, WildEvent};
use core_sim::{Rng, Vec2};
use creature_core::carrion::{self, three_bones, FleshTable, Mouth, MouthShape, Strip};
use creature_core::carrion::{PLACES, SECTORS};
use creature_core::{Diet, Senses as BodySenses};
use solo::Solo;
use std::f32::consts::PI;
use std::sync::Arc;

const SPECIES: u32 = 3;
const DEAD: Which = Which { id: 8, day: 1 };
const NOWHERE: Sight = Sight {
    players: &[],
    reach_mm: 0,
};

/// Masse en kilos, puis mâchoire, longueur et ouverture en mm.
type Jaw = (u64, [u16; 3], MouthShape);

/// Les neuf bouches du § 5 de la table de `dir-creatures`. Leurs largeurs bougeront.
const MOUTHS: [Jaw; 9] = [
    (86, [48, 74, 31], MouthShape::Incisors),
    (337, [118, 322, 134], MouthShape::Furrow),
    (291, [124, 256, 107], MouthShape::Furrow),
    (261, [131, 127, 53], MouthShape::Crescent),
    (361, [86, 440, 183], MouthShape::Furrow),
    (406, [73, 109, 45], MouthShape::Incisors),
    (80, [22, 143, 60], MouthShape::Notch),
    (71, [31, 84, 35], MouthShape::Hole),
    (20, [34, 39, 16], MouthShape::Furrow),
];

/// Une bouche ordinaire, pour soixante kilos.
const PLAIN: Jaw = (60, [60, 90, 36], MouthShape::Crescent);

/// Une gueule dont la lanière ne tient pas en travers du tronc : la tête doit céder.
const WIDE: Jaw = (200, [100, 250, 100], MouthShape::Furrow);

fn feeder((kilos, [jaw_mm, mouth_mm, gape_mm], shape): Jaw) -> Feeder {
    Feeder {
        mouth: Mouth {
            jaw_mm,
            mouth_mm,
            gape_mm,
            shape,
        },
        mass_g: kilos * 1_000,
        base_g: kilos * 1_000 / 24,
        hip_mm: 500,
        eats_flesh: true,
    }
}

/// Un corps d'1,2 m, devant la carcasse, tourné vers elle : son museau est à dix centimètres d'elle.
fn shape(id: u32) -> Shape {
    Shape {
        id,
        at: Vec2 { x: 0, y: 1_300 },
        heading: PI,
        front: 0.6,
        back: 0.6,
        girth: 0.2,
        radius: 0.6,
        feet: 0.0,
        lift: 0.0,
        tall: 0.8,
    }
}

fn eater(id: u32, mouth: Jaw) -> Eater {
    Eater {
        shape: shape(id),
        feeder: feeder(mouth),
    }
}

fn dead(on: Which, grams: u64) -> Carcass {
    Carcass {
        id: on.id,
        species: SPECIES,
        seed: 7,
        at: Vec2::default(),
        heading_mrad: 0,
        side: -1,
        grams,
        day: on.day,
        by: PLAYER,
    }
}

fn hunt_on(table: FleshTable, kilos: u64) -> Hunt {
    let mut hunt = Hunt::new();
    assert!(hunt.set_species(SPECIES, feeder(PLAIN), Some(Arc::new(table))));
    hunt.lay_down(dead(DEAD, kilos * 1_000), NOWHERE);
    hunt
}

fn carcass(kilos: u64) -> Hunt {
    hunt_on(three_bones(), kilos)
}

/// Au milieu du flanc droit, la gueule le long du corps : le flanc gauche est contre le sol.
fn flank() -> Place {
    Place {
        bone: 0,
        along_pm: 500,
        turn_pm: 750,
        at_mm: [-200, 700, 0],
        way: [0, 0, 127],
    }
}

/// Un point de la table.
fn spot(table: &FleshTable, bone: usize, place: usize, sector: usize, way: [i8; 3]) -> Place {
    let own = &table.bones[bone];
    Place {
        bone: bone as u8,
        along_pm: own.along_of(place),
        turn_pm: (sector * 125) as u16,
        at_mm: own.spots[place][sector].at_mm,
        way,
    }
}

/// Une image : le temps passe, puis la file des fins se vide.
trait Image {
    fn ends(&mut self, delta: f32, bodies: &[Shape]) -> Vec<End>;
}

impl Image for Hunt {
    fn ends(&mut self, delta: f32, bodies: &[Shape]) -> Vec<End> {
        self.pull(delta, bodies);
        self.take_ends()
    }
}

fn swallow(hunt: &mut Hunt) {
    for _ in 0..30 {
        assert_eq!(hunt.ends(0.1, &[]), []);
    }
}

/// Une prise jusqu'à sa fin, à cette place exactement, puis le temps d'avaler.
fn grip(hunt: &mut Hunt, eater: &Eater, place: Place) -> End {
    let no = hunt.grip(eater, DEAD, place);
    let mut told = Vec::new();
    while hunt.grip_of(eater.shape.id).is_some() {
        told.extend(hunt.ends(0.05, &[eater.shape]));
    }
    let end = *hunt.end_of(eater.shape.id).expect("une fin");
    assert!(told == [end] && end.grip_no == no, "{told:?} {end:?}");
    swallow(hunt);
    end
}

/// La gueule vise là, et prend où la règle la mène.
fn take(hunt: &mut Hunt, eater: &Eater, place: Place) -> End {
    let place = hunt.aim(eater, DEAD, place).expect("une place");
    grip(hunt, eater, place)
}

/// Rang, lanière, grammes, part de repas.
fn gave(end: &End) -> (Option<u8>, u16, u64, u32) {
    match end.fate {
        Fate::Gave {
            rank,
            torn_mm,
            grams,
            meal_ppm,
        } => (rank, torn_mm, grams, meal_ppm),
        other => panic!("{other:?}"),
    }
}

fn refused(hunt: &mut Hunt, eater: &Eater, on: Which, place: Place) -> Why {
    let no = hunt.grip(eater, on, place);
    assert_eq!(hunt.grip_of(eater.shape.id), None);
    let end = *hunt.take_ends().last().expect("un refus est une fin");
    assert_eq!((end.grip_no, end.tug, end.tugs), (no, 0, 0));
    match end.fate {
        Fate::LetGo { mark: None, why } => why,
        other => panic!("{other:?}"),
    }
}

/// Ce que la table dit de la lanière de cette empreinte, corps couché à gauche.
fn strip(table: &FleshTable, place: Place, long_mm: u16, tear_mm: u16) -> Strip {
    let grip = carrion::Grip {
        bone: place.bone.into(),
        at_mm: place.at_mm,
        way: place.way,
        long_mm,
        tear_mm,
    };
    table.strip(grip, -1)
}

fn flesh(hunt: &Hunt) -> &Flesh {
    hunt.flesh(DEAD).expect("la carcasse")
}

fn bites(hunt: &Hunt) -> Vec<Mouthful> {
    flesh(hunt).mouthfuls().to_vec()
}

fn left(hunt: &Hunt) -> u64 {
    hunt.carcasses().find(|c| c.which() == DEAD).unwrap().grams
}

/// Ce qui doit être vrai d'une carcasse à tout moment. `before` : sa maigreur d'avant.
fn check(hunt: &Hunt, table: &FleshTable, on: Which, before: &[u16]) {
    let flesh = hunt.flesh(on).unwrap();
    let grams = hunt.carcasses().find(|c| c.which() == on).unwrap().grams;
    let all = flesh.mouthfuls();
    assert!(all.len() <= MOST_MOUTHFULS);
    for bite in all {
        let (along, turn) = (bite.place.along_pm, bite.place.turn_pm);
        let near = table.bones[usize::from(bite.place.bone)].near(along, turn);
        let flesh_mm = near.expect("de la peau").flesh_mm;
        // Le creux s'arrête où la chair s'arrête, et le dit : l'image montre ce fond.
        let layer = match bite.deep_mm {
            0 => Layer::Skin,
            deep if deep < flesh_mm => Layer::Flesh,
            deep => {
                assert_eq!(deep, flesh_mm);
                Layer::Bone
            }
        };
        assert_eq!(bite.layer, layer, "{bite:?}");
    }
    // Les os et la carcasse perdent les mêmes grammes ; creux et maigreur les montrent.
    let mut sum = 0;
    for (rank, bone) in table.bones.iter().enumerate() {
        let [left, whole] = flesh.bone_g(rank).unwrap();
        sum += left;
        let lean = flesh.lean_pm()[rank];
        assert!(lean <= 1_000 && lean >= before.get(rank).copied().unwrap_or(0));
        if left == 0 && whole > 0 {
            assert_eq!(lean, 1_000);
        }
        let own = f64::from(bone.flesh_cm3) * 1_000.0;
        let dug = all.iter().filter(|b| usize::from(b.place.bone) == rank);
        let dug = (dug.map(Mouthful::mm3).sum::<u64>() as f64).min(own);
        let shown = dug + (own - dug) * f64::from(lean) / 1_000.0;
        let part = table.flesh_cm3() as f64 * 1_000.0 / flesh.start_g().max(1) as f64;
        let gone = (whole - left) as f64 * part;
        // Un millième de l'os et un gramme, puis un millimètre de lanière de trop par creux.
        let (short, long) = (own * 0.001 + part, 20_000.0 * all.len() as f64);
        assert!(shown >= gone - short, "os {rank} : {shown} pour {gone}");
        // Une fusion d'un os à l'autre peut en montrer trop, jamais trop peu.
        let moved = all.len() == MOST_MOUTHFULS;
        assert!(
            moved || shown <= gone + short + long,
            "os {rank} : {shown} pour {gone}"
        );
    }
    assert_eq!(sum, grams);
    assert_eq!(hunt.left_pm(on) == 0, grams == 0);
    if grams == 0 {
        assert!(flesh.lean_pm().iter().all(|lean| *lean == 1_000));
    }
}

/// Sur les deux tubes de la table : aucune empreinte ne se retourne, aucune lanière ne sort du corps. `was` :
/// les bouchées d'avant.
fn check_prints(flesh: &Flesh, table: &FleshTable, was: &[Mouthful]) {
    for (rank, bite) in flesh.mouthfuls().iter().enumerate() {
        let (trunk, way) = (bite.place.bone == 0, bite.place.way.map(f64::from));
        // L'axe du tronc est Z, celui de la cuisse Y.
        let whole = way[0].hypot(way[1]).hypot(way[2]);
        let along = way[if trunk { 2 } else { 1 }] / whole;
        let long = f64::from(bite.long_mm) * (1.0 - along * along).max(0.0).sqrt();
        let bone = &table.bones[usize::from(bite.place.bone)];
        let across = bone.across_mm(bite.place.along_pm, bite.place.turn_pm);
        let most = 0.8 * f64::from(across.unwrap());
        let wide = f64::from(bite.wide_mm) * along.abs();
        // De biais, largeur et longueur d'une bouchée neuve prennent ensemble leur place en travers. Un creux
        // élargi garde la longueur de sa première empreinte : chacune à part. Il ne s'élargit qu'à l'os.
        let fresh = was.get(rank).is_none_or(|old| old.place != bite.place);
        let spread = if fresh && bite.layer != Layer::Bone {
            wide.hypot(long)
        } else {
            wide.max(long)
        };
        assert!(spread <= most + 2.0, "{spread} {fresh} {bite:?}");
        if bite.tear_mm > 0 {
            let back = f64::from(bite.long_mm) / 2.0 + f64::from(bite.tear_mm);
            let end = |i: usize| f64::from(bite.place.at_mm[i]) - way[i] * back / 127.0;
            let far = off_the_body([end(0), end(1), end(2)]);
            // Un tiers de l'épaisseur, et la corde entre deux points de la table.
            assert!(far < 150.0, "{far} {bite:?}");
        }
    }
}

/// Distance aux deux tubes, bouts compris.
fn off_the_body([x, y, z]: [f64; 3]) -> f64 {
    let trunk = (x.hypot(y - 700.0) - 200.0).hypot((z.abs() - 400.0).max(0.0));
    let down = (y - 650.0).max(250.0 - y).max(0.0);
    let thigh = ((x - 160.0).hypot(z + 300.0) - 80.0).hypot(down);
    trunk.min(thigh)
}

// ---------------------------------------------------------------- la bouchée

#[test]
fn two_mouths_leave_two_prints_and_a_meal_is_an_eighth_of_the_eater() {
    let prints = [MOUTHS[3], MOUTHS[6]].map(|mouth| {
        let mut hunt = carcass(500);
        let eater = eater(PLAYER, mouth);
        let (rank, torn, grams, meal) = gave(&take(&mut hunt, &eater, flank()));
        let bite = bites(&hunt)[usize::from(rank.unwrap())];
        assert_eq!([bite.wide_mm, bite.long_mm], [mouth.1[0], mouth.1[1]]);
        assert_eq!((bite.place, bite.mouth), (flank(), mouth.2));
        assert_eq!(torn, bite.tear_mm);
        let eighths = grams as f64 * 8.0 / eater.feeder.mass_g as f64;
        let told = f64::from(meal) / MEAL_PPM as f64;
        assert!((eighths - told).abs() < 0.001, "{eighths} {told}");
        [bite.wide_mm, bite.long_mm]
    });
    assert_ne!(prints[0], prints[1]);
}

/// Le lambeau est celui de la gueule qui mord, pas celui d'un autre mangeur passé là.
#[test]
fn a_mouth_tears_no_more_than_its_own_strip() {
    for (mouth, most) in [(MOUTHS[7], 0), (MOUTHS[6], 0), (PLAIN, 90)] {
        let mut hunt = carcass(500);
        take(&mut hunt, &eater(5, MOUTHS[1]), flank());
        assert!(bites(&hunt)[0].tear_mm > 90);
        let (rank, torn, ..) = gave(&grip(&mut hunt, &eater(PLAYER, mouth), flank()));
        assert_eq!((rank, torn), (Some(0), most), "{mouth:?}");
    }
}

/// En travers du flanc, une gueule courte tire toute sa lanière, sans céder. Une longue, prise telle quelle, en
/// fait déjà presque le tour : sa lanière s'arrête où la peau tourne.
#[test]
fn a_mouth_laid_across_the_body_tears_what_the_skin_holds() {
    let across = Place {
        way: [0, 127, 0],
        ..flank()
    };
    let mut hunt = carcass(180);
    let end = take(&mut hunt, &eater(PLAYER, PLAIN), across);
    assert_eq!((end.place, gave(&end).1), (across, 90));
    for (place, most) in [(across, 40), (flank(), 0)] {
        let mut hunt = carcass(180);
        let eater = eater(PLAYER, MOUTHS[4]);
        for _ in 0..7 {
            let end = grip(&mut hunt, &eater, place);
            let bite = bites(&hunt)[0];
            // Cent soixante millimètres d'empreinte d'un côté, et deux cents de rayon.
            assert!(bite.tear_mm <= most, "{bite:?}");
            assert_eq!(gave(&end).1, bite.tear_mm);
        }
    }
}

/// La tête cède une fois, comme le dit la table, et la prise garde la place et le sens rendus.
#[test]
fn a_head_yields_toward_the_bone_once() {
    let table = three_bones();
    let me = eater(PLAYER, WIDE);
    for way in [[0, 127, 0], [0, -127, 0]] {
        let asked = Place { way, ..flank() };
        let strip = strip(&table, asked, 250, 250);
        assert!(strip.way != way && strip.tear_mm > 0, "{strip:?}");
        let mut hunt = carcass(500);
        let place = hunt.aim(&me, DEAD, asked).unwrap();
        let yielded = Place {
            way: strip.way,
            ..asked
        };
        assert_eq!(place, yielded);
        hunt.grip(&me, DEAD, place);
        assert_eq!(hunt.grip_of(PLAYER).unwrap().place, place);
        while hunt.grip_of(PLAYER).is_some() {
            hunt.pull(0.05, &[me.shape]);
        }
        let end = hunt.take_ends()[0];
        let bite = bites(&hunt)[0];
        assert_eq!((end.place, bite.place), (place, place));
        // À peu près celle pour laquelle la tête a cédé.
        assert_eq!(gave(&end).1, bite.tear_mm);
        assert!(2 * bite.tear_mm >= strip.tear_mm, "{strip:?} {bite:?}");
        // Prise sans viser, la gueule ne tourne pas.
        assert_eq!(grip(&mut carcass(500), &me, asked).place, asked);
    }
}

/// Partout, dans tous les sens : quarante degrés au plus, et jamais plus long que ne le dit la table.
#[test]
fn a_fresh_strip_never_outruns_the_table() {
    let table = three_bones();
    let (mut rng, mut turned) = (Rng::new(40), 0);
    for _ in 0..300 {
        let mouth = MOUTHS[rng.below(9) as usize];
        let (p, s) = (rng.below(5) as usize, rng.below(8) as usize);
        let way = [0; 3].map(|_| rng.range(-127, 127) as i8);
        let asked = spot(&table, [0, 2][rng.below(2) as usize], p, s, way);
        let mut hunt = carcass(500);
        let me = eater(PLAYER, mouth);
        let place = hunt.aim(&me, DEAD, asked).unwrap();
        // Un trou ne tire pas de lanière : sa place est la même, et sa tête ne cède pas.
        let hole = eater(PLAYER, MOUTHS[7]);
        let straight = hunt.aim(&hole, DEAD, asked).unwrap();
        let close: i32 = (place.way.iter().zip(straight.way))
            .map(|(a, b)| i32::from(*a) * i32::from(b))
            .sum();
        assert!(f64::from(close) > 0.745 * 127.0 * 127.0, "{place:?}");
        assert_eq!(
            place,
            Place {
                way: place.way,
                ..straight
            }
        );
        turned += u32::from(place.way != straight.way);

        let end = grip(&mut hunt, &me, place);
        let bite = bites(&hunt)[0];
        assert_eq!((end.place, bite.place), (place, place));
        let long = mouth.1[1];
        let whole = match mouth.2 {
            MouthShape::Hole => 0,
            MouthShape::Notch => long * 3 / 2,
            _ => long * 2,
        };
        let wanted = whole.min(5 * end.wide_mm).saturating_sub(end.long_mm);
        let strip = strip(&table, place, end.long_mm, wanted);
        assert!(bite.tear_mm <= strip.tear_mm, "{strip:?} {bite:?}");
    }
    println!("{turned} têtes ont cédé sur 300");
    assert!(turned > 10, "{turned}");
}

/// Un creux garde le sens et la longueur de sa première prise, même sous une plus grande gueule, qui garde le sien.
#[test]
fn an_open_hollow_keeps_the_way_of_its_first_grip() {
    let mut hunt = carcass(1_000);
    take(&mut hunt, &eater(PLAYER, PLAIN), flank());
    let across = Place {
        way: [0, 127, 0],
        ..flank()
    };
    let big = eater(5, WIDE);
    assert_eq!(hunt.aim(&big, DEAD, across), Ok(across));
    for _ in 0..6 {
        assert_eq!(grip(&mut hunt, &big, across).place, across);
        let [bite] = bites(&hunt)[..] else {
            panic!("un seul creux");
        };
        assert!(bite.place == flank() && bite.tear_mm <= 90, "{bite:?}");
    }
    assert_eq!(bites(&hunt)[0].tear_mm, 90);
}

/// L'empreinte que dit la prise, du premier au dernier instant, est celle de la bouchée ou de la marque qui reste.
#[test]
fn a_grip_tells_the_print_that_stays() {
    let table = three_bones();
    let thigh = |way: [i8; 3]| spot(&table, 2, 2, 0, way);
    for mouth in MOUTHS {
        for place in [flank(), thigh([0, 127, 0]), thigh([127, 0, 0])] {
            for gives in [true, false] {
                let mut hunt = carcass(500);
                let me = eater(PLAYER, mouth);
                hunt.grip(&me, DEAD, place);
                let start = hunt.grip_of(PLAYER).unwrap();
                let print = (start.wide_mm, start.long_mm, start.mouth);
                while let Some(now) = hunt.grip_of(PLAYER) {
                    assert_eq!((now.wide_mm, now.long_mm, now.mouth), print);
                    hunt.pull(0.05, &[me.shape]);
                    if !gives {
                        hunt.let_go(PLAYER);
                    }
                }
                let end = hunt.take_ends()[0];
                assert_eq!((end.wide_mm, end.long_mm, end.mouth), print);
                let bite = bites(&hunt)[0];
                assert_eq!(bite.is_mark(), !gives);
                assert_eq!((bite.wide_mm, bite.long_mm, bite.mouth), print);
            }
        }
    }
}

/// La prise dit l'empreinte bornée par l'os, jamais la mâchoire brute ; dans un creux, celle de la gueule, pas le
/// creux ; pour un refus, rien.
#[test]
fn a_grip_tells_neither_the_raw_jaw_nor_the_whole_hollow() {
    let print = |hunt: &mut Hunt, mouth: Jaw, place: Place| {
        hunt.grip(&eater(PLAYER, mouth), DEAD, place);
        let grip = hunt.grip_of(PLAYER).unwrap();
        [grip.wide_mm, grip.long_mm]
    };
    let across = spot(&three_bones(), 2, 2, 0, [127, 0, 0]);
    let [wide, long] = print(&mut carcass(500), MOUTHS[4], across);
    assert!(wide == 86 && (120..=128).contains(&long), "{wide} {long}");

    let mut hunt = carcass(500);
    take(&mut hunt, &eater(5, MOUTHS[1]), flank());
    assert_eq!(print(&mut hunt, PLAIN, flank()), [60, 90]);
    assert!(bites(&hunt)[0].wide_mm > 60);

    let far = Which { id: 99, day: 1 };
    hunt.grip(&eater(6, PLAIN), far, flank());
    let end = *hunt.take_ends().last().unwrap();
    assert!(end.is_refusal() && [end.wide_mm, end.long_mm] == [0, 0]);
}

/// Règle 5 : en travers d'une cuisse, l'empreinte ne se retourne pas ; le long, rien ne la borne. Prise sans viser :
/// la tête céderait.
#[test]
fn a_thin_limb_bounds_the_print_across_it_only() {
    let table = three_bones();
    let print = |way: [i8; 3]| {
        let mut hunt = carcass(500);
        let big = eater(PLAYER, MOUTHS[4]);
        grip(&mut hunt, &big, spot(&table, 2, 2, 0, way));
        check_prints(flesh(&hunt), &table, &[]);
        [bites(&hunt)[0].wide_mm, bites(&hunt)[0].long_mm]
    };
    // Cent soixante millimètres d'une peau à l'autre, donc 128.
    assert_eq!(print([0, 127, 0]), [86, 440]);
    let [wide, long] = print([127, 0, 0]);
    assert!(wide == 86 && (120..=128).contains(&long), "{long}");
}

/// Règle 4 quater : une bouchée neuve montre d'abord sa lanière ; remordue, elle descend d'abord, à l'os.
#[test]
fn the_same_place_bitten_again_goes_down_to_the_bone_first() {
    let table = three_bones();
    let mut hunt = carcass(1_000);
    let eater = eater(PLAYER, PLAIN);
    let (rank, ..) = gave(&take(&mut hunt, &eater, flank()));
    let first = bites(&hunt)[0];
    assert!(rank == Some(0) && first.layer == Layer::Flesh);
    assert!(
        first.tear_mm > 0 && first.deep_mm == PLAIN.1[2],
        "{first:?}"
    );
    let mut last = first;
    while last.deep_mm < 76 {
        let end = take(&mut hunt, &eater, flank());
        let now = bites(&hunt);
        assert_eq!((end.place, gave(&end).0, now.len()), (flank(), Some(0), 1));
        assert!(now[0].deep_mm > last.deep_mm, "{now:?}");
        assert!(now[0].tear_mm == last.tear_mm || now[0].deep_mm == 76);
        assert_eq!(now[0].grip_no, end.grip_no);
        last = now[0];
    }
    assert_eq!(last.layer, Layer::Bone);
    check(&hunt, &table, DEAD, &[]);
}

/// La lanière tient dans ses bornes, et n'existe pas pour une bouche en trou.
#[test]
fn a_strip_is_two_mouths_and_five_widths_at_most() {
    for (kilos, [jaw, long, gape], shape) in MOUTHS {
        let mut hunt = carcass(180);
        let eater = eater(PLAYER, (kilos, [jaw, long, gape], shape));
        for _ in 0..4 {
            hunt.aim(&eater, DEAD, flank()).unwrap();
            grip(&mut hunt, &eater, flank());
            let bite = bites(&hunt)[0];
            assert_eq!(bite.long_mm, long);
            let most = match shape {
                MouthShape::Hole => long,
                MouthShape::Notch => long * 3 / 2,
                _ => long * 2,
            };
            let whole = bite.long_mm + bite.tear_mm;
            assert!(whole <= most.min(5 * bite.wide_mm).max(long), "{bite:?}");
        }
        check_prints(flesh(&hunt), &three_bones(), &[]);
    }
}

/// Une grande gueule sur un os fin : la largeur qui compte est celle du creux, pas celle de la mâchoire.
#[test]
fn a_big_mouth_leaves_no_whiplash_on_a_thin_bone() {
    let mut table = three_bones();
    for spot in table.bones[0].spots.iter_mut().flatten() {
        // Un tronc de dix centimètres d'épaisseur.
        spot.at_mm[0] /= 4;
        spot.at_mm[1] = 700 + (spot.at_mm[1] - 700) / 4;
        spot.flesh_mm = 30;
    }
    table.bones[0].flesh_cm3 = 4_000;
    let mut hunt = hunt_on(table.clone(), 30);
    let eater = eater(PLAYER, (150, [200, 300, 100], MouthShape::Furrow));
    let thin = Place {
        at_mm: [-50, 700, 0],
        ..flank()
    };
    for turn in 0..3 {
        gave(&grip(&mut hunt, &eater, thin));
        let bite = bites(&hunt)[0];
        let whole = bite.long_mm + bite.tear_mm;
        assert!(whole <= 5 * bite.wide_mm, "{bite:?}");
        // La première fois, quatre-vingts millimètres de large, et toute la lanière permise.
        assert!(turn > 0 || bite.wide_mm == 80 && whole > 350, "{bite:?}");
    }
}

/// Règle 9 : l'os reste. Une prise sur l'os racle la chair autour et cède, tant que cet os a des grammes.
#[test]
fn a_grip_on_bone_scrapes_what_is_around_it() {
    let table = three_bones();
    let mut hunt = carcass(60);
    let eater = eater(PLAYER, PLAIN);
    let (mut scraped, mut thin) = (0, vec![0; 3]);
    while flesh(&hunt).bone_g(0).unwrap()[0] > 0 {
        let end = grip(&mut hunt, &eater, flank());
        assert!(gave(&end).2 > 0);
        check(&hunt, &table, DEAD, &thin);
        let lean = flesh(&hunt).lean_pm().to_vec();
        if end.layer == Layer::Bone {
            scraped += 1;
            assert!(lean[0] > thin[0] || bites(&hunt)[0].grip_no == end.grip_no);
        }
        thin = lean;
    }
    assert!(scraped > 5 && thin[0] == 1_000, "{scraped}");
}

/// Un creux plein est une place vidée. Bouche fixe : tant qu'il reste une place libre sur l'os ou chez ses
/// voisins, chaque prise change un creux. Ensuite seulement, la maigreur seule.
#[test]
fn every_grip_shows_while_a_place_is_free() {
    let table = three_bones();
    for mouth in [PLAIN, MOUTHS[1], MOUTHS[6], MOUTHS[7]] {
        let eater = eater(PLAYER, mouth);
        let mut hunt = carcass(180);
        let (mut seen, mut slid, mut lean) = (0, 0, 0);
        // Quand l'os visé est vide, la gueule s'en va : la suite est l'affaire des essais d'après.
        while flesh(&hunt).bone_g(0).unwrap()[0] > 0 {
            let (was, thin) = (bites(&hunt), flesh(&hunt).lean_pm().to_vec());
            let place = hunt.aim(&eater, DEAD, flank()).unwrap();
            slid += u32::from(place != flank());
            grip(&mut hunt, &eater, place);
            check(&hunt, &table, DEAD, &thin);
            check_prints(flesh(&hunt), &table, &was);
            if bites(&hunt) == was {
                assert_eq!(place, flank(), "glisser sans rien montrer");
                lean += 1;
            } else {
                assert!(lean == 0 || place == flank(), "{lean}");
                seen += 1;
            }
        }
        println!("{mouth:?} : {seen} prises visibles, {slid} glissées, {lean} de maigreur");
        assert!(seen > 8 && slid > 4 && seen > lean);
    }
}

/// Les côtes remontent : au flanc, une chair de trois centimètres. L'os est atteint dès la première prise, les
/// suivantes trouvent une place, et tout se vide.
#[test]
fn a_thin_hide_is_bitten_to_the_bone_at_once_and_still_empties() {
    let mut table = three_bones();
    for spot in table.bones[0].spots.iter_mut().flatten() {
        spot.flesh_mm = 30;
    }
    table.bones[0].flesh_cm3 = 28_000;
    for mouth in [PLAIN, MOUTHS[1], MOUTHS[3]] {
        let mut hunt = hunt_on(table.clone(), 180);
        let eater = eater(PLAYER, mouth);
        let (mut grips, mut places, mut thin) = (0, Vec::new(), vec![0; 3]);
        while left(&hunt) > 0 {
            let was = bites(&hunt);
            let end = take(&mut hunt, &eater, flank());
            gave(&end);
            check(&hunt, &table, DEAD, &thin);
            check_prints(flesh(&hunt), &table, &was);
            thin = flesh(&hunt).lean_pm().to_vec();
            if grips == 0 {
                assert_eq!(bites(&hunt)[0].layer, Layer::Bone);
            }
            if !places.contains(&end.place) {
                places.push(end.place);
            }
            grips += 1;
            assert!(grips < 400);
        }
        println!("{mouth:?} : {grips} prises, {} places", places.len());
        assert!(places.len() > 5);
    }
}

#[test]
fn twenty_four_at_most_and_the_new_one_is_under_the_mouth() {
    let table = three_bones();
    let mut rng = Rng::new(24);
    let mut hunt = carcass(2_000);
    let eater = eater(PLAYER, MOUTHS[7]);
    let (mut full, mut thin) = (0, Vec::new());
    for _ in 0..200 {
        let (p, s) = (rng.below(PLACES as u32), rng.below(SECTORS as u32));
        let bone = [0, 2][rng.below(2) as usize];
        let asked = spot(&table, bone, p as usize, s as usize, [0; 3]);
        let was = bites(&hunt);
        let end = take(&mut hunt, &eater, asked);
        let now = bites(&hunt);
        check(&hunt, &table, DEAD, &thin);
        thin = flesh(&hunt).lean_pm().to_vec();
        let under = now[usize::from(gave(&end).0.unwrap())];
        if was.len() == MOST_MOUTHFULS && under.place == end.place && !was.contains(&under) {
            full += 1;
            assert_eq!(under.grip_no, end.grip_no);
            // Une case rendue, une fondue sur place : les autres n'ont pas bougé.
            let moved = was.iter().zip(&now).filter(|(a, b)| a != b).count();
            assert!(moved <= 2, "{moved}");
        }
    }
    assert!(full > 20, "{full}");
}

/// La couche d'un creux dit le fond qu'il a atteint, d'où qu'il y arrive : neuf, remordu, élargi ou fondu.
#[test]
fn the_layer_of_a_hollow_says_how_deep_it_went() {
    let table = three_bones();
    let mut hunt = carcass(4_000);
    let mut rng = Rng::new(54);
    let [mut bitten, mut widened, mut fused] = [0; 3];
    for _ in 0..600 {
        if left(&hunt) == 0 {
            hunt = carcass(4_000);
        }
        let mouth = MOUTHS[rng.below(9) as usize];
        let eater = eater(PLAYER, mouth);
        let (p, s) = (rng.below(5) as usize, rng.below(8) as usize);
        let asked = spot(&table, [0, 2][rng.below(2) as usize], p, s, [0; 3]);
        let was = bites(&hunt);
        let end = take(&mut hunt, &eater, asked);
        check(&hunt, &table, DEAD, &[]);
        let now = bites(&hunt);
        let under = gave(&end).0.map(usize::from);
        for (rank, (old, new)) in was.iter().zip(&now).enumerate() {
            let down = old.layer == Layer::Flesh && new.layer == Layer::Bone;
            if old.place != new.place {
                // La case rendue par une fusion.
            } else if Some(rank) == under {
                bitten += u32::from(down);
                widened += u32::from(new.layer == Layer::Bone && new.wide_mm > old.wide_mm);
            } else if old != new {
                fused += u32::from(down);
            }
        }
    }
    println!("{bitten} remordus, {widened} élargis, {fused} fondus");
    assert!(bitten > 3 && widened > 3 && fused > 3);
}

// ---------------------------------------------------------------- les grammes et la maigreur

/// De la proie de 20 kg à la bête de 500 : aucune prise refusée avant la fin, et rien ne reste ensuite, ni
/// grammes, ni chair qui paraisse pleine.
#[test]
fn grams_and_flesh_run_out_together() {
    let table = three_bones();
    for kilos in [20, 180, 500] {
        for mouths in [&MOUTHS[1..2], &MOUTHS[7..8], &MOUTHS[..]] {
            let mut hunt = carcass(kilos);
            let mut rng = Rng::new(kilos);
            let (mut given, mut grips, mut thin) = (0, 0, Vec::new());
            while left(&hunt) > 0 {
                let mouth = mouths[rng.below(mouths.len() as u32) as usize];
                let eater = eater(PLAYER, mouth);
                let place = hunt.any_place(&eater, DEAD).unwrap();
                given += gave(&grip(&mut hunt, &eater, place)).2;
                check(&hunt, &table, DEAD, &thin);
                thin = flesh(&hunt).lean_pm().to_vec();
                grips += 1;
                assert!(grips < 2_000);
            }
            assert_eq!((given, &thin[..]), (kilos * 1_000, &[1_000; 3][..]));
            let eater = eater(PLAYER, PLAIN);
            assert_eq!(hunt.aim(&eater, DEAD, flank()), Err(Why::Emptied));
            assert!(!hunt.has_place(&eater, DEAD));
            assert_eq!(refused(&mut hunt, &eater, DEAD, flank()), Why::Emptied);
        }
    }
}

/// Une patte couchée sur tous ses points donne sa chair aux bouchées du tronc, à travers l'attache.
#[test]
fn a_limb_out_of_reach_feeds_the_mouth_next_to_it() {
    let mut table = three_bones();
    for spot in table.bones[2].spots.iter_mut().flatten() {
        spot.grounded = [true; 2];
    }
    let mut hunt = hunt_on(table.clone(), 60);
    let eater = eater(PLAYER, PLAIN);
    while left(&hunt) > 0 {
        let end = take(&mut hunt, &eater, spot(&table, 2, 2, 0, [0; 3]));
        assert!(end.place.bone == 0 && gave(&end).2 > 0);
        check(&hunt, &table, DEAD, &[]);
    }
}

/// Le creux d'un os vidé ne capte pas les prises d'à côté : ses voisins ont encore de la chair à montrer.
#[test]
fn the_hollow_of_an_emptied_bone_catches_no_bite() {
    let table = three_bones();
    let eater = eater(PLAYER, PLAIN);
    for start in 0..PLACES * SECTORS {
        // La cuisse vidée, en commençant par chacun de ses points.
        let mut hunt = carcass(500);
        let first = spot(&table, 2, start / SECTORS, start % SECTORS, [0; 3]);
        while flesh(&hunt).bone_g(2).unwrap()[0] > 0 {
            take(&mut hunt, &eater, first);
        }
        let (was, left) = (bites(&hunt), flesh(&hunt).bone_g(0).unwrap()[0]);
        // Puis le tronc, partout autour de la racine de la cuisse.
        for along_pm in (0..=400).step_by(50) {
            for turn_pm in (0..1_000).step_by(50) {
                let trunk = Place {
                    bone: 0,
                    along_pm,
                    turn_pm,
                    at_mm: table.bones[0].near(along_pm, turn_pm).unwrap().at_mm,
                    way: [0; 3],
                };
                let mut hunt = hunt.clone();
                gave(&take(&mut hunt, &eater, trunk));
                assert_ne!(bites(&hunt), was, "{first:?} {trunk:?}");
                assert!(flesh(&hunt).bone_g(0).unwrap()[0] < left);
            }
        }
    }
}

/// Le sens de la gueule est à plat sur la peau, d'où qu'il vienne, et ne bouge plus ensuite.
#[test]
fn the_way_of_a_mouth_never_points_into_the_body() {
    let hunt = carcass(180);
    let eater = eater(PLAYER, PLAIN);
    let aim = |way: [i8; 3]| {
        let place = hunt.aim(&eater, DEAD, Place { way, ..flank() });
        place.unwrap().way
    };
    // Au flanc, la peau regarde vers les x : droit dedans, la règle suit l'os ; en biais, elle redresse.
    assert_eq!(aim([127, 0, 0]), [0, 0, 127]);
    assert_eq!(aim([-90, 0, 90]), [0, 0, 127]);
    assert_eq!(aim([90, 90, 0]), [0, 127, 0]);
    let mut rng = Rng::new(3);
    for _ in 0..1_000 {
        let way = [0; 3].map(|_| rng.range(-127, 127) as i8);
        let flat = aim(way);
        assert!(flat[0].abs() <= 1, "{way:?} {flat:?}");
        assert_eq!(aim(flat), flat);
    }
}

/// Au bout d'un os, la peau s'arrondit ; juste avant, elle est encore droite. Le tronc, de dos puis de flanc.
#[test]
fn a_mouth_follows_the_skin_around_the_end_of_a_bone() {
    let hunt = carcass(180);
    let eater = eater(PLAYER, PLAIN);
    let aim = |turn_pm: u16, at_mm: [i16; 3], way: [i8; 3]| {
        let asked = Place {
            bone: 0,
            along_pm: 1_000,
            turn_pm,
            at_mm,
            way,
        };
        let place = hunt.aim(&eater, DEAD, asked).unwrap();
        assert_eq!((place.at_mm, place.turn_pm), (at_mm, turn_pm));
        let mut hunt = hunt.clone();
        hunt.grip(&eater, DEAD, place);
        assert_eq!(hunt.grip_of(PLAYER).unwrap().place, place);
        place.way.map(i32::from)
    };
    // La peau y regarde vers le haut et vers l'avant : la gueule posée vers le haut le reste.
    let out = [0, 150, 120];
    let [_, up, ahead] = aim(0, [0, 850, 440], [0, 127, 0]);
    assert!(up > 60 && ahead < 0, "{up} {ahead}");
    // Sur le tube, même après la dernière place de la table.
    for z in [321, 360, 400] {
        assert_eq!(aim(750, [-200, 700, z], [0, 0, 127]), [0, 0, 127]);
        assert_eq!(aim(750, [-200, 700, z], [0, 127, 0]), [0, 127, 0]);
    }
    let mut rng = Rng::new(5);
    for _ in 0..1_000 {
        let way = aim(0, [0, 850, 440], [0; 3].map(|_| rng.range(-127, 127) as i8));
        let deep: i32 = way.iter().zip(out).map(|(a, b)| a * b).sum();
        assert!(deep.abs() <= 2 * 192, "{way:?}");
        assert!((125 * 125..=129 * 129).contains(&way.iter().map(|v| v * v).sum::<i32>()));
    }
}

/// Un os qui s'affine : la gueule que rend `aim` est celle que `grip` garde, et elle suit la pente de la peau.
#[test]
fn a_mouth_aimed_at_a_cone_does_not_turn_at_the_touch() {
    let mut table = three_bones();
    for (place, row) in table.bones[0].spots.iter_mut().enumerate() {
        // De 200 à 40 mm de rayon : une pente de quatorze degrés.
        let size = |v: i16| v * (5 - place as i16) / 5;
        for spot in row {
            spot.at_mm = [
                size(spot.at_mm[0]),
                700 + size(spot.at_mm[1] - 700),
                spot.at_mm[2],
            ];
            spot.flesh_mm = 20;
        }
    }
    let hunt = hunt_on(table.clone(), 180);
    let eater = eater(PLAYER, PLAIN);
    let (mut rng, mut straight) = (Rng::new(9), 0);
    for turn in 0..4_000 {
        let (along_pm, turn_pm) = (rng.range(0, 1_000) as i16, rng.below(1_000) as u16);
        let mut at_mm = table.bones[0].near(along_pm, turn_pm).unwrap().at_mm;
        let mut way = [0; 3];
        if turn % 2 == 1 {
            at_mm = at_mm.map(|v| v + rng.range(-50, 50) as i16);
            way = way.map(|_| rng.range(-127, 127) as i8);
        }
        let asked = Place {
            bone: 0,
            along_pm,
            turn_pm,
            at_mm,
            way,
        };
        let Ok(place) = hunt.aim(&eater, DEAD, asked) else {
            continue;
        };
        let mut hunt = hunt.clone();
        hunt.grip(&eater, DEAD, place);
        assert_eq!(hunt.grip_of(PLAYER).unwrap().place, place, "{asked:?}");
        if turn % 2 == 0 && place.at_mm == at_mm {
            straight += 1;
            // Sans sens donné, celui de l'os, d'où la tête peut céder de côté. Cédée ou non, elle suit la
            // peau : 40 mm vers le milieu de l'os pour 160 le long.
            let [x, y, z] = place.way.map(f64::from);
            let [out_x, out_y] = [at_mm[0], at_mm[1] - 700].map(f64::from);
            let slope = -(x * out_x + y * out_y) / out_x.hypot(out_y) / z;
            assert!((slope - 0.25).abs() < 0.03, "{slope} {place:?}");
        }
    }
    assert!(straight > 1_000, "{straight}");
}

#[test]
fn a_place_on_the_ground_or_off_the_skin_is_never_taken() {
    let table = three_bones();
    let hunt = carcass(180);
    let eater = eater(PLAYER, PLAIN);
    // Le flanc gauche est posé : la gueule glisse à côté, jamais dessous.
    let down = spot(&table, 0, 2, 2, [0, 0, 127]);
    let place = hunt.aim(&eater, DEAD, down).unwrap();
    assert!(place.bone == 0 && place.turn_pm != 250);
    let wrong: [fn(&mut Place); 6] = [
        |p| p.at_mm[0] -= 134,
        |p| p.bone = 1,
        |p| p.bone = 3,
        |p| p.turn_pm = 1_000,
        |p| p.along_pm = 1_001,
        |p| p.along_pm = -1,
    ];
    for change in wrong {
        let mut place = flank();
        change(&mut place);
        assert_eq!(hunt.aim(&eater, DEAD, place), Err(Why::Place));
    }
    // À un tiers de l'épaisseur, soit 133 mm, elle tient encore.
    let mut near = flank();
    near.at_mm[0] -= 133;
    assert_eq!(hunt.aim(&eater, DEAD, near), Ok(near));
    // Sans direction, la gueule suit l'os.
    let plain = Place {
        way: [0; 3],
        ..flank()
    };
    assert_eq!(hunt.aim(&eater, DEAD, plain), Ok(flank()));
}

#[test]
fn a_bigger_mouth_eats_faster_between_half_and_double() {
    let factors = MOUTHS.map(|mouth| bare_factor_pm(&feeder(mouth).mouth, mouth.0 * 1_000));
    println!("facteurs, en millièmes : {factors:?}");
    let [low, high] = FACTOR_PM;
    assert!(factors.iter().all(|f| (low..=high).contains(f)));
    // Le lévrier et l'ours devant la hyène, la hyène devant la trompe.
    assert!(factors[4] > factors[3] && factors[1] > factors[3] && factors[3] > factors[5]);

    // Sur la peau intacte ou au fond d'un creux, autant de grammes : le facteur ignore les creux.
    let mut hunt = carcass(500);
    let eater = eater(PLAYER, MOUTHS[1]);
    let [one, two, three] = [0; 3].map(|_| gave(&grip(&mut hunt, &eater, flank())).2);
    assert!(one == two && two == three && bites(&hunt)[0].layer == Layer::Bone);
}

/// Les 21 espèces qui mangent de la chair (`bouches.tsv` de `dir-creatures`, 1/01/2027) : masse en grammes,
/// puis mâchoire, longueur et ouverture en mm, et leur numéro.
#[rustfmt::skip]
const EATERS: [(u64, [u16; 3], MouthShape); 21] = [
    (62_249, [22, 144, 60], MouthShape::Notch), // 00
    (25_713, [83, 146, 61], MouthShape::Furrow), // 02
    (394_320, [149, 256, 107], MouthShape::Furrow), // 04
    (145_418, [52, 167, 70], MouthShape::Furrow), // 06
    (56_099, [29, 84, 35], MouthShape::Hole), // 09
    (221_925, [81, 169, 71], MouthShape::Furrow), // 14
    (270_777, [179, 322, 134], MouthShape::Furrow), // 15
    (82_928, [85, 139, 58], MouthShape::Furrow), // 19
    (300_520, [43, 94, 39], MouthShape::Notch), // 21
    (61_872, [78, 111, 46], MouthShape::Crescent), // 23
    (318_108, [97, 109, 45], MouthShape::Incisors), // 24
    (315_048, [152, 250, 104], MouthShape::Furrow), // 32
    (324_826, [111, 238, 99], MouthShape::Furrow), // 33
    (228_101, [165, 256, 107], MouthShape::Furrow), // 36
    (38_745, [89, 81, 34], MouthShape::Incisors), // 39
    (204_141, [191, 127, 53], MouthShape::Crescent), // 42
    (658_249, [284, 194, 81], MouthShape::Crescent), // 43
    (20_472, [57, 57, 24], MouthShape::Hole), // 46
    (276_819, [166, 143, 60], MouthShape::Crescent), // 47
    (218_211, [104, 91, 38], MouthShape::Crescent), // 48
    (281_373, [72, 440, 183], MouthShape::Furrow), // 49
];

/// La médiane garde la constante, et un quart au plus touchent une borne.
#[test]
fn the_median_of_the_real_mouths() {
    let mut factors = EATERS.map(|(mass_g, size, shape)| {
        let mouth = feeder((1, size, shape)).mouth;
        bare_factor_pm(&mouth, mass_g)
    });
    factors.sort_unstable();
    let edge = factors.iter().filter(|f| FACTOR_PM.contains(f)).count();
    println!("{factors:?}, {edge} sur une borne");
    assert!((990..=1_010).contains(&factors[10]), "{}", factors[10]);
    assert!(4 * edge <= factors.len());
}

// ---------------------------------------------------------------- la prise

/// Règle 8. Ce qu'il y a sous les dents au départ se garde pendant la prise, et se lit encore après elle.
#[test]
fn the_tugs_follow_what_is_under_the_teeth() {
    let mut thick = three_bones();
    thick.bones[0].thick = true;
    let tugs = |table: &FleshTable, kilos: u64| {
        let mut hunt = hunt_on(table.clone(), kilos);
        let eater = eater(PLAYER, PLAIN);
        let mut told = Vec::new();
        while bites(&hunt).is_empty() || told.len() < 12 {
            hunt.grip(&eater, DEAD, flank());
            let start = hunt.grip_of(PLAYER).unwrap();
            let mut last = start;
            while let Some(now) = hunt.grip_of(PLAYER) {
                assert_eq!((now.layer, now.thick), (start.layer, start.thick));
                assert!((now.tug, now.pull_pm) >= (last.tug, last.pull_pm) && now.tug < now.tugs);
                last = now;
                hunt.ends(0.05, &[eater.shape]);
            }
            let end = hunt.end_of(PLAYER).unwrap();
            assert_eq!((end.layer, end.thick), (start.layer, start.thick));
            assert_eq!((end.tug, end.tugs), (start.tugs - 1, start.tugs));
            told.push((start.tugs, start.layer, start.thick));
            swallow(&mut hunt);
        }
        told
    };
    for (table, kilos, skin, open) in [
        (&three_bones(), 180, 2, 1),
        (&thick, 180, 3, 1),
        // Une bouchée sous un deux-centième de la carcasse : un de plus, et quatre au plus.
        (&three_bones(), 900, 3, 2),
        (&thick, 900, 4, 2),
    ] {
        let hide = table.bones[0].thick;
        let told = tugs(table, kilos);
        assert_eq!(told[0], (skin, Layer::Skin, hide));
        for now in &told[1..] {
            // Une peau épaisse ne compte que sous les dents.
            assert!(now.0 == open && now.1 != Layer::Skin && !now.2);
        }
        assert_eq!(told.last().unwrap().1, Layer::Bone);
    }
}

/// Dérangé, il ne retire rien et laisse ses dents. Une marque n'ouvre rien, et cède sa case.
#[test]
fn a_disturbed_eater_takes_nothing_and_leaves_its_teeth() {
    let table = three_bones();
    let mut hunt = carcass(180);
    let eater = eater(PLAYER, PLAIN);
    for turn in 0..30usize {
        let place = spot(
            &table,
            turn % 2 * 2,
            turn % PLACES,
            [0, 1, 3, 4][turn % 4],
            [0; 3],
        );
        let no = hunt.grip(&eater, DEAD, place);
        assert_eq!(
            hunt.grip_of(PLAYER).unwrap().tugs,
            2,
            "une marque n'ouvre rien"
        );
        hunt.ends(0.2, &[eater.shape]);
        assert!(hunt.let_go(PLAYER) && !hunt.let_go(PLAYER));
        let end = hunt.take_ends()[0];
        assert_eq!((end.tug, end.tugs), (0, 2));
        let mark = (turn < 24).then_some(turn as u8);
        let why = Why::Released;
        assert_eq!((end.grip_no, end.fate), (no, Fate::LetGo { mark, why }));
        swallow(&mut hunt);
    }
    let marks = bites(&hunt);
    assert!(marks.len() == 24 && marks.iter().all(Mouthful::is_mark));
    assert!(marks
        .iter()
        .all(|m| m.wide_mm > 0 && m.tear_mm == 0 && m.layer == Layer::Skin));
    assert_eq!(
        (left(&hunt), flesh(&hunt).lean_pm()),
        (180_000, &[0; 3][..])
    );
    // Une vraie bouchée prend la case de la plus ancienne.
    let (rank, ..) = gave(&take(&mut hunt, &eater, flank()));
    assert_eq!(rank, Some(0));
    assert_eq!(bites(&hunt)[1..], marks[1..]);
}

/// 0,9 s par à-coup, 3 s entre deux, à toute cadence : les mêmes bouchées, aux mêmes instants.
#[test]
fn the_frame_rate_changes_neither_the_time_nor_the_bites() {
    assert_eq!((TUG, SWALLOW), (900_000, 3_000_000));
    let play = |rate: u32| {
        let mut hunt = carcass(180);
        let eaters = [eater(PLAYER, PLAIN), eater(5, MOUTHS[3])];
        let mut told = Vec::new();
        for image in 0..40 * rate {
            // Une prise toutes les dix secondes, sur une image commune à toutes les cadences.
            if image % (10 * rate) == 0 {
                for eater in &eaters {
                    let place = hunt.any_place(eater, DEAD).unwrap();
                    hunt.grip(eater, DEAD, place);
                }
            }
            for end in hunt.ends(1.0 / rate as f32, &eaters.map(|e| e.shape)) {
                told.push((f64::from(image + 1) / f64::from(rate), end));
            }
        }
        (flesh(&hunt).clone(), told)
    };
    let slow = play(5);
    assert_eq!(slow, play(5));
    assert_eq!(slow.1.len(), 8);
    for rate in [25, 40, 125] {
        let (body, told) = play(rate);
        assert_eq!(body, slow.0, "{rate}");
        for ((at, end), (then, same)) in told.iter().zip(&slow.1) {
            assert!(end == same && (at - then).abs() <= 0.2, "{at} {then}");
        }
    }
    // Deux à-coups : 1,8 s, pas une image de moins ; puis trois secondes, de l'instant où elle a cédé.
    let mut hunt = carcass(180);
    let eater = eater(PLAYER, PLAIN);
    hunt.grip(&eater, DEAD, flank());
    for _ in 0..17 {
        assert_eq!(hunt.ends(0.1, &[eater.shape]), []);
    }
    assert_eq!(hunt.ends(0.15, &[eater.shape]).len(), 1);
    for _ in 0..29 {
        hunt.ends(0.1, &[]);
    }
    assert_eq!(refused(&mut hunt, &eater, DEAD, flank()), Why::Busy);
    hunt.ends(0.05, &[]);
    assert!(hunt.can_grip(PLAYER));
}

#[test]
fn a_grip_checks_who_eats_and_from_where() {
    let me = eater(PLAYER, PLAIN);
    let moved = |z: i32, heading: f32| Eater {
        shape: Shape {
            at: Vec2 { x: 0, y: z },
            heading,
            ..me.shape
        },
        ..me
    };
    // Le museau à 0,6 m devant ; le bord à 0,6 m ; la portée, 0,3 m et 0,6 fois la hanche.
    for (z, heading, takes) in [
        (1_200 + 590, PI, true),
        (1_200 + 620, PI, false),
        (1_300, PI + 0.8, true),
        (1_300, PI + 1.9, false),
        (1_300, 0.0, false),
    ] {
        let mut hunt = carcass(180);
        let eater = moved(z, heading);
        assert_eq!(hunt.is_in_reach(&eater, DEAD), takes, "{z} {heading}");
        if takes {
            hunt.grip(&eater, DEAD, flank());
            assert!(hunt.grip_of(PLAYER).is_some());
        } else {
            assert_eq!(refused(&mut hunt, &eater, DEAD, flank()), Why::Far);
        }
    }
    // Pour garder, une fois et demie la portée, sans regarder le cap.
    for (z, heading, keeps) in [
        (1_200 + 880, PI, true),
        (1_200 + 920, PI, false),
        (600 + 100, 0.0, true),
    ] {
        let mut hunt = carcass(180);
        hunt.grip(&me, DEAD, flank());
        let told = hunt.ends(0.1, &[moved(z, heading).shape]);
        assert_eq!(hunt.grip_of(PLAYER).is_some(), keeps, "{z}");
        let far = Fate::LetGo {
            mark: Some(0),
            why: Why::Far,
        };
        assert!(keeps || told[0].fate == far);
    }
    let mut hunt = carcass(180);
    let mut grazer = me;
    grazer.feeder.eats_flesh = false;
    assert_eq!(refused(&mut hunt, &grazer, DEAD, flank()), Why::Diet);
    for on in [Which { day: 2, ..DEAD }, Which { id: 9, ..DEAD }] {
        assert_eq!(refused(&mut hunt, &me, on, flank()), Why::Gone);
    }
    let lost = Place {
        at_mm: [0; 3],
        ..flank()
    };
    assert_eq!(refused(&mut hunt, &me, DEAD, lost), Why::Place);
    // Un second appel ne casse pas la prise en cours.
    let no = hunt.grip(&me, DEAD, flank());
    assert!(hunt.grip(&me, DEAD, lost) == no && hunt.grip_of(PLAYER).is_some());
    // Aucun refus n'a rien pris.
    assert_eq!((left(&hunt), bites(&hunt).len()), (180_000, 0));
}

#[test]
fn without_a_table_there_is_no_grip_and_a_late_one_serves() {
    let me = eater(PLAYER, PLAIN);
    let mut hunt = Hunt::new();
    hunt.lay_down(dead(DEAD, 1_000), NOWHERE);
    assert_eq!(refused(&mut hunt, &me, DEAD, flank()), Why::Unknown);
    assert_eq!(hunt.nearest_flesh(Vec2::default(), 9_000, |_| true), None);
    let mut wrong = three_bones();
    wrong.bones.clear();
    assert!(!hunt.set_species(SPECIES, feeder(PLAIN), Some(Arc::new(wrong))));
    let before = flesh(&hunt).count();
    assert!(hunt.set_species(SPECIES, feeder(PLAIN), Some(Arc::new(three_bones()))));
    assert!(flesh(&hunt).count() > before);
    gave(&take(&mut hunt, &me, flank()));
    // Un mangeur : l'espèce d'une bête, le numéro d'un joueur.
    let beast = hunt.eater(&shape(5), SPECIES).unwrap();
    assert_eq!(beast.feeder, feeder(PLAIN));
    assert_eq!(hunt.eater(&shape(PLAYER), SPECIES), None);
    hunt.set_player(PLAYER, feeder(MOUTHS[8]));
    let player = hunt.eater(&shape(PLAYER), SPECIES).unwrap();
    assert_eq!(player.feeder, feeder(MOUTHS[8]));
}

/// Chaque prise finit une fois, une seule, quoi qu'il arrive à la carcasse ou au mangeur.
#[test]
fn a_grip_ends_once_whatever_happens() {
    let me = eater(PLAYER, PLAIN);
    let sixteen = |h: &mut Hunt| {
        for id in 100..116 {
            h.lay_down(dead(Which { id, day: 1 }, 5_000), NOWHERE);
        }
    };
    type Happens<'a> = &'a dyn Fn(&mut Hunt);
    let cases: [(Happens, Why); 7] = [
        (&|h| h.dawn(2, NOWHERE), Why::Gone),
        (&|h| h.dawn(0, NOWHERE), Why::Gone),
        // Le même numéro, tué de nouveau.
        (&|h| h.lay_down(dead(DEAD, 5_000), NOWHERE), Why::Gone),
        // Une dix-septième : la plus ancienne s'en va.
        (&sixteen, Why::Gone),
        (&|h| assert!(h.open_jaws(PLAYER)), Why::Released),
        (&|h| assert!(h.let_go(PLAYER)), Why::Released),
        // Le mangeur est tué.
        (
            &|h| h.lay_down(dead(Which { id: PLAYER, day: 1 }, 5_000), NOWHERE),
            Why::Hurt,
        ),
    ];
    for (case, (happens, why)) in cases.into_iter().enumerate() {
        let mut hunt = carcass(180);
        let no = hunt.grip(&me, DEAD, flank());
        hunt.ends(0.1, &[me.shape]);
        assert_eq!(hunt.end_of(PLAYER), None);
        happens(&mut hunt);
        assert_eq!(hunt.grip_of(PLAYER), None, "{case}");
        // Dans la file, une fois, d'où que vienne la fin.
        let told = hunt.take_ends();
        assert_eq!(told.len(), 1, "{case}");
        let end = told[0];
        assert_eq!((end.tug, end.tugs), (0, 2));
        let mark = (why != Why::Gone).then_some(0);
        assert_eq!(
            (end.grip_no, end.fate),
            (no, Fate::LetGo { mark, why }),
            "{case}"
        );
        for _ in 0..40 {
            assert_eq!(hunt.ends(0.1, &[me.shape]), [], "{case}");
        }
        assert_eq!(hunt.end_of(PLAYER), Some(&end), "{case}");
    }

    // Deux mangeurs, une bouchée : au même instant, le plus petit numéro la prend, l'autre lâche sans marque.
    let mut hunt = carcass(1);
    let eaters = [eater(7, PLAIN), eater(5, PLAIN)];
    hunt.grip(&eaters[0], DEAD, flank());
    let back = spot(&three_bones(), 0, 4, 0, [0; 3]);
    hunt.grip(&eaters[1], DEAD, back);
    let mut told = Vec::new();
    for _ in 0..30 {
        told.extend(hunt.ends(0.1, &eaters.map(|e| e.shape)));
    }
    assert!(told.len() == 2 && told[0].eater == 5 && gave(&told[0]).2 == 1_000);
    let nothing = Fate::LetGo {
        mark: None,
        why: Why::Emptied,
    };
    assert_eq!((told[1].eater, told[1].fate), (7, nothing));
    assert_eq!(bites(&hunt).len(), 1);
}

/// Un refus ne vit que dans la file : le premier comme les suivants, avant comme après une vraie fin.
#[test]
fn a_refusal_never_hides_a_real_end() {
    let me = eater(PLAYER, PLAIN);
    let mut hunt = carcass(500);
    for _ in 0..3 {
        let on = Which { id: 99, day: 1 };
        assert_eq!(refused(&mut hunt, &me, on, flank()), Why::Gone);
        assert_eq!(hunt.end_of(PLAYER), None);
    }
    let no = hunt.grip(&me, DEAD, flank());
    for _ in 0..40 {
        hunt.pull(0.1, &[me.shape]);
    }
    // La touche est restée tenue : la prise suivante est refusée avant toute lecture.
    let refused = hunt.grip(&me, DEAD, flank());
    let shown = *hunt.end_of(PLAYER).unwrap();
    assert!(shown.grip_no == no && gave(&shown).2 > 0);
    let told = hunt.take_ends();
    assert_eq!(told.len(), 2);
    assert_eq!(told[0], shown);
    assert!(!told[0].is_refusal() && told[1].is_refusal());
    assert_eq!(told[1].grip_no, refused);
    assert_eq!(hunt.take_ends(), []);

    // Personne ne lit : la file reste courte, et ce sont les refus qui s'oublient.
    swallow(&mut hunt);
    hunt.grip(&me, DEAD, flank());
    assert!(hunt.let_go(PLAYER));
    for _ in 0..1_000 {
        hunt.grip(&me, DEAD, flank());
    }
    let told = hunt.take_ends();
    assert!(told.len() <= 256 && !told[0].is_refusal());
}

/// Mordre au fond du creux d'un os vidé : plus rien ne se creuse, mais la gueule sent la chair ouverte.
#[test]
fn the_bottom_of_an_emptied_hollow_is_open_flesh() {
    let mut hunt = carcass(180);
    let eater = eater(PLAYER, PLAIN);
    let thigh = spot(&three_bones(), 2, 2, 0, [0; 3]);
    grip(&mut hunt, &eater, thigh);
    while flesh(&hunt).bone_g(2).unwrap()[0] > 0 {
        grip(&mut hunt, &eater, thigh);
    }
    let bottom = bites(&hunt)[0].layer;
    assert_ne!(bottom, Layer::Skin);
    let end = grip(&mut hunt, &eater, thigh);
    assert_eq!((end.layer, end.tugs, end.thick), (bottom, 1, false));
}

/// Lâcher au deuxième à-coup : la fin dit lequel.
#[test]
fn a_release_says_at_which_tug() {
    let mut hunt = carcass(180);
    let me = eater(PLAYER, PLAIN);
    for (images, tug) in [(5, 0), (10, 1)] {
        hunt.grip(&me, DEAD, flank());
        for _ in 0..images {
            assert_eq!(hunt.ends(0.1, &[me.shape]), []);
        }
        assert!(hunt.let_go(PLAYER));
        let end = hunt.take_ends()[0];
        assert_eq!((end.tug, end.tugs), (tug, 2));
        swallow(&mut hunt);
    }
}

/// Un joueur sans corps dans l'image ne mange pas de loin ; une bête, dont le groupe peut manquer, tient.
#[test]
fn a_player_without_a_body_lets_go() {
    for (id, keeps) in [(PLAYER, false), (5, true)] {
        let mut hunt = carcass(180);
        let me = eater(id, PLAIN);
        hunt.grip(&me, DEAD, flank());
        assert_eq!(hunt.ends(0.1, &[me.shape]), []);
        let told = hunt.ends(0.1, &[]);
        assert_eq!(hunt.grip_of(id).is_some(), keeps);
        let why = Why::Far;
        let gone = Fate::LetGo { mark: Some(0), why };
        assert!(keeps && told.is_empty() || told.len() == 1 && told[0].fate == gone);
    }
}

/// Lâcher ne dispense pas d'avaler : trois secondes, comme après une bouchée.
#[test]
fn whoever_lets_go_waits_as_long_as_whoever_eats() {
    let mut hunt = carcass(180);
    let me = eater(PLAYER, PLAIN);
    hunt.grip(&me, DEAD, flank());
    hunt.ends(0.1, &[me.shape]);
    assert!(hunt.let_go(PLAYER));
    hunt.take_ends();
    for _ in 0..29 {
        hunt.pull(0.1, &[me.shape]);
        assert!(!hunt.can_grip(PLAYER));
        assert_eq!(refused(&mut hunt, &me, DEAD, flank()), Why::Busy);
    }
    hunt.pull(0.15, &[me.shape]);
    assert!(hunt.can_grip(PLAYER));
}

/// Une carcasse, c'est un numéro et un jour : rien ne passe de l'une à l'autre, et le compteur ne repart pas.
#[test]
fn a_number_that_comes_back_has_a_whole_body() {
    let mut hunt = carcass(180);
    let me = eater(PLAYER, PLAIN);
    let first = take(&mut hunt, &me, flank());
    hunt.advance(90);
    assert_eq!(flesh(&hunt).age(), 90);
    let count = flesh(&hunt).count();
    assert!(hunt.left_pm(DEAD) < 1_000);
    hunt.dawn(3, NOWHERE);
    let again = Which { day: 3, ..DEAD };
    hunt.lay_down(dead(again, 180_000), NOWHERE);
    let new = hunt.flesh(again).unwrap();
    assert!(hunt.flesh(DEAD).is_none() && hunt.left_pm(again) == 1_000);
    assert!(new.mouthfuls().is_empty() && new.lean_pm() == [0; 3] && new.age() == 0);
    assert!(new.count() > count && hunt.grip(&me, again, flank()) > first.grip_no);
}

/// L'écran ne relit la liste des carcasses que si ce numéro a bougé : il doit bouger à chaque changement, et
/// à rien d'autre.
#[test]
fn the_list_has_a_number_that_moves_with_it() {
    let me = eater(PLAYER, PLAIN);
    let mut hunt = Hunt::new();
    let mut seen = hunt.flesh_count();
    let mut moved = |hunt: &Hunt| {
        let old = std::mem::replace(&mut seen, hunt.flesh_count());
        assert!(seen >= old);
        seen > old
    };
    assert!(hunt.set_species(SPECIES, feeder(PLAIN), None));
    assert!(!moved(&hunt));
    hunt.lay_down(dead(DEAD, 180_000), NOWHERE);
    assert!(moved(&hunt), "une carcasse");
    let table = Arc::new(three_bones());
    assert!(hunt.set_species(SPECIES, feeder(PLAIN), Some(table.clone())));
    assert!(moved(&hunt), "sa table");
    assert!(hunt.set_species(SPECIES, feeder(PLAIN), Some(table)));
    hunt.dawn(1, NOWHERE);
    hunt.advance(30);
    hunt.ends(0.1, &[]);
    assert!(!moved(&hunt), "une image sans rien");
    hunt.grip(&me, DEAD, flank());
    assert!(hunt.grip_of(PLAYER).is_some() && !moved(&hunt), "une prise");
    for _ in 0..17 {
        assert!(hunt.ends(0.1, &[me.shape]).is_empty() && !moved(&hunt));
    }
    assert_eq!(hunt.ends(0.2, &[me.shape]).len(), 1);
    assert!(moved(&hunt), "une bouchée");
    assert_eq!(hunt.flesh_count(), flesh(&hunt).count());
    assert_eq!(refused(&mut hunt, &me, DEAD, flank()), Why::Busy);
    swallow(&mut hunt);
    assert!(!moved(&hunt), "un refus");
    let back = hunt.any_place(&me, DEAD).unwrap();
    hunt.grip(&me, DEAD, back);
    assert!(hunt.let_go(PLAYER) && moved(&hunt), "une marque");
    hunt.take_ends();
    hunt.lay_down(dead(DEAD, 180_000), NOWHERE);
    assert!(moved(&hunt), "la même, recouchée");
    for id in 100..117 {
        hunt.lay_down(dead(Which { id, day: 1 }, 5_000), NOWHERE);
        assert!(moved(&hunt), "jusqu'à la dix-septième");
    }
    assert!(hunt.flesh(DEAD).is_none());
    hunt.dawn(2, NOWHERE);
    assert!(hunt.carcasses().count() == 0 && moved(&hunt), "l'aube");
    hunt.dawn(3, NOWHERE);
    assert!(!moved(&hunt), "une aube sans carcasse");
}

/// Des milliers de prises, cinq mangeurs, trois corps, des lâchers et des jours qui passent : rien ne casse,
/// chaque prise finit une fois, et la même partie se rejoue à l'identique.
#[test]
fn a_long_feast_never_breaks_and_plays_the_same_twice() {
    let mut odd = three_bones();
    // Un os si petit qu'il n'a pas un gramme à lui, et un rang sans peau.
    odd.bones[1].flesh_cm3 = 1;
    for row in &mut odd.bones[0].spots {
        row[3] = Default::default();
    }
    let mut thick = odd.clone();
    thick.bones[0].thick = true;
    let tables = [three_bones(), odd, thick];
    for seed in 0..3 {
        let one = feast(seed, &tables);
        assert!(one == feast(seed, &tables));
    }
}

fn feast(seed: u64, tables: &[FleshTable; 3]) -> (Hunt, u32) {
    let mut rng = Rng::new(seed);
    let mut hunt = Hunt::new();
    for (species, table) in tables.iter().enumerate() {
        let table = Some(Arc::new(table.clone()));
        assert!(hunt.set_species(species as u32, feeder(PLAIN), table));
    }
    let (mut day, mut starts, mut ends) = (1, 0, 0);
    let (mut fused, mut nowhere) = (0, 0);
    let mut thin: [Vec<u16>; 3] = Default::default();
    for image in 0..60_000u32 {
        for id in 0..3 {
            let on = Which { id, day };
            let gone = hunt.flesh(on).is_none();
            if gone || hunt.left_pm(on) == 0 && rng.below(200) == 0 {
                // Plus personne ne tient une carcasse vide.
                assert!(hunt.grips().all(|g| g.on.id != id));
                let fresh = Carcass {
                    species: id,
                    side: if rng.below(2) == 0 { -1 } else { 1 },
                    ..dead(on, [20_000, 180_000, 500_000][id as usize])
                };
                hunt.lay_down(fresh, NOWHERE);
                thin[id as usize].clear();
            }
        }
        // Des numéros qu'aucune carcasse ne porte : une bête tuée lâche sa prise.
        for id in 10..15 {
            if hunt.grip_of(id).is_some() {
                if rng.below(400) == 0 {
                    assert!(hunt.let_go(id));
                }
                continue;
            }
            if !hunt.can_grip(id) || rng.below(4) > 0 {
                continue;
            }
            // Un mangeur par forme de bouche.
            let eater = eater(id, MOUTHS[[3, 1, 5, 6, 7][id as usize - 10]]);
            let on = Which {
                id: rng.below(3),
                day,
            };
            let (p, s) = (rng.below(5) as usize, rng.below(8) as usize);
            let way = [0; 3].map(|_| rng.range(-127, 127) as i8);
            let bone = [0, 2][rng.below(2) as usize];
            let asked = spot(&tables[on.id as usize], bone, p, s, way);
            let place = if rng.below(3) == 0 {
                hunt.any_place(&eater, on)
            } else {
                hunt.aim(&eater, on, asked)
            };
            let Ok(place) = place else {
                nowhere += 1;
                continue;
            };
            hunt.grip(&eater, on, place);
            assert!(hunt.grip_of(id).is_some(), "{:?}", hunt.end_of(id));
            starts += 1;
        }
        let was = [0, 1, 2].map(|id| {
            let flesh = hunt.flesh(Which { id, day });
            flesh.map_or(vec![], |flesh| flesh.mouthfuls().to_vec())
        });
        let told = hunt.ends(rng.range(5, 200) as f32 / 1_000.0, &[]);
        ends += told.len() as u32;
        for end in &told {
            let id = end.on.id as usize;
            // L'aube a emporté la carcasse avec sa fin.
            let Some(flesh) = hunt.flesh(end.on) else {
                continue;
            };
            check(&hunt, &tables[id], end.on, &thin[id]);
            check_prints(flesh, &tables[id], &was[id]);
            thin[id] = flesh.lean_pm().to_vec();
            // Une vraie fusion : la liste était pleine, et une bouchée a cédé sa case à une neuve.
            let rank = match end.fate {
                Fate::Gave { rank, .. } => rank.map(usize::from),
                Fate::LetGo { .. } => None,
            };
            let slots = rank.and_then(|rank| Some((was[id].get(rank)?, flesh.mouthfuls()[rank])));
            let alone = told.iter().filter(|other| other.on == end.on).count() == 1;
            let full = was[id].len() == MOST_MOUTHFULS;
            let given = slots.is_some_and(|(old, new)| !old.is_mark() && old.place != new.place);
            fused += u32::from(alone && full && given);
        }
        if image % 6_000 == 5_999 {
            day += 2;
            hunt.dawn(day, NOWHERE);
            assert_eq!(hunt.grips().count(), 0);
        }
    }
    for id in 10..15 {
        hunt.let_go(id);
    }
    ends += hunt.take_ends().len() as u32;
    assert_eq!(starts, ends);
    println!("{starts} prises, {fused} fusions, {nowhere} fois sans place");
    assert!(starts > 3_000 && fused > 100 && nowhere > 10);
    (hunt, starts)
}

// ---------------------------------------------------------------- d'où l'on mange

#[test]
fn the_place_without_a_mouth_is_the_fattest_on_the_eater_s_side() {
    let hunt = carcass(180);
    let mut me = eater(PLAYER, PLAIN);
    let front = hunt.any_place(&me, DEAD).unwrap();
    assert!(front.bone == 0 && front.at_mm[2] >= 0, "{front:?}");
    me.shape.at = Vec2 { x: 0, y: -1_300 };
    assert!(hunt.any_place(&me, DEAD).unwrap().at_mm[2] <= 0);
    // Cap au sud, sa gauche est à l'est ; couchée sur le flanc gauche, son dos y est, et ses pattes à l'ouest.
    let [back, legs] = [1_500, -1_500].map(|x| {
        me.shape.at = Vec2 { x, y: 0 };
        hunt.any_place(&me, DEAD).unwrap().at_mm[1]
    });
    assert!(back >= 690 && legs <= 700, "{back} {legs}");
}

/// La tête d'une bête sans corps posé cède comme les autres, et sa prise garde ce sens.
#[test]
fn the_place_without_a_mouth_has_yielded_too() {
    let mut table = three_bones();
    // Le milieu du flanc droit, plus charnu que tout le reste.
    table.bones[0].spots[2][6].flesh_mm = 100;
    let mut hunt = hunt_on(table.clone(), 500);
    let mut me = eater(5, WIDE);
    // Du côté du dos, qui est à l'est, tournée vers l'ouest : sa gueule est en travers.
    (me.shape.at, me.shape.heading) = (Vec2 { x: 1_200, y: 0 }, -PI / 2.0);
    let straight = Place {
        way: [0, -127, 0],
        ..flank()
    };
    let way = strip(&table, straight, 250, 250).way;
    assert_ne!(way, straight.way);
    assert!(hunt.has_place(&me, DEAD));
    let place = hunt.any_place(&me, DEAD).unwrap();
    assert_eq!(place, Place { way, ..straight });
    hunt.grip(&me, DEAD, place);
    assert_eq!(hunt.grip_of(5).map(|grip| grip.place), Some(place));
}

#[test]
fn the_nearest_flesh_is_found_with_what_is_left_on_it() {
    let mut hunt = carcass(180);
    let at = |x: i32| Vec2 { x, y: 0 };
    let twin = Carcass {
        at: at(10_000),
        ..dead(Which { id: 4, day: 1 }, 50_000)
    };
    hunt.lay_down(twin, NOWHERE);
    let found = |hunt: &Hunt, x: i32, within: i32| {
        let found = hunt.nearest_flesh(at(x), within, |_| true);
        found.map(|f| f.carcass.id)
    };
    assert_eq!(found(&hunt, 2_000, 9_000), Some(8));
    assert_eq!(
        found(&hunt, 5_000, 9_000),
        Some(4),
        "à égalité, le plus petit numéro"
    );
    assert_eq!(found(&hunt, 5_000, 4_999), None);
    let far = hunt.nearest_flesh(at(0), 20_000, |c| c.id != 8).unwrap();
    assert_eq!(
        (far.carcass, far.lying_mm),
        (twin, three_bones().lying_mm[0])
    );
    // Ses pattes vont à sept cents millimètres.
    assert!((hunt.edge_gap(at(-1_000), DEAD).unwrap() - 0.3).abs() < 0.01);
    hunt.lay_down(dead(DEAD, 0), NOWHERE);
    assert_eq!(
        found(&hunt, 0, 20_000),
        Some(4),
        "vidée, elle n'est plus proposée"
    );
}

// ---------------------------------------------------------------- la faim

fn hungry(diet: Diet) -> Solo {
    Solo::new(WildConfig {
        body: Body {
            senses: Some(BodySenses {
                bite_pm: 24,
                diet: Some(diet),
                ..BodySenses::default()
            }),
            ..Body::default()
        },
        ..WildConfig::default()
    })
}

fn beside_a_carcass() -> Senses {
    Senses {
        player: Vec2 { x: 400_000, y: 0 },
        warmth: 150,
        acting: true,
        meal: Some(Meal {
            kind: FLESH,
            food: 1_300,
            water: 0,
            plant: None,
        }),
        ..Senses::default()
    }
}

/// Tenir la touche ne nourrit pas, même si l'appelant donne une valeur au repas : seule la prise qui cède.
#[test]
fn hunger_is_fed_once_by_the_grams() {
    let mut wild = hungry(Diet::Omnivore);
    let senses = beside_a_carcass();
    let before = wild.vitals().reserves()[0];
    (0..600).for_each(|_| wild.step(&senses));
    assert!(wild.vitals().reserves()[0] < before);
    let ate = WildEvent::Ate { kind: FLESH };
    assert!(!wild.drain_events().contains(&ate));
    // Trois tiers d'un repas : 39 % de la faim.
    let before = wild.vitals().reserves()[0];
    (0..3).for_each(|_| assert!(wild.feed_flesh(333_333)));
    let fed = wild.vitals().reserves()[0] - before;
    assert!((fed - FULL * 39 / 100).abs() <= 1, "{fed}");
    assert_eq!(wild.drain_events(), [ate; 3]);
    assert!(!hungry(Diet::Grazer).feed_flesh(333_333));
}

/// La dernière bouchée nourrit de ce qui restait, pas d'une bouchée entière.
#[test]
fn the_last_gram_is_worth_a_gram() {
    for (left, meal) in [(1, 133), (1_000, 133_333)] {
        let mut hunt = Hunt::new();
        assert!(hunt.set_species(SPECIES, feeder(PLAIN), Some(Arc::new(three_bones()))));
        hunt.lay_down(dead(DEAD, left), NOWHERE);
        // Deux mille cinq cents grammes par bouchée, trois par repas.
        let end = take(&mut hunt, &eater(PLAYER, PLAIN), flank());
        assert_eq!((gave(&end).2, gave(&end).3), (left, meal));
    }
}

/// Règle 10 : du creux (40 %) au ventre plein, une vingtaine de secondes pour une bouche ordinaire.
#[test]
fn a_hollow_belly_is_full_in_twenty_seconds() {
    let plain = (60, [80, 120, 39], MouthShape::Crescent);
    let bare = bare_factor_pm(&feeder(plain).mouth, 60_000);
    assert!(
        (950..=1_050).contains(&bare),
        "une bouche ordinaire : {bare}"
    );
    let mut hunt = carcass(180);
    let me = eater(PLAYER, plain);
    let mut wild = hungry(Diet::Omnivore);
    let senses = beside_a_carcass();
    // Mâcher sans prise ne nourrit pas : le ventre se creuse.
    for _ in 0..200_000 {
        if wild.vitals().reserves()[0] > FULL * 40 / 100 {
            wild.step(&senses);
        }
    }
    assert_eq!(wild.vitals().reserves()[0], FULL * 40 / 100);
    let (mut ticks, mut grips) = (0, 0);
    while wild.vitals().reserves()[0] < FULL * 98 / 100 {
        if hunt.can_grip(PLAYER) {
            let place = hunt.aim(&me, DEAD, flank()).unwrap();
            hunt.grip(&me, DEAD, place);
            grips += 1;
        }
        for end in hunt.ends(1.0 / 30.0, &[me.shape]) {
            assert!(wild.feed_flesh(gave(&end).3));
        }
        wild.step(&senses);
        ticks += 1;
        assert!(ticks < 2_000);
    }
    let seconds = ticks / 30;
    println!("{grips} prises, {seconds} s");
    assert!(
        grips == 5 && (15..=24).contains(&seconds),
        "{grips} prises, {seconds} s"
    );
}

// ---------------------------------------------------------------- mordre pendant le répit

/// Spec 026, règles 10 et 20 : mordre met fin au répit avant la morsure, et les bêtes le voient aussitôt.
#[test]
fn biting_ends_the_respite_at_once_but_never_for_nothing() {
    let mut wild = hungry(Diet::Omnivore);
    let here = Senses {
        meal: None,
        acting: false,
        ..beside_a_carcass()
    };
    while wild.death().is_none() {
        wild.strike(Blow { species: 1, gap: 0 });
        wild.step(&here);
    }
    assert!(!wild.may_bite(&here) && !wild.life.provoke(&here));
    // Repris : trente secondes de répit.
    assert!(wild.life.retry().is_some());
    let sheltered = |wild: &Solo| {
        let prey: Player = wild.life.prey(&here, &wild.country, 400);
        prey.sheltered
    };
    assert!(wild.respite() > 0 && sheltered(&wild));
    // Là où l'on ne peut pas être mordu, on ne mord pas, et le répit n'est pas perdu.
    let barred: [fn(&mut Senses); 5] = [
        |s| s.flying = true,
        |s| s.swimming = true,
        |s| s.under = true,
        |s| s.depth = 551,
        |s| s.den = Some(s.player),
    ];
    for change in barred {
        let mut away = here;
        change(&mut away);
        assert!(!wild.may_bite(&away) && !wild.life.provoke(&away));
    }
    // Ni d'un bond au gîte : en l'air on n'y est plus à l'abri, et aucun coup ne porte.
    let hop = Senses {
        airborne: true,
        den: Some(here.player),
        ..here
    };
    assert!(!wild.may_bite(&hop) && !wild.life.provoke(&hop));
    assert!(wild.respite() > 0);
    let leaping = Senses {
        airborne: true,
        depth: 540,
        ..here
    };
    assert!(wild.may_bite(&leaping));
    assert!(wild.life.provoke(&here));
    assert!(wild.respite() == 0 && !sheltered(&wild));
}
