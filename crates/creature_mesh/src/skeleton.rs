//! Squelette tiré de la recette : un os par segment placé, copies symétriques comprises.

use creature_core::tissue::Joint;
use creature_core::{Layout, Recipe, SegmentKind, Side};
use fast_surface_nets::glam::{Affine3A, Quat, Vec3};

#[derive(Clone, Copy, Debug)]
pub struct Bone {
    /// Indice du parent, toujours inférieur au sien.
    pub parent: Option<usize>,
    /// Segment d'origine dans la recette, et côté du plan de symétrie.
    pub source: usize,
    pub side: Side,
    pub kind: SegmentKind,
    /// Soudé à son parent : bassin, omoplate, hanche d'arthropode.
    pub fused: bool,
    pub head: Vec3,
    pub tail: Vec3,
    pub radius_head: f32,
    pub radius_tail: f32,
    /// Pose de repos en repère de la créature. L'axe Y local suit l'os.
    pub rest_global: Affine3A,
    /// Pose de repos en repère du parent.
    pub rest_local: Affine3A,
}

impl Bone {
    pub fn length(&self) -> f32 {
        self.head.distance(self.tail)
    }
}

#[derive(Clone, Debug)]
pub struct Skeleton {
    pub bones: Vec<Bone>,
}

impl Skeleton {
    pub fn of(recipe: &Recipe) -> Self {
        let mut skeleton = Self::of_layout(&Layout::of(recipe));
        for bone in &mut skeleton.bones {
            let joint = recipe.segments()[bone.source].tissue.joint;
            bone.fused = bone.parent.is_some() && joint == Joint::Fused;
        }
        skeleton
    }

    fn of_layout(layout: &Layout) -> Self {
        let metres = |p: [i32; 3]| Vec3::from(p.map(|c| c as f32 * 0.001));
        let mut bones: Vec<Bone> = Vec::with_capacity(layout.segments().len());
        for s in layout.segments() {
            let (head, tail) = (metres(s.start), metres(s.end));
            let rotation = Quat::from_rotation_arc(Vec3::Y, (tail - head).normalize());
            let rest_global = Affine3A::from_rotation_translation(rotation, head);
            let rest_local = s.parent.map_or(rest_global, |p| {
                bones[p].rest_global.inverse() * rest_global
            });
            bones.push(Bone {
                parent: s.parent,
                source: s.source,
                side: s.side,
                kind: s.kind,
                fused: false,
                head,
                tail,
                radius_head: s.radius_start as f32 * 0.001,
                radius_tail: s.radius_end as f32 * 0.001,
                rest_global,
                rest_local,
            });
        }
        Self { bones }
    }

    /// De combien monter le corps pour que ses pattes touchent `y = 0`, tel que le pose
    /// l'anatomie : le dessous d'un pied est à un rayon sous son os.
    pub fn ground_lift(&self) -> f32 {
        let limbs = self.bones.iter().filter(|b| b.kind == SegmentKind::Limb);
        let low = limbs
            .map(|b| (b.head.y - b.radius_head).min(b.tail.y - b.radius_tail))
            .fold(f32::MAX, f32::min);
        if low == f32::MAX {
            0.0
        } else {
            -low
        }
    }

    /// Matrices de skinning (pose × repos inverse) pour une rotation ajoutée à chaque os, dans
    /// son repère local.
    pub fn skinning_matrices(&self, rotations: &[Quat]) -> Vec<Affine3A> {
        let mut posed: Vec<Affine3A> = Vec::with_capacity(self.bones.len());
        for (bone, rotation) in self.bones.iter().zip(rotations) {
            let local = bone.rest_local * Affine3A::from_quat(*rotation);
            posed.push(bone.parent.map_or(local, |p| posed[p] * local));
        }
        for (pose, bone) in posed.iter_mut().zip(&self.bones) {
            *pose *= bone.rest_global.inverse();
        }
        posed
    }
}
