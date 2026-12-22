//! Mesure de charge : débit par client et temps de pas du serveur, avec de vraies
//! sockets UDP locales et des robots en temps réel. Sort en erreur si une vue
//! reconstruite diffère du serveur ou si un budget est dépassé.
//!
//! `cargo run --release -p server --example load_bots -- [secondes]`

#[path = "../tests/common/mod.rs"]
mod common;

use std::process::ExitCode;
use std::time::Duration;

use common::{play_then_settle, udp_rig};
use core_sim::WorldConfig;
use transport::udp::LinkConditions;

/// Budgets provisoires : 16 Ko/s par client et un dixième du pas de 33 ms.
const MAX_BYTES_PER_SECOND: u64 = 16_000;
const MAX_P99: Duration = Duration::from_millis(3);

fn main() -> ExitCode {
    let seconds = std::env::args().nth(1).and_then(|a| a.parse().ok());
    let seconds = seconds.unwrap_or(10).max(1);
    let link = LinkConditions {
        latency: Duration::from_millis(150),
        jitter: Duration::from_millis(20),
        loss_per_mille: 20,
        seed: 5,
    };
    let base = WorldConfig::default;
    // Même population sur un monde de 128 m de côté : la zone d'un joueur en
    // couvre l'essentiel, comme si tout le monde était au même endroit.
    let crowded = WorldConfig {
        size_m: 128,
        ..base()
    };
    let runs = [
        ("2 clients", 2, base(), None),
        ("2 clients, 150 ms, 2 % loss", 2, base(), Some(link)),
        ("12 clients", 12, base(), None),
        ("12 clients, 150 ms, 2 % loss", 12, base(), Some(link)),
        ("12 clients, crowded", 12, crowded, Some(link)),
    ];

    let mut ok = true;
    println!("run | visible max | down avg B/s | down worst 1 s | step p50/p99/max us | settle ms");
    for (name, count, world, link) in runs {
        let budgeted = world.size_m == base().size_m;
        let mut rig = udp_rig(count, world, link);
        let settled = play_then_settle(&mut rig, seconds);
        let (average, worst) = rig.downstream();
        let steps = rig.step_summary();
        let [p50, p99, max] = steps.map(|d| d.as_micros());
        println!(
            "{name} | {} | {average} | {worst} | {p50}/{p99}/{max} | {}",
            rig.visible_max,
            settled.map_or("never".into(), |d| d.as_millis().to_string()),
        );
        let in_sync = settled.is_some() && rig.checked > 0 && rig.mismatches == 0;
        let in_budget = !budgeted || (average <= MAX_BYTES_PER_SECOND && steps[1] <= MAX_P99);
        if !in_sync || !in_budget {
            eprintln!("FAILED: {name} (in sync: {in_sync}, in budget: {in_budget})");
            ok = false;
        }
    }
    if ok {
        ExitCode::SUCCESS
    } else {
        ExitCode::FAILURE
    }
}
