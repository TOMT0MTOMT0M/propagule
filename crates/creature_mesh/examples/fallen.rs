//! Le banc des corps morts, sans fenêtre : chaque corps couché, dessiné par le processeur.
//!
//! `cargo run --release -p creature_mesh --example fallen -- planche <dossier> [pentes] [plans]` :
//! une image PPM par corps, pente et vue. Pentes en degrés, `0,25` par défaut ; plans par leur nom.
//! `… -- table [corps]` : le même calcul sur autant de corps tirés, chiffré, sans image.

use creature_core::{Capabilities, Recipe, SplitMix64};
use creature_mesh::glam::{Mat3, Vec2, Vec3};
use creature_mesh::rig::{
    lay, Ability, Bed, BodyPlan, Capsule, Carcass, Flesh, Frame, Glance, Motion, Rest, Rig, Touch,
};
use creature_mesh::species::{draw, species_of, Climate, Habitat, Reference, Species};
use creature_mesh::{build, dress, families, samples, veil, Dressed, Pattern, Quality, Skeleton};
use std::error::Error;
use std::f64::consts::PI;
use std::path::Path;
use std::sync::Arc;
use std::time::Instant;

mod cloth;

use cloth::Wings;

const PLANS: [&str; 12] = [
    "runner",
    "biped",
    "winged",
    "spider",
    "scolopendra",
    "tortoise",
    "massive",
    "sprawled",
    "scarab",
    "long",
    "wader",
    "hopper",
];

fn main() -> Result<(), Box<dyn Error>> {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let args: Vec<&str> = args.iter().map(String::as_str).collect();
    match args[..] {
        ["planche", folder, ref rest @ ..] => {
            let slopes = rest.first().unwrap_or(&"0,25");
            let slopes: Result<Vec<f32>, _> = slopes.split(',').map(str::parse).collect();
            let plans: Vec<&str> = rest
                .get(1)
                .map_or(PLANS.to_vec(), |p| p.split(',').collect());
            sheet(Path::new(folder), &slopes?, &plans)
        }
        ["chute", folder, ref rest @ ..] => {
            let slope = rest.first().map_or(Ok(0.0), |s| s.parse())?;
            let plans = rest.get(1).unwrap_or(&"runner,biped,winged,tortoise,player");
            for name in plans.split(',') {
                film(Path::new(folder), slope, name)?;
            }
            Ok(())
        }
        ["table", ref rest @ ..] => {
            table(rest.first().map_or(Ok(100), |n| n.parse())?);
            Ok(())
        }
        _ => Err("fallen planche <dossier> [pentes] [plans] | chute <dossier> [pente] [plans] | table [corps]".into()),
    }
}

/// Fermés au tirage des espèces (décision 202), mais ils meurent aussi : on les demande par leur nom.
const SHELLED: [&str; 5] = ["spider", "scolopendra", "scorpion", "mantis", "scarab"];

fn own() -> Reference {
    Reference::of(&families::fan_wing().expect("fixed plan"))
}

fn worlds() -> impl Iterator<Item = Species> {
    let own = own();
    (1..).flat_map(move |seed| draw(seed, 20, &own))
}

/// Des corps d'un même bâti.
fn named(breed: &str) -> impl Iterator<Item = Species> + '_ {
    let own = own();
    (1..60).filter_map(move |seed| {
        let climate = Climate::draw(Habitat::Savanna, &mut SplitMix64::new(seed));
        species_of(breed, seed, None, climate, 0, &own)
    })
}

fn slope_ground(degrees: f32) -> impl FnMut(Vec3, Vec3) -> Option<(Vec3, Vec3)> {
    let tan = degrees.to_radians().tan();
    move |from, _| {
        let normal = Vec3::new(0.0, 1.0, tan).normalize();
        Some((Vec3::new(from.x, -tan * from.z, from.z), normal))
    }
}

fn table(count: usize) {
    println!("plan breed pattes hanche ecart masse lit | pente cap : sans appui, defaut mm, ms");
    let (mut poses, mut refused) = (0, 0);
    let shelled = SHELLED
        .iter()
        .flat_map(|breed| named(breed).take(count / 20));
    for species in worlds().take(count).chain(shelled) {
        let Ok(plan) = BodyPlan::read(&species.recipe, &Skeleton::of(&species.recipe)) else {
            continue;
        };
        let [splay, bulk] = Bed::measures(&plan);
        let flesh = Flesh::bare(&plan);
        print!(
            "{:<9} {:<10} {:>2} {:.2} {splay:.2} {bulk:.2} {:?} |",
            species.stature.name(),
            species.breed,
            plan.legs.len(),
            plan.hip_height,
            Bed::of(&plan)
        );
        for (slope, heading, side) in [
            (0.0, 0.0, 1.0),
            (15.0, 1.57, 1.0),
            (15.0, 1.57, -1.0),
            (35.0, 0.0, 1.0),
            (35.0, PI, 1.0),
            (35.0, 1.57, 1.0),
        ] {
            let rest = Rest {
                at: Vec3::ZERO,
                heading,
                side,
                seed: species.seed,
            };
            let start = Instant::now();
            let laid = lay(
                &plan,
                &flesh,
                &Touch::default(),
                &rest,
                &mut slope_ground(slope),
            );
            let ms = start.elapsed().as_secs_f64() * 1_000.0;
            print!(" {}:{:.0}:{ms:.0}", laid.loose, laid.fault * 1_000.0);
            poses += 1;
            refused += usize::from(laid.loose > 0 || laid.fault > 0.02);
        }
        println!();
    }
    println!("FALLEN: {refused} poses refusees sur {poses}");
}

/// Un corps à coucher, et ses couleurs de dos et de ventre.
struct Subject {
    recipe: Recipe,
    seed: u64,
    breed: String,
    tint: [[u8; 3]; 2],
}

fn subject(name: &str) -> Option<Subject> {
    if name == "player" {
        return Some(Subject {
            recipe: families::fan_wing().ok()?,
            seed: 7,
            breed: "player".to_owned(),
            tint: [[120, 104, 84], [186, 172, 148]],
        });
    }
    // `corps0` à `corps6` : ceux de `CreatureBody.sample`, avec la graine de `carcass_proof.gd`.
    if let Some(number) = name.strip_prefix("corps") {
        let all = samples::all()
            .ok()?
            .into_iter()
            .chain(families::all().ok()?);
        return Some(Subject {
            recipe: all.into_iter().nth(number.parse().ok()?)?,
            seed: -5_123_456_789_i64 as u64,
            breed: name.to_owned(),
            tint: [[96, 108, 130], [196, 180, 150]],
        });
    }
    let found = if SHELLED.contains(&name) {
        named(name).next()
    } else {
        let mut all = worlds().take(400);
        all.find(|s| s.stature.name() == name || s.breed == name)
    }?;
    Some(Subject {
        seed: found.seed,
        breed: found.breed.to_string(),
        tint: [found.hide.base, found.belly],
        recipe: found.recipe,
    })
}

/// Le corps marche une seconde et demie, tombe, et finit une demi-longueur plus loin : une image tous les
/// vingtièmes de seconde, caméra fixe.
fn film(folder: &Path, slope: f32, name: &str) -> Result<(), Box<dyn Error>> {
    std::fs::create_dir_all(folder)?;
    let Some(Subject {
        recipe, seed, tint, ..
    }) = subject(name)
    else {
        println!("{name}: no such body");
        return Ok(());
    };
    let skin = dress(build(&recipe, Quality::Baked)?, &PATTERN);
    let plan = Arc::new(plan_of(&recipe, &skin)?);
    let flesh = measured(&plan, &skin);
    let touch = touch_of(&plan, &skin);
    let mut wings = wings_of(&recipe, &plan, &skin, &flesh);
    let height = |p: Vec3| -slope.to_radians().tan() * p.z;
    let able = Ability::of(&Capabilities::of(&recipe));
    let mut rig = Rig::new(Arc::clone(&plan), able, flesh.clone())?;
    let heading = std::f64::consts::FRAC_PI_2;
    let tan = slope.to_radians().tan();
    let mut motion = Motion {
        heading,
        speed: 1.2 * plan.hip_height.sqrt(),
        breath: 1.0,
        ..Motion::default()
    };
    let whim = &mut || Glance {
        pause: 0.4,
        to: [0.0, 0.0],
    };
    rig.reset(&motion, &mut slope_ground(slope));
    for _ in 0..90 {
        motion.position[0] += (motion.speed / 60.0) as f32;
        motion.floor_height = f64::from(-tan * motion.position[1]);
        rig.advance(&motion, 1.0 / 60.0, None, &mut slope_ground(slope), whim);
        wings.step(&plan, rig.pose(), &rig.wings().folds, height);
    }
    let long = (plan.hip_height * 0.5) as f32;
    let at = Vec3::new(
        motion.position[0] + long,
        -tan * motion.position[1],
        motion.position[1],
    );
    let rest = Rest {
        at,
        heading,
        side: 1.0,
        seed,
    };
    let pace = Vec2::new(motion.speed as f32, 0.0);
    let ground = &mut slope_ground(slope);
    let mut dead = Carcass::lying(Arc::clone(&plan), flesh, &touch, rest, ground).fall(
        rig.pose(),
        &rig.wings().folds,
        pace,
        ground,
    );
    let (mut frames, mut fastest) = (0, 0.0_f32);
    let mut lens = None;
    let mut before = dead.pose().to_vec();
    loop {
        if frames % 3 == 0 || dead.is_settled() {
            let mut scene = Scene::of(&recipe, tint, &plan, &skin, dead.pose(), &wings, slope);
            let low = Vec3::new(0.5 * long, -0.35 * plan.hip_height as f32, 0.0);
            let (middle, size) = *lens.get_or_insert((scene.middle + low, scene.size * 1.35));
            (scene.middle, scene.size) = (middle, size);
            scene.shoot(
                &folder.join(format!("{name}-{:03}.ppm", frames / 3)),
                0.55,
                0.42,
            )?;
        }
        if dead.is_settled() {
            break;
        }
        dead.advance(1.0 / 60.0, ground);
        wings.step(&plan, dead.pose(), dead.folds(), height);
        let moved = before
            .iter()
            .zip(dead.pose())
            .map(|(a, b)| a.origin.distance(b.origin));
        fastest = fastest.max(moved.fold(0.0, f32::max) * 60.0);
        before.clear();
        before.extend_from_slice(dead.pose());
        frames += 1;
    }
    println!(
        "{name}: chute de {:.2} s, os le plus rapide {fastest:.1} m/s, hanches a {:.2} m, corps couche {:.2?}",
        f64::from(frames) / 60.0,
        plan.hip_height,
        dead.frame()
    );
    Ok(())
}

const PATTERN: Pattern = Pattern {
    feed: 0.037,
    kill: 0.0605,
    axis: 1.0,
    steps: 200,
    seed: 1,
};

/// Le plan, mât d'yeux compris, comme `BodyCarcass.setup`.
fn plan_of(recipe: &Recipe, skin: &Dressed) -> Result<BodyPlan, Box<dyn Error>> {
    let mut plan = BodyPlan::read(recipe, &skin.mesh.skeleton)?;
    let eyes: Vec<usize> = skin.eyes.iter().map(|eye| eye.bone).collect();
    plan.find_mast(&eyes);
    Ok(plan)
}

fn wings_of(recipe: &Recipe, plan: &BodyPlan, skin: &Dressed, flesh: &[Capsule]) -> Wings {
    let skeleton = &skin.mesh.skeleton;
    let lift = Vec3::Y * skeleton.ground_lift();
    Wings::new(&veil::sheet(recipe, skeleton), plan, flesh, lift)
}

fn touch_of(plan: &BodyPlan, skin: &Dressed) -> Touch {
    let lift = Vec3::Y * skin.mesh.skeleton.ground_lift();
    let points = skin.mesh.positions.iter().zip(&skin.mesh.weights);
    Touch::of(
        plan,
        points.map(|(p, w)| (*p + lift, usize::from(w.bones[0]))),
    )
}

fn sheet(folder: &Path, slopes: &[f32], plans: &[&str]) -> Result<(), Box<dyn Error>> {
    std::fs::create_dir_all(folder)?;
    for name in plans {
        let Some(Subject {
            recipe,
            seed,
            breed,
            tint,
        }) = subject(name)
        else {
            println!("{name}: no such body");
            continue;
        };
        let skin = dress(build(&recipe, Quality::Baked)?, &PATTERN);
        let plan = Arc::new(plan_of(&recipe, &skin)?);
        let flesh = measured(&plan, &skin);
        let touch = touch_of(&plan, &skin);
        for &slope in slopes {
            // De travers à la pente, le flanc droit vers l'aval.
            let rest = Rest {
                at: Vec3::ZERO,
                heading: std::f64::consts::FRAC_PI_2,
                side: 1.0,
                seed,
            };
            let ground = &mut slope_ground(slope);
            let dead = Carcass::lying(Arc::clone(&plan), flesh.clone(), &touch, rest, ground);
            let laid = dead.laid();
            println!(
                "{name}-{slope}: {} {:?}, sans appui {}, defaut {:.1} mm, corps couche {:.2?}, hanches {:.2} m",
                breed,
                laid.bed,
                laid.loose,
                laid.fault * 1_000.0,
                dead.frame(),
                plan.hip_height
            );
            // Deux secondes, comme `DRAPE` de `carcass.gd`.
            let height = |p: Vec3| -slope.to_radians().tan() * p.z;
            let mut wings = wings_of(&recipe, &plan, &skin, &flesh);
            for _ in 0..120 {
                wings.step(&plan, dead.pose(), dead.folds(), height);
            }
            if !plan.wings.is_empty() {
                println!(
                    "  toile la plus haute a {:.2} m du sol",
                    wings.highest(height)
                );
            }
            let scene = Scene::of(&recipe, tint, &plan, &skin, dead.pose(), &wings, slope);
            for (view, turn, high) in [
                ("profil", 0.15, 0.42),
                ("trois-quarts", 0.95, 0.70),
                ("ras", 1.45, 0.10),
            ] {
                let path = folder.join(format!("{name}-{slope}-{view}.ppm"));
                scene.shoot(&path, turn, high)?;
            }
        }
    }
    Ok(())
}

/// Les capsules que le jeu mesure sur la peau (`flesh.gd`).
fn measured(plan: &BodyPlan, skin: &Dressed) -> Vec<Capsule> {
    let lift = Vec3::Y * skin.mesh.skeleton.ground_lift();
    let mut spans = vec![[Vec::new(), Vec::new()]; plan.bones.len()];
    for (p, w) in skin
        .mesh
        .positions
        .iter()
        .zip(&skin.mesh.weights)
        .step_by(3)
    {
        let i = usize::from(w.bones[0]);
        let (bone, p) = (&plan.bones[i], *p + lift);
        let way = bone.tail - bone.head;
        let t = (p - bone.head).dot(way) / way.length_squared();
        if (-0.1..=1.1).contains(&t) {
            let gap = p.distance(bone.head + way * t.clamp(0.0, 1.0));
            spans[i][usize::from(t >= 0.5)].push(gap);
        }
    }
    let ends = plan.bones.iter().zip(&mut spans).map(|(bone, spans)| {
        let bare = [bone.radius_head as f32, bone.radius_tail as f32];
        let mut ends = bare;
        for (end, span) in ends.iter_mut().zip(spans) {
            if span.len() > 8 {
                span.sort_by(f32::total_cmp);
                *end = end.max(span[(span.len() as f32 * 0.93) as usize]);
            }
        }
        Capsule {
            thick: ends[0],
            taper: ends[1] - ends[0],
        }
    });
    ends.collect()
}

struct Corner {
    at: Vec3,
    normal: Vec3,
    color: Vec3,
}

struct Scene {
    corners: Vec<Corner>,
    faces: Vec<[usize; 3]>,
    middle: Vec3,
    size: f32,
    tan: f32,
}

const SUN: Vec3 = Vec3::new(-0.50, 0.80, -0.35);
const SIZE: [usize; 2] = [760, 440];
const SHADE: usize = 1_400;

impl Scene {
    fn of(
        recipe: &Recipe,
        tint: [[u8; 3]; 2],
        plan: &BodyPlan,
        skin: &Dressed,
        pose: &[Frame],
        wings: &Wings,
        slope: f32,
    ) -> Self {
        let lift = Vec3::Y * skin.mesh.skeleton.ground_lift();
        let bones = plan.bones.iter().zip(pose);
        let turned: Vec<Mat3> = bones
            .map(|(bone, frame)| frame.basis * bone.rest.basis.transpose())
            .collect();
        let carry = |p: Vec3, n: Vec3, bones: &[u16; 4], weights: &[f32; 4]| {
            let (mut at, mut normal) = (Vec3::ZERO, Vec3::ZERO);
            for (b, w) in bones.iter().zip(weights) {
                let b = usize::from(*b);
                let place = turned[b] * (p + lift - plan.bones[b].head);
                at += (pose[b].origin + place) * *w;
                normal += turned[b] * n * *w;
            }
            (at, normal.normalize_or_zero())
        };
        let tone = |c: [u8; 3]| Vec3::from(c.map(|v| f32::from(v) / 255.0));
        let (back, belly) = (tone(tint[0]), tone(tint[1]));
        let mut corners = Vec::new();
        let mesh = &skin.mesh;
        for (k, p) in mesh.positions.iter().enumerate() {
            let w = &mesh.weights[k];
            let (at, normal) = carry(*p, mesh.normals[k], &w.bones, &w.weights);
            let mut color = belly.lerp(back, skin.coat[k].dorsal) * 0.75 + Vec3::splat(0.12);
            // Sans yeux, on ne lit pas où est la tête.
            if skin
                .eyes
                .iter()
                .any(|e| e.center.distance(*p) < 1.15 * e.radius)
            {
                color = Vec3::splat(0.02);
            }
            corners.push(Corner { at, normal, color });
        }
        let mut faces: Vec<[usize; 3]> = Vec::new();
        faces.extend(
            mesh.indices
                .as_chunks::<3>()
                .0
                .iter()
                .map(|t| t.map(|i| i as usize)),
        );
        for eye in &skin.eyes {
            ball(&mut corners, &mut faces, |v| {
                let one = [1.0, 0.0, 0.0, 0.0];
                carry(eye.center + v * eye.radius, v, &[eye.bone as u16; 4], &one)
            });
        }
        let sheet = veil::sheet(recipe, &mesh.skeleton);
        let first = corners.len();
        for (k, p) in sheet.positions.iter().enumerate() {
            let w = &sheet.weights[k];
            let (at, normal) = carry(*p, sheet.normals[k], &w.bones, &w.weights);
            corners.push(Corner {
                at,
                normal,
                color: belly * 0.8,
            });
        }
        // Nageoires et palmures suivent leurs os ; les ailes, l'étoffe.
        let fins = sheet.indices.as_chunks::<3>().0.iter();
        let fins = fins.filter(|t| cloth::is_fin(&sheet, t));
        faces.extend(fins.map(|t| t.map(|i| i as usize + first)));
        let mut worn = Vec::new();
        for panel in wings.panels() {
            let start = corners.len();
            for face in cloth::faces(start) {
                faces.push(face);
                worn.push(face);
            }
            corners.extend(panel.into_iter().map(|at| Corner {
                at,
                normal: Vec3::ZERO,
                color: belly * 0.8,
            }));
        }
        for [a, b, c] in worn {
            let normal = (corners[b].at - corners[a].at).cross(corners[c].at - corners[a].at);
            for i in [a, b, c] {
                corners[i].normal += normal;
            }
        }
        let (mut low, mut high) = (Vec3::INFINITY, Vec3::NEG_INFINITY);
        for corner in &corners {
            (low, high) = (low.min(corner.at), high.max(corner.at));
        }
        Self {
            corners,
            faces,
            middle: (low + high) * 0.5,
            size: (high - low).length(),
            tan: slope.to_radians().tan(),
        }
    }

    fn floor(&self, p: Vec3) -> f32 {
        -self.tan * p.z
    }

    /// La caméra tourne autour du corps ; le relief est un plan, un trait tous les 25 cm.
    fn shoot(&self, path: &Path, turn: f32, high: f32) -> std::io::Result<()> {
        let [wide, tall] = SIZE;
        // Le corps regarde +X ; on le voit depuis l'amont, du côté du ventre.
        let normal = Vec3::new(0.0, 1.0, self.tan).normalize();
        let climb = Vec3::X.cross(normal);
        let away = (Vec3::X * turn.sin() - climb * turn.cos() + normal * high).normalize();
        let eye = self.middle + away * self.size * 2.4;
        let ahead = -away;
        let right = ahead.cross(Vec3::Y).normalize();
        let up = right.cross(ahead);
        let zoom = 2.5 * wide as f32;
        let view = |p: Vec3| {
            let off = p - eye;
            let deep = off.dot(ahead).max(0.01);
            let x = off.dot(right) / deep * zoom + 0.5 * wide as f32;
            let y = -off.dot(up) / deep * zoom + 0.5 * tall as f32;
            (Vec2::new(x, y), deep)
        };
        let sun = SUN.normalize();
        let across = sun.cross(Vec3::X).normalize();
        let light = Mat3::from_cols(across.cross(sun), across, sun);
        let grain = SHADE as f32 / (1.6 * self.size);
        let cast = |p: Vec3| {
            let q = light.transpose() * (p - self.middle);
            (Vec2::new(q.x, q.y) * grain + 0.5 * SHADE as f32, -q.z)
        };
        let mut shade = vec![f32::INFINITY; SHADE * SHADE];
        let bias = 0.006 * self.size;
        for face in &self.faces {
            let points = face.map(|i| cast(self.corners[i].at));
            raster(points, [SHADE, SHADE], |k, _, deep| {
                shade[k] = shade[k].min(deep)
            });
        }
        let lit = |p: Vec3| {
            let (q, deep) = cast(p);
            let mut sum = 0.0;
            for (dx, dy) in [(0, 0), (2, 0), (-2, 0), (0, 2), (0, -2)] {
                let (x, y) = (q.x as i32 + dx, q.y as i32 + dy);
                let inside = (0..SHADE as i32).contains(&x) && (0..SHADE as i32).contains(&y);
                let far = !inside || shade[y as usize * SHADE + x as usize] > deep - bias;
                sum += if far { 0.2 } else { 0.0 };
            }
            sum
        };
        let mut depth = vec![f32::INFINITY; wide * tall];
        let mut image = vec![Vec3::new(0.62, 0.68, 0.74); wide * tall];
        for y in 0..tall {
            for x in 0..wide {
                let ray = ahead + right * ((x as f32 + 0.5 - 0.5 * wide as f32) / zoom)
                    - up * ((y as f32 + 0.5 - 0.5 * tall as f32) / zoom);
                let fall = -ray.dot(normal);
                if fall <= 1e-4 {
                    continue;
                }
                let t = eye.dot(normal) / fall;
                if !(0.0..60.0 * self.size).contains(&t) {
                    continue;
                }
                let p = eye + ray * t;
                let line = |v: f32| (v * 4.0 - (v * 4.0).round()).abs() < 0.02 + 0.004 * t;
                let mut color = Vec3::new(0.50, 0.47, 0.41);
                if line(p.x) || line(p.z / normal.y) {
                    color *= 0.86;
                }
                image[y * wide + x] = shaded(color, normal, sun, lit(p + normal * bias));
                depth[y * wide + x] = t * ray.dot(ahead);
            }
        }
        for face in &self.faces {
            let of = face.map(|i| &self.corners[i]);
            let points = of.each_ref().map(|c| view(c.at));
            raster(points, SIZE, |k, share, deep| {
                if deep >= depth[k] {
                    return;
                }
                depth[k] = deep;
                let mix = |f: fn(&Corner) -> Vec3| {
                    f(of[0]) * share[0] + f(of[1]) * share[1] + f(of[2]) * share[2]
                };
                let mut n = mix(|c| c.normal).normalize_or_zero();
                let p = mix(|c| c.at);
                if n.dot(eye - p) < 0.0 {
                    n = -n;
                }
                // Ce qui passe sous le sol se verrait : le sol est déjà dessiné devant.
                let sky = ((p.y - self.floor(p)) / (0.10 * self.size)).clamp(0.35, 1.0);
                image[k] = shaded(mix(|c| c.color), n, sun, lit(p + n * bias)) * (0.6 + 0.4 * sky);
            });
        }
        let mut bytes = format!("P6 {wide} {tall} 255\n").into_bytes();
        for c in image {
            bytes.extend(
                c.to_array()
                    .map(|v| (v.clamp(0.0, 1.0).powf(0.80) * 255.0) as u8),
            );
        }
        std::fs::write(path, bytes)
    }
}

fn shaded(color: Vec3, normal: Vec3, sun: Vec3, lit: f32) -> Vec3 {
    let warm = Vec3::new(1.0, 0.95, 0.86) * (normal.dot(sun).max(0.0) * lit * 1.35);
    let sky = Vec3::new(0.80, 0.90, 1.0) * (0.42 + 0.18 * normal.y);
    color * (warm + sky)
}

fn ball(
    corners: &mut Vec<Corner>,
    faces: &mut Vec<[usize; 3]>,
    place: impl Fn(Vec3) -> (Vec3, Vec3),
) {
    const N: usize = 10;
    let first = corners.len();
    for i in 0..=N {
        for k in 0..=N {
            let (a, b) = (i as f32 / N as f32, k as f32 / N as f32);
            let (a, b) = (a * std::f32::consts::PI, b * std::f32::consts::TAU);
            let (at, normal) = place(Vec3::new(a.sin() * b.cos(), a.cos(), a.sin() * b.sin()));
            let color = Vec3::splat(0.03);
            corners.push(Corner { at, normal, color });
        }
    }
    for i in 0..N {
        for k in 0..N {
            let at = first + i * (N + 1) + k;
            faces.push([at, at + 1, at + N + 1]);
            faces.push([at + 1, at + N + 2, at + N + 1]);
        }
    }
}

/// Chaque point couvert par ce triangle : rang, parts des coins, profondeur.
fn raster(points: [(Vec2, f32); 3], size: [usize; 2], mut touch: impl FnMut(usize, [f32; 3], f32)) {
    let [(a, da), (b, db), (c, dc)] = points;
    let area = (b - a).perp_dot(c - a);
    if area.abs() < 1e-9 {
        return;
    }
    let (low, high) = (a.min(b).min(c), a.max(b).max(c));
    let from = |v: f32, most: usize| (v.floor().max(0.0) as usize).min(most);
    for y in from(low.y, size[1])..from(high.y + 1.0, size[1]) {
        for x in from(low.x, size[0])..from(high.x + 1.0, size[0]) {
            let p = Vec2::new(x as f32 + 0.5, y as f32 + 0.5);
            let u = (c - b).perp_dot(p - b) / area;
            let v = (a - c).perp_dot(p - c) / area;
            let w = 1.0 - u - v;
            if u >= 0.0 && v >= 0.0 && w >= 0.0 {
                touch(y * size[0] + x, [u, v, w], u * da + v * db + w * dc);
            }
        }
    }
}
