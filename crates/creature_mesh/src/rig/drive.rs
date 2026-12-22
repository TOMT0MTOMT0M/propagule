//! Dernière étape entre la pose voulue et la pose affichée : l'articulation atteint sa cible dans
//! l'image, et on en déduit le tonus de chaque muscle pour le montrer sous la peau. Portage de
//! `godot/locomotion/joint_drive.gd` ; c'est ici que viendrait un modèle musculaire.

use super::math::{angle_between, clamp, ease, lerp, Frame};
use super::plan::BodyPlan;

#[derive(Clone, Debug)]
pub struct JointDrive {
    /// Tonus de 0 à 1 par os, lu par le shader de peau.
    pub tone: Vec<f32>,
    bend: Vec<f32>,
}

impl JointDrive {
    pub(crate) fn new(bones: usize) -> Self {
        Self {
            tone: vec![0.0; bones],
            bend: vec![0.0; bones],
        }
    }

    /// `load` : part du poids portée par chaque os, de 0 à 1.
    pub(crate) fn resolve(&mut self, plan: &BodyPlan, wanted: &[Frame], load: &[f32], delta: f64) {
        let blend = ease(16.0, delta);
        for (i, bone) in plan.bones.iter().enumerate() {
            let Some(parent) = bone.parent else {
                continue;
            };
            let bend = angle_between(wanted[parent].basis.y_axis, wanted[i].basis.y_axis);
            let rate = (bend - f64::from(self.bend[i])).abs() / delta;
            self.bend[i] = bend as f32;
            let effort = clamp(0.75 * f64::from(load[i]) + 0.06 * rate, 0.0, 1.0);
            self.tone[i] = lerp(f64::from(self.tone[i]), effort, blend) as f32;
        }
    }
}
