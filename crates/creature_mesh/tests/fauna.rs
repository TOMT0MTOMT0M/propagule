use creature_core::{encode, Capabilities, SplitMix64};
use creature_mesh::fauna::{
    hide, hunter_body, hunter_drawn, species_body, species_drawn, HunterKind, SpeciesTraits, TRIES,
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

/// Empreinte d'une faune entière : elle ne bouge que si l'on change la grammaire exprès.
#[test]
fn same_seed_same_bytes() {
    let print = || {
        let mut hash = 0xcbf2_9ce4_8422_2325u64;
        for seed in 0..12 {
            let hunters = HunterKind::ALL.into_iter().zip(SPRINTS);
            let mut bodies: Vec<_> = hunters
                .map(|(kind, (min, max))| encode(&hunter_body(kind, seed, min, max)))
                .collect();
            bodies.push(encode(&species_body(&traits(seed), seed)));
            bodies.push(format!("{:?}", hide(seed)).into_bytes());
            for byte in bodies.concat() {
                hash = (hash ^ u64::from(byte)).wrapping_mul(0x0100_0000_01b3);
            }
        }
        hash
    };
    let hash = print();
    assert_eq!(hash, print());
    assert_eq!(hash, 0xa002_ddbb_addd_fb0b, "{hash:#018x}");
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

/// Des bornes impossibles rendent quand même un chasseur du genre, au plus près.
#[test]
fn impossible_bounds_fall_back() {
    for kind in HunterKind::ALL {
        let (body, tries) = hunter_drawn(kind, 1, 90_000, 91_000);
        assert_eq!(tries, TRIES);
        assert!(!Capabilities::of(&body).ground.fragile);
    }
}
