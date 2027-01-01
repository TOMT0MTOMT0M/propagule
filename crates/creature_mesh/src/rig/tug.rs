//! Une carcasse qu'on tire (spec 054, morceau E) : l'os mordu et les deux ou trois qui le tiennent au tronc
//! suivent la gueule, par un ressort, puis reviennent. Le reste ne bouge pas d'un bit.
//!
//! La pose se refait chaque fois depuis celle du corps couché : rien ne dérive, et une fois le calme revenu
//! c'est elle qui est rendue, recopiée. Aucune horloge ici : la règle dit à quel point on tire.
//!
//! Le ressort amorti et sa solution exacte : `math.rs`. Idée du calage sur la masse tirée : D. Holden,
//! « Spring-It-On », et R. Juckett, « Damped Springs » ; aucun code repris.

use super::fallen::{in_floor, Floor};
use super::math::*;
use super::{Carcass, Frame, Ground};
use fast_surface_nets::glam::{Mat3, Vec3};

/// Mangeurs qui tirent ensemble, au plus.
const MOST_EATERS: usize = 4;
/// Os qui bougent, depuis celui qui est mordu, et leur part de la course.
const SHARES: [f32; 3] = [0.5, 0.3, 0.2];
/// Ce qu'un os peut tourner depuis sa place couchée, en radians [à régler].
const NECK: f64 = 0.6;
const LIMB: f64 = 0.5;
const SPINE: f64 = 0.07;
/// Course de la gueule, en part de la largeur de l'empreinte : au-delà, la peau se déchirerait.
const COURSE: f64 = 0.5;
/// Fréquence propre sous dix kilos de chair, en rad/s, et sa baisse avec la masse.
const QUICK: f64 = 13.0;
const LIGHT: f64 = 10.0;
/// Peu amorti : un ou deux balancements en revenant.
const DAMPING: f64 = 0.35;
/// Le calme : plus rien de cela ne se voit. En mètres, puis mètres par seconde.
const STILL: f64 = 0.000_5;
const STILL_RATE: f64 = 0.005;
/// Ce qu'un os tiré peut entrer dans le sol de plus que couché, en mètres.
const SINK: f32 = 0.002;
const DENSITY: f64 = 1_000.0;

/// Une gueule qui tient la peau de la carcasse, dans le monde.
#[derive(Clone, Copy, Debug)]
pub struct Hold {
    pub eater: u32,
    pub bone: usize,
    /// La peau mordue : au repos, dans le repère du plan, puis corps couché. Vers où l'on tire.
    pub at_rest: Vec3,
    pub at: Vec3,
    pub toward: Vec3,
    /// Masse du mangeur, en kilos, et largeur de son empreinte, en mètres.
    pub mass: f64,
    pub wide: f64,
}

/// La peau qu'une gueule soulève : son centre au repos, où il est sur le corps posé, et de combien elle monte
/// vers la gueule, en mètres.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Strain {
    pub at_rest: Vec3,
    pub posed: Vec3,
    pub by: Vec3,
}

#[derive(Clone, Debug)]
struct Pull {
    hold: Hold,
    /// Les os qui bougent, du mordu vers le tronc.
    chain: Vec<usize>,
    /// Course au plus fort, en mètres, et fréquence propre.
    course: f64,
    beat: f64,
    /// À quel point on tire, de 0 à 1.
    part: f64,
    held: bool,
    off: Vec3,
    rate: Vec3,
    /// Où est la peau mordue sur le corps posé, et ce qu'il lui manque pour suivre la gueule.
    posed: Vec3,
    stretch: Vec3,
}

/// Ceux qui tirent sur une carcasse.
#[derive(Clone, Debug, Default)]
pub struct Tug(Vec<Pull>);

impl Tug {
    /// Une gueule prend. Faux si trop tirent déjà, ou si rien de cela n'a de sens.
    pub fn grip(&mut self, dead: &Carcass, hold: Hold) -> bool {
        let sane = hold.at.is_finite() && hold.mass > 0.0 && hold.wide > 0.0;
        let toward = unit(hold.toward);
        if !sane || !toward.is_finite() || hold.bone >= dead.plan.bones.len() {
            return false;
        }
        let before = self.0.iter().position(|p| p.hold.eater == hold.eater);
        if before.is_none() && self.0.len() >= MOST_EATERS {
            return false;
        }
        let chain = dead.chain(hold.bone);
        let load = chain.last().map_or(0.0, |top| dead.weight_from(*top));
        let fresh = Pull {
            hold: Hold { toward, ..hold },
            chain,
            course: COURSE * hold.wide * hold.mass / (hold.mass + load),
            beat: QUICK * (LIGHT / load.max(LIGHT)).powf(1.0 / 6.0),
            part: 0.0,
            held: true,
            off: Vec3::ZERO,
            rate: Vec3::ZERO,
            posed: hold.at,
            stretch: Vec3::ZERO,
        };
        match before {
            // La même gueule reprend sans que la bête saute : l'élan reste.
            Some(k) => {
                let (off, rate) = (self.0[k].off, self.0[k].rate);
                self.0[k] = Pull { off, rate, ..fresh };
            }
            None => self.0.push(fresh),
        }
        true
    }

    /// À quel point ce mangeur tire, de 0 à 1 (`pull_pm` de la règle).
    pub fn pull(&mut self, eater: u32, part: f64) {
        for pull in self.0.iter_mut().filter(|p| p.held) {
            if pull.hold.eater == eater {
                pull.part = clamp(part, 0.0, 1.0);
            }
        }
    }

    /// La chair a cédé, ou la gueule lâche : le corps revient.
    pub fn let_go(&mut self, eater: u32) {
        for pull in self.0.iter_mut().filter(|p| p.hold.eater == eater) {
            pull.held = false;
            pull.part = 0.0;
        }
    }

    /// Ce que la peau s'étire vers cette gueule, lu depuis `skeleton` : la place du squelette dans le monde.
    /// `None` : personne ne tire là. Elle revient avec le corps, après que la gueule a lâché.
    pub fn strain(&self, eater: u32, skeleton: &Frame) -> Option<Strain> {
        let pull = self.0.iter().find(|p| p.hold.eater == eater)?;
        let back = skeleton.basis.transpose();
        Some(Strain {
            at_rest: pull.hold.at_rest,
            posed: back * (pull.posed - skeleton.origin),
            by: back * pull.stretch,
        })
    }

    pub fn is_still(&self) -> bool {
        self.0.is_empty()
    }

    /// Le monde se recentre. Sans `..` : un champ neuf doit dire ici ce qu'il est.
    pub fn shift(&mut self, by: Vec3) {
        for pull in &mut self.0 {
            let Pull {
                hold,
                chain: _,
                course: _,
                beat: _,
                part: _,
                held: _,
                off: _,
                rate: _,
                posed,
                stretch: _,
            } = pull;
            hold.at += by;
            *posed += by;
        }
    }

    /// Un pas de chaque ressort ; ceux qui sont au calme s'en vont.
    fn step(&mut self, delta: f64) {
        for pull in &mut self.0 {
            let goal = pull.hold.toward * (pull.course * pull.part) as f32;
            let spring = Spring::new(pull.beat, DAMPING, delta);
            let (off, rate) = spring.step3(pull.off - goal, pull.rate);
            (pull.off, pull.rate) = (off + goal, rate);
        }
        self.0
            .retain(|pull| pull.held || length(pull.off) > STILL || length(pull.rate) > STILL_RATE);
    }
}

impl Carcass {
    /// Une image d'une carcasse tirée. Sans gueule, et une fois le calme revenu : la pose couchée, au bit près.
    /// Sans effet pendant la chute.
    pub fn stir(&mut self, tug: &mut Tug, delta: f64, ground: &mut Ground) -> &[Frame] {
        if self.falling.is_some() {
            return &self.pose;
        }
        if delta > 0.0 {
            tug.step(delta);
        }
        self.pose.clone_from(&self.laid.pose);
        let turns = self.turns(tug);
        let moved = turns.iter().any(|turn| *turn != Vec3::ZERO);
        if moved {
            self.pose = self.above_ground(&turns, ground);
        }
        for pull in &mut tug.0 {
            let bone = pull.hold.bone;
            let (was, is) = (self.laid.pose[bone], self.pose[bone]);
            pull.posed =
                is.origin + is.basis * (was.basis.transpose() * (pull.hold.at - was.origin));
            pull.stretch = pull.hold.at + pull.off - pull.posed;
        }
        if !self.folds.is_empty() {
            self.folds = self.dead_folds(1.0);
        }
        &self.pose
    }

    /// Ce que chaque os tourne de lui-même, en vecteur de rotation dans le monde.
    fn turns(&self, tug: &Tug) -> Vec<Vec3> {
        let mut turns = vec![Vec3::ZERO; self.plan.bones.len()];
        for pull in &tug.0 {
            for (&i, share) in pull.chain.iter().zip(SHARES) {
                let lever = pull.hold.at - self.laid.pose[i].origin;
                // Mordu près de son articulation, un os ne fouette pas : au plus la course, à son bout.
                let long = self.plan.bones[i].length as f32;
                let square = lever.length_squared().max(long * long).max(1e-6);
                turns[i] += lever.cross(pull.off * share) / square;
            }
        }
        for (i, turn) in turns.iter_mut().enumerate() {
            *turn = limit(*turn, self.stop(i));
        }
        turns
    }

    /// La pose ainsi tournée, sans qu'aucun os n'entre plus dans le sol que couché : ce qui l'y pousse
    /// s'efface, le tour autour de la verticale en dernier.
    fn above_ground(&mut self, turns: &[Vec3], ground: &mut Ground) -> Vec<Frame> {
        let flat = |turn: &Vec3| Vec3::Y * turn.y;
        let known = std::mem::take(&mut self.known);
        let mut floor = Floor::new(self.rest.at, super::fallen::span(&self.plan), ground);
        floor.known = known;
        let whole = self.turned_by(turns.iter().copied());
        let low: Vec<f32> = self.depths(&self.laid.pose, &whole, &mut floor);
        let mut fits = |made: &[Frame]| {
            let deep = self.depths(made, &whole, &mut floor);
            deep.iter().zip(&low).all(|(d, l)| *d <= l.max(0.0) + SINK)
        };
        let made = if fits(&whole) {
            whole.clone()
        } else {
            // De « à plat » à entier, ou de rien à « à plat » : la plus grande part qui tient.
            let level = self.turned_by(turns.iter().map(flat));
            let (from, to): (Vec<Vec3>, Vec<Vec3>) = if fits(&level) {
                (turns.iter().map(flat).collect(), turns.to_vec())
            } else {
                let none = vec![Vec3::ZERO; turns.len()];
                (none, turns.iter().map(flat).collect())
            };
            let (mut held, mut bad) = (0.0, 1.0);
            let mix = |t: f32| from.iter().zip(&to).map(move |(a, b)| *a + (*b - *a) * t);
            let mut best = self.turned_by(mix(held));
            for _ in 0..7 {
                let middle = 0.5 * (held + bad);
                let made = self.turned_by(mix(middle));
                if fits(&made) {
                    (held, best) = (middle, made);
                } else {
                    bad = middle;
                }
            }
            best
        };
        self.known = floor.known;
        made
    }

    /// La pose couchée, chaque os tourné d'autant autour de son articulation ; ce qu'il porte le suit. Un os
    /// que rien ne touche garde son repère au bit près.
    fn turned_by(&self, turns: impl Iterator<Item = Vec3>) -> Vec<Frame> {
        let laid = &self.laid.pose;
        let mut whole: Vec<Option<Mat3>> = Vec::with_capacity(laid.len());
        let mut made: Vec<Frame> = Vec::with_capacity(laid.len());
        for ((i, bone), own) in self.plan.bones.iter().enumerate().zip(turns) {
            let above = bone.parent.and_then(|p| Some((p, whole[p]?)));
            let own = (own != Vec3::ZERO)
                .then(|| about(unit(own), length(own)))
                .filter(|m| m.is_finite());
            let turn = match (above, own) {
                (Some((_, above)), Some(own)) => Some(own * above),
                (above, own) => own.or(above.map(|a| a.1)),
            };
            made.push(Frame {
                origin: above.map_or(laid[i].origin, |(p, turn)| {
                    made[p].origin + turn * (laid[i].origin - laid[p].origin)
                }),
                basis: turn.map_or(laid[i].basis, |turn| turn * laid[i].basis),
            });
            whole.push(turn);
        }
        made
    }

    /// De combien chaque os articulé que `whole` déplace entre dans le sol, sous la pose `pose`.
    fn depths(&self, pose: &[Frame], whole: &[Frame], floor: &mut Floor) -> Vec<f32> {
        let bones = self.plan.bones.iter().enumerate();
        bones
            .filter(|(i, _)| self.master[*i] == *i && whole[*i] != self.laid.pose[*i])
            .map(|(i, bone)| {
                let turned = pose[i].basis * bone.rest.basis.transpose();
                let from = pose[i].origin - self.rest.at;
                in_floor(&self.feelers[i], from, turned, floor)
            })
            .collect()
    }

    /// Du bout mordu vers le tronc, les os articulés qui bougent. Le premier os du tronc porte le corps : lui,
    /// jamais.
    fn chain(&self, bone: usize) -> Vec<usize> {
        let root = self.plan.trunk.first().copied();
        let above = |i: &usize| self.plan.bones[*i].parent.map(|p| self.master[p]);
        std::iter::successors(Some(self.master[bone]), above)
            .take_while(|i| Some(*i) != root)
            .take(SHARES.len())
            .collect()
    }

    /// La masse de cet os et de tout ce qu'il porte, en kilos, d'après ses capsules.
    fn weight_from(&self, top: usize) -> f64 {
        let bones = &self.plan.bones;
        let mut on = vec![false; bones.len()];
        let mut total = 0.0;
        for (i, bone) in bones.iter().enumerate() {
            on[i] = i == top || bone.parent.is_some_and(|p| on[p]);
            if on[i] {
                let (a, b) = (bone.radius_head, bone.radius_tail);
                let round = (a * a + a * b + b * b) / 3.0;
                total += std::f64::consts::PI * round * bone.length * DENSITY;
            }
        }
        total
    }

    fn stop(&self, i: usize) -> f64 {
        let plan = &*self.plan;
        if plan.trunk.contains(&i) {
            SPINE
        } else if plan.neck.contains(&i) || plan.head == i {
            NECK
        } else {
            LIMB
        }
    }
}
