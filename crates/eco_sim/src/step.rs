//! Une génération : climat, repas, morts, naissances, brassage de l'eau, migration.

use crate::fixed::{frac, mul, ratio, ONE};
use crate::genome::{climate_match, Feeding, Genome, Phenotype, FEEDING_TOTAL};
use crate::world::{Population, World, Zone};

/// Part de la nourriture ingérée qui devient de la matière vivante, par mode de nutrition.
const ASSIMILATION: [i64; 4] = [ONE, frac(6, 10), frac(6, 10), frac(6, 10)];
/// Un stock ou une proie ne perd jamais plus de cette part en une génération.
const MAX_REMOVAL: i64 = ONE / 2;
/// En dessous de cet effectif, un groupe isolé risque de disparaître (effet Allee).
const VIABLE_GROUP: i64 = 8;
/// Même règle en matière, pour les minuscules : cette fraction de la capacité de la zone.
const VIABLE_SHARE: i64 = 1 << 14;

/// Ce qu'un individu rencontre dans une zone. Les fonctions de ce type servent à la fois au pas
/// de génération et à l'estimation des mutants : un mutant est jugé par les règles qu'il subira.
pub(crate) struct Habitat<'a> {
    zone: &'a Zone,
    /// Lumière restante sous l'ombre des producteurs, saturée, Q16.
    light: i64,
    crowding: i64,
}

impl<'a> Habitat<'a> {
    pub fn new(zone: &'a Zone, producers: i64, living: i64) -> Self {
        let shaded =
            i64::from(zone.light) * ONE / 100 * zone.capacity / (zone.capacity + producers);
        Self {
            zone,
            light: mul(frac(5, 4), ratio(shaded, shaded + ONE / 4)),
            crowding: mul(frac(2, 100), ratio(living, zone.capacity)),
        }
    }

    /// Ingestion par unité de biomasse, hors prédation, Q16.
    pub fn grazing(&self, genome: &Genome, phenotype: &Phenotype, fit: i64) -> [i64; 4] {
        let zone = self.zone;
        // Une grande cellule a moins de surface par volume : elle capte moins bien le dilué.
        let half = zone.capacity / 32 * (16 + i64::from(genome.size)) / 16;
        let organic_half = half / 4;
        let solid = ratio(zone.detritus, zone.detritus + zone.capacity / 128);
        let limits = [
            mul(self.light, ratio(zone.nutrients, zone.nutrients + half)),
            ratio(zone.organics, zone.organics + organic_half),
            0,
            solid,
        ];
        let mut rates = [0; 4];
        for (mode, rate) in rates.iter_mut().enumerate() {
            *rate = mul(mul(phenotype.intake[mode], fit), limits[mode]);
        }
        rates
    }

    /// Saturation de la prédation selon la biomasse accessible (Holling), Q16.
    pub fn satiation(&self, accessible: i64) -> i64 {
        ratio(accessible, accessible + self.zone.capacity / 24)
    }

    /// Part visible d'une proie : ce qui est rare trouve refuge, Q16.
    pub fn exposure(&self, kin_biomass: i64) -> i64 {
        ratio(kin_biomass, kin_biomass + self.zone.capacity / 128)
    }

    /// Mortalité hors prédation : âge, encombrement, et maladies qui frappent ce qui abonde.
    pub fn mortality(&self, phenotype: &Phenotype, kin_biomass: i64) -> i64 {
        let disease = mul(
            frac(6, 100),
            ratio(kin_biomass, self.zone.capacity).min(ONE),
        );
        mul(phenotype.pace, frac(1, 100) + self.crowding.min(ONE / 16)) + disease
    }
}

/// Occupants d'une zone, relevés au début du pas.
pub(crate) struct Census {
    /// Indices des variétés présentes.
    pub present: Vec<usize>,
    pub biomass: Vec<i64>,
    /// Biomasse de tout ce qui ressemble à chaque variété présente, pondérée par la ressemblance.
    pub kin: Vec<i64>,
    pub producers: i64,
    pub living: i64,
}

impl World {
    pub(crate) fn census(&self, zone: usize) -> Census {
        let present: Vec<usize> = (0..self.varieties.len())
            .filter(|&v| self.varieties[v].populations[zone].count > 0)
            .collect();
        let biomass: Vec<i64> = present
            .iter()
            .map(|&v| self.varieties[v].biomass(zone))
            .collect();
        let total = self.varieties.len();
        let kin = present
            .iter()
            .map(|&v| {
                let row = &self.kinship[v * total..(v + 1) * total];
                present
                    .iter()
                    .zip(&biomass)
                    .map(|(&other, &b)| mul(b, row[other]))
                    .sum()
            })
            .collect();
        let producers = present
            .iter()
            .zip(&biomass)
            .map(|(&v, &b)| {
                b * i64::from(self.varieties[v].genome.feeding[Feeding::Photosynthesis as usize])
                    / i64::from(FEEDING_TOTAL)
            })
            .sum();
        Census {
            living: biomass.iter().sum(),
            present,
            biomass,
            kin,
            producers,
        }
    }

    /// Saisons en triangle, et dérive lente au hasard.
    pub(crate) fn update_climate(&mut self) {
        let year = i64::from(self.params.year);
        if year == 0 {
            return;
        }
        let day = (self.generation % u64::from(self.params.year)) as i64;
        // De -100 à 100 et retour.
        let wave = 100 - (400 * day / year - 200).abs();
        if day == 0 {
            self.climate_drift = (self.climate_drift + self.rng.range(-3, 3)).clamp(-15, 15);
        }
        for zone in &mut self.zones {
            let base = i64::from(zone.base_temperature) + i64::from(self.climate_drift);
            zone.temperature = (base + 7 * wave / 100).clamp(0, 100) as u8;
            let light = i64::from(zone.base_light);
            zone.light = (light + light * wave / 400).clamp(0, 100) as u8;
        }
    }

    /// Bilan de matière de tous les occupants d'une zone, calculé sur l'état de départ : l'ordre
    /// des espèces ne compte pas.
    pub(crate) fn live_in_zone(&mut self, z: usize) {
        let census = self.census(z);
        let n = census.present.len();
        let total = self.varieties.len();
        let zone = &self.zones[z];
        let habitat = Habitat::new(zone, census.producers, census.living);

        let mut grazed = vec![[0i64; 4]; n];
        let mut demand = [0i64; 4];
        let mut meals: Vec<(usize, usize, i64)> = Vec::new();
        let mut bitten = vec![0i64; n];
        let visible: Vec<i64> = (0..n)
            .map(|j| mul(census.biomass[j], habitat.exposure(census.kin[j])))
            .collect();
        for i in 0..n {
            let index = census.present[i];
            let variety = &self.varieties[index];
            let fit = climate_match(
                &variety.genome,
                i64::from(zone.temperature),
                i64::from(zone.light),
            );
            let rates = habitat.grazing(&variety.genome, &variety.phenotype, fit);
            for mode in 0..4 {
                grazed[i][mode] = mul(census.biomass[i], rates[mode]);
                demand[mode] += grazed[i][mode];
            }
            let hunger = mul(variety.phenotype.intake[Feeding::Predation as usize], fit);
            if hunger == 0 {
                continue;
            }
            let row = &self.catch[index * total..(index + 1) * total];
            let reachable: i64 = (0..n)
                .map(|j| mul(visible[j], row[census.present[j]]))
                .sum();
            if reachable == 0 {
                continue;
            }
            let eaten = mul(mul(census.biomass[i], hunger), habitat.satiation(reachable));
            let share = ratio(eaten, reachable);
            for j in 0..n {
                let bite = mul(mul(visible[j], row[census.present[j]]), share);
                if bite > 0 {
                    meals.push((i, j, bite));
                    bitten[j] += bite;
                }
            }
        }

        // Rationnement : ni les stocks ni les proies ne passent sous la moitié d'un coup.
        let ration = |stock: i64, wanted: i64| ratio(mul(stock, MAX_REMOVAL), wanted).min(ONE);
        let supply = [
            ration(zone.nutrients, demand[0]),
            ration(zone.organics, demand[1]),
            ONE,
            ration(zone.detritus, demand[3]),
        ];
        let mut net = vec![0i64; n];
        let (mut nutrients, mut organics, mut detritus) = (0i64, 0i64, 0i64);
        for i in 0..n {
            let mut taken = [0i64; 4];
            for mode in 0..4 {
                taken[mode] = mul(grazed[i][mode], supply[mode]);
                let kept = mul(taken[mode], ASSIMILATION[mode]);
                net[i] += kept;
                organics += taken[mode] - kept;
            }
            nutrients -= taken[0];
            organics -= taken[1];
            detritus -= taken[3];
            let phenotype = &self.varieties[census.present[i]].phenotype;
            let burnt = mul(census.biomass[i], phenotype.upkeep);
            let dead = mul(
                census.biomass[i],
                habitat.mortality(phenotype, census.kin[i]),
            );
            net[i] -= burnt + dead;
            nutrients += burnt;
            detritus += dead;
        }
        for (hunter, prey, bite) in meals {
            let bite = mul(bite, ration(census.biomass[prey], bitten[prey]));
            let kept = mul(bite, ASSIMILATION[Feeding::Predation as usize]);
            net[prey] -= bite;
            net[hunter] += kept;
            organics += bite - kept;
        }

        for (i, &index) in census.present.iter().enumerate() {
            let variety = &mut self.varieties[index];
            variety.add_matter(z, net[i]);
            let population = &mut variety.populations[z];
            if population.count <= 0 {
                detritus += population.count * variety.phenotype.mass + population.reserve;
                *population = Population::default();
            }
        }

        let zone = &mut self.zones[z];
        zone.nutrients += nutrients;
        zone.organics += organics;
        zone.detritus += detritus;
        // Décomposition de fond, puis renouvellement de l'eau.
        let dissolved = zone.detritus / 32;
        zone.detritus -= dissolved;
        zone.organics += dissolved;
        let mineral = zone.organics / 32;
        zone.organics -= mineral;
        zone.nutrients += mineral;
        let inflow = zone.nutrient_supply / 32;
        let lost = [zone.nutrients / 32, zone.organics / 64, zone.detritus / 256];
        zone.nutrients += inflow - lost[0];
        zone.organics -= lost[1];
        zone.detritus -= lost[2];
        self.imported += inflow;
        self.exported += lost.iter().sum::<i64>();
    }

    /// Diffusion du dissous entre zones voisines et chute des restes vers le fond.
    pub(crate) fn mix_water(&mut self) {
        let columns = usize::from(self.params.columns);
        let before = self.zones.clone();
        for a in 0..before.len() {
            for b in self.neighbours(a).filter(|&b| b > a).collect::<Vec<_>>() {
                let nutrients = (before[a].nutrients - before[b].nutrients) / 64;
                let organics = (before[a].organics - before[b].organics) / 64;
                self.zones[a].nutrients -= nutrients;
                self.zones[b].nutrients += nutrients;
                self.zones[a].organics -= organics;
                self.zones[b].organics += organics;
                if b == a + columns {
                    let falling = before[a].detritus / 16;
                    self.zones[a].detritus -= falling;
                    self.zones[b].detritus += falling;
                }
            }
        }
    }

    /// Chaque population envoie quelques individus chez ses voisines.
    pub(crate) fn migrate(&mut self) {
        let zones = self.zones.len();
        let neighbours: Vec<Vec<usize>> =
            (0..zones).map(|z| self.neighbours(z).collect()).collect();
        let mut arrivals = vec![0i64; zones];
        for variety in &mut self.varieties {
            arrivals.fill(0);
            for (z, around) in neighbours.iter().enumerate() {
                let resident = variety.populations[z].count;
                if resident == 0 {
                    continue;
                }
                for &next in around {
                    let left = resident + arrivals[z].min(0);
                    let movers = self
                        .rng
                        .round_q16(resident * variety.phenotype.dispersal)
                        .min(left);
                    arrivals[z] -= movers;
                    arrivals[next] += movers;
                }
            }
            for (z, &change) in arrivals.iter().enumerate() {
                let population = &mut variety.populations[z];
                population.count += change;
                if population.count == 0 {
                    self.zones[z].detritus += population.reserve;
                    population.reserve = 0;
                }
            }
        }
    }

    /// Un groupe trop petit disparaît une fois sur huit à chaque génération.
    pub(crate) fn cull_doomed_groups(&mut self) {
        for variety in &mut self.varieties {
            for z in 0..self.zones.len() {
                let count = variety.populations[z].count;
                let trace = self.zones[z].capacity / VIABLE_SHARE;
                let doomed = count < VIABLE_GROUP || variety.biomass(z) < trace;
                if count > 0 && doomed && self.rng.below(8) == 0 {
                    self.zones[z].detritus += variety.matter(z);
                    variety.populations[z] = Population::default();
                }
            }
        }
    }
}

/// Croissance nette par unité de biomasse d'un génome plongé dans une zone, Q16.
///
/// `kin` est la biomasse locale des génomes ressemblants, `hunters` les `(génome, ingestion / proies
/// accessibles)` des prédateurs, `prey` les `(génome, biomasse visible)`.
pub(crate) fn growth_rate(
    habitat: &Habitat,
    genome: &Genome,
    phenotype: &Phenotype,
    kin: i64,
    hunters: &[(&Genome, i64)],
    prey: &[(&Genome, i64)],
) -> i64 {
    let zone = habitat.zone;
    let fit = climate_match(genome, i64::from(zone.temperature), i64::from(zone.light));
    let mut rate = -phenotype.upkeep - habitat.mortality(phenotype, kin);
    let grazing = habitat.grazing(genome, phenotype, fit);
    for mode in 0..4 {
        rate += mul(grazing[mode], ASSIMILATION[mode]);
    }
    let hunger = mul(phenotype.intake[Feeding::Predation as usize], fit);
    if hunger > 0 {
        let reachable: i64 = prey
            .iter()
            .map(|(other, visible)| mul(*visible, crate::genome::catchability(genome, other)))
            .sum();
        rate += mul(
            mul(hunger, habitat.satiation(reachable)),
            ASSIMILATION[Feeding::Predation as usize],
        );
    }
    let exposure = habitat.exposure(kin);
    let danger: i64 = hunters
        .iter()
        .map(|(hunter, pressure)| mul(crate::genome::catchability(hunter, genome), *pressure))
        .sum();
    rate - mul(danger, exposure).min(MAX_REMOVAL)
}
