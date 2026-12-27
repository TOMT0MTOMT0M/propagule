use std::sync::atomic::{AtomicBool, AtomicUsize, Ordering};
use std::sync::{Arc, OnceLock};

use super::*;
use crate::planet::grid::{CELL_MM, COLUMNS};
use crate::planet::height::{Ground, Ring};
use crate::planet::lakes::Lakes;
use crate::planet::Water;

const SEED: u64 = 1;
const TILES: i64 = WIDTH_MM as i64 / SIDE_MM;

fn ground() -> &'static Ground<WorldMap> {
    static GROUND: OnceLock<Ground<WorldMap>> = OnceLock::new();
    GROUND.get_or_init(|| Ground::world(SEED))
}

fn heights(cx: i64, cy: i64) -> Vec<f32> {
    ground()
        .tile(Ring::Middle, cx, cy, &AtomicBool::new(false))
        .expect("personne n'arrête ce calcul")
        .heights
}

fn sow(woods: &Woods, cx: i64, cy: i64) -> [Vec<Plant>; 2] {
    let corner = (cx * SIDE_MM, cy * SIDE_MM);
    woods.strata(ground().map(), corner, &heights(cx, cy), &beyond, &lake)
}

fn beyond(x: i64, y: i64) -> i32 {
    ground().height_mm(x, y)
}

fn lake(x: i64, y: i64) -> Option<i32> {
    static LAKES: OnceLock<Arc<Lakes>> = OnceLock::new();
    let lakes = LAKES.get_or_init(|| Lakes::shared(ground().map()));
    let at = Vec2 {
        x: x.rem_euclid(i64::from(WIDTH_MM)) as i32,
        y: y as i32,
    };
    crate::planet::fresh_level_mm(ground(), lakes, at)
}

/// De la roche dressée juste au-dessus et juste au-dessous, à moins de 3 m : un banc de paroi. Relu
/// au pas de 0,5 m, sans passer par le code du semis.
fn on_ledge(x: i64, y: i64) -> bool {
    let high = |dx: i64, dy: i64| f64::from(beyond(x + dx, y + dy)) / 1_000.0;
    let steep = |up: f64| {
        [(1, 0), (0, 1), (-1, 0), (0, -1)].iter().any(|(dx, dy)| {
            (0..6).any(|k| {
                let rise =
                    high(dx * (k + 1) * 500, dy * (k + 1) * 500) - high(dx * k * 500, dy * k * 500);
                rise * up > 0.5 * 2.2
            })
        })
    };
    steep(1.0) && steep(-1.0)
}

/// Les morceaux où un biome tient le plus de cases de terre, les meilleurs d'abord.
fn tiles_of(biome: Biome) -> Vec<(i64, i64, usize)> {
    let map = ground().map();
    let side = (SIDE_MM / i64::from(CELL_MM)) as usize;
    let mut tiles: Vec<_> = (0..TILES * TILES / 2)
        .map(|k| {
            let (cx, cy) = (k % TILES, k / TILES);
            let held = (0..side * side)
                .map(|c| (cy as usize * side + c / side) * COLUMNS + cx as usize * side + c % side)
                .filter(|cell| map.biomes()[*cell] == biome && map.waters()[*cell] == Water::Land)
                .count();
            (cx, cy, held)
        })
        .collect();
    tiles.sort_by_key(|(_, _, held)| std::cmp::Reverse(*held));
    tiles
}

/// Fait `job` sur chaque rang, sur plusieurs fils ; les résultats dans l'ordre.
fn spread<T: Send>(count: usize, job: impl Fn(usize) -> T + Sync) -> Vec<T> {
    let next = AtomicUsize::new(0);
    let mut done: Vec<(usize, T)> = std::thread::scope(|scope| {
        let hands: Vec<_> = (0..8)
            .map(|_| {
                scope.spawn(|| {
                    let mut mine = Vec::new();
                    loop {
                        let k = next.fetch_add(1, Ordering::Relaxed);
                        if k >= count {
                            return mine;
                        }
                        mine.push((k, job(k)));
                    }
                })
            })
            .collect();
        hands
            .into_iter()
            .flat_map(|hand| hand.join().expect("un fil a cassé"))
            .collect()
    });
    done.sort_by_key(|(k, _)| *k);
    done.into_iter().map(|(_, value)| value).collect()
}

/// Règle 1. L'empreinte ne tient qu'aux tirages et aux bruits, pas à la carte : si elle change,
/// incrémenter `WOODS_VERSION`.
#[test]
fn draws_are_frozen() {
    let woods = Woods::new(7);
    let mut hash = 0xCBF2_9CE4_8422_2325u64;
    for k in 0..4_000_i64 {
        let (x, y) = (
            k * 16_127_993 % i64::from(WIDTH_MM),
            k * 7_919_003 % 32_256_000,
        );
        let fray = [woods.fray[0].at(x, y), woods.fray[1].at(x, y)];
        for value in [
            woods.drift[0].at(x, y),
            fray[1],
            woods.glades.at(x, y),
            woods.groves.at(x, y),
            woods.patches.at(x, y),
            woods.room_mm(x, y, fray),
        ] {
            hash = (hash ^ value as u64).wrapping_mul(0x0000_0100_0000_01B3);
        }
    }
    assert_eq!((WOODS_VERSION, hash), (2, 6_012_272_217_841_981_005));
}

/// Règles 1 et 4, et la couture : même graine même bois, autre graine autre bois ; un tour de plus
/// ne change rien ; le cercle de naissance est libre, et rien ne bouge ailleurs.
#[test]
fn a_seed_makes_one_wood() {
    let (cx, cy, _) = tiles_of(Biome::TemperateForest)[0];
    let map = ground().map();
    let heights = heights(cx, cy);
    let woods = Woods::new(SEED);
    let here = woods.sow(map, cx, cy, &heights, beyond, lake);
    assert!(here.len() > 10_000);
    assert_eq!(
        here,
        Woods::new(SEED).sow(map, cx + TILES, cy, &heights, beyond, lake)
    );
    let other = Woods::new(SEED + 1).sow(map, cx, cy, &heights, beyond, lake);
    let same = here.iter().filter(|plant| other.contains(plant)).count();
    assert!(same * 100 < here.len(), "{same} plantes communes");

    let middle = 384.0_f32;
    let birth = Vec2 {
        x: (cx * SIDE_MM) as i32 + 384_000,
        y: (cy * SIDE_MM) as i32 + 384_000,
    };
    let far = |plant: &Plant| (plant.x - middle).hypot(plant.z - middle);
    let cleared = Woods::new(SEED)
        .around_birth(birth)
        .sow(map, cx, cy, &heights, beyond, lake);
    assert!(cleared.iter().all(|plant| far(plant) >= 24.99));
    // Le bord du cercle rend un peu de place à ses voisines ; plus loin, rien ne change.
    let beyond =
        |all: &[Plant]| -> Vec<Plant> { all.iter().filter(|p| far(p) > 50.0).copied().collect() };
    assert_eq!(beyond(&here), beyond(&cleared));
}

/// Règle 9 et contrat : ni doublon, ni bande vide, au bord de deux morceaux et à la couture du monde.
#[test]
fn neighbours_join() {
    let side = SIDE_MM as f32 / 1_000.0;
    let woods = Woods::new(SEED);
    // À la couture, la ligne où la terre tient le plus de place des deux côtés.
    let map = ground().map();
    let seam = (0..TILES / 2)
        .max_by_key(|cy| {
            let rows = (*cy as usize * 16..*cy as usize * 16 + 16).map(|row| row * COLUMNS);
            rows.flat_map(|row| (0..16).chain(COLUMNS - 16..COLUMNS).map(move |c| row + c))
                .filter(|cell| {
                    map.biomes()[*cell] != Biome::Ice && map.waters()[*cell] == Water::Land
                })
                .count()
        })
        .expect("des lignes");
    let (cx, cy, _) = tiles_of(Biome::Taiga)[0];
    let mut seen = [0usize; 2];
    for (k, (west, east, cy)) in [(cx, cx + 1, cy), (TILES - 1, TILES, seam)]
        .into_iter()
        .enumerate()
    {
        let (a, b) = (sow(&woods, west, cy), sow(&woods, east, cy));
        for (left, right) in a.iter().zip(&b) {
            let last: Vec<&Plant> = left.iter().filter(|p| p.x > side - 4.0).collect();
            for plant in right.iter().filter(|p| p.x < 4.0) {
                for near in &last {
                    let gap = (plant.x + side - near.x).hypot(plant.z - near.z);
                    let least = [plant, near]
                        .map(|p| p.species().girth_mm().0)
                        .iter()
                        .sum::<i64>();
                    // Les fourrés du maquis se serrent à 75 %.
                    let least = least as f32 / 2_000.0 * 0.74;
                    assert!(gap > least, "deux pieds à {gap} m, {least} permis");
                }
            }
            // La bande de 24 m de part et d'autre du bord porte autant que ses voisines.
            let band = |from: f32, to: f32| {
                let on = |x: f32| x >= from && x < to;
                left.iter().filter(|p| on(p.x - side)).count()
                    + right.iter().filter(|p| on(p.x)).count()
            };
            let (edge, beside) = (band(-24.0, 24.0), band(-72.0, 72.0));
            seen[k] += edge;
            assert!(
                beside < 300 || edge * 3 * 10 > beside * 7,
                "{edge} contre {beside}"
            );
        }
    }
    println!("plantes au bord : {} ; à la couture : {}", seen[0], seen[1]);
    assert!(seen[0] > 500 && seen[1] > 20);
}

/// Le plus gros tronc, posé au plus près d'une vasque : son pied ne passe pas sur l'eau. Contre-épreuve :
/// sans [`Site::floods`], il y passerait.
#[test]
fn no_trunk_hangs_over_a_basin() {
    let map = ground().map();
    let births = map.birthplaces().map(|(_, near)| near);
    let near = births
        .iter()
        .flat_map(|at| crate::planet::basins_near(ground(), *at, 400_000));
    let basins: Vec<_> = near.step_by(4).take(3).collect();
    assert_eq!(basins.len(), 3);
    let (thick, wide) = (Species::Oak.girth_mm().1, Woods::foot_mm(Species::Oak));
    let turn = |k: u16, far: i64| {
        let by = Vec2 {
            x: far as i32,
            y: 0,
        }
        .rotated(k);
        (i64::from(by.x), i64::from(by.y))
    };
    let (mut bare, mut tried) = (0, 0);
    for basin in basins {
        let (x, y) = (i64::from(basin.at.x), i64::from(basin.at.y));
        let (cx, cy) = (x / SIDE_MM, y / SIDE_MM);
        let heights = heights(cx, cy);
        let site = Site::read(map, cx * SIDE_MM, cy * SIDE_MM, &heights, &beyond, &lake);
        let (x, y) = (x % SIDE_MM, y % SIDE_MM);
        // Une fois et demie le rayon du tronc, sur le vrai sol.
        let wet = |(px, py): (i64, i64)| {
            (0..32u16).any(|k| {
                let (dx, dy) = turn(k * 2_048, thick * 3 / 2);
                let (wx, wy) = site.world(px + dx, py + dy);
                lake(wx, wy).is_some_and(|level| beyond(wx, wy) < level)
            })
        };
        for k in 0..64u16 {
            let places = (20..300).map(|far| {
                let (dx, dy) = turn(k * 1_024, far * 50);
                (x + dx, y + dy)
            });
            let inside = |v: i64| (0..SIDE_MM).contains(&v);
            let stands = |&(px, py): &(i64, i64)| {
                inside(px) && inside(py) && site.stand(px, py, DRY_MM).is_some()
            };
            let mut places = places.filter(stands);
            bare += u32::from(places.clone().next().is_some_and(wet));
            if let Some(at) = places.find(|&(px, py)| !site.floods(px, py, wide)) {
                tried += 1;
                assert!(!wet(at), "{basin:?}, direction {k}");
            }
        }
    }
    println!("{tried} pieds au bord ; {bare} passeraient sur l'eau sans la règle");
    assert!(tried > 100 && bare > 30, "{tried} {bare}");
}

/// Règles 3, 4 et 6, sur des morceaux à gorge, à escarpement, à rivière, à lac et sur un chemin. Le
/// sol est relu au pas de 0,5 m, sans passer par le code du semis.
#[test]
fn nothing_grows_on_walls_water_or_trails() {
    let map = ground().map();
    let woods = Woods::new(SEED);
    let tile = |x: i64, y: i64| (x.rem_euclid(i64::from(WIDTH_MM)) / SIDE_MM, y / SIDE_MM);
    let mut tiles: Vec<(i64, i64)> = Vec::new();
    for wall in map.walls().iter().step_by(map.walls().len() / 6) {
        let [x, y] = wall.posts[wall.posts.len() / 2].at;
        tiles.push(tile(x, y));
    }
    for kind in [Water::River, Water::Lake] {
        let cells = (0..map.waters().len()).filter(|c| {
            map.waters()[*c] == kind && matches!(map.biomes()[*c], Biome::Taiga | Biome::Maquis)
        });
        let at = crate::planet::center_of(cells.step_by(97).next().expect("de l'eau douce"));
        tiles.push(tile(at.x.into(), at.y.into()));
    }
    let trail = &map.trails()[0].cells;
    let at = crate::planet::center_of(trail[trail.len() / 3] as usize);
    tiles.push(tile(at.x.into(), at.y.into()));

    let counts = spread(tiles.len(), |k| {
        let (cx, cy) = tiles[k];
        let [trees, shrubs] = sow(&woods, cx, cy);
        let mut ledges = 0;
        for (plant, most) in trees
            .iter()
            .map(|p| (p, 0.91))
            .chain(shrubs.iter().map(|p| (p, 1.12)))
        {
            let mm = |metres: f32| (f64::from(metres) * 1_000.0).round() as i64;
            let (x, y) = (cx * SIDE_MM + mm(plant.x), cy * SIDE_MM + mm(plant.z));
            let at = Vec2 {
                x: x as i32,
                y: y as i32,
            };
            let cell = crate::planet::cell_at(at);
            assert!(plant.y >= 1.2);
            assert!(matches!(map.waters()[cell], Water::Land | Water::Sea));
            assert!(map.trail_distance_at(at) >= 6, "un pied sur le chemin");
            // Une plante sur huit suffit : relire le sol coûte.
            if (x ^ y) & 7 != 0 {
                continue;
            }
            let high = |dx: i64, dy: i64| f64::from(ground().height_mm(x + dx, y + dy)) / 1_000.0;
            assert!((high(0, 0) - f64::from(plant.y)).abs() < 1.0);
            let lean = (high(1_500, 0) - high(-1_500, 0)).hypot(high(0, 1_500) - high(0, -1_500));
            assert!(
                lean / 3.0 < most + 0.12,
                "pente de {} pour {plant:?}",
                lean / 3.0
            );
            ledges += usize::from(on_ledge(x, y));
        }
        (trees.len() + shrubs.len(), ledges)
    });
    println!("plantes, sur un banc (un pied sur huit relu) : {counts:?}");
    let plants: usize = counts.iter().map(|(all, _)| all).sum();
    let ledges: usize = counts.iter().map(|(_, on)| on).sum();
    assert!(plants > 20_000);
    assert!(ledges * 8 * 2_000 < plants, "{ledges} pieds sur un banc");
}

/// Règle 3, au bord des morceaux : partout où une paroi passe à moins de 15 m d'un bord, le sol se
/// lit pareil depuis le morceau et depuis un carré à cheval sur le bord, qui a les deux côtés sous
/// les yeux, et aucune plante n'est sur un banc. Un bord sur huit compare aussi les semis entiers.
/// `one_in` : 1 pour tous les bords.
fn walls_read_the_same(one_in: usize) {
    const NEAR: i64 = 15_000;
    let map = ground().map();
    let woods = Woods::new(SEED);
    // Un bord : le morceau à l'ouest ou au nord, et l'axe qui le quitte.
    let mut edges = std::collections::BTreeSet::new();
    for post in map.walls().iter().flat_map(|wall| &wall.posts) {
        let at = [post.at[0].rem_euclid(i64::from(WIDTH_MM)), post.at[1]];
        for axis in 0..2 {
            let line = (at[axis] + SIDE_MM / 2).div_euclid(SIDE_MM);
            if (at[axis] - line * SIDE_MM).abs() < NEAR && (axis == 0 || line > 0) {
                let mut tile = at.map(|v| v.div_euclid(SIDE_MM));
                tile[axis] = line - 1;
                edges.insert((tile, axis));
            }
        }
    }
    let edges: Vec<_> = edges.into_iter().step_by(one_in).collect();
    let half = SIDE_MM / 2;
    let found = spread(edges.len(), |k| {
        let (tile, axis) = edges[k];
        let mut next = tile;
        next[axis] += 1;
        let tiles = [tile, next];
        let corners = tiles.map(|at| at.map(|k| k * SIDE_MM));
        let read = tiles.map(|[cx, cy]| heights(cx, cy));
        // Le carré à cheval : la moitié du premier, puis la moitié du second.
        let across: Vec<f32> = (0..POINTS * POINTS)
            .map(|at| {
                let mut on = [at % POINTS, at / POINTS];
                let second = on[axis] >= POINTS / 2;
                on[axis] = if second {
                    on[axis] - POINTS / 2
                } else {
                    on[axis] + POINTS / 2
                };
                read[usize::from(second)][on[1] * POINTS + on[0]]
            })
            .collect();
        let mut middle = corners[0];
        middle[axis] += half;
        let site = |[left, top]: [i64; 2], heights: &[f32]| {
            Site::read(
                map,
                left.rem_euclid(i64::from(WIDTH_MM)),
                top,
                heights,
                &beyond,
                &lake,
            )
        };
        let owners = [site(corners[0], &read[0]), site(corners[1], &read[1])];
        let both = site(middle, &across);

        // Le sol, tous les 0,75 m en travers du bord et 1,5 m le long.
        for along in (0..SIDE_MM).step_by(1_500) {
            for far in (-NEAR..NEAR).step_by(750) {
                let mut at = [along + 700; 2];
                at[axis] = half + far;
                if both.near_walls(at[0], at[1]).is_empty() {
                    continue;
                }
                let second = usize::from(far >= 0);
                let mut own = at;
                own[axis] = if far < 0 { SIDE_MM + far } else { far };
                let look = |site: &Site, [x, y]: [i64; 2]| {
                    let stand = site.stand(x, y, DRY_MM);
                    let slope = stand.as_ref().map_or(0, |stand| stand.slope);
                    (stand.map(|stand| (stand.height, stand.scree)), slope)
                };
                let (one, other) = (look(&owners[second], own), look(&both, at));
                // Le morceau arrondit un `f32`, `height_mm` un entier : 1 mm, donc 2 millièmes.
                assert!(
                    one.0 == other.0 && (one.1 - other.1).abs() <= 2,
                    "bord {tile:?}, axe {axis}, à {far} mm du bord et {along} le long : {one:?} contre {other:?}"
                );
            }
        }

        // Les plantes d'un carré près du bord et d'une paroi, à leur place dans le monde.
        let near = |[left, top]: [i64; 2], heights: &[f32]| -> Vec<[i64; 6]> {
            let mm = |v: f32| (f64::from(v) * 1_000.0).round() as i64;
            let plants = woods.strata(map, (left, top), heights, &beyond, &lake);
            let mut plants: Vec<_> = plants
                .into_iter()
                .flatten()
                .map(|p| {
                    let (x, y) = (left + mm(p.x), top + mm(p.z));
                    [x, y, mm(p.y), mm(p.yaw), mm(p.scale), p.kind.into()]
                })
                .filter(|plant| {
                    let on = [plant[0] - middle[0], plant[1] - middle[1]];
                    (on[axis] - half).abs() < NEAR
                        && (0..SIDE_MM).contains(&on[1 - axis])
                        && !both.near_walls(on[0], on[1]).is_empty()
                })
                .collect();
            plants.sort_unstable();
            plants
        };
        let plants = near(middle, &across);
        if k % 8 == 0 {
            let mut apart = near(corners[0], &read[0]);
            apart.extend(near(corners[1], &read[1]));
            apart.sort_unstable();
            assert_eq!(apart, plants, "bord {tile:?}, axe {axis}");
        }
        let ledges = plants.iter().filter(|p| on_ledge(p[0], p[1])).count();
        (plants.len(), ledges)
    });
    let plants: usize = found.iter().map(|(all, _)| all).sum();
    let ledges: usize = found.iter().map(|(_, on)| on).sum();
    println!(
        "{} bords, {plants} plantes près d'une paroi, {ledges} sur un banc",
        edges.len()
    );
    assert!(plants > 500);
    assert_eq!(ledges, 0);
}

#[test]
fn walls_at_a_tile_edge_read_the_same() {
    walls_read_the_same(12);
}

/// À relancer quand les parois ou `Site` changent : `-- --ignored walls`.
#[test]
#[ignore = "les 174 bords de la graine 1 : une à trois minutes en release"]
fn walls_at_every_tile_edge_read_the_same() {
    walls_read_the_same(1);
}

/// Règle 2 : planchers, en moyenne sur le biome, hors pentes de plus de 35°, eau et clairières. La
/// dernière bande avant la toundra, clairsemée par la règle 5, ne compte pas non plus.
#[test]
fn floors_hold() {
    /// Biome, arbres et arbustes à l'hectare.
    const FLOORS: [(Biome, f64, f64); 11] = [
        (Biome::Taiga, 200.0, 150.0),
        (Biome::TemperateForest, 200.0, 150.0),
        (Biome::Rainforest, 200.0, 150.0),
        (Biome::Marsh, 50.0, 200.0),
        (Biome::Maquis, 40.0, 1_200.0),
        (Biome::Savanna, 8.0, 60.0),
        (Biome::Grassland, 1.5, 30.0),
        (Biome::Coast, 0.5, 20.0),
        (Biome::Tundra, 0.2, 20.0),
        (Biome::Volcanic, 0.2, 20.0),
        (Biome::Desert, 0.2, 3.0),
    ];
    let map = ground().map();
    let woods = Woods::new(SEED);
    // Huit morceaux par biome, étalés sur ceux qui en portent au moins un quart.
    let tiles: Vec<(usize, i64, i64)> = (0..FLOORS.len())
        .flat_map(|rank| {
            let mut rich = tiles_of(FLOORS[rank].0);
            let last = rich
                .iter()
                .position(|(_, _, held)| *held < 64)
                .unwrap_or(rich.len());
            rich.truncate(last.max(8));
            let step = rich.len() / 8;
            (0..8).map(move |k| (rank, rich[k * step].0, rich[k * step].1))
        })
        .collect();
    let counts = spread(tiles.len(), |k| {
        let (rank, cx, cy) = tiles[k];
        let heights = heights(cx, cy);
        let start = std::time::Instant::now();
        let plants = woods.strata(map, (cx * SIDE_MM, cy * SIDE_MM), &heights, &beyond, &lake);
        let millis = start.elapsed().as_millis() as f64;
        let site = Site::read(map, cx * SIDE_MM, cy * SIDE_MM, &heights, &beyond, &lake);
        // Le terrain qui compte.
        let good = |x: i64, y: i64| {
            let cell = site.cell_at(x, y);
            let (wx, wy) = site.world(x, y);
            let wood = matches!(
                cell.biome,
                Biome::Taiga | Biome::TemperateForest | Biome::Rainforest
            );
            let chilled = wood && (cell.cold > 0 || cell.warmth < CHILL.0);
            cell.biome == FLOORS[rank].0
                && !chilled
                && cell.water == 0
                && !(wood && woods.glades.at(wx, wy) < GLADE)
                && site
                    .stand(x, y, DRY_MM)
                    .is_some_and(|stand| stand.slope < 700)
        };
        let mut area = 0.0;
        for k in 0..192 * 192 {
            area += f64::from(good(k % 192 * 4_000 + 2_000, k / 192 * 4_000 + 2_000)) * 0.0016;
        }
        let count = |list: &[Plant]| {
            let mm = |v: f32| (v * 1_000.0) as i64;
            list.iter().filter(|p| good(mm(p.x), mm(p.z))).count() as f64
        };
        [area, count(&plants[0]), count(&plants[1]), millis]
    });
    let mut short = Vec::new();
    for (rank, (biome, trees, shrubs)) in FLOORS.into_iter().enumerate() {
        let rows = &counts[rank * 8..][..8];
        let sum = |k: usize| rows.iter().map(|row| row[k]).sum::<f64>();
        let (area, a, b) = (sum(0), sum(1) / sum(0), sum(2) / sum(0));
        let slow = rows.iter().map(|row| row[3]).fold(0.0, f64::max);
        println!("{biome:?} : {area:.0} ha, {a:.2} arbres et {b:.0} arbustes à l'hectare ({slow} ms au plus)");
        // Sur une petite surface, un arbre rare ne se compte pas.
        if a < trees && trees * area > 20.0 || b < shrubs {
            short.push(biome);
        }
    }
    assert!(short.is_empty(), "sous le plancher : {short:?}");
}
