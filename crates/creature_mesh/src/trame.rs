//! La Trame (spec 011) : ce que le joueur choisit pour sa première créature, et le corps qui en
//! sort. Fonction pure : même cellule, mêmes choix, même recette, octet pour octet.
//!
//! Le squelette et la chair ([`crate::shape`]), les appuis ([`crate::supports`]), le régime, la
//! bouche et les yeux, puis la queue ([`crate::tail`]).

use crate::anatomy;
use crate::families;
use crate::field::Field;
use crate::mesher::CreatureMesh;
use crate::shape::{axis_of, shaped, Brawn, Flesh, Leather, Legs, Shape, Size};
use crate::supports::{already, balanced, Stance, Supports};
use crate::tail::{kept, retailed, Carriage, Tail};
use creature_core::cell::CellRecipe;
use creature_core::head::{full_mouth_mm, main_eye, normal_eye_mm, HeadGene, HeadType};
use creature_core::part::{worn, Spot, PART_SIZE_RANGE, UNDER};
use creature_core::trame::seat;
use creature_core::tuning::IMPLIED_EYE_ANGLE;
use creature_core::{
    Diet, Layout, Part, PartKind, Place, Recipe, RecipeError, SegmentKind, TrameSpot,
};
use fast_surface_nets::glam::Vec3;

/// Taille des choix encodés.
pub const CHOICES_BYTES: usize = 32;
const VERSION: u8 = 2;
/// Les choix d'avant le crâne (spec 047) : voir [`TrameChoices::decode`].
const VERSION_BEFORE_SKULLS: u8 = 1;
/// Pas de place choisie : celle du corps hérité.
const NO_PLACE: u8 = u8::MAX;
/// Bornes des tailles, en % de la bouche et de l'œil hérités. À régler. Le pont les donne à l'écran.
pub const MOUTH_SIZE_PC: (u8, u8) = (60, 160);
pub const EYES_SIZE_PC: (u8, u8) = (80, 130);
/// Celles des yeux dans la version 1.
const OLD_EYES_SIZE_PC: (u8, u8) = (60, 200);
pub const MAX_EYE_PAIRS: u8 = 2;
/// Taille de la seconde paire, en % de la première, et ses deux places possibles le long de la
/// tête : elle se met à l'opposé de la première, pour combler son angle mort. À régler.
const SECOND_PAIR_PC: u16 = 60;
const SECOND_PAIR_ATTACH: (u8, u8) = (40, 215);
/// Sur un crâne dont l'orbite est trop en arrière pour la première : près de la nuque, haut sur le côté.
const SECOND_PAIR_HIGH: (u8, u8) = (12, 20);

/// Tout à [`TrameChoices::default`] : le corps hérité, inchangé.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct TrameChoices {
    pub diet: Option<Diet>,
    /// Une place de [`creature_core::trame_spots`]. `None` : la place d'office.
    pub mouth: Option<Place>,
    /// En % de la bouche héritée, dans [`MOUTH_SIZE_PC`].
    pub mouth_size: u8,
    /// La place de la seconde paire : la première est dans les orbites, et une place écrite avec une seule
    /// paire est sans effet. Sur un corps sans crâne, celle de la première.
    pub eyes: Option<Place>,
    /// En % de l'œil hérité, dans [`EYES_SIZE_PC`]. Un autre type de tête le ramène d'abord à son crâne.
    pub eyes_size: u8,
    /// 1 ou 2.
    pub eye_pairs: u8,
    /// Proportions du squelette et de la chair.
    pub shape: Shape,
    pub tail: Option<Tail>,
    /// Sans objet sur un corps sans queue : [`compose`] le refuse.
    pub carriage: Option<Carriage>,
    pub supports: Option<Supports>,
    /// Un type du régime choisi. `None` : l'hérité, quel que soit le régime ([`HeadType::inherited`]).
    pub head: Option<HeadType>,
    /// Places écrites avant le crâne : le cou a depuis décalé les rangs des os, [`compose`] les laisse donc de
    /// côté sur un corps qui en porte un. Seul [`Self::decode`] le pose.
    pub before_skulls: bool,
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
            tail: None,
            carriage: None,
            supports: None,
            head: None,
            before_skulls: false,
        }
    }
}

impl TrameChoices {
    /// ```text
    /// version u8 | régime u8 (0 = aucun)
    /// | bouche : segment u8 (255 = d'office), attache u8, angle u8, taille u8
    /// | yeux : segment u8 (255 = d'office), attache u8, angle u8, taille u8, paires u8
    /// | corps u8 | pattes u8 | muscles u8 | corpulence u8 | cuir u8 (0 = hérité)
    /// | queue u8 | port u8 | appuis u8 (0 = hérité)
    /// | type de tête u8 (0 = hérité)
    /// | 12 octets à zéro
    /// ```
    /// Un choix à 0 laisse les octets d'avant lui tels qu'ils ont toujours été écrits.
    pub fn encode(&self) -> [u8; CHOICES_BYTES] {
        let version = if self.before_skulls {
            VERSION_BEFORE_SKULLS
        } else {
            VERSION
        };
        let place =
            |p: Option<Place>| p.map_or([NO_PLACE, 0, 0], |p| [p.segment, p.attach, p.angle]);
        let [m0, m1, m2] = place(self.mouth);
        let [e0, e1, e2] = place(self.eyes);
        let mut out = [0; CHOICES_BYTES];
        out[..11].copy_from_slice(&[
            version,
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
        out[11..20].copy_from_slice(&[
            shape.size.map_or(0, Size::code),
            shape.legs.map_or(0, Legs::code),
            shape.brawn.map_or(0, Brawn::code),
            shape.flesh.map_or(0, Flesh::code),
            shape.leather.map_or(0, Leather::code),
            self.tail.map_or(0, Tail::code),
            self.carriage.map_or(0, Carriage::code),
            self.supports.map_or(0, Supports::code),
            self.head.map_or(0, HeadType::code),
        ]);
        out
    }

    /// Entrée non fiable : `None` si la longueur, un code ou une taille est hors bornes. Les
    /// places se vérifient dans [`compose`], contre le corps.
    ///
    /// Des choix de la version 1 se relisent : la taille des yeux est ramenée à [`EYES_SIZE_PC`], et les
    /// deux places ne valent que sur un corps sans crâne ([`Self::before_skulls`]).
    pub fn decode(bytes: &[u8]) -> Option<Self> {
        let bytes: &[u8; CHOICES_BYTES] = bytes.try_into().ok()?;
        let old = bytes[0] == VERSION_BEFORE_SKULLS;
        let [_, diet, m0, m1, m2, mouth_size, e0, e1, e2, eyes_size, eye_pairs, size, legs, brawn, flesh, leather, tail, carriage, supports, head, ..] =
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
            tail: chosen(tail, Tail::from_code)?,
            carriage: chosen(carriage, Carriage::from_code)?,
            supports: chosen(supports, Supports::from_code)?,
            head: chosen(head, HeadType::from_code)?,
            before_skulls: old,
        };
        let within = |v: u8, (low, high): (u8, u8)| (low..=high).contains(&v);
        let tailless = choices.tail == Some(Tail::Absent) && choices.carriage.is_some();
        let eyes_range = if old { OLD_EYES_SIZE_PC } else { EYES_SIZE_PC };
        let sound = !tailless
            && within(mouth_size, MOUTH_SIZE_PC)
            && within(eyes_size, eyes_range)
            && within(eye_pairs, (1, MAX_EYE_PAIRS));
        // Version, octets réservés et place absente mais remplie : une seule écriture valide.
        let known = sound && choices.encode() == *bytes && !(old && choices.head.is_some());
        known.then_some(Self {
            eyes_size: eyes_size.clamp(EYES_SIZE_PC.0, EYES_SIZE_PC.1),
            ..choices
        })
    }
}

/// 0 : pas de choix. `None` : un code inconnu.
fn chosen<T>(code: u8, from_code: impl Fn(u8) -> Option<T>) -> Option<Option<T>> {
    match code {
        0 => Some(None),
        code => from_code(code).map(Some),
    }
}

/// Le corps de cette cellule, avec ces choix. Une place hors de la zone faite pour la pièce
/// ([`seat`]) est refusée ([`RecipeError::OffTrame`]) ; une taille hors bornes y est ramenée.
///
/// Une place se lit dans les zones du corps rendu ou dans celles du corps hérité : choisie avant de
/// changer le squelette, elle reste valable après. Son segment se compte sur le corps **hérité** :
/// les appuis et la queue choisis décalent les rangs, et [`compose_kept`] fait le lien avec le corps
/// rendu.
///
/// Des appuis ou une queue impossibles sur ce corps sont refusés ([`RecipeError::BadSupports`],
/// [`RecipeError::BadTail`]).
pub fn compose(cell: &CellRecipe, choices: &TrameChoices) -> Result<Recipe, RecipeError> {
    compose_kept(cell, choices).map(|(body, _)| body)
}

/// [`compose`], et pour chaque segment du corps rendu le rang à écrire dans une place de
/// [`TrameChoices`] (`None` : un os de la queue choisie). Sans choix d'appuis ni de queue, chacun
/// garde le sien.
pub fn compose_kept(
    cell: &CellRecipe,
    choices: &TrameChoices,
) -> Result<(Recipe, Vec<Option<u8>>), RecipeError> {
    composed_on(&families::heir(cell)?.1, choices)
}

/// [`compose_kept`] sur ce corps hérité.
fn composed_on(
    heir: &Recipe,
    choices: &TrameChoices,
) -> Result<(Recipe, Vec<Option<u8>>), RecipeError> {
    let body = shaped(heir, &choices.shape)?;
    let changed = choices.supports.filter(|s| !already(&body, *s));
    let Some(supports) = changed else {
        let ranks = (0..body.segments().len() as u8).collect();
        return finished(heir, &Stance { body, ranks }, choices);
    };
    let bare = match choices.tail {
        None => axis_of(&body).1.is_empty(),
        Some(tail) => tail == Tail::Absent,
    };
    balanced(&body, supports, bare, |stance| {
        finished(heir, stance, choices)
    })
}

/// Le corps sur ses appuis, puis son visage et sa queue, et les rangs de [`compose_kept`].
fn finished(
    heir: &Recipe,
    stance: &Stance,
    choices: &TrameChoices,
) -> Result<(Recipe, Vec<Option<u8>>), RecipeError> {
    let before = faced(heir, stance, choices)?;
    let body = retailed(&before, choices.tail, choices.carriage)?;
    let own = |i: u8| stance.ranks[usize::from(i)];
    let ranks = match (choices.tail, choices.carriage) {
        (None, None) => stance.ranks.iter().copied().map(Some).collect(),
        _ => (kept(&before, &body).into_iter())
            .map(|i| i.map(own))
            .collect(),
    };
    Ok((body, ranks))
}

/// La plus grande bouche que `body` montre, en % de celle de son hérité `heir`, dans [`MOUTH_SIZE_PC`] : au-delà,
/// [`compose`] n'en garde rien. Le haut du réglage pour un corps sans crâne, ou pour une bouche posée hors de lui.
pub fn mouth_most(heir: &Recipe, body: &Recipe) -> u8 {
    let (least, most) = MOUTH_SIZE_PC;
    let mouth = |of: &Recipe| {
        let found = of.parts().iter().find(|p| p.kind == PartKind::Mouth);
        found.copied()
    };
    let share = || {
        full_mouth_mm(body, &mouth(body)?)?;
        let own = mouth(heir)?;
        let full = full_mouth_mm(&heir.clone().with_head(body.head()), &own)?;
        Some(u32::from(full) * 100 / u32::from(own.size))
    };
    share().map_or(most, |pc| pc.clamp(least.into(), most.into()) as u8)
}

/// La taille de bouche que ces choix font payer, en % : la demandée, sans ce que ce corps n'en montre pas
/// ([`mouth_most`]). Une tête à petite gueule la ramène sous 100 sans que le joueur ait rien réglé.
pub fn paid_mouth(cell: &CellRecipe, choices: &TrameChoices) -> Result<u8, RecipeError> {
    let heir = families::heir(cell)?.1;
    let body = composed_on(&heir, choices)?.0;
    Ok(choices.mouth_size.min(mouth_most(&heir, &body)))
}

/// Le corps façonné, avec sa bouche, ses yeux et son régime, et la queue héritée.
fn faced(heir: &Recipe, stance: &Stance, choices: &TrameChoices) -> Result<Recipe, RecipeError> {
    let body = &stance.body;
    let head = match heir.head() {
        None if choices.head.is_some() => return Err(RecipeError::BadHead),
        None => None,
        Some(own) => {
            // Le régime ne borne que le type choisi : une roussette garde sa tête de renard.
            if choices.head.is_some_and(|k| Some(k.diet()) != choices.diet) {
                return Err(RecipeError::BadHead);
            }
            let kind = choices.head.unwrap_or(own.kind.inherited(choices.diet));
            Some(HeadGene { kind, ..own })
        }
    };
    let crowned = body.clone().with_head(head);
    let own_crowned = heir.clone().with_head(head);
    let seated = |kind, place: Option<Place>| match place {
        Some(place) => (stance.moved(place).and_then(|p| seat(&crowned, kind, p)))
            .or_else(|| stance.moved(seat(&own_crowned, kind, place)?))
            .map(Some)
            .ok_or(RecipeError::OffTrame { kind }),
        None => Ok(None),
    };
    let stale = choices.before_skulls && heir.head().is_some();
    let mouth_place = seated(PartKind::Mouth, choices.mouth.filter(|_| !stale))?;
    // Sur un crâne, cette place est celle de la seconde paire : sans elle, rien à poser.
    let wanted =
        (choices.eyes).filter(|_| !stale && (heir.head().is_none() || choices.eye_pairs > 1));
    let eyes_place = seated(PartKind::Eye, wanted)?;
    let layout = Layout::of(body);
    // Ce que le corps hérité porte déjà, dans l'ordre de sa recette.
    let own = worn(body, &layout);
    let of = |kind| own.iter().copied().filter(move |p: &Part| p.kind == kind);
    let scaled = |size: u16, pc: u8, (low, high): (u8, u8)| {
        (u32::from(size) * u32::from(pc.clamp(low, high)) / 100) as u16
    };
    let mut parts: Vec<Part> = of(PartKind::Mouth)
        .map(|mouth| {
            let wanted = Part {
                place: mouth_place.unwrap_or(mouth.place),
                size: scaled(mouth.size, choices.mouth_size, MOUTH_SIZE_PC),
                ..mouth
            };
            let most = full_mouth_mm(&crowned, &wanted).unwrap_or(wanted.size);
            Part {
                size: wanted.size.min(most),
                ..wanted
            }
        })
        .collect();
    let sized = |eye: &Part| scaled(eye.size, choices.eyes_size, EYES_SIZE_PC);
    if let (Some(i), Some(normal)) = (main_eye(&crowned), normal_eye_mm(&crowned)) {
        // Dans l'orbite : `choices.eyes` ne place que la paire ajoutée. L'œil garde l'écart que ce plan a à l'œil
        // normal, sur tout crâne.
        let own = main_eye(heir).map(|i| u32::from(heir.parts()[i].size));
        let (own, plain) = (own.unwrap_or(1), normal_eye_mm(heir).map_or(1, u32::from));
        let normal = ((u32::from(normal) * own + plain / 2) / plain.max(1)) as u16;
        let main = Part {
            size: scaled(normal, choices.eyes_size, EYES_SIZE_PC).max(PART_SIZE_RANGE.0),
            ..crowned.parts()[i]
        };
        parts.push(main);
        if choices.eye_pairs > 1 {
            let (back, front) = SECOND_PAIR_ATTACH;
            let angle = main.place.angle;
            let tried = [(back, angle), SECOND_PAIR_HIGH, (front, angle)].map(|(attach, angle)| {
                let place = Place {
                    attach,
                    angle,
                    ..main.place
                };
                seat(&crowned, PartKind::Eye, place)
            });
            // Aucune place libre : une tête trop courte pour deux paires.
            let free = tried.into_iter().flatten().next();
            let place = (eyes_place.or(free)).ok_or(RecipeError::OffTrame {
                kind: PartKind::Eye,
            })?;
            let size = u32::from(main.size) * u32::from(SECOND_PAIR_PC) / 100;
            parts.push(eyes_at(&layout, place, size as u16));
        }
    } else if let Some(main) = of(PartKind::Eye).next() {
        // La première paire est la principale : choisir sa place, c'est la garder seule.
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
    // Ce que La Trame ne règle pas reste où le corps le porte : ses appuis ont déjà suivi.
    let set = |p: &&Part| matches!(p.kind, PartKind::Mouth | PartKind::Eye);
    parts.extend(body.parts().iter().filter(|p| !set(p)).copied());
    Ok(Recipe::with_parts(body.segments().to_vec(), parts, choices.diet)?.with_head(head))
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

/// Point de la peau et sa normale, vers l'extérieur ; en mètres, repère du maillage.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct SkinSpot {
    pub position: Vec3,
    pub normal: Vec3,
}

/// Pas de la marche de l'axe vers la peau, puis de l'ajustement final.
const MARCH_STEPS: usize = 64;
const SETTLE_STEPS: usize = 4;
/// Cosinus à partir duquel un membre pousse dans le sens de la place, comme dans
/// `creature_core::senses`.
const STALK_ALIGN: f32 = 0.97;
/// Où chercher la chair d'après un pli, en pas de grille.
const FOLD_STEPS: [f32; 3] = [1.0, 1.5, 2.0];

/// Les places de la grille ([`creature_core::trame_spots`]), sorties de leur capsule jusqu'à la
/// peau de ce corps : le muscle et les raccords la portent plus loin. Le corps doit venir de la
/// même recette. Même longueur et même ordre que `spots`. `None` : une place à ne pas proposer, la
/// peau qui la couvre est celle d'une patte ou d'un pétale. Restent permis la ligne médiane et le
/// bout d'un pédoncule qui prolonge la place : il porte l'œil.
pub fn skin_spots(mesh: &CreatureMesh, spots: &[TrameSpot]) -> Vec<Option<SkinSpot>> {
    let step = mesh.grid.step;
    // Le champ dont la peau est tirée, tel que `mesher` l'a posé.
    let pieces = anatomy::pieces(&mesh.skeleton, step * 0.35);
    let field = Field::new(&pieces, 0.0);
    let index = field.index(&mesh.grid);
    let probe = step * 0.5;
    let metres = |p: [i32; 3]| Vec3::from(p.map(|c| c as f32 * 0.001));
    let land = |spot: &TrameSpot| -> Option<SkinSpot> {
        let core = metres(spot.core);
        let way = (metres(spot.position) - core).try_normalize()?;
        let at = |t: f32| index.value_and_gradient(core + way * t, probe);
        // De l'axe vers dehors, jusqu'à la première sortie de la chair. Le champ dit à quelle
        // distance est la peau la plus proche : avancer d'autant ne la traverse pas.
        let mut t = 0.0;
        let mut near = None;
        for _ in 0..MARCH_STEPS {
            let (v, _) = at(t);
            if v < -probe {
                t -= v;
                continue;
            }
            // Un pli plus étroit que la grille n'est pas dans le maillage : on le saute.
            let fold = FOLD_STEPS.map(|k| t + step * k).into_iter().rev();
            match fold.into_iter().find(|t| at(*t).0 < -probe) {
                Some(past) => t = past,
                None => {
                    near = (t > 0.0).then_some(t);
                    break;
                }
            }
        }
        let mut t = near?;
        for _ in 0..SETTLE_STEPS {
            let (v, slope) = at(t);
            // Une peau rasante ne doit pas lancer le point au loin.
            t -= (v / slope.dot(way).max(0.25)).clamp(-step, step);
        }
        let position = core + way * t;
        let normal = index
            .value_and_gradient(position, probe)
            .1
            .try_normalize()?;
        let mut nearest = (f32::MAX, None);
        index.for_each_shape(position, |shape, sample| {
            if sample.distance < nearest.0 {
                let on_end = position.distance(shape.end()) < shape.radius_b * 1.5;
                let carries = on_end && shape.axis.dot(way) > STALK_ALIGN;
                nearest = (sample.distance, Some((shape.bone, carries)));
            }
        });
        let (bone, carries) = nearest.1?;
        let on_axis = mesh.skeleton.bones[bone].kind == SegmentKind::Axis;
        (spot.median || on_axis || carries).then_some(SkinSpot { position, normal })
    };
    spots.iter().map(land).collect()
}

#[cfg(test)]
mod tests {
    use super::*;
    use creature_core::cell::presets;

    /// Spec 047, règle 6 : ce que La Trame ne règle pas reste sur son os, à sa place.
    #[test]
    fn unknown_parts_outlive_every_choice() {
        let heir = families::heir(&presets::player()).unwrap().1;
        let layout = Layout::of(&heir);
        let head = layout.segments()[layout.head()].source as u8;
        let worn = [(PartKind::Nostril, 240, 20), (PartKind::Ear, 60, 30)];
        let extra = worn.map(|(kind, attach, angle)| Part {
            kind,
            place: Place {
                segment: head,
                attach,
                angle,
            },
            size: 20,
            mirrored: true,
        });
        let parts = heir.parts().iter().copied().chain(extra).collect();
        let heir = heir.remade(heir.segments().to_vec(), parts).unwrap();
        let shapes = [1, 3].map(|code| Shape {
            size: Size::from_code(code),
            legs: Legs::from_code(code),
            ..Shape::default()
        });
        let mut tried = 0;
        for shape in [Shape::default()].into_iter().chain(shapes) {
            for supports in [None, Some(Supports::Biped), Some(Supports::Quadruped)] {
                for tail in [None, Some(Tail::Absent), Some(Tail::Long)] {
                    for (eyes_size, eye_pairs) in [(80, 1), (130, 2)] {
                        let choices = TrameChoices {
                            shape,
                            supports,
                            tail,
                            eyes_size,
                            eye_pairs,
                            ..TrameChoices::default()
                        };
                        // Certains appuis et certaines queues ne vont pas ensemble.
                        let Ok((body, ranks)) = composed_on(&heir, &choices) else {
                            continue;
                        };
                        for part in extra {
                            let kept = body.parts().iter().filter(|p| p.kind == part.kind);
                            let places: Vec<_> = kept
                                .map(|p| (ranks[usize::from(p.place.segment)], p.place.attach))
                                .collect();
                            assert_eq!(places, [(Some(head), part.place.attach)], "{choices:?}");
                        }
                        tried += 1;
                    }
                }
            }
        }
        assert!(tried >= 36, "{tried}");
    }
}
