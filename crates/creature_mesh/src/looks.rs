//! La case d'une robe : ce qu'on en lit à cinquante mètres (spec 045, règle 24).
//!
//! Douze cases, quatre motifs de loin par trois clartés. Deux cases différentes ne se confondent pas : le
//! motif diffère, ou la clarté d'au moins [`LEAST_PELT_LIGHT`](crate::species::LEAST_PELT_LIGHT). Dans un
//! même pays, [`deal`] n'en donne jamais deux fois la même ; le jeu l'appelle avant de bâtir un seul corps,
//! donc sans dépendre de l'ordre où l'on rencontre les bêtes.
//!
//! La niche et le pays pèsent sur le tirage, ils ne le ferment pas. Réel :
//! `docs/references/robes-et-raccords.md`, « La robe et la niche ».

use crate::fauna::SpeciesTraits;
use crate::habitat::Habitat;
use creature_core::SplitMix64;

/// Le motif, tel qu'il se lit de loin.
#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord, Hash)]
pub enum Far {
    /// Uni, avec sa contre-ombre et parfois un signe franc : masque, queue annelée, croupion clair.
    Plain = 0,
    /// Rayures, traits, ceinture, bande de flanc.
    Banded = 1,
    /// Taches, mouchetures, rosaces, plaques.
    Dotted = 2,
    /// Un manteau : le dos d'une autre clarté que le flanc.
    Mantled = 3,
}

/// La clarté du fond.
#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord, Hash)]
pub enum Tier {
    Dark = 0,
    Mid = 1,
    Light = 2,
}

impl Tier {
    /// Clartés permises, sur 255. Vingt-deux points d'écart de l'une à l'autre.
    pub fn bounds(self) -> (i32, i32) {
        match self {
            Self::Dark => (30, 64),
            Self::Mid => (86, 108),
            Self::Light => (130, 192),
        }
    }
}

/// Une case, de 0 à [`Look::COUNT`] exclu.
#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord, Hash)]
pub struct Look(u8);

impl Look {
    pub const COUNT: u32 = 12;

    pub fn new(far: Far, tier: Tier) -> Self {
        Self(far as u8 * 3 + tier as u8)
    }

    /// La case d'un nombre quelconque : la graine d'une robe porte la sienne.
    pub fn from_code(code: u32) -> Self {
        Self((code % Self::COUNT) as u8)
    }

    pub fn code(self) -> u32 {
        self.0.into()
    }

    pub fn far(self) -> Far {
        [Far::Plain, Far::Banded, Far::Dotted, Far::Mantled][usize::from(self.0 / 3)]
    }

    pub fn tier(self) -> Tier {
        [Tier::Dark, Tier::Mid, Tier::Light][usize::from(self.0 % 3)]
    }
}

/// Les milieux de toutes les provinces où vit une espèce : la robe doit aller à chacun.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Lands(u16);

impl Lands {
    pub fn of(habitat: Habitat) -> Self {
        Self(1 << habitat.code())
    }

    #[must_use]
    pub fn with(self, habitat: Habitat) -> Self {
        Self(self.0 | Self::of(habitat).0)
    }

    /// Dans l'ordre des codes : jamais dans celui des provinces.
    pub fn iter(self) -> impl Iterator<Item = Habitat> {
        let known = Habitat::LAND.into_iter().chain([Habitat::Amphibious]);
        known.filter(move |habitat| self.0 >> habitat.code() & 1 == 1)
    }

    /// Glace et toundra seules : une province verte suffit à refuser le blanc.
    pub fn is_cold(self) -> bool {
        self.iter().all(is_cold)
    }
}

/// Ce qu'on sait d'une espèce avant son corps, et qui pèse sur sa robe.
#[derive(Clone, Copy, Debug)]
pub struct Life {
    pub seed: u64,
    pub traits: SpeciesTraits,
    /// Le milieu de son berceau, dont le couvert pèse sur le motif.
    pub habitat: Habitat,
    pub lands: Lands,
    /// Elle vit de charogne : les traits ne le disent pas, seul le régime de `core_sim` le sait.
    pub scavenges: bool,
}

/// Bornes des régimes de `core_sim` : brouteur et petite proie en dessous, puis omnivore, puis chasseur.
const MIXED: u8 = 17;
const FLESH: u8 = 40;
/// Chasseur plus lent : il se met à l'affût.
const CHASES: u8 = 32;
/// Une très grosse bête est plus souvent unie.
const HUGE_G: u64 = 250_000;

/// Un couvert où les robes rompues sont courantes.
pub(crate) fn is_wooded(habitat: Habitat) -> bool {
    matches!(
        habitat,
        Habitat::Taiga | Habitat::TemperateForest | Habitat::Rainforest | Habitat::Marsh
    )
}

/// Neige une partie de l'année : seuls milieux où une robe est blanche ou crème.
pub(crate) fn is_cold(habitat: Habitat) -> bool {
    matches!(habitat, Habitat::Ice | Habitat::Tundra)
}

/// Poids des quatre motifs de loin, dans l'ordre de [`Far`]. À régler.
fn motifs(life: &Life) -> [u32; 4] {
    let (wooded, cold) = (is_wooded(life.habitat), life.lands.is_cold());
    let SpeciesTraits { flesh, speed, .. } = life.traits;
    let mut found = match flesh {
        // Ratel, mouffette, hyène rayée, chacal à chabraque.
        _ if life.scavenges => [22, 18, 16, 44],
        // Petit cerf à mouchetures, koudou, guib ; gazelle à bande de flanc, zèbre, girafe.
        0..MIXED if wooded => [22, 33, 35, 10],
        0..MIXED => [24, 44, 16, 16],
        // Blaireau, raton, coati, tamandua.
        MIXED..FLESH => [26, 24, 20, 30],
        // Léopard, ocelot, tigre ; puis lycaon, chacal, loup à chabraque.
        _ if wooded || speed < CHASES => [20, 30, 42, 8],
        _ => [26, 20, 30, 24],
    };
    if cold {
        // Bœuf musqué, renne, renard bleu d'été : manteau plutôt que taches.
        found = [found[0], found[1] / 2, found[2] / 2, found[3] + 18];
    }
    if life.traits.mass_g() > HUGE_G {
        found[0] += 15;
    }
    found
}

/// Poids des trois clartés : claire sur la neige et le sable, sombre sous la forêt humide et sur la lave.
fn tiers(habitat: Habitat) -> [u32; 3] {
    match habitat {
        Habitat::Ice => [8, 30, 62],
        Habitat::Tundra => [15, 45, 40],
        Habitat::Taiga => [45, 45, 10],
        Habitat::TemperateForest => [42, 50, 8],
        Habitat::Rainforest => [62, 36, 2],
        Habitat::Grassland => [20, 48, 32],
        Habitat::Maquis => [25, 52, 23],
        Habitat::Savanna => [15, 50, 35],
        Habitat::Desert => [4, 36, 60],
        Habitat::Marsh => [54, 41, 5],
        Habitat::Littoral => [30, 40, 30],
        Habitat::Volcanic => [65, 32, 3],
        Habitat::Amphibious => [58, 37, 5],
    }
}

/// La somme sur tous ses milieux : une bête de prairie et de glace n'est ni toujours claire, ni jamais.
fn tiers_of(lands: Lands) -> [u32; 3] {
    lands
        .iter()
        .map(tiers)
        .fold([0; 3], |sum, own| std::array::from_fn(|k| sum[k] + own[k]))
}

/// Une case tirée au sort parmi celles que `open` laisse ; `None` s'il n'en reste aucune.
fn pick(life: &Life, open: impl Fn(Look) -> bool) -> Option<Look> {
    let (motifs, tiers) = (motifs(life), tiers_of(life.lands));
    let weights: Vec<u32> = (0..Look::COUNT)
        .map(|code| {
            let (at, look) = (code as usize, Look::from_code(code));
            if open(look) {
                motifs[at / 3] * tiers[at % 3]
            } else {
                0
            }
        })
        .collect();
    let whole: u32 = weights.iter().sum();
    if whole == 0 {
        return None;
    }
    let mut left = SplitMix64::new(life.seed ^ 0x4C4F_4F4B).range(1, whole as i32) as u32;
    for (code, weight) in (0..).zip(weights) {
        if left <= weight {
            return Some(Look::from_code(code));
        }
        left -= weight;
    }
    None
}

impl Look {
    /// La case d'une espèce seule : sa graine, sa niche et son milieu.
    pub fn of(life: &Life) -> Self {
        pick(life, |_| true).unwrap_or(Self(1))
    }
}

/// La case de la ceinture claire du tapir de Malaisie.
pub(crate) const BELTED: Look = Look(Far::Banded as u8 * 3 + Tier::Dark as u8);

/// Une ceinture claire au milieu du corps se remarque trop pour revenir : seule une grosse bête qui broute sous
/// la forêt humide peut la porter.
pub(crate) fn may_be_belted(traits: &SpeciesTraits, habitat: Habitat) -> bool {
    habitat == Habitat::Rainforest && traits.flesh < MIXED && traits.mass_g() >= 90_000
}

/// Les cases d'un monde.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Dealt {
    pub looks: Vec<Look>,
    /// Paires qui se croisent sous la même case, faute de place.
    pub doubles: u32,
}

/// Une case par espèce, dans l'ordre : deux qui se croisent (`meet`) n'ont jamais la même, tant qu'une
/// espèce n'en croise pas douze autres. Au-delà, elle prend la case la moins portée autour d'elle, et la paire
/// est comptée. `lives` toujours dans le même ordre : même monde, mêmes robes.
pub fn deal(lives: &[Life], meet: impl Fn(usize, usize) -> bool) -> Dealt {
    let (mut looks, mut doubles) = (Vec::<Look>::with_capacity(lives.len()), 0);
    for (at, life) in lives.iter().enumerate() {
        let mut worn = [0_u32; Look::COUNT as usize];
        for k in (0..at).filter(|k| meet(*k, at)) {
            worn[usize::from(looks[k].0)] += 1;
        }
        // Une seule ceinture par monde, même quand tout est pris.
        let may = |k: usize| may_be_belted(&lives[k].traits, lives[k].habitat);
        let taken = may(at) && (0..at).any(|k| looks[k] == BELTED && may(k));
        let mut open: Vec<Look> = (0..Look::COUNT).map(Look::from_code).collect();
        open.retain(|look| !(taken && *look == BELTED));
        let least = open.iter().map(|look| worn[usize::from(look.0)]).min();
        open.retain(|look| Some(worn[usize::from(look.0)]) == least);
        let look = pick(life, |look| open.contains(&look)).unwrap_or(open[0]);
        doubles += worn[usize::from(look.0)];
        looks.push(look);
    }
    Dealt { looks, doubles }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_code_is_a_motif_and_a_tier() {
        for code in 0..Look::COUNT {
            let look = Look::from_code(code);
            assert_eq!(Look::new(look.far(), look.tier()), look);
            assert_eq!(Look::from_code(code + 7 * Look::COUNT), look);
        }
        let bounds = [Tier::Dark, Tier::Mid, Tier::Light].map(Tier::bounds);
        for pair in bounds.windows(2) {
            assert!(pair[1].0 - pair[0].1 >= crate::species::LEAST_PELT_LIGHT);
        }
    }

    fn life(seed: u64, habitat: Habitat, flesh: u8, size: u8) -> Life {
        Life {
            seed,
            traits: SpeciesTraits {
                size,
                flesh,
                speed: 30,
                ..SpeciesTraits::default()
            },
            habitat,
            lands: Lands::of(habitat),
            scavenges: false,
        }
    }

    /// Quinze bêtes au même endroit pour douze cases : les trois doublons sont comptés, étalés, et la
    /// ceinture ne sort toujours qu'une fois.
    #[test]
    fn a_crowded_country_shares_its_looks_and_says_so() {
        let heavy = |seed| life(seed, Habitat::Rainforest, 2, 50);
        assert!(may_be_belted(&heavy(0).traits, Habitat::Rainforest));
        let mut belted = 0;
        for world in 0..200 {
            let lives: Vec<Life> = (0..15).map(|k| heavy(world * 100 + k)).collect();
            let dealt = deal(&lives, |_, _| true);
            assert_eq!(dealt, deal(&lives, |_, _| true));
            let count = |look| dealt.looks.iter().filter(|own| **own == look).count();
            let belts = count(BELTED);
            assert!(belts <= 1, "{world}: {belts} belts");
            // Onze cases à partager pour quatorze bêtes, plus la ceinture ; douze pour douze sans doublon.
            let most = (0..Look::COUNT)
                .map(|code| count(Look::from_code(code)))
                .max();
            assert_eq!(most, Some(2), "{world}: {:?}", dealt.looks);
            assert_eq!(dealt.doubles, 3, "{world}");
            assert_eq!(deal(&lives[..12], |_, _| true).doubles, 0);
            belted += belts;
        }
        assert!(belted > 0, "the belt never comes out");
    }

    #[test]
    fn a_single_green_province_forbids_the_white() {
        let ice = Lands::of(Habitat::Ice);
        assert!(ice.is_cold() && ice.with(Habitat::Tundra).is_cold());
        assert!(!ice.with(Habitat::Grassland).is_cold());
        let both = Lands::of(Habitat::Grassland).with(Habitat::Ice);
        assert_eq!(both, ice.with(Habitat::Grassland));
    }

    /// Valeur témoin du partage des robes : si elle change, les bêtes des parties en cours changent de robe.
    #[test]
    fn dealt_looks_are_frozen() {
        let lives: Vec<Life> = (0..42)
            .map(|k| {
                let habitat = Habitat::LAND[k as usize % 12];
                life(k * 7_919, habitat, (k * 5 % 64) as u8, (k * 3 % 64) as u8)
            })
            .collect();
        // Des provinces de sept voisines.
        let dealt = deal(&lives, |a, b| a.abs_diff(b) < 7);
        let print = dealt
            .looks
            .iter()
            .fold(0xcbf2_9ce4_8422_2325_u64, |sum, look| {
                (sum ^ u64::from(look.0)).wrapping_mul(0x100_0000_01b3)
            });
        assert_eq!(
            (dealt.doubles, print),
            (0, 0x8878_401a_c3a2_ea82),
            "{print:#018x}"
        );
    }
}
