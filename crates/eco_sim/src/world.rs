//! État du monde, paramètres et interface publique.

use crate::fixed::{mul, ONE};
use crate::genome::{
    catchability, kinship, Feeding, Genome, Phenotype, FEEDING_TOTAL, MAX_CLIMATE,
};
use crate::rng::Rng;
use crate::tree::{SpeciesId, SpeciesRecord};

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Params {
    /// Colonnes, d'ouest (froid) en est (chaud).
    pub columns: u16,
    /// Rangées, de la surface (claire) au fond (sombre et riche).
    pub rows: u16,
    /// Capacité moyenne d'une zone, en unités de matière. Au plus `1 << 28`.
    pub capacity: i64,
    /// Lumière à la surface, `0..=100`.
    pub surface_light: u8,
    /// Générations entre deux tours de mutation ; 0 arrête l'évolution.
    pub evolution_interval: u32,
    /// Mutants essayés par espèce à chaque tour.
    pub mutants_per_species: u32,
    /// Distance au génome fondateur au-delà de laquelle une variété devient une espèce.
    pub speciation_distance: u32,
    /// Variétés vivantes au plus par espèce.
    pub max_varieties: usize,
    /// Espèces vivantes au plus : borne le temps de calcul.
    pub max_species: usize,
    /// Durée d'une année en générations ; 0 supprime les saisons et la dérive du climat.
    pub year: u32,
}

impl Default for Params {
    fn default() -> Self {
        Self {
            columns: 6,
            rows: 4,
            capacity: 1 << 26,
            surface_light: 90,
            evolution_interval: 10,
            mutants_per_species: 3,
            speciation_distance: 24,
            max_varieties: 3,
            max_species: 40,
            year: 120,
        }
    }
}

/// Une zone du milieu. Quantités en unités de matière.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Zone {
    /// Lumière et température moyennes, `0..=100`, hors saisons.
    pub base_light: u8,
    pub base_temperature: u8,
    /// Lumière et température du moment.
    pub light: u8,
    pub temperature: u8,
    /// Biomasse à laquelle l'ombre portée divise la lumière par deux.
    pub capacity: i64,
    /// Teneur en nutriments de l'eau qui entre.
    pub nutrient_supply: i64,
    pub nutrients: i64,
    /// Matière organique dissoute, nourriture des absorbeurs.
    pub organics: i64,
    /// Restes solides, nourriture des charognards.
    pub detritus: i64,
}

/// Population d'une variété dans une zone. `reserve` est la matière gagnée ou due qui n'a pas
/// encore fait un individu entier.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub(crate) struct Population {
    pub count: i64,
    pub reserve: i64,
}

/// Variété : une lignée d'une espèce, avec son propre génome.
#[derive(Clone, Debug, PartialEq, Eq)]
pub(crate) struct Variety {
    pub species: SpeciesId,
    pub genome: Genome,
    pub phenotype: Phenotype,
    pub populations: Vec<Population>,
}

impl Variety {
    pub fn new(species: SpeciesId, genome: Genome, zones: usize) -> Self {
        Self {
            species,
            phenotype: Phenotype::new(&genome),
            genome,
            populations: vec![Population::default(); zones],
        }
    }

    pub fn biomass(&self, zone: usize) -> i64 {
        self.populations[zone].count * self.phenotype.mass
    }

    pub fn matter(&self, zone: usize) -> i64 {
        self.biomass(zone) + self.populations[zone].reserve
    }

    pub fn total_biomass(&self) -> i64 {
        (0..self.populations.len()).map(|z| self.biomass(z)).sum()
    }

    /// Change toute la matière donnée en individus et en réserve de cette variété.
    pub fn add_matter(&mut self, zone: usize, matter: i64) {
        let population = &mut self.populations[zone];
        let total = population.reserve + matter;
        population.count += total.div_euclid(self.phenotype.mass);
        population.reserve = total.rem_euclid(self.phenotype.mass);
    }
}

#[derive(Clone, Debug)]
pub struct World {
    pub(crate) params: Params,
    pub(crate) generation: u64,
    pub(crate) rng: Rng,
    pub(crate) zones: Vec<Zone>,
    pub(crate) varieties: Vec<Variety>,
    pub(crate) tree: Vec<SpeciesRecord>,
    /// Dérive lente du climat, en points.
    pub(crate) climate_drift: i32,
    pub(crate) imported: i64,
    pub(crate) exported: i64,
    /// `catch[chasseur * n + proie]`, déduit des génomes.
    pub(crate) catch: Vec<i64>,
    /// `kinship[a * n + b]`, ressemblance de deux variétés en Q16, déduite des génomes.
    pub(crate) kinship: Vec<i64>,
}

impl World {
    /// Crée un milieu et ses espèces fondatrices.
    ///
    /// # Panics
    /// Si la grille est vide, ou si un paramètre sort de ses bornes.
    pub fn new(seed: u64, params: Params) -> Self {
        assert!(params.columns > 0 && params.rows > 0, "empty grid");
        assert!(
            (1 << 16..=1 << 28).contains(&params.capacity),
            "capacity out of range"
        );
        assert!(params.surface_light <= MAX_CLIMATE, "light out of range");
        assert!(params.max_varieties > 0, "a species needs one variety");
        let mut rng = Rng::new(seed);
        let (columns, rows) = (i64::from(params.columns), i64::from(params.rows));
        let mut zones = Vec::new();
        for row in 0..rows {
            for column in 0..columns {
                // La lumière baisse d'un facteur constant par rangée ; le fond est plus riche.
                let depth = row * ONE / (rows - 1).max(1);
                let clear = mul(ONE - depth, ONE - depth);
                let light = i64::from(params.surface_light) * clear / ONE;
                let warm = 25 + 50 * column / (columns - 1).max(1);
                let temperature = warm - mul(12, depth) + i64::from(rng.range(-6, 6));
                let capacity = params.capacity * i64::from(rng.range(75, 125)) / 100;
                let supply = mul(capacity, ONE / 8 + depth * 3 / 8);
                zones.push(Zone {
                    base_light: light as u8,
                    base_temperature: temperature.clamp(0, 100) as u8,
                    light: light as u8,
                    temperature: temperature.clamp(0, 100) as u8,
                    capacity,
                    nutrient_supply: supply,
                    nutrients: supply,
                    organics: capacity / 16,
                    detritus: capacity / 16,
                });
            }
        }
        let mut world = Self {
            params,
            generation: 0,
            rng,
            zones,
            varieties: Vec::new(),
            tree: Vec::new(),
            climate_drift: 0,
            imported: 0,
            exported: 0,
            catch: Vec::new(),
            kinship: Vec::new(),
        };
        world.add_founders();
        world.rebuild_relations();
        world.imported = world.total_matter();
        world
    }

    /// Deux producteurs, un absorbeur, un charognard et un prédateur, tirés près de types sûrs.
    fn add_founders(&mut self) {
        use Feeding::{Absorption, Photosynthesis, Predation, Scavenging};
        let founders = [
            (Photosynthesis, 6, 8, 65, 64),
            (Photosynthesis, 14, 8, 35, 64),
            (Absorption, 4, 16, 15, 64),
            (Scavenging, 12, 24, 15, 128),
            (Predation, 24, 32, 45, 256),
        ];
        for (index, (mode, size, speed, light, scarcity)) in founders.into_iter().enumerate() {
            let rng = &mut self.rng;
            let mut near = |value: i32, reach: i32| (value + rng.range(-reach, reach)) as u8;
            let mut feeding = [0; 4];
            feeding[mode as usize] = FEEDING_TOTAL;
            let genome = Genome {
                size: near(size, 3),
                speed: near(speed, 6),
                defence: near(8, 6),
                tempo: near(15, 5),
                feeding,
                temperature: near(45, 10),
                temperature_tolerance: near(24, 6),
                light: near(light, 8),
                light_tolerance: near(26, 6),
            };
            let id = SpeciesId(index as u32);
            let mut variety = Variety::new(id, genome.clone(), self.zones.len());
            for (z, zone) in self.zones.iter().enumerate() {
                variety.add_matter(z, zone.capacity / scarcity);
            }
            self.varieties.push(variety);
            self.tree.push(SpeciesRecord {
                id,
                parent: None,
                born: 0,
                extinct: None,
                founder: genome,
            });
        }
    }

    pub(crate) fn rebuild_relations(&mut self) {
        self.catch.clear();
        self.kinship.clear();
        for one in &self.varieties {
            for other in &self.varieties {
                self.catch.push(catchability(&one.genome, &other.genome));
                self.kinship.push(kinship(&one.genome, &other.genome));
            }
        }
    }

    /// Avance d'une génération.
    pub fn advance(&mut self) {
        self.generation += 1;
        self.update_climate();
        for zone in 0..self.zones.len() {
            self.live_in_zone(zone);
        }
        self.mix_water();
        self.migrate();
        self.cull_doomed_groups();
        let interval = u64::from(self.params.evolution_interval);
        if interval > 0 && self.generation.is_multiple_of(interval) {
            self.evolve();
        }
        self.record_extinctions();
    }

    /// Retire les variétés mortes et date les extinctions.
    pub(crate) fn record_extinctions(&mut self) {
        let before = self.varieties.len();
        self.varieties
            .retain(|v| v.populations.iter().any(|p| p.count > 0));
        if self.varieties.len() == before {
            return;
        }
        for record in &mut self.tree {
            if record.extinct.is_none() && !self.varieties.iter().any(|v| v.species == record.id) {
                record.extinct = Some(self.generation);
            }
        }
        self.rebuild_relations();
    }

    /// Prélèvement extérieur : le joueur a mangé `wanted` individus de `species` dans `zone`.
    /// Rend le nombre réellement retiré ; leur matière quitte le milieu.
    pub fn harvest(&mut self, species: SpeciesId, zone: usize, wanted: u64) -> u64 {
        if zone >= self.zones.len() {
            return 0;
        }
        let present = self.population(species, zone);
        let taken = wanted.min(present);
        // Partage au prorata des variétés, calculé sur ce qui reste : la somme tombe juste.
        let (mut left, mut pool) = (i128::from(taken), i128::from(present));
        for variety in &mut self.varieties {
            let count = variety.populations[zone].count;
            if variety.species != species || count == 0 {
                continue;
            }
            let part = (left * i128::from(count) / pool) as i64;
            left -= i128::from(part);
            pool -= i128::from(count);
            self.exported += part * variety.phenotype.mass;
            let population = &mut variety.populations[zone];
            population.count -= part;
            if population.count == 0 {
                self.zones[zone].detritus += population.reserve;
                population.reserve = 0;
            }
        }
        self.record_extinctions();
        taken
    }

    pub fn params(&self) -> &Params {
        &self.params
    }

    pub fn generation(&self) -> u64 {
        self.generation
    }

    pub fn zones(&self) -> &[Zone] {
        &self.zones
    }

    /// Zones voisines d'une zone (deux à quatre dans une grille ordinaire).
    pub fn neighbours(&self, zone: usize) -> impl Iterator<Item = usize> {
        let columns = usize::from(self.params.columns);
        let (column, len) = (zone % columns, self.zones.len());
        [
            (column > 0).then(|| zone - 1),
            (column + 1 < columns).then(|| zone + 1),
            (zone >= columns).then(|| zone - columns),
            (zone + columns < len).then(|| zone + columns),
        ]
        .into_iter()
        .flatten()
    }

    /// Toutes les espèces apparues, dans l'ordre d'apparition.
    pub fn tree(&self) -> &[SpeciesRecord] {
        &self.tree
    }

    pub fn living_species(&self) -> impl Iterator<Item = SpeciesId> + '_ {
        self.tree
            .iter()
            .filter(|record| record.extinct.is_none())
            .map(|record| record.id)
    }

    /// Génome actuel d'une espèce : celui de sa variété dominante, ou du fondateur si éteinte.
    pub fn genome(&self, species: SpeciesId) -> Option<&Genome> {
        let mut best: Option<(&Variety, i64)> = None;
        for variety in self.varieties.iter().filter(|v| v.species == species) {
            let biomass = variety.total_biomass();
            if best.is_none_or(|(_, most)| biomass > most) {
                best = Some((variety, biomass));
            }
        }
        best.map(|(variety, _)| &variety.genome)
            .or_else(|| self.tree.get(species.0 as usize).map(|r| &r.founder))
    }

    /// Effectif d'une espèce dans une zone.
    pub fn population(&self, species: SpeciesId, zone: usize) -> u64 {
        self.varieties
            .iter()
            .filter(|v| v.species == species)
            .filter_map(|v| v.populations.get(zone))
            .map(|p| p.count as u64)
            .sum()
    }

    /// Effectif total d'une espèce.
    pub fn total_population(&self, species: SpeciesId) -> u64 {
        (0..self.zones.len())
            .map(|zone| self.population(species, zone))
            .sum()
    }

    /// Matière vivante d'une espèce, toutes zones confondues.
    pub fn biomass(&self, species: SpeciesId) -> i64 {
        self.varieties
            .iter()
            .filter(|v| v.species == species)
            .map(Variety::total_biomass)
            .sum()
    }

    /// Matière présente dans le milieu, vivante ou non.
    pub fn total_matter(&self) -> i64 {
        let water: i64 = self
            .zones
            .iter()
            .map(|z| z.nutrients + z.organics + z.detritus)
            .sum();
        let life: i64 = self
            .varieties
            .iter()
            .map(|v| (0..self.zones.len()).map(|z| v.matter(z)).sum::<i64>())
            .sum();
        water + life
    }

    /// Matière entrée depuis le début, stock initial compris, moins la matière sortie.
    /// Toujours égale à [`World::total_matter`].
    pub fn matter_balance(&self) -> i64 {
        self.imported - self.exported
    }
}
