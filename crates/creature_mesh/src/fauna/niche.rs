//! La niche d'un bâti (spec 045, règles 2, 3 et 5) : ce que ses animaux mangent, où ils vivent, à quelle
//! allure et à quelle masse, puis le tirage qui en tient compte. Tout en entiers.
//!
//! Un poids fort est l'ordinaire, un poids faible l'inattendu, zéro l'impossible. Un chasseur sur sabots reste
//! donc possible, et rare : c'est alors ce que la bête a d'étrange.

use super::breeds::{Breed, BREEDS};
use super::{SpeciesTraits, Stature};
use crate::habitat::Habitat;
use crate::species::Cover;

/// Des milieux, un bit par code de [`Habitat`].
pub(crate) type Lands = u16;

const fn land(habitat: Habitat) -> Lands {
    1 << habitat as u8
}

pub(super) const ICE: Lands = land(Habitat::Ice);
pub(super) const TUNDRA: Lands = land(Habitat::Tundra);
pub(super) const TAIGA: Lands = land(Habitat::Taiga);
pub(super) const FOREST: Lands = land(Habitat::TemperateForest);
pub(super) const JUNGLE: Lands = land(Habitat::Rainforest);
pub(super) const GRASS: Lands = land(Habitat::Grassland);
pub(super) const MAQUIS: Lands = land(Habitat::Maquis);
pub(super) const SAVANNA: Lands = land(Habitat::Savanna);
pub(super) const DESERT: Lands = land(Habitat::Desert);
pub(super) const MARSH: Lands = land(Habitat::Marsh);
pub(super) const SHORE: Lands = land(Habitat::Littoral);
pub(super) const ASH: Lands = land(Habitat::Volcanic);
pub(super) const WATER: Lands = land(Habitat::Amphibious);
pub(super) const COLD: Lands = ICE | TUNDRA | TAIGA;
pub(super) const WOODS: Lands = TAIGA | FOREST | JUNGLE;
pub(super) const OPEN: Lands = GRASS | SAVANNA;
pub(super) const DRY: Lands = MAQUIS | SAVANNA | DESERT;
pub(super) const WET: Lands = MARSH | SHORE | WATER;
pub(super) const NOWHERE: Lands = 0;

/// Poids de tirage d'un bâti chez un mangeur de plantes, un omnivore, un mangeur de chair.
type Fare = [u32; 3];
/// Un sabot : le mangeur de chair y est l'exception.
pub(super) const GRAZES: Fare = [100, 30, 4];
/// Rongeurs, sauteurs, tortues : des plantes d'abord, un peu de tout.
pub(super) const NIBBLES: Fare = [70, 40, 5];
/// Racines, fruits, insectes : presque jamais un chasseur.
pub(super) const FORAGES: Fare = [70, 100, 5];
/// Insectes, œufs, petites bêtes, racines.
pub(super) const DIGS_UP: Fare = [30, 100, 80];
pub(super) const HUNTS: Fare = [2, 50, 100];

/// Ce que chaque bâti déclare, lu sur ses animaux ; la plage de masse est élargie de deux fois au plus de
/// chaque côté : ce sont des espèces inventées.
#[derive(Clone, Copy, Debug)]
pub(crate) struct Life {
    pub fare: Fare,
    /// Milieux où on l'attend, puis ceux où il ne naît jamais ; ailleurs, il est moins fréquent.
    pub home: Lands,
    pub never: Lands,
    /// Ses vitesses ordinaires, dans l'échelle de [`SpeciesTraits::speed`].
    pub pace: (u8, u8),
    /// En grammes.
    pub mass_g: (u64, u64),
}

/// Bâtis qu'un niveau offre au moins : sous ce nombre, les plus proches de sa bande s'y ajoutent.
pub const LEAST_BREEDS: usize = 6;
/// Le haut de la part commune à deux plages de masse, en % de son bas, pour qu'elles se touchent. En dessous,
/// le bâti est au bout de sa plage, et presque toutes ses bêtes sont trop faibles ou trop fortes pour le niveau.
const LEAST_SHARED_PC: u64 = 135;
/// À partir de cette part de chair, on mange un peu de tout, puis de la chair d'abord. Les bornes des
/// régimes de `core_sim` : brouteur et petite proie jusqu'à 16, omnivore de 16 à 40, le reste au-delà.
const MIXED: u8 = 17;
const FLESH: u8 = 40;
/// Sous ce poids, un bâti est à contre-emploi : un tirage sur tant y tombe, au plus.
const LEAST_FARE: u32 = 6;
const ODDS: u32 = 49;
/// 2^64 sur le nombre d'or.
const GOLDEN: u64 = 0x9E37_79B9_7F4A_7C15;
/// Un bâti attendu dans si peu de milieux est un spécialiste.
const SPECIALIST: u32 = 5;
/// Une vitesse à cette distance de l'allure du bâti y passe encore.
const NEAR_PACE: u8 = 12;
/// Défenses à partir desquelles une cuirasse est ordinaire, puis attendue.
const GUARDED: [u8; 2] = [12, 30];

/// Ce qu'une espèce demande à son bâti.
#[derive(Clone, Copy, Debug)]
pub(crate) struct Niche {
    pub habitat: Habitat,
    pub speed: u8,
    pub defence: u8,
    pub flesh: u8,
    /// Les masses de son niveau, en grammes.
    pub band_g: (u64, u64),
}

impl Niche {
    pub fn of(traits: &SpeciesTraits, habitat: Habitat, band_g: (u64, u64)) -> Self {
        Self {
            habitat,
            speed: traits.speed,
            defence: traits.defence,
            flesh: traits.flesh,
            band_g,
        }
    }

    /// Le poids de ce bâti à ce régime.
    fn fare(&self, breed: &Breed) -> u32 {
        breed.life.fare[usize::from(self.flesh >= MIXED) + usize::from(self.flesh >= FLESH)]
    }

    /// Le poids de ce bâti ; `anywhere` : sans regarder le milieu.
    fn weight(&self, breed: &Breed, anywhere: bool) -> u32 {
        let life = &breed.life;
        let fare = self.fare(breed);
        let here = land(self.habitat);
        let home = match () {
            _ if anywhere => 1,
            _ if life.never & here != 0 => 0,
            // Un spécialiste l'emporte chez lui.
            _ if life.home & here != 0 && life.home.count_ones() <= SPECIALIST => 4,
            _ if life.home & here != 0 => 2,
            _ => 1,
        };
        let (slow, fast) = life.pace;
        let off = slow.saturating_sub(self.speed) + self.speed.saturating_sub(fast);
        let pace = match off {
            0 => 4,
            1..=NEAR_PACE => 3,
            _ => 2,
        };
        let hard = matches!(
            breed.covers[0],
            Cover::Plates | Cover::Scales | Cover::Leather
        );
        let shell = if hard {
            1 + GUARDED.iter().filter(|g| self.defence >= **g).count() as u32
        } else {
            2
        };
        fare * home * pace * shell
    }

    /// Un bâti de cette stature, que ce niveau offre, peut-il naître dans ce milieu ?
    pub fn houses(stature: Stature, (band_g, habitat): ((u64, u64), Habitat)) -> bool {
        let here = land(habitat);
        let (kin, _) = offered(band_g);
        kin.iter()
            .any(|b| b.stature == stature && b.life.never & here == 0)
    }

    /// Le bâti de cette graine, parmi ceux que son niveau offre ([`offered`]).
    pub fn breed(&self, seed: u64) -> &'static Breed {
        let (kin, _) = offered(self.band_g);
        let mut weights: Vec<u32> = kin.iter().map(|b| self.weight(b, false)).collect();
        if weights.iter().all(|w| *w == 0) {
            weights = kin.iter().map(|b| self.weight(b, true)).collect();
        }
        // À contre-emploi, une bête sur cinquante au plus, même quand presque aucun bâti ne va à ce régime.
        let odd = |b: &Breed| self.fare(b) < LEAST_FARE;
        let (mut fit, mut misfit) = (0, 0);
        for (breed, weight) in kin.iter().zip(&weights) {
            *(if odd(breed) { &mut misfit } else { &mut fit }) += weight;
        }
        if fit > 0 {
            let more = (misfit * ODDS).div_ceil(fit).max(1);
            for (breed, weight) in kin.iter().zip(&mut weights) {
                *weight *= if odd(breed) { 1 } else { more };
            }
        }
        let whole: u32 = weights.iter().sum();
        // Les graines d'une partie se suivent d'une espèce à l'autre : une suite de Weyl les étale sur tous les
        // bâtis, là où un tirage au sort répéterait les mêmes.
        let place = seed.wrapping_mul(GOLDEN) >> 32;
        let mut left = ((place * u64::from(whole)) >> 32) as u32;
        for (breed, weight) in kin.iter().zip(weights) {
            if left < weight {
                return breed;
            }
            left -= weight;
        }
        kin[0]
    }
}

/// La masse à cette place, de 0 à 1 023, entre ces deux-là : régulière en proportion, et non en kilos. Sans
/// cela, presque toutes seraient dans le haut de la plage.
pub(crate) fn between(low: u64, high: u64, place: u32) -> u64 {
    const ONE: u128 = 1 << 20;
    let low = u128::from(low.max(1));
    // Le rapport des bouts, puis ses racines successives : une par bit de la place.
    let mut step = (u128::from(high) * ONE / low).max(ONE);
    let mut found = low * ONE;
    for bit in (0..10).rev() {
        step = (step * ONE).isqrt();
        if place >> bit & 1 == 1 {
            found = found * step / ONE;
        }
    }
    (found / ONE) as u64
}

/// Les masses communes au bâti et à son niveau ; `None` : ils ne se touchent pas.
pub(crate) fn shared(life: &Life, band_g: (u64, u64)) -> Option<(u64, u64)> {
    let low = life.mass_g.0.max(band_g.0);
    let high = life.mass_g.1.min(band_g.1);
    (low * LEAST_SHARED_PC <= high * 100).then_some((low, high))
}

/// Les bâtis ouverts dont la masse touche cette bande, et leur nombre ; moins de [`LEAST_BREEDS`], les plus
/// proches s'y ajoutent.
pub(crate) fn offered(band_g: (u64, u64)) -> (Vec<&'static Breed>, usize) {
    let open = || BREEDS.iter().filter(|b| b.drawn);
    let mut kin: Vec<&'static Breed> = open()
        .filter(|b| shared(&b.life, band_g).is_some())
        .collect();
    let touching = kin.len();
    if touching < LEAST_BREEDS {
        // Combien de fois trop légers ou trop lourds, en millièmes.
        let off = |b: &&Breed| {
            let (low, high) = b.life.mass_g;
            (band_g.0 * 1_000 / high.max(1)).max(low * 1_000 / band_g.1.max(1))
        };
        let mut others: Vec<&'static Breed> = open()
            .filter(|b| shared(&b.life, band_g).is_none())
            .collect();
        others.sort_by_key(off);
        kin.extend(others.into_iter().take(LEAST_BREEDS - touching));
    }
    (kin, touching)
}

#[cfg(test)]
mod tests {
    use super::*;

    /// Règle 2 : régimes, milieux, allure et masses, tous remplis et sensés.
    #[test]
    fn every_breed_declares_its_life() {
        for breed in BREEDS {
            let (life, name) = (&breed.life, breed.name);
            assert!(life.fare.iter().all(|w| (1..=100).contains(w)), "{name}");
            assert!(
                life.fare.contains(&100) || life.fare.contains(&70),
                "{name}"
            );
            assert!(life.home != 0 && life.home & life.never == 0, "{name}");
            assert!(life.pace.0 < life.pace.1 && life.pace.1 <= 63, "{name}");
            let (low, high) = life.mass_g;
            assert!(low * 4 <= high && low >= 400, "{name}");
            let winged = breed.stature == super::super::Stature::Winged;
            assert!(!winged || high <= 20_000, "{name}");
            // La queue raide du `strider` fait balancier (règle 5).
            let most = if name == "strider" { 400_000 } else { 160_000 };
            assert!(breed.legs.len() != 1 || high <= most, "{name}");
        }
    }

    /// Une place régulière donne des masses régulières en proportion.
    #[test]
    fn the_place_spreads_the_masses() {
        assert_eq!(between(3_000, 9_000, 0), 3_000);
        let middle = between(3_000, 9_000, 512);
        assert!(middle.abs_diff(5_196) < 10, "{middle}");
        assert!(between(3_000, 9_000, 1_023).abs_diff(9_000) < 20);
        assert!((1..1_024).all(|k| between(286_000, 400_000, k) > between(286_000, 400_000, k - 1)));
        assert_eq!(between(1, 0, 700), 1);
    }

    /// Règle 3 : impossible, inattendu, ordinaire.
    #[test]
    fn the_niche_weighs_the_draw() {
        let count = |flesh: u8, habitat, of: &dyn Fn(&Breed) -> bool| {
            let niche = Niche {
                habitat,
                speed: 40,
                defence: 20,
                flesh,
                band_g: (6_000, 60_000),
            };
            (0..20_000).filter(|seed| of(niche.breed(*seed))).count()
        };
        let hoofed = |b: &Breed| b.life.fare == GRAZES;
        let hunter = |b: &Breed| b.life.fare == HUNTS;
        for habitat in [Habitat::Savanna, Habitat::Taiga, Habitat::Rainforest] {
            assert!(
                (1..=600).contains(&count(55, habitat, &hoofed)),
                "{habitat:?}"
            );
            assert!(
                (1..=600).contains(&count(2, habitat, &hunter)),
                "{habitat:?}"
            );
            assert!(count(55, habitat, &hunter) > 8_000, "{habitat:?}");
        }
        let named = |name: &'static str| move |b: &Breed| b.name == name;
        assert_eq!(count(20, Habitat::Ice, &named("tatou")), 0);
        assert!(count(20, Habitat::Savanna, &named("tatou")) > 0);
    }

    /// Règle 5 : six bâtis au moins à chaque niveau, quel que soit le joueur, et seulement ceux dont la masse
    /// touche la bande quand ils suffisent.
    #[test]
    fn a_level_offers_the_breeds_of_its_mass() {
        for kg in [2, 5, 15, 40, 100, 230, 600, 3_000u64] {
            for (low, high) in [(20, 60), (70, 180), (250, 800)] {
                let band = (kg * 10 * low, kg * 10 * high);
                let (kin, touching) = offered(band);
                assert!(kin.len() >= LEAST_BREEDS, "{kg} kg, {band:?}");
                let own = kin.iter().filter(|b| shared(&b.life, band).is_some());
                assert_eq!(own.count(), touching, "{kg} kg, {band:?}");
                assert!(kin.len() == touching || kin.len() == LEAST_BREEDS);
                assert!(kin.iter().all(|b| b.drawn));
            }
        }
    }
}
