//! Affinage du maillage sorti de la grille : chaque sommet est lissé dans le plan de la peau puis
//! reposé sur le champ exact, et les membres trop fins pour la grille sont subdivisés.

use crate::field::{FieldIndex, WORKERS};
use crate::mesher::Stop;
use fast_surface_nets::glam::Vec3;
use std::collections::HashMap;

/// Longueur d'arête visée, en rayons du membre local : une dizaine de côtés par section.
const EDGE_PER_RADIUS: f32 = 0.6;
/// La subdivision s'arrête quand elle a ajouté cette part de triangles.
const MAX_GROWTH: f32 = 0.35;
/// Écart des lectures du gradient, en pas de grille.
const PROBE: f32 = 0.15;

/// Voisins de chaque sommet, en listes contiguës.
pub struct Neighbours {
    starts: Vec<u32>,
    list: Vec<u32>,
}

impl Neighbours {
    /// Sur une peau fermée, chaque arête orientée apparaît une fois : `a → b` suffit à donner à
    /// chaque sommet tous ses voisins, sans doublon.
    pub fn of(indices: &[u32], count: usize) -> Self {
        let edges = || {
            indices
                .as_chunks::<3>()
                .0
                .iter()
                .flat_map(|t| [(t[0], t[1]), (t[1], t[2]), (t[2], t[0])])
        };
        let mut starts = vec![0u32; count + 1];
        for (a, _) in edges() {
            starts[a as usize + 1] += 1;
        }
        for i in 0..count {
            starts[i + 1] += starts[i];
        }
        let mut next = starts.clone();
        let mut list = vec![0; indices.len()];
        for (a, b) in edges() {
            list[next[a as usize] as usize] = b;
            next[a as usize] += 1;
        }
        Self { starts, list }
    }

    pub fn get(&self, i: usize) -> &[u32] {
        &self.list[self.starts[i] as usize..self.starts[i + 1] as usize]
    }
}

/// Lisse les sommets le long de la peau et les pose sur le champ. S'arrête en chemin si `stop` est
/// levé : les positions ne valent alors plus rien.
pub fn settle(
    index: &FieldIndex,
    positions: &mut Vec<Vec3>,
    neighbours: &Neighbours,
    step: f32,
    passes: usize,
    stop: &Stop,
) {
    let probe = step * PROBE;
    let project = |p: Vec3| {
        let (value, gradient) = index.value_and_gradient(p, probe);
        let steep = gradient.length_squared();
        // Loin de toute forme, ou sur une arête médiane : rien de fiable à suivre.
        if steep < 0.05 || value.abs() > 4.0 * step {
            return (p, Vec3::ZERO);
        }
        let travel = gradient * (value / steep);
        (p - travel.clamp_length_max(step), gradient / steep.sqrt())
    };
    let mut normals = vec![Vec3::ZERO; positions.len()];
    for pass in 0..passes {
        in_parallel(positions, &mut normals, |p, n| (*p, *n) = project(*p));
        if pass + 1 == passes || stop.raised() {
            break;
        }
        let relaxed = (0..positions.len()).map(|i| {
            let near = neighbours.get(i);
            let p = positions[i];
            if near.is_empty() {
                return p;
            }
            let sum: Vec3 = near.iter().map(|j| positions[*j as usize]).sum();
            let pull = sum / near.len() as f32 - p;
            p + (pull - normals[i] * pull.dot(normals[i])) * 0.5
        });
        *positions = relaxed.collect();
    }
}

/// L'arête la plus longue admise à chaque sommet, d'après la forme la plus proche.
/// `fine` : un os, et l'arête qu'aucun de ses sommets ne dépasse.
fn edge_limits(
    index: &FieldIndex,
    positions: &[Vec3],
    fine: Option<(usize, f32)>,
    workers: usize,
) -> Vec<f32> {
    let mut limits = vec![0.0f32; positions.len()];
    by_slices(&mut limits, 1, workers, |first, slice| {
        for (limit, p) in slice.iter_mut().zip(&positions[first..]) {
            let mut best = (f32::MAX, f32::MAX);
            let mut bone = usize::MAX;
            index.for_each_shape(*p, |shape, s| {
                if s.distance < best.0 {
                    best = (s.distance, s.radius);
                    bone = shape.bone;
                }
            });
            *limit = best.1 * EDGE_PER_RADIUS;
            if let Some((_, edge)) = fine.filter(|(fine, _)| *fine == bone) {
                *limit = limit.min(edge);
            }
        }
    });
    limits
}

/// Coupe en deux les arêtes trop longues pour le rayon local. Rend `false` si rien n'a changé.
/// `fine` : un os à mailler plus fin que son rayon ne le demande, et sa plus longue arête.
pub fn subdivide(
    index: &FieldIndex,
    positions: &mut Vec<Vec3>,
    indices: &mut Vec<u32>,
    fine: Option<(usize, f32)>,
) -> bool {
    let limits = edge_limits(index, positions, fine, WORKERS);
    // Les arêtes les plus fautives d'abord, dans la limite du budget. Une arête coupée ajoute
    // deux triangles.
    let mut long: Vec<(f32, u32, u32)> = Vec::new();
    for t in indices.as_chunks::<3>().0 {
        for (a, b) in [(t[0], t[1]), (t[1], t[2]), (t[2], t[0])] {
            if a < b {
                let (i, j) = (a as usize, b as usize);
                let excess = positions[i].distance(positions[j]) / limits[i].min(limits[j]);
                if excess > 1.0 {
                    long.push((excess, a, b));
                }
            }
        }
    }
    if long.is_empty() {
        return false;
    }
    let budget = (indices.len() as f32 / 6.0 * MAX_GROWTH) as usize;
    long.sort_unstable_by(|x, y| y.0.total_cmp(&x.0).then((x.1, x.2).cmp(&(y.1, y.2))));
    long.truncate(budget);
    let mut middles: HashMap<(u32, u32), u32> = HashMap::with_capacity(long.len());
    for (_, a, b) in long {
        middles.entry((a, b)).or_insert_with(|| {
            positions.push((positions[a as usize] + positions[b as usize]) * 0.5);
            positions.len() as u32 - 1
        });
    }

    let mut cut = Vec::with_capacity(indices.len() + middles.len() * 6);
    for t in indices.as_chunks::<3>().0 {
        let middle = |a: u32, b: u32| middles.get(&(a.min(b), a.max(b))).copied();
        let m = [middle(t[0], t[1]), middle(t[1], t[2]), middle(t[2], t[0])];
        // On tourne le triangle pour ramener chaque cas à une seule écriture.
        let turned = |k: usize| (t[k], t[(k + 1) % 3], t[(k + 2) % 3]);
        match m {
            [None, None, None] => cut.extend(t),
            [Some(ab), Some(bc), Some(ca)] => {
                let [a, b, c] = *t;
                cut.extend([a, ab, ca, ab, b, bc, ca, bc, c, ab, bc, ca]);
            }
            _ if m.iter().flatten().count() == 1 => {
                let k = m.iter().position(Option::is_some).unwrap_or(0);
                let (a, b, c) = turned(k);
                let ab = m[k].unwrap_or(a);
                cut.extend([a, ab, c, ab, b, c]);
            }
            _ => {
                // Deux arêtes coupées, celle de `a` vers `b` restant entière.
                let k = m.iter().position(Option::is_none).unwrap_or(0);
                let (a, b, c) = turned(k);
                let bc = m[(k + 1) % 3].unwrap_or(b);
                let ca = m[(k + 2) % 3].unwrap_or(a);
                cut.extend([c, ca, bc]);
                let at = |i: u32| positions[i as usize];
                if at(a).distance_squared(at(bc)) < at(b).distance_squared(at(ca)) {
                    cut.extend([a, b, bc, a, bc, ca]);
                } else {
                    cut.extend([a, b, ca, b, bc, ca]);
                }
            }
        }
    }
    *indices = cut;
    true
}

/// Normales du champ. Là où elles contredisent les triangles (fond d'un pli, bout d'une griffe),
/// on prend la moyenne des faces voisines.
pub fn normals(index: &FieldIndex, positions: &[Vec3], indices: &[u32], step: f32) -> Vec<Vec3> {
    let mut faces = vec![Vec3::ZERO; positions.len()];
    for t in indices.as_chunks::<3>().0 {
        let [a, b, c] = t.map(|i| positions[i as usize]);
        let area = (b - a).cross(c - a);
        for i in t {
            faces[*i as usize] += area;
        }
    }
    let mut points = positions.to_vec();
    in_parallel(&mut points, &mut faces, |p, face| {
        let (_, gradient) = index.value_and_gradient(*p, step * PROBE);
        let smooth = gradient.try_normalize();
        *face = match (smooth, face.try_normalize()) {
            (Some(n), Some(f)) if n.dot(f) > 0.3 => n,
            (Some(n), None) => n,
            (_, Some(f)) => f,
            (None, None) => Vec3::Y,
        };
    });
    faces
}

/// Remplit `out`, `width` valeurs par sommet, une tranche par fil : `f` reçoit le premier sommet de
/// sa tranche et la tranche. Tant que `f` ne lit rien d'autre que des données figées, le résultat ne
/// dépend pas du nombre de fils, au bit près.
pub(crate) fn by_slices<T: Send>(
    out: &mut [T],
    width: usize,
    workers: usize,
    f: impl Fn(usize, &mut [T]) + Sync,
) {
    let part = (out.len() / width).div_ceil(workers).max(1);
    std::thread::scope(|scope| {
        for (k, slice) in out.chunks_mut(part * width).enumerate() {
            let f = &f;
            scope.spawn(move || f(k * part, slice));
        }
    });
}

/// Applique `f` à chaque paire, sur quelques fils : ces lectures du champ font l'essentiel du
/// temps, et chaque sommet est indépendant des autres.
fn in_parallel(a: &mut [Vec3], b: &mut [Vec3], f: impl Fn(&mut Vec3, &mut Vec3) + Sync) {
    let part = a.len().div_ceil(WORKERS).max(1);
    let run = |a: &mut [Vec3], b: &mut [Vec3]| a.iter_mut().zip(b).for_each(|(a, b)| f(a, b));
    std::thread::scope(|scope| {
        for (a, b) in a.chunks_mut(part).zip(b.chunks_mut(part)) {
            scope.spawn(move || run(a, b));
        }
    });
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::field::Field;
    use crate::{anatomy, build, families, Quality};

    #[test]
    fn edge_limits_ignore_the_number_of_workers() {
        for recipe in families::all().unwrap() {
            let mesh = build(&recipe, Quality::Preview).unwrap();
            let field = Field::new(&anatomy::pieces(&mesh.skeleton, 0.0), 0.0);
            let index = field.index(&mesh.grid);
            let bits = |workers| -> Vec<u32> {
                let limits = edge_limits(&index, &mesh.positions, Some((0, 0.004)), workers);
                limits.iter().map(|l| l.to_bits()).collect()
            };
            let alone = bits(1);
            assert!([2, 3, 4, 7].iter().all(|n| bits(*n) == alone));
        }
    }
}
