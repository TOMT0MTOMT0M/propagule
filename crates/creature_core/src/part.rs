//! Pièces de surface du format 3 : bouche et yeux posés sur la peau, et gène de régime.
//!
//! Une place est une coordonnée de recette : segment, attache, angle. [`Spot`] la traduit en un
//! point des capsules de la pose de repos, en entiers. Une recette sans bouche (ou sans yeux)
//! reçoit celle (ou ceux) de [`implied`], là où la peau les pose depuis toujours.

use crate::fixed::{cos_turn, sin_turn, UNIT};
use crate::layout::{Layout, PlacedSegment};
use crate::recipe::{Recipe, Segment, SegmentKind};
use crate::tissue::gene_enum;
use crate::tuning::*;

/// Nombre maximal de pièces d'une recette.
pub const MAX_PARTS: usize = 16;
/// Bornes de taille d'une pièce, en mm.
pub const PART_SIZE_RANGE: (u16, u16) = (2, 3_000);
/// Angle du dessous ; 0 est le dessus, 64 le flanc gauche.
pub const UNDER: u8 = 128;

gene_enum!(
    PartKind {
        /// `size` : longueur de la fente.
        Mouth = 1,
        /// `size` : diamètre du globe.
        Eye = 2,
        /// Réservés : lus et écrits, sans effet pour l'instant.
        Nostril = 3,
        Ear = 4,
    }
);

gene_enum!(
    /// Ce que la bête digère. Une recette sans régime garde les règles d'avant le format 3.
    Diet {
        /// Brouteur : des boyaux longs, qui pèsent ([`GRAZER_GUT_PM`]).
        Grazer = 1,
        /// Mêle-tout.
        Omnivore = 2,
    }
);

/// Un point de la peau, en coordonnées de recette.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash, PartialOrd, Ord)]
pub struct Place {
    /// Segment d'axe qui porte la pièce.
    pub segment: u8,
    /// 0 = début, 255 = bout. Sur un segment qui finit le corps, le bout arrondi compte dans la
    /// longueur : 255 est la pointe du museau.
    pub attach: u8,
    /// Tour de l'axe en 256 pas : 0 dessus, 64 flanc gauche, 128 dessous.
    pub angle: u8,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub struct Part {
    pub kind: PartKind,
    pub place: Place,
    /// En mm.
    pub size: u16,
    /// Dédoublée de l'autre côté. L'original s'écrit toujours à gauche (angle de 1 à 127).
    pub mirrored: bool,
}

impl Part {
    /// La bouche est unique, sur la ligne médiane ; une paire n'est jamais à cheval dessus.
    pub(crate) fn is_valid(&self, segments: &[Segment]) -> bool {
        let on_axis = segments
            .get(usize::from(self.place.segment))
            .is_some_and(|s| s.kind == SegmentKind::Axis);
        let median = self.place.angle.is_multiple_of(UNDER);
        let (low, high) = PART_SIZE_RANGE;
        on_axis
            && (low..=high).contains(&self.size)
            && (!self.mirrored || (1..UNDER).contains(&self.place.angle))
            && (self.kind != PartKind::Mouth || (median && !self.mirrored))
    }

    /// Angles des exemplaires de la pièce : un, ou deux si elle est symétrique.
    pub fn angles(&self) -> impl Iterator<Item = u8> {
        let twin = self.mirrored.then(|| self.place.angle.wrapping_neg());
        std::iter::once(self.place.angle).chain(twin)
    }
}

/// Vecteurs du repère d'un segment, en [`UNIT`] : axe, dessus, côté gauche.
pub(crate) struct Frame {
    pub axis: [i64; 3],
    pub up: [i64; 3],
    pub side: [i64; 3],
}

pub(crate) fn dot(a: [i64; 3], b: [i64; 3]) -> i64 {
    (0..3).map(|k| a[k] * b[k]).sum()
}

/// Ramène un vecteur à la longueur [`UNIT`] ; le vecteur nul reste nul.
pub(crate) fn unit(v: [i64; 3]) -> [i64; 3] {
    let length = dot(v, v).isqrt().max(1);
    v.map(|c| c * UNIT / length)
}

impl Frame {
    pub fn of(s: &PlacedSegment) -> Self {
        let axis = unit(std::array::from_fn(|k| i64::from(s.end[k] - s.start[k])));
        let up = [
            -axis[0] * axis[1] / UNIT,
            UNIT - axis[1] * axis[1] / UNIT,
            -axis[2] * axis[1] / UNIT,
        ];
        // Segment vertical : le dessus est la nuque, vers l'arrière si la tête se dresse.
        let up = if dot(up, up) < (UNIT / 64).pow(2) {
            [0, 0, -axis[1].signum() * UNIT]
        } else {
            unit(up)
        };
        let cross = |a: [i64; 3], b: [i64; 3]| {
            [(1, 2), (2, 0), (0, 1)].map(|(i, j)| (a[i] * b[j] - a[j] * b[i]) / UNIT)
        };
        Self {
            axis,
            up,
            side: cross(up, axis),
        }
    }

    /// Direction perpendiculaire à l'axe, à cet angle.
    pub fn radial(&self, angle: u8) -> [i64; 3] {
        let (sin, cos) = (
            sin_turn(angle.into(), UNDER.into()),
            cos_turn(angle.into(), UNDER.into()),
        );
        std::array::from_fn(|k| (self.up[k] * cos + self.side[k] * sin) / UNIT)
    }
}

/// Un point de la peau des capsules.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Spot {
    /// En mm, repère de la créature.
    pub position: [i32; 3],
    /// Distance le long de l'axe depuis le début du segment, bout arrondi compris, en mm.
    pub along: i32,
    /// Longueur du segment, bout arrondi compris, en mm.
    pub reach: i32,
    /// Rayon du segment à cet endroit, en mm.
    pub radius: i32,
}

impl Spot {
    /// `None` si le segment n'existe pas.
    pub fn of(layout: &Layout, place: Place) -> Option<Self> {
        let source = usize::from(place.segment);
        let index = layout.segments().iter().position(|s| s.source == source)?;
        let s = &layout.segments()[index];
        let frame = Frame::of(s);
        let cap = if layout.is_axis_tip(index) {
            s.radius_end
        } else {
            0
        };
        let reach = s.length + cap;
        let along = reach * i32::from(place.attach) / 255;
        let body = along.min(s.length);
        let radius = s.radius_start + (s.radius_end - s.radius_start) * body / s.length;
        // Sur le bout arrondi, la peau se referme en demi-sphère.
        let over = i64::from(along - body);
        let out = (i64::from(radius).pow(2) - over * over).max(0).isqrt();
        let radial = frame.radial(place.angle);
        Some(Self {
            position: std::array::from_fn(|k| {
                let offset = frame.axis[k] * i64::from(along) + radial[k] * out;
                s.start[k] + (offset / UNIT) as i32
            }),
            along,
            reach,
            radius,
        })
    }
}

/// Bouche et yeux d'une recette qui n'en dit rien : la fente au bout du museau, une paire d'yeux
/// aux deux cinquièmes de la tête. Mêmes places que `creature_mesh::coat`.
pub fn implied(layout: &Layout) -> [Part; 2] {
    let head = &layout.segments()[layout.head()];
    let segment = head.source as u8;
    let along = head.length * IMPLIED_EYE_ALONG_PM / 1_000;
    let radius =
        head.radius_start + (head.radius_end - head.radius_start) * IMPLIED_EYE_ALONG_PM / 1_000;
    let size = |mm: i32| (mm as u16).clamp(PART_SIZE_RANGE.0, PART_SIZE_RANGE.1);
    [
        Part {
            kind: PartKind::Mouth,
            place: Place {
                segment,
                attach: 255,
                angle: UNDER,
            },
            size: size(head.length * IMPLIED_MOUTH_PM / 1_000),
            mirrored: false,
        },
        Part {
            kind: PartKind::Eye,
            place: Place {
                segment,
                // Arrondi au plus proche.
                attach: ((along * 510 / (head.length + head.radius_end) + 1) / 2) as u8,
                angle: IMPLIED_EYE_ANGLE,
            },
            size: size(radius / 2),
            mirrored: true,
        },
    ]
}

/// Les pièces écrites, complétées par celles que la recette passe sous silence.
pub fn worn(recipe: &Recipe, layout: &Layout) -> Vec<Part> {
    let written = recipe.parts();
    let silent = |p: &Part| written.iter().all(|w| w.kind != p.kind);
    let implied = implied(layout).into_iter().filter(silent);
    written.iter().copied().chain(implied).collect()
}
