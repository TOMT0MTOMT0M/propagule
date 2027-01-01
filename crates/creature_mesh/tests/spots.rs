//! Pose libre des yeux et de la bouche (D6) : la zone, la grille, la peau et les sens.

use creature_core::cell::{presets, random_cell, CellRecipe};
use creature_core::part::worn;
use creature_core::senses::{gaze, on_skull};
use creature_core::trame::seat;
use creature_core::{
    trame_lines, trame_spots, Capabilities, Layout, Part, PartKind, Place, Recipe, RecipeError,
    Senses,
};
use creature_mesh::glam::Vec3;
use creature_mesh::rig::{Ability, BodyPlan, Flesh as RigFlesh, Glance, Motion, Reach, Rig};
use creature_mesh::shape::shaped;
use creature_mesh::trame::skin_spots;
use creature_mesh::{
    build, compose, families, grow, Brawn, CreatureMesh, Flesh, Legs, Pattern, Quality, Shape,
    Size, Skeleton, TrameChoices,
};
use std::sync::Arc;

const KINDS: [PartKind; 2] = [PartKind::Eye, PartKind::Mouth];

/// Une cellule étirée, comme le hasard n'en donne presque jamais : elle mène au chapelet.
fn slender() -> CellRecipe {
    let half = [
        255, 250, 236, 215, 190, 165, 144, 130, 126, 130, 144, 165, 190, 215, 236, 250, 255,
    ];
    let rim = std::array::from_fn(|i: usize| half[i.min(32 - i)]);
    CellRecipe::new(rim, presets::player().organelles().to_vec()).unwrap()
}

/// Une cellule par famille, dans l'ordre de `families::all`.
fn cells() -> [CellRecipe; 4] {
    let pool: Vec<CellRecipe> = std::iter::once(presets::player())
        .chain((0..12).map(random_cell))
        .chain([slender()])
        .collect();
    std::array::from_fn(|family| {
        let own = |c: &&CellRecipe| families::heir(c).unwrap().0 == family;
        pool.iter().find(own).unwrap().clone()
    })
}

/// Le corps hérité, puis les extrêmes des choix du squelette et de la chair.
fn shapes() -> Vec<Shape> {
    let mut out = vec![Shape::default()];
    for size in [1, 3].map(Size::from_code) {
        for flesh in [1, 3].map(Flesh::from_code) {
            for (legs, brawn) in [(1, 3), (3, 1)] {
                out.push(Shape {
                    size,
                    flesh,
                    legs: Legs::from_code(legs),
                    brawn: Brawn::from_code(brawn),
                    ..Shape::default()
                });
            }
        }
    }
    out
}

fn with(kind: PartKind, place: Place, shape: Shape) -> TrameChoices {
    let mut choices = TrameChoices {
        shape,
        ..Default::default()
    };
    match kind {
        PartKind::Mouth => choices.mouth = Some(place),
        // Sur un crâne, seule la seconde paire se place.
        _ => (choices.eyes, choices.eye_pairs) = (Some(place), 2),
    }
    choices
}

fn senses(cell: &CellRecipe, kind: PartKind, place: Place) -> Senses {
    if kind == PartKind::Mouth {
        return Capabilities::of(&compose(cell, &with(kind, place, Shape::default())).unwrap())
            .senses;
    }
    // Ces yeux seuls : La Trame, elle, garde toujours la paire des orbites d'un crâne.
    let heir = families::heir(cell).unwrap().1;
    let eye = Part {
        kind,
        place,
        size: 30,
        mirrored: true,
    };
    let rest = heir.parts().iter().filter(|p| p.kind != kind).copied();
    let body = heir.remade(heir.segments().to_vec(), rest.chain([eye]).collect());
    Capabilities::of(&body.unwrap()).senses
}

/// Les lignes de l'éditeur, sur les quatre corps hérités. Celles de l'Éventail suivent son crâne et s'interrompent à
/// ses orbites. Une empreinte par corps : le crâne d'un seul ne cache pas un autre qui bouge.
#[test]
fn trame_lines_are_pinned() {
    let hashes = cells().map(|cell| {
        let mut hash = 0xcbf2_9ce4_8422_2325u64;
        let heir = families::heir(&cell).unwrap().1;
        for shape in shapes() {
            for line in trame_lines(&shaped(&heir, &shape).unwrap()) {
                for p in &line.points {
                    let place = [p.place.segment, p.place.attach, p.place.angle];
                    let told = p.position.into_iter().chain(place.map(i32::from));
                    for word in told {
                        hash = (hash ^ u64::from(word as u32)).wrapping_mul(0x0100_0000_01b3);
                    }
                }
            }
        }
        hash
    });
    let pinned = [
        0xa869_150f_59c4_248b,
        0x594a_3a07_7b81_78e8,
        0x608d_b783_4bb2_d3eb,
        0x3586_899a_fe09_0933,
    ];
    assert_eq!(hashes, pinned, "{hashes:#018x?}");
}

/// Le bord avant du tronc : le premier os de la grille qui n'est ni la tête ni le cou.
fn chest(body: &Recipe) -> u8 {
    trame_spots(body, PartKind::Eye)
        .last()
        .unwrap()
        .place
        .segment
}

#[test]
fn every_offered_place_is_accepted_whatever_the_skeleton() {
    for cell in &cells() {
        let heir = families::heir(cell).unwrap().1;
        for shape in shapes() {
            let body = shaped(&heir, &shape).unwrap();
            for kind in KINDS {
                let spots = trame_spots(&body, kind);
                assert!((30..2_000).contains(&spots.len()), "{}", spots.len());
                assert_eq!(spots, trame_spots(&body, kind));
                for spot in &spots {
                    assert_eq!(seat(&body, kind, spot.place), Some(spot.place));
                }
                for spot in spots.iter().step_by(17) {
                    let made = compose(cell, &with(kind, spot.place, shape)).unwrap();
                    let of_kind = |p: &&Part| p.kind == kind && p.place == spot.place;
                    let part = made
                        .parts()
                        .iter()
                        .find(of_kind)
                        .expect("at the place shown");
                    assert_eq!(part.mirrored, kind == PartKind::Eye && !spot.median);
                }
            }
        }
    }
}

#[test]
fn places_outside_the_zones_are_refused() {
    for cell in &cells() {
        let body = families::heir(cell).unwrap().1;
        let refused = |kind, segment, attach, angle| {
            let place = Place {
                segment,
                attach,
                angle,
            };
            let made = compose(cell, &with(kind, place, Shape::default()));
            assert_eq!(made, Err(RecipeError::OffTrame { kind }), "{place:?}");
        };
        let (head, chest) = (trame_lines(&body)[0].points[0].place.segment, chest(&body));
        // Ventre, puis arrière du tronc, puis les deux yeux d'une paire au bout du museau.
        refused(PartKind::Eye, head, 100, 128);
        refused(PartKind::Eye, chest, 200, 110);
        refused(PartKind::Eye, chest, 40, 40);
        refused(PartKind::Eye, head, 255, 40);
        // Bouche sur le flanc, sur le dos, derrière la poitrine, sur un membre.
        refused(PartKind::Mouth, head, 100, 64);
        refused(PartKind::Mouth, chest, 200, 0);
        refused(PartKind::Mouth, chest, 40, 128);
        refused(PartKind::Mouth, body.segments().len() as u8 - 1, 200, 128);
    }
}

/// L'attache 255 du tronc n'est pas le bout du museau, et une bouche sous le tronc reste une bouche.
#[test]
fn senses_hold_away_from_the_head() {
    for (family, cell) in cells().iter().enumerate() {
        let body = families::heir(cell).unwrap().1;
        let (head, chest) = (trame_lines(&body)[0].points[0].place.segment, chest(&body));
        let eyes = |segment, attach| {
            let place = Place {
                segment,
                attach,
                angle: 48,
            };
            senses(cell, PartKind::Eye, place)
        };
        let (front, back) = (eyes(head, 200), eyes(chest, 255));
        let told = format!("family {family}: {front:?} {back:?}");
        assert!(front.overlap_deg >= 85, "{told}");
        assert!(back.overlap_deg <= 40, "{told}");
        assert!(back.field_deg > 0 && back.eye_height_mm > 0, "{told}");

        let mouth = |segment, attach| {
            let place = Place {
                segment,
                attach,
                angle: 128,
            };
            senses(cell, PartKind::Mouth, place)
        };
        let (snout, belly) = (mouth(head, 255), mouth(chest, 100));
        let told = format!("family {family}: {snout:?} {belly:?}");
        assert!(belly.mouth_reach_mm < snout.mouth_reach_mm, "{told}");
        assert!(snout.head_down && !belly.head_down, "{told}");
        assert!(belly.bite_pm > 0, "{told}");
    }
}

fn to_segment(p: Vec3, a: Vec3, b: Vec3) -> f32 {
    let way = b - a;
    let t = (p - a).dot(way) / way.length_squared().max(1e-12);
    p.distance(a + way * t.clamp(0.0, 1.0))
}

/// Distance d'un point au maillage.
fn gap(mesh: &CreatureMesh, p: Vec3) -> f32 {
    let near = |t: &[u32]| {
        let [a, b, c] = [0, 1, 2].map(|k| mesh.positions[t[k] as usize]);
        let edges = to_segment(p, a, b)
            .min(to_segment(p, b, c))
            .min(to_segment(p, c, a));
        let way = (b - a).cross(c - a).normalize_or_zero();
        let flat = p - way * (p - a).dot(way);
        let inside = |a: Vec3, b: Vec3| (b - a).cross(flat - a).dot(way) >= 0.0;
        if inside(a, b) && inside(b, c) && inside(c, a) {
            edges.min((p - a).dot(way).abs())
        } else {
            edges
        }
    };
    let triangles = mesh.indices.chunks(3);
    triangles.map(near).fold(f32::MAX, f32::min)
}

/// Les places projetées sont sur la peau, et l'œil se pose là où l'écran l'a montré.
#[test]
fn projected_places_lie_on_the_skin() {
    let plain = Pattern {
        feed: 0.037,
        kill: 0.0605,
        axis: 1.0,
        steps: 1,
        seed: 3,
    };
    for (family, cell) in cells().iter().enumerate() {
        let body = families::heir(cell).unwrap().1;
        let mesh = build(&body, Quality::Baked).unwrap();
        let hip = mesh.skeleton.ground_lift();
        for kind in KINDS {
            let spots = trame_spots(&body, kind);
            let skin = skin_spots(&mesh, &spots);
            assert_eq!(skin.len(), spots.len());
            let kept = skin.iter().flatten().count();
            assert!(kept * 2 > spots.len(), "{family} {kind:?}: {kept}");
            let mut far = 0;
            for spot in skin.iter().flatten().step_by(5) {
                assert!((spot.normal.length() - 1.0).abs() < 1e-3);
                let off = gap(&mesh, spot.position);
                assert!(off < 0.05 * hip, "{family} {kind:?}: {off}");
                far += usize::from(off > 0.01_f32.max(0.03 * hip));
            }
            assert!(far * 100 <= kept / 5, "{family} {kind:?}: {far} of {kept}");
        }
        // L'œil posé par la peau (`dress`), contre la place montrée à l'écran.
        let own = worn(&body, &Layout::of(&body));
        let size = own.iter().find(|p| p.kind == PartKind::Eye).unwrap().size;
        let mesh = build(&body, Quality::Preview).unwrap();
        let spots = trame_spots(&body, PartKind::Eye);
        let skin = skin_spots(&mesh, &spots);
        let grown = grow(mesh, &plain);
        let shown = spots.iter().zip(skin).filter_map(|(s, k)| Some((s, k?)));
        let layout = Layout::of(&body);
        for (spot, skin) in shown.step_by(17) {
            let eye = Part {
                kind: PartKind::Eye,
                place: spot.place,
                size,
                mirrored: !spot.median,
            };
            // Sur un crâne, la première paire reste dans les orbites.
            let orbits = (body.head()).and_then(|_| own.iter().find(|p| p.kind == PartKind::Eye));
            let parts: Vec<Part> = orbits.copied().into_iter().chain([eye]).collect();
            let eyes = grown
                .wear(&parts)
                .eyes
                .split_off(if orbits.is_some() { 2 } else { 0 });
            // Le globe s'enfonce de 35 % de son rayon sous la peau, de 55 % sous les paupières fines d'un crâne.
            let sunk = if orbits.is_some() { 0.55 } else { 0.35 };
            let hit = eyes[0].center + eyes[0].out * eyes[0].radius * sunk;
            let miss = hit.distance(skin.position);
            assert!(miss < 0.005, "{family} {:?}: {miss}", spot.place);
            // L'œil regarde où les sens le disent : à 65° près sur la tête, 15° ailleurs.
            let look = Vec3::from(gaze(&layout, spot.place).map(|c| c as f32));
            let off = look.angle_between(eyes[0].out).to_degrees();
            let slack = if on_skull(&layout, spot.place) {
                65.2
            } else {
                15.2
            };
            assert!(off < slack, "{family} {:?}: {off}", spot.place);
            assert_eq!(eyes.len(), if spot.median { 1 } else { 2 });
            if let Some(twin) = eyes.get(1) {
                let mirror = Vec3::new(-1.0, 1.0, 1.0);
                assert_eq!(twin.center, eyes[0].center * mirror);
                assert_eq!(twin.out, eyes[0].out * mirror);
            }
        }
    }
}

/// Le geste de manger trouve l'os qui porte la bouche, même sous la poitrine.
#[test]
fn a_mouth_under_the_trunk_still_reaches() {
    for (family, cell) in cells().iter().enumerate() {
        let body = families::heir(cell).unwrap().1;
        let spots = trame_spots(&body, PartKind::Mouth);
        // La poitrine, la gorge, le museau.
        for spot in [spots[spots.len() - 1], spots[spots.len() / 2], spots[0]] {
            let recipe = compose(cell, &with(PartKind::Mouth, spot.place, Shape::default()));
            let recipe = recipe.unwrap();
            let skeleton = Skeleton::of(&recipe);
            let bone = (skeleton.bones.iter())
                .position(|b| b.source == usize::from(spot.place.segment))
                .unwrap();
            let plan = BodyPlan::read(&recipe, &skeleton).unwrap();
            let able = Ability::of(&Capabilities::of(&recipe));
            let arm =
                Vec3::from(spot.position.map(|c| c as f32 * 0.001)) - skeleton.bones[bone].head;
            let rest = plan.bones[bone].head + arm;
            let capsules = RigFlesh::bare(&plan);
            let mut rig = Rig::new(Arc::new(plan), able, capsules).unwrap();
            let motion = Motion {
                breath: 1.0,
                ..Motion::default()
            };
            let mut floor = |from: Vec3, _: Vec3| Some((Vec3::new(from.x, 0.0, from.z), Vec3::Y));
            let mut whim = || Glance {
                pause: 0.4,
                to: [0.3, -0.1],
            };
            rig.reset(&motion, &mut floor);
            rig.reach(Reach {
                rest,
                bone: Some(bone),
                target: Some(Vec3::new(0.0, 0.0, rest.z)),
                weight: 1.0,
                ..Reach::default()
            });
            for _ in 0..200 {
                rig.advance(&motion, 1.0 / 60.0, None, &mut floor, &mut whim);
                assert!(rig.pose().iter().all(|p| p.origin.is_finite()));
            }
            let (at, _) = rig.mouth();
            assert!(at.y < 0.6 * rest.y, "{family} {:?}: {at}", spot.place);
        }
    }
}
