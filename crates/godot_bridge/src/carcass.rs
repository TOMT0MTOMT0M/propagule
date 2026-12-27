//! Un corps mort pour Godot : `creature_mesh::rig::Carcass` (spec 034). Le pont ne fait que convertir ;
//! aucune règle ici. Classe à part de `BodyRig` : une carcasse se couche sans corps qui marche, et la
//! pose vivante peut venir du pont comme de `rig.gd`. Mètres, secondes, radians, Y vers le haut.
//!
//! **Fil d'exécution : le fil principal seulement.** Une entrée refusée prévient et ne change rien.

use std::sync::Arc;

use creature_mesh::glam::{Mat3, Vec2, Vec3};
use creature_mesh::rig::{BodyPlan, Capsule, Carcass, Flesh, Fold, Frame, Rest, Touch};
use godot::builtin::{Basis, Transform3D};
use godot::classes::{PhysicsDirectSpaceState3D, PhysicsRayQueryParameters3D};
use godot::prelude::*;

use crate::creature::CreatureBody;

/// La carcasse d'un corps. Une instance par corps.
#[derive(GodotClass)]
#[class(base = RefCounted, init)]
struct BodyCarcass {
    base: Base<RefCounted>,
    plan: Option<Arc<BodyPlan>>,
    capsules: Vec<Capsule>,
    touch: Touch,
    dead: Option<Carcass>,
}

#[godot_api]
impl BodyCarcass {
    /// Lit le corps. `thick`, `taper` : capsules de `flesh.gd` ; `points`, `bones`, `weights` : la peau au
    /// repos (`feet_mesh` de `creature.gd`), autant d'os par point que de poids. Peau vide : le corps se
    /// pose sur ses capsules, un peu trop haut. Faux si le corps est refusé.
    #[func]
    fn setup(
        &mut self,
        body: Option<Gd<CreatureBody>>,
        thick: PackedFloat32Array,
        taper: PackedFloat32Array,
        points: PackedVector3Array,
        bones: PackedInt32Array,
        weights: PackedFloat32Array,
    ) -> bool {
        let Some(body) = body else {
            return refuse("setup: no body");
        };
        let bound = body.bind();
        let Some((recipe, skeleton, _)) = bound.anatomy() else {
            return refuse("setup: no recipe loaded");
        };
        let mut plan = match BodyPlan::read(recipe, skeleton) {
            Ok(plan) => plan,
            Err(why) => return refuse(&format!("setup: {why}")),
        };
        plan.find_mast(bound.eye_bones());
        let count = plan.bones.len();
        let pairs = thick.as_slice().iter().zip(taper.as_slice());
        let measured: Vec<Capsule> = pairs
            .map(|(&thick, &taper)| Capsule { thick, taper })
            .filter(|c| c.thick.is_finite() && c.taper.is_finite())
            .collect();
        self.capsules = if measured.len() == count {
            measured
        } else {
            Flesh::bare(&plan)
        };
        let held = main_bones(points.len(), bones.as_slice(), weights.as_slice());
        let skin = points.as_slice().iter().map(|p| vec3(*p)).zip(held);
        self.touch = Touch::of(&plan, skin.filter(|(p, _)| p.is_finite()));
        self.plan = Some(Arc::new(plan));
        self.dead = None;
        true
    }

    /// Couche le corps tout de suite. `rest` : milieu du corps, au sol ; `side` : flanc au sol, −1 le
    /// gauche, 1 le droit. Sans effet, et vrai, si ce corps est déjà mort.
    #[func]
    fn lie_dead(
        &mut self,
        rest: Vector3,
        heading: f64,
        side: i64,
        seed: i64,
        space: Option<Gd<PhysicsDirectSpaceState3D>>,
    ) -> bool {
        if self.dead.is_some() {
            return true;
        }
        let Some(plan) = self.plan.clone() else {
            return refuse("lie_dead: call setup first");
        };
        let Some(space) = space else {
            return refuse("lie_dead: no physics space");
        };
        if !rest.is_finite() || !heading.is_finite() {
            return refuse("lie_dead: the place is not finite");
        }
        let rest = Rest {
            at: vec3(rest),
            heading,
            side: if side < 0 { -1.0 } else { 1.0 },
            seed: seed as u64,
        };
        let capsules = self.capsules.clone();
        self.dead = Some(Carcass::lying(
            plan,
            capsules,
            &self.touch,
            rest,
            &mut ground(space),
        ));
        true
    }

    /// Le corps tombe de `living` (la pose montrée, os par os, dans le monde) et finit en `rest`, comme
    /// `lie_dead`. `folds` : ses ailes, dictionnaires de `BodyRig.folds` ; `pace` : son élan au sol, en
    /// m/s (x, z).
    #[func]
    #[allow(clippy::too_many_arguments)]
    fn die(
        &mut self,
        living: Array<Transform3D>,
        folds: Array<VarDictionary>,
        pace: Vector2,
        rest: Vector3,
        heading: f64,
        side: i64,
        seed: i64,
        space: Option<Gd<PhysicsDirectSpaceState3D>>,
    ) -> bool {
        if self.dead.is_some() {
            return true;
        }
        if !self.lie_dead(rest, heading, side, seed, space.clone()) {
            return false;
        }
        let (Some(dead), Some(space)) = (self.dead.take(), space) else {
            return false;
        };
        let living: Vec<Frame> = living.iter_shared().map(frame).collect();
        let folds: Vec<Fold> = folds.iter_shared().map(|read| fold(&read)).collect();
        let pace = Vec2::new(pace.x, pace.y);
        self.dead = Some(dead.fall(&living, &folds, pace, &mut ground(space)));
        true
    }

    /// Une image de chute : pose de chaque os dans le monde. Une fois couché, rien ne se calcule.
    #[func]
    fn advance(
        &mut self,
        delta: f64,
        space: Option<Gd<PhysicsDirectSpaceState3D>>,
    ) -> Array<Transform3D> {
        let (Some(dead), Some(space)) = (&mut self.dead, space) else {
            return Array::new();
        };
        let pose = dead.advance(delta, &mut ground(space));
        pose.iter().map(transform).collect()
    }

    #[func]
    fn is_dead(&self) -> bool {
        self.dead.is_some()
    }

    #[func]
    fn is_settled(&self) -> bool {
        self.dead.as_ref().is_some_and(Carcass::is_settled)
    }

    /// Où poser la gueule ; `from` : sa place. `Vector3.INF` sur un corps vivant.
    #[func]
    fn feeding_point(&self, from: Vector3) -> Vector3 {
        let dead = self.dead.as_ref().filter(|_| from.is_finite());
        dead.map_or(Vector3::INF, |d| vector(d.feeding_point(vec3(from))))
    }

    /// `front`, `back`, `girth`, `tall` du corps couché, en mètres, depuis sa place. Vide s'il vit.
    #[func]
    fn lying_frame(&self) -> VarDictionary {
        let Some(dead) = &self.dead else {
            return VarDictionary::new();
        };
        let [front, back, girth, tall] = dead.frame();
        vdict! { "front" => front, "back" => back, "girth" => girth, "tall" => tall }
    }

    /// Les ailes, mêmes clés que `BodyRig.folds`.
    #[func]
    fn folds(&self) -> Array<VarDictionary> {
        let folds = self.dead.iter().flat_map(Carcass::folds);
        folds.map(fold_dictionary).collect()
    }

    /// L'origine du monde change : la carcasse reste à sa place.
    #[func]
    fn shift(&mut self, by: Vector3) {
        if let Some(dead) = self.dead.as_mut().filter(|_| by.is_finite()) {
            dead.shift(vec3(by));
        }
    }
}

fn refuse(why: &str) -> bool {
    godot_warn!("BodyCarcass.{why}");
    false
}

/// Le sol de `space` : un rayon par question, mêmes réglages que les pieds de `BodyRig`.
fn ground(
    mut space: Gd<PhysicsDirectSpaceState3D>,
) -> impl FnMut(Vec3, Vec3) -> Option<(Vec3, Vec3)> {
    let mut ray = PhysicsRayQueryParameters3D::new_gd();
    move |from, to| {
        ray.set_from(vector(from));
        ray.set_to(vector(to));
        let hit = space.intersect_ray(&ray);
        let read = |key: &str| hit.get(key)?.try_to::<Vector3>().ok();
        Some((vec3(read("position")?), vec3(read("normal")?)))
    }
}

/// L'os que chaque point de peau suit le plus. Vide si les listes ne vont pas ensemble.
fn main_bones(points: usize, bones: &[i32], weights: &[f32]) -> Vec<usize> {
    if points == 0
        || bones.len() != weights.len()
        || !bones.len().is_multiple_of(points)
        || bones.is_empty()
    {
        return Vec::new();
    }
    let slots = bones.len() / points;
    let held = bones.chunks(slots).zip(weights.chunks(slots));
    held.map(|(bones, weights)| {
        let most = (0..slots).max_by(|a, b| weights[*a].total_cmp(&weights[*b]));
        most.map_or(0, |k| bones[k].max(0) as usize)
    })
    .collect()
}

// Copies de `body_rig.rs`, privées là-bas : à mettre en commun quand il sera libre.

fn fold_dictionary(fold: &Fold) -> VarDictionary {
    vdict! {
        "open" => fold.open,
        "rate" => fold.rate,
        "spar" => &packed(&fold.spar),
        "inner" => &packed(&fold.inner),
        "outer" => &packed(&fold.outer),
        "fan" => fold.fan,
        "arm" => fold.arm,
        "frame" => basis(&fold.frame),
    }
}

/// Ce que la chute lit d'une aile vivante : son ouverture seulement.
fn fold(read: &VarDictionary) -> Fold {
    let share = |key: &str| {
        let value = read.get(key).and_then(|v| v.try_to::<f64>().ok());
        value.filter(|v| v.is_finite()).unwrap_or(0.0)
    };
    Fold {
        open: share("open"),
        fan: share("fan"),
        arm: share("arm"),
        ..Fold::default()
    }
}

fn vector(v: Vec3) -> Vector3 {
    Vector3::new(v.x, v.y, v.z)
}

fn vec3(v: Vector3) -> Vec3 {
    Vec3::new(v.x, v.y, v.z)
}

fn basis(m: &Mat3) -> Basis {
    Basis::from_cols(vector(m.x_axis), vector(m.y_axis), vector(m.z_axis))
}

fn transform(frame: &Frame) -> Transform3D {
    Transform3D::new(basis(&frame.basis), vector(frame.origin))
}

fn frame(read: Transform3D) -> Frame {
    let [x, y, z] = [read.basis.col_a(), read.basis.col_b(), read.basis.col_c()];
    Frame {
        origin: vec3(read.origin),
        basis: Mat3::from_cols(vec3(x), vec3(y), vec3(z)),
    }
}

fn packed(points: &[Vec3]) -> PackedVector3Array {
    points.iter().copied().map(vector).collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_point_follows_its_heaviest_bone() {
        let bones = [3, 5, 0, 7, 1, 0];
        let weights = [0.4, 0.6, 0.0, 0.2, 0.1, 0.7];
        assert_eq!(main_bones(2, &bones, &weights), vec![5, 0]);
        assert!(main_bones(2, &bones[..5], &weights[..5]).is_empty());
        assert!(main_bones(0, &[], &[]).is_empty());
    }
}
