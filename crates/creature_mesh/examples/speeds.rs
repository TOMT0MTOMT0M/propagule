//! Allures au sol des corps de banc, des chasseurs fixes et des héritières, en tableau Markdown
//! (spec 015, lot 2) : `cargo run -p creature_mesh --example speeds`.

use creature_core::cell::{presets, random_cell};
use creature_core::{Capabilities, Recipe};
use creature_mesh::{families, samples};
use std::error::Error;

fn row(name: &str, recipe: &Recipe) {
    let c = Capabilities::of(recipe);
    let g = &c.ground;
    let si = |v: u64| v as f64 / 1_000.0;
    let gallop = g
        .gallop_from_mm_s
        .map_or("-".into(), |v| format!("{:.1}", si(v)));
    let lasts = g.sprint_ms.map_or("-".into(), |v| format!("{:.0}", si(v)));
    let froude = si(g.sprint_mm_s).powi(2) / (9.81 * si(g.leg_length_mm));
    println!(
        "| {name} | {:.1} | {:.2} | {:.1} | {:.1} | {gallop} | {:.1} | {:.1} | {froude:.1} | {lasts} | {:.2} | {:.1} |",
        si(c.mass_g),
        si(g.leg_length_mm),
        si(g.walk_mm_s),
        si(g.run_from_mm_s),
        si(g.cruise_mm_s),
        si(g.sprint_mm_s),
        si(c.jump.height_mm),
        si(c.jump.running_length_mm),
    );
}

fn main() -> Result<(), Box<dyn Error>> {
    println!("| Corps | kg | patte m | marche | course dès | galop dès | croisière | sprint | Froude | tenu s | bond m | élan m |");
    println!("|---|---|---|---|---|---|---|---|---|---|---|---|");
    let bench = samples::all()?.into_iter().chain(families::all()?);
    let names = [
        "quadrupède",
        "bipède",
        "hexapode",
        "éventail",
        "dalle",
        "échasses",
        "chapelet",
    ];
    for (name, body) in names.iter().zip(bench) {
        row(name, &body);
    }
    row("Coureuse fixe", &families::hunter()?);
    row("Affût fixe", &families::ambusher()?);
    row("Aplomb fixe", &families::plunger()?);
    row("héritière samples", &samples::heir(&presets::player())?);
    let cells = std::iter::once(presets::player()).chain((0..12).map(random_cell));
    let mut heirs = Vec::new();
    for cell in cells {
        heirs.push(families::heir(&cell)?);
    }
    heirs.sort_by_key(|(family, _)| *family);
    for (family, body) in &heirs {
        row(&format!("héritière {}", names[3 + family]), body);
    }
    Ok(())
}
