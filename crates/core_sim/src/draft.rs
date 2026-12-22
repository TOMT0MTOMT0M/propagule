//! Ébauches : à la division, des variantes de la recette du joueur, chacune avec un organite de
//! plus, ou un organite plus gros quand il n'y a plus de place.
//!
//! Le gain et le coût ne sont écrits nulle part : ils découlent de la nouvelle forme
//! (poussée, digestion, réserve, mais aussi masse et entretien).

use creature_core::cell::{CellRecipe, Organelle, OrganelleKind, SIZE_RANGE};

/// Tailles essayées pour un organite neuf, de la plus grande à la plus petite.
const NEW_SIZES: [u8; 5] = [50, 44, 38, 32, 28];
/// Agrandissements essayés à défaut.
const GROWTHS: [u8; 4] = [16, 12, 8, 4];
/// Places essayées pour un battant, sur le flanc, et son inclinaison vers l'arrière.
const FLANKS: [u8; 9] = [92, 86, 80, 74, 68, 98, 62, 56, 116];
const LEAN: u8 = 44;
const DEPTHS: [u8; 5] = [130, 160, 100, 70, 185];

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Draft {
    /// Organite ajouté ou agrandi.
    pub kind: OrganelleKind,
    pub recipe: CellRecipe,
}

/// Une variante par type d'organite, quand elle existe. Toujours les mêmes pour une recette.
pub fn variants(recipe: &CellRecipe) -> Vec<Draft> {
    use OrganelleKind::{Beater, Ember, Garner, Retort};
    [Beater, Retort, Garner, Ember]
        .into_iter()
        .filter_map(|kind| {
            let recipe = match kind {
                Beater => add_beaters(recipe),
                Retort | Garner => add_inside(recipe, kind),
                Ember => None,
            }
            .or_else(|| enlarge(recipe, kind))?;
            Some(Draft { kind, recipe })
        })
        .collect()
}

fn with(recipe: &CellRecipe, added: &[Organelle]) -> Option<CellRecipe> {
    let organelles = [recipe.organelles(), added].concat();
    CellRecipe::new(*recipe.rim(), organelles).ok()
}

/// Deux battants symétriques : un seul ferait tourner la cellule sur elle-même.
fn add_beaters(recipe: &CellRecipe) -> Option<CellRecipe> {
    let sizes = NEW_SIZES.into_iter();
    sizes
        .flat_map(|size| FLANKS.map(|bearing| (size, bearing)))
        .find_map(|(size, bearing)| {
            let left = Organelle {
                kind: OrganelleKind::Beater,
                bearing,
                depth: u8::MAX,
                size,
                angle: (bearing + LEAN).min(128),
            };
            let right = Organelle {
                bearing: left.bearing.wrapping_neg(),
                angle: left.angle.wrapping_neg(),
                ..left
            };
            with(recipe, &[left, right])
        })
}

fn add_inside(recipe: &CellRecipe, kind: OrganelleKind) -> Option<CellRecipe> {
    NEW_SIZES.into_iter().find_map(|size| {
        let bearings = (0..=u8::MAX).step_by(8);
        bearings
            .flat_map(|bearing| DEPTHS.map(|depth| (bearing, depth)))
            .find_map(|(bearing, depth)| {
                let organelle = Organelle {
                    kind,
                    bearing,
                    depth,
                    size,
                    angle: bearing,
                };
                with(recipe, &[organelle])
            })
    })
}

/// Tous les organites de ce type grossissent ensemble : la symétrie est gardée.
fn enlarge(recipe: &CellRecipe, kind: OrganelleKind) -> Option<CellRecipe> {
    GROWTHS.into_iter().find_map(|more| {
        let mut organelles = recipe.organelles().to_vec();
        for o in organelles.iter_mut().filter(|o| o.kind == kind) {
            o.size = o.size.saturating_add(more).min(SIZE_RANGE.1);
        }
        CellRecipe::new(*recipe.rim(), organelles)
            .ok()
            .filter(|r| r != recipe)
    })
}

#[cfg(test)]
mod tests {
    use super::*;
    use creature_core::cell::{presets, CellStats};

    #[test]
    fn drafts_stay_valid_and_change_the_body_generation_after_generation() {
        let mut recipe = presets::player();
        for generation in 0..4 {
            let drafts = variants(&recipe);
            assert!(drafts.len() >= 3, "generation {generation}");
            let before = CellStats::of(&recipe);
            for d in &drafts {
                let after = CellStats::of(&d.recipe);
                let gain = match d.kind {
                    OrganelleKind::Beater => {
                        let push = |s: &CellStats| s.beaters.iter().map(|b| b.strength).sum();
                        let (a, b): (i32, i32) = (push(&after), push(&before));
                        a - b
                    }
                    OrganelleKind::Retort => after.digestion - before.digestion,
                    OrganelleKind::Garner => after.reserve - before.reserve,
                    OrganelleKind::Ember => after.ember - before.ember,
                };
                assert!(gain > 0, "{:?}", d.kind);
                // Rien n'est gratuit : plus lourd et plus cher à entretenir.
                assert!(after.mass > before.mass && after.organelles > before.organelles);
            }
            recipe = drafts[generation % drafts.len()].recipe.clone();
        }
    }
}
