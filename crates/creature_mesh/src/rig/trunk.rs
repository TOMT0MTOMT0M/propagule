//! Le tronc : hauteur portée par les ceintures, assiette, colonne qui les suit.

use super::gait::GRAVITY;
use super::legs::{ankle, ball};
use super::math::*;
use super::{quickened, Air, BodyPlan, Frame, Ground, Leg, Motion, Rig};
use fast_surface_nets::glam::{Vec2, Vec3};
use std::f64::consts::TAU;

/// Place de `z` parmi `count` ceintures : rang de celle d'avant, puis part du chemin.
fn between_girdles(plan: &BodyPlan, z: f32, count: usize) -> (usize, f64) {
    let first = f64::from(plan.girdles[0].point.z);
    let last = f64::from(plan.girdles[count - 1].point.z);
    let along = clamp((f64::from(z) - first) / (last - first), 0.0, 1.0);
    let at = along * (count - 1) as f64;
    let i = (at as usize).min(count - 2);
    (i, at - i as f64)
}

fn rest_offset(plan: &BodyPlan, leg: &Leg) -> f64 {
    flat_length(plan.bones[leg.upper].head - leg.contact)
}

/// À l'arrêt, ce que le tronc descend vers une patte tendue avant qu'elle ne se replace, en part
/// de la hauteur.
const REST_SINK: f64 = 0.25;

/// Ce dont la hanche, à `flat` du pied à plat, peut s'écarter à l'arrêt sans tendre la patte à
/// bout : presque rien pour une patte étalée ou en contrebas, dont le pied serait tiré.
fn sway_room(leg: &Leg, flat: f64, low: f64) -> f64 {
    let low = low.max(0.0);
    let span = (leg.safe_reach * leg.safe_reach - low * low)
        .max(0.0)
        .sqrt();
    (span - flat).max(0.0)
}

impl Rig {
    pub(super) fn advance_supports(&mut self, plan: &BodyPlan, motion: &Motion, delta: f64) {
        if self.flying {
            self.fly_supports(plan, motion, delta);
            return;
        }
        let mut stiffness = quickened(13.0, plan);
        let mut coil = 0.0;
        if motion.air == Air::Coil {
            stiffness *= 1.7;
            coil = smoothstep(0.0, 0.7, motion.coil);
        }
        let blend = ease(10.0, delta);
        // Pattes écartées, pour une prise basse ou de nature, le corps se porte au-dessus de sa cible au lieu de se balancer.
        let aside = match self.reach.target {
            Some(target) if self.over > 0.0 => self.aside(plan, motion, target),
            _ => 0.0,
        };
        let squat = smoothstep(0.0, 1.0, self.squat);
        let (hip_height, froude) = (plan.hip_height, self.gait.froude);
        self.shift_weight(delta);
        // Après une réception, les pattes amortissent sans rebond.
        let damping = lerp(1.0, 0.62, smoothstep(0.35, 0.8, self.since_landing));
        let slide = self.slide.share();
        stiffness *= 1.0 + 0.4 * slide;
        let spring = Spring::new(stiffness, damping, delta);
        // Un peu en avance : le corps descend avant que la patte arrière ne se tende.
        let soon = Vec2::new(self.velocity.x, self.velocity.z) * 0.07;
        let soon = limit2(soon, 0.10 * hip_height);
        // Le sol lissé traînerait derrière une pente prise vite : il avance avec elle.
        let rising = if self.gait.is_fitted() {
            f64::from(climb(self.normals(), self.velocity)) * self.gait.centred
        } else {
            0.0
        };
        for (i, girdle) in plan.girdles.iter().enumerate() {
            let mut support = self.supports[i];
            let height = girdle.stand;
            let before = support.ground;
            support.ground += rising * delta;
            let mut under = self.ground_under(plan, i, motion);
            let laid = (slide > 0.0).then(|| self.slide_support(plan, motion, i));
            if let Some([floor, _]) = laid {
                under = lerp(under, floor, slide);
            }
            support.ground = lerp(support.ground, under, ease(9.0 + 9.0 * slide, delta));
            let rate = (support.ground - before) / delta;
            support.ground_velocity = lerp(support.ground_velocity, rate, blend);
            let (mut carried, mut vault, mut excess) = (0.0, 0.0, 0.0_f64);
            let (mut lean, mut twist) = (0.0, 0.0);
            let mut ceiling = f64::INFINITY;
            let mut room = f64::INFINITY;
            let mut column = 1.0_f64;
            for k in &girdle.legs {
                let (foot, leg) = (&self.feet[*k], &plan.legs[*k]);
                let pillar = leg.columnar(plan);
                column = column.min(pillar);
                let phase = self.gait.phase(i, leg.side);
                carried += foot.load;
                lean += leg.side * foot.load;
                twist -= leg.side * (TAU * phase).cos() * self.moving;
                excess = excess.max(foot.excess);
                // Pendule inversé : au pas, le corps culmine quand la patte est verticale.
                let fitted = self.gait.is_fitted();
                let mut joint = plan.bones[leg.upper].head;
                if fitted {
                    joint += self.shoulder_slide(plan, leg, foot);
                }
                let hip = self.motor_point(motion, joint);
                let way = Vec2::new(hip.x - foot.spot.x, hip.z - foot.spot.z);
                let out = (f64::from(way.length()) - rest_offset(plan, leg)).max(0.0);
                let low = support.ground + (1.0 - REST_SINK) * height - f64::from(foot.spot.y);
                room = room.min(sway_room(leg, f64::from(way.length()), low));
                if foot.planted {
                    // Hauteur au-delà de laquelle cette patte serait tendue à bout.
                    let reach = if fitted {
                        leg.stretch(plan)
                    } else {
                        leg.safe_reach
                    };
                    let limit = reach * reach;
                    let flat = f64::from((way + soon).length());
                    let high = (limit - flat * flat).max(0.01 * limit).sqrt();
                    // La portée va jusqu'à l'articulation des doigts : sous une colonne, l'épaisseur du
                    // pied la hausse d'autant.
                    let sole = if fitted { 0.85 } else { 0.85 * pillar };
                    let sole = sole * plan.bones[leg.paw].radius_head;
                    ceiling = ceiling.min(f64::from(foot.spot.y) + sole + high);
                }
                let whole = height * height;
                vault += foot.load * ((whole - out * out).max(0.01 * whole).sqrt() - height);
            }
            vault *= 0.55 / carried.max(0.6);
            // À la course, c'est l'inverse : la patte se comprime, le corps est au plus bas à
            // l'appui.
            let bounce = 0.075 * height * (0.55 - carried.min(1.2));
            let breath = (self.time * 1.7).sin() * 0.004 * height;
            let crouch = if self.gait.sprawled() {
                // Arthropode : haut sur ses pattes, sinon les coudes dépassent du dos en boules.
                lerp(0.96, 1.08, smoothstep(0.05, 0.9, froude))
            } else {
                let tall = lerp(0.985, 0.95, clamp(froude * 0.6, 0.0, 1.0));
                // Au pas, une colonne ne se plie pas pour garder de la portée : sa foulée est courte.
                let slack = column * (1.0 - smoothstep(0.25, 0.9, froude));
                if self.gait.is_fitted() {
                    tall.min(self.gait.low)
                } else {
                    lerp(tall.min(self.gait.low + 0.07), tall, slack)
                }
            };
            let mut goal = support.ground + height * crouch + breath - excess * 1.2;
            goal += lerp(vault, bounce, self.gait.run);
            goal -= (coil * 0.32 + self.bracing(plan)) * height;
            goal -= squat * if i == 0 { 0.08 } else { 0.16 } * height;
            goal = goal
                .min(ceiling)
                .max(support.ground + height * lerp(0.70, 0.52, coil));
            if let Some([_, high]) = laid {
                goal = lerp(goal, high, slide);
            }
            let blow = support.shock * ease(26.0, delta);
            support.shock -= blow;
            // L'amortisseur suit le sol : à vitesse de sol égale, le corps ne traîne pas derrière.
            let rest = goal + 2.0 * damping * support.ground_velocity / stiffness;
            let (off, rate) = spring.step(support.height - rest, support.velocity);
            support.height = rest + off;
            support.velocity = rate - blow;
            support.yaw = lerp(support.yaw, twist * 0.5 * 0.20, blend);
            lean *= 1.0 - slide;
            support.roll = lerp(support.roll, clamp(lean, -1.0, 1.0) * 0.085, blend);
            // Au repos, le poids passe lentement d'un côté à l'autre.
            let width = f64::from(plan.legs[girdle.legs[0]].contact.x.abs());
            let share = if i == 0 { 1.0 } else { 0.6 };
            let idle = self.lean * width * 0.30 * (1.0 - self.moving) * share;
            let mut sway = lean * width * 0.16 * (1.0 - 0.6 * self.gait.run) + idle;
            sway = lerp(sway, aside, self.over);
            if self.still > 0.0 {
                sway = clamp(sway, -room, room);
            }
            support.sway = lerp(support.sway, sway, blend);
            self.supports[i] = support;
        }
        self.advance_attitude(plan, motion, delta);
        self.steady_height = lerp(self.steady_height, self.mean_height(), ease(4.0, delta));
    }

    /// Au repos, le poids passe d'un côté à l'autre et y reste un moment, comme un animal debout. Un corps sans
    /// cou qui mange se tient d'aplomb : rien ne rattraperait ce que sa bouche y perd.
    fn shift_weight(&mut self, delta: f64) {
        let slow = self.time * 0.55 + 0.8 * (self.time * 0.23).sin();
        let mut goal = (3.0 * slow.sin()).tanh() * (1.0 - self.moving) * (1.0 - self.slide.share());
        if self.reach.steadies() && self.plan.neck.is_empty() {
            goal = 0.0;
        }
        self.lean = lerp(self.lean, goal, ease(2.2, delta));
    }

    fn advance_attitude(&mut self, plan: &BodyPlan, motion: &Motion, delta: f64) {
        // Pente et dévers lus sur les pieds, jamais sur le terrain directement.
        let (mut right, mut left, mut width) = (0.0, 0.0, 0.0);
        for (i, leg) in plan.legs.iter().enumerate() {
            let floor = self.floor_under(plan, i, motion);
            if leg.side > 0.0 {
                left += floor;
            } else {
                right += floor;
            }
            width += f64::from(leg.contact.x.abs()) * 2.0;
        }
        let tilt = if width > 0.0 {
            ((left - right) * 2.0).atan2(width)
        } else {
            0.0
        };
        self.ground_roll = lerp(self.ground_roll, clamp(tilt, -0.5, 0.5), ease(5.0, delta));
        let bank = (motion.speed * motion.turn_rate / GRAVITY).atan();
        let mut goal_roll = self.ground_roll * 0.42 - bank * 0.85;
        let mut goal_pitch = clamp(-motion.acceleration * 0.022, -0.09, 0.13);
        let last = self.supports.len() - 1;
        if last > 0 {
            let (rear, front) = (&plan.girdles[0], &plan.girdles[last]);
            let rest = front.stand - rear.stand;
            let rise = self.supports[last].height - self.supports[0].height - rest;
            goal_pitch -= rise.atan2(plan.footing());
        } else {
            // Un bipède se penche dans l'effort et hoche à chaque pas.
            goal_pitch +=
                0.10 * self.gait.run + 0.03 * (2.0 * TAU * self.gait.cycle).sin() * self.moving;
        }
        let slide = self.slide.share();
        if slide > 0.0 {
            let [pitch, roll] = self.slide_attitude(plan, motion);
            goal_pitch = lerp(goal_pitch, pitch + 0.070 * self.judder(1.0), slide);
            goal_roll = lerp(goal_roll, roll + 0.105 * self.judder(2.0), slide);
        }
        let w = 11.0 * (1.0 + 0.4 * slide) / plan.hip_height.sqrt();
        let spring = Spring::new(w, 0.7, delta);
        let (off, rate) = spring.step(self.pitch - goal_pitch, self.pitch_velocity);
        self.pitch = goal_pitch + off;
        self.pitch_velocity = rate;
        let (off, rate) = spring.step(self.roll - goal_roll, self.roll_velocity);
        self.roll = goal_roll + off;
        self.roll_velocity = rate;
        // Le corps se courbe dans le virage, comme un quadrupède qui tourne.
        let (first, last) = (plan.trunk[0], plan.trunk[plan.trunk.len() - 1]);
        let length = f64::from(plan.bones[last].tail.z) - f64::from(plan.bones[first].head.z);
        let curve = motion.turn_rate / motion.speed.max(0.9) * length;
        self.bend = lerp(self.bend, clamp(curve, -0.6, 0.6) * 0.6, ease(5.0, delta));
    }

    /// Tangage, cap et roulis du corps à la cote `z` du repos : les ceintures imposent, la colonne
    /// interpole.
    fn twist_at(&self, plan: &BodyPlan, z: f64) -> Vec3 {
        let count = self.supports.len();
        let (mut yaw, mut roll) = (self.supports[0].yaw, self.supports[0].roll);
        let mut along = 0.0;
        if count > 1 {
            let first = f64::from(plan.girdles[0].point.z);
            let last = f64::from(plan.girdles[count - 1].point.z);
            let (i, part) = between_girdles(plan, z as f32, count);
            let (a, b) = (&self.supports[i], &self.supports[i + 1]);
            let t = smoothstep(0.0, 1.0, part);
            yaw = lerp(a.yaw, b.yaw, t);
            roll = lerp(a.roll, b.roll, t);
            along = clamp((z - first) / (last - first), -0.4, 1.4) - 0.5;
        }
        let (cycle, gallop, moving) = (self.gait.cycle, self.gait.gallop, self.moving);
        // Au galop la colonne se ferme quand les postérieurs passent sous le corps, puis se
        // détend.
        let mut flex = gallop * 0.52 * (TAU * (cycle - 0.93)).cos() * moving;
        // Au pas, le dos ondule aussi de haut en bas : une vague par appui, de la croupe au
        // garrot.
        if count > 1 {
            let wave = (2.0 * TAU * cycle - along * 3.4).sin();
            flex += wave * 0.055 * moving * (1.0 - gallop) * 2.0;
        }
        yaw += (TAU * cycle - along * 3.0).sin() * 0.05 * moving * (1.0 - gallop);
        yaw += 0.07 * along * self.judder(3.0);
        // Dans l'eau, une onde de côté descend la colonne et grandit vers la queue.
        let wave = (TAU * self.stroke + along * 2.4).sin();
        yaw += self.wet * self.sinuous * 0.24 * (0.55 - 0.6 * along) * wave;
        vec3(along * flex, yaw + along * self.bend, roll)
    }

    pub(super) fn pose_spine(&mut self, plan: &BodyPlan, motion: &Motion) {
        // Galop : le corps bascule d'un train sur l'autre et s'élève quand plus aucun pied ne
        // porte.
        let (mut rock, mut soar) = (0.0, 0.0);
        if !self.flying {
            let turn = (TAU * (self.gait.cycle - 0.20)).cos();
            rock = -0.09 * self.gait.gallop * turn * self.moving;
            soar = self.gait.flight() * 0.10 * plan.hip_height * self.moving;
        }
        // Le corps monte quand les voiles descendent.
        let beat = motion.flap * (TAU * motion.beat).cos();
        soar -= 0.10 * plan.hip_height * self.wings.opened() * beat;
        for &i in &plan.trunk {
            let bone = &plan.bones[i];
            let middle = (f64::from(bone.head.z) + f64::from(bone.tail.z)) * 0.5;
            let twist = self.twist_at(plan, middle);
            let turned = about_up(motion.heading + f64::from(twist.y))
                * about_side(self.pitch + rock + f64::from(twist.x) - self.crested(plan, middle))
                * about_ahead(self.roll + f64::from(twist.z));
            let at = match bone.parent {
                Some(parent) if i != plan.trunk[0] => self.on_bone(plan, parent, bone.head),
                _ => Vec3::ZERO,
            };
            self.place(plan, i, turned, at);
        }
        let count = plan.girdles.len();
        let mut middle = Vec3::ZERO;
        let mut sway = 0.0;
        for (girdle, support) in plan.girdles.iter().zip(&self.supports) {
            middle += self.on_bone(plan, girdle.bone, girdle.point) / count as f32;
            sway += support.sway / count as f64;
        }
        let [x, z] = motion.position;
        let mut goal = Vec3::new(x, (self.mean_height() + soar) as f32, z);
        goal += about_up(motion.heading) * vec3(sway, 0.0, 0.0);
        for &i in &plan.trunk {
            self.pose[i].origin += goal - middle;
        }
    }

    /// Le bassin ne passe jamais sous le relief : lancé dans une pente raide ou contre une marche,
    /// le corps suit ses pieds avec un temps de retard. Un saut aussi peut rencontrer la pente ; ni la
    /// nage ni le vol ailé.
    pub(super) fn clear_ground(&mut self, plan: &BodyPlan, motion: &Motion, ground: &mut Ground) {
        if motion.afloat() || motion.flying {
            return;
        }
        let hips = self.pose[plan.trunk[0]].origin;
        let (under, _) = self.cast(plan, hips, ground);
        let lift = f64::from(under.y) + 0.1 * plan.hip_height - f64::from(hips.y);
        if lift > 0.0 {
            for &i in &plan.trunk {
                self.pose[i].origin.y += lift as f32;
            }
        }
    }

    /// Avant la première image calculée, tout ce que porte la colonne est à sa place de repos.
    pub(super) fn pose_rest(&mut self, plan: &BodyPlan) {
        for (i, bone) in plan.bones.iter().enumerate() {
            if let (Some(parent), false) = (bone.parent, plan.trunk.contains(&i)) {
                self.turned[i] = self.turned[parent];
                self.pose[i] = Frame {
                    origin: self.on_bone(plan, parent, bone.head),
                    basis: self.turned[i] * bone.rest.basis,
                };
            }
        }
    }

    /// Une patte portante ne s'étire pas et ne glisse pas : la ceinture descend un peu vers elle.
    /// Si cela ne suffit pas, le pied se lève tout de suite ; à l'arrêt, seulement s'il a le droit
    /// de se replacer et qu'aucun autre n'est en l'air.
    pub(super) fn relieve(&mut self, plan: &BodyPlan, motion: &Motion, walking: bool, delta: f64) {
        self.need.fill(0.0);
        // Lancé, une patte à bout de course décolle : le tronc ne plonge pas pour elle.
        let share = smoothstep(0.3, 1.5, self.gait.froude);
        let most_sink = if walking {
            lerp(0.11, 0.03, share)
        } else {
            REST_SINK
        };
        let cap = most_sink * plan.hip_height;
        let mut all_down = self.feet.iter().all(|foot| foot.planted);
        if !self.flying {
            for (i, leg) in plan.legs.iter().enumerate() {
                let mut foot = self.feet[i];
                if !foot.planted {
                    continue;
                }
                let hip = self.hip(plan, leg, &foot);
                let ankle = ankle(plan, leg, &foot, hip, ball(plan, leg, &foot));
                let most = (plan.bones[leg.upper].length + plan.bones[leg.lower].length) * 0.965;
                if distance(ankle, hip) <= most {
                    continue;
                }
                let flat = flat_length(hip - ankle);
                let high = (most * most - flat * flat).max(0.0).sqrt();
                let drop = f64::from(hip.y) - f64::from(ankle.y) - high;
                let taut = flat >= most || drop > cap;
                if taut
                    && !self.slide.on
                    && (walking || (all_down && self.may_resettle(plan, leg, &mut foot, motion)))
                {
                    foot.lift(Vec3::ZERO);
                    foot.rested = !walking;
                    all_down = false;
                } else {
                    self.need[leg.girdle] = self.need[leg.girdle].max(drop.min(cap) as f32);
                }
                self.feet[i] = foot;
            }
        }
        // Descente immédiate (le besoin grandit de lui-même sans à-coup), remontée douce.
        let fade = (-9.0 * delta).exp();
        for (sink, need) in self.sink.iter_mut().zip(&self.need) {
            *sink = f64::from(*need).max(f64::from(*sink) * fade) as f32;
        }
        // Abaisse le tronc, d'une ceinture à l'autre en interpolant.
        for &i in &plan.trunk {
            let mut drop = f64::from(self.sink[0]);
            if self.sink.len() > 1 {
                let (k, part) = between_girdles(plan, plan.bones[i].head.z, self.sink.len());
                drop = lerp(f64::from(self.sink[k]), f64::from(self.sink[k + 1]), part);
            }
            let origin = &mut self.pose[i].origin;
            origin.y = (f64::from(origin.y) - drop) as f32;
        }
    }
}
