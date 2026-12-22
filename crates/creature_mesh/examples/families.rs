//! Ce que savent faire les plans de corps de `families` : `cargo run -p creature_mesh --example families`.

use creature_core::cell::{presets, random_cell};
use creature_core::{Body, Capabilities};
use creature_mesh::{families, samples};

fn main() {
    println!(
        "hunter {:?}",
        Capabilities::of(&families::hunter().unwrap()).ground
    );
    let mut cells = vec![presets::player()];
    cells.extend((0..12).map(random_cell));
    for cell in &cells {
        let (family, body) = families::heir(cell).unwrap();
        let c = Capabilities::of(&body);
        println!(
            "heir {family}: {} g, sprint {}, jump {}, fly {:?} {:?}, dive {}",
            c.mass_g,
            c.ground.sprint_mm_s,
            c.jump.height_mm,
            c.flight.mode,
            c.wings.flap_ms,
            c.swim.dive_mm_s
        );
    }
    let old = samples::all().unwrap().into_iter();
    for (name, recipe) in [
        "quadruped",
        "biped",
        "hexapod",
        "fan",
        "slab",
        "stilts",
        "beads",
    ]
    .iter()
    .zip(old.chain(families::all().unwrap()))
    {
        let c = Capabilities::of(&recipe);
        let b = Body::of(&recipe);
        println!(
            "{name:<10} {} g, {} legs {} mm, walk {} cruise {} sprint {}, jump {} mm, fragile {}, muscle {} pm (stance {}, flight {})",
            c.mass_g, c.ground.legs, c.ground.leg_length_mm, c.ground.walk_mm_s, c.ground.cruise_mm_s,
            c.ground.sprint_mm_s, c.jump.height_mm, c.ground.fragile, b.share_pm(&b.muscle),
            b.share_pm(&b.stance), b.share_pm(&b.flight),
        );
        println!(
            "           {:?}\n           {:?}\n           {:?}, dig {:?}",
            c.flight, c.wings, c.swim, c.dig
        );
    }
}
