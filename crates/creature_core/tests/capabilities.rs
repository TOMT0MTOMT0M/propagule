use creature_core::capabilities::{Capabilities, ClimbMode, Flight, FlightLimit, Gait};
use creature_core::plan::{Plan, Wings};
use creature_core::tissue::{Claws, VeilKind};
use creature_core::{decode, encode, random_creature, random_recipe, Body, Profile};

fn of(plan: Plan) -> Capabilities {
    Capabilities::of(&plan.build().unwrap())
}

#[test]
fn same_recipe_same_result() {
    for seed in 0..300 {
        let recipe = random_creature(seed);
        assert_eq!(recipe, random_creature(seed));
        let again = decode(&encode(&recipe)).unwrap();
        assert_eq!(Capabilities::of(&recipe), Capabilities::of(&again));
        // Corps quelconques : aucun dépassement ni division par zéro.
        Capabilities::of(&random_recipe(seed, Profile::Extreme));
    }
}

/// Empreinte FNV-1a de tous les chiffres : identique sur toutes les machines, elle ne change que
/// si une formule, une constante ou le générateur change.
#[test]
fn fingerprint_is_pinned() {
    let mut hash = 0xcbf2_9ce4_8422_2325u64;
    let mut senses = hash;
    for seed in 0..200 {
        let text = format!("{:?}", Capabilities::of(&random_creature(seed)));
        // Les sens, ajoutés au format 3, ont leur propre empreinte.
        let (body, seen) = text.split_once(", senses: ").unwrap();
        for byte in body.bytes().chain(*b" }") {
            hash = (hash ^ u64::from(byte)).wrapping_mul(0x0100_0000_01b3);
        }
        for byte in seen.bytes() {
            senses = (senses ^ u64::from(byte)).wrapping_mul(0x0100_0000_01b3);
        }
    }
    assert_eq!(hash, 0x1d44_2c34_2e64_5d48, "{hash:#018x}");
    assert_eq!(senses, 0x33dd_cdcf_f08a_728c, "{senses:#018x}");
}

/// Les trois créatures chiffrées de la proposition, à la tolérance près ; le sprint suit la
/// décision 95 (plafond du Froude), pas la proposition.
#[test]
fn reference_creatures_match_the_proposal() {
    let near = |what: &str, value: u64, target: u64, percent: u64| {
        let off = value.abs_diff(target) * 100 / target;
        assert!(off <= percent, "{what}: {value} instead of {target}");
    };
    let (a, b, c) = (
        of(Plan::SMALL_FLYER),
        of(Plan::MEDIUM_DIGGER),
        of(Plan::LARGE_ARMORED),
    );
    for (what, k, mass, walk, cruise, sprint, jump) in [
        ("A", &a, 300, 443, 2_600, 3_000, 550),
        ("B", &b, 25_000, 1_100, 3_600, 7_900, 1_150),
        ("C", &c, 600_000, 1_790, 4_500, 8_000, 700),
    ] {
        near(&format!("{what} mass"), k.mass_g, mass, 10);
        near(&format!("{what} walk"), k.ground.walk_mm_s, walk, 5);
        near(&format!("{what} cruise"), k.ground.cruise_mm_s, cruise, 5);
        near(&format!("{what} sprint"), k.ground.sprint_mm_s, sprint, 5);
        near(&format!("{what} jump"), k.jump.height_mm, jump, 10);
    }
    let f = a.flight;
    assert_eq!((f.mode, f.vertical_takeoff), (Flight::Flap, true));
    near("A min speed", f.min_mm_s, 7_400, 5);
    near("A cruise power", f.cruise_power_mw, 3_800, 10);
    near("A hover power", f.hover_power_mw, 8_000, 10);
    assert_eq!(b.flight.mode, Flight::None);
    assert_eq!(c.flight.limit, FlightLimit::NoWings);
    assert_eq!(b.climb.mode, ClimbMode::Claws);
    assert_eq!(c.climb.mode, ClimbMode::None);
    assert!(b.dig.speed_mm_s[1] > 0 && c.dig.speed_mm_s[0] > 0 && c.dig.speed_mm_s[1] == 0);
    assert_eq!(b.gait(1_000), Gait::Walk);
    assert_eq!(b.gait(2_500), Gait::Trot);
    assert_eq!(b.gait(9_000), Gait::Gallop);
}

#[test]
fn a_200_kg_creature_does_not_flap() {
    let mut checked = 0;
    for length in [2_000, 3_500, 5_000, 7_000, 9_500] {
        for chord in [800, 1_200, 2_000, 3_000] {
            for push in [40, 80, 160, 255] {
                let c = of(Plan {
                    trunk: (2, 640, 170),
                    leg_length: 900,
                    leg_radius: 70,
                    claws: None,
                    wings: Some(Wings {
                        length,
                        radius: 60,
                        chord,
                        push,
                    }),
                    ..Plan::SMALL_FLYER
                });
                if !(180_000..330_000).contains(&c.mass_g) {
                    continue;
                }
                checked += 1;
                // Jamais de vol battu soutenu, même avec 19 m d'envergure ; et avec des ailes de
                // moins de 10 m, pas même des à-coups.
                let best = if length <= 5_000 {
                    Flight::Glide
                } else {
                    Flight::Burst
                };
                assert!(c.flight.mode <= best, "{length} {chord} {push}: {c:?}");
            }
        }
    }
    assert!(checked > 40, "{checked}");
}

#[test]
fn a_small_creature_with_wide_membranes_glides() {
    let base = Plan {
        wings: None,
        leg_pairs: 2,
        splay: 110,
        ..Plan::SMALL_FLYER
    };
    assert_eq!(of(base).flight.mode, Flight::None);
    let glider = of(Plan {
        leg_veil: Some((VeilKind::Membrane, 130)),
        ..base
    });
    assert_eq!(glider.flight.mode, Flight::Glide);
    assert!((1_500..3_500).contains(&glider.flight.glide_ratio_pm));
}

#[test]
fn twice_the_leg_muscle_jumps_higher() {
    let mut weak = Plan::MEDIUM_DIGGER;
    weak.leg_push.bulk = 16;
    let mut strong = weak;
    strong.leg_push.bulk = 32;
    let muscle = |p: Plan| Body::of(&p.build().unwrap()).stance.mass_mg;
    assert!(muscle(strong).abs_diff(2 * muscle(weak)) < 100);
    assert!(of(strong).jump.height_mm > of(weak).jump.height_mm * 5 / 4);
}

#[test]
fn wide_claws_dig_faster() {
    let with_width = |width_mm| {
        of(Plan {
            claws: Some(Claws {
                count: 4,
                length_mm: 35,
                width_mm,
                curve: 10,
            }),
            ..Plan::MEDIUM_DIGGER
        })
    };
    let (narrow, wide) = (with_width(2).dig, with_width(5).dig);
    assert!(wide.speed_mm_s[1] > narrow.speed_mm_s[1]);
    // Le prix : moins de pression, donc un sol dur refusé.
    assert!(narrow.speed_mm_s[2] > 0 && wide.speed_mm_s[2] == 0);
}

#[test]
fn a_loaded_body_tires_sooner() {
    let light = of(Plan::MEDIUM_DIGGER);
    let heavy = of(Plan {
        armor_mm: 10,
        ..Plan::MEDIUM_DIGGER
    });
    assert!(heavy.mass_g > light.mass_g * 6 / 5);
    assert!(heavy.ground.sprint_mm_s < light.ground.sprint_mm_s);
    assert!(heavy.run_ms(8_000).unwrap() < light.run_ms(8_000).unwrap());
    assert_eq!(light.run_ms(light.ground.cruise_mm_s), None);
}

/// Trop lourd pour ses voiles, ou sans voile : pas de vol. Plus léger que ce que ses muscles
/// soutiennent : vol battu sans fin ; plus lourd : le souffle s'épuise.
#[test]
fn wings_carry_and_muscles_sustain() {
    let small = of(Plan::SMALL_FLYER);
    assert!(small.wings.carried_g > small.mass_g && small.wings.flapped_g > small.mass_g);
    assert_eq!(small.wings.flap_ms, None);
    // Corps compris, la finesse est toujours moins bonne que celle de l'aile seule.
    assert!(small.wings.soar_ratio_pm < small.flight.glide_ratio_pm);
    let heavy = of(Plan {
        armor_mm: 60,
        ..Plan::SMALL_FLYER
    });
    assert_eq!(heavy.flight.mode, Flight::None);
    assert!(heavy.wings.carried_g < heavy.mass_g);
    assert_eq!(of(Plan::MEDIUM_DIGGER).wings.area_mm2, 0);
}

/// Pennycuick : une petite aile bat plus vite qu'une grande.
#[test]
fn small_wings_beat_faster() {
    let small = of(Plan::SMALL_FLYER).wings.beat_mhz;
    let large = of(Plan {
        wings: Plan::SMALL_FLYER.wings.map(|w| Wings {
            length: w.length * 2,
            chord: w.chord * 2,
            ..w
        }),
        ..Plan::SMALL_FLYER
    });
    assert!((3_000..15_000).contains(&small), "{small}");
    assert!(large.wings.beat_mhz < small);
}
