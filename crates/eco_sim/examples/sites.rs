//! Fait vivre chaque site de départ et compare les écosystèmes obtenus.
//!
//! `cargo run -p eco_sim --release --example sites -- [générations] [graines]`

use std::fmt::Write as _;
use std::path::Path;
use std::{env, fs, process, thread};

use eco_sim::{Feeding, Params, Site, World};

const NAMES: [&str; 6] = [
    "lumière",
    "matière dissoute",
    "proies",
    "restes",
    "chimie",
    "rayonnement",
];

struct Outcome {
    species: usize,
    born: usize,
    /// Biomasse en millièmes de la capacité, par mode de nutrition.
    shares: [i64; 6],
    /// Moyennes pondérées par la biomasse : masse d'un individu, puis sept traits de l'eau.
    mass: i64,
    traits: [i64; 7],
}

fn live(site: &Site, seed: u64, generations: u32) -> Outcome {
    let mut world = World::at_site(seed, Params::default(), site);
    let founders = world.tree().len();
    let capacity: i64 = world.zones().iter().map(|z| z.capacity).sum();
    // Moyenne sur la dernière année : une seule génération tomberait dans une saison.
    let year = world.params().year.min(generations);
    let mut shares = [0; 6];
    for generation in 1..=generations {
        world.advance();
        if generation + year > generations {
            for (sum, biomass) in shares.iter_mut().zip(world.biomass_by_feeding()) {
                *sum += biomass;
            }
        }
    }
    let shares = shares.map(|sum| (sum / i64::from(year.max(1))) * 1000 / capacity);
    let (mut living, mut heads, mut traits) = (0, 0, [0; 7]);
    for species in world.living_species() {
        let Some(g) = world.genome(species) else {
            continue;
        };
        let biomass = world.biomass(species);
        living += biomass;
        heads += world.total_population(species) as i64;
        let values = [
            g.salinity,
            g.acidity,
            g.respiration,
            g.scent,
            g.detox,
            g.repair,
            g.anchor,
        ];
        for (sum, value) in traits.iter_mut().zip(values) {
            *sum += biomass * i64::from(value);
        }
    }
    Outcome {
        species: world.living_species().count(),
        born: world.tree().len() - founders,
        shares,
        mass: living / heads.max(1),
        traits: traits.map(|sum| sum / living.max(1)),
    }
}

fn main() {
    let mut arguments = env::args().skip(1).map(|text| text.parse::<u32>().ok());
    let generations = arguments.next().flatten().unwrap_or(3_000).max(1);
    let seeds = arguments.next().flatten().unwrap_or(5).max(1);
    let mut sites = vec![Site::reference()];
    sites.extend(Site::presets());
    let results: Vec<Vec<Outcome>> = thread::scope(|scope| {
        let runs: Vec<_> = sites
            .iter()
            .map(|site| {
                scope.spawn(move || {
                    (0..u64::from(seeds))
                        .map(|seed| live(site, seed, generations))
                        .collect()
                })
            })
            .collect();
        runs.into_iter()
            .map(|run| run.join().expect("a site panicked"))
            .collect()
    });

    let mut text = format!(
        "# Sites de départ : écosystèmes après {generations} générations\n\n\
         Graines 0 à {}, réglages du jeu. Espèces : min à max. Le reste : moyenne des graines. \
         Biomasse en % de la capacité, moyenne de la dernière année. Taille : masse moyenne d'un \
         individu.\n\n\
         | Site | Espèces | Nées | Biomasse | Source dominante | Taille | Prédateurs |\n\
         |---|---|---|---|---|---|---|\n",
        seeds - 1
    );
    let mut diets =
        String::from("\n## Ce qui nourrit la biomasse (%)\n\n| Site | Lumière | Dissous | Proies | Restes | Chimie | Rayonnement |\n|---|---|---|---|---|---|---|\n");
    let mut bodies = String::from(
        "\n## Corps moyen (sel et acidité sur 100, le reste sur 63)\n\n| Site | Sel | Acidité | Respiration | Flair | Épuration | Réparation | Ancrage |\n|---|---|---|---|---|---|---|---|\n",
    );
    for (site, runs) in sites.iter().zip(&results) {
        let n = runs.len() as i64;
        let mean = |f: &dyn Fn(&Outcome) -> i64| runs.iter().map(f).sum::<i64>() / n;
        let shares: [i64; 6] = std::array::from_fn(|mode| mean(&|r| r.shares[mode]));
        let total = shares.iter().sum::<i64>();
        let percent = shares.map(|share| share * 100 / total.max(1));
        // Manger une proie déplace l'énergie sans en faire entrer.
        let source = (0..6)
            .filter(|&mode| mode != Feeding::Predation as usize)
            .max_by_key(|&mode| shares[mode])
            .filter(|_| total > 0)
            .map_or("aucune", |mode| NAMES[mode]);
        let species = runs.iter().map(|r| r.species);
        let _ = writeln!(
            text,
            "| {} | {} à {} | {} | {},{} | {source} | {} | {} % |",
            site.name,
            species.clone().min().unwrap_or(0),
            species.max().unwrap_or(0),
            mean(&|r| r.born as i64),
            total / 10,
            total % 10,
            mean(&|r| r.mass),
            percent[Feeding::Predation as usize],
        );
        let row = |values: &[i64]| {
            values.iter().fold(format!("| {} |", site.name), |line, v| {
                line + &format!(" {v} |")
            })
        };
        let _ = writeln!(diets, "{}", row(&percent));
        let traits: [i64; 7] = std::array::from_fn(|t| mean(&|r| r.traits[t]));
        let _ = writeln!(bodies, "{}", row(&traits));
    }
    text += &diets;
    text += &bodies;
    print!("{text}");
    let folder = Path::new(env!("CARGO_MANIFEST_DIR")).join("../../out/essaim/eco-eau");
    let path = folder.join("sites.md");
    if let Err(error) = fs::create_dir_all(&folder).and_then(|()| fs::write(&path, &text)) {
        eprintln!("{}: {error}", path.display());
        process::exit(1);
    }
}
