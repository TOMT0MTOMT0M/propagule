//! Les têtes de mammifère : là où il en faut une, et nulle part ailleurs.

use creature_core::{Recipe, SplitMix64};
use creature_mesh::fauna::{hunter_body, species_body, HunterKind, SpeciesTraits};
use creature_mesh::field::Field;
use creature_mesh::glam::Vec3;
use creature_mesh::heads::Face;
use creature_mesh::skeleton::Skeleton;
use creature_mesh::{
    anatomy, build_with_head, dress, families, mammals, HeadKind, Pattern, Quality,
};

const KINDS: [HeadKind; 5] = [
    HeadKind::Grazer,
    HeadKind::Carnivore,
    HeadKind::Rodent,
    HeadKind::Insectivore,
    HeadKind::Omnivore,
];

fn species(seed: u64) -> Recipe {
    let mut rng = SplitMix64::new(seed);
    let mut gene = |hi: i32| rng.range(0, hi) as u8;
    let traits = SpeciesTraits {
        size: gene(40),
        speed: gene(63),
        defence: gene(63),
        tempo: gene(31),
        flesh: gene(64),
        light: gene(100),
    };
    species_body(&traits, seed)
}

/// Tige à œil, étoile, mât, bouclier : ces avants gardent leur forme, quel que soit le régime.
#[test]
fn headless_fronts_never_change() {
    let mut bodies: Vec<(String, Recipe)> = families::all()
        .unwrap()
        .into_iter()
        .enumerate()
        .map(|(i, body)| (format!("player {i}"), body))
        .collect();
    for seed in 0..200 {
        bodies.push((format!("species {seed}"), species(seed)));
        for kind in HunterKind::ALL {
            let body = hunter_body(kind, seed, 6_000, 13_000);
            bodies.push((format!("{kind:?} {seed}"), body));
        }
    }
    let shape = |skeleton: &Skeleton| {
        let pieces = anatomy::pieces(skeleton, 0.0);
        format!("{pieces:?} {:?}", anatomy::horns(skeleton).len())
    };
    let mut wrong = Vec::new();
    for (name, body) in bodies {
        let mut skeleton = Skeleton::of(&body);
        skeleton.head = None;
        let before = shape(&skeleton);
        for kind in KINDS {
            skeleton.head = Some(Face { kind, eye: None });
            if shape(&skeleton) != before {
                wrong.push(format!("{name} {kind:?}"));
            }
        }
    }
    assert!(wrong.is_empty(), "{} changed: {wrong:?}", wrong.len());
}

#[test]
fn face_sits_on_the_skin() {
    let quiet = Pattern {
        feed: 0.03,
        kill: 0.06,
        axis: 1.0,
        steps: 1,
        seed: 1,
    };
    let bust = mammals::bust().unwrap();
    for kind in KINDS {
        let mesh = build_with_head(&bust, kind, Quality::Baked).unwrap();
        let skin = Field::new(&anatomy::pieces(&mesh.skeleton, 0.0), 0.0);
        let teeth = mesh.horn.len();
        let toothed = matches!(kind, HeadKind::Rodent | HeadKind::Carnivore);
        assert_eq!(teeth > 0, toothed, "{kind:?}: {teeth} tooth vertices");
        let dressed = dress(mesh, &quiet);
        let [left, right] = dressed.eyes.as_slice() else {
            panic!("{kind:?}: {} eyes", dressed.eyes.len());
        };
        let mirrored = right.center * Vec3::new(-1.0, 1.0, 1.0);
        assert!(
            left.center.distance(mirrored) < 1e-3,
            "{kind:?}: crooked eyes"
        );
        let deep = skin.value(left.center) / left.radius;
        assert!(
            (-1.0..0.6).contains(&deep),
            "{kind:?}: eye {deep} radii out"
        );
        let [x, y, z, radius] = dressed.nostril;
        let out = skin.value(Vec3::new(x, y, z)).abs();
        assert!(out < 2.0 * radius, "{kind:?}: nostril {out} m off the skin");
    }
}
