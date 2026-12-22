use creature_core::{random_recipe, Profile, Recipe};
use creature_mesh::glam::{Quat, Vec3};
use creature_mesh::{build, CreatureMesh, Quality};
use std::collections::HashMap;

/// 200 recettes : 100 corps crédibles, 100 extrêmes.
fn corpus() -> impl Iterator<Item = (String, Recipe)> {
    (0..200).map(|seed| {
        let profile = if seed % 2 == 0 {
            Profile::Plausible
        } else {
            Profile::Extreme
        };
        (
            format!("{profile:?} seed {seed}"),
            random_recipe(seed, profile),
        )
    })
}

/// Chaque arête orientée doit avoir autant de voisines dans l'autre sens : pas de trou, et des
/// faces toutes orientées pareil.
fn assert_closed(mesh: &CreatureMesh, name: &str) {
    let mut balance: HashMap<(u32, u32), i32> = HashMap::new();
    for t in mesh.indices.as_chunks::<3>().0 {
        for (a, b) in [(t[0], t[1]), (t[1], t[2]), (t[2], t[0])] {
            *balance.entry((a.min(b), a.max(b))).or_default() += if a < b { 1 } else { -1 };
        }
    }
    let open = balance.values().filter(|b| **b != 0).count();
    assert_eq!(open, 0, "{name}: {open} open edges");
}

fn signed_volume(mesh: &CreatureMesh) -> f32 {
    let tetra = |t: &[u32; 3]| {
        let [a, b, c] = t.map(|i| mesh.positions[i as usize]);
        a.dot(b.cross(c)) / 6.0
    };
    mesh.indices.as_chunks::<3>().0.iter().map(tetra).sum()
}

fn assert_sound(mesh: &CreatureMesh, name: &str) {
    let count = mesh.positions.len();
    assert!(
        mesh.triangle_count() > 100,
        "{name}: {} triangles",
        mesh.triangle_count()
    );
    assert_eq!(
        (mesh.normals.len(), mesh.weights.len()),
        (count, count),
        "{name}"
    );
    assert!(
        mesh.indices.iter().all(|i| (*i as usize) < count),
        "{name}: bad index"
    );
    assert_closed(mesh, name);
    assert!(signed_volume(mesh) > 0.0, "{name}: inside out");

    for ((p, n), w) in mesh.positions.iter().zip(&mesh.normals).zip(&mesh.weights) {
        assert!(p.is_finite() && n.is_finite(), "{name}: {p} {n}");
        assert!((n.length() - 1.0).abs() < 1e-3, "{name}: normal {n}");
        assert!(
            w.weights.iter().all(|w| (0.0..=1.0).contains(w)),
            "{name}: {w:?}"
        );
        assert!(
            (w.weights.iter().sum::<f32>() - 1.0).abs() < 1e-5,
            "{name}: {w:?}"
        );
        assert!(w.weights[0] >= 0.25, "{name}: {w:?}");
        assert!(
            w.iter().all(|(b, _)| b < mesh.skeleton.bones.len()),
            "{name}: {w:?}"
        );
    }
}

/// Chaque os doit être recouvert de peau : aucun membre fin n'a glissé entre les points.
fn assert_every_bone_has_skin(mesh: &CreatureMesh, name: &str) {
    for (i, bone) in mesh.skeleton.bones.iter().enumerate() {
        let reach = bone.radius_tail.max(mesh.grid.step) * 1.2 + mesh.grid.step * 2.0;
        let covered = mesh.positions.iter().any(|p| p.distance(bone.tail) < reach);
        let buried = mesh.skeleton.bones.iter().enumerate().any(|(j, other)| {
            let axis = other.tail - other.head;
            let t = ((bone.tail - other.head).dot(axis) / axis.length_squared()).clamp(0.0, 1.0);
            let radius = other.radius_head + (other.radius_tail - other.radius_head) * t;
            // Un os court et très conique tient tout entier dans sa plus grosse sphère.
            let swallowed = bone.tail.distance(bone.head) + bone.radius_tail <= bone.radius_head;
            swallowed || (i != j && bone.tail.distance(other.head + axis * t) < radius)
        });
        assert!(covered || buried, "{name}: bone {i} has no skin");
    }
}

#[test]
fn preview_corpus_is_sound() {
    for (name, recipe) in corpus() {
        let mesh = build(&recipe, Quality::Preview).unwrap();
        assert_sound(&mesh, &name);
        assert_every_bone_has_skin(&mesh, &name);
    }
}

#[test]
fn baked_corpus_is_sound() {
    // Long sans optimisation : on répartit le corpus sur plusieurs fils.
    let corpus: Vec<_> = corpus().collect();
    std::thread::scope(|scope| {
        for part in corpus.chunks(corpus.len().div_ceil(8)) {
            scope.spawn(move || {
                for (name, recipe) in part {
                    assert_sound(&build(recipe, Quality::Baked).unwrap(), name);
                }
            });
        }
    });
}

#[test]
fn baked_is_finer_than_preview() {
    let recipe = random_recipe(2, Profile::Plausible);
    let preview = build(&recipe, Quality::Preview).unwrap();
    let baked = build(&recipe, Quality::Baked).unwrap();
    assert!(baked.triangle_count() > 3 * preview.triangle_count());
}

#[test]
fn skin_follows_the_bones() {
    let recipe = random_recipe(2, Profile::Plausible);
    let mesh = build(&recipe, Quality::Preview).unwrap();
    let bones = &mesh.skeleton.bones;
    let mut rotations = vec![Quat::IDENTITY; bones.len()];

    // La pose de repos ne déplace rien.
    let rest = mesh.deform(&mesh.skeleton.skinning_matrices(&rotations));
    for (a, b) in rest.iter().zip(&mesh.positions) {
        assert!(a.distance(*b) < 1e-4, "{a} {b}");
    }

    // Plier un os terminal déplace sa peau, et rien au-delà de deux articulations.
    let tip = bones.len() - 1;
    rotations[tip] = Quat::from_rotation_x(0.8);
    let matrices = mesh.skeleton.skinning_matrices(&rotations);
    let bent = mesh.deform(&matrices);
    let mut moved = 0;
    for ((a, b), w) in bent.iter().zip(&mesh.positions).zip(&mesh.weights) {
        let weight: f32 = w.iter().filter(|(b, _)| *b == tip).map(|(_, w)| w).sum();
        let expected = *b + (matrices[tip].transform_point3(*b) - *b) * weight;
        assert!(a.distance(expected) < 1e-4);
        moved += usize::from(weight > 0.5);
    }
    assert!(moved > 10, "only {moved} vertices follow the tip bone");
    let posed_tail = matrices[tip].transform_point3(bones[tip].tail);
    assert!(posed_tail.distance(bones[tip].tail) > 0.01);
}

#[test]
fn normals_point_outwards() {
    let mesh = build(&random_recipe(4, Profile::Plausible), Quality::Baked).unwrap();
    let mut faces = vec![Vec3::ZERO; mesh.positions.len()];
    for t in mesh.indices.as_chunks::<3>().0 {
        let [a, b, c] = t.map(|i| mesh.positions[i as usize]);
        t.iter()
            .for_each(|i| faces[*i as usize] += (b - a).cross(c - a));
    }
    let agree = faces
        .iter()
        .zip(&mesh.normals)
        .filter(|(f, n)| f.dot(**n) > 0.0)
        .count();
    assert!(
        agree * 1000 >= faces.len() * 995,
        "{agree} of {}",
        faces.len()
    );
}
