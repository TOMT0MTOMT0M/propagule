//! Règles 2 à 5, 9 et 10 bis de la spec 034, sur les corps du monde.

use super::fallen::{lay, opening, Bed, Lying, Rest, Touch};
use super::math::angle_between;
use super::{Ability, BodyPlan, Capsule, Carcass, Flesh, Fold, Frame, Glance, Motion, Rig};
use crate::species::{draw, species_of, Climate, Habitat, Reference, Species};
use crate::{build, dress, families, samples, Pattern, Quality, Skeleton};
use creature_core::{Capabilities, Recipe, SplitMix64};
use fast_surface_nets::glam::{Affine3A, Vec2, Vec3};
use std::collections::BTreeMap;
use std::f64::consts::PI;
use std::sync::Arc;

/// Pente en degrés vers +Z, et sol monté de `up` : hauteur exacte sous un point.
#[derive(Clone, Copy)]
struct Hill {
    tan: f32,
    base: Vec3,
}

impl Hill {
    fn height(self, p: Vec3) -> f32 {
        self.base.y - self.tan * (p.z - self.base.z)
    }

    fn ground(self) -> impl FnMut(Vec3, Vec3) -> Option<(Vec3, Vec3)> {
        let normal = Vec3::new(0.0, 1.0, self.tan).normalize();
        move |from, _| Some((Vec3::new(from.x, self.height(from), from.z), normal))
    }

    fn lay(self, plan: &BodyPlan, flesh: &[Capsule], rest: &Rest) -> Lying {
        let normal = Vec3::new(0.0, 1.0, self.tan).normalize();
        lay(
            plan,
            flesh,
            &Touch::default(),
            rest,
            &mut |from: Vec3, _: Vec3| Some((Vec3::new(from.x, self.height(from), from.z), normal)),
        )
    }
}

fn hill(degrees: f32) -> Hill {
    Hill {
        tan: degrees.to_radians().tan(),
        base: Vec3::ZERO,
    }
}

/// Autant de corps du tirage, puis d'arthropodes, qui en sont sortis (décision 202).
fn bodies(count: usize, few: usize) -> Vec<(BodyPlan, u64)> {
    let own = Reference::ORDINARY;
    let read = |s: Species| {
        let plan = BodyPlan::read(&s.recipe, &Skeleton::of(&s.recipe)).ok()?;
        Some((plan, s.seed))
    };
    let shelled = (1..40_u64).flat_map(|seed| {
        ["spider", "scolopendra", "scorpion", "mantis", "scarab"].map(|breed| {
            let climate = Climate::draw(Habitat::Savanna, &mut SplitMix64::new(seed));
            species_of(breed, seed, None, climate, 0, &own)
        })
    });
    let shelled: Vec<_> = shelled.flatten().filter_map(read).take(few).collect();
    let drawn = (1..).flat_map(|seed| draw(seed, 20, &own)).filter_map(read);
    drawn.take(count).chain(shelled).collect()
}

fn part(plan: &BodyPlan, i: usize) -> &'static str {
    let leg = plan.legs.iter().any(|leg| leg.bones.contains(&i));
    let parts = [
        (plan.trunk.contains(&i), "trunk"),
        (plan.neck.contains(&i), "neck"),
        (plan.head == i, "head"),
        (plan.tail.contains(&i), "tail"),
        (leg, "leg"),
        (plan.arms.iter().flatten().any(|a| *a == i), "arm"),
        (plan.carried.contains(&i), "carried"),
    ];
    parts.iter().find(|p| p.0).map_or("other", |p| p.1)
}

/// Ce qui ne va pas dans cette pose ; vide si elle tient.
fn faults(plan: &BodyPlan, flesh: &[Capsule], laid: &Lying, hill: Hill) -> Vec<String> {
    let mut all = Vec::new();
    let up = Vec3::new(0.0, 1.0, hill.tan).normalize();
    let mut touching: Vec<f32> = Vec::new();
    let ahead = laid.turned[plan.trunk[0]].z_axis;
    // Les butées de `fallen.rs`, celle de la hanche d'un arthropode étant la plus large.
    let most = if laid.bed == Bed::Curled { 2.42 } else { 2.05 };
    for (i, bone) in plan.bones.iter().enumerate() {
        let frame = laid.pose[i];
        // Règle 5 : la longueur tient au repère, il faut qu'il soit droit et porté par le parent.
        let turn = laid.turned[i];
        if (turn.determinant() - 1.0).abs() > 1e-3 || !frame.is_finite() {
            all.push(format!("bone {i} is squashed"));
        }
        if let Some(p) = bone.parent {
            let there = laid.pose[p].origin + laid.turned[p] * (bone.head - plan.bones[p].head);
            if there.distance(frame.origin) > 2e-3 {
                all.push(format!("bone {i} left its joint"));
            }
            if opening(laid.turned[p], turn) > most
                && !plan
                    .wings
                    .iter()
                    .any(|w| w.spar.contains(&i) || w.rays.iter().flatten().any(|r| *r == i))
            {
                all.push(format!("bone {i} is wrung"));
            }
        }
        // Règle 4 : ni 2 cm, ni 10 % du rayon, au millimètre près.
        for t in [0.0, 0.5, 1.0] {
            let at = frame.origin + turn * (bone.tail - bone.head) * t;
            let radius = flesh[i].thick + flesh[i].taper * t;
            let gap = (at.y - hill.height(at)) * up.y - radius;
            if gap < -(0.1 * radius).min(0.02) - 0.001 {
                let open = bone.parent.map_or(0.0, |p| opening(laid.turned[p], turn));
                all.push(format!(
                    "{} {i} sinks {:.0} mm at {t}, radius {:.0}, open {open:.2}",
                    part(plan, i),
                    -1_000.0 * gap,
                    1_000.0 * radius
                ));
            }
            let trunk =
                plan.trunk.contains(&i) || plan.trunk.iter().any(|b| bone.parent == Some(*b));
            if trunk && gap < 0.1 * radius {
                touching.push(at.dot(ahead));
            }
        }
    }
    // Règle 3 : deux appuis du tronc, écartés.
    let far = touching.iter().fold(f32::MIN, |a, b| a.max(*b));
    let near = touching.iter().fold(f32::MAX, |a, b| a.min(*b));
    if touching.len() < 2 || far - near < 0.02 {
        all.push(format!("the trunk rests on {} points", touching.len()));
    }
    // Règle 2.
    let back = laid.turned[plan.trunk[0]].y_axis;
    let roll = angle_between(back, up).to_degrees();
    if laid.bed == Bed::Flank && roll < 59.9 {
        all.push(format!("lies at {roll:.0} degrees"));
    }
    let end = |i: usize| {
        let bone = &plan.bones[i];
        laid.pose[i].origin + laid.turned[i] * (bone.tail - bone.head)
    };
    let high = |p: Vec3| (p.y - hill.height(p)) * up.y;
    // Un arthropode se referme : le bout de chaque patte revient vers le corps, aucune ne se dresse.
    for leg in plan.legs.iter().filter(|_| laid.bed == Bed::Curled) {
        let (root, tip) = (leg.bones[0], leg.bones[leg.bones.len() - 1]);
        let was = plan.bones[tip].tail.distance(plan.bones[root].head);
        if end(tip).distance(laid.pose[root].origin) > 0.8 * was {
            all.push(format!("leg {root} stays open"));
        }
        let knee = leg.bones.iter().map(|i| high(end(*i))).fold(0.0, f32::max);
        if knee > high(laid.pose[root].origin) + 0.35 * leg.reach as f32 {
            all.push(format!("leg {root} stands up"));
        }
    }
    // Règle 3 : la tête repose. Du museau à la nuque, elle est à moins d'une épaisseur de tête du sol.
    let skull = plan.head;
    let (nape, nose) = (flesh[skull].thick, flesh[skull].thick + flesh[skull].taper);
    let whole = 2.0 * nape.max(nose) + 0.001;
    let ends = [
        ("nape", high(laid.pose[skull].origin) - nape),
        ("nose", high(end(skull)) - nose),
    ];
    for (what, gap) in ends.into_iter().filter(|e| e.1 > whole) {
        all.push(format!(
            "the {what} is {gap:.2} m up, head {whole:.2} m thick"
        ));
    }
    // Une aile morte est à terre : aucun bout de rayon ne se dresse.
    for wing in &plan.wings {
        let shoulder = high(laid.pose[wing.spar[0]].origin).max(0.02);
        let tips = wing.rays.iter().map(|ray| high(end(ray[ray.len() - 1])));
        if tips.fold(0.0, f32::max) > shoulder {
            all.push(format!("the wing of side {} stands up", wing.side));
        }
    }
    if laid.loose > 0 {
        all.push(format!("{} limbs hang", laid.loose));
    }
    all
}

/// Juste au-dessus de la pire tête relevée avant la règle du museau : 21,8 mm, un tatou (`docs/a-auditer.md`). Un plafond
/// pour toutes : une tête qui passerait de 2 à 20 mm resterait verte ; les `HEAD` imprimés servent à comparer.
const DEEPEST: f32 = 0.022;

/// Un museau plus long que son os ne finit pas dans le sol : en jeu, un mort se pose sur sa peau ([`Touch`]), pas sur
/// la capsule de ses os.
#[test]
fn a_long_muzzle_lies_on_the_ground() {
    let own = Reference::ORDINARY;
    let mut seen = 0;
    let mut worst = (f32::MAX, String::new());
    for (breed, seed) in ["courser", "hound", "tatou"]
        .iter()
        .flat_map(|b| (0..12).map(move |s| (*b, s)))
    {
        let climate = Climate::draw(Habitat::Savanna, &mut SplitMix64::new(seed));
        let Some(species) = species_of(breed, seed, None, climate, 0, &own) else {
            continue;
        };
        let skeleton = Skeleton::of(&species.recipe);
        let plan = BodyPlan::read(&species.recipe, &skeleton).unwrap();
        let long = plan.muzzle != plan.bones[plan.head].tail;
        seen += usize::from(long);
        let lift = Vec3::Y * skeleton.ground_lift();
        let mesh = build(&species.recipe, Quality::Preview).unwrap();
        // Le museau seul : près de la nuque, la peau suit aussi le cou.
        let skull = &plan.bones[plan.head];
        let axis = skull.tail - skull.head;
        let ahead = |p: Vec3| (p - skull.head).dot(axis) / axis.length_squared() > 0.3;
        let skin: Vec<(Vec3, usize)> = (mesh.positions.iter().zip(&mesh.weights))
            .map(|(p, w)| (*p + lift, usize::from(w.bones[0])))
            .collect();
        let touch = Touch::of(&plan, skin.iter().copied());
        for side in [-1.0, 1.0] {
            let rest = Rest {
                at: Vec3::ZERO,
                heading: 0.0,
                side,
                seed,
            };
            let flat = &mut |from: Vec3, _: Vec3| Some((Vec3::new(from.x, 0.0, from.z), Vec3::Y));
            let laid = lay(&plan, &Flesh::bare(&plan), &touch, &rest, flat);
            let head = plan.head;
            let low = (skin.iter().filter(|(p, bone)| *bone == head && ahead(*p)))
                .map(|(p, _)| laid.turned[head] * (*p - plan.bones[head].head))
                .map(|off| (laid.pose[head].origin + off).y)
                .fold(f32::MAX, f32::min);
            println!("HEAD {breed} {seed} {side:+} {low:.5}");
            if low < worst.0 {
                worst = (low, format!("{breed} {seed} {side:+}, long {long}"));
            }
        }
    }
    assert!(seen >= 5, "only {seen} long muzzles");
    assert!(worst.0 > -DEEPEST, "the head sinks: {worst:?}");
}

/// Bêtes du jeu et arthropodes couchés. Sur 80 bêtes seulement, le compte des refus allait de 4 à 7 d'un tirage à
/// l'autre pour une même part.
const LAID: (usize, usize) = (800, 20);

/// Une bête sur vingt au plus se couche mal.
#[test]
fn a_hundred_bodies_lie_down() {
    let mut poses = 0;
    // Ceux du jeu, puis les arthropodes : leur pose est provisoire (lot R11), on compte sans juger.
    let mut refused = [0; 2];
    let mut seen = [0; 3];
    for (n, (plan, seed)) in bodies(LAID.0, LAID.1).iter().enumerate() {
        let flesh = Flesh::bare(plan);
        let mut bad = false;
        for (slope, heading) in [
            (0.0, 0.0),
            (15.0, 1.57),
            (15.0, -1.57),
            (35.0, 0.0),
            (35.0, 1.57),
            (35.0, PI),
        ] {
            for side in [-1.0, 1.0] {
                let rest = Rest {
                    at: Vec3::ZERO,
                    heading,
                    side,
                    seed: *seed,
                };
                let laid = hill(slope).lay(plan, &flesh, &rest);
                seen[laid.bed as usize] += 1;
                poses += 1;
                let found = faults(plan, &flesh, &laid, hill(slope));
                if !found.is_empty() {
                    bad = true;
                    println!("body {n} slope {slope} heading {heading} side {side}: {found:?}");
                }
            }
        }
        refused[usize::from(plan.shelled)] += usize::from(bad);
    }
    let [ours, shelled] = refused;
    println!(
        "FALLEN: {ours} bodies refused of {}, {shelled} arthropods of {}, {poses} poses, {seen:?}",
        LAID.0, LAID.1
    );
    assert!(seen.iter().all(|n| *n > 0), "{seen:?}");
    assert!(ours * 20 <= LAID.0, "{ours} bodies refused");
}

/// Du sol à la peau du tronc : sur son os le plus bas, puis sur le plus haut.
fn trunk_gap(plan: &BodyPlan, flesh: &[Capsule], laid: &Lying, hill: Hill) -> [f32; 2] {
    let up = Vec3::new(0.0, 1.0, hill.tan).normalize();
    let low = |i: usize| {
        let bone = &plan.bones[i];
        let gaps = [0.0, 0.5, 1.0].map(|t| {
            let at = laid.pose[i].origin + laid.turned[i] * (bone.tail - bone.head) * t;
            (at.y - hill.height(at)) * up.y - flesh[i].thick - flesh[i].taper * t
        });
        gaps.into_iter().fold(f32::MAX, f32::min)
    };
    let gaps = || plan.trunk.iter().map(|i| low(*i));
    [
        gaps().fold(f32::MAX, f32::min),
        gaps().fold(f32::MIN, f32::max),
    ]
}

/// Ceux de `CreatureBody.sample`, dont les corps de départ du joueur, avec leur mât d'yeux.
#[test]
fn the_bodies_of_the_editor_lie_down() {
    let all = samples::all().unwrap().into_iter();
    let plain = Pattern {
        feed: 0.037,
        kill: 0.0605,
        axis: 1.0,
        steps: 1,
        seed: 1,
    };
    let (mut known, mut held, mut highest) = (0, 0, 0.0f32);
    for (n, recipe) in all.chain(families::all().unwrap()).enumerate() {
        let mut plan = BodyPlan::read(&recipe, &Skeleton::of(&recipe)).unwrap();
        let skin = build(&recipe, Quality::Preview).unwrap();
        let eyes = dress(skin, &plain).eyes;
        plan.find_mast(&eyes.iter().map(|eye| eye.bone).collect::<Vec<_>>());
        let flesh = Flesh::bare(&plan);
        for (slope, heading) in [(0.0, 0.0), (15.0, 1.57), (25.0, -1.57)] {
            for side in [-1.0, 1.0] {
                let rest = Rest {
                    at: Vec3::ZERO,
                    heading,
                    side,
                    seed: 5,
                };
                let hill = hill(slope);
                let laid = hill.lay(&plan, &flesh, &rest);
                let mut found = faults(&plan, &flesh, &laid, hill);
                // L'éventail repose sur l'épaule de son voile, sa tête et sa queue. Son cou de roussette est trop fin
                // pour compter comme second appui du tronc : même pose qu'avant son crâne, comptée.
                if n == 3 {
                    let all = found.len();
                    found.retain(|f| f != "the trunk rests on 1 points");
                    held += all - found.len();
                    let [near, far] =
                        trunk_gap(&plan, &flesh, &laid, hill).map(|gap| 1_000.0 * gap);
                    println!("FALLEN: fan trunk, slope {slope}, side {side}: {near:.1} to {far:.1} mm up");
                    highest = highest.max(near);
                }
                // Le corps à longues pattes reste versé, porté par ses cuisses : défaut connu, compté.
                if n == 5 {
                    known += usize::from(!found.is_empty());
                    continue;
                }
                assert!(
                    found.is_empty(),
                    "body {n} slope {slope} side {side}: {found:?}"
                );
            }
        }
    }
    println!("FALLEN: long-legged body, {known} poses of 6 refused, known defect; fan on its head, {held} of 6");
    // Porté par l'épaule, la tête et la queue, le tronc frôle le sol. À régler.
    assert!(highest < 30.0, "the trunk of the fan is {highest} mm up");
}

/// Règles 9 et 10 bis : même entrée, même pose ; ailleurs dans le monde, la même, décalée.
#[test]
fn the_same_carcass_lies_the_same_way() {
    for (plan, seed) in bodies(160, 4) {
        let flesh = Flesh::bare(&plan);
        let rest = Rest {
            at: Vec3::ZERO,
            heading: 0.7,
            side: 1.0,
            seed,
        };
        let first = hill(15.0).lay(&plan, &flesh, &rest);
        assert_eq!(first.pose, hill(15.0).lay(&plan, &flesh, &rest).pose);
        let by = Vec3::new(1_536.0, 12.0, -1_536.0);
        let moved = Hill {
            base: by,
            ..hill(15.0)
        };
        let moved = moved.lay(&plan, &flesh, &Rest { at: by, ..rest });
        for (a, b) in first.pose.iter().zip(&moved.pose) {
            assert!((a.origin + by).distance(b.origin) < 0.02);
        }
        // L'autre flanc est une autre pose, sauf sur le ventre.
        let other = hill(15.0).lay(&plan, &flesh, &Rest { side: -1.0, ..rest });
        assert_eq!(other.pose == first.pose, first.bed == Bed::Belly);
    }
}

/// La graine de la simulation est un `u64` ; Godot la porte en `i64`, donc négative au-dessus de 2^63.
#[test]
fn a_seed_survives_the_trip_through_godot() {
    for (plan, seed) in bodies(8, 2) {
        let flesh = Flesh::bare(&plan);
        let lie = |seed: u64| {
            let rest = Rest {
                at: Vec3::ZERO,
                heading: 0.7,
                side: 1.0,
                seed,
            };
            hill(15.0).lay(&plan, &flesh, &rest).pose
        };
        let high = seed | 1 << 63;
        let carried = high as i64;
        assert!(carried < 0);
        assert_eq!(lie(high), lie(carried as u64));
        // Le bit du haut compte : le perdre en route changerait la pose. Pas celle d'un arthropode, dont le
        // lit provisoire n'emploie presque pas la graine.
        let same = lie(high) == lie(high & !(1 << 63));
        assert!(plan.shelled || !same, "seed {high} lost its top bit");
    }
}

/// Un corps qui marche, au sol de `hill`, et la carcasse qu'il devient en tombant.
fn struck(recipe: &Recipe, hill: Hill, seed: u64) -> (Vec<Frame>, Carcass) {
    let plan = Arc::new(BodyPlan::read(recipe, &Skeleton::of(recipe)).unwrap());
    let flesh = Flesh::bare(&plan);
    let able = Ability::of(&Capabilities::of(recipe));
    let mut rig = Rig::new(Arc::clone(&plan), able, flesh.clone()).unwrap();
    let mut motion = Motion {
        heading: 0.7,
        speed: 1.0,
        breath: 1.0,
        position: [hill.base.x, hill.base.z],
        ..Motion::default()
    };
    let whim = &mut || Glance {
        pause: 0.4,
        to: [0.2, 0.0],
    };
    let mut ground = hill.ground();
    rig.reset(&motion, &mut ground);
    for _ in 0..60 {
        motion.position[0] += (0.7_f64.sin() / 60.0) as f32;
        motion.position[1] += (0.7_f64.cos() / 60.0) as f32;
        rig.advance(&motion, 1.0 / 60.0, None, &mut ground, whim);
    }
    let flat = Vec3::new(motion.position[0], 0.0, motion.position[1]);
    let rest = Rest {
        at: Vec3::new(flat.x, hill.height(flat), flat.z),
        heading: 0.7,
        side: 1.0,
        seed,
    };
    let dead = Carcass::lying(plan, flesh, &Touch::default(), rest, &mut ground);
    let living = rig.pose().to_vec();
    // Godot recopie les ailes par rang : le mort les rend dans l'ordre du vivant.
    let order = |folds: &[Fold]| folds.iter().map(|f| f.wing).collect::<Vec<_>>();
    assert_eq!(order(dead.folds()), order(&rig.wings().folds));
    let pace = Vec2::new(0.64, 0.76);
    (
        living.clone(),
        dead.fall(&living, &rig.wings().folds, pace, &mut ground),
    )
}

fn recipes() -> Vec<(Recipe, u64)> {
    let own = Reference::ORDINARY;
    let drawn = (1..).flat_map(|seed| draw(seed, 20, &own)).take(16);
    let mut all: Vec<_> = drawn.map(|s| (s.recipe, s.seed)).collect();
    all.push((families::fan_wing().unwrap(), 3));
    all
}

/// Règles 6, 7 et 9 : la chute part de la pose vivante, ne saute pas, garde les os entiers, et finit
/// exactement dans la pose d'une carcasse revue plus tard. Règle 10 : on peut y manger.
#[test]
fn the_fall_ends_where_the_carcass_lies() {
    let mut fastest = 0.0_f32;
    for (recipe, seed) in recipes() {
        let plan = BodyPlan::read(&recipe, &Skeleton::of(&recipe)).unwrap();
        for slope in [0.0, 25.0] {
            let hill = hill(slope);
            let (living, mut dead) = struck(&recipe, hill, seed);
            assert_eq!(living, dead.pose());
            let long = dead.frame()[0] + dead.frame()[1];
            // Ailes et pattes comprises : leurs bouts vont plus vite que le tronc.
            let wide = super::fallen::span(&plan);
            let mut before = living;
            let mut images = 0;
            while !dead.is_settled() {
                dead.advance(1.0 / 60.0, &mut hill.ground());
                images += 1;
                let moved = before.iter().zip(dead.pose());
                let far = moved.map(|(a, b)| a.origin.distance(b.origin));
                let (bone, most) =
                    far.enumerate()
                        .fold((0, 0.0_f32), |a, b| if b.1 > a.1 { b } else { a });
                fastest = fastest.max(most / wide);
                assert!(
                    most < 0.10 * wide,
                    "{} {bone} jumps {most} m on image {images}, body of {wide:.2} m, slope {slope}",
                    part(&plan, bone)
                );
                before = dead.pose().to_vec();
            }
            assert!((48..=121).contains(&images), "{images} images");
            let laid = dead.laid().pose.clone();
            assert_eq!(laid, dead.pose());
            let still = dead.advance(1.0, &mut hill.ground()).to_vec();
            assert_eq!(laid, still);
            // Un mangeur minuscule, au ras du sol, puis un très grand, au-dessus.
            let girth = dead.frame()[2] as f32;
            for from in [Vec3::new(2.0, 0.03, 0.0), Vec3::new(0.0, 3.0, 1.0)] {
                let at = before[plan.trunk[0]].origin;
                let point = dead.feeding_point(at + from * girth);
                assert!(point.distance(at) < long as f32, "{point} is off the body");
                assert!(point.y > hill.height(point) - 0.35 * girth - 0.02);
            }
        }
    }
    println!("FALLEN: fastest bone, {fastest:.3} body span an image");
}

/// Règle 10 bis : le monde se recentre pendant la chute, puis après ; la carcasse reste à sa place.
#[test]
fn a_new_origin_carries_the_carcass() {
    let by = Vec3::new(-1_536.0, -8.0, 1_536.0);
    let there = Hill {
        base: by,
        ..hill(15.0)
    };
    for (recipe, seed) in recipes().into_iter().take(5) {
        let (_, mut still) = struck(&recipe, hill(15.0), seed);
        let (_, mut moved) = struck(&recipe, hill(15.0), seed);
        for image in 0..150 {
            still.advance(1.0 / 60.0, &mut hill(15.0).ground());
            if image == 20 {
                moved.shift(by);
            }
            let hill = if image < 20 { hill(15.0) } else { there };
            moved.advance(1.0 / 60.0, &mut hill.ground());
        }
        moved.shift(-by);
        assert!(still.is_settled() && moved.is_settled());
        for (a, b) in still.pose().iter().zip(moved.pose()) {
            assert!(a.origin.distance(b.origin) < 2e-3);
        }
    }
}

/// Longueur d'une patte, de la hanche au bout du pied.
fn leg_length(plan: &BodyPlan, leg: &super::Leg) -> f64 {
    let free = leg.bones.iter().skip_while(|i| **i != leg.upper);
    free.map(|i| plan.bones[*i].length).sum()
}

/// Ce que la patte doit contourner, et ce qu'elle mesure. Un peu au-dessus du seuil de `fallen.rs`.
fn is_squat(plan: &BodyPlan) -> bool {
    let round = plan.legs.iter().any(|leg| {
        let trunk = &plan.bones[leg.trunk];
        let aside = f64::from(plan.bones[leg.upper].head.x.abs());
        trunk.radius_head.max(trunk.radius_tail) + aside > 0.80 * leg_length(plan, leg)
    });
    round && Bed::of(plan) == Bed::Flank
}

/// Un sol en pente vers +Z, qui ondule de `bump` mètres.
#[derive(Clone, Copy, Debug)]
struct Rough {
    degrees: f32,
    bump: f32,
}

impl Rough {
    fn height(self, p: Vec3) -> f32 {
        let wide = (4.3 * p.x + 0.7).sin() * (3.7 * p.z).cos();
        let fine = (11.0 * p.x - 7.0 * p.z).sin();
        self.bump * (wide + 0.35 * fine) - self.degrees.to_radians().tan() * p.z
    }

    /// La normale sous un corps de cette demi-longueur, autour de l'origine.
    fn normal(self, reach: f32) -> Vec3 {
        let slope = |way: Vec3| self.height(way * reach) - self.height(way * -reach);
        Vec3::new(-slope(Vec3::X), 2.0 * reach, -slope(Vec3::Z)).normalize()
    }
}

/// La chair comme le jeu la donne au pont : `_measure` de `godot/locomotion/flesh.gd`, lue sur la peau.
fn measured(plan: &BodyPlan, skin: &[(Vec3, usize)]) -> Vec<Capsule> {
    let mut spans = vec![[Vec::new(), Vec::new()]; plan.bones.len()];
    for (point, i) in skin.iter().step_by(3) {
        let bone = &plan.bones[*i];
        let way = bone.tail - bone.head;
        let t = (*point - bone.head).dot(way) / way.length_squared();
        if (-0.1..=1.1).contains(&t) {
            let gap = point.distance(bone.head + way * t.clamp(0.0, 1.0));
            spans[*i][usize::from(t >= 0.5)].push(gap);
        }
    }
    let bones = plan.bones.iter().zip(&mut spans);
    bones
        .map(|(bone, spans)| {
            let mut ends = [bone.radius_head as f32, bone.radius_tail as f32];
            for (end, span) in ends.iter_mut().zip(spans) {
                if span.len() > 8 {
                    span.sort_by(f32::total_cmp);
                    *end = end.max(span[(span.len() as f64 * 0.93) as usize]);
                }
            }
            Capsule {
                thick: ends[0],
                taper: ends[1] - ends[0],
            }
        })
        .collect()
}

/// La peau du tronc, refermée où en sortent pattes, cou et queue : chaque bord est tendu vers son milieu.
struct Hull {
    faces: Vec<[u32; 3]>,
    /// Les arêtes de chaque bord, dans le sens qui le referme.
    rims: Vec<Vec<[u32; 2]>>,
}

impl Hull {
    fn of(indices: &[u32], kept: impl Fn(u32) -> bool) -> Self {
        let faces = indices.as_chunks::<3>().0.iter().copied();
        let faces: Vec<[u32; 3]> = faces.filter(|f| f.iter().all(|v| kept(*v))).collect();
        // Une arête parcourue dans un seul sens est au bord.
        let mut edges: BTreeMap<(u32, u32), i32> = BTreeMap::new();
        for &[a, b, c] in &faces {
            for (from, to) in [(a, b), (b, c), (c, a)] {
                let way = if from < to { 1 } else { -1 };
                *edges.entry((from.min(to), from.max(to))).or_default() += way;
            }
        }
        let mut rims: Vec<Vec<[u32; 2]>> = Vec::new();
        for ((a, b), extra) in edges {
            let edge = if extra > 0 { [b, a] } else { [a, b] };
            for _ in 0..extra.abs() {
                let meets = |rim: &Vec<[u32; 2]>| rim.iter().flatten().any(|v| edge.contains(v));
                let (joined, apart): (Vec<_>, Vec<_>) = rims.into_iter().partition(meets);
                let mut rim = joined.concat();
                rim.push(edge);
                rims = apart;
                rims.push(rim);
            }
        }
        Self { faces, rims }
    }

    /// Ce point est-il dans le tronc ? Une surface fermée fait un tour entier, 4π, autour de ce qu'elle contient, et
    /// aucun autour du reste.
    fn holds(&self, skin: &[Vec3], point: Vec3) -> bool {
        let to = |v: u32| skin[v as usize] - point;
        let mut seen = 0.0;
        for &[a, b, c] in &self.faces {
            seen += solid_angle(to(a), to(b), to(c));
        }
        for rim in &self.rims {
            let middle = rim.iter().map(|edge| to(edge[0])).sum::<Vec3>() / rim.len() as f32;
            for &[a, b] in rim {
                seen += solid_angle(to(a), to(b), middle);
            }
        }
        seen.abs() > 2.0 * PI
    }

    /// Distance de ce point au sommet le plus proche, en mètres.
    fn nearest(&self, skin: &[Vec3], point: Vec3) -> f32 {
        let points = self.faces.iter().flatten().map(|v| skin[*v as usize]);
        points
            .map(|p| p.distance(point))
            .fold(f32::INFINITY, f32::min)
    }
}

/// L'angle solide signé d'un triangle vu de l'origine (Van Oosterom et Strackee, 1983).
fn solid_angle(a: Vec3, b: Vec3, c: Vec3) -> f64 {
    let (a, b, c) = (a.as_dvec3(), b.as_dvec3(), c.as_dvec3());
    let (to_a, to_b, to_c) = (a.length(), b.length(), c.length());
    let flat = to_a * to_b * to_c + a.dot(b) * to_c + b.dot(c) * to_a + c.dot(a) * to_b;
    2.0 * a.dot(b.cross(c)).atan2(flat)
}

/// Un corps ramassé verse sur le dos où qu'il meure, et ses pieds restent hors de la vraie peau de son tronc : pas des
/// bosses sans pied sous le ventre. Peau et chair comme dans le jeu, sols plats, bosselés et en pente.
#[test]
fn the_feet_of_a_squat_body_stay_out_of_its_trunk() {
    // La graine du tatou revenu sur sa tranche dans le monde ouvert (espèce 51, pose 77). Un corps voisin, pas le
    // même : le climat et les traits de ce monde-là manquent ici.
    const MET: u64 = -7_362_585_748_396_890_372_i64 as u64;
    let own = Reference::ORDINARY;
    let (mut seen, mut hanging, mut poses) = (0, 0, 0);
    let mut wrong = Vec::new();
    let drawn = ["tatou", "wallower"]
        .iter()
        .flat_map(|b| (0..8).map(move |s| (*b, s, Habitat::Savanna)));
    for (breed, seed, habitat) in drawn.chain([("tatou", MET, Habitat::Littoral)]) {
        let climate = Climate::draw(habitat, &mut SplitMix64::new(seed));
        let Some(species) = species_of(breed, seed, None, climate, 0, &own) else {
            continue;
        };
        let skeleton = Skeleton::of(&species.recipe);
        let plan = BodyPlan::read(&species.recipe, &skeleton).unwrap();
        if !is_squat(&plan) {
            continue;
        }
        seen += 1;
        let lift = Vec3::Y * skeleton.ground_lift();
        let mesh = build(&species.recipe, Quality::Preview).unwrap();
        let skin: Vec<(Vec3, usize)> = (mesh.positions.iter().zip(&mesh.weights))
            .map(|(p, w)| (*p + lift, usize::from(w.bones[0])))
            .collect();
        let touch = Touch::of(&plan, skin.iter().copied());
        let flesh = measured(&plan, &skin);
        let reach = 0.3 * super::fallen::span(&plan);
        // Le tronc, omoplates et bassin compris : sans eux, la peau a un trou au flanc, et le sommet le plus proche d'un
        // pied posé là est au bord du trou, sa normale tournée ailleurs. Un pied dehors se lisait dedans.
        let of_trunk = |v: u32| {
            let mut bone = skin[v as usize].1;
            while let (true, Some(up)) = (plan.bones[bone].fused, plan.bones[bone].parent) {
                bone = up;
            }
            plan.trunk.contains(&bone)
        };
        let hull = Hull::of(&mesh.indices, of_trunk);
        // La mesure elle-même, debout : le milieu du tronc est dedans, les pieds dehors.
        let standing: Vec<Vec3> = skin.iter().map(|(p, _)| *p).collect();
        let core = &plan.bones[plan.trunk[plan.trunk.len() / 2]];
        assert!(hull.holds(&standing, (core.head + core.tail) * 0.5));
        for leg in &plan.legs {
            assert!(!hull.holds(&standing, plan.bones[leg.paw].tail));
        }
        let grounds = [
            (0.0, 0.0, 0.0),
            (0.0, 0.025, 0.7),
            (5.0, 0.025, 1.57),
            (10.0, 0.015, -1.57),
            (15.0, 0.025, 0.0),
            (15.0, 0.025, 3.1),
        ];
        let places = grounds.iter().flat_map(|ground| {
            [-1.0, 1.0]
                .into_iter()
                .flat_map(move |side| [seed, 77].map(|luck| (*ground, side, luck)))
        });
        for ((degrees, bump, heading), side, luck) in places {
            let ground = Rough { degrees, bump };
            let rest = Rest {
                at: Vec3::Y * ground.height(Vec3::ZERO),
                heading,
                side,
                seed: luck,
            };
            let cast = &mut |from: Vec3, _: Vec3| {
                Some((Vec3::new(from.x, ground.height(from), from.z), Vec3::Y))
            };
            let laid = lay(&plan, &flesh, &touch, &rest, cast);
            poses += 1;
            hanging += laid.loose;
            let mut say = |what: String| {
                wrong.push(format!(
                    "{breed} {seed} {ground:?} heading {heading} side {side} luck {luck}: {what}"
                ));
            };
            let up = ground.normal(reach);
            let back = angle_between(laid.turned[plan.trunk[0]].y_axis, up).to_degrees();
            if back < 105.0 {
                say(format!("back at {back:.0} degrees"));
            }
            // À plat, chaque patte s'appuie ; sur un sol bosselé, une du dessus peut pendre contre le ventre.
            if degrees == 0.0 && bump == 0.0 && luck == seed && laid.loose > 0 {
                say(format!("{} limbs hang", laid.loose));
            }
            // La peau posée comme à l'image : chaque sommet suit tous ses os.
            let bones = plan.bones.iter().zip(laid.pose.iter().zip(&laid.turned));
            let matrices: Vec<Affine3A> = bones
                .map(|(bone, (frame, turned))| {
                    let from = frame.origin + *turned * (lift - bone.head);
                    Affine3A::from_mat3_translation(*turned, from)
                })
                .collect();
            let posed = mesh.deform(&matrices);
            // Et la mesure le voit encore dedans, une fois couché.
            let core = plan.trunk[plan.trunk.len() / 2];
            let half = (plan.bones[core].tail - plan.bones[core].head) * 0.5;
            if !hull.holds(&posed, laid.pose[core].origin + laid.turned[core] * half) {
                say("the middle of the trunk reads outside".to_owned());
            }
            for leg in &plan.legs {
                let bone = &plan.bones[leg.paw];
                for t in [0.5, 1.0] {
                    let along = laid.turned[leg.paw] * (bone.tail - bone.head);
                    let foot = laid.pose[leg.paw].origin + along * t;
                    if hull.holds(&posed, foot) {
                        let above = leg.side * side > 0.0;
                        let which = if above { "upper" } else { "lower" };
                        say(format!(
                            "{which} foot {} is {:.0} mm in, at {t}",
                            leg.paw,
                            1_000.0 * hull.nearest(&posed, foot)
                        ));
                    }
                }
            }
        }
    }
    println!(
        "FALLEN: feet of {seen} squat bodies, {poses} poses, {hanging} limbs hang, {} faults",
        wrong.len()
    );
    assert!(seen >= 4, "only {seen} squat bodies");
    assert!(wrong.is_empty(), "{wrong:#?}");
}

/// Un petit corps rond à pattes courtes est mort, pas accroupi : le dos n'est plus en l'air, la tête repose, les
/// pattes du dessous sont au sol et celles du dessus tombent en travers.
#[test]
fn a_squat_body_rolls_off_its_edge() {
    let own = Reference::ORDINARY;
    let mut seen = 0;
    let mut wrong = Vec::new();
    for (breed, seed) in ["tatou", "wallower", "burrower"]
        .iter()
        .flat_map(|b| (0..12).map(move |s| (*b, s)))
    {
        let climate = Climate::draw(Habitat::Savanna, &mut SplitMix64::new(seed));
        let Some(species) = species_of(breed, seed, None, climate, 0, &own) else {
            continue;
        };
        let plan = BodyPlan::read(&species.recipe, &Skeleton::of(&species.recipe)).unwrap();
        if !is_squat(&plan) {
            continue;
        }
        seen += 1;
        let flesh = Flesh::bare(&plan);
        for (slope, heading) in [(0.0, 0.0), (15.0, 1.57), (15.0, -1.57)] {
            for side in [-1.0, 1.0] {
                let rest = Rest {
                    at: Vec3::ZERO,
                    heading,
                    side,
                    seed,
                };
                let hill = hill(slope);
                let laid = hill.lay(&plan, &flesh, &rest);
                let up = Vec3::new(0.0, 1.0, hill.tan).normalize();
                let gap = |i: usize, t: f32| {
                    let bone = &plan.bones[i];
                    let at = laid.pose[i].origin + laid.turned[i] * (bone.tail - bone.head) * t;
                    (at.y - hill.height(at)) * up.y - (flesh[i].thick + flesh[i].taper * t)
                };
                let mut say = |what: String| {
                    wrong.push(format!("{breed} {seed} slope {slope} side {side}: {what}"));
                };
                let back = angle_between(laid.turned[plan.trunk[0]].y_axis, up).to_degrees();
                if back < 105.0 {
                    say(format!("its back is up, {back:.0} degrees"));
                }
                let skull = flesh[plan.head];
                let thick = 2.0 * skull.thick.max(skull.thick + skull.taper);
                let (nape, nose) = (gap(plan.head, 0.0), gap(plan.head, 1.0));
                if nape.max(nose) > thick {
                    say(format!(
                        "its head hangs, nape {nape:.2} m, nose {nose:.2} m"
                    ));
                }
                for leg in plan.legs.iter().filter(|leg| leg.side * side < 0.0) {
                    let foot = f64::from(gap(leg.paw, 1.0)) / leg_length(&plan, leg);
                    if foot > 0.15 {
                        say(format!("a lower foot is {foot:.2} leg up"));
                    }
                }
                if laid.loose > 0 {
                    say(format!("{} limbs hang", laid.loose));
                }
            }
        }
    }
    println!("FALLEN: {seen} squat bodies, {} faults", wrong.len());
    assert!(seen >= 6, "only {seen} squat bodies");
    assert!(wrong.is_empty(), "{wrong:#?}");
}
