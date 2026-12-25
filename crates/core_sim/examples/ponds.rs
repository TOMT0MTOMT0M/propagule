//! Fiches des mares tirées (spec 021), pour choisir ou relire une graine sans ouvrir le jeu.
//!
//! `cargo run -p core_sim --example ponds -- [lieu] [première graine] [dernière graine]`

use core_sim::pond::Pond;
use core_sim::{CellRecipe, SiteModifiers};
use creature_core::cell::{presets, OrganelleKind};

/// Allongement et creux du contour, en pour cent, puis battants, cornues, greniers et braises.
fn body(recipe: &CellRecipe) -> String {
    let points: Vec<(i32, i32)> = (0..64).map(|i| recipe.rim_point(i * 1_024)).collect();
    let span = |axis: fn(&(i32, i32)) -> i32| {
        let values = points.iter().map(axis);
        values.clone().max().unwrap_or(0) - values.min().unwrap_or(0)
    };
    let long = span(|p| p.0) * 100 / span(|p| p.1).max(1);
    let (rim, count) = (recipe.rim(), recipe.rim().len());
    // Un creux : un point du bord sous la moyenne de ses voisins du huitième de tour.
    let hollow = (0..count).map(|i| {
        let side = |d: usize| i32::from(rim[(i + d) % count]);
        (side(count / 8) + side(count - count / 8)) / 2 - i32::from(rim[i])
    });
    let hollow = hollow.max().unwrap_or(0) * 100 / 255;
    let parts = [
        OrganelleKind::Beater,
        OrganelleKind::Retort,
        OrganelleKind::Garner,
        OrganelleKind::Ember,
    ]
    .map(|kind| {
        recipe
            .organelles()
            .iter()
            .filter(|o| o.kind == kind)
            .count()
    });
    format!("long {long:3} %, hollow {hollow:2} %, parts {parts:?}")
}

fn main() {
    let args: Vec<u64> = std::env::args().skip(1).flat_map(|a| a.parse()).collect();
    let arg = |i: usize, usual| args.get(i).copied().unwrap_or(usual);
    let (site, first, last) = (arg(0, 1) as u8, arg(1, 1), arg(2, 20));
    for seed in first..=last {
        let pond = Pond::draw(seed, SiteModifiers::for_site(site), &presets::player(), 3);
        println!("seed {seed}, site {site}, {} species", pond.species.len());
        for s in &pond.species {
            println!(
                "  tier {} x{:3} grown {:3} {:8} {:5} matter {} shade {:4} {:11} pace {:3} {}",
                s.tier,
                s.count,
                s.elders.unwrap_or(0),
                format!("{:?}", s.plan),
                format!("{:?}", s.manner.grouping),
                s.matter,
                s.shade,
                format!("{:?}", s.manner.temperament),
                s.manner.pace,
                body(&s.recipe)
            );
        }
        for r in &pond.rivals {
            println!(
                "  {:8} hue {} depth {:4} {}",
                r.name,
                r.hue,
                r.depth,
                body(&r.recipe)
            );
        }
    }
}
