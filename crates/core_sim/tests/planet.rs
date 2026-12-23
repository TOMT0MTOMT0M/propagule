//! Carte du monde : règles 1 à 9 et 14 de la spec 017.
//!
//! En debug, une seule carte est calculée. Les dix graines :
//! `cargo test --release -p core_sim -- --ignored planet`.

use core_sim::planet::grid::{CELLS, COLUMNS, ROWS};
use core_sim::planet::{
    birthplaces, cell_at, center_of, on_passage, Biome, Reach, Water, WorldMap, DEPTH_MM,
    EASY_CLIMB, HARD_CLIMB, WIDTH_MM,
};
use core_sim::Vec2;
use std::sync::OnceLock;

const SEED: u64 = 1;
/// Empreinte de la graine 1, la même en debug et en release. La changer demande de monter
/// `PLANET_VERSION`.
const FINGERPRINT: u64 = 0x51e3_4e82_f293_d731;

fn map() -> &'static WorldMap {
    static MAP: OnceLock<WorldMap> = OnceLock::new();
    MAP.get_or_init(|| WorldMap::generate(SEED))
}

fn is_land(map: &WorldMap, cell: usize) -> bool {
    map.waters()[cell] != Water::Sea
}

#[test]
fn planet_fingerprint_is_frozen() {
    let found = map().fingerprint();
    assert_eq!(found, FINGERPRINT, "{found:#018x}");
}

#[test]
fn planet_wraps_east_and_stops_north_and_south() {
    let map = map();
    for y in (0..DEPTH_MM).step_by(777_777) {
        let here = |x: i32| map.altitude_mm(Vec2 { x, y });
        assert_eq!(here(0), here(WIDTH_MM));
        assert_eq!(here(-5_000), here(WIDTH_MM - 5_000));
        assert_eq!(here(3 * WIDTH_MM + 1_234), here(1_234));
        // Un millimètre de part et d'autre de la couture : aucune marche.
        assert!((here(-1) - here(0)).abs() <= 3);
    }
    let top = |y: i32| map.altitude_mm(Vec2 { x: 9_000_000, y });
    assert_eq!(top(-50_000), top(0));
    assert_eq!(top(DEPTH_MM + 50_000), top(DEPTH_MM));
    for x in 0..COLUMNS {
        assert!(map.altitudes_mm()[x] < 0);
        assert!(map.altitudes_mm()[(ROWS - 1) * COLUMNS + x] < 0);
    }
}

#[test]
fn planet_altitude_is_smooth_and_meets_the_grid() {
    let map = map();
    for cell in (COLUMNS..CELLS - COLUMNS).step_by(9_973) {
        let at = center_of(cell);
        assert_eq!(map.altitude_mm(at), map.altitudes_mm()[cell]);
        // La pente ne casse pas au passage d'une maille à l'autre. Mesurée sur 10 cm, pour ne pas
        // compter la courbure du sol ; 5 mm couvrent l'arrondi au millimètre.
        let along = |dx: i32| map.altitude_mm(Vec2 { x: at.x + dx, ..at });
        let (before, after) = (along(0) - along(-100), along(100) - along(0));
        assert!((before - after).abs() <= 5, "{cell}: {before} {after}");
    }
}

#[test]
fn planet_birthplaces_stand_on_land() {
    for (key, at) in birthplaces() {
        assert!(map().is_ground(cell_at(at)), "{key}");
        assert_eq!(map().waters()[cell_at(at)], Water::Land, "{key}");
        assert!(map().altitude_mm(at) >= 1_000, "{key}");
    }
}

#[test]
fn planet_provinces_agree_with_the_map() {
    let map = map();
    let side = COLUMNS / 8;
    for (index, province) in map.provinces().iter().enumerate() {
        let (mut land, mut sums, mut votes) = (0i64, [0i64; 4], [0i64; 12]);
        for cell in 0..CELLS {
            let at_home = cell % COLUMNS / side == index % 8 && cell / COLUMNS / side == index / 8;
            if !at_home || !is_land(map, cell) {
                continue;
            }
            let climate = map.climate_at(center_of(cell));
            assert_eq!(climate.biome, map.biomes()[cell]);
            assert_eq!(
                climate.altitude,
                map.altitudes_mm()[cell].clamp(0, 700_000) / 7_000
            );
            land += 1;
            votes[climate.biome as usize] += 1;
            let values = [
                climate.temperature,
                climate.water,
                climate.light,
                climate.altitude,
            ];
            for (sum, value) in sums.iter_mut().zip(values) {
                *sum += i64::from(value);
            }
        }
        assert_eq!(province.land == 0, land == 0, "{index}");
        if land == 0 {
            assert_eq!(province.altitude, 0);
            continue;
        }
        let whole = (side * side) as i64;
        assert!((i64::from(province.land) * whole - land * 100).abs() < whole);
        assert_eq!(
            votes[province.biome as usize],
            votes.iter().copied().max().unwrap()
        );
        let means = [
            province.temperature,
            province.water,
            province.light,
            province.altitude,
        ];
        for (mean, sum) in means.into_iter().zip(sums) {
            assert!((i64::from(mean) - sum / land).abs() <= 1, "{index}");
        }
    }
}

/// Part des terres sous 20° et au-delà de 35°, en dix-millièmes : pente du carré entre quatre
/// centres, la mer comptée au niveau 0.
fn slopes(map: &WorldMap) -> (usize, usize) {
    let height = |cell: usize| i64::from(map.altitudes_mm()[cell].max(0));
    let (mut land, mut gentle, mut steep) = (0, 0, 0);
    for cell in (0..CELLS).filter(|&cell| is_land(map, cell)) {
        let last = cell % COLUMNS == COLUMNS - 1;
        let east = if last { cell + 1 - COLUMNS } else { cell + 1 };
        let (a, b) = (height(cell), height(east));
        let (c, d) = (height(cell + COLUMNS), height(east + COLUMNS));
        let (x, y) = (b - a + d - c, c - a + d - b);
        // tan² 20° = 0,132 47 et tan² 35° = 0,490 29 ; les écarts couvrent 96 m.
        let square = (x * x + y * y) * 100_000 / (96_000 * 96_000);
        land += 1;
        gentle += usize::from(square < 13_247);
        steep += usize::from(square > 49_029);
    }
    (gentle * 10_000 / land, steep * 10_000 / land)
}

/// L'eau ne remonte jamais et finit en mer ou dans un lac.
fn check_rivers(map: &WorldMap) -> Result<(), String> {
    let surface = |cell: usize| match map.waters()[cell] {
        Water::Sea => 0,
        _ => map.altitudes_mm()[cell].max(map.lake_level_mm(cell).unwrap_or(i32::MIN)),
    };
    for start in (0..CELLS).filter(|&cell| map.waters()[cell] == Water::River) {
        let (mut cell, mut steps) = (start, 0);
        while map.waters()[cell] == Water::River {
            let below = map.downstream(cell);
            steps += 1;
            if surface(below) >= surface(cell) || steps > CELLS {
                return Err(format!("river climbs or loops at {cell}"));
            }
            cell = below;
        }
        if map.waters()[cell] == Water::Land {
            return Err(format!("river from {start} dries up at {cell}"));
        }
    }
    Ok(())
}

/// Les neuf liaisons entre lieux voisins (rang, rang, mètres sous 30°) : l'arbre couvrant minimal
/// des distances de marche. Erreur si un lieu est coupé des autres sous 30°.
fn neighbours(on_foot: &[Reach], cells: &[usize]) -> Result<Vec<(usize, usize, i32)>, String> {
    let mut joined = vec![0];
    let mut links = Vec::new();
    while joined.len() < cells.len() {
        let next = joined
            .iter()
            .flat_map(|&a| (0..cells.len()).map(move |b| (a, b)))
            .filter(|(_, b)| !joined.contains(b))
            .filter_map(|(a, b)| Some((on_foot[a].to(cells[b])?, a, b)))
            .min();
        let Some((metres, a, b)) = next else {
            return Err(format!("only {joined:?} joined under 30°"));
        };
        joined.push(b);
        links.push((a, b, metres));
    }
    Ok(links)
}

/// Tous les lieux reliés sous 30°, et chaque voisin sous 20° (décision 116). Rend le plus grand
/// détour que demande la marche douce, en centièmes de la marche la plus courte.
fn check_links(map: &WorldMap) -> Result<i32, String> {
    let places = birthplaces();
    let cells = places.map(|place| cell_at(place.1));
    if let Some(rank) = (0..10).find(|&rank| map.waters()[cells[rank]] != Water::Land) {
        return Err(format!("{} is under water", places[rank].0));
    }
    let on_foot = cells.map(|cell| map.walk_from(cell, HARD_CLIMB));
    let mut detour = 100;
    let mut cut = Vec::new();
    for (a, b, metres) in neighbours(&on_foot, &cells)? {
        match map.walk_from(cells[a], EASY_CLIMB).to(cells[b]) {
            Some(easy) => detour = detour.max(easy * 100 / metres),
            None => cut.push(format!("{} - {}", places[a].0, places[b].0)),
        }
    }
    if cut.is_empty() {
        Ok(detour)
    } else {
        Err(format!("no way under 20°: {}", cut.join(", ")))
    }
}

fn check_biomes(map: &WorldMap) -> Vec<String> {
    let mut counts = [0usize; 12];
    let mut land = 0;
    let mut faults = Vec::new();
    for cell in COLUMNS..CELLS - COLUMNS {
        if !is_land(map, cell) {
            continue;
        }
        land += 1;
        counts[map.biomes()[cell] as usize] += 1;
        if map.biomes()[cell] != Biome::Desert {
            continue;
        }
        for (row, dx) in (0..3).flat_map(|dy| (0..3).map(move |dx| (cell / COLUMNS + dy - 1, dx))) {
            let near = row * COLUMNS + (cell % COLUMNS + COLUMNS + dx - 1) % COLUMNS;
            if map.biomes()[near] == Biome::Taiga && is_land(map, near) {
                faults.push(format!("desert against taiga at {cell}"));
            }
        }
    }
    for (biome, count) in Biome::ALL.into_iter().zip(counts) {
        let share = count * 10_000 / land;
        let least = if biome == Biome::Volcanic { 100 } else { 300 };
        if !(least..=2_500).contains(&share) {
            faults.push(format!("{biome:?} covers {share} / 10 000"));
        }
    }
    faults
}

#[test]
#[ignore = "ten maps: run in release"]
fn planet_ten_seeds_keep_every_rule() {
    let mut faults = Vec::new();
    for seed in 1..=10 {
        let map = WorldMap::generate(seed);
        let (gentle, steep) = slopes(&map);
        let top = map.altitudes_mm().iter().max().unwrap() / 1000;
        println!("seed {seed}: {gentle} under 20°, {steep} over 35° (/ 10 000), top {top} m");
        let mut fault = |text: String| faults.push(format!("seed {seed}: {text}"));
        if gentle < 7_000 || steep > 500 {
            fault(format!("slopes {gentle} {steep}"));
        }
        if let Err(text) = check_rivers(&map) {
            fault(text);
        }
        match check_links(&map) {
            Ok(detour) => println!("  neighbours linked under 20°, longest detour {detour} %"),
            Err(text) => fault(text),
        }
        check_biomes(&map).into_iter().for_each(&mut fault);
    }
    assert!(faults.is_empty(), "{}", faults.join("\n"));
    assert_eq!(WorldMap::generate(SEED).fingerprint(), FINGERPRINT);
}

#[test]
#[ignore = "two maps: run in release"]
fn planet_two_seeds_share_continents_but_not_valleys() {
    let (one, two) = (WorldMap::generate(1), WorldMap::generate(2));
    let (mut land, mut moved, mut rivers, mut shared) = (0, 0, 0, 0);
    for cell in 0..CELLS {
        if is_land(&one, cell) != is_land(&two, cell) {
            assert!(on_passage(cell), "coast differs at {cell}");
            continue;
        }
        if !is_land(&one, cell) {
            continue;
        }
        land += 1;
        let gap = (one.altitudes_mm()[cell] - two.altitudes_mm()[cell]).abs();
        moved += usize::from(gap > 2_000);
        if one.waters()[cell] == Water::River {
            rivers += 1;
            shared += usize::from(two.waters()[cell] == Water::River);
        }
    }
    println!("{moved} / {land} cells moved by 2 m, {shared} / {rivers} river cells shared");
    assert!(moved * 2 > land);
    assert!(shared * 2 < rivers);
}
