//! Champ implicite : une capsule conique par os, réunies par une union lisse.
//!
//! Le lissage ne s'applique qu'entre un os et son parent. Deux pattes voisines ou un pied qui
//! frôle la queue ne fondent donc pas l'un dans l'autre : entre branches, l'union est franche.

use crate::skeleton::Skeleton;
use fast_surface_nets::glam::Vec3;

/// Valeur d'un point de grille loin de tout os.
const FAR: f32 = 1.0e6;

#[derive(Clone, Copy, Debug)]
pub struct Capsule {
    pub a: Vec3,
    pub b: Vec3,
    pub radius_a: f32,
    pub radius_b: f32,
    /// Os parent et largeur du raccord avec lui, en mètres.
    pub blend: Option<(usize, f32)>,
}

impl Capsule {
    /// Distance à l'enveloppe des sphères qui glissent de `a` vers `b` : le minimum, sur la
    /// position `s` le long de l'axe, de `|p - c(s)| - r(s)`. La dérivée s'annule en
    /// `s = y + x · g / √(1 - g²)`, avec `x` et `y` les coordonnées radiale et axiale de `p` et
    /// `g` la conicité ; la fonction est convexe, il suffit donc de borner `s`. Si `|g| >= 1`, la
    /// grosse sphère contient toute la capsule. Cône et calottes se raccordent sans pli.
    pub fn distance(&self, p: Vec3) -> f32 {
        let ab = self.b - self.a;
        let length = ab.length();
        let axis = ab / length;
        let slope = (self.radius_b - self.radius_a) / length;
        let y = (p - self.a).dot(axis);
        let s = if slope.abs() < 1.0 {
            let x = (p - self.a - axis * y).length();
            (y + x * slope / (1.0 - slope * slope).sqrt()).clamp(0.0, length)
        } else if slope > 0.0 {
            length
        } else {
            0.0
        };
        p.distance(self.a + axis * s) - (self.radius_a + slope * s)
    }

    fn bounds(&self, pad: f32) -> (Vec3, Vec3) {
        let (ra, rb) = (
            Vec3::splat(self.radius_a + pad),
            Vec3::splat(self.radius_b + pad),
        );
        (
            (self.a - ra).min(self.b - rb),
            (self.a + ra).max(self.b + rb),
        )
    }

    pub fn mean_radius(&self) -> f32 {
        (self.radius_a + self.radius_b) * 0.5
    }
}

/// Minimum lisse polynomial : égal à `min` dès que `|a - b| >= k`, plus bas de `k / 4` au plus.
fn smooth_min(a: f32, b: f32, k: f32) -> f32 {
    let h = (k - (a - b).abs()).max(0.0) / k;
    a.min(b) - h * h * k * 0.25
}

#[derive(Clone, Debug)]
pub struct Field {
    pub capsules: Vec<Capsule>,
}

impl Field {
    /// `min_radius` épaissit les os plus fins que la grille, qui sinon passeraient entre deux
    /// points et trouveraient la peau.
    pub fn of(skeleton: &Skeleton, min_radius: f32) -> Self {
        let bones = &skeleton.bones;
        let mut capsules: Vec<Capsule> = Vec::with_capacity(bones.len());
        for bone in bones {
            let mut capsule = Capsule {
                a: bone.head,
                b: bone.tail,
                radius_a: bone.radius_head.max(min_radius),
                radius_b: bone.radius_tail.max(min_radius),
                blend: None,
            };
            capsule.blend = bone.parent.map(|p| {
                let parent = &capsules[p];
                let cos = (bone.tail - bone.head)
                    .normalize()
                    .dot((parent.b - parent.a).normalize());
                // Dans le prolongement du parent, un raccord large gonflerait l'articulation ;
                // en travers, il en faut un pour effacer le pli.
                let bend = (1.0 - cos).min(1.0);
                let radius = capsule.radius_a.min(parent.radius_a.max(parent.radius_b));
                (p, radius * (0.15 + 0.85 * bend))
            });
            capsules.push(capsule);
        }
        Self { capsules }
    }

    /// Valeur exacte du champ en un point.
    pub fn value(&self, p: Vec3) -> f32 {
        let mut distances = Vec::with_capacity(self.capsules.len());
        let mut best = FAR;
        for capsule in &self.capsules {
            let d = capsule.distance(p);
            best = best.min(match capsule.blend {
                Some((parent, k)) => smooth_min(d, distances[parent], k),
                None => d,
            });
            distances.push(d);
        }
        best
    }

    pub fn bounds(&self) -> (Vec3, Vec3) {
        let mut lo = Vec3::splat(f32::MAX);
        let mut hi = Vec3::splat(f32::MIN);
        let mut include = |capsule: &Capsule, pad: f32| {
            let (a, b) = capsule.bounds(pad);
            lo = lo.min(a);
            hi = hi.max(b);
        };
        for capsule in &self.capsules {
            include(capsule, 0.0);
            // Le raccord gonfle d'au plus k/4 la peau des deux os qu'il réunit.
            if let Some((parent, k)) = capsule.blend {
                include(capsule, k * 0.25);
                include(&self.capsules[parent], k * 0.25);
            }
        }
        (lo, hi)
    }

    /// Aire approchée de la peau, recouvrements compris.
    pub fn skin_area(&self) -> f32 {
        let area = |c: &Capsule| {
            let (ra, rb) = (c.radius_a, c.radius_b);
            // La calotte de départ est noyée dans le parent, sauf si elle est plus grosse que lui.
            let buried = c.blend.is_some_and(|(parent, _)| {
                let parent = &self.capsules[parent];
                ra <= parent.radius_a.max(parent.radius_b)
            });
            let start_cap = if buried { 0.0 } else { 2.0 * ra * ra };
            std::f32::consts::PI * ((ra + rb) * c.a.distance(c.b) + 2.0 * rb * rb + start_cap)
        };
        self.capsules.iter().map(area).sum()
    }

    /// Échantillonne le champ sur une grille. Seul le voisinage de chaque os est calculé, le
    /// reste garde une grande valeur positive (« dehors »).
    pub fn sample(&self, grid: &Grid) -> Vec<f32> {
        let mut values = vec![FAR; grid.len()];
        // Deux pas de marge : les huit coins de toute cellule traversée par la peau sont justes.
        let margin = grid.step * 2.0;
        for capsule in &self.capsules {
            grid.splat(&mut values, capsule.bounds(margin), |p| capsule.distance(p));
        }
        // Le raccord ne diffère du minimum que là où les deux distances sont proches, donc près
        // des deux os à la fois.
        for child in &self.capsules {
            let Some((parent, k)) = child.blend else {
                continue;
            };
            let parent = &self.capsules[parent];
            let (lo_a, hi_a) = child.bounds(margin + k);
            let (lo_b, hi_b) = parent.bounds(margin + k);
            grid.splat(&mut values, (lo_a.max(lo_b), hi_a.min(hi_b)), |p| {
                smooth_min(child.distance(p), parent.distance(p), k)
            });
        }
        values
    }
}

#[derive(Clone, Copy, Debug)]
pub struct Grid {
    pub origin: Vec3,
    pub step: f32,
    pub size: [u32; 3],
}

impl Grid {
    /// Grille couvrant la boîte avec deux points de marge de chaque côté, pour fermer la peau.
    pub fn covering((lo, hi): (Vec3, Vec3), step: f32) -> Self {
        let cells = (hi - lo) / step;
        Self {
            origin: lo - Vec3::splat(2.0 * step),
            step,
            size: cells.to_array().map(|c| c.ceil() as u32 + 5),
        }
    }

    pub fn len(&self) -> usize {
        self.size.iter().map(|s| *s as usize).product()
    }

    pub fn is_empty(&self) -> bool {
        self.len() == 0
    }

    /// Abaisse chaque point de la boîte à `min(actuel, f(point))`.
    fn splat(&self, values: &mut [f32], (lo, hi): (Vec3, Vec3), f: impl Fn(Vec3) -> f32) {
        let first = ((lo - self.origin) / self.step).ceil().max(Vec3::ZERO);
        let last = ((hi - self.origin) / self.step).floor();
        let size = self.size.map(|s| s as usize);
        let from = first.to_array().map(|c| c as usize);
        // Borne exclue ; une boîte vide donne une plage vide.
        let to: [usize; 3] =
            std::array::from_fn(|a| ((last[a] + 1.0).max(0.0) as usize).min(size[a]));
        for z in from[2]..to[2] {
            for y in from[1]..to[1] {
                let row = (z * size[1] + y) * size[0];
                if from[0] >= to[0] {
                    return;
                }
                for (x, value) in (from[0]..to[0]).zip(&mut values[row + from[0]..row + to[0]]) {
                    let p = self.origin + Vec3::new(x as f32, y as f32, z as f32) * self.step;
                    *value = value.min(f(p));
                }
            }
        }
    }
}
