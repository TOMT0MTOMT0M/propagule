//! Sans appui : pattes en l'air ou dans l'eau, tronc qui suit la trajectoire de la simulation.

use super::feet::{bend_rate, Foot};
use super::math::*;
use super::{quickened, BodyPlan, Ground, Leg, Motion, Rig};
use fast_surface_nets::glam::{Vec2, Vec3};
use std::f64::consts::{PI, TAU};

/// Au-dessus, en vol, les pattes ne cherchent plus le sol.
const AIRBORNE_HIPS: f64 = 3.0;
const LANDING_S: f64 = 0.6;
/// Part de sa portée où une patte qui rame tient son pied.
const PADDLE_REACH: f64 = 0.86;

impl Rig {
    /// Sans appui, le pied se place depuis la hanche : il suit le corps sans traîner derrière lui.
    /// Saut : la patte pousse jusqu'à l'extension, se replie, puis cherche le sol. Vol porté :
    /// elle traîne le long du ventre et ne sort que dans la dernière demi-seconde.
    pub(super) fn fly_feet(
        &mut self,
        plan: &BodyPlan,
        motion: &Motion,
        delta: f64,
        ground: &mut Ground,
    ) {
        let afloat = motion.afloat();
        let mut open;
        if motion.flying {
            let left = motion.altitude / (-motion.rise).max(0.05);
            open = 1.0 - smoothstep(0.16, 0.55, left);
            self.reach_out = lerp(self.reach_out, open, ease(14.0, delta));
            open = self.reach_out;
        } else {
            let fall = motion.height - motion.floor_height;
            let fast = (motion.rise * motion.rise + 19.62 * fall).max(0.0).sqrt();
            open = 1.0 - smoothstep(0.06, 0.26, (motion.rise + fast) / 9.81);
            if afloat {
                open = 0.0;
            }
            self.reach_out = 0.0;
        }
        self.swing_loose(plan, motion, delta);
        let trail = motion.flying || afloat;
        let w = quickened(if trail { 15.0 } else { 21.0 }, plan);
        let bend_w = bend_rate(plan);
        for (i, leg) in plan.legs.iter().enumerate() {
            let mut foot = self.feet[i];
            let hip = self.pose[leg.upper].origin;
            let pushing = motion.rise > self.able.jump_speed * 0.55;
            if foot.planted && foot.excess <= 0.0 && pushing {
                foot.bend(0.9, foot.curl, bend_w, delta);
                self.feet[i] = foot;
                continue;
            }
            if !foot.loose {
                foot.planted = false;
                foot.excess = 0.0;
                foot.loose = true;
                foot.hang = foot.spot - hip;
                foot.hang_rate = -self.velocity;
            }
            let mut goal;
            if trail {
                goal = self.loose_leg(plan, leg, motion, afloat, open);
                let share = if leg.girdle == 0 { 1.0 } else { 0.6 };
                goal += self.dangle * (leg.reach * (1.0 - open) * share) as f32;
            } else {
                goal = self.home(plan, leg, motion, lerp(-0.05, 0.06, open), 0.0) - hip;
                goal.y = (-plan.girdles[leg.girdle].stand * lerp(0.60, 0.94, open)) as f32;
            }
            for axis in 0..3 {
                let (at, rate) = settle(
                    f64::from(foot.hang[axis]),
                    f64::from(foot.hang_rate[axis]),
                    f64::from(goal[axis]),
                    w,
                    delta,
                );
                foot.hang[axis] = at as f32;
                foot.hang_rate[axis] = rate as f32;
            }
            foot.spot = hip + foot.hang;
            if afloat || high_above(plan, motion) {
                foot.goal = foot.spot;
                foot.goal_normal = Vec3::Y;
            } else {
                (foot.goal, foot.goal_normal) = self.cast(plan, foot.spot, ground);
                if foot.spot.y < foot.goal.y {
                    foot.spot.y = foot.goal.y;
                    foot.hang.y = foot.spot.y - hip.y;
                }
            }
            let tucked = 1.0 - open;
            let blend = ease(9.0, delta);
            foot.normal = unit(mix(foot.normal, Vec3::Y, blend));
            foot.yaw = lerp_angle(foot.yaw, motion.heading, ease(13.0, delta));
            let share = if trail { tucked as f32 } else { 0.0 };
            let body = Vec2::new(self.pitch as f32, self.roll as f32) * share;
            foot.tilt = mix2(foot.tilt, body, blend);
            if motion.flying {
                // Pied allongé vers l'arrière, dans le prolongement de la jambe.
                let curl = lerp(-0.25, 2.75, tucked);
                foot.bend(lerp(0.0, 1.35, tucked), curl, bend_w, delta);
            } else if afloat {
                self.paddle_foot(leg, &mut foot, bend_w, delta);
            } else {
                foot.bend(0.8 * tucked, 0.9 * tucked, bend_w, delta);
            }
            foot.load = lerp(foot.load, 0.0, ease(14.0, delta));
            self.feet[i] = foot;
        }
    }

    /// Ce que les à-coups du corps donnent aux pattes libres, en part de leur longueur : elles
    /// restent en arrière quand il accélère, descendent quand il monte.
    fn swing_loose(&mut self, plan: &BodyPlan, motion: &Motion, delta: f64) {
        let whole = Vec3::new(self.velocity.x, motion.rise as f32, self.velocity.z);
        let mut push = limit((whole - self.last_velocity) / delta as f32, 14.0);
        self.last_velocity = whole;
        // Chaque battement secoue aussi le tronc.
        push.y += (5.0 * self.wings.opened() * motion.flap * (TAU * motion.beat).cos()) as f32;
        let w = 8.0 / plan.hip_height.sqrt();
        let hung = -push * 0.55 / (w * w) as f32;
        let spring = Spring::new(w, 0.35, delta);
        let (off, rate) = spring.step3(self.dangle - hung, self.dangle_rate);
        self.dangle = limit(hung + off, 0.12);
        self.dangle_rate = rate;
    }

    /// Patte sans appui, depuis la hanche : traînée sous le ventre en vol, elle rame dans l'eau.
    fn loose_leg(
        &self,
        plan: &BodyPlan,
        leg: &Leg,
        motion: &Motion,
        afloat: bool,
        open: f64,
    ) -> Vec3 {
        let stand = plan.girdles[leg.girdle].stand;
        let out = f64::from(leg.contact.x) - f64::from(plan.bones[leg.upper].head.x);
        let local = if afloat {
            let phase = self.paddle_phase(leg);
            if self.sinuous < 0.5 {
                // La rame pousse en arrière patte basse et ouverte, puis revient pliée.
                let back = phase.sin().max(0.0) - 0.75 * (-phase.sin()).max(0.0);
                vec3(
                    out + 0.05 * stand,
                    -paddle_depth(leg, motion, stand, out) - 0.18 * back * stand,
                    0.04 * stand + 0.40 * phase.cos() * stand,
                )
            } else {
                // Qui nage de la queue range ses pattes le long du corps ; elles frémissent.
                // Presque tendues et plus basses que la hanche : pliées, leurs genoux sortiraient de
                // l'eau.
                let high = -0.30 * stand + 0.05 * phase.cos() * stand;
                vec3(out * 0.45, high, -0.90 * leg.reach)
            }
        } else if leg.girdle > 0 {
            // Antérieurs couchés contre la poitrine.
            vec3(out * 0.60, -0.30 * leg.reach, -0.64 * leg.reach)
        } else {
            // Postérieurs presque allongés sous la queue.
            vec3(out * 0.35, -0.14 * leg.reach, -0.80 * leg.reach)
        };
        let body = about_side(self.pitch) * about_ahead(self.roll);
        let reaching = vec3(out, -0.92 * stand, 0.20 * stand);
        let mut turned = mix(body * local, reaching, open);
        // Du ventre vers l'avant, le pied passe par le bas, en arc.
        turned.y = (f64::from(turned.y) - 0.10 * stand * (PI * open).sin()) as f32;
        about_up(motion.heading) * turned
    }

    /// Phase de rame d'une patte : de 0 à PI elle pousse, puis elle revient.
    fn paddle_phase(&self, leg: &Leg) -> f64 {
        let across = if leg.side > 0.0 { 0.5 } else { 0.0 };
        TAU * (self.stroke * 1.2 + across + 0.25 * leg.girdle as f64)
    }

    /// Pied à plat contre l'eau quand il pousse, replié quand il revient ; allongé s'il ne rame
    /// pas.
    fn paddle_foot(&self, leg: &Leg, foot: &mut Foot, w: f64, delta: f64) {
        if self.sinuous > 0.5 {
            foot.bend(1.35, 2.75, w, delta);
            return;
        }
        let push = 0.5 + 0.5 * self.paddle_phase(leg).sin();
        foot.bend(lerp(0.95, 0.35, push), lerp(1.7, 0.5, push), w, delta);
    }

    /// Le corps suit la parabole de la simulation ; les ceintures finissent de s'étendre.
    pub(super) fn fly_supports(&mut self, plan: &BodyPlan, motion: &Motion, delta: f64) {
        let spring = Spring::new(13.0, 0.77, delta);
        for (support, girdle) in self.supports.iter_mut().zip(&plan.girdles) {
            let goal = motion.height + girdle.stand;
            let (off, rate) = spring.step(support.height - goal, support.velocity - motion.rise);
            support.height = goal + off;
            support.velocity = rate + motion.rise;
            support.ground = motion.height;
            support.ground_velocity = 0.0;
            support.yaw = lerp(support.yaw, 0.0, ease(6.0, delta));
            support.roll = lerp(support.roll, 0.0, ease(6.0, delta));
        }
        let mut goal_pitch = clamp(-motion.rise * 0.085, -0.34, 0.26);
        let mut goal_roll = 0.0;
        if motion.flying {
            goal_pitch = -motion.pitch;
            goal_roll = -motion.bank;
        } else if motion.afloat() {
            goal_pitch = -motion.pitch + 0.03 * (TAU * self.stroke).sin();
            goal_roll = clamp(-motion.turn_rate * 0.4, -0.7, 0.7);
        }
        let bend = clamp(motion.turn_rate * 0.45, -0.6, 0.6) * self.wet;
        self.bend = lerp(self.bend, bend, ease(5.0, delta));
        let nod = Spring::new(8.0 / plan.hip_height.sqrt(), 0.8, delta);
        let (off, rate) = nod.step(self.pitch - goal_pitch, self.pitch_velocity);
        self.pitch = goal_pitch + off;
        self.pitch_velocity = rate;
        let quick = if motion.flying { 9.0 } else { 4.0 };
        self.roll = lerp(self.roll, goal_roll, ease(quick, delta));
        self.steady_height = lerp(self.steady_height, self.mean_height(), ease(9.0, delta));
    }
}

/// À quelle profondeur sous la hanche le pied rame. Une patte étalée, bien plus longue que le corps
/// n'est haut, s'étend sous le corps au lieu d'arquer le genou hors de l'eau, mais jamais dans le
/// fond.
fn paddle_depth(leg: &Leg, motion: &Motion, stand: f64, out: f64) -> f64 {
    let free = (motion.height - motion.floor_height).max(0.0);
    let long = PADDLE_REACH * leg.reach;
    let low = (long * long - out * out).max(0.0).sqrt();
    low.clamp(0.66 * stand, 0.66 * stand + free)
}

/// En vol, le sol est hors de portée des pattes : plus de `AIRBORNE_HIPS` hauteurs de hanche, et
/// encore plus de `LANDING_S` secondes avant de le toucher.
fn high_above(plan: &BodyPlan, motion: &Motion) -> bool {
    motion.flying
        && motion.altitude > AIRBORNE_HIPS * plan.hip_height
        && motion.altitude > LANDING_S * -motion.rise
}
