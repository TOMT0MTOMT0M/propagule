use creature_core::codec::{FORMAT_VERSION, MAX_ENCODED_BYTES};
use creature_core::head::{most_eye_mm, normal_eye_mm};
use creature_core::recipe::{MAX_BONES, MAX_SEGMENTS};
use creature_core::{
    decode, encode, random_recipe, Capabilities, DecodeError, Diet, Direction, HeadGene, HeadType,
    Layout, Part, PartKind, Place, Profile, Recipe, RecipeError, Segment, SegmentKind, Side,
    SplitMix64, Stats, Tissue,
};

fn segment(parent: Option<u8>, kind: SegmentKind, direction: [i32; 3]) -> Segment {
    Segment {
        parent,
        kind,
        mirrored: false,
        attach: if parent.is_some() { 255 } else { 0 },
        direction: Direction::from_vector(direction).unwrap(),
        length: 400,
        radius_start: 100,
        radius_end: 80,
        tissue: Tissue::default_for(kind),
    }
}

/// La même recette écrite au format 1 : on retire la chair (25 derniers octets de chaque segment).
fn to_v1(bytes: &[u8]) -> Vec<u8> {
    let mut out = bytes[..6].to_vec();
    out[4] = 1;
    for segment in bytes[6..].as_chunks::<37>().0 {
        out.extend(&segment[..12]);
    }
    out
}

/// Tronc horizontal et deux paires de pattes droites.
fn quadruped() -> Vec<Segment> {
    let leg = |attach| Segment {
        mirrored: true,
        attach,
        length: 600,
        radius_start: 50,
        radius_end: 40,
        ..segment(Some(0), SegmentKind::Limb, [30, -127, 0])
    };
    vec![
        segment(None, SegmentKind::Axis, [0, 0, 1]),
        leg(20),
        leg(235),
    ]
}

fn corpus() -> impl Iterator<Item = Recipe> {
    (0..200).map(|seed| {
        let profile = if seed % 2 == 0 {
            Profile::Plausible
        } else {
            Profile::Extreme
        };
        random_recipe(seed, profile)
    })
}

#[test]
fn round_trip_is_exact() {
    for recipe in corpus() {
        let bytes = encode(&recipe);
        assert!(bytes.len() <= MAX_ENCODED_BYTES);
        assert_eq!(decode(&bytes), Ok(recipe));
    }
}

#[test]
fn encoding_does_not_depend_on_segment_order() {
    let mut rng = SplitMix64::new(7);
    for recipe in corpus() {
        let source = recipe.segments();
        let mut order: Vec<usize> = (0..source.len()).collect();
        for i in (1..order.len()).rev() {
            order.swap(i, rng.range(0, i as i32) as usize);
        }
        let position = |old: u8| order.iter().position(|o| *o == usize::from(old)).unwrap() as u8;
        let shuffled = order
            .iter()
            .map(|old| Segment {
                parent: source[*old].parent.map(position),
                ..source[*old]
            })
            .collect();
        assert_eq!(encode(&Recipe::new(shuffled).unwrap()), encode(&recipe));
    }
}

#[test]
fn non_canonical_bytes_are_refused() {
    let bytes = to_v1(&encode(&Recipe::new(quadruped()).unwrap()));
    let mut swapped = bytes.clone();
    swapped[18..30].copy_from_slice(&bytes[30..42]);
    swapped[30..42].copy_from_slice(&bytes[18..30]);
    assert_eq!(decode(&swapped), Err(DecodeError::NotCanonical));
}

#[test]
fn golden_bytes_do_not_change() {
    // Si ce test casse, le format a changé : il faut une nouvelle version et une migration.
    let recipe = Recipe::new(vec![segment(None, SegmentKind::Axis, [0, 1, 2])]).unwrap();
    let v1 = [
        b'P', b'P', b'G', b'L', 1, 1, 255, 0, 0, 0, 64, 127, 0x90, 1, 100, 0, 80, 0,
    ];
    let tissue = [
        64, 0, 30, 20, 0, 15, 51, 128, 64, 15, 51, 128, 64, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    ];
    let mut v2 = v1.to_vec();
    v2[4] = 2;
    v2.extend(tissue);
    let mut v3 = v2.clone();
    v3[4] = 3;
    v3.extend([0, 0]);
    assert_eq!(encode(&recipe), v3);
    assert_eq!(decode(&v2), Ok(recipe.clone()));
    assert_eq!(decode(&v1), Ok(recipe));
}

#[test]
fn format_1_is_still_read_with_default_tissue() {
    for recipe in corpus() {
        assert_eq!(decode(&to_v1(&encode(&recipe))), Ok(recipe));
    }
}

fn part(kind: PartKind, segment: u8, (attach, angle): (u8, u8), size: u16) -> Part {
    Part {
        kind,
        place: Place {
            segment,
            attach,
            angle,
        },
        size,
        mirrored: kind == PartKind::Eye,
    }
}

#[test]
fn parts_are_canonical_and_checked() {
    // Deux branches jumelles : seules les pièces les départagent.
    let twin = |parent| segment(Some(parent), SegmentKind::Axis, [0, 1, 2]);
    let tree = vec![
        segment(None, SegmentKind::Axis, [0, 0, 1]),
        twin(0),
        twin(0),
    ];
    let on = |i: u8| {
        vec![
            part(PartKind::Mouth, i, (255, 128), 90),
            part(PartKind::Eye, i, (100, 48), 30),
            part(PartKind::Eye, 0, (20, 60), 12),
        ]
    };
    let make = |parts| Recipe::with_parts(tree.clone(), parts, Some(Diet::Grazer));
    let recipe = make(on(1)).unwrap();
    let mut shuffled = on(2);
    shuffled.reverse();
    assert_eq!(encode(&recipe), encode(&make(shuffled).unwrap()));
    let bytes = encode(&recipe);
    assert_eq!(decode(&bytes).as_ref(), Ok(&recipe));
    let mut unknown = bytes.clone();
    unknown[6 + 3 * 37] = 9;
    assert_eq!(decode(&unknown), Err(DecodeError::UnknownTrailer));
    assert!(matches!(
        decode(&bytes[..bytes.len() - 1]),
        Err(DecodeError::LengthMismatch { .. })
    ));

    let bad = Err(RecipeError::BadPart { part: 0 });
    for wrong in [
        part(PartKind::Mouth, 9, (255, 128), 90),
        part(PartKind::Mouth, 1, (255, 50), 90),
        part(PartKind::Eye, 1, (100, 200), 30),
        part(PartKind::Eye, 1, (100, 48), 0),
    ] {
        assert_eq!(make(vec![wrong]), bad);
    }
    // Chaque octet abîmé : refus typé, ou recette saine, jamais de plantage.
    for at in 6..bytes.len() {
        for value in [0, 1, 2, 3, 127, 128, 200, 255] {
            let mut hostile = bytes.clone();
            hostile[at] = value;
            if let Ok(recipe) = decode(&hostile) {
                assert_eq!(encode(&recipe), hostile);
                Capabilities::of(&recipe);
            }
        }
    }

    let mouth = on(1)[0];
    assert_eq!(make(vec![mouth, mouth]), Err(RecipeError::SeveralMouths));
}

/// Format 4 : la tête écrite revient à l'identique, avec ses pièces et son régime ; sans elle, les octets restent ceux
/// du format 3. Coupée n'importe où, elle est refusée.
#[test]
fn a_written_head_takes_the_newer_format() {
    let kinds = HeadType::ALL.iter().cycle();
    for (i, (bare, kind)) in corpus().zip(kinds).enumerate() {
        let mut parts = vec![
            part(PartKind::Mouth, 0, (200, 128), 30 + i as u16),
            part(PartKind::Eye, 0, (i as u8, 1 + i as u8 % 120), 2),
            part(PartKind::Ear, 0, (90, 0), 12),
        ];
        parts.truncate(i % 4);
        let diet = [None, Some(Diet::Grazer), Some(Diet::Omnivore)][i % 3];
        let recipe = Recipe::with_parts(bare.segments().to_vec(), parts, diet).unwrap();
        let plain = encode(&recipe);
        assert_eq!(plain[4], 3);
        let gene = HeadGene {
            kind: *kind,
            nuance: i as u8,
        };
        let crowned = recipe.clone().with_head(Some(gene));
        let bytes = encode(&crowned);
        assert!(bytes[4] == FORMAT_VERSION && bytes.len() <= MAX_ENCODED_BYTES);
        assert_eq!(decode(&bytes), Ok(crowned.clone()));
        for end in 0..bytes.len() {
            assert!(decode(&bytes[..end]).is_err(), "cut at {end}");
        }
        assert_ne!(crowned, recipe);
        // Le corps, ses pièces et son régime ne savent rien de la tête.
        let again = crowned.remade(recipe.segments().to_vec(), recipe.parts().to_vec());
        assert_eq!(again, Ok(crowned.clone()));
        assert_eq!(crowned.with_head(None), recipe);
    }
}

#[test]
fn a_format_4_has_one_writing_and_no_unknown() {
    let parts = vec![part(PartKind::Eye, 0, (100, 48), 30)];
    let recipe = Recipe::with_parts(quadruped(), parts, Some(Diet::Grazer)).unwrap();
    let gene = HeadGene {
        kind: HeadType::Fox,
        nuance: 7,
    };
    let recipe = recipe.with_head(Some(gene));
    let good = encode(&recipe);
    assert_eq!(decode(&good), Ok(recipe));
    // Régime, type, nuance, nombre de pièces, puis une pièce de douze octets.
    let trailer = 6 + 3 * 37;
    assert_eq!(good.len(), trailer + 4 + 12);
    assert_eq!(good[trailer..trailer + 4], [1, 16, 7, 1]);
    let patched = |changes: &[(usize, u8)]| {
        let mut b = good.clone();
        for (at, value) in changes {
            b[trailer + at] = *value;
        }
        decode(&b)
    };
    assert_eq!(patched(&[(1, 18)]), Err(DecodeError::UnknownTrailer));
    // Sans type : une nuance pour rien, puis un format plus grand qu'il ne faut.
    assert_eq!(patched(&[(1, 0)]), Err(DecodeError::NotCanonical));
    assert_eq!(patched(&[(1, 0), (2, 0)]), Err(DecodeError::NotCanonical));
    for reserved in 11..16 {
        assert_eq!(patched(&[(reserved, 1)]), Err(DecodeError::UnknownTrailer));
    }
    assert!(matches!(
        patched(&[(3, 2)]),
        Err(DecodeError::LengthMismatch { .. })
    ));
}

/// La recette d'un ami n'écrit pas un œil plus gros que son crâne n'en porte, et un corps remanié ne le garde pas.
#[test]
fn an_eye_never_outgrows_its_skull() {
    for kind in HeadType::ALL {
        let gene = HeadGene {
            kind: *kind,
            nuance: 0,
        };
        let of = |size| {
            // Le troisième est sur un autre os que le crâne, la queue : il a le même plafond.
            let mut body = quadruped();
            body.push(segment(Some(0), SegmentKind::Axis, [0, 0, -1]));
            let eyes = [(0, (100, 48)), (0, (40, 20)), (3, (128, 48))]
                .map(|(bone, at)| part(PartKind::Eye, bone, at, size));
            let plain = Recipe::with_parts(body, eyes.to_vec(), None).unwrap();
            plain.with_head(Some(gene))
        };
        let most = most_eye_mm(&of(2)).unwrap();
        let normal = normal_eye_mm(&of(2)).unwrap();
        assert!(of(most).parts().iter().all(|p| p.size == most));
        let huge = of(3_000);
        assert_eq!(huge, of(most));
        // Les mêmes octets, un œil porté à 3 000 mm.
        let mut bytes = encode(&huge);
        assert_eq!(decode(&bytes), Ok(huge));
        let at = bytes.windows(2).rposition(|w| w == most.to_le_bytes());
        bytes[at.unwrap()..][..2].copy_from_slice(&3_000u16.to_le_bytes());
        assert_eq!(decode(&bytes), Err(DecodeError::NotCanonical));
        // L'œil de l'Éventail à 130 % (169 % du normal) passe entier, même sur la tête la plus courte, où l'œil
        // normal remplit déjà l'orbite.
        for long in [60, 150, 400] {
            let mut body = quadruped();
            body[0].length = long;
            let of = |size| {
                let eye = part(PartKind::Eye, 0, (100, 48), size);
                let plain = Recipe::with_parts(body.clone(), vec![eye], None).unwrap();
                plain.with_head(Some(gene))
            };
            let wanted = normal_eye_mm(&of(2)).unwrap() * 130 / 100 * 130 / 100;
            assert_eq!(of(wanted).parts()[0].size, wanted, "{kind:?} {long}");
        }
        // Deux yeux à la même place, l'un trop gros : rangés par taille avant d'être ramenés, ils le sont encore après.
        let twins = |a, b| {
            let eyes = [a, b].map(|size| part(PartKind::Eye, 0, (100, 48), size));
            let plain = Recipe::with_parts(quadruped(), eyes.to_vec(), None).unwrap();
            plain.with_head(Some(gene))
        };
        let (small, large) = (most - 1, 512 + most - 2);
        let ranked = twins(small, large);
        assert_eq!(ranked, twins(most, small));
        assert_eq!(decode(&encode(&ranked)), Ok(ranked));
    }
}

/// L'œil normal grandit avec la tête, reste sous ce que le crâne loge, et ne bouge pas d'une version à l'autre.
#[test]
fn a_normal_eye_follows_its_head() {
    let of = |kind, long| {
        let mut body = quadruped();
        body[0].length = long;
        let gene = HeadGene { kind, nuance: 0 };
        let body = Recipe::new(body).unwrap().with_head(Some(gene));
        normal_eye_mm(&body).unwrap()
    };
    for kind in HeadType::ALL {
        let sizes = [60, 150, 400, 900].map(|long| of(*kind, long));
        assert!(sizes.is_sorted() && sizes[0] <= 12, "{kind:?}: {sizes:?}");
    }
    let pinned = [HeadType::Fox, HeadType::Bear, HeadType::Gerbil].map(|kind| of(kind, 400));
    assert_eq!(pinned, [46, 46, 52]);
    assert_eq!(normal_eye_mm(&Recipe::new(quadruped()).unwrap()), None);
}

/// Le régime ne change pas la tête héritée, sauf celle de la gazelle qui chasse.
#[test]
fn a_starting_head_outlives_its_diet() {
    for kind in HeadType::ALL {
        for diet in [None, Some(Diet::Grazer), Some(Diet::Omnivore)] {
            let hunts = *kind == HeadType::Gazelle && diet == Some(Diet::Omnivore);
            let wanted = if hunts { HeadType::Hound } else { *kind };
            assert_eq!(kind.inherited(diet), wanted, "{kind:?} {diet:?}");
        }
    }
    let grazers = (HeadType::ALL.iter()).filter(|k| k.diet() == Diet::Grazer);
    assert_eq!(grazers.count(), 9);
}

#[test]
fn bad_tissue_is_refused() {
    let good = encode(&Recipe::new(vec![segment(None, SegmentKind::Axis, [0, 1, 2])]).unwrap());
    let patched = |at: usize, value: u8| {
        let mut b = good.clone();
        b[18 + at] = value;
        decode(&b)
    };
    let unknown = Err(DecodeError::UnknownGene { segment: 0 });
    for at in [1, 4, 13, 23] {
        assert_eq!(patched(at, 200), unknown, "gene {at}");
    }
    // Largeur de voile sans voile : écriture non canonique. Angle de plus de 180°, griffe vide.
    assert_eq!(patched(14, 1), Err(DecodeError::NotCanonical));
    let out_of_range = Err(DecodeError::Invalid(RecipeError::TissueOutOfRange {
        segment: 0,
    }));
    assert_eq!(patched(2, 181), out_of_range);
    assert_eq!(patched(18, 3), out_of_range);
}

#[test]
fn malformed_bytes_give_typed_errors() {
    let good = to_v1(&encode(&Recipe::new(quadruped()).unwrap()));
    let patched = |at: usize, value: u8| {
        let mut b = good.clone();
        b[at] = value;
        decode(&b)
    };
    assert_eq!(decode(&[]), Err(DecodeError::Truncated));
    assert_eq!(
        decode(&vec![0; MAX_ENCODED_BYTES + 1]),
        Err(DecodeError::TooLarge {
            len: MAX_ENCODED_BYTES + 1
        })
    );
    assert_eq!(patched(0, b'X'), Err(DecodeError::BadMagic));
    assert_eq!(
        patched(4, FORMAT_VERSION + 1),
        Err(DecodeError::UnsupportedVersion(FORMAT_VERSION + 1))
    );
    assert!(matches!(
        patched(5, 9),
        Err(DecodeError::LengthMismatch { .. })
    ));
    assert!(matches!(
        decode(&good[..good.len() - 1]),
        Err(DecodeError::LengthMismatch { .. })
    ));
    assert_eq!(
        decode(b"PPGL\x01\x00"),
        Err(DecodeError::Invalid(RecipeError::Empty))
    );
    // Deuxième segment (octets 18 à 29) : parent, drapeaux, attache, direction, longueur, rayons.
    assert_eq!(
        patched(18, 1),
        Err(DecodeError::ParentAfterChild { segment: 1 })
    );
    assert_eq!(
        patched(18, 2),
        Err(DecodeError::ParentAfterChild { segment: 1 })
    );
    assert_eq!(
        patched(19, 0x80),
        Err(DecodeError::UnknownFlags { segment: 1 })
    );
    assert_eq!(
        patched(22, 0),
        Err(DecodeError::BadDirection { segment: 1 })
    );
    assert_eq!(
        patched(22, 0x80),
        Err(DecodeError::BadDirection { segment: 1 })
    );
    assert_eq!(
        patched(25, 255),
        Err(DecodeError::Invalid(RecipeError::LengthOutOfRange {
            segment: 1
        }))
    );
    assert_eq!(
        patched(27, 255),
        Err(DecodeError::Invalid(RecipeError::RadiusOutOfRange {
            segment: 1
        }))
    );
}

#[test]
fn invalid_trees_are_refused() {
    use SegmentKind::{Axis, Limb};
    let up = [0, 1, 0];
    let check = |segments: Vec<Segment>| Recipe::new(segments).unwrap_err();
    let root = segment(None, Axis, up);

    assert_eq!(check(vec![]), RecipeError::Empty);
    assert_eq!(check(vec![segment(Some(0), Axis, up)]), RecipeError::NoRoot);
    assert_eq!(
        check(vec![root, root]),
        RecipeError::SeveralRoots { segment: 1 }
    );
    assert_eq!(
        check(vec![root, segment(Some(9), Limb, up)]),
        RecipeError::UnknownParent { segment: 1 }
    );
    assert_eq!(
        check(vec![
            root,
            segment(Some(2), Limb, up),
            segment(Some(1), Limb, up)
        ]),
        RecipeError::Cycle { segment: 1 }
    );
    assert_eq!(check(vec![segment(None, Limb, up)]), RecipeError::BadRoot);
    assert_eq!(
        check(vec![
            root,
            segment(Some(0), Limb, up),
            segment(Some(1), Axis, up)
        ]),
        RecipeError::AxisOnLimb { segment: 2 }
    );
    let mirrored = |parent, kind| Segment {
        mirrored: true,
        ..segment(Some(parent), kind, up)
    };
    assert_eq!(
        check(vec![root, mirrored(0, Axis)]),
        RecipeError::BadMirror { segment: 1 }
    );
    assert_eq!(
        check(vec![root, mirrored(0, Limb), mirrored(1, Limb)]),
        RecipeError::BadMirror { segment: 2 }
    );
    let count = MAX_SEGMENTS + 1;
    let many = |n: usize, s: Segment| {
        let mut v = vec![root];
        v.resize(n, s);
        v
    };
    assert_eq!(
        check(many(count, segment(Some(0), Limb, up))),
        RecipeError::TooManySegments { count }
    );
    assert_eq!(
        check(many(42, mirrored(0, Limb))),
        RecipeError::TooManyBones { count: 83 }
    );
    let tall = (0..10u8).map(|i| Segment {
        length: 4000,
        ..segment(i.checked_sub(1), Axis, up)
    });
    assert!(matches!(
        check(tall.collect()),
        RecipeError::ExtentTooLarge { .. }
    ));
}

#[test]
fn hostile_bytes_never_panic() {
    let mut rng = SplitMix64::new(0xBAD);
    let mut accepted = 0;
    for i in 0..10_000u64 {
        let bytes: Vec<u8> = if i % 2 == 0 {
            // Bruit pur, une fois sur deux derrière un en-tête cohérent pour atteindre le corps.
            let count = rng.range(0, 70);
            let len = if i % 4 == 0 {
                rng.range(0, 900)
            } else {
                count * 12
            };
            let noise = (0..len).map(|_| rng.next_u64() as u8);
            if i % 4 == 0 {
                noise.collect()
            } else {
                [b'P', b'P', b'G', b'L', 1, count as u8]
                    .into_iter()
                    .chain(noise)
                    .collect()
            }
        } else {
            // Recette valide abîmée en quelques octets.
            let head =
                HeadType::from_code((i / 2 % 18) as u8).map(|kind| HeadGene { kind, nuance: 9 });
            let mut b = encode(&random_recipe(i, Profile::Extreme).with_head(head));
            for _ in 0..rng.range(1, 3) {
                let at = rng.range(0, b.len() as i32 - 1) as usize;
                b[at] = rng.next_u64() as u8;
            }
            b
        };
        if let Ok(recipe) = decode(&bytes) {
            accepted += 1;
            let again = encode(&recipe);
            assert_eq!(if bytes[4] == 1 { to_v1(&again) } else { again }, bytes);
            Stats::of(&recipe);
            Capabilities::of(&recipe);
        }
    }
    assert!(
        accepted > 0,
        "the mutated corpus should reach the end of the decoder"
    );
}

#[test]
fn mirrored_limbs_are_exact_reflections() {
    for recipe in corpus() {
        let layout = Layout::of(&recipe);
        let placed = layout.segments();
        assert!(placed.len() <= MAX_BONES);
        for (i, s) in placed.iter().enumerate() {
            assert!(s.parent.is_none_or(|p| p < i));
            if s.side == Side::Mirror {
                let original = &placed[i - 1];
                assert_eq!(s.source, original.source);
                let delta =
                    |s: &creature_core::PlacedSegment| [0, 1, 2].map(|a| s.end[a] - s.start[a]);
                let [x, y, z] = delta(original);
                assert_eq!(delta(s), [-x, y, z]);
            }
        }
    }
}

#[test]
fn stats_are_repeatable() {
    for recipe in corpus() {
        let again = decode(&encode(&recipe)).unwrap();
        assert_eq!(Stats::of(&recipe), Stats::of(&again));
        assert!(Stats::of(&recipe).mass_g > 0);
        assert!(Stats::of(&recipe).metabolic_mw > 0);
    }
}

#[test]
fn a_bigger_creature_is_heavier_and_costs_more() {
    for seed in 0..100 {
        let small = random_recipe(seed, Profile::Plausible);
        let scale = |v: u16| v + v / 10;
        let grown = small.segments().iter().map(|s| Segment {
            length: scale(s.length),
            radius_start: scale(s.radius_start),
            radius_end: scale(s.radius_end),
            ..*s
        });
        let (small, big) = (
            Stats::of(&small),
            Stats::of(&Recipe::new(grown.collect()).unwrap()),
        );
        assert!(big.mass_g > small.mass_g, "seed {seed}");
        assert!(big.metabolic_mw > small.metabolic_mw, "seed {seed}");
    }
}

#[test]
fn stats_follow_the_shape() {
    let stats = |segments: Vec<Segment>| Stats::of(&Recipe::new(segments).unwrap());
    let base = stats(quadruped());
    assert_eq!(base.support_count, 4);
    assert_eq!(base.leg_length_mm, 600);

    // Sphères et tronc de cône : comparaison à la formule en flottants.
    let pi = std::f64::consts::PI;
    let frustum = |l: f64, a: f64, b: f64| pi / 3.0 * l * (a * a + a * b + b * b);
    let cap = |r: f64| 2.0 * pi / 3.0 * r.powi(3);
    let volume =
        frustum(400.0, 100.0, 80.0) + cap(100.0) + 4.0 * (frustum(600.0, 50.0, 40.0) + cap(40.0));
    assert!((base.volume_mm3 as f64 / volume - 1.0).abs() < 1e-5);
    let kleiber = 3400.0 * (base.mass_g as f64 / 1000.0).powf(0.75);
    let expected = kleiber + base.skin_mm2 as f64 / 200.0;
    assert!((base.metabolic_mw as f64 / expected - 1.0).abs() < 1e-3);

    // Des pattes plus longues vont plus vite, des pattes grêles plus lentement.
    let with_legs = |f: fn(&mut Segment)| {
        let mut segments = quadruped();
        segments[1..].iter_mut().for_each(f);
        stats(segments)
    };
    assert!(with_legs(|s| s.length = 900).speed_mm_s > base.speed_mm_s);
    let thin = with_legs(|s| (s.radius_start, s.radius_end) = (10, 8));
    assert!(thin.speed_mm_s < base.speed_mm_s);

    // Pattes en l'air : plus d'appui, le corps rampe.
    let raised = with_legs(|s| s.direction = Direction::from_vector([30, 127, 0]).unwrap());
    assert_eq!((raised.support_count, raised.leg_length_mm), (0, 0));
    assert!(raised.speed_mm_s < base.speed_mm_s);
}

/// Empreinte FNV-1a des recettes et statistiques du corpus. Elle doit être la même sur toutes
/// les machines ; elle ne change que si le générateur, le format 1 ou une formule change.
#[test]
fn corpus_fingerprint_is_pinned() {
    let mut hash = 0xcbf2_9ce4_8422_2325u64;
    for recipe in corpus() {
        let s = Stats::of(&recipe);
        let numbers = [
            s.volume_mm3,
            s.mass_g,
            s.skin_mm2,
            s.support_count.into(),
            s.leg_length_mm.into(),
            s.speed_mm_s.into(),
            s.metabolic_mw,
        ];
        let stats = numbers.into_iter().flat_map(u64::to_le_bytes);
        for byte in to_v1(&encode(&recipe)).into_iter().chain(stats) {
            hash = (hash ^ u64::from(byte)).wrapping_mul(0x0100_0000_01b3);
        }
    }
    assert_eq!(hash, 0xeb06_74d3_e1ee_1292, "{hash:#018x}");
}
