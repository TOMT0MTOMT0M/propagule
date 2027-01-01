//! Le contrôle d'anatomie dans le vrai tirage (spec 045, règles 6 à 8). Cet essai remesure tout lui-même, en
//! flottants et par les pattes de l'animation : il ne demande rien au contrôle qu'il garde.

use creature_core::{Body, Layout, SegmentKind, SplitMix64};
use creature_mesh::fauna::{breed_as_read, Front, Quirk, Stature};
use creature_mesh::rig::BodyPlan;
use creature_mesh::samples::{rebuilt, Build};
use creature_mesh::species::{species, Climate, Habitat, Reference, Species};
use creature_mesh::{families, Skeleton};

/// Ce que cette bête ne tient pas.
fn wrongs(s: &Species) -> Vec<String> {
    let read = breed_as_read(s.breed).unwrap();
    let layout = Layout::of(&s.recipe);
    let all = layout.segments();
    let body = Body::of(&s.recipe);
    let plan = BodyPlan::read(&s.recipe, &Skeleton::of(&s.recipe)).unwrap();
    let tip = (0..all.len())
        .filter(|i| all[*i].kind == SegmentKind::Axis)
        .max_by_key(|i| all[*i].end[2]);
    let mut axis: Vec<usize> = std::iter::successors(tip, |i| all[*i].parent).collect();
    axis.reverse();
    let bones = read.bones.0 * if s.quirk == Quirk::Rings { 2 } else { 1 };
    let nose = if s.front == Front::Siphon { 3 } else { 1 };
    assert_eq!(axis.len(), bones + read.bones.1 + nose, "{}", s.breed);
    let (trunk, rest) = axis.split_at(bones);
    let (neck, head) = rest.split_at(read.bones.1);
    let long = |b: &[usize]| b.iter().map(|i| f64::from(all[*i].length)).sum::<f64>();
    let radius = |i: &usize| f64::from(all[*i].radius_start.max(all[*i].radius_end));
    let girth = trunk.iter().map(radius).fold(0.0, f64::max);
    let hind = &plan.legs[0];
    let leg = [hind.upper, hind.lower, hind.metapod.unwrap()];
    let femur = &all[leg[0]];
    let wide = f64::from(femur.radius_start + femur.radius_end) / 2.0;
    let (trunk_long, neck_long, leg_long) = (long(trunk), long(neck), long(&leg));
    let volume = |i: &usize| {
        let (a, z) = (
            f64::from(all[*i].radius_start),
            f64::from(all[*i].radius_end),
        );
        f64::from(all[*i].length) * (a * a + a * z + z * z)
    };
    let part = |b: &[usize]| b.iter().map(volume).sum::<f64>();
    let whole: f64 = (0..all.len()).map(|i| volume(&i)).sum();
    let load = 100.0 * (part(head) + part(neck) / 2.0) / whole * neck_long / trunk_long;
    let kg = s.mass_g as f64 / 1_000.0;
    let reach = leg_long / 10.0 / kg.cbrt();
    let bone = f64::from(s.recipe.segments()[femur.source].tissue.bone) / 255.0;

    let kept = |own: f64, read: i32| own / girth * 1_000.0 / f64::from(read);
    let (by_leg, by_trunk) = (
        kept(leg_long, read.hind.iter().sum()),
        kept(trunk_long, read.trunk),
    );
    let mut wrong = Vec::new();
    let mut keep = |name: &str, own: f64, low: f64, high: f64| {
        // Les entiers du contrôle arrondissent au millième.
        if own < low - 0.005 || own > high + 0.005 {
            wrong.push(format!("{name} {own:.3}"));
        }
    };
    keep("leg", by_leg, 0.75, 1.33);
    keep("trunk", by_trunk, 0.75, 1.33);
    keep("thigh", kept(wide, read.thigh), 0.75, 1.33);
    keep("leg on trunk", by_leg / by_trunk, 0.75, 1.33);
    if s.legs == 4 {
        let fore = plan.legs.last().unwrap();
        let own = f64::from(all[fore.lower].length) / f64::from(all[fore.upper].length);
        let ours = f64::from(read.fore[1]) / f64::from(read.fore[0]);
        keep("forearm", own, 0.55, 1.35);
        keep("forearm on frame", own / ours, 0.75, 1.33);
    }
    let upright = s.posture.is_upright();
    if s.legs == 4 && upright {
        let least = match (s.breed, s.stature) {
            ("tortoise", _) => 0.0,
            ("otter" | "tatou" | "wallower", _) => 5.0,
            (_, Stature::Digger | Stature::Armoured) => 7.0,
            _ => 8.0,
        };
        let giant = kg > 1_000.0 && s.breed != "sloper";
        keep("reach", reach, least, if giant { 13.0 } else { 22.0 });
    }
    keep(
        "bone",
        2.0 * wide * bone / f64::from(femur.length),
        0.07,
        9.0,
    );
    if s.climate.habitat != Habitat::Amphibious {
        keep("neck", neck_long / leg_long, 0.0, 1.5);
    }
    keep("head", load, 0.0, 7.95);
    if s.veils > 0 {
        let (span, area) = (
            body.wing_span_mm as f64 / 1e3,
            body.wing_area_mm2 as f64 / 1e6,
        );
        keep("span", span / (1.12 * kg.powf(0.35)), 0.672, 1.488);
        keep("wing load", kg * 9.81 / area, 0.0, 245.0);
        keep("aspect", span * span / area, 3.0, 15.0);
        keep("flyer", kg, 0.0, 20.0);
    }
    if s.stature == Stature::Digger {
        keep("digger", kg, 0.0, 80.0);
    }
    if s.legs == 2 {
        let most = if s.breed == "strider" { 400.0 } else { 160.0 };
        keep("biped", kg, 0.0, most);
    }
    if !upright {
        keep("sprawl", kg, 0.0, 100.0);
        let under = |i: &usize| {
            let b = &all[*i];
            (b.start[1] - b.radius_start).min(b.end[1] - b.radius_end)
        };
        let floor = (0..all.len()).map(|i| under(&i)).min().unwrap();
        let belly = trunk.iter().map(under).min().unwrap() - floor;
        keep("belly", f64::from(belly) / (2.0 * girth), 0.0, 0.5);
    }
    wrong
}

/// Trois niveaux, treize milieux, un joueur de 6 kg et un de 230 : ce qui naît tient toutes les bornes.
#[test]
fn no_beast_is_born_out_of_its_bounds() {
    let fan = families::fan_wing().unwrap();
    let light = Reference::of(&rebuilt(&fan, &Build::uniform(740)).unwrap());
    let heavy = Reference::of(&families::slab().unwrap());
    let mut bad: Vec<String> = Vec::new();
    for player in [light, heavy] {
        for level in -1..=1 {
            for code in 0..13 {
                let habitat = Habitat::from_code(code).unwrap();
                let mut seen = 0;
                for seed in 0..12 {
                    let climate = Climate::draw(habitat, &mut SplitMix64::new(seed));
                    let Some(s) = species(seed, climate, level, &player) else {
                        continue;
                    };
                    seen += 1;
                    for wrong in wrongs(&s) {
                        bad.push(format!("{} {seed} {level} {habitat:?}: {wrong}", s.breed));
                    }
                }
                assert!(
                    seen >= 6,
                    "{} g, {level}, {habitat:?}: {seen}",
                    player.mass_g
                );
            }
        }
    }
    assert!(bad.is_empty(), "{} faults:\n{}", bad.len(), bad.join("\n"));
}
