//! Lignes de trame : les courbes de la peau où une bouche ou un œil peut glisser (spec 011).
//!
//! Elles suivent les capsules de la pose de repos, pas le maillage. Chaque point porte sa
//! coordonnée de recette, à renvoyer telle quelle dans les choix du joueur.

use crate::layout::Layout;
use crate::part::{PartKind, Place, Spot, UNDER};
use crate::recipe::Recipe;
use crate::tuning::{CROWN_ANGLE, IMPLIED_EYE_ANGLE};

/// Intervalles d'une ligne sur chaque segment.
const STEPS: u32 = 16;
/// Jusqu'où un œil avance sur le bout arrondi de la tête, en % de son rayon.
const EYES_ON_CAP_PC: i32 = 65;

#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub enum LineKind {
    /// Milieu du dessus de la tête, de la nuque au museau.
    Dorsal,
    /// Haut de la tête, à gauche de la ligne médiane.
    Crown,
    /// Flanc gauche de la tête.
    Flank,
    /// Milieu du dessous : le cou, le menton, jusqu'au bout du museau.
    Ventral,
}

impl LineKind {
    /// Une paire d'yeux posée sur une ligne médiane devient un œil unique.
    pub fn carries(self, kind: PartKind) -> bool {
        match kind {
            PartKind::Mouth => self == Self::Ventral,
            PartKind::Eye => self != Self::Ventral,
            PartKind::Nostril | PartKind::Ear => false,
        }
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct LinePoint {
    /// En mm, repère de la créature au repos (celui de [`Layout`]).
    pub position: [i32; 3],
    pub place: Place,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Line {
    pub kind: LineKind,
    /// De l'arrière vers l'avant.
    pub points: Vec<LinePoint>,
}

/// Écart permis entre une place et sa ligne, en pas d'attache et d'angle.
const SLACK: u8 = 1;

/// La place, ramenée sur la ligne de ce corps qui porte ce genre de pièce ; `None` si elle n'est
/// sur aucune. Un œil droit vaut l'œil gauche dont il est l'image.
pub fn seat(recipe: &Recipe, kind: PartKind, place: Place) -> Option<Place> {
    trame_lines(recipe).iter().find_map(|line| {
        if !line.kind.carries(kind) {
            return None;
        }
        let on = || line.points.iter().map(|p| p.place);
        let on = || on().filter(|p| p.segment == place.segment);
        let angle = on().next()?.angle;
        let low = on().map(|p| p.attach).min()?;
        let high = on().map(|p| p.attach).max()?;
        let turned = |a: u8| place.angle.wrapping_sub(a).min(a.wrapping_sub(place.angle));
        let near = turned(angle).min(turned(angle.wrapping_neg())) <= SLACK;
        let along = low.saturating_sub(SLACK)..=high.saturating_add(SLACK);
        (near && along.contains(&place.attach)).then_some(Place {
            attach: place.attach.clamp(low, high),
            angle,
            ..place
        })
    })
}

pub fn trame_lines(recipe: &Recipe) -> Vec<Line> {
    let layout = Layout::of(recipe);
    let placed = layout.segments();
    let head = layout.head();
    // Le cou : de la tête en remontant, jusqu'au premier segment qui porte un membre dédoublé.
    let carries_limbs = |i: usize| {
        let limb = |s: &crate::Segment| s.mirrored && s.parent == Some(placed[i].source as u8);
        recipe.segments().iter().any(limb)
    };
    let mut throat = vec![head];
    let mut at = placed[head].parent;
    while let Some(i) = at.filter(|i| !carries_limbs(*i)) {
        throat.insert(0, i);
        at = placed[i].parent;
    }
    // Les yeux avancent sur l'arrondi du bout, mais s'arrêtent avant qu'une paire se touche.
    let (length, round) = (placed[head].length, placed[head].radius_end);
    let bridge = (length + round * EYES_ON_CAP_PC / 100) * 255 / (length + round);
    let line = |kind: LineKind, segments: &[usize], angle: u8, last: i32| Line {
        kind,
        points: (segments.iter())
            .flat_map(|i| (0..=STEPS).map(move |step| (*i, step)))
            .filter_map(|(i, step)| {
                let place = Place {
                    segment: placed[i].source as u8,
                    attach: (last as u32 * step / STEPS) as u8,
                    angle,
                };
                let position = Spot::of(&layout, place)?.position;
                Some(LinePoint { position, place })
            })
            .collect(),
    };
    vec![
        line(LineKind::Dorsal, &[head], 0, 255),
        line(LineKind::Crown, &[head], CROWN_ANGLE, bridge),
        line(LineKind::Flank, &[head], IMPLIED_EYE_ANGLE, bridge),
        line(LineKind::Ventral, &throat, UNDER, 255),
    ]
}
