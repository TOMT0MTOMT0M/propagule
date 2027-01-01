//! Regarder devant soi : jusqu'où une ligne droite est libre d'eau trop profonde et de pentes trop
//! raides. Mètres, dans le repère du groupe. Flottants : ne sert qu'au mouvement.

use super::Terrain;
use crate::planet::WIDTH_MM;
use crate::shore::HUNTER_DEPTH;
use crate::slope::TUNING;
use crate::Vec2;

pub type V2 = [f32; 2];

pub fn add(a: V2, b: V2, k: f32) -> V2 {
    [a[0] + b[0] * k, a[1] + b[1] * k]
}

pub fn sub(a: V2, b: V2) -> V2 {
    add(a, b, -1.0)
}

pub fn dot(a: V2, b: V2) -> f32 {
    a[0] * b[0] + a[1] * b[1]
}

pub fn length(a: V2) -> f32 {
    a[0].hypot(a[1])
}

/// Vecteur unité d'un cap ; 0 regarde le sud (+Z de Godot), comme `Walker::heading`.
pub fn toward(heading: f32) -> V2 {
    [heading.sin(), heading.cos()]
}

pub fn heading_of(v: V2) -> f32 {
    v[0].atan2(v[1])
}

/// Écart entre deux caps, de -π à π.
pub fn turn(from: f32, to: f32) -> f32 {
    use std::f32::consts::{PI, TAU};
    (to - from + PI).rem_euclid(TAU) - PI
}

/// Part de la patte où l'eau commence à gêner : on n'y va pas. À 0,75, le corps nagerait.
const WADE: f32 = 0.35;
/// Qui charge ou chasse va plus loin, sans perdre pied : un corps aux pattes étalées flotte bien avant 0,75.
const RUSH: f32 = 0.5;
/// Un corps mal placé (à l'eau, sur une paroi) cherche un sol sûr jusque-là, en mètres.
const ESCAPE: f32 = 12.0;

/// Jusqu'à cette eau, en mm, une bête de cette patte suit qui elle charge ou chasse. Au-delà de
/// [`HUNTER_DEPTH`], le joueur est hors d'atteinte de toutes, sauf des plus fortes.
pub fn rush_mm(leg: f32) -> i32 {
    ((RUSH * leg * 1_000.0).round() as i32).min(HUNTER_DEPTH)
}

/// Une ligne droite : mètres libres, et mètres de mauvais sol à quitter d'abord.
#[derive(Clone, Copy, Debug, Default)]
pub struct Run {
    pub free: f32,
    pub trouble: f32,
}

pub struct Eyes<'a, T> {
    pub terrain: &'a mut T,
    /// Origine du repère du groupe, en millimètres du monde.
    pub origin: Vec2,
    pub leg: f32,
    /// Elle court après quelqu'un : elle entre jusqu'à [`rush_mm`].
    pub rushes: bool,
}

impl<T: Terrain> Eyes<'_, T> {
    fn place(&self, p: V2) -> (i64, i64) {
        let mm = p.map(|v| (v * 1_000.0).round() as i64);
        let x = i64::from(self.origin.x) + mm[0];
        (
            x.rem_euclid(i64::from(WIDTH_MM)),
            i64::from(self.origin.y) + mm[1],
        )
    }

    fn height_mm(&mut self, p: V2) -> i32 {
        let (x, y) = self.place(p);
        self.terrain.height_mm(x, y)
    }

    fn height(&mut self, p: V2) -> f32 {
        self.height_mm(p) as f32 / 1_000.0
    }

    fn span(&self) -> f32 {
        (TUNING.reach * self.leg).clamp(0.3, 1.0)
    }

    /// Trop raide : la pente où un replat ne porte plus (35°), cinq degrés avant la barrière.
    fn steep(along: f32, across: f32) -> bool {
        along.hypot(across) > TUNING.perch.to_radians().tan()
    }

    /// La pente ici, vers l'est et vers le sud.
    fn lean(&mut self, p: V2) -> V2 {
        let span = self.span();
        [[1.0, 0.0], [0.0, 1.0]].map(|by| {
            let (a, b) = (
                self.height(add(p, by, -span)),
                self.height(add(p, by, span)),
            );
            (b - a) / (2.0 * span)
        })
    }

    /// L'eau où elle accepte d'entrer, en mètres.
    fn wade(&self) -> f32 {
        let calm = WADE * self.leg;
        if self.rushes {
            calm.max(rush_mm(self.leg) as f32 / 1_000.0)
        } else {
            calm
        }
    }

    /// Elle y perd pied, ou l'eau la gêne.
    pub fn deep(&mut self, p: V2) -> bool {
        let (x, y) = self.place(p);
        self.terrain.depth_mm(x, y) as f32 / 1_000.0 > self.wade()
    }

    /// [`Eyes::deep`] là où [`Eyes::height_mm`] vient de rendre `ground`.
    fn deep_over(&mut self, p: V2, ground: i32) -> bool {
        let (x, y) = self.place(p);
        self.terrain.depth_over(x, y, ground) as f32 / 1_000.0 > self.wade()
    }

    /// Ce sol ne porte pas la bête, ou elle y perd pied.
    pub fn bad(&mut self, p: V2) -> bool {
        let [east, south] = self.lean(p);
        Self::steep(east, south) || self.deep(p)
    }

    /// De combien un mauvais sol l'est : ce que sa pente a de trop, et l'eau de trop (m). Nul : il porte.
    pub fn ill(&mut self, p: V2) -> V2 {
        let (x, y) = self.place(p);
        let water = self.terrain.depth_mm(x, y) as f32 / 1_000.0;
        [
            (length(self.lean(p)) - TUNING.perch.to_radians().tan()).max(0.0),
            (water - self.wade()).max(0.0),
        ]
    }

    /// La même droite d'un coup d'œil, pour le cap d'un groupe : un point tous les 2 m, sans le
    /// dévers. Un ruisseau étroit lui échappe ; chaque bête le verra par [`Eyes::run`].
    pub fn glance(&mut self, from: V2, way: V2, reach: f32, mut clear: bool) -> Run {
        const STEP: f32 = 2.0;
        let mut before = self.height(from);
        let mut run = Run::default();
        let mut far = STEP;
        while far <= reach {
            let p = add(from, way, far);
            let ground = self.height_mm(p);
            let here = ground as f32 / 1_000.0;
            let bad = Self::steep((here - before) / STEP, 0.0) || self.deep_over(p, ground);
            match (bad, clear) {
                (true, true) => return run,
                (true, false) => run.trouble += STEP,
                (false, _) => {
                    clear = true;
                    run.free = far;
                }
            }
            before = here;
            far += STEP;
        }
        run
    }

    pub fn run(&mut self, from: V2, way: V2, reach: f32) -> Run {
        let span = self.span();
        let step = span.max(0.5);
        let side = [way[1], -way[0]];
        // `bad(from)`, sans relire la hauteur du départ.
        let [east, south] = self.lean(from);
        let ground = self.height_mm(from);
        let mut clear = !(Self::steep(east, south) || self.deep_over(from, ground));
        let mut before = ground as f32 / 1_000.0;
        let mut run = Run::default();
        let mut far = step;
        while far <= reach.max(if clear { step } else { ESCAPE }) {
            let p = add(from, way, far);
            let ground = self.height_mm(p);
            let here = ground as f32 / 1_000.0;
            let [a, b] = [-span, span].map(|k| self.height(add(p, side, k)));
            let bad = Self::steep((here - before) / step, (b - a) / (2.0 * span))
                || self.deep_over(p, ground);
            match (bad, clear) {
                (true, true) => return run,
                (true, false) => run.trouble += step,
                (false, _) => {
                    clear = true;
                    run.free = far;
                }
            }
            before = here;
            far += step;
        }
        run
    }
}
