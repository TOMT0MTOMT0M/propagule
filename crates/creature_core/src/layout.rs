//! Pose de repos : la recette dépliée en capsules placées dans l'espace, symétries comprises.
//! Sert aux statistiques, aux collisions de jeu et au squelette. En entiers (mm).

use crate::recipe::{Recipe, Segment, SegmentKind};

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Side {
    /// Écrit tel quel dans la recette.
    Original,
    /// Copie reflétée par le plan `x = 0`.
    Mirror,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct PlacedSegment {
    /// Indice du segment d'origine dans la recette.
    pub source: usize,
    pub side: Side,
    /// Indice du parent dans [`Layout::segments`], toujours inférieur au sien.
    pub parent: Option<usize>,
    pub kind: SegmentKind,
    pub start: [i32; 3],
    pub end: [i32; 3],
    pub radius_start: i32,
    pub radius_end: i32,
    /// Longueur gravée dans la recette, en mm.
    pub length: i32,
    /// Position de l'attache sur le parent, 0 à 255.
    pub attach: i32,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Layout {
    segments: Vec<PlacedSegment>,
}

impl Layout {
    pub fn of(recipe: &Recipe) -> Self {
        let mut placed: Vec<PlacedSegment> = Vec::new();
        // Pour chaque segment de la recette, l'indice de son original et de sa copie.
        let mut copies: Vec<(usize, Option<usize>)> = Vec::new();
        for (source, s) in recipe.segments().iter().enumerate() {
            let (parent, parent_mirror) = match s.parent {
                Some(p) => {
                    let (original, mirror) = copies[usize::from(p)];
                    (Some(original), mirror)
                }
                None => (None, None),
            };
            let original = placed.len();
            placed.push(place(source, s, Side::Original, parent, &placed));
            // Un membre symétrique dont le parent n'est pas dédoublé part du même point.
            let mirror_parent = parent_mirror.or(if s.mirrored { parent } else { None });
            let mirror = mirror_parent.map(|p| {
                placed.push(place(source, s, Side::Mirror, Some(p), &placed));
                placed.len() - 1
            });
            copies.push((original, mirror));
        }
        Self { segments: placed }
    }

    pub fn segments(&self) -> &[PlacedSegment] {
        &self.segments
    }

    /// Boîte englobante, rayons compris.
    pub fn bounds(&self) -> ([i32; 3], [i32; 3]) {
        let mut lo = [i32::MAX; 3];
        let mut hi = [i32::MIN; 3];
        for s in &self.segments {
            for (p, r) in [(s.start, s.radius_start), (s.end, s.radius_end)] {
                for axis in 0..3 {
                    lo[axis] = lo[axis].min(p[axis] - r);
                    hi[axis] = hi[axis].max(p[axis] + r);
                }
            }
        }
        (lo, hi)
    }

    pub fn max_extent(&self) -> i32 {
        let (lo, hi) = self.bounds();
        (0..3).map(|a| hi[a] - lo[a]).max().unwrap_or(0)
    }
}

fn place(
    source: usize,
    s: &Segment,
    side: Side,
    parent: Option<usize>,
    placed: &[PlacedSegment],
) -> PlacedSegment {
    let attach = i32::from(s.attach);
    let start = parent.map_or([0; 3], |p| {
        let p = &placed[p];
        std::array::from_fn(|a| p.start[a] + (p.end[a] - p.start[a]) * attach / 255)
    });
    let mut d = s.direction.components().map(i64::from);
    if side == Side::Mirror {
        d[0] = -d[0];
    }
    // Norme de la direction en 1/1024, pour garder la longueur juste au mm.
    let norm = (d.iter().map(|c| c * c).sum::<i64>() << 20).isqrt();
    let length = i64::from(s.length);
    PlacedSegment {
        source,
        side,
        parent,
        kind: s.kind,
        start,
        end: std::array::from_fn(|a| start[a] + round_div((d[a] * length) << 10, norm)),
        radius_start: i32::from(s.radius_start),
        radius_end: i32::from(s.radius_end),
        length: i32::from(s.length),
        attach,
    }
}

/// Division arrondie au plus proche, symétrique autour de zéro : une copie reflétée est
/// l'exacte image de l'original.
fn round_div(value: i64, divisor: i64) -> i32 {
    ((value + value.signum() * divisor / 2) / divisor) as i32
}
