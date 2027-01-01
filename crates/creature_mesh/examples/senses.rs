//! Sens des plans de corps et des chasseuses, puis d'une héritière dont on déplace les yeux :
//! `cargo run -p creature_mesh --example senses`.

use creature_core::cell::presets;
use creature_core::{trame_lines, Capabilities, LineKind};
use creature_mesh::{compose, families, TrameChoices};
use std::time::Instant;

fn main() {
    let [fan, slab, stilts, beads] = families::all().unwrap();
    let cell = presets::player();
    let heir = families::heir(&cell).unwrap().1;
    for (name, recipe) in [
        ("fan", &fan),
        ("slab", &slab),
        ("stilts", &stilts),
        ("beads", &beads),
        ("heir", &heir),
        ("hunter", &families::hunter().unwrap()),
        ("ambusher", &families::ambusher().unwrap()),
        ("plunger", &families::plunger().unwrap()),
    ] {
        let start = Instant::now();
        let c = Capabilities::of(recipe);
        println!("{name:<9}{:?} ({:?})", c.senses, start.elapsed());
    }
    for line in trame_lines(&heir) {
        for point in line.points.iter().step_by(4) {
            let mut choices = TrameChoices::default();
            if line.kind == LineKind::Ventral {
                choices.mouth = Some(point.place);
            } else {
                (choices.eyes, choices.eye_pairs) = (Some(point.place), 2);
            }
            let s = Capabilities::of(&compose(&cell, &choices).unwrap()).senses;
            println!("{:?} {:?} {s:?}", line.kind, point.place);
        }
    }
}
