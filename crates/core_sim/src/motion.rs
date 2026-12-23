//! Nage : chaque battant pousse depuis sa place, la somme donne une poussée et un couple.
//!
//! La cellule tourne autour du centre de sa recette, pas de son centre de masse exact.

use creature_core::cell::angle::{cos, sin, UNIT};
use creature_core::cell::CellStats;

use crate::{Vec2, TICK_HZ, UNITS_PER_UM};

/// Un tour complet du cap (`u32`) en radians : unités de cap par radian.
const HEADING_PER_RADIAN: i64 = 683_565_276;
/// Vitesse, en unités par pas et par racine de rayon, quand poussée = traînée.
const SPEED_SCALE: i64 = 75;
/// Racine du rayon de départ d'un joueur (20 µm). Au-delà, l'allure ne suit la taille qu'à
/// moitié : une grande cellule ne rattrape pas une plus petite à coup sûr.
const MIDDLE_ROOT: i64 = 143;
/// La traînée grandit avec l'allure : elle double à cette vitesse (environ 108 µm/s). Un corps
/// bardé de battants y gagne donc de moins en moins.
const HEAVY_WATER: i64 = 3_700;
/// Inertie du milieu entraîné, par racine de rayon, en 1024e.
const INERTIA_SCALE: i64 = 14;
/// Le battant balaie autour de son ancrage : son couple dépasse poussée × bras de levier.
const TORQUE_GAIN: i64 = 6;
/// Correction de cap : gain sur l'écart, et amortissement en pas.
const TURN_GAIN: i64 = 3;
const TURN_DAMPING: i64 = 5;
/// Un battant ne s'arrête jamais tout à fait pendant la nage : une cellule mal équilibrée ne
/// peut donc pas annuler sa rotation.
const MIN_ACTIVITY: i64 = 400;
/// Bornes de sécurité pour les recettes extrêmes.
const MAX_SPEED: i64 = 20 * UNITS_PER_UM as i64;
const MAX_SPIN: i64 = 1 << 28;
/// En dessous de ces vitesses, une cellule au repos s'arrête net.
const REST_SPEED: i32 = 32;
const REST_SPIN: i32 = 1 << 18;
/// Pas au bout desquels l'allure ne change plus.
const SETTLING: u32 = 120;

/// Part du virage que la cellule sait commander, de 0 à 1 : il lui faut des battants de chaque
/// côté. Sans contrepoids, virer ne ferait que l'emballer : elle bat alors quand elle pointe
/// dans la bonne direction, et tourne sur elle-même le reste du temps.
fn steering_authority(stats: &CellStats) -> i64 {
    let side = |sign: i32| -> i64 {
        let torques = stats.beaters.iter().map(|b| b.torque * sign);
        torques.filter(|t| *t > 0).map(i64::from).sum()
    };
    let (left, right) = (side(1), side(-1));
    left.min(right) * i64::from(UNIT) / left.max(right).max(1)
}

/// Allure de croisière droit devant, en unités par pas, pour une intention de cette longueur.
pub(crate) fn cruise(stats: &CellStats, radius: i32, wish: i32) -> i32 {
    let mut body = Body {
        radius,
        ..Body::default()
    };
    (0..SETTLING).for_each(|_| _ = body.swim(stats, Vec2 { x: wish, y: 0 }, UNIT));
    body.vel.length()
}

/// La cellule fait demi-tour en moins de trois secondes et tient ensuite son nouveau cap.
pub(crate) fn turns_around(stats: &CellStats, radius: i32) -> bool {
    let mut body = Body {
        radius,
        ..Body::default()
    };
    let behind = Vec2 { x: -127, y: 0 };
    let mut off = || {
        _ = body.swim(stats, behind, UNIT);
        // Un degré = 182 ; l'arrière est à un demi-tour.
        body.angle().wrapping_add(1 << 15) as i16
    };
    (0..3 * TICK_HZ).for_each(|_| _ = off());
    (0..SETTLING).all(|_| off().unsigned_abs() < 15 * 182)
}

/// Position et mouvement d'une cellule.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Body {
    pub pos: Vec2,
    /// Unités par pas.
    pub vel: Vec2,
    /// Cap : un tour vaut 2^32, de +X vers +Y.
    pub heading: u32,
    /// Rotation par pas, dans l'unité du cap.
    pub spin: i32,
    /// Rayon actuel, en unités.
    pub radius: i32,
}

impl Body {
    /// Cap en 65 536e de tour.
    pub fn angle(&self) -> u16 {
        (self.heading >> 16) as u16
    }

    /// Un pas de nage vers `wish` (longueur 0 à 127). `vigor` : part de la poussée disponible,
    /// en [`UNIT`]. Rend l'effort fourni.
    pub fn swim(&mut self, stats: &CellStats, wish: Vec2, vigor: i32) -> i64 {
        let unit = i64::from(UNIT);
        let level = i64::from(wish.length().min(127)) * unit / 127;
        let (mut thrust, mut torque, mut effort) = (Vec2::default(), 0, 0);
        if level > 0 {
            // Direction voulue vue de la cellule, longueur 1.
            let aim = wish.with_length(UNIT).rotated(self.angle().wrapping_neg());
            let turn = self.wanted_turn(aim) * steering_authority(stats) / unit;
            let strongest = stats.beaters.iter().map(|b| b.torque.abs()).max();
            let strongest = i64::from(strongest.unwrap_or(0).max(1));
            for b in &stats.beaters {
                let along =
                    i64::from(b.push.0) * i64::from(aim.x) + i64::from(b.push.1) * i64::from(aim.y);
                let forward = (along / unit).max(0);
                let steering = turn * i64::from(b.torque) / strongest;
                let activity = (forward + steering).clamp(MIN_ACTIVITY, unit);
                let activity = activity * level / unit * i64::from(vigor) / unit;
                let force = i64::from(b.strength) * activity / unit;
                thrust.x += (force * i64::from(b.push.0) / unit) as i32;
                thrust.y += (force * i64::from(b.push.1) / unit) as i32;
                torque += i64::from(b.torque) * activity / unit;
                effort += force;
            }
        }
        self.accelerate(stats, thrust, torque);
        if level == 0 {
            if self.vel.length() < REST_SPEED {
                self.vel = Vec2::default();
            }
            if self.spin.abs() < REST_SPIN {
                self.spin = 0;
            }
        }
        self.heading = self.heading.wrapping_add(self.spin as u32);
        effort
    }

    /// Rotation demandée, de -1 à 1.
    fn wanted_turn(&self, aim: Vec2) -> i64 {
        let unit = i64::from(UNIT);
        let error = match (aim.x < 0, aim.y < 0) {
            (true, true) => -unit,
            (true, false) => unit,
            _ => i64::from(aim.y),
        };
        let spin = i64::from(self.spin) * unit / HEADING_PER_RADIAN;
        (error * TURN_GAIN - spin * TURN_DAMPING).clamp(-unit, unit)
    }

    fn accelerate(&mut self, stats: &CellStats, thrust: Vec2, torque: i64) {
        let root = i64::from(self.radius).isqrt();
        let speed = SPEED_SCALE * root.min((root + MIDDLE_ROOT) / 2);
        // Une grande cellule met plus de temps à changer d'allure.
        let inertia = |own: i32| (i64::from(own) * INERTIA_SCALE * root / 1024).max(1);
        let mass = inertia(stats.mass);

        let local = self.vel.rotated(self.angle().wrapping_neg());
        let water = HEAVY_WATER + i64::from(self.vel.length());
        let gain = |push: i32, vel: i32, drag: i32| {
            let drag = i64::from(vel) * i64::from(drag) * water / HEAVY_WATER;
            ((i64::from(push) * speed - drag) / mass) as i32
        };
        let change = Vec2 {
            x: gain(thrust.x, local.x, stats.drag_forward),
            y: gain(thrust.y, local.y, stats.drag_side),
        }
        .rotated(self.angle());
        self.vel.x += change.x;
        self.vel.y += change.y;
        if i64::from(self.vel.length()) > MAX_SPEED {
            self.vel = self.vel.with_length(MAX_SPEED as i32);
        }

        let turn_speed = speed * HEADING_PER_RADIAN / i64::from(self.radius.max(1));
        let twist = torque * TORQUE_GAIN * turn_speed;
        let drag = i64::from(self.spin) * i64::from(stats.drag_turn);
        let spin = i64::from(self.spin) + (twist - drag) / inertia(stats.inertia);
        self.spin = spin.clamp(-MAX_SPIN, MAX_SPIN) as i32;
    }

    /// Avance d'un pas dans un monde de côté `size` ; un bord arrête la composante qui le heurte.
    pub fn advance(&mut self, size: i32) {
        for (pos, vel) in [
            (&mut self.pos.x, &mut self.vel.x),
            (&mut self.pos.y, &mut self.vel.y),
        ] {
            let next = *pos + *vel;
            *pos = next.clamp(0, size - 1);
            if *pos != next {
                *vel = 0;
            }
        }
    }

    /// Direction de l'avant, longueur [`UNIT`].
    pub fn forward(&self) -> Vec2 {
        Vec2 {
            x: cos(self.angle()),
            y: sin(self.angle()),
        }
    }
}
