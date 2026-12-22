//! Génome d'une espèce : douze traits quantifiés, et le phénotype qui en découle.

use crate::fixed::{frac, inverse_root, mul, ONE};
use crate::rng::Rng;

pub const MAX_SIZE: u8 = 40;
pub const MAX_SPEED: u8 = 63;
pub const MAX_DEFENCE: u8 = 63;
pub const MAX_TEMPO: u8 = 31;
pub const MAX_TOLERANCE: u8 = 40;
/// Échelle commune de la lumière et de la température.
pub const MAX_CLIMATE: u8 = 100;
/// Somme des quatre parts de nutrition.
pub const FEEDING_TOTAL: u8 = 64;

/// Mode de nutrition ; sert d'indice dans [`Genome::feeding`].
#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord)]
pub enum Feeding {
    Photosynthesis = 0,
    Absorption = 1,
    Predation = 2,
    Scavenging = 3,
}

impl Feeding {
    pub const ALL: [Feeding; 4] = [
        Feeding::Photosynthesis,
        Feeding::Absorption,
        Feeding::Predation,
        Feeding::Scavenging,
    ];

    pub fn name(self) -> &'static str {
        match self {
            Feeding::Photosynthesis => "photosynthesis",
            Feeding::Absorption => "absorption",
            Feeding::Predation => "predation",
            Feeding::Scavenging => "scavenging",
        }
    }
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Genome {
    /// Quarts d'octave de masse : +4 double la masse d'un individu.
    pub size: u8,
    pub speed: u8,
    pub defence: u8,
    /// Rythme du métabolisme : manger et dépenser vite, ou lentement.
    pub tempo: u8,
    /// Parts de nutrition ; leur somme vaut toujours [`FEEDING_TOTAL`].
    pub feeding: [u8; 4],
    pub temperature: u8,
    pub temperature_tolerance: u8,
    pub light: u8,
    pub light_tolerance: u8,
}

impl Genome {
    /// Mode de nutrition principal.
    pub fn role(&self) -> Feeding {
        let mut best = Feeding::Photosynthesis;
        for mode in Feeding::ALL {
            if self.feeding[mode as usize] > self.feeding[best as usize] {
                best = mode;
            }
        }
        best
    }

    pub fn is_valid(&self) -> bool {
        self.size <= MAX_SIZE
            && self.speed <= MAX_SPEED
            && self.defence <= MAX_DEFENCE
            && self.tempo <= MAX_TEMPO
            && self.temperature <= MAX_CLIMATE
            && self.light <= MAX_CLIMATE
            && self.temperature_tolerance <= MAX_TOLERANCE
            && self.light_tolerance <= MAX_TOLERANCE
            && self
                .feeding
                .iter()
                .map(|&part| u32::from(part))
                .sum::<u32>()
                == u32::from(FEEDING_TOTAL)
    }

    /// Distance génétique : somme pondérée des écarts de traits.
    pub fn distance(&self, other: &Genome) -> u32 {
        let gap = |a: u8, b: u8| u32::from(a.abs_diff(b));
        let feeding: u32 = (0..4).map(|i| gap(self.feeding[i], other.feeding[i])).sum();
        2 * gap(self.size, other.size)
            + gap(self.speed, other.speed)
            + gap(self.defence, other.defence)
            + gap(self.tempo, other.tempo)
            + feeding / 2
            + gap(self.temperature, other.temperature)
            + gap(self.temperature_tolerance, other.temperature_tolerance)
            + gap(self.light, other.light)
            + gap(self.light_tolerance, other.light_tolerance)
    }

    /// Descendant muté : un ou deux traits bougent un peu, plus rarement un grand transfert
    /// d'un mode de nutrition vers un autre.
    pub fn mutated(&self, rng: &mut Rng) -> Genome {
        let mut child = self.clone();
        for _ in 0..=rng.below(2) {
            let step = |rng: &mut Rng, value: u8, reach: i32, max: u8| {
                let size = rng.range(1, reach);
                let delta = if rng.below(2) == 0 { -size } else { size };
                (i32::from(value) + delta).clamp(0, i32::from(max)) as u8
            };
            match rng.below(9) {
                0 => child.size = step(rng, child.size, 3, MAX_SIZE),
                1 => child.speed = step(rng, child.speed, 8, MAX_SPEED),
                2 => child.defence = step(rng, child.defence, 8, MAX_DEFENCE),
                3 => child.tempo = step(rng, child.tempo, 5, MAX_TEMPO),
                4 => child.temperature = step(rng, child.temperature, 8, MAX_CLIMATE),
                5 => {
                    child.temperature_tolerance =
                        step(rng, child.temperature_tolerance, 6, MAX_TOLERANCE);
                }
                6 => child.light = step(rng, child.light, 8, MAX_CLIMATE),
                7 => child.light_tolerance = step(rng, child.light_tolerance, 6, MAX_TOLERANCE),
                _ => {
                    let from = rng.below(4) as usize;
                    let to = (from + 1 + rng.below(3) as usize) % 4;
                    let wanted = if rng.below(4) == 0 {
                        rng.range(24, 64)
                    } else {
                        rng.range(2, 12)
                    };
                    let moved = child.feeding[from].min(wanted as u8);
                    child.feeding[from] -= moved;
                    child.feeding[to] += moved;
                }
            }
        }
        child
    }
}

/// Grandeurs déduites du génome. Taux en Q16, par génération et par unité de biomasse.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Phenotype {
    /// Matière contenue dans un individu.
    pub mass: i64,
    /// Lenteur métabolique due à la taille (loi de Kleiber, masse^-1/4).
    pub pace: i64,
    /// Ingestion maximale par mode de nutrition.
    pub intake: [i64; 4],
    pub upkeep: i64,
    /// Part des individus qui passe dans chaque zone voisine.
    pub dispersal: i64,
}

impl Phenotype {
    pub fn new(genome: &Genome) -> Self {
        // 16 * 2^(size/4) = 16 * 2^((size/4)+1) * 2^(-(4 - size%4)/4)
        let size = u32::from(genome.size);
        let mass = mul(32 << (size / 4), inverse_root(16 - 4 * (size % 4)));
        let pace = inverse_root(size);
        let tempo = ONE / 2 + i64::from(genome.tempo) * ONE / i64::from(MAX_TEMPO);
        let maximum = mul(mul(frac(6, 10), pace), tempo);
        let mut intake = genome.feeding.map(|part| {
            // Moyenne de p et p² : le spécialiste gagne sur le généraliste, sans infranchissable.
            let share = i64::from(part) * ONE / i64::from(FEEDING_TOTAL);
            mul(maximum, (share + mul(share, share)) / 2)
        });
        // Un chasseur avale plus par repas qu'une cellule qui filtre ou capte la lumière.
        intake[Feeding::Predation as usize] = intake[Feeding::Predation as usize] * 3 / 2;
        let speed = i64::from(genome.speed) * ONE / i64::from(MAX_SPEED);
        let defence = i64::from(genome.defence) * ONE / i64::from(MAX_DEFENCE);
        let predation =
            i64::from(genome.feeding[Feeding::Predation as usize]) * ONE / i64::from(FEEDING_TOTAL);
        let cost = frac(3, 100)
            + mul(frac(5, 100), mul(tempo, tempo))
            + mul(frac(6, 100), mul(speed, speed))
            + mul(frac(6, 100), defence)
            + mul(frac(1, 100), predation)
            // Membrane et noyau ont une taille minimale : ils pèsent lourd dans un corps minuscule.
            + mul(frac(6, 100), inverse_root(4 * size));
        Self {
            mass,
            pace,
            intake,
            upkeep: mul(pace, cost),
            dispersal: frac(1, 2000) + mul(frac(8, 1000), speed),
        }
    }
}

/// Accord entre un optimum et une valeur du milieu, en Q16. Une large tolérance baisse le sommet.
fn match_one(optimum: u8, tolerance: u8, value: i64) -> i64 {
    let width = 15 + i64::from(tolerance);
    let gap = (i64::from(optimum) - value).abs().min(width);
    let peak = ONE - i64::from(tolerance) * ONE / 200;
    mul(peak, ONE - gap * gap * ONE / (width * width))
}

/// Accord d'un génome avec le climat d'une zone, en Q16.
pub fn climate_match(genome: &Genome, temperature: i64, light: i64) -> i64 {
    mul(
        match_one(
            genome.temperature,
            genome.temperature_tolerance,
            temperature,
        ),
        match_one(genome.light, genome.light_tolerance, light),
    )
}

/// Facilité, en Q16, avec laquelle `hunter` attrape `prey` : rapport de tailles, puis course,
/// puis défense.
pub fn catchability(hunter: &Genome, prey: &Genome) -> i64 {
    const BEST: i64 = 14;
    let gap = i64::from(hunter.size) - i64::from(prey.size);
    let reach = if gap < BEST { 12 } else { 20 };
    let off = (gap - BEST).abs();
    if hunter.feeding[Feeding::Predation as usize] == 0 || off >= reach {
        return 0;
    }
    let fit = ONE - off * off * ONE / (reach * reach);
    let (fast, chased) = (i64::from(hunter.speed), i64::from(prey.speed));
    let chase = (64 + 2 * fast) * ONE / (64 + fast + chased);
    let armour = 64 * ONE / (64 + 2 * i64::from(prey.defence));
    mul(mul(fit, chase), armour)
}

/// Ressemblance de deux génomes, en Q16 : 1 pour des jumeaux, 0 au-delà de [`KINSHIP_REACH`].
/// Ceux qui se ressemblent partagent maladies et refuges : c'est ce qui borne le nombre
/// d'espèces voisines (similarité limite de MacArthur et Levins).
pub fn kinship(one: &Genome, other: &Genome) -> i64 {
    let gap = i64::from(one.distance(other)).min(KINSHIP_REACH);
    ONE - gap * ONE / KINSHIP_REACH
}

/// Distance génétique à partir de laquelle deux génomes n'ont plus rien en commun.
pub const KINSHIP_REACH: i64 = 100;

#[cfg(test)]
mod tests {
    use super::*;

    fn sample() -> Genome {
        Genome {
            size: 8,
            speed: 10,
            defence: 5,
            tempo: 15,
            feeding: [64, 0, 0, 0],
            temperature: 50,
            temperature_tolerance: 10,
            light: 70,
            light_tolerance: 10,
        }
    }

    #[test]
    fn mass_doubles_every_four_steps() {
        let mut genome = sample();
        for (size, mass) in [(0, 16), (4, 32), (8, 64), (40, 16_384)] {
            genome.size = size;
            assert_eq!(Phenotype::new(&genome).mass, mass);
        }
    }

    #[test]
    fn mutants_stay_valid_and_near() {
        let mut rng = Rng::new(1);
        let mut genome = sample();
        for _ in 0..20_000 {
            let child = genome.mutated(&mut rng);
            assert!(child.is_valid(), "{child:?}");
            assert_eq!(child.distance(&genome), genome.distance(&child));
            genome = child;
        }
    }

    #[test]
    fn only_a_suitable_size_ratio_allows_predation() {
        let prey = sample();
        let mut hunter = sample();
        hunter.feeding = [0, 0, 64, 0];
        assert_eq!(catchability(&hunter, &prey), 0);
        hunter.size = prey.size + 14;
        let plain = catchability(&hunter, &prey);
        assert!(plain > ONE / 2);
        let mut armoured = prey.clone();
        armoured.defence = 60;
        assert!(catchability(&hunter, &armoured) < plain);
    }
}
