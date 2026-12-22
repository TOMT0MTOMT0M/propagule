//! Tableau de ce que savent faire les trois créatures de référence et neuf tirées d'une graine.
//! `cargo run -p creature_core --example capabilities [première graine]`

use creature_core::capabilities::{Capabilities, ClimbMode};
use creature_core::plan::Plan;
use creature_core::{random_creature, Body};

fn main() {
    let first: u64 = std::env::args()
        .nth(1)
        .and_then(|a| a.parse().ok())
        .unwrap_or(1);
    let reference = [
        ("A petite ailée", Plan::SMALL_FLYER),
        ("B moyenne griffue", Plan::MEDIUM_DIGGER),
        ("C grande cuirassée", Plan::LARGE_ARMORED),
    ];
    let mut creatures: Vec<_> = reference
        .map(|(name, plan)| (name.to_owned(), plan.build().expect("valid plan")))
        .into();
    creatures.extend((first..first + 9).map(|s| (format!("graine {s}"), random_creature(s))));

    println!(
        "{:<19}{:>9} {:>2} {:>5} | {:>5} {:>5} {:>5} {:>5} | {:>5} {:>5} | {:<6}{:>5} {:>5} {:>5} | {:<16}{:>5} {:>5} {:<8}| {:>6} {:>5} {:>5} | {:<5}{:>5}",
        "créature", "kg", "p.", "L m", "march", "crois", "sprin", "s", "saut", "long", "vol", "Q",
        "vmin", "fin.", "nage", "surf", "fond", "", "MPa", "meubl", "terre", "grimp", "m/s"
    );
    let k = |v: u64| v as f64 / 1_000.0;
    for (name, recipe) in &creatures {
        let c = Capabilities::of(recipe);
        let (g, f, s) = (&c.ground, &c.flight, &c.swim);
        let sprint = g
            .sprint_ms
            .map_or("-".into(), |ms| (ms / 1_000).to_string());
        let climb = match c.climb.mode {
            ClimbMode::None => "non",
            ClimbMode::Claws => "griff",
            ClimbMode::Pads => "pelot",
        };
        println!(
            "{name:<19}{:>9.3} {:>2} {:>5.2} | {:>5.1} {:>5.1} {:>5.1} {sprint:>5} | {:>5.2} {:>5.1} | {:<6}{:>5.0} {:>5.1} {:>5.1} | {:<16}{:>5.2} {:>5.2} {:<8}| {:>6.2} {:>5.2} {:>5.2} | {climb:<5}{:>5.2}",
            k(c.mass_g), g.legs, k(g.leg_length_mm), k(g.walk_mm_s), k(g.cruise_mm_s),
            k(g.sprint_mm_s), k(c.jump.height_mm), k(c.jump.running_length_mm),
            format!("{:?}", f.mode), k(f.wing_loading_mn_m2), k(f.min_mm_s), k(f.glide_ratio_pm),
            format!("{:?}", s.mode), k(s.surface_mm_s), k(s.dive_mm_s),
            format!("{:?}", s.buoyancy), k(c.dig.pressure_kpa), k(c.dig.speed_mm_s[0]),
            k(c.dig.speed_mm_s[1]), k(c.climb.speed_mm_s)
        );
    }

    println!("\nDétail des trois références :");
    for (name, recipe) in &creatures[..3] {
        let b = Body::of(recipe);
        let c = Capabilities::from_body(&b);
        let f = &c.flight;
        println!(
            "{name}: muscle {} pm (appui {}, vol {}), densité {}, os {} kPa, prise {} pm\n  trot dès {:.1}, galop dès {:?} mm/s ; vol W : croisière {:.1}, stationnaire {:.1}, soutenu {:.1}, pointe {:.1}, sur place {}\n  {:?}",
            b.share_pm(&b.muscle), b.share_pm(&b.stance), b.share_pm(&b.flight), b.density_pm,
            b.bone_stress_kpa, c.climb.grip_pm, k(c.ground.run_from_mm_s), c.ground.gallop_from_mm_s,
            k(f.cruise_power_mw), k(f.hover_power_mw), k(f.sustained_power_mw), k(f.peak_power_mw),
            f.vertical_takeoff, c.costs
        );
    }
}
