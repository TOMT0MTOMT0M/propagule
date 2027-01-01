//! La Trame (spec 011) pour Godot : choix du joueur → recette, capacités et pièces ; lignes où la
//! bouche et les yeux glissent. Mêmes unités que [`crate::creature`] : mètres, radians, pieds à
//! `y = 0`. Le pont convertit, `creature_mesh` et `creature_core` décident.
//!
//! Une place est `{segment, attach, angle}` (octets de la recette), à renvoyer telle quelle.
//!
//! Étoffe et prix viennent de `core_sim::trame` (entiers) ; la « vie de cellule » est le
//! dictionnaire de `PropaguleBridge.cell_life()`, à garder après la fermeture de la cellule.

use core_sim::sites::site_number;
use core_sim::trame::{self, CellLife, Choices, Frame, Gift, Leanings};
use creature_core::head::main_eye;
use creature_core::part::{worn, Part, Spot};
use creature_core::{
    cell, encode, trame_lines, Capabilities, Diet, HeadType, Layout, LineKind, PartKind, Place,
    Recipe,
};
use creature_mesh::trame::{EYES_SIZE_PC, MOUTH_SIZE_PC};
use creature_mesh::{
    compose_kept, families, mouth_most, paid_mouth, Brawn, Carriage, Flesh, Leather, Legs, Shape,
    Size, Skeleton, Tail, TrameChoices,
};
use godot::prelude::*;

use crate::creature::{capabilities_dictionary, diet_code, senses_dictionary, senses_in};

/// Rang d'un os neuf (de la queue choisie), qu'aucune place ne peut désigner.
const NO_RANK: u8 = u8::MAX;

/// Le corps, et pour chacun de ses os le rang à écrire dans une place ([`NO_RANK`] : aucun).
/// `None` si la cellule, les choix ou le corps qui en sort sont invalides.
fn composed(cell: &[u8], choices: &[u8]) -> Option<(Recipe, Vec<u8>)> {
    let cell = cell::decode(cell).ok()?;
    let (body, ranks) = compose_kept(&cell, &TrameChoices::decode(choices)?).ok()?;
    let ranks = ranks.into_iter().map(|rank| rank.unwrap_or(NO_RANK));
    Some((body, ranks.collect()))
}

/// La plus grande bouche que ce corps montre, en % de celle de son hérité.
fn most_mouth(cell: &[u8], body: &Recipe) -> i64 {
    let heir = cell::decode(cell).ok();
    let heir = heir.and_then(|cell| families::heir(&cell).ok());
    heir.map_or(MOUTH_SIZE_PC.1, |(_, heir)| mouth_most(&heir, body))
        .into()
}

/// Les choix en entiers de GDScript, avant vérification.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
struct Fields {
    diet: i64,
    /// Segment, attache, angle ; `None` : la place d'office.
    mouth: Option<[i64; 3]>,
    mouth_size: i64,
    eyes: Option<[i64; 3]>,
    eyes_size: i64,
    eye_pairs: i64,
    /// Codes de [`Shape`], dans l'ordre de [`SHAPE_KEYS`] ; 0 : hérité.
    shape: [i64; 5],
    /// Codes de [`Tail`] et de [`Carriage`], dans l'ordre de [`TAIL_KEYS`] ; 0 : hérité.
    tail: [i64; 2],
    /// Code de [`HeadType`] ; 0 : hérité.
    head: i64,
}

/// Les autres clés d'un choix, avec [`SHAPE_KEYS`] et [`TAIL_KEYS`].
const FACE_KEYS: [&str; 7] = [
    "diet",
    "mouth",
    "mouth_size",
    "eyes",
    "eyes_size",
    "eye_pairs",
    "head",
];
/// Ce que `price` et `upkeep` lisent en plus.
const RULED_KEYS: [&str; 3] = ["mouth_moved", "eyes_moved", "cell"];
/// Clés des choix du squelette et de la chair ; l'ordre est celui de `Fields::shape`.
const SHAPE_KEYS: [&str; 5] = ["size", "legs", "brawn", "flesh", "leather"];
const TAIL_KEYS: [&str; 2] = ["tail", "tail_set"];

/// Le choix de ce code ; `Some(None)` pour 0 (hérité), `None` si le code est inconnu.
fn choice_of<T>(code: i64, from_code: fn(u8) -> Option<T>) -> Option<Option<T>> {
    match code {
        0 => Some(None),
        code => from_code(u8::try_from(code).ok()?).map(Some),
    }
}

/// La première clé que le pont ne connaît pas. `also` : celles que cette fonction lit en plus.
fn stranger(keys: impl IntoIterator<Item = String>, also: &[&str]) -> Option<String> {
    let known = || (FACE_KEYS.iter().chain(&SHAPE_KEYS).chain(&TAIL_KEYS)).chain(also);
    keys.into_iter().find(|key| !known().any(|k| k == key))
}

/// Les choix du dictionnaire ; une clé inconnue est dite au journal puis refusée (spec 047, règle 7).
fn read_choices(choices: &VarDictionary, also: &[&str]) -> Option<Fields> {
    let keys = choices.keys_array();
    if let Some(key) = stranger(keys.iter_shared().map(|k| k.to_string()), also) {
        godot_error!("TRAME: unknown choice \"{key}\", refused");
        return None;
    }
    Fields::read(choices)
}

/// Des octets gardés, tels que l'écran les ouvre. Des choix d'avant le crâne y perdent leurs places : renvoyées,
/// elles passeraient pour neuves, sur des os dont le rang a changé.
fn opened(bytes: &[u8]) -> Option<Fields> {
    let mut choices = TrameChoices::decode(bytes)?;
    if choices.before_skulls {
        (choices.mouth, choices.eyes) = (None, None);
    }
    Some(Fields::of(&choices))
}

/// Une place d'yeux alors que ce corps n'a que la paire de ses orbites (spec 047, règle 9).
fn places_orbits(recipe: &Recipe, choices: &TrameChoices) -> bool {
    recipe.head().is_some()
        && choices.eyes.is_some()
        && choices.eye_pairs == 1
        && !choices.before_skulls
}

impl Fields {
    fn of(c: &TrameChoices) -> Self {
        let place = |p: Option<Place>| p.map(|p| [p.segment, p.attach, p.angle].map(i64::from));
        Self {
            diet: diet_code(c.diet),
            mouth: place(c.mouth),
            mouth_size: c.mouth_size.into(),
            eyes: place(c.eyes),
            eyes_size: c.eyes_size.into(),
            eye_pairs: c.eye_pairs.into(),
            shape: [
                c.shape.size.map_or(0, Size::code),
                c.shape.legs.map_or(0, Legs::code),
                c.shape.brawn.map_or(0, Brawn::code),
                c.shape.flesh.map_or(0, Flesh::code),
                c.shape.leather.map_or(0, Leather::code),
            ]
            .map(i64::from),
            tail: [
                c.tail.map_or(0, Tail::code),
                c.carriage.map_or(0, Carriage::code),
            ]
            .map(i64::from),
            head: c.head.map_or(0, HeadType::code).into(),
        }
    }

    /// Une clé absente garde le corps hérité ; `None` si une valeur est d'un autre type.
    fn read(choices: &VarDictionary) -> Option<Self> {
        let inherited = Self::of(&TrameChoices::default());
        let mut shape = inherited.shape;
        for (code, key) in shape.iter_mut().zip(SHAPE_KEYS) {
            *code = whole(choices, key, *code)?;
        }
        let mut tail = inherited.tail;
        for (code, key) in tail.iter_mut().zip(TAIL_KEYS) {
            *code = whole(choices, key, *code)?;
        }
        Some(Self {
            tail,
            diet: whole(choices, "diet", inherited.diet)?,
            mouth: read_place(choices, "mouth")?,
            mouth_size: whole(choices, "mouth_size", inherited.mouth_size)?,
            eyes: read_place(choices, "eyes")?,
            eyes_size: whole(choices, "eyes_size", inherited.eyes_size)?,
            eye_pairs: whole(choices, "eye_pairs", inherited.eye_pairs)?,
            shape,
            head: whole(choices, "head", inherited.head)?,
        })
    }

    /// `None` si une valeur est hors bornes : [`TrameChoices::decode`] en juge.
    fn encode(&self) -> Option<[u8; creature_mesh::trame::CHOICES_BYTES]> {
        let byte = |v: i64| u8::try_from(v).ok();
        let place = |p: Option<[i64; 3]>| match p {
            None => Some(None),
            Some([segment, attach, angle]) => Some(Some(Place {
                // 255 veut dire « d'office » dans les octets : ce n'est pas un segment.
                segment: byte(segment).filter(|s| *s != u8::MAX)?,
                attach: byte(attach)?,
                angle: byte(angle)?,
            })),
        };
        let [size, legs, brawn, flesh, leather] = self.shape;
        let choices = TrameChoices {
            diet: match self.diet {
                0 => None,
                code => Some(Diet::from_code(byte(code)?)?),
            },
            mouth: place(self.mouth)?,
            mouth_size: byte(self.mouth_size)?,
            eyes: place(self.eyes)?,
            eyes_size: byte(self.eyes_size)?,
            eye_pairs: byte(self.eye_pairs)?,
            shape: Shape {
                size: choice_of(size, Size::from_code)?,
                legs: choice_of(legs, Legs::from_code)?,
                brawn: choice_of(brawn, Brawn::from_code)?,
                flesh: choice_of(flesh, Flesh::from_code)?,
                leather: choice_of(leather, Leather::from_code)?,
            },
            tail: choice_of(self.tail[0], Tail::from_code)?,
            carriage: choice_of(self.tail[1], Carriage::from_code)?,
            // Pas encore de clé : à ajouter avec les boutons et le prix.
            supports: None,
            head: choice_of(self.head, HeadType::from_code)?,
            before_skulls: false,
        };
        let bytes = choices.encode();
        TrameChoices::decode(&bytes).map(|_| bytes)
    }
}

/// Le vécu de la cellule, rendu par `PropaguleBridge.cell_life()` : `tier`, `surplus`, `reserves`
/// (% du plein), `grain_matter`, `prey_matter`, `retort`, `ember`, `fled`, `sought`, `charged`.
pub(crate) fn life_dictionary(life: &CellLife) -> VarDictionary {
    let matter = |v: u64| i64::try_from(v).unwrap_or(i64::MAX);
    vdict! {
        "tier" => i64::from(life.tier),
        "surplus" => life.surplus,
        "reserves" => i64::from(life.reserves),
        "grain_matter" => matter(life.grain_matter),
        "prey_matter" => matter(life.prey_matter),
        "retort" => life.retort,
        "ember" => life.ember,
        "fled" => i64::from(life.fled),
        "sought" => i64::from(life.sought),
        "charged" => i64::from(life.charged),
    }
}

/// L'inverse de `life_dictionary` ; toutes les clés sont attendues.
fn life_in(dict: &VarDictionary) -> Option<CellLife> {
    let number = |key: &str| dict.get(key)?.try_to::<i64>().ok();
    let flag = |key: &str| dict.get(key)?.try_to::<bool>().ok();
    let byte = |key: &str| u8::try_from(number(key)?).ok();
    let count = |key: &str| u32::try_from(number(key)?).ok();
    let matter = |key: &str| u64::try_from(number(key)?).ok();
    Some(CellLife {
        tier: byte("tier")?,
        surplus: flag("surplus")?,
        reserves: byte("reserves")?,
        grain_matter: matter("grain_matter")?,
        prey_matter: matter("prey_matter")?,
        retort: flag("retort")?,
        ember: flag("ember")?,
        fled: count("fled")?,
        sought: count("sought")?,
        charged: count("charged")?,
    })
}

fn leanings_dictionary(l: &Leanings) -> VarDictionary {
    vdict! {
        "diet" => diet_code(Some(l.diet)),
        "easy_mouth" => l.easy_mouth,
        "night" => i64::from(l.night),
        "gift" => l.gift.map_or(0, |g| g as i64),
    }
}

fn leanings_of(diet: i64, easy_mouth: bool, night: i64, gift: i64) -> Option<Leanings> {
    Some(Leanings {
        diet: Diet::from_code(u8::try_from(diet).ok()?)?,
        easy_mouth,
        night: i32::try_from(night).ok()?,
        gift: match gift {
            0 => None,
            1 => Some(Gift::Hearing),
            2 => Some(Gift::Smell),
            3 => Some(Gift::ForwardEyes),
            _ => return None,
        },
    })
}

fn leanings_in(dict: &VarDictionary) -> Option<Leanings> {
    let number = |key: &str| dict.get(key)?.try_to::<i64>().ok();
    leanings_of(
        number("diet")?,
        dict.get("easy_mouth")?.try_to::<bool>().ok()?,
        number("night")?,
        number("gift")?,
    )
}

/// Les choix tels que les règles les lisent ; `None` si une valeur est hors bornes. Sans
/// indication, une pièce est « déplacée » quand sa place n'est pas celle d'office. `cell` : les octets de la
/// cellule, `None` s'ils ne se lisent pas. Une bouche plus grande que ce corps n'en montre ne compte que pour ce qui
/// se voit ; un corps refusé ne borne rien.
fn ruled(
    f: &Fields,
    mouth_moved: Option<bool>,
    eyes_moved: Option<bool>,
    cell: &[u8],
) -> Option<Choices> {
    let c = TrameChoices::decode(&f.encode()?)?;
    let paid = paid_mouth(&cell::decode(cell).ok()?, &c).ok();
    Some(Choices {
        diet: c.diet,
        mouth_size: paid.unwrap_or(c.mouth_size),
        mouth_moved: mouth_moved.unwrap_or(c.mouth.is_some()),
        eyes_size: c.eyes_size,
        eyes_moved: eyes_moved.unwrap_or(c.eyes.is_some()),
        eye_pairs: c.eye_pairs,
    })
}

/// Le dictionnaire de `choices`, plus les [`RULED_KEYS`] : `cell` est due, les autres sont facultatives.
fn choices_in(dict: &VarDictionary) -> Option<Choices> {
    let moved = |key: &str| match dict.get(key) {
        None => Some(None),
        Some(v) => v.try_to::<bool>().ok().map(Some),
    };
    let cell = (dict.get("cell")).and_then(|v| v.try_to::<PackedByteArray>().ok());
    let Some(cell) = cell.filter(|c| cell::decode(c.as_slice()).is_ok()) else {
        godot_error!("TRAME: \"cell\" is missing or does not read, nothing is priced");
        return None;
    };
    ruled(
        &read_choices(dict, &RULED_KEYS)?,
        moved("mouth_moved")?,
        moved("eyes_moved")?,
        cell.as_slice(),
    )
}

/// Le squelette et la chair du même dictionnaire ; `None` si un code est inconnu.
fn frame_in(dict: &VarDictionary) -> Option<Frame> {
    let codes = read_choices(dict, &RULED_KEYS)?.shape;
    Frame::from_codes(codes.map(|c| u8::try_from(c).unwrap_or(u8::MAX)))
}

/// Rang du lieu d'après sa clé ; 0 : aucun lieu (clé vide).
fn site_rank(key: &str) -> Option<u8> {
    if key.is_empty() {
        Some(0)
    } else {
        site_number(key)
    }
}

fn whole(dictionary: &VarDictionary, key: &str, default: i64) -> Option<i64> {
    dictionary
        .get(key)
        .map_or(Some(default), |v| v.try_to::<i64>().ok())
}

/// Clé absente ou dictionnaire vide : la place d'office.
fn read_place(dictionary: &VarDictionary, key: &str) -> Option<Option<[i64; 3]>> {
    let Some(value) = dictionary.get(key) else {
        return Some(None);
    };
    let place = value.try_to::<VarDictionary>().ok()?;
    if place.is_empty() {
        return Some(None);
    }
    let field = |key: &str| place.get(key)?.try_to::<i64>().ok();
    Some(Some([field("segment")?, field("attach")?, field("angle")?]))
}

fn place_dictionary(place: Option<[i64; 3]>) -> VarDictionary {
    place.map_or_else(VarDictionary::new, |[segment, attach, angle]| {
        vdict! { "segment" => segment, "attach" => attach, "angle" => angle }
    })
}

/// Du repère de `Layout` (mm) à celui de Godot, corps posé sur ses pieds.
fn metres(position: [i32; 3], lift: f32) -> Vector3 {
    let [x, y, z] = position.map(|c| c as f32 * 0.001);
    Vector3::new(x, y + lift, z)
}

/// Le segment à écrire dans une place pour cet os du corps rendu.
fn rank_of(ranks: &[u8], segment: u8) -> u8 {
    ranks.get(usize::from(segment)).copied().unwrap_or(NO_RANK)
}

/// Les lignes de trame d'une recette ; `rank` dit le segment à écrire pour chacun de ses os.
fn lines_of(recipe: &[u8], rank: impl Fn(u8) -> u8) -> Array<VarDictionary> {
    let mut out = Array::new();
    let Ok(recipe) = creature_core::decode(recipe) else {
        return out;
    };
    let lift = Skeleton::of(&recipe).ground_lift();
    for line in trame_lines(&recipe) {
        let points = || line.points.iter();
        let positions: PackedVector3Array = points().map(|p| metres(p.position, lift)).collect();
        let segment: PackedByteArray = points().map(|p| rank(p.place.segment)).collect();
        let attach: PackedByteArray = points().map(|p| p.place.attach).collect();
        let angle: PackedByteArray = points().map(|p| p.place.angle).collect();
        let kind: i64 = match line.kind {
            LineKind::Dorsal => 0,
            LineKind::Crown => 1,
            LineKind::Flank => 2,
            LineKind::Ventral => 3,
        };
        out.push(&vdict! {
            "kind" => kind,
            "mouth" => line.kind.carries(PartKind::Mouth),
            "eyes" => line.kind.carries(PartKind::Eye),
            "positions" => &positions,
            "segment" => &segment,
            "attach" => &attach,
            "angle" => &angle,
        });
    }
    out
}

/// Les pièces que le corps porte ; vrai pour la paire d'yeux de ses orbites, et pour elle seule. Elle se
/// reconnaît à son rang : deux paires peuvent avoir la même taille. Les pièces écrites ouvrent la liste de
/// [`worn`], dans l'ordre de la recette.
fn with_orbits(recipe: &Recipe, layout: &Layout) -> Vec<(Part, bool)> {
    let orbit = main_eye(recipe);
    let worn = worn(recipe, layout).into_iter().enumerate();
    worn.map(|(i, part)| (part, orbit == Some(i))).collect()
}

/// Les pièces que le corps porte, écrites ou d'office.
fn parts_of(recipe: &Recipe, ranks: &[u8]) -> Array<VarDictionary> {
    let layout = Layout::of(recipe);
    let lift = Skeleton::of(recipe).ground_lift();
    let mut out = Array::new();
    for (part, orbit) in with_orbits(recipe, &layout) {
        let positions: PackedVector3Array = (part.angles())
            .filter_map(|angle| {
                Spot::of(
                    &layout,
                    Place {
                        angle,
                        ..part.place
                    },
                )
            })
            .map(|spot| metres(spot.position, lift))
            .collect();
        let place = part.place;
        let rank = rank_of(ranks, place.segment);
        let place = [rank, place.attach, place.angle].map(i64::from);
        out.push(&vdict! {
            "kind" => i64::from(part.kind.code()),
            "place" => &place_dictionary(Some(place)),
            "size" => f64::from(part.size) * 0.001,
            "mirrored" => part.mirrored,
            "written" => recipe.parts().contains(&part),
            "orbit" => orbit,
            "positions" => &positions,
        });
    }
    out
}

#[derive(GodotClass)]
#[class(base = RefCounted, init)]
struct TrameSim {
    base: Base<RefCounted>,
}

#[godot_api]
impl TrameSim {
    /// Le corps de cette cellule avec ces choix (32 octets, voir `choice_bytes`). Rend `recipe`
    /// (octets, pour `CreatureBody.load`), `capabilities` (comme `CreatureBody.capabilities()`,
    /// `senses` compris), `diet` (0 aucun, 1 brouteur, 2 mêle-tout), `head` (code du type de tête, 1 à
    /// 17 ; 0 : pas de crâne), `mouth_most` (la plus grande `mouth_size` qui se
    /// voie, en % : au-delà, le corps n'en garde rien) et `parts`. Par pièce, portée
    /// par le corps : `kind` (1 bouche, 2 yeux, 3 narines, 4 oreilles), `place`, `size` (m),
    /// `mirrored`, `written` (faux : place d'office, pas dans la recette), `positions` (une, ou
    /// deux si elle est symétrique), `orbit` (la paire d'un crâne : elle ne se place pas). Vide, et une
    /// erreur au journal, si les choix placent cette paire.
    ///
    /// Une place se compte sur le corps d'avant la queue choisie : le `segment` rendu dans `parts`
    /// se renvoie tel quel à `choice_bytes`, et `ranks` le donne pour chaque os (à passer à
    /// `lines_ranked`). Une pièce sur un os neuf rend 255, que `choice_bytes` refuse : cette place
    /// ne se renvoie pas. Vide si la cellule ou les choix sont refusés.
    #[func]
    fn compose(cell: PackedByteArray, choices: PackedByteArray) -> VarDictionary {
        let Some((recipe, ranks)) = composed(cell.as_slice(), choices.as_slice()) else {
            return VarDictionary::new();
        };
        if TrameChoices::decode(choices.as_slice()).is_some_and(|c| places_orbits(&recipe, &c)) {
            godot_error!("TRAME: \"eyes\" places the second pair, and there is only one");
            return VarDictionary::new();
        }
        let bytes = PackedByteArray::from(encode(&recipe).as_slice());
        vdict! {
            "recipe" => &bytes,
            "capabilities" => &capabilities_dictionary(&Capabilities::of(&recipe)),
            "diet" => diet_code(recipe.diet()),
            "head" => recipe.head().map_or(0, |h| i64::from(h.kind.code())),
            "mouth_most" => most_mouth(cell.as_slice(), &recipe),
            "parts" => &parts_of(&recipe, &ranks),
            "ranks" => &PackedByteArray::from(ranks.as_slice()),
        }
    }

    /// Lignes de trame d'une recette. Par ligne : `kind` (0 dorsale, 1 haut du crâne, 2 flanc,
    /// 3 ventrale), `mouth` et `eyes` (ce qu'elle porte), puis un tableau par champ, de l'arrière
    /// vers l'avant : `positions`, `segment`, `attach`, `angle`. Vide si la recette est invalide.
    #[func]
    fn lines(recipe: PackedByteArray) -> Array<VarDictionary> {
        lines_of(recipe.as_slice(), |segment| segment)
    }

    /// `lines`, les segments comptés comme dans les choix. `ranks` : celui que `compose` rend avec
    /// cette recette. Un os de la queue choisie, ou absent de `ranks`, rend 255.
    #[func]
    fn lines_ranked(recipe: PackedByteArray, ranks: PackedByteArray) -> Array<VarDictionary> {
        lines_of(recipe.as_slice(), |segment| {
            rank_of(ranks.as_slice(), segment)
        })
    }

    /// Choix encodés → `diet` (0 aucun, 1 brouteur, 2 mêle-tout), `mouth` et `eyes` (place ;
    /// vide : d'office ; `eyes` place la seconde paire), `mouth_size` et `eyes_size` (% de
    /// l'héritée ; bornes : `sizes`), `eye_pairs`, `head` (type de tête, 0 : hérité), puis le
    /// squelette et la chair : `size`, `legs`, `brawn`, `flesh`, `leather` (0 hérité, 1 à 3 du
    /// moins au plus) ; la queue : `tail` (0 héritée, 1 aucune, 2 courte, 3 longue) et `tail_set`
    /// (0 hérité, 1 basse, 2 droite, 3 dressée ; refusé sans queue). Des choix d'avant le crâne reviennent
    /// aux bornes d'aujourd'hui, sans places. Vide si les octets sont refusés.
    #[func]
    fn choices(bytes: PackedByteArray) -> VarDictionary {
        let Some(f) = opened(bytes.as_slice()) else {
            return VarDictionary::new();
        };
        let mut out = vdict! {
            "diet" => f.diet,
            "mouth" => &place_dictionary(f.mouth),
            "mouth_size" => f.mouth_size,
            "eyes" => &place_dictionary(f.eyes),
            "eyes_size" => f.eyes_size,
            "eye_pairs" => f.eye_pairs,
            "head" => f.head,
        };
        for (key, code) in SHAPE_KEYS.into_iter().zip(f.shape) {
            out.set(key, code);
        }
        for (key, code) in TAIL_KEYS.into_iter().zip(f.tail) {
            out.set(key, code);
        }
        out
    }

    /// L'inverse de `choices`. Une clé absente garde le corps hérité : `choice_bytes({})` ne change
    /// rien. Vide si une valeur est d'un autre type ou hors bornes ; vide, et une erreur au journal, pour
    /// une clé inconnue.
    #[func]
    fn choice_bytes(choices: VarDictionary) -> PackedByteArray {
        read_choices(&choices, &[])
            .and_then(|f| f.encode())
            .map_or_else(PackedByteArray::new, |b| {
                PackedByteArray::from(b.as_slice())
            })
    }

    /// Bornes des tailles, en % de l'héritée : `mouth_size` et `eyes_size`, chacune [la plus petite, la plus
    /// grande]. La bouche d'un crâne s'arrête avant : `mouth_most` de `compose`.
    #[func]
    fn sizes() -> VarDictionary {
        let pair = |(low, high): (u8, u8)| PackedInt64Array::from([low.into(), high.into()]);
        vdict! {
            "mouth_size" => &pair(MOUTH_SIZE_PC),
            "eyes_size" => &pair(EYES_SIZE_PC),
        }
    }

    /// Étoffe amassée par la cellule (entier, % d'étoffe). `life` : le dictionnaire de
    /// `PropaguleBridge.cell_life()`, toutes clés attendues. -1 s'il est mal formé.
    #[func]
    fn budget(life: VarDictionary) -> i64 {
        life_in(&life).map_or(-1, |l| trame::budget(&l).into())
    }

    /// Ce que la cellule rend gratuit : `diet` (1 brouteur, 2 mêle-tout), `easy_mouth`, `night`
    /// (portée de nuit, % de celle mesurée), `gift` (0 aucun, 1 ouïe, 2 flair, 3 yeux devant).
    /// `life` : comme pour `budget`. Vide s'il est mal formé.
    #[func]
    fn leanings(life: VarDictionary) -> VarDictionary {
        life_in(&life).map_or_else(VarDictionary::new, |l| {
            leanings_dictionary(&trame::leanings(&l))
        })
    }

    /// Étoffe que demande ce corps (entier). `leanings` : rendu par `leanings`, toutes clés
    /// attendues. `site` : clé du lieu (`"red_pit"`…), vide : aucun. `choices` : la forme de
    /// `choices()` (`diet`, `mouth`, `mouth_size`, `eyes`, `eyes_size`, `eye_pairs`, clés absentes :
    /// hérité), plus `cell`, toujours due (les octets de la cellule : la part d'une grande bouche que ce corps
    /// ne montre pas ne se paie pas, `mouth_most`), et, facultatifs, `mouth_moved`, `eyes_moved`. -1 si
    /// la cellule manque ou ne se lit pas, si l'un est mal formé ou le
    /// lieu inconnu ; les clés se refusent comme dans `choice_bytes`.
    #[func]
    fn price(leanings: VarDictionary, site: GString, choices: VarDictionary) -> i64 {
        let read = || {
            Some(trame::framed_price(
                &leanings_in(&leanings)?,
                site_rank(&site.to_string())?,
                &choices_in(&choices)?,
                &frame_in(&choices)?,
            ))
        };
        read().map_or(-1, i64::from)
    }

    /// Faim en plus, en % (entier), à passer à `ShoreSim.set_build`. Mêmes `leanings` et `choices`
    /// que `price`. -1 s'ils sont mal formés.
    #[func]
    fn upkeep(leanings: VarDictionary, choices: VarDictionary) -> i64 {
        let read = || {
            Some(trame::framed_upkeep(
                &leanings_in(&leanings)?,
                &choices_in(&choices)?,
                &frame_in(&choices)?,
            ))
        };
        read().map_or(-1, i64::from)
    }

    /// Vrai si ce prix (entier, % d'étoffe) tient dans ce budget. Faux pour un -1 de `price` ou
    /// `budget`.
    #[func]
    fn accept(budget: i64, price: i64) -> bool {
        let read = |v: i64| i32::try_from(v).ok().filter(|v| *v >= 0);
        read(budget)
            .zip(read(price))
            .is_some_and(|(budget, price)| trame::accept(budget, price))
    }

    /// Réserves de départ en plus, en % d'une réserve pleine (0 à 15) : l'étoffe que la Trame
    /// n'a pas dépensée. À passer à `ShoreSim.stock`. 0 pour un -1 de `price` ou `budget`.
    #[func]
    fn spare(budget: i64, price: i64) -> i64 {
        let read = |v: i64| i32::try_from(v).ok().filter(|v| *v >= 0);
        read(budget)
            .zip(read(price))
            .map_or(0, |(budget, price)| trame::spare(budget, price).into())
    }

    /// Les sens du corps avec ce que la cellule leur ajoute. `senses` et le retour : la forme de
    /// `capabilities.senses` (`field`, `overlap`, `blind_rear` en radians, `eye_height` et
    /// `mouth_reach` en m, `night` et `bite` en parts, `head_down`, `diet`). Vide si l'une des
    /// entrées est mal formée.
    #[func]
    fn sharpen(leanings: VarDictionary, senses: VarDictionary) -> VarDictionary {
        let read = || Some(leanings_in(&leanings)?.sharpen(senses_in(&senses)?));
        read().map_or_else(VarDictionary::new, |s| senses_dictionary(&s))
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use creature_core::trame_spots;

    fn chosen() -> Fields {
        Fields {
            diet: 1,
            mouth_size: 130,
            eyes_size: 120,
            eye_pairs: 2,
            shape: [3, 1, 2, 0, 3],
            tail: [3, 1],
            head: 3,
            ..Fields::of(&TrameChoices::default())
        }
    }

    #[test]
    fn choices_round_trip_through_bytes() {
        let fields = chosen();
        let bytes = fields.encode().unwrap();
        assert_eq!(Fields::of(&TrameChoices::decode(&bytes).unwrap()), fields);
        let out_of_range = Fields {
            eye_pairs: 3,
            ..fields
        };
        assert!(out_of_range.encode().is_none());
    }

    #[test]
    fn shape_codes_keep_their_order_and_their_bounds() {
        let shape = |shape| Fields { shape, ..chosen() }.encode();
        let read = TrameChoices::decode(&shape([1, 2, 3, 0, 2]).unwrap()).unwrap();
        assert_eq!(
            read.shape,
            Shape {
                size: Some(Size::Small),
                legs: Some(Legs::Medium),
                brawn: Some(Brawn::Strong),
                flesh: None,
                leather: Some(Leather::Thick),
            }
        );
        for at in 0..SHAPE_KEYS.len() {
            for bad in [-1, 4, 256] {
                let mut codes = [0; 5];
                codes[at] = bad;
                assert!(shape(codes).is_none(), "{} = {bad}", SHAPE_KEYS[at]);
            }
        }
    }

    #[test]
    fn tail_codes_keep_their_order_and_their_bounds() {
        let tail = |tail| Fields { tail, ..chosen() }.encode();
        let read = |codes| {
            let choices = TrameChoices::decode(&tail(codes).unwrap()).unwrap();
            assert_eq!(Fields::of(&choices).tail, codes);
            (choices.tail, choices.carriage)
        };
        assert_eq!(read([0, 1]), (None, Some(Carriage::Low)));
        assert_eq!(read([1, 0]), (Some(Tail::Absent), None));
        assert_eq!(read([2, 2]), (Some(Tail::Short), Some(Carriage::Level)));
        assert_eq!(read([3, 3]), (Some(Tail::Long), Some(Carriage::Raised)));
        for at in 0..TAIL_KEYS.len() {
            for bad in [-1, 4, 256] {
                let mut codes = [0; 2];
                codes[at] = bad;
                assert!(tail(codes).is_none(), "{} = {bad}", TAIL_KEYS[at]);
            }
        }
        // Un port sans queue.
        assert!(tail([1, 2]).is_none());
    }

    #[test]
    fn an_unknown_choice_is_named() {
        let keys = |own: &[&str]| own.iter().map(|k| k.to_string()).collect::<Vec<_>>();
        let all: Vec<&str> = (FACE_KEYS.iter().chain(&SHAPE_KEYS).chain(&TAIL_KEYS))
            .copied()
            .collect();
        assert_eq!(stranger(keys(&all), &[]), None);
        assert_eq!(stranger(keys(&[]), &[]), None);
        let wrong = |own: &[&str], also: &[&str]| stranger(keys(own), also);
        assert_eq!(wrong(&["diet", "robe", "bytes"], &[]), Some("robe".into()));
        // Lu par `price`, refusé par `choice_bytes`.
        assert_eq!(wrong(&RULED_KEYS, &RULED_KEYS), None);
        assert_eq!(wrong(&RULED_KEYS, &[]), Some("mouth_moved".into()));
    }

    #[test]
    fn head_codes_keep_their_bounds_and_their_diet() {
        let cell = cell::encode(&cell::presets::player());
        let of = |diet, head| {
            Fields {
                diet,
                head,
                ..chosen()
            }
            .encode()
        };
        for head in 0..=17 {
            let bytes = of(1, head).unwrap();
            assert_eq!(
                Fields::of(&TrameChoices::decode(&bytes).unwrap()).head,
                head
            );
            // Les neuf premiers broutent ; 0 garde la tête héritée.
            assert_eq!(composed(&cell, &bytes).is_some(), head <= 9, "{head}");
        }
        assert!(of(1, 18).is_none() && of(1, -1).is_none());
    }

    #[test]
    fn eyes_in_their_orbits_have_no_place() {
        let skull = families::heir(&cell::presets::player()).unwrap().1;
        let round = families::beads().unwrap();
        assert!(skull.head().is_some() && round.head().is_none());
        for (eye_pairs, before_skulls, refused) in
            [(2, false, false), (1, false, true), (1, true, false)]
        {
            let choices = TrameChoices {
                eyes: Some(Place {
                    segment: 1,
                    attach: 200,
                    angle: 40,
                }),
                eye_pairs,
                before_skulls,
                ..TrameChoices::default()
            };
            assert_eq!(places_orbits(&skull, &choices), refused);
            assert!(!places_orbits(&round, &choices));
        }
        for (eyes_size, kept) in [(79, false), (80, true), (130, true), (131, false)] {
            let sized = Fields {
                eyes_size,
                ..chosen()
            };
            assert_eq!(sized.encode().is_some(), kept, "{eyes_size}");
        }
    }

    /// Décision 330 : sur le cou, la grande bouche se montre et se paie entière ; sur la tête, seule la part que la
    /// fente montre se paie, en étoffe et en faim, et y passer recompte.
    #[test]
    fn a_mouth_is_paid_for_as_far_as_it_shows() {
        let player = cell::presets::player();
        let bytes = cell::encode(&player);
        let heir = families::heir(&player).unwrap().1;
        let skull = Layout::of(&heir);
        let skull = skull.segments()[skull.head()].source as u8;
        let spots = trame_spots(&heir, PartKind::Mouth);
        let on = |head: bool| spots.iter().find(|s| (s.place.segment == skull) == head);
        let paid = |head: bool, mouth_size: u8| {
            let fields = Fields::of(&TrameChoices {
                mouth: Some(on(head).unwrap().place),
                mouth_size,
                ..TrameChoices::default()
            });
            // Sans la cellule, rien n'est compté : ni l'hérité, ni la taille demandée.
            for bad in [&bytes[..0], &bytes[..bytes.len() - 1], &bytes[1..]] {
                assert!(ruled(&fields, None, None, bad).is_none());
            }
            let choices = ruled(&fields, None, None, &bytes).unwrap();
            let lean = trame::leanings(&CellLife::default());
            let body = composed(&bytes, &fields.encode().unwrap()).unwrap().0;
            let price = trame::price(&lean, 0, &choices);
            (
                price,
                trame::upkeep(&lean, &choices),
                most_mouth(&bytes, &body),
            )
        };
        // Ce que doit une bouche de cette taille, déplacée, sans regarder le corps.
        let due = |mouth_size| {
            let choices = Choices {
                mouth_size,
                mouth_moved: true,
                ..Choices::default()
            };
            let lean = trame::leanings(&CellLife::default());
            (
                trame::price(&lean, 0, &choices),
                trame::upkeep(&lean, &choices),
            )
        };
        let (price, hunger, most) = paid(false, 160);
        assert_eq!((price, hunger, most), (trame::INHERITED + 16, 3, 160));
        let (price, hunger, most) = paid(true, 160);
        assert_eq!(most, 140);
        assert_eq!((price, hunger), due(140));
        assert!(price < trame::INHERITED + 16);
        // Sous le plafond, la tête ne change rien.
        let (price, hunger, _) = paid(true, 120);
        assert_eq!((price, hunger), due(120));
    }

    /// Une gerbille ne montre pas la bouche héritée entière : rien n'est dû, même agrandie sous une autre tête, et la
    /// bouchée est celle de la bouche qui se voit.
    #[test]
    fn a_small_gape_counts_even_when_nothing_was_set() {
        let player = cell::presets::player();
        let bytes = cell::encode(&player);
        let of = |head, mouth_size| {
            let choices = TrameChoices {
                diet: Some(Diet::Grazer),
                head: Some(head),
                mouth_size,
                ..TrameChoices::default()
            };
            let counted = ruled(&Fields::of(&choices), None, None, &bytes).unwrap();
            let lean = trame::leanings(&CellLife::default());
            let due = (
                trame::price(&lean, 0, &counted),
                trame::upkeep(&lean, &counted),
            );
            let body = composed(&bytes, &choices.encode()).unwrap().0;
            let bite = Capabilities::of(&body).senses.bite_pm;
            (due, counted.mouth_size, most_mouth(&bytes, &body), bite)
        };
        for (head, most) in [(HeadType::Gerbil, 95), (HeadType::Hare, 113)] {
            let kept = of(head, most);
            assert_eq!((kept.1, kept.2), (most, i64::from(most)), "{head:?}");
            // Rien de réglé, puis une bouche agrandie avant de changer de tête.
            for asked in [100, 140, 160] {
                let counted = of(head, asked);
                let shown = asked.min(most);
                assert_eq!(counted.1, shown, "{head:?} {asked}");
                assert_eq!(counted, of(head, shown), "{head:?} {asked}");
            }
        }
        assert_eq!(of(HeadType::Gerbil, 160).0, (trame::INHERITED, 0));
    }

    /// Les mêmes bornes dans le corps, dans les prix, et dans la copie de secours de l'écran.
    #[test]
    fn sizes_have_one_range() {
        assert_eq!(i32::from(MOUTH_SIZE_PC.1), trame::MOUTH_LARGEST);
        assert_eq!(i32::from(EYES_SIZE_PC.1), trame::EYES_LARGEST);
        let screen = include_str!("../../../godot/editor/trame_rules.gd");
        for (name, (least, largest)) in [("MOUTH", MOUTH_SIZE_PC), ("EYES", EYES_SIZE_PC)] {
            let told = format!("const {name} := {{\"least\": {least}, \"largest\": {largest},");
            assert!(screen.contains(&told), "{told}");
        }
    }

    /// Gardé, ouvert, renvoyé par l'écran : d'avant le crâne, un corps s'ouvre sans ses places ; d'aujourd'hui, un
    /// corps sans crâne garde les siennes.
    #[test]
    fn a_kept_body_opens_and_goes_back() {
        let at = |body: &Recipe, kind| {
            let worn = worn(body, &Layout::of(body)).into_iter();
            worn.filter(|p| p.kind == kind).map(|p| p.place).next()
        };
        let player = cell::presets::player();
        let bare = |c: &cell::CellRecipe| families::heir(c).unwrap().1.head().is_none();
        let round = [cell::presets::small(), cell::presets::large()]
            .into_iter()
            .find(bare)
            .unwrap();
        for (cell, skulled) in [(player, true), (round, false)] {
            let heir = families::heir(&cell).unwrap().1;
            assert_eq!(heir.head().is_some(), skulled);
            for before_skulls in [true, false] {
                let kept = TrameChoices {
                    mouth: at(&heir, PartKind::Mouth),
                    eyes: at(&heir, PartKind::Eye).filter(|_| before_skulls || !skulled),
                    eyes_size: 120,
                    before_skulls,
                    ..TrameChoices::default()
                };
                let fields = opened(&kept.encode()).unwrap();
                let back = TrameChoices::decode(&fields.encode().unwrap()).unwrap();
                let places = (back.mouth, back.eyes);
                let wanted = if before_skulls {
                    (None, None)
                } else {
                    (kept.mouth, kept.eyes)
                };
                assert_eq!(places, wanted, "{skulled} {before_skulls}");
                assert_eq!((back.eyes_size, back.before_skulls), (120, false));
                let body = compose_kept(&cell, &back).unwrap().0;
                assert!(!places_orbits(&body, &back));
            }
        }
    }

    /// Le point de l'écran part de la paire que l'orbite ne tient pas, jamais de l'autre.
    #[test]
    fn two_pairs_of_one_size_keep_one_pair_in_the_orbits() {
        let skull = families::heir(&cell::presets::player()).unwrap().1;
        let eyes = |body: &Recipe| -> Vec<(Part, bool)> {
            let worn = with_orbits(body, &Layout::of(body)).into_iter();
            worn.filter(|(p, _)| p.kind == PartKind::Eye).collect()
        };
        let main = skull.parts()[main_eye(&skull).unwrap()];
        assert_eq!(eyes(&skull), [(main, true)]);
        // Derrière l'orbite, devant elle, et à sa place même.
        for attach in [40, main.place.attach.saturating_add(20), main.place.attach] {
            let twin = Part {
                place: Place {
                    attach,
                    ..main.place
                },
                ..main
            };
            let mut parts = skull.parts().to_vec();
            parts.push(twin);
            let body = skull.remade(skull.segments().to_vec(), parts).unwrap();
            let found = eyes(&body);
            assert!(found.len() == 2 && found.iter().all(|(p, _)| p.size == main.size));
            assert_eq!(
                found.iter().filter(|(_, orbit)| *orbit).count(),
                1,
                "{attach}"
            );
            let held = found.iter().find(|(_, orbit)| *orbit).unwrap().0;
            assert_eq!(held, body.parts()[main_eye(&body).unwrap()]);
        }
        // Ce que l'écran compose : la paire ajoutée est toujours la plus petite, donc la place choisie est
        // la sienne. L'écran n'en propose aucune dans l'orbite.
        let spots = trame_spots(&skull, PartKind::Eye);
        let on_skull =
            |s: &&creature_core::TrameSpot| !s.median && s.place.segment == main.place.segment;
        let chosen = spots.iter().find(on_skull).unwrap().place;
        for eyes_size in [80, 100, 130] {
            let choices = TrameChoices {
                eyes: Some(chosen),
                eye_pairs: 2,
                eyes_size,
                ..TrameChoices::default()
            };
            let cell = cell::presets::player();
            let body = compose_kept(&cell, &choices).unwrap().0;
            let found = eyes(&body);
            let free: Vec<_> = found.iter().filter(|(_, orbit)| !orbit).collect();
            assert_eq!((found.len(), free.len()), (2, 1), "{eyes_size} %");
            assert_eq!(free[0].0.place, chosen, "{eyes_size} %");
        }
    }

    #[test]
    fn ranks_only_move_with_a_chosen_tail() {
        let cell = cell::encode(&cell::presets::player());
        let ranks = |tail| {
            let choices = Fields { tail, ..chosen() }.encode().unwrap();
            composed(&cell, &choices).unwrap().1
        };
        let same = ranks([0, 0]);
        assert!(same.iter().enumerate().all(|(i, r)| i == usize::from(*r)));
        assert_eq!(ranks([3, 0]).iter().filter(|r| **r == NO_RANK).count(), 8);
        assert_eq!(rank_of(&same, 200), NO_RANK);
        // La place d'une pièce posée sur un os neuf ne se renvoie pas.
        let mouth = Some([i64::from(NO_RANK), 0, 0]);
        assert!(Fields { mouth, ..chosen() }.encode().is_none());
    }

    #[test]
    fn rule_inputs_are_converted_or_refused() {
        let cell = cell::encode(&cell::presets::player());
        let choices = ruled(&chosen(), None, Some(true), &cell).unwrap();
        assert_eq!(choices.diet, Some(Diet::Grazer));
        // La gerbille choisie n'ouvre pas au-delà de 95 %, la tête héritée va jusqu'à 140.
        assert_eq!((choices.mouth_size, choices.eyes_size), (95, 120));
        let own = Fields {
            head: 0,
            ..chosen()
        };
        let own = ruled(&own, None, None, &cell).unwrap();
        assert_eq!((own.mouth_size, own.eyes_size), (130, 120));
        assert!(!choices.mouth_moved && choices.eyes_moved && choices.eye_pairs == 2);
        let out_of_range = Fields {
            eye_pairs: 3,
            ..chosen()
        };
        assert!(ruled(&out_of_range, None, None, &cell).is_none());
        let inherited = ruled(&Fields::of(&TrameChoices::default()), None, None, &cell);
        assert_eq!(inherited, Some(Choices::default()));
        assert_eq!(
            (site_rank(""), site_rank("low_streets")),
            (Some(0), Some(1))
        );
        assert_eq!(site_rank("nowhere"), None);
        let gift = leanings_of(2, true, 115, 3).unwrap().gift;
        assert_eq!(gift, Some(Gift::ForwardEyes));
        assert!(leanings_of(0, false, 100, 0).is_none());
        assert!(leanings_of(1, false, 100, 4).is_none());
    }

    #[test]
    fn composing_twice_gives_the_same_bytes() {
        let cell = cell::encode(&cell::presets::player());
        let choices = chosen().encode().unwrap();
        let body = || encode(&composed(&cell, &choices).unwrap().0);
        assert_eq!(body(), body());
        assert!(composed(&cell, &[]).is_none());
    }
}
