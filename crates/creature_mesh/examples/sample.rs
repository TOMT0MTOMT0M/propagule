//! Écrit une des trois créatures d'exemple en OBJ, et ce que son corps sait faire.
//!
//! `cargo run --release -p creature_mesh --example sample -- <0..2> <sortie.obj>`

use creature_core::Capabilities;
use creature_mesh::{build, dress, samples, Pattern, Quality};
use std::error::Error;
use std::fmt::Write;
use std::time::Instant;

fn main() -> Result<(), Box<dyn Error>> {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let [which, path] = args.as_slice() else {
        return Err("usage: sample <0..2> <output.obj>".into());
    };
    let recipe = &samples::all()?[which.parse::<usize>()?.min(2)];
    let start = Instant::now();
    let mesh = build(recipe, Quality::Baked)?;
    let built = start.elapsed();
    let pattern = Pattern {
        feed: 0.037,
        kill: 0.0605,
        axis: 1.0,
        steps: 4_000,
        seed: 3,
    };
    let dressed = dress(mesh, &pattern);
    println!("mesh {built:?}, dressed {:?}", start.elapsed());
    let mesh = &dressed.mesh;
    for (i, b) in mesh.skeleton.bones.iter().enumerate() {
        println!(
            "{i} <- {:?} {:?} {:.3} -> {:.3}",
            b.parent, b.kind, b.head, b.tail
        );
    }
    println!(
        "{} triangles, eyes {:?}",
        mesh.triangle_count(),
        dressed.eyes
    );
    println!("mouth {:?} nostril {:?}", dressed.mouth, dressed.nostril);
    println!("{:#?}", Capabilities::of(recipe));

    let mut obj = String::new();
    for (p, n) in mesh.positions.iter().zip(&mesh.normals) {
        writeln!(obj, "v {} {} {}\nvn {} {} {}", p.x, p.y, p.z, n.x, n.y, n.z)?;
    }
    for t in mesh.indices.as_chunks::<3>().0 {
        let [a, b, c] = t.map(|i| i + 1);
        writeln!(obj, "f {a}//{a} {b}//{b} {c}//{c}")?;
    }
    std::fs::write(path, obj)?;
    Ok(())
}
