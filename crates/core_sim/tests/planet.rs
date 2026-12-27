//! Carte du monde : règles 1 à 9, 14 et 15 de la spec 017.
//!
//! En debug, une seule carte est calculée. Les dix graines :
//! `cargo test --release -p core_sim -- --ignored planet`.

use core_sim::planet::grid::{disc, CELLS, COLUMNS, ROWS};
use core_sim::planet::heard::{around, river_force, Heard, SEA_REACH_MM};
use core_sim::planet::height::{Ground, Relief};
use core_sim::planet::lakes::Lakes;
use core_sim::planet::{
    cell_at, center_of, Biome, Post, Reach, Subject, WallKind, Water, WorldMap, DEPTH_MM,
    EASY_CLIMB, HARD_CLIMB, WIDTH_MM,
};
use core_sim::Vec2;
use std::sync::OnceLock;

const SEED: u64 = 1;
/// Empreinte de la graine 1, la même en debug et en release. La changer demande de monter
/// `PLANET_VERSION`.
const FINGERPRINT: u64 = 0xFB51_A0C9_56F0_A478;
/// De même pour ce que `heard::around` rend sur la carte de la graine 1.
const HEARD: u64 = 0xb327_159e_304a_8b8d;

fn map() -> &'static WorldMap {
    static MAP: OnceLock<WorldMap> = OnceLock::new();
    MAP.get_or_init(|| WorldMap::generate(SEED))
}

/// Les graines 1 à 10, une fois pour tous les tests. En release seulement.
fn ten() -> &'static [WorldMap] {
    static MAPS: OnceLock<Vec<WorldMap>> = OnceLock::new();
    MAPS.get_or_init(|| {
        std::thread::scope(|scope| {
            let hands: Vec<_> = (1..=10)
                .map(|seed| scope.spawn(move || WorldMap::generate(seed)))
                .collect();
            hands.into_iter().map(|hand| hand.join().unwrap()).collect()
        })
    })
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
    for (key, at) in map().birthplaces() {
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
    let places = map.birthplaces();
    let cells = places.map(|place| cell_at(place.1));
    if let Some(rank) = (0..10).find(|&rank| map.waters()[cells[rank]] != Water::Land) {
        return Err(format!("{} is under water", places[rank].0));
    }
    // Le tracé que rend la carte : à sec ou à la nage, et jamais plus raide que 20°.
    if map.trails().len() != 9 {
        return Err(format!("{} trails", map.trails().len()));
    }
    for trail in map.trails() {
        for &cell in &trail.cells {
            let cell = cell as usize;
            let height = |cell: usize| i64::from(map.altitudes_mm()[cell].max(0));
            let x = height(cell + 1) - height(cell - 1);
            let y = height(cell + COLUMNS) - height(cell - COLUMNS);
            let slope = (x * x + y * y).isqrt() * 1_000 / 96_000;
            let wet = map.waters()[cell];
            if wet == Water::Lake || (wet != Water::Sea && slope > i64::from(EASY_CLIMB)) {
                let (from, to) = (places[trail.from].0, places[trail.to].0);
                let at = center_of(cell);
                return Err(format!(
                    "trail {from} - {to}: {wet:?}, slope {slope} at {at:?}"
                ));
            }
        }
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
    for map in ten() {
        let seed = map.seed();
        let (gentle, steep) = slopes(map);
        let top = map.altitudes_mm().iter().max().unwrap() / 1000;
        println!("seed {seed}: {gentle} under 20°, {steep} over 35° (/ 10 000), top {top} m");
        let mut fault = |text: String| faults.push(format!("seed {seed}: {text}"));
        if gentle < 7_000 || steep > 500 {
            fault(format!("slopes {gentle} {steep}"));
        }
        if let Err(text) = check_rivers(map) {
            fault(text);
        }
        match check_links(map) {
            Ok(detour) => println!("  neighbours linked under 20°, longest detour {detour} %"),
            Err(text) => fault(text),
        }
        check_biomes(map).into_iter().for_each(&mut fault);
    }
    assert!(faults.is_empty(), "{}", faults.join("\n"));
    assert_eq!(WorldMap::generate(SEED).fingerprint(), FINGERPRINT);
}

/// Bornes d'une planète (étape 1 de la planète générée) : part de terre, mer libre au nord et au sud,
/// deux continents au moins, un climat pour chaque bande de latitude.
fn check_bounds(map: &WorldMap) -> Vec<String> {
    let mut faults = Vec::new();
    let land = (0..CELLS).filter(|&cell| is_land(map, cell)).count() * 10_000 / CELLS;
    if !(2_600..=3_400).contains(&land) {
        faults.push(format!("land covers {land} / 10 000"));
    }
    let edge = |cell: usize| !(6 * COLUMNS..CELLS - 6 * COLUMNS).contains(&cell);
    if (0..CELLS).any(|cell| edge(cell) && (is_land(map, cell) || map.altitudes_mm()[cell] > 0)) {
        faults.push("land or ice against the edge".into());
    }
    faults
}

#[test]
fn planet_holds_its_bounds() {
    let faults = check_bounds(map());
    assert!(faults.is_empty(), "{}", faults.join("\n"));
}

/// Part des cases (%) où l'une est à terre et l'autre en mer, au meilleur décalage est-ouest. Lu sur
/// une case sur quatre dans chaque sens, décalé de quatre en quatre.
fn disagreement(one: &[bool], two: &[bool]) -> f64 {
    let (wide, tall) = (COLUMNS / 4, ROWS / 4);
    let gap = |shift: usize| -> usize {
        let row = |y: usize| {
            let (a, b) = (&one[y * wide..][..wide], &two[y * wide..][..wide]);
            let near = b[shift..].iter().chain(&b[..shift]);
            a.iter().zip(near).filter(|(a, b)| a != b).count()
        };
        (0..tall).map(row).sum()
    };
    let least = (0..wide).map(gap).min().unwrap();
    100.0 * least as f64 / (wide * tall) as f64
}

/// Direction de la côte, adoucie sur trois cases, par huitième de demi-tour (%), le premier est-ouest.
fn coast_compass(map: &WorldMap) -> [f64; 8] {
    let mut soft: Vec<f64> = (0..CELLS)
        .map(|cell| if is_land(map, cell) { 1.0 } else { 0.0 })
        .collect();
    for step in [1, COLUMNS, 1, COLUMNS, 1, COLUMNS] {
        let before = soft.clone();
        for cell in COLUMNS..CELLS - COLUMNS {
            soft[cell] = (before[cell - step] + 2.0 * before[cell] + before[cell + step]) / 4.0;
        }
    }
    let mut parts = [0.0; 8];
    for cell in 2 * COLUMNS..CELLS - 2 * COLUMNS {
        let (east, south) = (
            soft[cell + 1] - soft[cell - 1],
            soft[cell + COLUMNS] - soft[cell - COLUMNS],
        );
        // Le poids d'une case est la longueur de côte qu'elle porte, quelle que soit sa direction.
        let turn = (east.atan2(-south) / std::f64::consts::PI * 8.0).round() as i64;
        parts[turn.rem_euclid(8) as usize] += east.hypot(south);
    }
    let sum: f64 = parts.iter().sum();
    parts.map(|part| 100.0 * part / sum)
}

#[test]
#[ignore = "ten maps: run in release"]
fn planet_ten_seeds_are_ten_planets() {
    let maps = ten();
    let mut faults = Vec::new();
    let mut coarse = Vec::new();
    for map in maps {
        let seed = map.seed();
        let coast = coast_compass(map);
        // Six refus au plus : au-delà, les exigences d'un lieu ne vont pas aux planètes tirées.
        if map.draws() > 7 {
            faults.push(format!("seed {seed}: {} draws", map.draws()));
        }
        println!("seed {seed}: {} draws, coast {coast:.1?}", map.draws());
        // Une planète a ses grandes directions ; aucune ne l'emporte de loin sur les autres.
        if coast.iter().any(|&part| part > 20.0) {
            faults.push(format!(
                "seed {seed}: the coast has a direction {coast:.1?}"
            ));
        }
        let bounds = check_bounds(map).into_iter();
        faults.extend(bounds.map(|text| format!("seed {seed}: {text}")));
        let cells =
            (0..ROWS / 4).flat_map(|y| (0..COLUMNS / 4).map(move |x| (y * COLUMNS + x) * 4));
        coarse.push(cells.map(|cell| is_land(map, cell)).collect::<Vec<bool>>());
    }
    let mean: [f64; 8] = std::array::from_fn(|side| {
        maps.iter().map(|map| coast_compass(map)[side]).sum::<f64>() / maps.len() as f64
    });
    println!("coast of the ten planets: {mean:.1?}");
    if mean.iter().any(|part| !(10.0..=15.5).contains(part)) {
        faults.push(format!("the ten coasts share a direction {mean:.1?}"));
    }
    let pairs = (0..10).flat_map(|a| (a + 1..10).map(move |b| (a, b)));
    let least = pairs
        .map(|(a, b)| (disagreement(&coarse[a], &coarse[b]), a + 1, b + 1))
        .min_by(|a, b| a.0.total_cmp(&b.0))
        .unwrap();
    println!(
        "the two closest planets: {} and {}, {:.1} % of the cells differ",
        least.1, least.2, least.0
    );
    if least.0 < 20.0 {
        faults.push(format!("two planets look alike: {least:?}"));
    }
    assert!(faults.is_empty(), "{}", faults.join("\n"));
}

/// Côté des carrés de côte et pas de lecture du sol, en millimètres.
const SQUARE_MM: i64 = 1_536_000;
const READ_MM: i64 = 4_000;
const SIDE: usize = (SQUARE_MM / READ_MM) as usize;

/// Ligne de niveau 0 d'un carré de quatre hauteurs : ses deux bouts, en unités du côté.
fn crossing(corners: [i32; 4]) -> Option<(f64, f64, f64, f64)> {
    // Coins : nord-ouest, nord-est, sud-ouest, sud-est.
    let [a, b, c, d] = corners.map(f64::from);
    let mut ends = Vec::new();
    let cut = |from: f64, to: f64| ((from >= 0.0) != (to >= 0.0)).then(|| from / (from - to));
    ends.extend(cut(a, b).map(|t| (t, 0.0)));
    ends.extend(cut(c, d).map(|t| (t, 1.0)));
    ends.extend(cut(a, c).map(|t| (0.0, t)));
    ends.extend(cut(b, d).map(|t| (1.0, t)));
    (ends.len() == 2).then(|| (ends[0].0, ends[0].1, ends[1].0, ends[1].1))
}

/// Longueur de la ligne de niveau 0, et part de cette longueur à moins de 2° d'un axe de la
/// grille. Une ligne sans direction préférée donnerait 4,4 %.
#[derive(Default)]
struct Line {
    long: f64,
    straight: f64,
}

impl Line {
    fn add(&mut self, corners: [i32; 4]) {
        let Some((x0, y0, x1, y1)) = crossing(corners) else {
            return;
        };
        let (dx, dy) = ((x1 - x0).abs(), (y1 - y0).abs());
        let long = dx.hypot(dy);
        self.long += long;
        if dx.min(dy) < 0.035 * long {
            self.straight += long;
        }
    }

    fn share(&self) -> f64 {
        100.0 * self.straight / self.long
    }
}

/// Cases de terre au bord de la mer libre, hors banquise.
fn shore_cells(map: &WorldMap) -> Vec<usize> {
    let open = |cell: usize| map.waters()[cell] == Water::Sea && map.altitudes_mm()[cell] < 0;
    (3 * COLUMNS..CELLS - 3 * COLUMNS)
        .filter(|&cell| {
            let inside = (2..COLUMNS - 2).contains(&(cell % COLUMNS));
            let near = [cell - 1, cell + 1, cell - COLUMNS, cell + COLUMNS];
            inside && is_land(map, cell) && near.into_iter().any(open)
        })
        .collect()
}

/// La bande de −1 m à +3 m, lue sur la plus grande pente : largeur (m) et pente (°), triées.
fn shore_bands(ground: &Ground<WorldMap>, cells: &[usize]) -> (Vec<f64>, Vec<f64>) {
    let map = ground.map();
    let (mut widths, mut angles) = (Vec::new(), Vec::new());
    for &cell in cells {
        let at = center_of(cell);
        let (x, y) = (f64::from(at.x), f64::from(at.y));
        let read = |x: f64, y: f64| {
            f64::from(map.altitude_mm(Vec2 {
                x: x as i32,
                y: y as i32,
            }))
        };
        let east = read(x + 48e3, y) - read(x - 48e3, y);
        let south = read(x, y + 48e3) - read(x, y - 48e3);
        let long = east.hypot(south).max(1.0);
        let level = |step: i32| {
            let far = f64::from(step) * 2_000.0 / long;
            ground.height_mm((x + east * far) as i64, (y + south * far) as i64)
        };
        // Du large vers la terre : dernier point sous −1 m, premier point au-dessus de +3 m.
        let Some(up) = (-60..120).find(|&k| level(k) > 3_000) else {
            continue;
        };
        let Some(down) = (-150..up).rev().find(|&k| level(k) < -1_000) else {
            continue;
        };
        let width = f64::from(up - down) * 2.0;
        widths.push(width);
        angles.push((4.0 / width).atan().to_degrees());
    }
    widths.sort_by(f64::total_cmp);
    angles.sort_by(f64::total_cmp);
    (widths, angles)
}

/// Flaques sous 0, coupées de la mer, à 200 m au plus d'elle, dans un carré de hauteurs.
fn puddles(heights: &[i32]) -> usize {
    let wide = SIDE + 1;
    let mut group = vec![0usize; wide * wide];
    let mut pools: Vec<Vec<usize>> = Vec::new();
    let sides = |k: usize| {
        let (x, y) = (k % wide, k / wide);
        [
            (x > 0).then(|| k - 1),
            (x < SIDE).then(|| k + 1),
            (y > 0).then(|| k - wide),
            (y < SIDE).then(|| k + wide),
        ]
    };
    for start in 0..wide * wide {
        if heights[start] >= 0 || group[start] != 0 {
            continue;
        }
        let mut pool = vec![start];
        group[start] = pools.len() + 1;
        let mut next = 0;
        while next < pool.len() {
            for n in sides(pool[next]).into_iter().flatten() {
                if heights[n] < 0 && group[n] == 0 {
                    group[n] = pools.len() + 1;
                    pool.push(n);
                }
            }
            next += 1;
        }
        pools.push(pool);
    }
    // Ce qui touche le bord du carré est tenu pour la mer.
    let (sea, closed): (Vec<_>, Vec<_>) = pools
        .into_iter()
        .partition(|pool| pool.iter().any(|&k| sides(k).contains(&None)));
    let mut far = vec![usize::MAX; wide * wide];
    let mut line: Vec<usize> = sea.into_iter().flatten().collect();
    line.iter().for_each(|&k| far[k] = 0);
    let mut next = 0;
    while next < line.len() {
        for n in sides(line[next]).into_iter().flatten() {
            if far[n] == usize::MAX {
                far[n] = far[line[next]] + 1;
                line.push(n);
            }
        }
        next += 1;
    }
    closed
        .iter()
        .filter(|pool| pool.iter().any(|&k| far[k] <= 50))
        .count()
}

#[test]
#[ignore = "reads two million heights: run in release"]
fn planet_shores_are_smooth_walkable_and_dry() {
    let ground = Ground::world(SEED);
    let map = ground.map();
    let mut coarse = Line::default();
    for cell in (COLUMNS..CELLS - COLUMNS).filter(|cell| cell % COLUMNS != COLUMNS - 1) {
        let corners = [cell, cell + 1, cell + COLUMNS, cell + COLUMNS + 1];
        // La banquise n'a pas de rivage.
        let ice = |cell: usize| !is_land(map, cell) && map.altitudes_mm()[cell] > 0;
        if !corners.into_iter().any(ice) {
            coarse.add(corners.map(|cell| map.altitudes_mm()[cell]));
        }
    }
    let shore = shore_cells(map);
    let some: Vec<usize> = shore.iter().copied().step_by(shore.len() / 600).collect();
    let (widths, angles) = shore_bands(&ground, &some);
    let part = |sorted: &[f64], tenths: usize| sorted[(sorted.len() - 1) * tenths / 10];
    let (mut fine, mut pools) = (Line::default(), 0);
    // Un trou de banquise n'est pas une flaque : les carrés sont pris loin des glaces.
    let ice = |cell: usize| !is_land(map, cell) && map.altitudes_mm()[cell] > 0;
    let free = |cell: usize| {
        (0..33 * 33).all(|k| {
            let near = cell as i64 + (k / 33 - 16) * COLUMNS as i64 + k % 33 - 16;
            !(0..CELLS as i64).contains(&near) || !ice(near as usize)
        })
    };
    let warm: Vec<usize> = shore.iter().copied().filter(|&cell| free(cell)).collect();
    for &cell in warm.iter().step_by(warm.len() / 12) {
        let at = center_of(cell);
        let corner = (
            i64::from(at.x) - SQUARE_MM / 2,
            i64::from(at.y) - SQUARE_MM / 2,
        );
        let heights: Vec<i32> = (0..(SIDE + 1) * (SIDE + 1))
            .map(|k| {
                let (i, j) = ((k % (SIDE + 1)) as i64, (k / (SIDE + 1)) as i64);
                ground.height_mm(corner.0 + i * READ_MM, corner.1 + j * READ_MM)
            })
            .collect();
        // Relue tous les 24 m : la direction de la côte, pas celle de ses galets.
        for (i, j) in (0..SIDE / 6).flat_map(|j| (0..SIDE / 6).map(move |i| (i, j))) {
            let at = |i: usize, j: usize| heights[(j * (SIDE + 1) + i) * 6];
            fine.add([at(i, j), at(i + 1, j), at(i, j + 1), at(i + 1, j + 1)]);
        }
        let found = puddles(&heights);
        if found > 0 {
            println!("{found} pools in the square at {corner:?}");
        }
        pools += found;
    }
    println!(
        "level 0 along the grid: {:.1} % on the map, {:.1} % on the ground",
        coarse.share(),
        fine.share()
    );
    println!(
        "from -1 to +3 m, {} profiles: width {:.0} / {:.0} / {:.0} m, slope {:.1} / {:.1} / {:.1}° (1st, 5th, 9th tenth)",
        widths.len(),
        part(&widths, 1),
        part(&widths, 5),
        part(&widths, 9),
        part(&angles, 1),
        part(&angles, 5),
        part(&angles, 9)
    );
    println!("{pools} pools below 0 cut off within 200 m of the sea, in 13 squares");
    assert!(coarse.share() < 10.0, "the coast follows the grid");
    assert!((40.0..=120.0).contains(&part(&widths, 5)));
    assert!((2.0..=5.0).contains(&part(&angles, 5)));
    assert_eq!(pools, 0);
}

/// Répartition des pentes et des plis du terrain par direction, loin de la mer et des glaces.
struct Compass {
    /// Part de chacun des huit secteurs vers où descend le sol, en centièmes, le premier centré à
    /// l'est, puis vers le sud.
    downhill: [f64; 8],
    /// Part de l'axe des vallées et des crêtes, par huitième de demi-tour : est-ouest, puis en
    /// tournant ; le cinquième est nord-sud.
    folds: [f64; 8],
}

fn compass(map: &WorldMap) -> Compass {
    // Adouci deux fois : un pli d'une case de large se lit alors pareil dans toutes les directions.
    let mut soft: Vec<f64> = map.altitudes_mm().iter().map(|&h| f64::from(h)).collect();
    for step in [1, COLUMNS, 1, COLUMNS] {
        let before = soft.clone();
        for cell in COLUMNS..CELLS - COLUMNS {
            soft[cell] = (before[cell - step] + 2.0 * before[cell] + before[cell + step]) / 4.0;
        }
    }
    let height = |cell: usize| soft[cell];
    let (mut downhill, mut folds) = ([0.0; 8], [0.0; 8]);
    for cell in inland(map) {
        let row = |k: usize| [height(k - 1), height(k), height(k + 1)];
        let (n, m, s) = (row(cell - COLUMNS), row(cell), row(cell + COLUMNS));
        let (east, south) = ((m[2] - m[0]) / 2.0, (s[1] - n[1]) / 2.0);
        let sector = |angle: f64, turn: f64| ((angle / turn * 8.0).round() as i64).rem_euclid(8);
        let whole = std::f64::consts::TAU;
        // Sous 4°, la direction ne se lit pas.
        if east.hypot(south) > 3_400.0 {
            downhill[sector((-south).atan2(-east), whole) as usize] += 1.0;
        }
        let (xx, yy) = (m[2] + m[0] - 2.0 * m[1], s[1] + n[1] - 2.0 * m[1]);
        let xy = (s[2] - s[0] - n[2] + n[0]) / 4.0;
        // Direction de la plus forte courbure ; le pli est en travers.
        let bend = (xx - yy).hypot(2.0 * xy);
        if bend > 1_200.0 {
            let sign = if xx + yy > 0.0 { 1.0 } else { -1.0 };
            let across = (2.0 * xy * sign).atan2((xx - yy) * sign) / 2.0;
            let fold = across + whole / 4.0;
            folds[sector(fold, whole / 2.0) as usize] += 1.0;
        }
    }
    let shares = |counts: [f64; 8]| {
        let sum: f64 = counts.iter().sum();
        counts.map(|count| 100.0 * count / sum)
    };
    Compass {
        downhill: shares(downhill),
        folds: shares(folds),
    }
}

/// Terres à six cases au moins de la mer, hors calottes.
fn inland(map: &WorldMap) -> Vec<usize> {
    (8 * COLUMNS..CELLS - 8 * COLUMNS)
        .filter(|&cell| {
            (8..COLUMNS - 8).contains(&(cell % COLUMNS))
                && map.biomes()[cell] != Biome::Ice
                && [0, 6, COLUMNS * 6]
                    .iter()
                    .all(|&d| is_land(map, cell + d) && is_land(map, cell - d))
        })
        .collect()
}

/// Dénivelé (m) dans un rayon de 240 m, trié : plaines, collines, montagnes, d'après l'altitude
/// moyenne à 1 km.
fn local_relief(map: &WorldMap) -> [Vec<i32>; 3] {
    let mut kinds: [Vec<i32>; 3] = Default::default();
    for cell in inland(map).into_iter().step_by(7) {
        let around = |reach: i32, step: usize| {
            let (row, column) = ((cell / COLUMNS) as i32, (cell % COLUMNS) as i32);
            (-reach..=reach).step_by(step).flat_map(move |dy| {
                (-reach..=reach).step_by(step).filter_map(move |dx| {
                    let x = (column + dx).rem_euclid(COLUMNS as i32) as usize;
                    let y = (row + dy).clamp(0, ROWS as i32 - 1) as usize;
                    (dx * dx + dy * dy <= reach * reach).then_some(y * COLUMNS + x)
                })
            })
        };
        let height = |cell: usize| map.altitudes_mm()[cell].max(0) / 1_000;
        let (low, high) = around(5, 1).fold((i32::MAX, 0), |(low, high), cell| {
            (low.min(height(cell)), high.max(height(cell)))
        });
        let (sum, count) = around(20, 4).fold((0, 0), |(s, n), cell| (s + height(cell), n + 1));
        let kind = match sum / count {
            0..45 => 0,
            45..150 => 1,
            _ => 2,
        };
        kinds[kind].push(high - low);
    }
    kinds.iter_mut().for_each(|kind| kind.sort_unstable());
    kinds
}

#[test]
#[ignore = "two maps: run in release"]
fn planet_relief_is_bold_and_ignores_the_grid() {
    for seed in 1..=2 {
        let map = WorldMap::generate(seed);
        let Compass { downhill, folds } = compass(&map);
        println!("seed {seed}: downhill {downhill:.1?}");
        println!("seed {seed}: folds {folds:.1?}");
        // Un bruit sans direction, lu de la même façon, donne de 11 à 13,6 % par secteur.
        for share in downhill.into_iter().chain(folds) {
            assert!((10.5..14.0).contains(&share), "seed {seed}: {share:.1} %");
        }
        let kinds = local_relief(&map);
        let middle = |kind: usize| kinds[kind][kinds[kind].len() / 2];
        assert!(middle(0) < 50 && middle(1) > 80 && middle(2) > 160);
        for (name, relief) in ["plains", "hills", "mountains"].iter().zip(kinds) {
            let part = |tenths: usize| relief[(relief.len() - 1) * tenths / 10];
            let count = relief.len();
            println!(
                "  {name}: {count}, relief {} / {} / {} m",
                part(1),
                part(5),
                part(9)
            );
        }
    }
}

/// Les chemins garantis relus sur le sol fini, détail compris, avec la règle de marche du jeu.
/// Rend le premier endroit infranchissable, et la part du trajet (%) au-delà de 20° à 12 m près.
fn walk_trails(ground: &Ground<WorldMap>) -> Result<f64, String> {
    let map = ground.map();
    let seed = map.seed();
    let height = |x: i64, y: i64| i64::from(ground.height_mm(x, y));
    let (mut steep, mut count) = (0, 0);
    for trail in map.trails() {
        // Les cases à terre qui se suivent ; la nage n'a pas de pente. `x` se déroule à la couture.
        let mut line: Vec<[i64; 2]> = Vec::new();
        let mut lines = Vec::new();
        for &cell in &trail.cells {
            let at = center_of(cell as usize);
            if !is_land(map, cell as usize) {
                lines.push(std::mem::take(&mut line));
                continue;
            }
            let mut x = i64::from(at.x);
            if let Some(last) = line.last() {
                let turn = i64::from(WIDTH_MM);
                x += (last[0] - x + turn / 2).div_euclid(turn) * turn;
            }
            line.push([x, i64::from(at.y)]);
        }
        lines.push(line);
        for line in lines.iter().filter(|line| line.len() > 1) {
            if let Some([x, y]) = core_sim::slope::path::first_block(height, line) {
                return Err(format!("seed {seed}: blocked at {x}, {y}"));
            }
            for &[x, y] in line {
                let east = height(x + 6_000, y) - height(x - 6_000, y);
                let south = height(x, y + 6_000) - height(x, y - 6_000);
                count += 1;
                steep += usize::from((east * east + south * south).isqrt() * 1_000 > 364 * 12_000);
            }
        }
    }
    Ok(100.0 * steep as f64 / f64::from(count))
}

#[test]
#[ignore = "ten worlds read every few centimetres: run in release"]
fn planet_trails_hold_on_the_finished_ground() {
    let found: Vec<Result<f64, String>> = std::thread::scope(|scope| {
        let hands: Vec<_> = (1..=10)
            .map(|seed| scope.spawn(move || walk_trails(&Ground::world(seed))))
            .collect();
        hands.into_iter().map(|hand| hand.join().unwrap()).collect()
    });
    println!("over 20° on the finished ground, % of the trails: {found:.1?}");
    assert!(found.iter().all(Result::is_ok));
}

/// Pente du sol fini en un point, au pas de 3 m, en millièmes ; rien sous la mer.
fn ground_slope<R: Relief>(ground: &Ground<R>, x: i64, y: i64) -> Option<i64> {
    const REACH: i64 = 1_500;
    let height = |x: i64, y: i64| i64::from(ground.height_mm(x, y));
    let west = height(x - REACH, y);
    if west < 0 {
        return None;
    }
    let east = height(x + REACH, y) - west;
    let south = height(x, y + REACH) - height(x, y - REACH);
    Some((east * east + south * south).isqrt() * 1_000 / (2 * REACH))
}

/// Le sol fini relu au mètre dans un carré de 480 m.
struct Patch {
    corner: [i64; 2],
    heights: Vec<i32>,
}

impl Patch {
    const WIDE: i64 = 481;
    const STEP: i64 = 1_000;
    /// Pas du marcheur, et cases par côté.
    const PACE: i64 = 3;
    const PACES: i64 = Self::WIDE / Self::PACE;

    fn read<R: Relief>(ground: &Ground<R>, center: [i64; 2]) -> Patch {
        let corner = center.map(|v| v - 240_000);
        let heights = (0..Self::WIDE * Self::WIDE).map(|k| {
            let (i, j) = (k % Self::WIDE, k / Self::WIDE);
            ground.height_mm(corner[0] + i * Self::STEP, corner[1] + j * Self::STEP)
        });
        Patch {
            corner,
            heights: heights.collect(),
        }
    }

    /// Entre les mètres, linéaire sur chaque axe ; le bord se prolonge à plat.
    fn height(&self, x: i64, y: i64) -> i64 {
        let [(i, u), (j, v)] = [x - self.corner[0], y - self.corner[1]].map(|p| {
            let p = p.clamp(0, (Self::WIDE - 1) * Self::STEP);
            let i = (p / Self::STEP).min(Self::WIDE - 2);
            (i, p - i * Self::STEP)
        });
        let at = |i: i64, j: i64| i64::from(self.heights[(j * Self::WIDE + i) as usize]);
        let row = |j: i64| at(i, j) * (Self::STEP - u) + at(i + 1, j) * u;
        (row(j) * (Self::STEP - v) + row(j + 1) * v) / (Self::STEP * Self::STEP)
    }

    /// La place la plus proche de `end`, à 15 m au plus, où l'on tient debout : on en rejoint
    /// quarante autres à pied. Un bout fixe tombe parfois sur le flanc d'une ravine.
    fn stand(&self, end: [i64; 2]) -> Option<[i64; 2]> {
        let pace = Self::PACE * Self::STEP;
        let height = |x: i64, y: i64| self.height(x, y);
        // Sur les nœuds de `walk`, qui y ramène ses deux bouts.
        let end = [0, 1].map(|k| {
            let node = (end[k] - self.corner[k] + pace / 2) / pace;
            self.corner[k] + node.clamp(0, Self::PACES - 1) * pace
        });
        let leaves = |from: [i64; 2]| {
            let mut seen = std::collections::BTreeSet::from([[0, 0]]);
            let mut open = vec![[0, 0]];
            while let Some(at) = open.pop() {
                for way in (0..9).filter(|&way| way != 4) {
                    let next = [at[0] + way % 3 - 1, at[1] + way / 3 - 1];
                    let line = [at, next].map(|n: [i64; 2]| [0, 1].map(|k| from[k] + n[k] * pace));
                    if !seen.contains(&next)
                        && core_sim::slope::path::first_block(height, &line).is_none()
                    {
                        seen.insert(next);
                        open.push(next);
                    }
                }
                if seen.len() > 40 {
                    return true;
                }
            }
            false
        };
        let square = (-5..=5_i64).flat_map(|j| (-5..=5_i64).map(move |i| (i * i + j * j, i, j)));
        let mut near: Vec<_> = square.filter(|place| place.0 <= 25).collect();
        near.sort_unstable();
        near.into_iter()
            .map(|(_, i, j)| [end[0] + i * pace, end[1] + j * pace])
            .find(|&at| leaves(at))
    }

    /// Longueur du trajet à pied d'un point à l'autre, en mètres, sans sortir du carré. Chaque pas
    /// de 3 m est jugé par la règle de marche du jeu ; on ne passe pas sous la mer.
    fn walk(&self, from: [i64; 2], to: [i64; 2]) -> Option<i64> {
        let height = |x: i64, y: i64| self.height(x, y);
        let pace = Self::PACE * Self::STEP;
        let node = |at: [i64; 2]| {
            [0, 1].map(|k| ((at[k] - self.corner[k] + pace / 2) / pace).clamp(0, Self::PACES - 1))
        };
        let place = |n: [i64; 2]| [0, 1].map(|k| self.corner[k] + n[k] * pace);
        let rank = |n: [i64; 2]| (n[1] * Self::PACES + n[0]) as usize;
        let (start, goal) = (node(from), node(to));
        let guess = |n: [i64; 2]| {
            let gap = [0, 1].map(|k| (n[k] - goal[k]) * pace);
            (gap[0] * gap[0] + gap[1] * gap[1]).isqrt()
        };
        let mut best = vec![i64::MAX; (Self::PACES * Self::PACES) as usize];
        best[rank(start)] = 0;
        let mut open =
            std::collections::BinaryHeap::from([std::cmp::Reverse((guess(start), 0, start))]);
        while let Some(std::cmp::Reverse((_, gone, at))) = open.pop() {
            if at == goal {
                return Some(gone / 1_000);
            }
            if gone > best[rank(at)] {
                continue;
            }
            for way in (0..9).filter(|&way| way != 4) {
                let next = [at[0] + way % 3 - 1, at[1] + way / 3 - 1];
                if next.iter().any(|v| !(0..Self::PACES).contains(v)) {
                    continue;
                }
                let line = [place(at), place(next)];
                let long = if way % 2 == 0 {
                    pace * 1_414 / 1_000
                } else {
                    pace
                };
                let total = gone + long;
                if total < best[rank(next)]
                    && self.height(line[1][0], line[1][1]) >= 0
                    && core_sim::slope::path::first_block(height, &line).is_none()
                {
                    best[rank(next)] = total;
                    open.push(std::cmp::Reverse((total + guess(next), total, next)));
                }
            }
        }
        None
    }

    /// Profondeur de la plus grande mare sur le fil d'une gorge : l'eau part de l'aval et remonte
    /// (inondation par priorité), et l'on lit le fond de chaque coupe en travers. Une gorge peut sortir
    /// du carré relu et y rentrer : chaque tronçon se lit depuis son propre aval.
    fn ponding(&self, posts: &[Post]) -> i32 {
        let rank = |at: [i64; 2]| {
            let [i, j] = [0, 1].map(|k| (at[k] - self.corner[k]).div_euclid(Self::STEP));
            let inside = [i, j].iter().all(|v| (1..Self::WIDE - 1).contains(v));
            inside.then_some((j * Self::WIDE + i) as usize)
        };
        let beds: Vec<Option<usize>> = (4..posts.len() - 4)
            .map(|k| {
                let (a, b) = (posts[k - 2].at, posts[k + 2].at);
                let (dx, dy) = (b[0] - a[0], b[1] - a[1]);
                let long = (dx * dx + dy * dy).isqrt();
                let [x, y] = posts[k].at;
                let cut = (-20..=20).map(|far| far * 1_000);
                let cut = cut.map(|far| rank([x - dy * far / long, y + dx * far / long]));
                cut.collect::<Option<Vec<usize>>>()?
                    .into_iter()
                    .min_by_key(|&at| self.heights[at])
            })
            .collect();
        let runs = beds.split(|bed| bed.is_none());
        let runs =
            runs.map(|run| self.ponding_run(&run.iter().flatten().copied().collect::<Vec<_>>()));
        runs.max().unwrap_or(0)
    }

    fn ponding_run(&self, beds: &[usize]) -> i32 {
        let Some(&last) = beds.last() else {
            return 0;
        };
        let mut level = vec![i32::MAX; self.heights.len()];
        level[last] = self.heights[last];
        let mut open = std::collections::BinaryHeap::from([std::cmp::Reverse((level[last], last))]);
        while let Some(std::cmp::Reverse((high, at))) = open.pop() {
            let (i, j) = (at as i64 % Self::WIDE, at as i64 / Self::WIDE);
            for (x, y) in [(i - 1, j), (i + 1, j), (i, j - 1), (i, j + 1)] {
                if [x, y].iter().all(|v| (0..Self::WIDE).contains(v)) {
                    let next = (y * Self::WIDE + x) as usize;
                    if level[next] == i32::MAX {
                        level[next] = high.max(self.heights[next]);
                        open.push(std::cmp::Reverse((level[next], next)));
                    }
                }
            }
        }
        let depth = |&at: &usize| level[at] - self.heights[at];
        beds.iter().map(depth).max().unwrap_or(0)
    }
}

/// Le sol sans ses parois : ce qu'une paroi change se lit par comparaison.
struct Bare<'a>(&'a WorldMap);

impl Relief for Bare<'_> {
    fn altitude_mm(&self, at: Vec2) -> i32 {
        self.0.altitude_mm(at)
    }

    fn trail_distance(&self, at: Vec2) -> i32 {
        self.0.trail_distance_at(at)
    }
}

#[derive(Default, Debug)]
struct WallReport {
    scarps: usize,
    gorges: usize,
    /// Longueur dressée (raise de 4 m au moins), en mètres.
    long: i64,
    /// Part des terres (cent-millièmes) au-delà de 35°, 40°, et entre 38 et 45°.
    steep: [usize; 3],
    /// Traversées droites essayées, bloquées ; détours essayés, trouvés.
    straight: (usize, usize),
    detour: (usize, usize),
    /// Détours manqués alors que le même trajet passe sur le sol sans paroi ; plus long détour (m).
    closed: usize,
    longest: i64,
    /// Bouts sans place où tenir debout à 15 m : leur paroi compte comme non contournée.
    unstood: usize,
    /// Profondeur (mm) de la plus grande mare que l'eau devrait remplir pour suivre une gorge.
    climb: i32,
    /// Lieux d'où l'on sort à pied.
    places: usize,
    /// Plus petite distance d'une paroi à un chemin (centièmes de case) et à un lieu (mètres).
    trail: i32,
    place: i64,
}

fn read_walls(seed: u64) -> WallReport {
    let ground = Ground::world(seed);
    let map = ground.map();
    let bare = Ground::new(seed, Bare(map));
    let mut report = WallReport {
        trail: i32::MAX,
        place: i64::MAX,
        ..WallReport::default()
    };
    let mut land = 0;
    for cell in (COLUMNS..CELLS - COLUMNS)
        .step_by(3)
        .filter(|&cell| is_land(map, cell))
    {
        // Un point toutes les trois cases, déplacé d'une case à l'autre : jamais la même place dans la maille.
        let at = center_of(cell);
        let shift = |k: usize| (cell * k % 48) as i64 * 1_000 - 24_000;
        let place = (i64::from(at.x) + shift(29), i64::from(at.y) + shift(37));
        let Some(slope) = ground_slope(&ground, place.0, place.1) else {
            continue;
        };
        land += 1;
        report.steep[0] += usize::from(slope > 700);
        report.steep[1] += usize::from(slope > 839);
        report.steep[2] += usize::from((781..1_000).contains(&slope));
    }
    report.steep = report.steep.map(|count| count * 100_000 / land);
    let height = |x: i64, y: i64| i64::from(ground.height_mm(x, y));
    let places = map
        .birthplaces()
        .map(|place| [i64::from(place.1.x), i64::from(place.1.y)]);
    for (rank, wall) in map.walls().iter().enumerate() {
        let gorge = wall.kind == WallKind::Gorge;
        report.scarps += usize::from(!gorge);
        report.gorges += usize::from(gorge);
        let raise = |post: &Post| post.shape.raise[0].min(post.shape.raise[1]);
        for pair in wall.posts.windows(2) {
            let [a, b] = [pair[0].at, pair[1].at];
            if raise(&pair[0]) < 4_000 {
                continue;
            }
            report.long += ((a[0] - b[0]).pow(2) + (a[1] - b[1]).pow(2)).isqrt() / 1_000;
            let here = Vec2 {
                x: a[0].rem_euclid(i64::from(WIDTH_MM)) as i32,
                y: a[1] as i32,
            };
            report.trail = report.trail.min(map.trail_distance_at(here));
            for place in places {
                let gap = (place[0] - a[0]).pow(2) + (place[1] - a[1]).pow(2);
                report.place = report.place.min(gap.isqrt() / 1_000);
            }
        }
        if rank % 10 != 0 {
            continue;
        }
        let tall = (3..wall.posts.len() - 3)
            .max_by_key(|&k| (raise(&wall.posts[k]), k))
            .unwrap();
        if raise(&wall.posts[tall]) < 6_000 {
            continue;
        }
        let (a, b) = (wall.posts[tall - 3].at, wall.posts[tall + 3].at);
        let (dx, dy) = (b[0] - a[0], b[1] - a[1]);
        let long = (dx * dx + dy * dy).isqrt();
        let at = wall.posts[tall].at;
        let side = |far: i64| [at[0] - dy * far / long, at[1] + dx * far / long];
        let ends = if gorge {
            [-64_000, 64_000]
        } else {
            [-48_000, 48_000]
        }
        .map(side);
        report.straight.0 += 1;
        let blocked = core_sim::slope::path::first_block(height, &ends).is_some();
        report.straight.1 += usize::from(blocked);
        report.detour.0 += 1;
        let patch = Patch::read(&ground, at);
        if gorge {
            report.climb = report.climb.max(patch.ponding(&wall.posts));
        }
        let between = |patch: &Patch| patch.walk(patch.stand(ends[0])?, patch.stand(ends[1])?);
        let lost = ends.iter().filter(|&&end| patch.stand(end).is_none());
        report.unstood += lost.count();
        match between(&patch) {
            Some(metres) => {
                report.detour.1 += 1;
                report.longest = report.longest.max(metres);
            }
            None => {
                println!("seed {seed}: wall {rank} shut, gorge {gorge}, at {at:?}");
                let open = between(&Patch::read(&bare, at)).is_some();
                report.closed += usize::from(open);
            }
        }
    }
    for at in places {
        let far = 230_000;
        let patch = Patch::read(&ground, at);
        let out = [[far, 0], [-far, 0], [0, far], [0, -far]];
        let free = |d: &[i64; 2]| patch.walk(at, [at[0] + d[0], at[1] + d[1]]).is_some();
        report.places += usize::from(out.iter().any(free));
    }
    report
}

#[test]
#[ignore = "ten worlds read at three metres: run in release"]
fn planet_walls_stop_a_walker_and_can_be_bypassed() {
    let found: Vec<WallReport> = std::thread::scope(|scope| {
        let hands: Vec<_> = (1..=10)
            .map(|seed| scope.spawn(move || read_walls(seed)))
            .collect();
        hands.into_iter().map(|hand| hand.join().unwrap()).collect()
    });
    for (k, report) in found.iter().enumerate() {
        println!("seed {}: {report:?}", k + 1);
    }
    for (k, report) in found.iter().enumerate() {
        let seed = k + 1;
        assert!(report.steep[1] > 0, "seed {seed}: no wall");
        assert!(report.scarps > 100 && report.gorges > 30, "seed {seed}");
        // 30 m d'un chemin garanti au moins, tracé dévié compris ; rien près d'un lieu.
        assert!(report.trail > 100 && report.place > 300, "seed {seed}");
        assert!(
            report.climb < 500,
            "seed {seed}: a gorge holds its water back"
        );
        let (tried, stopped) = report.straight;
        assert_eq!(tried, stopped, "seed {seed}: a wall lets a walker through");
        // Le reste manque aussi sans paroi : un pays trop raviné.
        let (tried, found) = report.detour;
        assert!(found * 10 > tried * 9 && report.closed <= 1, "seed {seed}");
        assert!(
            report.unstood <= 1,
            "seed {seed}: nowhere to stand by a wall"
        );
        assert_eq!(report.places, 10, "seed {seed}: a birthplace is shut in");
    }
}

/// Distance (mm) à l'eau de lac la plus proche, à 60 m au plus, au pas du mètre : là où le sol fini
/// passe sous la nappe, pas là où la carte met des cases de lac.
fn lake_gap(ground: &Ground<WorldMap>, lakes: &Lakes, [x, y]: [i64; 2]) -> Option<i64> {
    const FAR: i64 = 60;
    let square = (-FAR..=FAR).flat_map(|j| (-FAR..=FAR).map(move |i| (i * i + j * j, i, j)));
    let wet = |&(_, i, j): &(i64, i64, i64)| {
        let (x, y) = (x + i * 1_000, y + j * 1_000);
        lakes
            .level_mm(ground, x, y)
            .is_some_and(|level| ground.height_mm(x, y) < level)
    };
    let near = square.filter(|place| place.0 <= FAR * FAR).filter(wet);
    near.min().map(|(far, _, _)| (far * 1_000_000).isqrt())
}

/// Ce qui empêcherait de vivre là où l'on arrive vraiment (`Ground::landing`), lieu par lieu.
fn hard_landings(ground: &Ground<WorldMap>) -> Vec<String> {
    /// Une paroi se sent jusque-là : portée d'une gorge, demi-gorge et écart de son tracé.
    const CLEAR_MM: i64 = 215_000;
    /// Le gîte se choisit à 25 m au plus de l'arrivée : aucun lac jusque-là.
    const DEN_MM: i64 = 25_000;
    let map = ground.map();
    let lakes = Lakes::shared(map);
    let turn = i64::from(WIDTH_MM);
    let height = |x: i64, y: i64| i64::from(ground.height_mm(x, y));
    let mut faults = Vec::new();
    if let Err(blocked) = walk_trails(ground) {
        faults.push(blocked);
    }
    for (key, near) in map.birthplaces() {
        let at = ground.landing(near);
        let (x, y) = (i64::from(at.x), i64::from(at.y));
        // Le corps et ses premiers pas : le point, puis huit directions à 3 et 6 m.
        let around = (0..17).map(|k: i64| {
            let angle = (k % 8) as f64 * std::f64::consts::FRAC_PI_4;
            let far = [0.0, 3_000.0, 6_000.0][((k + 7) / 8) as usize];
            [
                x + (angle.cos() * far) as i64,
                y + (angle.sin() * far) as i64,
            ]
        });
        let around: Vec<[i64; 2]> = around.collect();
        let wet = |&[x, y]: &[i64; 2]| {
            let water = lakes.level_mm(ground, x, y).unwrap_or(0).max(0);
            ground.height_mm(x, y) <= water
        };
        // 20° (`EASY_CLIMB`) au plus sous les pieds, et chaque premier pas se marche.
        let level = ground_slope(ground, x, y).is_some_and(|slope| slope <= 364);
        let stuck = |&to: &[i64; 2]| {
            to != [x, y] && core_sim::slope::path::first_block(height, &[[x, y], to]).is_some()
        };
        let posts = map.walls().iter().flat_map(|wall| &wall.posts);
        let wall = posts.map(|post| {
            let dx = (post.at[0] - x + turn / 2).rem_euclid(turn) - turn / 2;
            (dx * dx + (post.at[1] - y).pow(2)).isqrt()
        });
        // Le lieu est au bout d'un chemin garanti, relu plus haut : le rejoindre, c'est partir.
        let dx = (i64::from(near.x) - x + turn / 2).rem_euclid(turn) - turn / 2;
        let home = [x + dx, i64::from(near.y)];
        let lake = lake_gap(ground, &lakes, [x, y]);
        if let Some(far) = lake {
            println!("seed {} {key}: a lake {far} mm away", map.seed());
        }
        let checks = [
            ("wet", around.iter().any(wet)),
            ("beside a lake", lake.is_some_and(|far| far < DEN_MM)),
            ("steep", !level || around.iter().any(stuck)),
            ("on a wall", wall.min().is_some_and(|far| far < CLEAR_MM)),
            (
                "cut from its trail",
                Patch::read(ground, [x, y]).walk([x, y], home).is_none(),
            ),
        ];
        for (what, _) in checks.into_iter().filter(|check| check.1) {
            let far = (dx * dx + (home[1] - y).pow(2)).isqrt() / 1_000;
            faults.push(format!(
                "seed {} {key}: {what}, at {x}, {y}, {far} m from the place",
                map.seed()
            ));
        }
    }
    faults
}

/// Les vies déjà commencées reprennent à leur lieu de naissance : quarante graines.
#[test]
#[ignore = "forty worlds read at one metre: run in release"]
fn planet_newborns_land_dry_flat_and_free() {
    let next = std::sync::atomic::AtomicU64::new(1);
    let faults = std::sync::Mutex::new(Vec::new());
    std::thread::scope(|scope| {
        for _ in 0..4 {
            scope.spawn(|| loop {
                let seed = next.fetch_add(1, std::sync::atomic::Ordering::Relaxed);
                if seed > 40 {
                    return;
                }
                let found = hard_landings(&Ground::world(seed));
                println!("seed {seed}: {} faults", found.len());
                faults.lock().unwrap().extend(found);
            });
        }
    });
    let faults = faults.into_inner().unwrap();
    assert!(faults.is_empty(), "{}", faults.join("\n"));
}

// Les dix lieux (règle 15), relus sur la carte finie sans passer par la table qui les pose.

/// Ce qu'on trouve autour d'un lieu. Distances en cases de 48 m.
struct Site<'a> {
    map: &'a WorldMap,
    cell: usize,
    biome: Biome,
    /// °C et part d'eau (%), au degré d'arrondi de `climate_at` près.
    warmth: f64,
    water: i32,
    metres: i32,
    coast: i32,
}

impl Site<'_> {
    fn read(map: &WorldMap, rank: usize) -> Site<'_> {
        let at = map.birthplaces()[rank].1;
        let (cell, climate) = (cell_at(at), map.climate_at(at));
        let mut site = Site {
            map,
            cell,
            biome: climate.biome,
            warmth: f64::from(climate.temperature) * 0.8 - 20.0,
            water: climate.water,
            metres: map.altitudes_mm()[cell] / 1_000,
            coast: 0,
        };
        site.coast = site.nearest(60, |n| !is_land(map, n));
        site
    }

    /// Les cases à `far` au plus, avec leur distance.
    fn near(&self, far: i32) -> impl Iterator<Item = (usize, i32)> {
        let (column, row) = ((self.cell % COLUMNS) as i32, (self.cell / COLUMNS) as i32);
        let square = (-far..=far).flat_map(move |dy| (-far..=far).map(move |dx| (dx, dy)));
        square
            .filter(move |&(dx, dy)| {
                dx * dx + dy * dy <= far * far && (0..ROWS as i32).contains(&(row + dy))
            })
            .map(move |(dx, dy)| {
                let x = (column + dx).rem_euclid(COLUMNS as i32) as usize;
                let y = (row + dy) as usize;
                (y * COLUMNS + x, (dx * dx + dy * dy).isqrt())
            })
    }

    /// Distance à la première case qui convient ; `far + 1` s'il n'y en a pas.
    fn nearest(&self, far: i32, fits: impl Fn(usize) -> bool) -> i32 {
        let found = self.near(far).filter(|&(n, _)| fits(n)).map(|(_, d)| d);
        found.min().unwrap_or(far + 1)
    }

    fn to_biome(&self, far: i32, biome: Biome) -> i32 {
        self.nearest(far, |n| {
            self.map.biomes()[n] == biome && is_land(self.map, n)
        })
    }

    /// Distance à une embouchure d'un tel débit.
    fn to_mouth(&self, far: i32, flow: i32) -> i32 {
        self.nearest(far, |n| {
            let map = self.map;
            is_land(map, n) && map.discharge(n) >= flow && !is_land(map, map.downstream(n))
        })
    }

    /// Fond de mer le plus bas à `far` au plus, en mètres sous le niveau 0.
    fn depth(&self, far: i32) -> i32 {
        let sea = self.near(far).filter(|&(n, _)| !is_land(self.map, n));
        sea.map(|(n, _)| -self.map.altitudes_mm()[n] / 1_000)
            .max()
            .unwrap_or(0)
    }

    /// Dénivelé et altitude moyenne des terres à `far` au plus, en mètres.
    fn country(&self, far: i32) -> (i32, i32) {
        let land = self.near(far).filter(|&(n, _)| is_land(self.map, n));
        let high: Vec<i32> = land.map(|(n, _)| self.map.altitudes_mm()[n]).collect();
        let mean = high.iter().map(|&h| i64::from(h)).sum::<i64>() / high.len() as i64;
        let relief = high.iter().max().unwrap() - high.iter().min().unwrap();
        (relief / 1_000, (mean / 1_000) as i32)
    }

    /// Part (%) de terre à `far` au plus.
    fn land_share(&self, far: i32) -> usize {
        let dry = self.near(far).filter(|&(n, _)| is_land(self.map, n));
        dry.count() * 100 / self.near(far).count()
    }

    /// Part (%) des directions où, vu de la rive, une terre ferme l'horizon à moins de 3 km.
    fn sheltered(&self) -> i32 {
        let shore = self.near(12).filter(|&(n, _)| !is_land(self.map, n));
        let Some((shore, _)) = shore.min_by_key(|&(n, d)| (d, n)) else {
            return 0;
        };
        let (x, y) = ((shore % COLUMNS) as f64, (shore / COLUMNS) as f64);
        let closed = (0..72).filter(|ray| {
            let (south, east) = (f64::from(*ray) * std::f64::consts::TAU / 72.0).sin_cos();
            (4..=66).any(|step| {
                let row = (y + south * f64::from(step)).round();
                let row = row.clamp(0.0, ROWS as f64 - 1.0) as usize;
                let column = (x + east * f64::from(step)).round() as i64;
                let column = column.rem_euclid(COLUMNS as i64) as usize;
                is_land(self.map, row * COLUMNS + column)
            })
        });
        closed.count() as i32 * 100 / 72
    }
}

/// Relit un lieu sur les dix graines. `check` rend les règles et si elles tiennent.
fn check_site<const N: usize>(rank: usize, check: impl Fn(&Site) -> [(&'static str, bool); N]) {
    let mut faults = Vec::new();
    for map in ten() {
        let site = Site::read(map, rank);
        let (seed, key) = (map.seed(), map.birthplaces()[rank].0);
        let text = format!(
            "seed {seed} {key}: {:?}, {:.1} °C, water {} %, {} m high, coast at {} m",
            site.biome,
            site.warmth,
            site.water,
            site.metres,
            site.coast * 48
        );
        println!("{text}");
        let broken = check(&site).into_iter().filter(|(_, holds)| !holds);
        faults.extend(broken.map(|(rule, _)| format!("{text}: not {rule}")));
    }
    assert!(faults.is_empty(), "{}", faults.join("\n"));
}

/// Entre deux températures, à l'arrondi près (0,4 °C).
fn between(site: &Site, low: f64, high: f64) -> bool {
    (low - 0.41..=high + 0.41).contains(&site.warmth)
}

#[test]
#[ignore = "ten maps: run in release"]
fn planet_low_streets_is_a_mild_harbour() {
    check_site(0, |site| {
        [
            ("15 to 21 °C", between(site, 15.0, 21.0)),
            ("humid", site.water >= 52),
            (
                "forest or shore",
                [Biome::TemperateForest, Biome::Coast].contains(&site.biome),
            ),
            ("low", site.metres <= 14 && site.country(8).1 <= 25),
            ("on the coast", (2..=8).contains(&site.coast)),
            ("sheltered", site.sheltered() >= 55),
            ("in a bay, not on a cape", site.land_share(16) >= 68),
            ("by a large mouth", site.to_mouth(15, 1_500) <= 15),
        ]
    });
}

#[test]
#[ignore = "ten maps: run in release"]
fn planet_meltwater_pool_is_where_ice_melts() {
    check_site(1, |site| {
        [
            ("thawing", between(site, -12.5, 0.0)),
            (
                "tundra or ice",
                [Biome::Tundra, Biome::Ice].contains(&site.biome),
            ),
            ("300 m from land ice", site.to_biome(6, Biome::Ice) <= 6),
            ("ashore", site.coast >= 5),
        ]
    });
}

#[test]
#[ignore = "ten maps: run in release"]
fn planet_red_pit_is_in_dry_hills() {
    check_site(2, |site| {
        [
            ("14 to 20 °C", between(site, 14.0, 20.0)),
            ("dry", site.water <= 51),
            (
                "maquis or steppe",
                [Biome::Maquis, Biome::Grassland].contains(&site.biome),
            ),
            ("1 km from the sea", site.coast > 20),
            ("hard rock", site.map.fields().hardness[site.cell] >= 600),
            ("hills", (70..=250).contains(&site.country(10).0)),
        ]
    });
}

#[test]
#[ignore = "ten maps: run in release"]
fn planet_chimneys_stand_by_a_deep_cold_sea() {
    check_site(3, |site| {
        [
            ("cold", between(site, -6.0, 8.0)),
            ("volcanic", site.biome == Biome::Volcanic),
            ("on the coast", (2..=8).contains(&site.coast)),
            ("by deep water", site.depth(25) >= 40),
        ]
    });
}

#[test]
#[ignore = "ten maps: run in release"]
fn planet_brine_is_a_frozen_hollow() {
    check_site(4, |site| {
        [
            ("below -10 °C", site.warmth <= -10.0),
            ("dry", site.water <= 46),
            ("ice", site.biome == Biome::Ice),
            ("near the coast", (3..=15).contains(&site.coast)),
            ("in a hollow", site.country(14).1 >= site.metres + 4),
        ]
    });
}

#[test]
#[ignore = "ten maps: run in release"]
fn planet_sunken_marsh_is_in_a_warm_delta() {
    check_site(5, |site| {
        [
            ("22 to 28 °C", between(site, 22.0, 28.2)),
            ("humid", site.water >= 55),
            ("marsh", site.biome == Biome::Marsh),
            ("low", site.metres <= 14),
            ("in a delta", site.to_mouth(10, 4_000) <= 10),
        ]
    });
}

#[test]
#[ignore = "ten maps: run in release"]
fn planet_white_lagoon_is_a_desert_shoal() {
    check_site(6, |site| {
        [
            ("above 22 °C", between(site, 22.0, 32.0)),
            ("arid", site.water <= 20),
            (
                "desert or shore",
                [Biome::Desert, Biome::Coast].contains(&site.biome),
            ),
            ("on the coast", (2..=7).contains(&site.coast)),
            ("by shallow water", site.depth(9) <= 9),
        ]
    });
}

#[test]
#[ignore = "ten maps: run in release"]
fn planet_iridescent_slick_is_on_a_closed_sea() {
    check_site(7, |site| {
        [
            ("12 to 18 °C", between(site, 12.0, 18.0)),
            ("arid", site.water <= 30),
            (
                "desert, steppe or shore",
                [Biome::Desert, Biome::Grassland, Biome::Coast].contains(&site.biome),
            ),
            ("low", site.metres <= 20),
            ("on the coast", (2..=7).contains(&site.coast)),
            ("closed", site.sheltered() >= 68),
        ]
    });
}

#[test]
#[ignore = "ten maps: run in release"]
fn planet_two_water_lake_holds_its_lake() {
    check_site(8, |site| {
        let map = site.map;
        let lake: Vec<usize> = (site.near(24).map(|(n, _)| n))
            .filter(|&n| map.waters()[n] == Water::Lake)
            .collect();
        let deep = |&n: &usize| map.lake_level_mm(n).unwrap_or(0) - map.altitudes_mm()[n];
        let wet = |n| map.waters()[n] == Water::Lake;
        [
            ("20 to 27 °C", between(site, 19.8, 27.5)),
            ("humid", site.water >= 48),
            (
                "warm forest or savanna",
                [Biome::Rainforest, Biome::TemperateForest, Biome::Savanna].contains(&site.biome),
            ),
            ("inland", site.coast >= 11),
            ("beside the lake", site.nearest(13, wet) <= 13),
            ("a large lake", lake.len() >= 80),
            (
                "a deep lake",
                lake.iter().map(deep).max().unwrap_or(0) >= 8_000,
            ),
            ("near a volcano", site.to_biome(26, Biome::Volcanic) <= 26),
        ]
    });
}

#[test]
#[ignore = "ten maps: run in release"]
fn planet_silent_ring_is_far_from_everything() {
    check_site(9, |site| {
        let others = site.map.birthplaces().map(|place| cell_at(place.1));
        let near = site.nearest(104, |n| n != site.cell && others.contains(&n));
        [
            ("5 to 9 °C", between(site, 5.2, 9.0)),
            (
                "forest or steppe",
                [Biome::TemperateForest, Biome::Grassland].contains(&site.biome),
            ),
            ("2 km inland", site.coast >= 39),
            ("5 km from the others", near > 104),
            ("off any volcano", site.to_biome(30, Biome::Volcanic) > 30),
        ]
    });
}

/// Un point que l'on voit d'un lieu de naissance, les yeux à 1,5 m.
struct Seen {
    metres: i32,
    /// Hauteur au-dessus des pieds, en mètres.
    above: f64,
    biome: Biome,
    water: bool,
    /// À moins d'une case et demie d'une embouchure de 4 000 au moins.
    mouth: bool,
}

/// Ce qu'on voit en naissant, à 250 m au plus et à 20° au plus du cap de départ. Le sujet se lit
/// sur le sol fini, sans passer par la case que la carte a retenue. Aucune paroi à moins de 400 m.
fn first_sight(map: &WorldMap, rank: usize) -> Vec<Seen> {
    let ground = Ground::new(map.seed(), Bare(map));
    let site = Site::read(map, rank);
    let mouths: Vec<usize> = (site.near(8).map(|(n, _)| n))
        .filter(|&n| {
            let sea = !is_land(map, map.downstream(n));
            is_land(map, n) && sea && map.discharge(n) >= 4_000
        })
        .collect();
    let feet = ground.landing(map.birthplaces()[rank].1);
    let level = f64::from(ground.height_mm(i64::from(feet.x), i64::from(feet.y)));
    let mut seen = Vec::new();
    for ray in -4..=4 {
        let angle = f64::from(map.outlooks()[rank].heading + ray * 5).to_radians();
        let mut horizon = f64::MIN;
        for metres in (4..=250).step_by(3) {
            let far = f64::from(metres) * 1_000.0;
            let x = i64::from(feet.x) + (angle.cos() * far) as i64;
            let y = i64::from(feet.y) + (angle.sin() * far) as i64;
            let at = Vec2 {
                x: x.rem_euclid(i64::from(WIDTH_MM)) as i32,
                y: y as i32,
            };
            let cell = cell_at(at);
            let bed = ground.height_mm(x, y);
            let surface = map.lake_level_mm(cell).unwrap_or(0).max(0);
            let top = f64::from(bed.max(surface));
            let slope = (top - level - 1_500.0) / far;
            if slope <= horizon {
                continue;
            }
            horizon = slope;
            let near = |&n: &usize| {
                let place = center_of(n);
                f64::from(place.x - at.x).hypot(f64::from(place.y - at.y)) < 72_000.0
            };
            seen.push(Seen {
                metres,
                above: (top - level) / 1_000.0,
                biome: map.climate_at(at).biome,
                water: bed < surface,
                mouth: mouths.iter().any(near),
            });
        }
    }
    seen
}

/// Sur les dix graines : `subject` se voit en naissant, à `far` mètres au plus.
fn check_view(rank: usize, kind: Subject, far: i32, subject: impl Fn(&Seen) -> bool) {
    let mut faults = Vec::new();
    for map in ten() {
        let outlook = map.outlooks()[rank];
        let seen = first_sight(map, rank);
        let first = seen.iter().filter(|s| subject(s)).map(|s| s.metres).min();
        let text = format!("seed {}: {outlook:?}, seen at {first:?} m", map.seed());
        println!("{text}");
        let fits = outlook.subject == kind && (0..360).contains(&outlook.heading);
        if !fits || first.is_none_or(|metres| metres > far) {
            faults.push(text);
        }
    }
    assert!(faults.is_empty(), "{}", faults.join("\n"));
}

#[test]
#[ignore = "ten maps: run in release"]
fn planet_low_streets_sees_its_sea() {
    check_view(0, Subject::Sea, 200, |s| s.water);
}

#[test]
#[ignore = "ten maps: run in release"]
fn planet_meltwater_pool_sees_its_ice() {
    check_view(1, Subject::Ice, 200, |s| s.biome == Biome::Ice);
}

#[test]
#[ignore = "ten maps: run in release"]
fn planet_red_pit_sees_its_hillside() {
    check_view(2, Subject::Slope, 250, |s| s.above >= 12.0);
}

#[test]
#[ignore = "ten maps: run in release"]
fn planet_chimneys_sees_its_volcano() {
    check_view(3, Subject::Volcano, 250, |s| {
        s.above >= 25.0 && s.biome == Biome::Volcanic
    });
}

#[test]
#[ignore = "ten maps: run in release"]
fn planet_brine_sees_its_ice() {
    check_view(4, Subject::Ice, 200, |s| s.biome == Biome::Ice);
}

#[test]
#[ignore = "ten maps: run in release"]
fn planet_sunken_marsh_sees_its_river_mouth() {
    check_view(5, Subject::Mouth, 250, |s| s.mouth);
}

#[test]
#[ignore = "ten maps: run in release"]
fn planet_white_lagoon_sees_its_sea() {
    check_view(6, Subject::Sea, 200, |s| s.water);
}

#[test]
#[ignore = "ten maps: run in release"]
fn planet_iridescent_slick_sees_its_sea() {
    check_view(7, Subject::Sea, 200, |s| s.water);
}

#[test]
#[ignore = "ten maps: run in release"]
fn planet_two_water_lake_sees_its_lake() {
    check_view(8, Subject::Lake, 200, |s| s.water);
}

#[test]
#[ignore = "ten maps: run in release"]
fn planet_silent_ring_sees_its_round_lake() {
    check_view(9, Subject::Lake, 200, |s| s.water);
}

/// Jamais deux à moins de 3 km, trois au plus dans un rayon de 6 km, deux continents au moins.
#[test]
#[ignore = "ten maps: run in release"]
fn planet_birthplaces_are_spread() {
    let mut faults = Vec::new();
    for map in ten() {
        let cells = map.birthplaces().map(|place| cell_at(place.1));
        let gap = |a: usize, b: usize| -> f64 {
            let dx = (a % COLUMNS).abs_diff(b % COLUMNS);
            let dx = dx.min(COLUMNS - dx) as f64;
            dx.hypot((a / COLUMNS).abs_diff(b / COLUMNS) as f64) * 0.048
        };
        let mut nearest = f64::MAX;
        for (rank, &cell) in cells.iter().enumerate() {
            let others = cells.iter().filter(|&&other| other != cell);
            let far: Vec<f64> = others.map(|&other| gap(cell, other)).collect();
            nearest = far.iter().copied().fold(nearest, f64::min);
            if far.iter().filter(|&&km| km <= 6.0).count() > 2 {
                faults.push(format!("seed {}: a cluster around {rank}", map.seed()));
            }
        }
        // Le continent d'un lieu : tout ce qu'on atteint sans toucher la mer.
        let mut seen = vec![false; CELLS];
        let mut lands = 0;
        for &cell in &cells {
            lands += usize::from(!seen[cell]);
            let mut open = vec![cell];
            while let Some(at) = open.pop() {
                if std::mem::replace(&mut seen[at], true) {
                    continue;
                }
                let sides = [at - 1, at + 1, at - COLUMNS, at + COLUMNS];
                open.extend(sides.into_iter().filter(|&n| is_land(map, n) && !seen[n]));
            }
        }
        let seed = map.seed();
        println!("seed {seed}: closest pair {nearest:.1} km, {lands} lands");
        if nearest < 3.0 || lands < 2 {
            faults.push(format!("seed {seed}: {nearest:.1} km, {lands} lands"));
        }
    }
    assert!(faults.is_empty(), "{}", faults.join("\n"));
}

/// Morceaux d'un groupe de provinces où l'on marche sous 30° : à chaque case, le numéro de son
/// morceau. Une nage de 200 m au plus relie deux rives si `swim` ; sinon, à pied sec.
fn walkable_pieces(map: &WorldMap, swim: bool, home: impl Fn(usize) -> bool) -> Vec<usize> {
    let height = |cell: usize| i64::from(map.altitudes_mm()[cell].max(0));
    let firm = |cell: usize| {
        let (row, x) = (cell - cell % COLUMNS, cell % COLUMNS);
        let east = height(row + (x + 1) % COLUMNS) - height(row + (x + COLUMNS - 1) % COLUMNS);
        let south = height(cell + COLUMNS) - height(cell - COLUMNS);
        (east * east + south * south).isqrt() * 1_000 / 96_000 <= i64::from(HARD_CLIMB)
    };
    // 0 : fermé ; 1 : eau où nager ; 2 : sol.
    let kind = |cell: usize| {
        if !(COLUMNS..CELLS - COLUMNS).contains(&cell) || !home(cell) {
            0
        } else if map.is_ground(cell) {
            2 * u8::from(firm(cell) && (swim || is_land(map, cell)))
        } else {
            u8::from(swim)
        }
    };
    let kind: Vec<u8> = (0..CELLS).map(kind).collect();
    let mut piece = vec![0; CELLS];
    let mut count = 0;
    for start in (0..CELLS).filter(|&cell| kind[cell] == 2) {
        if piece[start] != 0 {
            continue;
        }
        count += 1;
        piece[start] = count;
        // La plus courte nage en cours pour chaque case d'eau, en mètres.
        let mut swum = std::collections::BTreeMap::new();
        let mut open = vec![(start, 0)];
        while let Some((at, metres)) = open.pop() {
            for (dx, dy) in (0..9)
                .map(|k| (k % 3, k / 3))
                .filter(|&side| side != (1, 1))
            {
                let x = (at % COLUMNS + COLUMNS + dx - 1) % COLUMNS;
                let n = (at / COLUMNS + dy - 1) * COLUMNS + x;
                let run = if dx != 1 && dy != 1 { 68 } else { 48 };
                let on_foot = kind[at] == 2 && kind[n] == 2;
                let rise = i64::from((map.altitudes_mm()[n] - map.altitudes_mm()[at]).abs());
                let far = if on_foot { 0 } else { metres + run };
                if kind[n] == 0 || far > 200 || (on_foot && rise > run * i64::from(HARD_CLIMB)) {
                    continue;
                }
                if kind[n] == 2 && piece[n] == 0 {
                    piece[n] = count;
                    open.push((n, 0));
                } else if kind[n] == 1 && swum.get(&n).is_none_or(|&least| far < least) {
                    swum.insert(n, far);
                    open.push((n, far));
                }
            }
        }
    }
    piece
}

/// `Province::by_land` : relu par une autre marche, sur dix graines.
#[test]
#[ignore = "ten maps: run in release"]
fn planet_by_land_agrees_with_the_map() {
    let province = |cell: usize| cell / COLUMNS / 168 * 8 + cell % COLUMNS / 168;
    let mut faults = Vec::new();
    for map in ten() {
        // Une case du plus grand morceau de chaque province.
        let largest: Vec<Option<usize>> = (0..32)
            .map(|index| {
                let piece = walkable_pieces(map, false, |cell| province(cell) == index);
                let mut sizes = std::collections::BTreeMap::new();
                for cell in (0..CELLS).filter(|&cell| piece[cell] != 0) {
                    sizes.entry(piece[cell]).or_insert((0, cell)).0 += 1;
                }
                sizes.into_values().max().map(|(_, cell)| cell)
            })
            .collect();
        let mut counts = [0; 2];
        for index in 0..32 {
            let east = index / 8 * 8 + (index + 1) % 8;
            for (side, other) in [east, index + 8].into_iter().enumerate() {
                let found = map.provinces()[index].by_land[side];
                counts[usize::from(found)] += 1;
                let ends = largest.get(other).map(|&to| (largest[index], to));
                let linked = match ends {
                    Some((Some(a), Some(b))) => {
                        let home = |cell| [index, other].contains(&province(cell));
                        let piece = walkable_pieces(map, true, home);
                        piece[a] == piece[b]
                    }
                    _ => false,
                };
                if linked != found {
                    faults.push(format!("seed {}: {index} to {other}", map.seed()));
                }
            }
        }
        println!(
            "seed {}: {} by land, {} not",
            map.seed(),
            counts[1],
            counts[0]
        );
        if counts.contains(&0) {
            faults.push(format!("seed {}: all the same {counts:?}", map.seed()));
        }
    }
    assert!(faults.is_empty(), "{}", faults.join("\n"));
}

/// Points à écouter : partout sur la carte, à toute place dans une case.
fn ears(step: usize) -> impl Iterator<Item = Vec2> {
    (0..CELLS).step_by(step).map(|cell| {
        let (at, k) = (center_of(cell), (cell % 9_973) as i32);
        Vec2 {
            x: at.x + k * 7_919 % 48_000 - 24_000,
            y: at.y + k * 6_101 % 48_000 - 24_000,
        }
    })
}

/// Même graine, mêmes nombres, en debug comme en release. Et un tour du monde ne change rien.
#[test]
fn heard_is_frozen_and_wraps() {
    let map = map();
    let mut hash = 0xCBF2_9CE4_8422_2325u64;
    let mut found = [0; 2];
    for at in ears(991) {
        let heard = around(map, at);
        let turned = Vec2 {
            x: at.x + WIDTH_MM,
            y: at.y,
        };
        assert_eq!(heard, around(map, turned));
        assert_eq!(heard.biomes.iter().sum::<u16>(), 1_000, "{at:?}");
        assert!((0..=1_000).contains(&heard.ridge));
        assert!(heard.sea_mm.is_none_or(|mm| mm <= SEA_REACH_MM));
        for (rank, (mm, way)) in [
            (heard.sea_mm, heard.sea_way),
            (heard.river_mm, heard.river_way),
        ]
        .into_iter()
        .enumerate()
        {
            let long = (way[0] * way[0] + way[1] * way[1]).isqrt();
            let unit = mm.is_none_or(|mm| mm == 0) || (997..=1_000).contains(&long);
            assert!(unit && (mm.is_some() || long == 0), "{at:?}: {way:?}");
            found[rank] += u32::from(mm.is_some());
        }
        let values = heard.biomes.map(i32::from).into_iter().chain([
            heard.sea_mm.unwrap_or(-1),
            heard.sea_way[0],
            heard.sea_way[1],
            heard.river_mm.unwrap_or(-1),
            heard.river_way[0],
            heard.river_way[1],
            heard.river_flow,
            heard.altitude_mm,
            heard.ridge,
        ]);
        for value in values {
            hash = (hash ^ u64::from(value as u32)).wrapping_mul(0x0000_0100_0000_01B3);
        }
    }
    assert!(found[0] > 100 && found[1] > 50, "{found:?}");
    assert_eq!(hash, HEARD, "{hash:#018x}");
}

/// Le long d'un bout droit de rivière loin de toute autre : la distance est celle du pas de côté,
/// et le sens, son contraire.
#[test]
fn heard_river_is_where_the_map_draws_it() {
    let map = map();
    let is_river = |cell: usize| map.waters()[cell] == Water::River;
    let mut tried = 0;
    for cell in (COLUMNS..CELLS - COLUMNS).filter(|&cell| is_river(cell)) {
        // Vers l'est ou vers le sud, prolongé tout droit d'une case de part et d'autre.
        let next = map.downstream(cell);
        let step = next.wrapping_sub(cell);
        if step != 1 && step != COLUMNS || !is_river(cell - step) || !is_river(next) {
            continue;
        }
        if map.downstream(cell - step) != cell || map.downstream(next) != next + step {
            continue;
        }
        // Rien d'autre à portée que ce qui coule sur la même ligne.
        let same = |near: usize| match step {
            1 => near / COLUMNS == cell / COLUMNS,
            _ => near % COLUMNS == cell % COLUMNS,
        };
        if disc(cell, 8).any(|(near, _)| is_river(near) && !same(near)) {
            continue;
        }
        let (at, flow) = (center_of(cell), map.discharge(cell));
        let (half, aside) = (24_000, 37_000);
        let (ear, way) = if step == 1 {
            ((at.x + half, at.y + aside), [0, -1_000])
        } else {
            ((at.x + aside, at.y + half), [-1_000, 0])
        };
        let heard = around(map, Vec2 { x: ear.0, y: ear.1 });
        let mm = heard.river_mm.expect("a river at 37 m");
        // Le débit monte vers l'aval : un bout voisin, plus gros, peut être un peu plus fort.
        if heard.river_flow == flow {
            assert!((mm - aside).abs() <= 1, "{cell}: {mm}");
            assert_eq!(heard.river_way, way);
            tried += 1;
        }
    }
    assert!(tried >= 5, "{tried}");
}

/// La distance à la mer est celle du sol fini, là où passe son altitude 0.
#[test]
fn heard_sea_is_where_the_ground_meets_it() {
    let map = map();
    let ground = Ground::new(SEED, Bare(map));
    let wet = |x: i64, y: i64| ground.height_mm(x, y) <= 0;
    let coast = |&cell: &usize| {
        let open = |near: usize| map.waters()[near] == Water::Sea && map.altitudes_mm()[near] <= 0;
        map.waters()[cell] == Water::Land && disc(cell, 1).any(|(near, _)| open(near))
    };
    let shores: Vec<usize> = (COLUMNS..CELLS - COLUMNS).filter(coast).collect();
    let mut gaps = Vec::new();
    for &cell in shores.iter().step_by(shores.len() / 60) {
        let at = center_of(cell);
        let (x, y) = (i64::from(at.x), i64::from(at.y));
        let here = wet(x, y);
        let heard = around(map, at);
        // Le premier point de l'autre bord, par cercles de 2 m.
        let across = (1..100).map(|k| k * 2_000).find(|&far| {
            (0..64).any(|k| {
                let turn = f64::from(k) * std::f64::consts::TAU / 64.0;
                let [dx, dy] = [turn.cos(), turn.sin()].map(|v| (v * far as f64) as i64);
                wet(x + dx, y + dy) != here
            })
        });
        let (Some(across), Some(mm)) = (across, heard.sea_mm) else {
            panic!("{cell}: no shore within 200 m");
        };
        // Le même côté, sauf les pieds dans l'eau.
        assert!((heard.altitude_mm <= 0) == here || mm < 3_000, "{cell}");
        gaps.push((i64::from(mm) - across + 1_000).abs());
    }
    gaps.sort();
    let (middle, tenth) = (gaps[gaps.len() / 2], gaps[gaps.len() * 9 / 10]);
    assert!(middle < 6_000 && tenth < 16_000, "{middle} {tenth} mm");
}

/// Des trajets droits d'un mètre en un mètre, dont un par la couture : ni bord de case, ni bord de
/// biome, ni rivière, ni rivage ne fait de marche.
#[test]
fn heard_has_no_step() {
    let map = map();
    let births = map.birthplaces();
    let starts = births.iter().take(4).map(|(_, at)| *at);
    let seam = (0..ROWS).find(|row| {
        let cell = row * COLUMNS;
        map.waters()[cell] == Water::Land && map.waters()[cell + COLUMNS - 1] == Water::Land
    });
    let seam = seam.map(|row| Vec2 {
        x: WIDTH_MM - 700_000,
        y: center_of(row * COLUMNS).y,
    });
    let (mut kinds, mut shores, mut banks) = ([false; 12], 0, 0);
    for start in starts.chain(seam) {
        let mut last = around(map, start);
        for metre in 1..1_500 {
            let at = Vec2 {
                x: start.x + metre * 1_000,
                y: start.y + metre * 300,
            };
            let heard = around(map, at);
            let gap = |a: i32, b: i32| (a - b).abs();
            for (biome, (now, before)) in heard.biomes.into_iter().zip(last.biomes).enumerate() {
                kinds[biome] |= now > 0;
                assert!(gap(now.into(), before.into()) <= 8, "{at:?} biome {biome}");
            }
            assert!(gap(heard.ridge, last.ridge) <= 40, "{at:?} ridge");
            assert!(gap(heard.altitude_mm, last.altitude_mm) < 3_000, "{at:?}");
            match (last.sea_mm, heard.sea_mm) {
                (Some(before), Some(now)) => {
                    assert!(gap(now, before) <= 2_500, "{at:?} sea {before} {now}");
                    shores += 1;
                }
                // Au bout de la portée seulement.
                (before, now) => {
                    let edge = before.or(now).unwrap_or(SEA_REACH_MM);
                    assert!(edge > SEA_REACH_MM - 2_000, "{at:?} sea {edge}");
                }
            }
            let force = |h: &Heard| h.river_mm.map_or(0, |mm| river_force(h.river_flow, mm));
            let (before, now) = (force(&last), force(&heard));
            // Un mètre change au plus la force d'un neuvième : (d + 12 m) et la portée qui s'achève.
            let most = before.max(now) / 9 + river_force(22_000, 295_000);
            assert!((now - before).abs() <= most, "{at:?} river {before} {now}");
            banks += u32::from(now > 0);
            last = heard;
        }
    }
    let kinds = kinds.iter().filter(|&&met| met).count();
    assert!(
        kinds >= 4 && shores > 500 && banks > 500,
        "{kinds} {shores} {banks}"
    );
}
