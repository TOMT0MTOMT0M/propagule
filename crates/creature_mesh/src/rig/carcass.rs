//! La carcasse (spec 034) : un corps mort, sa pose et ce que le jeu y lit. Elle se couche tout de suite
//! ([`Carcass::lying`]) ou tombe d'abord de la pose vivante ([`Carcass::fall`], dans `fall.rs`).

use super::fall::Falling;
use super::fallen::{felt, lay_on, span, Bed, Feeler, Floor, Lying, Rest, Touch};
use super::flesh::Capsule;
use super::math::*;
use super::{BodyPlan, Fold, Frame, Ground};
use fast_surface_nets::glam::{Mat3, Vec3};
use std::collections::HashMap;
use std::f64::consts::FRAC_PI_2;
use std::sync::Arc;

/// Repli de l'éventail d'une aile morte : assez ouvert pour que la toile suive ses rayons couchés. Au-delà
/// de 0,2 l'étoffe la rangerait contre le dos, en lame dressée.
const DEAD_FAN: f64 = 0.2;

/// Un corps mort, qui tombe ou qui gît.
#[derive(Clone, Debug)]
pub struct Carcass {
    pub(super) plan: Arc<BodyPlan>,
    pub(super) capsules: Vec<Capsule>,
    pub(super) master: Vec<usize>,
    pub(super) feelers: Vec<Vec<Feeler>>,
    pub(super) rest: Rest,
    /// Le sol déjà sondé, dans le repère de `rest.at`.
    pub(super) known: HashMap<(i32, i32), f32>,
    pub(super) laid: Lying,
    pub(super) falling: Option<Falling>,
    pub(super) pose: Vec<Frame>,
    pub(super) folds: Vec<Fold>,
}

impl Carcass {
    /// La carcasse déjà couchée : la pose finale, tout de suite.
    pub fn lying(
        plan: Arc<BodyPlan>,
        capsules: Vec<Capsule>,
        touch: &Touch,
        rest: Rest,
        ground: &mut Ground,
    ) -> Self {
        let mut floor = Floor::new(rest.at, span(&plan), ground);
        let laid = lay_on(&plan, &capsules, touch, &rest, &mut floor);
        let known = floor.known;
        let (master, feelers) = felt(&plan, &capsules, touch);
        let mut made = Self {
            pose: laid.pose.clone(),
            folds: Vec::new(),
            plan,
            capsules,
            master,
            feelers,
            rest,
            known,
            laid,
            falling: None,
        };
        made.folds = made.dead_folds(1.0);
        made
    }

    /// De combien chaque os a tourné depuis le repos.
    fn turned(&self, pose: &[Frame]) -> Vec<Mat3> {
        let bones = self.plan.bones.iter().zip(pose);
        bones
            .map(|(b, f)| f.basis * b.rest.basis.transpose())
            .collect()
    }

    /// Les ailes telles que l'étoffe les lit, tirées de la pose du moment, dans l'ordre de celles du corps
    /// vivant : par paire. `soft` : où en est la chute, de 0 à 1.
    pub(super) fn dead_folds(&self, soft: f64) -> Vec<Fold> {
        let plan = &*self.plan;
        let turned = self.turned(&self.pose);
        let way = |i: usize| turned[i] * plan.bones[i].direction;
        let behind = if self.laid.bed == Bed::Flank {
            FRAC_PI_2
        } else {
            0.0
        };
        let wings = plan.wings.iter().enumerate();
        let made = wings.map(|(k, wing)| {
            let mut spar: Vec<Vec3> = wing.spar.iter().map(|i| self.pose[*i].origin).collect();
            spar.extend(wing.spar.last().map(|i| self.tip(*i)));
            let long = |ray: &Vec<usize>| ray.iter().map(|i| plan.bones[*i].length).sum::<f64>();
            Fold {
                wing: k,
                side: wing.side,
                pair: wing.pair,
                open: 0.0,
                rate: 0.0,
                spar,
                inner: wing.rays.iter().map(|ray| way(ray[0])).collect(),
                outer: wing
                    .rays
                    .iter()
                    .map(|ray| way(ray[ray.len() - 1]))
                    .collect(),
                length: wing.rays.iter().map(|ray| long(ray) as f32).collect(),
                fan: DEAD_FAN,
                arm: 1.0,
                // L'étoffe reste du côté `frame.x`. Sur le flanc, les deux ailes sont derrière le dos.
                frame: turned[wing.trunk] * about_ahead(behind * wing.side * soft),
            }
        });
        let mut made: Vec<Fold> = made.collect();
        made.sort_by_key(|fold| fold.pair);
        made
    }

    pub(super) fn tip(&self, i: usize) -> Vec3 {
        let bone = &self.plan.bones[i];
        let turned = self.pose[i].basis * bone.rest.basis.transpose();
        self.pose[i].origin + turned * (bone.tail - bone.head)
    }

    // --- Ce que la simulation lit ---

    pub fn is_settled(&self) -> bool {
        self.falling.is_none()
    }

    pub fn pose(&self) -> &[Frame] {
        &self.pose
    }

    pub fn folds(&self) -> &[Fold] {
        &self.folds
    }

    /// La pose couchée, et ce qu'elle n'a pas pu tenir.
    pub fn laid(&self) -> &Lying {
        &self.laid
    }

    /// Où poser la gueule : la surface du ventre ou du flanc, du côté du mangeur dont la gueule est en
    /// `from`, et jamais sous le sol (règle 10).
    pub fn feeding_point(&self, from: Vec3) -> Vec3 {
        let plan = &*self.plan;
        let low = self.rest.at.y;
        let mut best = (f32::INFINITY, self.rest.at);
        for &i in &plan.trunk {
            let (head, axis) = (self.pose[i].origin, self.tip(i) - self.pose[i].origin);
            let along = (from - head).dot(axis) / axis.length_squared().max(1e-6);
            // Pas aux bouts : ce serait le poitrail ou la croupe.
            let t = along.clamp(0.15, 0.85);
            let radius = self.capsules[i].thick + self.capsules[i].taper * t;
            let middle = head + axis * t;
            let mut out = from - middle;
            out -= axis * (out.dot(axis) / axis.length_squared().max(1e-6));
            // Un mangeur au ras du sol mord le bas du flanc, pas dessous.
            out.y = out.y.max(-0.35 * out.length());
            let mut point = middle + unit(out) * radius;
            point.y = point.y.max(low.min(middle.y));
            let far = point.distance_squared(from);
            if far < best.0 {
                best = (far, point);
            }
        }
        best.1
    }

    /// Le corps couché, en mètres, mesuré comme `measure` d'`open_bodies.gd` mesure le corps debout, mais
    /// depuis [`Rest::at`] : devant, derrière, demi-largeur du tronc, hauteur.
    pub fn frame(&self) -> [f64; 4] {
        let plan = &*self.plan;
        let ahead = about_up(self.rest.heading) * Vec3::Z;
        let (mut front, mut back, mut girth, mut top) = (0.0_f32, 0.0_f32, 0.05_f32, 0.0_f32);
        let trunk = plan.trunk.iter().chain([&plan.head]);
        for &i in trunk {
            // La pose couchée, même pendant la chute : la place du corps ne change pas en route.
            let bone = &plan.bones[i];
            let turned = self.laid.turned[i];
            let head = self.laid.pose[i].origin - self.rest.at;
            let end = if i == plan.head {
                plan.muzzle
            } else {
                bone.tail
            };
            let tail = head + turned * (end - bone.head);
            for (p, radius) in [(head, bone.radius_head), (tail, bone.radius_tail)] {
                let radius = radius as f32;
                front = front.max(p.dot(ahead) + radius);
                back = back.max(radius - p.dot(ahead));
                if i != plan.head {
                    girth = girth.max(radius);
                    top = top.max(p.y + radius);
                }
            }
        }
        [front, back, girth, top].map(f64::from)
    }

    /// Le monde se recentre : tout ce qui est une place bouge (règle 10 bis).
    pub fn shift(&mut self, by: Vec3) {
        self.rest.at += by;
        let laid = &mut self.laid;
        for frame in self.pose.iter_mut().chain(&mut laid.pose) {
            frame.origin += by;
        }
        let spars = self.folds.iter_mut().flat_map(|f| &mut f.spar);
        for place in spars.chain(laid.wings.iter_mut().flat_map(|w| &mut w.spar)) {
            *place += by;
        }
        if let Some(falling) = &mut self.falling {
            falling.shift(&self.plan, by);
        }
    }
}
