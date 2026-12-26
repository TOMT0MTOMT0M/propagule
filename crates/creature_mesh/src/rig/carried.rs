//! Bras qui balancent, et os portés : mât, pédoncule, rayon d'étoile, croissant.

use super::math::*;
use super::{BodyPlan, Rig};
use std::f64::consts::TAU;

/// Penché du mât vers ce qu'il fixe, en radians.
const MAST_LEAN: f64 = 0.14;
/// Écart d'un os porté à sa pose rigide, en radians, au plus.
const CARRIED_SWAY: f64 = 0.09;

impl Rig {
    pub(super) fn pose_arms(&mut self, plan: &BodyPlan) {
        for chain in &plan.arms {
            let root = &plan.bones[chain[0]];
            let beat = (TAU * self.gait.phase(0, -root.side)).sin() * self.moving;
            for (k, &i) in chain.iter().enumerate() {
                let bone = &plan.bones[i];
                let Some(parent) = bone.parent else {
                    continue;
                };
                let joint = k as f64 - if root.fused { 1.0 } else { 0.0 };
                let mut angle = beat * (0.16 - 0.05 * joint);
                if joint == 1.0 {
                    angle -= 0.35 * self.gait.run;
                }
                angle += (self.time * 0.9 + joint + root.side).sin() * 0.03;
                if bone.fused {
                    angle = 0.0;
                }
                let mut turned = self.turned[parent] * about_side(angle);
                let slide = self.slide.share();
                if slide > 0.0 && !bone.fused {
                    // Bras ouverts, en balancier.
                    let wide = if joint == 0.0 { 0.75 } else { 0.10 };
                    let wave = 0.22 * self.judder(4.0 + root.side + joint);
                    turned *= about_ahead(root.side * wide * slide + wave);
                }
                let at = self.on_bone(plan, parent, bone.head);
                if plan.shelled && self.flare > 0.0 && !bone.fused {
                    // Bouche au sol, pinces et faux restent au-dessus.
                    let way = unit(turned * bone.direction);
                    turned = arc(way, self.off_the_floor(plan, i, at, way)) * turned;
                }
                self.place(plan, i, turned, at);
            }
        }
    }

    /// L'os suit son parent d'un bloc, et son bout cède un peu aux accélérations. L'orientation
    /// du parent est lue dans sa pose affichée, pas supposée.
    pub(super) fn pose_carried(&mut self, plan: &BodyPlan, list: &[usize], delta: f64) {
        for &i in list {
            let bone = &plan.bones[i];
            let Some(parent) = bone.parent else {
                continue;
            };
            let support = self.pose[parent];
            let mut base = support.basis * plan.bones[parent].rest.basis.transpose();
            let from = support.origin + base * (bone.head - plan.bones[parent].head);
            let mut arm = base * (bone.tail - bone.head);
            if plan.mast == Some(i) {
                // Le mât prend le regard : il tourne autour de la verticale et se penche vers la
                // cible.
                let lean = about(unit(base.x_axis), MAST_LEAN - f64::from(self.gaze.y));
                let watch = about_up(f64::from(self.gaze.x)) * lean;
                base = watch * base;
                arm = watch * arm;
            }
            let flared = self.flared(i, base, arm);
            if let Some(way) = flared {
                base = arc(unit(arm), way) * base;
                arm = way * bone.length as f32;
            }
            let tip = from + arm;
            let mut sway = self.sway[i];
            // Première image ou téléportation : aucun élan.
            if sway.at.is_finite() && distance(tip, sway.at) < 80.0 * delta {
                let speed = (tip - sway.at) / delta as f32;
                sway.rate -= limit(speed - sway.speed, 60.0 * delta);
                sway.speed = speed;
            }
            sway.at = tip;
            let w = 26.0 / (bone.length.max(0.02) / 0.3).powf(0.4);
            let (off, rate) = Spring::new(w, 0.45, delta).step3(sway.off, sway.rate);
            sway.off = limit(off, CARRIED_SWAY * bone.length);
            sway.rate = rate;
            self.sway[i] = sway;
            let mut held = unit(arm + sway.off);
            if flared.is_some() {
                held = self.off_the_floor(plan, i, from, held);
            }
            let turned = arc(unit(arm), held) * base;
            self.place(plan, i, turned, from);
        }
    }
}
