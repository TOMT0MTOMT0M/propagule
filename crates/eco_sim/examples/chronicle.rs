//! Chronique d'une graine : effectifs dans le temps et résumé.
//!
//! `cargo run -p eco_sim --release --example chronicle -- <graine> <générations>`

use std::fmt::Write as _;
use std::path::Path;
use std::{env, fs, process};

use eco_sim::{Params, World};

fn main() {
    let arguments: Vec<u64> = env::args()
        .skip(1)
        .map_while(|text| text.parse().ok())
        .collect();
    let &[seed, generations] = arguments.as_slice() else {
        eprintln!("usage: chronicle <seed> <generations>");
        process::exit(2);
    };
    let mut world = World::new(seed, Params::default());
    let every = (generations / 1000).max(1);
    let mut species_csv = String::from("generation,species,role,count,biomass\n");
    let mut water_csv = String::from("generation,nutrients,organics,detritus,temperature\n");
    let mut peaks: Vec<u64> = Vec::new();
    for generation in 0..=generations {
        if generation > 0 {
            world.advance();
        }
        peaks.resize(world.tree().len(), 0);
        for species in world.living_species() {
            let count = world.total_population(species);
            let peak = &mut peaks[species.0 as usize];
            *peak = count.max(*peak);
            if generation % every == 0 {
                let role = world.genome(species).map_or("", |g| g.role().name());
                let biomass = world.biomass(species);
                let _ = writeln!(
                    species_csv,
                    "{generation},{},{role},{count},{biomass}",
                    species.0
                );
            }
        }
        if generation % every == 0 {
            let zones = world.zones();
            let sum = |f: fn(&eco_sim::Zone) -> i64| zones.iter().map(f).sum::<i64>();
            let _ = writeln!(
                water_csv,
                "{generation},{},{},{},{}",
                sum(|z| z.nutrients),
                sum(|z| z.organics),
                sum(|z| z.detritus),
                sum(|z| i64::from(z.temperature)) / zones.len() as i64
            );
        }
    }

    let tree = world.tree();
    let living = world.living_species().count();
    let mut summary = format!(
        "graine {seed}, {generations} générations, empreinte {:016x}\n\
         espèces apparues : {} (dont fondatrices : {})\n\
         espèces éteintes : {}\nespèces vivantes : {living}\n\n\
         id parent apparition extinction effectif_max effectif rôle taille vitesse défense\n",
        world.state_hash(),
        tree.len(),
        tree.iter().filter(|r| r.parent.is_none()).count(),
        tree.len() - living,
    );
    for record in tree {
        let genome = world.genome(record.id).unwrap_or(&record.founder);
        let _ = writeln!(
            summary,
            "{} {} {} {} {} {} {} {} {} {}",
            record.id.0,
            record.parent.map_or("-".into(), |p| p.0.to_string()),
            record.born,
            record.extinct.map_or("-".into(), |g| g.to_string()),
            peaks[record.id.0 as usize],
            world.total_population(record.id),
            genome.role().name(),
            genome.size,
            genome.speed,
            genome.defence,
        );
    }

    let folder = Path::new(env!("CARGO_MANIFEST_DIR")).join("../../out/eco");
    let write = |name: String, text: &str| {
        let path = folder.join(name);
        if let Err(error) = fs::create_dir_all(&folder).and_then(|()| fs::write(&path, text)) {
            eprintln!("{}: {error}", path.display());
            process::exit(1);
        }
    };
    write(format!("chronicle-{seed}.csv"), &species_csv);
    write(format!("chronicle-{seed}-water.csv"), &water_csv);
    write(format!("chronicle-{seed}.txt"), &summary);
    print!(
        "{}",
        summary
            .lines()
            .take(4)
            .fold(String::new(), |s, l| s + l + "\n")
    );
}
