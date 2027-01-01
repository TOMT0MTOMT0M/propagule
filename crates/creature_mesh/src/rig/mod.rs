//! Du mouvement donné par la simulation (position, vitesse, cap) à la pose de tous les os.
//!
//! Portage de `godot/locomotion/rig.gd` et de ce qu'il appelle : mêmes règles, même ordre, mêmes
//! constantes. Changer un réglage ici oblige à le changer là-bas tant que les deux existent. La
//! fidélité se mesure en rejouant des traces : `examples/rig_replay.rs`.
//!
//! Aucune animation : pieds posés par lancer de rayon, corps porté par des ressorts au-dessus de
//! ses appuis, colonne qui suit les ceintures, queue et cou qui traînent leur inertie.
//!
//! Ni hasard ni physique ici : les rayons au sol ([`Ground`]) et les coups d'œil ([`Whim`]) sont
//! donnés par l'appelant. Même suite d'entrées, même suite de poses.

mod air;
#[cfg(test)]
mod bite_tests;
mod carcass;
mod carried;
mod drive;
mod ends;
mod fall;
mod fallen;
#[cfg(test)]
mod fallen_tests;
mod feet;
mod flesh;
mod flesh_table;
mod gait;
mod hollow;
mod legs;
mod math;
mod mouth;
mod place;
mod plan;
mod slide;
mod soft;
#[cfg(test)]
mod tests;
mod trunk;
mod tug;
mod wings;
mod world;

pub use carcass::Carcass;
pub use drive::JointDrive;
pub use fallen::{lay, Bed, LaidWing, Lying, Rest, Touch};
pub use feet::Foot;
pub use flesh::{Capsule, Flesh};
pub use flesh_table::{body_flesh, bottom, eater_mouth, Bottom, RIB_UNDER};
pub use gait::Gait;
pub use hollow::{Hollow, Print};
pub use math::Frame;
pub use mouth::Reach;
pub use place::{Hide, Maw, Place, Ring};
pub use plan::{BodyPlan, Girdle, Leg, PlanBone, Wing};
pub use soft::SoftFlesh;
pub use tug::{Hold, Strain, Tug};
pub use wings::{Fold, Wings};
pub use world::{Ability, Air, Glance, Ground, Motion, Whim};

use fast_surface_nets::glam::{Mat3, Vec2, Vec3};
use math::{clamp, climb, ease, lerp, mix, move_toward};
use std::fmt;
use std::sync::Arc;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum RigError {
    /// Pas de colonne entre la racine et la tête.
    NoTrunk,
    /// Aucune patte qui touche le sol : rien ne porte ce corps.
    NoLegs,
    /// Il faut une capsule par os.
    Capsules { bones: usize, given: usize },
}

impl fmt::Display for RigError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::NoTrunk => write!(f, "rig: no spine between root and head"),
            Self::NoLegs => write!(f, "rig: no standing leg"),
            Self::Capsules { bones, given } => {
                write!(f, "rig: {given} capsules for {bones} bones")
            }
        }
    }
}

impl std::error::Error for RigError {}

/// Un pied vient de se poser (le signal `footfall`).
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Footfall {
    pub leg: usize,
    pub at: Vec3,
    pub normal: Vec3,
    pub yaw: f64,
    pub radius: f64,
}

/// Une ceinture : hauteur portée par ressort, bascule, rotation et report du poids.
#[derive(Clone, Copy, Debug, Default)]
struct Support {
    height: f64,
    velocity: f64,
    /// Élan des pas posés, rendu en quelques images et non d'un coup.
    shock: f64,
    ground: f64,
    ground_velocity: f64,
    yaw: f64,
    roll: f64,
    sway: f64,
}

impl Support {
    /// Décale ce qui est une place du monde. Sans `..` : un champ neuf doit dire ici ce qu'il est.
    fn shift(&mut self, by: Vec3) {
        let Self {
            height,
            velocity: _,
            shock: _,
            ground,
            ground_velocity: _,
            yaw: _,
            roll: _,
            sway: _,
        } = self;
        *height += f64::from(by.y);
        *ground += f64::from(by.y);
    }
}

/// Mouvement d'un os porté : écart du bout à sa pose rigide et sa vitesse, puis place et vitesse
/// de ce bout.
#[derive(Clone, Copy, Debug)]
struct Sway {
    off: Vec3,
    rate: Vec3,
    at: Vec3,
    speed: Vec3,
}

impl Sway {
    /// Décale ce qui est une place du monde. Sans `..` : un champ neuf doit dire ici ce qu'il est.
    fn shift(&mut self, by: Vec3) {
        let Self {
            off: _,
            rate: _,
            at,
            speed: _,
        } = self;
        *at += by;
    }
}

const STILL: Sway = Sway {
    off: Vec3::ZERO,
    rate: Vec3::ZERO,
    at: Vec3::INFINITY,
    speed: Vec3::ZERO,
};

/// Plus longue image jouée d'un seul pas pour une bête, en secondes ; au-delà, deux pas.
const LONGEST: f64 = 1.0 / 55.0;

/// Le corps d'une créature à l'écran. Purement visuel : rien d'ici n'est synchronisé.
#[derive(Clone, Debug)]
pub struct Rig {
    plan: Arc<BodyPlan>,
    able: Ability,
    gait: Gait,
    feet: Vec<Foot>,
    footfalls: Vec<Footfall>,
    pose: Vec<Frame>,
    drive: JointDrive,
    flesh: Flesh,
    wings: Wings,
    supports: Vec<Support>,
    /// Rotation de chaque os depuis son repos.
    turned: Vec<Mat3>,
    tail_at: Vec<Vec3>,
    tail_velocity: Vec<Vec3>,
    tail_root: Vec3,
    pitch: f64,
    pitch_velocity: f64,
    roll: f64,
    roll_velocity: f64,
    bend: f64,
    gaze: Vec2,
    gaze_velocity: Vec2,
    gaze_goal: Vec2,
    glance: Vec2,
    glance_left: f64,
    steady_height: f64,
    gasp: f64,
    time: f64,
    moving: f64,
    /// Secondes depuis l'arrêt, puis place et cap du corps à cet arrêt.
    still: f64,
    still_at: ([f32; 2], f64),
    velocity: Vec3,
    ground_roll: f64,
    load: Vec<f32>,
    /// En l'air ou dans l'eau : aucun pied ne porte.
    flying: bool,
    /// Un sol a été trouvé : la hauteur du corps en vient.
    landed: bool,
    /// Part de nage et de vol porté, de 0 à 1, puis phase des gestes de nage, en tours.
    wet: f64,
    /// Cou relevé du nageur, en radians.
    crest: f64,
    soaring: f64,
    stroke: f64,
    /// Part de la colonne dans la nage : faible chez qui rame.
    sinuous: f64,
    reach: Reach,
    /// Part dont les métapodes se couchent sous un tronc descendu pour la bouche.
    crouch: f64,
    /// Part dont les genoux se lèvent quand ce tronc passe plus bas qu'eux.
    knees_up: f64,
    /// Cible pour laquelle le corps s'est préparé ([`Reach::brace`]), et tronc fléchi, de 0 à 1,
    /// pendant que ses pattes avant s'écartent.
    braced_for: Option<Vec3>,
    squat: f64,
    /// Part, lissée, dont un corps aux pattes écartées se porte au-dessus de sa cible.
    over: f64,
    /// Organes autour de la bouche, et leur ouverture, de 0 à 1.
    crown: Vec<mouth::Petal>,
    flare: f64,
    /// Os et rotations avant la prise ; vides sans prise.
    idle: (Vec<Frame>, Vec<Mat3>),
    /// Affaissement de chaque ceinture pour qu'aucune patte portante ne soit tendue à bout.
    sink: Vec<f32>,
    need: Vec<f32>,
    /// Écartement du genou ou du coude hors du tronc, par patte.
    swivel: Vec<f32>,
    tubes: Vec<legs::Tube>,
    neck: Vec<Vec3>,
    /// Sortie des pattes avant le sol, de 0 à 1 ; ballant dû aux accélérations du corps.
    reach_out: f64,
    dangle: Vec3,
    dangle_rate: Vec3,
    last_velocity: Vec3,
    /// Réception : force de l'arrivée, puis temps écoulé depuis.
    brace: f64,
    since_landing: f64,
    aloft: bool,
    fall: f64,
    /// Repos : côté qui porte (-1 à 1).
    lean: f64,
    sway: Vec<Sway>,
    slide: slide::Slide,
    /// Jarret lié au genou ([`Self::link_hocks`]).
    hocks: bool,
    /// Place du corps (x, hauteur, z) et hauteur du sol à l'image d'avant.
    came: Option<(Vec3, f64)>,
}

impl Rig {
    /// `capsules` : chair de chaque os, mesurée sur la peau ([`Flesh::bare`] sans peau). Le corps
    /// n'a pas de place dans le monde avant le premier [`Self::reset`].
    pub fn new(
        plan: Arc<BodyPlan>,
        able: Ability,
        capsules: Vec<Capsule>,
    ) -> Result<Self, RigError> {
        let bones = plan.bones.len();
        if capsules.len() != bones {
            return Err(RigError::Capsules {
                bones,
                given: capsules.len(),
            });
        }
        if plan.trunk.is_empty() {
            return Err(RigError::NoTrunk);
        }
        if plan.legs.is_empty() || plan.girdles.is_empty() {
            return Err(RigError::NoLegs);
        }
        let flesh = Flesh::new(&plan, capsules);
        Ok(Self::fresh(plan, able, flesh))
    }

    fn fresh(plan: Arc<BodyPlan>, able: Ability, flesh: Flesh) -> Self {
        let mut reach = f64::INFINITY;
        let mut spread: f64 = 0.0;
        for leg in &plan.legs {
            reach = reach.min(leg.reach);
            let hip = plan.bones[leg.upper].head;
            spread = spread.max(f64::from((leg.contact.x - hip.x).abs()));
        }
        let (bones, legs) = (plan.bones.len(), plan.legs.len());
        let girdles = plan.girdles.len();
        // Quatre pattes en éventail (la mante) courent en trot.
        let gallop_from = if plan.shelled {
            f64::INFINITY
        } else {
            able.gallop_from
        };
        // Patte articulée d'arthropode : elle garde sa loi.
        let spans = (!plan.shelled).then(|| [0, girdles - 1].map(|pair| plan.span(pair)));
        Self {
            gait: Gait::new(girdles, plan.hip_height, reach, spread, gallop_from)
                .fitted(able.mass, spans),
            feet: vec![Foot::default(); legs],
            footfalls: Vec::with_capacity(legs),
            pose: vec![Frame::IDENTITY; bones],
            drive: JointDrive::new(bones),
            wings: Wings::new(&plan),
            supports: vec![Support::default(); girdles],
            turned: vec![Mat3::IDENTITY; bones],
            tail_at: vec![Vec3::ZERO; plan.tail.len()],
            tail_velocity: vec![Vec3::ZERO; plan.tail.len()],
            tail_root: Vec3::ZERO,
            pitch: 0.0,
            pitch_velocity: 0.0,
            roll: 0.0,
            roll_velocity: 0.0,
            bend: 0.0,
            gaze: Vec2::ZERO,
            gaze_velocity: Vec2::ZERO,
            gaze_goal: Vec2::ZERO,
            glance: Vec2::ZERO,
            glance_left: 0.0,
            steady_height: 0.0,
            gasp: 0.0,
            time: 0.0,
            moving: 0.0,
            still: 0.0,
            still_at: ([f32::INFINITY; 2], 0.0),
            velocity: Vec3::ZERO,
            ground_roll: 0.0,
            load: vec![0.0; bones],
            flying: false,
            landed: false,
            wet: 0.0,
            crest: 0.0,
            soaring: 0.0,
            stroke: 0.0,
            sinuous: if able.paddles { 0.3 } else { 1.0 },
            reach: Reach::default(),
            crouch: 0.0,
            knees_up: 0.0,
            braced_for: None,
            squat: 0.0,
            over: 0.0,
            crown: Vec::new(),
            flare: 0.0,
            idle: (Vec::new(), Vec::new()),
            sink: vec![0.0; girdles],
            need: vec![0.0; girdles],
            swivel: vec![0.0; legs],
            tubes: Vec::with_capacity(plan.trunk.len()),
            neck: Vec::with_capacity(plan.neck.len() + 1),
            reach_out: 0.0,
            dangle: Vec3::ZERO,
            dangle_rate: Vec3::ZERO,
            last_velocity: Vec3::ZERO,
            brace: 0.0,
            since_landing: f64::INFINITY,
            aloft: false,
            fall: 0.0,
            lean: 0.0,
            sway: vec![STILL; bones],
            slide: slide::Slide::default(),
            hocks: false,
            came: None,
            plan,
            able,
            flesh,
        }
    }

    /// Marche redressée au pas et au trot (décision 325). Faux à la création : c'est l'appelant qui dit
    /// qui la prend, `stands_tall` de `creature.gd` dans le jeu, et pour une bête son bâti
    /// ([`crate::fauna::stands_tall`]). Sans effet hors de quatre pattes dressées. Survit à [`Self::reset`].
    pub fn stand_tall(&mut self, tall: bool) {
        self.gait.tall = tall;
    }

    /// Genou et jarret arrière plient ensemble (décision 350) : toute bête de la faune, pas encore le joueur. Faux à la
    /// création. Survit à [`Self::reset`].
    pub fn link_hocks(&mut self, on: bool) {
        self.hocks = on;
    }

    /// Repose le corps à cette place, immobile et sans mémoire (`setup`, `move_to`). La cible de la
    /// bouche reste.
    pub fn reset(&mut self, motion: &Motion, ground: &mut Ground) {
        let (flesh, reach, tall) = (self.flesh.clone(), self.reach, self.gait.tall);
        let hocks = self.hocks;
        let crown = std::mem::take(&mut self.crown);
        *self = Self::fresh(Arc::clone(&self.plan), self.able, flesh);
        self.reach = reach;
        self.gait.tall = tall;
        self.hocks = hocks;
        self.crown = crown;
        self.stand(motion, ground);
    }

    /// Pose tous les pieds, le sol cherché autour de `top`. Vrai si chacun l'a trouvé.
    fn plant_from(
        &mut self,
        plan: &BodyPlan,
        motion: &Motion,
        top: f64,
        ground: &mut Ground,
    ) -> bool {
        let mut whole = true;
        for (i, leg) in plan.legs.iter().enumerate() {
            let at = self.home(plan, leg, motion, 0.0, 0.0);
            let ((goal, normal), hit) = self.cast_from(plan, at, top, ground);
            whole &= hit;
            self.feet[i] = Foot {
                yaw: motion.heading,
                spot: goal,
                goal,
                contact: goal,
                normal,
                goal_normal: normal,
                ..Foot::default()
            };
        }
        whole
    }

    /// Pieds au sol, tronc au-dessus, tout le reste à sa place de repos. Tant qu'aucun sol n'est là
    /// (terrain pas encore chargé), `landed` reste faux et chaque image cherche.
    fn stand(&mut self, motion: &Motion, ground: &mut Ground) {
        let plan = Arc::clone(&self.plan);
        self.landed = self.plant_from(&plan, motion, feet::BIRTH_TOP, ground);
        if !self.landed {
            if let Some(tall) = Self::find_ground(motion, ground) {
                self.plant_from(&plan, motion, tall, ground);
                self.landed = true;
            }
        }
        for i in 0..self.supports.len() {
            let under = self.ground_under(&plan, i, motion);
            self.supports[i].ground = under;
            self.supports[i].height = under + plan.girdles[i].stand;
        }
        self.steady_height = self.mean_height();
        self.pose_spine(&plan, motion);
        self.pose_rest(&plan);
        for (k, i) in plan.tail.iter().enumerate() {
            self.tail_at[k] = self.motor_point(motion, plan.bones[*i].tail);
            self.tail_velocity[k] = Vec3::ZERO;
        }
        self.tail_root = self.pose[plan.trunk[0]].origin;
    }

    /// Avance d'une image et rend la pose de chaque os dans le monde. `look` : point regardé.
    /// Un pas de temps nul ou invalide ne change rien.
    pub fn advance(
        &mut self,
        motion: &Motion,
        delta: f64,
        look: Option<[f32; 3]>,
        ground: &mut Ground,
        whim: &mut dyn Whim,
    ) -> &[Frame] {
        self.footfalls.clear();
        if !(delta > 0.0 && delta.is_finite()) {
            return &self.pose;
        }
        let now = Vec3::new(motion.position[0], motion.height as f32, motion.position[1]);
        if let (true, true, Some((at, floor))) = (self.hocks, delta > LONGEST, self.came) {
            // Une image longue se joue en deux : le genou arrière s'écrasait à la pose, faute d'un pas entre deux.
            let half = 0.5 * delta;
            let mid = mix(at, now, 0.5);
            let halfway = Motion {
                position: [mid.x, mid.z],
                height: f64::from(mid.y),
                floor_height: lerp(floor, motion.floor_height, 0.5),
                heading: motion.heading - motion.turn_rate * half,
                ..*motion
            };
            self.tick(&halfway, half, look, ground, whim);
            self.tick(motion, half, look, ground, whim);
        } else {
            self.tick(motion, delta, look, ground, whim);
        }
        self.came = Some((now, motion.floor_height));
        &self.pose
    }

    /// Un pas de temps, d'un seul tenant.
    fn tick(
        &mut self,
        motion: &Motion,
        delta: f64,
        look: Option<[f32; 3]>,
        ground: &mut Ground,
        whim: &mut dyn Whim,
    ) {
        if !self.landed && Self::find_ground(motion, ground).is_some() {
            self.recover(motion, ground);
        }
        let plan = Arc::clone(&self.plan);
        let plan = &*plan;
        self.time += delta;
        let flat =
            motion.forward() * motion.speed as f32 + self.reach.step + Vec2::from(motion.slide);
        self.velocity = Vec3::new(flat.x, self.velocity.y, flat.y);
        let afloat = motion.afloat();
        let share = |on: bool| if on { 1.0 } else { 0.0 };
        self.flying = motion.air == Air::Flight || afloat;
        self.wet = move_toward(self.wet, share(afloat), delta * 2.5);
        self.crest = move_toward(self.crest, motion.crest, delta * 1.2);
        self.soaring = move_toward(self.soaring, share(motion.flying), delta * 2.5);
        self.stroke +=
            delta * (0.35 + 1.5 * motion.speed / self.able.dive_speed) / plan.hip_height.powf(0.4);
        // Tourner sur place demande aussi des pas : la vitesse des pieds compte, pas celle du
        // corps.
        let turning = motion.turn_rate.abs() * plan.hip_height * 0.55;
        let sidling = f64::from(self.reach.step.length());
        let pace = motion.speed.max(turning).max(sidling);
        let slipping = self.feel_slide(plan, motion, delta, ground);
        // Emporté, il ne marche plus : le cycle des pas s'arrête.
        let pace = if slipping { 0.0 } else { pace };
        let walking = pace > 0.12 && !motion.flying && !afloat;
        self.moving = move_toward(self.moving, share(walking), delta * 4.0);
        if !self.flying {
            let way = motion.forward();
            let grade = climb(self.normals(), Vec3::new(way.x, 0.0, way.y));
            let grade = f64::from(grade.abs()).min(0.6);
            self.gait.grade = lerp(self.gait.grade, grade, ease(4.0, delta));
            self.gait.advance(pace, delta);
        }
        self.feel_landing(plan, motion, delta);
        self.advance_feet(plan, motion, walking, delta, ground);
        self.advance_supports(plan, motion, delta);
        self.pose_spine(plan, motion);
        self.clear_ground(plan, motion, ground);
        self.relieve(plan, motion, walking, delta);
        // La tête avant les pattes : pour porter la bouche à sa cible, le tronc peut encore
        // descendre.
        self.pose_head(plan, motion, look.map(Vec3::from), delta, whim);
        self.reach_mouth(plan, motion, delta);
        self.pose_legs(plan, delta);
        self.pose_arms(plan);
        self.pose_tail(plan, motion, delta);
        self.pose_carried(plan, &plan.carried, delta);
        if !self.wings.folds.is_empty() {
            self.flesh.follow(plan, &self.pose);
            let (turned, pose) = (&mut self.turned, &mut self.pose);
            self.wings
                .pose(plan, motion, turned, pose, &self.flesh, delta);
        }
        self.pose_carried(plan, &plan.wing_carried, delta);
        for (leg, foot) in plan.legs.iter().zip(&self.feet) {
            for bone in &leg.bones {
                self.load[*bone] = foot.load as f32;
            }
        }
        self.drive.resolve(plan, &self.pose, &self.load, delta);
        if !self.is_sound(plan) {
            self.recover(motion, ground);
        }
    }

    /// L'origine du monde change : toutes les places gardées bougent de `by`, aucune vitesse ni
    /// direction. L'image suivante est celle qu'on aurait eue sans cela. Sans `..` : un champ neuf
    /// doit dire ici s'il est une place.
    pub fn shift(&mut self, by: Vec3) {
        let Self {
            plan: _,
            able: _,
            gait: _,
            feet,
            footfalls,
            pose,
            drive: _,
            flesh,
            wings,
            supports,
            turned: _,
            tail_at,
            tail_velocity: _,
            tail_root,
            pitch: _,
            pitch_velocity: _,
            roll: _,
            roll_velocity: _,
            bend: _,
            gaze: _,
            gaze_velocity: _,
            gaze_goal: _,
            glance: _,
            glance_left: _,
            steady_height,
            gasp: _,
            time: _,
            moving: _,
            still: _,
            still_at,
            velocity: _,
            ground_roll: _,
            load: _,
            flying: _,
            landed: _,
            wet: _,
            crest: _,
            soaring: _,
            stroke: _,
            sinuous: _,
            reach,
            crouch: _,
            knees_up: _,
            braced_for,
            squat: _,
            over: _,
            crown: _,
            flare: _,
            idle,
            sink: _,
            need: _,
            swivel: _,
            tubes,
            neck,
            reach_out: _,
            dangle: _,
            dangle_rate: _,
            last_velocity: _,
            brace: _,
            since_landing: _,
            aloft: _,
            fall: _,
            lean: _,
            sway,
            slide,
            hocks: _,
            came,
        } = self;
        for frame in pose.iter_mut().chain(&mut idle.0) {
            frame.origin += by;
        }
        for place in tail_at.iter_mut().chain(neck).chain(braced_for) {
            *place += by;
        }
        *tail_root += by;
        *steady_height += f64::from(by.y);
        still_at.0[0] += by.x;
        still_at.0[1] += by.z;
        footfalls.iter_mut().for_each(|step| step.at += by);
        feet.iter_mut().for_each(|foot| foot.shift(by));
        supports.iter_mut().for_each(|support| support.shift(by));
        sway.iter_mut().for_each(|sway| sway.shift(by));
        tubes.iter_mut().for_each(|tube| tube.shift(by));
        flesh.shift(by);
        wings.shift(by);
        reach.shift(by);
        slide.shift(by);
        if let Some((at, floor)) = came {
            *at += by;
            *floor += f64::from(by.y);
        }
    }

    /// Aucune valeur non finie dans ce qui passe d'une image à l'autre.
    fn is_sound(&self, plan: &BodyPlan) -> bool {
        let mut sum = self.pitch + self.roll + self.pitch_velocity + self.roll_velocity + self.bend;
        sum += f64::from(self.gaze.x + self.gaze.y);
        for s in &self.supports {
            sum += s.height + s.velocity + s.ground + s.shock;
        }
        for foot in &self.feet {
            sum += f64::from(foot.spot.length() + foot.hang.length());
            sum += foot.heel + foot.curl + foot.flex;
        }
        for at in &self.tail_at {
            sum += f64::from(at.length());
        }
        sum.is_finite() && self.pose[plan.head].is_finite()
    }

    /// Dernier recours : tout repart de la pose de repos, à la place donnée par la simulation.
    fn recover(&mut self, motion: &Motion, ground: &mut Ground) {
        self.pitch = 0.0;
        self.pitch_velocity = 0.0;
        self.roll = 0.0;
        self.roll_velocity = 0.0;
        self.bend = 0.0;
        self.velocity = Vec3::ZERO;
        self.last_velocity = Vec3::ZERO;
        self.dangle = Vec3::ZERO;
        self.dangle_rate = Vec3::ZERO;
        self.gaze = Vec2::ZERO;
        self.gaze_velocity = Vec2::ZERO;
        self.sink.fill(0.0);
        self.swivel.fill(0.0);
        self.sway.fill(STILL);
        self.supports.fill(Support::default());
        self.slide = slide::Slide::default();
        self.stand(motion, ground);
    }

    /// Le corps quitte le sol ou le retrouve : la réception fléchit selon la vitesse de chute.
    fn feel_landing(&mut self, plan: &BodyPlan, motion: &Motion, delta: f64) {
        self.since_landing += delta;
        let air = motion.air == Air::Flight;
        if air {
            self.fall = (-motion.rise).max(0.0);
        } else if self.aloft && !self.flying {
            let size = plan.hip_height.sqrt();
            self.brace = clamp(0.08 + 0.05 * self.fall / size, 0.10, 0.22);
            self.since_landing = 0.0;
            // Arrivé lancé, il se reçoit sur une diagonale et court déjà sur l'autre.
            let running = plan.girdles.len() == 2 && motion.speed > self.gait.speed_at(0.15);
            if running {
                self.gait.cycle = 0.0;
            }
            for (leg, foot) in plan.legs.iter().zip(&mut self.feet) {
                let first = (leg.side > 0.0) == (leg.girdle == 0);
                foot.brief = 0.11 * size * (1.0 + 0.5 * leg.girdle as f64);
                if running && !first {
                    foot.brief = clamp(0.5 / self.gait.frequency.max(0.1), 0.12, 0.45);
                }
            }
        }
        self.aloft = air;
    }

    /// Le corps encaisse un coup : il plie comme à la réception d'un saut, et bascule. Vitesses en
    /// rad/s : `pitch` baisse la tête, `roll` penche vers la gauche. Sa place ne change pas.
    pub fn take_blow(&mut self, pitch: f64, roll: f64) {
        self.pitch_velocity += pitch;
        self.roll_velocity += roll;
        self.brace = 0.2;
        self.since_landing = 0.0;
    }

    /// Enfoncement du tronc après la réception, en part de la hauteur : il descend, puis remonte.
    fn bracing(&self, plan: &BodyPlan) -> f64 {
        if self.since_landing > 2.0 {
            return 0.0;
        }
        let t = self.since_landing / (0.13 * plan.hip_height.sqrt());
        self.brace * t * (1.0 - t).exp()
    }

    fn mean_height(&self) -> f64 {
        let sum: f64 = self.supports.iter().map(|s| s.height).sum();
        sum / self.supports.len().max(1) as f64
    }

    /// Point du repos `rest`, porté par l'os `bone` déjà posé.
    fn on_bone(&self, plan: &BodyPlan, bone: usize, rest: Vec3) -> Vec3 {
        self.pose[bone].origin + self.turned[bone] * (rest - plan.bones[bone].head)
    }

    /// Pose l'os `i` à `at`, tourné de `turned` depuis son repos.
    fn place(&mut self, plan: &BodyPlan, i: usize, turned: Mat3, at: Vec3) {
        self.turned[i] = turned;
        self.pose[i] = Frame {
            origin: at,
            basis: turned * plan.bones[i].rest.basis,
        };
    }

    /// Oriente un os d'un point à l'autre en gardant sa charnière : pas de vrille parasite.
    fn aim(&mut self, plan: &BodyPlan, i: usize, span: [Vec3; 2], pole: Vec3, rest_pole: Vec3) {
        let frame = math::hinge_frame(math::unit(span[1] - span[0]), pole);
        let rest = math::hinge_frame(plan.bones[i].direction, rest_pole);
        self.place(plan, i, frame * rest.transpose(), span[0]);
    }

    // --- Ce que lit le reste du jeu ---

    pub fn plan(&self) -> &Arc<BodyPlan> {
        &self.plan
    }

    /// Pose de chaque os dans le monde (`pose` et `shown`, qui ne font qu'un).
    pub fn pose(&self) -> &[Frame] {
        &self.pose
    }

    pub fn feet(&self) -> &[Foot] {
        &self.feet
    }

    /// Pieds posés pendant la dernière image.
    pub fn footfalls(&self) -> &[Footfall] {
        &self.footfalls
    }

    pub fn gait(&self) -> &Gait {
        &self.gait
    }

    /// Tonus de 0 à 1 par os, pour le shader de peau.
    pub fn tone(&self) -> &[f32] {
        &self.drive.tone
    }

    pub fn wings(&self) -> &Wings {
        &self.wings
    }

    /// Capsules du corps, là où les ailes les ont lues à cette image.
    pub fn flesh(&self) -> &Flesh {
        &self.flesh
    }

    /// Part de vol porté, de 0 à 1, en fondu : pour une caméra qui prend du champ.
    pub fn soaring(&self) -> f64 {
        self.soaring
    }

    /// Point de la pose de repos, porté par la position et le cap de la simulation.
    pub fn motor_point(&self, motion: &Motion, rest: Vec3) -> Vec3 {
        let center = self.plan.center;
        let local = rest - Vec3::new(0.0, center.y, center.z);
        let [x, z] = motion.position;
        let flat = Vec3::new(x, self.mean_height() as f32, z);
        flat + math::about_up(motion.heading) * local
    }
}

/// Fréquence d'un corps de cette taille : les petits bougent vite.
fn quickened(rate: f64, plan: &BodyPlan) -> f64 {
    rate / plan.hip_height.powf(0.4)
}
