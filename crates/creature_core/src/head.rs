//! Le type de tête écrit dans la recette (format 4, ADR 0009), et l'œil normal d'un crâne.
//!
//! Une recette sans type se lit comme avant : `creature_mesh::heads` retrouve la tête aux
//! proportions de l'os. Un type écrit ne dépend ni des yeux, ni de la taille, ni de la corpulence.

use crate::body::Body;
use crate::fixed::mass_pow_032;
use crate::layout::Layout;
use crate::part::{Diet, Part, PartKind, PART_SIZE_RANGE};
use crate::recipe::Recipe;
use crate::tissue::gene_enum;

gene_enum!(
    /// Codes figés : un type s'ajoute au bout, aucun ne change de sens.
    HeadType {
        Hare = 1,
        Marmot = 2,
        Gerbil = 3,
        Draught = 4,
        Courser = 5,
        Ram = 6,
        Moose = 7,
        Gazelle = 8,
        Ox = 9,
        Cat = 10,
        Bear = 11,
        Hyena = 12,
        Badger = 13,
        Wolf = 14,
        Hound = 15,
        Fox = 16,
        Monitor = 17,
    }
);

/// La tête qu'une recette écrit.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub struct HeadGene {
    pub kind: HeadType,
    /// D'où se tirent les nuances du profil. 0 : la tête moyenne de ce type.
    pub nuance: u8,
}

/// Ce que `creature_mesh::heads::measures` donne à l'œil d'un type.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Orbit {
    /// Globe, en % de celui d'un mammifère de la même masse.
    pub globe_pc: u32,
    /// Diamètre le plus petit, en millièmes de l'os de tête.
    pub least_pm: u32,
    /// Rayon du crâne, en millièmes de celui de la nuque. Une valeur plus petite peut faire refuser une
    /// recette déjà sauvegardée : voir `MOST_EYE_PC`.
    pub skull_pm: u32,
    /// Où le globe se pose : depuis la nuque, en millièmes de l'os de tête, et autour de lui, comme
    /// [`Place::angle`](crate::Place).
    pub along_pm: u32,
    pub turn: u8,
}

impl HeadType {
    /// Le régime qui mène à cette tête (spec 045, règle 17).
    pub fn diet(self) -> Diet {
        if self.code() < Self::Cat.code() {
            Diet::Grazer
        } else {
            Diet::Omnivore
        }
    }

    /// La tête qu'un corps de départ garde avec ce régime (spec 047, règle 4) : la sienne, et une gazelle
    /// qui chasse prend celle d'un lévrier.
    pub fn inherited(self, diet: Option<Diet>) -> Self {
        match (self, diet) {
            (Self::Gazelle, Some(Diet::Omnivore)) => Self::Hound,
            _ => self,
        }
    }

    pub fn orbit(self) -> Orbit {
        // Recopié de `heads/measures.rs` : eye[4], 2 · least_eye, skull[2] · flat · bulk / nape, eye[0] · reach, et
        // l'angle d'eye[1] et eye[2].
        // Un essai de `creature_mesh` tient les deux tables ensemble.
        let (globe_pc, least_pm, skull_pm, along_pm, turn) = match self {
            Self::Hare => (120, 140, 1_317, 500, 45),
            Self::Marmot => (90, 90, 1_485, 500, 45),
            Self::Gerbil => (150, 130, 1_146, 702, 45),
            Self::Draught => (105, 100, 1_124, 500, 43),
            Self::Courser => (105, 100, 973, 520, 43),
            Self::Ram => (100, 100, 1_218, 380, 43),
            Self::Moose => (120, 120, 977, 448, 43),
            Self::Gazelle => (120, 100, 1_004, 420, 43),
            Self::Ox => (95, 100, 1_450, 430, 51),
            Self::Cat => (110, 100, 1_288, 620, 37),
            Self::Bear => (80, 100, 1_427, 624, 37),
            Self::Hyena => (100, 100, 1_489, 530, 37),
            Self::Badger => (85, 100, 927, 560, 43),
            Self::Wolf => (100, 92, 973, 515, 43),
            Self::Hound => (100, 92, 765, 624, 39),
            Self::Fox => (120, 92, 973, 500, 44),
            Self::Monitor => (90, 92, 1_434, 575, 38),
        };
        Orbit {
            globe_pc,
            least_pm,
            skull_pm,
            along_pm,
            turn,
        }
    }
}

impl HeadType {
    /// La bouche dont la fente atteint la commissure, en millièmes de l'os de tête : la plus grande que ce crâne
    /// montre, donc la plus grande qui compte (décision 330). Une roussette l'atteint à 140 % de la bouche de
    /// l'Éventail ; les autres, en proportion de leur fente mesurée (`heads/measures.rs` : `mouth` fois `reach`).
    /// Un essai de `creature_mesh` tient les deux tables ensemble.
    pub fn gape_pm(self) -> u32 {
        match self {
            Self::Hare | Self::Marmot => 622,
            Self::Gerbil => 522,
            Self::Draught => 857,
            Self::Courser => 946,
            Self::Ram => 686,
            Self::Moose => 1_078,
            Self::Gazelle | Self::Ox => 665,
            Self::Cat => 643,
            Self::Bear => 1_303,
            Self::Hyena => 875,
            Self::Badger => 812,
            Self::Wolf => 1_170,
            Self::Hound => 1_529,
            Self::Fox => 770,
            Self::Monitor => 1_201,
        }
    }
}

/// La plus grande bouche que ce crâne montre, en mm. `None` sans type écrit.
pub fn gape_mm(recipe: &Recipe) -> Option<u16> {
    let gene = recipe.head()?;
    let layout = Layout::of(recipe);
    let long = layout.segments()[layout.head()].length.max(0) as u64;
    Some((long * u64::from(gene.kind.gape_pm()) / 1_000) as u16)
}

/// Ce qui borne cette bouche, en mm : `None` sans type écrit, ou pour une bouche posée ailleurs que sur le crâne.
pub fn full_mouth_mm(recipe: &Recipe, mouth: &Part) -> Option<u16> {
    let gape = gape_mm(recipe)?;
    let layout = Layout::of(recipe);
    let skull = layout.segments()[layout.head()].source;
    (usize::from(mouth.place.segment) == skull).then_some(gape)
}

/// La paire d'yeux qui va dans les orbites : la plus grande de l'os de tête, la première à égalité.
/// Rang dans [`Recipe::parts`]. `None` sans type écrit : la règle d'avant reste celle du maillage.
pub fn main_eye(recipe: &Recipe) -> Option<usize> {
    recipe.head()?;
    let layout = Layout::of(recipe);
    let skull = layout.segments()[layout.head()].source;
    let parts = recipe.parts().iter().enumerate();
    parts
        .filter(|(_, p)| p.kind == PartKind::Eye && p.mirrored)
        .filter(|(_, p)| usize::from(p.place.segment) == skull)
        .max_by_key(|(i, p)| (p.size, std::cmp::Reverse(*i)))
        .map(|(i, _)| i)
}

/// Le plus gros globe normal, en millièmes de l'os, puis du rayon du crâne.
const MOST_PM: (u64, u64) = (190, 800);
/// Le plus gros œil qu'une recette à crâne écrive, sur lui ou ailleurs, en % du plus gros globe normal. Il laisse
/// passer l'œil de l'Éventail (130 % du sien) agrandi à 130 %, arrondis compris. À régler.
///
/// Attention : baisser ce nombre, `MOST_PM` ou un `skull_pm` peut faire refuser une recette déjà sauvegardée.
/// `Recipe::with_head` y ramènerait un œil écrit plus gros, les octets ne seraient plus les mêmes, et `decode`
/// rendrait `NotCanonical` (`codec.rs`). Après une sortie, il faut une version de format neuve.
const MOST_EYE_PC: u64 = 180;

/// L'os de tête, et le plus gros globe normal qu'il loge, en µm.
fn room_um(recipe: &Recipe) -> Option<(u64, u64)> {
    let orbit = recipe.head()?.kind.orbit();
    let layout = Layout::of(recipe);
    let bone = &layout.segments()[layout.head()];
    let (long, nape) = (bone.length as u64 * 1_000, bone.radius_start as u64 * 1_000);
    let skull = nape * u64::from(orbit.skull_pm) / 1_000;
    Some((
        long,
        (long * MOST_PM.0 / 1_000).min(skull * MOST_PM.1 / 1_000),
    ))
}

/// Diamètre du plus gros œil qu'un corps à ce crâne porte, en mm : [`Recipe::with_head`] y ramène tous ses yeux.
/// Il ne dépend que des os, pas de la masse : l'œil ramené reste permis. `None` sans type écrit.
pub fn most_eye_mm(recipe: &Recipe) -> Option<u16> {
    let (_, room) = room_um(recipe)?;
    Some((room * MOST_EYE_PC / 100_000 + 1).max(PART_SIZE_RANGE.0.into()) as u16)
}

/// Diamètre de l'œil normal de ce crâne, en mm : la loi de la faune (`Head::eye_radius`), en entiers.
/// `None` sans type écrit.
pub fn normal_eye_mm(recipe: &Recipe) -> Option<u16> {
    /// Carré du globe d'une bête d'un kilo, 14,7 mm, en µm² : il croît comme M^0,16.
    const GLOBE_UM2: u64 = 14_700 * 14_700;
    /// Le plus petit globe qui se voit à quinze mètres, en mm.
    const SEEN_MM: u64 = 46;
    let orbit = recipe.head()?.kind.orbit();
    let (long, room) = room_um(recipe)?;
    // M^0,16 = (M^-0,32)^-1/2 : la table des fréquences de foulée sert telle quelle.
    let pow = mass_pow_032(Body::of(recipe).mass_g).max(1);
    let globe = (GLOBE_UM2 * 65_536 / pow).isqrt() * u64::from(orbit.globe_pc) / 100;
    let least = long * u64::from(orbit.least_pm) / 1_000;
    let um = globe.max(SEEN_MM * 1_000).max(least).min(room);
    Some(((um + 500) / 1_000) as u16)
}
