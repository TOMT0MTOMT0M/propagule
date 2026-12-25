//! Une bonne place à écouter par milieu, pour rendre les extraits du son (spec 024).
//!
//! `cargo run --release -p core_sim --example heard_places -- [graine]`
//!
//! Une ligne par place : nom, `x` et `y` en mètres dans le monde, puis tout ce que rend
//! `planet::heard::around`.

use std::hint::black_box;
use std::time::Instant;

use core_sim::planet::grid::{disc, CELLS, COLUMNS};
use core_sim::planet::heard::{around, Heard};
use core_sim::planet::height::Ground;
use core_sim::planet::{center_of, Biome, Water, WorldMap};
use core_sim::Vec2;

/// On y tient debout au sec : 1 m au-dessus de la mer, 25 cm par mètre de pente au plus.
fn stands(ground: &Ground<WorldMap>, at: Vec2) -> bool {
    let (x, y) = (i64::from(at.x), i64::from(at.y));
    let middle = ground.height_mm(x, y);
    middle > 1_000
        && [(1, 0), (-1, 0), (0, 1), (0, -1)].iter().all(|(i, j)| {
            let side = ground.height_mm(x + i * 4_000, y + j * 4_000);
            (side - middle).abs() < 1_000
        })
}

/// La place qui a la meilleure note, parmi le centre des cases de terre et trois points autour.
fn best(
    ground: &Ground<WorldMap>,
    allowed: impl Fn(usize) -> bool,
    score: impl Fn(usize, &Heard) -> Option<i64>,
) -> Option<Vec2> {
    let map = ground.map();
    let mut found: Option<(i64, Vec2)> = None;
    let inner = 20 * COLUMNS..CELLS - 20 * COLUMNS;
    for cell in inner.filter(|&cell| map.waters()[cell] == Water::Land && allowed(cell)) {
        let middle = center_of(cell);
        for (dx, dy) in [(0, 0), (16_000, 0), (0, 16_000), (-16_000, -16_000)] {
            let at = Vec2 {
                x: middle.x + dx,
                y: middle.y + dy,
            };
            let Some(note) = score(cell, &around(map, at)) else {
                continue;
            };
            if found.is_none_or(|(most, _)| note > most) && stands(ground, at) {
                found = Some((note, at));
            }
        }
    }
    found.map(|(_, at)| at)
}

fn print(name: &str, map: &WorldMap, at: Option<Vec2>) {
    let Some(at) = at else {
        println!("{name}: aucune place");
        return;
    };
    let heard = around(map, at);
    let metres = |mm: i32| f64::from(mm) / 1_000.0;
    let far = |mm: Option<i32>| mm.map_or("rien".into(), |mm| format!("{:.1}", metres(mm)));
    let way = |[x, y]: [i32; 2]| format!("({:.3}, {:.3})", metres(x), metres(y));
    let biomes: Vec<String> = Biome::ALL
        .iter()
        .zip(heard.biomes)
        .filter(|(_, share)| *share > 0)
        .map(|(biome, share)| format!("{biome:?} {:.3}", f64::from(share) / 1_000.0))
        .collect();
    println!(
        "{name}: x,y = {:.1},{:.1} | sea {} sea_way {} | river {} river_way {} river_flow {} | \
         altitude {:.1} ridge {:.3} | biomes {}",
        metres(at.x),
        metres(at.y),
        far(heard.sea_mm),
        way(heard.sea_way),
        far(heard.river_mm),
        way(heard.river_way),
        heard.river_flow,
        metres(heard.altitude_mm),
        metres(heard.ridge),
        biomes.join(", ")
    );
}

/// Durée d'un appel, partout sur la carte. Le meilleur de cinq par point écarte les coupures du
/// système, pas la charge de la machine.
fn print_cost(map: &WorldMap) {
    let cost = |at: Vec2| {
        let once = |_| {
            let start = Instant::now();
            black_box(around(map, black_box(at)));
            start.elapsed().as_nanos()
        };
        (0..5).map(once).min().unwrap_or(0)
    };
    let mut costs: Vec<u128> = (0..CELLS)
        .step_by(97)
        .map(|cell| cost(center_of(cell)))
        .collect();
    costs.sort_unstable();
    let at = |percent: usize| costs[costs.len() * percent / 100] as f64 / 1_000.0;
    let (middle, most) = (at(50), at(99));
    eprintln!("un appel : {middle:.1} us en médiane, {most:.1} us 99 fois sur 100");
}

fn main() {
    let seed = std::env::args().nth(1).and_then(|a| a.parse().ok());
    let seed: u64 = seed.unwrap_or(1);
    let ground = Ground::world(seed);
    let map = ground.map();
    print_cost(map);
    println!(
        "graine {seed} ; distances et altitudes en mètres, sens (est, sud), débit de la carte"
    );

    for (name, biome) in [
        ("foret_temperee", Biome::TemperateForest),
        ("taiga", Biome::Taiga),
        ("maquis", Biome::Maquis),
        ("prairie", Biome::Grassland),
        ("desert", Biome::Desert),
        ("marais", Biome::Marsh),
        ("toundra", Biome::Tundra),
    ] {
        // Au cœur du biome, loin de la mer et des rivières, ni crête ni fond.
        let place = best(
            &ground,
            // Une case sur sept : le cœur d'un biome est large.
            |cell| cell % 7 == 0 && map.biomes()[cell] == biome,
            |cell, heard| {
                let same = disc(cell, 12).filter(|(near, _)| map.biomes()[*near] == biome);
                let quiet = i64::from(heard.sea_mm.is_none()) + i64::from(heard.river_mm.is_none());
                Some(quiet * 1_000 + same.count() as i64 - i64::from((heard.ridge - 500).abs()) / 5)
            },
        );
        print(name, map, place);
    }

    // De 10 à 40 m du rivage, sur une côte franche, sans rivière, à 12 °C au moins.
    let shore = |cell: usize, heard: &Heard| {
        let sea_mm = heard.sea_mm.filter(|mm| (15_000..32_000).contains(mm))?;
        let open = disc(cell, 12).filter(|(near, _)| map.waters()[*near] == Water::Sea);
        let half = (open.count() as i64 - 220).abs();
        let coast = i64::from(heard.biomes[Biome::Coast as usize]);
        let calm = heard.river_mm.is_none() && heard.biomes[Biome::Ice as usize] == 0;
        calm.then_some(coast - 2 * half - i64::from((sea_mm - 22_000).abs()) / 1_000)
    };
    let by_the_sea = |cell: usize| {
        map.climate_at(center_of(cell)).temperature >= 40
            && disc(cell, 1).any(|(near, _)| map.waters()[near] == Water::Sea)
    };
    print("cote", map, best(&ground, by_the_sea, shore));

    // La crête la plus exposée des hauteurs, hors des glaciers.
    let top = map.altitudes_mm().iter().copied().max().unwrap_or(0);
    let crest = |_, heard: &Heard| {
        let bare = heard.biomes[Biome::Ice as usize] == 0;
        (bare && heard.altitude_mm > top * 6 / 10).then_some(i64::from(heard.ridge))
    };
    let high = |cell: usize| map.altitudes_mm()[cell] > top / 2;
    print("montagne", map, best(&ground, high, crest));

    // À une quinzaine de mètres de l'eau, loin de la mer.
    let near_river = |least: i32, most: i32| {
        move |_: usize, heard: &Heard| {
            let mm = heard.river_mm.filter(|mm| (10_000..30_000).contains(mm))?;
            let fits = heard.sea_mm.is_none() && (least..most).contains(&heard.river_flow);
            fits.then_some(-i64::from((mm - 15_000).abs()))
        }
    };
    let banks = |cell: usize| map.fields().river_distance[cell] <= 150;
    print(
        "petite_riviere",
        map,
        best(&ground, banks, near_river(220, 400)),
    );
    print(
        "grande_riviere",
        map,
        best(&ground, banks, near_river(8_000, i32::MAX)),
    );
}
