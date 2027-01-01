//! Format binaire de la recette, versions 3 et 4 (ADR 0009).
//!
//! ```text
//! en-tête (6 octets) : "PPGL" | version u8 | nombre de segments u8
//! segment (37 octets) : parent u8 (255 = racine) | drapeaux u8 | attache u8
//!                       | direction 3 x i8 | longueur u16 | rayon début u16 | rayon bout u16
//!                       | os u8 | articulation u8 | flexion u8 | extension u8 | pied u8
//!                       | pousseur 4 x u8 | tireur 4 x u8 (section, levier, rapides, tendon)
//!                       | voile : genre u8, largeurs 2 x u16
//!                       | griffes : nombre u8, longueur u8, largeur u8, courbure u8
//!                       | cuirasse u8 | organe : genre u8, taille u8
//! fin (2 octets)     : régime u8 (0 = absent) | nombre de pièces u8
//! pièce (7 octets)   : genre u8 | segment u8 | attache u8 | angle u8 | taille u16
//!                       | symétrique u8
//! ```
//! La version 4 ne change que la fin :
//!
//! ```text
//! fin (4 octets)     : régime u8 | type de tête u8 (0 = lu sur le corps) | nuance u8
//!                       | nombre de pièces u8
//! pièce (12 octets)  : les 7 d'avant | forme u8 | 4 gènes u8 (réservés, à zéro)
//! ```
//! Petit-boutiste. Drapeaux : bit 0 = membre, bit 1 = symétrique, le reste à zéro. Un genre de
//! voile ou d'organe à 0, ou zéro griffe : absent, et le reste du champ est à zéro.
//! Il n'existe qu'une suite d'octets valide par recette : toute autre écriture est refusée.
//!
//! La version 1 (segments de 12 octets, sans chair) se lit toujours : chaque segment reçoit
//! [`Tissue::default_for`]. La version 2 s'arrête aux segments. Aucune des deux n'a de pièces ni
//! de régime. On écrit la plus petite version, à partir de la 3, qui contient la recette : sans type de
//! tête, c'est la 3, aux mêmes octets qu'avant.

use crate::head::{HeadGene, HeadType};
use crate::part::{Diet, Part, PartKind, Place, MAX_PARTS};
use crate::recipe::{Direction, Recipe, RecipeError, Segment, SegmentKind, MAX_SEGMENTS};
use crate::tissue::{Claws, Foot, Joint, Muscle, Organ, OrganKind, Tissue, Veil, VeilKind};
use std::fmt;

pub const MAGIC: [u8; 4] = *b"PPGL";
/// La plus récente qu'on sache lire.
pub const FORMAT_VERSION: u8 = 4;
/// Celle d'une recette sans type de tête.
const PLAIN_VERSION: u8 = 3;
/// Octets d'un segment sans l'indice du parent.
pub(crate) const GENE_BYTES: usize = SHAPE_BYTES + TISSUE_BYTES;
const SHAPE_BYTES: usize = 11;
const TISSUE_BYTES: usize = 25;
const HEADER_BYTES: usize = 6;
/// Segment de la version 1 : le parent et la forme.
const SEGMENT_BYTES_V1: usize = SHAPE_BYTES + 1;
const SEGMENT_BYTES: usize = SEGMENT_BYTES_V1 + TISSUE_BYTES;
/// Régime et nombre de pièces, après les segments (version 3).
const TRAILER_BYTES_V3: usize = 2;
const TRAILER_BYTES: usize = 4;
pub(crate) const PART_BYTES: usize = 7;
/// Forme et gènes d'une pièce (version 4). Aucune pièce ne s'en sert : toujours à zéro.
const RESERVED_BYTES: usize = 5;
/// Taille maximale d'une recette encodée ; à vérifier avant toute allocation côté réseau.
pub const MAX_ENCODED_BYTES: usize =
    HEADER_BYTES + SEGMENT_BYTES * MAX_SEGMENTS + TRAILER_BYTES + part_stride(4) * MAX_PARTS;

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
    /// Code d'articulation, de pied, de voile ou d'organe inconnu de cette version.
    UnknownGene {
        segment: usize,
    },
    /// Régime, type de tête, genre ou forme de pièce, ou drapeau de symétrie inconnu de cette version.
    UnknownTrailer,
    /// Le parent doit précéder l'enfant : c'est ce qui exclut les cycles dès la lecture.
    ParentAfterChild {
        segment: usize,
    },
    Invalid(RecipeError),
    /// Recette valide mais que l'encodeur n'écrirait pas ainsi : ordre des os ou des pièces, ou œil plus gros que son
    /// crâne n'en porte.
    NotCanonical,
}

impl fmt::Display for DecodeError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        write!(f, "cannot decode recipe: {self:?}")
    }
}

impl std::error::Error for DecodeError {}

/// Forme puis chair : à chair égale, l'ordre canonique est celui de la version 1.
pub(crate) fn gene_bytes(s: &Segment) -> [u8; GENE_BYTES] {
    let mut out = [0; GENE_BYTES];
    out[..SHAPE_BYTES].copy_from_slice(&shape_bytes(s));
    out[SHAPE_BYTES..].copy_from_slice(&tissue_bytes(&s.tissue));
    out
}

fn shape_bytes(s: &Segment) -> [u8; SHAPE_BYTES] {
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

fn tissue_bytes(t: &Tissue) -> [u8; TISSUE_BYTES] {
    let group = |m: Muscle| [m.bulk, m.lever, m.fast, m.tendon];
    let [e0, e1, e2, e3] = group(t.push);
    let [f0, f1, f2, f3] = group(t.pull);
    let [v, a0, a1, b0, b1] = t.veil.map_or([0; 5], |v| {
        let [a0, a1] = v.width_start.to_le_bytes();
        let [b0, b1] = v.width_end.to_le_bytes();
        [v.kind.code(), a0, a1, b0, b1]
    });
    let [c0, c1, c2, c3] = t
        .claws
        .map_or([0; 4], |c| [c.count, c.length_mm, c.width_mm, c.curve]);
    let [o0, o1] = t.organ.map_or([0; 2], |o| [o.kind.code(), o.size]);
    let (joint, foot) = (t.joint.code(), t.foot.code());
    [
        t.bone,
        joint,
        t.flexion,
        t.extension,
        foot,
        e0,
        e1,
        e2,
        e3,
        f0,
        f1,
        f2,
        f3,
        v,
        a0,
        a1,
        b0,
        b1,
        c0,
        c1,
        c2,
        c3,
        t.armor_mm,
        o0,
        o1,
    ]
}

pub(crate) fn part_bytes(p: &Part) -> [u8; PART_BYTES] {
    let [s0, s1] = p.size.to_le_bytes();
    let Place {
        segment,
        attach,
        angle,
    } = p.place;
    let kind = p.kind.code();
    [kind, segment, attach, angle, s0, s1, p.mirrored.into()]
}

/// Octets d'une pièce dans cette version.
const fn part_stride(version: u8) -> usize {
    if version > 3 {
        PART_BYTES + RESERVED_BYTES
    } else {
        PART_BYTES
    }
}

/// La plus petite version qui contient cette recette.
fn version_of(recipe: &Recipe) -> u8 {
    recipe.head().map_or(PLAIN_VERSION, |_| FORMAT_VERSION)
}

pub fn encode(recipe: &Recipe) -> Vec<u8> {
    write(recipe, version_of(recipe))
}

fn write(recipe: &Recipe, version: u8) -> Vec<u8> {
    let segments = recipe.segments();
    let parts = recipe.parts();
    let mut out = Vec::with_capacity(
        HEADER_BYTES
            + SEGMENT_BYTES * segments.len()
            + TRAILER_BYTES
            + part_stride(version) * parts.len(),
    );
    out.extend(MAGIC);
    out.push(version);
    out.push(segments.len() as u8);
    for s in segments {
        out.push(s.parent.unwrap_or(NO_PARENT));
        out.extend(shape_bytes(s));
        if version > 1 {
            out.extend(tissue_bytes(&s.tissue));
        }
    }
    if version > 2 {
        out.push(recipe.diet().map_or(0, Diet::code));
        if version > 3 {
            let head = recipe.head();
            out.extend(head.map_or([0; 2], |h| [h.kind.code(), h.nuance]));
        }
        out.push(parts.len() as u8);
        for part in parts {
            out.extend(part_bytes(part));
            out.resize(out.len() + part_stride(version) - PART_BYTES, 0);
        }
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
    let segment_bytes = match version {
        1 => SEGMENT_BYTES_V1,
        2..=FORMAT_VERSION => SEGMENT_BYTES,
        _ => return Err(DecodeError::UnsupportedVersion(version)),
    };
    let (body, trailer) = body
        .split_at_checked(segment_bytes * usize::from(count))
        .unwrap_or((body, &[]));
    let ending = match trailer {
        _ if version < 3 => 0,
        [_, parts, ..] if version == 3 => {
            TRAILER_BYTES_V3 + part_stride(version) * usize::from(*parts)
        }
        _ if version == 3 => TRAILER_BYTES_V3,
        [_, _, _, parts, ..] => TRAILER_BYTES + part_stride(version) * usize::from(*parts),
        _ => TRAILER_BYTES,
    };
    let expected = HEADER_BYTES + segment_bytes * usize::from(count) + ending;
    if bytes.len() != expected {
        return Err(DecodeError::LengthMismatch {
            expected,
            actual: bytes.len(),
        });
    }
    let segments = body
        .chunks_exact(segment_bytes)
        .enumerate()
        .map(|(i, chunk)| decode_segment(i, chunk))
        .collect::<Result<Vec<_>, _>>()?;
    let (diet, head, parts) =
        decode_trailer(trailer, version).ok_or(DecodeError::UnknownTrailer)?;
    let recipe = Recipe::with_parts(segments, parts, diet)
        .map_err(DecodeError::Invalid)?
        .with_head(head);
    // Une version 4 sans rien de neuf s'écrit en version 3 : une seule suite d'octets par recette.
    let wasted = version > version_of(&recipe);
    if wasted || write(&recipe, version) != bytes {
        return Err(DecodeError::NotCanonical);
    }
    Ok(recipe)
}

/// Régime, tête, pièces.
type Trailer = (Option<Diet>, Option<HeadGene>, Vec<Part>);

/// `None` si un code est inconnu, ou un octet réservé rempli. Vide avant la version 3.
fn decode_trailer(trailer: &[u8], version: u8) -> Option<Trailer> {
    let (diet, kind, nuance, parts) = match (version, trailer) {
        (3, [diet, _, parts @ ..]) => (diet, 0, 0, parts),
        (4, [diet, kind, nuance, _, parts @ ..]) => (diet, *kind, *nuance, parts),
        _ => return Some((None, None, Vec::new())),
    };
    // Une nuance sans type est rattrapée par le contrôle d'écriture canonique.
    let head = match kind {
        0 => None,
        code => Some(HeadGene {
            kind: HeadType::from_code(code)?,
            nuance,
        }),
    };
    let diet = match diet {
        0 => None,
        code => Some(Diet::from_code(*code)?),
    };
    let part = |chunk: &[u8]| {
        let (&[kind, segment, attach, angle, s0, s1, mirrored], reserved) =
            chunk.split_first_chunk::<PART_BYTES>()?;
        if reserved.iter().any(|b| *b != 0) {
            return None;
        }
        Some(Part {
            kind: PartKind::from_code(kind)?,
            place: Place {
                segment,
                attach,
                angle,
            },
            size: u16::from_le_bytes([s0, s1]),
            mirrored: match mirrored {
                0 => false,
                1 => true,
                _ => return None,
            },
        })
    };
    let parts = parts.chunks_exact(part_stride(version)).map(part);
    Some((diet, head, parts.collect::<Option<_>>()?))
}

fn decode_segment(i: usize, chunk: &[u8]) -> Result<Segment, DecodeError> {
    let Some((shape, tissue)) = chunk.split_first_chunk::<SEGMENT_BYTES_V1>() else {
        return Err(DecodeError::Truncated);
    };
    let [parent, flags, attach, dx, dy, dz, l0, l1, a0, a1, b0, b1] = *shape;
    if flags & !(FLAG_LIMB | FLAG_MIRRORED) != 0 {
        return Err(DecodeError::UnknownFlags { segment: i });
    }
    let parent = match parent {
        NO_PARENT => None,
        p if usize::from(p) < i => Some(p),
        _ => return Err(DecodeError::ParentAfterChild { segment: i }),
    };
    let kind = if flags & FLAG_LIMB != 0 {
        SegmentKind::Limb
    } else {
        SegmentKind::Axis
    };
    let tissue = match tissue.first_chunk() {
        Some(genes) => decode_tissue(genes).ok_or(DecodeError::UnknownGene { segment: i })?,
        None => Tissue::default_for(kind),
    };
    Ok(Segment {
        parent,
        kind,
        mirrored: flags & FLAG_MIRRORED != 0,
        attach,
        direction: Direction::from_quantized([dx as i8, dy as i8, dz as i8])
            .ok_or(DecodeError::BadDirection { segment: i })?,
        length: u16::from_le_bytes([l0, l1]),
        radius_start: u16::from_le_bytes([a0, a1]),
        radius_end: u16::from_le_bytes([b0, b1]),
        tissue,
    })
}

/// `None` si un code est inconnu. Un champ absent mais rempli est rattrapé par le contrôle
/// d'écriture canonique.
fn decode_tissue(genes: &[u8; TISSUE_BYTES]) -> Option<Tissue> {
    let [bone, joint, flexion, extension, foot, e0, e1, e2, e3, f0, f1, f2, f3, v, a0, a1, b0, b1, c0, c1, c2, c3, armor_mm, o0, o1] =
        *genes;
    let group = |[bulk, lever, fast, tendon]: [u8; 4]| Muscle {
        bulk,
        lever,
        fast,
        tendon,
    };
    Some(Tissue {
        bone,
        joint: Joint::from_code(joint)?,
        flexion,
        extension,
        foot: Foot::from_code(foot)?,
        push: group([e0, e1, e2, e3]),
        pull: group([f0, f1, f2, f3]),
        veil: match v {
            0 => None,
            code => Some(Veil {
                kind: VeilKind::from_code(code)?,
                width_start: u16::from_le_bytes([a0, a1]),
                width_end: u16::from_le_bytes([b0, b1]),
            }),
        },
        claws: (c0 > 0).then_some(Claws {
            count: c0,
            length_mm: c1,
            width_mm: c2,
            curve: c3,
        }),
        armor_mm,
        organ: match o0 {
            0 => None,
            code => Some(Organ {
                kind: OrganKind::from_code(code)?,
                size: o1,
            }),
        },
    })
}
