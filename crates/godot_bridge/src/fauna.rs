//! La faune d'une partie (spec 012) pour Godot : `creature_mesh::fauna`, corps et robes tirés d'une
//! graine. Le pont ne fait que convertir ; aucune règle ici. Les graines vont sur 64 bits de bout en
//! bout : l'`int` de Godot en porte les bits tels quels (une graine peut donc s'afficher négative).
//! Les recettes sortent encodées, à donner à `CreatureBody.load`.

use creature_core::encode;
use creature_mesh::fauna::{self, HunterKind, Motif, SpeciesTraits};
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
    /// `sprint_min` et `sprint_max`, en m/s : `x` et `y` de `ShoreSim.speed_bounds`. Des bornes hors
    /// de portée (moins de 6 m/s, plus de 16) donnent le chasseur fixe du genre, réglé au plus près.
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
    use creature_core::decode;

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
}
