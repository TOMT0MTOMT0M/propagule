//! Une place sur la peau (spec 054, annexe, § 1) : du point de peau sous une gueule au repos du corps, et
//! retour. L'os, l'avancée et le tour s'en lisent ; c'est le point au repos qui fait foi.

use super::math::unit;
use super::{BodyPlan, Frame};
use crate::{CreatureMesh, SkinWeights};
use fast_surface_nets::glam::{Mat3, Vec3};
use std::f32::consts::{FRAC_1_SQRT_2, TAU};
use std::ops::Range;

/// Bornes de `along_pm` et de `at_mm`.
pub(super) const MOST_ALONG: f32 = 8_000.0;
pub(super) const MOST_AT: f32 = 20_000.0;
/// Longueur de `way`.
const WAY: f32 = 127.0;
/// Une gueule à moins de 30° de la normale de la peau la prend de face : son axe ne dit plus rien à plat.
const FACING: f32 = 0.5;
/// Contre le sol : plus près que cela, en mètres, et que cette part de la hauteur de hanche.
const NEAR_GROUND: f32 = 0.03;
const NEAR_PART: f32 = 0.06;
/// Ou tournée vers lui de plus de 60° sous l'horizontale.
const TURNED_DOWN: f32 = 0.866;

/// Le tour d'un os, corps au repos. Tronc, cou et queue : zéro au dos, donc à la nuque d'un cou dressé. Os
/// presque vertical d'un membre : zéro vers l'avant. Un quart de tour mène toujours vers la gauche du corps.
#[derive(Clone, Copy, Debug)]
pub struct Ring {
    pub head: Vec3,
    pub axis: Vec3,
    pub length: f32,
    pub zero: Vec3,
    pub left: Vec3,
}

impl Ring {
    pub fn of(plan: &BodyPlan, i: usize) -> Self {
        let bone = &plan.bones[i];
        let axis = bone.direction;
        let across = |way: Vec3| (way - axis * way.dot(axis)).try_normalize();
        let (zero, left) = if bone.limb {
            let steep = axis.y.abs() > FRAC_1_SQRT_2;
            let zero = across(if steep { Vec3::Z } else { Vec3::Y }).unwrap_or(Vec3::Y);
            let side = axis.cross(zero);
            // Un os droit vers le côté n'a pas de flanc gauche : le quart de tour mène vers l'avant.
            let toward = if side.x.abs() > 1e-3 { side.x } else { side.z };
            (zero, if toward < 0.0 { -side } else { side })
        } else {
            let left = across(Vec3::X).unwrap_or(Vec3::Z);
            let known = plan.trunk.contains(&i) || plan.neck.contains(&i) || plan.head == i;
            let rear = plan.tail.contains(&i) || (!known && axis.z < 0.0);
            let zero = axis.cross(left) * if rear { -1.0 } else { 1.0 };
            // Un tronc qui recule garde son dos en haut.
            let upset = plan.trunk.contains(&i) && zero.y < -0.5;
            (if upset { -zero } else { zero }, left)
        };
        Self {
            head: bone.head,
            axis,
            length: bone.length.max(1e-3) as f32,
            zero,
            left,
        }
    }

    /// Vers où regarde ce tour, en millièmes.
    pub fn way(&self, turn_pm: f32) -> Vec3 {
        let (sin, cos) = (turn_pm * 0.001 * TAU).sin_cos();
        self.zero * cos + self.left * sin
    }

    /// Le point de l'axe à cette avancée, en millièmes.
    pub fn point(&self, along_pm: f32) -> Vec3 {
        self.head + self.axis * (along_pm * 0.001 * self.length)
    }

    /// L'avancée et le tour d'un point du repos, en millièmes.
    pub fn read(&self, point: Vec3) -> (f32, f32) {
        let off = point - self.head;
        let turn = off.dot(self.left).atan2(off.dot(self.zero)) / TAU;
        (
            off.dot(self.axis) / self.length * 1_000.0,
            turn.rem_euclid(1.0) * 1_000.0,
        )
    }

    /// [`Ring::read`] tel qu'une bouchée l'écrit.
    pub fn written(&self, point: Vec3) -> (i16, u16) {
        let (along, turn) = self.read(point);
        let along = along.round().clamp(-MOST_ALONG, MOST_ALONG);
        (along as i16, turn.round() as u16 % 1_000)
    }
}

/// Un triangle de peau et l'os qui le porte le plus.
#[derive(Clone, Copy, Debug)]
pub(super) struct Face {
    pub corners: [u32; 3],
    pub bone: u32,
}

/// Un point d'un triangle : son rang, et la part de chaque coin.
#[derive(Clone, Copy, Debug)]
pub(super) struct Touched {
    pub face: usize,
    pub parts: [f32; 3],
}

/// La peau au repos, sans la corne, dans le repère du plan de pose : les pieds sur `y = 0`.
#[derive(Clone, Debug)]
pub struct Hide {
    pub(super) points: Vec<Vec3>,
    pub(super) normals: Vec<Vec3>,
    pub(super) weights: Vec<SkinWeights>,
    pub(super) faces: Vec<Face>,
}

impl Hide {
    pub fn of(mesh: &CreatureMesh) -> Self {
        let lift = Vec3::Y * mesh.skeleton.ground_lift();
        Self::worn(
            mesh.positions.iter().map(|p| *p + lift).collect(),
            mesh.normals.clone(),
            mesh.weights.clone(),
            mesh.indices.as_chunks::<3>().0.iter().copied(),
            mesh.horn.clone(),
        )
    }

    /// La même, d'un corps déjà dessiné : ses points ont les pieds sur `y = 0`. Un triangle de corne (`horn`),
    /// sans étendue ou qui sort de la liste des points n'en est pas.
    pub fn worn(
        points: Vec<Vec3>,
        normals: Vec<Vec3>,
        weights: Vec<SkinWeights>,
        triangles: impl Iterator<Item = [u32; 3]>,
        horn: Range<usize>,
    ) -> Self {
        let known = points.len().min(normals.len()).min(weights.len());
        let faces = triangles.filter_map(|corners| {
            let skin = |i: &u32| (*i as usize) < known && !horn.contains(&(*i as usize));
            if !corners.iter().all(skin) {
                return None;
            }
            let [a, b, c] = corners.map(|i| points[i as usize]);
            let flat = (b - a).cross(c - a).length_squared() < 1e-16;
            (!flat).then(|| Face {
                corners,
                bone: heaviest(&weights, corners, [1.0; 3]) as u32,
            })
        });
        Self {
            faces: faces.collect(),
            points,
            normals,
            weights,
        }
    }

    /// La peau posée, comme le shader la déforme. `pose` : un repère par os, ceux d'une carcasse.
    pub fn posed(&self, plan: &BodyPlan, pose: &[Frame]) -> Vec<Vec3> {
        let bones = plan.bones.iter().zip(pose);
        let moved: Vec<(Mat3, Vec3)> = bones
            .map(|(bone, frame)| {
                let turned = frame.basis * bone.rest.basis.transpose();
                (turned, frame.origin - turned * bone.head)
            })
            .collect();
        let skinned = |(p, w): (&Vec3, &SkinWeights)| {
            w.iter()
                .filter_map(|(bone, weight)| {
                    let (turned, by) = moved.get(bone)?;
                    Some((*turned * *p + *by) * weight)
                })
                .sum()
        };
        self.points.iter().zip(&self.weights).map(skinned).collect()
    }

    pub(super) fn corners(&self, face: usize, on: &[Vec3]) -> [Vec3; 3] {
        self.faces[face].corners.map(|i| on[i as usize])
    }

    pub(super) fn at(&self, touched: Touched, on: &[Vec3]) -> Vec3 {
        let [a, b, c] = self.corners(touched.face, on);
        let [u, v, w] = touched.parts;
        a * u + b * v + c * w
    }

    pub(super) fn normal(&self, face: usize, on: &[Vec3]) -> Vec3 {
        let [a, b, c] = self.corners(face, on);
        unit((b - a).cross(c - a))
    }

    /// Le triangle le plus proche de `from` que `fits` accepte.
    fn nearest(
        &self,
        on: &[Vec3],
        from: Vec3,
        mut fits: impl FnMut(Touched) -> bool,
    ) -> Option<Touched> {
        let mut best = (f32::INFINITY, None);
        for face in 0..self.faces.len() {
            let [a, b, c] = self.corners(face, on);
            let away = (a.min(b).min(c) - from).max(from - a.max(b).max(c));
            if away.max(Vec3::ZERO).length_squared() >= best.0 {
                continue;
            }
            let parts = closest(from, [a, b, c]);
            let far = (a * parts[0] + b * parts[1] + c * parts[2]).distance_squared(from);
            let touched = Touched { face, parts };
            if far < best.0 && fits(touched) {
                best = (far, Some(touched));
            }
        }
        best.1
    }

    /// La place sous cette gueule, sur la peau `posed`, jamais contre le sol. `height` : hauteur du sol
    /// sous un point.
    pub fn under(
        &self,
        plan: &BodyPlan,
        posed: &[Vec3],
        maw: Maw,
        mut height: impl FnMut(Vec3) -> f32,
    ) -> Option<Place> {
        let hip = plan.hip_height as f32;
        let free = |touched: Touched| {
            let point = self.at(touched, posed);
            !is_grounded(
                point.y - height(point),
                self.normal(touched.face, posed),
                hip,
            )
        };
        let touched = self.nearest(posed, maw.at, free)?;
        let at = self.at(touched, &self.points);
        let bone = heaviest(
            &self.weights,
            self.faces[touched.face].corners,
            touched.parts,
        );
        let (along_pm, turn_pm) = Ring::of(plan, bone).written(at);
        Some(Place {
            bone,
            along_pm,
            turn_pm,
            at_mm: written_at(at),
            way: self.way_back(touched.face, posed, maw),
            point: self.at(touched, posed),
            normal: self.normal(touched.face, posed),
        })
    }

    /// Où est, sur la peau `posed`, une place écrite : le point, puis la normale.
    pub fn show(&self, posed: &[Vec3], at_mm: [i16; 3]) -> Option<(Vec3, Vec3)> {
        let touched = self.at_rest(at_mm)?;
        Some((self.at(touched, posed), self.normal(touched.face, posed)))
    }

    /// Le point de la peau au repos le plus proche de cette place écrite.
    pub(super) fn at_rest(&self, at_mm: [i16; 3]) -> Option<Touched> {
        let at = Vec3::from(at_mm.map(f32::from)) * 0.001;
        self.nearest(&self.points, at, |_| true)
    }

    /// La direction de la gueule, à plat sur le triangle posé, puis sur le même au repos.
    fn way_back(&self, face: usize, posed: &[Vec3], maw: Maw) -> [i8; 3] {
        let normal = self.normal(face, posed);
        let flat = |way: Vec3| way - normal * way.dot(normal);
        let (ahead, up) = (flat(unit(maw.ahead)), flat(unit(maw.up)));
        let way = if ahead.length() < FACING { up } else { ahead };
        let [a, b, c] = self.corners(face, posed);
        let (e, f) = (b - a, c - a);
        // `way` en parts des deux bords : un système de deux équations.
        let (ee, ff, ef) = (e.length_squared(), f.length_squared(), e.dot(f));
        let (we, wf) = (way.dot(e), way.dot(f));
        let wide = ee * ff - ef * ef;
        let [a, b, c] = self.corners(face, &self.points);
        let back = ((b - a) * (we * ff - wf * ef) + (c - a) * (wf * ee - we * ef)) / wide;
        let back = back.try_normalize().unwrap_or_else(|| unit(b - a));
        (back * WAY).round().to_array().map(|v| v as i8)
    }
}

/// Une gueule, dans le monde : le milieu de la bouche, vers où va le museau, et l'axe où s'ouvre la mâchoire.
#[derive(Clone, Copy, Debug)]
pub struct Maw {
    pub at: Vec3,
    pub ahead: Vec3,
    pub up: Vec3,
}

/// La place qu'une bouchée écrit, et où elle est sur le corps posé.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Place {
    pub bone: usize,
    pub along_pm: i16,
    pub turn_pm: u16,
    pub at_mm: [i16; 3],
    pub way: [i8; 3],
    pub point: Vec3,
    pub normal: Vec3,
}

/// Contre le sol : aucune gueule n'y passe. `height` : du sol à la peau.
pub(super) fn is_grounded(height: f32, normal: Vec3, hip: f32) -> bool {
    height < NEAR_GROUND.min(NEAR_PART * hip) || normal.y < -TURNED_DOWN
}

pub(super) fn written_at(at: Vec3) -> [i16; 3] {
    let mm = (at * 1_000.0).round();
    mm.clamp(Vec3::splat(-MOST_AT), Vec3::splat(MOST_AT))
        .to_array()
        .map(|v| v as i16)
}

/// L'os qui pèse le plus sur ce point d'un triangle ; à égalité, le plus petit rang.
fn heaviest(weights: &[SkinWeights], corners: [u32; 3], parts: [f32; 3]) -> usize {
    let held = corners.iter().zip(parts).flat_map(|(i, part)| {
        let pulls = weights[*i as usize].iter();
        pulls.map(move |(bone, weight)| (bone, weight * part))
    });
    let held: Vec<(usize, f32)> = held.collect();
    let total = |bone: usize| {
        held.iter()
            .filter(|h| h.0 == bone)
            .map(|h| h.1)
            .sum::<f32>()
    };
    let best = held.iter().map(|h| (total(h.0), h.0));
    best.reduce(|a, b| {
        let first = b.0 > a.0 || (b.0 == a.0 && b.1 < a.1);
        if first {
            b
        } else {
            a
        }
    })
    .map_or(0, |b| b.1)
}

/// La part de chaque coin au point du triangle le plus proche de `p`.
fn closest(p: Vec3, [a, b, c]: [Vec3; 3]) -> [f32; 3] {
    let (e, f, off) = (b - a, c - a, p - a);
    let (ee, ff, ef) = (e.length_squared(), f.length_squared(), e.dot(f));
    let (oe, of) = (off.dot(e), off.dot(f));
    let wide = ee * ff - ef * ef;
    if wide > 0.0 {
        let (v, w) = ((ff * oe - ef * of) / wide, (ee * of - ef * oe) / wide);
        if v >= 0.0 && w >= 0.0 && v + w <= 1.0 {
            return [1.0 - v - w, v, w];
        }
    }
    // Dehors : le plus proche est sur un bord.
    let corners = [a, b, c];
    let edges = [(0, 1), (1, 2), (2, 0)].map(|(i, j): (usize, usize)| {
        let (from, edge) = (corners[i], corners[j] - corners[i]);
        let t = (p - from).dot(edge) / edge.length_squared().max(1e-16);
        let t = t.clamp(0.0, 1.0);
        let mut parts = [0.0; 3];
        (parts[i], parts[j]) = (1.0 - t, t);
        ((from + edge * t).distance_squared(p), parts)
    });
    let [first, second, third] = edges;
    let nearer = if second.0 < first.0 { second } else { first };
    if third.0 < nearer.0 {
        third.1
    } else {
        nearer.1
    }
}
