use creature_core::cell::{presets, random_cell, CellRecipe};
use creature_core::{
    decode, encode, trame_lines, Body, Capabilities, Diet, HeadType, Layout, LineKind, PartKind,
    Place, Recipe, RecipeError, Senses,
};
use creature_mesh::brood::{litter, Habits};
use creature_mesh::rig::BodyPlan;
use creature_mesh::supports::off_balance;
use creature_mesh::tail::retailed;
use creature_mesh::trame::CHOICES_BYTES;
use creature_mesh::{
    build, compose, compose_kept, dress, face, families, mouth_most, Brawn, Carriage, Flesh,
    HeadKind, Leather, Legs, Pattern, Quality, Shape, Size, Supports, Tail, TrameChoices,
};

fn cells() -> impl Iterator<Item = CellRecipe> {
    std::iter::once(presets::player()).chain((0..12).map(random_cell))
}

/// Les corps qui ont déjà un crâne : l'éventail. Les trois autres y entrent avec leur plan (spec 047).
fn skulled(cells: impl IntoIterator<Item = CellRecipe>) -> Vec<CellRecipe> {
    let crowned = |c: &CellRecipe| families::heir(c).unwrap().1.head().is_some();
    let all: Vec<_> = cells.into_iter().filter(crowned).collect();
    assert!(!all.is_empty());
    all
}

/// Empreinte des héritières, pièces comprises, plan par plan : elle ne bouge que si l'on change ce plan exprès.
/// Aucune de ces cellules ne mène au chapelet, dont l'empreinte reste celle d'une suite vide.
#[test]
fn inherited_bodies_are_pinned() {
    let mut hashes = [0xcbf2_9ce4_8422_2325u64; 4];
    for cell in cells() {
        let (plan, heir) = families::heir(&cell).unwrap();
        let hash = &mut hashes[plan];
        assert_eq!(compose(&cell, &TrameChoices::default()).unwrap(), heir);
        let bytes = encode(&heir);
        for byte in &bytes[5..] {
            *hash = (*hash ^ u64::from(*byte)).wrapping_mul(0x0100_0000_01b3);
        }
    }
    let pinned = [
        0x2f2c_9dd7_6d89_fbdb,
        0xff5e_d767_77cc_ec48,
        0x73ac_cbbf_b7fc_bf43,
        0xcbf2_9ce4_8422_2325,
    ];
    assert_eq!(hashes, pinned, "{hashes:#018x?}");
}

/// Point d'une ligne, de 0 (arrière) à 1000 (avant) ; celle que l'orbite coupe se compte d'un bout à l'autre.
fn on(body: &Recipe, kind: LineKind, along_pm: usize) -> Place {
    let lines = trame_lines(body);
    let own = lines.iter().filter(|l| l.kind == kind);
    let points: Vec<_> = own.flat_map(|l| &l.points).collect();
    points[(points.len() - 1) * along_pm / 1_000].place
}

#[test]
fn choices_change_the_senses_and_the_recipe_is_enough() {
    for (i, cell) in skulled(cells()).into_iter().enumerate() {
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
        let eyes = |eyes, eye_pairs| {
            senses(TrameChoices {
                eyes,
                eye_pairs,
                diet: Some(Diet::Omnivore),
                ..Default::default()
            })
        };
        // La première paire est dans les orbites ; seule la seconde se place.
        let back = on(&body, LineKind::Flank, 200);
        let (own, more, behind) = (eyes(None, 1), eyes(None, 2), eyes(Some(back), 2));
        let told = format!("cell {i}: {own:?} {more:?} {behind:?}");
        assert!(own.field_deg >= 180 && own.overlap_deg > 0, "{told}");
        for two in [more, behind] {
            assert!(two.blind_rear <= own.blind_rear, "{told}");
            assert!(two.field_deg >= own.field_deg, "{told}");
        }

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
        assert!(sized(80).senses.night_pm < sized(130).senses.night_pm);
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
    let shape = [
        (11, 4),
        (12, 4),
        (13, 4),
        (14, 4),
        (15, 4),
        (16, 4),
        (17, 4),
        (18, 3),
        (19, 18),
        (20, 1),
        (11, 255),
    ];
    let sizes = [(5, 10), (9, 79), (9, 131), (10, 3)];
    for (at, value) in [(0, 0), (0, 3), (1, 9), (3, 1), (last, 1)]
        .into_iter()
        .chain(sizes)
        .chain(shape)
    {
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
        eye_pairs: 2,
        ..Default::default()
    };
    assert!(compose(&presets::player(), &nowhere).is_err());
    // Une place pour la paire des orbites : sans effet sur le corps.
    let idle = TrameChoices {
        eye_pairs: 1,
        ..nowhere
    };
    assert_eq!(TrameChoices::decode(&idle.encode()), Some(idle));
    let heir = families::heir(&presets::player()).unwrap().1;
    assert_eq!(compose(&presets::player(), &idle), Ok(heir));
}

/// Un corps d'avant le crâne s'ouvre : ses yeux sont ramenés aux bornes ; ses places ne comptent plus sur un
/// crâne, et valent toujours sur les autres corps.
#[test]
fn choices_from_before_the_skulls_still_open() {
    let place = |[segment, attach, angle]: [u8; 3]| {
        Some(Place {
            segment,
            attach,
            angle,
        })
    };
    for cell in cells_by_family(1) {
        let heir = families::heir(&cell).unwrap().1;
        let eyes = Some(on(&heir, LineKind::Flank, 700));
        let choices = TrameChoices {
            eyes,
            before_skulls: true,
            ..Default::default()
        };
        let body = compose(&cell, &choices).unwrap();
        let moved = compose(
            &cell,
            &TrameChoices {
                before_skulls: false,
                ..choices
            },
        );
        assert_eq!(body == heir, heir.head().is_some());
        assert_eq!(moved, Ok(body));
    }
    for (size, kept) in [(60, 80), (100, 100), (160, 130), (200, 130)] {
        for pairs in [1, 2] {
            let mut old = [0; CHOICES_BYTES];
            old[..11].copy_from_slice(&[1, 2, 3, 100, 128, 120, 4, 200, 40, size, pairs]);
            old[11] = 3;
            let choices = TrameChoices::decode(&old).unwrap();
            let wanted = TrameChoices {
                diet: Some(Diet::Omnivore),
                mouth_size: 120,
                eyes_size: kept,
                eye_pairs: pairs,
                mouth: place([3, 100, 128]),
                eyes: place([4, 200, 40]),
                before_skulls: true,
                ..with(Shape {
                    size: Some(Size::Large),
                    ..Shape::default()
                })
            };
            assert_eq!(choices, wanted);
            assert_eq!(TrameChoices::decode(&choices.encode()), Some(choices));
            for cell in skulled(cells_by_family(1)) {
                assert!(compose(&cell, &choices).is_ok());
            }
            // Un type de tête n'existait pas.
            old[19] = 16;
            assert_eq!(TrameChoices::decode(&old), None);
        }
    }
}

/// Spec 047, règle 4 : la tête héritée avec tout régime ; un type choisi, du régime choisi seulement.
#[test]
fn a_chosen_head_belongs_to_the_chosen_diet() {
    for cell in skulled(cells()) {
        let heir = families::heir(&cell).unwrap().1.head().unwrap();
        assert_ne!(heir.nuance, 0);
        for diet in [None, Some(Diet::Grazer), Some(Diet::Omnivore)] {
            let of = |head| {
                let choices = TrameChoices {
                    diet,
                    head,
                    ..Default::default()
                };
                compose(&cell, &choices).map(|body| body.head().unwrap())
            };
            assert_eq!(of(None).unwrap().kind, heir.kind.inherited(diet));
            for kind in HeadType::ALL {
                if Some(kind.diet()) == diet {
                    let worn = of(Some(*kind)).unwrap();
                    assert_eq!((worn.kind, worn.nuance), (*kind, heir.nuance));
                } else {
                    assert_eq!(of(Some(*kind)), Err(RecipeError::BadHead));
                }
            }
        }
    }
}

/// Ce qui fait le profil : la famille, la mâchoire, le type, les nuances.
fn profile(body: &Recipe) -> (HeadKind, bool, u8, [f32; 5]) {
    let face = face(body).expect("a skull");
    (face.kind, face.hooked, face.mould, face.turn)
}

/// Spec 047, règle 5 : ni les yeux, ni la taille, ni la corpulence, ni les appuis, ni une naissance ne
/// changent la tête.
#[test]
fn nothing_but_its_type_changes_a_profile() {
    for cell in skulled(cells_by_family(1)) {
        let heir = families::heir(&cell).unwrap().1;
        let own = profile(&heir);
        let flank = on(&heir, LineKind::Flank, 300);
        for shape in every_shape() {
            let body = compose(&cell, &with(shape)).unwrap();
            assert_eq!(profile(&body), own, "{shape:?}");
        }
        for size in notches(Size::ALL) {
            for flesh in notches(Flesh::ALL) {
                let shape = Shape {
                    size,
                    flesh,
                    ..Shape::default()
                };
                for (eyes_size, eyes, mouth_size) in [(80, None, 60), (130, Some(flank), 160)] {
                    for tail in every_tail().into_iter().step_by(5) {
                        for choices in on_two_and_four(tail, shape) {
                            let choices = TrameChoices {
                                eyes_size,
                                eyes,
                                eye_pairs: if eyes.is_some() { 2 } else { 1 },
                                mouth_size,
                                ..choices
                            };
                            // Deux pattes et une queue basse : refusé, comme ailleurs.
                            let Ok(body) = compose(&cell, &choices) else {
                                continue;
                            };
                            assert_eq!(profile(&body), own, "{choices:?}");
                        }
                    }
                }
            }
        }
        for seed in 0..6 {
            for young in litter(&heir, Habits::default(), seed) {
                assert_eq!(young.recipe.head(), heir.head());
                assert_eq!(profile(&young.recipe), own, "litter {seed}");
            }
        }
    }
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
    // La seconde paire : la première ne se place pas.
    let eyes = |place| {
        let choices = TrameChoices {
            eyes: Some(place),
            eye_pairs: 2,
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

/// Le réglage de l'œil donne ce qu'il annonce sur toutes les têtes et à toutes les tailles du corps : 130 % rend 130 %
/// de l'œil hérité. Tombe si le plafond de la recette ou le haut du réglage baisse.
#[test]
fn the_largest_eye_is_not_cut() {
    let cell = presets::player();
    for head in HeadType::ALL.iter().copied() {
        for size in Size::ALL.iter().copied() {
            let eye = |eyes_size| {
                let choices = TrameChoices {
                    diet: Some(head.diet()),
                    head: Some(head),
                    eyes_size,
                    ..with(Shape {
                        size: Some(size),
                        ..Default::default()
                    })
                };
                let body = compose(&cell, &choices).unwrap();
                let eyes = body.parts().iter().filter(|p| p.kind == PartKind::Eye);
                u32::from(eyes.map(|p| p.size).max().unwrap())
            };
            assert_eq!(eye(130), eye(100) * 130 / 100, "{head:?} {size:?}");
        }
    }
}

/// La règle des places ne vaut que pour composer. Une créature déjà écrite, dont la seconde paire est trop près de
/// l'orbite pour la règle d'aujourd'hui, se relit octet pour octet et se bâtit avec ses quatre yeux.
#[test]
fn a_written_second_pair_loads_wherever_it_is() {
    let cell = presets::player();
    let choices = TrameChoices {
        eye_pairs: 2,
        ..Default::default()
    };
    let body = compose(&cell, &choices).unwrap();
    let eyes = body.parts().iter().filter(|p| p.kind == PartKind::Eye);
    let second = eyes.min_by_key(|p| p.size).unwrap().place;
    let seat = |place| creature_core::trame::seat(&body, PartKind::Eye, place);
    let taken = (0..=255).map(|attach| Place { attach, ..second });
    let taken = taken
        .filter(|p| seat(*p).is_none())
        .min_by_key(|p| p.attach);
    let place = taken.unwrap();
    let eyes = Some(place);
    assert!(compose(&cell, &TrameChoices { eyes, ..choices }).is_err());
    let moved = body.parts().iter().map(|p| {
        let place = if p.place == second { place } else { p.place };
        creature_core::Part { place, ..*p }
    });
    let old = body
        .remade(body.segments().to_vec(), moved.collect())
        .unwrap();
    assert_ne!(old, body);
    let read = decode(&encode(&old)).unwrap();
    assert_eq!(read, old);
    let mesh = build(&read, Quality::Preview).unwrap();
    let plain = Pattern {
        feed: 0.037,
        kill: 0.0605,
        axis: 1.0,
        steps: 1,
        seed: 3,
    };
    assert_eq!(dress(mesh, &plain).eyes.len(), 4);
}

/// La seconde paire ne se pose ni dans l'orbite ni contre elle : l'œil principal la recouvrirait. Aucune ligne ne l'y
/// propose, et sa place d'office en reste hors, sur toutes les têtes et à la plus grande taille.
#[test]
fn a_second_pair_keeps_out_of_the_orbits() {
    let cell = presets::player();
    let heir = families::heir(&cell).unwrap().1;
    let plain = Pattern {
        feed: 0.037,
        kill: 0.0605,
        axis: 1.0,
        steps: 1,
        seed: 3,
    };
    let mut touching = Vec::new();
    for head in HeadType::ALL.iter().copied() {
        for eyes_size in [80, 130] {
            let choices = TrameChoices {
                diet: Some(head.diet()),
                head: Some(head),
                eye_pairs: 2,
                eyes_size,
                ..Default::default()
            };
            let body = compose(&cell, &choices).unwrap();
            let eyes = body.parts().iter().filter(|p| p.kind == PartKind::Eye);
            assert_eq!(eyes.clone().count(), 2, "{head:?}");
            let second = eyes.min_by_key(|p| p.size).unwrap();
            let seat = |place| creature_core::trame::seat(&body, PartKind::Eye, place);
            assert!(seat(second.place).is_some(), "{head:?}");
            let layout = Layout::of(&body);
            let skull = &layout.segments()[layout.head()];
            let along = skull.length * head.orbit().along_pm as i32 / 1_000;
            let orbit = Place {
                attach: (along * 255 / (skull.length + skull.radius_end)) as u8,
                angle: head.orbit().turn,
                ..second.place
            };
            assert_eq!(seat(orbit), None, "{head:?}");
            // Dans le maillage, un globe de la seconde paire ne touche pas ceux des orbites (ceux-ci, dans un crâne
            // étroit et à leur plus grande taille, se touchent au milieu de la tête, sous la peau) : à sa place
            // d'office, puis aux premières places permises en quittant l'orbite de huit côtés.
            let mut apart = |body: &Recipe, place: Place| {
                let eyes = dress(build(body, Quality::Preview).unwrap(), &plain).eyes;
                for (i, a) in eyes.iter().enumerate() {
                    for b in &eyes[i + 1..] {
                        if (a.radius - b.radius).abs() < 0.1 * a.radius {
                            continue;
                        }
                        let gap = a.center.distance(b.center) - a.radius - b.radius;
                        if gap <= 0.0 {
                            let (along, around) = (place.attach, place.angle);
                            let gap = 1_000.0 * gap;
                            touching.push(format!(
                                "{head:?} {eyes_size} % {along} {around}: {gap:.1} mm"
                            ));
                        }
                    }
                }
                eyes.len()
            };
            assert_eq!(apart(&body, second.place), 4);
            let edges = [
                (-1, 0),
                (1, 0),
                (0, -1),
                (0, 1),
                (-1, -1),
                (-1, 1),
                (1, -1),
                (1, 1),
            ]
            .map(|(along, around)| {
                (1..=255).find_map(|step| {
                    seat(Place {
                        attach: u8::try_from(i32::from(orbit.attach) + along * step).ok()?,
                        angle: u8::try_from(i32::from(orbit.angle) + around * step).ok()?,
                        ..orbit
                    })
                })
            });
            assert!(edges.iter().flatten().count() >= 2, "{head:?}");
            for place in edges.into_iter().flatten() {
                let eyes = Some(place);
                let body = compose(&cell, &TrameChoices { eyes, ..choices }).unwrap();
                assert!(apart(&body, place) >= 3);
            }
            let lines = trame_lines(&body).into_iter();
            for line in lines.filter(|l| l.kind.carries(PartKind::Eye)) {
                for point in line.points {
                    let eyes = Some(point.place);
                    let taken = TrameChoices { eyes, ..choices };
                    assert!(compose(&cell, &taken).is_ok(), "{head:?} {point:?}");
                }
            }
        }
    }
    assert!(touching.is_empty(), "{touching:#?}");
    // Un corps sans crâne n'a pas d'orbite : ses quatre lignes restent entières.
    assert_eq!(trame_lines(&families::beads().unwrap()).len(), 4);
    assert!(trame_lines(&heir).len() > 4);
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
        let flank: Vec<_> = (lines.iter().filter(|l| l.kind == LineKind::Flank))
            .flat_map(|l| &l.points)
            .collect();
        for point in [flank[1], flank[flank.len() - 3]] {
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

/// Chaque famille : un avant que la peau et la Trame reconnaissent. Un crâne a un museau et deux yeux dans
/// leurs orbites ; un corps qui n'en a pas encore n'a pas de museau.
#[test]
fn starters_have_a_face() {
    for body in families::all().unwrap() {
        let layout = Layout::of(&body);
        let head = &layout.segments()[layout.head()];
        let on = |kind| body.parts().iter().filter(move |p| p.kind == kind);
        let mouths: Vec<_> = on(PartKind::Mouth).collect();
        assert_eq!(mouths.len(), 1);
        assert_eq!(usize::from(mouths[0].place.segment), head.source);
        let snout = 2 * head.length >= 3 * head.radius_start.max(head.radius_end);
        assert_eq!(snout, body.head().is_some());
        assert_eq!(face(&body).is_some(), snout);
        let eyes: usize = on(PartKind::Eye).map(|p| p.angles().count()).sum();
        assert!(if snout { eyes == 2 } else { eyes % 2 == 1 }, "{eyes} eyes");
        for line in trame_lines(&body) {
            assert!(!line.points.is_empty(), "{:?}", line.kind);
        }
        let senses = Capabilities::of(&body).senses;
        assert!(senses.field_deg >= 180 && senses.mouth_reach_mm > 0);
    }
}

/// Une cellule étirée, comme le hasard n'en donne presque jamais : elle mène au chapelet.
fn slender() -> CellRecipe {
    let half = [
        255, 250, 236, 215, 190, 165, 144, 130, 126, 130, 144, 165, 190, 215, 236, 250, 255,
    ];
    let rim = std::array::from_fn(|i: usize| half[i.min(32 - i)]);
    CellRecipe::new(rim, presets::player().organelles().to_vec()).unwrap()
}

/// `count` cellules au plus par famille, dans l'ordre des familles.
fn cells_by_family(count: usize) -> Vec<CellRecipe> {
    let mut found = vec![Vec::new(); 4];
    for cell in cells().chain((12..60).map(random_cell)).chain([slender()]) {
        let family = families::heir(&cell).unwrap().0;
        if found[family].len() < count {
            found[family].push(cell);
        }
    }
    assert!(found.iter().all(|own| !own.is_empty()));
    found.concat()
}

fn with(shape: Shape) -> TrameChoices {
    TrameChoices {
        shape,
        ..Default::default()
    }
}

/// Hérité, puis chaque cran.
fn notches<T: Copy>(all: &[T]) -> Vec<Option<T>> {
    std::iter::once(None)
        .chain(all.iter().copied().map(Some))
        .collect()
}

fn every_shape() -> Vec<Shape> {
    let mut shapes = Vec::new();
    for size in notches(Size::ALL) {
        for legs in notches(Legs::ALL) {
            for brawn in notches(Brawn::ALL) {
                for flesh in notches(Flesh::ALL) {
                    for leather in notches(Leather::ALL) {
                        shapes.push(Shape {
                            size,
                            legs,
                            brawn,
                            flesh,
                            leather,
                        });
                    }
                }
            }
        }
    }
    shapes
}

/// Une sauvegarde d'avant les choix de squelette, octet pour octet.
#[test]
fn old_saves_keep_their_body() {
    let mut old = [0; CHOICES_BYTES];
    old[..11].copy_from_slice(&[1, 2, 255, 0, 0, 120, 255, 0, 0, 100, 1]);
    let choices = TrameChoices::decode(&old).unwrap();
    assert_eq!(choices.shape, Shape::default());
    assert_eq!(choices.encode()[1..], old[1..]);
    for cell in cells_by_family(1) {
        let heir = families::heir(&cell).unwrap().1;
        assert_eq!(
            compose(&cell, &choices).unwrap().segments(),
            heir.segments()
        );
    }
}

#[test]
fn shapes_survive_their_encoding() {
    for shape in every_shape() {
        let bytes = with(shape).encode();
        assert_eq!(TrameChoices::decode(&bytes), Some(with(shape)));
        assert_eq!(bytes[16..], [0; CHOICES_BYTES - 16]);
    }
    for choices in every_tail() {
        let bytes = choices.encode();
        assert_eq!(TrameChoices::decode(&bytes), Some(choices));
        assert_eq!(bytes[..16], TrameChoices::default().encode()[..16]);
        assert_eq!(bytes[18..], [0; CHOICES_BYTES - 18]);
    }
}

#[test]
fn every_shape_makes_a_body_that_runs() {
    let shapes = every_shape();
    for (i, cell) in cells_by_family(3).iter().enumerate() {
        let heir = families::heir(cell).unwrap().1;
        let legs = Capabilities::of(&heir).ground.legs;
        // Toutes les combinaisons sur la première cellule de chaque famille, une partie ensuite.
        let step = if i % 3 == 0 { 1 } else { 13 };
        for shape in shapes.iter().step_by(step) {
            let body = compose(cell, &with(*shape)).unwrap();
            assert_eq!(body, compose(cell, &with(*shape)).unwrap());
            let g = Capabilities::of(&body).ground;
            let told = format!("cell {i} {shape:?} {g:?}");
            assert!(!g.fragile && g.legs == legs, "{told}");
            assert!(g.sprint_mm_s > g.cruise_mm_s, "{told}");
            assert!(g.cruise_mm_s > g.walk_mm_s, "{told}");
            // Mêmes os dans le même ordre : les places des pièces ne bougent pas.
            assert_eq!(body.segments().len(), heir.segments().len());
            for (new, old) in body.segments().iter().zip(heir.segments()) {
                assert_eq!((new.parent, new.kind), (old.parent, old.kind), "{told}");
                assert_eq!((new.attach, new.direction), (old.attach, old.direction));
                assert_eq!(new.tissue.veil.is_some(), old.tissue.veil.is_some());
            }
            for (new, old) in body.parts().iter().zip(heir.parts()) {
                assert_eq!((new.kind, new.place), (old.kind, old.place), "{told}");
            }
        }
    }
}

#[test]
fn each_choice_moves_its_own_measure() {
    let shape = Shape::default();
    for (i, cell) in cells_by_family(2).iter().enumerate() {
        let of = |shape| Body::of(&compose(cell, &with(shape)).unwrap());
        let rises = |name: &str, shapes: [Shape; 3], measure: &dyn Fn(&Body) -> u64| {
            let [low, middle, high] = shapes.map(|s| measure(&of(s)));
            let told = format!("cell {i} {name}: {low} {middle} {high}");
            assert!(low < middle && middle < high, "{told}");
            assert_eq!(middle, measure(&of(shape)), "{told}");
        };
        let sizes = [0, 1, 2].map(|k| Shape {
            size: Some(Size::ALL[k]),
            ..shape
        });
        rises("mass", sizes, &|b| b.mass_g);
        rises("leg", sizes, &|b| b.leg_length_mm);
        let legs = [0, 1, 2].map(|k| Shape {
            legs: Some(Legs::ALL[k]),
            ..shape
        });
        rises("leg", legs, &|b| b.leg_length_mm);
        let brawn = [0, 1, 2].map(|k| Shape {
            brawn: Some(Brawn::ALL[k]),
            ..shape
        });
        rises("stance muscle", brawn, &|b| b.stance.mass_mg);
        rises("jump", brawn, &|b| {
            Capabilities::from_body(b).jump.height_mm
        });
        let flesh = [0, 1, 2].map(|k| Shape {
            flesh: Some(Flesh::ALL[k]),
            ..shape
        });
        rises("mass", flesh, &|b| b.mass_g);
        rises("girth", flesh, &|b| b.girth_mm);
        let armor = [0, 1, 2].map(|k| {
            let leather = Some(Leather::ALL[k]);
            of(Shape { leather, ..shape }).armor_g
        });
        assert!(armor[0] == 0 && armor[1] > 0 && armor[1] < armor[2]);
    }
}

/// Une place choisie avant ou après le squelette est acceptée, et les sens suivent.
#[test]
fn chosen_places_outlive_the_shape() {
    for cell in cells_by_family(1) {
        let heir = families::heir(&cell).unwrap().1;
        for shape in every_shape().into_iter().step_by(37) {
            let body = compose(&cell, &with(shape)).unwrap();
            for lines_of in [&heir, &body] {
                for along_pm in [0, 1_000] {
                    let choices = TrameChoices {
                        eyes: Some(on(lines_of, LineKind::Flank, along_pm)),
                        eye_pairs: 2,
                        mouth: Some(on(lines_of, LineKind::Ventral, along_pm)),
                        ..with(shape)
                    };
                    let made = compose(&cell, &choices).unwrap();
                    let senses = Capabilities::of(&made).senses;
                    assert!(senses.field_deg > 0 && senses.mouth_reach_mm > 0);
                }
            }
        }
    }
}

#[test]
fn shaped_bodies_have_a_skin() {
    let extremes = [
        Shape {
            size: Some(Size::Small),
            legs: Some(Legs::Short),
            brawn: Some(Brawn::Lean),
            flesh: Some(Flesh::Dry),
            leather: Some(Leather::Bare),
        },
        Shape {
            size: Some(Size::Large),
            legs: Some(Legs::Long),
            brawn: Some(Brawn::Strong),
            flesh: Some(Flesh::Round),
            leather: Some(Leather::Plated),
        },
    ];
    for cell in cells_by_family(1) {
        for shape in extremes {
            let body = compose(&cell, &with(shape)).unwrap();
            let mesh = build(&body, Quality::Preview).unwrap();
            assert!(mesh.triangle_count() > 0);
            assert!(mesh.positions.iter().all(|p| p.is_finite()));
        }
    }
}

/// Queue et port ; un port sans queue n'existe pas.
fn every_tail() -> Vec<TrameChoices> {
    let mut choices = Vec::new();
    for tail in notches(Tail::ALL) {
        for carriage in notches(Carriage::ALL) {
            if tail != Some(Tail::Absent) || carriage.is_none() {
                choices.push(TrameChoices {
                    tail,
                    carriage,
                    ..Default::default()
                });
            }
        }
    }
    choices
}

/// Os de queue, du bassin vers le bout.
fn tail_of(body: &Recipe) -> Vec<creature_core::Segment> {
    let ranks = tail_ranks(body);
    ranks.into_iter().map(|i| body.segments()[i]).collect()
}

fn tail_ranks(body: &Recipe) -> Vec<usize> {
    let head = Layout::of(body);
    let head = head.segments()[head.head()].source;
    let of = |i: usize| body.segments()[i].parent.map(usize::from);
    let spine: Vec<usize> = std::iter::successors(Some(head), |i| of(*i)).collect();
    let next = |at: usize| {
        let axis = |i: &usize| body.segments()[*i].kind == creature_core::SegmentKind::Axis;
        (0..body.segments().len()).find(|i| of(*i) == Some(at) && axis(i) && !spine.contains(i))
    };
    std::iter::successors(next(0), |i| next(*i)).collect()
}

#[test]
fn every_tail_makes_a_body_that_stands() {
    let shapes = every_shape();
    for (i, cell) in cells_by_family(2).iter().enumerate() {
        let step = if i % 2 == 0 { 31 } else { 101 };
        for shape in shapes.iter().step_by(step) {
            let before = compose(cell, &with(*shape)).unwrap();
            let bones = before.segments().len() - tail_of(&before).len();
            for tailed in every_tail() {
                let choices = TrameChoices {
                    shape: *shape,
                    ..tailed
                };
                let told = format!("cell {i} {choices:?}");
                let (body, kept) = compose_kept(cell, &choices).expect(&told);
                assert_eq!(encode(&body), encode(&compose(cell, &choices).unwrap()));
                let measured = Body::of(&body);
                let g = Capabilities::from_body(&measured).ground;
                let (rear, front) = measured.stance_z_mm;
                let z = measured.center_of_mass_mm[2];
                assert!(!g.fragile && (rear..=front).contains(&z), "{told}");
                assert_eq!(g.legs, Capabilities::of(&before).ground.legs, "{told}");
                assert!(g.sprint_mm_s > g.cruise_mm_s && g.cruise_mm_s > g.walk_mm_s);

                // Tout ce qui n'est pas la queue est le même os, au même endroit.
                let chosen = tailed.tail.is_some() || tailed.carriage.is_some();
                let own = if chosen { bones } else { kept.len() };
                assert_eq!(kept.iter().flatten().count(), own, "{told}");
                let old = |segment: u8| kept[usize::from(segment)];
                for (s, rank) in body.segments().iter().zip(&kept) {
                    let Some(rank) = rank else { continue };
                    let was = before.segments()[usize::from(*rank)];
                    assert_eq!(s.parent.map(old), was.parent.map(Some), "{told}");
                    assert_eq!((s.kind, s.length), (was.kind, was.length), "{told}");
                    assert_eq!((s.attach, s.direction), (was.attach, was.direction));
                    let veils = (s.tissue.veil, was.tissue.veil);
                    assert_eq!((veils.0, s.tissue.organ), (veils.1, was.tissue.organ));
                }
                // Une pièce garde son os, sa place et sa taille.
                let mut parts: Vec<_> = body.parts().to_vec();
                for part in &mut parts {
                    part.place.segment = old(part.place.segment).expect(&told);
                }
                assert_eq!(parts.len(), before.parts().len(), "{told}");
                assert!(parts.iter().all(|p| before.parts().contains(p)), "{told}");
            }
        }
    }
}

#[test]
fn each_tail_shows_its_length_and_its_carriage() {
    for cell in cells_by_family(1) {
        let of = |tail, carriage| {
            let choices = TrameChoices {
                tail,
                carriage,
                ..Default::default()
            };
            compose(&cell, &choices).unwrap()
        };
        let long =
            |body: &Recipe| -> u32 { tail_of(body).iter().map(|s| u32::from(s.length)).sum() };
        let lengths = [Tail::Absent, Tail::Short, Tail::Long].map(|t| long(&of(Some(t), None)));
        let trunk: u32 = {
            let body = of(Some(Tail::Absent), None);
            let axis = body.segments().iter();
            let axis = axis.filter(|s| s.kind == creature_core::SegmentKind::Axis);
            axis.map(|s| u32::from(s.length)).sum()
        };
        // La courte se voit, et reste nettement plus courte que la longue.
        assert_eq!(lengths[0], 0);
        assert!(lengths[1] * 5 > trunk, "{lengths:?} {trunk}");
        assert!(lengths[1] * 3 < lengths[2] * 2, "{lengths:?}");
        assert!(lengths[2] > long(&of(None, None)));
        // Le bout de « basse » est sous celui de « droite », lui-même sous celui de « dressée ».
        for tail in [None, Some(Tail::Short), Some(Tail::Long)] {
            let tips = [Carriage::Low, Carriage::Level, Carriage::Raised]
                .map(|carriage| tip_drop(&of(tail, Some(carriage))));
            assert!(
                tips[0] > 0 && tips[1] == 0 && tips[2] < 0,
                "{tail:?} {tips:?}"
            );
            let body = of(tail, Some(Carriage::Low));
            let most = (rump_height(&body) * 15 / 100).min(long(&body) as i32 * 2 / 5);
            assert!(tips[0] >= most, "{tail:?} {tips:?} {most}");
        }
    }
}

/// De combien le bout de la queue est sous sa base, en mm.
fn tip_drop(body: &Recipe) -> i32 {
    let layout = Layout::of(body);
    let ends = tail_ranks(body);
    let placed = |i: usize| layout.segments().iter().find(|s| s.source == i).unwrap();
    placed(ends[0]).start[1] - placed(ends[ends.len() - 1]).end[1]
}

/// Hauteur du bassin au-dessus du point le plus bas des membres, en mm.
fn rump_height(body: &Recipe) -> i32 {
    let layout = Layout::of(body);
    let limbs = layout.segments().iter();
    let limbs =
        limbs.filter(|s| body.segments()[s.source].kind == creature_core::SegmentKind::Limb);
    let sole = limbs.map(|s| s.end[1] - s.radius_end).min().unwrap();
    layout
        .segments()
        .iter()
        .find(|s| s.source == 0)
        .unwrap()
        .start[1]
        - sole
}

/// Une queue impossible est refusée ; une queue neuve part du bassin et prolonge le tronc.
#[test]
fn a_tailless_body_can_grow_one() {
    for cell in cells_by_family(1) {
        let bare = compose(
            &cell,
            &TrameChoices {
                tail: Some(Tail::Absent),
                ..Default::default()
            },
        )
        .unwrap();
        let none = TrameChoices {
            tail: Some(Tail::Absent),
            carriage: Some(Carriage::Low),
            ..Default::default()
        };
        assert_eq!(TrameChoices::decode(&none.encode()), None);
        assert_eq!(compose(&cell, &none), Err(RecipeError::BadTail));
        let low = Some(Carriage::Low);
        assert_eq!(retailed(&bare, None, low), Err(RecipeError::BadTail));
        for tail in [Tail::Short, Tail::Long] {
            for carriage in notches(Carriage::ALL) {
                let body = retailed(&bare, Some(tail), carriage).unwrap();
                let (root, own) = (body.segments()[0], tail_of(&body));
                assert_eq!((own[0].parent, own[0].attach), (Some(0), 0));
                let thick = u32::from(own[0].radius_start) * 100 / u32::from(root.radius_start);
                assert!((80..=100).contains(&thick), "{thick} %");
                assert!(own.windows(2).all(|w| w[0].radius_end == w[1].radius_start));
            }
        }
    }
}

/// La peau et la pose lisent aussi bien aucune queue qu'une longue.
#[test]
fn tails_have_a_skin_and_a_pose() {
    for cell in cells_by_family(1) {
        for (tail, carriage) in [
            (Tail::Absent, None),
            (Tail::Long, Some(Carriage::Raised)),
            (Tail::Long, Some(Carriage::Low)),
        ] {
            let choices = TrameChoices {
                tail: Some(tail),
                carriage,
                ..Default::default()
            };
            let body = compose(&cell, &choices).unwrap();
            let mesh = build(&body, Quality::Preview).unwrap();
            assert!(mesh.positions.iter().all(|p| p.is_finite()));
            let plan = BodyPlan::read(&body, &mesh.skeleton).unwrap();
            assert_eq!(plan.tail.len(), tail_of(&body).len());
        }
    }
}

fn on_two_and_four(tail: TrameChoices, shape: Shape) -> [TrameChoices; 2] {
    [Supports::Biped, Supports::Quadruped].map(|supports| TrameChoices {
        supports: Some(supports),
        shape,
        ..tail
    })
}

/// Ce que la pose lit : pattes, puis bras.
fn limbs_of(plan: &BodyPlan) -> (usize, usize) {
    (plan.legs.len(), plan.arms.len())
}

#[test]
fn supports_survive_their_encoding() {
    for (choices, code) in on_two_and_four(TrameChoices::default(), Shape::default())
        .iter()
        .zip([1, 2])
    {
        let bytes = choices.encode();
        assert_eq!(bytes[18], code);
        assert_eq!(bytes[..18], TrameChoices::default().encode()[..18]);
        assert_eq!(TrameChoices::decode(&bytes), Some(*choices));
    }
}

/// Règle 1 : quatre pattes sur un corps qui en a quatre, c'est le corps hérité, octet pour octet.
#[test]
fn four_legs_on_four_legs_change_nothing() {
    for cell in cells_by_family(2) {
        let heir = families::heir(&cell).unwrap().1;
        let [_, four] = on_two_and_four(TrameChoices::default(), Shape::default());
        let same = encode(&compose(&cell, &four).unwrap()) == encode(&heir);
        assert_eq!(same, Capabilities::of(&heir).ground.legs == 4);
    }
}

/// Règles 2, 3, 5, 6 et 7 : sur les quatre familles, toute queue et un échantillon de façons.
#[test]
fn every_support_carries_its_body() {
    let shapes = every_shape();
    let (mut low, mut refused) = (0, 0);
    for (i, cell) in cells_by_family(2).iter().enumerate() {
        let heir = families::heir(cell).unwrap().1;
        let step = if i % 2 == 0 { 311 } else { 613 };
        for shape in shapes.iter().step_by(step) {
            for choices in every_tail()
                .into_iter()
                .flat_map(|tail| on_two_and_four(tail, *shape))
            {
                let told = format!("cell {i} {choices:?}");
                let made = compose_kept(cell, &choices);
                // Seul refus connu : deux pattes et une queue basse, qui traînerait.
                let dragging = choices.supports == Some(Supports::Biped)
                    && choices.carriage == Some(Carriage::Low);
                low += u32::from(dragging);
                if dragging && made == Err(RecipeError::BadTail) {
                    refused += 1;
                    continue;
                }
                let (body, ranks) = made.expect(&told);
                if choices.tail.is_none() {
                    assert_eq!(encode(&body), encode(&compose(cell, &choices).unwrap()));
                }
                let supports = choices.supports.unwrap();
                let g = Capabilities::of(&body).ground;
                assert_eq!(g.legs, supports.legs(), "{told}");
                assert!(!g.fragile && g.sprint_mm_s > g.walk_mm_s, "{told} {g:?}");
                let off = off_balance(&body, supports).expect(&told);
                assert!(
                    supports == Supports::Quadruped || off < 25,
                    "{told}: {off} mm"
                );

                // Les pattes de la règle sont celles de la pose, et les bras n'en sont pas.
                let plan = BodyPlan::read(&body, &creature_mesh::Skeleton::of(&body)).unwrap();
                let (legs, arms) = limbs_of(&plan);
                assert_eq!(legs as u32, supports.legs(), "{told}");
                let armed = supports == Supports::Biped && plan.wings.is_empty();
                assert_eq!(arms, if armed { 2 } else { 0 }, "{told}");

                // Chaque os gardé est le même genre d'os, et les pièces sont sur le leur.
                for (s, rank) in body.segments().iter().zip(&ranks) {
                    let Some(rank) = rank else { continue };
                    let was = heir.segments()[usize::from(*rank)];
                    assert_eq!(s.kind, was.kind, "{told}");
                }
                let own = |r: &Recipe, ranks: &dyn Fn(u8) -> u8| {
                    let mut places: Vec<_> = (r.parts().iter())
                        .map(|p| (ranks(p.place.segment), p.place.attach, p.place.angle))
                        .collect();
                    places.sort_unstable();
                    places
                };
                let back = |segment: u8| ranks[usize::from(segment)].expect(&told);
                assert_eq!(own(&body, &back), own(&heir, &|s| s), "{told}");
            }
        }
    }
    println!("queue basse refusée au bipède : {refused} sur {low}");
    assert!(refused * 3 < low, "{refused} of {low}");
}

/// Règle 7 : une place choisie sur le corps hérité, ou sur le corps rendu, garde son os.
#[test]
fn chosen_places_outlive_the_supports() {
    for cell in cells_by_family(1) {
        let heir = families::heir(&cell).unwrap().1;
        for choices in on_two_and_four(TrameChoices::default(), Shape::default()) {
            let (body, ranks) = compose_kept(&cell, &choices).unwrap();
            let seen = creature_core::trame_spots(&body, PartKind::Eye);
            let shown = seen.iter().step_by(97).map(|spot| {
                let segment = ranks[usize::from(spot.place.segment)].unwrap();
                Place {
                    segment,
                    ..spot.place
                }
            });
            let before = creature_core::trame_spots(&heir, PartKind::Eye);
            for place in shown.chain(before.iter().step_by(97).map(|s| s.place)) {
                let placed = TrameChoices {
                    eyes: Some(place),
                    eye_pairs: 2,
                    ..choices
                };
                let (body, ranks) = compose_kept(&cell, &placed).unwrap();
                // La paire ajoutée est la plus petite.
                let eyes = body.parts().iter().filter(|p| p.kind == PartKind::Eye);
                let eye = eyes.min_by_key(|p| p.size).unwrap().place;
                assert_eq!(ranks[usize::from(eye.segment)], Some(place.segment));
            }
        }
    }
}

/// Vingt générations plus loin, un bras reste un bras.
#[test]
fn arms_never_reach_the_ground_over_generations() {
    let runs = Habits {
        run: 9,
        ..Default::default()
    };
    for (i, cell) in cells_by_family(1).iter().enumerate() {
        let [two, _] = on_two_and_four(TrameChoices::default(), Shape::default());
        for lineage in 0..3 {
            let mut body = compose(cell, &two).unwrap();
            for age in 0..20u64 {
                let young = litter(&body, runs, age * 31 + lineage);
                let told = format!("family {i}, lineage {lineage}, age {age}");
                for one in &young {
                    let legs = Capabilities::of(&one.recipe).ground.legs;
                    assert_eq!(legs, 2, "{told} {:?}", one.nature);
                }
                let Some(next) = young.get(lineage as usize % young.len().max(1)) else {
                    break;
                };
                body = next.recipe.clone();
            }
        }
    }
}

/// Décision 330 : ce que le crâne ne montre pas ne compte pas. La fente et la bouche comptée grandissent ensemble
/// jusqu'au plafond de la tête, et s'y arrêtent ensemble.
#[test]
fn a_mouth_counts_as_far_as_the_skull_shows_it() {
    let cell = presets::player();
    let heir = families::heir(&cell).unwrap().1;
    let mouth = |of: &Recipe| {
        let found = of.parts().iter().find(|p| p.kind == PartKind::Mouth);
        found.unwrap().size
    };
    let of = |mouth_size, head: Option<HeadType>| {
        let choices = TrameChoices {
            mouth_size,
            diet: head.map(HeadType::diet),
            head,
            ..Default::default()
        };
        compose(&cell, &choices).unwrap()
    };
    assert_eq!(mouth_most(&heir, &of(100, None)), 140);
    for size in [60, 80, 100, 120, 140] {
        // Sous le plafond, rien n'est retiré de la taille choisie.
        let wanted = u32::from(mouth(&heir)) * u32::from(size) / 100;
        assert!(u32::from(mouth(&of(size, None))).abs_diff(wanted) <= 1);
    }
    // Un corps gardé à 160 % est ramené au plafond, à toutes les tailles de corps, et l'écran dit ce plafond.
    for size in notches(Size::ALL) {
        let at = |mouth_size| {
            let shape = Shape {
                size,
                ..Shape::default()
            };
            let choices = TrameChoices {
                shape,
                mouth_size,
                ..Default::default()
            };
            compose(&cell, &choices).unwrap()
        };
        let most = mouth_most(&heir, &at(100));
        assert!(most.abs_diff(140) <= 1, "{size:?}: {most}");
        assert!(mouth(&at(160)).abs_diff(mouth(&at(most))) <= 2, "{size:?}");
    }

    let pattern = Pattern {
        feed: 0.037,
        kill: 0.0605,
        axis: 1.0,
        steps: 1,
        seed: 3,
    };
    let slit = |size| {
        let grown = build(&of(size, None), Quality::Preview).unwrap();
        let dressed = dress(grown, &pattern);
        (dressed.mouth[2], dressed.smile[1])
    };
    let [small, own, full, past] = [60, 100, 140, 160].map(slit);
    assert!(
        small.0 < own.0 && own.0 < full.0,
        "{small:?} {own:?} {full:?}"
    );
    assert!((own.1 - 0.71).abs() < 0.02, "{own:?}");
    assert!(full.1 > 0.98 && past.1 <= 1.0, "{full:?} {past:?}");

    let bite = |body: &Recipe| Capabilities::of(body).senses.bite_pm;
    assert!(bite(&of(60, None)) < bite(&of(100, None)));
    assert!(bite(&of(100, None)) < bite(&of(140, None)));
    // Une recette plus grande que son plafond, venue d'ailleurs, mord comme lui.
    let full = of(160, None);
    let mut parts = full.parts().to_vec();
    (parts.iter_mut().filter(|p| p.kind == PartKind::Mouth)).for_each(|p| p.size = p.size * 3 / 2);
    let wider = Recipe::with_parts(full.segments().to_vec(), parts, full.diet());
    let wider = wider.unwrap().with_head(full.head());
    assert_eq!(bite(&wider), bite(&full));
    for kind in HeadType::ALL {
        let most = mouth_most(&heir, &of(100, Some(*kind)));
        assert!((60..=160).contains(&most), "{kind:?} {most}");
        println!("{kind:?}: {most}");
    }
}
