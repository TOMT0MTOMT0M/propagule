//! Lacs, rivières et champs qui en dépendent, sur le relief érodé.

use super::climate::Weather;
use super::flow::{flood, Flow};
use super::grid::{around, disc, distance_to, layered, CELLS, COLUMNS, INNER, ROWS};
use super::places::birth_cells;
use super::relief::{Continents, Relief};
use super::shore::lowest_mm;
use crate::Rng;

/// Essais de lacs, et écart entre deux centres en cases.
const LAKE_TRIES: usize = 1_400;
const LAKE_SPACING: i32 = 19;
/// Lac qui donne son nom au Lac à Deux Eaux (rang 8 de `SITE_KEYS`) : décalage depuis le lieu.
const NAMED_LAKE: (usize, i32, i32) = (8, -7, 2);
/// Un creux plus petit ou moins profond que cela est comblé.
const LAKE_CELLS: usize = 4;
const LAKE_DEPTH_MM: i32 = 400;
/// Débit à partir duquel un cours d'eau est une rivière.
pub const RIVER_FLOW: i32 = 220;

/// L'eau d'un lac se tient au niveau du seuil ; `i32::MIN` hors des lacs.
pub const DRY: i32 = i32::MIN;

pub struct Waters {
    pub flow: Flow,
    /// Niveau du lac, ou [`DRY`].
    pub lake: Vec<i32>,
    /// Eau qui passe, pondérée par le climat.
    pub discharge: Vec<i32>,
}

/// Part de la pluie qui ruisselle, de 1 à 11.
pub fn runoff(weather: &Weather) -> Vec<i32> {
    weather.water.iter().map(|water| water / 100 + 1).collect()
}

/// Creuse des cuvettes dans les terres humides et peu pentues.
pub fn dig_lakes(relief: &mut Relief, world: &Continents, weather: &Weather, rng: &mut Rng) {
    let coast = distance_to(|cell| !world.land[cell]);
    let shape = layered(rng, &[(8, 60), (4, 40)]);
    let places = birth_cells();
    let mut centers: Vec<usize> = Vec::new();
    let (rank, dx, dy) = NAMED_LAKE;
    let row = (places[rank] / COLUMNS) as i32 + dy;
    let column = (places[rank] % COLUMNS) as i32 + dx;
    let named = row as usize * COLUMNS + column as usize;
    dig(relief, world, &shape, named, 5);
    centers.push(named);
    for _ in 0..LAKE_TRIES {
        let center = rng.below((CELLS - 2 * COLUMNS) as u32) as usize + COLUMNS;
        let radius = 2 + rng.below(4) as i32 + rng.below(5) as i32;
        let far = |other: usize, least: i32| {
            let dx = super::grid::column_gap(center % COLUMNS, other % COLUMNS);
            let dy = (center / COLUMNS) as i32 - (other / COLUMNS) as i32;
            dx * dx + dy * dy >= least * least
        };
        let drop = around(center)
            .iter()
            .map(|&n| (relief.height[n] - relief.height[center]).abs())
            .max()
            .unwrap_or(0);
        let fits = world.land[center]
            && coast[center] > (radius + 3) * 100
            && weather.water[center] > 420
            && weather.temperature[center] > -70
            && drop < 7_000
            && places.iter().all(|&place| far(place, radius + 6))
            && centers.iter().all(|&other| far(other, LAKE_SPACING));
        if fits {
            dig(relief, world, &shape, center, radius);
            centers.push(center);
        }
    }
}

/// Une cuvette sous le point le plus bas de son bord : elle tient l'eau quel que soit le relief.
/// Le fond reste au-dessus du niveau de la mer : une altitude négative veut toujours dire mer.
fn dig(relief: &mut Relief, world: &Continents, shape: &[i32], center: usize, radius: i32) {
    let inside = |cell: usize, far: i32| {
        let reach = (radius * 60 + radius * 75 * shape[cell] / 4_096).max(48);
        far * 4_096 <= reach * reach
    };
    let basin: Vec<(usize, i32)> = disc(center, radius + 3)
        .filter(|&(cell, far)| inside(cell, far) && world.land[cell])
        .collect();
    let within = |cell: usize| basin.iter().any(|&(other, _)| other == cell);
    let edge = || {
        let sides = basin.iter().flat_map(|&(cell, _)| around(cell));
        sides.filter(|&n| !within(n)).map(|n| relief.height[n])
    };
    let rim = edge().min().unwrap_or(0).max(2_000);
    // Au pied d'une rive haute, la surface lissée passe sous les cases du fond.
    let bottom = 500 + edge().max().unwrap_or(0) / 8;
    let depth = 3_000 + radius * 2_200;
    for &(cell, far) in &basin {
        let hollow = depth - depth * (far * 3 / 4) / (radius * radius);
        relief.height[cell] = relief.height[cell].min((rim - hollow.max(1_200)).max(bottom));
    }
}

/// Écoulement final : petits creux comblés, lacs gardés, lits creusés. L'eau descend partout.
pub fn settle_waters(relief: &mut Relief, world: &Continents, runoff: &[i32]) -> Waters {
    let land = &world.land;
    let flow = flood(&relief.height, land);
    let lake = lakes(relief, &flow, land);
    // Combler ce qui n'est pas un lac.
    for cell in INNER {
        if land[cell] && lake[cell] == DRY {
            relief.height[cell] = relief.height[cell].max(flow.level[cell]);
        }
    }
    let discharge = flow.gather(|cell| runoff[cell]);
    // Lits : plus creux quand le débit est fort, toujours au-dessus de l'aval.
    let surface = |height: &[i32], cell: usize| {
        if land[cell] {
            height[cell].max(lake[cell])
        } else {
            0
        }
    };
    for &cell in &flow.order {
        let cell = cell as usize;
        // Le seuil d'un lac n'est pas entaillé : le lac se viderait.
        let by_lake = around(cell).iter().any(|&n| lake[n] != DRY);
        if by_lake || lake[cell] != DRY || discharge[cell] < RIVER_FLOW {
            continue;
        }
        let floor = surface(&relief.height, flow.receiver[cell] as usize) + 1;
        let bed = 600 + (discharge[cell].isqrt() * 22).min(5_000);
        let least = floor.max(lowest_mm(world.reach[cell]).min(relief.height[cell]));
        relief.height[cell] = (relief.height[cell] - bed).max(least);
    }
    Waters {
        flow,
        lake,
        discharge,
    }
}

/// Creux assez grands et profonds : tout le creux prend le niveau de son seuil.
fn lakes(relief: &Relief, flow: &Flow, land: &[bool]) -> Vec<i32> {
    let mut lake = vec![DRY; CELLS];
    let mut seen = vec![false; CELLS];
    let sunk = |cell: usize| land[cell] && flow.level[cell] > relief.height[cell] + 60;
    for start in INNER {
        if seen[start] || !sunk(start) {
            continue;
        }
        let mut basin = vec![start];
        seen[start] = true;
        let mut next = 0;
        while next < basin.len() {
            for n in around(basin[next]) {
                if !seen[n] && sunk(n) {
                    seen[n] = true;
                    basin.push(n);
                }
            }
            next += 1;
        }
        let level = basin.iter().map(|&c| flow.level[c]).min().unwrap_or(0);
        let deepest = basin.iter().map(|&c| relief.height[c]).min().unwrap_or(0);
        if basin.len() >= LAKE_CELLS && level - deepest >= LAKE_DEPTH_MM {
            for &cell in &basin {
                lake[cell] = level;
            }
        }
    }
    lake
}

/// Champs lus par le sol (lot 3) et la végétation (lot 4), un nombre par case.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Fields {
    /// Cases drainées par celle-ci, elle comprise.
    pub drainage: Vec<i32>,
    /// Distance à la rivière ou au lac le plus proche, en centièmes de case (48 cm).
    pub river_distance: Vec<i32>,
    /// Distance à la crête la plus proche, même unité.
    pub ridge_distance: Vec<i32>,
    /// Humidité du relief, de 0 à 100 : fonds plats qui reçoivent beaucoup d'eau.
    pub wetness: Vec<i32>,
    /// Ensoleillement du versant, de 0 (à l'ombre) à 100 (face au soleil) ; 50 à plat.
    pub sunlight: Vec<i32>,
    /// Épaisseur d'éboulis, en millimètres.
    pub scree_mm: Vec<i32>,
}

pub fn fields(relief: &mut Relief, world: &Continents, waters: &Waters) -> Fields {
    let (height, land) = (&relief.height, &world.land);
    let drainage = waters.flow.gather(|_| 1);
    let river_distance = distance_to(|cell| {
        land[cell] && (waters.lake[cell] != DRY || waters.discharge[cell] >= RIVER_FLOW)
    });
    let is_ridge = |cell: usize| {
        if !INNER.contains(&cell) || !land[cell] || drainage[cell] > 2 {
            return false;
        }
        let mean = around(cell).iter().map(|&n| height[n] / 8).sum::<i32>();
        height[cell] - mean > 1_500
    };
    let ridge_distance = distance_to(is_ridge);
    let mut wetness = vec![0; CELLS];
    let mut sunlight = vec![50; CELLS];
    for cell in INNER {
        if !land[cell] {
            continue;
        }
        let sides = around(cell);
        let east = (height[sides[2]] - height[sides[1]]) / 2;
        let south = (height[sides[3]] - height[sides[0]]) / 2;
        let steep = (i64::from(east).pow(2) + i64::from(south).pow(2)).isqrt() as i32;
        // ln(a / tan β) en base 2, au seizième près.
        let ratio = i64::from(drainage[cell]) * 48_000 * 16 / i64::from(steep.max(480));
        wetness[cell] = (log2_16(ratio) * 100 / (16 * 16)).clamp(0, 100);
        // Face au soleil : au nord de l'équateur, un versant qui descend vers le sud.
        let hemisphere = if cell / COLUMNS < ROWS / 2 { 1 } else { -1 };
        sunlight[cell] = (50 - hemisphere * south / 560).clamp(0, 100);
    }
    Fields {
        drainage,
        river_distance,
        ridge_distance,
        wetness,
        sunlight,
        scree_mm: std::mem::take(&mut relief.scree),
    }
}

/// Logarithme en base 2, en seizièmes, interpolé entre les puissances.
fn log2_16(value: i64) -> i32 {
    let value = value.max(1);
    let whole = value.ilog2();
    let rest = ((value << 4) >> whole) - 16;
    whole as i32 * 16 + rest as i32
}
