//! Carte du monde : règles 1 à 9 et 14 de la spec 017.
//!
//! En debug, une seule carte est calculée. Les dix graines :
//! `cargo test --release -p core_sim -- --ignored planet`.

use core_sim::planet::grid::{CELLS, COLUMNS, ROWS};
use core_sim::planet::height::Ground;
use core_sim::planet::{
    birthplaces, cell_at, center_of, on_passage, Biome, Reach, Water, WorldMap, DEPTH_MM,
    EASY_CLIMB, HARD_CLIMB, WIDTH_MM,
};
use core_sim::Vec2;
use std::sync::OnceLock;

const SEED: u64 = 1;
/// Empreinte de la graine 1, la même en debug et en release. La changer demande de monter
/// `PLANET_VERSION`.
const FINGERPRINT: u64 = 0x6512_0a24_f080_f606;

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
fn walk_trails(seed: u64) -> Result<f64, String> {
    let ground = Ground::world(seed);
    let map = ground.map();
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
            .map(|seed| scope.spawn(move || walk_trails(seed)))
            .collect();
        hands.into_iter().map(|hand| hand.join().unwrap()).collect()
    });
    println!("over 20° on the finished ground, % of the trails: {found:.1?}");
    assert!(found.iter().all(Result::is_ok));
}
