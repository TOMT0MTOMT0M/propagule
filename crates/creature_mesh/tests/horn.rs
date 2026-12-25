//! La corne cousue à la peau : fermée, tournée vers dehors, enfouie à la base, jamais sous le sol.

use creature_core::tissue::Foot;
use creature_core::Recipe;
use creature_mesh::anatomy;
use creature_mesh::field::Field;
use creature_mesh::glam::Vec3;
use creature_mesh::{build, mammals, CreatureMesh, Quality};
use std::collections::HashMap;

fn bodies() -> [(&'static str, Recipe); 4] {
    [
        ("runner", mammals::runner().unwrap()),
        ("heavy", mammals::heavy().unwrap()),
        ("stalker", mammals::stalker().unwrap()),
        ("digger", mammals::digger().unwrap()),
    ]
}

/// Six fois le volume enfermé par les triangles de corne, et combien de fois sert chaque arête.
fn shells(mesh: &CreatureMesh) -> (f32, HashMap<(u32, u32), i32>) {
    let mut volume = 0.0;
    let mut edges = HashMap::new();
    for t in mesh.indices.as_chunks::<3>().0 {
        let inside = t.map(|i| mesh.horn.contains(&(i as usize)));
        assert!(
            inside == [true; 3] || inside == [false; 3],
            "skin and horn share a face"
        );
        if !inside[0] {
            continue;
        }
        let [a, b, c] = t.map(|i| mesh.positions[i as usize] - mesh.positions[mesh.horn.start]);
        volume += a.dot(b.cross(c));
        for (a, b) in [(t[0], t[1]), (t[1], t[2]), (t[2], t[0])] {
            *edges.entry((a, b)).or_insert(0) += 1;
        }
    }
    (volume, edges)
}

#[test]
fn horn_is_closed_outward_and_rooted_in_the_flesh() {
    for (name, recipe) in bodies() {
        for quality in [Quality::Preview, Quality::Baked] {
            let mesh = build(&recipe, quality).unwrap();
            assert!(!mesh.horn.is_empty(), "{name}: no horn");
            assert_eq!(mesh.horn.end, mesh.positions.len(), "{name}");
            let (volume, edges) = shells(&mesh);
            assert!(volume > 0.0, "{name}: horn is inside out");
            let paired =
                |((a, b), n): (&(u32, u32), &i32)| *n == 1 && edges.contains_key(&(*b, *a));
            assert!(edges.iter().all(paired), "{name}: open horn");
            let sole = -mesh.skeleton.ground_lift() - 0.002;
            let low = mesh.horn.clone().map(|i| mesh.positions[i].y);
            assert!(
                low.fold(f32::MAX, f32::min) > sole,
                "{name}: horn below the sole"
            );
        }
        let mesh = build(&recipe, Quality::Preview).unwrap();
        let flesh = Field::new(&anatomy::pieces(&mesh.skeleton, 0.0), 0.0);
        for horn in anatomy::horns(&mesh.skeleton) {
            let base = horn.rings[0];
            let deep = flesh.value(base.at);
            assert!(deep < 0.0, "{name}: horn base {deep} m out of the skin");
        }
    }
}

/// La copie reflétée porte la même corne, au signe de l'écart près.
#[test]
fn horn_is_symmetrical() {
    for (name, recipe) in bodies() {
        let mesh = build(&recipe, Quality::Preview).unwrap();
        let points = &mesh.positions[mesh.horn.clone()];
        for p in points {
            let twin = Vec3::new(-p.x, p.y, p.z);
            let gap = points
                .iter()
                .map(|q| q.distance(twin))
                .fold(f32::MAX, f32::min);
            assert!(gap < 2e-3, "{name}: {p} has no twin, {gap}");
        }
    }
}

/// Le gène décide : pas de griffes écrites, pas de griffes ; un sabot reste un sabot.
#[test]
fn a_foot_without_the_claw_gene_has_none() {
    for (name, recipe) in bodies() {
        let mut segments = recipe.segments().to_vec();
        segments.iter_mut().for_each(|s| s.tissue.claws = None);
        let foot = segments.last().unwrap().tissue.foot;
        let bare = build(&Recipe::new(segments).unwrap(), Quality::Preview).unwrap();
        let expected = name == "heavy" || foot == Foot::Unguligrade;
        assert_eq!(!bare.horn.is_empty(), expected, "{name}");
    }
}
