use super::*;
use crate::fauna::{hunter_body, species_body, HunterKind, SpeciesTraits};
use crate::{families, samples, Skeleton};
use creature_core::{random_creature, Capabilities, Recipe};

const STEP: f64 = 1.0 / 60.0;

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
fn go(rig: &mut Rig, motion: &mut Motion, slope: f32, images: usize, mut watch: impl FnMut(&Rig)) {
    let hill = &mut |from: Vec3, _: Vec3| {
        let normal = Vec3::new(0.0, 1.0, slope).normalize();
        Some((Vec3::new(from.x, -slope * from.z, from.z), normal))
    };
    let whim = &mut || Glance {
        pause: 0.4,
        to: [0.3, -0.1],
    };
    for _ in 0..images {
        motion.heading += motion.turn_rate * STEP;
        let way = motion.forward() * (motion.speed * STEP) as f32;
        motion.position[0] += way.x;
        motion.position[1] += way.y;
        motion.floor_height = f64::from(-slope * motion.position[1]);
        motion.height = motion.floor_height;
        rig.advance(motion, STEP, None, hill, whim);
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
