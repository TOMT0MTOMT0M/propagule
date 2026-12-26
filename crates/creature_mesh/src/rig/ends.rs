//! Les bouts de la colonne : queue qui traîne son inertie, cou et tête qui tiennent leur cible.

use super::math::*;
use super::{quickened, BodyPlan, Motion, Rig, Whim};
use fast_surface_nets::glam::{Vec2, Vec3};
use std::f64::consts::{PI, TAU};

const HEAD_YAW: f64 = 1.25;
/// Part du regard que garde le bout du tronc d'un corps à mât.
const MAST_BODY_SHARE: f32 = 0.12;
/// Cou relevé d'où la nuque du nageur suit tout à fait le tronc penché, en radians.
const CREST_FULL: f64 = 0.1;

impl Rig {
    pub(super) fn pose_tail(&mut self, plan: &BodyPlan, motion: &Motion, delta: f64) {
        let floor = if motion.flying {
            motion.floor_height
        } else if motion.afloat() {
            f64::NEG_INFINITY
        } else {
            self.supports[0].ground
        };
        let borne = self.wet.max(self.soaring);
        let root = self.pose[plan.trunk[0]].origin;
        let rise = (f64::from(root.y) - f64::from(self.tail_root.y)) / delta;
        self.velocity.y = lerp(f64::from(self.velocity.y), rise, ease(20.0, delta)) as f32;
        self.tail_root = root;
        // La queue vise un port propre au corps, et non la suite de chaque vertèbre précédente :
        // les écarts ne se cumulent pas (ni crochet ni plongeon). Elle fait balancier : la croupe
        // bascule, elle ne suit que d'un cinquième.
        let cycle = self.gait.cycle;
        let beat =
            (TAU * (cycle - 0.55)).cos() * self.gait.gallop + 0.25 * (2.0 * TAU * cycle).sin();
        let ahead = self.turned[plan.trunk[0]].z_axis;
        let mut carry = about_up(f64::from(ahead.x).atan2(f64::from(ahead.z)))
            * about_side(lerp(0.2, 0.9, borne) * self.pitch + 0.10 * beat * self.moving);
        let slide = self.slide.share();
        if slide > 0.0 {
            carry = slerp_basis(carry, self.slide_tail(plan, motion), slide);
        }
        let (time, calm) = (self.time, (1.0 - self.moving) * (1.0 - slide));
        // Au repos, la queue fouette par moments.
        let flick = (time * 0.53).sin().max(0.0).powi(14) * calm;
        let mut before = Vec3::ZERO;
        for (k, &i) in plan.tail.iter().enumerate() {
            let bone = &plan.bones[i];
            let Some(parent) = bone.parent else {
                continue;
            };
            let rank = k as f64;
            let along = (rank + 1.0) / plan.tail.len() as f64;
            let from = self.on_bone(plan, parent, bone.head);
            let mut sway = -self.supports[0].yaw * 0.55 * (PI * along).sin();
            sway += (time * 0.8 - rank * 0.55).sin() * 0.05 * along - self.bend * 0.5 * along;
            let lazy = (time * 0.61).sin() + 0.6 * (time * 1.37 - rank * 0.4).sin();
            sway += lazy * 0.10 * along * calm * (1.0 - borne);
            sway += (time * 9.0 - rank * 0.8).sin() * 0.22 * along * flick;
            let wave = (TAU * self.stroke - 1.5 - rank * 0.7).sin();
            sway += self.wet * self.sinuous * 0.62 * along * wave;
            sway += self.slide_lash(motion, rank, along);
            let aim = unit(carry * about_up(sway) * bone.direction);
            let goal = from + aim * bone.length as f32;
            let w = quickened(lerp(18.0, 9.0, along), plan);
            // Repère qui avance avec le corps : la queue traîne son inertie, pas la vitesse.
            let drift = self.tail_velocity[k] - self.velocity;
            let off = self.tail_at[k] + self.velocity * delta as f32 - goal;
            let mut at = goal + Spring::new(w, 1.0, delta).step3(off, drift).0;
            let mut floor = floor;
            if slide > 0.0 {
                let [x, z] = motion.position;
                let hill = self.slide.floor(Vec2::new(at.x - x, at.z - z));
                floor = lerp(floor, hill, slide);
            }
            at.y = f64::from(at.y).max(floor + bone.radius_tail * 1.2) as f32;
            let mut free = unit(at - from);
            // Limites d'angle : autour du port voulu, puis d'une vertèbre à la suivante.
            let most = lerp(0.10, 0.34, along);
            let fold = angle_between(aim, free);
            if fold > most {
                free = slerp(aim, free, most / fold);
            }
            let rump = unit(self.turned[parent] * bone.direction);
            if k > 0 {
                let bend = angle_between(before, free);
                let supple = lerp(0.14, 0.34, self.wet);
                if bend > supple {
                    free = slerp(before, free, supple / bend);
                }
            } else {
                // La base part de la croupe, sans coude.
                free = slerp(rump, free, 0.6);
            }
            before = free;
            at = from + free * bone.length as f32;
            self.tail_velocity[k] = (at - self.tail_at[k]) / delta as f32;
            self.tail_at[k] = at;
            let turned = arc(rump, free) * self.turned[parent];
            self.place(plan, i, turned, from);
        }
    }

    fn advance_gaze(
        &mut self,
        plan: &BodyPlan,
        motion: &Motion,
        from: Vec3,
        look: Option<Vec3>,
        delta: f64,
        whim: &mut dyn Whim,
    ) {
        let mut goal = Vec2::new(clamp(motion.turn_rate * 0.45, -0.7, 0.7) as f32, 0.0);
        if let Some(target) = look {
            let to = target - from;
            let toward = f64::from(to.x).atan2(f64::from(to.z)) - motion.heading;
            let yaw = wrap(toward, -PI, PI);
            if yaw.abs() < 2.2 {
                let up = f64::from(to.y).atan2(flat_length(to));
                let seen = Vec2::new(
                    clamp(yaw, -HEAD_YAW, HEAD_YAW) as f32,
                    clamp(up, -0.6, 0.5) as f32,
                );
                goal = mix2(goal, seen, 1.0 - 0.6 * self.gait.run);
            }
        }
        // Au calme, la tête va d'un point à un autre par petites saccades, avec des pauses.
        self.glance_left -= delta;
        if self.glance_left < 0.0 {
            let glance = whim.glance();
            self.glance_left = glance.pause;
            self.glance = Vec2::from(glance.to);
        }
        let borne = self.wet.max(self.soaring);
        let slide = self.slide.share();
        if slide > 0.0 {
            goal = mix2(goal, self.slide_gaze(motion), 0.9 * slide);
        }
        let calm = (1.0 - self.moving) * (1.0 - slide);
        goal += self.glance * calm as f32 * (1.0 - borne) as f32;
        goal.x = clamp(f64::from(goal.x), -HEAD_YAW, HEAD_YAW) as f32;
        // Le regard tient sa cible puis saute : la tête ne suit pas les petits écarts.
        if f64::from(goal.distance(self.gaze_goal)) > 0.14 {
            self.gaze_goal = goal;
        }
        self.gaze_goal = mix2(self.gaze_goal, goal, ease(0.8, delta));
        let w = lerp(12.5, 7.5, self.moving) / plan.hip_height.sqrt();
        let spring = Spring::new(w, 0.85, delta);
        let (off, rate) = spring.step2(self.gaze - self.gaze_goal, self.gaze_velocity);
        self.gaze = self.gaze_goal + off;
        self.gaze_velocity = rate;
    }

    pub(super) fn pose_head(
        &mut self,
        plan: &BodyPlan,
        motion: &Motion,
        look: Option<Vec3>,
        delta: f64,
        whim: &mut dyn Whim,
    ) {
        let skull = &plan.bones[plan.head];
        let chest = plan.trunk[plan.trunk.len() - 1];
        let root = self.on_bone(plan, chest, plan.bones[chest].tail);
        let mast = plan.mast.map(|i| &plan.bones[i]);
        let from = match mast.and_then(|m| m.parent.map(|p| (m, p))) {
            Some((mast, parent)) => self.on_bone(plan, parent, mast.tail),
            None => root,
        };
        self.advance_gaze(plan, motion, from, look, delta, whim);
        // Avec un mât, le bout du tronc n'est pas une tête : il ne pivote presque pas.
        let look = self.gaze * if mast.is_some() { MAST_BODY_SHARE } else { 1.0 };
        // À bout de souffle, le cou tombe et la tête hoche au rythme du halètement.
        let spent = clamp((0.85 - motion.breath) / 0.6, 0.0, 1.0);
        self.gasp = lerp(self.gasp, spent, ease(3.0, delta));
        if !plan.neck.is_empty() {
            self.pose_neck(plan, motion, root, chest, look);
        }
        let at = self.on_bone(plan, skull.parent.unwrap_or(chest), skull.head);
        // La tête garde son assiette dans le monde : ni le tangage ni le roulis du corps n'y
        // arrivent.
        let slide = self.slide.share();
        let nod = -f64::from(look.y)
            + self.pitch * lerp(0.15, 0.6, self.wet.max(self.soaring).max(slide))
            // Dos à la pente, la tête s'aligne sur le versant.
            + 0.35 * self.pitch.min(0.0) * slide
            + self.gasp * (0.16 + 0.09 * (self.time * 9.0).sin());
        // Au calme, la tête se penche de temps en temps, comme pour écouter.
        let listen = (self.time * 0.29).sin().powi(7) * 0.30 * (1.0 - self.moving) * (1.0 - slide);
        let steady = about_up(motion.heading + f64::from(look.x))
            * about_side(nod)
            * about_ahead(self.roll * 0.25 - f64::from(look.x) * 0.10 + listen);
        self.place(plan, plan.head, steady, at);
    }

    fn pose_neck(
        &mut self,
        plan: &BodyPlan,
        motion: &Motion,
        root: Vec3,
        chest: usize,
        look: Vec2,
    ) {
        let rest_root = plan.bones[chest].tail;
        let arm = plan.bones[plan.head].head - rest_root;
        let reach = length(arm);
        // Position voulue de la nuque : celle du corps sans ses secousses, un peu tournée vers la
        // cible.
        // Un nageur en surface porte la tête : le cou se relève, et le garrot est celui du tronc penché.
        let risen = (self.crest / CREST_FULL).min(1.0);
        let [x, z] = motion.position;
        let ahead = rest_root - plan.center;
        let calm = Vec3::new(x, self.steady_height as f32, z)
            + about_up(motion.heading)
                * (about_side(self.pitch * risen) * Vec3::new(0.0, ahead.y, ahead.z));
        let (yaw, up) = (f64::from(look.x), f64::from(look.y));
        let lowered = about_side(0.28 * self.gait.run - up * 0.35 + 0.22 * self.gasp - self.crest);
        let mut frame = about_up(motion.heading + yaw * 0.45) * lowered;
        let mut stable = calm + frame * arm;
        let slide = self.slide.share();
        if slide > 0.0 {
            // Le cou suit le tronc couché, un peu relevé vers l'aval, couché vers la prise à l'amont.
            let raise =
                0.55 * smoothstep(0.0, 0.6, -self.pitch) - 0.22 * smoothstep(0.0, 0.4, self.pitch);
            frame = slerp_basis(frame, self.turned[chest] * about_side(raise), slide);
            stable = mix(stable, root + frame * arm, slide);
        }
        let rigid = root + self.turned[chest] * about_side(-self.crest) * arm;
        // La nuque reste à portée du garrot : au saut, la tête part avec le corps.
        let slack = reach * lerp(0.30, 0.48, self.gait.gallop);
        let line = rigid + limit((stable - rigid) * 0.78, slack) - root;
        // Un cou se tend ou s'incline, il ne se tasse pas.
        let goal = root + unit(line) * clamp(length(line), reach * 0.94, reach) as f32;
        // FABRIK sur la chaîne du cou, reparti de la pose rigide à chaque image : déterministe.
        let mut points = std::mem::take(&mut self.neck);
        points.clear();
        points.push(root);
        let bone = |k: usize| &plan.bones[plan.neck[k]];
        for k in 0..plan.neck.len() {
            points.push(root + frame * (bone(k).tail - rest_root));
        }
        let last = points.len() - 1;
        for _ in 0..4 {
            points[last] = goal;
            for k in (0..last).rev() {
                let way = unit(points[k] - points[k + 1]);
                points[k] = points[k + 1] + way * bone(k).length as f32;
            }
            points[0] = root;
            for k in 1..=last {
                let way = unit(points[k] - points[k - 1]);
                points[k] = points[k - 1] + way * bone(k - 1).length as f32;
            }
        }
        for (k, &i) in plan.neck.iter().enumerate() {
            self.aim(plan, i, [points[k], points[k + 1]], frame.y_axis, Vec3::Y);
        }
        self.neck = points;
    }
}
