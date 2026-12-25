//! Images et relevé de la carte du monde :
//! `cargo run --release -p core_sim --example planet_image -- <graine> <dossier>`.
//!
//! Écrit `a_biomes.ppm`, `b_altitudes.ppm`, `c_pentes.ppm`, `d_pilote.ppm`, `lieux.csv` (place des
//! lieux dans a et d, en pixels, et son climat), `l0.ppm` à `l9.ppm` (2 km autour de chaque lieu) et
//! `releve.txt`.

mod paint;
mod report;

use core_sim::planet::grid::{CELL_MM, COLUMNS, ROWS};
use core_sim::planet::{Water, WorldMap, DEPTH_MM, WIDTH_MM};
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
    let places = map.birthplaces();
    let (left, top) = varied_square(&map);
    let pilot = View {
        left,
        top,
        pixel: 4_000,
        wide: 1_344,
        tall: 1_344,
    };
    paint::biomes(&map, &planet).save(&folder.join("a_biomes.ppm"))?;
    paint::altitudes(&map, &planet).save(&folder.join("b_altitudes.ppm"))?;
    paint::slopes(&map, &planet).save(&folder.join("c_pentes.ppm"))?;
    paint::biomes(&map, &pilot).save(&folder.join("d_pilote.ppm"))?;

    let mut table = String::from("lieu,ax,ay,dx,dy,temperature,eau,biome,altitude\n");
    for (rank, (key, at)) in places.into_iter().enumerate() {
        let close = View {
            left: at.x - 1_024_000,
            top: at.y - 1_024_000,
            pixel: 4_000,
            wide: 512,
            tall: 512,
        };
        paint::biomes(&map, &close).save(&folder.join(format!("l{rank}.ppm")))?;
        let on = |view: &View, at: Vec2| {
            (
                (at.x - view.left) / view.pixel,
                (at.y - view.top) / view.pixel,
            )
        };
        let ((ax, ay), (dx, dy)) = (on(&planet, at), on(&pilot, at));
        let climate = map.climate_at(at);
        let _ = writeln!(
            table,
            "{key},{ax},{ay},{dx},{dy},{},{},{:?},{}",
            climate.temperature,
            climate.water,
            climate.biome,
            map.altitude_mm(at) / 1_000
        );
    }
    std::fs::write(folder.join("lieux.csv"), table)?;
    let text = report::write(&map, seconds);
    print!("{text}");
    std::fs::write(folder.join("releve.txt"), text)
}

/// Coin du carré de 5,4 km le plus varié : biomes, côte, dénivelé.
fn varied_square(map: &WorldMap) -> (i32, i32) {
    const WIDE: usize = 112;
    let score = |&(x, y): &(usize, usize)| {
        let (mut kinds, mut land, mut high) = ([0; 12], 0, 0);
        for k in 0..WIDE * WIDE {
            let cell = (y + k / WIDE) * COLUMNS + x + k % WIDE;
            if map.waters()[cell] != Water::Sea {
                land += 1;
                kinds[map.biomes()[cell] as usize] += 1;
                high = high.max(map.altitudes_mm()[cell] / 1_000);
            }
        }
        let many = kinds.iter().filter(|&&count| count > 250).count() as i32;
        let shore = 40 - (land * 100 / (WIDE * WIDE) as i32 - 65).abs();
        many * 12 + shore.min(25) + high.min(500) / 10
    };
    let steps = (60..ROWS - 60 - WIDE).step_by(20);
    let corners = steps.flat_map(|y| (0..COLUMNS - WIDE).step_by(20).map(move |x| (x, y)));
    let (x, y) = corners.max_by_key(score).unwrap_or((0, 60));
    (x as i32 * CELL_MM, y as i32 * CELL_MM)
}
