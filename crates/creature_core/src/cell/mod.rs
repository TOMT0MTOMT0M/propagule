//! Recette d'une cellule : contour de membrane et organites, en entiers quantifiés.
//!
//! Repère : +X vers l'avant, angles comptés de +X vers +Y. Le rayon unité est le cercle qui
//! contient la cellule ; la taille réelle vient de la simulation, jamais de la recette.

pub mod angle;
pub mod codec;
pub mod presets;
pub mod random;
pub mod stats;
pub mod varied;

pub use codec::{decode, encode, CellDecodeError, MAX_ENCODED_BYTES};
pub use random::random_cell;
pub use stats::{Beater, CellStats};
pub use varied::{planned_cell, resized, rim_distance, varied_cell, BodyPlan};

use angle::{cos, sin, UNIT};
use std::fmt;

/// Nombre de rayons qui décrivent la membrane, à intervalles réguliers.
pub const RIM_KNOTS: usize = 32;
/// Rayon unité dans l'échelle quantifiée. Le plus grand rayon d'une recette vaut toujours
/// cela : une forme n'a donc qu'une seule écriture.
pub const FULL_RADIUS: u8 = u8::MAX;
/// Plus petit rayon permis : exclut les membranes pincées sur elles-mêmes.
pub const MIN_RADIUS: u8 = 90;
/// Écart maximal entre deux rayons voisins : la membrane reste lisse.
pub const MAX_RADIUS_STEP: u8 = 48;
pub const MAX_ORGANELLES: usize = 16;
/// Bornes du rayon d'un organite, en 255e du rayon unité.
pub const SIZE_RANGE: (u8, u8) = (20, 110);

/// Organites de PROPAGULE. Le rôle vient du type, l'effet vient de la taille et de la place.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash, PartialOrd, Ord)]
pub enum OrganelleKind {
    /// Battant : lame souple ancrée dans la membrane, qui bat et pousse la cellule.
    Beater = 0,
    /// Cornue : poche recourbée où la nourriture est dissoute.
    Retort = 1,
    /// Grenier : grappe de grains où l'énergie est mise de côté.
    Garner = 2,
    /// Braise : foyer unique qui brûle l'énergie. Plus elle est grosse, moins nager coûte.
    Ember = 3,
}

impl OrganelleKind {
    pub fn from_code(code: u8) -> Option<Self> {
        [Self::Beater, Self::Retort, Self::Garner, Self::Ember]
            .into_iter()
            .find(|k| *k as u8 == code)
    }
}

/// Un organite, placé en coordonnées polaires : il ne peut donc pas sortir de la membrane.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash, PartialOrd, Ord)]
pub struct Organelle {
    pub kind: OrganelleKind,
    /// Direction depuis le centre, en 256e de tour. 0 si l'organite est au centre.
    pub bearing: u8,
    /// Distance au centre, en 255e du rayon de la membrane dans cette direction.
    /// 255 = sur la membrane, obligatoire pour un battant.
    pub depth: u8,
    /// Rayon, en 255e du rayon unité.
    pub size: u8,
    /// Orientation, en 256e de tour. Un battant pointe vers l'extérieur et pousse à l'opposé.
    pub angle: u8,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum CellError {
    /// Le plus grand rayon doit valoir `FULL_RADIUS`.
    NotNormalized,
    RadiusTooSmall {
        knot: usize,
    },
    RimTooSteep {
        knot: usize,
    },
    TooManyOrganelles {
        count: usize,
    },
    /// Sans battant, sans cornue ou sans braise, la cellule ne peut pas vivre.
    MissingOrganelle(OrganelleKind),
    SeveralEmbers,
    SizeOutOfRange {
        organelle: usize,
    },
    /// Battant hors de la membrane ou tourné vers l'intérieur, organite interne qui dépasse,
    /// ou organite central avec une direction.
    BadPlacement {
        organelle: usize,
    },
    Overlap {
        first: usize,
        second: usize,
    },
}

impl fmt::Display for CellError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        write!(f, "invalid cell recipe: {self:?}")
    }
}

impl std::error::Error for CellError {}

/// Recette valide et canonique : ne se construit que par [`CellRecipe::new`].
#[derive(Clone, Debug, PartialEq, Eq, Hash)]
pub struct CellRecipe {
    rim: [u8; RIM_KNOTS],
    organelles: Vec<Organelle>,
}

impl CellRecipe {
    /// Valide la recette et trie les organites : leur ordre de saisie est sans effet.
    /// Les indices des erreurs suivent l'ordre trié.
    pub fn new(rim: [u8; RIM_KNOTS], mut organelles: Vec<Organelle>) -> Result<Self, CellError> {
        check_rim(&rim)?;
        if organelles.len() > MAX_ORGANELLES {
            return Err(CellError::TooManyOrganelles {
                count: organelles.len(),
            });
        }
        organelles.sort_unstable();
        for kind in [
            OrganelleKind::Beater,
            OrganelleKind::Retort,
            OrganelleKind::Ember,
        ] {
            if organelles.iter().all(|o| o.kind != kind) {
                return Err(CellError::MissingOrganelle(kind));
            }
        }
        // La braise a le code le plus grand : une seconde serait avant-dernière.
        if organelles.iter().rev().nth(1).map(|o| o.kind) == Some(OrganelleKind::Ember) {
            return Err(CellError::SeveralEmbers);
        }
        let recipe = Self { rim, organelles };
        recipe.check_organelles()?;
        Ok(recipe)
    }

    pub fn rim(&self) -> &[u8; RIM_KNOTS] {
        &self.rim
    }

    /// Organites en ordre canonique.
    pub fn organelles(&self) -> &[Organelle] {
        &self.organelles
    }

    /// Rayon de la membrane dans une direction (65536e de tour), en [`UNIT`].
    ///
    /// Spline cubique uniforme : courbure continue, donc aucune facette, et jamais plus
    /// grande que le plus grand rayon de la recette.
    pub fn radius_at(&self, angle: u16) -> i32 {
        const SPAN: i64 = 65_536 / RIM_KNOTS as i64;
        let knot = (i64::from(angle) / SPAN) as usize;
        let u = i64::from(angle) % SPAN;
        let v = SPAN - u;
        let cube = SPAN * SPAN * SPAN;
        let weights = [
            v * v * v,
            3 * u * u * u - 6 * SPAN * u * u + 4 * cube,
            3 * v * v * v - 6 * SPAN * v * v + 4 * cube,
            u * u * u,
        ];
        let sum: i64 = weights
            .iter()
            .enumerate()
            .map(|(i, w)| w * i64::from(self.rim[(knot + RIM_KNOTS - 1 + i) % RIM_KNOTS]))
            .sum();
        (sum * i64::from(UNIT) / (6 * cube * i64::from(FULL_RADIUS))) as i32
    }

    /// Point de la membrane dans une direction, en [`UNIT`].
    pub fn rim_point(&self, angle: u16) -> (i32, i32) {
        polar(self.radius_at(angle), angle)
    }

    /// Centre d'un organite, en [`UNIT`].
    pub fn position(&self, organelle: &Organelle) -> (i32, i32) {
        let bearing = widen(organelle.bearing);
        let depth = i32::from(organelle.depth);
        polar(
            self.radius_at(bearing) * depth / i32::from(u8::MAX),
            bearing,
        )
    }

    fn check_organelles(&self) -> Result<(), CellError> {
        for (i, o) in self.organelles.iter().enumerate() {
            if !(SIZE_RANGE.0..=SIZE_RANGE.1).contains(&o.size) {
                return Err(CellError::SizeOutOfRange { organelle: i });
            }
            let fits = if o.kind == OrganelleKind::Beater {
                // Au plus 75° autour de la direction qui sort de la cellule.
                let lean = widen(o.angle.wrapping_sub(o.bearing));
                o.depth == u8::MAX && cos(lean) >= UNIT * 259 / 1000
            } else {
                let rim = self.radius_at(widen(o.bearing));
                let room = rim - rim * i32::from(o.depth) / i32::from(u8::MAX);
                size_units(o) <= room && (o.depth > 0 || o.bearing == 0)
            };
            if !fits {
                return Err(CellError::BadPlacement { organelle: i });
            }
        }
        let placed: Vec<_> = self.organelles.iter().map(|o| self.position(o)).collect();
        for second in 1..placed.len() {
            for first in 0..second {
                let (dx, dy) = (
                    placed[first].0 - placed[second].0,
                    placed[first].1 - placed[second].1,
                );
                // Les organites sont mous : un quart de recouvrement est toléré.
                let sizes =
                    size_units(&self.organelles[first]) + size_units(&self.organelles[second]);
                let apart = sizes * 3 / 4;
                if dx * dx + dy * dy < apart * apart {
                    return Err(CellError::Overlap { first, second });
                }
            }
        }
        Ok(())
    }
}

/// Angle d'une recette (256e de tour) en 65536e de tour.
pub fn widen(angle: u8) -> u16 {
    u16::from(angle) << 8
}

/// Rayon d'un organite, en [`UNIT`].
pub fn size_units(organelle: &Organelle) -> i32 {
    i32::from(organelle.size) * UNIT / i32::from(u8::MAX)
}

fn polar(radius: i32, angle: u16) -> (i32, i32) {
    (radius * cos(angle) / UNIT, radius * sin(angle) / UNIT)
}

fn check_rim(rim: &[u8; RIM_KNOTS]) -> Result<(), CellError> {
    if !rim.contains(&FULL_RADIUS) {
        return Err(CellError::NotNormalized);
    }
    for (knot, &radius) in rim.iter().enumerate() {
        if radius < MIN_RADIUS {
            return Err(CellError::RadiusTooSmall { knot });
        }
        if radius.abs_diff(rim[(knot + 1) % RIM_KNOTS]) > MAX_RADIUS_STEP {
            return Err(CellError::RimTooSteep { knot });
        }
    }
    Ok(())
}
