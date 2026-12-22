//! Format binaire de la recette de cellule, version 1.
//!
//! ```text
//! en-tête (6 octets)  : "PPGC" | version u8 | nombre d'organites u8
//! membrane (32 octets): 32 rayons u8, à partir de l'avant
//! organite (5 octets) : type u8 | direction u8 | profondeur u8 | taille u8 | angle u8
//! ```
//! Il n'existe qu'une suite d'octets valide par recette : toute autre écriture est refusée.

use super::{CellError, CellRecipe, Organelle, OrganelleKind, MAX_ORGANELLES, RIM_KNOTS};
use std::fmt;

pub const MAGIC: [u8; 4] = *b"PPGC";
pub const FORMAT_VERSION: u8 = 1;
const HEADER_BYTES: usize = 6;
const ORGANELLE_BYTES: usize = 5;
/// Taille maximale encodée ; à vérifier avant toute allocation côté réseau.
pub const MAX_ENCODED_BYTES: usize = HEADER_BYTES + RIM_KNOTS + ORGANELLE_BYTES * MAX_ORGANELLES;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum CellDecodeError {
    TooLarge {
        len: usize,
    },
    Truncated,
    BadMagic,
    UnsupportedVersion(u8),
    LengthMismatch {
        expected: usize,
        actual: usize,
    },
    UnknownOrganelle {
        organelle: usize,
    },
    Invalid(CellError),
    /// Recette valide mais organites écrits dans le désordre.
    NotCanonical,
}

impl fmt::Display for CellDecodeError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        write!(f, "cannot decode cell recipe: {self:?}")
    }
}

impl std::error::Error for CellDecodeError {}

pub fn encode(recipe: &CellRecipe) -> Vec<u8> {
    let organelles = recipe.organelles();
    let len = HEADER_BYTES + RIM_KNOTS + ORGANELLE_BYTES * organelles.len();
    let mut out = Vec::with_capacity(len);
    out.extend(MAGIC);
    out.push(FORMAT_VERSION);
    out.push(organelles.len() as u8);
    out.extend(recipe.rim());
    for o in organelles {
        out.extend([o.kind as u8, o.bearing, o.depth, o.size, o.angle]);
    }
    out
}

/// Décode une entrée non fiable. Ne panique jamais.
pub fn decode(bytes: &[u8]) -> Result<CellRecipe, CellDecodeError> {
    if bytes.len() > MAX_ENCODED_BYTES {
        return Err(CellDecodeError::TooLarge { len: bytes.len() });
    }
    let (header, body) = bytes
        .split_first_chunk::<HEADER_BYTES>()
        .ok_or(CellDecodeError::Truncated)?;
    let [m0, m1, m2, m3, version, count] = *header;
    if [m0, m1, m2, m3] != MAGIC {
        return Err(CellDecodeError::BadMagic);
    }
    if version != FORMAT_VERSION {
        return Err(CellDecodeError::UnsupportedVersion(version));
    }
    let expected = HEADER_BYTES + RIM_KNOTS + ORGANELLE_BYTES * usize::from(count);
    if bytes.len() != expected {
        return Err(CellDecodeError::LengthMismatch {
            expected,
            actual: bytes.len(),
        });
    }
    let (rim, rest) = body
        .split_first_chunk::<RIM_KNOTS>()
        .ok_or(CellDecodeError::Truncated)?;
    let mut organelles = Vec::with_capacity(usize::from(count));
    for (i, chunk) in rest.as_chunks::<ORGANELLE_BYTES>().0.iter().enumerate() {
        let [kind, bearing, depth, size, angle] = *chunk;
        organelles.push(Organelle {
            kind: OrganelleKind::from_code(kind)
                .ok_or(CellDecodeError::UnknownOrganelle { organelle: i })?,
            bearing,
            depth,
            size,
            angle,
        });
    }
    if !organelles.is_sorted() {
        return Err(CellDecodeError::NotCanonical);
    }
    CellRecipe::new(*rim, organelles).map_err(CellDecodeError::Invalid)
}
