//! Ce qui fait refuser des planÃ¨tes, tirage par tirage :
//! `cargo run --release -p core_sim --example planet_draws -- <graine>â€¦`

use core_sim::planet::WorldMap;
use std::time::Instant;

fn main() {
    for seed in std::env::args()
        .skip(1)
        .filter_map(|text| text.parse().ok())
    {
        let clock = Instant::now();
        let (map, refused, mended) = WorldMap::generate_told(seed);
        for why in &refused {
            println!(
                "refus {seed} {} terres {} climat {} sans-case {:?} sans-place {:?} serre {} trahi {:?} biomes {:?} pose {:?}",
                why.draw, why.strain, why.climate, why.missing, why.placeless, why.crowded,
                why.betrayed, why.biomes, why.mended
            );
        }
        let top = map.altitudes_mm().iter().max().unwrap() / 1_000;
        println!(
            "graine {seed} tirages {} secours {} sommet {top} m en {:.0} s, pose {mended:?}",
            map.draws(),
            refused.len() == 16,
            clock.elapsed().as_secs_f32()
        );
    }
}
