//! Les douze biomes, déduits du climat puis du relief (règles 6 à 9 de la spec 017).

use super::climate::{in_region, Weather, DELTAS, VOLCANOES};
use super::grid::{around, disc, distance_to, layered, step_mm, CELLS, INNER};
use super::places::{birth_cells, cell_of};
use super::relief::Continents;
use super::water::{Fields, Waters, DRY};
use crate::Rng;

/// Ordre figé : il entre dans l'empreinte de la carte.
#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord)]
#[repr(u8)]
pub enum Biome {
    /// Banquise et glacier.
    Ice,
    Tundra,
    Taiga,
    TemperateForest,
    Rainforest,
    /// Prairie et steppe.
    Grassland,
    Maquis,
    Savanna,
    Desert,
    /// Marais et mangrove.
    Marsh,
    /// Littoral. C'est aussi la valeur rendue en pleine mer.
    Coast,
    Volcanic,
}

impl Biome {
    pub const ALL: [Biome; 12] = [
        Biome::Ice,
        Biome::Tundra,
        Biome::Taiga,
        Biome::TemperateForest,
        Biome::Rainforest,
        Biome::Grassland,
        Biome::Maquis,
        Biome::Savanna,
        Biome::Desert,
        Biome::Marsh,
        Biome::Coast,
        Biome::Volcanic,
    ];
}

/// Climat seul. `temperature` en dixièmes de °C, `water` en millièmes.
///
/// Le désert demande 9 °C au moins et la taïga 4 °C au plus : comme le climat ne change que d'un
/// degré par case, la steppe s'intercale toujours entre les deux.
fn from_climate(temperature: i32, water: i32) -> Biome {
    match temperature {
        ..=-107 => Biome::Ice,
        -106..=-16 => Biome::Tundra,
        -15..=40 if water >= 270 => Biome::Taiga,
        -15..=40 => Biome::Grassland,
        90.. if water < 215 => Biome::Desert,
        215.. if water >= 540 => Biome::Rainforest,
        195..=214 if water >= 520 => Biome::TemperateForest,
        195.. => Biome::Savanna,
        115..=194 if (300..520).contains(&water) => Biome::Maquis,
        _ if water >= 440 => Biome::TemperateForest,
        _ => Biome::Grassland,
    }
}

pub fn biomes(
    world: &Continents,
    weather: &Weather,
    height: &[i32],
    waters: &Waters,
    fields: &Fields,
    rng: &mut Rng,
) -> Vec<Biome> {
    // Bords tordus par le bruit : la limite est propre à chaque graine.
    let warm = layered(rng, &[(42, 50), (12, 35), (6, 15)]);
    let damp = layered(rng, &[(28, 50), (12, 35), (6, 15)]);
    let coast = distance_to(|cell| !world.land[cell]);
    let centers = |table: &[(i32, i32, i32)]| -> Vec<(usize, i32)> {
        table
            .iter()
            .map(|&(lon, lat, radius)| (cell_of(lon, lat), radius))
            .collect()
    };
    let (volcanoes, deltas) = (centers(VOLCANOES), centers(DELTAS));
    // Seul le Marais Affaissé, dans un delta, naît dans un marais.
    let mut birth = vec![false; CELLS];
    for center in birth_cells() {
        for (cell, _) in disc(center, 7) {
            birth[cell] = true;
        }
    }
    let mut map: Vec<Biome> = (0..CELLS)
        .map(|cell| {
            let temperature = weather.temperature[cell] + warm[cell] * 20 / 4_096;
            if !world.land[cell] {
                let frozen = height[cell] > 0;
                return if frozen { Biome::Ice } else { Biome::Coast };
            }
            let water = weather.water[cell] + damp[cell] * 60 / 4_096;
            let plain = from_climate(temperature, water);
            if in_region(cell, damp[cell], &volcanoes) {
                return Biome::Volcanic;
            }
            if plain == Biome::Ice {
                return plain;
            }
            let near_sea = coast[cell] <= 150 + 110 * (damp[cell] + 1_000).clamp(0, 4_096) / 4_096;
            let mangrove = temperature > 200 && near_sea && water > 480;
            let soaked = fields.river_distance[cell] <= 300 && fields.wetness[cell] >= 42;
            if height[cell] < 14_000 && in_region(cell, damp[cell], &deltas) {
                return Biome::Marsh;
            }
            let low = height[cell] < 45_000 && flat(height, cell);
            if low && !birth[cell] && temperature > 15 && (mangrove || (soaked && water > 440)) {
                return Biome::Marsh;
            }
            if near_sea && height[cell] < 14_000 {
                return Biome::Coast;
            }
            plain
        })
        .collect();
    for _ in 0..2 {
        absorb_specks(&mut map, world, waters);
    }
    map
}

/// Pente sous 6° vers toutes les voisines.
fn flat(height: &[i32], cell: usize) -> bool {
    INNER.contains(&cell)
        && around(cell)
            .into_iter()
            .enumerate()
            .all(|(side, n)| height[n] < 0 || (height[n] - height[cell]).abs() < step_mm(side) / 10)
}

/// Une case presque seule prend le biome le plus fréquent autour d'elle.
fn absorb_specks(map: &mut [Biome], world: &Continents, waters: &Waters) {
    let before = map.to_vec();
    for cell in INNER {
        if !world.land[cell] || waters.lake[cell] != DRY {
            continue;
        }
        let mut votes = [0u8; 12];
        for n in around(cell) {
            if world.land[n] {
                votes[before[n] as usize] += 1;
            }
        }
        if votes[before[cell] as usize] >= 2 {
            continue;
        }
        // À égalité, le premier dans l'ordre de l'énumération.
        let mut best = before[cell] as usize;
        for (index, &count) in votes.iter().enumerate() {
            if count > votes[best] {
                best = index;
            }
        }
        map[cell] = Biome::ALL[best];
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_desert_never_borders_a_taiga_in_climate_space() {
        // Écart le plus fort entre deux voisines, climat et bruit compris : 3 °C.
        for temperature in -200..400 {
            for water in (0..1_000).step_by(20) {
                if from_climate(temperature, water) != Biome::Desert {
                    continue;
                }
                for near in temperature - 30..=temperature + 30 {
                    for wet in (0..1_000).step_by(20) {
                        assert_ne!(from_climate(near, wet), Biome::Taiga);
                    }
                }
            }
        }
        assert!(Biome::ALL.iter().enumerate().all(|(i, &b)| b as usize == i));
    }
}
