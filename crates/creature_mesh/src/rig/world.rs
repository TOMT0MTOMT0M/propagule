//! Ce que la pose lit du reste du jeu : mouvement et capacités du corps, sol, coups d'œil.

use creature_core::capabilities::{Capabilities, SwimMode};
use fast_surface_nets::glam::{Vec2, Vec3};

/// Rayon vers le sol, de son départ à son arrivée : point touché et normale. Une normale nulle
/// (rayon parti de l'intérieur d'un volume) est admise.
pub type Ground<'a> = dyn FnMut(Vec3, Vec3) -> Option<(Vec3, Vec3)> + 'a;

/// Un coup d'œil : où porter le regard (cap, hauteur, en radians) et combien de secondes.
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct Glance {
    pub pause: f64,
    pub to: [f32; 2],
}

/// Ce qui passe par la tête d'un corps au calme. Le tirage de `rig.gd` : pause de 0,7 à 3,2 ;
/// écart de 0,55 trois fois sur dix, sinon 0,22 ; cap dans ± écart ; hauteur de -0,16 à 0,12.
pub trait Whim {
    fn glance(&mut self) -> Glance;
}

impl<F: FnMut() -> Glance> Whim for F {
    fn glance(&mut self) -> Glance {
        self()
    }
}

/// Ce que la pose lit des capacités du corps, en unités SI.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Ability {
    /// Infini si ce corps ne galope pas.
    pub gallop_from: f64,
    pub jump_speed: f64,
    pub dive_speed: f64,
    /// Il nage en ramant des pattes, et non de la queue.
    pub paddles: bool,
    /// En kilogrammes : la cadence des pattes en dépend.
    pub mass: f64,
}

impl Ability {
    pub fn of(able: &Capabilities) -> Self {
        let si = |v: u64| v as f64 / 1_000.0;
        Self {
            gallop_from: able.ground.gallop_from_mm_s.map_or(f64::INFINITY, si),
            jump_speed: si(able.jump.speed_mm_s),
            dive_speed: si(able.swim.dive_mm_s).max(0.1),
            paddles: able.swim.mode == SwimMode::Paddle,
            mass: si(able.mass_g),
        }
    }
}

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub enum Air {
    #[default]
    Ground,
    /// Il s'arme avant de sauter.
    Coil,
    Flight,
}

/// L'état de mouvement de la simulation que lit la pose (`motor.gd`), mêmes sens et mêmes unités.
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct Motion {
    /// Place au sol (x, z).
    pub position: [f32; 2],
    pub heading: f64,
    pub speed: f64,
    pub turn_rate: f64,
    pub acceleration: f64,
    pub air: Air,
    pub height: f64,
    pub rise: f64,
    pub floor_height: f64,
    pub coil: f64,
    pub breath: f64,
    pub swimming: bool,
    pub under: bool,
    pub flying: bool,
    pub bank: f64,
    pub pitch: f64,
    /// Cou relevé d'autant, en radians : un nageur en surface tient la tête hors de l'eau.
    pub crest: f64,
    pub flap: f64,
    pub beat: f64,
    pub tuck: f64,
    pub brake: f64,
    pub load: f64,
    pub altitude: f64,
    /// Glissade sur un versant trop raide : vitesse (x, z) en m/s, qui s'ajoute à celle des pattes,
    /// et pente du terrain sous le corps, en tangente (x, z). Nulles hors d'une glissade.
    pub slide: [f32; 2],
    pub lean: [f32; 2],
}

impl Motion {
    /// Décale ce qui est une place du monde. Sans `..` : un champ neuf doit dire ici ce qu'il est.
    pub fn shift(&mut self, by: Vec3) {
        let Self {
            position,
            heading: _,
            speed: _,
            turn_rate: _,
            acceleration: _,
            air: _,
            height,
            rise: _,
            floor_height,
            coil: _,
            breath: _,
            swimming: _,
            under: _,
            flying: _,
            bank: _,
            pitch: _,
            crest: _,
            flap: _,
            beat: _,
            tuck: _,
            brake: _,
            load: _,
            altitude: _,
            slide: _,
            lean: _,
        } = self;
        position[0] += by.x;
        position[1] += by.z;
        *height += f64::from(by.y);
        *floor_height += f64::from(by.y);
    }

    pub(super) fn forward(&self) -> Vec2 {
        Vec2::new(self.heading.sin() as f32, self.heading.cos() as f32)
    }

    pub(super) fn afloat(&self) -> bool {
        self.swimming || self.under
    }
}
