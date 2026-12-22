//! Mutation, installation des mutants, spéciation.
//!
//! Dynamique adaptative (Metz, Geritz et coll.) : un mutant rare est jugé sur sa croissance dans
//! le milieu façonné par les résidents. S'il fait mieux que sa variété mère dans une zone, il s'y
//! installe avec une part de la population mère ; la compétition décide ensuite.

use crate::fixed::{frac, mul, ratio, ONE};
use crate::genome::{ability, kinship, Genome, Phenotype};
use crate::step::{growth_rate, Habitat};
use crate::tree::{SpeciesId, SpeciesRecord};
use crate::world::{Variety, World, Zone};

/// Avance minimale de croissance pour s'installer, à multiplier par le rythme de la taille.
const ADVANTAGE: i64 = frac(1, 300);
/// Effectif minimal d'une variété qui s'installe.
const FOUNDING_GROUP: i64 = 16;

impl World {
    pub(crate) fn evolve(&mut self) {
        let living: Vec<SpeciesId> = self.living_species().collect();
        for species in living {
            // Rayonnement subi : jusqu'à trois fois plus de mutants.
            let base = self.params.mutants_per_species;
            let extra = mul(i64::from(base) * 2, self.mutagenesis(species)) as u32;
            for _ in 0..base + extra {
                self.try_mutant(species);
            }
        }
    }

    /// Dose qui atteint les gènes d'une espèce, moyenne sur les zones où elle vit, Q16. Bien
    /// réparer en écarte jusqu'à la moitié.
    fn mutagenesis(&self, species: SpeciesId) -> i64 {
        let (mut dose, mut homes) = (0, 0);
        for variety in self.varieties.iter().filter(|v| v.species == species) {
            let leak = ONE - ability(variety.genome.repair) / 2;
            for (zone, population) in self.zones.iter().zip(&variety.populations) {
                if population.count > 0 {
                    dose += mul(i64::from(zone.radiation) * ONE / 100, leak);
                    homes += 1;
                }
            }
        }
        dose / homes.max(1)
    }

    /// Tire un mutant dans une population au hasard et l'installe s'il fait mieux.
    fn try_mutant(&mut self, species: SpeciesId) {
        let mut homes: Vec<(usize, usize)> = Vec::new();
        for (v, variety) in self.varieties.iter().enumerate() {
            if variety.species == species {
                for (z, population) in variety.populations.iter().enumerate() {
                    if population.count >= 4 * FOUNDING_GROUP {
                        homes.push((v, z));
                    }
                }
            }
        }
        if homes.is_empty() {
            return;
        }
        let (parent, zone) = homes[self.rng.below(homes.len() as u32) as usize];
        let mut genome = self.varieties[parent].genome.mutated(&mut self.rng);
        // Des lésions multiples donnent aussi des sauts plus grands, le plus souvent perdants.
        if self.rng.below(100) < u32::from(self.zones[zone].radiation) {
            genome = genome.mutated(&mut self.rng);
        }
        if genome == self.varieties[parent].genome
            || !self.does_better(&genome, parent, zone, &self.zones[zone])
            || !self.does_better(&genome, parent, zone, &self.average_year(zone))
        {
            return;
        }
        // Un huitième de la population mère, assez pour fonder un groupe viable.
        let mass = Phenotype::new(&genome).mass;
        let matter = (self.varieties[parent].biomass(zone) / 8)
            .max(FOUNDING_GROUP * mass)
            .max(self.zones[zone].capacity >> 13);
        if matter > self.varieties[parent].biomass(zone) / 2 {
            return;
        }
        let founder = &self.tree[species.0 as usize].founder;
        let (parent, home) = if genome.distance(founder) > self.params.speciation_distance {
            if self.living_species().count() >= self.params.max_species
                || self.niche_taken(&genome, species, zone)
            {
                return;
            }
            let id = SpeciesId(self.tree.len() as u32);
            self.tree.push(SpeciesRecord {
                id,
                parent: Some(species),
                born: self.generation,
                extinct: None,
                founder: genome.clone(),
            });
            (parent, id)
        } else {
            match self.make_room(species, parent) {
                Some(parent) => (parent, species),
                None => return,
            }
        };
        let mother = &mut self.varieties[parent];
        mother.add_matter(zone, -matter);
        let mut child = Variety::new(home, genome, self.zones.len());
        child.add_matter(zone, matter);
        self.varieties.push(child);
        self.rebuild_relations();
    }

    /// Libère une place de variété : la plus maigre se fond dans la plus grosse de son espèce.
    /// Rend le nouvel indice de `parent`, ou `None` si c'est lui qui aurait dû céder.
    fn make_room(&mut self, species: SpeciesId, parent: usize) -> Option<usize> {
        let mut kin: Vec<(i64, usize)> = (0..self.varieties.len())
            .filter(|&v| self.varieties[v].species == species)
            .map(|v| (self.varieties[v].total_biomass(), v))
            .collect();
        if kin.len() < self.params.max_varieties {
            return Some(parent);
        }
        kin.sort_unstable();
        let (weakest, strongest) = (kin[0].1, kin[kin.len() - 1].1);
        if weakest == parent || weakest == strongest {
            return None;
        }
        for zone in 0..self.zones.len() {
            let matter = self.varieties[weakest].matter(zone);
            let heir = &mut self.varieties[strongest];
            heir.add_matter(zone, matter);
            // Moins d'un individu : ces restes retournent au milieu.
            let population = &mut heir.populations[zone];
            if population.count == 0 {
                self.zones[zone].detritus += population.reserve;
                population.reserve = 0;
            }
        }
        self.varieties.remove(weakest);
        Some(parent - usize::from(weakest < parent))
    }

    /// La zone telle qu'elle est, mais au climat moyen de l'année : un mutant qui ne gagne que
    /// pendant une saison ne s'installe pas.
    fn average_year(&self, z: usize) -> Zone {
        let zone = &self.zones[z];
        let temperature = i64::from(zone.base_temperature) + i64::from(self.climate_drift);
        Zone {
            light: zone.base_light,
            temperature: temperature.clamp(0, 100) as u8,
            ..zone.clone()
        }
    }

    /// Une autre espèce de la zone ressemble déjà trop à ce génome pour qu'il en fonde une.
    fn niche_taken(&self, genome: &Genome, mother: SpeciesId, zone: usize) -> bool {
        self.varieties.iter().any(|v| {
            v.species != mother
                && v.populations[zone].count > 0
                && v.genome.distance(genome) <= self.params.speciation_distance
        })
    }

    fn does_better(&self, mutant: &Genome, parent: usize, z: usize, zone: &Zone) -> bool {
        let census = self.census(z);
        let habitat = Habitat::new(zone, census.producers, census.living);
        let mut prey: Vec<(&Genome, i64)> = Vec::new();
        for (i, &v) in census.present.iter().enumerate() {
            let visible = mul(census.biomass[i], habitat.exposure(census.kin[i]));
            prey.push((&self.varieties[v].genome, visible));
        }
        let mut hunters: Vec<(&Genome, i64)> = Vec::new();
        for (i, &v) in census.present.iter().enumerate() {
            let variety = &self.varieties[v];
            let hunger = habitat.vitals(&variety.genome, &variety.phenotype).hunger;
            if hunger == 0 {
                continue;
            }
            let reachable: i64 = prey
                .iter()
                .map(|(other, visible)| {
                    mul(
                        *visible,
                        crate::genome::catchability(&variety.genome, other),
                    )
                })
                .sum();
            let eaten = mul(mul(census.biomass[i], hunger), habitat.satiation(reachable));
            if eaten > 0 {
                hunters.push((&variety.genome, ratio(eaten, reachable)));
            }
        }
        let rate = |genome: &Genome| {
            let kin = census
                .present
                .iter()
                .zip(&census.biomass)
                .map(|(&v, &b)| mul(b, kinship(genome, &self.varieties[v].genome)))
                .sum();
            growth_rate(
                &habitat,
                genome,
                &Phenotype::new(genome),
                kin,
                &hunters,
                &prey,
            )
        };
        let mother = &self.varieties[parent];
        rate(mutant) > rate(&mother.genome) + mul(ADVANTAGE, mother.phenotype.pace)
    }
}
