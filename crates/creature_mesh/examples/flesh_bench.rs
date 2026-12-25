//! Le banc de la chair : des corps en OBJ, au repos et en marche, et leurs os en JSON.
//!
//! `cargo run --release -p creature_mesh --example flesh_bench -- <dossier> [corps...]`
//! `cargo run --release -p creature_mesh --example flesh_bench -- <dossier> tetes`
//! `cargo run --release -p creature_mesh --example flesh_bench -- <dossier> galop <monde>...`
//!
//! Par corps : `<nom>.obj` (repos), `<nom>-walk-0..5.obj` (un cycle de pas) et `<nom>.json` (os,
//! masse). Les corps : `runner`, `heavy`, `stalker`, `digger`, puis les quatre corps de départ du joueur.

use creature_core::{Body, Capabilities, Recipe, SegmentKind};
use creature_mesh::glam::{Affine3A, Mat3A, Vec3};
use creature_mesh::rig::{Ability, BodyPlan, Flesh, Glance, Motion, Rig};
use creature_mesh::species::{draw, Reference};
use creature_mesh::{
    build, build_with_head, dress, families, mammals, CreatureMesh, Dressed, HeadKind, Pattern,
    Quality, Skeleton,
};
use std::error::Error;
use std::f32::consts::{PI, TAU};
use std::fmt::Write;
use std::path::Path;
use std::sync::Arc;

const STEP: f64 = 1.0 / 60.0;
const POSES: usize = 6;
/// Temps laissé à la marche pour s'établir, en images.
const WARM_UP: usize = 240;

/// Sans motif : seule la forme compte ici.
const QUIET: Pattern = Pattern {
    feed: 0.03,
    kill: 0.06,
    axis: 1.0,
    steps: 1,
    seed: 1,
};

const HEADS: [(&str, HeadKind); 5] = [
    ("grazer", HeadKind::Grazer),
    ("carnivore", HeadKind::Carnivore),
    ("rodent", HeadKind::Rodent),
    ("insectivore", HeadKind::Insectivore),
    ("omnivore", HeadKind::Omnivore),
];

fn main() -> Result<(), Box<dyn Error>> {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let [folder, wanted @ ..] = args.as_slice() else {
        return Err("usage: flesh_bench <folder> [body...]".into());
    };
    let folder = Path::new(folder);
    std::fs::create_dir_all(folder)?;
    let bodies = [
        ("runner", mammals::runner()?, Some(HeadKind::Grazer)),
        ("heavy", mammals::heavy()?, Some(HeadKind::Grazer)),
        ("stalker", mammals::stalker()?, Some(HeadKind::Carnivore)),
        ("digger", mammals::digger()?, Some(HeadKind::Omnivore)),
        ("fan_wing", families::fan_wing()?, None),
        ("slab", families::slab()?, None),
        ("stilts", families::stilts()?, None),
        ("beads", families::beads()?, None),
    ];
    if wanted.first().is_some_and(|w| w == "tetes") {
        // Les cinq têtes sur un même cou, avec leurs yeux : la recette n'en demande encore que deux.
        for (name, kind) in HEADS {
            let mesh = build_with_head(&mammals::bust()?, kind, Quality::Baked)?;
            write_head(folder, name, mesh)?;
        }
        return Ok(());
    }
    if wanted.first().is_some_and(|w| w == "galop") {
        // Les bipèdes de la faune de ces mondes, à leur pointe : là où deux pieds voisins au repos
        // s'écartent le plus.
        for world in &wanted[1..] {
            for beast in draw(world.parse()?, 20, &Reference::of(&families::fan_wing()?)) {
                let recipe = &beast.recipe;
                let mesh = build(recipe, Quality::Baked)?;
                if feet(&mesh.skeleton) != 2 {
                    continue;
                }
                let name = format!("biped-{world}-{}", beast.number);
                let top = Capabilities::of(recipe).ground.sprint_mm_s as f64 / 1000.0;
                for (k, pose) in walk(recipe, &mesh.skeleton, Some(top))?.iter().enumerate() {
                    write_obj(&folder.join(format!("{name}-walk-{k}.obj")), &mesh, pose)?;
                }
                println!("{name}: {} kg, {top} m/s", Body::of(recipe).mass_g / 1000);
            }
        }
        return Ok(());
    }
    for (name, recipe, kind) in &bodies {
        if !wanted.is_empty() && !wanted.iter().any(|w| w == name) {
            continue;
        }
        let mesh = match kind {
            Some(kind) => build_with_head(recipe, *kind, Quality::Baked)?,
            None => build(recipe, Quality::Baked)?,
        };
        let still = vec![Affine3A::IDENTITY; mesh.skeleton.bones.len()];
        write_obj(&folder.join(format!("{name}.obj")), &mesh, &still)?;
        write_bones(&folder.join(format!("{name}.json")), recipe, &mesh.skeleton)?;
        let poses = walk(recipe, &mesh.skeleton, None)?;
        for (k, pose) in poses.iter().enumerate() {
            write_obj(&folder.join(format!("{name}-walk-{k}.obj")), &mesh, pose)?;
        }
        println!(
            "{name}: {} kg, {} triangles",
            Body::of(recipe).mass_g / 1000,
            mesh.triangle_count()
        );
    }
    Ok(())
}

/// Le maillage habillé, ses globes en plus : Godot les pose à part.
fn with_eyes(dressed: &Dressed) -> CreatureMesh {
    let mut mesh = dressed.mesh.clone();
    for eye in &dressed.eyes {
        let base = mesh.positions.len() as u32;
        let (rows, turns) = (12u32, 20u32);
        for i in 0..=rows {
            for k in 0..turns {
                let (high, wide) = (PI * i as f32 / rows as f32).sin_cos();
                let (sin, cos) = (TAU * k as f32 / turns as f32).sin_cos();
                let way = Vec3::new(high * cos, wide, high * sin);
                mesh.positions.push(eye.center + way * eye.radius);
                mesh.weights.push(mesh.weights[0]);
            }
        }
        for i in 0..rows {
            for k in 0..turns {
                let at = |i: u32, k: u32| base + i * turns + k % turns;
                let [a, b, c, d] = [at(i, k), at(i, k + 1), at(i + 1, k), at(i + 1, k + 1)];
                mesh.indices.extend([a, b, c, b, d, c]);
            }
        }
    }
    mesh
}

fn write_head(folder: &Path, name: &str, mesh: CreatureMesh) -> Result<(), Box<dyn Error>> {
    let still = vec![Affine3A::IDENTITY; mesh.skeleton.bones.len()];
    write_obj(&folder.join(format!("head-{name}.obj")), &mesh, &still)?;
    let dressed = dress(mesh, &QUIET);
    write_obj(
        &folder.join(format!("face-{name}.obj")),
        &with_eyes(&dressed),
        &still,
    )?;
    for eye in &dressed.eyes {
        println!("{name}: eye {:?} radius {}", eye.center, eye.radius);
    }
    println!(
        "{name}: mouth {:?} nostril {:?}",
        dressed.mouth, dressed.nostril
    );
    Ok(())
}

fn write_bones(path: &Path, recipe: &Recipe, skeleton: &Skeleton) -> Result<(), Box<dyn Error>> {
    let mut out = format!(
        "{{\"mass_kg\": {:.1}, \"lift\": {}, \"bones\": [",
        Body::of(recipe).mass_g as f64 / 1000.0,
        skeleton.ground_lift()
    );
    for (i, b) in skeleton.bones.iter().enumerate() {
        let comma = if i == 0 { "" } else { "," };
        write!(
            out,
            "{comma}\n{{\"head\": {:?}, \"tail\": {:?}, \"r\": [{}, {}], \"limb\": {}, \"side\": \"{:?}\"}}",
            b.head.to_array(),
            b.tail.to_array(),
            b.radius_head,
            b.radius_tail,
            b.kind == creature_core::SegmentKind::Limb,
            b.side
        )?;
    }
    out.push_str("]}\n");
    Ok(std::fs::write(path, out)?)
}

/// Combien d'os de patte finissent au sol.
fn feet(skeleton: &Skeleton) -> usize {
    let low = -skeleton.ground_lift();
    let limbs = skeleton
        .bones
        .iter()
        .filter(|b| b.kind == SegmentKind::Limb);
    limbs
        .filter(|b| b.tail.y - b.radius_tail < 0.97 * low)
        .count()
}

/// Matrices de peau de six instants d'un cycle, le corps ramené à l'origine. Sans vitesse donnée,
/// un pas tranquille.
fn walk(
    recipe: &Recipe,
    skeleton: &Skeleton,
    speed: Option<f64>,
) -> Result<Vec<Vec<Affine3A>>, Box<dyn Error>> {
    let plan = Arc::new(BodyPlan::read(recipe, skeleton)?);
    let able = Capabilities::of(recipe);
    let capsules = Flesh::bare(&plan);
    let mut rig = Rig::new(Arc::clone(&plan), Ability::of(&able), capsules)?;
    let flat = &mut |from: Vec3, _: Vec3| Some((Vec3::new(from.x, 0.0, from.z), Vec3::Y));
    let whim = &mut || Glance {
        pause: 9.0,
        to: [0.0, 0.0],
    };
    let mut motion = Motion {
        breath: 1.0,
        ..Motion::default()
    };
    // Le même pas à toutes les tailles (nombre de Froude).
    motion.speed = speed.unwrap_or_else(|| rig.gait().speed_at(0.12));
    rig.reset(&motion, flat);
    let mut cycle = 1.0;
    let mut poses = Vec::new();
    let mut image = 0;
    while poses.len() < POSES {
        motion.position[1] += (motion.speed * STEP) as f32;
        rig.advance(&motion, STEP, None, flat, whim);
        if image == WARM_UP {
            cycle = (1.0 / rig.gait().frequency.max(0.05)).min(6.0);
        }
        let due = WARM_UP + (poses.len() as f64 * cycle / POSES as f64 / STEP) as usize;
        if image >= WARM_UP && image >= due {
            let back = Vec3::new(0.0, 0.0, -motion.position[1]);
            let frames = rig.pose().iter().zip(&skeleton.bones);
            poses.push(
                frames
                    .map(|(frame, bone)| {
                        let posed = Affine3A {
                            matrix3: Mat3A::from(frame.basis),
                            translation: (frame.origin + back).into(),
                        };
                        posed * bone.rest_global.inverse()
                    })
                    .collect(),
            );
        }
        image += 1;
    }
    Ok(poses)
}

fn write_obj(path: &Path, mesh: &CreatureMesh, pose: &[Affine3A]) -> Result<(), Box<dyn Error>> {
    let mut obj = String::new();
    for p in mesh.deform(pose) {
        writeln!(obj, "v {} {} {}", p.x, p.y, p.z)?;
    }
    for t in mesh.indices.as_chunks::<3>().0 {
        let [a, b, c] = t.map(|i| i + 1);
        writeln!(obj, "f {a} {b} {c}")?;
    }
    Ok(std::fs::write(path, obj)?)
}
