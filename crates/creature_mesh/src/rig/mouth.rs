//! La bouche va à sa cible : tête et cou, puis tronc, pieds plantés (`_reach_mouth` de `rig.gd`).
//!
//! Sans mémoire ni ressort : même cible, même pose. Une cible qui tremble n'est ni lissée ni
//! dépassée ; le poids mêle les angles, os par os, de la pose ordinaire à la prise.

use super::legs::{ankle, ball, lying, REACH_FOLD};
use super::math::*;
use super::{BodyPlan, Motion, Rig};
use fast_surface_nets::glam::{Mat3, Vec2, Vec3};
use std::sync::Arc;

/// Pli de chaque vertèbre libre devant les pattes avant, puis tangage du tronc, en radians.
const REACH_SPINE: f64 = 0.40;
const REACH_PITCH: f64 = 0.80;
/// Puis descente du tronc entier, en hauteurs de hanche, pour qui a la bouche trop haut perchée.
const REACH_DROP: f64 = 0.60;
/// Une bête à pattes articulées penche au plus d'autant, puis plie ses pattes, genoux en l'air : elle
/// garde l'abdomen bas.
const REACH_SQUAT_PITCH: f64 = 0.26;
/// Vide gardé sous le ventre, en hauteurs de hanche.
const REACH_CLEAR: f64 = 0.02;
/// Tête : pli par articulation du cou, en radians, et penchant à piquer plus raide que la ligne qui
/// mène à la cible (1 : pas plus).
const HEAD_BEND: f64 = 1.0;
const HEAD_STEEP: f64 = 0.3;
const HEAD_YAW: f64 = 1.25;
/// Cou : écart à son port par articulation, en radians ; longueur la plus courte, en part de la
/// sienne ; mou gardé avant d'appeler le tronc.
const NECK_BEND: f64 = 0.50;
const NECK_FOLD: f64 = 0.70;
const NECK_SLACK: f64 = 0.04;
/// Écart toléré à une limite du tronc, en mètres.
const LOOSE: f64 = 0.000_01;
/// Pattes avant écartées avant de descendre : distance à plat du pied à l'épaule descendue, en part
/// de cuisse + jambe, et sens depuis l'avant, en radians.
const SPREAD_FAR: f64 = 0.55;
const SPREAD_OUT: f64 = 0.95;
/// Patte écartée la plus pliée, en part de cuisse + jambe.
const SPREAD_FOLD: f64 = 0.32;
/// Un corps écarte ses pattes si, serrées, ses métapodes devaient se coucher de plus que cette part.
const SPREAD_NEED: f64 = 0.5;
/// Descente de plus qu'il gagne alors, en part de cou + tête.
const SPREAD_DEEPER: f64 = 0.25;
/// Report de côté du tronc entre ses pattes écartées, en hauteurs de hanche, au plus.
const SPREAD_ASIDE: f64 = 0.08;
/// Écart de la cible, en hauteurs de hanche, qui fait choisir d'autres appuis.
const SPREAD_ANEW: f64 = 0.15;
/// Organes autour de la bouche, ouverts : angle depuis l'axe de la tête, en radians, et part gardée
/// de leur azimut, compté depuis le dessus (ceux du dessous passent sur les côtés).
const CROWN_BACK: f64 = 2.25;
const CROWN_ROUND: f64 = 0.60;
/// Un organe dont l'os s'écarte de l'axe de la tête de moins que cet angle cache la bouche.
const CROWN_HIDES: f64 = 1.40;
/// Retard du dernier organe sur le premier, en part du geste ; durées d'ouverture et de fermeture,
/// en secondes.
const CROWN_LAG: f64 = 0.45;
const CROWN_OPEN: f64 = 0.50;
const CROWN_CLOSE: f64 = 1.30;
/// Vide gardé sous un organe ouvert, en hauteurs de hanche : le sol n'est connu que sous les pieds.
const CROWN_CLEAR: f64 = 0.20;
/// Relief au plus que la cible fait supposer devant les pieds, en hauteurs de hanche.
const CROWN_HILL: f64 = 0.35;

/// Où la bouche doit aller.
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct Reach {
    /// Place de la bouche au repos, repère du corps.
    pub rest: Vec3,
    /// Os qui la porte ; aucun : la tête.
    pub bone: Option<usize>,
    /// Point du monde ; aucun : la pose ordinaire.
    pub target: Option<Vec3>,
    /// De 0, pose ordinaire, à 1, la bouche sur la cible.
    pub weight: f64,
    /// Prépare la descente : un corps haut perché écarte ses pattes avant, une à la fois. Sans cible, la bouche
    /// est menée par l'appelant : un corps sans cou cesse seulement de passer son poids d'un côté à l'autre.
    pub brace: bool,
    /// Pas que le repas impose au corps sans changer son cap, en m/s (x, z du monde).
    pub step: Vec2,
}

impl Reach {
    /// Le corps mange d'une bouche que l'appelant mène lui-même.
    pub(super) fn steadies(&self) -> bool {
        self.brace && self.target.is_none()
    }

    /// Décale ce qui est une place du monde. Sans `..` : un champ neuf doit dire ici ce qu'il est.
    pub fn shift(&mut self, by: Vec3) {
        let Self {
            rest: _,
            bone: _,
            target,
            weight: _,
            brace: _,
            step: _,
        } = self;
        if let Some(target) = target {
            *target += by;
        }
    }
}

/// Un organe porté autour de la bouche, qui s'ouvre pour la prise.
#[derive(Clone, Copy, Debug, PartialEq)]
pub(super) struct Petal {
    pub bone: usize,
    /// Sens de l'os ouvert, au repos du corps ; rang dans le geste, de 0 à 1.
    open: Vec3,
    rank: f64,
}

/// Une patte posée : hanche, cheville, place la plus basse de celle-ci, longueurs permises.
struct Stance {
    leg: usize,
    hip: Vec3,
    ankle: Vec3,
    low: Vec3,
    span: [f64; 2],
}

/// Ce que donne le tronc : pli des vertèbres libres, tangage, descente (m).
#[derive(Clone, Copy)]
struct Bow([f64; 3]);

impl Bow {
    fn plus(self, more: [f64; 3], part: f64) -> Self {
        let mut sum = self.0;
        for (value, more) in sum.iter_mut().zip(more) {
            *value += more * part;
        }
        Self(sum)
    }

    /// Tangage de la vertèbre libre de rang `free`, à partir de 1 ; 0 pour le reste du tronc.
    fn tilt(self, free: usize) -> f64 {
        self.0[1] + self.0[0] * free as f64
    }
}

/// Os au bout du cou qui porte la bouche.
struct Tip {
    bone: usize,
    /// De la base de cet os à la bouche, au repos ; longueur, pente, et sens où elle s'ouvre.
    arm: Vec3,
    size: f64,
    slope: f64,
    face: f64,
    /// Longueurs permises du cou qui y mène, et son port.
    long: f64,
    short: f64,
    port: Vec3,
}

/// Une prise, le temps d'une image.
struct Grasp<'a> {
    goal: Vec3,
    side: Vec3,
    ahead: Vec3,
    heading: f64,
    /// Aucun : la bouche est portée par le tronc.
    tip: Option<Tip>,
    chain: &'a [usize],
    pivot: Vec3,
    free: &'a [usize],
    /// Charnières des vertèbres libres, puis bout d'où part le cou.
    joints: Vec<Vec3>,
    chest_pitch: f64,
    laid: f64,
    stances: Vec<Stance>,
    /// Bouts des os du tronc, rang de vertèbre libre et garde au sol de chacun.
    ends: Vec<(Vec3, usize, f64)>,
    floor_at: Vec3,
    floor_up: Vec3,
}

/// Tête et cou pour un tronc donné : cap depuis celui du corps, tangage, nuque.
struct Fit {
    yaw: f64,
    pitch: f64,
    nape: Vec3,
}

/// Angle entre la ligne du garrot à la cible et la tête, vu de la cible, quand le cou mesure
/// `neck`.
fn corner(far: f64, size: f64, neck: f64) -> f64 {
    clamp(
        (far * far + size * size - neck * neck) / (2.0 * far * size),
        -1.0,
        1.0,
    )
    .acos()
}

impl Grasp<'_> {
    /// Où va un point du tronc quand il donne `bow`.
    fn bowed(&self, bow: Bow, point: Vec3, free: usize) -> Vec3 {
        let mut from = self.pivot;
        let mut at = self.pivot - vec3(0.0, bow.0[2], 0.0);
        for (k, joint) in self.joints[..free].iter().enumerate() {
            at += about(self.side, bow.tilt(k)) * (*joint - from);
            from = *joint;
        }
        at + about(self.side, bow.tilt(free)) * (point - from)
    }

    fn root(&self, bow: Bow) -> Vec3 {
        let free = self.free.len();
        self.bowed(bow, self.joints[free], free)
    }

    /// Ce qui manque au cou et à la tête tendus vers la cible, pour un tronc donné.
    fn missing(&self, bow: Bow) -> f64 {
        let to = self.goal - self.root(bow);
        match &self.tip {
            Some(tip) => length(to) - tip.size - tip.long * (1.0 - NECK_SLACK),
            // Portée par le tronc, la bouche descend à la bonne hauteur ; le reste est à la
            // marche.
            None => -f64::from(to.y),
        }
    }

    /// Vrai si donner encore un peu de `more` approche la bouche de sa cible.
    fn nears(&self, bow: Bow, more: [f64; 3]) -> bool {
        let root = self.root(bow);
        let mut arm = (root - self.bowed(bow, self.pivot, 0)) * more[1] as f32;
        for k in 0..self.free.len() {
            arm += (root - self.bowed(bow, self.joints[k], k)) * more[0] as f32;
        }
        let way = self.side.cross(arm) - vec3(0.0, more[2], 0.0);
        if self.tip.is_some() {
            way.dot(root - self.goal) < 0.0
        } else {
            way.y < 0.0
        }
    }

    /// Pattes ni tendues à bout ni pliées à plat, ventre au-dessus du sol.
    fn allows(&self, bow: Bow) -> bool {
        let legs = self.stances.iter().all(|s| {
            let hip = self.bowed(bow, s.hip, 0);
            let span = distance(hip, s.ankle);
            let [least, most] = s.span;
            span <= most + LOOSE && (span >= least - LOOSE || distance(hip, s.low) >= least - LOOSE)
        });
        legs && self.ends.iter().all(|&(end, free, clear)| {
            let high = (self.bowed(bow, end, free) - self.floor_at).dot(self.floor_up);
            f64::from(high) >= clear - LOOSE
        })
    }

    /// Ajoute à `bow` le moins de `more` qui suffise au cou et à la tête ; à défaut, ce qui
    /// approche le plus la bouche sans rien traverser. Une cible trop proche ne le regarde pas :
    /// le corps recule.
    fn give(&self, bow: Bow, more: [f64; 3]) -> Bow {
        if self.missing(bow) <= 0.0 || more == [0.0; 3] {
            return bow;
        }
        let mut most = 1.0;
        if !self.allows(bow.plus(more, 1.0)) {
            let mut over = 1.0;
            most = 0.0;
            for _ in 0..16 {
                let half = (most + over) * 0.5;
                if self.allows(bow.plus(more, half)) {
                    most = half;
                } else {
                    over = half;
                }
            }
        }
        // L'écart passe par un seul creux le long du chemin.
        let (mut low, mut high) = (0.0, most);
        for _ in 0..18 {
            let half = (low + high) * 0.5;
            if self.nears(bow.plus(more, half), more) {
                low = half;
            } else {
                high = half;
            }
        }
        if self.missing(bow.plus(more, high)) <= 0.0 {
            low = 0.0;
            for _ in 0..18 {
                let half = (low + high) * 0.5;
                if self.missing(bow.plus(more, half)) <= 0.0 {
                    high = half;
                } else {
                    low = half;
                }
            }
        }
        bow.plus(more, high)
    }

    fn fit(&self, tip: &Tip, bow: Bow) -> Fit {
        let root = self.root(bow);
        let mut goal = self.goal;
        // Trop près ou sous le garrot : elle vise devant, à la même hauteur, et n'entre pas dans le
        // sol. Ce qui reste est au corps, qui recule.
        let mut to = goal - root;
        let near = (tip.size - tip.short * 0.5).max(0.0);
        let beside = f64::from(Vec2::new(to.y, to.dot(self.side)).length());
        let near = (near * near - beside * beside).max(0.0).sqrt();
        goal += self.ahead * (near - f64::from(to.dot(self.ahead))).max(0.0) as f32;
        to = goal - root;
        let forward = f64::from(to.dot(self.ahead)).max(0.3 * tip.size);
        let yaw = f64::from(to.dot(self.side)).atan2(forward);
        let yaw = clamp(yaw, -HEAD_YAW, HEAD_YAW);
        let flat = f64::from(to.dot(about_up(self.heading + yaw).z_axis));
        let down = -f64::from(to.y);
        let far = f64::from(Vec2::new(flat as f32, to.y).length()).max(0.001);
        let line = down.atan2(flat);
        // Elle pique plus raide que la ligne du garrot à la cible, d'autant que la bouche est au
        // bout du museau ; dessous, la tête reste plus à plat. Toujours du même côté : jamais de
        // bascule.
        let steep = down.atan2((HEAD_STEEP * flat).max(0.1 * tip.size));
        let dive = steep - tip.face + tip.slope - line;
        let turn = if tip.face < 0.8 { 1.0 } else { -1.0 };
        let off = turn
            * clamp(
                turn * dive,
                corner(far, tip.size, tip.short),
                corner(far, tip.size, tip.long),
            );
        let joints = (self.chain.len() + 1) as f64;
        let bent = bow.tilt(self.free.len());
        let bend = (HEAD_BEND * joints).min(2.0);
        let chest = self.chest_pitch + bent;
        let pitch = clamp(line + off - tip.slope, chest - bend, chest + bend);
        let mut nape = root;
        if !self.chain.is_empty() {
            let way = goal - about_up(self.heading + yaw) * about_side(pitch) * tip.arm - root;
            let mut aim = unit(way);
            let port = about(self.side, bent) * tip.port;
            let angle = angle_between(port, aim);
            let supple = NECK_BEND * joints;
            if angle > supple {
                aim = slerp(port, aim, supple / angle);
            }
            nape += aim * clamp(length(way), tip.short, tip.long) as f32;
        }
        Fit { yaw, pitch, nape }
    }
}

impl Rig {
    /// Donne à la bouche sa cible, jusqu'au prochain appel. À poids nul ou sans cible, la pose est
    /// l'ordinaire.
    pub fn reach(&mut self, reach: Reach) {
        let bone = reach.bone.filter(|&i| i < self.plan.bones.len());
        if (self.reach.rest, self.reach.bone) != (reach.rest, bone) {
            self.crown = crown(&self.plan, bone);
        }
        self.reach = Reach {
            bone,
            target: reach.target.filter(|to| to.is_finite()),
            // Un poids non fini ne tire pas.
            weight: if reach.weight > 0.0 {
                reach.weight.min(1.0)
            } else {
                0.0
            },
            step: if reach.step.is_finite() {
                reach.step
            } else {
                Vec2::ZERO
            },
            ..reach
        };
    }

    /// Vrai quand le corps est prêt à descendre la bouche : ses pattes avant sont écartées, ou
    /// n'ont pas à l'être.
    pub fn braced(&self) -> bool {
        self.braced_for.is_some() && !self.spreading()
    }

    /// Une patte avant doit encore gagner sa place écartée.
    fn spreading(&self) -> bool {
        let busy = |f: &super::Foot| f.spread.is_some() && !(f.planted && f.rested);
        self.feet.iter().any(busy)
    }

    /// Où irait la bouche pour cette cible, à poids 1, sans que rien ne bouge. Un corps haut perché
    /// est compté pattes avant écartées.
    pub fn foresee(&mut self, motion: &Motion, target: Vec3) -> Vec3 {
        let plan = Arc::clone(&self.plan);
        let kept = (self.pose.clone(), self.turned.clone());
        if !self.idle.0.is_empty() {
            self.pose.clone_from(&self.idle.0);
            self.turned.clone_from(&self.idle.1);
        }
        let (mut grasp, mut bow) = self.solved(&plan, motion, target);
        let mut shift = Vec3::ZERO;
        if self.gait.sprawled() || self.straddles(&plan, &grasp) {
            // Pattes écartées, le corps se porte de côté au-dessus de sa cible ([`Self::aside`]) : autant la
            // rapprocher de lui.
            let now: f64 = self.supports.iter().map(|s| s.sway).sum();
            let aside = self.aside(&plan, motion, target) - now / self.supports.len() as f64;
            shift = grasp.side * aside as f32;
            (grasp, bow) = self.solved(&plan, motion, target - shift);
        }
        self.bow(&plan, &grasp, bow, 1.0);
        let at = self.mouth().0 + shift;
        (self.pose, self.turned) = kept;
        at
    }

    /// Vrai si ce corps écarterait ses pattes avant pour cette cible : `foresee` est alors moins sûr,
    /// la pose écartée n'étant pas encore prise.
    pub fn would_spread(&mut self, motion: &Motion, target: Vec3) -> bool {
        let plan = Arc::clone(&self.plan);
        let grasp = self.solved(&plan, motion, target).0;
        self.straddles(&plan, &grasp)
    }

    /// Où est la bouche dans la dernière pose, et ce qui la sépare de sa cible (infini sans
    /// cible).
    pub fn mouth(&self) -> (Vec3, f64) {
        let i = self.reach.bone.unwrap_or(self.plan.head);
        let (bone, frame) = (&self.plan.bones[i], &self.pose[i]);
        let turned = frame.basis * bone.rest.basis.transpose();
        let at = frame.origin + turned * (self.reach.rest - bone.head);
        let gap = self.reach.target.map(|target| distance(at, target));
        (at, gap.unwrap_or(f64::INFINITY))
    }

    /// Porte la bouche vers sa cible. Chacun ne prend que ce que le précédent n'a pas pu : tête et
    /// cou, vertèbres libres devant les pattes avant, tangage du tronc autour de l'arrière-train
    /// (la ceinture avant s'abaisse, ses pattes plient), descente du tronc entier si la bouche
    /// reste trop haut perchée.
    pub(super) fn reach_mouth(&mut self, plan: &BodyPlan, motion: &Motion, delta: f64) {
        self.crouch = 0.0;
        self.knees_up = 0.0;
        self.brace(plan, motion, delta);
        let weight = self.reach.weight;
        let target = self.reach.target.filter(|_| weight > 0.0);
        self.flare = if target.is_some() {
            move_toward(self.flare, 1.0, delta / CROWN_OPEN)
        } else {
            move_toward(self.flare, 0.0, delta / CROWN_CLOSE)
        };
        let Some(target) = target else {
            self.idle.0.clear();
            return;
        };
        self.idle.0.clone_from(&self.pose);
        self.idle.1.clone_from(&self.turned);
        let mut grasp = self.grasp(plan, motion, target);
        let bow = self.solve(plan, &mut grasp);
        if !self.flying {
            self.crouch = grasp.laid * (weight * 5.0).min(1.0);
            self.knees_up = grasp.laid * weight;
        }
        self.bow(plan, &grasp, bow, weight);
    }

    /// Pattes avant d'un corps haut perché : écartées et avancées une à une avant la descente,
    /// ramenées après. Le tronc fléchit tant qu'un pied doit gagner sa place.
    fn brace(&mut self, plan: &BodyPlan, motion: &Motion, delta: f64) {
        let standing = !self.flying && self.moving == 0.0;
        let goal = self.reach.target.filter(|_| self.reach.brace && standing);
        let same = match (goal, self.braced_for) {
            (Some(now), Some(before)) => {
                self.reach.weight > 0.0 || distance(now, before) < SPREAD_ANEW * plan.hip_height
            }
            (None, None) => true,
            _ => false,
        };
        if !same {
            self.braced_for = goal;
            let had = self.feet.iter().any(|foot| foot.spread.is_some());
            for foot in &mut self.feet {
                foot.spread = None;
            }
            let has = goal.is_some_and(|goal| self.spread(plan, motion, goal));
            if had || has {
                // Les pattes sont libérées, comme si le corps avait bougé.
                self.still_at.0 = [f32::INFINITY; 2];
                for foot in &mut self.feet {
                    foot.rested = false;
                }
            }
        }
        let down = if self.spreading() { 1.0 } else { 0.0 };
        let pace = 2.2 / plan.hip_height.sqrt();
        self.squat = move_toward(self.squat, down, delta * pace);
        for foot in &mut self.feet {
            let open = if foot.spread.is_some() { 1.0 } else { 0.0 };
            foot.open = lerp(foot.open, open, ease(6.0, delta));
        }
        let wide = self.gait.sprawled() || self.feet.iter().any(|foot| foot.spread.is_some());
        let over = if self.braced_for.is_some() && wide {
            1.0
        } else {
            0.0
        };
        self.over = lerp(self.over, over, ease(6.0, delta));
    }

    /// Vrai si cette prise demande d'écarter les pattes avant.
    fn straddles(&self, plan: &BodyPlan, grasp: &Grasp) -> bool {
        grasp.laid > SPREAD_NEED && plan.girdles.len() > 1 && !self.gait.sprawled()
    }

    /// Ce que le tronc se porte de côté, entre ses pattes écartées, pour être au-dessus de sa cible.
    pub(super) fn aside(&self, plan: &BodyPlan, motion: &Motion, target: Vec3) -> f64 {
        let [x, z] = motion.position;
        let off = (target - Vec3::new(x, 0.0, z)).dot(about_up(motion.heading).x_axis);
        let most = SPREAD_ASIDE * plan.hip_height;
        clamp(f64::from(off), -most, most)
    }

    /// Choisit où poser les pattes avant sous le tronc qui sera descendu vers `goal`. Faux si le
    /// corps n'en a pas besoin.
    fn spread(&mut self, plan: &BodyPlan, motion: &Motion, goal: Vec3) -> bool {
        let (grasp, bow) = self.solved(plan, motion, goal);
        if !self.straddles(plan, &grasp) {
            return false;
        }
        let [x, z] = motion.position;
        let back = about_up(-motion.heading);
        for &i in &plan.girdles[plan.girdles.len() - 1].legs {
            let leg = &plan.legs[i];
            if leg.metapod.is_none() {
                continue;
            }
            let foot = self.feet[i];
            let hip = grasp.bowed(bow, self.hip(plan, leg, &foot), 0);
            let whole = plan.bones[leg.upper].length + plan.bones[leg.lower].length;
            let out = vec3(SPREAD_OUT.sin() * leg.side, 0.0, SPREAD_OUT.cos());
            let reach = (SPREAD_FAR * whole) as f32;
            let spot = back * (hip - Vec3::new(x, 0.0, z)) + out * reach;
            // Depuis l'axe du corps, pas depuis le côté où il se repose.
            let socket = f64::from(plan.bones[leg.upper].head.x) + leg.widen * leg.side;
            let wide = socket as f32 + out.x * reach;
            self.feet[i].spread = Some(Vec2::new(wide, spot.z));
        }
        true
    }

    /// Tronc qui porte la bouche vers `target`. Si le corps est haut perché et ses pattes avant
    /// encore à leur place, il est résolu comme si elles étaient écartées.
    fn solved<'a>(
        &mut self,
        plan: &'a BodyPlan,
        motion: &Motion,
        target: Vec3,
    ) -> (Grasp<'a>, Bow) {
        let mut grasp = self.grasp(plan, motion, target);
        let mut bow = self.solve(plan, &mut grasp);
        if self.straddles(plan, &grasp) {
            let front = plan.girdles.len() - 1;
            let mut free = self.grasp(plan, motion, target);
            free.stances.retain(|s| plan.legs[s.leg].girdle < front);
            bow = self.solve(plan, &mut free);
            grasp = free;
        }
        (grasp, bow)
    }

    fn solve(&self, plan: &BodyPlan, grasp: &mut Grasp) -> Bow {
        let mut bow = Bow([0.0; 3]);
        if !grasp.free.is_empty() {
            bow = grasp.give(bow, [REACH_SPINE, 0.0, 0.0]);
        }
        if plan.shelled && !self.flying {
            bow = grasp.give(bow, [0.0, REACH_SQUAT_PITCH, 0.0]);
            bow = grasp.give(bow, [0.0, 0.0, REACH_DROP * plan.hip_height]);
        } else if !self.flying {
            bow = grasp.give(bow, [0.0, REACH_PITCH, 0.0]);
            let high = self.perched(plan, grasp, bow);
            bow = grasp.give(bow, [0.0, 0.0, high]);
        }
        bow
    }

    /// De combien le tronc peut descendre pour une bouche trop haut perchée ; 0 si un pas en avant
    /// y suffirait. Les métapodes ont alors le droit de se coucher.
    fn perched(&self, plan: &BodyPlan, grasp: &mut Grasp, bow: Bow) -> f64 {
        let reach = grasp.tip.as_ref().map_or(0.0, |tip| tip.size + tip.long);
        let high = f64::from(grasp.root(bow).y) - f64::from(grasp.goal.y) - 0.9 * reach;
        let mut high = clamp(high, 0.0, REACH_DROP * plan.hip_height);
        grasp.laid = smoothstep(0.0, 0.1 * plan.hip_height, high);
        if grasp.laid > 0.0 {
            for stance in &mut grasp.stances {
                let leg = &plan.legs[stance.leg];
                if self.feet[stance.leg].spread.is_some() {
                    continue;
                }
                let ball = ball(plan, leg, &self.feet[stance.leg]);
                let up = stance.ankle - ball;
                if let Some(low) = lying(plan, leg, up, self.turned[leg.trunk]) {
                    stance.low = ball + slerp(up, low, grasp.laid);
                }
            }
        }
        if self.straddles(plan, grasp) {
            // Entre des pattes écartées, il descend assez pour une bouche qui n'est pas à l'aplomb.
            high += SPREAD_DEEPER * reach * smoothstep(SPREAD_NEED, 1.0, grasp.laid);
        }
        high
    }

    fn grasp<'a>(&mut self, plan: &'a BodyPlan, motion: &Motion, goal: Vec3) -> Grasp<'a> {
        let rest = self.reach.rest;
        let rear = &plan.girdles[0];
        let heading = about_up(motion.heading);
        // Une bouche sur un os porté suit la tête, le cou ou le tronc d'où il part.
        let mut holder = self.reach.bone.unwrap_or(plan.head);
        while holder != plan.head && !plan.neck.contains(&holder) && !plan.trunk.contains(&holder) {
            holder = plan.bones[holder].parent.unwrap_or(plan.trunk[0]);
        }
        let trunk_rank = |i: usize| plan.trunk.iter().position(|&t| t == i);
        let last = plan.trunk.len() - 1;
        let (chest, tip, chain, root) = if let Some(rank) = trunk_rank(holder) {
            (
                rank,
                None,
                &plan.neck[..0],
                self.on_bone(plan, holder, rest),
            )
        } else {
            let before = plan.neck.iter().position(|&i| i == holder);
            let chain = &plan.neck[..before.unwrap_or(plan.neck.len())];
            let chest = plan.trunk[last];
            let from = if chain.is_empty() {
                plan.bones[holder].head
            } else {
                plan.bones[chest].tail
            };
            let tip = self.tip(plan, holder, chest, chain);
            (last, Some(tip), chain, self.on_bone(plan, chest, from))
        };
        let loaded = plan.legs.iter().filter_map(|leg| trunk_rank(leg.trunk));
        let loaded = loaded.max().unwrap_or(0);
        let free = plan.trunk.get(loaded + 1..=chest).unwrap_or(&[]);
        let mut joints: Vec<Vec3> = free.iter().map(|&i| self.pose[i].origin).collect();
        joints.push(root);
        let ahead = self.turned[plan.trunk[chest]].z_axis;
        let mut grasp = Grasp {
            goal,
            side: heading.x_axis,
            ahead: heading.z_axis,
            heading: motion.heading,
            tip,
            chain,
            pivot: self.on_bone(plan, rear.bone, rear.point),
            free,
            joints,
            chest_pitch: (-f64::from(ahead.y)).atan2(flat_length(ahead)),
            laid: 0.0,
            stances: Vec::with_capacity(plan.legs.len()),
            ends: Vec::with_capacity(plan.trunk.len()),
            floor_at: Vec3::ZERO,
            floor_up: Vec3::Y,
        };
        self.read_limits(plan, &mut grasp, loaded);
        grasp
    }

    /// La tête, ou l'os du cou qui porte la bouche.
    fn tip(&self, plan: &BodyPlan, i: usize, chest: usize, chain: &[usize]) -> Tip {
        let bone = &plan.bones[i];
        let long: f64 = chain.iter().map(|&k| plan.bones[k].length).sum();
        let arm = self.reach.rest - bone.head;
        let size = f64::from(Vec2::new(arm.y, arm.z).length()).max(0.001);
        let slope = (-f64::from(arm.y)).atan2(f64::from(arm.z));
        let face = opening(plan, i, arm).unwrap_or(slope);
        Tip {
            bone: i,
            arm,
            size,
            slope,
            face,
            long,
            short: long * if chain.len() > 1 { NECK_FOLD } else { 1.0 },
            port: self.turned[chest] * unit(bone.head - plan.bones[chest].tail),
        }
    }

    /// Ce que le tronc ne doit pas franchir. Ce qui dépasse déjà sans la prise ne s'aggrave pas.
    fn read_limits(&mut self, plan: &BodyPlan, grasp: &mut Grasp, loaded: usize) {
        for (i, leg) in plan.legs.iter().enumerate() {
            let foot = self.feet[i];
            if !foot.planted {
                continue;
            }
            let hip = self.hip(plan, leg, &foot);
            let ankle = ankle(plan, leg, &foot, hip, ball(plan, leg, &foot));
            let whole = plan.bones[leg.upper].length + plan.bones[leg.lower].length;
            let now = distance(hip, ankle);
            // Un genou levé au-dessus de l'épaule laisse la patte se plier davantage.
            let fold = if foot.spread.is_some() || plan.shelled {
                SPREAD_FOLD
            } else {
                REACH_FOLD
            };
            grasp.stances.push(Stance {
                leg: i,
                hip,
                ankle,
                low: ankle,
                span: [(whole * fold).min(now), (whole * 0.965).max(now)],
            });
        }
        (grasp.floor_at, grasp.floor_up) = self.front_floor(plan);
        grasp.floor_at.y = self.supports[self.supports.len() - 1].ground as f32;
        for (k, &i) in plan.trunk.iter().enumerate() {
            let bone = &plan.bones[i];
            let end = self.on_bone(plan, i, bone.tail);
            let girth = bone.radius_tail * 1.05 + REACH_CLEAR * plan.hip_height;
            let high = f64::from((end - grasp.floor_at).dot(grasp.floor_up));
            let free = k.saturating_sub(loaded).min(grasp.free.len());
            grasp.ends.push((end, free, girth.min(high)));
        }
    }

    /// Pose le tronc, puis le cou et la tête, à `weight` du chemin vers la prise.
    fn bow(&mut self, plan: &BodyPlan, grasp: &Grasp, bow: Bow, weight: f64) {
        let held = grasp.tip.as_ref().map(|tip| {
            let fit = grasp.fit(tip, bow);
            let aims = neck_aims(plan, grasp, tip, &fit, grasp.root(bow));
            (tip.bone, fit, aims)
        });
        let bow = Bow(bow.0.map(|x| x * weight));
        for (&i, &(_, free, _)) in plan.trunk.iter().zip(&grasp.ends) {
            let at = grasp.bowed(bow, self.pose[i].origin, free);
            let turned = about(grasp.side, bow.tilt(free)) * self.turned[i];
            self.place(plan, i, turned, at);
        }
        if let Some((tip, fit, aims)) = held {
            let carry = about(grasp.side, bow.tilt(grasp.free.len()));
            for (&i, aim) in grasp.chain.iter().zip(aims) {
                let before = carry * self.turned[i];
                let along = unit(before * plan.bones[i].direction);
                let now = unit(slerp(along, aim, weight));
                self.turned[i] = arc(along, now) * before;
                self.hang(plan, i);
            }
            let frame = about_up(grasp.heading + fit.yaw) * about_side(fit.pitch);
            self.turned[tip] = slerp_basis(self.turned[tip], frame, weight);
            self.roll_neck(plan, grasp.chain, self.turned[tip]);
        }
        // Le reste du cou et la tête, au-delà de la bouche, gardent leur assiette.
        for &i in &plan.neck[grasp.chain.len()..] {
            self.hang(plan, i);
        }
        self.hang(plan, plan.head);
    }

    /// Sens d'un organe porté quand il s'ouvre autour de la bouche : `arm` est l'os rigide et `base`
    /// tourne du repos au monde. Aucun : l'os n'est pas de ceux qui s'ouvrent, ou reste fermé.
    pub(super) fn flared(&self, i: usize, base: Mat3, arm: Vec3) -> Option<Vec3> {
        if self.flare <= 0.0 {
            return None;
        }
        let petal = self.crown.iter().find(|petal| petal.bone == i)?;
        let along = self.flare * (1.0 + CROWN_LAG) - CROWN_LAG * petal.rank;
        let turn = smoothstep(0.0, 1.0, along);
        Some(slerp(unit(arm), unit(base * petal.open), turn))
    }

    /// `way`, sens d'un os porté parti de `from`, relevé s'il entrait dans le sol des pieds avant.
    pub(super) fn off_the_floor(&self, plan: &BodyPlan, i: usize, from: Vec3, way: Vec3) -> Vec3 {
        let bone = &plan.bones[i];
        let (mut under, up) = self.front_floor(plan);
        under.y = self.supports[self.supports.len() - 1].ground as f32;
        let clear = bone.radius_tail + CROWN_CLEAR * plan.hip_height;
        // Une cible plus haute que ce sol dit qu'il monte devant les pieds.
        let hill = self.reach.target.map_or(0.0, |to| {
            f64::from((to - under).dot(up)) - CROWN_CLEAR * plan.hip_height
        });
        let hill = clamp(hill, 0.0, CROWN_HILL * plan.hip_height);
        let high = f64::from((from - under).dot(up)) - hill;
        let least = clamp((clear - high) / bone.length, -1.0, 0.95);
        let rise = f64::from(way.dot(up));
        if rise >= least {
            return way;
        }
        let level = unit(way - up * rise as f32);
        let raised = level * (1.0 - least * least).sqrt() as f32 + up * least as f32;
        slerp(way, raised, (self.flare * 6.0).min(1.0))
    }

    /// Milieu des pieds avant, et normale de leur sol.
    fn front_floor(&self, plan: &BodyPlan) -> (Vec3, Vec3) {
        let front = &plan.girdles[plan.girdles.len() - 1];
        let (mut at, mut up) = (Vec3::ZERO, Vec3::ZERO);
        for &k in &front.legs {
            up += self.feet[k].normal;
            at += self.feet[k].spot / front.legs.len() as f32;
        }
        (at, unit(up))
    }

    /// Raccroche un os de l'axe à celui qui le porte, sans changer son assiette.
    fn hang(&mut self, plan: &BodyPlan, i: usize) {
        let bone = &plan.bones[i];
        if let Some(parent) = bone.parent {
            let at = self.on_bone(plan, parent, bone.head);
            self.place(plan, i, self.turned[i], at);
        }
    }
}

/// Vers où s'ouvre une bouche à `arm` de la base de l'os `i`, en radians sous l'horizontale : au bout du museau, vers
/// l'avant ; dessous, vers le bas. Sous un crâne, le museau finit où finit sa chair, bout rond compris (spec 047,
/// règle 13), même quand elle ne dépasse pas l'os : sinon deux becs du même type s'ouvriraient l'un vers l'avant, l'autre
/// vers le bas. Sans crâne, il finit avec l'os. `None` : la bouche est sur l'os, c'est la pente qui le dit.
///
/// La lèvre d'un crâne est toujours sous l'axe du museau, mais parfois d'un centième de la tête seulement (tamanoir 0,012,
/// émeu 0,016, lévrier 0,019 quand leur nez remonte le plus) : elle s'ouvre quand même vers le bas. Aucune ne passe
/// au-dessus, donc aucune bouche ne s'ouvre vers le haut (`every_lip_hangs_below_the_muzzle`).
pub(super) fn opening(plan: &BodyPlan, i: usize, arm: Vec3) -> Option<f64> {
    let bone = &plan.bones[i];
    let axis = bone.tail - bone.head;
    let share = |p: Vec3| f64::from(p.dot(axis)) / f64::from(axis.length_squared());
    let (most, least) = if i == plan.head && plan.skull {
        let far = share(plan.muzzle - bone.head).max(1.0);
        (far + bone.radius_tail / bone.length, 0.002)
    } else {
        (1.0, 0.02)
    };
    let out = arm - axis * clamp(share(arm), 0.0, most) as f32;
    let size = f64::from(Vec2::new(arm.y, arm.z).length()).max(0.001);
    (length(out) > least * size).then(|| (-f64::from(out.y)).atan2(f64::from(out.z).max(0.0)))
}

/// Les organes portés par la tête (ou l'os de la bouche) qui passent devant la bouche, et comment
/// chacun s'ouvre : relevé, rabattu vers l'arrière, en couronne.
fn crown(plan: &BodyPlan, mouth: Option<usize>) -> Vec<Petal> {
    let head = &plan.bones[mouth.unwrap_or(plan.head)];
    let axis = unit(head.tail - head.head);
    let above = unit(Vec3::Y - axis * axis.y);
    let side = above.cross(axis);
    let hides = |&&i: &&usize| {
        let bone = &plan.bones[i];
        let held = bone.parent == Some(plan.head) || bone.parent == mouth;
        held && bone.petal
            && plan.mast != Some(i)
            && angle_between(bone.direction, axis) < CROWN_HIDES
    };
    let petals = plan.carried.iter().filter(hides).map(|&i| {
        let way = plan.bones[i].direction;
        let round = f64::from(way.dot(side)).atan2(f64::from(way.dot(above)));
        let turn = round * CROWN_ROUND;
        let out = above * turn.cos() as f32 + side * turn.sin() as f32;
        Petal {
            bone: i,
            open: axis * CROWN_BACK.cos() as f32 + out * CROWN_BACK.sin() as f32,
            rank: round.abs() / std::f64::consts::PI,
        }
    });
    petals.collect()
}

/// Sens de chaque os du cou, du garrot `root` à la nuque : un arc régulier, bombé vers le haut,
/// d'autant plus courbe que la nuque est proche.
fn neck_aims(plan: &BodyPlan, grasp: &Grasp, tip: &Tip, fit: &Fit, root: Vec3) -> Vec<Vec3> {
    if grasp.chain.is_empty() {
        return Vec::new();
    }
    let way = fit.nape - root;
    let (aim, span) = (unit(way), length(way));
    let side = about_up(grasp.heading + fit.yaw).x_axis;
    let side = unit(side - aim * side.dot(aim));
    let mut angles = vec![0.0; grasp.chain.len()];
    let (mut flat, mut tight) = (0.0, 4.0);
    let mut chord = Vec2::ZERO;
    for _ in 0..18 {
        let curl = (flat + tight) * 0.5;
        chord = Vec2::ZERO;
        let mut along = 0.0;
        for (angle, &i) in angles.iter_mut().zip(grasp.chain) {
            let long = plan.bones[i].length;
            *angle = curl * ((along + long * 0.5) / tip.long - 0.5);
            chord += Vec2::new(angle.cos() as f32, angle.sin() as f32) * long as f32;
            along += long;
        }
        if f64::from(chord.length()) > span {
            flat = curl;
        } else {
            tight = curl;
        }
    }
    let lean = f64::from(chord.y.atan2(chord.x));
    let aims = angles.iter().map(|angle| about(side, angle - lean) * aim);
    aims.collect()
}
