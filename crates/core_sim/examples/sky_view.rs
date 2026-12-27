//! Le ciel d'une planète vu de haut, à trois heures d'écart :
//! `sky_view -- <dossier> [graine] [jour] [horloge en secondes]`. Écrit deux cartes PPM par heure :
//! `couverture` (blanc : couvert) et `chutes` (bleu : pluie, violet : neige, rouge : orage, orange :
//! brume), à regarder après tout réglage de `planet/sky.rs`.

use core_sim::planet::sky::{Moment, Sky, HOUR};
use core_sim::planet::{cell_at, Biome, Water, WorldMap, DEPTH_MM, WIDTH_MM};
use core_sim::Vec2;
use std::io::Write;

fn main() {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let number = |k: usize, or: u32| args.get(k).and_then(|a| a.parse().ok()).unwrap_or(or);
    let (seed, day, clock) = (number(1, 1), number(2, 12), number(3, 200));
    let map = WorldMap::generate(seed.into());
    let sky = Sky::new(&map);
    let (wide, tall) = (1_344, 672);
    for (k, hours) in [0, 3, 6].into_iter().enumerate() {
        let now = Moment::of(day, clock * 30).after(hours * HOUR);
        let mut cover = Vec::new();
        let mut falls = Vec::new();
        for j in 0..tall {
            for i in 0..wide {
                let at = Vec2 {
                    x: (i64::from(i) * i64::from(WIDTH_MM) / i64::from(wide)) as i32,
                    y: (i64::from(j) * i64::from(DEPTH_MM) / i64::from(tall)) as i32,
                };
                let w = sky.weather(&map, at, now, &[]);
                let c = (w.cover * 255 / 1_000) as u8;
                cover.extend([c, c, c]);
                let cell = cell_at(at);
                let ground: [i32; 3] = if map.waters()[cell] == Water::Sea {
                    [38, 56, 84]
                } else {
                    match map.biomes()[cell] {
                        Biome::Ice => [214, 224, 232],
                        Biome::Tundra => [150, 150, 130],
                        Biome::Taiga => [52, 84, 66],
                        Biome::TemperateForest => [66, 112, 52],
                        Biome::Rainforest => [24, 88, 34],
                        Biome::Grassland => [140, 158, 80],
                        Biome::Maquis => [128, 126, 70],
                        Biome::Savanna => [180, 160, 80],
                        Biome::Desert => [220, 190, 130],
                        Biome::Marsh => [60, 100, 90],
                        Biome::Coast => [200, 190, 150],
                        Biome::Volcanic => [90, 60, 60],
                    }
                };
                let lay = |base: [i32; 3], over: [i32; 3], part: i32| -> [i32; 3] {
                    std::array::from_fn(|n| base[n] + (over[n] - base[n]) * part / 1_000)
                };
                let mut color = lay(ground, [235, 235, 240], w.cover * 6 / 10);
                color = lay(color, [255, 200, 120], w.fog);
                color = lay(color, [20, 70, 220], (w.rain * 2).min(1_000));
                color = lay(color, [190, 90, 220], (w.snowfall * 2).min(1_000));
                color = lay(color, [255, 40, 30], w.storm);
                falls.extend(color.map(|v| v as u8));
            }
        }
        for (name, pixels) in [("couverture", cover), ("chutes", falls)] {
            let path = format!("{}/{name}-g{seed}-j{day}-{k}-plus{hours}h.ppm", args[0]);
            let mut file = std::fs::File::create(path).unwrap();
            writeln!(file, "P6 {wide} {tall} 255").unwrap();
            file.write_all(&pixels).unwrap();
        }
    }
}
