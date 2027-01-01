//! Tuer et manger une bête (spec 026, règles 19 à 22, 28 à 31, 35, 38 et 39), sans carte ni bêtes.

mod solo;

use core_sim::herds::{Load, PLAYER};
use core_sim::hunt::{
    Bite, Carcass, End, Fate, Feeder, Hunt, Outcome, Quarry, Shape, Sight, Which, Why,
};
use core_sim::planet::WIDTH_MM;
use core_sim::vitals::{Body, FLESH, FULL, WOUND};
use core_sim::wild::{Meal, Senses, WildConfig, WildEvent, STAGGER};
use core_sim::{Rng, Vec2};
use creature_core::carrion::{three_bones, Mouth, MouthShape};
use creature_core::{Diet, Senses as BodySenses};
use solo::Solo;
use std::f32::consts::{FRAC_PI_2, PI};
use std::sync::Arc;

const PREY: u32 = 8;
const SPECIES: u32 = 3;
/// Personne ne regarde.
const NOWHERE: Sight = Sight {
    players: &[],
    reach_mm: 0,
};

fn place(x: f32, z: f32) -> Vec2 {
    let mm = |v: f32| (v * 1_000.0).round() as i32;
    Vec2 { x: mm(x), y: mm(z) }
}

/// Un corps d'1,2 m, le cap au sud (+z) ; son museau est à 0,6 m de sa place.
fn body(id: u32, x: f32, z: f32) -> Shape {
    Shape {
        id,
        at: place(x, z),
        heading: 0.0,
        front: 0.6,
        back: 0.6,
        girth: 0.2,
        radius: 0.6,
        feet: 0.0,
        lift: 0.0,
        tall: 0.8,
    }
}

fn sized(shape: Shape, size: f32) -> Shape {
    Shape {
        front: shape.front * size,
        back: shape.back * size,
        girth: shape.girth * size,
        radius: shape.radius * size,
        tall: shape.tall * size,
        ..shape
    }
}

/// En travers du chemin.
fn across(id: u32, z: f32) -> Shape {
    Shape {
        heading: FRAC_PI_2,
        ..body(id, 0.0, z)
    }
}

fn quarry(shape: Shape, gap: i32) -> Quarry {
    Quarry {
        shape,
        gap,
        species: SPECIES,
    }
}

fn prey(shape: Shape) -> Quarry {
    quarry(shape, 0)
}

fn me() -> Shape {
    body(PLAYER, 0.0, 0.0)
}

/// Le corps que prend cette gueule, si rien ne bouge.
fn caught(jaws: &Shape, near: &[Quarry]) -> Option<u32> {
    let mut hunt = Hunt::new();
    assert!(hunt.open_jaws(jaws.id));
    let told = hunt.snap(0.2, 1, &[*jaws], near);
    told.first().and_then(|bite| bite.on)
}

fn takes(jaws: &Shape, shape: Shape) -> bool {
    caught(jaws, &[prey(shape)]) == Some(shape.id)
}

fn deadly() -> Hunt {
    let mut hunt = Hunt::new();
    hunt.set_deadly(true);
    hunt
}

/// Laisse passer le temps sans personne.
fn rest(hunt: &mut Hunt, images: u32) {
    for _ in 0..images {
        assert_eq!(hunt.snap(0.1, 1, &[], &[]), []);
    }
}

/// Une morsure entière, puis la gueule de nouveau prête. Les plaies ne vieillissent pas.
fn bite_by(hunt: &mut Hunt, jaws: Shape, near: &[Quarry]) -> Bite {
    assert!(hunt.open_jaws(jaws.id));
    let mut told = Vec::new();
    for _ in 0..19 {
        told.extend(hunt.snap(0.05, 1, &[jaws], near));
    }
    assert_eq!(told.len(), 1, "une gueule ouverte se ferme une fois");
    told[0]
}

fn bite(hunt: &mut Hunt, gap: i32) -> Outcome {
    bite_by(hunt, me(), &[quarry(across(PREY, 1.0), gap)]).outcome
}

fn dead(id: u32, x: f32, day: u32, grams: u64) -> Carcass {
    Carcass {
        id,
        species: SPECIES,
        seed: 77,
        at: place(x, 0.0),
        heading_mrad: 1_200,
        side: -1,
        grams,
        day,
        by: PLAYER,
    }
}

/// Ce que voit un joueur à cette distance de l'origine, au rayon où les bêtes s'endorment.
fn seen_from(players: &[Vec2]) -> Sight<'_> {
    Sight {
        players,
        reach_mm: Load::default().sleep_mm,
    }
}

fn lying(hunt: &Hunt) -> Vec<u32> {
    hunt.carcasses().map(|c| c.id).collect()
}

#[test]
fn the_jaws_reach_as_far_as_the_rule_says_for_any_size() {
    // Le museau, la portée, la demi-largeur de la bête : 0,6 + 0,3 + 0,2.
    assert!(takes(&me(), across(PREY, 1.099)) && !takes(&me(), across(PREY, 1.101)));
    // Quatre centimètres de long : la portée ne descend pas sous 0,3 m.
    let tiny = sized(me(), 1.0 / 30.0);
    let edge = 0.02 + 0.3 + 0.2;
    assert!(takes(&tiny, across(PREY, edge - 0.001)));
    assert!(!takes(&tiny, across(PREY, edge + 0.001)));
    let mite = |z: f32| sized(across(PREY, z), 1.0 / 30.0);
    assert!(takes(&tiny, mite(0.325)) && !takes(&tiny, mite(0.328)));
    // Douze mètres : dix pour cent de la longueur.
    let giant = sized(me(), 10.0);
    let edge = 6.0 + 1.2 + 0.2;
    assert!(takes(&giant, across(PREY, edge - 0.002)));
    assert!(!takes(&giant, across(PREY, edge + 0.002)));
    // Le museau dans une bête bien plus grande compte aussi.
    assert!(takes(&tiny, sized(across(PREY, 0.5), 10.0)));
}

#[test]
fn the_jaws_open_fifty_degrees_to_each_side() {
    for heading in [0.0, 0.7, 2.5, -3.0, 40.0] {
        let jaws = Shape { heading, ..me() };
        // Un point, à 20 cm du museau.
        let at = |degrees: f32| {
            let way = heading + degrees.to_radians();
            let x = 0.6 * heading.sin() + 0.2 * way.sin();
            let z = 0.6 * heading.cos() + 0.2 * way.cos();
            sized(body(PREY, x, z), 0.0)
        };
        for side in [-1.0, 1.0] {
            assert!(takes(&jaws, at(side * 49.0)), "{heading} {side}");
            assert!(!takes(&jaws, at(side * 51.0)), "{heading} {side}");
        }
        assert!(!takes(&jaws, at(180.0)));
    }
    // Un long flanc à côté du museau : son point le plus proche est hors de l'angle, un autre y est.
    let edge = 0.3 * 50f32.to_radians().sin() + 0.2;
    let flank = |x: f32| Shape {
        front: 5.0,
        back: 5.0,
        ..body(PREY, x, 0.6)
    };
    for side in [-1.0, 1.0] {
        assert!(takes(&me(), flank(side * (edge - 0.002))));
        assert!(!takes(&me(), flank(side * (edge + 0.002))));
    }
}

/// Point 10 : en pente, le corps d'1,2 m a sa proie de 20 cm devant le museau, 0,9 m plus loin,
/// vers le haut ou vers le bas du versant.
#[test]
fn a_slope_never_hides_what_is_under_the_muzzle() {
    let small = |feet: f32| Shape {
        feet,
        ..sized(across(PREY, 0.9), 0.25)
    };
    for degrees in [0.0f32, 15.0, 30.0, 39.0] {
        let rise = 0.9 * degrees.to_radians().tan();
        assert!(takes(&me(), small(rise)), "{degrees} en montée");
        assert!(takes(&me(), small(-rise)), "{degrees} en descente");
        // Loin de la mer comme au bord : seule la différence compte.
        let high = Shape {
            feet: 2_000.0,
            ..me()
        };
        assert!(takes(&high, small(2_000.0 - rise)), "{degrees} en altitude");
    }
}

/// Règle 19 : à 0,3 m au plus d'un corps à l'autre, au-dessus du sol.
#[test]
fn what_is_really_above_or_below_is_missed() {
    let up = |shape: Shape, lift: f32| Shape {
        lift,
        feet: shape.feet + lift,
        ..shape
    };
    let prey = across(PREY, 1.0);
    // Perchée au-dessus de nous, ou nous au-dessus d'elle : 0,8 m de haut chacun.
    assert!(takes(&me(), up(prey, 1.099)) && !takes(&me(), up(prey, 1.101)));
    assert!(takes(&up(me(), 1.099), prey) && !takes(&up(me(), 1.101), prey));
    // En l'air tous les deux, c'est l'altitude qui compte, pas la hauteur du sol sous chacun.
    let soars = |feet: f32| Shape {
        feet,
        ..up(prey, 5.0)
    };
    let me_too = Shape {
        feet: 5.0,
        ..up(me(), 2.0)
    };
    assert!(takes(&me_too, soars(6.099)) && !takes(&me_too, soars(6.101)));
    assert!(takes(&me_too, soars(3.901)) && !takes(&me_too, soars(3.899)));
    // Une corniche n'est pas une pente : le sol y monte plus que l'on ne marche (40° sur un mètre).
    let ledge = |feet: f32| Shape { feet, ..prey };
    let edge = 1.1 + 40f32.to_radians().tan();
    for side in [-1.0, 1.0] {
        assert!(takes(&me(), ledge(side * (edge - 0.002))));
        assert!(!takes(&me(), ledge(side * (edge + 0.002))));
    }
}

/// Règle 19 : la gueule part du museau et non de la croupe, et la proie se touche là où est son corps.
#[test]
fn a_long_neck_and_a_long_rump_are_not_the_same() {
    let long = |shape: Shape| Shape {
        front: 0.9,
        back: 0.3,
        ..shape
    };
    // Celle qui mord : 0,9 + 0,3 + 0,2.
    assert!(takes(&long(me()), across(PREY, 1.399)) && !takes(&long(me()), across(PREY, 1.401)));
    // Celle qu'on mord, de face puis de dos : 0,6 + 0,3, et 0,9 ou 0,3.
    let facing = |heading: f32, z: f32| Shape {
        heading,
        ..long(body(PREY, 0.0, z))
    };
    assert!(takes(&me(), facing(PI, 1.799)) && !takes(&me(), facing(PI, 1.801)));
    assert!(takes(&me(), facing(0.0, 1.199)) && !takes(&me(), facing(0.0, 1.201)));
}

#[test]
fn the_nearest_is_caught_whatever_the_order_and_across_the_seam() {
    let (near, far) = (prey(across(9, 0.95)), prey(across(4, 1.05)));
    assert_eq!(caught(&me(), &[near, far]), Some(9));
    assert_eq!(caught(&me(), &[far, near]), Some(9));
    // À égalité, le plus petit numéro.
    let twin = prey(across(4, 0.95));
    assert_eq!(caught(&me(), &[near, twin]), Some(4));
    assert_eq!(caught(&me(), &[twin, near]), Some(4));
    // On ne se mord pas soi-même.
    assert_eq!(caught(&me(), &[prey(me())]), None);
    assert_eq!(caught(&me(), &[]), None);

    let west = Shape {
        at: Vec2 {
            x: WIDTH_MM - 50,
            y: 0,
        },
        ..me()
    };
    let east = Shape {
        at: Vec2 { x: 50, y: 1_000 },
        ..across(PREY, 0.0)
    };
    assert!(takes(&west, east));
}

#[test]
fn a_beast_that_crosses_the_jaws_is_caught_at_any_frame_rate() {
    // Une petite bête file à 15 m/s devant le museau : 60 cm par image à 25 images/s.
    let runner = |x: f32| Shape {
        heading: FRAC_PI_2,
        ..sized(body(PREY, x, 0.75), 0.1)
    };
    for delta in [0.2f32, 0.05, 0.04, 1.0 / 30.0, 1.0 / 60.0, 1.0 / 144.0] {
        for phase in 0..20 {
            // Devant le museau vers 0,2 s après l'appui, à une fraction d'image près.
            let late = delta.min(0.1) * (phase as f32 / 20.0 - 0.5);
            let start = -15.0 * (0.2 + late);
            let mut hunt = Hunt::new();
            assert_eq!(hunt.snap(delta, 1, &[me()], &[prey(runner(start))]), []);
            assert!(hunt.open_jaws(PLAYER));
            let mut told = Vec::new();
            for image in 1..=(0.5 / delta).ceil() as u32 {
                let x = start + 15.0 * delta * image as f32;
                told.extend(hunt.snap(delta, 1, &[me()], &[prey(runner(x))]));
            }
            let outcomes: Vec<_> = told.iter().map(|b| b.outcome).collect();
            assert_eq!(outcomes, [Outcome::Wounded], "{delta} s, phase {phase}");
        }
    }
}

#[test]
fn nothing_is_bitten_on_the_way_of_a_body_put_elsewhere() {
    let mut hunt = Hunt::new();
    let there = |z: f32| [body(PLAYER, 0.0, z)];
    let _ = hunt.snap(0.04, 1, &there(-50.0), &[prey(across(PREY, 1.0))]);
    assert!(hunt.open_jaws(PLAYER));
    let mut told = Vec::new();
    for z in [-50.0, -50.0, -50.0, 50.0, 50.0, 50.0, 50.0, 50.0] {
        told.extend(hunt.snap(0.04, 1, &there(z), &[prey(across(PREY, 1.0))]));
    }
    let missed = Bite {
        by: PLAYER,
        on: None,
        outcome: Outcome::Missed,
    };
    assert_eq!(told, [missed]);
}

#[test]
fn the_jaws_are_open_from_a_tenth_to_three_tenths_of_a_second() {
    let near = [prey(across(PREY, 1.0))];
    let mut hunt = Hunt::new();
    assert!(hunt.open_jaws(PLAYER));
    assert_eq!(hunt.snap(0.099, 1, &[me()], &near), []);
    assert_eq!(hunt.snap(0.001, 1, &[me()], &near).len(), 1);

    // Une bête qui n'arrive qu'à la fin.
    for (before, outcome) in [(0.298, Outcome::Wounded), (0.300, Outcome::Missed)] {
        let mut hunt = Hunt::new();
        assert!(hunt.open_jaws(PLAYER));
        let mut told = hunt.snap(before / 2.0, 1, &[me()], &[]);
        told.extend(hunt.snap(before / 2.0, 1, &[me()], &[]));
        told.extend(hunt.snap(0.002, 1, &[me()], &near));
        assert_eq!(told.len(), 1);
        assert_eq!(told[0].outcome, outcome);
    }

    // À cinq images par seconde, une bête n'est à portée qu'à 0,38 s : trop tard, la gueule est fermée.
    let mut hunt = Hunt::new();
    let comes = |after: f32| {
        // À 1,2 m à 0,2 s, hors de portée jusqu'à 1,1 m, atteint à 0,38 s.
        let z = 1.099 + 0.5 * (0.38 - after);
        [prey(across(PREY, z))]
    };
    assert!(hunt.open_jaws(PLAYER));
    assert_eq!(hunt.snap(0.2, 1, &[me()], &comes(0.2)), []);
    let told = hunt.snap(0.2, 1, &[me()], &comes(0.4));
    assert_eq!((told.len(), told[0].outcome), (1, Outcome::Missed));

    // Une image si longue que la gueule s'ouvre et se ferme entre deux.
    let mut hunt = Hunt::new();
    assert!(hunt.open_jaws(PLAYER));
    let _ = hunt.snap(0.099, 1, &[me()], &near);
    let _ = hunt.snap(0.0, 1, &[me()], &near);
    assert_eq!(
        hunt.snap(9.0, 1, &[me()], &near)[0].outcome,
        Outcome::Wounded
    );
}

#[test]
fn one_press_is_one_bite_and_the_jaws_take_nine_tenths_to_be_ready() {
    let near = [prey(across(PREY, 1.0))];
    for near in [&near[..], &[]] {
        let mut hunt = Hunt::new();
        assert!(hunt.open_jaws(PLAYER) && !hunt.open_jaws(PLAYER));
        // Une autre gueule a son propre temps.
        assert!(hunt.open_jaws(5));
        let mut told = 0;
        for _ in 0..89 {
            told += hunt.snap(0.01, 1, &[me()], near).len();
            assert!(!hunt.open_jaws(PLAYER));
        }
        assert_eq!(told, 2);
        let _ = hunt.snap(0.01, 1, &[me()], near);
        assert!(hunt.open_jaws(PLAYER));
    }
}

#[test]
fn time_only_runs_forward() {
    let near = [prey(across(PREY, 1.0))];
    let mut hunt = Hunt::new();
    assert!(hunt.open_jaws(PLAYER));
    for delta in [0.0, -1.0, f32::NAN, f32::NEG_INFINITY] {
        for _ in 0..20 {
            assert_eq!(hunt.snap(delta, 1, &[me()], &near), []);
        }
    }
    assert!(!hunt.open_jaws(PLAYER));
    assert_eq!(hunt.snap(f32::INFINITY, 1, &[me()], &near).len(), 1);
}

#[test]
fn a_second_bite_kills_until_the_wound_closes() {
    for (ticks, outcome) in [
        (STAGGER - 1, Outcome::Struggled),
        (STAGGER, Outcome::Killed),
        (WOUND - 1, Outcome::Killed),
        (WOUND, Outcome::Wounded),
    ] {
        let mut hunt = deadly();
        assert_eq!(bite(&mut hunt, 0), Outcome::Wounded);
        assert!(hunt.is_wounded(PREY, SPECIES) && hunt.pace(PREY, SPECIES) == 80);
        // D'un coup ou pas à pas.
        hunt.advance(ticks / 2);
        (0..ticks - ticks / 2).for_each(|_| hunt.advance(1));
        assert_eq!(hunt.is_wounded(PREY, SPECIES), ticks < WOUND);
        assert_eq!(bite(&mut hunt, 0), outcome, "{ticks} pas");
        assert_eq!(hunt.is_missing(PREY, SPECIES), outcome == Outcome::Killed);
    }
}

#[test]
fn a_beast_that_struggles_loses_nothing_more() {
    let mut hunt = deadly();
    bite(&mut hunt, 0);
    hunt.advance(STAGGER - 1);
    let before = hunt.clone();
    assert_eq!(bite(&mut hunt, 0), Outcome::Struggled);
    assert!(hunt.is_wounded(PREY, SPECIES) && !hunt.is_missing(PREY, SPECIES));
    // La plaie se ferme à son heure, et la prise suivante tient dès la fin des deux secondes.
    let (mut one, mut two) = (before, hunt);
    one.advance(1);
    two.advance(1);
    assert_eq!(bite(&mut one, 0), Outcome::Killed);
    assert_eq!(bite(&mut two, 0), Outcome::Killed);
}

#[test]
fn a_beast_two_steps_stronger_is_never_hurt() {
    let mut hunt = deadly();
    for _ in 0..4 {
        assert_eq!(bite(&mut hunt, 2), Outcome::Slipped);
        hunt.advance(STAGGER);
        assert!(
            !hunt.is_wounded(PREY, SPECIES)
                && !hunt.is_missing(PREY, SPECIES)
                && hunt.pace(PREY, SPECIES) == 100
        );
    }
    assert_eq!(bite(&mut hunt, 1), Outcome::Wounded);
    hunt.advance(STAGGER);
    assert_eq!(bite(&mut hunt, 1), Outcome::Killed);
}

#[test]
fn a_beast_bites_by_the_same_rule_as_the_player() {
    // Entre bêtes, c'est la différence des écarts qui compte ; le joueur est à 0.
    for (own, gap, outcome) in [
        (0, 0, Outcome::Wounded),
        (0, 2, Outcome::Slipped),
        (1, 2, Outcome::Wounded),
        (-1, 1, Outcome::Slipped),
        (-2, 0, Outcome::Slipped),
        (2, 2, Outcome::Wounded),
    ] {
        let mut hunt = Hunt::new();
        let hunter = Shape { id: 41, ..me() };
        let near = [quarry(hunter, own), quarry(across(PREY, 1.0), gap)];
        let bite = bite_by(&mut hunt, hunter, &near);
        assert_eq!((bite.by, bite.on), (41, Some(PREY)));
        assert_eq!(bite.outcome, outcome, "{own} contre {gap}");
    }
    // Le joueur et une bête de même écart, mêmes corps, même histoire.
    let story = |by: u32| {
        let mut hunt = deadly();
        let jaws = Shape { id: by, ..me() };
        [0, STAGGER - 1, 1, 0].map(|ticks| {
            hunt.advance(ticks);
            bite_by(&mut hunt, jaws, &[prey(across(PREY, 1.0)), prey(jaws)]).outcome
        })
    };
    assert_eq!(story(PLAYER), story(41));
    assert_eq!(story(41)[2..], [Outcome::Killed, Outcome::Missed]);
}

#[test]
fn nobody_dies_while_death_cannot_be_shown() {
    let mut hunt = Hunt::new();
    assert_eq!(bite(&mut hunt, 0), Outcome::Wounded);
    for _ in 0..5 {
        // La bête se débat après chaque coup.
        hunt.advance(STAGGER - 1);
        assert_eq!(bite(&mut hunt, 0), Outcome::Struggled);
        hunt.advance(1);
        assert_eq!(bite(&mut hunt, 0), Outcome::Wounded);
        assert!(!hunt.is_missing(PREY, SPECIES));
        // La plaie est rouverte pour une minute entière.
        let mut later = hunt.clone();
        later.advance(WOUND - 1);
        assert!(later.is_wounded(PREY, SPECIES));
        later.advance(1);
        assert!(!later.is_wounded(PREY, SPECIES));
    }
}

#[test]
fn two_jaws_on_one_beast_do_not_kill_it_in_one_rush() {
    let other = Shape {
        id: 3,
        heading: PI,
        ..body(3, 0.0, 2.0)
    };
    let near = [prey(across(PREY, 1.0)), prey(other)];
    let run = |jaws: [Shape; 2], late: u32| {
        let mut hunt = deadly();
        assert!(hunt.open_jaws(jaws[late as usize].id));
        assert!(hunt.open_jaws(jaws[1 - late as usize].id));
        (0..10)
            .flat_map(|_| hunt.snap(0.04, 1, &jaws, &near))
            .collect::<Vec<_>>()
    };
    let told = run([me(), other], 0);
    let outcomes: Vec<_> = told.iter().map(|b| (b.by, b.outcome)).collect();
    // Au même instant, le plus petit numéro d'abord.
    assert_eq!(
        outcomes,
        [(3, Outcome::Wounded), (PLAYER, Outcome::Struggled)]
    );
    assert_eq!(told, run([other, me()], 0));
    assert_eq!(told, run([me(), other], 1));

    // Le premier contact de l'image passe d'abord, quel que soit son numéro.
    let mut hunt = deadly();
    assert!(hunt.open_jaws(PLAYER));
    let _ = hunt.snap(0.05, 1, &[me(), other], &near);
    assert!(hunt.open_jaws(3));
    let told = hunt.snap(0.2, 1, &[me(), other], &near);
    assert_eq!(told[0].by, PLAYER);
    assert_eq!(told[1].outcome, Outcome::Struggled);
}

#[test]
fn a_dead_beast_neither_bites_nor_is_bitten() {
    let mut hunt = deadly();
    hunt.lay_down(dead(PREY, 0.0, 1, 100), NOWHERE);
    assert_eq!(bite(&mut hunt, 0), Outcome::Missed);
    // Morte, elle mord dans le vide, qu'on la compte encore debout ou non.
    let alive = prey(body(4, 0.0, 1.0));
    for near in [&[prey(body(PREY, 0.0, 0.0)), alive][..], &[alive]] {
        assert_eq!(
            bite_by(&mut hunt, body(PREY, 0.0, 0.0), near).outcome,
            Outcome::Missed
        );
    }
    // La suivante derrière elle, si.
    let near = [prey(across(PREY, 0.95)), prey(across(9, 1.05))];
    assert_eq!(bite_by(&mut hunt, me(), &near).on, Some(9));
    // Tuée gueule ouverte : elle mord dans le vide, et son issue vient quand la gueule se ferme.
    assert!(hunt.open_jaws(9));
    hunt.lay_down(dead(9, 0.0, 1, 100), NOWHERE);
    let near = [prey(body(4, 0.8, 1.0))];
    assert!(takes(&across(9, 1.0), near[0].shape));
    assert_eq!(hunt.snap(0.2, 1, &[across(9, 1.0)], &near), []);
    let told = hunt.snap(0.2, 1, &[across(9, 1.0)], &near);
    let missed = Bite {
        by: 9,
        on: None,
        outcome: Outcome::Missed,
    };
    assert_eq!(told, [missed]);
}

/// Point 11 : le joueur se blesse par `Wild::strike`, jamais ici, même donné parmi les proies.
#[test]
fn the_player_is_never_a_quarry() {
    let hunter = Shape {
        id: 41,
        ..body(41, 0.0, 0.0)
    };
    let mut hunt = deadly();
    let near = [prey(hunter), prey(across(PLAYER, 0.95))];
    for _ in 0..3 {
        assert_eq!(bite_by(&mut hunt, hunter, &near).outcome, Outcome::Missed);
        hunt.advance(STAGGER);
    }
    assert!(!hunt.is_wounded(PLAYER, SPECIES));
    // Il ne cache pas non plus celle d'à côté.
    let near = [near[0], near[1], prey(across(PREY, 1.05))];
    assert_eq!(bite_by(&mut hunt, hunter, &near).on, Some(PREY));
}

/// Point 14 : au jour 4, un carré peut porter une autre espèce sous les mêmes numéros.
#[test]
fn another_species_under_the_same_number_is_alive() {
    let mut hunt = deadly();
    hunt.lay_down(dead(PREY, 90.0, 3, 100), NOWHERE);
    hunt.dawn(4, NOWHERE);
    assert!(hunt.is_missing(PREY, SPECIES) && !hunt.is_missing(PREY, SPECIES + 1));
    let other = Quarry {
        species: SPECIES + 1,
        ..prey(across(PREY, 1.0))
    };
    assert_eq!(bite_by(&mut hunt, me(), &[other]).outcome, Outcome::Wounded);
    // Et elle mord.
    let near = [other, prey(body(9, 1.0, 1.0))];
    assert_eq!(bite_by(&mut hunt, other.shape, &near).on, Some(9));
}

#[test]
fn a_carcass_lasts_until_dawn_or_until_we_leave() {
    let mut hunt = deadly();
    hunt.lay_down(dead(1, 0.0, 4, 500), NOWHERE);
    hunt.lay_down(dead(2, 50.0, 4, 500), NOWHERE);
    // Le même jour, s'en éloigner ne change rien.
    hunt.dawn(4, NOWHERE);
    assert_eq!(lying(&hunt), [1, 2]);
    // En vue : à 170 m du joueur, mesurés jusqu'à elle.
    let near = [place(219.9, 0.0)];
    hunt.dawn(5, seen_from(&near));
    assert_eq!(lying(&hunt), [2]);
    hunt.lay_down(dead(3, 60.0, 5, 500), seen_from(&near));
    hunt.dawn(5, seen_from(&near));
    assert_eq!(lying(&hunt), [2, 3]);
    // On s'en éloigne en cours de journée.
    hunt.dawn(5, seen_from(&[place(220.1, 0.0)]));
    assert_eq!(lying(&hunt), [3]);
}

#[test]
fn a_killed_beast_is_back_two_days_later_out_of_sight() {
    let here = [place(0.0, 0.0)];
    let mut hunt = deadly();
    let hurt = |hunt: &mut Hunt, day: u32| {
        assert!(hunt.open_jaws(PLAYER));
        let told = hunt.snap(0.2, day, &[me()], &[prey(across(PREY, 1.0))]);
        rest(hunt, 9);
        told[0].outcome
    };
    assert_eq!(hurt(&mut hunt, 4), Outcome::Wounded);
    hunt.advance(STAGGER);
    assert_eq!(hurt(&mut hunt, 4), Outcome::Killed);
    let unlaid = hunt.clone();
    hunt.lay_down(dead(PREY, 0.0, 4, 500), NOWHERE);
    let mut watched = hunt.clone();
    // Qu'on ait couché son corps ou non, son jour est celui de sa mort.
    for mut hunt in [hunt, unlaid] {
        for (day, missing) in [(4, true), (5, true), (6, false)] {
            hunt.dawn(day, NOWHERE);
            assert_eq!(hunt.is_missing(PREY, SPECIES), missing, "jour {day}");
        }
        // Guérie, et de nouveau bonne à mordre.
        assert!(!hunt.is_wounded(PREY, SPECIES));
        assert_eq!(bite(&mut hunt, 0), Outcome::Wounded);
    }

    // Tant qu'on reste près de son corps, elle ne revient pas : jamais deux fois la même.
    for day in 5..9 {
        watched.dawn(day, seen_from(&here));
        assert!(watched.is_missing(PREY, SPECIES) && lying(&watched) == [PREY]);
    }
    watched.dawn(8, NOWHERE);
    assert!(!watched.is_missing(PREY, SPECIES) && lying(&watched).is_empty());
}

/// Une sauvegarde d'un jour d'avant : ce qui vient d'un jour à venir n'a pas eu lieu.
#[test]
fn a_day_that_goes_back_forgets_what_has_not_happened() {
    let mut hunt = deadly();
    for _ in 0..2 {
        assert!(hunt.open_jaws(PLAYER));
        let _ = hunt.snap(0.2, 9, &[me()], &[prey(across(PREY, 1.0))]);
        rest(&mut hunt, 9);
        hunt.advance(STAGGER);
    }
    hunt.lay_down(dead(PREY, 0.0, 9, 500), NOWHERE);
    hunt.dawn(9, NOWHERE);
    assert!(hunt.is_missing(PREY, SPECIES) && lying(&hunt) == [PREY]);
    hunt.dawn(3, seen_from(&[place(0.0, 0.0)]));
    assert!(!hunt.is_missing(PREY, SPECIES) && lying(&hunt).is_empty());
}

#[test]
fn sixteen_carcasses_at_most() {
    // À l'est, tous les mètres ; la deuxième et la quatrième hors de la vue d'un joueur à l'origine.
    let x = |id: u32| match id {
        2 => 200.0,
        4 => 900.0,
        _ => id as f32,
    };
    let here = [place(0.0, 0.0)];
    let mut hunt = Hunt::new();
    (1..=16).for_each(|id| hunt.lay_down(dead(id, x(id), 1, 500), seen_from(&here)));
    assert_eq!(lying(&hunt).len(), 16);
    hunt.lay_down(dead(17, 17.0, 1, 500), seen_from(&here));
    // La plus ancienne hors de vue, pas la plus lointaine ni la première couchée.
    let left: Vec<u32> = (1..=17).filter(|id| *id != 2).collect();
    assert_eq!(lying(&hunt), left);
    assert!(
        hunt.is_missing(2, SPECIES),
        "sans corps, elle manque quand même"
    );
    hunt.lay_down(dead(18, 18.0, 1, 500), seen_from(&here));
    assert!(!lying(&hunt).contains(&4));
    // La même recouchée ne prend pas deux places.
    hunt.lay_down(dead(18, 25.0, 1, 500), seen_from(&here));
    assert_eq!(lying(&hunt).len(), 16);
}

/// Les seize en vue : la plus lointaine du joueur part, ni la première couchée ni la plus loin de la
/// dernière tuée.
#[test]
fn with_sixteen_in_sight_the_farthest_goes() {
    let x = |id: u32| if id == 7 { 100.0 } else { id as f32 };
    let here = [place(0.0, 0.0)];
    let mut hunt = Hunt::new();
    (1..=16).for_each(|id| hunt.lay_down(dead(id, x(id), 1, 500), seen_from(&here)));
    // La dernière tombe à côté de la septième, loin de la première.
    hunt.lay_down(dead(17, 99.0, 1, 500), seen_from(&here));
    let left: Vec<u32> = (1..=17).filter(|id| *id != 7).collect();
    assert_eq!(lying(&hunt), left);
}

#[test]
fn senseless_bodies_and_numbers_are_harmless() {
    for bad in [f32::NAN, f32::INFINITY, f32::NEG_INFINITY] {
        let at = |i: usize, mut shape: Shape| {
            let fields = [
                &mut shape.heading,
                &mut shape.front,
                &mut shape.back,
                &mut shape.girth,
                &mut shape.radius,
                &mut shape.feet,
                &mut shape.lift,
                &mut shape.tall,
            ];
            *fields.into_iter().nth(i).unwrap() = bad;
            shape
        };
        for i in 0..8 {
            let shape = at(i, across(PREY, 1.0));
            assert!(!takes(&me(), shape) && !takes(&at(i, me()), across(PREY, 1.0)));
            // Elle ne cache pas la bête saine d'à côté, et l'image d'après la retrouve.
            let near = [prey(shape), prey(across(9, 1.0))];
            assert_eq!(caught(&me(), &near), Some(9));
            let mut hunt = Hunt::new();
            assert!(hunt.open_jaws(PLAYER));
            let _ = hunt.snap(0.09, 1, &[me()], &near[..1]);
            let told = hunt.snap(0.09, 1, &[me()], &[prey(across(PREY, 1.0))]);
            assert_eq!(told[0].outcome, Outcome::Wounded);
        }
    }
    let huge = sized(across(PREY, 1.0), f32::MAX);
    let inverted = sized(across(PREY, 1.0), -1.0);
    let corners = [i32::MIN, 0, i32::MAX].map(|v| Vec2 { x: v, y: v });
    for at in corners {
        for to in corners {
            let mut hunt = deadly();
            assert!(hunt.open_jaws(PLAYER));
            for (at, to) in [(at, to), (to, at), (at, to), (to, at)] {
                let near =
                    [huge, inverted].map(|shape| quarry(Shape { at: to, ..shape }, i32::MIN));
                let _ = hunt.snap(0.1, 1, &[Shape { at, ..me() }], &near);
            }
            for (id, at) in (0..40).zip([at, to].into_iter().cycle()) {
                let players = [to];
                let sight = Sight {
                    players: &players,
                    reach_mm: i32::MIN,
                };
                let carcass = Carcass {
                    at,
                    ..dead(id, 0.0, u32::MAX, u64::MAX)
                };
                hunt.lay_down(carcass, sight);
            }
            hunt.dawn(0, NOWHERE);
            hunt.dawn(u32::MAX, NOWHERE);
            hunt.advance(u32::MAX);
        }
    }
    let mut hunt = Hunt::new();
    assert!(
        !hunt.is_wounded(7, SPECIES)
            && !hunt.is_missing(7, SPECIES)
            && hunt.grip_of(7).is_none()
            && !hunt.let_go(7)
            && hunt.pace(7, SPECIES) == 100
    );
    // Une gueule sans corps se referme sur rien, et ne reste pas ouverte.
    assert!(hunt.open_jaws(7));
    assert_eq!(hunt.snap(0.2, 1, &[], &[prey(across(PREY, 1.0))]), []);
    assert_eq!(
        hunt.snap(0.2, 1, &[], &[prey(across(PREY, 1.0))])[0].on,
        None
    );
    rest(&mut hunt, 5);
    assert!(hunt.open_jaws(7));
}

/// Une gueule ordinaire, à longue portée.
const EATER: Feeder = Feeder {
    mouth: Mouth {
        jaw_mm: 60,
        mouth_mm: 90,
        gape_mm: 36,
        shape: MouthShape::Crescent,
    },
    mass_g: 9_600,
    base_g: 400,
    hip_mm: 3_000,
    eats_flesh: true,
};

/// Une bête mordue lâche la carcasse, et la morsure qui glisse sur elle n'y change rien.
#[test]
fn a_bitten_beast_lets_go_of_its_carcass() {
    for (gap, lets) in [(0, true), (9, false)] {
        let mut hunt = Hunt::new();
        assert!(hunt.set_species(SPECIES, EATER, Some(Arc::new(three_bones()))));
        hunt.lay_down(dead(9, 1.0, 1, 50_000), NOWHERE);
        let beast = across(PREY, 1.0);
        let eater = hunt.eater(&beast, SPECIES).unwrap();
        let on = Which { id: 9, day: 1 };
        let place = hunt.any_place(&eater, on).unwrap();
        hunt.grip(&eater, on, place);
        assert!(hunt.grip_of(PREY).is_some());
        bite(&mut hunt, gap);
        assert_eq!(hunt.grip_of(PREY).is_none(), lets);
        let why = Why::Hurt;
        let hurt = |end: &End| end.fate == Fate::LetGo { mark: Some(0), why };
        assert_eq!(
            hunt.take_ends().iter().filter(|e| hurt(e)).count(),
            usize::from(lets)
        );
    }
}

/// Une longue partie de chasse tirée d'une graine : dix bêtes qui courent, mordent, meurent et sont
/// mangées. Les deux premiers jours, personne ne meurt ; de temps en temps, toutes mordent à la fois.
/// `turned` : les corps arrivent dans un autre ordre.
fn story(seed: u64, turned: bool) -> (Hunt, Vec<Bite>, u32) {
    let mut rng = Rng::new(seed);
    let mut hunt = deadly();
    assert!(hunt.set_species(SPECIES, EATER, Some(Arc::new(three_bones()))));
    let mut told = Vec::new();
    let (mut day, mut eaten) = (1, 0);
    let mut herd: Vec<Shape> = (0..10)
        .map(|id| body(id, id as f32 % 3.0, id as f32 / 3.0))
        .collect();
    for image in 0..15_000 {
        hunt.set_deadly(image >= 3_000);
        // Mordre fait lâcher la carcasse : trois secondes, le temps qu'une prise cède.
        if image % 100 == 0 {
            for id in 0..10 {
                let _ = hunt.open_jaws(id);
            }
        }
        for shape in &mut herd {
            shape.heading += rng.range(-300, 300) as f32 / 1_000.0;
            shape.at.x = (shape.at.x + rng.range(-150, 150)).clamp(0, 3_000);
            shape.at.y = (shape.at.y + rng.range(-150, 150)).clamp(0, 3_000);
        }
        if rng.below(12) == 0 {
            let _ = hunt.open_jaws(rng.below(10));
        }
        let mut near: Vec<Quarry> = (herd.iter())
            .map(|shape| quarry(*shape, shape.id as i32 % 4 - 1))
            .filter(|q| !hunt.is_missing(q.shape.id, SPECIES))
            .collect();
        let mut jaws: Vec<Shape> = near.iter().map(|q| q.shape).collect();
        if turned {
            near.reverse();
            jaws.rotate_left(near.len() / 2);
        }
        let delta = rng.range(5, 60) as f32 / 1_000.0;
        let bites = hunt.snap(delta, day, &jaws, &near);
        for bite in bites.iter().filter(|b| b.outcome == Outcome::Killed) {
            let id = bite.on.unwrap();
            hunt.lay_down(dead(id, id as f32, day, 3_000), NOWHERE);
        }
        told.extend(bites);
        hunt.advance(rng.below(30));
        let on = Which {
            id: rng.below(10),
            day,
        };
        let beast = herd[rng.below(10) as usize];
        if let Some(eater) = hunt.eater(&beast, SPECIES) {
            if let Ok(place) = hunt.any_place(&eater, on) {
                hunt.grip(&eater, on, place);
            }
        }
        let gave = |end: &&End| matches!(end.fate, Fate::Gave { .. });
        hunt.pull(delta, &jaws);
        eaten += hunt.take_ends().iter().filter(gave).count() as u32;
        if image % 1_500 == 1_499 {
            day += 1;
            // Trois mètres autour d'une place tirée : quelques carcasses en vue.
            let players = [place(rng.below(10) as f32, 0.0)];
            let sight = Sight {
                players: &players,
                reach_mm: 1_500,
            };
            hunt.dawn(day, sight);
        }
    }
    (hunt, told, eaten)
}

#[test]
fn the_same_story_ends_the_same_whatever_the_order_of_the_bodies() {
    for seed in 0..3 {
        let one = story(seed, false);
        assert_eq!(one, story(seed, false));
        assert_eq!(one, story(seed, true));
        for outcome in [
            Outcome::Missed,
            Outcome::Slipped,
            Outcome::Wounded,
            Outcome::Killed,
            Outcome::Struggled,
        ] {
            let count = one.1.iter().filter(|b| b.outcome == outcome).count();
            assert!(count > 3, "{outcome:?} : {count}");
        }
        assert!(one.2 > 20, "{} prises", one.2);
    }
}

#[test]
fn fresh_flesh_feeds_by_the_grip_alone_and_never_sickens() {
    let eats = |diet: Option<Diet>, kind: u8| {
        let mut wild = Solo::new(WildConfig {
            body: Body {
                senses: Some(BodySenses {
                    bite_pm: 24,
                    diet,
                    ..BodySenses::default()
                }),
                ..Body::default()
            },
            ..WildConfig::default()
        });
        let senses = Senses {
            player: Vec2 { x: 400_000, y: 0 },
            warmth: 150,
            acting: true,
            meal: Some(Meal {
                kind,
                food: 1_300,
                water: 0,
                plant: None,
            }),
            ..Senses::default()
        };
        // Vingt secondes à manger, assez pour tomber malade de charogne.
        let before = wild.vitals().reserves()[0];
        wild.step(&senses);
        (0..29).for_each(|_| wild.step(&senses));
        // Mâcher ne rend rien : seule la prise qui cède nourrit.
        assert!(kind != FLESH || wild.vitals().reserves()[0] <= before);
        let hunger = wild.vitals().reserves()[0];
        let fed = wild.feed_flesh(333_333);
        let first = wild.vitals().reserves()[0] - hunger;
        assert_eq!(fed, first > 0);
        (0..570).for_each(|_| wild.step(&senses));
        let told = wild.drain_events();
        let ill = told.iter().any(|e| {
            let bad = matches!(e, WildEvent::Foul | WildEvent::Sickened { .. });
            bad || wild.vitals().sick()
        });
        (told.contains(&WildEvent::Ate { kind }), first, ill)
    };
    let (ate, first, ill) = eats(Some(Diet::Omnivore), FLESH);
    // Un tiers de repas rend 13 % de la faim, sans la décote des plantes.
    assert!(
        ate && !ill && (first - FULL * 13 / 100).abs() < 30,
        "{first}"
    );
    assert!(!eats(Some(Diet::Grazer), FLESH).0 && !eats(None, FLESH).0);
    assert!(
        eats(Some(Diet::Omnivore), 4).2,
        "la charogne, elle, a mauvais goût"
    );
}

// ---------------------------------------------------------------- corrections du 27/12

/// La plaie appartient à l'espèce, comme la mort : le numéro peut passer à une autre dans la minute.
#[test]
fn another_species_under_the_same_number_is_not_wounded() {
    let mut hunt = deadly();
    assert_eq!(bite(&mut hunt, 0), Outcome::Wounded);
    hunt.note_charge(PREY, SPECIES + 1);
    assert!(!hunt.has_charged(PREY, SPECIES));
    hunt.note_charge(PREY, SPECIES);
    assert!(hunt.has_charged(PREY, SPECIES) && !hunt.has_charged(PREY, SPECIES + 1));
    assert!(!hunt.is_wounded(PREY, SPECIES + 1) && hunt.pace(PREY, SPECIES + 1) == 100);
    // Sa première morsure la blesse, elle ne la tue pas.
    hunt.advance(STAGGER);
    let other = Quarry {
        species: SPECIES + 1,
        ..prey(across(PREY, 1.0))
    };
    let told = bite_by(&mut hunt, me(), &[other]);
    assert_eq!(told.outcome, Outcome::Wounded);
    assert!(!hunt.is_missing(PREY, SPECIES + 1));
}

/// La plaie se souvient de la charge : la rouvrir n'en rend pas, une plaie neuve si.
#[test]
fn a_wound_remembers_the_charge_it_was_worth() {
    let mut hunt = Hunt::new();
    hunt.note_charge(PREY, SPECIES);
    assert_eq!(bite(&mut hunt, 0), Outcome::Wounded);
    assert!(!hunt.has_charged(PREY, SPECIES));
    hunt.note_charge(PREY, SPECIES);
    hunt.advance(STAGGER);
    assert_eq!(bite(&mut hunt, 0), Outcome::Wounded);
    assert!(hunt.has_charged(PREY, SPECIES));
    hunt.advance(WOUND);
    assert_eq!(bite(&mut hunt, 0), Outcome::Wounded);
    assert!(!hunt.has_charged(PREY, SPECIES));
}

/// Une bille passe à 15 m/s au bord de la gueule : elle n'y est que 7 ms. À toute cadence d'images, on
/// regarde aux mêmes instants : à 0,200 s elle est prise, entre 0,200 et 0,210 s jamais.
#[test]
fn the_frame_rate_never_changes_what_the_jaws_find() {
    for (middle, outcome) in [(0.200, Outcome::Wounded), (0.205, Outcome::Missed)] {
        let ball = |after: f32| Shape {
            front: 0.02,
            back: 0.02,
            girth: 0.02,
            radius: 0.02,
            ..body(PREY, 15.0 * (after - middle), 0.916)
        };
        for rate in [25.0f32, 30.0, 50.0, 60.0, 144.0, 240.0] {
            let delta = 1.0 / rate;
            let mut hunt = Hunt::new();
            assert_eq!(hunt.snap(delta, 1, &[me()], &[prey(ball(0.0))]), []);
            assert!(hunt.open_jaws(PLAYER));
            let mut told = Vec::new();
            for image in 1..=(0.4 * rate) as u32 {
                let now = ball(image as f32 * delta);
                told.extend(hunt.snap(delta, 1, &[me()], &[prey(now)]));
            }
            let outcomes: Vec<_> = told.iter().map(|b| b.outcome).collect();
            assert_eq!(outcomes, [outcome], "{rate} images/s, à {middle} s");
        }
    }
}

/// Un bond de 0,6 m vers l'amont d'une pente à 30° : une petite proie s'y mord, sur le plat non.
#[test]
fn a_jump_uphill_still_bites() {
    let jumper = Shape {
        feet: 0.6,
        lift: 0.6,
        ..me()
    };
    let small = |feet: f32| Shape {
        feet,
        tall: 0.2,
        ..across(PREY, 1.0)
    };
    assert!(takes(&jumper, small(30.0_f32.to_radians().tan())));
    assert!(!takes(&jumper, small(0.0)));
    assert!(!takes(&jumper, small(-0.5)));
}

/// Un long museau traverse la bête que l'on touche : on mord toujours ce que l'on touche.
#[test]
fn a_long_snout_bites_what_it_touches() {
    let long = Shape {
        front: 1.6,
        back: 0.5,
        radius: 0.4,
        ..me()
    };
    let flank = |z: f32| Shape {
        radius: 0.7,
        ..across(PREY, z)
    };
    // Les collisions l'arrêtent à 0,75 m de son milieu, plus la demi-largeur de la bête.
    for z in [0.6, 0.8, 0.95, 1.2, 1.6, 2.0] {
        assert!(takes(&long, flank(z)), "à {z} m");
    }
    assert!(!takes(&long, flank(2.11)) && !takes(&long, flank(-0.8)));
    // Un ami mord comme nous.
    let friend = Shape {
        id: PLAYER - 1,
        ..long
    };
    assert!(takes(&friend, flank(0.9)));
    let beast = Shape { id: 9, ..long };
    // Entre bêtes, les collisions gardent toute la longueur : rien ne change.
    assert!(!takes(&beast, flank(0.9)));
}

/// Deux joueurs : une carcasse est en vue dès que l'un des deux la voit.
#[test]
fn a_carcass_seen_by_either_player_stays() {
    let near = place(20.0, 0.0);
    let away = place(5_000.0, 0.0);
    for (players, left) in [
        ([near, away], vec![PREY]),
        ([away, near], vec![PREY]),
        ([away, away], vec![]),
    ] {
        let mut hunt = deadly();
        hunt.lay_down(dead(PREY, 0.0, 1, 500), seen_from(&players));
        hunt.dawn(2, seen_from(&players));
        assert_eq!(lying(&hunt), left);
    }
}
