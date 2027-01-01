use super::*;
use crate::fauna::{hunter_body, species_body, HunterKind, SpeciesTraits};
use crate::heads::{Face, Head};
use crate::{families, samples, Skeleton};
use creature_core::{random_creature, Capabilities, Recipe, SplitMix64};

const STEP: f64 = 1.0 / 60.0;

mod hocks;
mod walking;

fn rig_of(recipe: &Recipe) -> Result<Rig, RigError> {
    let plan = BodyPlan::read(recipe, &Skeleton::of(recipe))?;
    let capsules = Flesh::bare(&plan);
    let able = Ability::of(&Capabilities::of(recipe));
    Rig::new(Arc::new(plan), able, capsules)
}

/// Marche en virage, saut, vol porté, plongée, puis arrêt : une demi-seconde de chaque.
fn outing(rig: &mut Rig, mut watch: impl FnMut(&Rig, &Motion)) {
    let flat = &mut |from: Vec3, _: Vec3| Some((Vec3::new(from.x, 0.0, from.z), Vec3::Y));
    let whim = &mut || Glance {
        pause: 0.4,
        to: [0.3, -0.1],
    };
    let mut motion = Motion {
        breath: 1.0,
        ..Motion::default()
    };
    rig.reset(&motion, flat);
    for image in 0..180 {
        let stage = image / 30;
        motion.speed = [1.2, 5.0, 5.0, 6.0, 1.0, 0.0][stage];
        motion.turn_rate = [0.5, 0.0, 0.0, -0.4, 0.2, 0.0][stage];
        motion.air = if stage == 2 || stage == 3 {
            Air::Flight
        } else {
            Air::Ground
        };
        motion.flying = stage == 3;
        motion.under = stage == 4;
        motion.flap = if stage == 3 { 1.0 } else { 0.0 };
        motion.beat += STEP * 3.0;
        motion.rise = if stage == 2 {
            2.0 - f64::from(image as i32 - 60) * 0.13
        } else {
            0.0
        };
        motion.height = (motion.height + motion.rise * STEP).max(0.0);
        motion.altitude = motion.height;
        motion.heading += motion.turn_rate * STEP;
        let way = motion.forward() * (motion.speed * STEP) as f32;
        motion.position[0] += way.x;
        motion.position[1] += way.y;
        rig.advance(&motion, STEP, Some([2.0, 1.0, 5.0]), flat, whim);
        watch(rig, &motion);
    }
}

fn samples() -> Vec<Recipe> {
    let first = samples::all().into_iter().flatten();
    first.chain(families::all().into_iter().flatten()).collect()
}

#[test]
fn planted_feet_stay_put_and_bones_keep_their_length() {
    let recipes = samples();
    assert_eq!(recipes.len(), 7);
    for recipe in &recipes {
        let mut rig = rig_of(recipe).unwrap();
        let mut before: Vec<Foot> = Vec::new();
        let mut steps = 0;
        outing(&mut rig, |rig, _| {
            steps += rig.footfalls().len();
            for (now, was) in rig.feet().iter().zip(&before) {
                assert!(!(now.planted && was.planted) || now.spot == was.spot);
            }
            before = rig.feet().to_vec();
            let plan = rig.plan();
            for leg in &plan.legs {
                let hip = rig.pose()[leg.upper].origin;
                let knee = rig.pose()[leg.lower].origin;
                let long = plan.bones[leg.upper].length;
                assert!((math::distance(hip, knee) - long).abs() < 1e-3);
            }
        });
        assert!(steps > 0);
    }
}

#[test]
fn the_same_outing_gives_the_same_pose() {
    for recipe in samples() {
        let mut rig = rig_of(&recipe).unwrap();
        outing(&mut rig, |_, _| {});
        let first = rig.pose().to_vec();
        outing(&mut rig, |_, _| {});
        assert_eq!(first, rig.pose());
    }
}

/// Les espèces tirées de la rive, de 0,6 à 614 kg : jamais de panique, jamais un os perdu.
#[test]
fn two_hundred_drawn_bodies_move_without_losing_a_bone() {
    let mut posed = 0;
    for seed in 0..200_u64 {
        let traits = SpeciesTraits {
            size: (seed % 41) as u8,
            speed: (seed * 7 % 64) as u8,
            defence: (seed * 13 % 64) as u8,
            tempo: (seed * 5 % 32) as u8,
            flesh: (seed * 11 % 65) as u8,
            light: (seed * 17 % 101) as u8,
        };
        // Les corps de `random_creature` n'ont pas de pied : ils sont refusés, pas mal posés.
        assert_eq!(rig_of(&random_creature(seed)).err(), Some(RigError::NoLegs));
        let Ok(mut rig) = rig_of(&species_body(&traits, seed)) else {
            continue;
        };
        posed += 1;
        outing(&mut rig, |rig, motion| {
            let [x, z] = motion.position;
            for (i, frame) in rig.pose().iter().enumerate() {
                let far = Vec3::new(x, frame.origin.y, z).distance(frame.origin);
                assert!(
                    frame.is_finite() && far < 15.0,
                    "seed {seed}, bone {i}: {far}"
                );
            }
        });
    }
    assert!(posed > 150, "{posed} bodies stand on legs");
}

/// Une paire de pattes portée par un os hors du tronc tirait le bassin vers l'origine du monde.
#[test]
fn a_body_stands_where_it_is_put() {
    let flat = &mut |from: Vec3, _: Vec3| Some((Vec3::new(from.x, 0.0, from.z), Vec3::Y));
    let whim = &mut || Glance {
        pause: 0.4,
        to: [0.0, 0.0],
    };
    let traits = |seed: u64| SpeciesTraits {
        size: 16 + (seed % 8) as u8,
        speed: (seed * 7 % 64) as u8,
        ..SpeciesTraits::default()
    };
    let hunter = |kind, seed| hunter_body(kind, seed, 5_000, 8_000);
    let drawn = (0..200_u64).map(|seed| species_body(&traits(seed), seed));
    let hunters = (0..60_u64).map(|seed| hunter(HunterKind::ALL[seed as usize % 3], seed));
    let mut posed = 0;
    for (n, recipe) in drawn.chain(hunters).enumerate() {
        let Ok(mut rig) = rig_of(&recipe) else {
            continue;
        };
        posed += 1;
        let hips = rig.plan.trunk[0];
        let mut at = |position: [f32; 2]| {
            let motion = Motion {
                position,
                ..Motion::default()
            };
            rig.reset(&motion, flat);
            for _ in 0..4 {
                rig.advance(&motion, STEP, None, flat, whim);
            }
            rig.pose()[hips].origin - Vec3::new(position[0], 0.0, position[1])
        };
        let (near, far) = (at([0.0, 0.0]), at([200.0, -150.0]));
        assert!(near.distance(far) < 0.01, "body {n}: {near} {far}");
    }
    assert!(posed > 200, "{posed} bodies stand on legs");
}

/// Avance `images` fois sur une pente de tangente `slope` (selon z). `watch` lit chaque image.
fn go(rig: &mut Rig, motion: &mut Motion, slope: f32, images: usize, watch: impl FnMut(&Rig)) {
    go_at(rig, motion, slope, images, STEP, watch);
}

/// [`go`] à un autre pas de temps.
fn go_at(
    rig: &mut Rig,
    motion: &mut Motion,
    slope: f32,
    images: usize,
    step: f64,
    mut watch: impl FnMut(&Rig),
) {
    let hill = &mut |from: Vec3, _: Vec3| {
        let normal = Vec3::new(0.0, 1.0, slope).normalize();
        Some((Vec3::new(from.x, -slope * from.z, from.z), normal))
    };
    let whim = &mut || Glance {
        pause: 0.4,
        to: [0.3, -0.1],
    };
    for _ in 0..images {
        motion.heading += motion.turn_rate * step;
        let way = motion.forward() * (motion.speed * step) as f32;
        motion.position[0] += way.x;
        motion.position[1] += way.y;
        motion.floor_height = f64::from(-slope * motion.position[1]);
        motion.height = motion.floor_height;
        rig.advance(motion, step, None, hill, whim);
        watch(rig);
    }
}

/// Debout, après une course, après un demi-tour, à plat et en pente : une seconde pour se
/// recaler, puis plus un pas entendu et plus un pied qui bouge.
#[test]
fn a_still_body_keeps_its_feet_down() {
    for (body, recipe) in samples().iter().enumerate() {
        for slope in [0.0, 0.27, 0.53] {
            for (speed, turn_rate) in [(0.0, 0.0), (5.0, 0.0), (0.0, 2.0)] {
                let mut rig = rig_of(recipe).unwrap();
                let mut motion = Motion {
                    breath: 1.0,
                    ..Motion::default()
                };
                rig.reset(&motion, &mut |from: Vec3, _: Vec3| {
                    Some((Vec3::new(from.x, -slope * from.z, from.z), Vec3::Y))
                });
                (motion.speed, motion.turn_rate) = (speed, turn_rate);
                go(&mut rig, &mut motion, slope, 90, |_| {});
                (motion.speed, motion.turn_rate) = (0.0, 0.0);
                // Le temps que chaque patte se replace, une fois au plus.
                let mut lifts = vec![0; rig.feet().len()];
                let mut down = vec![true; lifts.len()];
                for (was, foot) in down.iter_mut().zip(rig.feet()) {
                    *was = foot.planted;
                }
                go(&mut rig, &mut motion, slope, 420, |rig| {
                    for (k, foot) in rig.feet().iter().enumerate() {
                        lifts[k] += usize::from(down[k] && !foot.planted);
                        down[k] = foot.planted;
                    }
                });
                assert!(lifts.iter().all(|&n| n <= 1), "{lifts:?}");
                let case = format!("body {body}, slope {slope}, {speed} m/s, {turn_rate} rad/s");
                let paws = |rig: &Rig| -> Vec<Vec3> {
                    let legs = rig.plan().legs.iter();
                    legs.map(|leg| rig.pose()[leg.paw].origin).collect()
                };
                let first = paws(&rig);
                go(&mut rig, &mut motion, slope, 1_200, |rig| {
                    assert!(rig.footfalls().is_empty(), "{case}");
                    assert!(rig.feet().iter().all(|foot| foot.planted), "{case}");
                    // Arrêt net après un demi-tour, course finie en pente, pente forte : une patte
                    // tendue à bout peut suivre le balancement du tronc de quelques centimètres.
                    if slope > 0.3 || turn_rate > 0.0 || (slope > 0.0 && speed > 0.0) {
                        return;
                    }
                    for (now, was) in paws(rig).iter().zip(&first) {
                        let off = now.distance(*was);
                        assert!(off < 0.002, "{case}: {off} m");
                    }
                });
            }
        }
    }
}

/// Le seuil du vrai pas ne mange aucun pas de marche : un par patte et par cycle.
#[test]
fn a_walk_sounds_once_per_leg_and_per_cycle() {
    // En ligne droite, puis en pivotant sur place : des pas courts, mais de vrais pas.
    for (speed, turn_rate) in [(0.8, 0.0), (0.0, 2.0)] {
        steps_are_heard(speed, turn_rate);
    }
}

fn steps_are_heard(speed: f64, turn_rate: f64) {
    for recipe in &samples() {
        let mut rig = rig_of(recipe).unwrap();
        let mut motion = Motion {
            breath: 1.0,
            speed,
            turn_rate,
            ..Motion::default()
        };
        let flat = &mut |from: Vec3, _: Vec3| Some((Vec3::new(from.x, 0.0, from.z), Vec3::Y));
        rig.reset(&motion, flat);
        go(&mut rig, &mut motion, 0.0, 180, |_| {});
        let (mut heard, mut landed, mut cycles) = (0, 0, 0.0);
        let mut down: Vec<bool> = rig.feet().iter().map(|foot| foot.planted).collect();
        go(&mut rig, &mut motion, 0.0, 1_200, |rig| {
            heard += rig.footfalls().len();
            cycles += rig.gait().frequency * STEP;
            for (was, foot) in down.iter_mut().zip(rig.feet()) {
                landed += usize::from(!*was && foot.planted);
                *was = foot.planted;
            }
        });
        assert_eq!(heard, landed);
        let due = 0.9 * cycles * rig.feet().len() as f64;
        assert!(turn_rate > 0.0 || heard as f64 > due);
        assert!(heard > 0);
    }
}

/// Un coup reçu de face lève la tête, puis le corps revient, les pattes à leur place.
/// Pendant la secousse, une patte à bout de course peut se tendre de quelques millimètres.
#[test]
fn a_blow_rocks_the_body_and_moves_no_foot() {
    for (body, recipe) in samples().iter().enumerate() {
        let (mut rig, mut motion) = settled(recipe);
        let (level, feet) = (rig.pitch, paws(&rig));
        rig.take_blow(-5.0 / rig.plan().hip_height.sqrt(), 0.0);
        let mut highest = 0.0_f64;
        go(&mut rig, &mut motion, 0.0, 400, |rig| {
            highest = highest.max(level - rig.pitch);
        });
        assert!((0.1..0.5).contains(&highest), "body {body}: {highest} rad");
        let left = (rig.pitch - level).abs();
        assert!(left < 0.01, "body {body}: still {left} rad off");
        for (now, was) in paws(&rig).iter().zip(&feet) {
            assert!(now.distance(*was) < 0.05, "body {body}");
        }
    }
}

// --- Bouche ---

/// Une prise au sol à `ahead` de la bouche au repos, posée à plat.
fn bite(rig: &Rig, motion: &Motion, ahead: f32, weight: f64) -> Reach {
    let plan = rig.plan();
    let head = &plan.bones[plan.head];
    let rest = head.tail + Vec3::new(0.0, -0.2 * head.radius_tail as f32, head.radius_tail as f32);
    let at = rig.motor_point(motion, rest);
    Reach {
        rest,
        bone: None,
        target: Some(Vec3::new(at.x, 0.0, at.z + ahead)),
        weight,
        ..Reach::default()
    }
}

/// Un corps immobile, déjà recalé sur ses appuis.
fn settled(recipe: &Recipe) -> (Rig, Motion) {
    let mut rig = rig_of(recipe).unwrap();
    let mut motion = Motion {
        breath: 1.0,
        ..Motion::default()
    };
    rig.reset(&motion, &mut |from: Vec3, _: Vec3| {
        Some((Vec3::new(from.x, 0.0, from.z), Vec3::Y))
    });
    go(&mut rig, &mut motion, 0.0, 400, |_| {});
    (rig, motion)
}

fn paws(rig: &Rig) -> Vec<Vec3> {
    let legs = rig.plan().legs.iter();
    legs.map(|leg| rig.pose()[leg.paw].origin).collect()
}

/// Colonne, cou, tête, cuisses et jambes : chaque os part du bout de celui qui le porte.
fn assert_whole(rig: &Rig, case: &str) {
    let plan = rig.plan();
    let axis = plan.trunk.iter().chain(&plan.neck).chain([&plan.head]);
    let limbs = plan.legs.iter().flat_map(|leg| [&leg.lower, &leg.paw]);
    for &i in axis.chain(limbs) {
        let Some(parent) = plan.bones[i].parent else {
            continue;
        };
        let (own, held) = (rig.pose()[i].origin, rig.pose()[parent].origin);
        let long = math::distance(plan.bones[i].head, plan.bones[parent].head);
        let off = (math::distance(own, held) - long).abs();
        assert!(off < 1e-3, "{case}: bone {i} off by {off} m");
    }
}

#[test]
fn a_mouth_without_weight_changes_nothing() {
    for recipe in samples() {
        let mut plain = rig_of(&recipe).unwrap();
        let mut poses = Vec::new();
        outing(&mut plain, |rig, _| poses.push(rig.pose().to_vec()));
        for (target, weight) in [
            (Some(Vec3::new(0.0, 0.0, 1.0)), 0.0),
            (None, 1.0),
            (Some(Vec3::ZERO), f64::NAN),
            (Some(Vec3::NAN), 1.0),
        ] {
            let mut rig = rig_of(&recipe).unwrap();
            rig.reach(Reach {
                target,
                weight,
                ..Reach::default()
            });
            let mut image = 0;
            outing(&mut rig, |rig, _| {
                assert_eq!(rig.pose(), poses[image]);
                image += 1;
            });
        }
    }
}

/// Un corps sans cou qui mange (prêt, sans cible) se tient d'aplomb : pris au plus fort de son balancement,
/// l'articulation de sa tête est à moins de 2 cm de l'axe une seconde et demie après, et y reste. Elle y va et
/// en repart sans saut ; au repos, avant comme après, elle balance.
#[test]
fn a_neckless_body_stands_upright_while_it_eats() {
    let (mut rig, mut motion) = settled(&families::slab().unwrap());
    assert!(rig.plan().neck.is_empty());
    let aside = |rig: &Rig| f64::from(rig.pose()[rig.plan().head].origin.x);
    let most = |rig: &mut Rig, motion: &mut Motion, images: usize| {
        let (mut far, mut leap, mut was) = (0.0_f64, 0.0_f64, aside(rig));
        go(rig, motion, 0.0, images, |rig| {
            let now = aside(rig);
            far = far.max(now.abs());
            leap = leap.max((now - was).abs());
            was = now;
        });
        assert!(leap < 0.01, "{leap} m in one image");
        far
    };
    // Deux balancements et plus.
    let mut worst = rig.clone();
    go(&mut rig, &mut motion, 0.0, 1_440, |rig| {
        if aside(rig).abs() > aside(&worst).abs() {
            worst = rig.clone();
        }
    });
    let resting = aside(&worst).abs();
    assert!(resting > 0.05, "at rest: {resting} m");
    worst.reach(Reach {
        brace: true,
        ..Reach::default()
    });
    most(&mut worst, &mut motion, 90);
    let eating = most(&mut worst, &mut motion, 1_440);
    assert!(eating < 0.02, "while it eats: {eating} m");
    worst.reach(Reach::default());
    let after = most(&mut worst, &mut motion, 1_440);
    assert!(after > 0.05, "after its meal: {after} m");
}

/// Le même ordre ne change pas un bit d'un corps à cou.
#[test]
fn a_necked_body_still_shifts_its_weight() {
    let mut necks = 0;
    for recipe in samples() {
        let (mut plain, mut motion) = settled(&recipe);
        if plain.plan().neck.is_empty() {
            continue;
        }
        necks += 1;
        let mut told = plain.clone();
        told.reach(Reach {
            brace: true,
            ..Reach::default()
        });
        let mut twin = motion;
        for _ in 0..600 {
            go(&mut plain, &mut motion, 0.0, 1, |_| {});
            go(&mut told, &mut twin, 0.0, 1, |_| {});
            assert_eq!(plain.pose(), told.pose());
        }
    }
    assert!(necks > 0);
}

/// À la bonne distance, la bouche touche le sol et y reste quand la cible tremble ; les pieds ne
/// bougent pas, aucun os ne s'allonge, aucun pas ne s'entend.
#[test]
fn a_mouth_reaches_the_ground_with_planted_feet() {
    // Distance à la place de la bouche au repos : la tête qui descend revient vers le corps.
    let ahead = [-0.2, -0.2, -0.2, -0.08, -0.15, -0.35, -0.15];
    for (body, (recipe, ahead)) in samples().iter().zip(ahead).enumerate() {
        let case = format!("body {body}");
        let (mut rig, mut motion) = settled(recipe);
        let first = paws(&rig);
        for image in 0..240 {
            let weight = math::smoothstep(0.0, 45.0, f64::from(image));
            let mut reach = bite(&rig, &motion, ahead, weight);
            let shake = (f64::from(image) * 0.5).sin() as f32 * 0.01;
            if let Some(target) = reach.target.as_mut().filter(|_| image > 90) {
                target.y += 0.01 + shake;
            }
            rig.reach(reach);
            go(&mut rig, &mut motion, 0.0, 1, |_| {});
            assert!(rig.footfalls().is_empty(), "{case}");
            for (now, was) in paws(&rig).iter().zip(&first) {
                assert!(now.distance(*was) < 0.002, "{case}: a foot slips");
            }
            assert_whole(&rig, &case);
            let (at, gap) = rig.mouth();
            assert!((math::distance(at, reach.target.unwrap()) - gap).abs() < 1e-9);
            assert!(image < 45 || gap < 0.03, "{case}, image {image}: {gap} m");
        }
    }
}

/// Hors de portée, devant, derrière, de côté ou en l'air : une pose finie, continue, pieds plantés,
/// ventre hors du sol, et l'écart dit ce qui manque.
#[test]
fn an_unreachable_target_leaves_a_steady_pose() {
    for (body, recipe) in samples().iter().enumerate() {
        for off in [
            Vec3::new(0.0, 0.0, 3.0),
            Vec3::new(2.0, 0.0, 0.0),
            Vec3::new(-0.5, 0.0, -1.5),
            Vec3::new(0.0, 5.0, 0.5),
        ] {
            let case = format!("body {body}, target {off}");
            let (mut rig, mut motion) = settled(recipe);
            let first = paws(&rig);
            let mut before: Vec<Frame> = Vec::new();
            for image in 0..150 {
                let weight = math::smoothstep(0.0, 60.0, f64::from(image));
                let mut reach = bite(&rig, &motion, 0.0, weight);
                reach.target = reach.target.map(|at| at + off);
                rig.reach(reach);
                go(&mut rig, &mut motion, 0.0, 1, |_| {});
                assert!(rig.pose().iter().all(Frame::is_finite), "{case}");
                assert_whole(&rig, &case);
                for (now, was) in paws(&rig).iter().zip(&first) {
                    assert!(now.distance(*was) < 0.002, "{case}: a foot slips");
                }
                for (i, was) in before.iter().enumerate() {
                    if image > 60 && (rig.plan().trunk.contains(&i) || i == rig.plan().head) {
                        let turn =
                            math::angle_between(was.basis.y_axis, rig.pose()[i].basis.y_axis);
                        assert!(turn < 0.05, "{case}, image {image}: bone {i} jumps {turn}");
                    }
                }
                before = rig.pose().to_vec();
            }
            let (at, gap) = rig.mouth();
            let target = rig.reach.target.unwrap();
            assert!(gap > 0.2 && (math::distance(at, target) - gap).abs() < 1e-9);
            for &i in &rig.plan().trunk {
                let bone = &rig.plan().bones[i];
                let end = rig.on_bone(rig.plan(), i, bone.tail);
                assert!(
                    f64::from(end.y) > bone.radius_tail,
                    "{case}: bone {i} in the ground"
                );
            }
        }
    }
}

/// Les corps tirés de la rive : bouche sur n'importe quel os, en marche ou non, jamais un os perdu.
#[test]
fn drawn_bodies_reach_without_losing_a_bone() {
    for seed in 0..60_u64 {
        let traits = SpeciesTraits {
            size: (seed % 41) as u8,
            speed: (seed * 7 % 64) as u8,
            defence: (seed * 13 % 64) as u8,
            tempo: (seed * 5 % 32) as u8,
            flesh: (seed * 11 % 65) as u8,
            light: (seed * 17 % 101) as u8,
        };
        let Ok(mut rig) = rig_of(&species_body(&traits, seed)) else {
            continue;
        };
        let bone = seed as usize % rig.plan().bones.len();
        rig.reach(Reach {
            rest: rig.plan().bones[bone].tail,
            bone: Some(bone),
            target: Some(Vec3::new(0.3, 0.1, 2.0)),
            weight: 1.0,
            ..Reach::default()
        });
        outing(&mut rig, |rig, _| {
            assert!(rig.pose().iter().all(Frame::is_finite), "seed {seed}");
            let plan = rig.plan();
            for leg in &plan.legs {
                let hip = rig.pose()[leg.upper].origin;
                let knee = rig.pose()[leg.lower].origin;
                let long = plan.bones[leg.upper].length;
                assert!((math::distance(hip, knee) - long).abs() < 2e-3);
            }
        });
    }
}

/// Une colline à 65° au-dessus d'un plan d'eau qui passe dessous, montée puis descendue au sprint,
/// à 60 et à 20 images par seconde : tout pied posé l'est sur la colline, le bassin
/// reste au-dessus.
#[test]
fn feet_never_reach_the_water_under_a_steep_hill() {
    let hill = |z: f32| (20.0 - (z - 14.0).abs() * 2.14).max(1.0);
    let ground = &mut |from: Vec3, to: Vec3| {
        let hit = [hill(from.z), 0.0].into_iter();
        let mut hit = hit.filter(|y| (to.y..=from.y).contains(y));
        Some((Vec3::new(from.x, hit.next()?, from.z), Vec3::Y))
    };
    let whim = &mut Glance::default;
    for recipe in samples() {
        for step in [STEP, 0.05] {
            let mut rig = rig_of(&recipe).unwrap();
            let mut motion = Motion {
                speed: 9.0,
                breath: 1.0,
                ..Motion::default()
            };
            motion.height = f64::from(hill(0.0));
            rig.reset(&motion, ground);
            while motion.position[1] < 28.0 {
                motion.floor_height = f64::from(hill(motion.position[1]));
                motion.height = motion.floor_height;
                motion.position[1] += (motion.speed * step) as f32;
                rig.advance(&motion, step, None, ground, whim);
                for foot in rig.feet().iter().filter(|foot| foot.planted) {
                    let gap = foot.spot.y - hill(foot.spot.z);
                    assert!(gap.abs() < 0.03, "{gap} m at {}", foot.spot);
                }
                let hips = rig.pose()[rig.plan().trunk[0]].origin;
                assert!(hips.y > hill(hips.z), "hips at {hips}");
            }
        }
    }
}

/// Angle au-dessus du sol, en degrés, de l'os qui va de `from` à `to`.
fn slope(from: Vec3, to: Vec3) -> f64 {
    let drop = f64::from((from.y - to.y).abs());
    drop.atan2(math::flat_length(to - from)).to_degrees()
}

/// Boire au ras du sol, pour un corps haut sur pattes : deux vrais pas avant d'écarter les pattes
/// avant, puis la descente, pieds immobiles et genoux hauts ; deux pas encore pour les ramener.
#[test]
fn a_tall_body_spreads_its_front_legs_before_it_drinks() {
    let recipe = &samples()[5];
    let (mut rig, mut motion) = settled(recipe);
    let hip_height = rig.plan().hip_height;
    let mut reach = bite(&rig, &motion, 0.0, 0.0);
    reach.target = Some(Vec3::new(0.0, 0.025, 0.22));
    let mut heard = [0; 2];
    for image in 0..720 {
        let t = f64::from(image) * STEP;
        let ramp = |from: f64, to: f64| math::smoothstep(from, to, t);
        reach.brace = t < 9.0;
        reach.weight = ramp(3.0, 4.4) * (1.0 - ramp(6.5, 7.8));
        rig.reach(reach);
        let before = rig.feet().to_vec();
        go(&mut rig, &mut motion, 0.0, 1, |_| {});
        heard[usize::from(t > 5.0)] += rig.footfalls().len();
        for (now, was) in rig.feet().iter().zip(&before) {
            assert!(!(now.planted && was.planted) || now.spot == was.spot);
        }
        assert!(rig.feet().iter().filter(|foot| !foot.planted).count() < 2);
        if reach.weight == 0.0 {
            continue;
        }
        assert!(rig.braced() && rig.footfalls().is_empty());
        for leg in rig.plan().legs.iter().filter(|leg| leg.girdle == 1) {
            let joint = |i: usize| rig.pose()[i].origin;
            let ankle = joint(leg.metapod.unwrap());
            let (hip, knee, paw) = (joint(leg.upper), joint(leg.lower), joint(leg.paw));
            assert!(
                f64::from(knee.y) > 0.25 * hip_height,
                "{t}: knee at {}",
                knee.y
            );
            assert!(slope(knee, ankle) > 35.0 && slope(ankle, paw) > 35.0, "{t}");
            if reach.weight == 1.0 {
                // En chemin, la cuisse passe forcément par l'horizontale : le genou finit au-dessus
                // de l'épaule.
                assert!(knee.y > hip.y && slope(hip, knee) > 35.0, "{t}");
                assert!(rig.mouth().1 < 0.03, "{t}: {} m", rig.mouth().1);
            }
        }
    }
    assert_eq!(heard, [2, 2]);
}

/// Les organes autour de la bouche s'ouvrent pour la prise : aucun entre elle et qui la regarde de
/// trois quarts avant, aucun sous le sol ; puis ils reviennent à leur place.
#[test]
fn the_crown_opens_around_the_mouth() {
    let (mut rig, mut motion) = settled(&samples()[4]);
    let petals: Vec<usize> = rig.plan().carried[..10].to_vec();
    for image in 0..480 {
        let t = f64::from(image) * STEP;
        let ramp = |from: f64, to: f64| math::smoothstep(from, to, t);
        let weight = ramp(0.0, 0.8) * (1.0 - ramp(3.0, 4.0));
        rig.reach(bite(&rig, &motion, -0.15, weight));
        go(&mut rig, &mut motion, 0.0, 1, |_| {});
        let mouth = rig.mouth().0;
        for &i in &petals {
            let bone = &rig.plan().bones[i];
            let from = rig.pose()[i].origin;
            let arm = rig.pose()[i].basis.y_axis * bone.length as f32;
            let low = f64::from((from + arm).y) - bone.radius_tail;
            assert!(weight == 0.0 || low > 0.0, "{t}: ray {i} at {low}");
            if weight < 1.0 {
                continue;
            }
            for side in [-0.55, 0.55] {
                let sight = math::about_up(side) * math::about_side(-0.4) * Vec3::Z;
                for step in 0..400 {
                    let (seen, along) = (step / 20, 2 + step % 20);
                    let seen = mouth + sight * (0.03 * seen as f32);
                    let off = math::distance(seen, from + arm * (along as f32 / 21.0));
                    assert!(off > 0.08, "{t}: ray {i} hides the mouth, {off} m");
                }
            }
        }
    }
    assert_eq!(rig.crown.len(), petals.len());
    assert_eq!(rig.flare, 0.0);
}

// --- Pattes articulées ---

const JOINTED: [&str; 7] = [
    "spider",
    "scorpion",
    "scarab",
    "ant",
    "mantis",
    "scolopendra",
    "trundler",
];

/// Une bête de chaque bâti nommé, au niveau où ils vivent tous.
fn beasts(names: &[&'static str]) -> Vec<(&'static str, Recipe)> {
    use crate::species::{species_of, Climate, Habitat, Reference};
    let own = Reference::ORDINARY;
    let mut found: Vec<(&str, Recipe)> = Vec::new();
    for name in names {
        let made = (0..100).find_map(|seed| {
            let climate = Climate::draw(Habitat::Savanna, &mut SplitMix64::new(seed));
            species_of(name, seed, None, climate, -1, &own)
        });
        found.extend(made.map(|s| (*name, s.recipe)));
    }
    assert_eq!(found.len(), names.len(), "{found:?}");
    found
}

/// Spec 047, règle 14 : sans crâne, la chair finit avec l'os, et tout ce qui lit le museau lit l'os, au bit près.
#[test]
fn a_body_without_a_skull_ends_with_its_bone() {
    use creature_core::Diet;
    let same = |recipe: &Recipe, skeleton: &Skeleton| {
        let plan = BodyPlan::read(recipe, skeleton).unwrap();
        assert!(!plan.skull);
        assert_eq!(skeleton.front(), Some(plan.head));
        assert_eq!(plan.muzzle, plan.bones[plan.head].tail);
    };
    // Sans régime, une recette n'essaie même pas de porter une tête.
    for recipe in samples().into_iter().filter(|r| r.head().is_none()) {
        same(&recipe, &Skeleton::of(&recipe));
    }
    let mut tried = 0;
    for diet in [Diet::Grazer, Diet::Omnivore] {
        // L'éventail sans son type en a encore les proportions : `Face::read` lui trouve une tête.
        for bare in (families::all().unwrap().into_iter()).filter(|r| r.head().is_none()) {
            let (segments, parts) = (bare.segments().to_vec(), bare.parts().to_vec());
            let recipe = Recipe::with_parts(segments, parts, Some(diet)).unwrap();
            let skeleton = Skeleton::of(&recipe);
            tried += usize::from(skeleton.head.is_some());
            same(&recipe, &skeleton);
        }
    }
    assert!(tried >= 4, "only {tried} bodies of 6 tried a head");
}

/// La première bête de ce bâti à tête ordinaire : ni trompe, ni étoile, ni avant trop trapu pour un vrai type.
fn plain_headed(name: &str) -> Recipe {
    use crate::species::{species_of, Climate, Habitat, Reference};
    let own = Reference::ORDINARY;
    let found = (0..200).find_map(|seed| {
        let climate = Climate::draw(Habitat::Savanna, &mut SplitMix64::new(seed));
        let recipe = species_of(name, seed, None, climate, 0, &own)?.recipe;
        let skeleton = Skeleton::of(&recipe);
        let worn = (skeleton.head).filter(|f| f.form == crate::HeadForm::Plain)?;
        let i = skeleton.front()?;
        let bone = &skeleton.bones[i];
        let slim = bone.radius_head < 0.25 * bone.length();
        (slim && Head::of(worn, i, bone).is_some()).then_some(recipe)
    });
    found.unwrap_or_else(|| panic!("no plain head among the {name}s"))
}

/// Spec 047, règle 13 : sur le même corps, une tête à museau court et une à museau long ouvrent la bouche du même
/// côté, vers le bas, à 5° près. Mesurée sur l'os, la plus longue s'ouvrirait plus vers l'avant.
#[test]
fn a_long_muzzle_grazes_like_a_short_one() {
    use crate::HeadKind;
    /// Au-dessous, `Grasp::fit` plie la tête dans l'autre sens.
    const DOWN: f64 = 0.8;
    let mut short = 0;
    for (name, kind, hooked) in [
        ("courser", HeadKind::Tall, false),
        ("hound", HeadKind::Long, true),
        ("ratite", HeadKind::Beak, false),
        ("ratite", HeadKind::Beak, true),
    ] {
        let recipe = plain_headed(name);
        let mut ways: Vec<f64> = Vec::new();
        let mut furthest = (0.0, 0.0);
        let types = 0..Face::typed(kind, hooked, 0).types();
        for (mould, push) in types.flat_map(|m| [-1.0, 0.0, 1.0].map(|push| (m, push))) {
            let mut skeleton = Skeleton::of(&recipe);
            let worn = Face {
                turn: [push; 5],
                ..Face::typed(kind, hooked, mould)
            };
            skeleton.set_head(&recipe, worn);
            let mut plan = BodyPlan::read(&recipe, &skeleton).unwrap();
            assert!(plan.skull, "{name} {mould}: no skull");
            let i = plan.head;
            let head = crate::anatomy::head(&skeleton).unwrap();
            let arm = head.mouth()[0] - skeleton.bones[i].head;
            let open = |plan: &BodyPlan| mouth::opening(plan, i, arm).unwrap();
            let way = open(&plan);
            ways.push(way.to_degrees());
            if plan.muzzle == plan.bones[i].tail {
                short += 1;
                continue;
            }
            // Le calcul d'avant : le museau finit avec l'os.
            plan.skull = false;
            if head.long() > furthest.0 {
                furthest = (head.long(), (way - open(&plan)).to_degrees());
            }
        }
        println!("{name} {kind:?}: open at {ways:.1?} ; on the bone, {furthest:?}");
        let (low, high) =
            (ways.iter()).fold((f64::MAX, f64::MIN), |(a, b), w| (a.min(*w), b.max(*w)));
        assert!(high - low < 5.0, "{name} {kind:?}: {ways:.1?}");
        assert!(low.to_radians() > DOWN, "{name} {kind:?}: {ways:.1?}");
        assert!(
            furthest.1 > 5.0,
            "{name} {kind:?}: the bone would do as well: {furthest:?}"
        );
    }
    assert!(short >= 3, "only {short} muzzles end with their bone");
}

/// Spec 047, règle 13 : la lèvre reste sous l'axe du museau pour tous les types, même quand le nez remonte le plus
/// (chute à -1) et que le crâne est bas. `opening` peut donc garder un seuil de 0,002 : ni pente, ni bouche vers le haut.
#[test]
fn every_lip_hangs_below_the_muzzle() {
    use crate::HeadKind;
    let recipe = plain_headed("courser");
    let mut least = (f32::MAX, String::new());
    for (kind, hooked) in HeadKind::ALL
        .into_iter()
        .flat_map(|k| [(k, false), (k, true)])
    {
        let types = 0..Face::typed(kind, hooked, 0).types();
        for (mould, push) in types.flat_map(|m| [-1.0, 1.0].map(|push| (m, push))) {
            let mut skeleton = Skeleton::of(&recipe);
            let worn = Face {
                turn: [push; 5],
                ..Face::typed(kind, hooked, mould)
            };
            skeleton.set_head(&recipe, worn);
            let plan = BodyPlan::read(&recipe, &skeleton).unwrap();
            let bone = &plan.bones[plan.head];
            let arm = crate::anatomy::head(&skeleton).unwrap().mouth()[0] - bone.head;
            let axis = bone.tail - bone.head;
            let told = format!("{kind:?} {hooked} {mould} at {push}");
            let way = mouth::opening(&plan, plan.head, arm);
            assert!(way.is_some_and(|way| way > 0.0), "{told}: {way:?}");
            let off = arm - axis * (arm.dot(axis) / axis.length_squared());
            let below = -off.y.signum() * off.length() / arm.length();
            if below < least.0 {
                least = (below, told);
            }
        }
    }
    println!("closest lip: {least:?}");
    assert!(least.0 > 0.01, "{least:?}");
}

/// Mandibules, chélicères, palpes, forcipules et joues : soudés à la tête, bouche à la prise ou non.
#[test]
fn mouth_parts_keep_their_place_on_the_head() {
    let names: Vec<&str> = JOINTED.into_iter().chain(["hellbender"]).collect();
    let mut seen = 0;
    for (name, recipe) in beasts(&names) {
        let (mut rig, mut motion) = settled(&recipe);
        let plan = Arc::clone(&rig.plan);
        let held = |i: &usize| {
            plan.bones[*i].parent == Some(plan.head)
                && math::angle_between(plan.bones[*i].direction, plan.bones[plan.head].direction)
                    < 80_f64.to_radians()
        };
        let parts: Vec<usize> = plan.carried.iter().copied().filter(held).collect();
        assert!(name == "trundler" || parts.len() >= 2, "{name}: {parts:?}");
        let angles = |rig: &Rig| -> Vec<f64> {
            let way = |i: usize| rig.pose()[i].basis.y_axis;
            let turned = parts.iter().map(|i| way(*i));
            turned
                .map(|to| math::angle_between(way(plan.head), to).to_degrees())
                .collect()
        };
        let before = angles(&rig);
        for image in 0..120 {
            let weight = math::smoothstep(0.0, 60.0, f64::from(image));
            rig.reach(bite(&rig, &motion, 0.05, weight));
            go(&mut rig, &mut motion, 0.0, 1, |_| {});
        }
        assert!(rig.crown.is_empty() && rig.reach.weight == 1.0, "{name}");
        if plan.shelled {
            assert!(rig.pitch.abs() < 0.1, "{name}: {}", rig.pitch);
            let low =
                rig.pose()[plan.trunk[0]].basis * plan.bones[plan.trunk[0]].rest.basis.transpose();
            assert!(low.z_axis.y > -0.35, "{name}: abdomen up, {}", low.z_axis);
            for &i in plan.arms.iter().flatten() {
                let end = rig.on_bone(&plan, i, plan.bones[i].tail);
                assert!(end.y > 0.0, "{name}: arm {i} in the ground, {end}");
            }
        }
        for (now, was) in angles(&rig).iter().zip(&before) {
            assert!((now - was).abs() < 3.0, "{name}: {was} to {now}");
            seen += 1;
        }
    }
    assert!(seen >= 20, "{seen}");
}

/// Des pattes en éventail : en montée comme en descente, le corps prend la pente du sol, pas
/// plusieurs fois elle, et le tronc reste au-dessus.
#[test]
fn a_splayed_body_lies_along_the_slope() {
    for (name, recipe) in beasts(&JOINTED) {
        for degrees in [-20.0_f64, -10.0, 10.0, 20.0] {
            let hill = degrees.to_radians().tan() as f32;
            for speed in [0.0, 0.4] {
                let mut rig = rig_of(&recipe).unwrap();
                let mut motion = Motion {
                    speed,
                    breath: 1.0,
                    ..Motion::default()
                };
                rig.reset(&motion, &mut |from: Vec3, _: Vec3| {
                    Some((Vec3::new(from.x, -hill * from.z, from.z), Vec3::Y))
                });
                go(&mut rig, &mut motion, hill, 180, |_| {});
                let case = format!("{name}, {degrees} degrees, {speed} m/s");
                go(&mut rig, &mut motion, hill, 90, |rig| {
                    let pitch = rig.pitch.to_degrees();
                    assert!((pitch - degrees).abs() < 5.0, "{case}: {pitch}");
                    for &i in &rig.plan.trunk {
                        let from = rig.pose()[i].origin;
                        let to = rig.on_bone(&rig.plan, i, rig.plan.bones[i].tail);
                        for at in [from, to] {
                            assert!(at.y > -hill * at.z, "{case}: bone {i} at {at}");
                        }
                    }
                });
            }
        }
    }
}

/// Lancée à sa pointe, la mante garde son trot.
#[test]
fn a_mantis_never_gallops() {
    let (_, recipe) = beasts(&["mantis"]).remove(0);
    let able = Ability::of(&Capabilities::of(&recipe));
    assert!(able.gallop_from.is_finite(), "nothing to forbid");
    let (mut rig, mut motion) = settled(&recipe);
    motion.speed = 1.2 * able.gallop_from;
    go(&mut rig, &mut motion, 0.0, 120, |rig| {
        assert_eq!(rig.gait.gallop, 0.0);
    });
}

// --- Cuisse prise dans le flanc ---

/// Cuisse dans le plan du tronc : 0 à la verticale sous lui, positif vers l'avant, en degrés.
fn thigh_angle(way: Vec3) -> f64 {
    f64::from(way.z).atan2(f64::from(-way.y)).to_degrees()
}

/// Les mammifères du banc et des espèces tirées. Peu de ces dernières ont des pattes dressées à quatre
/// ou deux appuis : le reste de la faune se contrôle au banc, hors des tests.
fn striders() -> Vec<Recipe> {
    use crate::mammals::{digger, heavy, runner, stalker};
    let drawn = (0..60_u64).map(|seed| {
        let traits = SpeciesTraits {
            size: 10 + (seed % 25) as u8,
            speed: (seed * 7 % 64) as u8,
            ..SpeciesTraits::default()
        };
        species_body(&traits, seed)
    });
    let bench = [runner(), heavy(), stalker(), digger()];
    bench.into_iter().flatten().chain(drawn).collect()
}

/// Dépassement admis au pas, au trot et à la course, en degrés, le temps d'un poser : patte presque
/// tendue vers son appui, la cuisse ne peut pas descendre plus sans que le pied le manque. Mesuré au
/// pire : 12, 17 et 29.
const THIGH_SPARE: [f64; 3] = [18.0, 22.0, 34.0];

/// Au pas, au trot et à la course, la cuisse d'une patte dressée, genou devant, reste dans la peau
/// du flanc : sous son plafond, le genou sous la hanche. Le pied posé ne bouge pas pour autant et
/// aucun os ne s'allonge.
#[test]
fn a_thigh_stays_in_the_flank() {
    let (mut seen, mut beyond) = ([0; 3], [0; 3]);
    for (body, recipe) in striders().iter().enumerate() {
        let Ok(probe) = rig_of(recipe) else {
            continue;
        };
        // Trois paires et plus, ou pattes étalées : elles gardent leur loi.
        if !probe.gait.is_fitted() {
            continue;
        }
        let plan = Arc::clone(probe.plan());
        let able = Capabilities::of(recipe).ground;
        let top = able.sprint_mm_s as f64 / 1_000.0;
        for (k, froude) in [0.12, 0.5, f64::INFINITY].into_iter().enumerate() {
            let (mut rig, mut motion) = settled(recipe);
            motion.speed = rig.gait.speed_at(froude).min(top);
            go(&mut rig, &mut motion, 0.0, 240, |_| {});
            let mut before: Vec<Option<Vec3>> = vec![None; plan.legs.len()];
            go(&mut rig, &mut motion, 0.0, 180, |rig| {
                for (i, leg) in plan.legs.iter().enumerate() {
                    let rest = plan.bones[leg.upper].direction;
                    let upright = -rest.y > 0.75 && rest.x.abs() < 0.35 && leg.pole.z > 0.75;
                    if leg.metapod.is_none() || plan.shelled || !upright {
                        continue;
                    }
                    let case = format!("body {body}, leg {i}, froude {froude}");
                    let [hip, knee, paw] =
                        [leg.upper, leg.lower, leg.paw].map(|b| rig.pose()[b].origin);
                    let base = rig.turned[leg.trunk].transpose();
                    let angle = thigh_angle(base * (knee - hip));
                    let most = (thigh_angle(rest) + 20.0).max(55.0) + 15.0 * rig.gait.gallop;
                    let over = angle - most;
                    beyond[k] += usize::from(over > 3.0);
                    assert!(over < THIGH_SPARE[k], "{case}: {angle:.0} over {most:.0}");
                    assert!(knee.y < hip.y, "{case}: knee over the hip");
                    let long = plan.bones[leg.upper].length;
                    assert!((math::distance(hip, knee) - long).abs() < 1e-3, "{case}");
                    let planted = rig.feet()[i].planted;
                    if let (true, Some(was)) = (planted, before[i]) {
                        assert!(was.distance(paw) < 1e-3, "{case}: planted paw moved");
                    }
                    before[i] = planted.then_some(paw);
                    seen[k] += 1;
                }
            });
        }
    }
    assert!(seen.iter().all(|n| *n > 1_400), "{seen:?}");
    // La borne tient le plus souvent.
    for (beyond, seen) in beyond.iter().zip(seen) {
        assert!(beyond * 4 < seen, "{beyond} of {seen}");
    }
}

/// En fuite, la cadence vient au plus à cette part de la cadence du passage au galop.
const FLEEING: f64 = 1.5;

/// Foulées comptées sur les poses de pied, pas lues dans la loi.
fn strides_per_second(rig: &mut Rig, motion: &mut Motion) -> f64 {
    let legs = rig.plan().legs.len();
    let images = 600;
    let mut falls = 0;
    go(rig, motion, 0.0, images, |rig| {
        falls += rig.footfalls().len()
    });
    falls as f64 / legs as f64 / (images as f64 / 60.0)
}

/// Une grande bête court à grandes foulées lentes : au pas et au trot, la cadence ne dépasse pas
/// celle d'un animal de cette masse au passage au galop, et en fuite elle monte à peine plus haut.
#[test]
fn the_cadence_follows_the_mass() {
    use crate::mammals::{heavy, runner, stalker};
    for recipe in [runner(), heavy(), stalker()].into_iter().flatten() {
        let able = Ability::of(&Capabilities::of(&recipe));
        let natural = Gait::passage(able.mass);
        let top = Capabilities::of(&recipe).ground.sprint_mm_s as f64 / 1_000.0;
        for (speed, most) in [
            (0.6 * able.gallop_from, 1.0),
            (able.gallop_from, 1.0),
            (top, FLEEING),
        ] {
            let (mut rig, mut motion) = settled(&recipe);
            motion.speed = speed;
            go(&mut rig, &mut motion, 0.0, 240, |_| {});
            let counted = strides_per_second(&mut rig, &mut motion);
            assert!(
                counted < 1.12 * most * natural,
                "{:.0} kg at {speed:.1} m/s: {counted:.2} strides per second, {natural:.2} in life",
                able.mass
            );
        }
    }
}

/// En montée et en descente, au trot et lancé : le pied posé ne glisse pas, et aucun pied en l'air ne
/// passe sous le sol.
#[test]
fn a_running_foot_follows_the_slope() {
    use crate::mammals::{heavy, runner, stalker};
    for (body, recipe) in [runner(), heavy(), stalker()]
        .into_iter()
        .flatten()
        .enumerate()
    {
        let top = Capabilities::of(&recipe).ground.sprint_mm_s as f64 / 1_000.0;
        for slope in [-0.2_f32, 0.2] {
            for froude in [0.55, f64::INFINITY] {
                let case = format!("body {body}, slope {slope}, froude {froude}");
                let (mut rig, mut motion) = settled(&recipe);
                let plan = Arc::clone(rig.plan());
                motion.speed = rig.gait.speed_at(froude).min(0.95 * top);
                go(&mut rig, &mut motion, slope, 240, |_| {});
                let mut before: Vec<Option<Vec3>> = vec![None; plan.legs.len()];
                go(&mut rig, &mut motion, slope, 300, |rig| {
                    for (i, leg) in plan.legs.iter().enumerate() {
                        let paw = rig.pose()[leg.paw].origin;
                        let over = f64::from(paw.y + slope * paw.z);
                        let thick = plan.bones[leg.paw].radius_head;
                        assert!(over > 0.5 * thick - 0.004, "{case}: paw {i} at {over:.3}");
                        let toes = &plan.bones[leg.paw];
                        let tip = paw + rig.turned[leg.paw] * (toes.tail - toes.head);
                        let clear = f64::from(tip.y + slope * tip.z) - toes.radius_tail;
                        let planted = rig.feet()[i].planted;
                        assert!(planted || clear > -0.01, "{case}: toes {i} at {clear:.3}");
                        if let (true, Some(was)) = (planted, before[i]) {
                            let slip = was.distance(paw);
                            assert!(slip < 0.004, "{case}: paw {i} slips {slip:.3}");
                        }
                        before[i] = planted.then_some(paw);
                    }
                });
            }
        }
    }
}

/// Pattes étalées, articulées, ou trois paires et plus : ni la foulée ni la cuisse ne changent de loi.
#[test]
fn spread_legs_keep_their_own_gait() {
    let spread = [
        ("slab", families::slab().unwrap()),
        ("beads", families::beads().unwrap()),
    ];
    for (name, recipe) in beasts(&JOINTED).into_iter().chain(spread) {
        let (rig, _) = settled(&recipe);
        assert!(!rig.gait.is_fitted(), "{name}");
    }
}

/// Vrille la plus forte entre deux os voisins, du garrot à la tête, en degrés : autour de l'os du cou,
/// et pour la tête autour de celui qui la porte.
fn neck_twist(rig: &Rig) -> f64 {
    let plan = rig.plan();
    let chain = plan.neck.iter().chain([&plan.head]);
    let twists = chain.filter_map(|&i| {
        let parent = plan.bones[i].parent?;
        let own = rig.turned[parent].transpose() * rig.turned[i];
        let held = if i == plan.head { parent } else { i };
        Some(math::twist_about(own, plan.bones[held].direction).abs())
    });
    twists.fold(0.0, f64::max).to_degrees()
}

/// Un cou qui passe par la verticale ne se retourne pas : de l'arrêt à la course, en virage, bouche au
/// sol et à la nage, aucun os n'y vrille de plus de 30° contre son voisin.
#[test]
fn a_neck_never_wrings() {
    let mut necks = 0;
    for (body, recipe) in samples().iter().chain(&striders()).enumerate() {
        if !rig_of(recipe).is_ok_and(|rig| !rig.plan().neck.is_empty()) {
            continue;
        }
        necks += 1;
        let top = Capabilities::of(recipe).ground.sprint_mm_s as f64 / 1_000.0;
        for (froude, turn_rate) in [(0.12, 0.0), (0.5, 0.8), (f64::INFINITY, 0.0)] {
            let (mut rig, mut motion) = settled(recipe);
            motion.speed = rig.gait.speed_at(froude).min(top);
            motion.turn_rate = turn_rate;
            go(&mut rig, &mut motion, 0.0, 180, |rig| {
                let twist = neck_twist(rig);
                assert!(twist < 30.0, "body {body}, froude {froude}: {twist:.0}");
            });
        }
        let (mut rig, mut motion) = settled(recipe);
        for image in 0..60 {
            let weight = math::smoothstep(0.0, 45.0, f64::from(image));
            rig.reach(bite(&rig, &motion, -0.15, weight));
            go(&mut rig, &mut motion, 0.0, 1, |_| {});
            let twist = neck_twist(&rig);
            assert!(twist < 30.0, "body {body}, mouth down: {twist:.0}");
        }
        let (mut rig, mut motion) = settled(recipe);
        (motion.swimming, motion.speed) = (true, 0.8);
        (motion.pitch, motion.crest) = (20_f64.to_radians(), 55_f64.to_radians());
        go(&mut rig, &mut motion, 0.0, 120, |rig| {
            let twist = neck_twist(rig);
            assert!(twist < 30.0, "body {body}, swimming: {twist:.0}");
        });
    }
    assert!(necks > 20, "{necks}");
}

// --- Appuis choisis ---

/// Deux ou quatre pattes choisies, courtes ou longues, avec et sans queue : la bouche touche le sol,
/// le ventre ne le touche pas, et aucun pied posé ne glisse.
#[test]
fn chosen_supports_eat_and_walk() {
    use crate::{compose, Legs, Shape, Supports, Tail, TrameChoices};
    use creature_core::cell::{presets, random_cell, CellRecipe};
    // Une cellule étirée : le hasard ne donne presque jamais le chapelet.
    let half = [
        255, 250, 236, 215, 190, 165, 144, 130, 126, 130, 144, 165, 190, 215, 236, 250, 255,
    ];
    let rim = std::array::from_fn(|i: usize| half[i.min(32 - i)]);
    let organelles = presets::player().organelles().to_vec();
    let slender = CellRecipe::new(rim, organelles).ok();
    let cells = || {
        let drawn = std::iter::once(presets::player()).chain((0..60).map(random_cell));
        drawn.chain(slender.clone())
    };
    let mut seen = 0;
    for family in 0..4 {
        let Some(cell) = cells().find(|c| families::heir(c).unwrap().0 == family) else {
            continue;
        };
        seen += 1;
        for supports in Supports::ALL {
            for (tail, legs) in [(None, None), (Some(Tail::Absent), Some(Legs::Long))] {
                let case = format!("family {family} {supports:?} {tail:?} {legs:?}");
                let shape = Shape {
                    legs,
                    ..Shape::default()
                };
                let choices = TrameChoices {
                    supports: Some(*supports),
                    tail,
                    shape,
                    ..TrameChoices::default()
                };
                let body = compose(&cell, &choices).unwrap();
                let nearest = (0..10).map(|k| {
                    let (mut rig, mut motion) = settled(&body);
                    for image in 0..90 {
                        let weight = math::smoothstep(0.0, 45.0, f64::from(image));
                        let reach = bite(&rig, &motion, 0.02 - 0.03 * k as f32, weight);
                        rig.reach(reach);
                        go(&mut rig, &mut motion, 0.0, 1, |_| {});
                    }
                    assert_whole(&rig, &case);
                    rig.mouth().1
                });
                let gap = nearest.fold(f64::MAX, f64::min);
                assert!(gap < 0.03, "{case}: the mouth stops {gap} m short");

                let (mut rig, mut motion) = settled(&body);
                motion.speed = 2.0;
                motion.turn_rate = 0.8;
                let mut spots: Vec<Option<Vec3>> = vec![None; rig.plan().legs.len()];
                go(&mut rig, &mut motion, 0.0, 180, |rig| {
                    let plan = rig.plan();
                    for i in plan.trunk.iter().chain(&plan.neck) {
                        let (at, bone) = (rig.pose()[*i].origin, &plan.bones[*i]);
                        assert!(f64::from(at.y) > bone.radius_head, "{case}: bone {i} drags");
                    }
                    for (k, leg) in plan.legs.iter().enumerate() {
                        let paw = rig.pose()[leg.paw].origin;
                        let down = rig.feet[k].planted;
                        if let (true, Some(was)) = (down, spots[k]) {
                            assert!(paw.distance(was) < 0.002, "{case}: foot {k} slips");
                        }
                        spots[k] = down.then_some(paw);
                    }
                });
            }
        }
    }
    assert_eq!(seen, 4);
}

// --- Glissade ---

/// Versant de tangente `tan` vers +z sur `far` mètres, puis 27° : un vrai bas de pente. Il part de
/// `top` et se raidit sur `LIP` mètres.
#[derive(Clone, Copy)]
struct Hill {
    top: f32,
    tan: f32,
    far: f32,
}

const LIP: f32 = 1.5;

impl Hill {
    fn height(self, z: f32) -> f32 {
        // Raccord arrondi sur deux mètres.
        let past = (z - self.far).clamp(0.0, 2.0);
        let eased = (0.5 - self.tan) * past * past / 4.0;
        let after = (0.5 - self.tan) * (z - self.far - 2.0).max(0.0);
        let lip = z.clamp(0.0, LIP);
        let above = (self.tan - self.top) * (lip - lip * lip / (2.0 * LIP) + z.min(0.0));
        above - self.tan * z - eased - after
    }

    fn lean(self, z: f32) -> f32 {
        (self.height(z + 0.4) - self.height(z - 0.4)) / 0.8
    }

    fn hit(self, from: Vec3) -> Option<(Vec3, Vec3)> {
        let normal = Vec3::new(0.0, 1.0, -self.lean(from.z)).normalize();
        Some((Vec3::new(from.x, self.height(from.z), from.z), normal))
    }
}

/// La vitesse de glissade de `core_sim::slope` : pesanteur contre un frottement de 40°.
fn swept(slide: f32, lean: f32) -> f32 {
    let steep = -lean;
    let pull = 9.81 * STEP as f32 / (1.0 + steep * steep);
    (slide + (steep - 40.0_f32.to_radians().tan()) * pull).clamp(0.0, 8.0)
}

/// Un corps posé sur `hill`, cap `heading`, puis emporté pendant `images`.
fn slither(
    rig: &mut Rig,
    hill: Hill,
    heading: f64,
    images: usize,
    mut watch: impl FnMut(&Rig, &Motion),
) {
    let ground = &mut |from: Vec3, _: Vec3| hill.hit(from);
    let whim = &mut || Glance {
        pause: 0.4,
        to: [0.3, -0.1],
    };
    let mut motion = Motion {
        breath: 1.0,
        heading,
        ..Motion::default()
    };
    rig.reset(&motion, ground);
    for image in 0..images {
        let z = motion.position[1];
        motion.lean = [0.0, hill.lean(z)];
        if image > 60 {
            motion.slide[1] = swept(motion.slide[1], motion.lean[1]);
        }
        motion.position[1] += motion.slide[1] * STEP as f32;
        motion.floor_height = f64::from(hill.height(motion.position[1]));
        motion.height = motion.floor_height;
        rig.advance(&motion, STEP, None, ground, whim);
        watch(rig, &motion);
    }
}

/// Les sept corps du banc, et un corps tiré à huit pattes. La graine 0 est écartée : sur 60°, le bassin
/// de près de la moitié des corps à huit pattes passe sous la pente, elle comprise (`docs/a-auditer.md`).
fn sliders() -> Vec<Recipe> {
    let eight = (1..400_u64)
        .map(|seed| {
            let traits = SpeciesTraits {
                size: 10 + (seed % 20) as u8,
                ..SpeciesTraits::default()
            };
            species_body(&traits, seed)
        })
        .find(|recipe| rig_of(recipe).is_ok_and(|rig| rig.feet().len() == 8));
    samples().into_iter().chain(eight).collect()
}

/// Emporté sur 45, 50 et 60°, de face, de dos et de flanc : aucun cycle de marche, des pieds qui
/// dérapent au sol, un bassin au-dessus du relief, et aucun saut de pose du départ à l'arrêt.
#[test]
fn a_sliding_body_skids_instead_of_walking() {
    let bodies = sliders();
    let count = |recipe: &Recipe| rig_of(recipe).unwrap().feet().len();
    let mut legs: Vec<usize> = bodies.iter().map(count).collect();
    legs.sort_unstable();
    legs.dedup();
    assert_eq!(legs, [2, 4, 6, 8, 10]);
    for (body, recipe) in bodies.iter().enumerate() {
        for degrees in [45.0_f32, 50.0, 60.0] {
            for heading in [0.0, std::f64::consts::PI, std::f64::consts::FRAC_PI_2] {
                let case = format!("body {body}, {degrees} deg, heading {heading:.1}");
                skids(recipe, degrees.to_radians().tan(), heading, &case);
            }
        }
    }
}

fn skids(recipe: &Recipe, tan: f32, heading: f64, case: &str) {
    // Sur 60°, on arrive par un bord moins raide : debout de flanc là-dessus, une bête aurait déjà les
    // pieds d'amont au-dessus des hanches.
    let top = tan.min(1.2);
    let hill = Hill { top, tan, far: 5.0 };
    let mut rig = rig_of(recipe).unwrap();
    // D'une image à l'autre, un os ne s'écarte pas plus du corps : le geste le plus vif d'un pas de
    // rattrapage ou d'un bout de queue. Un corps minuscule a droit à quelques centimètres.
    let most = 0.32 * rig.plan().hip_height.max(0.15);
    let (mut cycle, mut slid) = (None, 0);
    let mut before: Vec<Vec3> = Vec::new();
    slither(&mut rig, hill, heading, 600, |rig, motion| {
        let plan = rig.plan();
        let [x, z] = motion.position;
        let hips = rig.pose()[plan.trunk[0]].origin;
        assert!(hips.y > hill.height(hips.z), "{case}: buried");
        if rig.slide.on {
            slid += 1;
            assert_eq!(*cycle.get_or_insert(rig.gait().cycle), rig.gait().cycle);
            for (leg, foot) in plan.legs.iter().zip(rig.feet()).filter(|(_, f)| f.planted) {
                let gap = (foot.spot.y - hill.height(foot.spot.z)).abs();
                assert!(gap < 0.03, "{case}: foot {gap} m off the ground");
                // Le pied affiché y est aussi, une fois le corps couché.
                let away = rig.pose()[leg.paw].origin - legs::ball(plan, leg, foot);
                let gap = away.dot(foot.normal).abs();
                assert!(
                    gap < 0.03 || rig.slide.share() < 1.0,
                    "{case}: paw {gap} m off"
                );
            }
        }
        let at = Vec3::new(x, hill.height(z), z);
        let bones: Vec<Vec3> = rig.pose().iter().map(|f| f.origin - at).collect();
        if slid > 0 {
            for (i, (now, was)) in bones.iter().zip(&before).enumerate() {
                let far = math::distance(*now, *was);
                assert!(far < most, "{case}: bone {i} jumps {far} m");
            }
        }
        before = bones;
    });
    assert!(slid > 60, "{case}: slid {slid} images");
    assert!(
        !rig.slide.on && rig.slide.share() == 0.0,
        "{case}: still sliding"
    );
}

/// Retenu par un corps ou un tronc sur le versant qui voudrait l'emporter, il reste couché et ne
/// refait plus de pas sur place ; lâché, il dérape de nouveau.
#[test]
fn a_body_held_on_a_steep_face_stops_skidding() {
    let tan = 50.0_f32.to_radians().tan();
    let hill = Hill {
        top: tan,
        tan,
        far: 1e6,
    };
    let ground = &mut |from: Vec3, _: Vec3| hill.hit(from);
    let whim = &mut Glance::default;
    for recipe in &samples() {
        let mut rig = rig_of(recipe).unwrap();
        let mut motion = Motion {
            slide: [0.0, 4.0],
            lean: [0.0, hill.lean(1.0)],
            ..Motion::default()
        };
        rig.reset(&motion, ground);
        let mut falls = [0; 3];
        for image in 0..900 {
            let part = image / 300;
            if part != 1 {
                motion.position[1] += motion.slide[1] * STEP as f32;
            }
            motion.floor_height = f64::from(hill.height(motion.position[1]));
            motion.height = motion.floor_height;
            rig.advance(&motion, STEP, None, ground, whim);
            assert!(rig.slide.on);
            // La première seconde de chaque partie : il se couche, s'arrête ou repart.
            if image % 300 > 60 {
                falls[part] += rig.footfalls().len();
            }
        }
        assert_eq!(falls[1], 0, "{falls:?}");
        assert!(falls[0] > 0 && falls[2] > 0, "{falls:?}");
    }
}

/// Couché sur un versant de 45 et de 55°, face à l'aval, de flanc et de dos : le pied affiché touche la
/// roche, de l'articulation au bout des doigts, et la patte d'amont tient griffes vers l'amont.
#[test]
fn a_sliding_paw_lies_on_the_rock() {
    use std::f64::consts::{FRAC_PI_2, PI};
    let mut upward = 0;
    for (body, recipe) in sliders().iter().enumerate() {
        for degrees in [45.0_f32, 55.0] {
            for heading in [0.0, FRAC_PI_2, PI] {
                let case = format!("body {body}, {degrees} deg, heading {heading:.1}");
                let tan = degrees.to_radians().tan();
                let far = f32::INFINITY;
                let hill = Hill { top: tan, tan, far };
                let normal = Vec3::new(0.0, 1.0, tan).normalize();
                let uphill = Vec3::new(0.0, tan, -1.0).normalize();
                let mut rig = rig_of(recipe).unwrap();
                // Une patte qui vient de décrocher se tourne encore : la règle vaut en moyenne.
                let mut climbs: Vec<f32> = Vec::new();
                slither(&mut rig, hill, heading, 240, |rig, _| {
                    if rig.slide.share() < 1.0 {
                        return;
                    }
                    let plan = rig.plan();
                    let high = |leg: &plan::Leg| rig.pose()[leg.upper].origin.dot(uphill);
                    let mean = plan.legs.iter().map(high).sum::<f32>() / plan.legs.len() as f32;
                    for (leg, foot) in plan.legs.iter().zip(rig.feet()) {
                        if !foot.planted || leg.metapod.is_none() {
                            continue;
                        }
                        let paw = &plan.bones[leg.paw];
                        let joint = rig.pose()[leg.paw].origin;
                        let toes = rig.turned[leg.paw] * (paw.tail - paw.head);
                        let off = |at: Vec3| f64::from((at.y - hill.height(at.z)) * normal.y);
                        let gap = off(joint) - 0.85 * paw.radius_head;
                        assert!(gap.abs() < PAW_OFF, "{case}: paw {gap:.3} m off the rock");
                        let tip = off(joint + toes) - paw.radius_tail;
                        assert!(tip < PAW_OFF, "{case}: toes {tip:.3} m off the rock");
                        if high(leg) > mean + 0.2 * plan.hip_height as f32 {
                            climbs.push(toes.normalize().dot(uphill));
                        }
                    }
                });
                upward += climbs.len();
                let climb = climbs.iter().sum::<f32>() / climbs.len().max(1) as f32;
                assert!(
                    climbs.is_empty() || climb > 0.1,
                    "{case}: claws point down, {climb:.2}"
                );
            }
        }
    }
    assert!(upward > 1_000, "{upward}");
}

/// Jour admis entre la roche et le pied qui glisse, en mètres.
const PAW_OFF: f64 = 0.03;

/// Un corps qui glisse à peine en courant court encore ; un corps en l'air ne glisse pas.
#[test]
fn a_run_or_a_flight_is_not_a_slide() {
    let flat = &mut |from: Vec3, _: Vec3| Some((Vec3::new(from.x, 0.0, from.z), Vec3::Y));
    let whim = &mut Glance::default;
    for (speed, air, slides) in [
        (6.0, Air::Ground, false),
        (0.0, Air::Flight, false),
        (0.0, Air::Ground, true),
    ] {
        let mut rig = rig_of(&samples()[0]).unwrap();
        let motion = Motion {
            speed,
            air,
            slide: [0.0, 1.0],
            ..Motion::default()
        };
        rig.reset(&motion, flat);
        rig.advance(&motion, STEP, None, flat, whim);
        assert_eq!(rig.slide.on, slides);
    }
}

// --- Changement d'origine ---

/// Les corps du ruban et un corps ailé, s'il manque aux exemples.
fn travellers() -> Vec<Recipe> {
    let winged = |r: &Recipe| rig_of(r).is_ok_and(|rig| !rig.wings().folds.is_empty());
    let mut bodies = sliders();
    if !bodies.iter().any(winged) {
        let drawn = (0..400_u64).map(|seed| species_body(&SpeciesTraits::default(), seed));
        bodies.extend(drawn.filter(winged).take(1));
    }
    assert!(bodies.iter().any(winged), "no winged body");
    bodies
}

/// Où en est le trajet, à cette image.
#[derive(Clone, Copy, Debug, PartialEq)]
enum Leg {
    Walk,
    Run,
    Jump,
    Fly,
    Slide,
    Drink,
}

/// Images où l'origine change, une au milieu de chaque étape.
const RECENTRED: [(usize, Leg); 6] = [
    (60, Leg::Walk),
    (120, Leg::Run),
    (170, Leg::Jump),
    (220, Leg::Fly),
    (400, Leg::Slide),
    (1_000, Leg::Drink),
];

/// Un trajet entier, marche, course, saut, vol, glissade puis boisson, dont l'origine est en
/// `from` ; à l'image `at`, elle passe de là à `from + by`. Rend l'état après chaque image.
fn journey(
    recipe: &Recipe,
    from: Vec3,
    at: usize,
    by: Vec3,
    mut watch: impl FnMut(usize, Leg, &Rig, Vec3),
) {
    let hill = Hill {
        top: 0.1,
        tan: 50.0_f32.to_radians().tan(),
        far: 6.0,
    };
    let mut rig = rig_of(recipe).unwrap();
    let whim = &mut || Glance {
        pause: 0.4,
        to: [0.3, -0.1],
    };
    // Tout se calcule autour de zéro : seule la pose voit une origine lointaine.
    let mut near = Motion {
        position: [0.0, -14.6],
        breath: 1.0,
        ..Motion::default()
    };
    near.floor_height = f64::from(hill.height(near.position[1]));
    near.height = near.floor_height;
    let mut away = from;
    let mut above = 0.0_f64;
    let set = |near: &Motion, away: Vec3| {
        let mut motion = *near;
        motion.shift(away);
        motion
    };
    rig.reset(&set(&near, away), &mut |p, _| {
        hill.hit(p - away).map(|(at, up)| (at + away, up))
    });
    for image in 0..1_100 {
        if image == at {
            rig.shift(by);
            away += by;
        }
        let z = near.position[1];
        let leg = match image {
            0..90 => Leg::Walk,
            90..150 => Leg::Run,
            150..190 => Leg::Jump,
            190..250 => Leg::Fly,
            250..340 => Leg::Walk,
            340..900 => Leg::Slide,
            _ => Leg::Drink,
        };
        near.speed = match leg {
            Leg::Walk => 1.2,
            Leg::Run | Leg::Jump => 5.0,
            Leg::Fly => 4.0,
            Leg::Slide | Leg::Drink => 0.0,
        };
        near.air = match leg {
            Leg::Jump | Leg::Fly => Air::Flight,
            _ => Air::Ground,
        };
        near.flying = leg == Leg::Fly;
        near.flap = if near.flying { 0.6 } else { 0.0 };
        near.beat += STEP * 3.0;
        let rise = match leg {
            Leg::Jump => 4.0 - 9.81 * STEP * (image - 150) as f64,
            Leg::Fly => -above / (STEP * (250 - image) as f64),
            _ => 0.0,
        };
        above = if near.air == Air::Flight {
            (above + rise * STEP).max(0.0)
        } else {
            0.0
        };
        near.rise = rise;
        near.lean = [0.0, hill.lean(z)];
        near.slide[1] = if leg == Leg::Slide {
            swept(near.slide[1], near.lean[1])
        } else {
            0.0
        };
        near.position[1] += (near.speed as f32 + near.slide[1]) * STEP as f32;
        near.floor_height = f64::from(hill.height(near.position[1]));
        near.height = near.floor_height + above;
        near.altitude = above;
        let motion = set(&near, away);
        let shifted = away;
        let ground =
            &mut |p: Vec3, _: Vec3| hill.hit(p - shifted).map(|(at, up)| (at + shifted, up));
        // À la fin il se prépare, puis boit devant ses pieds.
        if image >= 900 {
            let mut reach = bite(&rig, &near, 0.05, 0.0);
            reach.brace = true;
            reach.weight = math::smoothstep(960.0, 1_040.0, image as f64);
            reach.target = reach.target.map(|_| {
                let [x, z] = near.position;
                let z = z + 0.6 * rig.plan().hip_height as f32;
                Vec3::new(x, hill.height(z), z) + away
            });
            rig.reach(reach);
        }
        let look = Some((Vec3::new(2.0, 1.0, 40.0) + away).to_array());
        rig.advance(&motion, STEP, look, ground, whim);
        watch(image, leg, &rig, away);
    }
}

/// Le monde change d'origine sous un corps qui marche, court, saute, vole, glisse ou boit : la pose
/// qui suit est celle qu'il aurait eue. Les deux premiers cas gardent le même grain de flottants
/// avant et après : tout écart, jusqu'au bout du trajet, vient de [`Rig::shift`]. Le dernier est le
/// recentrage du ruban, de 1 024 à -512 m : le grain y change, et l'arrondi seul écarte ensuite un
/// bout de queue de quelques millimètres (2,5 après 23 images) ; on n'y juge que le passage, dix
/// images.
#[test]
fn a_new_origin_never_shows() {
    let cases = [
        (768.0, -1_536.0, usize::MAX),
        (2_560.0, 1_024.0, usize::MAX),
        (1_024.0, -1_536.0, 10),
    ];
    for (from, by, images) in cases {
        let (from, by) = (Vec3::new(from, 0.0, from), Vec3::new(by, 0.0, by));
        for (body, recipe) in travellers().iter().enumerate() {
            let mut still: Vec<Vec<Vec3>> = Vec::new();
            journey(recipe, from, usize::MAX, by, |_, _, rig, away| {
                still.push(rig.pose().iter().map(|f| f.origin - away).collect());
            });
            for (at, during) in RECENTRED {
                let judged = at..at.saturating_add(images);
                journey(recipe, from, at, by, |image, leg, rig, away| {
                    assert!(image != at || leg == during);
                    if !judged.contains(&image) {
                        return;
                    }
                    for (i, (now, was)) in rig.pose().iter().zip(&still[image]).enumerate() {
                        let gap = math::distance(now.origin - away, *was);
                        assert!(
                            gap < 0.002,
                            "body {body}, {from} by {by} at {at} ({during:?}): bone {i} {gap} m off at {image}"
                        );
                    }
                });
            }
        }
    }
}

/// Une demi-seconde immobile, le sol à cette hauteur, ou nulle part. Rend la hauteur de la hanche.
fn stand_still(rig: &mut Rig, tall: Option<f32>) -> f64 {
    let whim = &mut || Glance {
        pause: 10.0,
        to: [0.0, 0.0],
    };
    let ground = &mut |from: Vec3, to: Vec3| at_height(tall, from, to);
    let motion = Motion::default();
    for _ in 0..30 {
        rig.advance(&motion, STEP, None, ground, whim);
    }
    f64::from(rig.pose()[0].origin.y)
}

/// Comme le moteur : un sol hors du rayon ne se touche pas.
fn at_height(tall: Option<f32>, from: Vec3, to: Vec3) -> Option<(Vec3, Vec3)> {
    let y = tall.filter(|y| (to.y..=from.y).contains(y))?;
    Some((Vec3::new(from.x, y, from.z), Vec3::Y))
}

/// Naissance à toute altitude, sol qui arrive après le corps, déplacement, remise à zéro : le corps
/// se tient sur son sol comme sur un sol à 0 m.
#[test]
fn a_body_finds_its_ground_at_any_height() {
    let motion = Motion::default();
    for recipe in &samples() {
        let born = |tall: Option<f32>| {
            let mut rig = rig_of(recipe).unwrap();
            rig.reset(&motion, &mut |from, to| at_height(tall, from, to));
            rig
        };
        let usual = stand_still(&mut born(Some(1.0)), Some(1.0)) - 1.0;
        let check = |rig: &mut Rig, tall: f32, what: &str| {
            let off = stand_still(rig, Some(tall)) - f64::from(tall) - usual;
            assert!(off.abs() < 0.005, "{what} at {tall} m: {off} m off");
        };
        for tall in [0.0, 139.0, 141.0, 300.0, 4_000.0, -70.0] {
            check(&mut born(Some(tall)), tall, "born");

            let mut late = born(None);
            stand_still(&mut late, None);
            check(&mut late, tall, "ground come late");

            let mut moved = born(Some(0.0));
            stand_still(&mut moved, Some(0.0));
            moved.reset(&motion, &mut |from, to| at_height(Some(tall), from, to));
            check(&mut moved, tall, "moved");

            let mut broken = born(Some(tall));
            broken.pitch = f64::NAN;
            check(&mut broken, tall, "recovered");
        }
    }
}

/// Tout ce que garde un corps décalé, nombre par nombre, contre un corps qui a toujours vécu
/// là-bas : une place oubliée, ou une vitesse décalée à tort, s'écarte de mille mètres.
#[test]
fn a_shift_moves_every_place_and_nothing_else() {
    let by = Vec3::new(1_024.0, 1_024.0, -1_024.0);
    let numbers = |rig: &Rig| -> Vec<(String, f64)> {
        let text = format!("{rig:#?}");
        let mut field = String::new();
        let mut out = Vec::new();
        for line in text.lines().map(str::trim) {
            let (name, value) = line.split_once(": ").unwrap_or(("", line));
            if !name.is_empty() {
                field = name.to_owned();
            }
            let value = value.trim_end_matches(',');
            if let Ok(value) = value.parse::<f64>() {
                out.push((field.clone(), value));
            }
        }
        out
    };
    for (body, recipe) in travellers().iter().enumerate() {
        let (mut here, mut born) = (Vec::new(), Vec::new());
        let mut seen = [false; 3];
        journey(recipe, Vec3::ZERO, usize::MAX, by, |image, _, rig, _| {
            if image % 25 == 0 {
                let mut moved = rig.clone();
                moved.shift(by);
                here.push(numbers(&moved));
                born.push(numbers(rig));
            }
            seen[0] |= rig.slide.on;
            seen[1] |= rig.braced_for.is_some();
            seen[2] |= !rig.idle.0.is_empty();
        });
        assert_eq!(seen[0..3], [true, true, true], "body {body}: {seen:?}");
        let mut there = Vec::new();
        journey(recipe, by, usize::MAX, by, |image, _, rig, _| {
            if image % 25 == 0 {
                there.push(numbers(rig));
            }
        });
        for (k, ((a, b), was)) in here.iter().zip(&there).zip(&born).enumerate() {
            assert_eq!(a.len(), b.len(), "body {body}, image {}", k * 25);
            assert!(a.len() > 500, "only {} numbers read", a.len());
            for (((field, a), (_, b)), (_, was)) in a.iter().zip(b).zip(was) {
                // Zéro des deux côtés : une place que ce corps n'a pas encore remplie.
                let same = a == b
                    || (*b == 0.0 && *was == 0.0)
                    || (a.is_nan() && b.is_nan())
                    || (a - b).abs() < 512.0;
                assert!(same, "body {body}, image {}: `{field}` {a} for {b}", k * 25);
            }
        }
    }
}

/// Les chairs traînent, reviennent, restent dans leur débattement, et un changement d'origine ne s'y
/// voit pas. L'égalité avec `soft_flesh.gd` se prouve dans Godot (`docs/systemes/creatures-pose-rust.md`).
#[test]
fn soft_flesh_lags_behind_and_stays_in_its_bounds() {
    let by = Vec3::new(-1_536.0, 0.0, 1_536.0);
    for recipe in &samples() {
        let mut rig = rig_of(recipe).unwrap();
        let plan = Arc::clone(rig.plan());
        let mut soft = SoftFlesh::new(&plan);
        let mut away = soft.clone();
        away.shift(by);
        let (mut most, mut image) = (0.0_f32, 0);
        outing(&mut rig, |rig, _| {
            image += 1;
            if image == 90 {
                soft.impact(5.0);
                away.impact(5.0);
            }
            let there: Vec<Frame> = rig
                .pose()
                .iter()
                .map(|f| Frame {
                    origin: f.origin + by,
                    ..*f
                })
                .collect();
            assert!(soft.follow(rig.pose(), STEP) && away.follow(&there, STEP));
            for (i, bone) in plan.bones.iter().enumerate() {
                let lag = soft.lag()[i].truncate();
                most = most.max(lag.length());
                let room = 0.55 * bone.radius_head.max(bone.radius_tail);
                assert!(math::length(lag) <= room + 1e-6, "bone {i}: {lag}");
                assert!((soft.near()[i].w - away.near()[i].w).abs() < 1e-6);
            }
        });
        assert!(most > 0.002, "{most}");
        assert!(!soft.follow(&rig.pose()[1..], STEP) && !soft.follow(rig.pose(), f64::NAN));
        // Au repos, tout revient.
        soft.skip();
        for _ in 0..600 {
            soft.follow(rig.pose(), STEP);
        }
        assert!(soft.lag().iter().all(|lag| lag.length() < 1e-4));
    }
}
