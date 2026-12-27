//! La chute (spec 034) : de la pose vivante à la pose couchée de [`super::fallen`], puis plus
//! rien. Aucun moteur physique : les angles de chaque articulation vont de l'une à l'autre, chaque partie
//! dans son temps (les pattes cèdent, le tronc verse, la tête et la queue suivent), et le corps est
//! recomposé de la racine au bout. Les os gardent donc leur longueur, et la fin est la pose couchée même.

use super::carcass::Carcass;
use super::fallen::{in_floor, span, Floor};
use super::math::*;
use super::{BodyPlan, Fold, Frame, Ground};
use fast_surface_nets::glam::{Vec2, Vec3};
use std::f64::consts::PI;

/// Durée de la chute, en secondes, selon la hauteur des hanches (règle 6) [estimé].
const SHORTEST: f64 = 0.8;
const LONGEST: f64 = 2.0;
/// Au toucher, un peu de chair rebondit : part de l'angle, et part de la chute que cela dure.
const REBOUND: f64 = 0.045;
const REBOUND_TIME: f64 = 0.14;
/// Vitesse la plus grande d'un genou qui cède, en plis entiers par seconde.
const YIELD: f64 = 5.0;

/// Ce que la chute garde de la pose vivante.
#[derive(Clone, Debug)]
pub(super) struct Falling {
    time: f64,
    length: f64,
    /// Élan au sol, en m/s (x, z).
    pace: Vec2,
    /// Par os : place et repère dans le parent, ou dans le monde pour la racine.
    from: Vec<Frame>,
    to: Vec<Frame>,
    span: Vec<Span>,
    folds: Vec<Fold>,
    limbs: Vec<Limb>,
    core: Vec<usize>,
    /// Ce dont un os entrait déjà dans le sol, au départ et à la fin.
    sunk: [f32; 2],
}

/// Un membre qui cède : cuisse et tibia (ou bras), et tous les os qu'il porte, parents d'abord.
#[derive(Clone, Debug)]
struct Limb {
    joints: [usize; 2],
    members: Vec<usize>,
    /// Pli du genou et écart de la hanche à la dernière image, de 0 à 1.
    bent: [f64; 2],
}

/// Quand un os bouge, en part de la chute, et comment : en pesant, ou en cédant.
#[derive(Clone, Copy, Debug)]
struct Span {
    start: f64,
    end: f64,
    heavy: bool,
}

impl Span {
    fn at(self, u: f64) -> f64 {
        let x = (u - self.start) / (self.end - self.start);
        if x <= 0.0 {
            return 0.0;
        }
        if !self.heavy {
            return smoothstep(0.0, 1.0, x);
        }
        if x < 1.0 {
            return x * x;
        }
        let after = (u - self.end) / REBOUND_TIME;
        if after < 1.0 {
            1.0 - REBOUND * (PI * after).sin()
        } else {
            1.0
        }
    }
}

impl Carcass {
    /// Le corps tombe de `living` et finit en `rest`. `folds` : ses ailes à cette image ; `pace` : son
    /// élan au sol, en m/s (x, z).
    pub fn fall(
        mut self,
        living: &[Frame],
        folds: &[Fold],
        pace: Vec2,
        ground: &mut Ground,
    ) -> Self {
        let sound = living.len() == self.plan.bones.len() && living.iter().all(Frame::is_finite);
        if !sound || !pace.is_finite() {
            return self;
        }
        let all: Vec<usize> = (0..living.len()).collect();
        let laid = std::mem::replace(&mut self.pose, living.to_vec());
        let mut floor = self.floor(ground);
        let before = self.deepest_of(&all, &mut floor);
        self.pose.clone_from(&laid);
        let after = self.deepest_of(&all, &mut floor);
        self.known = floor.known;
        let (limbs, core) = self.parts();
        let length = clamp(
            0.75 + 0.65 * self.plan.hip_height.max(0.0).sqrt(),
            SHORTEST,
            LONGEST,
        );
        let mut folds = folds.to_vec();
        folds.truncate(self.folds.len());
        self.falling = Some(Falling {
            time: 0.0,
            length,
            pace,
            from: self.locals(living),
            to: self.locals(&laid),
            span: self.spans(),
            folds,
            limbs,
            core,
            sunk: [before, after],
        });
        self.pose = living.to_vec();
        self
    }

    /// Une image. Une fois couché, rien ne se calcule plus.
    pub fn advance(&mut self, delta: f64, ground: &mut Ground) -> &[Frame] {
        if !(delta > 0.0 && delta.is_finite()) {
            return &self.pose;
        }
        let Some(mut falling) = self.falling.take() else {
            return &self.pose;
        };
        falling.time += delta;
        if falling.time >= falling.length {
            self.pose.clone_from(&self.laid.pose);
            self.folds = self.dead_folds(1.0);
            return &self.pose;
        }
        self.drop_to(&mut falling, delta, ground);
        self.falling = Some(falling);
        &self.pose
    }

    fn drop_to(&mut self, falling: &mut Falling, delta: f64, ground: &mut Ground) {
        let u = falling.time / falling.length;
        for i in 0..self.pose.len() {
            self.pose[i] = self.held(falling, i, u);
        }
        // Rien ne traverse : le tronc est porté par ce qui touche, et les pattes plient sous lui.
        let allowed = lerp(f64::from(falling.sunk[0]), f64::from(falling.sunk[1]), u).max(0.0);
        let allowed = allowed as f32;
        let mut floor = self.floor(ground);
        let lift = (self.deepest_of(&falling.core, &mut floor) - allowed).max(0.0);
        self.raise(lift);
        let mut left = 0.0_f32;
        // Un genou plie vite, jamais d'un coup ; à la fin, il est là où la pose couchée le met.
        let (step, most) = (delta * YIELD, 1.0 - smoothstep(0.80, 1.0, u));
        for k in 0..falling.limbs.len() {
            let (wanted, axes) = self.give_way(falling, &falling.limbs[k], u, allowed, &mut floor);
            let was = falling.limbs[k].bent;
            let bent = [0, 1].map(|n| move_toward(was[n], wanted[n], step).min(most));
            falling.limbs[k].bent = bent;
            self.bend(falling, &falling.limbs[k], u, bent, axes);
            let members = &falling.limbs[k].members;
            left = left.max(self.deepest_of(members, &mut floor) - allowed);
        }
        self.known = floor.known;
        self.raise(left);
        let soft = smoothstep(0.0, 1.0, u);
        let dead = self.dead_folds(soft);
        for (k, mut fold) in dead.into_iter().enumerate() {
            if let Some(was) = falling.folds.get(k) {
                fold.open = lerp(was.open, fold.open, soft);
                fold.fan = lerp(was.fan, fold.fan, soft);
                fold.arm = lerp(was.arm, fold.arm, soft);
            }
            self.folds[k] = fold;
        }
    }

    fn raise(&mut self, by: f32) {
        for frame in &mut self.pose {
            frame.origin.y += by;
        }
    }

    /// Un os à cet instant, porté par son parent déjà placé.
    fn held(&self, falling: &Falling, i: usize, u: f64) -> Frame {
        let (from, to) = (falling.from[i], falling.to[i]);
        let t = falling.span[i].at(u);
        let turn = slerp_basis(from.basis, to.basis, t);
        match self.plan.bones[i].parent {
            Some(p) => {
                let parent = self.pose[p];
                Frame {
                    origin: parent.origin + parent.basis * mix(from.origin, to.origin, t),
                    basis: parent.basis * turn,
                }
            }
            None => Frame {
                origin: falling.place(from.origin, to.origin, u, t),
                basis: turn,
            },
        }
    }

    /// Le membre cède : son genou plie juste assez pour que rien n'entre dans le sol, puis la hanche
    /// s'écarte s'il le faut encore. Rend ces deux parts, et les axes autour desquels le membre plie.
    fn give_way(
        &mut self,
        falling: &Falling,
        limb: &Limb,
        u: f64,
        allowed: f32,
        floor: &mut Floor,
    ) -> ([f64; 2], [Vec3; 2]) {
        let way = |layer: &Self, i: usize| unit(layer.tip(i) - layer.pose[i].origin);
        let [thigh, shin] = limb.joints;
        let mut fold = way(self, thigh).cross(way(self, shin));
        if fold.length_squared() < 0.01 {
            fold = self.pose[thigh].basis.x_axis;
        }
        let mut spread = way(self, thigh).cross(Vec3::Y);
        if spread.length_squared() < 0.01 {
            spread = self.pose[thigh].basis.z_axis;
        }
        let axes = [unit(fold), unit(spread)];
        let mut bent = [0.0; 2];
        let mut deep = self.deepest_of(&limb.members, floor);
        for joint in 0..2 {
            if deep <= allowed {
                break;
            }
            let mut test = |layer: &mut Self, part: f64| {
                let mut bent = bent;
                bent[joint] = part;
                layer.bend(falling, limb, u, bent, axes);
                layer.deepest_of(&limb.members, floor)
            };
            let (mut low, mut high, mut best) = (0.0, None, 0.0);
            for k in 1..=8 {
                let part = f64::from(k) / 8.0;
                let now = test(self, part);
                if now < deep {
                    (best, deep) = (part, now);
                }
                if now <= allowed {
                    high = Some(part);
                    break;
                }
                low = part;
            }
            if let Some(mut high) = high {
                for _ in 0..7 {
                    let half = 0.5 * (low + high);
                    if test(self, half) <= allowed {
                        high = half;
                    } else {
                        low = half;
                    }
                }
                best = high;
            }
            deep = test(self, best);
            bent[joint] = best;
        }
        (bent, axes)
    }

    /// Le membre à cet instant, genou plié de `knee` et hanche écartée de `hip`, de 0 à 1.
    fn bend(
        &mut self,
        falling: &Falling,
        limb: &Limb,
        u: f64,
        [knee, hip]: [f64; 2],
        [fold, spread]: [Vec3; 2],
    ) {
        for &i in &limb.members {
            let mut frame = self.held(falling, i, u);
            let open = about(spread, 1.4 * hip);
            if i == limb.joints[0] {
                frame.basis = open * about(fold, -1.2 * knee) * frame.basis;
            } else if i == limb.joints[1] {
                frame.basis = about(unit(open * fold), 2.3 * knee) * frame.basis;
            }
            self.pose[i] = frame;
        }
    }

    /// Le plus profond de ces os, en mètres.
    fn deepest_of(&self, bones: &[usize], floor: &mut Floor) -> f32 {
        let mut deep = f32::NEG_INFINITY;
        for &i in bones {
            if self.master[i] == i {
                let turned = self.pose[i].basis * self.plan.bones[i].rest.basis.transpose();
                let from = self.pose[i].origin - self.rest.at;
                deep = deep.max(in_floor(&self.feelers[i], from, turned, floor));
            }
        }
        deep
    }

    /// Les membres, chacun avec tout ce qu'il porte, et le reste du corps sans ses ailes.
    fn parts(&self) -> (Vec<Limb>, Vec<usize>) {
        let plan = &*self.plan;
        let count = plan.bones.len();
        let mut taken = vec![false; count];
        let chains = plan.legs.iter().map(|leg| &leg.bones).chain(&plan.arms);
        let mut limbs = Vec::new();
        for chain in chains {
            let mut free = chain.iter().copied().filter(|i| self.master[*i] == *i);
            let (Some(thigh), Some(shin)) = (free.next(), free.next()) else {
                continue;
            };
            let mut inside = vec![false; count];
            inside[thigh] = true;
            for i in thigh + 1..count {
                inside[i] = plan.bones[i].parent.is_some_and(|p| inside[p]);
            }
            let members: Vec<usize> = (0..count).filter(|i| inside[*i]).collect();
            for &i in &members {
                taken[i] = true;
            }
            limbs.push(Limb {
                joints: [thigh, shin],
                members,
                bent: [0.0; 2],
            });
        }
        for wing in &plan.wings {
            for &i in wing.spar.iter().chain(wing.rays.iter().flatten()) {
                taken[i] = true;
            }
        }
        (limbs, (0..count).filter(|i| !taken[*i]).collect())
    }

    /// Chaque partie dans son temps.
    fn spans(&self) -> Vec<Span> {
        let plan = &*self.plan;
        let span = |start, end, heavy| Span { start, end, heavy };
        let mut all = vec![span(0.10, 0.70, true); plan.bones.len()];
        for &i in &plan.trunk {
            all[i] = span(0.02, 0.60, true);
        }
        for (k, &i) in plan.neck.iter().enumerate() {
            all[i] = span(0.14, 0.70 + 0.03 * k.min(3) as f64, true);
        }
        all[plan.head] = span(0.18, 0.82, true);
        for (k, &i) in plan.tail.iter().enumerate() {
            let rank = k as f64 / plan.tail.len().max(1) as f64;
            all[i] = span(0.15 + 0.15 * rank, 0.72 + 0.12 * rank, true);
        }
        let side = if self.rest.side < 0.0 { -1.0 } else { 1.0 };
        for leg in &plan.legs {
            // Celles du dessous cèdent d'abord ; celles du dessus retombent après le tronc.
            let above = leg.side * side > 0.0;
            for (n, &i) in leg.bones.iter().enumerate() {
                let late = 0.04 * n.min(3) as f64;
                all[i] = if above {
                    span(0.06 + late, 0.78 + late * 0.5, true)
                } else {
                    span(late, 0.58 + late, false)
                };
            }
        }
        for &i in plan.arms.iter().flatten() {
            all[i] = span(0.12, 0.80, true);
        }
        for wing in &plan.wings {
            for &i in wing.spar.iter().chain(wing.rays.iter().flatten()) {
                // Une fois le tronc couché : ouvertes plus tôt, elles se dresseraient.
                all[i] = span(0.42, 1.0, false);
            }
        }
        for &i in plan.carried.iter().chain(&plan.wing_carried) {
            all[i] = span(0.0, 0.9, false);
        }
        if let Some(mast) = plan.mast {
            all[mast] = all[plan.head];
        }
        all
    }

    /// Chaque os dans son parent ; la racine dans le monde.
    fn locals(&self, pose: &[Frame]) -> Vec<Frame> {
        let bones = self.plan.bones.iter().zip(pose);
        let local = bones.map(|(bone, frame)| match bone.parent {
            Some(p) => {
                let back = pose[p].basis.transpose();
                Frame {
                    origin: back * (frame.origin - pose[p].origin),
                    basis: back * frame.basis,
                }
            }
            None => *frame,
        });
        local.collect()
    }

    fn floor<'g, 'h>(&mut self, ground: &'g mut Ground<'h>) -> Floor<'g, 'h> {
        let mut floor = Floor::new(self.rest.at, span(&self.plan), ground);
        floor.known = std::mem::take(&mut self.known);
        floor
    }
}

impl Falling {
    /// La racine seule est une place : les autres os sont dans leur parent.
    pub(super) fn shift(&mut self, plan: &BodyPlan, by: Vec3) {
        for (i, bone) in plan.bones.iter().enumerate() {
            if bone.parent.is_none() {
                self.from[i].origin += by;
                self.to[i].origin += by;
            }
        }
    }

    /// La racine : elle garde son élan au sol et s'arrête à sa place ; en hauteur, elle tombe.
    fn place(&self, from: Vec3, to: Vec3, u: f64, drop: f64) -> Vec3 {
        const STOP: f64 = 0.85;
        let s = (u / STOP).min(1.0);
        let far = Vec2::new(to.x - from.x, to.z - from.z);
        // Au-delà de trois fois la distance, la courbe dépasserait sa place et reviendrait.
        let push = limit2(
            self.pace * (STOP * self.length) as f32,
            3.0 * f64::from(far.length()),
        );
        let gone = (s * s * (3.0 - 2.0 * s)) as f32;
        let slide = (s * (1.0 - s) * (1.0 - s)) as f32;
        let flat = far * gone + push * slide;
        let y = lerp(f64::from(from.y), f64::from(to.y), drop) as f32;
        Vec3::new(from.x + flat.x, y, from.z + flat.y)
    }
}
