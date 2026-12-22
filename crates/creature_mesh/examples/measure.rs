//! Mesures reportées dans `docs/perf/creature-mesh.md`.
//!
//! `cargo run --release -p creature_mesh --example measure`

use creature_core::{encode, random_recipe, Profile, Recipe};
use creature_mesh::{build, CreatureMesh, Quality, SkinWeights};
use std::time::Instant;

const RUNS: usize = 11;
const CORPUS: u64 = 200;

fn time_ms(recipe: &Recipe, quality: Quality) -> (f64, CreatureMesh) {
    let start = Instant::now();
    let mesh = build(recipe, quality).expect("meshable creature");
    (start.elapsed().as_secs_f64() * 1000.0, mesh)
}

/// Écart de poids entre deux sommets voisins, de 0 (mêmes os) à 1 (aucun os commun) :
/// 99e centile et maximum. Un écart fort se voit comme un pli quand l'os tourne.
fn weight_jumps(mesh: &CreatureMesh) -> (f32, f32) {
    let shared = |a: &SkinWeights, b: &SkinWeights| -> f32 {
        let weight_in = |w: &SkinWeights, bone| -> f32 {
            w.iter().filter(|(b, _)| *b == bone).map(|(_, w)| w).sum()
        };
        a.iter()
            .filter(|(_, w)| *w > 0.0)
            .map(|(bone, w)| w.min(weight_in(b, bone)))
            .sum()
    };
    let mut jumps: Vec<f32> = Vec::with_capacity(mesh.indices.len());
    for t in mesh.indices.as_chunks::<3>().0 {
        for (a, b) in [(t[0], t[1]), (t[1], t[2]), (t[2], t[0])] {
            jumps.push(1.0 - shared(&mesh.weights[a as usize], &mesh.weights[b as usize]));
        }
    }
    jumps.sort_by(f32::total_cmp);
    (jumps[jumps.len() * 99 / 100], jumps[jumps.len() - 1])
}

fn main() {
    println!(
        "seed | bones | bytes | quality | median ms | max ms | triangles | grid points | step mm | weight jump p99 / max"
    );
    for seed in 1..=5 {
        let recipe = random_recipe(seed, Profile::Plausible);
        for quality in [Quality::Preview, Quality::Baked] {
            let (_, mesh) = time_ms(&recipe, quality);
            let mut times: Vec<f64> = (0..RUNS).map(|_| time_ms(&recipe, quality).0).collect();
            times.sort_by(f64::total_cmp);
            let (p99, max) = weight_jumps(&mesh);
            println!(
                "{seed} | {} | {} | {quality:?} | {:.1} | {:.1} | {} | {} | {:.1} | {p99:.2} / {max:.2}",
                mesh.skeleton.bones.len(),
                encode(&recipe).len(),
                times[RUNS / 2],
                times[RUNS - 1],
                mesh.triangle_count(),
                mesh.grid.len(),
                mesh.grid.step * 1000.0,
            );
        }
    }

    println!("\nprofile | quality | median ms | p95 ms | worst ms (seed) | min..max triangles");
    for profile in [Profile::Plausible, Profile::Extreme] {
        for quality in [Quality::Preview, Quality::Baked] {
            let mut runs: Vec<(f64, u64, usize)> = (0..CORPUS)
                .map(|seed| {
                    let (ms, mesh) = time_ms(&random_recipe(seed, profile), quality);
                    (ms, seed, mesh.triangle_count())
                })
                .collect();
            runs.sort_by(|a, b| a.0.total_cmp(&b.0));
            let (worst, seed, _) = runs[runs.len() - 1];
            let triangles = || runs.iter().map(|r| r.2);
            println!(
                "{profile:?} | {quality:?} | {:.1} | {:.1} | {worst:.1} ({seed}) | {}..{}",
                runs[runs.len() / 2].0,
                runs[runs.len() * 95 / 100].0,
                triangles().min().unwrap_or(0),
                triangles().max().unwrap_or(0),
            );
        }
    }
}
