//! Poids de skinning : tirés du champ, puis diffusés sur la peau.
//!
//! Un os pèse d'autant plus que sa forme est proche de celle qui domine au sommet. Là où deux
//! branches se touchent, l'os dominant change d'un coup ; la diffusion étale ce saut sur
//! plusieurs arêtes.

use crate::field::{smoothstep, FieldIndex};
use crate::refine::Neighbours;
use crate::skeleton::Skeleton;
use fast_surface_nets::glam::Vec3;

/// Influences par sommet.
pub const INFLUENCES: usize = 4;
/// Écart de parenté maximal avec l'os dominant : deux articulations.
const MAX_KINSHIP: u32 = 2;
/// Portée du fondu, en rayons de l'os le plus fin des deux.
const FALLOFF: f32 = 0.8;

/// Quatre os et leurs poids, du plus fort au plus faible. La somme vaut 1.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct SkinWeights {
    pub bones: [u16; INFLUENCES],
    pub weights: [f32; INFLUENCES],
}

impl SkinWeights {
    pub fn iter(&self) -> impl Iterator<Item = (usize, f32)> + '_ {
        self.bones
            .iter()
            .zip(&self.weights)
            .map(|(b, w)| (usize::from(*b), *w))
    }
}

pub fn skin_weights(
    skeleton: &Skeleton,
    index: &FieldIndex,
    positions: &[Vec3],
    neighbours: &Neighbours,
    passes: usize,
) -> Vec<SkinWeights> {
    let count = skeleton.bones.len();
    let mut dense = raw_weights(skeleton, index, positions);
    let mut next = vec![0.0f32; dense.len()];
    for _ in 0..passes {
        for (i, out) in next.chunks_exact_mut(count).enumerate() {
            let near = neighbours.get(i);
            out.copy_from_slice(&dense[i * count..][..count]);
            let share = 1.0 / near.len().max(1) as f32;
            for j in near {
                let other = &dense[*j as usize * count..][..count];
                for (o, w) in out.iter_mut().zip(other) {
                    *o += w * share;
                }
            }
            if !near.is_empty() {
                out.iter_mut().for_each(|w| *w *= 0.5);
            }
        }
        std::mem::swap(&mut dense, &mut next);
    }
    dense.chunks_exact(count).map(strongest).collect()
}

/// Un poids par sommet et par os, de somme 1.
fn raw_weights(skeleton: &Skeleton, index: &FieldIndex, positions: &[Vec3]) -> Vec<f32> {
    let count = skeleton.bones.len();
    let kin = kinship(skeleton);
    let radii: Vec<f32> = skeleton
        .bones
        .iter()
        .map(|b| (b.radius_head + b.radius_tail) * 0.5)
        .collect();
    let mut dense = vec![0.0; positions.len() * count];
    let mut distances = vec![f32::MAX; count];
    for (p, out) in positions.iter().zip(dense.chunks_exact_mut(count)) {
        distances.fill(f32::MAX);
        index.for_each_shape(*p, |shape, s| {
            let d = &mut distances[shape.bone];
            *d = d.min(s.distance);
        });
        let main = (0..count)
            .min_by(|a, b| distances[*a].total_cmp(&distances[*b]))
            .unwrap_or(0);
        out[main] = 1.0;
        let mut total = 1.0;
        for &bone in &kin[main] {
            let reach = FALLOFF * radii[bone].min(radii[main]);
            let closeness = (1.0 - (distances[bone] - distances[main]) / reach).max(0.0);
            out[bone] = closeness * closeness;
            total += out[bone];
        }
        out.iter_mut().for_each(|w| *w /= total);
    }
    dense
}

/// Garde les quatre os les plus forts. On leur retire d'abord le poids du cinquième : un os qui
/// entre dans les quatre ou en sort le fait depuis zéro, sans saut.
fn strongest(weights: &[f32]) -> SkinWeights {
    let mut top = [(0.0f32, 0usize); INFLUENCES + 1];
    for (bone, w) in weights.iter().enumerate() {
        let mut entry = (*w, bone);
        for slot in &mut top {
            if entry.0 > slot.0 {
                std::mem::swap(slot, &mut entry);
            }
        }
    }
    let fifth = top[INFLUENCES].0;
    // Cinq os presque à égalité : il ne resterait que du bruit, on retire donc de moins en moins.
    let cut = fifth * (1.0 - smoothstep((fifth / top[0].0 - 0.3) / 0.5));
    let kept: [(f32, usize); INFLUENCES] = std::array::from_fn(|i| (top[i].0 - cut, top[i].1));
    let total: f32 = kept.iter().map(|t| t.0).sum();
    SkinWeights {
        bones: kept.map(|t| t.1 as u16),
        weights: kept.map(|t| t.0 / total),
    }
}

/// Pour chaque os, les autres os à deux articulations au plus. Écarter le reste empêche une
/// patte d'entraîner la peau d'une autre branche qui la frôle.
fn kinship(skeleton: &Skeleton) -> Vec<Vec<usize>> {
    let count = skeleton.bones.len();
    let mut neighbours = vec![Vec::new(); count];
    for (i, bone) in skeleton.bones.iter().enumerate() {
        if let Some(parent) = bone.parent {
            neighbours[i].push(parent);
            neighbours[parent].push(i);
        }
    }
    (0..count)
        .map(|bone| {
            let mut found = vec![bone];
            let mut ring = vec![bone];
            for _ in 0..MAX_KINSHIP {
                ring = ring.iter().flat_map(|b| &neighbours[*b]).copied().collect();
                ring.retain(|b| !found.contains(b));
                ring.sort_unstable();
                ring.dedup();
                found.extend(&ring);
            }
            found.remove(0);
            found
        })
        .collect()
}
