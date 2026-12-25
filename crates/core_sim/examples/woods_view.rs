//! Le semis vu de dessus : trois carrés de 2 km choisis par le programme, relief ombré, un point par
//! arbre et par arbuste (un pixel vaut un mètre), et le milieu de chacun de près (cinq pixels par
//! mètre, 400 m de côté).
//! `cargo run --release -p core_sim --example woods_view -- <graine> <dossier>`
//!
//! Écrit `gorge.ppm`, `limite.ppm`, `maquis.ppm`, les mêmes avec `_pres`, et imprime la place de chacun, en mètres dans le
//! monde : le coin nord-ouest, puis un point où poser la caméra.

use std::path::Path;
use std::sync::atomic::AtomicBool;
use std::time::Instant;

use core_sim::planet::height::{Ground, Ring, POINTS};
use core_sim::planet::lakes::Lakes;
use core_sim::planet::{cell_at, Biome, WallKind, Water, WorldMap, DEPTH_MM, WIDTH_MM};
use core_sim::woods::{Port, Species, Woods};
use core_sim::Vec2;

const SIDE: i64 = 2_000;
const TILE: i64 = 768;
const CELL: i64 = 48;

struct Sheet {
    side: i64,
    pixels: Vec<[f32; 3]>,
}

impl Sheet {
    fn dot(&mut self, x: f32, y: f32, radius: f32, color: [f32; 3], strength: f32) {
        let reach = radius.ceil() as i64;
        for j in y as i64 - reach..=y as i64 + reach {
            for i in x as i64 - reach..=x as i64 + reach {
                let far = (i as f32 + 0.5 - x).hypot(j as f32 + 0.5 - y);
                let part = (radius + 0.5 - far).clamp(0.0, 1.0) * strength;
                if part > 0.0 && (0..self.side).contains(&i) && (0..self.side).contains(&j) {
                    let pixel = &mut self.pixels[(j * self.side + i) as usize];
                    for (to, from) in pixel.iter_mut().zip(color) {
                        *to += (from - *to) * part;
                    }
                }
            }
        }
    }
}

fn color(species: Species) -> [f32; 3] {
    match species {
        Species::Spruce => [18.0, 74.0, 58.0],
        Species::ScotsPine => [196.0, 98.0, 38.0],
        Species::Birch => [238.0, 214.0, 72.0],
        Species::Beech => [96.0, 168.0, 40.0],
        Species::Oak => [28.0, 98.0, 24.0],
        Species::HolmOak => [30.0, 60.0, 20.0],
        Species::AleppoPine => [214.0, 84.0, 34.0],
        Species::Juniper => [92.0, 130.0, 158.0],
        Species::Bilberry => [150.0, 120.0, 172.0],
        Species::Hazel => [176.0, 190.0, 110.0],
        Species::Holly => [110.0, 150.0, 120.0],
        Species::Lentisk => [122.0, 146.0, 76.0],
        Species::Arbutus => [146.0, 160.0, 66.0],
        Species::TreeHeath => [160.0, 138.0, 96.0],
        Species::Cistus => [204.0, 190.0, 200.0],
        Species::Lavender => [172.0, 150.0, 214.0],
    }
}

/// Un carré de 2 km dont le coin nord-ouest est (`left`, `top`), en mètres, puis son milieu.
fn paint(ground: &Ground<WorldMap>, woods: &Woods, (left, top): (i64, i64), file: &Path) {
    square(ground, woods, (left, top), (SIDE, 1), file);
    let near = file.with_file_name(format!(
        "{}_pres.ppm",
        file.file_stem().unwrap_or_default().to_string_lossy()
    ));
    square(ground, woods, (left + 800, top + 800), (400, 5), &near);
}

/// `side` : côté en mètres ; `fine` : pixels par mètre.
fn square(
    ground: &Ground<WorldMap>,
    woods: &Woods,
    (left, top): (i64, i64),
    (side, fine): (i64, i64),
    file: &Path,
) {
    let map = ground.map();
    let lakes = Lakes::shared(map);
    let mut sheet = Sheet {
        side: side * fine,
        pixels: vec![[0.0; 3]; (side * side * fine * fine) as usize],
    };
    let stop = AtomicBool::new(false);
    let (mut trees, mut shrubs, mut slowest) = (0, 0, 0);
    let mut plants = Vec::new();
    for cy in top.div_euclid(TILE)..=(top + side - 1).div_euclid(TILE) {
        for cx in left.div_euclid(TILE)..=(left + side - 1).div_euclid(TILE) {
            let tile = ground
                .tile(Ring::Middle, cx, cy, &stop)
                .expect("personne n'arrête ce calcul");
            let start = Instant::now();
            let sown = woods.sow(
                map,
                cx,
                cy,
                &tile.heights,
                |x, y| ground.height_mm(x, y),
                |x, y| lakes.level_mm(ground, x, y),
            );
            slowest = slowest.max(start.elapsed().as_millis());
            let (dx, dy) = (cx * TILE - left, cy * TILE - top);
            for j in 0..TILE * fine {
                for i in 0..TILE * fine {
                    let (px, py) = (dx * fine + i, dy * fine + j);
                    if !(0..side * fine).contains(&px) || !(0..side * fine).contains(&py) {
                        continue;
                    }
                    let (x, y) = (px / fine, py / fine);
                    // Le point du pas de 1,5 m juste avant ; le dernier est celui du voisin.
                    let step = |k: i64| (k * 2 / 3 / fine) as usize;
                    let at = step(j) * POINTS + step(i);
                    let h = &tile.heights;
                    let (ex, ey) = ((h[at + 1] - h[at]) / 1.5, (h[at + POINTS] - h[at]) / 1.5);
                    let lean = ex.hypot(ey);
                    let light = (0.6 * ex + 0.45 * ey + 0.75) / (1.0 + lean * lean).sqrt();
                    let mut soil = [206.0, 196.0, 172.0];
                    let place = Vec2 {
                        x: ((left + x) * 1_000).rem_euclid(WIDTH_MM.into()) as i32,
                        y: ((top + y) * 1_000) as i32,
                    };
                    if lean > 1.11 {
                        soil = [150.0, 60.0, 50.0];
                    } else if h[at] < 0.0 {
                        soil = [40.0, 80.0, 130.0];
                    } else if matches!(map.waters()[cell_at(place)], Water::River | Water::Lake) {
                        soil = [90.0, 150.0, 200.0];
                    }
                    sheet.pixels[(py * side * fine + px) as usize] =
                        soil.map(|c: f32| c * light.clamp(0.15, 1.2));
                }
            }
            let place = |p: core_sim::woods::Plant| (p.x + dx as f32, p.z + dy as f32, p);
            plants.extend(sown.into_iter().map(place));
        }
    }
    // Les arbustes dessous, pâles ; les arbres au diamètre de leur houppier.
    for pass in [false, true] {
        for (x, y, plant) in &plants {
            let species = plant.species();
            if species.is_tree() != pass {
                continue;
            }
            if (0.0..side as f32).contains(x) && (0.0..side as f32).contains(y) {
                trees += usize::from(pass);
                shrubs += usize::from(!pass);
            }
            let dead = plant.port() == Port::Dead;
            let hue = if dead { [120.0; 3] } else { color(species) };
            let size = match plant.port() {
                Port::Young => 0.9,
                Port::Dead => 1.0,
                _ if matches!(species, Species::Beech | Species::Oak) => 2.6,
                _ => 1.8,
            };
            let (x, y, px) = (x * fine as f32, y * fine as f32, fine as f32);
            if pass {
                sheet.dot(x, y, size * plant.scale * px, hue, 0.95);
            } else {
                sheet.dot(x, y, 0.7 * px, hue, 0.8);
            }
        }
    }
    let mut image = format!("P6\n{0} {0}\n255\n", side * fine).into_bytes();
    let level = |c: f32| c.clamp(0.0, 255.0) as u8;
    image.extend(sheet.pixels.iter().flat_map(|p| p.map(level)));
    std::fs::write(file, image).expect("image non écrite");
    println!(
        "{} : coin ({left}, {top}) m, centre ({}, {}) m, {trees} arbres, {shrubs} arbustes, semis d'un morceau {slowest} ms au plus",
        file.display(),
        left + side / 2,
        top + side / 2
    );
}

/// Le carré, centré sur une case de la carte, qui a la meilleure note.
fn best(map: &WorldMap, score: impl Fn(&dyn Fn(i64, i64) -> usize) -> i64) -> (i64, i64) {
    let (columns, rows) = (i64::from(WIDTH_MM) / 48_000, i64::from(DEPTH_MM) / 48_000);
    let half = SIDE / CELL / 2;
    let mut found = (i64::MIN, 0, 0);
    for row in (half + 1..rows - half - 1).step_by(6) {
        for column in (0..columns).step_by(6) {
            let at = |dx: i64, dy: i64| {
                ((row + dy) * columns + (column + dx).rem_euclid(columns)) as usize
            };
            let note = score(&at);
            if note > found.0 {
                found = (note, column, row);
            }
        }
    }
    assert_eq!(map.biomes().len() as i64, columns * rows);
    (found.1 * CELL - SIDE / 2, found.2 * CELL - SIDE / 2)
}

fn main() {
    let mut args = std::env::args().skip(1);
    let seed = args.next().and_then(|a| a.parse().ok()).unwrap_or(1);
    let folder = args.next().unwrap_or_else(|| ".".into());
    let folder = Path::new(&folder);
    let ground = Ground::world(seed);
    let map = ground.map();
    let start = Instant::now();
    let woods = Woods::new(seed);
    println!("bruits prêts en {} ms", start.elapsed().as_millis());
    let half = SIDE / CELL / 2;
    let count = |at: &dyn Fn(i64, i64) -> usize, test: &dyn Fn(usize) -> bool| {
        let cells = (0..4 * half * half).map(|k| at(k % (2 * half) - half, k / (2 * half) - half));
        cells.filter(|cell| test(*cell)).count() as i64
    };
    let is = |wanted: Biome| move |cell: usize| map.biomes()[cell] == wanted;

    // La gorge la mieux entourée de bois, au milieu de son tracé, loin de la toundra.
    let around = |wall: &core_sim::planet::Wall| {
        let at = wall.posts[wall.posts.len() / 2].at;
        let near = (-8..=8).flat_map(|dy| (-8..=8).map(move |dx| [dx * 48_000, dy * 48_000]));
        near.map(|[dx, dy]| Vec2 {
            x: (at[0] + dx).rem_euclid(WIDTH_MM.into()) as i32,
            y: (at[1] + dy) as i32,
        })
        .filter(|place| {
            let climate = map.climate_at(*place);
            let wood = [Biome::Taiga, Biome::TemperateForest, Biome::Rainforest];
            climate.temperature > 28 && wood.contains(&climate.biome)
        })
        .count()
    };
    let gorge = map
        .walls()
        .iter()
        .filter(|wall| wall.kind == WallKind::Gorge)
        .max_by_key(|wall| (around(wall) + wall.posts.len() / 2, wall.posts.len()))
        .expect("une gorge");
    let [x, y] = gorge.posts[gorge.posts.len() / 2].at;
    let corner = (x / 1_000 - SIDE / 2, y / 1_000 - SIDE / 2);
    paint(&ground, &woods, corner, &folder.join("gorge.ppm"));

    let corner = best(map, |at| {
        let (taiga, tundra) = (count(at, &is(Biome::Taiga)), count(at, &is(Biome::Tundra)));
        let rise = (map.altitudes_mm()[at(0, -half)] - map.altitudes_mm()[at(0, half)]).abs();
        taiga.min(tundra) * 1_000 + i64::from(rise / 1_000)
    });
    paint(&ground, &woods, corner, &folder.join("limite.ppm"));

    let corner = best(map, |at| count(at, &is(Biome::Maquis)));
    paint(&ground, &woods, corner, &folder.join("maquis.ppm"));
}
