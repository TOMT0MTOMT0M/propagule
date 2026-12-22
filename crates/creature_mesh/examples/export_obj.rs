//! Écrit une créature aléatoire en OBJ, pour inspection dans un visualiseur.
//!
//! `cargo run --release -p creature_mesh --example export_obj -- <graine> <sortie.obj> [options]`
//!
//! Options : `extreme` (corps extrême), `preview` (grille d'aperçu), `bend` (chaque os plié de
//! 20°, pour juger les poids).

use creature_core::{random_recipe, Profile, Stats};
use creature_mesh::glam::{Affine3A, Quat};
use creature_mesh::{build, Quality};
use std::error::Error;
use std::fmt::Write;

fn main() -> Result<(), Box<dyn Error>> {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let [seed, path, options @ ..] = args.as_slice() else {
        return Err("usage: export_obj <seed> <output.obj> [extreme] [preview] [bend]".into());
    };
    let has = |name: &str| options.iter().any(|o| o == name);
    let profile = if has("extreme") {
        Profile::Extreme
    } else {
        Profile::Plausible
    };
    let quality = if has("preview") {
        Quality::Preview
    } else {
        Quality::Baked
    };

    let recipe = random_recipe(seed.parse()?, profile);
    let mesh = build(&recipe, quality)?;
    let angle = if has("bend") { 20f32.to_radians() } else { 0.0 };
    let rotations = vec![Quat::from_rotation_x(angle); mesh.skeleton.bones.len()];
    let matrices = mesh.skeleton.skinning_matrices(&rotations);

    let mut obj = format!("# PROPAGULE creature, seed {seed}\n");
    for p in mesh.deform(&matrices) {
        writeln!(obj, "v {} {} {}", p.x, p.y, p.z)?;
    }
    for (n, w) in mesh.normals.iter().zip(&mesh.weights) {
        let blended: Affine3A = w.iter().fold(Affine3A::ZERO, |sum, (bone, weight)| {
            let m = matrices[bone];
            Affine3A {
                matrix3: sum.matrix3 + m.matrix3 * weight,
                translation: sum.translation + m.translation * weight,
            }
        });
        let n = blended.transform_vector3(*n).normalize();
        writeln!(obj, "vn {} {} {}", n.x, n.y, n.z)?;
    }
    for t in mesh.indices.as_chunks::<3>().0 {
        let [a, b, c] = t.map(|i| i + 1);
        writeln!(obj, "f {a}//{a} {b}//{b} {c}//{c}")?;
    }
    if let Some(folder) = std::path::Path::new(path).parent() {
        std::fs::create_dir_all(folder)?;
    }
    std::fs::write(path, obj)?;

    println!(
        "{path}: {} bones, {} vertices, {} triangles, {:.1} mm step",
        mesh.skeleton.bones.len(),
        mesh.positions.len(),
        mesh.triangle_count(),
        mesh.grid.step * 1000.0
    );
    println!("{:?}", Stats::of(&recipe));
    Ok(())
}
