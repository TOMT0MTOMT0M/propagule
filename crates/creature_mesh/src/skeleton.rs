//! Squelette tiré de la recette : un os par segment placé, copies symétriques comprises.

use crate::heads::Face;
use creature_core::tissue::{Claws, Foot, Joint};
use creature_core::{Diet, Layout, Recipe, SegmentKind, Side};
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
        if let Some(gene) = recipe.head() {
            skeleton.head = Face::written(recipe, gene, &skeleton.bones);
        } else if let Some(diet) = recipe.diet().filter(|_| !skeleton.shelled) {
            skeleton.head = Face::read(recipe, diet, &skeleton.bones);
        }
        skeleton
    }

    /// Impose une tête : la forme de l'os et la place de l'œil restent celles de la recette.
    pub(crate) fn set_head(&mut self, recipe: &Recipe, worn: Face) {
        let read = Face::read(recipe, Diet::Grazer, &self.bones);
        self.head = Some(Face {
            eye: read.and_then(|f| f.eye),
            globe: read.and_then(|f| f.globe),
            ..worn
        });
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

    /// Le bout d'axe le plus en avant : la tête du plan de pose (`BodyPlan::head`).
    pub fn front(&self) -> Option<usize> {
        let axis = (0..self.bones.len()).filter(|i| self.bones[*i].kind == SegmentKind::Axis);
        // À égalité, le premier, comme dans le plan.
        axis.reduce(|best, i| {
            if self.bones[i].tail.z > self.bones[best].tail.z {
                i
            } else {
                best
            }
        })
    }

    /// Ce corps porte un vrai crâne : sa bouche se place sur la chair d'une tête, pas sur un os nu.
    pub fn has_skull(&self) -> bool {
        crate::anatomy::head(self).is_some()
    }

    /// Le vrai bout du museau, lu sur la chair (spec 047, règle 13) : où finirait l'os de tête pour que son bout
    /// rond touche l'avant de la tête. Sans crâne, ou si la chair finit avec l'os : le bout de l'os, au bit près.
    pub fn muzzle(&self) -> Option<Vec3> {
        let i = self.front()?;
        let tip = &self.bones[i];
        let built = crate::anatomy::head(self).and_then(|head| head.front(i, tip));
        Some(built.unwrap_or(tip.tail))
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
