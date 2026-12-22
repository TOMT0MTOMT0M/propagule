//! Poids de skinning tirés du champ : un os pèse d'autant plus que sa capsule est proche de
//! celle qui domine au sommet.

use crate::field::Field;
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

pub fn skin_weights(field: &Field, positions: &[Vec3]) -> Vec<SkinWeights> {
    let kin = kinship(field);
    let mut distances = vec![0.0; field.capsules.len()];
    positions
        .iter()
        .map(|p| {
            for (d, capsule) in distances.iter_mut().zip(&field.capsules) {
                *d = capsule.distance(*p);
            }
            weigh(field, &distances, &kin)
        })
        .collect()
}

fn weigh(field: &Field, distances: &[f32], kin: &[Vec<usize>]) -> SkinWeights {
    let main = (0..distances.len())
        .min_by(|a, b| distances[*a].total_cmp(&distances[*b]))
        .unwrap_or(0);
    let mut top = [(0.0f32, 0usize); INFLUENCES];
    top[0] = (1.0, main);
    for &bone in &kin[main] {
        let radius = |b: usize| field.capsules[b].mean_radius();
        let reach = FALLOFF * radius(bone).min(radius(main));
        let closeness = (1.0 - (distances[bone] - distances[main]) / reach).max(0.0);
        let mut entry = (closeness * closeness, bone);
        for slot in &mut top {
            if entry.0 > slot.0 {
                std::mem::swap(slot, &mut entry);
            }
        }
    }
    let total: f32 = top.iter().map(|t| t.0).sum();
    SkinWeights {
        bones: top.map(|t| t.1 as u16),
        weights: top.map(|t| t.0 / total),
    }
}

/// Pour chaque os, les autres os à deux articulations au plus. Écarter le reste empêche une
/// patte d'entraîner la peau d'une autre branche qui la frôle.
fn kinship(field: &Field) -> Vec<Vec<usize>> {
    let count = field.capsules.len();
    let mut neighbours = vec![Vec::new(); count];
    for (i, capsule) in field.capsules.iter().enumerate() {
        if let Some((parent, _)) = capsule.blend {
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
