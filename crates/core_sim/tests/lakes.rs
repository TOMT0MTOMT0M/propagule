//! L'eau des lacs (`core_sim::planet::lakes`) : ni arbre, ni groupe de bêtes dedans.
//! Trois graines en `--release`, une sinon.

use std::collections::BTreeSet;
use std::sync::atomic::{AtomicBool, AtomicUsize, Ordering};
use std::sync::{Arc, OnceLock};
use std::time::Instant;

use core_sim::fauna::{births, provinces, Fauna};
use core_sim::herds::{self, squares_around, Sowing};
use core_sim::planet::grid::CELL_MM;
use core_sim::planet::height::{Ground, Ring};
use core_sim::planet::lakes::{Lakes, Sheet, PER_CELL, PITCH_MM};
use core_sim::planet::{WorldMap, WIDTH_MM};
use core_sim::woods::Woods;
use core_sim::Vec2;

struct World {
    seed: u64,
    ground: Ground<WorldMap>,
    lakes: Arc<Lakes>,
}

fn worlds() -> &'static [World] {
    static WORLDS: OnceLock<Vec<World>> = OnceLock::new();
    WORLDS.get_or_init(|| {
        let seeds = 1..=if cfg!(debug_assertions) { 1 } else { 3 };
        let world = |seed| {
            let start = Instant::now();
            let ground = Ground::world(seed);
            println!(
                "graine {seed} : carte en {} ms",
                start.elapsed().as_millis()
            );
            let lakes = Lakes::shared(ground.map());
            World {
                seed,
                ground,
                lakes,
            }
        };
        seeds.map(world).collect()
    })
}

impl World {
    /// Hauteur de l'eau au-dessus du sol, là où il y en a.
    fn depth_mm(&self, x: i64, y: i64) -> Option<i32> {
        let level = self.lakes.level_mm(&self.ground, x, y)?;
        let depth = level - self.ground.height_mm(x, y);
        (depth > 0).then_some(depth)
    }

    /// Des points mouillés hors des cases de tout lac : les bras. Un sommet de nappe sur quatre.
    fn arms(&self, number: usize) -> Vec<(i64, i64)> {
        let lake = &self.lakes.all[number];
        let sheet = self.lakes.sheet(&self.ground, number).unwrap();
        let cell = i64::from(CELL_MM);
        let spots = (0..sheet.surface.len()).step_by(4);
        spots
            .filter(|at| sheet.surface[*at] != Sheet::NONE)
            .map(|at| {
                let x = lake.corner.0 * PER_CELL + (at % sheet.wide) as i64;
                let y = lake.corner.1 * PER_CELL + (at / sheet.wide) as i64;
                (x * PITCH_MM, y * PITCH_MM)
            })
            .filter(|(x, y)| {
                !lake
                    .cells
                    .contains(&(x.div_euclid(cell), y.div_euclid(cell)))
            })
            .filter(|(x, y)| self.depth_mm(*x, *y).is_some())
            .collect()
    }
}

/// Fait `job` sur chaque rang, sur huit fils.
fn spread(count: usize, job: impl Fn(usize) + Sync) {
    let next = AtomicUsize::new(0);
    std::thread::scope(|scope| {
        for _ in 0..8 {
            scope.spawn(|| loop {
                let k = next.fetch_add(1, Ordering::Relaxed);
                if k >= count {
                    return;
                }
                job(k);
            });
        }
    });
}

/// Le niveau est celui de la carte au milieu d'une case de lac, et le même un tour plus loin.
#[test]
fn a_lake_is_level_in_its_cells() {
    for world in worlds() {
        let cell = i64::from(CELL_MM);
        for lake in &world.lakes.all {
            for (column, row) in &lake.cells {
                let (x, y) = (column * cell + cell / 2, row * cell + cell / 2);
                let level = world.lakes.level_mm(&world.ground, x, y);
                let dry = world.ground.height_mm(x, y) >= lake.level_mm;
                assert!(level == Some(lake.level_mm) || dry && level.is_none());
                let turn = i64::from(WIDTH_MM);
                assert_eq!(
                    level,
                    world.lakes.level_mm(&world.ground, x + turn, y),
                    "la couture"
                );
            }
        }
    }
}

/// Dans le morceau de chaque lac où ses bras tiennent le plus de place.
#[test]
fn no_tree_stands_in_a_lake() {
    for world in worlds() {
        let side = Ring::Middle.side_mm();
        let turn = i64::from(WIDTH_MM) / side;
        let mut tiles = BTreeSet::new();
        for number in 0..world.lakes.all.len() {
            let mut held: Vec<(i64, i64)> = (world.arms(number).iter())
                .map(|(x, y)| (x.div_euclid(side).rem_euclid(turn), y.div_euclid(side)))
                .collect();
            held.sort_unstable();
            let most = held
                .chunk_by(|a, b| a == b)
                .max_by_key(|same| same.len())
                .map(|same| same[0]);
            tiles.extend(most);
        }
        let most = if cfg!(debug_assertions) { 4 } else { 99 };
        let tiles: Vec<_> = tiles.into_iter().take(most).collect();
        assert!(!tiles.is_empty());
        let (woods, plants) = (Woods::new(world.seed), AtomicUsize::new(0));
        spread(tiles.len(), |k| {
            let (cx, cy) = tiles[k];
            let tile = world
                .ground
                .tile(Ring::Middle, cx, cy, &AtomicBool::new(false))
                .unwrap();
            let sown = woods.sow(
                world.ground.map(),
                cx,
                cy,
                &tile.heights,
                |x, y| world.ground.height_mm(x, y),
                |x, y| world.lakes.level_mm(&world.ground, x, y),
            );
            plants.fetch_add(sown.len(), Ordering::Relaxed);
            for plant in &sown {
                let [x, y] = [plant.x, plant.z].map(|v| (f64::from(v) * 1_000.0).round() as i64);
                let (x, y) = (cx * side + x, cy * side + y);
                let depth = world.depth_mm(x, y);
                assert!(depth.is_none(), "graine {} : {depth:?}", world.seed);
            }
        });
        let plants = plants.into_inner();
        println!(
            "graine {} : {plants} plantes, {} morceaux",
            world.seed,
            tiles.len()
        );
        assert!(plants > 1_000);
    }
}

#[test]
fn no_herd_stands_in_a_lake() {
    for world in worlds() {
        let map = world.ground.map();
        let (_, birth) = births(map)[0];
        let fauna = Fauna::draw(world.seed, &provinces(map), birth).unwrap();
        let sowing = Sowing::new(&fauna);
        // Tout carré qui touche un bras.
        let mut squares = BTreeSet::new();
        for number in 0..world.lakes.all.len() {
            for (x, y) in world.arms(number) {
                let at = Vec2 {
                    x: x.rem_euclid(i64::from(WIDTH_MM)) as i32,
                    y: y as i32,
                };
                squares.extend(squares_around(at, 0).into_iter().map(|(_, square)| square));
            }
        }
        let squares: Vec<u32> = squares.into_iter().collect();
        let groups = AtomicUsize::new(0);
        spread(squares.len(), |k| {
            let Some(group) = sowing.sow(&world.ground, squares[k]) else {
                return;
            };
            groups.fetch_add(1, Ordering::Relaxed);
            for at in &group.places {
                let depth = world.depth_mm(at.x.into(), at.y.into());
                assert!(depth.is_none(), "graine {} : {depth:?}", world.seed);
            }
        });
        let groups = groups.into_inner();
        println!(
            "graine {} : {groups} groupes, {} carrés de {} m",
            world.seed,
            squares.len(),
            herds::SIDE_MM / 1_000
        );
        assert!(groups > 0);
    }
}

/// Le lieu de la carte, et la place où l'on arrive vraiment (`Ground::landing`).
#[test]
fn nobody_is_born_in_a_lake() {
    let mut wet = Vec::new();
    for world in worlds() {
        for (key, near) in world.ground.map().birthplaces() {
            for (what, at) in [("lieu", near), ("arrivée", world.ground.landing(near))] {
                if let Some(depth) = world.depth_mm(at.x.into(), at.y.into()) {
                    wet.push((world.seed, key, what, depth));
                }
            }
        }
    }
    assert!(
        wet.is_empty(),
        "sous l'eau (graine, lieu, quoi, mm) : {wet:?}"
    );
}

/// `cargo test --release -p core_sim --test lakes cost -- --ignored --nocapture`.
#[test]
#[ignore = "une mesure, en --release"]
fn cost_of_the_sheets() {
    for world in worlds() {
        let mut slowest = 0;
        let start = Instant::now();
        for number in 0..world.lakes.all.len() {
            let start = Instant::now();
            world.lakes.sheet(&world.ground, number);
            slowest = slowest.max(start.elapsed().as_millis());
        }
        let all = start.elapsed().as_millis();
        println!(
            "graine {} : {} lacs, {all} ms, {slowest} ms au plus",
            world.seed,
            world.lakes.all.len()
        );
    }
}
