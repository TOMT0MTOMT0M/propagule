//! Des vasques vues de haut, sur le sol fini : `cargo run --release -p core_sim --example basins_view
//! -- <fichier.pgm> <graine>:<rang de naissance>:<combien>…`. Une vignette de 24 m par vasque, 5 cm
//! par point : gris de 128 au niveau de l'eau, plus sombre dessous, plus clair dessus (4 mm par ton).

use core_sim::planet::basins_near;
use core_sim::planet::height::Ground;
use std::io::Write;

const PIXELS: i64 = 480;
const PIXEL_MM: i64 = 50;

fn main() -> std::io::Result<()> {
    let mut args = std::env::args().skip(1);
    let path = args.next().expect("un fichier");
    let mut rows = Vec::new();
    for wanted in args {
        let parts: Vec<u64> = wanted
            .split(':')
            .map(|part| part.parse().unwrap())
            .collect();
        let [seed, birth, count] = parts[..] else {
            panic!("graine:naissance:combien");
        };
        let ground = Ground::world(seed);
        let (key, near) = ground.map().birthplaces()[birth as usize];
        let near = basins_near(&ground, ground.landing(near), 3_000_000);
        for basin in near.iter().take(count as usize) {
            println!("graine {seed} {key} {basin:?}");
            let half = PIXELS / 2 * PIXEL_MM;
            let (x, y) = (i64::from(basin.at.x) - half, i64::from(basin.at.y) - half);
            let mut zone = ground.zone((x, y), (x + 2 * half, y + 2 * half));
            for k in 0..PIXELS * PIXELS {
                let place = (x + k % PIXELS * PIXEL_MM, y + k / PIXELS * PIXEL_MM);
                let over = zone.height_mm(place.0, place.1) - basin.level_mm;
                rows.push((128 + over.div_euclid(4)).clamp(0, 255) as u8);
            }
        }
    }
    let tall = rows.len() as i64 / PIXELS;
    let mut file = std::fs::File::create(path)?;
    write!(file, "P5\n{PIXELS} {tall}\n255\n")?;
    file.write_all(&rows)
}
