//! Les pieds au sol : où chacun se pose, quand il part, l'arc de son pas.

use super::gait::{farthest, GRAVITY};
use super::math::*;
use super::slide::Skid;
use super::{quickened, BodyPlan, Footfall, Ground, Leg, Motion, Rig};
use fast_surface_nets::glam::{Vec2, Vec3};
use std::f64::consts::PI;

/// Pli du genou, en radians, sous lequel une patte restée en arrière quitte le sol.
const TOE_OFF: f64 = 0.60;
/// Bête redressée : de combien on prévoit ce pli, en secondes. Compté en images, le pied partait d'autant plus tôt que le
/// jeu était lent, et manquait des appuis.
const TAUT_AHEAD: f64 = 1.0 / 120.0;
/// Patte au repos, en parts de sa longueur : écart à sa place qui la fait repartir, puis écart à
/// ce qu'elle peut atteindre sous lequel elle est arrivée ; le corps qui bouge d'autant la libère.
const REST_FROM: f64 = 0.10;
const REST_TO: f64 = 0.05;
/// Vrai pas ([`Footfall`]) : chemin parcouru, en part de la foulée, et vitesse, en part de
/// racine(g x hauteur). En dessous, c'est un recalage : ni son, ni trace.
const STEP_WAY: f64 = 0.20;
const STEP_IMPACT: f64 = 0.07;

#[derive(Clone, Copy, Debug)]
pub struct Foot {
    pub planted: bool,
    /// Point d'appui sous l'articulation des doigts, fixe dans le monde tant que la patte porte.
    pub spot: Vec3,
    pub normal: Vec3,
    pub yaw: f64,
    /// Poids porté, de 0 à 1.
    pub load: f64,
    pub(super) from: Vec3,
    pub(super) goal: Vec3,
    pub(super) goal_normal: Vec3,
    pub(super) progress: f64,
    /// Hauteur de l'obstacle à passer ; -inf : pas encore sondée.
    pub(super) clearance: f64,
    pub(super) heel: f64,
    pub(super) curl: f64,
    pub(super) heel_rate: f64,
    pub(super) curl_rate: f64,
    pub(super) excess: f64,
    pub(super) contact: Vec3,
    /// Vitesse du pied au départ du pas, puis sol survolé, lissé.
    pub(super) launch: Vec3,
    pub(super) level: f64,
    /// Durée imposée du pas de réception ; 0 pour un pas ordinaire.
    pub(super) brief: f64,
    /// Déjà replacée depuis l'arrêt : elle ne repart plus tant que le corps n'a pas bougé.
    pub(super) rested: bool,
    /// Sans appui : place du pied depuis la hanche, sa vitesse, inclinaison avec le corps.
    pub(super) loose: bool,
    pub(super) hang: Vec3,
    pub(super) hang_rate: Vec3,
    pub(super) tilt: Vec2,
    /// Pli du genou (0 : tendu) et sa vitesse, puis les mêmes à l'instant du lever.
    pub(super) flex: f64,
    pub(super) flex_rate: f64,
    pub(super) flex_from: f64,
    pub(super) flex_push: f64,
    pub(super) duration: f64,
    /// Ce que dure ce pas, en part d'un pas ordinaire : plus d'un quand le pied a quitté le sol avant l'heure.
    pub(super) stretch: f64,
    /// Écart qui garde le pied levé hors du tronc, lissé.
    pub(super) aside: Vec3,
    /// Sol à dégager sous le pied levé.
    pub(super) clear: f64,
    /// Place écartée pour une prise basse (x, z depuis le corps) ; aucune : la place ordinaire.
    pub(super) spread: Option<Vec2>,
    /// Part, lissée, dont cette patte est tenue écartée.
    pub(super) open: f64,
    pub(super) skid: Skid,
    /// Côté où pointe le genou, dans le repère de l'os du tronc qui porte la patte.
    pub(super) knee: Vec3,
}

impl Default for Foot {
    fn default() -> Self {
        Self {
            planted: true,
            spot: Vec3::ZERO,
            normal: Vec3::Y,
            yaw: 0.0,
            load: 1.0,
            from: Vec3::ZERO,
            goal: Vec3::ZERO,
            goal_normal: Vec3::Y,
            progress: 0.0,
            clearance: 0.0,
            heel: 0.0,
            curl: 0.0,
            heel_rate: 0.0,
            curl_rate: 0.0,
            excess: 0.0,
            contact: Vec3::ZERO,
            launch: Vec3::ZERO,
            level: 0.0,
            brief: 0.0,
            rested: false,
            loose: false,
            hang: Vec3::ZERO,
            hang_rate: Vec3::ZERO,
            tilt: Vec2::ZERO,
            flex: 0.0,
            flex_rate: 0.0,
            flex_from: 0.0,
            flex_push: 0.0,
            duration: 0.3,
            stretch: 1.0,
            aside: Vec3::ZERO,
            clear: 0.0,
            spread: None,
            open: 0.0,
            skid: Skid::default(),
            knee: Vec3::ZERO,
        }
    }
}

impl Foot {
    /// Décale ce qui est une place du monde. Sans `..` : un champ neuf doit dire ici ce qu'il est.
    pub(super) fn shift(&mut self, by: Vec3) {
        let Self {
            planted: _,
            spot,
            normal: _,
            yaw: _,
            load: _,
            from,
            goal,
            goal_normal: _,
            progress: _,
            clearance: _,
            heel: _,
            curl: _,
            heel_rate: _,
            curl_rate: _,
            excess: _,
            contact,
            launch: _,
            level,
            brief: _,
            rested: _,
            loose: _,
            hang: _,
            hang_rate: _,
            tilt: _,
            flex: _,
            flex_rate: _,
            flex_from: _,
            flex_push: _,
            duration: _,
            stretch: _,
            aside: _,
            clear,
            spread: _,
            open: _,
            skid,
            knee: _,
        } = self;
        for place in [spot, from, goal, contact] {
            *place += by;
        }
        *level += f64::from(by.y);
        *clear += f64::from(by.y);
        skid.shift(by);
    }

    /// Où est son sol : sous l'appui, sinon là où il va se poser.
    pub(super) fn floor(&self) -> f64 {
        f64::from(if self.planted {
            self.spot.y
        } else {
            self.goal.y
        })
    }

    pub(super) fn lift(&mut self, launch: Vec3) {
        self.planted = false;
        self.loose = false;
        self.from = self.spot;
        self.launch = launch;
        self.level = f64::from(self.spot.y);
        self.progress = 0.0;
        self.clearance = f64::NEG_INFINITY;
        self.excess = 0.0;
        self.flex_from = self.flex;
        self.flex_push = clamp(self.flex_rate, -9.0, 9.0);
    }

    pub(super) fn bend(&mut self, heel: f64, curl: f64, w: f64, delta: f64) {
        (self.heel, self.heel_rate) = settle(self.heel, self.heel_rate, heel, w, delta);
        (self.curl, self.curl_rate) = settle(self.curl, self.curl_rate, curl, w, delta);
    }
}

pub(super) fn bend_rate(plan: &BodyPlan) -> f64 {
    quickened(34.0, plan)
}

/// Durée d'un replacement à l'arrêt.
fn rest_step(plan: &BodyPlan) -> f64 {
    0.42 * plan.hip_height.sqrt()
}

/// Secondes après l'arrêt où les pattes finissent de se replacer, une à une : le temps que chacune
/// fasse son pas, après celle qui était en l'air. Ensuite, plus aucune ne bouge.
fn rest_window(plan: &BodyPlan) -> f64 {
    rest_step(plan) * (plan.legs.len() + 1) as f64
}

/// Un rayon vers le sol part d'autant au-dessus du corps et finit d'autant au-dessous, en mètres :
/// plus que tout relief. En l'air, il s'arrête à portée de pattes. Même valeur dans `rig.gd`.
const CAST_REACH: f64 = 100.0;
/// D'où partent les premiers rayons d'un corps qui n'a pas encore de hauteur (m), et portée, dans
/// les deux sens, de celui qui cherche le sol quand ils le manquent : plus que tout relief du monde.
pub(super) const BIRTH_TOP: f64 = 40.0;
const SKY_REACH: f64 = 9_000.0;

/// Course d'un pied dressé en l'air. Il part de l'arrêt et y revient ; plus la foulée est longue,
/// plus il dépasse la hanche en route : lancé, ses rampes sont brèves (part du pas), et il ne
/// s'écarte guère plus que son appui (en demi-appuis).
const RAMP: f64 = 0.16;
const ASTRIDE: f64 = 1.25;

/// De 0 à 1 à vitesse constante, sauf une rampe de `ramp` à chaque bout.
fn fetch(t: f64, ramp: f64) -> f64 {
    let rise = |t: f64| {
        if t < ramp {
            t * t / (2.0 * ramp * (1.0 - ramp))
        } else {
            (t - 0.5 * ramp) / (1.0 - ramp)
        }
    };
    if t < 0.5 {
        rise(t)
    } else {
        1.0 - rise(1.0 - t)
    }
}

impl Rig {
    /// Où la patte voudrait se poser, `ahead` secondes plus tard, pour un appui de durée
    /// `stance`.
    pub(super) fn home(
        &self,
        plan: &BodyPlan,
        leg: &Leg,
        motion: &Motion,
        ahead: f64,
        stance: f64,
    ) -> Vec3 {
        let time = ahead + stance * 0.5;
        let mut local = leg.contact - plan.center;
        // Lancé, un corps haut sur pattes ramène ses appuis sous lui.
        if leg.metapod.is_some() {
            local.x = (f64::from(local.x) * lerp(1.0, 0.78, self.gait.run)) as f32;
        }
        // Au galop, les postérieurs se posent loin sous le ventre, les antérieurs loin devant.
        let throw = if leg.girdle == 0 { 0.28 } else { 0.12 };
        let throw = (throw * plan.hip_height).min(self.gait.room(leg.girdle));
        local.z = (f64::from(local.z) + self.gait.gallop * throw) as f32;
        if self.gait.is_fitted() {
            // En marche, l'appui se centre sous la hanche : la patte balaie autant devant que derrière.
            let ahead = f64::from(leg.contact.z - plan.bones[leg.upper].head.z);
            local.z = (f64::from(local.z) - ahead * self.gait.centred) as f32;
        }
        let yaw = motion.heading + motion.turn_rate * time;
        let middle = motion.heading + motion.turn_rate * time * 0.5;
        let travel = vec3(middle.sin(), 0.0, middle.cos()) * motion.speed as f32 * time as f32;
        let step = self.reach.step * time as f32;
        let travel = travel + Vec3::new(step.x, 0.0, step.y);
        let [x, z] = motion.position;
        Vec3::new(x, 0.0, z) + travel + about_up(yaw) * Vec3::new(local.x, 0.0, local.z)
    }

    /// [`Self::home`], ou la place écartée qu'une prise basse donne à ce pied.
    fn place_for(
        &self,
        plan: &BodyPlan,
        leg: &Leg,
        foot: &Foot,
        motion: &Motion,
        times: [f64; 2],
    ) -> Vec3 {
        let Some(spread) = foot.spread else {
            return self.home(plan, leg, motion, times[0], times[1]);
        };
        let [x, z] = motion.position;
        Vec3::new(x, 0.0, z) + about_up(motion.heading) * Vec3::new(spread.x, 0.0, spread.y)
    }

    /// Sol sous `at` : point et normale.
    pub(super) fn cast(&self, plan: &BodyPlan, at: Vec3, ground: &mut Ground) -> (Vec3, Vec3) {
        self.cast_from(plan, at, self.mean_height(), ground).0
    }

    /// Hauteur du sol sous le corps, si loin qu'il soit.
    pub(super) fn find_ground(motion: &Motion, ground: &mut Ground) -> Option<f64> {
        let [x, z] = motion.position;
        let from = Vec3::new(x, (BIRTH_TOP + SKY_REACH) as f32, z);
        let to = Vec3::new(x, (BIRTH_TOP - SKY_REACH) as f32, z);
        ground(from, to).map(|(point, _)| f64::from(point.y))
    }

    /// Sol sous `at`, cherché autour de la hauteur `top` ; faux si le rayon n'a rien touché.
    pub(super) fn cast_from(
        &self,
        plan: &BodyPlan,
        at: Vec3,
        top: f64,
        ground: &mut Ground,
    ) -> ((Vec3, Vec3), bool) {
        let from = Vec3::new(at.x, (top + CAST_REACH) as f32, at.z);
        let deep = if self.flying {
            4.0 * plan.hip_height
        } else {
            CAST_REACH
        };
        let to = Vec3::new(at.x, (top - deep) as f32, at.z);
        let hit = ground(from, to);
        let found = match hit {
            // Un rayon parti de l'intérieur d'un volume rend une normale nulle : on la remplace.
            Some((point, normal)) if normal.length_squared() > 0.5 => (point, normal),
            Some((point, _)) => (point, Vec3::Y),
            None => (
                Vec3::new(at.x, (top - plan.hip_height) as f32, at.z),
                Vec3::Y,
            ),
        };
        (found, hit.is_some())
    }

    /// Normale moyenne du sol sous les pieds.
    pub(super) fn normals(&self) -> Vec3 {
        unit(self.feet.iter().map(|foot| foot.normal).sum())
    }

    pub(super) fn ground_under(&self, plan: &BodyPlan, girdle: usize, motion: &Motion) -> f64 {
        let legs = &plan.girdles[girdle].legs;
        let share = |i: &usize| self.floor_under(plan, *i, motion) / legs.len() as f64;
        legs.iter().map(share).sum()
    }

    /// Sol que cette patte connaît, sous sa hanche. En marche sur une pente, un pied se pose loin
    /// devant, donc plus bas ou plus haut : le tronc ne doit pas y aller d'avance.
    pub(super) fn floor_under(&self, plan: &BodyPlan, index: usize, motion: &Motion) -> f64 {
        let foot = &self.feet[index];
        let floor = foot.floor();
        if !self.gait.is_fitted() {
            return floor;
        }
        let hip = self.motor_point(motion, plan.bones[plan.legs[index].upper].head);
        let below = if foot.planted {
            f64::from(foot.spot.y + climb(foot.normal, hip - foot.spot))
        } else {
            let way = foot.goal - foot.from;
            let flat = f64::from(way.x * way.x + way.z * way.z).max(1e-6);
            let off = hip - foot.from;
            let at = f64::from(off.x * way.x + off.z * way.z) / flat;
            let [from, goal] = [foot.from.y, foot.goal.y].map(f64::from);
            lerp(from, goal, clamp(at, 0.0, 1.0))
        };
        lerp(floor, below, self.gait.centred)
    }

    pub(super) fn advance_feet(
        &mut self,
        plan: &BodyPlan,
        motion: &Motion,
        walking: bool,
        delta: f64,
        ground: &mut Ground,
    ) {
        self.watch_rest(plan, motion, walking || self.slide.on, delta);
        if self.flying {
            self.fly_feet(plan, motion, delta, ground);
            return;
        }
        if self.slide.on {
            self.skid_feet(plan, motion, delta, ground);
            return;
        }
        let swing = if walking {
            self.gait.swing_time()
        } else {
            rest_step(plan)
        };
        let scale = plan.hip_height.min(1.0);
        let duty = self.gait.duty;
        // Pied posé un peu tôt : il passe derrière la hanche bien avant la fin de l'appui.
        let soon = if self.gait.is_fitted() { 0.2 } else { 0.55 };
        let settled = |foot: &Foot| foot.planted && foot.skid.wait <= 0.0;
        let all_down = self.feet.iter().all(settled);
        let stray = if !walking && all_down {
            self.most_astray(plan, motion, scale)
        } else {
            None
        };
        for (i, leg) in plan.legs.iter().enumerate() {
            let mut foot = self.feet[i];
            let phase = self.gait.phase(leg.girdle, leg.side);
            if foot.planted {
                let mut lift = false;
                if walking {
                    let into = (phase - duty) / (1.0 - duty);
                    // Patte tendue à bout : elle part en avance plutôt que de déraper.
                    // Sauf si le pied est devant : le corps s'en rapproche.
                    let back = foot.spot - self.pose[leg.upper].origin;
                    let behind = f64::from(back.x) * f64::from(self.velocity.x)
                        + f64::from(back.z) * f64::from(self.velocity.z)
                        <= 0.02;
                    let late = foot.excess > 0.05 * scale && phase > duty * 0.4;
                    // Presque tendue derrière lui, elle quitte le sol avant que le genou ne
                    // claque.
                    let soon_taut = lerp(2.0 * delta, TAUT_AHEAD, self.gait.upright());
                    let taut = foot.flex + foot.flex_rate * soon_taut < TOE_OFF;
                    lift = (into > 0.0 && into < 0.6)
                        || (foot.excess > 0.015 * scale && behind)
                        || late
                        || (behind && taut && phase > duty * soon);
                }
                // Fin de glissade : la patte étalée revient sous le corps.
                let catches = Self::catches(&mut foot, delta);
                if lift || catches || stray == Some(i) {
                    foot.lift(Vec3::ZERO);
                    foot.rested = !walking;
                }
            } else if foot.loose {
                // Retour du vol ou de l'eau : le pied file vers son appui avec sa vitesse acquise.
                foot.lift(foot.hang_rate + self.velocity);
            }
            if !foot.planted {
                if foot.progress == 0.0 {
                    // Parti avant l'heure, il se pose à l'heure. Au bout d'un pas ordinaire il retomberait dans le temps du
                    // lever, qui le relève aussitôt : l'appui suivant serait sauté.
                    let late = ((1.0 - phase) / (1.0 - duty)).max(1.0);
                    foot.stretch = lerp(1.0, late, self.gait.upright());
                }
                let swing = if walking { swing * foot.stretch } else { swing };
                self.swing(plan, i, &mut foot, motion, swing, delta, ground);
            }
            self.shape_foot(plan, leg, &mut foot, phase, walking, delta);
            self.feet[i] = foot;
        }
    }

    /// Compte le temps d'arrêt ; il repart de zéro, et les pattes sont libérées, dès que le corps
    /// marche, quitte le sol, ou s'est écarté de l'endroit où il s'était arrêté.
    fn watch_rest(&mut self, plan: &BodyPlan, motion: &Motion, walking: bool, delta: f64) {
        let ([x, z], heading) = self.still_at;
        let away = Vec2::new(motion.position[0] - x, motion.position[1] - z);
        let reach = plan.legs[0].reach;
        let turned = wrap(motion.heading - heading, -PI, PI).abs() * reach;
        let on = walking || self.flying;
        let settled = f64::from(away.length()) + turned <= REST_TO * reach;
        if on || !settled {
            self.still = 0.0;
            self.still_at = (motion.position, motion.heading);
            for foot in &mut self.feet {
                foot.rested = false;
            }
        }
        if !on {
            self.still += delta;
        }
    }

    /// La patte la plus mal posée d'un corps arrêté, si elle a de quoi se replacer.
    fn most_astray(&mut self, plan: &BodyPlan, motion: &Motion, scale: f64) -> Option<usize> {
        let (mut found, mut worst) = (None, 0.0);
        for (i, leg) in plan.legs.iter().enumerate() {
            let mut foot = self.feet[i];
            let home = self.place_for(plan, leg, &foot, motion, [0.0; 2]);
            let far = flat_length(home - foot.spot) / leg.reach;
            if far <= worst || (far <= REST_FROM && foot.excess <= 0.03 * scale) {
                continue;
            }
            if foot.spread.is_some() && self.squat < 1.0 {
                // Le tronc fléchit d'abord : sinon la patte n'irait pas jusqu'à sa place écartée.
                foot.level = f64::from(foot.spot.y);
                let short = self.within_reach(plan, leg, &foot, motion, 0.0, 0.0) - home;
                if flat_length(short) > REST_TO * leg.reach {
                    continue;
                }
            }
            if self.may_resettle(plan, leg, &mut foot, motion) {
                (found, worst) = (Some(i), far);
            }
            self.feet[i] = foot;
        }
        found
    }

    /// À l'arrêt, une patte ne se replace qu'une fois, juste après l'arrêt, et seulement si elle
    /// y gagne : sa place peut être hors de portée (pente, patte étalée), elle s'en approcherait
    /// sinon sans fin.
    pub(super) fn may_resettle(
        &self,
        plan: &BodyPlan,
        leg: &Leg,
        foot: &mut Foot,
        motion: &Motion,
    ) -> bool {
        if foot.rested || self.still + rest_step(plan) > rest_window(plan) {
            return false;
        }
        foot.level = f64::from(foot.spot.y);
        let gain = self.within_reach(plan, leg, foot, motion, 0.0, 0.0) - foot.spot;
        flat_length(gain) > REST_TO * leg.reach
    }

    #[allow(clippy::too_many_arguments)]
    fn swing(
        &mut self,
        plan: &BodyPlan,
        index: usize,
        foot: &mut Foot,
        motion: &Motion,
        duration: f64,
        delta: f64,
        ground: &mut Ground,
    ) {
        let leg = &plan.legs[index];
        // Les postérieurs touchent d'abord, les antérieurs juste après.
        let duration = if foot.brief > 0.0 {
            foot.brief
        } else if foot.skid.hasty > 0.0 {
            foot.skid.hasty
        } else {
            duration
        };
        foot.duration = duration;
        foot.progress = (foot.progress + delta / duration).min(1.0);
        let t = foot.progress;
        if t < 0.62 || foot.clearance == f64::NEG_INFINITY {
            // Au-delà, l'appui est choisi : le pied n'en change plus à la dernière image.
            let left = (1.0 - t) * duration;
            let stance = if motion.speed > 0.1 || self.reach.step != Vec2::ZERO {
                self.gait.stance_time()
            } else {
                0.0
            };
            let at = self.within_reach(plan, leg, foot, motion, left, stance.min(2.0));
            (foot.goal, foot.goal_normal) = self.cast(plan, at, ground);
            let toward = motion.heading + motion.turn_rate * left;
            foot.yaw = lerp_angle(foot.yaw, toward, ease(13.0, delta));
        }
        if foot.clearance == f64::NEG_INFINITY {
            // Obstacle entre le départ et l'arrivée : le pied passe par-dessus.
            let (probe, _) = self.cast(plan, mix(foot.from, foot.goal, 0.55), ground);
            let highest = f64::from(foot.from.y.max(foot.goal.y));
            foot.clearance = (f64::from(probe.y) - highest).max(0.0);
        }
        // Le pied part de l'arrêt et y revient : aucune cassure de vitesse au lever ni à la pose.
        let mut along = smoothstep(0.0, 1.0, t.powf(0.94));
        let striding = self.gait.is_fitted() && foot.brief == 0.0 && foot.skid.hasty == 0.0;
        let fast = if striding { self.gait.run } else { 0.0 };
        along = lerp(along, fetch(t, RAMP), fast);
        let arc = (PI * t.powf(0.86)).sin().powi(2);
        let froude = self.gait.froude;
        let mut lift = plan.hip_height * lerp(0.11, 0.18, clamp(froude, 0.0, 1.0));
        if self.gait.is_upright() && leg.girdle > 0 {
            // Au pas et au trot, une patte avant ne se lève pas comme à la course.
            lift = plan.hip_height * lerp(0.11, 0.18, smoothstep(0.6, 1.2, froude));
        }
        if leg.metapod.is_none() {
            // Arthropode : pas rasants, un peu plus hauts lancé.
            lift = plan.hip_height * lerp(0.13, 0.22, smoothstep(0.05, 1.0, froude));
        }
        if foot.brief > 0.0 {
            lift = 0.0;
        }
        foot.spot = mix(foot.from, foot.goal, along);
        let goal_y = f64::from(foot.goal.y);
        foot.level = lerp(foot.level, goal_y, ease(4.0, delta / duration));
        let over = lerp(foot.level, goal_y, smoothstep(0.6, 1.0, t));
        // Une longue foulée traverse la pente : le pied suit le sol, sans retard.
        let follow = if striding {
            fast.max(smoothstep(0.02, 0.1, self.gait.grade))
        } else {
            0.0
        };
        let over = lerp(over, goal_y, follow);
        foot.spot.y = lerp(f64::from(foot.from.y), over, along) as f32;
        let gallop = self.gait.gallop;
        let low = f64::from(foot.spot.y);
        foot.clear = low + arc * (lift * 0.35 + foot.clearance);
        foot.spot.y = (low + arc * (lift * (1.0 + 0.5 * gallop) + foot.clearance)) as f32;
        // Vitesse acquise au départ, éteinte à l'arrivée (terme de Hermite).
        foot.spot += foot.launch * (duration * t * (1.0 - t) * (1.0 - t)) as f32;
        if gallop > 0.01 {
            // Les postérieurs finissent leur ruade derrière, les antérieurs se lancent loin devant.
            let ahead = vec3(motion.heading.sin(), 0.0, motion.heading.cos());
            let throw = if leg.girdle == 0 {
                -0.12 * (PI * (t / 0.7).min(1.0)).sin().powi(2)
            } else {
                0.14 * (PI * clamp((t - 0.3) / 0.7, 0.0, 1.0)).sin().powi(2)
            };
            foot.spot += ahead * (throw * gallop * (1.0 - fast) * plan.hip_height) as f32;
            // En plein vol, les pieds quittent franchement le sol avec le corps.
            let rise = self.gait.flight() * 0.20 * plan.hip_height * (PI * t).sin().powi(2);
            foot.spot.y = (f64::from(foot.spot.y) + rise) as f32;
        }
        if fast > 0.0 {
            let ahead = vec3(motion.heading.sin(), 0.0, motion.heading.cos());
            let hip = self.pose[leg.upper].origin + self.velocity * delta as f32;
            let off = f64::from((foot.spot - hip).dot(ahead));
            let half = (0.5 * self.gait.stride * self.gait.duty).max(0.1 * leg.reach);
            let near = soft_cap(off.abs(), half, ASTRIDE * half).copysign(off);
            let held = fast * smoothstep(0.0, 0.2, t) * (1.0 - smoothstep(0.8, 1.0, t));
            let mut back = ahead * ((near - off) * held) as f32;
            back.y = climb(foot.normal, back);
            foot.spot += back;
            foot.clear += f64::from(back.y);
        }
        foot.normal = unit(mix(foot.normal, foot.goal_normal, ease(12.0, delta)));
        if t >= 1.0 {
            let way = distance(foot.from, foot.goal);
            let brisk = way > STEP_IMPACT * (GRAVITY * plan.hip_height).sqrt() * duration;
            // Un pas de marche ou une réception s'entend toujours ; un replacement à l'arrêt,
            // seulement s'il est ample.
            let real = !foot.rested || (way > STEP_WAY * self.gait.stride && brisk);
            foot.planted = true;
            foot.brief = 0.0;
            foot.skid.hasty = 0.0;
            foot.launch = Vec3::ZERO;
            foot.spot = foot.goal;
            foot.normal = foot.goal_normal;
            foot.contact = foot.spot;
            // Le poids arrive : la ceinture encaisse.
            let fresh = smoothstep(0.0, 0.4, self.since_landing);
            self.supports[leg.girdle].shock +=
                fresh * 0.12 * plan.hip_height.sqrt() * (0.6 + froude.min(2.0));
            if real {
                self.footfalls.push(Footfall {
                    leg: index,
                    at: foot.spot,
                    normal: foot.normal,
                    yaw: foot.yaw,
                    radius: plan.bones[leg.paw].radius_head,
                });
            }
        }
    }

    /// Même point, ramené à ce que la patte pourra toucher en arrivant (descente, virage serré).
    fn within_reach(
        &self,
        plan: &BodyPlan,
        leg: &Leg,
        foot: &Foot,
        motion: &Motion,
        ahead: f64,
        stance: f64,
    ) -> Vec3 {
        let at = self.place_for(plan, leg, foot, motion, [ahead, stance]);
        let now = self.pose[leg.upper].origin;
        let hip = now + self.velocity * ahead as f32;
        let drop = f64::from(now.y) - foot.level;
        let far = (leg.safe_reach * 0.93).powi(2) - drop * drop;
        let mut most = far.max(0.01 * leg.reach * leg.reach).sqrt();
        if self.gait.is_fitted() {
            // Hanche au-dessus de son propre sol ; le pied se pose devant, plus bas en descente.
            let last = if foot.planted { foot.spot } else { foot.from };
            let under = last.y + climb(foot.normal, now - last);
            let sole = 0.85 * plan.bones[leg.paw].radius_head;
            let high = f64::from(now.y - under) - sole;
            let out = unit(Vec3::new(at.x - hip.x, 0.0, at.z - hip.z));
            let grade = -f64::from(climb(foot.normal, out));
            let reach = leg.stretch(plan);
            most = farthest(reach * reach, high, grade).max(0.1 * leg.reach);
        }
        let span = limit2(Vec2::new(at.x - hip.x, at.z - hip.z), most);
        Vec3::new(hip.x + span.x, at.y, hip.z + span.y)
    }

    fn shape_foot(
        &self,
        plan: &BodyPlan,
        leg: &Leg,
        foot: &mut Foot,
        phase: f64,
        walking: bool,
        delta: f64,
    ) {
        let (mut heel, mut curl) = (0.0, 0.0);
        let load;
        if !foot.planted {
            let t = foot.progress;
            heel = lerp(0.72, 1.05, smoothstep(0.0, 0.35, t)) * (1.0 - smoothstep(0.42, 0.92, t));
            curl = lerp(0.5, 1.15, smoothstep(0.0, 0.25, t)) * (1.0 - smoothstep(0.35, 0.8, t));
            curl -= 0.22 * smoothstep(0.6, 0.85, t) * (1.0 - smoothstep(0.93, 1.0, t));
            load = 0.0;
        } else if walking {
            let duty = self.gait.duty;
            let s = if phase < duty {
                clamp(phase / duty, 0.0, 1.0)
            } else {
                1.0
            };
            // Le talon se lève avant le départ : le genou commence à plier pied encore au sol.
            heel = 0.72 * smoothstep(0.45, 1.0, s) - 0.10 * (1.0 - smoothstep(0.0, 0.25, s));
            load = (PI * clamp(s, 0.04, 0.96)).sin();
        } else {
            // Au repos, la patte déchargée se détend : talon levé, bout du pied au sol.
            let spare = smoothstep(0.35, 0.9, -self.lean * leg.side) * (1.0 - self.moving);
            load = 1.0 - 0.8 * spare;
            if leg.girdle == 0 && plan.legs.len() == 4 {
                heel = 0.34 * spare;
            }
        }
        let small = if leg.metapod.is_none() { 0.35 } else { 1.0 };
        // Le poignet plie moins que le jarret : la patte avant reste une colonne sous l'épaule.
        if leg.girdle > 0 && leg.metapod.is_some() {
            heel *= 0.65;
        }
        if foot.brief > 0.0 {
            heel = 0.0;
            curl = -0.15;
        }
        foot.bend(heel * small, curl * small, bend_rate(plan), delta);
        foot.tilt *= (-14.0 * delta).exp() as f32;
        foot.load = lerp(foot.load, load, ease(14.0, delta));
    }
}
