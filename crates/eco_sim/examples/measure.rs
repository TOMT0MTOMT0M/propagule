//! Temps d'une génération selon le nombre de zones et le plafond d'espèces.
//!
//! Trente mutants par espèce au lieu de trois, pour remplir le plafond avant la mesure : les tours
//! de mutation (une génération sur dix) y coûtent donc plus cher qu'en jeu.
//!
//! `cargo run -p eco_sim --release --example measure`

use std::time::Instant;

use eco_sim::{Params, World};

const WARM_UP: u32 = 3_000;
const SAMPLES: usize = 200;

fn main() {
    println!("| Zones | Plafond d'espèces | Espèces vivantes | Génération médiane (µs) | p95 (µs) | Pire (µs) |");
    println!("|---|---|---|---|---|---|");
    for (columns, rows) in [(6, 4), (25, 8), (50, 16), (80, 25)] {
        for max_species in [10, 40] {
            let params = Params {
                columns,
                rows,
                max_species,
                mutants_per_species: 30,
                ..Params::default()
            };
            let mut world = World::new(1, params);
            for _ in 0..WARM_UP {
                world.advance();
            }
            let mut times: Vec<u128> = (0..SAMPLES)
                .map(|_| {
                    let start = Instant::now();
                    world.advance();
                    start.elapsed().as_micros()
                })
                .collect();
            times.sort_unstable();
            println!(
                "| {} | {max_species} | {} | {} | {} | {} |",
                world.zones().len(),
                world.living_species().count(),
                times[SAMPLES / 2],
                times[SAMPLES * 95 / 100],
                times[SAMPLES - 1]
            );
        }
    }
}
