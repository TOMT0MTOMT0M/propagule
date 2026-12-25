//! Relevé chiffré de la carte (`releve.txt`).

use core_sim::planet::grid::{CELLS, COLUMNS, ROWS};
use core_sim::planet::{cell_at, Biome, Water, WorldMap, HARD_CLIMB, PLANET_VERSION};
use core_sim::Vec2;
use std::fmt::Write as _;

const KM2: f64 = 0.048 * 0.048;
const NAMES: [&str; 12] = [
    "banquise et glacier",
    "toundra",
    "taïga",
    "forêt tempérée",
    "forêt humide",
    "prairie et steppe",
    "maquis",
    "savane",
    "désert",
    "marais et mangrove",
    "littoral",
    "terre volcanique",
];
const STEPS: [f64; 9] = [0.0, 5.0, 10.0, 15.0, 20.0, 25.0, 30.0, 35.0, 45.0];

pub fn write(map: &WorldMap, seconds: f64) -> String {
    let mut out = String::new();
    let mut line = |text: String| {
        let _ = writeln!(out, "{text}");
    };
    let (water, height) = (map.waters(), map.altitudes_mm());
    let land: Vec<usize> = (0..CELLS).filter(|&c| water[c] != Water::Sea).collect();
    let share = |count: usize| count as f64 * 100.0 / land.len() as f64;
    let count = |kind: Water| water.iter().filter(|&&w| w == kind).count();
    line(format!(
        "Graine {}, PLANET_VERSION {PLANET_VERSION}, empreinte {:#018x}",
        map.seed(),
        map.fingerprint()
    ));
    line(format!("Durée de generate : {seconds:.2} s"));
    line(format!("Tirages : {}", map.draws()));
    line(format!(
        "Terres : {:.0} km² sur 2 081 ; lacs {:.1} km² ; rivières {:.1} % des cases de terre",
        land.len() as f64 * KM2,
        count(Water::Lake) as f64 * KM2,
        share(count(Water::River)),
    ));
    let floes = (0..CELLS)
        .filter(|&c| water[c] == Water::Sea && height[c] > 0)
        .count();
    line(format!(
        "Banquise sur la mer, hors terres : {:.0} km²",
        floes as f64 * KM2
    ));
    let top = land.iter().map(|&c| height[c]).max().unwrap_or(0);
    line(format!("Plus haut sommet : {} m", top / 1000));

    line("\nBiomes (part des terres, surface, largeur traversée d'est en ouest) :".into());
    for (index, biome) in Biome::ALL.into_iter().enumerate() {
        let cells = land.iter().filter(|&&c| map.biomes()[c] == biome).count();
        line(format!(
            "  {:<22} {:>5.1} %  {:>6.1} km²  {:>4.1} km",
            NAMES[index],
            share(cells),
            cells as f64 * KM2,
            chord(map, biome)
        ));
    }

    line("\nPentes entre cases de 48 m (part des terres) :".into());
    histogram(&mut line, &coarse_slopes(map, &land));
    line("Pentes de altitude_mm au pas de 12 m, un point sur sept :".into());
    histogram(&mut line, &fine_slopes(map, &land));

    let far = |limit: i32, dry: bool| {
        let chosen = |c: &&usize| {
            let biome = map.biomes()[**c];
            biome != Biome::Ice && dry == matches!(biome, Biome::Desert | Biome::Savanna)
        };
        let all = land.iter().filter(chosen).count().max(1);
        let near = land
            .iter()
            .filter(chosen)
            .filter(|&&c| map.fields().river_distance[c] * 48 <= limit * 100)
            .count();
        near as f64 * 100.0 / all as f64
    };
    line(format!(
        "\nEau douce de la carte (règle 12, hors glace) : {:.0} % des terres à 400 m au plus ; désert et savane, {:.0} % à 1 000 m",
        far(400, false),
        far(1_000, true)
    ));

    line("\nLieux :".into());
    let places = map.birthplaces();
    for (key, at) in places {
        let climate = map.climate_at(at);
        line(format!(
            "  {key:<17} {:>4} m, {:>5.1} °C, eau {:>3}, {}",
            map.altitude_mm(at) / 1000,
            f64::from(climate.temperature) * 0.8 - 20.0,
            climate.water,
            NAMES[climate.biome as usize]
        ));
    }
    line("\nÀ pied, sous 30°, nages de 200 m au plus (les trois lieux les plus proches) :".into());
    let mut reached = 0;
    for (key, at) in places {
        let reach = map.walk_from(cell_at(at), HARD_CLIMB);
        let mut others: Vec<(i32, &str)> = places
            .iter()
            .filter(|place| place.0 != key)
            .filter_map(|place| Some((reach.to(cell_at(place.1))?, place.0)))
            .collect();
        others.sort_unstable();
        reached = land.iter().filter(|&&c| reach.to(c).is_some()).count();
        let list: Vec<String> = others
            .iter()
            .take(3)
            .map(|(metres, name)| format!("{name} {:.1} km", f64::from(*metres) / 1000.0))
            .collect();
        line(format!(
            "  {key:<17} relié à {} lieux sur 9 : {}",
            others.len(),
            list.join(", ")
        ));
    }
    line(format!(
        "Terres accessibles à pied depuis les lieux : {:.1} %",
        share(reached)
    ));
    out
}

fn histogram(line: &mut impl FnMut(String), degrees: &[f64]) {
    let part = |low: f64, high: f64| {
        let inside = degrees.iter().filter(|&&d| d >= low && d < high).count();
        inside as f64 * 100.0 / degrees.len() as f64
    };
    for (i, &low) in STEPS.iter().enumerate() {
        let high = STEPS.get(i + 1).copied().unwrap_or(90.0);
        let share = part(low, high);
        let bar = "#".repeat((share + 0.5) as usize);
        line(format!("  {low:>2.0} à {high:>2.0}° {share:>5.1} %  {bar}"));
    }
    line(format!(
        "  sous 20° : {:.1} % ; au-delà de 35° : {:.2} %",
        part(0.0, 20.0),
        part(35.0, 91.0)
    ));
}

/// Pente du carré entre quatre centres, la mer comptée au niveau 0.
fn coarse_slopes(map: &WorldMap, land: &[usize]) -> Vec<f64> {
    let height = |c: usize| f64::from(map.altitudes_mm()[c].max(0)) / 1000.0;
    land.iter()
        .map(|&c| {
            let east = if c % COLUMNS == COLUMNS - 1 {
                c + 1 - COLUMNS
            } else {
                c + 1
            };
            let (a, b) = (height(c), height(east));
            let (d, e) = (height(c + COLUMNS), height(east + COLUMNS));
            let x = (b - a + e - d) / 96.0;
            let y = (d - a + e - b) / 96.0;
            x.hypot(y).atan().to_degrees()
        })
        .collect()
}

fn fine_slopes(map: &WorldMap, land: &[usize]) -> Vec<f64> {
    let height = |x: i32, y: i32| f64::from(map.altitude_mm(Vec2 { x, y }).max(0));
    land.iter()
        .step_by(7)
        .enumerate()
        .map(|(i, &c)| {
            // Le point se promène dans la case.
            let x = (c % COLUMNS) as i32 * 48_000 + (i as i32 * 17 % 48) * 1000;
            let y = (c / COLUMNS) as i32 * 48_000 + (i as i32 * 29 % 48) * 1000;
            let east = height(x + 6_000, y) - height(x - 6_000, y);
            let south = height(x, y + 6_000) - height(x, y - 6_000);
            (east.hypot(south) / 12_000.0).atan().to_degrees()
        })
        .collect()
}

/// Largeur d'est en ouest d'une traversée, en km, moyenne vue d'un point pris au hasard dans le
/// biome.
fn chord(map: &WorldMap, biome: Biome) -> f64 {
    let (mut squares, mut cells) = (0usize, 0usize);
    for row in 0..ROWS {
        let mut run = 0;
        for x in 0..=COLUMNS {
            let c = row * COLUMNS + x.min(COLUMNS - 1);
            let same = x < COLUMNS && map.waters()[c] != Water::Sea && map.biomes()[c] == biome;
            if same {
                run += 1;
            } else {
                squares += run * run;
                cells += run;
                run = 0;
            }
        }
    }
    squares as f64 / cells.max(1) as f64 * 0.048
}
