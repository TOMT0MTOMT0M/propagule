//! Les douze biomes, déduits du climat puis du relief (règles 6 à 9 de la spec 017).

use super::climate::{in_region, Weather};
use super::cones::lava;
use super::grid::{around, disc, distance_to, layered, step_mm, CELLS, INNER};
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

/// Ce que le sol ajoute à l'eau ou lui ôte, au plus (millièmes).
const SOIL_SWAY: i32 = 140;

/// Climat seul. `temperature` en dixièmes de °C, `water` en millièmes.
///
/// Le désert demande 9 °C au moins et la taïga 4 °C au plus : comme le climat ne change que d'un
/// degré par case, la steppe s'intercale toujours entre les deux.
pub fn from_climate(temperature: i32, water: i32) -> Biome {
    match temperature {
        ..=-107 => Biome::Ice,
        -106..=-16 => Biome::Tundra,
        -15..=40 if water >= 270 => Biome::Taiga,
        -15..=40 => Biome::Grassland,
        90..=214 if water < 145 => Biome::Desert,
        215.. if water < 190 => Biome::Desert,
        215.. if water >= 540 => Biome::Rainforest,
        205..=214 if water >= 520 => Biome::TemperateForest,
        205.. => Biome::Savanna,
        115..=204 if (250..530).contains(&water) => Biome::Maquis,
        _ if water >= 510 => Biome::TemperateForest,
        _ => Biome::Grassland,
    }
}

/// Parts des terres (millièmes) que donne le climat seul, quand la planète entière est plus chaude
/// de `warmer` et plus humide de `wetter`. Une case sur onze suffit.
pub fn census(world: &Continents, weather: &Weather, warmer: i32, wetter: i32) -> [i32; 12] {
    let (mut counts, mut land) = ([0; 12], 0);
    for cell in (0..CELLS).step_by(11).filter(|&cell| world.land[cell]) {
        let kind = from_climate(
            weather.temperature[cell] + warmer,
            (weather.water[cell] + wetter).clamp(0, 1_000),
        );
        counts[kind as usize] += 1;
        land += 1;
    }
    counts.map(|count| count * 1_000 / land.max(1))
}

#[allow(clippy::too_many_arguments)]
pub fn biomes(
    world: &Continents,
    weather: &Weather,
    height: &[i32],
    waters: &Waters,
    fields: &Fields,
    deltas: &[(usize, i32)],
    births: &[usize; 10],
    rng: &mut Rng,
) -> Vec<Biome> {
    // Bords tordus par le bruit : la limite est propre à chaque graine.
    let warm = layered(rng, &[(42, 68), (12, 22), (6, 10)]);
    let damp = layered(rng, &[(28, 62), (12, 27), (6, 11)]);
    // Le sol, à l'échelle d'une vallée : sable et pentes sèches, ou fonds qui gardent l'eau.
    let soil = layered(rng, &[(112, 60), (56, 40)]);
    let coast = distance_to(|cell| !world.land[cell]);
    let hot = lava(world, height, &damp);
    // Seul le Marais Affaissé (rang 5) naît dans un marais.
    let mut birth = vec![false; CELLS];
    for (_, &center) in births.iter().enumerate().filter(|(rank, _)| *rank != 5) {
        for (cell, _) in disc(center, 7) {
            birth[cell] = true;
        }
    }
    // Autour d'un lieu, le climat seul : son sujet et son biome sont ceux que sa règle a lus.
    let mut swing = vec![1_024; CELLS];
    for &center in births {
        for (cell, far) in disc(center, 8) {
            swing[cell] = swing[cell].min((far - 25).max(0) * 26);
        }
    }
    let mut map: Vec<Biome> = (0..CELLS)
        .map(|cell| {
            let shake = |noise: i32, most: i32| noise * most / 4_096 * swing[cell] / 1_024;
            let temperature = weather.temperature[cell] + shake(warm[cell], 20);
            if !world.land[cell] {
                let frozen = height[cell] > 0;
                return if frozen { Biome::Ice } else { Biome::Coast };
            }
            let water = weather.water[cell] + shake(damp[cell], 60) + shake(soil[cell], SOIL_SWAY);
            let plain = from_climate(temperature, water);
            if hot[cell] {
                return Biome::Volcanic;
            }
            if plain == Biome::Ice {
                return plain;
            }
            let near_sea = coast[cell] <= 175 + 110 * (damp[cell] + 1_000).clamp(0, 4_096) / 4_096;
            let mangrove = temperature > 200 && near_sea && water > 480;
            let soaked = fields.river_distance[cell] <= 250 && fields.wetness[cell] >= 58;
            if height[cell] < 14_000 && !birth[cell] && in_region(cell, damp[cell], deltas) {
                return Biome::Marsh;
            }
            let low = height[cell] < 45_000 && flat(height, cell);
            if low && !birth[cell] && temperature > 15 && (mangrove || (soaked && water > 500)) {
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
