use creature_core::cell::{
    codec, decode, encode, planned_cell, presets, random_cell, rim_distance, varied_cell, BodyPlan,
    CellDecodeError, CellError, CellRecipe, CellStats, Organelle, OrganelleKind, MAX_ENCODED_BYTES,
    MAX_RADIUS_STEP, RIM_KNOTS,
};
use creature_core::SplitMix64;

fn all_presets() -> [CellRecipe; 4] {
    [
        presets::player(),
        presets::lopsided_player(),
        presets::small(),
        presets::large(),
    ]
}

#[test]
fn recipes_round_trip() {
    let random = (0..2_000).map(random_cell);
    for recipe in all_presets().into_iter().chain(random) {
        let bytes = encode(&recipe);
        assert!(bytes.len() <= MAX_ENCODED_BYTES);
        assert_eq!(decode(&bytes), Ok(recipe));
    }
}

#[test]
fn a_seed_always_gives_the_same_varied_cells() {
    assert_eq!(random_cell(5), random_cell(5));
    let mut encoded: Vec<_> = (0..200).map(|s| encode(&random_cell(s))).collect();
    encoded.sort();
    encoded.dedup();
    assert_eq!(encoded.len(), 200);
    // Valeur figée : une graine partagée doit donner la même espèce partout.
    let sum = encoded
        .iter()
        .flatten()
        .fold(0u64, |h, b| h.wrapping_mul(31).wrapping_add(u64::from(*b)));
    assert_eq!(sum, GOLDEN, "got {sum:#018x}");
}

const GOLDEN: u64 = 0x2965_4FA9_DD78_346D;

#[test]
fn every_role_exists_and_organelles_stay_inside() {
    for recipe in all_presets().into_iter().chain((0..500).map(random_cell)) {
        for o in recipe.organelles() {
            let (x, y) = recipe.position(o);
            assert!(x * x + y * y <= 4096 * 4096);
        }
    }
    let kinds: Vec<_> = presets::player()
        .organelles()
        .iter()
        .map(|o| o.kind)
        .collect();
    for kind in [
        OrganelleKind::Beater,
        OrganelleKind::Retort,
        OrganelleKind::Garner,
        OrganelleKind::Ember,
    ] {
        assert!(kinds.contains(&kind));
    }
}

#[test]
fn invalid_recipes_are_refused() {
    let good = presets::player();
    let organelles = good.organelles().to_vec();
    let with = |change: &dyn Fn(&mut [u8; RIM_KNOTS], &mut Vec<Organelle>)| {
        let (mut rim, mut list) = (*good.rim(), organelles.clone());
        change(&mut rim, &mut list);
        CellRecipe::new(rim, list)
    };
    assert_eq!(
        with(&|rim, _| rim.iter_mut().for_each(|r| *r = 200)),
        Err(CellError::NotNormalized)
    );
    assert_eq!(
        with(&|rim, _| rim[16] = 10),
        Err(CellError::RimTooSteep { knot: 15 })
    );
    assert_eq!(
        with(&|_, list| list.retain(|o| o.kind != OrganelleKind::Beater)),
        Err(CellError::MissingOrganelle(OrganelleKind::Beater))
    );
    assert_eq!(
        with(&|_, list| list.push(*list.last().unwrap())),
        Err(CellError::SeveralEmbers)
    );
    assert_eq!(
        with(&|_, list| list.push(list[0])),
        Err(CellError::Overlap {
            first: 0,
            second: 1
        })
    );
    // Battant décollé de la membrane, puis battant tourné vers l'intérieur.
    assert_eq!(
        with(&|_, list| list[0].depth = 200),
        Err(CellError::BadPlacement { organelle: 0 })
    );
    assert!(matches!(
        with(&|_, list| list[0].angle = list[0].angle.wrapping_add(128)),
        Err(CellError::BadPlacement { .. })
    ));
    assert_eq!(
        with(&|_, list| list[0].size = 255),
        Err(CellError::SizeOutOfRange { organelle: 0 })
    );
    assert_eq!(
        with(&|_, list| *list = vec![list[0]; 17]),
        Err(CellError::TooManyOrganelles { count: 17 })
    );
}

#[test]
fn only_the_canonical_bytes_are_accepted() {
    let recipe = presets::player();
    let bytes = encode(&recipe);
    let mut swapped = bytes.clone();
    let at = 6 + RIM_KNOTS;
    swapped[at..at + 10].rotate_left(5);
    assert_eq!(decode(&swapped), Err(CellDecodeError::NotCanonical));

    let mut reversed = recipe.organelles().to_vec();
    reversed.reverse();
    assert_eq!(CellRecipe::new(*recipe.rim(), reversed), Ok(recipe));

    let mut wrong = bytes.clone();
    wrong[4] = 9;
    assert_eq!(decode(&wrong), Err(CellDecodeError::UnsupportedVersion(9)));
    let mut wrong = bytes.clone();
    wrong[0] = b'X';
    assert_eq!(decode(&wrong), Err(CellDecodeError::BadMagic));
    assert_eq!(
        decode(&[0; MAX_ENCODED_BYTES + 1]),
        Err(CellDecodeError::TooLarge {
            len: MAX_ENCODED_BYTES + 1
        })
    );
    for len in 0..bytes.len() {
        assert!(decode(&bytes[..len]).is_err());
    }
}

/// Bruit pur, bruit derrière un en-tête valide, puis recettes valides abîmées. Tout ce qui est
/// accepté doit se réécrire à l'identique et donner des statistiques exploitables.
#[test]
fn hostile_bytes_never_panic() {
    let mut rng = SplitMix64::new(77);
    let mut accepted = 0;
    for round in 0..200_000 {
        let mut bytes = match round % 4 {
            0 => (0..rng.range(0, 160))
                .map(|_| rng.next_u64() as u8)
                .collect::<Vec<u8>>(),
            1 => {
                let count = rng.range(0, 17) as u8;
                let len = RIM_KNOTS + 5 * usize::from(count);
                let mut bytes = codec::MAGIC.to_vec();
                bytes.extend([codec::FORMAT_VERSION, count]);
                bytes.push(255);
                // Membrane plausible : le bruit atteint la validation des organites.
                bytes.extend((1..len).map(|i| {
                    if i < RIM_KNOTS {
                        255 - rng.range(0, MAX_RADIUS_STEP.into()) as u8
                    } else {
                        rng.next_u64() as u8
                    }
                }));
                bytes
            }
            _ => encode(&random_cell(round / 50)),
        };
        if round % 4 >= 2 {
            for _ in 0..rng.range(1, 3) {
                let at = rng.range(0, bytes.len() as i32 - 1) as usize;
                bytes[at] = rng.next_u64() as u8;
            }
        }
        if let Ok(recipe) = decode(&bytes) {
            accepted += 1;
            assert_eq!(encode(&recipe), bytes);
            let stats = CellStats::of(&recipe);
            assert!(stats.mass > 0 && stats.inertia > 0);
            assert!(stats.drag_forward > 0 && stats.drag_side > 0 && stats.drag_turn > 0);
        }
    }
    assert!(
        accepted > 1_000,
        "only {accepted} mutated recipes were valid"
    );
}

#[test]
fn the_shape_drives_the_stats() {
    let near = |value: i32, expected: f64| {
        let value = f64::from(value) / 4096.0;
        assert!((value - expected).abs() < 0.02, "{value} vs {expected}");
    };
    let mut organelles = presets::small().organelles().to_vec();
    let disc = CellRecipe::new([255; RIM_KNOTS], organelles.clone()).unwrap();
    let disc = CellStats::of(&disc);
    near(disc.area, std::f64::consts::PI);
    near(disc.perimeter, std::f64::consts::TAU);
    near(disc.drag_forward, 1.0);
    near(disc.drag_side, 1.0);
    near(disc.drag_turn, 1.0);

    // Le corps effilé du joueur fend mieux le milieu qu'il ne glisse de côté.
    let player = CellStats::of(&presets::player());
    assert!(player.drag_forward * 10 < player.drag_side * 9);

    // Deux battants en miroir s'annulent exactement ; un seul, non.
    assert_eq!(player.beaters.iter().map(|b| b.torque).sum::<i32>(), 0);
    let lopsided = CellStats::of(&presets::lopsided_player());
    assert_ne!(lopsided.beaters.iter().map(|b| b.torque).sum::<i32>(), 0);

    // Grossir un organite alourdit la cellule.
    organelles.iter_mut().for_each(|o| o.size += 4);
    let heavier = CellRecipe::new([255; RIM_KNOTS], organelles).unwrap();
    assert!(CellStats::of(&heavier).mass > disc.mass);
}

#[test]
fn the_membrane_has_no_corner() {
    // Tangente : l'angle entre deux cordes voisines reste petit, y compris au raccord.
    for recipe in all_presets() {
        let points: Vec<_> = (0..512u32)
            .map(|i| recipe.rim_point((i * 128) as u16))
            .map(|(x, y)| (f64::from(x), f64::from(y)))
            .collect();
        for i in (0..512).step_by(4) {
            let at = |k: usize| points[(i + k) % 512];
            let chord = |a: (f64, f64), b: (f64, f64)| (b.1 - a.1).atan2(b.0 - a.0);
            let bend = chord(at(4), at(8)) - chord(at(0), at(4));
            let bend =
                (bend + 3.0 * std::f64::consts::PI) % std::f64::consts::TAU - std::f64::consts::PI;
            assert!(bend.abs() < 0.25, "{bend} at {i}");
        }
    }
}

/// Chaque plan de corps se reconnaît : deux cellules du même plan se ressemblent plus que deux
/// cellules de plans différents, en moyenne et pour chaque paire de plans.
#[test]
fn body_plans_are_told_apart() {
    let cells = BodyPlan::ALL
        .map(|plan| -> Vec<_> { (0..60).map(|seed| planned_cell(plan, seed)).collect() });
    // Tête ou queue devant : seul le contour compte.
    let apart = |a: &CellRecipe, b: &CellRecipe| {
        let half = |r: &CellRecipe| (0..=RIM_KNOTS / 2).map(|i| i32::from(r.rim()[i])).collect();
        let (a, b): (Vec<i32>, Vec<i32>) = (half(a), half(b));
        let ahead: i32 = a.iter().zip(&b).map(|(a, b)| (a - b).abs()).sum();
        let behind: i32 = a
            .iter()
            .zip(b.iter().rev())
            .map(|(a, b)| (a - b).abs())
            .sum();
        ahead.min(behind)
    };
    let mean = |a: &[CellRecipe], b: &[CellRecipe]| -> i32 {
        a.iter()
            .zip(b.iter().skip(1))
            .map(|(a, b)| apart(a, b))
            .sum::<i32>()
            / 59
    };
    for (i, own) in cells.iter().enumerate() {
        for recipe in own {
            assert_eq!(decode(&encode(recipe)).as_ref(), Ok(recipe));
        }
        for (j, other) in cells.iter().enumerate().filter(|(j, _)| *j != i) {
            let (within, between) = (mean(own, own), mean(own, other));
            assert!(within * 5 < between * 4, "{i} and {j}: {within}, {between}");
        }
    }
}

/// Le générateur de la mare va plus loin que `random_cell`, dans les deux sens.
#[test]
fn varied_cells_are_symmetric_and_wider_ranging() {
    let slimness = |recipe: &CellRecipe| u32::from(recipe.rim()[RIM_KNOTS / 4]);
    let spread = |cells: &[CellRecipe]| {
        let widths = || cells.iter().map(slimness);
        widths().max().unwrap() - widths().min().unwrap()
    };
    let varied: Vec<_> = (0..500).map(varied_cell).collect();
    let plain: Vec<_> = (0..500).map(random_cell).collect();
    assert!(spread(&varied) > spread(&plain) * 5 / 4);
    let mean = |cells: &[CellRecipe]| -> u32 {
        cells
            .windows(2)
            .map(|w| rim_distance(&w[0], &w[1]))
            .sum::<u32>()
            / 499
    };
    println!(
        "mean rim distance: {} against {}",
        mean(&varied),
        mean(&plain)
    );
    assert!(mean(&varied) > mean(&plain) * 5 / 4);
    for recipe in &varied {
        let rim = recipe.rim();
        assert!((1..RIM_KNOTS).all(|i| rim[i] == rim[RIM_KNOTS - i]));
        assert_eq!(decode(&encode(recipe)).as_ref(), Ok(recipe));
        assert_eq!(rim_distance(recipe, recipe), 0);
    }
    assert_eq!(varied[7], varied_cell(7));
}
