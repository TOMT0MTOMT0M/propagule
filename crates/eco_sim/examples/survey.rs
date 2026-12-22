//! État final de vingt graines : sert à régler le modèle.
//!
//! `cargo run -p eco_sim --release --example survey -- [générations]`

use eco_sim::{Feeding, Params, World};

fn main() {
    let generations = std::env::args()
        .nth(1)
        .and_then(|text| text.parse().ok())
        .unwrap_or(5_000);
    println!("graine nées vivantes | photo absorb préd charo | biomasse/capacité (%) min max fin");
    for seed in 0..20 {
        let mut world = World::new(seed, Params::default());
        let capacity: i64 = world.zones().iter().map(|z| z.capacity).sum();
        let (mut low, mut high, mut last) = (i64::MAX, 0, 0);
        for _ in 0..generations {
            world.advance();
            let living: i64 = world.living_species().map(|s| world.biomass(s)).sum();
            last = living * 100 / capacity;
            low = low.min(last);
            high = high.max(last);
        }
        let mut roles = [0; 4];
        for species in world.living_species() {
            if let Some(genome) = world.genome(species) {
                roles[genome.role() as usize] += 1;
            }
        }
        println!(
            "{seed:>3} {:>5} {:>4} | {:>3} {:>3} {:>3} {:>3} | {low} {high} {last}",
            world.tree().len(),
            world.living_species().count(),
            roles[Feeding::Photosynthesis as usize],
            roles[Feeding::Absorption as usize],
            roles[Feeding::Predation as usize],
            roles[Feeding::Scavenging as usize],
        );
    }
}
