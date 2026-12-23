//! La Trame (spec 011) : ce que le joueur choisit pour sa première créature, et le corps qui en
//! sort. Fonction pure : même cellule, mêmes choix, même recette, octet pour octet.
//!
//! Le squelette et la chair ([`crate::shape`]), puis le régime, la bouche et les yeux.

use crate::families;
use crate::shape::{shaped, Brawn, Flesh, Leather, Legs, Shape, Size};
use creature_core::cell::CellRecipe;
use creature_core::part::{worn, Spot, PART_SIZE_RANGE, UNDER};
use creature_core::trame::seat;
use creature_core::tuning::IMPLIED_EYE_ANGLE;
use creature_core::{Diet, Layout, Part, PartKind, Place, Recipe, RecipeError};

/// Taille des choix encodés.
pub const CHOICES_BYTES: usize = 32;
const VERSION: u8 = 1;
/// Pas de place choisie : celle du corps hérité.
const NO_PLACE: u8 = u8::MAX;
/// Bornes des tailles, en % de celle du corps hérité. À régler.
pub const MOUTH_SIZE_PC: (u8, u8) = (60, 160);
pub const EYES_SIZE_PC: (u8, u8) = (60, 200);
pub const MAX_EYE_PAIRS: u8 = 2;
/// Taille de la seconde paire, en % de la première, et ses deux places possibles le long de la
/// tête : elle se met à l'opposé de la première, pour combler son angle mort. À régler.
const SECOND_PAIR_PC: u16 = 60;
const SECOND_PAIR_ATTACH: (u8, u8) = (40, 215);

/// Tout à [`TrameChoices::default`] : le corps hérité, inchangé.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct TrameChoices {
    pub diet: Option<Diet>,
    /// Points d'une ligne de [`creature_core::trame_lines`]. `None` : la place d'office.
    pub mouth: Option<Place>,
    /// En % de la bouche héritée, dans [`MOUTH_SIZE_PC`].
    pub mouth_size: u8,
    pub eyes: Option<Place>,
    /// En % des yeux hérités, dans [`EYES_SIZE_PC`].
    pub eyes_size: u8,
    /// 1 ou 2.
    pub eye_pairs: u8,
    /// Proportions du squelette et de la chair.
    pub shape: Shape,
}

impl Default for TrameChoices {
    fn default() -> Self {
        Self {
            diet: None,
            mouth: None,
            mouth_size: 100,
            eyes: None,
            eyes_size: 100,
            eye_pairs: 1,
            shape: Shape::default(),
        }
    }
}

impl TrameChoices {
    /// ```text
    /// version u8 | régime u8 (0 = aucun)
    /// | bouche : segment u8 (255 = d'office), attache u8, angle u8, taille u8
    /// | yeux : segment u8 (255 = d'office), attache u8, angle u8, taille u8, paires u8
    /// | corps u8 | pattes u8 | muscles u8 | corpulence u8 | cuir u8 (0 = hérité)
    /// | 16 octets à zéro
    /// ```
    /// Un choix à 0 laisse les octets d'avant lui tels qu'ils ont toujours été écrits.
    pub fn encode(&self) -> [u8; CHOICES_BYTES] {
        let place =
            |p: Option<Place>| p.map_or([NO_PLACE, 0, 0], |p| [p.segment, p.attach, p.angle]);
        let [m0, m1, m2] = place(self.mouth);
        let [e0, e1, e2] = place(self.eyes);
        let mut out = [0; CHOICES_BYTES];
        out[..11].copy_from_slice(&[
            VERSION,
            self.diet.map_or(0, Diet::code),
            m0,
            m1,
            m2,
            self.mouth_size,
            e0,
            e1,
            e2,
            self.eyes_size,
            self.eye_pairs,
        ]);
        let shape = &self.shape;
        out[11..16].copy_from_slice(&[
            shape.size.map_or(0, Size::code),
            shape.legs.map_or(0, Legs::code),
            shape.brawn.map_or(0, Brawn::code),
            shape.flesh.map_or(0, Flesh::code),
            shape.leather.map_or(0, Leather::code),
        ]);
        out
    }

    /// Entrée non fiable : `None` si la longueur, un code ou une taille est hors bornes. Les
    /// places se vérifient dans [`compose`], contre le corps.
    pub fn decode(bytes: &[u8]) -> Option<Self> {
        let bytes: &[u8; CHOICES_BYTES] = bytes.try_into().ok()?;
        let [_, diet, m0, m1, m2, mouth_size, e0, e1, e2, eyes_size, eye_pairs, size, legs, brawn, flesh, leather, ..] =
            *bytes;
        let place = |[segment, attach, angle]: [u8; 3]| {
            (segment != NO_PLACE).then_some(Place {
                segment,
                attach,
                angle,
            })
        };
        let choices = Self {
            diet: chosen(diet, Diet::from_code)?,
            mouth: place([m0, m1, m2]),
            mouth_size,
            eyes: place([e0, e1, e2]),
            eyes_size,
            eye_pairs,
            shape: Shape {
                size: chosen(size, Size::from_code)?,
                legs: chosen(legs, Legs::from_code)?,
                brawn: chosen(brawn, Brawn::from_code)?,
                flesh: chosen(flesh, Flesh::from_code)?,
                leather: chosen(leather, Leather::from_code)?,
            },
        };
        let within = |v: u8, (low, high): (u8, u8)| (low..=high).contains(&v);
        let sound = within(mouth_size, MOUTH_SIZE_PC)
            && within(eyes_size, EYES_SIZE_PC)
            && within(eye_pairs, (1, MAX_EYE_PAIRS));
        // Version, octets réservés et place absente mais remplie : une seule écriture valide.
        (sound && choices.encode() == *bytes).then_some(choices)
    }
}

/// 0 : pas de choix. `None` : un code inconnu.
fn chosen<T>(code: u8, from_code: impl Fn(u8) -> Option<T>) -> Option<Option<T>> {
    match code {
        0 => Some(None),
        code => from_code(code).map(Some),
    }
}

/// Le corps de cette cellule, avec ces choix. Une place qui n'est sur aucune ligne de trame faite
/// pour la pièce est refusée ([`RecipeError::OffTrame`]) ; une taille hors bornes y est ramenée.
///
/// Une place se lit sur les lignes du corps façonné ou sur celles du corps hérité : choisie avant
/// de changer le squelette, elle reste valable après.
pub fn compose(cell: &CellRecipe, choices: &TrameChoices) -> Result<Recipe, RecipeError> {
    let (_, heir) = families::heir(cell)?;
    let body = shaped(&heir, &choices.shape)?;
    let seated = |kind, place: Option<Place>| match place {
        Some(place) => (seat(&body, kind, place).or_else(|| seat(&heir, kind, place)))
            .map(Some)
            .ok_or(RecipeError::OffTrame { kind }),
        None => Ok(None),
    };
    let mouth_place = seated(PartKind::Mouth, choices.mouth)?;
    let eyes_place = seated(PartKind::Eye, choices.eyes)?;
    let layout = Layout::of(&body);
    // Ce que le corps hérité porte déjà, dans l'ordre de sa recette.
    let own = worn(&body, &layout);
    let of = |kind| own.iter().copied().filter(move |p: &Part| p.kind == kind);
    let scaled = |size: u16, pc: u8, (low, high): (u8, u8)| {
        (u32::from(size) * u32::from(pc.clamp(low, high)) / 100) as u16
    };
    let mut parts: Vec<Part> = of(PartKind::Mouth)
        .map(|mouth| Part {
            place: mouth_place.unwrap_or(mouth.place),
            size: scaled(mouth.size, choices.mouth_size, MOUTH_SIZE_PC),
            ..mouth
        })
        .collect();
    let sized = |eye: &Part| scaled(eye.size, choices.eyes_size, EYES_SIZE_PC);
    // La première paire est la principale : choisir sa place, c'est la garder seule.
    if let Some(main) = of(PartKind::Eye).next() {
        let first = eyes_place.unwrap_or(main.place);
        if eyes_place.is_some() {
            parts.push(eyes_at(&layout, first, sized(&main)));
        } else {
            parts.extend(of(PartKind::Eye).map(|e| eyes_at(&layout, e.place, sized(&e))));
        }
        if choices.eye_pairs > 1 {
            let (back, front) = SECOND_PAIR_ATTACH;
            let second = Place {
                attach: if first.attach >= 128 { back } else { front },
                // Un œil médian reçoit en renfort une vraie paire, sur les flancs.
                angle: if first.angle.is_multiple_of(UNDER) {
                    IMPLIED_EYE_ANGLE
                } else {
                    first.angle
                },
                ..first
            };
            let size = u32::from(sized(&main)) * u32::from(SECOND_PAIR_PC) / 100;
            parts.push(eyes_at(&layout, second, size as u16));
        }
    }
    Recipe::with_parts(body.segments().to_vec(), parts, choices.diet)
}

/// Une paire, écrite par son œil gauche ; un œil unique sur la ligne médiane. Un œil n'est jamais
/// plus large que le demi-crâne qui le porte.
fn eyes_at(layout: &Layout, place: Place, size: u16) -> Part {
    let room = Spot::of(layout, place).map_or(size, |s| s.radius as u16);
    Part {
        kind: PartKind::Eye,
        place: Place {
            angle: place.angle.min(place.angle.wrapping_neg()),
            ..place
        },
        size: size.min(room).max(PART_SIZE_RANGE.0),
        mirrored: !place.angle.is_multiple_of(UNDER),
    }
}
