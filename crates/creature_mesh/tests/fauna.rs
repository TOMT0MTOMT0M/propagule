use creature_core::{encode, Capabilities, SplitMix64};
use creature_mesh::fauna::{
    hide, hunter_body, hunter_drawn, species_body, species_drawn, HunterKind, SpeciesTraits,
    MOST_SIZE, TRIES,
};
use creature_mesh::{build, Quality};

/// Bornes de pointe en mm/s, serrées comme une règle de jeu les donnerait.
const SPRINTS: [(u64, u64); 3] = [(10_000, 13_000), (6_000, 8_500), (8_000, 11_000)];
const SEEDS: u64 = 500;

fn traits(seed: u64) -> SpeciesTraits {
    let mut rng = SplitMix64::new(seed);
    let mut gene = |hi: i32| rng.range(0, hi) as u8;
    SpeciesTraits {
        size: gene(40),
        speed: gene(63),
        defence: gene(63),
        tempo: gene(31),
        flesh: gene(64),
        light: gene(100),
    }
}

fn print(bodies: impl Fn(u64) -> Vec<Vec<u8>>) -> u64 {
    let bytes = (0..12).flat_map(|seed| bodies(seed).concat());
    bytes.fold(0xcbf2_9ce4_8422_2325, |hash, byte| {
        (hash ^ u64::from(byte)).wrapping_mul(0x0100_0000_01b3)
    })
}

/// Empreintes des chasseurs et des robes, puis des espèces de l'ancienne grammaire : elles ne bougent
/// que si l'on change la grammaire exprès. La seconde a changé le 26/12 : ni cou ni colonne à trois
/// paires de pattes, cuisses plus fines à cinq.
#[test]
fn same_seed_same_bytes() {
    let hunters = |seed| {
        let drawn = HunterKind::ALL.into_iter().zip(SPRINTS);
        let mut bodies: Vec<_> = drawn
            .map(|(kind, (min, max))| encode(&hunter_body(kind, seed, min, max)))
            .collect();
        bodies.push(format!("{:?}", hide(seed)).into_bytes());
        bodies
    };
    let hash = print(hunters);
    assert_eq!(hash, print(hunters));
    assert_eq!(hash, 0x4510_0a05_84ea_3767, "{hash:#018x}");
    let hash = print(|seed| vec![encode(&species_body(&traits(seed), seed))]);
    assert_eq!(hash, 0xf822_3ac0_7bc7_1e54, "{hash:#018x}");
}

#[test]
fn drawn_hunters_keep_their_kind_and_their_pace() {
    for (kind, (min, max)) in HunterKind::ALL.into_iter().zip(SPRINTS) {
        let mut safe = 0;
        let mut last = None;
        for seed in 0..SEEDS {
            let (body, tries) = hunter_drawn(kind, seed, min, max);
            let c = Capabilities::of(&body);
            let told = format!("{kind:?} {seed}: {:?}", c.ground);
            assert!((min..=max).contains(&c.ground.sprint_mm_s), "{told}");
            assert!(!c.ground.fragile && kind.suits(&body), "{told}");
            assert_ne!(last.as_ref(), Some(&body), "{told}");
            safe += u32::from(tries == TRIES);
            last = Some(body);
        }
        assert!(safe <= 5, "{kind:?}: {safe} safe plans");
    }
}

#[test]
fn drawn_species_are_viable_and_differ() {
    let mut safe = 0;
    let mut last = None;
    for seed in 0..SEEDS {
        let traits = traits(seed);
        let (body, tries) = species_drawn(&traits, seed);
        let c = Capabilities::of(&body);
        let told = format!("{seed}: {traits:?} {:?} {:?}", c.ground, c.swim);
        assert!(!c.ground.fragile, "{told}");
        assert!(
            c.ground.sprint_mm_s >= 500 || c.swim.surface_mm_s >= 400,
            "{told}"
        );
        assert!(
            c.mass_g.abs_diff(traits.mass_g()) * 5 <= traits.mass_g(),
            "{told}"
        );
        // Mêmes traits, graine voisine : un autre corps.
        assert_ne!(body, species_body(&traits, seed + 1), "{told}");
        assert_ne!(last.as_ref(), Some(&body), "{told}");
        safe += u32::from(tries == TRIES);
        if seed < 24 {
            assert!(build(&body, Quality::Preview).is_ok(), "{told}");
        }
        last = Some(body);
    }
    assert!(safe <= 5, "{safe} safe plans");
}

/// Des bornes hors de portée, d'un côté ou de l'autre, donnent un corps tiré, pas le chasseur fixe.
#[test]
fn unreachable_bounds_still_draw_a_body() {
    for kind in HunterKind::ALL {
        let (low, high) = kind.pace();
        for (min, max) in [(90_000, 91_000), (0, 1_000), (low - 500, low), (0, 90_000)] {
            let mut safe = 0;
            let mut last = None;
            for seed in 0..60 {
                let (body, tries) = hunter_drawn(kind, seed, min, max);
                let c = Capabilities::of(&body);
                let told = format!("{kind:?} {seed} {min}..{max}: {:?}", c.ground);
                assert!((low..=high).contains(&c.ground.sprint_mm_s), "{told}");
                assert!(!c.ground.fragile && kind.suits(&body), "{told}");
                assert_ne!(last.as_ref(), Some(&body), "{told}");
                safe += u32::from(tries == TRIES);
                last = Some(body);
            }
            // De rares graines retombent sur le chasseur fixe, jamais une série.
            assert!(safe <= 3, "{kind:?} {min}..{max}: {safe} safe plans");
        }
    }
}

/// La Coureuse ne dépasse jamais la part de la pointe du joueur que la règle lui accorde (85 à
/// 108 %, `core_sim::shore::cast`), du corps hérité le plus lent, cuirassé, au plus rapide.
#[test]
fn the_runner_never_outruns_its_leash() {
    for player in [5_500, 6_500, 9_500] {
        let (min, max) = (player * 85 / 100, player * 108 / 100);
        for seed in 0..100 {
            let (body, tries) = hunter_drawn(HunterKind::Runner, seed, min, max);
            let sprint = Capabilities::of(&body).ground.sprint_mm_s;
            assert!(
                sprint <= max,
                "{player} {seed}: {sprint} > {max}, {tries} tries"
            );
        }
    }
}

/// Sous 1 000, l'allongement du motif est perdu côté Godot.
#[test]
fn hides_never_squash_their_pattern() {
    assert!((0..5_000).all(|seed| hide(seed).axis_pm >= 1_000));
}

/// Le rouge-orangé (au-delà de 330°, en deçà de 40°) est réservé à la marque des chasseurs.
#[test]
fn hides_stay_out_of_the_hunters_red() {
    let hue = |[r, g, b]: [u8; 3]| {
        let [r, g, b] = [r, g, b].map(i32::from);
        let (hi, lo) = (r.max(g).max(b), r.min(g).min(b));
        let span = (hi - lo).max(1);
        let turn = if hi == r {
            60 * (g - b) / span
        } else if hi == g {
            120 + 60 * (b - r) / span
        } else {
            240 + 60 * (r - g) / span
        };
        turn.rem_euclid(360)
    };
    for seed in 0..20_000 {
        let h = hide(seed);
        for color in [h.base, h.accent] {
            let told = format!("{seed}: {color:?} {}", hue(color));
            assert!((40..=330).contains(&hue(color)), "{told}");
        }
    }
}

/// Jusqu'à deux tonnes et demie : le corps se construit, porte son poids, et aucune mesure ne bute
/// sur la fin de son entier.
#[test]
fn the_heaviest_species_stand() {
    let sized = |size| SpeciesTraits { size, ..traits(1) }.mass_g();
    assert_eq!((sized(0), sized(40)), (600, 614_400));
    assert_eq!((sized(MOST_SIZE), sized(255)), (2_457_600, 2_457_600));
    let mut safe = 0;
    for seed in 0..80 {
        let traits = SpeciesTraits {
            size: if seed % 2 == 0 {
                MOST_SIZE
            } else {
                41 + (seed % 8) as u8
            },
            ..traits(seed)
        };
        let (body, tries) = species_drawn(&traits, seed);
        let c = Capabilities::of(&body);
        let told = format!("{seed}: {} g, {:?}", c.mass_g, c.ground);
        assert!(
            c.mass_g.abs_diff(traits.mass_g()) * 5 <= traits.mass_g(),
            "{told}"
        );
        assert!(!c.ground.fragile, "{told}");
        assert!(
            c.ground.sprint_mm_s >= 500 || c.swim.surface_mm_s >= 400,
            "{told}"
        );
        for s in body.segments() {
            let most = s.length.max(s.radius_start).max(s.radius_end);
            assert!(most < 4_000 && s.tissue.armor_mm < 255, "{told}");
            let claws = s.tissue.claws.map_or(0, |c| c.length_mm.max(c.width_mm));
            assert!(claws < 255, "{told}");
        }
        if seed < 6 {
            assert!(build(&body, Quality::Preview).is_ok(), "{told}");
        }
        safe += u32::from(tries == TRIES);
    }
    assert!(safe <= 8, "{safe} safe plans");
}
