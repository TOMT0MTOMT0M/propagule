//! La faune de huit graines : trois chasseurs et quatre espèces par graine.
//!
//! `cargo run --release -p creature_mesh --example fauna -- <graine> [dossier]`
//!
//! Avec un dossier, chaque corps y est écrit en OBJ, voiles comprises. Sans argument : taux de
//! rejet et couverture des motifs de robe.

use creature_core::{Capabilities, Recipe, SplitMix64};
use creature_mesh::fauna::{
    hide, hunter_drawn, species_drawn, HunterKind, Silhouette, SpeciesTraits, TRIES,
};
use creature_mesh::{build, dress, families, veil, Pattern, Quality};
use std::error::Error;
use std::fmt::Write;
use std::path::Path;

/// Bornes de pointe d'essai, en mm/s, par genre.
const SPRINTS: [(u64, u64); 3] = [(10_000, 13_500), (6_000, 8_500), (8_000, 12_000)];

fn traits(seed: u64) -> SpeciesTraits {
    let mut rng = SplitMix64::new(seed);
    let mut gene = |hi: i32| rng.range(0, hi) as u8;
    SpeciesTraits {
        size: gene(40),
        speed: gene(63),
        defence: gene(63),
        tempo: gene(31),
        flesh: gene(64),
        light: gene(100),
    }
}

fn main() -> Result<(), Box<dyn Error>> {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let Some(seed) = args.first() else {
        return survey();
    };
    let seed: u64 = seed.parse()?;
    let folder = args.get(1).map(Path::new);
    for seed in seed..seed + 8 {
        println!("--- graine {seed}");
        for (kind, (min, max)) in HunterKind::ALL.into_iter().zip(SPRINTS) {
            let (recipe, tries) = hunter_drawn(kind, seed, min, max);
            show(&format!("{seed}-{kind:?}"), &recipe, tries, folder)?;
        }
        for k in 0..4 {
            let own = seed * 100 + k;
            let traits = traits(own);
            let (recipe, tries) = species_drawn(&traits, own);
            show(&format!("{seed}-espece{k}"), &recipe, tries, folder)?;
            println!("    {traits:?}\n    {:?}", hide(own));
        }
    }
    Ok(())
}

fn show(name: &str, recipe: &Recipe, tries: u32, out: Option<&Path>) -> Result<(), Box<dyn Error>> {
    let c = Capabilities::of(recipe);
    let s = Silhouette::of(recipe);
    println!(
        "{name:<12} {:>6.1} kg, {:>2} pattes, h {} l {} L {} mm, pointe {} mm/s, vol {:?}, nage {:?} {}, champ {}/{}, nuit {}, {tries} rejets",
        c.mass_g as f32 / 1_000.0,
        c.ground.legs,
        s.height,
        s.width,
        s.length,
        c.ground.sprint_mm_s,
        c.flight.mode,
        c.swim.mode,
        c.swim.surface_mm_s,
        c.senses.field_deg,
        c.senses.overlap_deg,
        c.senses.night_pm,
    );
    let Some(folder) = out else {
        return Ok(());
    };
    std::fs::create_dir_all(folder)?;
    let mesh = build(recipe, Quality::Baked)?;
    let sheet = veil::sheet(recipe, &mesh.skeleton);
    let mut obj = format!("# PROPAGULE fauna {name}\n");
    for p in mesh.positions.iter().chain(&sheet.positions) {
        writeln!(obj, "v {} {} {}", p.x, p.y, p.z)?;
    }
    let shift = mesh.positions.len() as u32;
    let veils = sheet.indices.iter().map(|i| i + shift);
    let all: Vec<u32> = mesh.indices.iter().copied().chain(veils).collect();
    for t in all.as_chunks::<3>().0 {
        writeln!(obj, "f {} {} {}", t[0] + 1, t[1] + 1, t[2] + 1)?;
    }
    std::fs::write(folder.join(format!("{name}.obj")), obj)?;
    Ok(())
}

fn survey() -> Result<(), Box<dyn Error>> {
    const SEEDS: u64 = 1_000;
    let report = |name: &str, tries: &[u32]| {
        let safe = tries.iter().filter(|t| **t == TRIES).count();
        let mean = tries.iter().sum::<u32>() as f32 / tries.len() as f32;
        println!("{name}: {mean:.2} rejets par corps, {safe} replis sur {SEEDS}");
    };
    for (kind, (min, max)) in HunterKind::ALL.into_iter().zip(SPRINTS) {
        let tries = (0..SEEDS).map(|s| hunter_drawn(kind, s, min, max).1);
        report(&format!("{kind:?}"), &tries.collect::<Vec<_>>());
    }
    let tries = (0..SEEDS).map(|s| species_drawn(&traits(s), s).1);
    report("espèces", &tries.collect::<Vec<_>>());
    // Part de la peau couverte par le motif : ni vide, ni pleine.
    let body = build(&families::slab()?, Quality::Preview)?;
    for seed in 0..12 {
        let h = hide(seed);
        let pattern = Pattern {
            feed: h.feed_ppm as f32 * 1e-6,
            kill: h.kill_ppm as f32 * 1e-6,
            axis: h.axis_pm as f32 * 1e-3,
            steps: 3_000,
            seed: h.seed.into(),
        };
        let coat = dress(body.clone(), &pattern).coat;
        let dark = coat.iter().filter(|c| c.pattern > 0.5).count() * 100 / coat.len();
        let mid = coat
            .iter()
            .filter(|c| (0.2..0.8).contains(&c.pattern))
            .count();
        println!(
            "{:?} {} {}: {dark} % couverts, {} % de bords",
            h.motif,
            h.feed_ppm,
            h.kill_ppm,
            mid * 100 / coat.len()
        );
    }
    Ok(())
}
