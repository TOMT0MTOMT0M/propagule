//! Parts des biomes et longueur de leurs traversées :
//! `cargo run --release -p core_sim --example biome_walks -- <graine>…`
//!
//! Une traversée est une suite de cases du même biome sur une ligne est-ouest ou nord-sud. Le
//! littoral, le marais et le volcan ne la coupent pas s'ils font moins de 400 m. La longueur donnée
//! est celle où l'on se trouve, en marchant au hasard : chaque suite compte pour sa longueur.

use core_sim::planet::grid::{CELLS, COLUMNS, ROWS};
use core_sim::planet::{Biome, Water, WorldMap};

const SHORT: usize = 8;

fn runs(map: &WorldMap, line: impl Iterator<Item = usize>, out: &mut [Vec<usize>; 12]) {
    let (mut kind, mut long, mut gap) = (None, 0, 0);
    let mut close = |kind: Option<Biome>, long: usize| {
        if let (Some(kind), 3..) = (kind, long) {
            out[kind as usize].push(long);
        }
    };
    for cell in line {
        let dry = map.waters()[cell] != Water::Sea;
        let here = map.biomes()[cell];
        let thin = matches!(here, Biome::Coast | Biome::Marsh | Biome::Volcanic);
        if dry && kind == Some(here) {
            (long, gap) = (long + gap + 1, 0);
        } else if dry && thin && kind.is_some() && gap < SHORT {
            gap += 1;
        } else {
            close(kind, long);
            (kind, long, gap) = (dry.then_some(here), 1, 0);
        }
    }
    close(kind, long);
}

fn main() {
    let seeds: Vec<u64> = std::env::args()
        .skip(1)
        .filter_map(|text| text.parse().ok())
        .collect();
    let (mut shares, mut walks) = ([0usize; 12], [const { Vec::new() }; 12]);
    let (mut heads, mut land) = ([0usize; 12], 0);
    for seed in &seeds {
        let map = WorldMap::generate(*seed);
        for cell in (0..CELLS).filter(|&cell| map.waters()[cell] != Water::Sea) {
            shares[map.biomes()[cell] as usize] += 1;
            land += 1;
        }
        for row in 0..ROWS {
            runs(&map, (0..COLUMNS).map(|x| row * COLUMNS + x), &mut walks);
        }
        for column in 0..COLUMNS {
            runs(&map, (0..ROWS).map(|y| y * COLUMNS + column), &mut walks);
        }
        for province in map.provinces().iter().filter(|p| p.land > 0) {
            heads[province.biome as usize] += 1;
        }
    }
    for biome in Biome::ALL {
        let k = biome as usize;
        let total: usize = walks[k].iter().sum::<usize>().max(1);
        let part = |test: &dyn Fn(usize) -> bool| {
            walks[k].iter().filter(|&&n| test(n)).sum::<usize>() * 100 / total
        };
        let mean = walks[k].iter().map(|n| n * n).sum::<usize>() * 48 / total;
        println!(
            "{biome:?};{:.1};{};{mean};{};{}",
            shares[k] as f64 * 100.0 / land as f64,
            heads[k],
            part(&|n| n * 48 < 2_000),
            part(&|n| n * 48 > 6_000)
        );
    }
    println!("graines {seeds:?} : biome;part %;provinces;traversée moyenne m;% sous 2 km;% au-dessus de 6 km");
}
