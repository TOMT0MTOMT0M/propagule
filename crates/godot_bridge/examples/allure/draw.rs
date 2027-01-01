//! Le chemin du jeu, de la graine du monde au corps d'une espèce : `World::new` puis `World::body` de
//! `src/herds.rs`, et `standing_species` de `src/fauna.rs`. Le pont ne se lie pas à un programme : ces
//! lignes le recopient. `a_survey_draws_the_beasts_of_the_game` (`src/herds.rs`) vérifie que les deux
//! rendent les mêmes recettes. Jamais `creature_mesh::species::draw`, que le jeu n'appelle pas.

use core_sim::fauna::{
    self as rules, births, gap_at, provinces, Diet, Fauna, MOST_SPECIES, PROVINCES,
};
use core_sim::planet::WorldMap;
use creature_mesh::fauna::SpeciesTraits;
use creature_mesh::looks::{deal, worn_by, Lands, Life, Look};
use creature_mesh::species::{
    breed_from, species_from, Climate, Habitat, Reference, Species, TRIES,
};

/// Cran du joueur, comme `RUNG` de `src/herds.rs`.
const RUNG: u32 = 0;

/// La faune de cette partie : même graine pour la carte et pour les bêtes, comme `open_world.gd`.
pub fn fauna(seed: u64, map: &WorldMap, site: &str) -> Option<Fauna> {
    let (_, birth) = births(map).into_iter().find(|(key, _)| *key == site)?;
    Fauna::draw(seed, &provinces(map), birth)
}

/// La robe de chaque espèce, par numéro, et les milieux où elle vit : `robes` de `src/herds.rs`.
pub fn robes(fauna: &Fauna, map: &WorldMap, player: &Reference) -> Vec<(Look, Lands)> {
    let biomes = provinces(map).map(|province| province.biome);
    let lives: Vec<Life> = (fauna.species.iter())
        .map(|s| {
            let draw = Order::of(fauna, s, player);
            let home = Habitat::from_code(s.habitat).unwrap_or(Habitat::Grassland);
            Life {
                seed: s.body_seed,
                traits: draw.map(|d| d.traits).unwrap_or_default(),
                fars: worn_by(draw.map_or("", |d| {
                    breed_from(d.seed, &d.traits, d.climate.habitat, d.gap, player)
                })),
                habitat: draw.map_or(Habitat::Grassland, |d| d.climate.habitat),
                lands: (0..PROVINCES)
                    .filter(|p| s.lives_in(*p))
                    .filter_map(|p| Habitat::from_code(biomes[p]))
                    .fold(Lands::of(home), Lands::with),
                scavenges: s.diet == Diet::Scavenger,
            }
        })
        .collect();
    let range = |k: usize| fauna.species[k].range;
    let dealt = deal(&lives, |a, b| range(a) & range(b) != 0);
    let lands = lives.iter().map(|life| life.lands);
    dealt.looks.into_iter().zip(lands).collect()
}

/// Ce que le jeu demande pour une espèce.
#[derive(Clone, Copy, Debug)]
pub struct Order {
    pub seed: u64,
    pub traits: SpeciesTraits,
    pub climate: Climate,
    /// Écart au joueur, de -2 à +2 ; le corps le ramène entre -1 et +1.
    pub gap: i32,
}

impl Order {
    pub fn of(fauna: &Fauna, s: &rules::Species, player: &Reference) -> Option<Self> {
        let gap = gap_at(fauna.seed, s, RUNG);
        // Sans `..` : un trait ajouté aux règles ne passe pas inaperçu.
        let rules::SpeciesTraits {
            size,
            speed,
            defence,
            tempo,
            flesh,
            light,
        } = s.traits(gap, player.mass_g);
        Some(Self {
            seed: s.body_seed,
            traits: SpeciesTraits {
                size,
                speed,
                defence,
                tempo,
                flesh,
                light,
            },
            climate: Climate {
                habitat: Habitat::from_code(s.habitat)?,
                fat: s.fat,
                fur: s.fur,
                limbs: s.limbs,
            },
            gap,
        })
    }

    /// Les corps qui tiennent, dans l'ordre où le jeu les essaie, avec le rang de leur graine. Le premier
    /// est celui du jeu, robe comprise ; son rang est le nombre de graines sautées.
    pub fn standing<'a>(
        &'a self,
        player: &'a Reference,
        (look, lands): (Look, Lands),
    ) -> impl Iterator<Item = (u32, Species)> + 'a {
        (0..TRIES).filter_map(move |turn| {
            let step = u64::from(turn) * MOST_SPECIES as u64;
            let seed = self.seed.wrapping_add(step);
            species_from(seed, &self.traits, self.climate, self.gap, player).map(|mut s| {
                s.wear(look, lands);
                (turn, s)
            })
        })
    }
}
