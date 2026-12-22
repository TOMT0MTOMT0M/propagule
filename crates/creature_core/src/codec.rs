//! Format binaire de la recette, version 1.
//!
//! ```text
//! en-tête (6 octets) : "PPGL" | version u8 | nombre de segments u8
//! segment (12 octets) : parent u8 (255 = racine) | drapeaux u8 | attache u8
//!                       | direction 3 x i8 | longueur u16 | rayon début u16 | rayon bout u16
//! ```
//! Petit-boutiste. Drapeaux : bit 0 = membre, bit 1 = symétrique, le reste à zéro.
//! Il n'existe qu'une suite d'octets valide par recette : toute autre écriture est refusée.

use crate::recipe::{Direction, Recipe, RecipeError, Segment, SegmentKind, MAX_SEGMENTS};
use std::fmt;

pub const MAGIC: [u8; 4] = *b"PPGL";
pub const FORMAT_VERSION: u8 = 1;
/// Octets d'un segment sans l'indice du parent.
pub(crate) const GENE_BYTES: usize = 11;
const HEADER_BYTES: usize = 6;
const SEGMENT_BYTES: usize = GENE_BYTES + 1;
/// Taille maximale d'une recette encodée ; à vérifier avant toute allocation côté réseau.
pub const MAX_ENCODED_BYTES: usize = HEADER_BYTES + SEGMENT_BYTES * MAX_SEGMENTS;

const NO_PARENT: u8 = u8::MAX;
const FLAG_LIMB: u8 = 1;
const FLAG_MIRRORED: u8 = 2;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum DecodeError {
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
    UnknownFlags {
        segment: usize,
    },
    BadDirection {
        segment: usize,
    },
    /// Le parent doit précéder l'enfant : c'est ce qui exclut les cycles dès la lecture.
    ParentAfterChild {
        segment: usize,
    },
    Invalid(RecipeError),
    /// Recette valide mais écrite dans un ordre non canonique.
    NotCanonical,
}

impl fmt::Display for DecodeError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        write!(f, "cannot decode recipe: {self:?}")
    }
}

impl std::error::Error for DecodeError {}

pub(crate) fn gene_bytes(s: &Segment) -> [u8; GENE_BYTES] {
    let mut flags = 0;
    if s.kind == SegmentKind::Limb {
        flags |= FLAG_LIMB;
    }
    if s.mirrored {
        flags |= FLAG_MIRRORED;
    }
    let [dx, dy, dz] = s.direction.components().map(|c| c as u8);
    let [l0, l1] = s.length.to_le_bytes();
    let [a0, a1] = s.radius_start.to_le_bytes();
    let [b0, b1] = s.radius_end.to_le_bytes();
    [flags, s.attach, dx, dy, dz, l0, l1, a0, a1, b0, b1]
}

pub fn encode(recipe: &Recipe) -> Vec<u8> {
    let segments = recipe.segments();
    let mut out = Vec::with_capacity(HEADER_BYTES + SEGMENT_BYTES * segments.len());
    out.extend(MAGIC);
    out.push(FORMAT_VERSION);
    out.push(segments.len() as u8);
    for s in segments {
        out.push(s.parent.unwrap_or(NO_PARENT));
        out.extend(gene_bytes(s));
    }
    out
}

/// Décode une entrée non fiable. Ne panique jamais.
pub fn decode(bytes: &[u8]) -> Result<Recipe, DecodeError> {
    if bytes.len() > MAX_ENCODED_BYTES {
        return Err(DecodeError::TooLarge { len: bytes.len() });
    }
    let Some((header, body)) = bytes.split_first_chunk::<HEADER_BYTES>() else {
        return Err(DecodeError::Truncated);
    };
    let [m0, m1, m2, m3, version, count] = *header;
    if [m0, m1, m2, m3] != MAGIC {
        return Err(DecodeError::BadMagic);
    }
    if version != FORMAT_VERSION {
        return Err(DecodeError::UnsupportedVersion(version));
    }
    let expected = HEADER_BYTES + SEGMENT_BYTES * usize::from(count);
    if bytes.len() != expected {
        return Err(DecodeError::LengthMismatch {
            expected,
            actual: bytes.len(),
        });
    }
    let segments = body
        .as_chunks::<SEGMENT_BYTES>()
        .0
        .iter()
        .enumerate()
        .map(|(i, chunk)| decode_segment(i, chunk))
        .collect::<Result<Vec<_>, _>>()?;
    let recipe = Recipe::new(segments).map_err(DecodeError::Invalid)?;
    if encode(&recipe) != bytes {
        return Err(DecodeError::NotCanonical);
    }
    Ok(recipe)
}

fn decode_segment(i: usize, chunk: &[u8; SEGMENT_BYTES]) -> Result<Segment, DecodeError> {
    let [parent, flags, attach, dx, dy, dz, l0, l1, a0, a1, b0, b1] = *chunk;
    if flags & !(FLAG_LIMB | FLAG_MIRRORED) != 0 {
        return Err(DecodeError::UnknownFlags { segment: i });
    }
    let parent = match parent {
        NO_PARENT => None,
        p if usize::from(p) < i => Some(p),
        _ => return Err(DecodeError::ParentAfterChild { segment: i }),
    };
    Ok(Segment {
        parent,
        kind: if flags & FLAG_LIMB != 0 {
            SegmentKind::Limb
        } else {
            SegmentKind::Axis
        },
        mirrored: flags & FLAG_MIRRORED != 0,
        attach,
        direction: Direction::from_quantized([dx as i8, dy as i8, dz as i8])
            .ok_or(DecodeError::BadDirection { segment: i })?,
        length: u16::from_le_bytes([l0, l1]),
        radius_start: u16::from_le_bytes([a0, a1]),
        radius_end: u16::from_le_bytes([b0, b1]),
    })
}
