//! Les vasques relues sur le sol fini, sans passer par leur dessin (`planet/basins.rs`).

use core_sim::planet::height::{Ground, Relief, Ring};
use core_sim::planet::lakes::Lakes;
use core_sim::planet::{
    basin_at, basins_near, cell_at, fresh_level_mm, ponds, served, Basin, Biome, Water, WorldMap,
    DEPTH_MM, PLANET_VERSION, WIDEST_MM, WIDTH_MM,
};
use core_sim::slope::path::first_block;
use core_sim::woods::Woods;
use core_sim::Vec2;
use std::cell::RefCell;
use std::cmp::Reverse;
use std::collections::{BTreeSet, BinaryHeap};
use std::sync::atomic::{AtomicBool, AtomicU64, Ordering};
use std::sync::{Mutex, OnceLock};

/// Le même sol, sans les vasques.
struct Undug<'a>(&'a WorldMap);

impl Relief for Undug<'_> {
    fn altitude_mm(&self, at: Vec2) -> i32 {
        self.0.altitude_mm(at)
    }

    fn trail_distance(&self, at: Vec2) -> i32 {
        self.0.trail_distance_at(at)
    }

    fn walls(&self) -> Option<&core_sim::planet::Walls> {
        Relief::walls(self.0)
    }
}

fn point(x: i64, y: i64) -> Vec2 {
    Vec2 {
        x: x.rem_euclid(WIDTH_MM.into()) as i32,
        y: y.clamp(0, i64::from(DEPTH_MM) - 1) as i32,
    }
}

fn gap(a: Vec2, b: Vec2) -> i64 {
    let turn = i64::from(WIDTH_MM);
    let dx = (i64::from(a.x) - i64::from(b.x) + turn / 2).rem_euclid(turn) - turn / 2;
    let dy = i64::from(a.y) - i64::from(b.y);
    (dx * dx + dy * dy).isqrt()
}

/// Ce que mesure une vasque : sa pente la plus forte sur 0,75 m, dans l'eau et sur la berge taillée
/// (millièmes), la berge la plus haute à un mètre de l'eau (mm), et longueur sur largeur (centièmes).
#[derive(Clone, Copy, Default)]
struct Shape {
    slope: i64,
    lip: i64,
    long: i64,
}

/// Les mesures d'une vasque, ou ce qui cloche.
fn shape(ground: &Ground<WorldMap>, undug: &Ground<Undug>, basin: &Basin) -> Result<Shape, String> {
    const STEP: i64 = 250;
    /// L'eau, la berge, et de quoi voir que plus loin rien n'a bougé.
    const BEYOND: i64 = 8_000;
    /// Sous la limite de marche, 839, avec une marge.
    const STEEPEST_PM: i64 = 700;
    let (cx, cy) = (i64::from(basin.at.x), i64::from(basin.at.y));
    let (level, radius) = (i64::from(basin.level_mm), i64::from(basin.radius_mm));
    let half = (radius + BEYOND) / STEP;
    let side = 2 * half + 1;
    let corner = (cx - half * STEP, cy - half * STEP);
    let to = (cx + half * STEP, cy + half * STEP);
    let (mut dug, mut whole) = (ground.zone(corner, to), undug.zone(corner, to));
    let place = |k: i64| (corner.0 + k % side * STEP, corner.1 + k / side * STEP);
    let here: Vec<i64> = (0..side * side)
        .map(|k| dug.height_mm(place(k).0, place(k).1).into())
        .collect();
    let depth = level - here[(half * side + half) as usize];
    if !(300..=500).contains(&depth) {
        return Err(format!("{depth} mm au milieu"));
    }
    // L'eau d'un seul tenant depuis le milieu, sans sortir du rayon.
    let mut wet = vec![false; here.len()];
    let mut next = vec![half * side + half];
    let mut farthest = 0;
    while let Some(k) = next.pop() {
        if wet[k as usize] || here[k as usize] >= level {
            continue;
        }
        let (x, y) = place(k);
        let far = gap(point(x, y), basin.at);
        if far > radius {
            return Err(format!("l'eau pend à {far} mm"));
        }
        farthest = farthest.max(far);
        wet[k as usize] = true;
        next.extend(
            [-side - 1, -side, -side + 1, -1, 1, side - 1, side, side + 1].map(|by| k + by),
        );
    }
    if farthest < radius - 450 {
        return Err(format!("rayon {radius}, eau à {farthest} mm au plus"));
    }
    let mut shape = Shape::default();
    // Deuxième moment de la nappe : longueur sur largeur, quel que soit son sens.
    let mut moment = [0_i64; 6];
    for k in 0..side * side {
        let (x, y) = place(k);
        let (now, far) = (here[k as usize], gap(point(x, y), basin.at));
        let before = i64::from(whole.height_mm(x, y));
        // L'entaille se compte au-dessus de l'eau : un mètre au plus.
        if now > before || before - now.max(level) > 1_000 {
            return Err(format!("creusé de {} mm", before - now));
        }
        if now < level && far <= radius && !wet[k as usize] {
            return Err(format!("une seconde nappe à {far} mm"));
        }
        let by = |i: i64, j: i64| wet.get((k + j * side + i) as usize) == Some(&true);
        let found = basin_at(ground, point(x, y));
        if wet[k as usize] {
            if found != Some(*basin) {
                return Err(format!("de l'eau sans vasque à {far} mm"));
            }
            let (dx, dy) = (x - cx, y - cy);
            let parts = [1, dx, dy, dx * dx / 100, dy * dy / 100, dx * dy / 100];
            moment
                .iter_mut()
                .zip(parts)
                .for_each(|(sum, part)| *sum += part);
        } else if found == Some(*basin) {
            // Le bord mouillé suit la rive, jamais le rayon.
            let near = (-3..=3).any(|j| (-3..=3).any(|i| by(i, j)));
            if !near {
                return Err(format!("une vasque au sec, à {far} mm"));
            }
        }
        // Une vasque voisine creuse aussi : on ne mesure que celle-ci.
        if now < before && now < level + 700 && far < radius + 6_500 {
            let at = |by: i64| here[(k + by) as usize];
            let (east, south) = (at(1) - at(-1), at(side) - at(-side));
            let slope = (east * east + south * south).isqrt() * 1_000 / (2 * STEP);
            shape.slope = shape.slope.max(slope);
        }
    }
    if shape.slope > STEEPEST_PM {
        return Err(format!("une pente de {} pour mille", shape.slope));
    }
    let [count, mx, my, xx, yy, xy] = moment.map(|sum| sum as f64);
    let (mx, my) = (mx / count, my / count);
    let (xx, yy) = (xx / count * 100.0 - mx * mx, yy / count * 100.0 - my * my);
    let xy = xy / count * 100.0 - mx * my;
    let split = ((xx - yy) / 2.0).hypot(xy);
    let half_sum = (xx + yy) / 2.0;
    shape.long = (((half_sum + split) / (half_sum - split)).sqrt() * 100.0) as i64;

    // On descend boire du côté doux, et l'on entre et sort à pied tout autour.
    let zone = RefCell::new(dug);
    let height = |x: i64, y: i64| i64::from(zone.borrow_mut().height_mm(x, y));
    let (bx, by) = (i64::from(basin.bank.x), i64::from(basin.bank.y));
    let off = height(bx, by) - level;
    if off.abs() > 40 || basin_at(ground, basin.bank) != Some(*basin) {
        return Err(format!("le point pour boire est à {off} mm de l'eau"));
    }
    for k in 0..16 {
        let angle = f64::from(k) * std::f64::consts::TAU / 16.0;
        let along = |far: i64| {
            let far = far as f64;
            [
                cx + (angle.cos() * far) as i64,
                cy + (angle.sin() * far) as i64,
            ]
        };
        let edge = (1..200).map(|k| k * 50).find(|&far| {
            let [x, y] = along(far);
            height(x, y) >= level
        });
        let edge = edge.ok_or("aucun bord")?;
        let [x, y] = along(edge + 1_000);
        shape.lip = shape.lip.max(height(x, y) - level);
        if first_block(height, &[[cx, cy], along(edge + 1_000)]).is_some() {
            return Err(format!("on ne sort pas à pied, direction {k} sur 16"));
        }
    }
    Ok(shape)
}

/// L'eau d'une vasque aux points du sol proche tel qu'il est dessiné (0,375 m) : une seule nappe,
/// autour du milieu.
fn sheet(ground: &Ground<WorldMap>, basin: &Basin) -> Result<(), String> {
    let step = Ring::Fine.step_mm();
    let radius = i64::from(basin.radius_mm);
    let half = radius / step + 2;
    let side = 2 * half + 1;
    let first = [basin.at.x, basin.at.y].map(|v| (i64::from(v) / step - half) * step);
    let last = first.map(|v| v + (side - 1) * step);
    let mut zone = ground.zone((first[0], first[1]), (last[0], last[1]));
    let mut wet: Vec<bool> = (0..side * side)
        .map(|k| {
            let (x, y) = (first[0] + k % side * step, first[1] + k / side * step);
            gap(point(x, y), basin.at) <= radius && zone.height_mm(x, y) < basin.level_mm
        })
        .collect();
    // Le bord du carré est au-delà du rayon : à sec.
    let mut next = vec![half * side + half];
    if !wet[next[0] as usize] {
        return Err("à sec au milieu".into());
    }
    while let Some(k) = next.pop() {
        if std::mem::take(&mut wet[k as usize]) {
            let by = [-side - 1, -side, -side + 1, -1, 1, side - 1, side, side + 1];
            next.extend(by.map(|by| k + by));
        }
    }
    let left = wet.iter().filter(|wet| **wet).count();
    (left == 0)
        .then_some(())
        .ok_or_else(|| format!("une seconde nappe, {left} points"))
}

/// Les cases des lacs d'où ne sort aucune rivière : leur eau est croupie, elle rend malade.
fn foul_lakes(map: &WorldMap) -> BTreeSet<usize> {
    let columns = i64::from(WIDTH_MM) / 48_000;
    let lakes = Lakes::shared(map);
    let mut foul = BTreeSet::new();
    for lake in &lakes.all {
        let cells =
            || (lake.cells.iter()).map(|(i, j)| (j * columns + i.rem_euclid(columns)) as usize);
        let runs = |cell: usize| {
            let out = map.downstream(cell);
            map.lake_level_mm(out) != Some(lake.level_mm) && map.waters()[out] != Water::Land
        };
        if !cells().any(runs) {
            foul.extend(cells());
        }
    }
    foul
}

/// De l'arrivée réelle à la première eau douce visible : vasque, ou case de lac qui n'est pas croupi.
fn thirst(ground: &Ground<WorldMap>, foul: &BTreeSet<usize>, at: Vec2) -> i64 {
    let lake = |limit: i64| {
        let step = 24_000;
        let half = limit / step;
        let places = (-half..=half).flat_map(|j| (-half..=half).map(move |i| (i * step, j * step)));
        let places = places.map(|(dx, dy)| point(i64::from(at.x) + dx, i64::from(at.y) + dy));
        let wet = places.filter(|&p| {
            let cell = cell_at(p);
            ground.map().waters()[cell] == Water::Lake && !foul.contains(&cell)
        });
        wet.map(|p| gap(p, at)).min()
    };
    for limit in [300_000, 1_000_000, 4_000_000, 12_000_000] {
        let basin = basins_near(ground, at, limit as i32)
            .first()
            .map(|b| gap(b.at, at));
        if let Some(far) = basin.into_iter().chain(lake(limit)).min() {
            return far;
        }
    }
    i64::MAX
}

/// Le trajet à pied (m) jusqu'à la première eau douce, sans sortir d'un carré d'un kilomètre ni passer
/// sous la mer. Chaque pas de 3 m est jugé par la règle de marche, sur le sol relu au mètre
/// (`Patch::walk` de `tests/planet.rs`, sur plus large et sans but fixé). `None` : pas de chemin.
fn walk(ground: &Ground<WorldMap>, foul: &BTreeSet<usize>, at: Vec2) -> Option<i64> {
    const PACE: i64 = 3;
    const HALF: i64 = 166;
    const WIDE: i64 = 2 * HALF * PACE + 1;
    const STEP: i64 = 1_000;
    const PACES: i64 = 2 * HALF + 1;
    let corner = [at.x, at.y].map(|v| i64::from(v) - HALF * PACE * STEP);
    let last = corner.map(|v| v + (WIDE - 1) * STEP);
    let zone = RefCell::new(ground.zone((corner[0], corner[1]), (last[0], last[1])));
    let seen = RefCell::new(vec![i32::MIN; (WIDE * WIDE) as usize]);
    let post = |i: i64, j: i64| {
        let slot = &mut seen.borrow_mut()[(j * WIDE + i) as usize];
        if *slot == i32::MIN {
            *slot = zone
                .borrow_mut()
                .height_mm(corner[0] + i * STEP, corner[1] + j * STEP);
        }
        i64::from(*slot)
    };
    let height = |x: i64, y: i64| {
        let [(i, u), (j, v)] = [x - corner[0], y - corner[1]].map(|p| {
            let p = p.clamp(0, (WIDE - 1) * STEP);
            let i = (p / STEP).min(WIDE - 2);
            (i, p - i * STEP)
        });
        let row = |j: i64| post(i, j) * (STEP - u) + post(i + 1, j) * u;
        (row(j) * (STEP - v) + row(j + 1) * v) / (STEP * STEP)
    };
    let place = |n: [i64; 2]| [0, 1].map(|k| corner[k] + n[k] * PACE * STEP);
    let drinks = |[x, y]: [i64; 2]| {
        let here = point(x, y);
        let cell = cell_at(here);
        let lake = ground.map().lake_level_mm(cell);
        let lake = lake.filter(|_| !foul.contains(&cell));
        basin_at(ground, here).is_some() || lake.is_some_and(|level| height(x, y) < level.into())
    };
    let mut best = vec![i64::MAX; (PACES * PACES) as usize];
    best[(HALF * PACES + HALF) as usize] = 0;
    let mut open = BinaryHeap::from([Reverse((0, [HALF, HALF]))]);
    while let Some(Reverse((gone, at))) = open.pop() {
        if drinks(place(at)) {
            return Some(gone / 1_000);
        }
        if gone > best[(at[1] * PACES + at[0]) as usize] {
            continue;
        }
        for way in (0..9).filter(|&way| way != 4) {
            let next = [at[0] + way % 3 - 1, at[1] + way / 3 - 1];
            if next.iter().any(|v| !(0..PACES).contains(v)) {
                continue;
            }
            let long = if way % 2 == 0 { 4_242 } else { 3_000 };
            let (total, rank) = (gone + long, (next[1] * PACES + next[0]) as usize);
            let line = [place(at), place(next)];
            if total < best[rank]
                && height(line[1][0], line[1][1]) >= 0
                && first_block(height, &line).is_none()
            {
                best[rank] = total;
                open.push(Reverse((total, next)));
            }
        }
    }
    None
}

/// Les dix naissances d'un monde devant leur eau.
struct Births {
    /// À vol d'oiseau, en mm.
    thirst: [i64; 10],
    /// Loin de toute eau, ou sans mare : une faute.
    faults: Vec<String>,
}

fn births(ground: &Ground<WorldMap>, on_foot: bool) -> Births {
    let map = ground.map();
    let seed = map.seed();
    let foul = foul_lakes(map);
    let homes = map
        .birthplaces()
        .map(|(key, near)| (key, ground.landing(near)));
    let thirst = homes.map(|(_, at)| thirst(ground, &foul, at));
    let mut faults = Vec::new();
    for ((key, at), &far) in homes.iter().zip(&thirst) {
        if far > FAR_MM {
            faults.push(format!("seed {seed} {key}: water at {far} mm, {at:?}"));
        }
    }
    for pond in ponds(map) {
        let (key, at) = homes[pond.birth];
        let Some(basin) = pond.basin else {
            faults.push(format!("seed {seed} {key}: NO POND, {at:?}"));
            continue;
        };
        // Sans l'eau croupie, l'ancienne règle l'aurait-elle déjà donnée ?
        let half = FAR_MM / 24_000;
        let sleeping = (-half..=half)
            .flat_map(|j| (-half..=half).map(move |i| [i * 24_000, j * 24_000]))
            .map(|[x, y]| point(i64::from(at.x) + x, i64::from(at.y) + y))
            .any(|p| foul.contains(&cell_at(p)) && gap(p, at) <= FAR_MM);
        println!(
            "seed {seed} {key}: pond at {} m, radius {} mm{}{}",
            gap(basin.at, at) / 1_000,
            basin.radius_mm,
            if pond.late { ", LATE" } else { "" },
            if sleeping { ", FOUL LAKE near" } else { "" },
        );
        if basin_at(ground, basin.at) != Some(basin) {
            faults.push(format!("seed {seed} {key}: the pond is not dug, {basin:?}"));
        }
    }
    if on_foot {
        let routes = homes.map(|(_, at)| walk(ground, &foul, at));
        for ((key, at), _) in homes.iter().zip(&routes).filter(|(_, long)| long.is_none()) {
            println!("seed {seed} {key}: NO WAY ON FOOT to water within 500 m, {at:?}");
        }
        let routes = routes.map(|long| long.unwrap_or(-1));
        println!("seed {seed}: on foot to water, m: {routes:?}");
    }
    println!(
        "seed {seed}: {} foul lake cells, water {:?} m from births",
        foul.len(),
        thirst.map(|far| far / 1_000)
    );
    Births { thirst, faults }
}

/// Les arbres dont le tronc touche l'eau de cette vasque, et ceux du morceau.
fn drowned(ground: &Ground<WorldMap>, lakes: &Lakes, basin: &Basin) -> (usize, usize) {
    let side = Ring::Middle.side_mm();
    let (cx, cy) = (i64::from(basin.at.x) / side, i64::from(basin.at.y) / side);
    let tile = ground
        .tile(Ring::Middle, cx, cy, &AtomicBool::new(false))
        .unwrap();
    let sown = Woods::new(ground.map().seed()).sow(
        ground.map(),
        cx,
        cy,
        &tile.heights,
        |x, y| ground.height_mm(x, y),
        |x, y| fresh_level_mm(ground, lakes, point(x, y)),
    );
    let wet = sown.iter().filter(|plant| {
        let [x, y] = [plant.x, plant.z].map(|v| (f64::from(v) * 1_000.0).round() as i64);
        let (x, y) = (cx * side + x, cy * side + y);
        let trunk = f64::from(plant.trunk()) * 1_000.0;
        // Le centre, puis le tour du pied, une fois et demie le rayon du tronc.
        (0..17).any(|k| {
            let angle = f64::from(k) * std::f64::consts::TAU / 16.0;
            let far = if k == 16 { 0.0 } else { trunk * 1.5 };
            let (x, y) = (
                x + (angle.cos() * far) as i64,
                y + (angle.sin() * far) as i64,
            );
            let level = fresh_level_mm(ground, lakes, point(x, y));
            level.is_some_and(|level| ground.height_mm(x, y) < level)
        })
    });
    (wet.count(), sown.len())
}

/// D'une naissance à l'eau, au plus (demande de `dir-jeu`).
const FAR_MM: i64 = 500_000;
/// Tronçons sans vasque, au plus, sur cent. Mesuré : 5 à 7.
const BARE_PC: usize = 10;
/// D'un chemin garanti, ou du centre d'une case dégagée devant une naissance (`carte-du-monde.md`).
const TRAIL_MM: f64 = 24_000.0;

/// Les vasques à moins de 24 m d'un chemin : leur berge le couperait.
fn on_trails(map: &WorldMap, basins: &[Basin]) -> Vec<(Basin, f64)> {
    let cells = map.fields().trail_distance.iter().enumerate();
    let open = cells.filter(|(_, far)| **far == 0).map(|(cell, _)| cell);
    let steps = map.trails().iter().flat_map(|trail| trail.cells.windows(2));
    let steps: Vec<[Vec2; 2]> = steps
        .map(|step| [step[0] as usize, step[1] as usize])
        .chain(open.map(|cell| [cell, cell]))
        .map(|ends| ends.map(core_sim::planet::center_of))
        .collect();
    let turn = f64::from(WIDTH_MM);
    let by = |from: Vec2, to: Vec2| {
        let dx = f64::from(to.x) - f64::from(from.x);
        [
            dx - (dx / turn).round() * turn,
            f64::from(to.y) - f64::from(from.y),
        ]
    };
    let far = |at: Vec2, [a, b]: [Vec2; 2]| {
        let ([ex, ey], [px, py]) = (by(a, b), by(a, at));
        let along = (px * ex + py * ey) / (ex * ex + ey * ey).max(1.0);
        let along = along.clamp(0.0, 1.0);
        (px - ex * along).hypot(py - ey * along)
    };
    let nearest = |at: Vec2| {
        steps
            .iter()
            .map(|&ends| far(at, ends))
            .fold(f64::MAX, f64::min)
    };
    let all = basins.iter().map(|basin| (*basin, nearest(basin.at)));
    all.filter(|(_, far)| *far < TRAIL_MM).collect()
}

/// Des vasques hors des cases de rivière, en pleine forêt : là où un arbre peut pousser au bord.
fn wooded(map: &WorldMap, basins: &[Basin], count: usize) -> Vec<Basin> {
    let found: Vec<Basin> = (basins.iter().copied())
        .filter(|basin| {
            let cell = cell_at(basin.at);
            map.waters()[cell] == Water::Land
                && matches!(
                    map.biomes()[cell],
                    Biome::Taiga | Biome::TemperateForest | Biome::Rainforest
                )
        })
        .collect();
    let step = (found.len() / count).max(1);
    found.into_iter().step_by(step).take(count).collect()
}

struct Report {
    basins: usize,
    /// Tronçons, et ceux qui gardent une vasque.
    served: [usize; 2],
    /// Cases de rivière, et celles sans vasque à 108 m à vol d'oiseau : 60 m de tracé, 48 m d'écart.
    river: usize,
    bare: usize,
    faults: Vec<String>,
    thirst: Vec<i64>,
    /// Une vasque sur huit, et toutes les mares.
    shapes: Vec<Shape>,
    /// Les mêmes, au désert et en savane seulement.
    parched: Vec<i64>,
}

fn survey(seed: u64) -> Report {
    let ground = Ground::world(seed);
    let map = ground.map();
    let undug = Ground::new(seed, Undug(map));
    let everywhere = basins_near(&ground, point(0, DEPTH_MM as i64 / 2), WIDTH_MM);
    let mut faults = Vec::new();
    let mut shapes: Vec<Shape> = Vec::new();
    // Toutes, pas une sur huit.
    for basin in &everywhere {
        if let Err(what) = sheet(&ground, basin) {
            faults.push(format!("seed {seed}: {what}, {basin:?}"));
        }
    }
    if let Some(wide) = everywhere.iter().find(|basin| basin.radius_mm >= WIDEST_MM) {
        faults.push(format!("seed {seed}: too wide, {wide:?}"));
    }
    let ponds: Vec<Basin> = ponds(map).iter().filter_map(|pond| pond.basin).collect();
    for basin in everywhere.iter().step_by(8).chain(&ponds) {
        match shape(&ground, &undug, basin) {
            Ok(shape) => shapes.push(shape),
            Err(what) => faults.push(format!("seed {seed}: {what}, {basin:?}")),
        }
        let cell = cell_at(basin.at);
        if map.waters()[cell] == Water::Sea || map.waters()[cell] == Water::Lake {
            faults.push(format!(
                "seed {seed}: in {:?}, {basin:?}",
                map.waters()[cell]
            ));
        }
    }
    // Hors des vasques, le sol est le même au bit près.
    let turn = i64::from(WIDTH_MM);
    for k in 0..100_000_i64 {
        let (x, y) = (k * 43_019_377 % turn, k * 21_504_113 % i64::from(DEPTH_MM));
        if ground.height_mm(x, y) != undug.height_mm(x, y) {
            let near = basins_near(&ground, point(x, y), 13_000);
            if near.is_empty() {
                faults.push(format!("seed {seed}: ground moved at {x}, {y}"));
            }
        }
    }
    let homes = map
        .birthplaces()
        .map(|(_, near)| (near, ground.landing(near)));
    for (near, at) in homes {
        if undug.landing(near) != at {
            faults.push(format!("seed {seed}: a basin moved a landing, {at:?}"));
        }
        if let Some(basin) = basins_near(&ground, at, 60_000).first() {
            let far = gap(basin.at, at) - i64::from(basin.radius_mm);
            if far < 25_000 {
                faults.push(format!("seed {seed}: {far} mm from a birth, {basin:?}"));
            }
        }
    }
    let (lakes, mut trees) = (Lakes::shared(map), 0);
    for basin in &wooded(map, &everywhere, 12) {
        let (wet, sown) = drowned(&ground, &lakes, basin);
        trees += sown;
        if wet > 0 {
            faults.push(format!("seed {seed}: {wet} trees in {basin:?}"));
        }
    }
    if trees == 0 {
        faults.push(format!("seed {seed}: no tree was sown near a basin"));
    }
    let births = births(&ground, true);
    faults.extend(births.faults);
    let rivers = (0..map.waters().len()).filter(|&cell| map.waters()[cell] == Water::River);
    let rivers: Vec<usize> = rivers.collect();
    let bare = rivers.iter().filter(|&&cell| {
        basins_near(&ground, core_sim::planet::center_of(cell), 108_000).is_empty()
    });
    let bare = bare.count();
    let served = served(&ground);
    let [stretches, kept] = served;
    if (stretches - kept) * 100 > stretches * BARE_PC {
        faults.push(format!(
            "seed {seed}: {kept} basins on {stretches} stretches"
        ));
    }
    if kept + ponds.len() != everywhere.len() {
        faults.push(format!("seed {seed}: {kept} basins and the ponds"));
    }
    for (basin, far) in on_trails(map, &everywhere) {
        faults.push(format!("seed {seed}: {far:.0} mm from a trail, {basin:?}"));
    }
    Report {
        basins: everywhere.len(),
        river: rivers.len(),
        bare,
        served,
        faults,
        shapes,
        parched: (homes.iter().zip(births.thirst))
            .filter(|((_, at), _)| {
                let biome = map.biomes()[cell_at(*at)];
                matches!(biome, Biome::Desert | Biome::Savanna)
            })
            .map(|(_, far)| far)
            .collect(),
        thirst: births.thirst.into(),
    }
}

#[test]
#[ignore = "ten worlds: run in release"]
fn basins_hold_their_water_on_ten_seeds() {
    let next = AtomicU64::new(1);
    let found: Mutex<Vec<(u64, Report)>> = Mutex::default();
    std::thread::scope(|scope| {
        for _ in 0..4 {
            scope.spawn(|| loop {
                let seed = next.fetch_add(1, Ordering::Relaxed);
                if seed > 10 {
                    return;
                }
                let report = survey(seed);
                println!(
                    "seed {seed}: {} basins, {:?} stretches and served, {} river cells, {} bare, {} faults, water {:?} m from births",
                    report.basins,
                    report.served,
                    report.river,
                    report.bare,
                    report.faults.len(),
                    report.thirst.iter().map(|far| far / 1_000).collect::<Vec<_>>()
                );
                found.lock().unwrap().push((seed, report));
            });
        }
    });
    let found = found.into_inner().unwrap();
    let mut thirst: Vec<i64> = found.iter().flat_map(|(_, r)| r.thirst.clone()).collect();
    thirst.sort_unstable();
    println!(
        "water from a birth, m: median {}, 90 % {}, worst {}",
        thirst[thirst.len() / 2] / 1_000,
        thirst[thirst.len() * 9 / 10] / 1_000,
        thirst[thirst.len() - 1] / 1_000
    );
    let most = |part: fn(&Shape) -> i64| {
        let mut all: Vec<i64> = found
            .iter()
            .flat_map(|(_, r)| r.shapes.iter().map(part))
            .collect();
        all.sort_unstable();
        let at = |share: usize| all[(all.len() - 1) * share / 100];
        [at(0), at(5), at(50), at(95), at(100)]
    };
    println!("least, 5 %, median, 95 %, most:");
    println!(
        "  steepest slope, per mille: {:?}",
        most(|shape| shape.slope)
    );
    println!(
        "  bank 1 m from the water, mm: {:?}",
        most(|shape| shape.lip)
    );
    println!(
        "  length over width, per cent: {:?}",
        most(|shape| shape.long)
    );
    let parched = || found.iter().flat_map(|(_, r)| &r.parched);
    println!(
        "desert and savanna births: {}, over 400 m from water: {}, worst {:?} mm",
        parched().count(),
        parched().filter(|far| **far > 400_000).count(),
        parched().max()
    );
    let faults: Vec<String> = found.into_iter().flat_map(|(_, r)| r.faults).collect();
    for fault in faults.iter().take(40) {
        println!("{fault}");
    }
    assert!(faults.is_empty(), "{} faults", faults.len());
}

/// Les naissances des graines suivantes : de l'eau douce à 500 m au plus, une mare sinon.
#[test]
#[ignore = "thirty worlds: run in release"]
fn every_birth_drinks_on_thirty_more_seeds() {
    let next = AtomicU64::new(11);
    let faults: Mutex<Vec<String>> = Mutex::default();
    std::thread::scope(|scope| {
        for _ in 0..4 {
            scope.spawn(|| loop {
                let seed = next.fetch_add(1, Ordering::Relaxed);
                if seed > 40 {
                    return;
                }
                let found = births(&Ground::world(seed), false).faults;
                faults.lock().unwrap().extend(found);
            });
        }
    });
    let faults = faults.into_inner().unwrap();
    assert!(faults.is_empty(), "{}", faults.join("\n"));
}

fn first() -> &'static WorldMap {
    static MAP: OnceLock<WorldMap> = OnceLock::new();
    MAP.get_or_init(|| WorldMap::generate(1))
}

/// Quelques vasques d'un monde, forme et nappe : la version courte de l'essai des dix graines.
#[test]
fn a_few_basins_hold_their_water() {
    let ground = Ground::new(1, first().clone());
    let map = ground.map();
    let undug = Ground::new(1, Undug(map));
    for (_, near) in map.birthplaces().into_iter().step_by(3) {
        let basins = basins_near(&ground, near, 500_000);
        assert!(!basins.is_empty());
        for basin in basins.iter().take(2) {
            shape(&ground, &undug, basin).unwrap_or_else(|what| panic!("{what}, {basin:?}"));
            assert_eq!(sheet(&ground, basin), Ok(()), "{basin:?}");
        }
        assert!(on_trails(map, &basins).is_empty());
    }
}

/// Le niveau, la forme et le sol d'une mare et d'une vasque à cheval sur la couture, figés avec
/// `PLANET_VERSION`.
#[test]
fn a_pond_and_a_basin_on_the_seam_are_frozen() {
    let ground = Ground::world(3);
    let pond = ponds(ground.map()).first().and_then(|pond| pond.basin);
    let pond = pond.expect("a pond on seed 3");
    let seam = (1..i64::from(DEPTH_MM) / 40_000)
        .flat_map(|k| basins_near(&ground, point(0, k * 40_000), 30_000))
        .find(|basin| gap(basin.at, point(0, basin.at.y.into())) < basin.radius_mm.into());
    let seam = seam.expect("a basin over the seam on seed 3");
    let mut print = 0xCBF2_9CE4_8422_2325_u64;
    for basin in [pond, seam] {
        assert_eq!(sheet(&ground, &basin), Ok(()), "{basin:?}");
        let (x, y) = (i64::from(basin.at.x), i64::from(basin.at.y));
        let parts = [basin.level_mm, basin.radius_mm, basin.bank.x, basin.bank.y];
        let heights = (0..80).map(|k| {
            let (x, y) = (x + k * 377 % 24_000 - 12_000, y + k * 911 % 24_000 - 12_000);
            let here = ground.height_mm(x, y);
            assert_eq!(here, ground.height_mm(x + i64::from(WIDTH_MM), y));
            here
        });
        for value in parts.into_iter().chain(heights) {
            print = (print ^ u64::from(value as u32)).wrapping_mul(0x0000_0100_0000_01B3);
        }
    }
    println!("{pond:?}, {seam:?}");
    assert_eq!((PLANET_VERSION, print), (8, 7_017_910_864_679_008_974));
}

/// Deux mondes neufs, lus en sens inverse, et la même place lue seule ou par morceau.
#[test]
fn basins_do_not_depend_on_who_reads_first() {
    let map = first().clone();
    let (one, two) = (Ground::new(1, map.clone()), Ground::new(1, map));
    let start = one.landing(one.map().birthplaces()[2].1);
    let near = basins_near(&one, start, 3_000_000);
    assert!(near.len() > 5, "{} basins", near.len());
    let places: Vec<(i64, i64)> = near
        .iter()
        .take(40)
        .flat_map(|basin| (0..60).map(move |k| (basin, k)))
        .map(|(basin, k)| {
            let (x, y) = (i64::from(basin.at.x), i64::from(basin.at.y));
            (x + k * 377 % 24_000 - 12_000, y + k * 911 % 24_000 - 12_000)
        })
        .collect();
    let forth: Vec<i32> = places.iter().map(|&(x, y)| one.height_mm(x, y)).collect();
    let mut back: Vec<i32> = (places.iter().rev())
        .map(|&(x, y)| two.height_mm(x, y))
        .collect();
    back.reverse();
    assert_eq!(forth, back);
    assert_eq!(near, basins_near(&two, start, 3_000_000));
    // Figée avec `PLANET_VERSION` : la même en debug et en release.
    let mut print = 0xCBF2_9CE4_8422_2325_u64;
    let mut add = |value: i32| {
        print = (print ^ u64::from(value as u32)).wrapping_mul(0x0000_0100_0000_01B3);
    };
    for basin in &near {
        let parts = [
            basin.at.x,
            basin.at.y,
            basin.level_mm,
            basin.radius_mm,
            basin.bank.x,
            basin.bank.y,
        ];
        parts.into_iter().for_each(&mut add);
    }
    forth.into_iter().for_each(add);
    assert_eq!((PLANET_VERSION, print), (8, 6_916_935_057_450_915_039));
}

/// Le monde où Tom a bu à sec (graine 137488, lagon blanc) : son point sur la planète 7, puis les dix
/// arrivées de la planète d'aujourd'hui.
#[test]
#[ignore = "one world: run in release"]
fn water_shows_where_a_dry_river_was_drunk() {
    let ground = Ground::world(137_488);
    let old = point(52_670_000, 14_136_002);
    let foul = foul_lakes(ground.map());
    println!(
        "the old birth: water at {} m",
        thirst(&ground, &foul, old) / 1_000
    );
    let found = births(&ground, true);
    assert!(found.faults.is_empty(), "{}", found.faults.join("\n"));
    for (key, near) in ground.map().birthplaces() {
        let at = ground.landing(near);
        let first = basins_near(&ground, at, 20_000_000).first().copied();
        let basin = first.expect("a basin within 20 km");
        let depth = basin.level_mm - ground.height_mm(basin.at.x.into(), basin.at.y.into());
        println!(
            "{key} {at:?}: water at {} m, first basin at {} m, {depth} mm deep, {basin:?}",
            thirst(&ground, &foul, at) / 1_000,
            gap(basin.at, at) / 1_000,
        );
        assert!((300..=500).contains(&depth));
        assert_eq!(sheet(&ground, &basin), Ok(()));
    }
}
