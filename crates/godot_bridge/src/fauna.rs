//! La faune d'une partie (spec 012) pour Godot : `creature_mesh::fauna`, corps et robes tirés d'une
//! graine. Le pont ne fait que convertir ; aucune règle ici. Les graines vont sur 64 bits de bout en
//! bout : l'`int` de Godot en porte les bits tels quels (une graine peut donc s'afficher négative).
//! Les recettes sortent encodées, à donner à `CreatureBody.load`.

use core_sim::fauna::MOST_SPECIES;
use creature_core::{decode, encode};
use creature_mesh::fauna::{self, stands_tall, HunterKind, Motif, SpeciesTraits};
use creature_mesh::outline::{self, Veils};
use creature_mesh::robe::Robe;
use creature_mesh::species::{
    species_from, species_of, Climate, Habitat, Reference, Species, TRIES,
};
use godot::prelude::*;

/// Itérations du motif : le défaut de `CreatureBody.grow_skin`, la robe tirée n'en dit rien.
const PATTERN_STEPS: i64 = 3_000;

#[derive(GodotClass)]
#[class(base = RefCounted, init)]
struct FaunaSim {
    base: Base<RefCounted>,
}

#[godot_api]
impl FaunaSim {
    /// Le corps d'un chasseur (`kind` : 0 Coureuse, 1 Affût, 2 Aplomb) dont la pointe tombe entre
    /// `sprint_min` et `sprint_max`, en m/s : `x` et `y` de `ShoreSim.speed_bounds`. Des bornes qui
    /// débordent de la plage du genre (`HunterKind::pace`) y sont ramenées par `creature_mesh`.
    /// Vide si le genre est inconnu.
    #[func]
    fn hunter_body(kind: i64, seed: i64, sprint_min: f64, sprint_max: f64) -> PackedByteArray {
        packed(hunter(kind, seed, sprint_min, sprint_max))
    }

    /// Le corps d'une espèce du site. `traits` : des entiers, dans les échelles d'`eco_sim` :
    /// `size` (quarts d'octave de masse, 0 à 40 ; +4 double la masse, de 0,6 à 614 kg), `speed`
    /// (0 à 63), `defence` (0 à 63), `tempo` (rythme du métabolisme, 0 à 31), `flesh` (part de chair
    /// dans la nourriture, 0 à 64), `light` (lumière du lieu de vie, 0 à 100). Au-delà de l'échelle
    /// (jusqu'à 255), la valeur est ramenée. Vide si une clé manque, n'est pas un `int` ou sort de
    /// 0 à 255.
    #[func]
    fn species_body(traits: VarDictionary, seed: i64) -> PackedByteArray {
        let whole = |key: &str| traits.get(key)?.try_to::<i64>().ok();
        packed(traits_of(whole).map(|t| species(&t, seed)))
    }

    /// La robe d'une espèce : `base` et `accent` (Color : le fond, puis le motif), `motif`
    /// (0 taches, 1 bandes, 2 réseau), `relief` (0 à 1), `down` (bool, duvet), et `pattern`, à
    /// passer tel quel à `CreatureBody.grow_skin` : `feed`, `kill`, `axis` (plus de 1 : le motif
    /// s'allonge en travers du corps), `steps`, `seed`.
    #[func]
    fn hide(seed: i64) -> VarDictionary {
        let hide = fauna::hide(seed as u64);
        let skin = Skin::of(&hide);
        let color = |[r, g, b]: [u8; 3]| Color::from_rgba8(r, g, b, 255);
        let pattern = vdict! {
            "feed" => skin.feed,
            "kill" => skin.kill,
            "axis" => skin.axis,
            "steps" => PATTERN_STEPS,
            "seed" => i64::from(hide.seed),
        };
        vdict! {
            "base" => color(hide.base),
            "accent" => color(hide.accent),
            "motif" => motif_code(hide.motif),
            "relief" => skin.relief,
            "down" => hide.down,
            "pattern" => &pattern,
        }
    }

    /// Une espèce des spécifications 018 et 023, corps et robe, aux clés de `species.json` (celles
    /// que lit `skin_presets.gd`, `species`) ; `recipe` porte les octets de la recette. `traits` :
    /// comme `species_body`. `climate` : `habitat` (0 à 11 dans l'ordre de `planet::Biome`, 12 au
    /// bord de l'eau), `fat`, `fur`, `limbs` (0 à 3). `level` est ramené entre -1 et +1. `player` :
    /// la recette du joueur, seule référence de taille et de menace.
    ///
    /// Un plan qui ne tient pas debout passe à la graine suivante : `seed` rend celle qui a réussi.
    /// Vide si une entrée est mauvaise ou si aucune graine ne tient. Compter de 1 à 100 ms. Ces
    /// corps changeront encore : une partie en garde la fiche (`creature_mesh::sheet`), pas la graine seule.
    #[func]
    fn species(
        seed: i64,
        traits: VarDictionary,
        climate: VarDictionary,
        level: i64,
        player: PackedByteArray,
    ) -> VarDictionary {
        let whole = |from: &VarDictionary, key: &str| from.get(key)?.try_to::<i64>().ok();
        let found = || {
            let traits = traits_of(|key| whole(&traits, key))?;
            let climate = climate_of(|key| whole(&climate, key))?;
            let player = Reference::of(&decode(player.as_slice()).ok()?);
            standing_species(
                seed as u64,
                &traits,
                climate,
                level.signum() as i32,
                &player,
            )
        };
        found().map_or_else(VarDictionary::new, |s| species_dictionary(&s))
    }

    /// Comme `species`, pour un bâti nommé (`spider`, `courser`… : `creature_mesh`, `fauna/breeds.rs`), même
    /// fermé au tirage : pour les bancs et les prises, jamais pour peupler une partie. Un arthropode est
    /// toujours au niveau -1. Pour refaire la même bête, rappeler avec `breed` et la graine rendue. Vide,
    /// avec un avertissement, si le nom est inconnu, si une entrée est mauvaise ou si aucune graine ne tient.
    #[func]
    fn species_of(
        breed: GString,
        seed: i64,
        traits: VarDictionary,
        climate: VarDictionary,
        level: i64,
        player: PackedByteArray,
    ) -> VarDictionary {
        let breed = breed.to_string();
        let whole = |from: &VarDictionary, key: &str| from.get(key)?.try_to::<i64>().ok();
        let found = || {
            let traits = traits_of(|key| whole(&traits, key))?;
            let climate = climate_of(|key| whole(&climate, key))?;
            let player = Reference::of(&decode(player.as_slice()).ok()?);
            let level = level.signum() as i32;
            standing_breed(&breed, seed as u64, &traits, climate, level, &player)
        };
        found().map_or_else(
            || {
                godot_warn!("FaunaSim.species_of: no body for breed \"{breed}\"");
                VarDictionary::new()
            },
            |s| species_dictionary(&s),
        )
    }

    /// La silhouette pleine d'une bête de profil, tirée de sa recette, sans construire sa peau : quelques
    /// millisecondes, à garder par l'appelant. En mètres, `x` vers l'avant (la tête), `y` vers le haut, 0 au
    /// sol, `x` = 0 sous le milieu de la masse. `points` : toutes les boucles bout à bout ; `rings` : le rang
    /// du premier point de chacune, puis le total ; `triangles` : le plein, jours retirés ; `box` : tout ce
    /// qui est dessiné ; `height` et `length` : le corps debout, sans aile ni voile. `veils` faux : les os
    /// d'une aile sans sa toile. Vide si la recette est illisible.
    #[func]
    fn outline(recipe: PackedByteArray, veils: bool) -> VarDictionary {
        let Ok(recipe) = decode(recipe.as_slice()) else {
            return VarDictionary::new();
        };
        let kind = if veils { Veils::Drawn } else { Veils::Bare };
        let shape = outline::outline(&recipe, kind);
        let mut points = PackedVector2Array::new();
        let mut rings = PackedInt32Array::new();
        let mut low = Vector2::new(f32::MAX, f32::MAX);
        let mut high = Vector2::new(f32::MIN, f32::MIN);
        for ring in &shape.rings {
            rings.push(points.len() as i32);
            for [x, y] in ring {
                let at = Vector2::new(*x, *y);
                low = low.coord_min(at);
                high = high.coord_max(at);
                points.push(at);
            }
        }
        if points.is_empty() {
            return VarDictionary::new();
        }
        rings.push(points.len() as i32);
        let triangles: PackedInt32Array = (shape.triangles.iter().flatten())
            .map(|i| *i as i32)
            .collect();
        vdict! {
            "points" => &points,
            "rings" => &rings,
            "triangles" => &triangles,
            "box" => Rect2::new(low, high - low),
            "height" => f64::from(shape.height),
            "length" => f64::from(shape.length),
        }
    }
}

fn climate_of(whole: impl Fn(&str) -> Option<i64>) -> Option<Climate> {
    let byte = |key: &str| u8::try_from(whole(key)?).ok();
    Some(Climate {
        habitat: Habitat::from_code(byte("habitat")?)?,
        fat: byte("fat")?,
        fur: byte("fur")?,
        limbs: byte("limbs")?,
    })
}

/// La première graine dont le plan tient, à partir de `seed`. Les graines d'une partie se suivent
/// d'une espèce à l'autre : on saute toute la faune, sinon deux espèces rendraient le même corps.
pub(crate) fn standing_species(
    seed: u64,
    traits: &SpeciesTraits,
    climate: Climate,
    level: i32,
    player: &Reference,
) -> Option<Species> {
    first_standing(seed, |seed| {
        species_from(seed, traits, climate, level, player)
    })
}

/// Comme [`standing_species`], pour un bâti nommé. `None` si le nom est inconnu.
fn standing_breed(
    breed: &str,
    seed: u64,
    traits: &SpeciesTraits,
    climate: Climate,
    level: i32,
    player: &Reference,
) -> Option<Species> {
    first_standing(seed, |seed| {
        species_of(breed, seed, Some(traits), climate, level, player)
    })
}

fn first_standing(seed: u64, make: impl Fn(u64) -> Option<Species>) -> Option<Species> {
    (0..u64::from(TRIES)).find_map(|turn| make(seed.wrapping_add(turn * MOST_SPECIES as u64)))
}

/// Une valeur du dictionnaire d'une espèce, lisible sans le moteur (tests).
enum Told {
    Whole(i64),
    Name(&'static str),
    Yes(bool),
    Color([u8; 3]),
    Bytes(Vec<u8>),
    Group(Vec<(&'static str, Told)>),
}

fn told(s: &Species) -> Vec<(&'static str, Told)> {
    let whole = |v: u32| Told::Whole(i64::from(v));
    let (h, g, robe) = (&s.hide, &s.grain, Robe::of(s));
    let [wide, high] = robe.eye.pupil_pm;
    let hide = vec![
        ("base", Told::Color(h.base)),
        ("accent", Told::Color(h.accent)),
        ("belly", Told::Color(s.belly)),
        ("motif", Told::Name(h.motif.name())),
        ("feed_ppm", whole(h.feed_ppm)),
        ("kill_ppm", whole(h.kill_ppm)),
        ("axis_pm", whole(h.axis_pm)),
        ("seed", whole(h.seed)),
        ("relief_pm", whole(h.relief_pm)),
        ("grain_pm", whole(g.grain_pm)),
        ("depth_pm", whole(g.depth_pm)),
        ("gloss_pm", whole(g.gloss_pm)),
        ("density_pm", whole(g.density_pm)),
        ("marks", whole(robe.marks.code())),
        ("back_pm", whole(robe.back_pm)),
        // Pas de touche vive : la gorge est de la teinte du fond, et `vivid` vaut 0.
        ("throat", Told::Color(robe.throat.unwrap_or(h.base))),
        // 1 : la gorge ; 2 : le bec et la face nue d'une bête à plumes.
        (
            "vivid",
            whole(robe.throat.map_or(0, |_| 1 + u32::from(h.down))),
        ),
        ("iris", Told::Color(robe.eye.iris)),
        ("iris_pm", whole(robe.eye.iris_pm)),
        ("pupil_wide_pm", whole(wide)),
        ("pupil_high_pm", whole(high)),
    ];
    vec![
        ("number", whole(s.number)),
        ("seed", Told::Whole(s.seed as i64)),
        ("level", Told::Whole(i64::from(s.level))),
        ("habitat", Told::Name(s.climate.habitat.name())),
        ("fat", whole(s.climate.fat.into())),
        ("fur", whole(s.climate.fur.into())),
        ("limbs", whole(s.climate.limbs.into())),
        ("legs", whole(s.legs)),
        ("veils", whole(s.veils)),
        ("stature", Told::Name(s.stature.name())),
        ("stands_tall", Told::Yes(stands_tall(s.breed))),
        ("cover", Told::Name(s.cover.name())),
        ("mass_g", Told::Whole(s.mass_g as i64)),
        ("recipe", Told::Bytes(encode(&s.recipe))),
        ("hide", Told::Group(hide)),
    ]
}

pub(crate) fn species_dictionary(s: &Species) -> VarDictionary {
    dictionary(told(s))
}

fn dictionary(fields: Vec<(&'static str, Told)>) -> VarDictionary {
    let mut out = VarDictionary::new();
    for (key, value) in fields {
        match value {
            Told::Whole(v) => out.set(key, v),
            Told::Name(v) => out.set(key, v),
            Told::Yes(v) => out.set(key, v),
            Told::Color(v) => out.set(key, &v.map(i64::from).into_iter().collect::<Array<i64>>()),
            Told::Bytes(v) => out.set(key, &PackedByteArray::from(v.as_slice())),
            Told::Group(v) => out.set(key, &dictionary(v)),
        }
    }
    out
}

/// Les entiers de la robe ramenés en parts.
struct Skin {
    feed: f64,
    kill: f64,
    axis: f64,
    relief: f64,
}

impl Skin {
    fn of(hide: &fauna::Hide) -> Self {
        let part = |v: u32, of: f64| f64::from(v) / of;
        Self {
            feed: part(hide.feed_ppm, 1e6),
            kill: part(hide.kill_ppm, 1e6),
            axis: part(hide.axis_pm, 1e3),
            relief: part(hide.relief_pm, 1e3),
        }
    }
}

fn motif_code(motif: Motif) -> i64 {
    match motif {
        Motif::Spots => 0,
        Motif::Bands => 1,
        Motif::Mesh => 2,
    }
}

/// m/s → mm/s ; ce qui est négatif ou n'est pas un nombre vaut 0.
fn mm_s(speed: f64) -> u64 {
    (speed * 1_000.0).round() as u64
}

fn hunter(kind: i64, seed: i64, sprint_min: f64, sprint_max: f64) -> Option<Vec<u8>> {
    let kind = HunterKind::from_code(u8::try_from(kind).ok()?)?;
    let (min, max) = (mm_s(sprint_min), mm_s(sprint_max));
    Some(encode(&fauna::hunter_body(kind, seed as u64, min, max)))
}

fn traits_of(whole: impl Fn(&str) -> Option<i64>) -> Option<SpeciesTraits> {
    let byte = |key: &str| u8::try_from(whole(key)?).ok();
    Some(SpeciesTraits {
        size: byte("size")?,
        speed: byte("speed")?,
        defence: byte("defence")?,
        tempo: byte("tempo")?,
        flesh: byte("flesh")?,
        light: byte("light")?,
    })
}

fn species(traits: &SpeciesTraits, seed: i64) -> Vec<u8> {
    encode(&fauna::species_body(traits, seed as u64))
}

fn packed(recipe: Option<Vec<u8>>) -> PackedByteArray {
    recipe.map_or_else(PackedByteArray::new, |r| {
        PackedByteArray::from(r.as_slice())
    })
}

#[cfg(test)]
mod tests {
    use super::*;
    use core_sim::planet::Biome;
    use creature_mesh::families;

    /// Au-dessus de 2^53 : un passage par un flottant perdrait les derniers bits.
    const LARGE: u64 = (1 << 53) + 1;

    #[test]
    fn large_seeds_give_the_rust_bytes_whole() {
        for seed in [7, LARGE, u64::MAX - 2] {
            let sent = seed as i64;
            let bytes = hunter(0, sent, 6.8, 8.64).unwrap();
            let direct = fauna::hunter_body(HunterKind::Runner, seed, 6_800, 8_640);
            assert_eq!(bytes, encode(&direct));
            assert_eq!(hunter(0, sent, 6.8, 8.64), Some(bytes.clone()));
            assert!(decode(&bytes).is_ok());

            let traits = traits_of(|_| Some(20)).unwrap();
            let body = species(&traits, sent);
            assert_eq!(body, encode(&fauna::species_body(&traits, seed)));
            assert!(decode(&body).is_ok());
        }
        assert_ne!(fauna::hide(LARGE), fauna::hide(LARGE - 1));
    }

    #[test]
    fn speeds_are_read_in_millimetres() {
        assert_eq!(mm_s(f64::from(7.35_f32)), 7_350);
        assert_eq!(mm_s(-1.0), 0);
        assert_eq!(mm_s(f64::NAN), 0);
    }

    #[test]
    fn unknown_kinds_and_bad_traits_are_refused() {
        for kind in [-1, 3, 256, i64::MAX] {
            assert_eq!(hunter(kind, 1, 6.0, 9.0), None);
        }
        assert_eq!(traits_of(|key| (key != "light").then_some(1)), None);
        assert_eq!(traits_of(|_| Some(256)), None);
        assert_eq!(traits_of(|_| Some(-1)), None);
    }

    /// Les règles nomment un milieu par le rang de `planet::Biome`, les corps par `Habitat`.
    #[test]
    fn habitats_follow_the_biomes_of_the_map() {
        let plain = |name: String| name.replace('_', "").to_lowercase();
        for (code, biome) in (0..).zip(Biome::ALL) {
            assert_eq!(biome as u8, code);
            let expected = match biome {
                Biome::Coast => "littoral".into(),
                biome => plain(format!("{biome:?}")),
            };
            let habitat = Habitat::from_code(code).unwrap();
            assert_eq!(plain(habitat.name().into()), expected);
        }
        assert_eq!(Habitat::from_code(12), Some(Habitat::Amphibious));
        assert_eq!(Habitat::from_code(13), None);
    }

    /// Fermé au tirage ou non, un bâti se demande par son nom ; un nom inconnu ne rend rien.
    #[test]
    fn a_named_breed_stands_and_an_unknown_one_does_not() {
        let player = Reference::of(&families::slab().unwrap());
        let traits = traits_of(|_| Some(20)).unwrap();
        let climate = climate_of(|_| Some(1)).unwrap();
        let ask = |breed: &str| standing_breed(breed, LARGE, &traits, climate, 1, &player);
        for breed in [
            "spider",
            "scorpion",
            "scarab",
            "ant",
            "mantis",
            "scolopendra",
            "trundler",
        ] {
            let s = ask(breed).unwrap();
            assert_eq!((s.breed, s.level), (breed, -1));
            assert!(s.mass_g <= 50_000, "{breed}: {} g", s.mass_g);
        }
        assert_eq!(
            ask("courser").map(|s| (s.breed, s.level)),
            Some(("courser", 1))
        );
        assert!(ask("unicorn").is_none());
        assert!(ask("").is_none());
    }

    /// Chaque milieu, chaque niveau : un corps, au besoin d'une graine suivante, et toutes les clés
    /// que l'affichage lit.
    #[test]
    fn every_climate_gives_a_whole_species() {
        let player = Reference::of(&families::slab().unwrap());
        let traits = traits_of(|_| Some(20)).unwrap();
        let mut walks = [false; 2];
        for code in 0..=12 {
            for level in -1..=1 {
                let climate = climate_of(|key| Some(if key == "habitat" { code } else { 1 }));
                let seed = LARGE + code as u64;
                let s = standing_species(seed, &traits, climate.unwrap(), level, &player).unwrap();
                assert_eq!((s.seed - seed) % MOST_SPECIES as u64, 0);
                let fields = told(&s);
                let keys: Vec<_> = fields.iter().map(|(key, _)| *key).collect();
                for key in [
                    "number", "seed", "level", "habitat", "fat", "fur", "limbs", "cover", "mass_g",
                ] {
                    assert!(keys.contains(&key), "{key}");
                }
                let Some((_, Told::Yes(tall))) = fields.iter().find(|f| f.0 == "stands_tall")
                else {
                    panic!("no walk");
                };
                assert_eq!(*tall, stands_tall(s.breed), "{}", s.breed);
                walks[usize::from(*tall)] = true;
                let Some((_, Told::Bytes(recipe))) = fields.iter().find(|f| f.0 == "recipe") else {
                    panic!("no recipe");
                };
                assert!(decode(recipe).is_ok());
                let Some((_, Told::Group(hide))) = fields.iter().find(|f| f.0 == "hide") else {
                    panic!("no hide");
                };
                let keys: Vec<_> = hide.iter().map(|(key, _)| *key).collect();
                assert_eq!(
                    keys,
                    [
                        "base",
                        "accent",
                        "belly",
                        "motif",
                        "feed_ppm",
                        "kill_ppm",
                        "axis_pm",
                        "seed",
                        "relief_pm",
                        "grain_pm",
                        "depth_pm",
                        "gloss_pm",
                        "density_pm",
                        "marks",
                        "back_pm",
                        "throat",
                        "vivid",
                        "iris",
                        "iris_pm",
                        "pupil_wide_pm",
                        "pupil_high_pm",
                    ]
                );
            }
        }
        assert_eq!(walks, [true; 2], "both walks are drawn");
    }
}
