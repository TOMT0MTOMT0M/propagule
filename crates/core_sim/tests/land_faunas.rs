//! The land mode of `eco_sim` is judged on faunas written once in a file. `eco_sim` cannot see that the
//! map or the draw has changed since; this can.

use core_sim::fauna::FAUNA_VERSION;
use core_sim::planet::PLANET_VERSION;

#[test]
fn the_faunas_of_the_land_mode_are_those_of_today() {
    let file = include_str!("../../eco_sim/tests/data/faunas.txt");
    assert_eq!(
        file.lines().next().unwrap_or_default(),
        format!("V {PLANET_VERSION} {FAUNA_VERSION} 18000"),
        "the map or the draw has changed. Write the faunas again, then run the tests of eco_sim: \
         cargo run --release -p core_sim --example land_faunas -- crates/eco_sim/tests/data/faunas.txt"
    );
}
