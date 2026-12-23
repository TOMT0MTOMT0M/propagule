//! Images et relevé de la carte du monde :
//! `cargo run --release -p core_sim --example planet_image -- <graine> <dossier>`.
//!
//! Écrit `a_biomes.ppm`, `b_altitudes.ppm`, `c_pentes.ppm`, `d_pilote.ppm`, `lieux.csv` (place des
//! lieux dans a et d, en pixels) et `releve.txt`.

mod paint;
mod report;

use core_sim::planet::{birthplaces, WorldMap, DEPTH_MM, WIDTH_MM};
use core_sim::Vec2;
use paint::View;
use std::fmt::Write as _;
use std::path::Path;
use std::time::Instant;

fn main() -> std::io::Result<()> {
    let mut args = std::env::args().skip(1);
    let seed = args.next().and_then(|text| text.parse().ok()).unwrap_or(1);
    let folder = args.next().unwrap_or_else(|| ".".into());
    let folder = Path::new(&folder);
    std::fs::create_dir_all(folder)?;

    let clock = Instant::now();
    let map = WorldMap::generate(seed);
    let seconds = clock.elapsed().as_secs_f64();

    let planet = View {
        left: 0,
        top: 0,
        pixel: WIDTH_MM / 2_688,
        wide: 2_688,
        tall: 1_344,
    };
    assert_eq!(planet.pixel * planet.tall as i32, DEPTH_MM);
    // Région pilote : carré de 5,4 km autour du milieu de `meltwater_pool` et `red_pit`.
    let places = birthplaces();
    let (north, south) = (places[1].1, places[2].1);
    let pilot = View {
        left: (north.x + south.x) / 2 - 2_688_000,
        top: (north.y + south.y) / 2 - 2_688_000,
        pixel: 4_000,
        wide: 1_344,
        tall: 1_344,
    };
    paint::biomes(&map, &planet).save(&folder.join("a_biomes.ppm"))?;
    paint::altitudes(&map, &planet).save(&folder.join("b_altitudes.ppm"))?;
    paint::slopes(&map, &planet).save(&folder.join("c_pentes.ppm"))?;
    paint::biomes(&map, &pilot).save(&folder.join("d_pilote.ppm"))?;

    let mut table = String::from("lieu,ax,ay,dx,dy\n");
    for (key, at) in places {
        let on = |view: &View, at: Vec2| {
            (
                (at.x - view.left) / view.pixel,
                (at.y - view.top) / view.pixel,
            )
        };
        let ((ax, ay), (dx, dy)) = (on(&planet, at), on(&pilot, at));
        let _ = writeln!(table, "{key},{ax},{ay},{dx},{dy}");
    }
    std::fs::write(folder.join("lieux.csv"), table)?;
    let text = report::write(&map, seconds);
    print!("{text}");
    std::fs::write(folder.join("releve.txt"), text)
}
