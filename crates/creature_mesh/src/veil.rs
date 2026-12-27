//! Les voiles : membranes tendues entre les os d'un membre et le flanc, nageoires, palmures.
//!
//! Une voile n'est pas dans le champ implicite, trop mince pour lui : c'est une nappe à part, une
//! seule épaisseur, que Godot dessine des deux côtés. Chaque point est tiré entre deux bords qui
//! suivent chacun leurs os ; la nappe se ferme donc d'elle-même quand les rayons se rapprochent.

use crate::skeleton::{Bone, Skeleton};
use crate::skin::{SkinWeights, INFLUENCES};
use creature_core::tissue::{Veil, VeilKind};
use creature_core::{Recipe, SegmentKind};
use fast_surface_nets::glam::Vec3;

/// Mailles d'un panneau, en travers puis vers le bout.
const ACROSS: usize = 9;
const ALONG: usize = 18;
/// Creux du bord libre entre deux rayons (négatif : des pétales), et ventre de la toile.
const SCALLOP: f32 = -0.09;
const BILLOW: f32 = 0.05;

#[derive(Clone, Debug, Default)]
pub struct Sheet {
    pub positions: Vec<Vec3>,
    pub normals: Vec<Vec3>,
    /// En travers du panneau (0 et 1 sur les os), puis de l'attache au bord libre.
    pub uv: Vec<[f32; 2]>,
    /// Largeur du panneau en mètres, puis 0 pour une voile de vol, 1 pour une palmure, 2 pour une
    /// nageoire à rayons (en travers : du pied au bord libre ; vers le bout : d'un rayon à l'autre).
    pub panel: Vec<[f32; 2]>,
    pub weights: Vec<SkinWeights>,
    pub indices: Vec<u32>,
}

/// Un point d'un bord et l'os qui l'entraîne.
#[derive(Clone, Copy, Debug)]
struct Pin {
    at: Vec3,
    bone: usize,
}

/// Un bord : des points reliés, chaque tronçon porté par l'os de son point de départ.
type Edge = Vec<Pin>;

pub fn sheet(recipe: &Recipe, skeleton: &Skeleton) -> Sheet {
    let bones = &skeleton.bones;
    let mut sheet = Sheet::default();
    let veil = |i: usize| recipe.segments()[bones[i].source].tissue.veil;
    let is_wing = |v: Veil| matches!(v.kind, VeilKind::Membrane | VeilKind::Plumage);
    let limb_children = |i: usize| -> Vec<usize> {
        (0..bones.len())
            .filter(|c| bones[*c].parent == Some(i) && bones[*c].kind == SegmentKind::Limb)
            .collect()
    };
    let follow = |from: usize| {
        let mut chain = vec![from];
        while let [only] = limb_children(chain[chain.len() - 1])[..] {
            chain.push(only);
        }
        chain
    };
    for (i, bone) in bones.iter().enumerate() {
        let from_axis = |b: &Bone| b.parent.is_some_and(|p| bones[p].kind == SegmentKind::Axis);
        if bone.kind == SegmentKind::Limb && from_axis(bone) {
            let spar = follow(i);
            let mut rays: Vec<Vec<usize>> =
                (limb_children(spar[spar.len() - 1]).into_iter().map(follow)).collect();
            if rays.len() > 1 && veil(i).is_some_and(is_wing) {
                rays.sort_by(|a, b| sweep(&bones[a[0]]).total_cmp(&sweep(&bones[b[0]])));
                fan(
                    &mut sheet,
                    bones,
                    &spar,
                    &rays,
                    veil(i).map_or(0, |v| v.width_start),
                );
                continue;
            }
        }
        // Nageoire, palmure, ou voile d'un membre sans rayons : une bande le long de l'os.
        let in_fan = bone.kind == SegmentKind::Limb && fanned(bones, i);
        if let Some(v) = veil(i).filter(|_| !in_fan) {
            // Une nageoire continue d'une vertèbre à l'autre : elles partagent le bord au joint.
            let finned = |k: usize| veil(k).is_some() && bones[k].kind == SegmentKind::Axis;
            let near = [
                bone.parent.filter(|p| finned(*p)),
                (0..bones.len()).find(|c| bones[*c].parent == Some(i) && finned(*c)),
            ];
            strip(&mut sheet, bones, i, v, near);
        }
    }
    finish(&mut sheet);
    sheet
}

/// Angle d'un rayon vu de dessus : le plus en avant d'abord.
fn sweep(bone: &Bone) -> f32 {
    let way = bone.tail - bone.head;
    (-way.z).atan2(way.x.abs())
}

/// Vrai si le membre de cet os se divise.
fn fanned(bones: &[Bone], i: usize) -> bool {
    let limb_root = |mut at: usize| {
        while let Some(p) = bones[at]
            .parent
            .filter(|p| bones[*p].kind == SegmentKind::Limb)
        {
            at = p;
        }
        at
    };
    let root = limb_root(i);
    let mut forks = vec![0; bones.len()];
    for (k, b) in bones.iter().enumerate() {
        if b.kind == SegmentKind::Limb && limb_root(k) == root {
            if let Some(p) = b.parent {
                forks[p] += usize::from(bones[p].kind == SegmentKind::Limb);
            }
        }
    }
    forks.iter().any(|n| *n > 1)
}

fn edge(bones: &[Bone], chain: &[usize]) -> Edge {
    let mut pins: Edge = chain
        .iter()
        .map(|i| Pin {
            at: bones[*i].head,
            bone: *i,
        })
        .collect();
    if let Some(last) = chain.last() {
        pins.push(Pin {
            at: bones[*last].tail,
            bone: *last,
        });
    }
    pins
}

/// Point à la fraction `s` de la longueur du bord, prolongé tout droit au-delà de 1.
fn along(edge: &Edge, s: f32) -> Pin {
    let total: f32 = edge.windows(2).map(|w| w[0].at.distance(w[1].at)).sum();
    let mut left = s * total;
    for w in edge.windows(2) {
        let length = w[0].at.distance(w[1].at);
        if left <= length || length == 0.0 {
            let at = w[0].at.lerp(w[1].at, left / length.max(1e-6));
            return Pin {
                at,
                bone: w[0].bone,
            };
        }
        left -= length;
    }
    let end = edge[edge.len() - 1];
    let way = (end.at - edge[edge.len() - 2].at).normalize_or_zero();
    Pin {
        at: end.at + way * left,
        bone: end.bone,
    }
}

fn fan(sheet: &mut Sheet, bones: &[Bone], spar: &[usize], rays: &[Vec<usize>], chord_mm: u16) {
    for pair in rays.windows(2) {
        let (a, b) = (edge(bones, &pair[0]), edge(bones, &pair[1]));
        panel(sheet, bones, &a, &b, SCALLOP, 0.0);
    }
    // Du bras et du dernier rayon jusqu'au flanc.
    let mut outer = edge(bones, spar);
    outer.pop();
    outer.extend(edge(bones, &rays[rays.len() - 1]));
    let root = bones[spar[0]].head;
    let side = (bones[spar[0]].tail.x).signum();
    let flank: Edge = (0..=8)
        .map(|k| {
            let z = root.z - f32::from(chord_mm) * 0.001 * k as f32 / 8.0;
            flank_point(bones, z, side)
        })
        .collect();
    panel(sheet, bones, &outer, &flank, SCALLOP, 0.0);
}

/// La peau du flanc, un peu au-dessus du milieu, à la cote `z`.
fn flank_point(bones: &[Bone], z: f32, side: f32) -> Pin {
    let axes = || (bones.iter().enumerate()).filter(|(_, b)| b.kind == SegmentKind::Axis);
    let gap = |b: &Bone| {
        let (lo, hi) = (b.head.z.min(b.tail.z), b.head.z.max(b.tail.z));
        (lo - z).max(z - hi).max(0.0)
    };
    let (bone, b) = axes()
        .min_by(|a, b| gap(a.1).total_cmp(&gap(b.1)))
        .unwrap_or((0, &bones[0]));
    let run = b.tail.z - b.head.z;
    let t = if run.abs() < 1e-4 {
        0.0
    } else {
        ((z - b.head.z) / run).clamp(0.0, 1.0)
    };
    let radius = b.radius_head + (b.radius_tail - b.radius_head) * t;
    let at = b.head.lerp(b.tail, t) + Vec3::new(side * 0.72, 0.5, 0.0) * radius;
    Pin { at, bone }
}

/// Nappe réglée entre deux bords.
fn panel(sheet: &mut Sheet, bones: &[Bone], a: &Edge, b: &Edge, scallop: f32, kind: f32) {
    let first = sheet.positions.len() as u32;
    let width = along(a, 1.0).at.distance(along(b, 1.0).at);
    for i in 0..=ALONG {
        for j in 0..=ACROSS {
            let (s, t) = (i as f32 / ALONG as f32, j as f32 / ACROSS as f32);
            let bow = 4.0 * t * (1.0 - t);
            let reach = s * (1.0 - scallop * bow);
            let (p, q) = (along(a, reach), along(b, reach));
            let gap = p.at.distance(q.at);
            let lift = Vec3::Y * (BILLOW * gap * bow * (1.0 - kind).max(0.0));
            sheet.positions.push(p.at.lerp(q.at, t) + lift);
            sheet.uv.push([t, s]);
            sheet.panel.push([width, kind]);
            sheet.weights.push(shared(p.bone, q.bone, t, bones.len()));
        }
    }
    let row = ACROSS as u32 + 1;
    for i in 0..ALONG as u32 {
        for j in 0..ACROSS as u32 {
            let at = first + i * row + j;
            sheet.indices.extend([at, at + 1, at + row]);
            sheet.indices.extend([at + 1, at + row + 1, at + row]);
        }
    }
}

fn shared(a: usize, b: usize, t: f32, count: usize) -> SkinWeights {
    debug_assert!(a < count && b < count);
    let mut w = SkinWeights {
        bones: [a as u16; INFLUENCES],
        weights: [0.0; INFLUENCES],
    };
    w.weights[0] = 1.0 - t;
    w.bones[1] = b as u16;
    w.weights[1] = t;
    w
}

/// Bande le long d'un os : dressée pour une nageoire d'axe, à plat pour une palmure, vers
/// l'arrière pour une voile de membre. `near` : les vertèbres à nageoire d'avant et d'après.
fn strip(sheet: &mut Sheet, bones: &[Bone], i: usize, veil: Veil, near: [Option<usize>; 2]) {
    let bone = &bones[i];
    let axis_of = |b: &Bone| (b.tail - b.head).normalize_or(Vec3::Z);
    let axis = axis_of(bone);
    let half = |w: u16| f32::from(w) * 0.0005;
    let (start, end) = (half(veil.width_start), half(veil.width_end));
    let flat = |v: Vec3| (v - axis * v.dot(axis)).normalize_or(Vec3::X);
    let (up, down) = match (bone.kind, veil.kind) {
        (SegmentKind::Axis, _) => (flat(Vec3::Y), -flat(Vec3::Y)),
        (_, VeilKind::Web) => (flat(Vec3::X), -flat(Vec3::X)),
        _ => (Vec3::ZERO, 2.0 * flat(-Vec3::Z)),
    };
    // Au bout du membre, une voile dépasse ; la palmure s'arrondit.
    let last = !(bones.iter()).any(|b| b.parent == Some(i));
    let run = |by: f32| axis * if last { end * by } else { 0.0 };
    let (lobe, middle) = match veil.kind {
        VeilKind::Web => (run(0.15), run(0.75)),
        _ => (run(0.8), run(0.0)),
    };
    let pin = |at: Vec3| Pin { at, bone: i };
    let spine = vec![pin(bone.head), pin(bone.tail + middle)];
    let kind = match veil.kind {
        VeilKind::Membrane => 0.0,
        VeilKind::Fin => 2.0,
        _ => 1.0,
    };
    // Le dernier os d'une nageoire l'ouvre en éventail : ses rayons partent de l'os, le dernier dans
    // son axe. Les deux moitiés ont ce rayon en commun : la nageoire est d'une pièce autour du bout
    // de la queue, au lieu de deux lobes que la chair séparait.
    let fanned_out = last && veil.kind == VeilKind::Fin;
    // Même direction pour les deux vertèbres d'un joint, sinon la nageoire s'y fend.
    let joined = |way: Vec3, near: Option<usize>| match (bone.kind, near) {
        (SegmentKind::Axis, Some(k)) => {
            let across = (axis + axis_of(&bones[k])).normalize_or(axis);
            (way - across * way.dot(across)).normalize_or(way)
        }
        _ => way,
    };
    for way in [up, down] {
        if way != Vec3::ZERO && start.max(end) > 0.0 {
            let (from, to) = (joined(way, near[0]), joined(way, near[1]));
            let corner = |out: f32, back: f32| bone.tail + (to * out + axis * back) * end;
            let mut rim = vec![pin(bone.head + from * start)];
            if fanned_out {
                rim.extend([corner(1.0, 0.45), corner(0.92, 0.85), corner(0.0, 0.66)].map(pin));
            } else {
                rim.push(pin(bone.tail + to * end + lobe));
            }
            let bulge = if last && !fanned_out { -0.1 } else { 0.0 };
            panel(sheet, bones, &spine, &rim, bulge, kind);
        }
    }
}

/// Normales tirées des triangles, tournées vers le haut ou vers la gauche.
fn finish(sheet: &mut Sheet) {
    let mut sums = vec![Vec3::ZERO; sheet.positions.len()];
    for t in sheet.indices.as_chunks::<3>().0 {
        let [a, b, c] = t.map(|i| sheet.positions[i as usize]);
        let area = (b - a).cross(c - a);
        t.iter().for_each(|i| sums[*i as usize] += area);
    }
    sheet.normals = sums
        .into_iter()
        .map(|n| {
            let n = n.normalize_or(Vec3::Y);
            if n.y + 0.01 * n.x < 0.0 {
                -n
            } else {
                n
            }
        })
        .collect();
}

impl Sheet {
    pub fn is_empty(&self) -> bool {
        self.indices.is_empty()
    }

    /// Aire des voiles de vol, au repos, en m².
    pub fn wing_area(&self) -> f32 {
        let wing = |t: &&[u32; 3]| self.panel[t[0] as usize][1] == 0.0;
        let area = |t: &[u32; 3]| {
            let [a, b, c] = t.map(|i| self.positions[i as usize]);
            (b - a).cross(c - a).length() * 0.5
        };
        self.indices
            .as_chunks::<3>()
            .0
            .iter()
            .filter(wing)
            .map(area)
            .sum()
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::families;
    use creature_core::Capabilities;

    /// Les deux moitiés d'une nageoire de queue se touchent sur tout leur rayon du milieu.
    #[test]
    fn a_tail_fin_is_one_piece() {
        let recipe = families::fan_wing().unwrap();
        let sheet = sheet(&recipe, &Skeleton::of(&recipe));
        let each = (ALONG + 1) * (ACROSS + 1);
        let fins: Vec<&[Vec3]> = (sheet.positions.chunks(each).zip(sheet.panel.chunks(each)))
            .filter(|(_, panel)| panel[0][1] == 2.0)
            .map(|(points, _)| points)
            .collect();
        assert_eq!(fins.len(), 2, "une moitié dessus, une dessous");
        let middle = ALONG * (ACROSS + 1);
        for (a, b) in fins[0][middle..].iter().zip(&fins[1][middle..]) {
            assert!(a.distance(*b) < 1e-4, "{a} {b}");
        }
    }

    /// La voile qu'on voit est celle qui porte : même surface que les gènes, à un cinquième près.
    #[test]
    fn the_drawn_wing_is_the_one_that_lifts() {
        let recipe = families::fan_wing().unwrap();
        let skeleton = Skeleton::of(&recipe);
        let sheet = sheet(&recipe, &skeleton);
        let genes = Capabilities::of(&recipe).wings.area_mm2 as f32 * 1e-6;
        let drawn = sheet.wing_area();
        assert!((drawn / genes - 1.0).abs() < 0.2, "{drawn} {genes}");
        for w in &sheet.weights {
            assert!((w.weights.iter().sum::<f32>() - 1.0).abs() < 1e-5);
        }
    }
}
