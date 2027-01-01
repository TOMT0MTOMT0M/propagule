//! La recette : un arbre de segments en entiers quantifiés.

use crate::head::{most_eye_mm, HeadGene};
use crate::layout::Layout;
use crate::part::{Diet, Part, PartKind, Place, MAX_PARTS};
use crate::tissue::Tissue;
use std::fmt;

/// Nombre maximal de segments écrits dans une recette.
pub const MAX_SEGMENTS: usize = 64;
/// Nombre maximal d'os une fois les membres symétriques dédoublés.
pub const MAX_BONES: usize = 80;
/// Bornes de longueur d'un segment, en mm.
pub const LENGTH_RANGE: (u16, u16) = (20, 4000);
/// Bornes de rayon d'un segment, en mm. Les ailes d'une petite bête demandent des os de 3 mm.
pub const RADIUS_RANGE: (u16, u16) = (3, 1500);
/// Encombrement maximal de la créature sur chaque axe, en mm.
pub const MAX_EXTENT: i32 = 20_000;
/// Composante dominante de toute direction : les directions vivent sur la surface d'un cube.
pub const DIRECTION_UNIT: i8 = 127;

/// Rôle structurel d'un segment.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub enum SegmentKind {
    /// Corps : tronc, cou, queue. Un axe ne s'attache qu'à un autre axe.
    Axis,
    /// Membre : patte, bras, antenne. Son usage est déduit de sa géométrie.
    Limb,
}

/// Direction quantifiée, en repère de la créature. La plus grande composante vaut toujours
/// 127 en valeur absolue : une direction n'a donc qu'une seule écriture (précision ~0,5°).
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub struct Direction([i8; 3]);

impl Direction {
    /// Accepte des composantes déjà quantifiées, si elles sont bien sur le cube.
    pub fn from_quantized(v: [i8; 3]) -> Option<Self> {
        let peak = v.iter().map(|c| c.unsigned_abs()).max().unwrap_or(0);
        (peak == DIRECTION_UNIT.unsigned_abs()).then_some(Self(v))
    }

    /// Projette un vecteur quelconque sur le cube. `None` pour le vecteur nul.
    pub fn from_vector(v: [i32; 3]) -> Option<Self> {
        let peak = v.iter().map(|c| i64::from(*c).abs()).max().unwrap_or(0);
        if peak == 0 {
            return None;
        }
        let unit = i64::from(DIRECTION_UNIT);
        Some(Self(v.map(|c| {
            let scaled = i64::from(c) * unit * 2;
            // Arrondi au plus proche, symétrique autour de zéro.
            ((scaled + scaled.signum() * peak) / (2 * peak)) as i8
        })))
    }

    pub fn components(self) -> [i8; 3] {
        self.0
    }
}

/// Un nœud de l'arbre.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub struct Segment {
    /// Indice du parent dans la liste, `None` pour la racine.
    pub parent: Option<u8>,
    pub kind: SegmentKind,
    /// Membre dédoublé de l'autre côté du plan `x = 0`, avec toute sa descendance.
    /// Réservé aux membres attachés à un axe.
    pub mirrored: bool,
    /// Point d'attache le long du parent : 0 = début, 255 = bout. 0 pour la racine.
    pub attach: u8,
    pub direction: Direction,
    /// Longueur en mm.
    pub length: u16,
    /// Rayon au début du segment, en mm.
    pub radius_start: u16,
    /// Rayon au bout du segment, en mm.
    pub radius_end: u16,
    pub tissue: Tissue,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum RecipeError {
    Empty,
    TooManySegments {
        count: usize,
    },
    TooManyBones {
        count: usize,
    },
    NoRoot,
    SeveralRoots {
        segment: usize,
    },
    UnknownParent {
        segment: usize,
    },
    /// Le segment ne remonte pas jusqu'à la racine.
    Cycle {
        segment: usize,
    },
    BadRoot,
    AxisOnLimb {
        segment: usize,
    },
    BadMirror {
        segment: usize,
    },
    LengthOutOfRange {
        segment: usize,
    },
    RadiusOutOfRange {
        segment: usize,
    },
    /// Angle, voile ou griffe hors bornes.
    TissueOutOfRange {
        segment: usize,
    },
    ExtentTooLarge {
        extent_mm: i32,
    },
    TooManyParts {
        count: usize,
    },
    /// Pièce hors bornes, hors d'un segment d'axe, ou mal placée pour son genre.
    BadPart {
        part: usize,
    },
    SeveralMouths,
    /// Place choisie hors de la zone de pose de ce genre de pièce (`seat`).
    OffTrame {
        kind: PartKind,
    },
    /// Type de tête d'un autre régime, ou choisi sur un corps sans crâne.
    BadHead,
    /// Queue impossible sur ce corps, ou port choisi sans queue.
    BadTail,
    /// Appuis impossibles sur ce corps : moins de deux paires de pattes, ou aucune place où elles le
    /// portent.
    BadSupports,
}

impl fmt::Display for RecipeError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        write!(f, "invalid recipe: {self:?}")
    }
}

impl std::error::Error for RecipeError {}

/// Recette valide et en ordre canonique. Ne se construit que par [`Recipe::new`], donc
/// toute valeur de ce type respecte les bornes et le budget.
#[derive(Clone, Debug, PartialEq, Eq, Hash)]
pub struct Recipe {
    segments: Vec<Segment>,
    parts: Vec<Part>,
    diet: Option<Diet>,
    head: Option<HeadGene>,
}

impl Recipe {
    /// Valide l'arbre puis le range en ordre canonique : parcours en profondeur, enfants triés
    /// par le contenu de leur sous-arbre. L'ordre de la liste fournie est donc sans effet.
    pub fn new(segments: Vec<Segment>) -> Result<Self, RecipeError> {
        Self::with_parts(segments, Vec::new(), None)
    }

    /// Comme [`Recipe::new`], avec des pièces de surface, dont les places renvoient à la liste
    /// de segments fournie, et un régime.
    pub fn with_parts(
        segments: Vec<Segment>,
        parts: Vec<Part>,
        diet: Option<Diet>,
    ) -> Result<Self, RecipeError> {
        let children = check_tree(&segments)?;
        for (i, s) in segments.iter().enumerate() {
            check_fields(i, s, &segments)?;
        }
        if parts.len() > MAX_PARTS {
            return Err(RecipeError::TooManyParts { count: parts.len() });
        }
        if let Some(part) = parts.iter().position(|p| !p.is_valid(&segments)) {
            return Err(RecipeError::BadPart { part });
        }
        if parts.iter().filter(|p| p.kind == PartKind::Mouth).count() > 1 {
            return Err(RecipeError::SeveralMouths);
        }
        let (segments, parts) = canonical_order(&segments, &children, &parts);
        let recipe = Self {
            segments,
            parts,
            diet,
            head: None,
        };
        let bones = recipe.bone_count();
        if bones > MAX_BONES {
            return Err(RecipeError::TooManyBones { count: bones });
        }
        let extent_mm = Layout::of(&recipe).max_extent();
        if extent_mm > MAX_EXTENT {
            return Err(RecipeError::ExtentTooLarge { extent_mm });
        }
        Ok(recipe)
    }

    /// Segments en ordre canonique : un parent précède toujours ses enfants, la racine est en 0.
    pub fn segments(&self) -> &[Segment] {
        &self.segments
    }

    /// Pièces de surface écrites, en ordre canonique. Voir [`crate::part::worn`] pour celles que
    /// le corps porte vraiment.
    pub fn parts(&self) -> &[Part] {
        &self.parts
    }

    pub fn diet(&self) -> Option<Diet> {
        self.diet
    }

    /// Le type de tête écrit. `None` : la tête se lit sur le corps.
    pub fn head(&self) -> Option<HeadGene> {
        self.head
    }

    /// Un œil plus gros que ce crâne n'en porte ([`most_eye_mm`]) y est ramené : aucune recette n'en garde un, ni
    /// celle d'un ami (le décodeur refuse une suite d'octets qu'il ne réécrirait pas), ni celle d'une portée à la
    /// tête plus courte.
    pub fn with_head(mut self, head: Option<HeadGene>) -> Self {
        self.head = head;
        while let Some(most) = most_eye_mm(&self) {
            let layout = Layout::of(&self);
            let skull = layout.segments()[layout.head()].source;
            let mut shrunk = false;
            for part in &mut self.parts {
                let on_skull = usize::from(part.place.segment) == skull;
                if part.kind == PartKind::Eye && on_skull && part.size > most {
                    (part.size, shrunk) = (most, true);
                }
            }
            if !shrunk {
                break;
            }
            // L'ordre canonique lit les pièces ; deux têtes jumelles peuvent s'y échanger, d'où un tour de plus.
            if let Ok(children) = check_tree(&self.segments) {
                (self.segments, self.parts) =
                    canonical_order(&self.segments, &children, &self.parts);
            }
        }
        self
    }

    /// Le même être dans un autre corps : régime et tête sont gardés. Toute transformation d'un corps
    /// passe par ici, [`Recipe::with_parts`] ne sert qu'à en créer un.
    pub fn remade(&self, segments: Vec<Segment>, parts: Vec<Part>) -> Result<Self, RecipeError> {
        Ok(Self::with_parts(segments, parts, self.diet)?.with_head(self.head))
    }

    fn bone_count(&self) -> usize {
        let mut doubled = vec![false; self.segments.len()];
        for (i, s) in self.segments.iter().enumerate() {
            doubled[i] = s.mirrored || s.parent.is_some_and(|p| doubled[usize::from(p)]);
        }
        doubled.iter().map(|d| if *d { 2 } else { 1 }).sum()
    }
}

/// Vérifie qu'il y a une racine et que tout le reste en descend ; rend les listes d'enfants.
fn check_tree(segments: &[Segment]) -> Result<Vec<Vec<usize>>, RecipeError> {
    if segments.is_empty() {
        return Err(RecipeError::Empty);
    }
    if segments.len() > MAX_SEGMENTS {
        return Err(RecipeError::TooManySegments {
            count: segments.len(),
        });
    }
    let mut root = None;
    let mut children = vec![Vec::new(); segments.len()];
    for (i, s) in segments.iter().enumerate() {
        match s.parent.map(usize::from) {
            None if root.is_some() => return Err(RecipeError::SeveralRoots { segment: i }),
            None => root = Some(i),
            Some(p) if p >= segments.len() => {
                return Err(RecipeError::UnknownParent { segment: i })
            }
            Some(p) => children[p].push(i),
        }
    }
    let mut seen = vec![false; segments.len()];
    let mut stack = vec![root.ok_or(RecipeError::NoRoot)?];
    while let Some(i) = stack.pop() {
        seen[i] = true;
        stack.extend(&children[i]);
    }
    match seen.iter().position(|s| !s) {
        Some(segment) => Err(RecipeError::Cycle { segment }),
        None => Ok(children),
    }
}

fn check_fields(i: usize, s: &Segment, all: &[Segment]) -> Result<(), RecipeError> {
    let in_range = |v: u16, (lo, hi): (u16, u16)| (lo..=hi).contains(&v);
    if !in_range(s.length, LENGTH_RANGE) {
        return Err(RecipeError::LengthOutOfRange { segment: i });
    }
    if !in_range(s.radius_start, RADIUS_RANGE) || !in_range(s.radius_end, RADIUS_RANGE) {
        return Err(RecipeError::RadiusOutOfRange { segment: i });
    }
    if !s.tissue.is_valid() {
        return Err(RecipeError::TissueOutOfRange { segment: i });
    }
    let parent_kind = s.parent.map(|p| all[usize::from(p)].kind);
    match (s.kind, parent_kind) {
        (SegmentKind::Limb, None) => return Err(RecipeError::BadRoot),
        (SegmentKind::Axis, None) if s.attach != 0 || s.mirrored => {
            return Err(RecipeError::BadRoot)
        }
        (SegmentKind::Axis, Some(SegmentKind::Limb)) => {
            return Err(RecipeError::AxisOnLimb { segment: i })
        }
        _ => {}
    }
    let may_mirror = s.kind == SegmentKind::Limb && parent_kind == Some(SegmentKind::Axis);
    if s.mirrored && !may_mirror {
        return Err(RecipeError::BadMirror { segment: i });
    }
    Ok(())
}

fn canonical_order(
    segments: &[Segment],
    children: &[Vec<usize>],
    parts: &[Part],
) -> (Vec<Segment>, Vec<Part>) {
    /// Clé d'un sous-arbre : (profondeur, gènes) de chaque nœud, en profondeur d'abord.
    /// Puis les pièces de chaque nœud, qui ne départagent que des sous-arbres de mêmes gènes.
    /// Deux sous-arbres de même clé sont identiques, donc interchangeables.
    type Key = (
        Vec<(u8, [u8; crate::codec::GENE_BYTES])>,
        Vec<Vec<[u8; crate::codec::PART_BYTES]>>,
    );

    // La récursion est bornée par MAX_SEGMENTS.
    fn visit(
        i: usize,
        depth: u8,
        segments: &[Segment],
        children: &[Vec<usize>],
        parts: &[Part],
    ) -> (Key, Vec<usize>) {
        let mut subtrees: Vec<_> = children[i]
            .iter()
            .map(|c| visit(*c, depth + 1, segments, children, parts))
            .collect();
        subtrees.sort();
        let own = parts.iter().filter(|p| usize::from(p.place.segment) == i);
        let mut own: Vec<_> = own.map(crate::codec::part_bytes).collect();
        own.sort_unstable();
        let mut key = (
            vec![(depth, crate::codec::gene_bytes(&segments[i]))],
            vec![own],
        );
        let mut order = vec![i];
        for (k, o) in subtrees {
            key.0.extend(k.0);
            key.1.extend(k.1);
            order.extend(o);
        }
        (key, order)
    }

    let root = segments.iter().position(|s| s.parent.is_none());
    let (_, order) = visit(root.unwrap_or(0), 0, segments, children, parts);
    let mut new_index = vec![0u8; segments.len()];
    for (new, old) in order.iter().enumerate() {
        new_index[*old] = new as u8;
    }
    let moved = order.iter().map(|old| Segment {
        parent: segments[*old].parent.map(|p| new_index[usize::from(p)]),
        ..segments[*old]
    });
    let parts = parts.iter().map(|p| Part {
        place: Place {
            segment: new_index[usize::from(p.place.segment)],
            ..p.place
        },
        ..*p
    });
    let mut parts: Vec<Part> = parts.collect();
    parts.sort_unstable_by_key(crate::codec::part_bytes);
    (moved.collect(), parts)
}
