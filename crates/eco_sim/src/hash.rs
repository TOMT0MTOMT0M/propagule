//! Empreinte de l'état : FNV-1a 64 bits sur une suite canonique d'entiers.

use crate::genome::Genome;
use crate::rng::RNG_VERSION;
use crate::world::World;
use crate::MODEL_VERSION;

pub(crate) const FNV_START: u64 = 0xCBF2_9CE4_8422_2325;

pub(crate) struct Fnv(pub u64);

impl Fnv {
    pub fn add(&mut self, value: u64) {
        for byte in value.to_le_bytes() {
            self.0 = (self.0 ^ u64::from(byte)).wrapping_mul(0x0100_0000_01B3);
        }
    }

    pub fn add_signed(&mut self, value: i64) {
        self.add(value as u64);
    }

    pub fn add_genome(&mut self, genome: &Genome) {
        let Genome {
            size,
            speed,
            defence,
            tempo,
            feeding,
            temperature,
            temperature_tolerance,
            light,
            light_tolerance,
            salinity,
            acidity,
            respiration,
            scent,
            detox,
            repair,
            anchor,
        } = genome;
        for value in [size, speed, defence, tempo].into_iter().chain(feeding) {
            self.add(u64::from(*value));
        }
        for value in [
            temperature,
            temperature_tolerance,
            light,
            light_tolerance,
            salinity,
            acidity,
            respiration,
            scent,
            detox,
            repair,
            anchor,
        ] {
            self.add(u64::from(*value));
        }
    }
}

impl World {
    /// Empreinte de tout l'état, paramètres et tirage compris. Deux mondes de même empreinte ont
    /// le même avenir.
    pub fn state_hash(&self) -> u64 {
        let mut hash = Fnv(FNV_START);
        hash.add(u64::from(MODEL_VERSION));
        hash.add(u64::from(RNG_VERSION));
        let p = &self.params;
        for value in [
            u64::from(p.columns),
            u64::from(p.rows),
            p.capacity as u64,
            u64::from(p.evolution_interval),
            u64::from(p.mutants_per_species),
            u64::from(p.speciation_distance),
            p.max_varieties as u64,
            p.max_species as u64,
            u64::from(p.year),
            self.generation,
            self.rng.state(),
        ] {
            hash.add(value);
        }
        for value in self.site.values() {
            hash.add_signed(i64::from(value));
        }
        hash.add_signed(i64::from(self.climate_drift));
        hash.add_signed(self.imported);
        hash.add_signed(self.exported);
        for zone in &self.zones {
            for value in [
                zone.base_light,
                zone.base_temperature,
                zone.light,
                zone.temperature,
                zone.salinity,
                zone.acidity,
                zone.oxygen,
                zone.turbidity,
                zone.toxicity,
                zone.chemical_supply,
                zone.flushing,
                zone.base_radiation,
                zone.radiation,
            ] {
                hash.add(u64::from(value));
            }
            for value in [
                zone.capacity,
                zone.nutrient_supply,
                zone.organic_supply,
                zone.nutrients,
                zone.organics,
                zone.detritus,
            ] {
                hash.add_signed(value);
            }
        }
        hash.add(self.varieties.len() as u64);
        for variety in &self.varieties {
            hash.add(u64::from(variety.species.0));
            hash.add_genome(&variety.genome);
            for population in &variety.populations {
                hash.add_signed(population.count);
                hash.add_signed(population.reserve);
            }
        }
        hash.add(self.tree.len() as u64);
        for record in &self.tree {
            hash.add(record.parent.map_or(u64::MAX, |id| u64::from(id.0)));
            hash.add(record.born);
            hash.add(record.extinct.unwrap_or(u64::MAX));
            hash.add_genome(&record.founder);
        }
        hash.0
    }
}
