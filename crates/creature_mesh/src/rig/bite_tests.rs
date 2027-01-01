//! Ce qu'une gueule trouve sur un corps mort (spec 054) : la table, la place, le ressort. Les corps du joueur et
//! quelques bêtes, peau d'aperçu ; les 52 espèces passent par l'exemple `carrion`.

use super::tug::{Hold, Tug};
use super::{
    body_flesh, eater_mouth, BodyPlan, Capsule, Carcass, Flesh, Hide, Maw, Print, Rest, Ring, Touch,
};
use crate::species::{draw, Reference};
use crate::{build, dress, families, Dressed, Pattern, Quality, Stop};
use creature_core::Recipe;
use fast_surface_nets::glam::Vec3;
use std::sync::Arc;

pub(super) fn bodies() -> Vec<(Recipe, Dressed)> {
    let plain = Pattern {
        feed: 0.037,
        kill: 0.0605,
        axis: 1.0,
        steps: 0,
        seed: 1,
    };
    let own = Reference::of(&families::fan_wing().unwrap());
    let drawn = draw(3, 6, &own).into_iter().map(|s| s.recipe);
    let all = families::all().unwrap().into_iter().chain(drawn);
    all.map(|recipe| {
        let mesh = build(&recipe, Quality::Preview).unwrap();
        (recipe, dress(mesh, &plain))
    })
    .collect()
}

fn flat(from: Vec3, _: Vec3) -> Option<(Vec3, Vec3)> {
    Some((Vec3::new(from.x, 0.0, from.z), Vec3::Y))
}

fn dead(recipe: &Recipe, skin: &Dressed, side: f64) -> Carcass {
    let plan = BodyPlan::read(recipe, &skin.mesh.skeleton).unwrap();
    let lift = Vec3::Y * skin.mesh.skeleton.ground_lift();
    let held = skin.mesh.positions.iter().zip(&skin.mesh.weights);
    let touch = Touch::of(
        &plan,
        held.map(|(p, w)| (*p + lift, usize::from(w.bones[0]))),
    );
    let capsules: Vec<Capsule> = Flesh::bare(&plan);
    let rest = Rest {
        at: Vec3::new(3.0, 0.0, -2.0),
        heading: 0.7,
        side,
        seed: 5,
    };
    Carcass::lying(Arc::new(plan), capsules, &touch, rest, &mut flat)
}

#[test]
fn a_turn_starts_at_the_back_and_goes_left() {
    for (recipe, skin) in bodies() {
        let plan = BodyPlan::read(&recipe, &skin.mesh.skeleton).unwrap();
        for i in 0..plan.bones.len() {
            let ring = Ring::of(&plan, i);
            let axes = [ring.axis, ring.zero, ring.left];
            assert!(axes.iter().all(|a| (a.length() - 1.0).abs() < 1e-3));
            assert!(ring.zero.dot(ring.left).abs() < 1e-3 && ring.zero.dot(ring.axis).abs() < 1e-3);
            assert!(ring.left.x > -1e-3, "bone {i} turns right");
            if plan.neck.contains(&i) && ring.axis.y > 0.8 {
                assert!(ring.zero.z < 0.0, "a raised neck starts at the throat");
            }
            if plan.trunk.contains(&i) && ring.axis.z.abs() > 0.7 {
                assert!(ring.zero.y > 0.0, "trunk {i} starts at the belly");
            }
            for turn in [0.0, 130.0, 400.0, 750.0, 990.0] {
                let (along, read) = ring.read(ring.point(300.0) + ring.way(turn) * 0.1);
                // Un cheveu à droite du dos se lit 999,99.
                let off = (read - turn + 500.0).rem_euclid(1_000.0) - 500.0;
                assert!((along - 300.0).abs() < 0.5 && off.abs() < 0.5);
            }
        }
    }
}

#[test]
fn every_body_gives_a_table_and_a_mouth() {
    for (n, (recipe, skin)) in bodies().iter().enumerate() {
        let table = body_flesh(recipe, skin, false, &Stop::default()).expect("a table");
        assert!(table.is_sound());
        let volume = creature_core::Body::of(recipe).volume_mm3 / 1_000;
        let share = table.flesh_cm3() * 1_000 / volume;
        let mouth = eater_mouth(skin);
        println!("body {n}: flesh {share} pm of its volume, {mouth:?}");
        // Deux moitiés d'un même corps : autant de chair à gauche qu'à droite.
        for (i, segment) in skin.mesh.layout.segments().iter().enumerate() {
            let twin = skin.mesh.layout.segments().get(i + 1);
            let paired = twin.filter(|t| t.source == segment.source);
            if paired.is_some() {
                let [a, b] = [i, i + 1].map(|k| f64::from(table.bones[k].flesh_cm3));
                let whole = table.flesh_cm3() as f64;
                // Une peau d'aperçu partage mal le milieu du corps : deux millièmes du tout.
                let most = 0.15 * a.max(b) + 0.002 * whole;
                assert!((a - b).abs() <= most, "body {n}, bone {i}: {a} {b}");
            }
        }
        assert!((150..1_300).contains(&share), "{share}");
        assert!(mouth.mouth_mm > 3 && mouth.jaw_mm > 3);
        let raised = Stop::default();
        raised.raise();
        assert_eq!(body_flesh(recipe, skin, false, &raised), None);
    }
}

#[test]
fn a_place_found_is_shown_back() {
    for (n, (recipe, skin)) in bodies().iter().enumerate().step_by(2) {
        let plan = BodyPlan::read(recipe, &skin.mesh.skeleton).unwrap();
        let hide = Hide::of(&skin.mesh);
        for side in [-1.0, 1.0] {
            let dead = dead(recipe, skin, side);
            let posed = hide.posed(&plan, dead.pose());
            for point in posed.iter().step_by(posed.len() / 60) {
                let maw = Maw {
                    at: *point + Vec3::Y * 0.02,
                    ahead: Vec3::NEG_Y,
                    up: Vec3::X,
                };
                let place = hide.under(&plan, &posed, maw, |_| 0.0).expect("a place");
                let (back, _) = hide.show(&posed, place.at_mm).unwrap();
                let most = (0.02 * plan.hip_height as f32).max(0.03);
                let gap = back.distance(place.point);
                assert!(gap < most, "body {n}: {gap} m from {place:?}");
                let way = Vec3::from(place.way.map(f32::from)).length();
                assert!((way - 127.0).abs() < 1.5, "{way}");
            }
        }
    }
}

/// Le repère d'un creux suit la peau, au flanc comme au bout d'un os, et se pose où elle est posée.
#[test]
fn a_hollow_follows_the_skin() {
    for (n, (recipe, skin)) in bodies().iter().enumerate().step_by(2) {
        let plan = BodyPlan::read(recipe, &skin.mesh.skeleton).unwrap();
        let hide = Hide::of(&skin.mesh);
        let table = body_flesh(recipe, skin, false, &Stop::default()).unwrap();
        let dead = dead(recipe, skin, -1.0);
        let posed = hide.posed(&plan, dead.pose());
        for (bone, place, sector) in [(plan.trunk[0], 2, 2), (plan.head, 4, 0)] {
            let spot = table.bones[bone].spots[place][sector];
            if !spot.has_skin {
                continue;
            }
            let print = Print {
                bone,
                at_mm: spot.at_mm,
                way: [0, 127, 0],
                wide_mm: 60,
                long_mm: 60,
                tear_mm: 60,
            };
            let hollow = hide.hollow(&plan, print).expect("a hollow");
            assert!((hollow.away.length() - 1.0).abs() < 1e-3);
            assert!(hollow.away.dot(hollow.ahead).abs() < 1e-3);
            assert!(hollow.edge > 0.0 && hollow.sag.iter().all(|s| s.is_finite()));
            let (turn, at) = hide.carried(&plan, dead.pose(), &hollow);
            let (shown, normal) = hide.show(&posed, spot.at_mm).unwrap();
            println!(
                "body {n} bone {bone}: sag {:?}, edge {}",
                hollow.sag, hollow.edge
            );
            assert!(at.distance(shown) < 1e-3, "body {n}: {at} {shown}");
            assert!(
                (turn * hollow.away).dot(normal) > 0.7,
                "body {n}: turned wrong"
            );
        }
        assert!(hide
            .hollow(
                &plan,
                Print {
                    bone: 0,
                    at_mm: [0; 3],
                    way: [0; 3],
                    wide_mm: 0,
                    long_mm: 60,
                    tear_mm: 0,
                }
            )
            .is_none());
    }
}

#[test]
fn a_tugged_body_stirs_then_lies_as_before() {
    const FRAME: f64 = 1.0 / 60.0;
    let mut stirred = 0;
    for (n, (recipe, skin)) in bodies().iter().enumerate() {
        let mut dead = dead(recipe, skin, 1.0);
        let laid = dead.laid().pose.clone();
        let plan = BodyPlan::read(recipe, &skin.mesh.skeleton).unwrap();
        let bitten = [plan.head, plan.legs[0].lower, plan.trunk[0]];
        for bone in bitten {
            let mut tug = Tug::default();
            let at = laid[bone].origin + laid[bone].basis.y_axis * plan.bones[bone].length as f32;
            let hold = Hold {
                eater: 1,
                bone,
                at_rest: plan.bones[bone].tail,
                at,
                toward: Vec3::new(0.3, 0.4, 1.0),
                mass: 60.0,
                wide: 0.12,
            };
            assert!(tug.grip(&dead, hold));
            tug.pull(1, 1.0);
            let mut far = 0.0_f32;
            for _ in 0..50 {
                let pose = dead.stir(&mut tug, FRAME, &mut flat);
                let gaps = pose
                    .iter()
                    .zip(&laid)
                    .map(|(a, b)| a.origin.distance(b.origin));
                far = gaps.fold(far, f32::max);
                assert!(pose.iter().all(super::Frame::is_finite));
                // La racine porte le corps.
                let root = plan.trunk[0];
                assert_eq!(pose[root], laid[root], "body {n}: the root moved");
            }
            let strain = tug.strain(1, &super::Frame::IDENTITY).unwrap();
            assert!(strain.by.length() < 0.15, "{strain:?}");
            assert!(tug.strain(2, &super::Frame::IDENTITY).is_none());
            stirred += usize::from(far > 0.002);
            tug.let_go(1);
            let mut frames = 0;
            while !tug.is_still() {
                dead.stir(&mut tug, FRAME, &mut flat);
                frames += 1;
                assert!(frames < 180, "body {n}, bone {bone}: never still");
            }
            assert_eq!(dead.pose(), laid.as_slice());
            println!("body {n} bone {bone}: {far:.4} m, still after {frames} frames");
        }
    }
    assert!(stirred > 8, "only {stirred} tugs moved a body");
}
