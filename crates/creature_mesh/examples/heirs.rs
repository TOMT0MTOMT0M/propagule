//! Vitesses de l'héritière et de la Coureuse : `cargo run -p creature_mesh --example heirs`.

use creature_core::cell::{presets, random_cell};
use creature_core::Capabilities;
use creature_mesh::samples;

fn main() {
    let show = |name: &str, recipe: &creature_core::Recipe| {
        let c = Capabilities::of(recipe);
        println!(
            "{name:<12}{:>6} g, leg {} mm, walk {}, cruise {}, sprint {} for {:?} ms, jump {} mm, swim {} mm/s",
            c.mass_g, c.ground.leg_length_mm, c.ground.walk_mm_s, c.ground.cruise_mm_s,
            c.ground.sprint_mm_s, c.ground.sprint_ms, c.jump.height_mm, c.swim.surface_mm_s,
        );
    };
    show("hunter", &samples::hunter().unwrap());
    show("heir", &samples::heir(&presets::player()).unwrap());
    for seed in 1..9 {
        show("heir (seed)", &samples::heir(&random_cell(seed)).unwrap());
    }
}
