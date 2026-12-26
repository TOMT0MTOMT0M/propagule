//! Squelette tiré de la recette : un os par segment placé, copies symétriques comprises.

use crate::heads::{Face, HeadKind};
use creature_core::tissue::{Claws, Foot, Joint};
use creature_core::{Layout, PartKind, Recipe, SegmentKind, Side};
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
    /// Porté par la tête, il s'écarte de la bouche pour mordre, comme un rayon d'étoile. Faux pour les pièces
    /// buccales et les joues, que la tête porte telles quelles.
    pub petal: bool,
    /// Ce que le bout du membre pose au sol, et ses griffes ou ses ongles.
    pub foot: Foot,
    pub claws: Option<Claws>,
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
    /// La tête que le régime demande. Sans régime écrit, celle d'avant.
    pub head: Option<Face>,
    /// Des pattes articulées : des tubes de cuticule, sans chair autour.
    pub shelled: bool,
}

/// Part de cuticule, en 255es du rayon, à partir de laquelle un bout de patte est un tube.
const TUBE: u8 = 205;

/// Au-dessous de cette longueur, en rayons de sa base, ce que porte la tête est une joue, pas un rayon.
const JOWL: f32 = 2.0;

/// Une patte dont la cuticule s'épaissit de la hanche au bout. Une bête à os que son poids oblige à
/// grossir ses os les grossit tous ensemble : les siens restent égaux.
///
/// Une recette que le joueur façonne casserait ce critère : `shape::braced` monte chaque os jusqu'à 255,
/// la hanche rejoint alors le tarse. À revoir le jour où il façonnera un arthropode (lot C4).
fn is_shelled(recipe: &Recipe) -> bool {
    let segments = recipe.segments();
    let above = |i: usize| {
        let p = usize::from(segments[i].parent?);
        (segments[p].kind == SegmentKind::Limb).then_some(p)
    };
    (0..segments.len()).any(|tip| {
        let Some(shin) = above(tip) else { return false };
        let hip = std::iter::successors(Some(shin), |i| above(*i)).last();
        let hip = &segments[hip.unwrap_or(shin)].tissue;
        let (tip, shin) = (segments[tip].tissue.bone, segments[shin].tissue.bone);
        hip.joint == Joint::Fused && tip >= TUBE && tip >= shin && shin > hip.bone
    })
}

impl Skeleton {
    pub fn of(recipe: &Recipe) -> Self {
        let mut skeleton = Self::of_layout(&Layout::of(recipe));
        skeleton.shelled = is_shelled(recipe);
        for bone in &mut skeleton.bones {
            let tissue = &recipe.segments()[bone.source].tissue;
            bone.fused = bone.parent.is_some() && tissue.joint == Joint::Fused;
            bone.petal = !skeleton.shelled && bone.length() >= JOWL * bone.radius_head;
            (bone.foot, bone.claws) = (tissue.foot, tissue.claws);
        }
        if let Some(diet) = recipe.diet() {
            skeleton.set_head(recipe, HeadKind::of(diet));
        }
        skeleton
    }

    /// Impose une tête, et y lit la place de la première paire d'yeux.
    pub(crate) fn set_head(&mut self, recipe: &Recipe, kind: HeadKind) {
        let bones = &self.bones;
        let eye = (recipe.parts().iter())
            .filter(|p| p.kind == PartKind::Eye && p.mirrored)
            .find_map(|p| {
                let segment = usize::from(p.place.segment);
                let i = bones.iter().position(|b| b.source == segment)?;
                // Le bout arrondi compte dans la place, comme dans `creature_core::part`.
                let bone = &bones[i];
                let along = f32::from(p.place.attach) / 255.0 * (bone.length() + bone.radius_tail);
                let turn = f32::from(p.place.angle) / 256.0 * std::f32::consts::TAU;
                let ahead = !bones.iter().any(|b| b.parent == Some(i));
                ahead.then_some((along / bone.length(), turn))
            });
        self.head = Some(Face { kind, eye });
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
                petal: true,
                foot: Foot::Plantigrade,
                claws: None,
                head,
                tail,
                radius_head: s.radius_start as f32 * 0.001,
                radius_tail: s.radius_end as f32 * 0.001,
                rest_global,
                rest_local,
            });
        }
        Self {
            bones,
            head: None,
            shelled: false,
        }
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
