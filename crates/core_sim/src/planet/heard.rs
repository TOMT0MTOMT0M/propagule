//! Ce qu'on entend d'un point du monde, lu sur la carte (spec 024, règle 1).
//!
//! Fonction pure et en entiers. Presque tout est continu : un pas d'un mètre ne fait aucune marche,
//! ni au bord d'une case, ni au bord d'un biome. Deux exceptions, admises :
//!
//! - quand une autre rivière, ou un autre rivage, devient le plus fort, le **sens** peut sauter. La
//!   distance au rivage, elle, ne saute pas : c'est un minimum. Pour les rivières, c'est la **force**
//!   ([`river_force`]) qui ne saute pas ; `river_mm` et `river_flow` peuvent sauter ensemble, à
//!   force égale. Un volume tiré d'une autre formule que [`river_force`] ferait donc une marche ;
//! - `sea_way` se retourne quand on franchit le trait de côte, puisqu'il pointe vers lui.

use super::grid::{column_gap, foot, CELL_MM, COLUMNS, ROWS};
use super::height::shared_inlets;
use super::map::blend_at;
use super::{Water, WorldMap, DEPTH_MM, WIDTH_MM};
use crate::Vec2;

/// Portée des biomes (mm) : une case y pèse d'autant moins qu'elle est loin, plus rien au bout. Les
/// neuf dixièmes du poids viennent de moins de 180 m.
const AROUND_MM: i64 = 240_000;
/// Au-delà, ni mer ni rivière.
pub const SEA_REACH_MM: i32 = 900_000;
pub const RIVER_REACH_MM: i32 = 300_000;
/// La découpe fine du rivage (`height/inlets.rs`) est suivie en entier jusqu'à la première distance,
/// plus du tout après la seconde : elle ondule sur 130 m, et n'y ferait que trembler la distance.
const INLETS_HEARD: (i64, i64) = (100_000, 300_000);
/// Une bosse de tant de mm au-dessus de ses alentours est à mi-chemin entre la plaine et la crête.
const LIFT_MM: i64 = 4_000;
/// Une rivière ne gagne plus de force en deçà de cette distance : elle a une largeur.
const BANK_MM: i64 = 12_000;

const CELL: i64 = CELL_MM as i64;

/// Un sens est un vecteur (est, sud) de longueur 1 000 ; nul s'il n'y a rien, ou si l'on est dessus.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Heard {
    /// Part de chaque biome à la ronde, en millièmes, dans l'ordre de [`super::Biome::ALL`]. La somme
    /// fait 1 000. La mer compte comme la carte la note : littoral pour l'eau libre, glace pour la
    /// banquise.
    pub biomes: [u16; 12],
    /// Distance au trait de côte de la mer libre, d'où que l'on soit : à terre, sur la banquise ou à
    /// la nage. Une rive de banquise contre la terre est muette.
    pub sea_mm: Option<i32>,
    pub sea_way: [i32; 2],
    /// Distance au tracé de la rivière la plus forte à l'oreille. Un lac est muet.
    pub river_mm: Option<i32>,
    pub river_way: [i32; 2],
    /// Débit de cette rivière, dans l'unité de [`WorldMap::discharge`] ; 0 s'il n'y en a pas.
    pub river_flow: i32,
    /// Altitude des grandes formes, rivage découpé, négative sous la mer ; le détail du sol n'y est
    /// pas.
    pub altitude_mm: i32,
    /// Exposition au vent : 0 au fond d'une vallée, 500 en plaine et au large, 1 000 sur une crête.
    pub ridge: i32,
}

/// Force d'une rivière à l'oreille, sans unité : croît comme la racine du débit, décroît comme
/// l'inverse de la distance, et s'éteint sans marche au bout de [`RIVER_REACH_MM`].
///
/// `√débit × (1 − d / 300 m)² / (d + 12 m)`, à un facteur près.
pub fn river_force(flow: i32, mm: i32) -> i64 {
    let left = i64::from((RIVER_REACH_MM - mm).max(0));
    let loud = (i64::from(flow.max(0)) << 20).isqrt();
    loud * left / 1_000 * left / (i64::from(mm) + BANK_MM)
}

/// `at.x` peut dépasser un tour ; `at.y` est ramené dans le monde.
pub fn around(map: &WorldMap, at: Vec2) -> Heard {
    let at = Vec2 {
        x: at.x.rem_euclid(WIDTH_MM),
        y: at.y.clamp(0, DEPTH_MM),
    };
    let (biomes, ridge) = surroundings(map, at);
    let sea = sea(map, at);
    let river = river(map, at);
    Heard {
        biomes,
        sea_mm: sea.map(|to| length(to) as i32),
        sea_way: sea.map_or([0, 0], way),
        river_mm: river.map(|(mm, ..)| mm),
        river_way: river.map_or([0, 0], |(_, to, _)| way(to)),
        river_flow: river.map_or(0, |(.., flow)| flow),
        altitude_mm: shared_inlets().wide_mm(map, &mut Default::default(), at.x, at.y),
        ridge,
    }
}

fn length([x, y]: [i64; 2]) -> i64 {
    (x * x + y * y).isqrt()
}

fn way(to: [i64; 2]) -> [i32; 2] {
    // Au 1/1 024 de millimètre : juste aussi à quelques pas.
    let long = length(to.map(|v| v << 10)).max(1);
    to.map(|v| ((v << 10) * 1_000 / long) as i32)
}

/// Les cases à `reach` rangées et colonnes au plus, et leur centre vu du point (mm).
fn cells_near(at: Vec2, reach: i64) -> impl Iterator<Item = (usize, [i64; 2])> {
    let at = [i64::from(at.x), i64::from(at.y)];
    let [column, row] = at.map(|v| v / CELL);
    let rows = (row - reach).max(0)..=(row + reach).min(ROWS as i64 - 1);
    rows.flat_map(move |row| {
        (column - reach..=column + reach).map(move |column| {
            let cell = row as usize * COLUMNS + column.rem_euclid(COLUMNS as i64) as usize;
            let middle = [column, row].map(|k| k * CELL + CELL / 2);
            (cell, [middle[0] - at[0], middle[1] - at[1]])
        })
    })
}

/// Hauteur que le vent rencontre : l'eau est plate.
fn surface(map: &WorldMap, cell: usize) -> i32 {
    map.lake_level_mm(cell)
        .unwrap_or(map.altitudes_mm()[cell].max(0))
}

/// Parts des biomes, et exposition : la hauteur du point au-dessus de la moyenne des alentours.
fn surroundings(map: &WorldMap, at: Vec2) -> ([u16; 12], i32) {
    let mut weights = [0i64; 12];
    let (mut whole, mut heights) = (0, 0);
    for (cell, [x, y]) in cells_near(at, AROUND_MM / CELL + 1) {
        let left = AROUND_MM * AROUND_MM - x * x - y * y;
        if left > 0 {
            // Cloche (R² - d²)² : sans cassure au bout de la portée.
            let weight = (left >> 20) * (left >> 20);
            weights[map.biomes()[cell] as usize] += weight;
            whole += weight;
            heights += weight * i64::from(surface(map, cell));
        }
    }
    // Arrondir les sommes de proche en proche garde le total exact.
    let (mut sum, mut given) = (0, 0);
    let shares = weights.map(|weight| {
        sum += weight;
        let upto = (sum * 1_000 + whole / 2) / whole;
        let share = upto - given;
        given = upto;
        share as u16
    });
    let lift = i64::from(blend_at(at, &|cell| surface(map, cell))) - heights / whole;
    let ridge = 500 + 500 * lift / (lift.abs() + LIFT_MM);
    (shares, ridge as i32)
}

/// Du point au trait de côte le plus proche, s'il est à portée.
fn sea(map: &WorldMap, at: Vec2) -> Option<[i64; 2]> {
    let ear = [i64::from(at.x), i64::from(at.y)];
    let to = shoreline(map, ear)?;
    // Le sol fini lit la carte à côté du point : on écoute de là, d'autant plus que la côte est
    // proche.
    let (near, far) = INLETS_HEARD;
    let part = far - length(to).clamp(near, far);
    if part == 0 {
        return Some(to);
    }
    let shift = shared_inlets().shift(map, &mut Default::default(), (at.x, at.y), 0);
    let moved = [0, 1].map(|axis| ear[axis] + shift[axis] * part / (far - near));
    shoreline(map, moved)
}

/// La mer libre est à 0 ou dessous. La banquise est au-dessus ; un lac n'est jamais la mer.
fn level(map: &WorldMap, cell: usize) -> i64 {
    match map.waters()[cell] {
        Water::Lake => 1_000,
        _ => map.altitudes_mm()[cell].into(),
    }
}

/// Du point à la ligne d'altitude 0, tracée en segments dans chaque carré de quatre centres de cases.
/// Par anneaux de carrés, jusqu'à ce qu'aucun ne puisse être plus proche.
fn shoreline(map: &WorldMap, ear: [i64; 2]) -> Option<[i64; 2]> {
    let reach = i64::from(SEA_REACH_MM);
    let corner = ear.map(|v| (v - CELL / 2).div_euclid(CELL));
    let mut best: Option<(i64, [i64; 2])> = None;
    for ring in 0..=reach / CELL + 1 {
        let nearest = best.map_or(reach * reach, |(far, _)| far);
        if ring > 0 && ((ring - 1) * CELL).pow(2) >= nearest {
            break;
        }
        for dj in -ring..=ring {
            let step = if dj.abs() == ring { 1 } else { 2 * ring };
            for di in (-ring..=ring).step_by(step.max(1) as usize) {
                for ends in coast_in(map, [corner[0] + di, corner[1] + dj])
                    .into_iter()
                    .flatten()
                {
                    let (to, _) = foot(ear, ends);
                    let far = to[0] * to[0] + to[1] * to[1];
                    if far <= reach * reach && best.is_none_or(|(least, _)| far < least) {
                        best = Some((far, to));
                    }
                }
            }
        }
    }
    best.map(|(_, to)| to)
}

/// Bouts de côte dans le carré dont `i`, `j` est la case nord-ouest, déroulés comme elle.
fn coast_in(map: &WorldMap, [i, j]: [i64; 2]) -> [Option<[[i64; 2]; 2]>; 2] {
    if !(0..ROWS as i64 - 1).contains(&j) {
        return [None; 2];
    }
    let row = j as usize * COLUMNS;
    let west = i.rem_euclid(COLUMNS as i64) as usize;
    let east = if west + 1 == COLUMNS { 0 } else { west + 1 };
    // Dans le sens des aiguilles d'une montre depuis le nord-ouest.
    let cells = [west, east, east + COLUMNS, west + COLUMNS];
    let heights = &map.altitudes_mm()[row..][..2 * COLUMNS];
    // Le cas courant, loin de la côte : tout émerge.
    if cells.iter().all(|&cell| heights[cell] > 0) {
        return [None; 2];
    }
    let levels = cells.map(|cell| level(map, row + cell));
    let dry = levels.map(|level| level > 0);
    if dry == [dry[0]; 4] {
        return [None; 2];
    }
    let [left, top] = [i, j].map(|k| k * CELL + CELL / 2);
    let along = |from: usize, to: usize| levels[from] * CELL / (levels[from] - levels[to]);
    let crossing = |side: usize| {
        (dry[side] != dry[(side + 1) % 4]).then(|| match side {
            0 => [left + along(0, 1), top],
            1 => [left + CELL, top + along(1, 2)],
            2 => [left + along(3, 2), top + CELL],
            _ => [left, top + along(0, 3)],
        })
    };
    match [0, 1, 2, 3].map(crossing) {
        [Some(north), Some(east), Some(south), Some(west)] => {
            // Deux coins opposés au sec : le milieu du carré dit s'ils se touchent.
            let middle = levels.iter().sum::<i64>() > 0;
            if middle == dry[0] {
                [Some([north, east]), Some([south, west])]
            } else {
                [Some([west, north]), Some([east, south])]
            }
        }
        crossings => {
            let mut ends = crossings.into_iter().flatten();
            [ends.next().zip(ends.next()).map(|(a, b)| [a, b]), None]
        }
    }
}

/// La rivière la plus forte à l'oreille : distance, écart jusqu'à elle, débit.
fn river(map: &WorldMap, at: Vec2) -> Option<(i32, [i64; 2], i32)> {
    let reach = i64::from(RIVER_REACH_MM) / CELL + 2;
    let mut best = None;
    let mut most = 0;
    for (cell, from) in cells_near(at, reach) {
        if map.waters()[cell] != Water::River {
            continue;
        }
        let next = map.downstream(cell);
        let step = [
            i64::from(column_gap(cell % COLUMNS, next % COLUMNS)),
            (next / COLUMNS) as i64 - (cell / COLUMNS) as i64,
        ];
        // Arrivée dans un lac ou la mer, la rivière se tait au bord de la case.
        let long = if map.waters()[next] == Water::River {
            CELL
        } else {
            CELL / 2
        };
        let to_end = [from[0] + step[0] * long, from[1] + step[1] * long];
        let (to, _) = foot([0, 0], [from, to_end]);
        let mm = length(to);
        if mm < i64::from(RIVER_REACH_MM) {
            let flow = map.discharge(cell);
            let force = river_force(flow, mm as i32);
            if force > most {
                most = force;
                best = Some((mm as i32, to, flow));
            }
        }
    }
    best
}
