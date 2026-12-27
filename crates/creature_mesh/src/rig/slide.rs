//! La glissade : au-delà de 40° le corps est emporté vers le bas, il ne marche plus. Tronc couché
//! sur le versant, pattes étalées qui dérapent avec lui, celles d'aval tendues en frein ; de temps
//! en temps une patte décroche et se replace.
//!
//! N'existe qu'ici : `rig.gd` ne la connaît pas. Sans [`Motion::slide`], rien de ce module ne
//! change la pose. Aucun hasard : secousses et décrochages viennent du temps écoulé.

use super::feet::{bend_rate, Foot};
use super::legs::TAUT_FROM;
use super::math::*;
use super::{quickened, Air, BodyPlan, Footfall, Ground, Leg, Motion, Rig};
use fast_surface_nets::glam::{Mat3, Vec2, Vec3};
use std::f64::consts::{FRAC_PI_2, PI, TAU};

/// Vitesse de glissade qui déclenche la pose, puis sous laquelle elle cesse, en m/s ; et les mêmes
/// en part de la vitesse des pattes : une course en descente reste une course.
const FROM: [f64; 2] = [0.10, 0.50];
const UNTIL: [f64; 2] = [0.05, 0.30];
/// Secondes sous le seuil avant de se reprendre : un ressaut n'arrête pas la glissade.
const HOLD: f64 = 0.12;
/// Cadence la plus vive d'un pied qui dérape, en rad/s : un tout petit corps ne saute pas.
const QUICKEST: f64 = 24.0;
/// Durées d'entrée et de sortie, en secondes.
const ENTER: f64 = 0.20;
const LEAVE: f64 = 0.40;
/// Vitesse où tout est au plus fort, en m/s.
const FULL: f64 = 5.0;
/// Vide sous le ventre, en part de celui d'un corps debout : départ, puis pleine vitesse.
const BELLY: [f64; 2] = [0.34, 0.16];
/// Écart du pied à l'aplomb de sa hanche, en part de ce que la patte permet : vers l'extérieur,
/// vers l'aval (frein), vers l'amont (prise).
const SPLAY: f64 = 0.42;
const BRAKE: f64 = 0.88;
const HOLD_ON: f64 = 0.34;
/// Croupe basse face à l'aval, en radians.
const SQUAT: f64 = 0.16;
/// Griffes plantées : bout du pied enfoncé, en radians.
const CLAWS: f64 = 0.28;
/// Patte d'amont, qui tient : ses doigts tournent vers l'amont, d'au plus cet angle depuis l'axe du
/// corps (la hanche s'ouvre, la cheville vrille), et son métapode se couche à cet angle du versant.
/// Radians, estimés à l'image.
const CLAW_TURN: f64 = 1.9;
const SOLE_LAID: f64 = 0.45;
/// Décrochages par seconde pour tout le corps : départ, puis pleine vitesse. Durée, en secondes
/// pour un corps de 1 m.
const LOOSE: [f64; 2] = [1.2, 2.8];
const LOOSE_S: f64 = 0.27;
/// Pied qui ratisse : la griffe tient, le corps lui échappe, elle lâche. Amplitude en part de la
/// patte, et tours par seconde pour un corps de 1 m.
const RAKE: f64 = 0.11;
const RAKE_RATE: f64 = 1.1;
/// Durée d'un pas de rattrapage, en secondes pour un corps de 1 m.
const CATCH_S: f64 = 0.23;

#[derive(Clone, Copy, Debug)]
pub(super) struct Slide {
    pub on: bool,
    /// Part de la pose de glissade, avant adoucissement.
    linear: f64,
    /// Force, de 0 à 1, selon la vitesse.
    heat: f64,
    /// 1 : le versant l'emporte ; 0 : un corps ou un tronc le retient, il ne dérape pas sur place.
    free: f64,
    quiet: f64,
    /// Normale du versant, lissée, et sa hauteur sous le corps.
    normal: Vec3,
    under: f64,
    way: Vec2,
    at: [f32; 2],
    clock: f64,
    turn: u32,
}

impl Default for Slide {
    fn default() -> Self {
        Self {
            on: false,
            linear: 0.0,
            heat: 0.0,
            free: 1.0,
            quiet: 0.0,
            normal: Vec3::Y,
            under: 0.0,
            way: Vec2::ZERO,
            at: [0.0; 2],
            clock: 0.0,
            turn: 0,
        }
    }
}

/// Un pied qui dérape : place depuis le corps (x, z du monde), hauteur au-dessus du sol.
#[derive(Clone, Copy, Debug, Default)]
pub(super) struct Skid {
    off: Vec2,
    rate: Vec2,
    up: f64,
    up_rate: f64,
    /// Décrochage en cours, de 0 à 1 ; 0 : aucun.
    loose: f64,
    /// Attente avant le pas de rattrapage, en secondes, puis durée de ce pas ; 0 : aucun.
    pub wait: f64,
    pub hasty: f64,
}

impl Skid {
    /// Décale ce qui est une place du monde. Sans `..` : un champ neuf doit dire ici ce qu'il est.
    pub(super) fn shift(&mut self, by: Vec3) {
        let Self {
            off: _,
            rate: _,
            up: _,
            up_rate: _,
            loose: _,
            wait: _,
            hasty: _,
        } = self;
        let _ = by;
    }
}

/// Le versant et le corps couché dessus, à cette image.
struct Lie {
    normal: Vec3,
    /// Point du sol sous le corps, puis centre des ceintures.
    base: Vec3,
    center: Vec3,
    turned: Mat3,
    /// Vers l'aval, le long du versant.
    down: Vec3,
    /// Plus grand écart d'une hanche au centre, vers l'aval.
    extent: f64,
}

/// Le pied d'amont couché sur le versant.
struct Laid {
    heel: f64,
    /// De la cheville aux doigts, le long du versant.
    toes: Vec3,
    /// Plus grand écart de la cheville à l'aplomb de la hanche.
    room: f64,
}

impl Slide {
    /// Décale ce qui est une place du monde. Sans `..` : un champ neuf doit dire ici ce qu'il est.
    pub(super) fn shift(&mut self, by: Vec3) {
        let Self {
            on: _,
            linear: _,
            heat: _,
            free: _,
            quiet: _,
            normal: _,
            under,
            way: _,
            at,
            clock: _,
            turn: _,
        } = self;
        *under += f64::from(by.y);
        at[0] += by.x;
        at[1] += by.z;
    }

    /// Part de la pose de glissade, de 0 à 1.
    pub fn share(&self) -> f64 {
        smoothstep(0.0, 1.0, self.linear)
    }

    /// Hauteur du versant à `off` du corps (x, z du monde).
    pub fn floor(&self, off: Vec2) -> f64 {
        let n = self.normal;
        self.under - f64::from((n.x * off.x + n.z * off.y) / n.y)
    }

    /// Tangage et roulis d'un corps à plat sur le versant.
    fn flat(&self, heading: f64) -> [f64; 2] {
        lay_on(self.normal, heading)
    }

    fn downhill(&self) -> Vec2 {
        let flat = Vec2::new(self.normal.x, self.normal.z);
        if flat.length() > 0.05 {
            flat.normalize()
        } else {
            self.way
        }
    }
}

/// Tangage et roulis qui mettent à plat, sur un sol de cette normale, ce qui est tourné vers `heading`.
fn lay_on(normal: Vec3, heading: f64) -> [f64; 2] {
    let n = about_up(-heading) * normal;
    let [x, y, z] = [n.x, n.y, n.z].map(f64::from);
    [z.atan2(y), -clamp(x, -1.0, 1.0).asin()]
}

impl Rig {
    /// Entre dans la glissade, la suit ou en sort. Rend vrai tant que le corps est emporté.
    pub(super) fn feel_slide(
        &mut self,
        plan: &BodyPlan,
        motion: &Motion,
        delta: f64,
        ground: &mut Ground,
    ) -> bool {
        let flow = Vec2::from(motion.slide);
        let fast = f64::from(flow.length());
        let borne = motion.air != Air::Ground || motion.flying || motion.afloat();
        let was = self.slide.on;
        let [least, part] = if was { UNTIL } else { FROM };
        let swept = !borne && fast > least.max(part * motion.speed);
        self.slide.quiet = if swept { 0.0 } else { self.slide.quiet + delta };
        let on = swept || (was && !borne && self.slide.quiet < HOLD);
        self.slide.on = on;
        if !on && self.slide.linear == 0.0 {
            return false;
        }
        let [x, z] = motion.position;
        let normal = unit(Vec3::new(-motion.lean[0], 1.0, -motion.lean[1]));
        let slide = &mut self.slide;
        let fresh = slide.linear == 0.0;
        if fresh {
            // Le versant est connu d'emblée : seule la part de glissade monte peu à peu.
            (slide.normal, slide.heat, slide.free) = (normal, 0.0, 1.0);
            (slide.at, slide.clock) = (motion.position, 0.0);
            slide.way = flow.normalize_or_zero();
        }
        slide.normal = unit(mix(slide.normal, normal, ease(9.0, delta)));
        let time = if on { ENTER } else { LEAVE };
        slide.linear = move_toward(slide.linear, if on { 1.0 } else { 0.0 }, delta / time);
        let step = Vec2::new(x - slide.at[0], z - slide.at[1]);
        if swept && !fresh {
            // Ce qu'il a vraiment descendu, sa course ôtée, en part de ce que le versant demandait.
            let own = step - motion.forward() * (motion.speed * delta) as f32;
            let made = f64::from(own.dot(flow)) / (fast * fast * delta);
            slide.free = lerp(slide.free, smoothstep(0.1, 0.6, made), ease(8.0, delta));
        }
        let heat = smoothstep(0.0, FULL, fast * slide.free);
        slide.heat = lerp(slide.heat, heat, ease(4.0, delta));
        if swept {
            slide.way = mix2(slide.way, flow / fast as f32, ease(6.0, delta));
        }
        // Le corps descend avec le versant : les ressorts n'amortissent que le reste.
        slide.at = motion.position;
        let n = slide.normal;
        let share = slide.share();
        let fall = -f64::from((n.x * step.x + n.z * step.y) / n.y) * share;
        for support in &mut self.supports {
            support.height += fall;
            support.ground += fall;
        }
        self.steady_height += fall;
        self.slide.under = f64::from(self.cast(plan, Vec3::new(x, 0.0, z), ground).0.y);
        if on && !was {
            self.start_skids(motion);
        } else if was && !on {
            self.end_skids(plan, borne);
        }
        on
    }

    fn start_skids(&mut self, motion: &Motion) {
        let flow = Vec2::new(self.velocity.x, self.velocity.z);
        for foot in &mut self.feet {
            let [x, z] = motion.position;
            let held = foot.planted;
            foot.skid = Skid {
                off: Vec2::new(foot.spot.x - x, foot.spot.z - z),
                // Un pied posé part de l'arrêt : le corps lui échappe d'abord.
                rate: if held { -flow } else { Vec2::ZERO },
                // Hauteur au-dessus du sol : connue au premier rayon.
                up: if held { 0.0 } else { f64::NAN },
                ..Skid::default()
            };
            (foot.loose, foot.brief, foot.excess) = (false, 0.0, 0.0);
        }
    }

    /// Les pattes se rattrapent en deux temps, une diagonale puis l'autre.
    fn end_skids(&mut self, plan: &BodyPlan, borne: bool) {
        let quick = clamp(CATCH_S * plan.hip_height.sqrt(), 0.10, 0.26);
        for (leg, foot) in plan.legs.iter().zip(&mut self.feet) {
            foot.skid = Skid::default();
            if borne {
                continue;
            }
            foot.skid.hasty = quick;
            foot.brief = 0.0;
            if foot.planted {
                let second = (leg.side > 0.0) == (leg.girdle % 2 == 0);
                foot.skid.wait = if second { quick } else { 0.001 };
            } else {
                foot.lift(self.velocity);
            }
        }
    }

    /// Est-ce le moment du pas de rattrapage de ce pied ? Une seule fois vrai.
    pub(super) fn catches(foot: &mut Foot, delta: f64) -> bool {
        if foot.skid.wait <= 0.0 {
            return false;
        }
        foot.skid.wait -= delta;
        foot.skid.wait <= 0.0
    }

    /// Hauteur du centre au-dessus du versant, mesurée d'équerre.
    fn lying_height(&self, plan: &BodyPlan, motion: &Motion) -> f64 {
        let count = plan.girdles.len() as f64;
        let stand = plan.girdles.iter().map(|g| g.stand).sum::<f64>() / count;
        let low = |i: &usize| {
            let bone = &plan.bones[*i];
            let head = f64::from(bone.head.y) - bone.radius_head;
            head.min(f64::from(bone.tail.y) - bone.radius_tail)
        };
        let least = plan.trunk.iter().map(low).fold(f64::INFINITY, f64::min);
        // Sur deux pattes face à l'aval, il se rejette en arrière : la poitrine s'écarte du versant
        // et le bassin peut descendre plus bas.
        let seated = if plan.girdles.len() == 1 {
            smoothstep(0.0, 0.5, self.slide.flat(motion.heading)[0])
        } else {
            0.0
        };
        let belly = (f64::from(plan.center.y) - least) * lerp(1.0, 0.6, seated);
        let gap = lerp(BELLY[0], BELLY[1], self.slide.heat);
        let low = clamp(
            belly + gap * (stand - belly),
            lerp(0.42, 0.34, seated) * stand,
            0.90 * stand,
        );
        // Il se couche d'abord, il s'affaisse ensuite : les hanches ne tombent pas sur les pieds.
        lerp(0.80 * stand, low, self.slide.share().powi(2))
    }

    /// Tangage et roulis du corps qui glisse.
    pub(super) fn slide_attitude(&self, plan: &BodyPlan, motion: &Motion) -> [f64; 2] {
        let [pitch, roll] = self.slide.flat(motion.heading);
        if plan.girdles.len() == 1 {
            // Sur deux pattes, il se rejette vers l'amont au lieu de plonger.
            let share = if pitch > 0.0 { 0.50 } else { 0.85 };
            return [pitch * share, roll * 0.55];
        }
        let squat = SQUAT * smoothstep(0.0, 0.6, pitch);
        [pitch - squat, roll * 0.88]
    }

    fn lie(&self, plan: &BodyPlan, motion: &Motion) -> Lie {
        let normal = self.slide.normal;
        let [x, z] = motion.position;
        let base = Vec3::new(x, self.slide.under as f32, z);
        let high = self.lying_height(plan, motion) / f64::from(normal.y);
        let center = base + vec3(0.0, high, 0.0);
        let [pitch, roll] = self.slide_attitude(plan, motion);
        let turned = about_up(motion.heading) * about_side(pitch) * about_ahead(roll);
        let down = self.slide.downhill();
        let down = Vec3::new(down.x, 0.0, down.y);
        let down = unit(down - normal * normal.dot(down));
        let along = |leg: &Leg| {
            let hip = plan.bones[leg.upper].head - plan.center;
            f64::from((turned * hip).dot(down)).abs()
        };
        let extent = plan.legs.iter().map(along).fold(0.0, f64::max);
        Lie {
            normal,
            base,
            center,
            turned,
            down,
            extent: extent.max(0.05 * plan.hip_height),
        }
    }

    /// Où ce pied dérape, l'aplomb de sa hanche sur le versant, sa hanche ; le dehors ; et sa part
    /// d'aval : 1 tout en bas, -1 tout en haut.
    fn skid_place(&self, plan: &BodyPlan, leg: &Leg, lie: &Lie) -> ([Vec3; 3], Vec3, f64) {
        let socket = plan.bones[leg.upper].head;
        let wide = vec3(leg.widen * leg.side, 0.0, 0.0);
        let hip = lie.center + lie.turned * (socket + wide - plan.center);
        let in_plane = |v: Vec3| v - lie.normal * v.dot(lie.normal);
        let high = (hip - lie.base).dot(lie.normal);
        let foot = hip - lie.normal * high;
        let most = 0.92 * leg.safe_reach;
        let room = (most * most - f64::from(high * high))
            .max(0.04 * leg.reach * leg.reach)
            .sqrt();
        let across = f64::from((hip - lie.center).dot(lie.down)) / lie.extent;
        let mut low = clamp(across, -1.0, 1.0);
        if plan.girdles.len() == 1 {
            // Deux pattes : une devant qui freine, l'autre pliée dessous.
            let facing = f64::from((lie.turned * Vec3::X).dot(lie.down)).abs();
            low = lerp(0.65 * leg.side, low, smoothstep(0.3, 0.8, facing)) + 0.15;
        }
        let out = unit(in_plane(lie.turned * vec3(leg.side, 0.0, 0.0)));
        let rest = leg.contact - socket - wide;
        let rest = in_plane(lie.turned * Vec3::new(rest.x, 0.0, rest.z));
        let splay = if self.gait.sprawled() { 0.10 } else { SPLAY };
        // La patte qui freine pousse droit vers l'aval.
        let splay = splay * (1.0 - 0.35 * low.max(0.0));
        // De flanc, le dehors est déjà l'amont : la patte y reste pliée, elle n'y est pas tendue.
        let up = (-low).max(0.0) * f64::from(-out.dot(lie.down)).max(0.0);
        let splay = splay * (1.0 - 0.85 * up);
        let share = if low > 0.0 { BRAKE } else { HOLD_ON };
        let way = rest * 0.7 + (out * splay as f32 + lie.down * (low * share) as f32) * room as f32;
        ([foot + limit(way, 0.95 * room), foot, hip], out, low)
    }

    /// Une patte à la fois perd sa prise, toujours dans le même ordre pour un même temps écoulé.
    fn lose_grip(&mut self, plan: &BodyPlan, delta: f64) {
        let quick = quickened(1.0, plan);
        let few = if plan.legs.len() < 4 { 0.6 } else { 1.0 };
        let rate = lerp(LOOSE[0], LOOSE[1], self.slide.heat) * quick * few * self.slide.free;
        self.slide.clock += delta * rate;
        if self.slide.clock < 1.0 || self.slide.linear < 1.0 {
            return;
        }
        self.slide.clock -= 1.0;
        self.slide.turn = self.slide.turn.wrapping_add(1);
        let pick = self.slide.turn.wrapping_mul(0x9E37_79B1) >> 16;
        let foot = &mut self.feet[pick as usize % plan.legs.len()];
        if foot.planted && foot.skid.loose == 0.0 {
            foot.skid.loose = 1e-6;
        }
    }

    pub(super) fn skid_feet(
        &mut self,
        plan: &BodyPlan,
        motion: &Motion,
        delta: f64,
        ground: &mut Ground,
    ) {
        self.lose_grip(plan, delta);
        let lie = self.lie(plan, motion);
        let (heat, free) = (self.slide.heat, self.slide.free);
        let hip_height = plan.hip_height;
        let uphill = wrap(
            f64::from(-lie.down.x).atan2(f64::from(-lie.down.z)) - motion.heading,
            -PI,
            PI,
        );
        let small_paws = plan.legs[0].metapod.is_none();
        let [x, z] = motion.position;
        for (i, leg) in plan.legs.iter().enumerate() {
            let mut foot = self.feet[i];
            let ([mut goal, under, hip], out, low) = self.skid_place(plan, leg, &lie);
            let mut skid = foot.skid;
            // D'amont, le pied se plante griffes vers l'amont, par le dehors du corps ; la cheville
            // reste où elle serait, à portée d'une patte qui plie encore, et les doigts vont plus haut.
            let grip = smoothstep(0.0, 0.5, -low);
            let mut turn = uphill * leg.side;
            if turn < 0.5 * CLAW_TURN - PI {
                turn += TAU;
            }
            let ahead = if small_paws { 0.0 } else { 0.32 };
            let yaw = motion.heading + leg.side * lerp(ahead, clamp(turn, 0.0, CLAW_TURN), grip);
            let laid = leg.metapod.map(|i| {
                let up = plan.bones[i].head - plan.bones[i].tail;
                let toes = about_up(yaw) * Vec3::Z;
                let toes = unit(toes - lie.normal * toes.dot(lie.normal));
                let long = plan.bones[i].length;
                let most =
                    TAUT_FROM * (plan.bones[leg.upper].length + plan.bones[leg.lower].length);
                let high = f64::from((hip - under).dot(lie.normal)) - SOLE_LAID.sin() * long;
                let room = (most * most - high * high).max(0.04 * most * most).sqrt();
                Laid {
                    heel: SOLE_LAID - FRAC_PI_2 - f64::from(up.z).atan2(f64::from(up.y)),
                    toes: toes * (grip * SOLE_LAID.cos() * long) as f32,
                    room: room + (1.0 - grip) * leg.reach,
                }
            });
            // La griffe broute : le pied accroche, puis saute un peu plus bas.
            let chatter = (self.time * 31.0 + 2.4 * i as f64).sin()
                * (self.time * 12.7 + 1.7 * i as f64).sin();
            goal += lie.down * (chatter * 0.030 * (0.35 + heat) * free * leg.reach) as f32;
            // Vers l'amont lentement, vers l'aval d'un coup ; chaque patte à son tour.
            let turn = TAU * (self.time * quickened(RAKE_RATE, plan) + 0.382 * i as f64);
            let rake = turn.sin() + 0.35 * (2.0 * turn).sin();
            goal += lie.down * (rake * RAKE * (0.6 + 0.4 * heat) * free * leg.reach) as f32;
            if let Some(laid) = &laid {
                goal = under + limit(goal - under, laid.room) + laid.toes;
            }
            let mut kick = 0.0;
            if skid.loose > 0.0 {
                skid.loose += delta / (LOOSE_S * hip_height.sqrt());
                if skid.loose >= 1.0 {
                    skid.loose = 0.0;
                    self.footfalls.push(Footfall {
                        leg: i,
                        at: foot.spot,
                        normal: foot.normal,
                        yaw: foot.yaw,
                        radius: plan.bones[leg.paw].radius_head,
                    });
                } else {
                    kick = (PI * skid.loose).sin().powi(2);
                }
            }
            // Décrochée, elle file vers le dehors et va chercher une prise plus haut.
            goal += (out * 0.16 - lie.down * 0.24) * (kick * leg.reach) as f32;
            // L'amont attend que le corps se soit couché : la patte ne passe pas à travers sa hanche.
            let patient = lerp(1.0, 0.35 + 0.65 * self.slide.share(), (-low).max(0.0));
            let w = quickened(15.0 + 2.0 * (i % 3) as f64, plan).min(QUICKEST) * patient;
            let wanted = Vec2::new(goal.x - x, goal.z - z);
            for axis in 0..2 {
                let (at, rate) = settle(
                    f64::from(skid.off[axis]),
                    f64::from(skid.rate[axis]),
                    f64::from(wanted[axis]),
                    w,
                    delta,
                );
                (skid.off[axis], skid.rate[axis]) = (at as f32, rate as f32);
            }
            let over = Vec3::new(x + skid.off.x, 0.0, z + skid.off.y);
            let (at, normal) = self.cast(plan, over, ground);
            if skid.up.is_nan() {
                skid.up = (f64::from(foot.spot.y) - f64::from(at.y)).max(0.0);
            }
            (skid.up, skid.up_rate) = settle(skid.up, skid.up_rate, 0.0, 1.4 * w, delta);
            let up = skid.up.max(0.0) + kick * 0.22 * hip_height;
            foot.skid = skid;
            foot.planted = up < 0.012 * hip_height.min(1.0);
            foot.spot = at + normal * up as f32;
            (foot.goal, foot.goal_normal) = (at, normal);
            (foot.contact, foot.level) = (foot.spot, f64::from(at.y));
            foot.rested = false;
            foot.normal = unit(mix(foot.normal, normal, ease(14.0, delta)));
            foot.yaw = lerp_angle(foot.yaw, yaw, ease(10.0, delta));
            // Le pied et son métapode se tiennent d'équerre à la roche qu'ils touchent.
            let [pitch, roll] = lay_on(foot.normal, foot.yaw);
            let tilt = Vec2::new(pitch as f32, roll as f32);
            foot.tilt = mix2(foot.tilt, tilt, ease(12.0, delta));
            let mut heel = lerp(0.30, -0.10, 0.5 + 0.5 * low) + 0.55 * kick;
            if small_paws {
                heel *= 0.35;
            } else if leg.girdle > 0 {
                heel *= 0.65;
            }
            heel = lerp(
                heel,
                laid.map_or(heel, |laid| laid.heel),
                grip * (1.0 - kick),
            );
            let curl = CLAWS + 0.65 * kick;
            foot.bend(heel, curl, bend_rate(plan), delta);
            let load = (0.75 + 0.25 * low) * (1.0 - kick);
            foot.load = lerp(foot.load, load, ease(14.0, delta));
            self.feet[i] = foot;
        }
    }

    /// Secousse du tronc, autour de zéro : le corps accroche et repart. `k` choisit laquelle.
    pub(super) fn judder(&self, k: f64) -> f64 {
        let t = self.time / 1.0_f64.max(self.plan.hip_height.sqrt());
        let quick = (t * 27.0 + 1.9 * k).sin() * (t * 8.3 + 2.7 * k).sin();
        let slow = (t * 6.1 + 4.1 * k).sin();
        (0.65 * quick + 0.35 * slow)
            * self.slide.share()
            * self.slide.free
            * (0.45 + 0.55 * self.slide.heat)
    }

    /// Sol et hauteur que le versant donne à une ceinture, comme si le corps n'était pas penché :
    /// c'est la convention des ceintures en marche.
    pub(super) fn slide_support(&self, plan: &BodyPlan, motion: &Motion, i: usize) -> [f64; 2] {
        let away = about_up(motion.heading) * (plan.girdles[i].point - plan.center);
        let floor = self.slide.floor(Vec2::new(away.x, away.z));
        let high = self.lying_height(plan, motion) / f64::from(self.slide.normal.y);
        [
            floor,
            floor + high + 0.028 * plan.hip_height * self.judder(0.0),
        ]
    }

    /// Repère de la queue : dans l'axe du corps, relevée du versant ; plus haut quand elle est du
    /// côté de l'aval, où elle fait contrepoids.
    pub(super) fn slide_tail(&self, plan: &BodyPlan, motion: &Motion) -> Mat3 {
        let [pitch, roll] = self.slide_attitude(plan, motion);
        let raise = 0.28 + 0.22 * self.slide.heat + 0.35 * smoothstep(0.0, 0.8, -pitch);
        about_up(motion.heading) * about_side(pitch) * about_ahead(roll) * about_side(raise)
    }

    /// Balancement de la queue, et ce qu'elle se porte vers l'amont quand le corps est de flanc.
    pub(super) fn slide_lash(&self, motion: &Motion, rank: f64, along: f64) -> f64 {
        let side = f64::from((about_up(-motion.heading) * self.slide.normal).x);
        let lash = (self.time * 6.3 - rank * 0.6).sin() * (0.12 + 0.20 * self.slide.heat);
        self.slide.share() * along * (lash + 0.55 * side)
    }

    /// Où regarde un corps qui glisse (cap, hauteur) : l'aval, ou la prise s'il lui tourne le dos.
    pub(super) fn slide_gaze(&self, motion: &Motion) -> Vec2 {
        let down = self.slide.downhill();
        let yaw = f64::from(down.x).atan2(f64::from(down.y)) - motion.heading;
        let yaw = wrap(yaw, -PI, PI);
        if yaw.abs() > 2.0 {
            return Vec2::new(0.0, 0.10);
        }
        let aside = yaw.sin().abs();
        Vec2::new(
            clamp(yaw, -1.05, 1.05) as f32,
            (-0.10 - 0.35 * aside) as f32,
        )
    }
}
