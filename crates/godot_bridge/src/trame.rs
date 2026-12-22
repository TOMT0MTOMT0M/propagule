//! La Trame (spec 011) pour Godot : choix du joueur → recette, capacités et pièces ; lignes où la
//! bouche et les yeux glissent. Mêmes unités que [`crate::creature`] : mètres, radians, pieds à
//! `y = 0`. Le pont convertit, `creature_mesh` et `creature_core` décident.
//!
//! Une place est `{segment, attach, angle}` (octets de la recette), à renvoyer telle quelle.

use creature_core::part::{worn, Spot};
use creature_core::{
    cell, encode, trame_lines, Capabilities, Diet, Layout, LineKind, PartKind, Place, Recipe,
};
use creature_mesh::{compose, Skeleton, TrameChoices};
use godot::prelude::*;

use crate::creature::{capabilities_dictionary, diet_code};

/// `None` si la cellule, les choix ou le corps qui en sort sont invalides.
fn composed(cell: &[u8], choices: &[u8]) -> Option<Recipe> {
    let cell = cell::decode(cell).ok()?;
    compose(&cell, &TrameChoices::decode(choices)?).ok()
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
        }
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
        };
        let bytes = choices.encode();
        TrameChoices::decode(&bytes).map(|_| bytes)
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

/// Les pièces que le corps porte, écrites ou d'office.
fn parts_of(recipe: &Recipe) -> Array<VarDictionary> {
    let layout = Layout::of(recipe);
    let lift = Skeleton::of(recipe).ground_lift();
    let mut out = Array::new();
    for part in worn(recipe, &layout) {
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
        let place = [place.segment, place.attach, place.angle].map(i64::from);
        out.push(&vdict! {
            "kind" => i64::from(part.kind.code()),
            "place" => &place_dictionary(Some(place)),
            "size" => f64::from(part.size) * 0.001,
            "mirrored" => part.mirrored,
            "written" => recipe.parts().contains(&part),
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
    /// `senses` compris), `diet` (0 aucun, 1 brouteur, 2 mêle-tout) et `parts`. Par pièce, portée
    /// par le corps : `kind` (1 bouche, 2 yeux, 3 narines, 4 oreilles), `place`, `size` (m),
    /// `mirrored`, `written` (faux : place d'office, pas dans la recette), `positions` (une, ou
    /// deux si elle est symétrique). Vide si la cellule ou les choix sont refusés.
    #[func]
    fn compose(cell: PackedByteArray, choices: PackedByteArray) -> VarDictionary {
        let Some(recipe) = composed(cell.as_slice(), choices.as_slice()) else {
            return VarDictionary::new();
        };
        let bytes = PackedByteArray::from(encode(&recipe).as_slice());
        vdict! {
            "recipe" => &bytes,
            "capabilities" => &capabilities_dictionary(&Capabilities::of(&recipe)),
            "diet" => diet_code(recipe.diet()),
            "parts" => &parts_of(&recipe),
        }
    }

    /// Lignes de trame d'une recette. Par ligne : `kind` (0 dorsale, 1 haut du crâne, 2 flanc,
    /// 3 ventrale), `mouth` et `eyes` (ce qu'elle porte), puis un tableau par champ, de l'arrière
    /// vers l'avant : `positions`, `segment`, `attach`, `angle`. Vide si la recette est invalide.
    #[func]
    fn lines(recipe: PackedByteArray) -> Array<VarDictionary> {
        let mut out = Array::new();
        let Ok(recipe) = creature_core::decode(recipe.as_slice()) else {
            return out;
        };
        let lift = Skeleton::of(&recipe).ground_lift();
        for line in trame_lines(&recipe) {
            let points = || line.points.iter();
            let positions: PackedVector3Array =
                points().map(|p| metres(p.position, lift)).collect();
            let segment: PackedByteArray = points().map(|p| p.place.segment).collect();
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

    /// Choix encodés → `diet` (0 aucun, 1 brouteur, 2 mêle-tout), `mouth` et `eyes` (place ;
    /// vide : d'office), `mouth_size` et `eyes_size` (% de l'hérité), `eye_pairs`. Vide si les
    /// octets sont refusés.
    #[func]
    fn choices(bytes: PackedByteArray) -> VarDictionary {
        let Some(choices) = TrameChoices::decode(bytes.as_slice()) else {
            return VarDictionary::new();
        };
        let f = Fields::of(&choices);
        vdict! {
            "diet" => f.diet,
            "mouth" => &place_dictionary(f.mouth),
            "mouth_size" => f.mouth_size,
            "eyes" => &place_dictionary(f.eyes),
            "eyes_size" => f.eyes_size,
            "eye_pairs" => f.eye_pairs,
        }
    }

    /// L'inverse de `choices`. Une clé absente garde le corps hérité : `choice_bytes({})` ne change
    /// rien. Vide si une valeur est d'un autre type ou hors bornes.
    #[func]
    fn choice_bytes(choices: VarDictionary) -> PackedByteArray {
        let inherited = Fields::of(&TrameChoices::default());
        let read = || {
            Some(Fields {
                diet: whole(&choices, "diet", inherited.diet)?,
                mouth: read_place(&choices, "mouth")?,
                mouth_size: whole(&choices, "mouth_size", inherited.mouth_size)?,
                eyes: read_place(&choices, "eyes")?,
                eyes_size: whole(&choices, "eyes_size", inherited.eyes_size)?,
                eye_pairs: whole(&choices, "eye_pairs", inherited.eye_pairs)?,
            })
        };
        read()
            .and_then(|f| f.encode())
            .map_or_else(PackedByteArray::new, |b| {
                PackedByteArray::from(b.as_slice())
            })
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn chosen() -> Fields {
        Fields {
            diet: 1,
            mouth_size: 130,
            eyes_size: 150,
            eye_pairs: 2,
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
    fn composing_twice_gives_the_same_bytes() {
        let cell = cell::encode(&cell::presets::player());
        let choices = chosen().encode().unwrap();
        let body = || encode(&composed(&cell, &choices).unwrap());
        assert_eq!(body(), body());
        assert!(composed(&cell, &[]).is_none());
    }
}
