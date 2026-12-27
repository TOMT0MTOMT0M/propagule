//! Does the country live? One province over sixty days: the index of each species, in thousandths of
//! its usual number.
//!
//! `cargo run --release -p eco_sim --example land -- [fauna, 1 to 60] [province] [days]`. Without a
//! province, the one where the player is born. With `all` alone: one line for each fauna.

#[path = "../tests/data/mod.rs"]
mod data;

use data::{faunas, Fauna};
use eco_sim::land::{Diet, GENERATIONS_PER_DAWN};
use std::time::Instant;

fn main() {
    let words: Vec<String> = std::env::args().skip(1).collect();
    let number = |at: usize| words.get(at).and_then(|word| word.parse::<usize>().ok());
    let all = faunas();
    if words.first().is_some_and(|word| word == "all") {
        all.iter().for_each(survey);
        return;
    }
    let fauna = &all[(number(0).unwrap_or(1).max(1) - 1) % all.len()];
    let province = number(1).unwrap_or(fauna.birth());
    show(fauna, province, number(2).unwrap_or(60));
}

fn name(diet: Diet) -> &'static str {
    match diet {
        Diet::Grazer => "grazer",
        Diet::SmallPrey => "small",
        Diet::Hunter => "hunter",
        Diet::Scavenger => "scaveng",
        Diet::Omnivore => "omnivor",
    }
}

/// From 600 g, doubling every four steps, as in `core_sim::fauna`.
fn kilos(size: u8) -> f64 {
    0.6 * 2_f64.powf(f64::from(size) / 4.0)
}

fn show(fauna: &Fauna, province: usize, days: usize) {
    let mut country = fauna.country();
    let folk = fauna.living_in(province);
    let Fauna { planet, seed, .. } = fauna;
    println!("planet {planet}, fauna {seed}, province {province}\n");
    let line = |title: &str, cell: &dyn Fn(u32) -> String, grass: String| {
        let cells: String = folk.iter().map(|&s| format!("{:>9}", cell(s))).collect();
        println!("{title:>6}{cells}{grass:>9}");
    };
    let of = |s: u32| &fauna.settlers[s as usize];
    line("", &|s| format!("n{s}"), "grass".into());
    line("", &|s| name(of(s).diet).into(), String::new());
    line(
        "kg",
        &|s| format!("{:.1}", kilos(of(s).size)),
        String::new(),
    );
    let usual = |s| country.norm(s, province).to_string();
    line("norm", &usual, String::new());
    println!();
    for day in 1..=days {
        let index = |s| match country.lives_in(s, province) {
            true => country.index(s, province).to_string(),
            false => "gone".into(),
        };
        line(
            &format!("{day}"),
            &index,
            country.grass(province).to_string(),
        );
        country.dawn(&[]);
    }
}

fn survey(fauna: &Fauna) {
    const DAYS: usize = 100;
    let start = Instant::now();
    let mut country = fauna.country();
    let opening = start.elapsed();
    let homes = fauna.homes();
    let mut lows = vec![u32::MAX; homes.len()];
    let mut highs = vec![0; homes.len()];
    let mut sums = vec![0_u64; homes.len()];
    let mut days: Vec<Vec<u32>> = Vec::new();
    let start = Instant::now();
    for _ in 0..DAYS {
        days.push(homes.iter().map(|h| country.index(h.0, h.1)).collect());
        country.dawn(&[]);
    }
    let dawn = start.elapsed() / DAYS as u32;
    for today in &days {
        for (k, &index) in today.iter().enumerate() {
            lows[k] = lows[k].min(index);
            highs[k] = highs[k].max(index);
            sums[k] += u64::from(index);
        }
    }
    let gone = homes.iter().filter(|h| !country.lives_in(h.0, h.1)).count();
    // Provinces where a species moves by a third between days 1 and 6.
    let mut moving = 0;
    let mut peopled = 0;
    for p in 0..fauna.grounds.len() {
        let here: Vec<usize> = (0..homes.len()).filter(|&k| homes[k].1 == p).collect();
        peopled += usize::from(!here.is_empty());
        moving += usize::from(here.iter().any(|&k| {
            let (one, six) = (days[0][k], days[5][k]);
            one > 0 && one.abs_diff(six) * 3 >= one
        }));
    }
    let middle = |values: &[u32]| {
        let mut sorted = values.to_vec();
        sorted.sort_unstable();
        let at = |pc: usize| sorted[(sorted.len() - 1) * pc / 100];
        format!("{:>4}/{:>4}/{:>4}/{:>4}", at(0), at(10), at(50), at(100))
    };
    let means: Vec<u32> = sums.iter().map(|s| (s / DAYS as u64) as u32).collect();
    for (k, &mean) in means.iter().enumerate() {
        if !(700..=1_400).contains(&mean) {
            let (s, p) = homes[k];
            let one = &fauna.settlers[s as usize];
            let kind = (name(one.diet), one.size, one.flesh);
            println!(
                "    n{s} in {p} {kind:?}: mean {mean}, from {} to {}",
                lows[k], highs[k]
            );
        }
    }
    println!(
        "{:>2}, {:>2}: {} species, {gone:>2}/{} gone, low {}, high {}, mean {}, moving {moving}/{peopled}, \
         opening {opening:.1?}, dawn {dawn:.1?} ({GENERATIONS_PER_DAWN} generations)",
        fauna.planet,
        fauna.seed,
        fauna.settlers.len(),
        homes.len(),
        middle(&lows),
        middle(&highs),
        middle(&means),
    );
}
