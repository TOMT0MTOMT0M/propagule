use std::sync::atomic::AtomicBool;

use super::*;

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
    assert_eq!((HEIGHT_VERSION, print), (1, 12_661_018_869_054_604_949));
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
    let ground = Ground::world(SEED);
    let turn = i64::from(WIDTH_MM);
    // La côte et le relief de la région pilote, puis la couture est-ouest.
    for (x, y) in [
        (31_373_280, 9_372_160),
        (33_743_360, 5_089_280),
        (turn - SPAN, 4_608_000),
    ] {
        let here = square(&ground, x, y, 375);
        let east = square(&ground, x + SPAN, y, 375);
        let round = square(&ground, x + SPAN - turn, y, 375);
        for k in 0..SIDE {
            assert_eq!(point(&here, SIDE - 1, k, SIDE), point(&east, 0, k, SIDE));
        }
        assert!(east.map_a == round.map_a && east.map_b == round.map_b);
    }
    for (key, place) in crate::planet::birthplaces() {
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
        (1, 1, 18_113_508_803_520_677_350)
    );
}
