use creature_core::cell::{presets, random_cell, CellRecipe};
use creature_core::{
    decode, encode, trame_lines, Capabilities, Diet, Layout, LineKind, PartKind, Place, Recipe,
    RecipeError, Senses,
};
use creature_mesh::trame::CHOICES_BYTES;
use creature_mesh::{build, compose, dress, families, Pattern, Quality, TrameChoices};

fn cells() -> impl Iterator<Item = CellRecipe> {
    std::iter::once(presets::player()).chain((0..12).map(random_cell))
}

/// Empreinte des héritières, pièces comprises : elle ne bouge que si l'on change un plan exprès.
#[test]
fn inherited_bodies_are_pinned() {
    let mut hash = 0xcbf2_9ce4_8422_2325u64;
    for cell in cells() {
        let heir = families::heir(&cell).unwrap().1;
        assert_eq!(compose(&cell, &TrameChoices::default()).unwrap(), heir);
        let bytes = encode(&heir);
        for byte in &bytes[5..] {
            hash = (hash ^ u64::from(*byte)).wrapping_mul(0x0100_0000_01b3);
        }
    }
    assert_eq!(hash, 0x2cb5_398c_6967_23da, "{hash:#018x}");
}

/// Point d'une ligne, de 0 (arrière) à 1000 (avant).
fn on(body: &Recipe, kind: LineKind, along_pm: usize) -> Place {
    let lines = trame_lines(body);
    let points = &lines.iter().find(|l| l.kind == kind).unwrap().points;
    points[(points.len() - 1) * along_pm / 1_000].place
}

#[test]
fn choices_change_the_senses_and_the_recipe_is_enough() {
    for (i, cell) in cells().enumerate() {
        let body = families::heir(&cell).unwrap().1;
        let senses = |choices: TrameChoices| -> Senses {
            let again = TrameChoices::decode(&choices.encode()).unwrap();
            let bytes = encode(&compose(&cell, &again).unwrap());
            let recipe = compose(&cell, &choices).unwrap();
            assert_eq!(bytes, encode(&recipe));
            let measured = Capabilities::of(&recipe).senses;
            assert_eq!(Capabilities::of(&decode(&bytes).unwrap()).senses, measured);
            measured
        };
        let eyes = |along_pm, eye_pairs| {
            senses(TrameChoices {
                eyes: Some(on(&body, LineKind::Flank, along_pm)),
                eye_pairs,
                diet: Some(Diet::Omnivore),
                ..Default::default()
            })
        };
        let (side, front, two) = (eyes(200, 1), eyes(1_000, 1), eyes(1_000, 2));
        let told = format!("cell {i}: {side:?} {front:?} {two:?}");
        assert!(side.field_deg > front.field_deg, "{told}");
        assert!(side.overlap_deg < front.overlap_deg, "{told}");
        assert!(side.blind_rear < front.blind_rear, "{told}");
        // Yeux franchement en avant : environ 170° de champ, dont 100° vus des deux yeux.
        assert!((150..=195).contains(&front.field_deg), "{told}");
        assert!((85..=120).contains(&front.overlap_deg), "{told}");
        assert!(two.blind_rear < front.blind_rear, "{told}");

        let segment = on(&body, LineKind::Flank, 0).segment;
        let mouth = |attach| {
            senses(TrameChoices {
                mouth: Some(Place {
                    segment,
                    attach,
                    angle: 128,
                }),
                ..Default::default()
            })
        };
        let (low, ahead) = (mouth(80), mouth(255));
        let told = format!("cell {i}: {low:?} {ahead:?}");
        assert!(ahead.mouth_reach_mm > low.mouth_reach_mm, "{told}");
        assert!(ahead.head_down && !low.head_down, "{told}");

        let of = |choices| Capabilities::of(&compose(&cell, &choices).unwrap());
        let sized = |eyes_size| {
            of(TrameChoices {
                eyes_size,
                ..Default::default()
            })
        };
        assert!(sized(60).senses.night_pm < sized(200).senses.night_pm);
        let grazer = of(TrameChoices {
            diet: Some(Diet::Grazer),
            ..Default::default()
        });
        assert!(grazer.mass_g > sized(100).mass_g);
    }
}

#[test]
fn malformed_choices_are_refused() {
    let good = TrameChoices::default().encode();
    let last = CHOICES_BYTES - 1;
    for (at, value) in [(0, 2), (1, 9), (3, 1), (5, 10), (10, 3), (last, 1)] {
        let mut bad = good;
        bad[at] = value;
        assert_eq!(TrameChoices::decode(&bad), None, "byte {at}");
    }
    let nowhere = TrameChoices {
        eyes: Some(Place {
            segment: 200,
            attach: 0,
            angle: 40,
        }),
        ..Default::default()
    };
    assert!(compose(&presets::player(), &nowhere).is_err());
}

/// Le serveur refuse ce que l'écran empêche : une pièce hors des lignes faites pour elle.
#[test]
fn parts_stay_on_their_trame_lines() {
    let cell = presets::player();
    let body = families::heir(&cell).unwrap().1;
    let mouth = |place| {
        let choices = TrameChoices {
            mouth: Some(place),
            ..Default::default()
        };
        compose(&cell, &choices)
    };
    let eyes = |place| {
        let choices = TrameChoices {
            eyes: Some(place),
            ..Default::default()
        };
        compose(&cell, &choices)
    };
    let chin = on(&body, LineKind::Ventral, 1_000);
    let beside = Place { angle: 127, ..chin };
    assert_eq!(mouth(chin).unwrap(), mouth(beside).unwrap());
    let off = |kind| Err(RecipeError::OffTrame { kind });
    assert_eq!(
        mouth(on(&body, LineKind::Dorsal, 500)),
        off(PartKind::Mouth)
    );
    assert_eq!(eyes(chin), off(PartKind::Eye));
    for kind in [LineKind::Dorsal, LineKind::Crown, LineKind::Flank] {
        assert!(eyes(on(&body, kind, 1_000)).is_ok());
    }
}

/// La peau pose l'œil là où la recette le dit, à la distance d'un rayon de tête au plus.
#[test]
fn the_skin_follows_the_recipe() {
    let pattern = Pattern {
        feed: 0.037,
        kill: 0.0605,
        axis: 1.0,
        steps: 1,
        seed: 3,
    };
    for cell in cells().take(6) {
        let body = families::heir(&cell).unwrap().1;
        let lines = trame_lines(&body);
        let flank = lines.iter().find(|l| l.kind == LineKind::Flank).unwrap();
        for point in [flank.points[3], flank.points[14]] {
            let choices = TrameChoices {
                eyes: Some(point.place),
                eye_pairs: 2,
                mouth_size: 130,
                ..Default::default()
            };
            let recipe = compose(&cell, &choices).unwrap();
            let dressed = dress(build(&recipe, Quality::Preview).unwrap(), &pattern);
            assert_eq!(dressed.eyes.len(), 4);
            assert_eq!(recipe.parts()[0].kind, PartKind::Mouth);
            let head = &dressed.mesh.skeleton.bones[dressed.head];
            let target = point.position.map(|c| c as f32 * 0.001);
            let gap = (dressed.eyes.iter())
                .map(|e| e.center.distance(target.into()))
                .fold(f32::MAX, f32::min);
            assert!(gap < head.radius_head, "{gap} {}", head.radius_head);
            assert!(dressed.mesh.positions.iter().all(|p| p.is_finite()));
        }
    }
}

/// Chaque famille : un avant à elle, sans museau, que la peau et la Trame reconnaissent.
#[test]
fn starters_have_no_snout() {
    for body in families::all().unwrap() {
        let layout = Layout::of(&body);
        let head = &layout.segments()[layout.head()];
        let on = |kind| body.parts().iter().filter(move |p| p.kind == kind);
        let mouths: Vec<_> = on(PartKind::Mouth).collect();
        assert_eq!(mouths.len(), 1);
        assert_eq!(usize::from(mouths[0].place.segment), head.source);
        // Au-delà, `anatomy` lui donnerait mâchoire, arcades et narines.
        assert!(2 * head.length < 3 * head.radius_start.max(head.radius_end));
        let eyes: usize = on(PartKind::Eye).map(|p| p.angles().count()).sum();
        assert!(eyes % 2 == 1, "{eyes} eyes");
        for line in trame_lines(&body) {
            assert!(!line.points.is_empty(), "{:?}", line.kind);
        }
        let senses = Capabilities::of(&body).senses;
        assert!(senses.field_deg >= 180 && senses.mouth_reach_mm > 0);
    }
}
