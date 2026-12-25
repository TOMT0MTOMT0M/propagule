//! Le corps vu par ce qui le touche : une capsule à deux rayons le long de chaque os. Portage de
//! `godot/locomotion/flesh.gd`, sauf la mesure sur la peau, faite par l'appelant.

use super::math::Frame;
use super::plan::BodyPlan;
use fast_surface_nets::glam::Vec3;

/// Rayon de la capsule d'un os au départ, puis ce qu'il gagne jusqu'au bout.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Capsule {
    pub thick: f32,
    pub taper: f32,
}

#[derive(Clone, Debug)]
pub struct Flesh {
    /// Dans le monde, par os : départ et axe. À jour après chaque image d'un corps ailé.
    pub from: Vec<Vec3>,
    pub axis: Vec<Vec3>,
    /// Carré de la longueur de chaque os.
    pub square: Vec<f32>,
    pub capsules: Vec<Capsule>,
    /// Os du dos et de la queue, puis cou et tête, puis pattes de droite et de gauche.
    pub rear: Vec<usize>,
    pub front: Vec<usize>,
    pub legs: [Vec<usize>; 2],
}

impl Flesh {
    /// Capsules réduites aux rayons de la recette, sans mesure de la peau.
    pub fn bare(plan: &BodyPlan) -> Vec<Capsule> {
        let bones = plan.bones.iter();
        bones
            .map(|b| Capsule {
                thick: b.radius_head as f32,
                taper: (b.radius_tail - b.radius_head) as f32,
            })
            .collect()
    }

    pub(crate) fn new(plan: &BodyPlan, capsules: Vec<Capsule>) -> Self {
        let count = plan.bones.len();
        let mut legs = [Vec::new(), Vec::new()];
        for leg in &plan.legs {
            let list = &mut legs[usize::from(leg.side > 0.0)];
            list.extend(leg.root.into_iter().chain([leg.upper, leg.lower]));
        }
        let square = plan.bones.iter().map(|b| b.length * b.length);
        Self {
            from: vec![Vec3::ZERO; count],
            axis: vec![Vec3::ZERO; count],
            square: square.map(|s| s.max(0.000_001) as f32).collect(),
            capsules,
            rear: plan.trunk.iter().chain(&plan.tail).copied().collect(),
            front: plan.neck.iter().copied().chain([plan.head]).collect(),
            legs,
        }
    }

    /// Décale ce qui est une place du monde. Sans `..` : un champ neuf doit dire ici ce qu'il est.
    pub(super) fn shift(&mut self, by: Vec3) {
        let Self {
            from,
            axis: _,
            square: _,
            capsules: _,
            rear: _,
            front: _,
            legs: _,
        } = self;
        for place in from {
            *place += by;
        }
    }

    pub(crate) fn follow(&mut self, plan: &BodyPlan, pose: &[Frame]) {
        for (i, frame) in pose.iter().enumerate() {
            self.from[i] = frame.origin;
            self.axis[i] = frame.basis.y_axis * plan.bones[i].length as f32;
        }
    }

    /// `point` sorti des os de `among`, à `margin` de la peau.
    pub fn push(&self, mut point: Vec3, margin: f32, among: &[usize]) -> Vec3 {
        for &i in among {
            let off = point - self.from[i];
            let t = (off.dot(self.axis[i]) / self.square[i]).clamp(0.0, 1.0);
            let away = off - self.axis[i] * t;
            let capsule = self.capsules[i];
            let radius = capsule.thick + capsule.taper * t + margin;
            let gap = away.length_squared();
            if gap < radius * radius {
                point += away * (radius / gap.max(0.000_000_01).sqrt() - 1.0);
            }
        }
        point
    }

    /// Sorti du dos, de la tête, puis des pattes de ce côté.
    pub(crate) fn clear(&self, point: Vec3, margin: f32, side: f64) -> Vec3 {
        let point = self.push(point, margin, &self.rear);
        let point = self.push(point, margin, &self.front);
        self.push(point, margin, &self.legs[usize::from(side > 0.0)])
    }
}
