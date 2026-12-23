//! La faune de huit graines : trois chasseurs et quatre espèces par graine.
//!
//! `cargo run --release -p creature_mesh --example fauna -- <graine> [dossier]`
//! `cargo run --release -p creature_mesh --example fauna -- planche <graine> <dossier>`
//! `cargo run --release -p creature_mesh --example fauna -- familles <dossier>`
//! `cargo run --release -p creature_mesh --example fauna -- trame <dossier>`
//! `cargo run --release -p creature_mesh --example fauna -- queue <dossier>`
//! `cargo run --release -p creature_mesh --example fauna -- appuis <dossier>`
//!
//! Avec un dossier, chaque corps y est écrit en OBJ, voiles et yeux compris (groupe `eyes`).
//! `planche` : trois chasseurs de chaque genre, six espèces de traits proches, et le corps volant
//! du joueur. `familles` : le corps de départ de chaque famille et les trois chasseurs fixes, avec
//! toutes leurs capacités. `trame` : les corps façonnés de l'éditeur, par famille ; `queue` : ses queues et leurs
//! ports, avec les octets de chaque recette (`.recipe`, pour `CreatureBody.load`) ; `appuis` : deux ou quatre pattes, avec et sans queue. Sans argument : taux de
//! rejet et couverture des motifs de robe.

use creature_core::cell::{presets, random_cell, CellRecipe};
use creature_core::{encode, Body, Capabilities, Recipe, SplitMix64};
use creature_mesh::fauna::{
    hide, hunter_drawn, species_drawn, HunterKind, Silhouette, SpeciesTraits, TRIES,
};
use creature_mesh::samples::{rebuilt, Build};
use creature_mesh::{
    build, compose, dress, families, veil, Brawn, Carriage, Flesh, Leather, Legs, Pattern, Quality,
    Shape, Size, Supports, Tail, TrameChoices,
};
use std::error::Error;
use std::f32::consts::{PI, TAU};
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
    if seed == "familles" {
        let [_, folder] = &args[..] else {
            return Err("familles <dossier>".into());
        };
        return starters(Path::new(folder));
    }
    if seed == "trame" {
        let [_, folder] = &args[..] else {
            return Err("trame <dossier>".into());
        };
        return trame(Path::new(folder));
    }
    if seed == "queue" {
        let [_, folder] = &args[..] else {
            return Err("queue <dossier>".into());
        };
        return tails(Path::new(folder));
    }
    if seed == "appuis" {
        let [_, folder] = &args[..] else {
            return Err("appuis <dossier>".into());
        };
        return standing(Path::new(folder));
    }
    if seed == "planche" {
        let [_, seed, folder] = &args[..] else {
            return Err("planche <graine> <dossier>".into());
        };
        return board(seed.parse()?, Path::new(folder));
    }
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

fn board(seed: u64, folder: &Path) -> Result<(), Box<dyn Error>> {
    for (kind, (min, max)) in HunterKind::ALL.into_iter().zip(SPRINTS) {
        for k in 0..3 {
            let (recipe, tries) = hunter_drawn(kind, seed + k, min, max);
            show(&format!("{kind:?}-{k}"), &recipe, tries, Some(folder))?;
        }
    }
    for k in 0..6 {
        let traits = SpeciesTraits {
            size: 18 + k,
            speed: 30 + k,
            defence: 20,
            tempo: 14,
            flesh: 10 + 4 * k,
            light: 60,
        };
        let (recipe, tries) = species_drawn(&traits, seed + u64::from(k));
        show(&format!("Espece-{k}"), &recipe, tries, Some(folder))?;
    }
    let (_, player) = families::heir(&presets::player())?;
    show("Joueur", &player, 0, Some(folder))
}

/// Une cellule étirée, comme le hasard n'en donne presque jamais : elle mène au chapelet.
fn slender() -> CellRecipe {
    let half = [
        255, 250, 236, 215, 190, 165, 144, 130, 126, 130, 144, 165, 190, 215, 236, 250, 255,
    ];
    let rim = std::array::from_fn(|i: usize| half[i.min(32 - i)]);
    CellRecipe::new(rim, presets::player().organelles().to_vec()).expect("valid cell")
}

/// Une cellule dont l'héritière est de cette famille.
fn cell_of(wanted: usize) -> Option<CellRecipe> {
    let cells = std::iter::once(presets::player()).chain((0..2_000).map(random_cell));
    let mut cells = cells
        .chain([slender()])
        .filter(|c| families::heir(c).is_ok_and(|(f, _)| f == wanted));
    cells.next()
}

/// Les corps façonnés de la Trame, pour une planche par famille.
fn trame(folder: &Path) -> Result<(), Box<dyn Error>> {
    let shape = Shape::default();
    let shapes = [
        ("herite", shape),
        (
            "petit",
            Shape {
                size: Some(Size::Small),
                ..shape
            },
        ),
        (
            "grand",
            Shape {
                size: Some(Size::Large),
                ..shape
            },
        ),
        (
            "courtes",
            Shape {
                legs: Some(Legs::Short),
                ..shape
            },
        ),
        (
            "longues",
            Shape {
                legs: Some(Legs::Long),
                ..shape
            },
        ),
        (
            "sec",
            Shape {
                flesh: Some(Flesh::Dry),
                ..shape
            },
        ),
        (
            "rond",
            Shape {
                flesh: Some(Flesh::Round),
                ..shape
            },
        ),
        (
            "fine",
            Shape {
                brawn: Some(Brawn::Lean),
                ..shape
            },
        ),
        (
            "forte",
            Shape {
                brawn: Some(Brawn::Strong),
                ..shape
            },
        ),
        (
            "plaques",
            Shape {
                leather: Some(Leather::Plated),
                ..shape
            },
        ),
    ];
    for (family, name) in ["eventail", "dalle", "echasses", "chapelet"]
        .iter()
        .enumerate()
    {
        let Some(cell) = cell_of(family) else {
            println!("{name} : aucune cellule tirée n'y mène");
            continue;
        };
        for (label, shape) in shapes {
            let choices = TrameChoices {
                shape,
                ..Default::default()
            };
            let body = compose(&cell, &choices)?;
            show(&format!("{name}-{label}"), &body, 0, Some(folder))?;
            let c = Capabilities::of(&body);
            let g = c.ground;
            println!(
                "    patte {} mm, marche {}, croisière {}, pointe {} mm/s",
                g.leg_length_mm, g.walk_mm_s, g.cruise_mm_s, g.sprint_mm_s
            );
        }
    }
    Ok(())
}

/// Les queues de la Trame et leurs ports, par famille.
fn tails(folder: &Path) -> Result<(), Box<dyn Error>> {
    let lengths = [
        ("herite", None),
        ("aucune", Some(Tail::Absent)),
        ("courte", Some(Tail::Short)),
        ("longue", Some(Tail::Long)),
    ];
    let carriages = [
        ("", None),
        ("-basse", Some(Carriage::Low)),
        ("-droite", Some(Carriage::Level)),
        ("-dressee", Some(Carriage::Raised)),
    ];
    for (family, name) in ["eventail", "dalle", "echasses", "chapelet"]
        .iter()
        .enumerate()
    {
        let cell = cell_of(family).ok_or("no cell leads to this family")?;
        for (length, tail) in lengths {
            for (way, carriage) in carriages {
                if tail == Some(Tail::Absent) && carriage.is_some() {
                    continue;
                }
                let choices = TrameChoices {
                    tail,
                    carriage,
                    ..Default::default()
                };
                let label = format!("{name}-{length}{way}");
                let Ok(recipe) = compose(&cell, &choices) else {
                    println!("{label} : refusé");
                    continue;
                };
                show(&label, &recipe, 0, Some(folder))?;
                std::fs::write(folder.join(format!("{label}.recipe")), encode(&recipe))?;
                let body = Body::of(&recipe);
                let c = Capabilities::from_body(&body);
                println!(
                    "    {} g, os {} kPa, masse à {} dans {:?}, croisière {}, pointe {}, saut {}, nage {:?} {} mm/s",
                    body.mass_g,
                    body.bone_stress_kpa,
                    body.center_of_mass_mm[2],
                    body.stance_z_mm,
                    c.ground.cruise_mm_s,
                    c.ground.sprint_mm_s,
                    c.jump.height_mm,
                    c.swim.mode,
                    c.swim.surface_mm_s
                );
            }
        }
    }
    Ok(())
}

/// Les appuis de la Trame, par famille, avec trois queues.
fn standing(folder: &Path) -> Result<(), Box<dyn Error>> {
    let supports = [
        ("herite", None),
        ("bipede", Some(Supports::Biped)),
        ("quadrupede", Some(Supports::Quadruped)),
    ];
    let tails = [
        ("", None),
        ("-sans-queue", Some(Tail::Absent)),
        ("-longue-queue", Some(Tail::Long)),
    ];
    for (family, name) in ["eventail", "dalle", "echasses", "chapelet"]
        .iter()
        .enumerate()
    {
        let cell = cell_of(family).ok_or("no cell leads to this family")?;
        for (stand, supports) in supports {
            for (end, tail) in tails {
                let choices = TrameChoices {
                    supports,
                    tail,
                    ..Default::default()
                };
                let label = format!("{name}-{stand}{end}");
                let recipe = match compose(&cell, &choices) {
                    Ok(recipe) => recipe,
                    Err(error) => {
                        println!("{label} : {error}");
                        continue;
                    }
                };
                show(&label, &recipe, 0, Some(folder))?;
                std::fs::write(folder.join(format!("{label}.recipe")), encode(&recipe))?;
                let body = Body::of(&recipe);
                let c = Capabilities::from_body(&body);
                println!(
                    "    os {} kPa, masse à {} dans {:?}, patte {}, marche {}, croisière {}, pointe {}, saut {}",
                    body.bone_stress_kpa,
                    body.center_of_mass_mm[2],
                    body.stance_z_mm,
                    c.ground.leg_length_mm,
                    c.ground.walk_mm_s,
                    c.ground.cruise_mm_s,
                    c.ground.sprint_mm_s,
                    c.jump.height_mm
                );
            }
        }
    }
    Ok(())
}

fn starters(folder: &Path) -> Result<(), Box<dyn Error>> {
    let mut bodies = Vec::new();
    for (wanted, name) in ["eventail", "dalle", "echasses", "chapelet"]
        .iter()
        .enumerate()
    {
        let cells = std::iter::once(presets::player()).chain((0..2_000).map(random_cell));
        let mut heirs = cells.filter_map(|cell| families::heir(&cell).ok());
        // Une famille que le hasard ne donne pas : son plan, à la taille d'une héritière.
        let body = match heirs.find(|(family, _)| *family == wanted) {
            Some((_, body)) => body,
            None => {
                println!("{name} : aucune cellule tirée n'y mène");
                rebuilt(&families::all()?[wanted], &Build::uniform(440))?
            }
        };
        bodies.push((*name, body));
    }
    bodies.push(("coureuse", families::hunter()?));
    bodies.push(("affut", families::ambusher()?));
    bodies.push(("aplomb", families::plunger()?));
    for (name, body) in &bodies {
        show(name, body, 0, Some(folder))?;
        println!("= {name} {:?}", Capabilities::of(body));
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
    // Sans motif : seules comptent ici les paupières et les yeux.
    let pattern = Pattern {
        feed: 0.037,
        kill: 0.06,
        axis: 1.0,
        steps: 0,
        seed: 1,
    };
    let body = dress(mesh, &pattern);
    let mesh = &body.mesh;
    let mut points: Vec<_> = (mesh.positions.iter().chain(&sheet.positions).copied()).collect();
    let shift = mesh.positions.len() as u32;
    let veils = sheet.indices.iter().map(|i| i + shift);
    let skin: Vec<u32> = mesh.indices.iter().copied().chain(veils).collect();
    let mut globes = Vec::new();
    const TURNS: u32 = 16;
    for eye in &body.eyes {
        let base = points.len() as u32;
        for ring in 0..=TURNS {
            for turn in 0..TURNS {
                let (high, across) = (ring as f32 / TURNS as f32 * PI).sin_cos();
                let (sin, cos) = (turn as f32 / TURNS as f32 * TAU).sin_cos();
                let around = eye.up * sin + eye.forward * cos;
                points.push(eye.center + (eye.out * across + around * high) * eye.radius);
                if ring < TURNS {
                    let at = |r: u32, t: u32| base + r * TURNS + t % TURNS;
                    let (a, b) = (at(ring, turn), at(ring, turn + 1));
                    let (c, d) = (at(ring + 1, turn), at(ring + 1, turn + 1));
                    globes.extend([a, b, c, b, d, c]);
                }
            }
        }
    }
    let mut obj = format!("# PROPAGULE fauna {name}\n");
    for p in &points {
        writeln!(obj, "v {} {} {}", p.x, p.y, p.z)?;
    }
    for (group, indices) in [("skin", skin), ("eyes", globes)] {
        writeln!(obj, "g {group}")?;
        for t in indices.as_chunks::<3>().0 {
            writeln!(obj, "f {} {} {}", t[0] + 1, t[1] + 1, t[2] + 1)?;
        }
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
