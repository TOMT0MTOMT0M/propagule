//! Le banc de la chair : des corps en OBJ, au repos et en marche, et leurs os en JSON.
//!
//! `cargo run --release -p creature_mesh --example flesh_bench -- <dossier> [corps...]`
//!
//! Par corps : `<nom>.obj` (repos), `<nom>-walk-0..5.obj` (un cycle de pas) et `<nom>.json` (os,
//! masse). Les corps : `runner`, `heavy`, puis les quatre corps de départ du joueur.

use creature_core::{Body, Capabilities, Recipe};
use creature_mesh::glam::{Affine3A, Mat3A, Vec3};
use creature_mesh::rig::{Ability, BodyPlan, Flesh, Glance, Motion, Rig};
use creature_mesh::{build, families, mammals, CreatureMesh, Quality, Skeleton};
use std::error::Error;
use std::fmt::Write;
use std::path::Path;
use std::sync::Arc;

const STEP: f64 = 1.0 / 60.0;
const POSES: usize = 6;
/// Temps laissé à la marche pour s'établir, en images.
const WARM_UP: usize = 240;

fn main() -> Result<(), Box<dyn Error>> {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let [folder, wanted @ ..] = args.as_slice() else {
        return Err("usage: flesh_bench <folder> [body...]".into());
    };
    let folder = Path::new(folder);
    std::fs::create_dir_all(folder)?;
    let bodies = [
        ("runner", mammals::runner()?),
        ("heavy", mammals::heavy()?),
        ("fan_wing", families::fan_wing()?),
        ("slab", families::slab()?),
        ("stilts", families::stilts()?),
        ("beads", families::beads()?),
    ];
    for (name, recipe) in &bodies {
        if !wanted.is_empty() && !wanted.iter().any(|w| w == name) {
            continue;
        }
        let mesh = build(recipe, Quality::Baked)?;
        let still = vec![Affine3A::IDENTITY; mesh.skeleton.bones.len()];
        write_obj(&folder.join(format!("{name}.obj")), &mesh, &still)?;
        write_bones(&folder.join(format!("{name}.json")), recipe, &mesh.skeleton)?;
        let poses = walk(recipe, &mesh.skeleton)?;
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

/// Matrices de peau de six instants d'un cycle de marche, le corps ramené à l'origine.
fn walk(recipe: &Recipe, skeleton: &Skeleton) -> Result<Vec<Vec<Affine3A>>, Box<dyn Error>> {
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
    // Un pas tranquille, le même à toutes les tailles (nombre de Froude).
    motion.speed = rig.gait().speed_at(0.12);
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
