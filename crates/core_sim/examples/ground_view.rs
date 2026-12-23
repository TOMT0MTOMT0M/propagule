//! Banc du sol : durée d'un morceau sur un fil, et image ombrée d'un carré du monde (PGM), ou ses
//! 1 025 × 1 025 hauteurs brutes si le fichier finit par `.f32`.
//! `cargo run --release -p core_sim --example ground_view -- <graine> [x_m y_m côté_m fichier]`

use std::sync::atomic::AtomicBool;
use std::time::Instant;

use core_sim::planet::height::{Ground, Ring};

fn main() {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let number = |k: usize| args.get(k).and_then(|a| a.parse::<i64>().ok());
    let ground = Ground::draft(number(0).unwrap_or(1) as u64);
    if let (Some(x), Some(y), Some(side), Some(path)) =
        (number(1), number(2), number(3), args.get(4))
    {
        let count = 1_024;
        let at = |i: i64, j: i64| {
            let place = |start: i64, k: i64| start * 1_000 + k * side * 1_000 / count;
            ground.height_mm(place(x, i), place(y, j)) as f32 / 1_000.0
        };
        let rows: Vec<Vec<f32>> = (0..=count)
            .map(|j| (0..=count).map(|i| at(i, j)).collect())
            .collect();
        if path.ends_with(".f32") {
            let raw: Vec<u8> = rows
                .iter()
                .flatten()
                .flat_map(|h| h.to_le_bytes())
                .collect();
            std::fs::write(path, raw).expect("hauteurs non écrites");
            return;
        }
        let step = side as f32 / count as f32;
        let mut image = format!("P5\n{count} {count}\n255\n").into_bytes();
        for j in 0..count as usize {
            for i in 0..count as usize {
                let (dx, dy) = (
                    (rows[j][i + 1] - rows[j][i]) / step,
                    (rows[j + 1][i] - rows[j][i]) / step,
                );
                let light = (0.6 * dx + 0.45 * dy + 0.65) / (1.0 + dx * dx + dy * dy).sqrt();
                let sea = if rows[j][i] < 0.0 { 0.45 } else { 1.0 };
                image.push((light * sea * 230.0).clamp(0.0, 255.0) as u8);
            }
        }
        std::fs::write(path, image).expect("image non écrite");
        let flat = rows.iter().flatten();
        let (low, high) = flat.fold((f32::MAX, f32::MIN), |(l, h), v| (l.min(*v), h.max(*v)));
        println!("{path} : de {low:.1} à {high:.1} m");
        return;
    }
    let stop = AtomicBool::new(false);
    for ring in [Ring::Fine, Ring::Middle] {
        let mut times: Vec<u128> = (0..9)
            .map(|k| {
                let start = Instant::now();
                let tile = ground
                    .tile(ring, 40 + 7 * k, 20 + 3 * k, &stop)
                    .expect("morceau");
                std::hint::black_box(&tile);
                start.elapsed().as_micros()
            })
            .collect();
        times.sort_unstable();
        println!(
            "{ring:?} : médiane {} µs, de {} à {} µs",
            times[4], times[0], times[8]
        );
    }
}
