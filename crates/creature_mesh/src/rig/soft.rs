//! Chairs molles : chaque os porteur traîne une masse amortie qui retarde sur lui (ventre, gorge,
//! cuisses), et chaque articulation pliée fronce la peau autour d'elle. Le résultat est donné au
//! shader de peau, os par os.
//!
//! Portage de `godot/locomotion/soft_flesh.gd`, gardé pour les corps que le pont ne pose pas : mêmes
//! constantes, même ordre, mêmes arrondis (scalaires en `f64`, vecteurs en `f32`). Changer un réglage
//! ici oblige à le changer là-bas.

use super::math::{angle_between, clamp, length, limit, Frame};
use super::BodyPlan;
use fast_surface_nets::glam::{Vec3, Vec4};

/// Taille des tableaux du shader.
pub const SLOTS: usize = 80;

/// Un os, sa chair, et ce que la chair garde d'une image à l'autre.
#[derive(Clone, Copy, Debug, Default)]
struct Lump {
    parent: Option<usize>,
    /// Pli contre le tronc : il se défroisse peu à peu, au lieu de suivre l'articulation.
    eases: bool,
    long: f32,
    /// Débattement permis, en mètres ; nul : os sans chair molle.
    soft: f32,
    /// Flexion au repos avec l'os parent, en radians.
    angle: f32,
    mass: Vec3,
    pace: Vec3,
    was: Vec3,
    went: Vec3,
}

#[derive(Clone, Debug)]
pub struct SoftFlesh {
    lumps: Vec<Lump>,
    /// Pulsation propre des chairs, en rad/s.
    beat: f64,
    /// xyz : retard de la chair, en mètres.
    lag: Vec<Vec4>,
    /// Articulation de tête, puis de queue, de chaque os : place au repos, w : flexion en radians.
    near: Vec<Vec4>,
    far: Vec<Vec4>,
    born: bool,
}

impl SoftFlesh {
    pub fn new(plan: &BodyPlan) -> Self {
        let mut near = vec![Vec4::ZERO; SLOTS];
        let mut far = near.clone();
        let mut lumps: Vec<Lump> = Vec::with_capacity(plan.bones.len());
        for (i, bone) in plan.bones.iter().enumerate() {
            if i < SLOTS {
                near[i] = bone.head.extend(0.0);
                far[i] = bone.tail.extend(0.0);
            }
            let angle = bone.parent.map_or(0.0, |parent| {
                angle_between(plan.bones[parent].direction, bone.direction)
            });
            lumps.push(Lump {
                parent: bone.parent,
                eases: !bone.limb && bone.parent.is_some_and(|p| plan.trunk.contains(&p)),
                long: bone.length as f32,
                angle: angle as f32,
                ..Lump::default()
            });
        }
        for &i in &plan.trunk {
            lumps[i].soft = (0.55 * plan.bones[i].radius_tail) as f32;
        }
        for &i in &plan.neck {
            lumps[i].soft = (0.50 * plan.bones[i].radius_head) as f32;
        }
        for leg in &plan.legs {
            lumps[leg.upper].soft = (0.32 * plan.bones[leg.upper].radius_head) as f32;
        }
        lumps.truncate(SLOTS);
        Self {
            lumps,
            beat: 20.0 / (plan.hip_height / 0.4).sqrt(),
            lag: vec![Vec4::ZERO; SLOTS],
            near,
            far,
            born: false,
        }
    }

    /// Réception d'un saut ou d'un vol, `speed` en m/s vers le bas : les chairs continuent de
    /// descendre, butent et remontent.
    pub fn impact(&mut self, speed: f64) {
        let push = Vec3::new(0.0, (-speed.min(7.0) * 1.6) as f32, 0.0);
        for lump in self.lumps.iter_mut().filter(|lump| lump.soft > 0.0) {
            lump.pace += push;
        }
    }

    /// Le corps n'a pas été suivi un moment : la prochaine image n'y lit ni vitesse ni secousse.
    pub fn skip(&mut self) {
        self.born = false;
    }

    /// L'origine du monde change : les places gardées bougent de `by`.
    pub fn shift(&mut self, by: Vec3) {
        for lump in &mut self.lumps {
            lump.was += by;
        }
    }

    /// Une image : `shown`, la pose de chaque os dans le monde. Faux, et rien ne change, s'il y
    /// manque un os ou si le pas est invalide.
    pub fn follow(&mut self, shown: &[Frame], delta: f64) -> bool {
        if shown.len() < self.lumps.len() || !(delta >= 0.0 && delta.is_finite()) {
            return false;
        }
        let dt = clamp(delta, 0.002, 0.034) as f32;
        let since = delta.max(0.001) as f32;
        let (pull, drag) = ((-self.beat * self.beat) as f32, (0.28 * self.beat) as f32);
        for (i, lump) in self.lumps.iter_mut().enumerate() {
            let along = shown[i].basis.y_axis;
            // Un parent précède ses enfants : il tient dans les tableaux lui aussi.
            if let Some(parent) = lump.parent {
                let bend = angle_between(shown[parent].basis.y_axis, along);
                let fold = (bend - f64::from(lump.angle)).abs() as f32;
                self.near[i].w = fold;
                let held = &mut self.far[parent].w;
                *held = if lump.eases {
                    (f64::from(*held) * 0.9).max(f64::from(fold)) as f32
                } else {
                    fold
                };
            }
            if lump.soft <= 0.0 {
                continue;
            }
            let at = shown[i].origin + along * lump.long * 0.5;
            let mut speed = (at - lump.was) / since;
            if !self.born || length(speed) > 80.0 {
                speed = lump.went;
            }
            let jolt = limit((speed - lump.went) / since, 60.0);
            lump.was = at;
            lump.went = speed;
            lump.pace += (lump.mass * pull - lump.pace * drag - jolt * 0.75) * dt;
            lump.mass += lump.pace * dt;
            // Plus la chair s'étire, plus elle résiste.
            let soft = f64::from(lump.soft);
            let out = lump.mass * (soft / (soft + length(lump.mass))) as f32;
            self.lag[i] = out.extend(0.0);
        }
        self.born = true;
        true
    }

    pub fn lag(&self) -> &[Vec4] {
        &self.lag
    }

    pub fn near(&self) -> &[Vec4] {
        &self.near
    }

    pub fn far(&self) -> &[Vec4] {
        &self.far
    }
}
