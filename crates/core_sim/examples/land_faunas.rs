//! Writes sixty real faunas as test data for the land mode of `eco_sim` (spec 018, E7-1a).
//!
//! `cargo run --release -p core_sim --example land_faunas -- crates/eco_sim/tests/data/faunas.txt`
//! Planets 1 to 20, three birthplaces each, one to two minutes. The first line dates the file; the format
//! is read by `eco_sim/tests/data/mod.rs`. More words are other players, by their mass in grams instead
//! of [`HEIR_G`]; with several, each has its file, named after it.

use core_sim::fauna::{
    births, provinces, Fauna, Province, BEARS_HEAT, BEARS_HEIGHT, BEARS_WATER, COLUMNS,
    FAUNA_VERSION, ICE_BELOW, LEAST_LAND, PROVINCES,
};
use core_sim::planet::{WorldMap, PLANET_VERSION};
use std::fmt::Write;

const PLANETS: u64 = 20;
/// Between two seeds drawn on one planet.
const SEEDS_APART: u64 = 10;
/// Planets built side by side.
const SIDE_BY_SIDE: u64 = 4;
/// Mass of an ordinary heir of the cell.
const HEIR_G: u64 = 18_000;

fn main() {
    let path = std::env::args().nth(1).expect("the file to write");
    let mut masses: Vec<u64> = std::env::args()
        .skip(2)
        .map(|word| word.parse().expect("a mass in grams"))
        .collect();
    if masses.is_empty() {
        masses.push(HEIR_G);
    }
    let masses = &masses[..];
    let parts: Vec<Vec<String>> = std::thread::scope(|scope| {
        let part = PLANETS / SIDE_BY_SIDE;
        let hands: Vec<_> = (0..SIDE_BY_SIDE)
            .map(|k| scope.spawn(move || draw(k * part + 1..=(k + 1) * part, masses)))
            .collect();
        (hands.into_iter())
            .map(|hand| hand.join().expect("the planets"))
            .collect()
    });
    for (k, player_g) in masses.iter().enumerate() {
        let mut file = format!("V {PLANET_VERSION} {FAUNA_VERSION} {player_g}\n");
        file.extend(parts.iter().map(|part| part[k].as_str()));
        let path = match masses.len() {
            1 => path.clone(),
            _ => format!("{path}.{player_g}"),
        };
        std::fs::write(path, file).expect("the file is writable");
    }
}

/// The faunas of some planets, for each player.
fn draw(planets: std::ops::RangeInclusive<u64>, masses: &[u64]) -> Vec<String> {
    let mut files = vec![String::new(); masses.len()];
    for planet in planets {
        let world = WorldMap::generate(planet);
        let map = provinces(&world);
        let places = births(&world);
        for turn in 0..3 {
            let seed = planet + turn * SEEDS_APART;
            let birth = places[(planet + turn * 3) as usize % places.len()].1;
            let fauna = Fauna::draw(seed, &map, birth).expect("a birthplace on land");
            for (file, &player_g) in files.iter_mut().zip(masses) {
                writeln!(file, "F {planet} {seed}").unwrap();
                write_fauna(file, &map, &fauna, player_g);
            }
        }
    }
    files
}

/// Neighbours reached on foot whose climate one species can bear, one bit each.
fn passable(map: &[Province; PROVINCES], a: usize) -> u32 {
    let east = |p: usize| p / COLUMNS * COLUMNS + (p + 1) % COLUMNS;
    let joined = |a: usize, b: usize| {
        let eastward = |a: usize, b: usize| east(a) == b && map[a].by_land[0];
        let southward = |a: usize, b: usize| a + COLUMNS == b && map[a].by_land[1];
        eastward(a, b) || eastward(b, a) || southward(a, b) || southward(b, a)
    };
    (0..PROVINCES)
        .filter(|&b| {
            let (one, other) = (&map[a], &map[b]);
            one.land > 0
                && other.land > 0
                && joined(a, b)
                && (one.temperature - other.temperature).abs() <= BEARS_HEAT
                && (one.water - other.water).abs() <= BEARS_WATER
                && (one.altitude - other.altitude).abs() <= BEARS_HEIGHT
        })
        .fold(0, |set, b| set | (1 << b))
}

fn write_fauna(out: &mut String, map: &[Province; PROVINCES], fauna: &Fauna, player_g: u64) {
    for (p, province) in map.iter().enumerate() {
        let next = passable(map, p);
        let rich = province.land >= LEAST_LAND && province.temperature >= ICE_BELOW && next != 0;
        let full = p == fauna.birth || rich || fauna.living_in(p).count() >= 4;
        writeln!(
            out,
            "P {} {} {} {} {next:x} {}",
            province.land,
            province.temperature,
            province.water,
            province.light,
            u8::from(full)
        )
        .unwrap();
    }
    for species in &fauna.species {
        let t = species.traits(species.start, player_g);
        let kept = if species.paced {
            1_u32 << fauna.birth
        } else {
            0
        };
        writeln!(
            out,
            "S {} {} {} {} {} {} {} {:x} {kept:x}",
            species.diet as u8,
            t.size,
            t.speed,
            t.defence,
            t.tempo,
            t.flesh,
            t.light,
            species.range
        )
        .unwrap();
    }
}
