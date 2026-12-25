//! Les têtes : ce que le régime fait du dernier os de l'axe.
//!
//! Cinq têtes de mammifères, bâties sur des mesures de profil : crâne, chanfrein, museau, mâchoire et
//! joue, orbites creusées, naseaux, ligne de bouche. Une tête se décrit dans son propre repère, en
//! parts de sa longueur : avancée depuis la nuque, hauteur au-dessus de l'axe, écart au plan médian.
//! Mesures et références : `docs/systemes/creatures-chair.md`.
//!
//! La recette ne connaît que deux régimes ; les trois autres têtes attendent qu'elle en gagne. Sans
//! régime écrit, un corps garde la tête d'avant. Ni oreilles ni cornes ici : leur place est derrière
//! l'œil, sur le haut du crâne ([`Head::crown`]).

use crate::anatomy::Piece;
use crate::field::{Blend, Field, Section, Shape};
use crate::horn::{Horn, Ring};
use crate::skeleton::Bone;
use creature_core::Diet;
use fast_surface_nets::glam::Vec3;

#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub enum HeadKind {
    /// Longue, en coin, grande joue plate, yeux de côté.
    Grazer,
    /// Cassure du front, museau en boîte, pommettes larges, yeux vers l'avant.
    Carnivore,
    /// Profil bombé, bout épais, joue pleine, incisives.
    Rodent,
    /// Museau effilé en trompe, mâchoire fine, petits yeux.
    Insectivore,
    /// Front haut, chanfrein creux, groin large.
    Omnivore,
}

impl HeadKind {
    pub const ALL: [Self; 5] = [
        Self::Grazer,
        Self::Carnivore,
        Self::Rodent,
        Self::Insectivore,
        Self::Omnivore,
    ];

    pub fn of(diet: Diet) -> Self {
        match diet {
            Diet::Grazer => Self::Grazer,
            Diet::Omnivore => Self::Omnivore,
        }
    }
}

/// La tête que porte un squelette.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Face {
    pub kind: HeadKind,
    /// L'œil que la recette pose sur la tête : place le long de l'os, puis tour depuis le dessus, en
    /// radians. L'orbite se creuse là.
    pub eye: Option<(f32, f32)>,
}

/// Une boule du profil : avancée, hauteur, rayon.
type Knob = [f32; 3];

/// Les mesures d'une tête, en parts de sa longueur.
struct Spec {
    skull: Knob,
    skull_width: f32,
    /// Racine et bout du museau, et leurs largeurs en part de leur hauteur.
    bridge: Knob,
    nose: Knob,
    muzzle_width: [f32; 2],
    /// Chanfrein bombé, ou creux s'il est négatif.
    hump: f32,
    /// Angle de la mâchoire et menton.
    jowl: Knob,
    chin: Knob,
    jaw_width: [f32; 2],
    /// Muscle de la joue : avancée, hauteur, écart, rayon.
    cheek: [f32; 4],
    /// Pommette : écart et rayon.
    zygoma: [f32; 2],
    /// Le bout du nez déborde-t-il : avancée, hauteur, rayon, largeur.
    pad: [f32; 4],
    /// Œil : avancée, puis regard vers dehors, vers le haut, vers l'avant, et rayon du globe.
    eye: [f32; 5],
    /// Commissure et lèvre du bout : avancée, hauteur.
    mouth: [[f32; 2]; 2],
    /// Naseau : avancée, hauteur, écart, rayon.
    nostril: [f32; 4],
}

const GRAZER: Spec = Spec {
    skull: [0.23, 0.045, 0.16],
    skull_width: 0.88,
    bridge: [0.48, 0.02, 0.13],
    nose: [0.905, -0.035, 0.09],
    muzzle_width: [0.7, 0.82],
    hump: 0.012,
    jowl: [0.35, -0.2, 0.125],
    chin: [0.87, -0.115, 0.045],
    jaw_width: [0.5, 0.8],
    cheek: [0.36, -0.14, 0.055, 0.13],
    zygoma: [0.09, 0.036],
    pad: [0.955, -0.02, 0.058, 1.05],
    eye: [0.37, 0.9, 0.5, 0.08, 0.043],
    mouth: [[0.72, -0.085], [0.98, -0.092]],
    nostril: [0.985, 0.0, 0.044, 0.016],
};

const CARNIVORE: Spec = Spec {
    skull: [0.28, 0.05, 0.19],
    skull_width: 0.95,
    bridge: [0.6, -0.005, 0.12],
    nose: [0.9, -0.03, 0.096],
    muzzle_width: [0.88, 0.92],
    hump: -0.012,
    jowl: [0.37, -0.18, 0.135],
    chin: [0.85, -0.125, 0.052],
    jaw_width: [0.75, 1.05],
    cheek: [0.38, -0.09, 0.1, 0.14],
    zygoma: [0.135, 0.05],
    pad: [0.975, 0.015, 0.038, 1.15],
    eye: [0.54, 0.72, 0.55, 0.45, 0.041],
    mouth: [[0.52, -0.09], [0.97, -0.095]],
    nostril: [1.005, 0.015, 0.022, 0.011],
};

const RODENT: Spec = Spec {
    skull: [0.28, 0.03, 0.19],
    skull_width: 0.95,
    bridge: [0.56, 0.02, 0.165],
    nose: [0.88, -0.01, 0.105],
    muzzle_width: [0.78, 0.78],
    hump: 0.035,
    jowl: [0.41, -0.16, 0.15],
    chin: [0.79, -0.13, 0.06],
    jaw_width: [0.95, 0.85],
    cheek: [0.5, -0.08, 0.095, 0.135],
    zygoma: [0.12, 0.05],
    pad: [0.965, 0.02, 0.04, 1.1],
    eye: [0.51, 0.8, 0.72, 0.1, 0.056],
    mouth: [[0.7, -0.1], [0.93, -0.105]],
    nostril: [0.995, 0.025, 0.022, 0.011],
};

const INSECTIVORE: Spec = Spec {
    skull: [0.25, 0.005, 0.165],
    skull_width: 1.0,
    bridge: [0.5, -0.005, 0.098],
    nose: [0.94, 0.0, 0.027],
    muzzle_width: [0.95, 1.0],
    hump: -0.02,
    jowl: [0.34, -0.085, 0.095],
    chin: [0.74, -0.06, 0.02],
    jaw_width: [0.85, 0.95],
    cheek: [0.35, -0.04, 0.08, 0.08],
    zygoma: [0.095, 0.032],
    pad: [0.985, 0.004, 0.031, 1.1],
    eye: [0.48, 0.85, 0.5, 0.15, 0.027],
    mouth: [[0.5, -0.05], [0.82, -0.04]],
    nostril: [1.01, 0.006, 0.018, 0.008],
};

const OMNIVORE: Spec = Spec {
    skull: [0.27, 0.055, 0.205],
    skull_width: 0.95,
    bridge: [0.56, -0.015, 0.135],
    nose: [0.92, -0.025, 0.102],
    muzzle_width: [0.95, 0.95],
    hump: -0.035,
    jowl: [0.36, -0.185, 0.15],
    chin: [0.82, -0.135, 0.055],
    jaw_width: [0.8, 0.95],
    cheek: [0.38, -0.09, 0.1, 0.145],
    zygoma: [0.13, 0.05],
    pad: [1.0, 0.0, 0.076, 1.15],
    eye: [0.52, 0.78, 0.55, 0.3, 0.033],
    mouth: [[0.62, -0.105], [0.95, -0.1]],
    nostril: [1.06, 0.0, 0.034, 0.016],
};

/// Épaisseur d'une tête moyenne à la nuque, en part de sa longueur : une nuque plus forte grossit
/// toute la tête.
const NAPE: f32 = 0.205;

/// Une tête posée sur son os.
pub struct Head {
    kind: HeadKind,
    spec: &'static Spec,
    bone: usize,
    base: Vec3,
    axis: Vec3,
    up: Vec3,
    side: Vec3,
    long: f32,
    /// Ce que la nuque ajoute ou retire à la hauteur et à la largeur.
    girth: f32,
    nape: f32,
    eye: Option<(f32, f32)>,
}

fn oval(width: f32, height: f32) -> Section {
    Section {
        width,
        height,
        ..Section::ROUND
    }
}

impl Head {
    /// `None` si l'os n'a pas les proportions d'une tête : trop court, trop fin, évasé ou dressé
    /// comme un mât. Les avants sans museau gardent leur forme.
    pub fn of(face: Face, bone: usize, b: &Bone) -> Option<Self> {
        let long = b.length();
        let axis = (b.tail - b.head).try_normalize()?;
        let nape = b.radius_head;
        let muzzle = long > 1.9 * nape && nape > 0.14 * long && b.radius_tail < 0.72 * nape;
        if !muzzle || axis.y.abs() > 0.85 {
            return None;
        }
        let up = (Vec3::Y - axis * axis.y).try_normalize()?;
        let spec = match face.kind {
            HeadKind::Grazer => &GRAZER,
            HeadKind::Carnivore => &CARNIVORE,
            HeadKind::Rodent => &RODENT,
            HeadKind::Insectivore => &INSECTIVORE,
            HeadKind::Omnivore => &OMNIVORE,
        };
        Some(Self {
            kind: face.kind,
            spec,
            bone,
            base: b.head,
            axis,
            up,
            side: up.cross(axis),
            long,
            girth: (nape / (NAPE * long)).clamp(0.85, 1.25),
            nape,
            eye: face.eye,
        })
    }

    /// Un point de la tête : avancée, hauteur, écart à gauche.
    fn at(&self, ahead: f32, high: f32, out: f32) -> Vec3 {
        let across = self.up * high + self.side * out;
        self.base + (self.axis * ahead + across * self.girth) * self.long
    }

    /// Une épaisseur, en mètres.
    fn thick(&self, part: f32) -> f32 {
        part * self.long * self.girth
    }

    fn between(&self, a: Knob, b: Knob, k: f32) -> Shape {
        Shape::cone(
            self.bone,
            self.at(a[0], a[1], 0.0),
            self.at(b[0], b[1], 0.0),
            (self.thick(a[2]), self.thick(b[2])),
            self.up,
            self.thick(k),
        )
    }

    /// La même forme de chaque côté.
    fn pair(&self, build: impl Fn(f32) -> Shape) -> Piece {
        (build(1.0), Some(build(-1.0)))
    }

    /// La forme de l'os : de la nuque au crâne.
    pub fn skull(&self, blend: Blend) -> Shape {
        let s = self.spec;
        let mut skull = self.between([0.0, 0.0, 0.0], s.skull, 0.0);
        skull.radius_a = self.nape;
        skull.sections = [oval(0.95, 1.0), oval(s.skull_width, 1.0)];
        skull.blend = blend;
        skull
    }

    fn flesh(&self) -> Vec<Piece> {
        let s = self.spec;
        let mut pieces: Vec<Piece> = Vec::new();
        // Le front descend du crâne à la racine du museau.
        let mut brow = self.between(s.skull, s.bridge, 0.06);
        brow.sections = [oval(s.skull_width, 1.0), oval(s.muzzle_width[0], 1.0)];
        pieces.push((brow, None));
        let mut muzzle = self.between(s.bridge, s.nose, 0.05);
        muzzle.sections = s.muzzle_width.map(|w| oval(w, 1.0));
        let bow = self.up * (4.0 * self.thick(s.hump));
        muzzle.bend = [bow, -bow].map(|b| b - muzzle.axis * b.dot(muzzle.axis));
        pieces.push((muzzle, None));
        // La mâchoire se raccorde court : le sillon qui reste est la ligne de la bouche.
        let mut jaw = self.between(s.jowl, s.chin, 0.022);
        jaw.sections = s.jaw_width.map(|w| oval(w, 1.0));
        jaw.blend = Blend {
            base: self.thick(0.12),
            tip: self.thick(0.022),
            from: 0.0,
            to: 0.6 * jaw.length,
        };
        pieces.push((jaw, None));
        let [ahead, high, out, r] = s.cheek;
        pieces.push(self.pair(|side| {
            // Le masséter, de la pommette à l'angle de la mâchoire.
            let top = self.at(ahead + 0.07, high + 0.6 * r, side * out);
            let low = self.at(ahead - 0.03, high - 0.4 * r, side * out * 0.85);
            let radii = (self.thick(0.7 * r), self.thick(r));
            let mut cheek = Shape::cone(self.bone, top, low, radii, self.axis, self.thick(0.09));
            cheek.sections = [oval(0.62, 1.0); 2];
            cheek
        }));
        let [out, r] = s.zygoma;
        pieces.push(self.pair(|side| {
            // L'arcade, de sous l'œil vers l'oreille.
            let eye = s.eye[0];
            let front = self.at(eye + 0.06, -0.01, side * out * 0.72);
            let back = self.at((eye - 0.2).max(0.12), 0.0, side * out);
            let radii = (self.thick(0.7 * r), self.thick(r));
            Shape::cone(self.bone, front, back, radii, self.up, self.thick(0.07))
        }));
        let [ahead, high, r, wide] = s.pad;
        let mut pad = self.between([ahead - 0.03, high, r], [ahead, high, r * 0.92], 0.025);
        pad.sections = [oval(wide, 1.0); 2];
        pieces.push((pad, None));
        pieces
    }

    /// Où l'œil se cherche : départ, direction, rayon du globe.
    pub fn eye(&self) -> (Vec3, Vec3, f32) {
        let [ahead, out, high, forward, r] = self.spec.eye;
        let radius = r * self.long;
        if let Some((t, turn)) = self.eye {
            let way = self.up * turn.cos() + self.side * turn.sin();
            return (self.at(t, 0.0, 0.0), way, radius);
        }
        let way = self.side * out + self.up * high + self.axis * forward;
        (
            self.at(ahead - 0.1 * forward, 0.0, 0.0),
            way.normalize(),
            radius,
        )
    }

    /// La peau de la tête le long d'un rayon, sans les creux.
    fn skin(&self, solid: &Field, from: Vec3, way: Vec3) -> Vec3 {
        let step = 0.01 * self.long;
        let mut out = 0.0;
        while out < 0.6 * self.long && solid.value(from + way * out) < 0.0 {
            out += step;
        }
        let (mut lo, mut hi) = (out - step, out);
        for _ in 0..12 {
            let middle = 0.5 * (lo + hi);
            if solid.value(from + way * middle) < 0.0 {
                lo = middle;
            } else {
                hi = middle;
            }
        }
        from + way * hi
    }

    /// Tout ce qui s'ajoute au crâne, puis ce qui s'y creuse.
    pub fn pieces(&self) -> Vec<Piece> {
        let mut pieces = self.flesh();
        let mut whole = vec![(self.skull(Blend::constant(self.thick(0.05))), None)];
        whole.extend(pieces.iter().copied());
        let solid = Field::new(&whole, 0.0);

        let (from, way, r) = self.eye();
        let hit = self.skin(&solid, from, way);
        let mirrored = |v: Vec3| v - self.side * (2.0 * v.dot(self.side));
        let twin = |p: Vec3| self.base + mirrored(p - self.base);
        let both = |shape: Shape| {
            let mut other = shape;
            other.start = twin(shape.start);
            other.axis = mirrored(shape.axis);
            other.up = mirrored(shape.up);
            other.bend = shape.bend.map(mirrored);
            (shape, Some(other))
        };
        // L'arcade sourcilière, un toit au-dessus de l'orbite, de l'avant vers la tempe.
        let over = hit + self.up * (1.05 * r) - way * (0.6 * r);
        let (a, b) = (
            over + self.axis * (1.0 * r),
            over - self.axis * (1.3 * r) - self.up * (0.1 * r) - self.side * (0.2 * r),
        );
        let brow = Shape::cone(self.bone, a, b, (0.5 * r, 0.5 * r), self.up, 0.9 * r);
        pieces.push(both(brow));
        // L'orbite, une coupe large et peu profonde : le globe y affleure, sous l'arcade.
        let (inner, outer) = (hit + way * (1.0 * r), hit + way * (1.6 * r));
        let mut orbit = Shape::cone(
            self.bone,
            inner,
            outer,
            (1.55 * r, 1.7 * r),
            self.up,
            0.5 * r,
        );
        orbit.carve = true;
        pieces.push(both(orbit));
        let (nostril, r) = self.nostril();
        let inner = nostril - self.axis * (0.6 * r);
        let outer = nostril + self.axis * (0.8 * r) + self.side * (0.7 * r);
        let mut hole = Shape::cone(self.bone, inner, outer, (0.8 * r, r), self.up, 0.5 * r);
        hole.sections = [oval(0.8, 1.2); 2];
        hole.carve = true;
        pieces.push(both(hole));
        // La fente, entre les deux lèvres : elle s'efface vers la commissure.
        let [corner, lip] = self.spec.mouth;
        let along = |out: f32| {
            let (a, b) = (
                self.at(corner[0], corner[1], out * 1.35),
                self.at(lip[0], lip[1], out),
            );
            // À l'échelle du museau : une fente trop large percerait une mâchoire fine.
            let lips = self.spec.nose[2].min(2.0 * self.spec.chin[2]);
            let radii = (self.thick(0.06 * lips), self.thick(0.19 * lips));
            let mut slit = Shape::cone(self.bone, a, b, radii, self.up, self.thick(0.25 * lips));
            slit.carve = true;
            slit
        };
        let wide = 0.95 * self.spec.nose[2] * self.spec.muzzle_width[1];
        pieces.push(both(along(wide)));
        pieces
    }

    /// Un naseau, à gauche : son centre sur la peau et son rayon.
    pub fn nostril(&self) -> (Vec3, f32) {
        let [ahead, high, out, r] = self.spec.nostril;
        (self.at(ahead, high, out), r * self.long * self.girth)
    }

    /// La bouche : la lèvre du bout, puis la commissure, dans le plan médian.
    pub fn mouth(&self) -> [Vec3; 2] {
        let [corner, lip] = self.spec.mouth;
        [lip, corner].map(|p| self.at(p[0], p[1], 0.0))
    }

    /// Où pousseront oreilles et cornes : le haut du crâne, à gauche, et la direction de la peau.
    pub fn crown(&self) -> (Vec3, Vec3) {
        let [ahead, high, r] = self.spec.skull;
        let way = (self.up * 0.75 + self.side * 0.6 - self.axis * 0.25).normalize();
        let centre = self.at(ahead - 0.03, high, 0.0);
        (centre + way * self.thick(0.95 * r), way)
    }

    /// Les dents qui dépassent bouche fermée.
    pub fn teeth(&self) -> Vec<Horn> {
        // (avancée, hauteur de la gencive, écart, longueur, demi-largeur, recul de la pointe)
        let tooth = match self.kind {
            HeadKind::Rodent => [0.9, -0.07, 0.02, 0.115, 0.019, 0.02],
            HeadKind::Carnivore => [0.84, -0.06, 0.055, 0.085, 0.014, 0.02],
            _ => return Vec::new(),
        };
        let [ahead, gum, out, long, half, back] = tooth;
        [1.0f32, -1.0]
            .map(|side| {
                let rings = [0.0f32, 0.3, 0.6, 0.85, 1.0].map(|t| {
                    // Une incisive finit en ciseau, une canine en pointe.
                    let size = if self.kind == HeadKind::Rodent {
                        1.0 - 0.12 * t
                    } else {
                        1.0 - 0.9 * t * t
                    };
                    Ring {
                        at: self.at(ahead - back * t * t, gum - long * t, side * out),
                        wide: self.side * self.thick(half * size),
                        high: self.axis * self.thick(0.9 * half * size * (1.0 - 0.6 * t * t)),
                        point: 0.0,
                    }
                });
                Horn {
                    bone: self.bone,
                    rings: rings.to_vec(),
                }
            })
            .to_vec()
    }
}
