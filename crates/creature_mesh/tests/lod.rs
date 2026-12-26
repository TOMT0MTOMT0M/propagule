//! Les niveaux de détail d'une peau : mêmes sommets, moins de triangles, rien de déchiré.

use creature_core::{random_recipe, Profile, Recipe};
use creature_mesh::glam::Vec3;
use creature_mesh::{build, dress, families, Dressed, Pattern, Quality};
use std::collections::{BTreeMap, BTreeSet};

fn skin(recipe: &Recipe, quality: Quality, steps: usize) -> Dressed {
    let pattern = Pattern {
        feed: 0.037,
        kill: 0.0605,
        axis: 1.7,
        steps,
        seed: 9,
    };
    dress(build(recipe, quality).unwrap(), &pattern).levelled()
}

/// Les arêtes portées par une seule face, orientées : départ → arrivée.
fn rims(indices: &[u32]) -> BTreeMap<u32, Vec<u32>> {
    let mut edges: BTreeMap<(u32, u32), i32> = BTreeMap::new();
    for t in indices.as_chunks::<3>().0 {
        for (a, b) in [(t[0], t[1]), (t[1], t[2]), (t[2], t[0])] {
            *edges.entry((a.min(b), a.max(b))).or_default() += if a < b { 1 } else { -1 };
        }
    }
    let mut rims: BTreeMap<u32, Vec<u32>> = BTreeMap::new();
    for ((a, b), balance) in edges.into_iter().filter(|(_, n)| *n != 0) {
        let (from, to) = if balance > 0 { (a, b) } else { (b, a) };
        rims.entry(from).or_default().push(to);
    }
    rims
}

/// Combien de boucles forment ces bords ; chaque sommet de bord a un seul suivant.
fn loops(rims: &BTreeMap<u32, Vec<u32>>, name: &str) -> usize {
    let mut left: BTreeSet<u32> = rims.keys().copied().collect();
    let mut count = 0;
    while let Some(first) = left.pop_first() {
        let mut at = first;
        loop {
            assert_eq!(rims[&at].len(), 1, "{name}: torn rim at {at}");
            at = rims[&at][0];
            if at == first {
                break;
            }
            assert!(left.remove(&at), "{name}: open rim at {at}");
        }
        count += 1;
    }
    count
}

fn assert_whole(skin: &Dressed, name: &str) {
    let mesh = &skin.mesh;
    let bones = |indices: &[u32]| -> BTreeSet<u16> {
        let main = |v: &u32| mesh.weights[*v as usize].bones[0];
        indices.iter().map(main).collect()
    };
    let (rim, held) = (rims(&mesh.indices), bones(&mesh.indices));
    let whole: BTreeSet<[u32; 3]> = mesh.indices.as_chunks::<3>().0.iter().copied().collect();
    let size = |f: fn(Vec3, Vec3) -> Vec3| mesh.positions.iter().copied().reduce(f).unwrap();
    let limit = ((size(Vec3::max) - size(Vec3::min)).max_element() * 0.02).max(0.05);
    let mut last = (mesh.triangle_count(), 0.0);
    for (k, level) in skin.levels.iter().enumerate() {
        let name = format!("{name}, level {k}");
        let count = level.indices.len() / 3;
        assert!(count > 0 && count < last.0, "{name}: {count} triangles");
        assert!(level.reach.is_finite() && level.reach > last.1, "{name}");
        last = (count, level.reach);
        // Cinq centimètres, ou deux centièmes d'un grand corps : au-delà, le niveau n'existe pas.
        let far = level.gap.max(level.posed);
        assert!(far <= limit * 1.001, "{name}: {far} m off, {limit} at most");
        let faces = level.indices.as_chunks::<3>().0;
        assert!(faces.iter().all(|[a, b, c]| a != b && b != c && c != a));
        // Aucune face en double. Aucune retournée : la peau entière en a déjà quelques-unes, au fond
        // de plis où ses normales lissées la contredisent ; un niveau peut les garder, pas en faire.
        let mut corners: Vec<[u32; 3]> = faces.to_vec();
        corners.iter_mut().for_each(|t| t.sort_unstable());
        corners.sort_unstable();
        assert!(
            corners.windows(2).all(|w| w[0] != w[1]),
            "{name}: twin faces"
        );
        for t in faces.iter().filter(|t| !whole.contains(*t)) {
            let [a, b, c] = t.map(|v| mesh.positions[v as usize]);
            let out: Vec3 = t.iter().map(|v| mesh.normals[*v as usize]).sum();
            let side = (b - a).cross(c - a).dot(out);
            assert!(side > 0.0, "{name}: face {t:?} turned over");
        }
        // Une peau fermée reste fermée, un bord reste sur les sommets du bord.
        let now = rims(&level.indices);
        assert_eq!(loops(&now, &name), loops(&rim, &name), "{name}");
        assert!(now.keys().all(|v| rim.contains_key(v)), "{name}");
        assert_eq!(bones(&level.indices), held, "{name}: a bone lost its skin");
    }
}

/// Un corps crédible a toujours un niveau. Un corps extrême, en aperçu, n'en a parfois aucun : ses
/// triangles sont déjà si grands que le premier s'écarterait trop, et il est refusé.
#[test]
fn corpus_levels_are_whole() {
    let seeds: Vec<u64> = (0..200).collect();
    let thinned = |seeds: &[u64]| -> usize {
        let extreme = seeds.iter().map(|seed| {
            let profile = [Profile::Plausible, Profile::Extreme][*seed as usize % 2];
            let name = format!("{profile:?} {seed}");
            let skin = skin(&random_recipe(*seed, profile), Quality::Preview, 1);
            assert!(seed % 2 == 1 || !skin.levels.is_empty(), "{name}: no level");
            assert_whole(&skin, &name);
            usize::from(seed % 2 == 1 && !skin.levels.is_empty())
        });
        extreme.sum()
    };
    let extreme: usize = std::thread::scope(|scope| {
        let parts = seeds.chunks(50);
        let work: Vec<_> = (parts.map(|part| scope.spawn(|| thinned(part)))).collect();
        work.into_iter().map(|w| w.join().unwrap()).sum()
    });
    assert!(
        extreme >= 50,
        "only {extreme} extreme bodies of 100 have a level"
    );
}

/// Les corps du joueur, cuits : assez de niveaux, deux fois les mêmes, et un écart qui dit vrai.
#[test]
fn baked_levels_are_thin_steady_and_honest() {
    for (i, recipe) in families::all().unwrap().iter().enumerate() {
        let name = format!("body {i}");
        let skin = skin(recipe, Quality::Baked, 200);
        assert_whole(&skin, &name);
        assert_eq!(skin.clone().levelled().levels, skin.levels, "{name}");
        let least = skin.levels.last().unwrap();
        assert!(
            least.indices.len() * 12 < skin.mesh.indices.len(),
            "{name}: {} triangles at the last level",
            least.indices.len() / 3
        );
        for level in &skin.levels {
            let at = |v: &u32| skin.mesh.positions[*v as usize];
            let faces: Vec<[Vec3; 3]> = (level.indices.as_chunks::<3>().0.iter())
                .map(|[a, b, c]| [at(a), at(b), at(c)])
                .collect();
            // Mesuré à part, face à toute la peau allégée, par une grille de points sur chaque face :
            // jamais plus que l'écart annoncé, à la maille de cette grille près.
            for p in skin.mesh.positions.iter().step_by(997) {
                let (mut best, mut mesh) = (f32::MAX, 0.0);
                for [a, b, c] in &faces {
                    let size = a.distance(*b).max(b.distance(*c)).max(c.distance(*a));
                    if p.distance(*a) - size > best {
                        continue;
                    }
                    for u in 0..=8 {
                        for v in 0..=8 - u {
                            let (u, v) = (u as f32 / 8.0, v as f32 / 8.0);
                            let far = p.distance(*a + (*b - *a) * u + (*c - *a) * v);
                            if far < best {
                                (best, mesh) = (far, size / 8.0);
                            }
                        }
                    }
                }
                assert!(
                    best <= level.gap + mesh,
                    "{name}: {best} m, told {}",
                    level.gap
                );
            }
        }
    }
}
