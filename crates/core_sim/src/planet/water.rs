//! Lacs, rivières et champs qui en dépendent, sur le relief érodé.

use super::births::{Births, VENTS_RANK};
use super::climate::Weather;
use super::flow::{flood, Flow};
use super::grid::{around, disc, distance_to, gap, layered, CELLS, CELL_MM, COLUMNS, INNER, ROWS};
use super::relief::{Continents, Relief};
use super::shore::lowest_mm;
use super::view::Basin;
use crate::Rng;
use std::collections::BTreeMap;

/// Essais de lacs, et écart entre deux centres en cases.
const LAKE_TRIES: usize = 6_000;
const LAKE_SPACING: i32 = 19;
/// Demi-largeur, en cases, du lac qui donne son nom au Lac à Deux Eaux.
pub const NAMED_RADIUS: i32 = 4;
/// Rayon donné au lac rond de l'Anneau Muet ; l'eau en couvre six dixièmes.
const CRATER_RADIUS: i32 = 7;
/// Un creux plus petit ou moins profond que cela est comblé.
const LAKE_CELLS: usize = 4;
const LAKE_DEPTH_MM: i32 = 400;
/// Débit à partir duquel un cours d'eau est une rivière.
pub const RIVER_FLOW: i32 = 220;
/// Et à partir duquel il bâtit un delta.
const DELTA_FLOW: i32 = 4_000;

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

/// Place réservée au lac nommé, au lac rond et au cône des Cheminées : aucun chemin garanti n'y
/// passe.
pub fn reserved(births: &Births) -> Vec<usize> {
    let named = around_line(&births.lake, NAMED_RADIUS + 2).into_keys();
    let round = disc(births.crater, NAMED_RADIUS + 1).map(|(cell, _)| cell);
    let cone = disc(births.views[VENTS_RANK].1, 2).map(|(cell, _)| cell);
    let place = births.cells[VENTS_RANK];
    named
        .chain(round)
        .chain(cone.filter(|&cell| cell != place))
        .collect()
}

/// Creuse des cuvettes dans les terres humides et peu pentues. Rend celles du lac nommé et du lac
/// rond.
pub fn dig_lakes(
    relief: &mut Relief,
    world: &Continents,
    weather: &Weather,
    births: &Births,
    trails: &[i32],
    rng: &mut Rng,
) -> [Basin; 2] {
    let coast = distance_to(|cell| !world.land[cell]);
    let shape = layered(rng, &[(8, 60), (4, 40)]);
    let mut centers: Vec<usize> = Vec::new();
    let named = dig(relief, world, trails, &shape, &births.lake, NAMED_RADIUS);
    centers.extend(births.lake.iter().step_by(3));
    let round = vec![0; CELLS];
    let round = dig(
        relief,
        world,
        trails,
        &round,
        &[births.crater],
        CRATER_RADIUS,
    );
    centers.push(births.crater);
    rift_lakes(relief, world, births, trails, &shape, &mut centers, rng);
    for _ in 0..LAKE_TRIES {
        let center = rng.below((CELLS - 2 * COLUMNS) as u32) as usize + COLUMNS;
        let radius = 2 + rng.below(4) as i32 + rng.below(5) as i32;
        let far = |other: usize, least: i32| {
            let dx = super::grid::column_gap(center % COLUMNS, other % COLUMNS);
            let dy = (center / COLUMNS) as i32 - (other / COLUMNS) as i32;
            dx * dx + dy * dy >= least * least
        };
        // Des rives à peu près égales : un lac au flanc d'un versant aurait un mur au-dessus.
        let shores = disc(center, radius + 1).map(|(cell, _)| relief.height[cell]);
        let (low, high) = shores.fold((i32::MAX, 0), |(low, high), h| (low.min(h), high.max(h)));
        let fits = world.land[center]
            && coast[center] > (radius + 3) * 100
            && trails[center] > (radius + 4) * 100
            && weather.water[center] > 420
            && weather.temperature[center] > -70
            && high - low < 4_000 + radius * 3_500
            && births.cells.iter().all(|&place| far(place, radius + 6))
            && centers.iter().all(|&other| far(other, LAKE_SPACING));
        if fits {
            dig(relief, world, trails, &shape, &[center], radius);
            centers.push(center);
        }
    }
    [named, round]
}

/// De longs lacs étroits au fond des fossés, coupés de seuils.
fn rift_lakes(
    relief: &mut Relief,
    world: &Continents,
    births: &Births,
    trails: &[i32],
    shape: &[i32],
    centers: &mut Vec<usize>,
    rng: &mut Rng,
) {
    let clear = |cell: usize, radius: i32| {
        let near = |&place: &usize| gap(cell, place) < radius + 8;
        world.reach[cell] > (radius + 4) * CELL_MM
            && trails[cell] > (radius + 3) * 100
            && !births.cells.iter().chain(&births.lake).any(near)
    };
    for rift in &world.rifts {
        let mut from = rift.len() / 6;
        while from < rift.len() * 5 / 6 {
            let (long, radius) = (rng.range(16, 40) as usize, rng.range(2, 4));
            let spine = rift[from..].iter().take(long).copied();
            let spine: Vec<usize> = spine.take_while(|&cell| clear(cell, radius)).collect();
            if spine.len() > 8 {
                dig(relief, world, trails, shape, &spine, radius);
                centers.extend(spine.iter().step_by(6));
            }
            from += spine.len().max(4) + rng.range(12, 26) as usize;
        }
    }
}

/// Une cuvette sous le point le plus bas de son bord : elle tient l'eau quel que soit le relief.
/// Le fond reste au-dessus du niveau de la mer : une altitude négative veut toujours dire mer.
fn dig(
    relief: &mut Relief,
    world: &Continents,
    trails: &[i32],
    shape: &[i32],
    spine: &[usize],
    radius: i32,
) -> Basin {
    let inside = |cell: usize, far: i32| {
        let reach = (radius * 60 + radius * 75 * shape[cell] / 4_096).max(48);
        far * 4_096 <= reach * reach
    };
    let basin: Vec<(usize, i32)> = around_line(spine, radius + 3)
        .into_iter()
        .filter(|&(cell, far)| inside(cell, far) && world.land[cell] && trails[cell] > 150)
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
    // Le versant descend jusqu'à l'eau, de 5° à la rive à 22° à dix cases : un seuil bas au bord
    // d'un plateau laisserait sinon un puits aux murs droits.
    let shore = basin.iter().map(|&(cell, _)| cell);
    let shore: Vec<_> = shore.map(|cell| (cell / COLUMNS, cell % COLUMNS)).collect();
    for (cell, _) in around_line(spine, radius + 11) {
        if within(cell) || !world.land[cell] {
            continue;
        }
        let (row, column) = ((cell / COLUMNS) as i32, cell % COLUMNS);
        let gap = |&(r, c): &(usize, usize)| {
            let (dx, dy) = (super::grid::column_gap(column, c), row - r as i32);
            dx * dx + dy * dy
        };
        let far = shore.iter().map(gap).min().unwrap_or(0);
        let bank = 2_500 * (far * 10_000).isqrt() / 100 + 900 * far;
        relief.height[cell] = relief.height[cell].min(rim + bank);
    }
    Basin {
        cells: basin.into_iter().map(|(cell, _)| cell).collect(),
        rim,
    }
}

/// Cases à `radius` au plus d'une ligne, avec le carré de leur distance à elle.
pub fn around_line(line: &[usize], radius: i32) -> BTreeMap<usize, i32> {
    let mut near = BTreeMap::new();
    for (cell, far) in line.iter().flat_map(|&at| disc(at, radius)) {
        let least = near.entry(cell).or_insert(far);
        *least = far.min(*least);
    }
    near
}

/// Écoulement final : petits creux comblés, lacs gardés, lits creusés. L'eau descend partout.
pub fn settle_waters(
    relief: &mut Relief,
    world: &Continents,
    runoff: &[i32],
    trails: &[i32],
) -> Waters {
    let land = &world.land;
    let flow = flood(&relief.height, land);
    let lake = lakes(relief, &flow, land, trails);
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

/// Deltas : l'embouchure des plus grands cours d'eau, quand le pays y est bas. Centre et rayon en
/// cases.
pub fn deltas(
    world: &Continents,
    flow: &Flow,
    discharge: &[i32],
    height: &[i32],
) -> Vec<(usize, i32)> {
    let mouth = |&cell: &usize| {
        let out = world.land[cell] && !world.land[flow.receiver[cell] as usize];
        out && discharge[cell] > DELTA_FLOW
    };
    let mut mouths: Vec<usize> = INNER.filter(mouth).collect();
    mouths.sort_by_key(|&cell| std::cmp::Reverse((discharge[cell], cell)));
    let mut found: Vec<(usize, i32)> = Vec::new();
    for cell in mouths {
        let (mut low, mut all) = (0, 0);
        for (near, _) in disc(cell, 7).filter(|&(near, _)| world.land[near]) {
            all += 1;
            low += i32::from(height[near] < 14_000);
        }
        let apart = found.iter().all(|&(other, _)| gap(cell, other) > 40);
        if apart && low * 4 > all * 3 && found.len() < 14 {
            let radius = discharge[cell].isqrt() / 22;
            found.push((cell, radius.clamp(4, 9)));
        }
    }
    found
}

/// Creux assez grands et profonds : tout le creux prend le niveau de son seuil. Un creux où passe
/// un chemin garanti se comble : le chemin reste au sec.
fn lakes(relief: &Relief, flow: &Flow, land: &[bool], trails: &[i32]) -> Vec<i32> {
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
        let dry = basin.iter().all(|&c| trails[c] > 0);
        if dry && basin.len() >= LAKE_CELLS && level - deepest >= LAKE_DEPTH_MM {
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
    /// Dureté de la roche, de 0 à 1 024.
    pub hardness: Vec<i32>,
    /// Cours d'eau en forte pente dans la roche dure, loin des chemins : `walls.rs` y met une gorge.
    pub gorge: Vec<bool>,
    /// Distance au chemin garanti le plus proche, en centièmes de case.
    pub trail_distance: Vec<i32>,
}

/// Une gorge : pente du lit (mm par case), débit et dureté au moins.
const GORGE_DROP_MM: i32 = 3_500;
const GORGE_FLOW: i32 = 60;
const GORGE_ROCK: i32 = 560;

pub fn fields(
    relief: &mut Relief,
    world: &Continents,
    waters: &Waters,
    hardness: Vec<i32>,
    trail_distance: Vec<i32>,
) -> Fields {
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
    let gorge = (0..CELLS)
        .map(|cell| {
            land[cell]
                && waters.lake[cell] == DRY
                && waters.discharge[cell] >= GORGE_FLOW
                && hardness[cell] >= GORGE_ROCK
                && trail_distance[cell] > 200
                && height[cell] - height[waters.flow.receiver[cell] as usize] > GORGE_DROP_MM
        })
        .collect();
    Fields {
        drainage,
        river_distance,
        ridge_distance,
        wetness,
        sunlight,
        scree_mm: std::mem::take(&mut relief.scree),
        hardness,
        gorge,
        trail_distance,
    }
}

/// Logarithme en base 2, en seizièmes, interpolé entre les puissances.
fn log2_16(value: i64) -> i32 {
    let value = value.max(1);
    let whole = value.ilog2();
    let rest = ((value << 4) >> whole) - 16;
    whole as i32 * 16 + rest as i32
}
