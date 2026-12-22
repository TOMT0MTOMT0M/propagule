//! Recettes de la preuve de la phase cellule (spec 001).

use super::{CellRecipe, Organelle, OrganelleKind, FULL_RADIUS, RIM_KNOTS};

use OrganelleKind::{Beater, Ember, Garner, Retort};

/// Membrane symétrique, donnée de l'avant (0°) à l'arrière (180°).
pub(super) fn mirrored_rim(half: [u8; RIM_KNOTS / 2 + 1]) -> [u8; RIM_KNOTS] {
    std::array::from_fn(|i| half[i.min(RIM_KNOTS - i)])
}

pub(super) fn organelle(
    kind: OrganelleKind,
    bearing: u8,
    depth: u8,
    size: u8,
    angle: u8,
) -> Organelle {
    Organelle {
        kind,
        bearing,
        depth,
        size,
        angle,
    }
}

/// L'organite et son reflet de l'autre côté de l'axe.
pub(super) fn pair(o: Organelle) -> [Organelle; 2] {
    let reflection = Organelle {
        bearing: o.bearing.wrapping_neg(),
        angle: o.angle.wrapping_neg(),
        ..o
    };
    [o, reflection]
}

const PLAYER_RIM: [u8; 17] = [
    255, 246, 226, 204, 186, 174, 167, 165, 168, 176, 188, 202, 216, 226, 226, 220, 214,
];

fn player_insides() -> Vec<Organelle> {
    let mut organelles = vec![
        organelle(Ember, 0, 0, 54, 0),
        organelle(Retort, 0, 140, 50, 0),
        organelle(Retort, 128, 120, 44, 128),
    ];
    organelles.extend(pair(organelle(Garner, 74, 130, 36, 74)));
    organelles
}

/// Cellule du joueur : corps effilé vers l'avant, deux battants à l'arrière.
pub fn player() -> CellRecipe {
    let mut organelles = player_insides();
    organelles.extend(pair(organelle(Beater, 108, FULL_RADIUS, 76, 122)));
    build(PLAYER_RIM, organelles)
}

/// La même, avec un seul gros battant posé de travers : elle dérive et tourne.
pub fn lopsided_player() -> CellRecipe {
    let mut organelles = player_insides();
    organelles.push(organelle(Beater, 108, FULL_RADIUS, 107, 122));
    build(PLAYER_RIM, organelles)
}

/// Petite espèce : tête large, arrière fin, deux petits battants serrés.
pub fn small() -> CellRecipe {
    let rim = [
        214, 220, 232, 246, 255, 250, 236, 220, 208, 200, 196, 198, 206, 216, 224, 226, 224,
    ];
    let mut organelles = vec![
        organelle(Ember, 0, 0, 56, 0),
        organelle(Retort, 0, 130, 56, 0),
    ];
    organelles.extend(pair(organelle(Beater, 114, FULL_RADIUS, 72, 124)));
    build(rim, organelles)
}

/// Grande espèce : corps lobé, quatre battants, beaucoup de réserves.
pub fn large() -> CellRecipe {
    let rim = [
        236, 232, 222, 214, 216, 228, 244, 255, 252, 238, 222, 212, 214, 226, 236, 232, 222,
    ];
    let mut organelles = vec![
        organelle(Ember, 0, 0, 72, 0),
        organelle(Retort, 128, 130, 48, 128),
    ];
    organelles.extend(pair(organelle(Retort, 22, 160, 40, 22)));
    organelles.extend(pair(organelle(Garner, 58, 150, 48, 58)));
    organelles.extend(pair(organelle(Garner, 100, 150, 40, 100)));
    organelles.extend(pair(organelle(Beater, 88, FULL_RADIUS, 46, 112)));
    organelles.extend(pair(organelle(Beater, 114, FULL_RADIUS, 51, 124)));
    build(rim, organelles)
}

fn build(half_rim: [u8; 17], organelles: Vec<Organelle>) -> CellRecipe {
    CellRecipe::new(mirrored_rim(half_rim), organelles).expect("preset recipes are valid")
}
