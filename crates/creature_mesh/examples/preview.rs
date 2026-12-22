//! Où part le temps entre un choix de la Trame et le corps refait, par étape.
//!
//! `cargo run --release -p creature_mesh --example preview`
//!
//! Les durées des étapes internes sont lues par différence : `build` seul, `dress` sans une seule
//! itération de motif, puis `dress` complet. Il n'y a ni UV ni LOD dans cette crate.

use creature_core::cell::presets;
use creature_mesh::field::Field;
use creature_mesh::refine::Neighbours;
use creature_mesh::{
    anatomy, build, compose, dress, grow, skin, veil, Pattern, Quality, TrameChoices,
};
use std::error::Error;
use std::hint::black_box;
use std::time::Instant;

const RUNS: usize = 5;

/// Médiane, en ms.
fn time<T>(mut f: impl FnMut() -> T) -> f64 {
    let mut runs: Vec<f64> = (0..RUNS)
        .map(|_| {
            let start = Instant::now();
            black_box(f());
            start.elapsed().as_secs_f64() * 1_000.0
        })
        .collect();
    runs.sort_by(f64::total_cmp);
    runs[RUNS / 2]
}

fn main() -> Result<(), Box<dyn Error>> {
    let cell = presets::player();
    let choices = TrameChoices::default();
    let recipe = compose(&cell, &choices)?;
    let full = Pattern {
        feed: 0.037,
        kill: 0.0605,
        axis: 1.0,
        steps: 3_000,
        seed: 1,
    };
    let bare = Pattern { steps: 0, ..full };
    println!("composition : {:.3} ms", time(|| compose(&cell, &choices)));
    for quality in [Quality::Baked, Quality::Preview] {
        let mesh = build(&recipe, quality)?;
        let copy = time(|| mesh.clone());
        println!(
            "{quality:?} : {} sommets, {} triangles",
            mesh.positions.len(),
            mesh.triangle_count()
        );
        let whole = time(|| build(&recipe, quality));
        // Les poids seuls, refaits sur le maillage fini ; `passes` : `Quality::diffusion`.
        let passes = if quality == Quality::Baked { 24 } else { 6 };
        let pieces = anatomy::pieces(&mesh.skeleton, mesh.grid.step * 0.35);
        let field = Field::new(&pieces, 0.0);
        let index = field.index(&mesh.grid);
        let near = Neighbours::of(&mesh.indices, mesh.positions.len());
        let weights =
            time(|| skin::skin_weights(&mesh.skeleton, &index, &mesh.positions, &near, passes));
        println!("  champ et maillage : {:.0} ms", whole - weights);
        println!("  poids : {weights:.0} ms");
        let rest = time(|| dress(mesh.clone(), &bare)) - copy;
        println!("  attributs, orbites (motif à 0 itération) : {rest:.0} ms");
        let whole = time(|| dress(mesh.clone(), &full)) - copy;
        println!(
            "  motif, {} itérations : {:.0} ms",
            full.steps,
            whole - rest
        );
        let kept = grow(mesh.clone(), &full);
        let face = time(|| kept.wear(recipe.parts()));
        println!("  visage seul, corps gardé (`Grown::wear`) : {face:.0} ms");
        println!(
            "  voiles : {:.1} ms",
            time(|| veil::sheet(&recipe, &mesh.skeleton))
        );
    }
    Ok(())
}
