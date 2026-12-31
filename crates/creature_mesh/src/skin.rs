//! Poids de skinning : tirés du champ, puis diffusés sur la peau.
//!
//! Un os pèse d'autant plus que sa forme est proche de celle qui domine au sommet. Là où deux
//! branches se touchent, l'os dominant change d'un coup ; la diffusion étale ce saut sur
//! plusieurs arêtes.
//!
//! Une cuisse ou un bras pris dans le flanc demande plus : sa nappe recouvre le tronc sur une
//! largeur d'épaule. Là, la peau glisse. Elle passe du tronc au membre sur toute cette largeur et du
//! haut de l'articulation au milieu de l'os ([`Socket`]), au lieu de découper un disque sur le flanc.

use crate::field::{smoothstep, FieldIndex, Shape, WORKERS};
use crate::refine::{by_slices, Neighbours};
use crate::skeleton::Skeleton;
use creature_core::SegmentKind;
use fast_surface_nets::glam::Vec3;

/// Influences par sommet.
pub const INFLUENCES: usize = 4;
/// Écart de parenté maximal avec l'os dominant : deux articulations.
const MAX_KINSHIP: u32 = 2;
/// Portée du fondu, en rayons de l'os le plus fin des deux.
const FALLOFF: f32 = 0.8;
/// Largeur du fondu entre le tronc et un membre pris dedans, en rayons de sa racine.
const SLIDE: f32 = 1.3;
/// Le long de la cuisse ou du bras, 0 à l'articulation et 1 au bout : où la peau commence à suivre
/// l'os, où elle le suit tout à fait.
const SLIDE_ALONG: (f32, f32) = (-1.3, 0.9);
/// Membres porteurs suivis ; un corps en a une dizaine au plus.
const MAX_SOCKETS: usize = 16;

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
    weights_on(skeleton, index, positions, neighbours, (passes, WORKERS))
}

/// [`skin_weights`], sur `workers` fils. Chaque sommet ne lit que la passe d'avant : leur nombre ne
/// change pas un bit.
fn weights_on(
    skeleton: &Skeleton,
    index: &FieldIndex,
    positions: &[Vec3],
    neighbours: &Neighbours,
    (passes, workers): (usize, usize),
) -> Vec<SkinWeights> {
    let count = skeleton.bones.len();
    let mut dense = raw_weights(skeleton, index, positions, workers);
    let mut next = vec![0.0f32; dense.len()];
    for _ in 0..passes {
        by_slices(&mut next, count, workers, |first, slice| {
            for (k, out) in slice.chunks_exact_mut(count).enumerate() {
                let i = first + k;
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
        });
        std::mem::swap(&mut dense, &mut next);
    }
    let legs = Legs::of(skeleton, index);
    let empty = SkinWeights {
        bones: [0; INFLUENCES],
        weights: [0.0; INFLUENCES],
    };
    let mut kept = vec![empty; positions.len()];
    by_slices(&mut kept, 1, workers, |first, slice| {
        let mut own = vec![0.0f32; count];
        for (k, out) in slice.iter_mut().enumerate() {
            own.copy_from_slice(&dense[(first + k) * count..][..count]);
            legs.part(&mut own);
            *out = strongest(&own);
        }
    });
    kept
}

/// À quelle patte est chaque os (0 : au tronc), et s'il est sous le genou ou le coude.
struct Legs {
    of: Vec<u8>,
    low: Vec<bool>,
    count: usize,
}

impl Legs {
    fn of(skeleton: &Skeleton, index: &FieldIndex) -> Self {
        let mut of = vec![0u8; skeleton.bones.len()];
        for shape in &index.field.shapes {
            of[shape.bone] = shape.leg;
        }
        let above = |i: usize| skeleton.bones[i].parent.map_or(0, |p| of[p]);
        let low = (0..of.len()).map(|i| of[i] > 0 && above(i) == of[i]);
        Self {
            low: low.collect(),
            count: of.iter().copied().max().map_or(0, usize::from),
            of,
        }
    }

    /// Un sommet ne suit que sa patte. La plus forte cède aux autres ce qu'elles pesaient : deux
    /// pattes à égalité s'effacent devant le tronc, sans saut.
    fn part(&self, weights: &mut [f32]) {
        let mut sums = [0.0f32; 256];
        for (i, w) in weights.iter().enumerate().filter(|(i, _)| self.low[*i]) {
            sums[usize::from(self.of[i])] += w;
        }
        let (mut most, mut second) = (0.0f32, 0.0f32);
        for sum in &sums[1..=self.count] {
            if *sum > most {
                (most, second) = (*sum, most);
            } else {
                second = second.max(*sum);
            }
        }
        let low: f32 = sums[1..=self.count].iter().sum();
        // Sans rien d'autre à suivre, mieux vaut deux pattes que pas d'os.
        if second <= 0.0 || (1.0 - low) + (most - second) < 1e-3 {
            return;
        }
        for (i, w) in weights.iter_mut().enumerate().filter(|(i, _)| self.low[*i]) {
            let sum = sums[usize::from(self.of[i])];
            *w *= (sum - second).max(0.0) / sum.max(1e-9);
        }
        let total: f32 = weights.iter().sum();
        weights.iter_mut().for_each(|w| *w /= total);
    }
}

/// Un poids par sommet et par os, de somme 1.
fn raw_weights(
    skeleton: &Skeleton,
    index: &FieldIndex,
    positions: &[Vec3],
    workers: usize,
) -> Vec<f32> {
    let count = skeleton.bones.len();
    let kin = kinship(skeleton);
    let legs = Legs::of(skeleton, index);
    let sockets = Socket::all(skeleton);
    let spine = spine_of(skeleton);
    let rooted = |bone: usize| {
        let held = |s: &Socket| s.girdle == bone || s.upper == bone;
        spine.contains(&bone) || sockets.iter().any(held)
    };
    let shapes = index.field.shapes.iter();
    let wide: Vec<&Shape> = shapes.filter(|s| rooted(s.bone)).collect();
    let radii: Vec<f32> = skeleton
        .bones
        .iter()
        .map(|b| (b.radius_head + b.radius_tail) * 0.5)
        .collect();
    let mut dense = vec![0.0; positions.len() * count];
    by_slices(&mut dense, count, workers, |first, slice| {
        let mut distances = vec![f32::MAX; count];
        for (p, out) in positions[first..].iter().zip(slice.chunks_exact_mut(count)) {
            distances.fill(f32::MAX);
            index.for_each_shape(*p, |shape, s| {
                if shape.carve {
                    return;
                }
                let d = &mut distances[shape.bone];
                *d = d.min(s.distance);
            });
            // Une patte qui ne fait pas cette peau n'en prend rien, si proche que soit son os. Le haut
            // du membre, lui, tire toujours un peu le tronc.
            let leg = index.leg_at(*p);
            for (i, d) in distances.iter_mut().enumerate() {
                if legs.low[i] && legs.of[i] != leg {
                    *d = f32::MAX;
                }
            }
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
            if sockets.is_empty() {
                continue;
            }
            // L'index ne connaît que les formes proches. Un fondu large veut la distance exacte, sinon la
            // peau casse là où l'index s'arrête.
            for shape in &wide {
                let d = &mut distances[shape.bone];
                *d = d.min(shape.sample(*p, index.field.floor).distance);
            }
            slide(&sockets, &spine, &radii, *p, &distances, out);
        }
    });
    dense
}

/// Un membre porteur pris dans le flanc : hanche ou épaule, et ce qu'il faut pour y étaler la peau.
struct Socket {
    girdle: usize,
    upper: usize,
    joint: Vec3,
    way: Vec3,
    length: f32,
    /// Largeur du fondu, en mètres.
    reach: f32,
    /// 0 : membre couché, rien ne change. 1 : patte sous le corps.
    upright: f32,
}

impl Socket {
    fn all(skeleton: &Skeleton) -> Vec<Self> {
        let bones = &skeleton.bones;
        let fused_to_axis = |i: usize| {
            let on_axis = |p: usize| bones[p].kind == SegmentKind::Axis;
            bones[i].kind == SegmentKind::Limb
                && bones[i].fused
                && bones[i].parent.is_some_and(on_axis)
        };
        let socket = |(upper, bone): (usize, &crate::skeleton::Bone)| {
            let girdle = bone.parent.filter(|p| fused_to_axis(*p))?;
            // Au moins deux os sous celui-ci : ni aile en éventail, ni moignon.
            let next = |i: usize| bones.iter().position(|b| b.parent == Some(i));
            next(upper).and_then(next)?;
            let way = (bone.tail - bone.head).normalize_or_zero();
            let upright = smoothstep((-way.y - 0.35) / 0.4);
            (upright > 0.0 && !bone.fused).then_some(Self {
                girdle,
                upper,
                joint: bone.head,
                way,
                length: bone.length(),
                reach: SLIDE * bone.radius_head,
                upright,
            })
        };
        bones.iter().enumerate().filter_map(socket).collect()
    }
}

/// Les os de l'axe, de la racine au bout le plus en avant : tout ce qui n'est pas la queue.
fn spine_of(skeleton: &Skeleton) -> Vec<usize> {
    let bones = &skeleton.bones;
    let front = (0..bones.len())
        .filter(|i| bones[*i].kind == SegmentKind::Axis)
        .max_by(|a, b| bones[*a].tail.z.total_cmp(&bones[*b].tail.z));
    std::iter::successors(front, |i| bones[*i].parent).collect()
}

/// Répartit la peau du tronc et des racines des membres. Seul le poids qu'ils ont déjà change de
/// main : une autre branche n'y perd ni n'y gagne rien.
fn slide(
    sockets: &[Socket],
    spine: &[usize],
    radii: &[f32],
    p: Vec3,
    distances: &[f32],
    out: &mut [f32],
) {
    // De 0 à 1 quand `b` passe de `reach` plus loin que `a` à `reach` plus près.
    let toward = |a: f32, b: f32, reach: f32| smoothstep(0.5 + 0.5 * (a - b) / reach);
    let own: f32 = spine.iter().map(|i| out[*i]).sum();
    let roots = |s: &Socket| out[s.girdle] + out[s.upper];
    let pool = own + sockets.iter().map(roots).sum::<f32>();
    if pool <= 0.0 {
        return;
    }
    let trunk = spine.iter().map(|i| distances[*i]).fold(f32::MAX, f32::min);
    let mut shares = [(0.0f32, 0.0f32); MAX_SOCKETS];
    let (mut limbs, mut girdles) = (0.0, 0.0f32);
    for (k, s) in sockets.iter().take(MAX_SOCKETS).enumerate() {
        let (upper, girdle) = (distances[s.upper], distances[s.girdle]);
        let body = trunk.min(girdle);
        let along = (p - s.joint).dot(s.way) / s.length;
        // Presque droit : une pente partout la même ne plisse nulle part.
        let ramp = ((along - SLIDE_ALONG.0) / (SLIDE_ALONG.1 - SLIDE_ALONG.0)).clamp(0.0, 1.0);
        let ramp = 0.7 * ramp + 0.3 * smoothstep(ramp);
        // Rien sur la ligne médiane, où les deux côtés se disputeraient la peau du tronc.
        let lateral = smoothstep(p.x * s.joint.x / (0.7 * s.joint.x * s.joint.x).max(1e-8));
        // Une autre patte plus proche que le tronc garde sa peau pour elle.
        let others = sockets.iter().filter(|o| o.upper != s.upper);
        let free = others.fold(1.0f32, |free, o| {
            let lead = distances[o.upper].min(distances[o.girdle]) - body;
            free.min(smoothstep(1.0 + lead / (0.3 * s.reach)))
        });
        let near = toward(body, upper, s.reach);
        let limb = near * ramp * free * lateral.max(near);
        let limb = out[s.upper] / pool * (1.0 - s.upright) + limb * s.upright;
        let hold = toward(trunk, girdle, 0.5 * s.reach) * free * lateral;
        shares[k] = (limb, hold);
        limbs += limb;
        girdles += hold;
    }
    let rest = pool * (1.0 - limbs).max(0.0);
    for (s, (limb, hold)) in sockets.iter().zip(shares) {
        out[s.upper] = pool * limb / limbs.max(1.0);
        out[s.girdle] = rest * hold / girdles.max(1.0);
    }
    let rest = rest * (1.0 - girdles).max(0.0);
    // Entre vertèbres : la plus proche, et ses voisines en fondu.
    let close = |i: usize| {
        let gap = (distances[i] - trunk) / (FALLOFF * radii[i]);
        (1.0 - gap).max(0.0).powi(2)
    };
    let total: f32 = spine.iter().map(|i| close(*i)).sum();
    for i in spine {
        out[*i] = rest * close(*i) / total;
    }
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

#[cfg(test)]
mod tests {
    use super::*;
    use crate::field::Field;
    use crate::{anatomy, build, families, Quality};

    #[test]
    fn weights_ignore_the_number_of_workers() {
        for recipe in families::all().unwrap() {
            let mesh = build(&recipe, Quality::Preview).unwrap();
            let field = Field::new(&anatomy::pieces(&mesh.skeleton, 0.0), 0.0);
            let index = field.index(&mesh.grid);
            let near = Neighbours::of(&mesh.indices, mesh.positions.len());
            let bits = |workers| -> Vec<([u16; INFLUENCES], [u32; INFLUENCES])> {
                let on = (24, workers);
                weights_on(&mesh.skeleton, &index, &mesh.positions, &near, on)
                    .iter()
                    .map(|w| (w.bones, w.weights.map(f32::to_bits)))
                    .collect()
            };
            let alone = bits(1);
            assert!([2, 3, 4, 7].iter().all(|n| bits(*n) == alone));
        }
    }
}
