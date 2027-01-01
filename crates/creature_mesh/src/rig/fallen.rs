//! Le corps d'une bête morte (spec 034) : sa pose couchée, calculée seule à partir du plan, de la
//! place, du cap, du côté, de la graine et du sol. Elle ne lit jamais la pose vivante : une carcasse
//! retrouvée plus tard est couchée de la même façon (règle 9).
//!
//! Pas de moteur physique ni d'itération à plusieurs corps : de la racine au bout, chaque os tombe
//! autour de son articulation jusqu'au sol, à un os déjà posé ou à sa butée. Longueurs et butées sont
//! exactes par construction. Ce qui est lu du réel : `docs/references/animal-mort.md`.

use super::flesh::Capsule;
use super::math::*;
use super::{BodyPlan, Frame, Ground, Leg};
use creature_core::SplitMix64;
use fast_surface_nets::glam::{Mat3, Vec3};
use std::collections::HashMap;
use std::f64::consts::PI;

/// Rayon vers le sol : d'autant au-dessus et au-dessous du corps, comme ceux des pieds.
const CAST_REACH: f32 = 100.0;
/// Ce que la chair s'écrase au sol, en part du rayon de l'os, et au plus en mètres.
const GIVE: f32 = 0.05;
const MOST_GIVE: f32 = 0.012;
/// Part d'un os, depuis son départ, qui ne bouge guère quand il tourne : l'os d'avant en répond.
const JOINT: f32 = 0.3;
/// Pas de la chute d'un os autour de son articulation, en radians, et défaut toléré, en mètres.
const STEP: f64 = 0.07;
const EASE: f32 = 0.000_5;

/// Plage de chaque articulation depuis son repos, en radians : ce que le corps vivant emploie
/// [estimé], plus 15° (règle 5). Hanche d'un corps couché sur le flanc, puis sur le ventre ou replié.
const SLACK: f64 = 0.262;
const HIP: f64 = 0.80 + SLACK;
const WIDE_HIP: f64 = 1.40 + SLACK;
const CURLED_HIP: f64 = 2.15 + SLACK;
const KNEE: f64 = 1.25 + SLACK;
const CURLED_KNEE: f64 = 1.75 + SLACK;
const PAW: f64 = 1.05 + SLACK;
/// Un tibia de corps étalé est presque vertical debout : à terre, il lui faut plus d'un angle droit.
const SPREAD_KNEE: f64 = 1.65 + SLACK;
/// Part de l'arc du dos que perd une échine morte.
const SAG: f64 = 0.85;
const NECK: f64 = 0.60 + SLACK;
const HEAD: f64 = 1.00 + SLACK;
const TAIL: f64 = 0.50 + SLACK;
const SPINE: f64 = 0.20 + SLACK;

/// Bascules d'un corps ramassé ([`squat`]), au-delà du quart de tour, et la part de ses pattes à partir de
/// laquelle il l'est. À 0,74 et au-dessous, le pied du dessus atteint encore le sol sur le flanc.
const SQUAT_ROLLS: [f64; 3] = [2.35, 2.15, 2.00];
const SQUAT: f64 = 0.75;
/// Ce que ses cuisses s'ouvrent, essayé dans cet ordre, l'avant vers l'avant, l'arrière vers l'arrière.
const SQUAT_SWINGS: [f64; 5] = [0.30, 0.60, 0.90, 0.0, -0.30];
/// Deux poses plus proches que cela se valent, en part du corps ou de la patte : la première essayée reste, et un
/// arrondi loin de l'origine ne choisit pas l'autre.
const NEAR: f32 = 0.02;
/// Une patte qui ne s'appuie sur rien passe après toutes celles qui s'appuient, en mètres.
const LOST: f32 = 1_000.0;
/// Sous cette note, chaque patte s'appuie et rien n'entre dans le sol.
const SOUND: f32 = 0.25;

/// Où gît le corps : milieu du tronc, au sol. `side` : flanc posé au sol, −1 le gauche, 1 le droit.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Rest {
    pub at: Vec3,
    pub heading: f64,
    pub side: f64,
    pub seed: u64,
}

/// Comment un corps se pose une fois mort.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Bed {
    /// Des pattes sous le tronc : sur le flanc.
    Flank,
    /// Large et bas, ou les pattes écartées : affaissé sur le ventre, pattes étalées.
    Belly,
    /// Arthropode : versé sur le côté, les pattes refermées sous lui.
    Curled,
}

impl Bed {
    pub fn of(plan: &BodyPlan) -> Self {
        let [splay, bulk] = Self::measures(plan);
        if plan.shelled {
            Self::Curled
        } else if splay > 0.62 || bulk > 0.80 {
            Self::Belly
        } else {
            Self::Flank
        }
    }

    /// Écart des pieds et rayon du tronc, en part de la hauteur des hanches.
    pub fn measures(plan: &BodyPlan) -> [f64; 2] {
        let high = plan.hip_height.max(0.001);
        let wide = |leg: &Leg| f64::from(leg.contact.x.abs());
        let splay = plan.legs.iter().map(wide).sum::<f64>() / plan.legs.len() as f64;
        let thick = |i: &usize| plan.bones[*i].radius_head.max(plan.bones[*i].radius_tail);
        let bulk = plan.trunk.iter().map(thick).fold(0.0, f64::max);
        [splay / high, bulk / high]
    }
}

/// Ce qui touche le sol, os par os : des points de la peau au repos, ou à défaut la capsule de l'os. Un
/// tronc est plus haut que large : posé sur sa seule capsule, il flotterait.
#[derive(Clone, Debug, Default)]
pub struct Touch(Vec<Vec<Vec3>>);

impl Touch {
    /// Points gardés par os.
    const POINTS: usize = 48;

    /// `skin` : sommets de la peau au repos, dans le repère du plan, et l'os que chacun suit le plus.
    pub fn of(plan: &BodyPlan, skin: impl Iterator<Item = (Vec3, usize)>) -> Self {
        let ways: Vec<Vec3> = (0..Self::POINTS).map(spread_way).collect();
        let none = (f32::NEG_INFINITY, Vec3::ZERO);
        let mut most = vec![vec![none; Self::POINTS]; plan.bones.len()];
        for (point, bone) in skin {
            let Some(kept) = most.get_mut(bone) else {
                continue;
            };
            let off = point - plan.bones[bone].head;
            for (way, best) in ways.iter().zip(kept) {
                let far = off.dot(*way);
                if far > best.0 {
                    *best = (far, off);
                }
            }
        }
        let kept = most.into_iter().map(|all| {
            let mut points: Vec<Vec3> = Vec::new();
            for (far, off) in all {
                if far > f32::NEG_INFINITY && !points.contains(&off) {
                    points.push(off);
                }
            }
            points
        });
        Self(kept.collect())
    }
}

/// Directions réparties sur la sphère, toujours les mêmes.
fn spread_way(k: usize) -> Vec3 {
    let y = 1.0 - 2.0 * (k as f64 + 0.5) / Touch::POINTS as f64;
    let (turn, wide) = (2.399_963 * k as f64, (1.0 - y * y).sqrt());
    vec3(wide * turn.cos(), y, wide * turn.sin())
}

/// Une aile posée : ce que l'étoffe lit d'un [`super::Fold`]. Rang de [`BodyPlan::wings`].
#[derive(Clone, Debug, Default)]
pub struct LaidWing {
    pub spar: Vec<Vec3>,
    pub inner: Vec<Vec3>,
    pub outer: Vec<Vec3>,
    pub frame: Mat3,
}

/// La pose couchée, dans le monde.
#[derive(Clone, Debug)]
pub struct Lying {
    pub bed: Bed,
    pub pose: Vec<Frame>,
    /// Rotation de chaque os depuis son repos.
    pub turned: Vec<Mat3>,
    pub wings: Vec<LaidWing>,
    /// Membres dont le bout ne s'appuie sur rien.
    pub loose: usize,
    /// Plus grand défaut restant, en mètres : os dans le sol ou dans un autre os.
    pub fault: f32,
}

/// Couche le corps. `capsules` : une par os, celles de [`super::Flesh`] ; `touch` : sa peau, vide si
/// on ne la connaît pas.
pub fn lay(
    plan: &BodyPlan,
    capsules: &[Capsule],
    touch: &Touch,
    rest: &Rest,
    ground: &mut Ground,
) -> Lying {
    let mut floor = Floor::new(rest.at, span(plan), ground);
    lay_on(plan, capsules, touch, rest, &mut floor)
}

/// [`lay`] sur un sol déjà en partie sondé.
pub(super) fn lay_on(
    plan: &BodyPlan,
    capsules: &[Capsule],
    touch: &Touch,
    rest: &Rest,
    floor: &mut Floor,
) -> Lying {
    let bed = Bed::of(plan);
    let size = span(plan);
    let mut layer = Layer::new(plan, capsules, touch, floor);
    // Du plus couché au moins couché : on garde la première bascule où chaque patte s'appuie.
    let rolls: &[f64] = match bed {
        Bed::Flank => &[1.52, 1.38, 1.24, 1.12],
        Bed::Belly => &[0.05],
        Bed::Curled => &[1.70, 2.00, 1.45],
    };
    let score = |l: &Lying| l.loose as f32 + l.fault / (0.01 * size);
    let mut best: Option<Lying> = None;
    if bed == Bed::Flank && squat(plan) {
        // À un quart de tour il tiendrait sur sa tranche, au plus haut : il verse plus loin, et s'arrête là où
        // il pèse le plus bas. Sans pose sûre de ce côté, celles des autres corps.
        let mut tipped = Vec::new();
        for slack in [Slack::Chest, Slack::Spine] {
            layer.slack = slack;
            tipped.extend(SQUAT_ROLLS.map(|roll| layer.lie(bed, roll, rest)));
        }
        layer.slack = Slack::Held;
        let sound = tipped.into_iter().filter(|l| score(l) < SOUND);
        let mut least = f32::INFINITY;
        for made in sound {
            let high = layer.aloft(&made, rest.side);
            if high < least - NEAR * size {
                (best, least) = (Some(made), high);
            }
        }
    }
    for roll in rolls {
        if best.as_ref().is_some_and(|b| score(b) < SOUND) {
            break;
        }
        let made = layer.lie(bed, *roll, rest);
        if best.as_ref().is_none_or(|b| score(&made) < score(b) - 0.1) {
            best = Some(made);
        }
    }
    let mut made = best.unwrap_or_else(|| layer.lie(bed, 0.0, rest));
    for frame in &mut made.pose {
        frame.origin += rest.at;
    }
    for place in made.wings.iter_mut().flat_map(|w| &mut w.spar) {
        *place += rest.at;
    }
    made
}

/// Un corps ramassé : couché à un quart de tour, ses pattes du dessus, trop courtes pour contourner le tronc,
/// pendraient contre le ventre comme si elles portaient encore. Une aile, elle, suppose ce quart de tour.
fn squat(plan: &BodyPlan) -> bool {
    let short = |leg: &Leg| {
        let trunk = &plan.bones[leg.trunk];
        let around = trunk.radius_head.max(trunk.radius_tail)
            + f64::from(plan.bones[leg.upper].head.x.abs());
        let free = leg.bones.iter().skip_while(|i| **i != leg.upper);
        around > SQUAT * free.map(|i| plan.bones[*i].length).sum::<f64>()
    };
    plan.wings.is_empty() && plan.legs.iter().any(short)
}

/// Plus grande dimension du corps, en mètres.
pub(super) fn span(plan: &BodyPlan) -> f32 {
    let far = |v: Vec3| v.distance(plan.center);
    let bones = plan.bones.iter().map(|b| far(b.tail).max(far(b.head)));
    2.0 * bones.fold(0.05, f32::max)
}

/// Hauteur du sol autour du corps, dans son repère : une grille de rayons lancés à la demande.
pub(super) struct Floor<'g, 'h> {
    ground: &'g mut Ground<'h>,
    at: Vec3,
    cell: f32,
    pub(super) known: HashMap<(i32, i32), f32>,
}

impl<'g, 'h> Floor<'g, 'h> {
    pub(super) fn new(at: Vec3, size: f32, ground: &'g mut Ground<'h>) -> Self {
        Self {
            ground,
            at,
            // Un nombre entier de 1 024es de mètre : loin de l'origine, les rayons tombent alors au même endroit du
            // corps qu'à l'origine. Un dixième de millimètre de travers, et un corps en équilibre se posait autrement.
            cell: ((size / 24.0).clamp(0.02, 0.25) * 1024.0).round() / 1024.0,
            known: HashMap::new(),
        }
    }

    fn knot(&mut self, x: i32, z: i32) -> f32 {
        let Self {
            ground,
            at,
            cell,
            known,
        } = self;
        *known.entry((x, z)).or_insert_with(|| {
            let over = *at + Vec3::new(x as f32 * *cell, CAST_REACH, z as f32 * *cell);
            let hit = ground(over, over - Vec3::Y * 2.0 * CAST_REACH);
            hit.map_or(0.0, |(point, _)| point.y - at.y)
        })
    }

    fn height(&mut self, p: Vec3) -> f32 {
        let (x, z) = (p.x / self.cell, p.z / self.cell);
        let (i, k) = (x.floor(), z.floor());
        let (u, v) = (x - i, z - k);
        let (i, k) = (i as i32, k as i32);
        let near = self.knot(i, k) * (1.0 - u) + self.knot(i + 1, k) * u;
        let far = self.knot(i, k + 1) * (1.0 - u) + self.knot(i + 1, k + 1) * u;
        near * (1.0 - v) + far * v
    }

    /// Normale du sol sous un corps de cette demi-longueur.
    fn normal(&mut self, reach: f32) -> Vec3 {
        let mut slope = |way: Vec3| self.height(way * reach) - self.height(way * -reach);
        let (x, z) = (slope(Vec3::X), slope(Vec3::Z));
        unit(Vec3::new(-x, 2.0 * reach, -z))
    }
}

/// Un point du corps qui peut toucher le sol, porté d'un bloc par un os : son écart au départ de cet
/// os, au repos, et le rayon de chair autour.
#[derive(Clone, Copy, Debug)]
pub(super) struct Feeler {
    off: Vec3,
    radius: f32,
    /// Ce que la chair s'écrase là, en mètres.
    give: f32,
    /// Au départ de l'os : l'os d'avant en a déjà répondu.
    root: bool,
    /// Pris à l'os suivant : juste tant que celui-ci n'est pas posé.
    lent: bool,
}

/// L'os qui porte chacun d'un bloc, et les points par lesquels chaque os articulé touche le sol.
pub(super) fn felt(
    plan: &BodyPlan,
    capsules: &[Capsule],
    touch: &Touch,
) -> (Vec<usize>, Vec<Vec<Feeler>>) {
    let count = plan.bones.len();
    let mut carried = vec![false; count];
    for i in plan.carried.iter().chain(&plan.wing_carried) {
        carried[*i] = true;
    }
    let mut master: Vec<usize> = Vec::with_capacity(count);
    for (i, bone) in plan.bones.iter().enumerate() {
        // Un mât d'yeux tourne sur le vif : mort, il pend, comme un cou.
        let rigid = plan.mast != Some(i) && (carried[i] || bone.fused);
        master.push(match bone.parent {
            Some(parent) if rigid => master[parent],
            _ => i,
        });
    }
    let mut feelers = vec![Vec::new(); count];
    for (i, bone) in plan.bones.iter().enumerate() {
        let (own, flesh) = (master[i], capsules[i]);
        let axis = bone.tail - bone.head;
        let give = |radius: f32| (radius * GIVE).min(MOST_GIVE);
        let skin = touch.0.get(i).map_or(&[][..], Vec::as_slice);
        // Au repos, depuis le départ de cet os : place, rayon, écrasement, part de la longueur.
        let mut points: Vec<(Vec3, f32, f32, f32)> = Vec::new();
        if skin.len() < 6 {
            for t in [0.0, 0.25, 0.5, 0.75, 1.0] {
                let radius = flesh.thick + flesh.taper * t;
                points.push((axis * t, radius, give(radius), t));
            }
        } else {
            let soft = give(bone.radius_head.min(bone.radius_tail) as f32);
            let part = |p: &Vec3| p.dot(axis) / axis.length_squared().max(1e-6);
            points.extend(skin.iter().map(|p| (*p, 0.0, soft, part(p))));
        }
        // L'articulation suivante : elle doit tenir au-dessus du sol avant que son os y tombe.
        let before = bone.parent.filter(|_| own == i).map(|p| master[p]);
        for (off, radius, give, t) in points {
            let feeler = |from: usize, root: bool, lent: bool| Feeler {
                off: bone.head + off - plan.bones[from].head,
                radius,
                give,
                root,
                lent,
            };
            let near = own == i && t < JOINT;
            feelers[own].push(feeler(own, near, false));
            if let Some(before) = before.filter(|_| near) {
                feelers[before].push(feeler(before, false, true));
            }
        }
    }
    (master, feelers)
}

/// De combien un os, ou ce qu'il porte, entre dans le sol ; `from` dans le repère du sol.
pub(super) fn in_floor(own: &[Feeler], from: Vec3, turned: Mat3, floor: &mut Floor) -> f32 {
    let up = floor.normal(0.3).y;
    let points = own.iter().filter(|f| !f.lent);
    let deep = points.map(|f| {
        let at = from + turned * f.off;
        f.radius - f.give - (at.y - floor.height(at)) * up
    });
    deep.fold(f32::NEG_INFINITY, f32::max)
}

/// Ce que l'échine d'un corps couché sur le flanc relâche.
#[derive(Clone, Copy, PartialEq)]
enum Slack {
    /// Rien : elle bascule d'un bloc.
    Held,
    /// L'arc du dos. Gardé, un dos rond porterait le corps en son milieu, comme une coque : l'épaule en l'air,
    /// la patte du dessous pendrait sans toucher le sol.
    Spine,
    /// L'arc, et le poitrail qui s'amincit vers le cou tombe jusqu'au sol.
    Chest,
}

struct Layer<'p, 'f, 'g, 'h> {
    slack: Slack,
    plan: &'p BodyPlan,
    capsules: &'p [Capsule],
    floor: &'f mut Floor<'g, 'h>,
    up: Vec3,
    /// L'os articulé qui porte chacun d'un bloc : lui-même, ou celui d'avant les os soudés et portés.
    master: Vec<usize>,
    feelers: Vec<Vec<Feeler>>,
    pose: Vec<Frame>,
    turned: Vec<Mat3>,
    /// Os articulés déjà posés, qui arrêtent les suivants.
    laid: Vec<usize>,
}

impl<'p, 'f, 'g, 'h> Layer<'p, 'f, 'g, 'h> {
    fn new(
        plan: &'p BodyPlan,
        capsules: &'p [Capsule],
        touch: &Touch,
        floor: &'f mut Floor<'g, 'h>,
    ) -> Self {
        let count = plan.bones.len();
        let (master, feelers) = felt(plan, capsules, touch);
        Self {
            slack: Slack::Held,
            plan,
            capsules,
            floor,
            up: Vec3::Y,
            master,
            feelers,
            pose: vec![Frame::IDENTITY; count],
            turned: vec![Mat3::IDENTITY; count],
            laid: Vec::with_capacity(count),
        }
    }

    fn lie(&mut self, bed: Bed, roll: f64, rest: &Rest) -> Lying {
        let plan = self.plan;
        self.laid.clear();
        let mut chance = SplitMix64::new(rest.seed ^ 0x0DEA_D0DE);
        // Entre −1 et 1.
        let mut luck = || f64::from(chance.range(-1_000, 1_000)) / 1_000.0;
        self.up = self.floor.normal(0.3 * span(plan));
        // Le cap reste ; le corps est couché sur la pente.
        let ahead = about_up(rest.heading) * Vec3::Z;
        let ahead = unit(ahead - self.up * ahead.dot(self.up));
        let flat = Mat3::from_cols(self.up.cross(ahead), self.up, ahead);
        // Le flanc droit au sol : la gauche (+X) monte.
        let side = if rest.side < 0.0 { -1.0 } else { 1.0 };
        let tilt = match bed {
            Bed::Belly => about_ahead(roll * luck().signum()),
            _ => about_ahead(roll * side),
        };
        self.lay_trunk(flat * tilt, bed, luck());
        self.lay_tail(bed, side, luck());
        self.lay_neck(bed, side, [luck(), luck()]);
        if let Some(mast) = plan.mast {
            self.drop_bone(mast, self.parent_turn(mast), NECK, &[]);
        }
        // Celles du dessous d'abord : les autres retombent dessus.
        let mut legs: Vec<usize> = (0..plan.legs.len()).collect();
        legs.sort_by_key(|k| i32::from(plan.legs[*k].side * side > 0.0));
        let lucks: Vec<f64> = plan.legs.iter().map(|_| luck()).collect();
        let drag = ((luck() + 1.0) * 0.5 * plan.legs.len() as f64) as usize;
        for &k in &legs {
            match bed {
                Bed::Flank => self.lay_flank_leg(k, side, lucks[k]),
                Bed::Belly => self.lay_spread_leg(k, lucks[k], k == drag),
                Bed::Curled => self.curl_leg(k),
            }
        }
        let mut arms: Vec<usize> = (0..plan.arms.len()).collect();
        let arm_side = |k: usize| plan.bones[plan.arms[k][0]].side;
        arms.sort_by_key(|k| i32::from(arm_side(*k) * side > 0.0));
        for k in arms {
            self.lay_arm(k, bed, luck());
        }
        let wings = (0..plan.wings.len())
            .map(|k| self.lay_wing(k, bed, side))
            .collect();
        for &i in plan.carried.iter().chain(&plan.wing_carried) {
            if self.master[i] != i {
                self.follow(i);
            }
        }
        let limbs = plan.legs.iter().map(|leg| &leg.bones).chain(&plan.arms);
        let loose = limbs.filter(|chain| !self.leans(chain)).count();
        let bones: Vec<usize> = self.laid.clone();
        let deepest = bones.iter().map(|i| self.in_floor(*i, true));
        let fault = deepest.fold(0.0, f32::max);
        Lying {
            bed,
            pose: self.pose.clone(),
            turned: self.turned.clone(),
            wings,
            loose,
            fault,
        }
    }

    // --- Poser un os ---

    /// Où commence cet os, porté par son parent déjà posé.
    fn joint(&self, i: usize) -> Vec3 {
        let bones = &self.plan.bones;
        bones[i].parent.map_or(Vec3::ZERO, |p| {
            self.pose[p].origin + self.turned[p] * (bones[i].head - bones[p].head)
        })
    }

    fn put(&mut self, i: usize, turned: Mat3) {
        self.turned[i] = turned;
        self.pose[i] = Frame {
            origin: self.joint(i),
            basis: turned * self.plan.bones[i].rest.basis,
        };
    }

    /// Un os soudé ou porté suit son parent d'un bloc.
    fn follow(&mut self, i: usize) {
        let turned = self.parent_turn(i);
        self.put(i, turned);
    }

    fn parent_turn(&self, i: usize) -> Mat3 {
        let parent = self.plan.bones[i].parent;
        parent.map_or(Mat3::IDENTITY, |p| self.turned[p])
    }

    /// De combien l'os, ou ce qu'il porte, entre dans le sol ; négatif au-dessus. `whole` : l'os posé, de
    /// son départ à son bout ; sinon ce que son angle peut changer, et le départ de l'os suivant.
    fn in_floor(&mut self, i: usize, whole: bool) -> f32 {
        let (from, turned) = (self.pose[i].origin, self.turned[i]);
        let mut deep = f32::NEG_INFINITY;
        for k in 0..self.feelers[i].len() {
            let feeler = self.feelers[i][k];
            let skipped = if whole { feeler.lent } else { feeler.root };
            if !skipped {
                deep = deep.max(self.sunk(from + turned * feeler.off, feeler));
            }
        }
        deep
    }

    fn sunk(&mut self, at: Vec3, feeler: Feeler) -> f32 {
        feeler.radius - feeler.give - (at.y - self.floor.height(at)) * self.up.y
    }

    /// De combien l'os entre dans un os de `among`, au-delà de ce qu'ils se recouvrent au repos.
    fn in_bodies(&self, i: usize, among: &[usize]) -> f32 {
        let bone = &self.plan.bones[i];
        let along = self.turned[i] * (bone.tail - bone.head);
        let mut deep = f32::NEG_INFINITY;
        for t in [0.35, 0.7, 1.0] {
            let now = self.pose[i].origin + along * t;
            let before = bone.head + (bone.tail - bone.head) * t;
            let radius = self.bone_radius(i, t);
            for &other in among {
                let there = &self.plan.bones[other];
                let axis = there.tail - there.head;
                let held = self.turned[other] * axis;
                let gap = self.gap(other, now, self.pose[other].origin, held);
                if gap < radius {
                    let rest = self.gap(other, before, there.head, axis).min(radius);
                    deep = deep.max(rest - gap);
                }
            }
        }
        deep
    }

    /// Distance d'un point à la chair d'un os placé là.
    fn gap(&self, other: usize, point: Vec3, from: Vec3, axis: Vec3) -> f32 {
        let off = point - from;
        let t = (off.dot(axis) / axis.length_squared().max(1e-6)).clamp(0.0, 1.0);
        off.distance(axis * t) - self.bone_radius(other, t)
    }

    /// D'os à os, la chair de la recette : celle de la peau compte deux fois les plis de l'aine.
    fn bone_radius(&self, i: usize, t: f32) -> f32 {
        let bone = &self.plan.bones[i];
        lerp(bone.radius_head, bone.radius_tail, f64::from(t)) as f32
    }

    fn fault(&mut self, i: usize, among: &[usize]) -> f32 {
        self.in_floor(i, false).max(self.in_bodies(i, among))
    }

    /// L'os part de `wanted`, puis tombe autour de son articulation jusqu'à ce que quelque chose
    /// l'arrête ; s'il commence dans le sol, il se relève juste assez. `most` : sa butée.
    fn drop_bone(&mut self, i: usize, wanted: Mat3, most: f64, among: &[usize]) {
        let parent = self.parent_turn(i);
        let wanted = within(parent, wanted, most);
        let way = unit(wanted * self.plan.bones[i].direction);
        let mut axis = way.cross(-self.up);
        if axis.length_squared() < 0.002 {
            axis = wanted.x_axis;
        }
        let axis = unit(axis);
        let steep = angle_between(way, -self.up);
        let turn = |angle: f64| about(axis, angle) * wanted;
        let free = |angle: f64| opening(parent, turn(angle)) <= most + 1e-4;
        let test = |layer: &mut Self, angle: f64| {
            layer.put(i, turn(angle));
            layer.fault(i, among)
        };
        let start = test(self, 0.0);
        // Angle sans défaut, angle fautif juste après.
        let mut held = 0.0;
        let mut bad = None;
        if start <= EASE {
            while held < steep {
                let next = (held + STEP).min(steep);
                if !free(next) {
                    break;
                }
                if test(self, next) > EASE {
                    bad = Some(next);
                    break;
                }
                held = next;
            }
        } else {
            // Se relever coûte : un os ne se dresse pas pour gagner quelques millimètres. Et sans issue
            // propre, mieux vaut deux chairs serrées qu'un os dans le sol.
            let stiff = 0.15 * self.plan.bones[i].length;
            let weigh = |layer: &mut Self, angle: f64| {
                let flesh = layer.in_bodies(i, among).max(0.0);
                let ground = layer.in_floor(i, false).max(0.0);
                f64::from(0.3 * flesh + 2.0 * ground) - stiff * angle
            };
            let (mut best, mut least) = (0.0, weigh(self, 0.0));
            let mut angle = 0.0;
            while angle > -2.4 && free(angle - STEP) {
                angle -= STEP;
                let fault = test(self, angle);
                let cost = weigh(self, angle);
                if cost < least {
                    (best, least) = (angle, cost);
                    bad = (fault <= EASE).then_some(angle + STEP);
                }
                if fault <= EASE {
                    break;
                }
            }
            held = best;
        }
        if let Some(mut bad) = bad {
            for _ in 0..6 {
                let half = 0.5 * (held + bad);
                if test(self, half) <= EASE {
                    held = half;
                } else {
                    bad = half;
                }
            }
        }
        self.put(i, turn(held));
        self.laid.push(i);
    }

    /// Tout ce qui est posé, sauf l'os qui porte celui-ci.
    fn others(&self, i: usize) -> Vec<usize> {
        let parent = self.plan.bones[i].parent.map(|p| self.master[p]);
        let laid = self.laid.iter().copied();
        laid.filter(|other| Some(*other) != parent).collect()
    }

    /// L'os dans le repère de son parent, tourné d'une part `t` vers le prolongement de celui-ci.
    fn straightened(&self, i: usize, t: f64) -> Mat3 {
        let bones = &self.plan.bones;
        let Some(parent) = bones[i].parent else {
            return self.turned[i];
        };
        let to = slerp(bones[i].direction, bones[parent].direction, t);
        self.turned[parent] * arc(bones[i].direction, to)
    }

    // --- Tronc, cou, queue ---

    fn lay_trunk(&mut self, base: Mat3, bed: Bed, luck: f64) {
        let plan = self.plan;
        let count = plan.trunk.len();
        let long = count > 6;
        // Une échine de plus de trois os s'affaisse à plat : l'arc du dos tenait aux muscles. Plus courte,
        // elle n'y gagne rien, et les pattes d'un petit corps fouetteraient pendant la chute.
        let along = plan.trunk.iter().map(|i| &plan.bones[*i]);
        let along = unit(along.map(|b| b.tail - b.head).sum::<Vec3>());
        for (k, &i) in plan.trunk.iter().enumerate() {
            let rank = k as f64 / (count - 1).max(1) as f64;
            let mut turned = base;
            if long || bed == Bed::Belly {
                // Une échine longue ne reste pas droite : elle ondule au sol.
                let wave = 0.30 * luck.signum() * (PI * (1.6 * rank + 0.2 * luck)).sin();
                turned = about(self.up, wave) * turned;
            }
            if (bed == Bed::Belly || self.slack != Slack::Held) && count > 3 {
                let way = plan.bones[i].direction;
                turned *= arc(way, slerp(way, along, SAG));
            }
            if long && bed == Bed::Curled {
                // Vrillée : un bout presque sur le ventre, l'autre sur le dos.
                turned *= about_ahead(1.1 * (rank - 0.5) * luck.signum());
            }
            if self.master[i] != i {
                turned = self.parent_turn(i);
            } else if k > 0 {
                turned = within(self.parent_turn(i), turned, SPINE);
            }
            self.put(i, turned);
        }
        self.settle_trunk();
        let bones = plan.trunk.iter().copied();
        self.laid.extend(bones.filter(|i| self.master[*i] == *i));
        if self.slack == Slack::Chest {
            self.drop_chest();
        }
    }

    /// Les os de la moitié avant du tronc tombent l'un après l'autre, chacun depuis son angle sur le précédent.
    fn drop_chest(&mut self) {
        let trunk = &self.plan.trunk;
        let held: Vec<Mat3> = trunk
            .iter()
            .map(|i| self.parent_turn(*i).transpose() * self.turned[*i])
            .collect();
        for (k, &i) in trunk.iter().enumerate().skip(1) {
            if self.master[i] != i {
                self.follow(i);
            } else if 2 * k < trunk.len() {
                self.put(i, self.turned[i]);
            } else {
                self.drop_bone(i, self.parent_turn(i) * held[k], SPINE, &[]);
                self.laid.pop();
            }
        }
    }

    /// Le tronc descend d'un bloc jusqu'à deux appuis, un de chaque côté de son milieu.
    fn settle_trunk(&mut self) {
        let plan = self.plan;
        for round in 0..6 {
            let (mut middle, mut whole) = (Vec3::ZERO, 0.0);
            for &i in &plan.trunk {
                let flesh = self.capsules[i];
                let heavy = (flesh.thick + 0.5 * flesh.taper).powi(2) * plan.bones[i].length as f32;
                let arm = self.turned[i] * (plan.bones[i].tail - plan.bones[i].head);
                middle += (self.pose[i].origin + arm * 0.5) * heavy;
                whole += heavy;
            }
            let middle = middle / whole.max(1e-9);
            let (first, last) = (plan.trunk[0], plan.trunk[plan.trunk.len() - 1]);
            let tip = self.turned[last] * (plan.bones[last].tail - plan.bones[last].head);
            let along = self.pose[last].origin + tip - self.pose[first].origin;
            let along = unit(along - self.up * along.dot(self.up));
            // Ce dont chaque point doit monter, et sa place le long du corps.
            let flat = Vec3::new(middle.x, 0.0, middle.z);
            let mut needs: Vec<(f32, f32)> = Vec::new();
            for &i in &plan.trunk {
                for k in 0..self.feelers[i].len() {
                    let feeler = self.feelers[i][k];
                    let at = self.pose[i].origin + self.turned[i] * feeler.off;
                    let need = self.sunk(at - flat, feeler);
                    needs.push(((at - middle).dot(along), need));
                }
            }
            let (mut lift, mut lean) = (f32::NEG_INFINITY, 0.0);
            for &(s, a) in needs.iter().filter(|n| n.0 <= 0.0) {
                for &(t, b) in needs.iter().filter(|n| n.0 > 0.0) {
                    let slope = (b - a) / (t - s).max(1e-5);
                    let over = a - slope * s;
                    if over > lift {
                        (lift, lean) = (over, slope);
                    }
                }
            }
            let last_round = round == 5;
            if last_round || lift == f32::NEG_INFINITY {
                lift = needs.iter().map(|n| n.1).fold(f32::NEG_INFINITY, f32::max);
                lean = 0.0;
            }
            let angle = clamp(f64::from(lean).atan(), -0.45, 0.45);
            let turn = about(unit(along.cross(self.up)), angle);
            let raise = self.up * lift;
            for &i in &plan.trunk {
                let turned = turn * self.turned[i];
                let at = turn * (self.pose[i].origin - middle) + middle - flat + raise;
                self.turned[i] = turned;
                self.pose[i] = Frame {
                    origin: at,
                    basis: turned * plan.bones[i].rest.basis,
                };
            }
        }
    }

    fn lay_tail(&mut self, bed: Bed, side: f64, luck: f64) {
        let count = self.plan.tail.len().max(1) as f64;
        for (k, &i) in self.plan.tail.iter().enumerate() {
            if self.master[i] != i {
                self.follow(i);
                continue;
            }
            // Molle, elle s'incurve d'un seul côté, sans crochet.
            let bend = 0.45 * luck / count * if k == 0 { 0.4 } else { 1.0 };
            let curve = if bed == Bed::Flank { bend * side } else { bend };
            let wanted = about(self.up, curve) * self.parent_turn(i);
            // Une queue de deux os plie autant qu'une de six : chacun en prend sa part.
            let most = TAIL.max(0.95 / count + SLACK);
            self.drop_bone(i, wanted, most, &[]);
        }
    }

    fn lay_neck(&mut self, bed: Bed, side: f64, luck: [f64; 2]) {
        let plan = self.plan;
        let count = plan.neck.len().max(1) as f64;
        let chain = plan.neck.iter().chain([&plan.head]);
        for (k, &i) in chain.enumerate() {
            if self.trunk_has(i) || self.master[i] != i {
                self.follow(i);
                continue;
            }
            let head = i == plan.head;
            let turn = match (bed, head) {
                // Rejeté vers le dos, la gorge ouverte.
                (Bed::Flank, false) => about_side(-(0.18 + 0.14 * luck[0]) / count),
                (Bed::Flank, true) => about_side(-(0.42 + 0.16 * luck[1])),
                // Tourné d'un côté, menton au sol.
                (_, false) => about_up((0.30 + 0.15 * luck[0]) * luck[1].signum() / count),
                (_, true) => about_up(0.28 * luck[1].signum()) * about_side(-0.10),
            };
            let wanted = self.parent_turn(i) * turn;
            if !head {
                let among: &[usize] = if k == 0 { &[] } else { &plan.trunk };
                self.drop_bone(i, wanted, NECK, among);
                continue;
            }
            // Couché, la joue s'aplatit un peu plus que le corps ; une corne ou une crête la fait rouler
            // davantage, dans un sens ou dans l'autre. Elle ne craint que le sol : pour s'écarter du
            // poitrail, elle se dresserait.
            let flat = if bed == Bed::Flank { 0.12 * side } else { 0.0 };
            let mut best = (f64::INFINITY, flat);
            for roll in [0.0, 0.35, -0.35, 0.7, -0.7, 1.0, -1.0] {
                self.drop_bone(i, wanted * about_ahead(flat + roll), HEAD, &[]);
                self.laid.pop();
                let deep = f64::from(self.in_floor(i, false).max(0.0));
                let long = plan.bones[i].length;
                let nose = self.turned[i] * plan.bones[i].direction;
                let reared = f64::from(nose.dot(self.up).max(0.0));
                let cost = 2.0 * deep + long * (0.08 * roll.abs() + 0.5 * reared);
                if cost < best.0 {
                    best = (cost, flat + roll);
                }
                if roll == 0.0 && deep < f64::from(EASE) && reared < 0.2 {
                    break;
                }
            }
            self.drop_bone(i, wanted * about_ahead(best.1), HEAD, &[]);
        }
    }

    fn trunk_has(&self, i: usize) -> bool {
        self.plan.trunk.contains(&i)
    }

    // --- Membres ---

    /// Os articulés d'un membre, de la racine au bout ; les soudés suivent.
    fn joints(&mut self, chain: &[usize]) -> Vec<usize> {
        let mut free = Vec::with_capacity(chain.len());
        for &i in chain {
            if self.master[i] == i {
                free.push(i);
            } else if free.is_empty() {
                self.follow(i);
            }
        }
        free
    }

    /// Couché sur le flanc : la patte se détend, l'avant vers l'avant, l'arrière vers l'arrière, et
    /// jamais deux pareilles.
    fn lay_flank_leg(&mut self, k: usize, side: f64, luck: f64) {
        let leg = &self.plan.legs[k];
        let above = leg.side * side > 0.0;
        let last = self.plan.girdles.len() - 1;
        let front = last > 0 && leg.girdle == last;
        let swing = match (front, last) {
            (true, _) => -0.24,
            (false, 0) => 0.05,
            (false, _) => 0.26,
        };
        // Celle du dessus passe devant celle du dessous.
        let swing = swing + if above { -0.24 } else { 0.10 } + 0.12 * luck;
        if self.slack == Slack::Held {
            self.open_leg(leg, swing, luck);
            return;
        }
        // Tronc rond : le bras poserait sur le renflement du poitrail et l'avant-bras pendrait au bout. La patte
        // cherche l'écart où elle s'appuie ; celle du dessous, parmi ceux-là, le plus bas ; au sol, elle ne cherche plus.
        let laid = self.laid.len();
        let way = if front { -1.0 } else { 1.0 };
        let long: f64 = leg.bones.iter().map(|i| self.plan.bones[*i].length).sum();
        let near = NEAR * long as f32;
        let mut best = (f32::INFINITY, 0.0);
        for open in SQUAT_SWINGS {
            let swing = way * open + 0.12 * luck;
            self.open_leg(leg, swing, luck);
            let leans = self.leans(&leg.bones);
            let tip = self.tip(leg.paw);
            let radius = self.bone_radius(leg.paw, 1.0);
            let high = if above {
                0.0
            } else {
                ((tip.y - self.floor.height(tip)) * self.up.y - radius).max(0.0)
            };
            self.laid.truncate(laid);
            let cost = high + if leans { 0.0 } else { LOST };
            if cost < best.0 - near {
                best = (cost, swing);
            }
            if leans && high <= near {
                break;
            }
        }
        self.open_leg(leg, best.1, luck);
    }

    /// La cuisse s'ouvre de `swing`, puis chaque os de la patte tombe.
    fn open_leg(&mut self, leg: &Leg, swing: f64, luck: f64) {
        for (n, i) in self.joints(&leg.bones).into_iter().enumerate() {
            let among = self.others(i);
            if n == 0 {
                let wanted = self.parent_turn(i) * about_side(swing);
                self.drop_bone(i, wanted, HIP, &among);
                continue;
            }
            let loose = if i == leg.paw {
                0.55
            } else {
                0.22 + 0.10 * luck
            };
            let most = if i == leg.paw { PAW } else { KNEE };
            self.drop_bone(i, self.straightened(i, loose), most, &among);
        }
    }

    /// Affaissé sur le ventre : la patte s'étale de côté ; une seule traîne en arrière.
    fn lay_spread_leg(&mut self, k: usize, luck: f64, drag: bool) {
        let leg = &self.plan.legs[k];
        let rank = leg.girdle as f64 / (self.plan.girdles.len() - 1).max(1) as f64;
        let back = if drag { -1.3 } else { 1.0 * rank - 0.6 };
        let out = unit(vec3(leg.side, -0.10, back + 0.25 * luck));
        let free = self.joints(&leg.bones);
        let Some(&first) = free.first() else { return };
        let way = self.plan.bones[first].direction;
        let wanted = self.parent_turn(first) * arc(way, slerp(way, out, 0.9));
        let before = self.laid.len();
        let mut best = (f32::INFINITY, 0.0);
        // Une cuisse tombée trop raide enfonce son tibia, que sa butée empêche de se relever : on la garde
        // alors un peu plus haute.
        for rise in [0.0, 0.2, 0.4, 0.6, 0.8, 1.0] {
            self.spread_chain(leg, &free, wanted, luck, rise);
            let deep = free.iter().map(|i| self.in_floor(*i, true).max(0.0));
            let deep = deep.fold(0.0, f32::max);
            let cost = 2.0 * deep + (0.02 * rise * self.plan.bones[first].length) as f32;
            self.laid.truncate(before);
            if cost < best.0 {
                best = (cost, rise);
            }
            if deep < 4.0 * EASE {
                break;
            }
        }
        self.spread_chain(leg, &free, wanted, luck, best.1);
    }

    /// La patte étalée, sa cuisse remontée de `rise` radians une fois tombée.
    fn spread_chain(&mut self, leg: &Leg, free: &[usize], wanted: Mat3, luck: f64, rise: f64) {
        for (n, &i) in free.iter().enumerate() {
            let among = self.others(i);
            if n == 0 {
                self.drop_bone(i, wanted, WIDE_HIP, &among);
                let laid = self.turned[i];
                let axis = (laid * self.plan.bones[i].direction).cross(self.up);
                if rise > 0.0 && axis.length_squared() > 0.002 {
                    let raised = about(unit(axis), rise) * laid;
                    self.put(i, within(self.parent_turn(i), raised, WIDE_HIP));
                }
                continue;
            }
            let loose = if i == leg.paw { 0.8 } else { 0.55 + 0.2 * luck };
            let most = if i == leg.paw { PAW } else { SPREAD_KNEE };
            self.drop_bone(i, self.straightened(i, loose), most, &among);
        }
    }

    /// Refermée, comme un poing : la cuisse va vers le ventre, le reste se rabat du même pli pour toutes
    /// les pattes, et ce pli pivote pour rester à terre. On garde l'essai le plus près de cette forme qui ne
    /// traverse rien, ne se dresse pas et ne ressort pas derrière le dos. **Provisoire** : à reprendre avec
    /// la forme des arthropodes (lot R11), sans doute sur le dos, pattes refermées au-dessus du ventre.
    fn curl_leg(&mut self, k: usize) {
        let plan = self.plan;
        let leg = &plan.legs[k];
        let free = self.joints(&leg.bones);
        let Some(&first) = free.first() else { return };
        let mut out = leg.contact - plan.bones[first].head;
        out.y = 0.0;
        // Les pattes d'avant et d'arrière reviennent vers le milieu.
        let out = unit(Vec3::new(out.x, 0.0, 0.5 * out.z) + vec3(0.01 * leg.side, 0.0, 0.0));
        let own = plan.bones[first].parent.unwrap_or(first);
        let among: Vec<usize> = {
            let near = self.laid.iter().rev().take(2 * free.len()).copied();
            let near = near.filter(|i| !plan.trunk.contains(i));
            let trunk = plan.trunk.iter().copied();
            trunk
                .chain(near)
                .filter(|i| *i != self.master[own])
                .collect()
        };
        let base = self.parent_turn(first);
        let belly = self.pose[own].origin;
        let reach = leg.reach.max(0.01) as f32;
        let (low, dorsal, shape) = (1.0, 3.0, 0.25);
        let (thigh, shut) = (-1.5, 2.4);
        let mut best = (f32::INFINITY, [0.0; 3]);
        for swivel in [0.0, 0.5, 1.0, 1.5] {
            for up in 0..6 {
                for fold in 0..7 {
                    let bent = [
                        swivel,
                        -1.57 + 0.2 * f64::from(up),
                        1.3 + 0.2 * f64::from(fold),
                    ];
                    let deep = self.bend_leg(&free, base, out, bent, &among);
                    let off = (bent[1] - thigh).abs() + (bent[2] - shut).abs();
                    let mut cost = 30.0 * deep.max(0.0) + (shape * off) as f32 * reach;
                    for &i in &free {
                        let at = self.tip(i);
                        let high = (at.y - self.floor.height(at)) * self.up.y;
                        let behind = (at - belly).dot(base.y_axis);
                        cost += low * high.max(0.0) + dorsal * behind.max(0.0);
                    }
                    if cost < best.0 {
                        best = (cost, bent);
                    }
                }
            }
        }
        self.bend_leg(&free, base, out, best.1, &among);
        self.laid.extend(free);
    }

    /// Plie une patte. `bent` : pivot du pli vers le milieu du corps, hauteur de la cuisse, pli du genou ;
    /// le reste continue de se fermer. Rend le plus grand défaut.
    fn bend_leg(
        &mut self,
        free: &[usize],
        base: Mat3,
        out: Vec3,
        bent: [f64; 3],
        among: &[usize],
    ) -> f32 {
        let [swivel, up, fold] = bent;
        let (cos, sin) = (up.cos() as f32, up.sin() as f32);
        let thigh = out * cos + Vec3::Y * sin;
        let inward = out * sin - Vec3::Y * cos;
        let along = Vec3::Z * if out.z > 0.0 { -1.0 } else { 1.0 };
        let along = unit(along - thigh * along.dot(thigh));
        let inward = unit(inward * swivel.cos() as f32 + along * swivel.sin() as f32);
        let mut angle = 0.0;
        let mut deep = 0.0_f32;
        for (n, &i) in free.iter().enumerate() {
            angle += match n {
                0 => 0.0,
                1 => fold,
                _ => 0.25 * fold,
            };
            let way = self.plan.bones[i].direction;
            let most = if n == 0 { CURLED_HIP } else { CURLED_KNEE };
            let wanted = thigh * angle.cos() as f32 + inward * angle.sin() as f32;
            let turned = within(self.parent_turn(i), base * arc(way, wanted), most);
            self.put(i, turned);
            deep = deep.max(self.fault(i, among));
        }
        deep
    }

    fn tip(&self, i: usize) -> Vec3 {
        let bone = &self.plan.bones[i];
        self.pose[i].origin + self.turned[i] * (bone.tail - bone.head)
    }

    fn lay_arm(&mut self, k: usize, bed: Bed, luck: f64) {
        for (n, i) in self.joints(&self.plan.arms[k]).into_iter().enumerate() {
            let among = self.others(i);
            let wanted = if n == 0 {
                self.parent_turn(i) * about_side(0.15 * luck)
            } else {
                self.straightened(i, 0.25)
            };
            let most = match (bed, n) {
                (Bed::Flank, 0) => HIP,
                (_, 0) => WIDE_HIP,
                _ => KNEE,
            };
            self.drop_bone(i, wanted, most, &among);
        }
    }

    /// Une aile morte : à demi repliée le long du corps, à plat sur le sol, le bout vers la queue. `down` :
    /// le côté du corps qui est au-dessus.
    fn lay_wing(&mut self, k: usize, bed: Bed, down: f64) -> LaidWing {
        let plan = self.plan;
        let wing = &plan.wings[k];
        let base = self.turned[wing.trunk];
        let mut made = LaidWing {
            frame: base,
            ..LaidWing::default()
        };
        // Sur le flanc, les deux ailes tombent derrière le dos ; sur le ventre, chacune de son côté.
        let out = if bed == Bed::Flank {
            Vec3::Y
        } else {
            vec3(wing.side, 0.1, 0.0)
        };
        // Celle du dessous est prise sous le corps : elle s'ouvre moins.
        let shut = if wing.side * down > 0.0 { 1.0 } else { 0.6 };
        let fan =
            |across: f64, back: f64| unit(out * (across * shut) as f32 - Vec3::Z * back as f32);
        for (n, &i) in wing.spar.iter().enumerate() {
            // Un bras plié en Z, comme rangé, mais mou.
            let way = if n % 2 == 1 {
                fan(0.90, 0.10)
            } else {
                fan(0.60, 0.80)
            };
            self.lay_wing_bone(i, base, way);
            made.spar.push(self.pose[i].origin);
        }
        made.spar.push(self.tip(wing.spar[wing.spar.len() - 1]));
        let last = (wing.rays.len() - 1).max(1) as f64;
        for (r, ray) in wing.rays.iter().enumerate() {
            let rank = r as f64 / last;
            for &i in ray {
                self.lay_wing_bone(i, base, fan(lerp(0.62, 0.02, rank), 0.90));
            }
            let way = |i: usize| self.turned[i] * plan.bones[i].direction;
            made.inner.push(way(ray[0]));
            made.outer.push(way(ray[ray.len() - 1]));
        }
        made
    }

    /// Un os d'aile tombe au sol, et le plan de l'étoffe se met à plat : sinon elle se dresse sur sa
    /// tranche entre des os couchés.
    fn lay_wing_bone(&mut self, i: usize, base: Mat3, way: Vec3) {
        if self.master[i] != i {
            self.follow(i);
            return;
        }
        let rest = self.plan.bones[i].direction;
        // Rien que le sol : l'épaule est prise dans le dos, l'étoffe s'écarte du corps toute seule.
        self.drop_bone(i, base * arc(rest, way), PI, &[]);
        let ahead = self.turned[i] * rest;
        let thin = unit(Vec3::Y - rest * rest.y);
        let level = unit(self.up - ahead * ahead.dot(self.up));
        let level = level * (self.turned[i] * thin).dot(level).signum();
        let own = Mat3::from_cols(thin.cross(rest), thin, rest);
        let laid = Mat3::from_cols(level.cross(ahead), level, ahead);
        self.put(i, laid * own.transpose());
    }

    /// Ce qu'un corps couché garde en l'air, au-dessus du sol : le milieu de son tronc, chaque os selon son volume,
    /// plus sa nuque, plus le plus haut de ses pieds du dessous.
    fn aloft(&mut self, laid: &Lying, side: f64) -> f32 {
        let plan = self.plan;
        let mut above = |i: usize, t: f32, radius: f64| {
            let bone = &plan.bones[i];
            let at = laid.pose[i].origin + laid.turned[i] * (bone.tail - bone.head) * t;
            (at.y - self.floor.height(at)) * self.up.y - radius as f32
        };
        let (mut high, mut whole) = (0.0, 0.0);
        for &i in &plan.trunk {
            let bone = &plan.bones[i];
            let heavy = (bone.radius_head.powi(2) * bone.length) as f32;
            high += heavy * above(i, 0.5, 0.0);
            whole += heavy;
        }
        let nape = above(plan.head, 0.0, plan.bones[plan.head].radius_head);
        let side = if side < 0.0 { -1.0 } else { 1.0 };
        let feet = plan.legs.iter().filter(|leg| leg.side * side < 0.0);
        let foot = feet.map(|leg| above(leg.paw, 1.0, plan.bones[leg.paw].radius_tail));
        high / whole.max(1e-9) + nape.max(0.0) + foot.fold(0.0, f32::max)
    }

    /// Le dernier tiers de ce membre s'appuie sur le sol ou sur un os posé.
    fn leans(&mut self, chain: &[usize]) -> bool {
        let tip = chain[chain.len() - 1];
        let radius = self.bone_radius(tip, 0.0);
        let near = (0.3 * radius).max(0.02);
        let long: f64 = chain.iter().map(|i| self.plan.bones[*i].length).sum();
        let mut left = long / 3.0;
        for &i in chain.iter().rev() {
            if self.in_floor(i, false) > -near {
                return true;
            }
            let among: Vec<usize> = {
                let laid = self.laid.iter().copied();
                laid.filter(|other| !chain.contains(other)).collect()
            };
            let along = self.tip(i) - self.pose[i].origin;
            for t in [0.5, 1.0] {
                let at = self.pose[i].origin + along * t;
                let thick = self.bone_radius(i, t) + near;
                let touches = |other: &usize| {
                    let bone = &self.plan.bones[*other];
                    let axis = self.turned[*other] * (bone.tail - bone.head);
                    self.gap(*other, at, self.pose[*other].origin, axis) < thick
                };
                if among.iter().any(touches) {
                    return true;
                }
            }
            left -= self.plan.bones[i].length;
            if left <= 0.0 {
                break;
            }
        }
        false
    }
}

/// Angle entre deux rotations.
pub(super) fn opening(a: Mat3, b: Mat3) -> f64 {
    let turn = a.transpose() * b;
    let trace = f64::from(turn.x_axis.x + turn.y_axis.y + turn.z_axis.z);
    clamp((trace - 1.0) * 0.5, -1.0, 1.0).acos()
}

/// `wanted` ramené à `most` de `from`.
fn within(from: Mat3, wanted: Mat3, most: f64) -> Mat3 {
    let angle = opening(from, wanted);
    if angle <= most {
        wanted
    } else {
        slerp_basis(from, wanted, most / angle)
    }
}
