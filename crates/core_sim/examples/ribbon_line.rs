//! Région pilote du monde ouvert : lieux de naissance, lignes droites de 4 km entre les deux, et ce
//! que le détail change à la côte. `cargo run --release -p core_sim --example ribbon_line -- <graine>`

use core_sim::planet::birthplaces;
use core_sim::planet::height::Ground;

const LENGTH: i64 = 4_000_000;
const STEP: i64 = 12_000;

fn main() {
    let seed = std::env::args()
        .nth(1)
        .and_then(|a| a.parse().ok())
        .unwrap_or(1);
    let ground = Ground::world(seed);
    let places = birthplaces();
    for (key, at) in &places[1..3] {
        let home = ground.landing(*at);
        let high = ground.height_mm(home.x.into(), home.y.into());
        println!(
            "{key} : {at:?}, sol {} mm, naissance {home:?} à {high} mm",
            ground.height_mm(at.x.into(), at.y.into())
        );
    }
    coast(
        &ground,
        places[1].1.x.into(),
        places[1].1.y.into(),
        places[2].1.x.into(),
        places[2].1.y.into(),
    );
    // Départs entre les deux lieux, caps tous les 5 degrés.
    let (a, b) = (places[1].1, places[2].1);
    let mut found = Vec::new();
    for i in 0..=20_i64 {
        for off in -4..=4_i64 {
            let x = i64::from(a.x) + i64::from(b.x - a.x) * i / 20 + off * 300_000;
            let y = i64::from(a.y) + i64::from(b.y - a.y) * i / 20;
            if ground.height_mm(x, y) < 1_500 {
                continue;
            }
            for turn in 0..72 {
                let angle = f64::from(turn * 5).to_radians();
                let (dx, dy) = (angle.cos(), angle.sin());
                let at = |along: i64, side: i64| {
                    let (l, s) = (along as f64, side as f64);
                    ground.height_mm(x + (dx * l - dy * s) as i64, y + (dy * l + dx * s) as i64)
                };
                let line: Vec<i32> = (0..=LENGTH / STEP).map(|k| at(k * STEP, 0)).collect();
                let wet = line.iter().filter(|h| **h < 0).count();
                if wet * 100 > line.len() * 6 {
                    continue;
                }
                let steep = line
                    .windows(2)
                    .filter(|w| (w[1] - w[0]).abs() > 8_000)
                    .count();
                let coast = (0..=LENGTH / 48_000)
                    .filter(|k| [-150_000, 150_000].iter().any(|s| at(k * 48_000, *s) < 0))
                    .count();
                let (low, high) = (line.iter().min().unwrap(), line.iter().max().unwrap());
                let score = coast.min(30) as i64 * 10 + i64::from(high - low) / 1_000 * 2
                    - wet as i64 * 12
                    - steep as i64 * 6;
                found.push((
                    score,
                    x,
                    y,
                    turn * 5,
                    wet,
                    steep,
                    coast,
                    low / 1_000,
                    high / 1_000,
                ));
            }
        }
    }
    found.sort();
    println!("score, x, y, cap, pas sous l'eau, pas raides, pas près de la côte, bas, haut (m)");
    for line in found.iter().rev().take(12) {
        println!("{line:?}");
    }
}

/// Au pas de 12 m dans la région : terre et mer de la carte seule contre celles du sol détaillé.
fn coast(ground: &Ground<core_sim::planet::WorldMap>, ax: i64, ay: i64, bx: i64, by: i64) {
    let (left, top) = (ax.min(bx) - 2_000_000, ay.min(by) - 2_000_000);
    let (wide, tall) = (
        ((ax - bx).abs() + 4_000_000) / STEP,
        ((ay - by).abs() + 4_000_000) / STEP,
    );
    let (mut land, mut drowned, mut raised) = (0, 0, Vec::new());
    let mut dry = vec![false; (wide * tall) as usize];
    let mut dry_map = dry.clone();
    for j in 0..tall {
        for i in 0..wide {
            let (x, y) = (left + i * STEP, top + j * STEP);
            let plain = ground.map().altitude_mm(core_sim::Vec2 {
                x: x as i32,
                y: y as i32,
            }) >= 0;
            let real = ground.height_mm(x, y) >= 0;
            land += i32::from(plain);
            drowned += i32::from(plain && !real);
            if real && !plain {
                raised.push((i, j));
            }
            dry[(j * wide + i) as usize] = real;
            dry_map[(j * wide + i) as usize] = plain;
        }
    }
    println!(
        "région {wide} x {tall} pas de 12 m : terre {land}, noyés par le détail {drowned}, sortis de l'eau {}, îles {} (carte seule {})",
        raised.len(), islands(&dry, wide), islands(&dry_map, wide)
    );
}

fn islands(dry: &[bool], wide: i64) -> usize {
    let mut seen = dry.iter().map(|d| !d).collect::<Vec<_>>();
    let mut count = 0;
    for start in 0..dry.len() {
        if seen[start] {
            continue;
        }
        count += 1;
        let mut stack = vec![start as i64];
        seen[start] = true;
        while let Some(at) = stack.pop() {
            for next in [at - 1, at + 1, at - wide, at + wide] {
                if next >= 0
                    && next < dry.len() as i64
                    && !seen[next as usize]
                    && (next % wide - at % wide).abs() < 2
                {
                    seen[next as usize] = true;
                    stack.push(next);
                }
            }
        }
    }
    count
}
