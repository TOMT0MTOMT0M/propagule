use std::sync::atomic::AtomicBool;
use std::sync::OnceLock;

use super::*;
use crate::planet::basins::basins_near;
use crate::planet::{cell_at, Post, WallKind};

/// La graine et les deux lignes droites de la preuve du ruban (spec 020).
const SEED: u64 = 1;
const LINE_Y: i64 = 16_128_000;
/// Au pied du massif, puis à cheval sur la couture est-ouest (x = 64 512 000).
const LINES: [(i64, i64); 2] = [(28_000_000, 36_000_000), (60_512_000, 68_512_000)];

const SIDE: usize = 65;
const SPAN: i64 = 24_000;

/// Un petit carré au pas fin ou moyen, calculé comme un morceau entier.
fn square<R: Relief>(ground: &Ground<R>, x: i64, y: i64, step: i64) -> Tile {
    let points = (SPAN / step) as usize + 1;
    ground
        .square(x, y, step, points, &AtomicBool::new(false))
        .expect("personne n'arrête ce calcul")
}

/// Un point complet : hauteur, `map_a`, `map_b`, au bit.
fn point(tile: &Tile, i: usize, j: usize, side: usize) -> (u32, &[u8], &[u8]) {
    let k = j * side + i;
    (
        tile.heights[k].to_bits(),
        &tile.map_a[k * 16..][..16],
        &tile.map_b[k * 8..][..8],
    )
}

/// Plaine, versant du massif, mer, et un carré posé contre la couture.
const PLACES: [(i64, i64); 4] = [
    (31_104_000, 15_936_000),
    (32_640_000, 12_480_000),
    (9_600_000, 768_000),
    (64_488_000, 16_128_000),
];

#[test]
fn neighbours_share_their_edge_to_the_bit() {
    let ground = Ground::draft(SEED);
    for (x, y) in PLACES {
        let here = square(&ground, x, y, 375);
        let east = square(&ground, x + SPAN, y, 375);
        let south = square(&ground, x, y + SPAN, 375);
        for k in 0..SIDE {
            assert_eq!(point(&here, SIDE - 1, k, SIDE), point(&east, 0, k, SIDE));
            assert_eq!(point(&here, k, SIDE - 1, SIDE), point(&south, k, 0, SIDE));
        }
    }
}

#[test]
fn the_world_wraps_and_stops_at_its_edges() {
    let ground = Ground::draft(SEED);
    let turn = i64::from(WIDTH_MM);
    for (x, y) in PLACES {
        let (here, there) = (
            square(&ground, x, y, 375),
            square(&ground, x + 2 * turn, y, 375),
        );
        assert!(here.map_a == there.map_a && here.map_b == there.map_b);
        assert_eq!(here.heights, there.heights);
        assert_eq!(ground.height_mm(x, y), ground.height_mm(x - turn, y));
    }
    let far = i64::from(DEPTH_MM);
    assert_eq!(ground.height_mm(5, -9_000_000), ground.height_mm(5, 0));
    assert_eq!(
        ground.height_mm(5, far + 9_000_000),
        ground.height_mm(5, far)
    );
}

/// Tout sauf la pente, qui suit le pas de chaque anneau.
#[test]
fn the_middle_ring_is_a_subset_of_the_fine_one() {
    let ground = Ground::draft(SEED);
    for (x, y) in PLACES {
        let (fine, middle) = (square(&ground, x, y, 375), square(&ground, x, y, 1_500));
        for j in 0..17 {
            for i in 0..17 {
                let (h, a, b) = point(&fine, i * 4, j * 4, SIDE);
                let (mh, ma, mb) = point(&middle, i, j, 17);
                assert_eq!((h, a, &b[4..]), (mh, ma, &mb[4..]));
            }
        }
    }
}

#[test]
fn one_point_reads_like_the_map() {
    let ground = Ground::draft(SEED);
    for (x, y) in PLACES {
        let tile = square(&ground, x, y, 375);
        for k in (0..SIDE * SIDE).step_by(29) {
            let (i, j) = ((k % SIDE) as i64, (k / SIDE) as i64);
            let read = ground.height_mm(x + i * 375, y + j * 375);
            assert!((f64::from(tile.heights[k]) * 1_000.0 - f64::from(read)).abs() < 0.6);
        }
    }
}

/// Au pas d'un millimètre, la hauteur avance comme une droite : ni marche, ni terrasse d'arrondi.
/// Au pas fin, un cran de plus d'un vingtième de millimètre donnerait déjà une pente fausse.
#[test]
fn rounding_leaves_no_step() {
    let ground = Ground::draft(SEED);
    for (x, y) in PLACES {
        let mut probe = Probe::over(&ground, (x, y), (x + 20_000, y + 20_000));
        for start in (0..18_000).step_by(3_100) {
            let line: Vec<i64> = (0..60)
                .map(|k| probe.at(x + start + k, y + start).height)
                .collect();
            for w in line.windows(3) {
                let bend = (w[2] - 2 * w[1] + w[0]).abs();
                assert!(bend < (1 << FINE) / 20, "{x} {y} : {bend}");
            }
        }
    }
}

/// Deux marches d'essai de 8 km en ligne droite, l'une au passage est-ouest.
#[test]
fn the_trial_lines_stay_on_walkable_land() {
    let ground = Ground::draft(SEED);
    for (from, to) in LINES {
        let mut last = None;
        for x in (from..=to).step_by(1_500) {
            let height = ground.height_mm(x, LINE_Y);
            assert!(height > 3_000, "sous l'eau en {x}");
            if let Some(last) = last.replace(height) {
                assert!((height - last).abs() < 900, "trop raide en {x}");
            }
        }
    }
}

/// Mêmes nombres en debug et en release, aujourd'hui et dans un an. Un écart voulu fait monter
/// `HEIGHT_VERSION`.
#[test]
fn heights_are_frozen() {
    let mut print = 0xCBF2_9CE4_8422_2325_u64;
    for seed in [SEED, 77] {
        let ground = Ground::draft(seed);
        for k in 0..1_500_i64 {
            let (x, y) = (k * 43_019_377 % 64_512_000, k * 21_504_113 % 32_256_000);
            print = (print ^ ground.height_mm(x, y) as u64).wrapping_mul(0x0000_0100_0000_01B3);
        }
        // Le versant le plus travaillé : ravines et roche.
        for value in square(&ground, 32_640_000, 12_480_000, 375).heights {
            print = (print ^ u64::from(value.to_bits())).wrapping_mul(0x0000_0100_0000_01B3);
        }
    }
    assert_eq!((HEIGHT_VERSION, print), (4, 1_261_594_846_454_799_261));
}

#[test]
fn a_whole_tile_is_complete_and_can_be_stopped() {
    let ground = Ground::draft(SEED);
    let stop = AtomicBool::new(true);
    assert!(ground.tile(Ring::Fine, 0, 0, &stop).is_none());
    stop.store(false, std::sync::atomic::Ordering::Relaxed);
    let tile = ground.tile(Ring::Fine, 168, 84, &stop).expect("morceau");
    let same = ground
        .tile(Ring::Fine, 168 + 336, 84, &stop)
        .expect("morceau");
    assert_eq!(tile.heights.len(), POINTS * POINTS);
    assert_eq!(tile.map_a.len(), POINTS * POINTS * 16);
    assert_eq!(tile.map_b.len(), POINTS * POINTS * 8);
    assert!(tile.map_a == same.map_a && tile.map_b == same.map_b);
    assert!(tile
        .heights
        .iter()
        .all(|h| (tile.low..=tile.high).contains(h)));
}

/// La carte du monde sous le même détail : raccords, tour du monde, naissances au sec, et la même
/// hauteur demain. Un seul test : la carte se calcule en une à deux secondes.
#[test]
fn the_world_map_carries_the_ground() {
    let ground = world(SEED);
    let turn = i64::from(WIDTH_MM);
    // Deux carrés quelconques, puis la couture est-ouest.
    for (x, y) in [
        (31_373_280, 9_372_160),
        (33_743_360, 5_089_280),
        (turn - SPAN, 4_608_000),
    ] {
        let here = square(ground, x, y, 375);
        let east = square(ground, x + SPAN, y, 375);
        let round = square(ground, x + SPAN - turn, y, 375);
        for k in 0..SIDE {
            assert_eq!(point(&here, SIDE - 1, k, SIDE), point(&east, 0, k, SIDE));
        }
        assert!(east.map_a == round.map_a && east.map_b == round.map_b);
    }
    for (key, place) in ground.map().birthplaces() {
        let at = ground.landing(place);
        let high = ground.height_mm(at.x.into(), at.y.into());
        assert!(high > 2_000, "{key} naît à {high} mm");
    }
    let mut print = 0xCBF2_9CE4_8422_2325_u64;
    for k in 0..1_500_i64 {
        let (x, y) = (k * 43_019_377 % turn, k * 21_504_113 % 32_256_000);
        print = (print ^ ground.height_mm(x, y) as u64).wrapping_mul(0x0000_0100_0000_01B3);
    }
    assert_eq!(
        (crate::planet::PLANET_VERSION, HEIGHT_VERSION, print),
        (8, 4, 11_094_850_620_561_509_661)
    );
}

/// Le monde d'une graine, calculé une fois pour tous les tests de ce programme.
pub(in crate::planet) fn world(seed: u64) -> &'static Ground<WorldMap> {
    static WORLDS: [OnceLock<Ground<WorldMap>>; 3] = [const { OnceLock::new() }; 3];
    WORLDS[seed as usize - 1].get_or_init(|| Ground::world(seed))
}

/// Trois graines en `--release`, une sinon : une carte est longue à calculer.
pub(in crate::planet) const SEEDS: u64 = if cfg!(debug_assertions) { 1 } else { 3 };

/// Des coins de petits carrés : terres et mers quelconques, couture est-ouest, bords de morceau,
/// bords nord et sud ; puis en travers de quelques parois, à leurs deux bouts, à leur plus basse
/// brèche et au milieu, du lit ou de la face jusqu'au loin ; et en travers de quelques vasques.
fn spots(ground: &Ground<WorldMap>) -> Vec<(i64, i64)> {
    let (turn, deep) = (i64::from(WIDTH_MM), i64::from(DEPTH_MM));
    let side = Ring::Fine.side_mm();
    let mut spots: Vec<(i64, i64)> = (1..25_i64)
        .map(|k| (k * 43_019_377 % turn, k * 21_504_113 % deep))
        .collect();
    spots.extend((1..7).map(|k| (turn - 1_500, k * 4_600_000)));
    spots.extend((1..7).map(|k| (k * 47 * side - 1_500, k * 23 * side - 1_500)));
    spots.extend([(9_000_000, -1_500), (9_000_000, deep - 1_500)]);

    let walls = ground.map().walls();
    let mut chosen = Vec::new();
    for kind in [WallKind::Gorge, WallKind::Scarp] {
        let same: Vec<_> = walls.iter().filter(|wall| wall.kind == kind).collect();
        assert!(!same.is_empty(), "aucune paroi {kind:?} à comparer");
        let step = if cfg!(debug_assertions) {
            same.len()
        } else {
            8
        };
        chosen.extend(same.into_iter().step_by(step));
    }
    // Une paroi à cheval sur la couture, si la carte en a une.
    let over = walls.iter().find(|wall| {
        let tour = |post: &Post| post.at[0].div_euclid(turn);
        wall.posts
            .iter()
            .any(|post| tour(post) != tour(&wall.posts[0]))
    });
    println!("paroi à cheval sur la couture : {}", over.is_some());
    chosen.extend(over);
    for wall in chosen {
        let last = wall.posts.len() - 1;
        let breach = (last / 5..=last - last / 5)
            .min_by_key(|k| (wall.posts[*k].shape.firm, wall.posts[*k].shape.raise[0]));
        let seam = (0..last).find(|k| {
            let tour = |k: usize| wall.posts[k].at[0].div_euclid(turn);
            tour(*k) != tour(k + 1)
        });
        let ranks = [Some(0), Some(last), Some(last / 2), breach, seam];
        for [x, y] in ranks.into_iter().flatten().map(|k| wall.posts[k].at) {
            for far in [-60_000, -15_000, 0, 15_000, 60_000] {
                spots.push((x + far - 1_500, y - far / 3 - 1_500));
            }
        }
    }
    // Des vasques, de leur milieu au-delà de leur berge.
    let pools = basins_near(ground, ground.map().birthplaces()[2].1, 3_000_000);
    assert!(!pools.is_empty(), "aucune vasque à comparer");
    for pool in pools.iter().take(6) {
        for far in [-12_000, -4_500, 0, 4_500, 12_000] {
            spots.push((
                i64::from(pool.at.x) + far - 1_500,
                i64::from(pool.at.y) - far / 3 - 1_500,
            ));
        }
    }
    spots
}

/// Le calcul accéléré rend exactement l'ancien ([`before`]), hauteur interne et part de ravine.
/// Lu en rangées serrées, comme un morceau, puis en désordre par une [`Zone`].
#[test]
fn fast_ground_is_the_old_ground() {
    const WIDE: i64 = 8;
    for seed in 1..=SEEDS {
        let ground = world(seed);
        let (mut ravines, mut near, mut dug) = (0, 0, 0);
        for (x, y) in spots(ground) {
            let to = (x + (WIDE - 1) * 375, y + (WIDE - 1) * 375);
            let mut fast = Probe::over(ground, (x, y), to);
            let mut slow = before::Probe::over(ground, (x, y), to);
            let place = |k: i64| (x + k % WIDE * 375, y + k / WIDE * 375);
            let mut heights = Vec::new();
            for (px, py) in (0..WIDE * WIDE).map(place) {
                // Le sol d'avant les vasques, puis le sol creusé.
                let bare = (fast.undug(px, py), slow.undug(px, py));
                let (new, old) = (fast.at(px, py), slow.at(px, py));
                for (new, old) in [(&bare.0, &bare.1), (&new, &old)] {
                    assert_eq!(
                        (new.height, new.gully),
                        (old.height, old.gully),
                        "graine {seed}, {px} {py}"
                    );
                }
                dug += u32::from(old.height != bare.1.height);
                heights.push(old.height);
                ravines += u32::from(old.gully > 0);
                near += u32::from(ground.map().wall_lines().touch(cell_at(Vec2 {
                    x: px.rem_euclid(i64::from(WIDTH_MM)) as i32,
                    y: clamp_y(py) as i32,
                })));
            }
            let mut zone = ground.zone((x, y), to);
            // En désordre : 27 est premier avec 64. Un point sur deux est lu un tour plus loin.
            for k in (0..WIDE * WIDE).map(|k| k * 27 % (WIDE * WIDE)) {
                let (px, py) = place(k);
                let old = ((heights[k as usize] + (1 << (FINE - 1))) >> FINE) as i32;
                let round = k % 2 * i64::from(WIDTH_MM);
                assert_eq!(zone.height_mm(px + round, py), old);
            }
            let out = (x + 90_000, y);
            assert_eq!(
                zone.height_mm(out.0, out.1),
                before::height_mm(ground, out.0, out.1)
            );
        }
        println!(
            "graine {seed} : {ravines} points de ravine, {near} près d'une paroi, {dug} creusés"
        );
        assert!(ravines > 100 && near > 1_000 && dug > 300);
    }
}

/// Un morceau entier, hauteurs et cartes du shader, au bit près celui d'avant : sur une gorge, sur
/// un escarpement et sur le versant le plus raviné des tests.
#[test]
fn a_tile_is_the_old_tile() {
    let ground = world(SEED);
    let middle = |kind: WallKind| {
        let wall = ground.map().walls().iter().find(|wall| wall.kind == kind);
        let posts = &wall.expect("une paroi de chaque sorte").posts;
        let [x, y] = posts[posts.len() / 2].at;
        // Un coin se pose sur le pas large.
        let snap = |at: i64| (at - 6_000).div_euclid(1_500) * 1_500;
        (snap(x), snap(y))
    };
    let stop = AtomicBool::new(false);
    let same = |new: Tile, old: Tile| {
        let bits = |tile: &Tile| -> Vec<u32> {
            let ends = [tile.low, tile.high];
            tile.heights
                .iter()
                .chain(&ends)
                .map(|h| h.to_bits())
                .collect()
        };
        assert!(bits(&new) == bits(&old), "hauteurs");
        assert!(new.map_a == old.map_a && new.map_b == old.map_b, "cartes");
    };
    for (x, y) in [middle(WallKind::Gorge), middle(WallKind::Scarp)] {
        for (step, points) in [(375, 33), (1_500, 9)] {
            same(
                ground.square(x, y, step, points, &stop).expect("morceau"),
                ground
                    .square_before(x, y, step, points, &stop)
                    .expect("morceau"),
            );
        }
    }
    let draft = Ground::draft(SEED);
    let (x, y) = (32_640_000, 12_480_000);
    same(
        draft.square(x, y, 375, 33, &stop).expect("morceau"),
        draft.square_before(x, y, 375, 33, &stop).expect("morceau"),
    );
}
