//! Les petits calculs de Godot, mêmes définitions : scalaires en `f64` comme en GDScript,
//! composantes des vecteurs et des repères en `f32` comme `Vector3` et `Basis`.

use fast_surface_nets::glam::{Mat3, Quat, Vec2, Vec3};
use std::f64::consts::TAU;

/// `CMP_EPSILON` de Godot.
const EPSILON: f32 = 0.000_01;

/// Pose d'un os dans le monde, comme `Transform3D` : l'axe Y du repère suit l'os.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Frame {
    pub origin: Vec3,
    pub basis: Mat3,
}

impl Frame {
    pub const IDENTITY: Self = Self {
        origin: Vec3::ZERO,
        basis: Mat3::IDENTITY,
    };

    pub fn is_finite(&self) -> bool {
        self.origin.is_finite() && self.basis.is_finite()
    }
}

pub(crate) fn lerp(a: f64, b: f64, t: f64) -> f64 {
    a + (b - a) * t
}

pub(crate) fn clamp(x: f64, low: f64, high: f64) -> f64 {
    if x < low {
        low
    } else if x > high {
        high
    } else {
        x
    }
}

pub(crate) fn smoothstep(from: f64, to: f64, x: f64) -> f64 {
    let s = clamp((x - from) / (to - from), 0.0, 1.0);
    s * s * (3.0 - 2.0 * s)
}

pub(crate) fn move_toward(from: f64, to: f64, step: f64) -> f64 {
    if (to - from).abs() <= step {
        to
    } else {
        from + (to - from).signum() * step
    }
}

/// `fposmod(x, 1.0)`.
pub(crate) fn wrap_unit(x: f64) -> f64 {
    let rest = x % 1.0;
    if rest < 0.0 {
        rest + 1.0
    } else {
        rest
    }
}

/// `wrapf`.
pub(crate) fn wrap(x: f64, low: f64, high: f64) -> f64 {
    let range = high - low;
    x - range * ((x - low) / range).floor()
}

pub(crate) fn lerp_angle(from: f64, to: f64, t: f64) -> f64 {
    let gap = (to - from) % TAU;
    from + ((2.0 * gap) % TAU - gap) * t
}

/// Part du chemin faite en `delta` à la cadence `rate` : `1 - exp(-rate × delta)`.
pub(crate) fn ease(rate: f64, delta: f64) -> f64 {
    1.0 - (-rate * delta).exp()
}

/// Plafonne en douceur : inchangé sous `from`, jamais au-dessus de `most`.
pub(crate) fn soft_cap(value: f64, from: f64, most: f64) -> f64 {
    if value <= from {
        value
    } else {
        from + (most - from) * (1.0 - ((from - value) / (most - from)).exp())
    }
}

/// Le plus grand des deux, arrondi sur `soft` autour de l'égalité.
pub(crate) fn above(a: f64, b: f64, soft: f64) -> f64 {
    let near = (soft - (a - b).abs()).max(0.0) / soft;
    a.max(b) + near * near * soft * 0.25
}

/// Angle du genou d'un membre `a`, `b` (0 : tendu) quand ses bouts sont à `d` l'un de l'autre.
pub(crate) fn fold_of(a: f64, b: f64, d: f64) -> f64 {
    clamp((d * d - a * a - b * b) / (2.0 * a * b), -1.0, 1.0).acos()
}

// --- Ressorts ---

/// Fréquence propre d'un ressort × pas de temps, au plus.
const STEP_LIMIT: f64 = 1.2;

/// Retour vers `goal` sans dépassement ni cassure de vitesse (ressort critique, solution exacte).
/// Rend la valeur puis sa vitesse, arrondies en `f32` : le GDScript les passait dans un `Vector2`.
pub(crate) fn settle(value: f64, rate: f64, goal: f64, w: f64, delta: f64) -> (f64, f64) {
    let off = value - goal;
    let pull = (rate + w * off) * delta;
    let fade = (-w * delta).exp();
    let round = |x: f64| f64::from(x as f32);
    (
        round(goal + (off + pull) * fade),
        round((rate - w * pull) * fade),
    )
}

/// Ressort amorti, solution exacte sur la durée du pas : quatre coefficients qui rendent l'écart
/// à la cible et sa vitesse. `w` : fréquence propre (rad/s), bornée pour que le mouvement reste
/// lisible d'une image à l'autre ; `damping` : 1 sans rebond.
#[derive(Clone, Copy, Debug)]
pub(crate) struct Spring([f64; 4]);

impl Spring {
    pub fn new(w: f64, damping: f64, delta: f64) -> Self {
        let w = w.min(STEP_LIMIT / delta);
        let decay = w * damping.min(0.999);
        let turn = (w * w - decay * decay).sqrt();
        let fade = (-decay * delta).exp();
        let c = fade * (turn * delta).cos();
        let s = fade * (turn * delta).sin() / turn;
        Self([c + decay * s, s, c - decay * s, w * w * s])
    }

    pub fn step(self, off: f64, rate: f64) -> (f64, f64) {
        let [a, b, c, d] = self.0;
        (off * a + rate * b, rate * c - off * d)
    }

    pub fn step3(self, off: Vec3, rate: Vec3) -> (Vec3, Vec3) {
        let [a, b, c, d] = self.0.map(|x| x as f32);
        (off * a + rate * b, rate * c - off * d)
    }

    pub fn step2(self, off: Vec2, rate: Vec2) -> (Vec2, Vec2) {
        let [a, b, c, d] = self.0.map(|x| x as f32);
        (off * a + rate * b, rate * c - off * d)
    }
}

// --- Vecteurs ---

/// `Vector3(x, y, z)` à partir de flottants de GDScript.
pub(crate) fn vec3(x: f64, y: f64, z: f64) -> Vec3 {
    Vec3::new(x as f32, y as f32, z as f32)
}

pub(crate) fn unit(v: Vec3) -> Vec3 {
    let long = v.length_squared();
    if long == 0.0 {
        Vec3::ZERO
    } else {
        v / long.sqrt()
    }
}

pub(crate) fn mix(a: Vec3, b: Vec3, t: f64) -> Vec3 {
    a + (b - a) * t as f32
}

pub(crate) fn mix2(a: Vec2, b: Vec2, t: f64) -> Vec2 {
    a + (b - a) * t as f32
}

pub(crate) fn limit(v: Vec3, most: f64) -> Vec3 {
    let long = v.length();
    if long > 0.0 && (most as f32) < long {
        v / long * most as f32
    } else {
        v
    }
}

pub(crate) fn limit2(v: Vec2, most: f64) -> Vec2 {
    let long = v.length();
    if long > 0.0 && (most as f32) < long {
        v / long * most as f32
    } else {
        v
    }
}

pub(crate) fn length(v: Vec3) -> f64 {
    f64::from(v.length())
}

pub(crate) fn distance(a: Vec3, b: Vec3) -> f64 {
    f64::from((b - a).length())
}

/// Longueur à plat, dans le plan (x, z).
pub(crate) fn flat_length(v: Vec3) -> f64 {
    f64::from(Vec2::new(v.x, v.z).length())
}

pub(crate) fn angle_between(a: Vec3, b: Vec3) -> f64 {
    f64::from(a.cross(b).length().atan2(a.dot(b)))
}

/// `Vector3.slerp`.
pub(crate) fn slerp(a: Vec3, b: Vec3, t: f64) -> Vec3 {
    let axis = a.cross(b);
    let (from, to) = (a.length(), b.length());
    let across = axis.length_squared();
    if from == 0.0 || to == 0.0 || across == 0.0 {
        return mix(a, b, t);
    }
    let angle = axis.length().atan2(a.dot(b));
    let turn = Mat3::from_axis_angle(axis / across.sqrt(), angle * t as f32);
    turn * a * ((from + (to - from) * t as f32) / from)
}

// --- Repères ---

/// Rotation autour de la verticale, de la gauche du corps (+X) puis de son avant (+Z).
pub(crate) fn about_up(angle: f64) -> Mat3 {
    Mat3::from_rotation_y(angle as f32)
}

/// De combien monte un sol de normale `normal` sur ce trajet à plat.
pub(crate) fn climb(normal: Vec3, way: Vec3) -> f32 {
    -(normal.x * way.x + normal.z * way.z) / normal.y.max(0.2)
}

pub(crate) fn about_side(angle: f64) -> Mat3 {
    Mat3::from_rotation_x(angle as f32)
}

pub(crate) fn about_ahead(angle: f64) -> Mat3 {
    Mat3::from_rotation_z(angle as f32)
}

pub(crate) fn about(axis: Vec3, angle: f64) -> Mat3 {
    Mat3::from_axis_angle(axis, angle as f32)
}

/// `Basis(Quaternion(from, to))` : plus court chemin d'une direction à l'autre.
pub(crate) fn arc(from: Vec3, to: Vec3) -> Mat3 {
    let (from, to) = (unit(from), unit(to));
    let dot = from.dot(to);
    if dot < -1.0 + EPSILON {
        let least = from.x.abs() <= from.y.abs() && from.x.abs() <= from.z.abs();
        let other = if least { Vec3::X } else { Vec3::Y };
        let axis = unit(from.cross(other));
        return Mat3::from_quat(Quat::from_xyzw(axis.x, axis.y, axis.z, 0.0));
    }
    let axis = from.cross(to);
    let s = ((1.0 + dot) * 2.0).sqrt();
    Mat3::from_quat(Quat::from_xyzw(axis.x / s, axis.y / s, axis.z / s, s * 0.5))
}

/// Part de la rotation `turn` qui se fait autour de `axis`, de -PI à PI.
pub(crate) fn twist_about(turn: Mat3, axis: Vec3) -> f64 {
    let q = Quat::from_mat3(&turn);
    let angle = 2.0 * f64::from(q.xyz().dot(axis)).atan2(f64::from(q.w));
    wrap(angle, -std::f64::consts::PI, std::f64::consts::PI)
}

/// Repère d'un os : son sens en Y, sa charnière tirée de `hint`.
pub(crate) fn hinge_frame(along: Vec3, hint: Vec3) -> Mat3 {
    let mut side = along.cross(hint);
    if side.length_squared() < 0.0001 {
        side = along.cross(if along.x.abs() < 0.9 {
            Vec3::X
        } else {
            Vec3::Z
        });
    }
    let side = unit(side);
    Mat3::from_cols(side, along, side.cross(along))
}

/// `Basis.slerp` entre deux rotations.
pub(crate) fn slerp_basis(from: Mat3, to: Mat3, t: f64) -> Mat3 {
    Mat3::from_quat(Quat::from_mat3(&from).slerp(Quat::from_mat3(&to), t as f32))
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::f64::consts::PI;

    #[test]
    fn a_spring_reaches_its_goal_the_same_way_at_any_step() {
        let run = |steps: u32, damping: f64| {
            let delta = 0.2 / f64::from(steps);
            let spring = Spring::new(9.0, damping, delta);
            (0..steps).fold((1.0, 0.0), |(off, rate), _| spring.step(off, rate))
        };
        for damping in [0.35, 0.7, 1.0] {
            let (coarse, fine) = (run(4, damping), run(64, damping));
            assert!((coarse.0 - fine.0).abs() < 1e-9 && (coarse.1 - fine.1).abs() < 1e-9);
        }
        // Un pas énorme borne la fréquence, il ne fait pas exploser le ressort.
        let (off, rate) = Spring::new(30.0, 0.5, 2.0).step(1.0, 0.0);
        assert!(off.abs() < 1.0 && rate.is_finite());
        let (mut at, mut rate) = (0.0, 0.0);
        for _ in 0..120 {
            (at, rate) = settle(at, rate, 2.0, 12.0, 1.0 / 60.0);
            assert!(at <= 2.0 + 1e-6);
        }
        assert!((at - 2.0).abs() < 1e-4);
    }

    #[test]
    fn arcs_and_angles_take_the_short_way() {
        for (a, b) in [(Vec3::Y, Vec3::Z), (Vec3::Y, -Vec3::Y), (Vec3::X, Vec3::X)] {
            assert!((arc(a, b) * a).distance(b) < 1e-5);
        }
        assert!((slerp(Vec3::X, Vec3::Y, 0.5) - unit(Vec3::ONE - Vec3::Z)).length() < 1e-6);
        assert!((lerp_angle(3.0, -3.0, 0.5) - PI).abs() < 1e-9);
        assert_eq!(wrap_unit(-0.25), 0.75);
        assert!((wrap(4.0, -PI, PI) - (4.0 - TAU)).abs() < 1e-12);
    }
}
