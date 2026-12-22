//! Une génération : climat, repas, morts, naissances, brassage de l'eau, migration.

use crate::fixed::{frac, inverse_root, mul, ratio, ONE};
use crate::genome::{ability, climate_match, Feeding, Genome, Phenotype, FEEDING_TOTAL, MODES};
use crate::world::{Population, World, Zone};

/// Part de la nourriture ingérée qui devient de la matière vivante, à pleine respiration.
const ASSIMILATION: [i64; MODES] = [ONE, frac(72, 100), frac(72, 100), frac(72, 100), ONE, ONE];
/// Ce qu'il en reste sans respirer. Fermenter rend moins (l'écart réel est bien plus grand) ; la lumière et l'hydrogène du
/// rayonnement se passent d'air ; la chimie y perd son meilleur oxydant.
const WITHOUT_AIR: [i64; MODES] = [
    ONE,
    frac(75, 100),
    frac(65, 100),
    frac(75, 100),
    frac(8, 10),
    ONE,
];
/// Mortalité par génération d'une cellule sans défense, au maximum de chaque contrainte.
const POISONING: i64 = frac(5, 100);
const IRRADIATION: i64 = frac(8, 100);
const OXIDATION: i64 = frac(3, 100);
const WASHOUT: i64 = frac(3, 100);
/// Part du rayonnement qui demeure entre deux pouls.
const CALM: i64 = frac(4, 10);
/// Un stock ou une proie ne perd jamais plus de cette part en une génération.
const MAX_REMOVAL: i64 = ONE / 2;
/// En dessous de cet effectif, un groupe isolé risque de disparaître (effet Allee).
const VIABLE_GROUP: i64 = 8;
/// Même règle en matière, pour les minuscules : cette fraction de la capacité de la zone.
const VIABLE_SHARE: i64 = 1 << 14;

/// Producteurs d'une zone, en biomasse, selon l'énergie qu'ils se partagent.
#[derive(Clone, Copy, Debug, Default)]
pub(crate) struct Producers {
    pub light: i64,
    pub chemistry: i64,
    pub radiation: i64,
}

/// Ce qu'un individu rencontre dans une zone. Les fonctions de ce type servent à la fois au pas
/// de génération et à l'estimation des mutants : un mutant est jugé par les règles qu'il subira.
pub(crate) struct Habitat<'a> {
    zone: &'a Zone,
    /// Énergie restante une fois partagée entre producteurs, saturée, Q16.
    light: i64,
    chemistry: i64,
    radiation: i64,
    crowding: i64,
}

/// Rapport d'un génome avec l'eau d'une zone. Taux en Q16.
pub(crate) struct Vitals {
    /// Ingestion par unité de biomasse, hors prédation.
    pub grazing: [i64; MODES],
    /// Ingestion d'un chasseur entouré de proies.
    pub hunger: i64,
    pub assimilation: [i64; MODES],
    pub upkeep: i64,
    /// Morts qui restent sur place, hors prédation, encombrement et maladies.
    pub damage: i64,
    /// Emportés par le courant, hors du milieu.
    pub washed: i64,
}

impl<'a> Habitat<'a> {
    pub fn new(zone: &'a Zone, producers: Producers, living: i64) -> Self {
        let shared = |supply: u8, users: i64| {
            let left = i64::from(supply) * ONE / 100 * zone.capacity / (zone.capacity + users);
            mul(frac(5, 4), ratio(left, left + ONE / 4))
        };
        Self {
            zone,
            light: shared(zone.light, producers.light),
            // Ces deux sources portent moins de vie que le soleil.
            chemistry: mul(
                frac(8, 10),
                shared(zone.chemical_supply, 2 * producers.chemistry),
            ),
            radiation: mul(frac(9, 10), shared(zone.radiation, 4 * producers.radiation)),
            crowding: mul(frac(2, 100), ratio(living, zone.capacity)),
        }
    }

    pub fn vitals(&self, genome: &Genome, phenotype: &Phenotype) -> Vitals {
        let zone = self.zone;
        let share = |value: u8| i64::from(value) * ONE / 100;
        // Au plus neuf dixièmes d'une contrainte sont parés.
        let exposed = |defence: u8| ONE - ability(defence) * 9 / 10;
        let warmth = warmth(zone.temperature);
        let fit = mul(climate_match(genome, zone), warmth);

        // Une grande cellule a moins de surface par volume : elle capte moins bien le dilué.
        let half = zone.capacity / 32 * (16 + i64::from(genome.size)) / 16;
        let fed = ratio(zone.nutrients, zone.nutrients + half);
        let limits = [
            mul(self.light, fed),
            ratio(zone.organics, zone.organics + half / 4),
            0,
            ratio(zone.detritus, zone.detritus + zone.capacity / 128),
            mul(self.chemistry, fed),
            mul(self.radiation, fed),
        ];
        let grazing =
            std::array::from_fn(|mode| mul(mul(phenotype.intake[mode], fit), limits[mode]));
        // Dans une eau trouble, qui ne flaire pas chasse à l'aveugle.
        let blind = mul(share(zone.turbidity), exposed(genome.scent)) * 6 / 10;
        let hunger = mul(
            mul(phenotype.intake[Feeding::Predation as usize], fit),
            ONE - blind,
        );

        // Peu d'oxygène suffit à une petite cellule, d'où la saturation (1 à pleine teneur).
        let oxygen = share(zone.oxygen);
        let breath = mul(
            ability(genome.respiration),
            mul(frac(23, 20), ratio(oxygen, oxygen + frac(15, 100))).min(ONE),
        );
        let assimilation = std::array::from_fn(|mode| {
            let floor = WITHOUT_AIR[mode];
            mul(ASSIMILATION[mode], floor + mul(ONE - floor, breath))
        });

        // Les polluants se concentrent de proie en chasseur.
        let ladder = ONE
            + i64::from(genome.feeding[Feeding::Predation as usize]) * ONE
                / i64::from(FEEDING_TOTAL);
        let poison = mul(
            mul(share(zone.toxicity), exposed(genome.detox)),
            mul(POISONING, ladder),
        );
        let rays = mul(
            mul(share(zone.radiation), exposed(genome.repair)),
            IRRADIATION,
        );
        let rust = mul(mul(oxygen, exposed(genome.respiration)), OXIDATION);
        let washed = mul(mul(share(zone.flushing), exposed(genome.anchor)), WASHOUT);
        let age = mul(mul(phenotype.pace, frac(1, 100)), warmth);
        Vitals {
            grazing,
            hunger,
            assimilation,
            upkeep: mul(phenotype.upkeep, warmth),
            damage: age + poison + rays + rust,
            washed,
        }
    }

    /// Saturation de la prédation selon la biomasse accessible (Holling), Q16.
    pub fn satiation(&self, accessible: i64) -> i64 {
        ratio(accessible, accessible + self.zone.capacity / 24)
    }

    /// Part visible d'une proie : ce qui est rare trouve refuge, Q16.
    pub fn exposure(&self, kin_biomass: i64) -> i64 {
        ratio(kin_biomass, kin_biomass + self.zone.capacity / 128)
    }

    /// Mortalité due aux autres, hors prédation : encombrement, et maladies qui frappent ce qui
    /// abonde.
    pub fn density_mortality(&self, phenotype: &Phenotype, kin_biomass: i64) -> i64 {
        let disease = mul(
            frac(6, 100),
            ratio(kin_biomass, self.zone.capacity).min(ONE),
        );
        mul(phenotype.pace, self.crowding.min(ONE / 16)) + disease
    }
}

/// Vitesse de toute la chimie du vivant : elle double tous les 40 points (32 °C). C'est bien moins
/// que dans la réalité (tous les 10 °C environ), pour que les sites froids restent jouables.
fn warmth(temperature: u8) -> i64 {
    let gap = i64::from(temperature) - 45;
    let root = inverse_root((gap.unsigned_abs() * 16 / 40) as u32);
    if gap < 0 {
        root
    } else {
        ONE * ONE / root
    }
}

/// Occupants d'une zone, relevés au début du pas.
pub(crate) struct Census {
    /// Indices des variétés présentes.
    pub present: Vec<usize>,
    pub biomass: Vec<i64>,
    /// Biomasse de tout ce qui ressemble à chaque variété présente, pondérée par la ressemblance.
    pub kin: Vec<i64>,
    pub producers: Producers,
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
        let users = |mode: Feeding| -> i64 {
            present
                .iter()
                .zip(&biomass)
                .map(|(&v, &b)| {
                    b * i64::from(self.varieties[v].genome.feeding[mode as usize])
                        / i64::from(FEEDING_TOTAL)
                })
                .sum()
        };
        let producers = Producers {
            light: users(Feeding::Photosynthesis),
            chemistry: users(Feeding::Chemosynthesis),
            radiation: users(Feeding::Radiolysis),
        };
        Census {
            living: biomass.iter().sum(),
            present,
            biomass,
            kin,
            producers,
        }
    }

    /// Pouls du rayonnement, saisons en triangle, et dérive lente au hasard.
    pub(crate) fn update_climate(&mut self) {
        let period = self.site.pulse_period as u64;
        if period > 0 {
            let active = self.generation % period < period.div_ceil(8);
            let level = if active { ONE } else { CALM };
            for zone in &mut self.zones {
                zone.radiation = mul(i64::from(zone.base_radiation), level) as u8;
            }
        }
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
        let swing = i64::from(self.site.season_temperature);
        let light_swing = i64::from(self.site.season_light);
        for zone in &mut self.zones {
            let base = i64::from(zone.base_temperature) + i64::from(self.climate_drift);
            zone.temperature = (base + swing * wave / 100).clamp(0, 100) as u8;
            let light = i64::from(zone.base_light);
            zone.light = (light + light * wave * light_swing / 10_000).clamp(0, 100) as u8;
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

        let mut grazed = vec![[0i64; MODES]; n];
        let mut demand = [0i64; MODES];
        let mut meals: Vec<(usize, usize, i64)> = Vec::new();
        let mut bitten = vec![0i64; n];
        let mut vitals: Vec<Vitals> = Vec::with_capacity(n);
        let visible: Vec<i64> = (0..n)
            .map(|j| mul(census.biomass[j], habitat.exposure(census.kin[j])))
            .collect();
        for i in 0..n {
            let index = census.present[i];
            let variety = &self.varieties[index];
            let own = habitat.vitals(&variety.genome, &variety.phenotype);
            for mode in 0..MODES {
                grazed[i][mode] = mul(census.biomass[i], own.grazing[mode]);
                demand[mode] += grazed[i][mode];
            }
            let hunger = own.hunger;
            vitals.push(own);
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
        // Les trois sortes de producteurs bâtissent avec les mêmes nutriments.
        let minerals = ration(zone.nutrients, demand[0] + demand[4] + demand[5]);
        let supply = [
            minerals,
            ration(zone.organics, demand[1]),
            ONE,
            ration(zone.detritus, demand[3]),
            minerals,
            minerals,
        ];
        let mut net = vec![0i64; n];
        let (mut nutrients, mut organics, mut detritus) = (0i64, 0i64, 0i64);
        let mut washed_away = 0i64;
        for i in 0..n {
            let mut taken = [0i64; MODES];
            for mode in 0..MODES {
                taken[mode] = mul(grazed[i][mode], supply[mode]);
                let kept = mul(taken[mode], vitals[i].assimilation[mode]);
                net[i] += kept;
                organics += taken[mode] - kept;
            }
            nutrients -= taken[0] + taken[4] + taken[5];
            organics -= taken[1];
            detritus -= taken[3];
            let phenotype = &self.varieties[census.present[i]].phenotype;
            let own = &vitals[i];
            let [upkeep, deaths, washed] = bounded_losses(
                own.upkeep,
                own.damage + habitat.density_mortality(phenotype, census.kin[i]),
                own.washed,
            );
            let burnt = mul(census.biomass[i], upkeep);
            let dead = mul(census.biomass[i], deaths);
            let washed = mul(census.biomass[i], washed);
            net[i] -= burnt + dead + washed;
            washed_away += washed;
            nutrients += burnt;
            detritus += dead;
        }
        for (hunter, prey, bite) in meals {
            let bite = mul(bite, ration(census.biomass[prey], bitten[prey]));
            let kept = mul(
                bite,
                vitals[hunter].assimilation[Feeding::Predation as usize],
            );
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
        // Un fort courant renouvelle l'eau jusqu'à cinq fois plus vite.
        let flow = |quantity: i64| quantity * (25 + i64::from(zone.flushing)) / 25;
        let inflow = [
            flow(zone.nutrient_supply / 32),
            flow(zone.organic_supply / 64),
        ];
        let lost = [
            flow(zone.nutrients / 32),
            flow(zone.organics / 64),
            flow(zone.detritus / 256),
        ];
        zone.nutrients += inflow[0] - lost[0];
        zone.organics += inflow[1] - lost[1];
        zone.detritus -= lost[2];
        self.imported += inflow.iter().sum::<i64>();
        self.exported += lost.iter().sum::<i64>() + washed_away;
    }

    /// Diffusion du dissous entre zones voisines et chute des restes vers le fond.
    pub(crate) fn mix_water(&mut self) {
        let columns = usize::from(self.params.columns);
        let before = self.zones.clone();
        let flow = 25 + i64::from(self.site.flushing);
        for a in 0..before.len() {
            for b in self.neighbours(a).filter(|&b| b > a).collect::<Vec<_>>() {
                let nutrients = (before[a].nutrients - before[b].nutrients) / 64 * flow / 25;
                let organics = (before[a].organics - before[b].organics) / 64 * flow / 25;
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
        let flow = 25 + i64::from(self.site.flushing);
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
                        .round_q16(resident * (variety.phenotype.dispersal * flow / 25))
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

/// Dépense, morts et emportés, ramenés ensemble sous la moitié de la biomasse : avec les morsures,
/// une population ne perd jamais plus que ce qu'elle a.
fn bounded_losses(upkeep: i64, deaths: i64, washed: i64) -> [i64; 3] {
    let scale = ratio(MAX_REMOVAL, upkeep + deaths + washed).min(ONE);
    [upkeep, deaths, washed].map(|loss| mul(loss, scale))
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
    let own = habitat.vitals(genome, phenotype);
    let losses = bounded_losses(
        own.upkeep,
        own.damage + habitat.density_mortality(phenotype, kin),
        own.washed,
    );
    let mut rate = -losses.iter().sum::<i64>();
    for mode in 0..MODES {
        rate += mul(own.grazing[mode], own.assimilation[mode]);
    }
    let hunger = own.hunger;
    if hunger > 0 {
        let reachable: i64 = prey
            .iter()
            .map(|(other, visible)| mul(*visible, crate::genome::catchability(genome, other)))
            .sum();
        rate += mul(
            mul(hunger, habitat.satiation(reachable)),
            own.assimilation[Feeding::Predation as usize],
        );
    }
    let exposure = habitat.exposure(kin);
    let danger: i64 = hunters
        .iter()
        .map(|(hunter, pressure)| mul(crate::genome::catchability(hunter, genome), *pressure))
        .sum();
    rate - mul(danger, exposure).min(MAX_REMOVAL)
}
