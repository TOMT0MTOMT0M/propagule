//! Ce que savent faire les plans de corps de `families` : `cargo run -p creature_mesh --example families`.

use creature_core::{Body, Capabilities};
use creature_mesh::{families, samples};

fn main() {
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
