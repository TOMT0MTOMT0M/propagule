//! Ce qu'on voit en naissant : `cargo run --release -p core_sim --example outlooks -- <graine> <dossier>`.
//!
//! Pour chaque lieu, un carré de 1,2 km centré sur la naissance, en 1 025² points : hauteurs du sol
//! fini (`h<rang>.f32`, mètres), surface des lacs (`e<rang>.f32`, −1 000 à sec) et biome
//! (`b<rang>.u8`). Le cap et le sujet s'écrivent sur la sortie.

use core_sim::planet::height::Ground;
use core_sim::planet::{cell_at, WIDTH_MM};
use core_sim::Vec2;

const SIDE: i64 = 1_200_000;
const POINTS: i64 = 1_024;

fn main() -> std::io::Result<()> {
    let mut args = std::env::args().skip(1);
    let seed = args.next().and_then(|text| text.parse().ok()).unwrap_or(1);
    let folder = std::path::PathBuf::from(args.next().unwrap_or_else(|| ".".into()));
    std::fs::create_dir_all(&folder)?;
    let ground = Ground::world(seed);
    let map = ground.map();
    let views = map.outlooks();
    for (rank, (key, place)) in map.birthplaces().into_iter().enumerate() {
        let at = ground.landing(place);
        let (mut high, mut wet, mut kinds) = (Vec::new(), Vec::new(), Vec::new());
        for j in 0..=POINTS {
            for i in 0..=POINTS {
                let part = |k: i64| k * SIDE / POINTS - SIDE / 2;
                let (x, y) = (i64::from(at.x) + part(i), i64::from(at.y) + part(j));
                let spot = Vec2 {
                    x: x.rem_euclid(i64::from(WIDTH_MM)) as i32,
                    y: y as i32,
                };
                let lake = map.lake_level_mm(cell_at(spot)).unwrap_or(-1_000_000);
                high.extend((ground.height_mm(x, y) as f32 / 1_000.0).to_le_bytes());
                wet.extend((lake as f32 / 1_000.0).to_le_bytes());
                kinds.push(map.climate_at(spot).biome as u8);
            }
        }
        std::fs::write(folder.join(format!("h{rank}.f32")), high)?;
        std::fs::write(folder.join(format!("e{rank}.f32")), wet)?;
        std::fs::write(folder.join(format!("b{rank}.u8")), kinds)?;
        let view = views[rank];
        let (dx, dy) = (view.at.x - place.x, view.at.y - place.y);
        let far = (i64::from(dx).pow(2) + i64::from(dy).pow(2)).isqrt() / 1_000;
        println!("{rank};{key};{:?};{};{far}", view.subject, view.heading);
    }
    Ok(())
}
