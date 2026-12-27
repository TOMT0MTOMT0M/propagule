//! La fiche d'une espèce (spec 035, section 4) : les octets qui gardent une bête telle qu'on l'a
//! rencontrée. Personne d'autre n'écrit ces octets ; la partie, le pays et le bestiaire les copient.
//!
//! ```text
//! version u16 | SPECIES_VERSION u16
//! numéro u32 | graine du corps u64 | graine demandée u64 | niveau i8
//! milieu, graisse, fourrure, extrémités : 4 x u8
//! taille, vitesse, défense, rythme, chair, lumière : 6 x u8
//! joueur de référence : masse u64 | danger u64 | sprint, hauteur, carrure, gueule : 4 x u32 | vole u8
//! matière u8
//! robe : fond, motif 2 x 3 x u8 | dessin u8 | feed, kill 2 x u32 | axe u16 | graine u32
//!        | relief u16 | duvet u8
//! ventre 3 x u8 | grain : taille, profondeur, brillance, densité 4 x u16
//! stature, bâti, trait franc, tronc, avant, port, queue, voiles : 8 x u8
//! masse u64
//! faits : nombre u8 | 4 x (code u8, valeur i32, signe i8)
//! recette : longueur u16, octets
//! queue, jusqu'à la fin : (numéro u16, longueur u16, valeur) autant de fois qu'il faut
//! ```
//! Petit-boutiste. Ni somme ni longueur totale : le bloc qui porte la fiche les a.
//!
//! Un champ nouveau s'ajoute dans la queue, sans changer de version : numéro inconnu, champ ignoré et
//! réécrit tel quel. Un code ou un numéro ne se réutilise jamais. Un code inconnu se lit comme une
//! valeur sûre et se réécrit comme elle : **on garde les octets reçus, on ne réécrit pas une fiche
//! lue**.
//!
//! Pattes, dimensions et danger se recalculent de la recette. La fiche fige l'animal, pas son dessin.

mod book;

pub use book::{Book, Found, BOOK_VERSION};

use crate::fauna::{
    Front, Hide, Motif, Posture, Presence, Quirk, Silhouette, SpeciesTraits, Stature, Tail, Trunk,
};
use crate::species::{
    menace, Climate, Cover, Fact, Grain, Habitat, Reference, Species, SPECIES_VERSION,
};
use creature_core::{decode, encode, Capabilities, DecodeError};

/// À n'augmenter que si le sens ou la place d'un champ change ; l'ancienne se relit toujours.
pub const SHEET_VERSION: u16 = 1;
/// Octets d'une [`Reference`] seule.
pub const REFERENCE_BYTES: usize = 33;
/// Faits qu'une fiche peut porter.
const FACTS: usize = 4;
/// Au-delà de tout corps que [`creature_core::Recipe`] accepte : une valeur folle ne déborde pas dans
/// les calculs de `species`.
const MOST_G: u64 = 10_000_000_000;
const MOST_CM2: u64 = 4_000_000;
const MOST_MM: u64 = 1_000_000;
/// Réaction-diffusion : au-delà, le motif n'existe plus.
const MOST_PPM: u32 = 200_000;

/// Une variante, un code. Le compilateur refuse une variante sans code.
trait Coded: Copy {
    fn code(self) -> u8;
    /// Un code inconnu rend la valeur sûre.
    fn from_code(code: u8) -> Self;
}

macro_rules! codes {
    ($kind:ident, else $safe:ident: $($code:literal $variant:ident),+ $(,)?) => {
        impl Coded for $kind {
            fn code(self) -> u8 {
                match self {
                    $(Self::$variant => $code,)+
                }
            }

            fn from_code(code: u8) -> Self {
                match code {
                    $($code => Self::$variant,)+
                    _ => Self::$safe,
                }
            }
        }
    };
}

codes!(Cover, else Leather: 0 Leather, 1 Scales, 2 Down, 3 Slick, 4 Plates, 5 Warts);
codes!(Motif, else Spots: 0 Spots, 1 Bands, 2 Mesh);
codes!(Quirk, else Plain: 0 Plain, 1 Sail, 2 Ballast, 3 Rings);
codes!(Tail, else None: 0 None, 1 Short, 2 Long, 3 Blade);
codes!(Trunk, else Barrel:
    0 Drop, 1 Slab, 2 Beads, 3 Column, 4 Arch, 5 Yoke, 6 Barrel, 7 Keel);
codes!(Posture, else Pillar: 0 Zigzag, 1 Pillar, 2 Stilt, 3 Arched, 4 Low, 5 Bowed);
codes!(Front, else Broad:
    0 Dome, 1 Stalks, 2 Siphon, 3 Shield, 4 Bare, 5 Turret, 6 Star, 7 Wedge, 8 Snout, 9 Short,
    10 Gnaw, 11 Broad, 12 Taper);
codes!(Stature, else Massive:
    0 Runner, 1 Tall, 2 Massive, 3 Biped, 4 Wader, 5 Withers, 6 Rump, 7 Hump, 8 Long, 9 Digger,
    10 Hopper, 11 Armoured, 12 Crown, 13 Sprawled, 14 Hexapod, 15 Myriapod, 16 Squat, 17 Winged);

/// Bâtis de [`crate::fauna`], par leur nom. 0 : inconnu, le nom vide. Un essai échoue s'il en manque.
const BREEDS: [(u8, &str); 45] = [
    (1, "courser"),
    (2, "hound"),
    (3, "stalker"),
    (4, "camelid"),
    (5, "browser"),
    (6, "sloper"),
    (7, "bulwark"),
    (8, "wallower"),
    (9, "rooter"),
    (10, "strider"),
    (11, "ratite"),
    (12, "loper"),
    (13, "wader"),
    (14, "stilt"),
    (15, "prowler"),
    (16, "grazer"),
    (17, "springer"),
    (18, "duiker"),
    (19, "hulk"),
    (20, "bruin"),
    (21, "otter"),
    (22, "weasel"),
    (23, "badger"),
    (24, "burrower"),
    (25, "delver"),
    (26, "bounder"),
    (27, "jerboa"),
    (28, "tatou"),
    (29, "spider"),
    (30, "scorpion"),
    (31, "scarab"),
    (32, "ant"),
    (33, "mantis"),
    (34, "scolopendra"),
    (35, "trundler"),
    (36, "hellbender"),
    (37, "tortoise"),
    (38, "monitor"),
    (39, "newt"),
    (40, "glider"),
    (41, "soarer"),
    (42, "pelican"),
    (43, "lurker"),
    (44, "gulper"),
    (45, "creeper"),
];
/// Clés de [`Fact`]. 0 : inconnue, le fait ne se dit pas. Un essai échoue s'il en manque.
const FACT_KEYS: [(u8, &str); 9] = [
    (1, "mass"),
    (2, "claws"),
    (3, "spikes"),
    (4, "armour"),
    (5, "feelers"),
    (6, "sprint"),
    (7, "height"),
    (8, "jaw"),
    (9, "flight"),
];

fn code_of(table: &[(u8, &str)], name: &str) -> u8 {
    let found = table.iter().find(|(_, own)| *own == name);
    found.map_or(0, |(code, _)| *code)
}

fn name_of(table: &[(u8, &'static str)], code: u8) -> Option<&'static str> {
    let found = table.iter().find(|(own, _)| *own == code);
    found.map(|(_, name)| *name)
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum SheetError {
    /// Écrite par un jeu plus récent : la garder intacte.
    Newer(u16),
    /// Tronquée, trop longue, ou pas une fiche.
    Damaged,
}

/// Ce que le tirage d'une partie demande pour un numéro (règle 25). La graine ne vient que de la partie
/// et du numéro : sur une autre planète, seuls le climat, l'écart et les traits disent que ce n'est plus la
/// même espèce.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Draw {
    /// La graine demandée, avant tout saut de graine.
    pub seed: u64,
    pub climate: Climate,
    /// L'écart des règles, de -2 à 2 : une fiche n'en garde qu'un cran, comme le tirage.
    pub level: i32,
    pub traits: SpeciesTraits,
}

/// Une espèce et le tirage qui l'a demandée. La recette reste en octets : si le code ne l'accepte
/// plus, tout le reste se lit encore.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Sheet {
    /// [`SPECIES_VERSION`] du jour où elle est née.
    pub species_version: u16,
    pub number: u32,
    /// La graine du corps : l'allure, la voix et les irrégularités de la bête en dépendent.
    pub seed: u64,
    /// La graine que le tirage demandait. `seed` en diffère quand le premier plan ne tenait pas debout.
    pub asked: u64,
    pub level: i32,
    pub climate: Climate,
    pub traits: SpeciesTraits,
    /// Le joueur face à qui les faits sont dits.
    pub player: Reference,
    pub cover: Cover,
    pub hide: Hide,
    pub belly: [u8; 3],
    pub grain: Grain,
    pub stature: Stature,
    pub breed: &'static str,
    pub quirk: Quirk,
    pub trunk: Trunk,
    pub front: Front,
    pub posture: Posture,
    pub tail: Tail,
    pub veils: u32,
    pub mass_g: u64,
    pub facts: Vec<Fact>,
    pub recipe: Vec<u8>,
    /// Champs de la queue que ce code ne connaît pas : numéro, valeur.
    pub unknown: Vec<(u16, Vec<u8>)>,
}

impl Sheet {
    /// `asked` : la graine passée au tirage, avant tout saut de graine. `player` : la référence figée
    /// de la partie.
    pub fn of(species: &Species, asked: u64, player: &Reference) -> Self {
        // Sans `..` : un champ ajouté à l'espèce ne passe pas inaperçu.
        let Species {
            number,
            seed,
            // Une mesure du tirage de planches, toujours 0 en jeu.
            tries: _,
            level,
            climate,
            traits,
            recipe,
            mass_g,
            // Se recalculent de la recette.
            size: _,
            presence: _,
            legs: _,
            menace: _,
            stature,
            breed,
            quirk,
            trunk,
            front,
            posture,
            tail,
            veils,
            cover,
            hide,
            grain,
            belly,
            facts,
        } = species;
        Self {
            species_version: SPECIES_VERSION as u16,
            number: *number,
            seed: *seed,
            asked,
            level: *level,
            climate: *climate,
            traits: *traits,
            player: bounded(player),
            cover: *cover,
            hide: *hide,
            belly: *belly,
            grain: *grain,
            stature: *stature,
            breed,
            quirk: *quirk,
            trunk: *trunk,
            front: *front,
            posture: *posture,
            tail: *tail,
            veils: *veils,
            mass_g: *mass_g,
            facts: facts.clone(),
            recipe: encode(recipe),
            unknown: Vec::new(),
        }
    }

    /// L'espèce entière, sans aucun tirage. Une erreur : son corps ne se dessine plus, les octets de
    /// `recipe` restent à garder.
    pub fn species(&self) -> Result<Species, DecodeError> {
        let recipe = decode(&self.recipe)?;
        Ok(Species {
            number: self.number,
            seed: self.seed,
            tries: 0,
            level: self.level,
            climate: self.climate,
            traits: self.traits,
            mass_g: self.mass_g,
            size: Silhouette::of(&recipe),
            presence: Presence::of(&recipe),
            legs: Capabilities::of(&recipe).ground.legs,
            menace: menace(&recipe),
            stature: self.stature,
            breed: self.breed,
            quirk: self.quirk,
            trunk: self.trunk,
            front: self.front,
            posture: self.posture,
            tail: self.tail,
            veils: self.veils,
            cover: self.cover,
            hide: self.hide,
            grain: self.grain,
            belly: self.belly,
            facts: self.facts.clone(),
            recipe,
        })
    }

    /// Cette fiche est-elle celle que le tirage demande (règle 25) ? `player` : la référence **figée** de
    /// la partie, jamais [`Reference::of`] recalculée.
    pub fn answers(&self, draw: &Draw, player: &Reference) -> bool {
        // Sans `..` : une demande de plus se compare ici.
        let Draw {
            seed,
            climate,
            level,
            traits,
        } = *draw;
        self.asked == seed
            && self.climate == climate
            && self.level == level.clamp(-1, 1)
            && self.traits == traits
            && self.player == bounded(player)
    }

    pub fn write(&self) -> Vec<u8> {
        let mut out = Vec::with_capacity(160 + self.recipe.len());
        out.extend(SHEET_VERSION.to_le_bytes());
        out.extend(self.species_version.to_le_bytes());
        out.extend(self.number.to_le_bytes());
        out.extend(self.seed.to_le_bytes());
        out.extend(self.asked.to_le_bytes());
        out.push(self.level.clamp(-1, 1) as i8 as u8);
        let Climate {
            habitat,
            fat,
            fur,
            limbs,
        } = self.climate;
        out.extend([habitat.code(), fat, fur, limbs]);
        let SpeciesTraits {
            size,
            speed,
            defence,
            tempo,
            flesh,
            light,
        } = self.traits;
        out.extend([size, speed, defence, tempo, flesh, light]);
        out.extend(write_reference(&self.player));
        out.push(self.cover.code());
        let Hide {
            base,
            accent,
            motif,
            feed_ppm,
            kill_ppm,
            axis_pm,
            seed,
            relief_pm,
            down,
        } = self.hide;
        out.extend(base);
        out.extend(accent);
        out.push(motif.code());
        out.extend(feed_ppm.to_le_bytes());
        out.extend(kill_ppm.to_le_bytes());
        out.extend(short(axis_pm).to_le_bytes());
        out.extend(seed.to_le_bytes());
        out.extend(short(relief_pm).to_le_bytes());
        out.push(down.into());
        out.extend(self.belly);
        let Grain {
            grain_pm,
            depth_pm,
            gloss_pm,
            density_pm,
        } = self.grain;
        for part in [grain_pm, depth_pm, gloss_pm, density_pm] {
            out.extend(short(part).to_le_bytes());
        }
        out.extend([
            self.stature.code(),
            code_of(&BREEDS, self.breed),
            self.quirk.code(),
            self.trunk.code(),
            self.front.code(),
            self.posture.code(),
            self.tail.code(),
            self.veils.min(u8::MAX.into()) as u8,
        ]);
        out.extend(self.mass_g.to_le_bytes());
        out.push(self.facts.len().min(FACTS) as u8);
        for k in 0..FACTS {
            let (code, value, sign) = self.facts.get(k).map_or((0, 0, 0), |fact| {
                let value = fact.value.clamp(i32::MIN.into(), i32::MAX.into()) as i32;
                (code_of(&FACT_KEYS, fact.key), value, fact.sign.signum())
            });
            out.push(code);
            out.extend(value.to_le_bytes());
            out.push(sign as i8 as u8);
        }
        push_sized(&mut out, &self.recipe);
        for (number, value) in &self.unknown {
            out.extend(number.to_le_bytes());
            push_sized(&mut out, value);
        }
        out
    }

    /// Lit une entrée non fiable : ne panique jamais, et chaque longueur est tenue par les octets
    /// présents. Une valeur hors bornes est ramenée. `bytes` : une seule fiche, sans rien après.
    pub fn read(bytes: &[u8]) -> Result<Self, SheetError> {
        let mut from = Reader(bytes);
        let version = from.short().ok_or(SheetError::Damaged)?;
        match version {
            0 => Err(SheetError::Damaged),
            SHEET_VERSION => Self::first(from).ok_or(SheetError::Damaged),
            newer => Err(SheetError::Newer(newer)),
        }
    }

    /// La version 1, après son numéro. L'ordre des champs est celui de [`Self::write`].
    fn first(mut from: Reader) -> Option<Self> {
        let share = |pm: u16| u32::from(pm.min(1_000));
        Some(Self {
            species_version: from.short()?,
            number: from.whole()?,
            seed: from.long()?,
            asked: from.long()?,
            level: i32::from(from.byte()? as i8).clamp(-1, 1),
            climate: Climate {
                habitat: Habitat::from_code(from.byte()?).unwrap_or(Habitat::Grassland),
                fat: from.byte()?,
                fur: from.byte()?,
                limbs: from.byte()?,
            },
            traits: SpeciesTraits {
                size: from.byte()?,
                speed: from.byte()?,
                defence: from.byte()?,
                tempo: from.byte()?,
                flesh: from.byte()?,
                light: from.byte()?,
            },
            player: from.reference()?,
            cover: Cover::from_code(from.byte()?),
            hide: Hide {
                base: from.take()?,
                accent: from.take()?,
                motif: Motif::from_code(from.byte()?),
                feed_ppm: from.whole()?.min(MOST_PPM),
                kill_ppm: from.whole()?.min(MOST_PPM),
                axis_pm: u32::from(from.short()?).clamp(1_000, 10_000),
                // Un entier signé de Godot.
                seed: from.whole()?.min(i32::MAX as u32),
                relief_pm: share(from.short()?),
                down: from.byte()? != 0,
            },
            belly: from.take()?,
            grain: Grain {
                grain_pm: share(from.short()?),
                depth_pm: share(from.short()?),
                gloss_pm: share(from.short()?),
                density_pm: share(from.short()?),
            },
            stature: Stature::from_code(from.byte()?),
            breed: name_of(&BREEDS, from.byte()?).unwrap_or(""),
            quirk: Quirk::from_code(from.byte()?),
            trunk: Trunk::from_code(from.byte()?),
            front: Front::from_code(from.byte()?),
            posture: Posture::from_code(from.byte()?),
            tail: Tail::from_code(from.byte()?),
            veils: from.byte()?.into(),
            mass_g: from.long()?.clamp(1, MOST_G),
            facts: from.facts()?,
            recipe: from.sized()?.to_vec(),
            unknown: from.queue()?,
        })
    }
}

/// Au-delà de 65 535, ramené.
fn short(value: u32) -> u16 {
    value.min(u16::MAX.into()) as u16
}

/// Une longueur sur deux octets, puis les octets. Une recette en tient 2 488 au plus.
fn push_sized(out: &mut Vec<u8>, value: &[u8]) {
    let value = &value[..value.len().min(u16::MAX.into())];
    out.extend((value.len() as u16).to_le_bytes());
    out.extend(value);
}

/// Écrire puis relire une référence ramenée ne la change plus.
fn bounded(player: &Reference) -> Reference {
    let Reference {
        mass_g,
        menace,
        sprint_mm_s,
        height_mm,
        bulk_cm2,
        mouth_mm,
        flies,
    } = *player;
    Reference {
        mass_g: mass_g.clamp(1, MOST_G),
        menace: menace.min(MOST_G),
        sprint_mm_s: sprint_mm_s.min(MOST_MM),
        height_mm: height_mm.clamp(1, MOST_MM),
        bulk_cm2: bulk_cm2.clamp(1, MOST_CM2),
        mouth_mm: mouth_mm.min(MOST_MM),
        flies,
    }
}

/// Le joueur de référence seul. La partie l'écrit une fois, au début de la vie, et le relit toujours :
/// recalculé de la recette, il bougerait avec la première statistique retouchée.
pub fn write_reference(player: &Reference) -> [u8; REFERENCE_BYTES] {
    let p = bounded(player);
    let mut out = [0; REFERENCE_BYTES];
    out[..8].copy_from_slice(&p.mass_g.to_le_bytes());
    out[8..16].copy_from_slice(&p.menace.to_le_bytes());
    let sizes = [p.sprint_mm_s, p.height_mm, p.bulk_cm2, p.mouth_mm];
    for (at, size) in out[16..32].as_chunks_mut::<4>().0.iter_mut().zip(sizes) {
        *at = (size as u32).to_le_bytes();
    }
    out[32] = p.flies.into();
    out
}

/// `None` si ce ne sont pas [`REFERENCE_BYTES`] octets. Une valeur hors bornes est ramenée.
pub fn read_reference(bytes: &[u8]) -> Option<Reference> {
    let mut from = Reader(bytes);
    from.reference().filter(|_| from.0.is_empty())
}

/// Ce qui reste à lire. `None` : les octets manquent.
struct Reader<'a>(&'a [u8]);

impl<'a> Reader<'a> {
    fn take<const N: usize>(&mut self) -> Option<[u8; N]> {
        let (head, rest) = self.0.split_first_chunk()?;
        self.0 = rest;
        Some(*head)
    }

    fn byte(&mut self) -> Option<u8> {
        self.take().map(|[byte]| byte)
    }

    fn short(&mut self) -> Option<u16> {
        self.take().map(u16::from_le_bytes)
    }

    fn whole(&mut self) -> Option<u32> {
        self.take().map(u32::from_le_bytes)
    }

    fn long(&mut self) -> Option<u64> {
        self.take().map(u64::from_le_bytes)
    }

    fn sized(&mut self) -> Option<&'a [u8]> {
        let len = self.short()?.into();
        let (head, rest) = self.0.split_at_checked(len)?;
        self.0 = rest;
        Some(head)
    }

    fn reference(&mut self) -> Option<Reference> {
        Some(bounded(&Reference {
            mass_g: self.long()?,
            menace: self.long()?,
            sprint_mm_s: self.whole()?.into(),
            height_mm: self.whole()?.into(),
            bulk_cm2: self.whole()?.into(),
            mouth_mm: self.whole()?.into(),
            flies: self.byte()? != 0,
        }))
    }

    fn facts(&mut self) -> Option<Vec<Fact>> {
        let count = usize::from(self.byte()?);
        let mut facts = Vec::new();
        for k in 0..FACTS {
            let key = name_of(&FACT_KEYS, self.byte()?);
            let value = self.take().map(i32::from_le_bytes)?.into();
            let sign = i32::from(self.byte()? as i8).signum();
            let told = key.filter(|_| k < count);
            facts.extend(told.map(|key| Fact { key, value, sign }));
        }
        Some(facts)
    }

    fn queue(&mut self) -> Option<Vec<(u16, Vec<u8>)>> {
        let mut fields = Vec::new();
        while !self.0.is_empty() {
            fields.push((self.short()?, self.sized()?.to_vec()));
        }
        Some(fields)
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::collections::BTreeSet;

    /// Les noms sans code.
    fn missing<'a>(table: &[(u8, &str)], names: &BTreeSet<&'a str>) -> Vec<&'a str> {
        let all = names.iter().copied();
        all.filter(|name| code_of(table, name) == 0).collect()
    }

    fn has_no_twin(table: &[(u8, &str)]) -> bool {
        let codes: BTreeSet<u8> = table.iter().map(|(code, _)| *code).collect();
        let names: BTreeSet<&str> = table.iter().map(|(_, name)| *name).collect();
        codes.len() == table.len() && names.len() == table.len() && !codes.contains(&0)
    }

    /// Les bâtis n'ont que leur nom : on les lit dans leur fichier. Un bâti neuf prend le premier code
    /// libre au bout de [`BREEDS`] ; un bâti retiré y garde le sien.
    #[test]
    fn every_breed_has_a_code() {
        let source = include_str!("fauna/breeds.rs");
        let names: BTreeSet<&str> = (source.lines())
            .filter_map(|line| line.trim().strip_prefix("name: \"")?.strip_suffix("\","))
            .collect();
        assert!(names.len() >= 45, "read {} breeds only", names.len());
        assert_eq!(missing(&BREEDS, &names), [""; 0], "breeds without a code");
        assert!(has_no_twin(&BREEDS));
    }

    #[test]
    fn every_fact_has_a_code() {
        let source = include_str!("species.rs");
        let from = source.find("\nfn facts(").unwrap();
        let body = &source[from..];
        let body = &body[..body.find("found.sort_by_key").unwrap()];
        let names: BTreeSet<&str> = body.split('"').skip(1).step_by(2).collect();
        assert!(names.len() >= 9, "read {names:?} only");
        assert_eq!(missing(&FACT_KEYS, &names), [""; 0], "facts without a code");
        assert!(has_no_twin(&FACT_KEYS));
    }

    /// Un code sort et revient ; tout autre rend la valeur sûre.
    #[test]
    fn a_code_comes_back() {
        fn known<T: Coded>() -> usize {
            (0..=255).filter(|c| T::from_code(*c).code() == *c).count()
        }
        assert!(known::<Cover>() >= 6 && known::<Motif>() >= 3 && known::<Quirk>() >= 4);
        assert!(known::<Tail>() >= 4 && known::<Trunk>() >= 8 && known::<Posture>() >= 6);
        assert!(known::<Front>() >= 13 && known::<Stature>() >= 18);
        assert_eq!(Cover::from_code(200), Cover::Leather);
        assert_eq!(Motif::from_code(200), Motif::Spots);
    }
}
