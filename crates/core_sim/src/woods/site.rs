//! Un morceau de monde lu pour le semis : la carte autour de lui, ses hauteurs, ses parois.
//!
//! Longueurs en millimètres depuis le coin nord-ouest du morceau, vers l'est et vers le sud. Une
//! lecture ne dépend que de la place dans le monde, jamais du morceau : deux voisins qui regardent la
//! même plante la voient pareil.

use std::cell::RefCell;
use std::collections::BTreeMap;

use super::draw::ONE;
use crate::planet::grid::{disc, foot, unroll, CELL_MM, COLUMNS, FOOT_ONE, ROWS};
use crate::planet::height::{Ring, POINTS};
use crate::planet::{center_of, Biome, WallKind, Water, WorldMap, WIDTH_MM};

pub const SIDE_MM: i64 = Ring::Middle.side_mm();
const STEP_MM: i64 = Ring::Middle.step_mm();
const CELL: i64 = CELL_MM as i64;
/// Cases lues autour du morceau : plus que la marge du semis et le plus grand décalage de biome.
const APRON: i64 = 6;
const WIDE: i64 = SIDE_MM / CELL + 2 * APRON;
/// Portée où une paroi se cherche (mm) : le bruit du tracé, la face et son éboulis.
const WALL_REACH: i64 = 70_000;
/// Une face plus raide que cela (millièmes) est de la roche dressée : 53°.
const SHEER_PM: i64 = 1_350;
/// Hauteur au-dessus du lit d'une gorge (mm) où commence la rive.
const BANK_MM: i64 = 2_300;
/// Aucun pied plus bas que cela au-dessus de l'eau d'un lac (mm).
const SHORE_MM: i64 = 500;
/// Autour d'un gros tronc, le sol dépasse l'eau d'autant (mm).
const FOOT_MM: i64 = 150;
const _: () = assert!(ONE == FOOT_ONE);

/// Ce que la carte dit d'une case.
#[derive(Clone, Copy)]
pub struct Cell {
    pub biome: Biome,
    /// `ONE` dans une case de lac ou de rivière.
    pub water: i64,
    /// Part de toundra et de glace à deux cases à la ronde.
    pub cold: i64,
    /// Distances en centièmes de case, à l'eau douce et au chemin garanti.
    pub river: i64,
    pub trail: i64,
    /// Humidité du relief, de 0 à 100, puis température de 0 à 100, toutes deux × 16.
    pub wet: i64,
    pub warmth: i64,
}

/// Un bout de tracé de paroi, dans le repère du morceau.
struct Link {
    ends: [[i64; 2]; 2],
    /// Niveau du lit aux deux bouts, et demi-largeur ; `None` pour un escarpement.
    bed: Option<([i64; 2], i64)>,
}

/// Le sol sous une plante.
pub struct Stand {
    pub height: i64,
    /// Pente la plus forte autour du pied, en millièmes.
    pub slope: i64,
    /// Au pied d'une paroi, dans ses éboulis.
    pub scree: bool,
}

pub struct Site<'a> {
    pub left: i64,
    pub top: i64,
    cells: Vec<Cell>,
    /// Bouts de chemin garanti, d'une case à la suivante.
    trails: Vec<[[i64; 2]; 2]>,
    heights: Vec<i32>,
    /// Hauteur en millimètres d'un point du monde hors du morceau ; `x` peut sortir du tour.
    beyond: &'a dyn Fn(i64, i64) -> i32,
    /// Niveau de l'eau d'un lac (mm) en un point du monde (`planet::lakes`).
    lake: &'a dyn Fn(i64, i64) -> Option<i32>,
    /// Ce que `beyond` a déjà rendu, par point du pas moyen.
    outside: RefCell<BTreeMap<(i64, i64), i32>>,
    links: Vec<Link>,
    /// Rangs dans `links`, pour chaque case du morceau.
    near: Vec<Vec<u16>>,
}

/// Distance d'un point à un segment, et place du pied sur lui (en `ONE`).
fn to_segment(point: [i64; 2], ends: [[i64; 2]; 2]) -> (i64, i64) {
    let ([x, y], along) = foot(point, ends);
    ((x * x + y * y).isqrt(), along)
}

impl<'a> Site<'a> {
    /// `left` dans le tour du monde ; `heights` en mètres. `beyond` n'est appelé que près des parois.
    pub fn read(
        map: &WorldMap,
        left: i64,
        top: i64,
        heights: &[f32],
        beyond: &'a dyn Fn(i64, i64) -> i32,
        lake: &'a dyn Fn(i64, i64) -> Option<i32>,
    ) -> Site<'a> {
        let (first_column, first_row) = (left / CELL - APRON, top / CELL - APRON);
        let mut cells = Vec::with_capacity((WIDE * WIDE) as usize);
        for j in 0..WIDE {
            for i in 0..WIDE {
                let row = (first_row + j).clamp(0, ROWS as i64 - 1) as usize;
                let column = (first_column + i).rem_euclid(COLUMNS as i64) as usize;
                cells.push(read_cell(map, row * COLUMNS + column));
            }
        }
        let place = |cell: u32| {
            let at = center_of(cell as usize);
            [unroll(i64::from(at.x) - left), i64::from(at.y) - top]
        };
        let around =
            |at: [i64; 2], margin: i64| at.iter().all(|v| (-margin..=SIDE_MM + margin).contains(v));
        let trails = map
            .trails()
            .iter()
            .flat_map(|trail| trail.cells.windows(2))
            .map(|pair| [place(pair[0]), place(pair[1])])
            .filter(|ends| around(ends[0], APRON * CELL))
            .collect();
        let mut site = Site {
            left,
            top,
            cells,
            trails,
            heights: heights
                .iter()
                .map(|h| (h * 1_000.0).round() as i32)
                .collect(),
            beyond,
            lake,
            outside: RefCell::default(),
            links: Vec::new(),
            near: Vec::new(),
        };
        site.find_walls(map, around);
        site
    }

    fn find_walls(&mut self, map: &WorldMap, around: impl Fn([i64; 2], i64) -> bool) {
        for wall in map.walls() {
            for ends in wall.posts.windows(2) {
                let start = [unroll(ends[0].at[0] - self.left), ends[0].at[1] - self.top];
                if !around(start, 2 * WALL_REACH) {
                    continue;
                }
                let step = [0, 1].map(|axis| ends[1].at[axis] - ends[0].at[axis]);
                let shapes = [ends[0].shape, ends[1].shape];
                self.links.push(Link {
                    ends: [start, [start[0] + step[0], start[1] + step[1]]],
                    bed: (wall.kind == WallKind::Gorge)
                        .then(|| (shapes.map(|s| s.bed), shapes[0].half.max(shapes[1].half))),
                });
            }
        }
        let side = SIDE_MM / CELL;
        self.near = (0..side * side)
            .map(|cell| {
                let middle = [cell % side, cell / side].map(|k| k * CELL + CELL / 2);
                // Demi-diagonale d'une case : 34 m.
                (0..self.links.len())
                    .filter(|k| to_segment(middle, self.links[*k].ends).0 < WALL_REACH + 34_000)
                    .map(|k| k as u16)
                    .collect()
            })
            .collect();
    }

    /// Rien d'émergé ici : aucun semis à faire.
    pub fn drowned(&self, dry_mm: i64) -> bool {
        self.heights.iter().all(|h| i64::from(*h) < dry_mm)
    }

    /// Place dans le tour du monde, pour les bruits et les tirages.
    pub fn world(&self, x: i64, y: i64) -> (i64, i64) {
        (
            (self.left + x).rem_euclid(i64::from(WIDTH_MM)),
            (self.top + y).clamp(0, i64::from(crate::planet::DEPTH_MM)),
        )
    }

    fn cell(&self, column: i64, row: i64) -> &Cell {
        let inside = |k: i64| (k + APRON).clamp(0, WIDE - 1);
        &self.cells[(inside(row) * WIDE + inside(column)) as usize]
    }

    pub fn cells(&self) -> &[Cell] {
        &self.cells
    }

    pub fn cell_at(&self, x: i64, y: i64) -> &Cell {
        self.cell(x.div_euclid(CELL), y.div_euclid(CELL))
    }

    /// Les quatre cases autour d'un point, et leurs poids, dont la somme fait `ONE`.
    pub fn corners(&self, x: i64, y: i64) -> [(&Cell, i64); 4] {
        let (u, v) = (x - CELL / 2, y - CELL / 2);
        let (i, j) = (u.div_euclid(CELL), v.div_euclid(CELL));
        let part = |rest: i64| rest.rem_euclid(CELL) * ONE / CELL;
        let (tx, ty) = (part(u), part(v));
        let both = tx * ty / ONE;
        [
            (self.cell(i, j), ONE - tx - ty + both),
            (self.cell(i + 1, j), tx - both),
            (self.cell(i, j + 1), ty - both),
            (self.cell(i + 1, j + 1), both),
        ]
    }

    /// Distance au chemin garanti le plus proche (mm).
    pub fn trail_mm(&self, x: i64, y: i64) -> i64 {
        self.trails
            .iter()
            .map(|ends| to_segment([x, y], *ends).0)
            .min()
            .unwrap_or(i64::MAX)
    }

    /// Hauteur au point (i, j) du pas moyen, dans le morceau ou au-delà.
    fn point(&self, i: i64, j: i64) -> i64 {
        let side = POINTS as i64;
        if (0..side).contains(&i) && (0..side).contains(&j) {
            return i64::from(self.heights[(j * side + i) as usize]);
        }
        let read = || (self.beyond)(self.left + i * STEP_MM, self.top + j * STEP_MM);
        i64::from(*self.outside.borrow_mut().entry((i, j)).or_insert_with(read))
    }

    /// Les parois qui portent sur la case de ce point du morceau.
    pub fn near_walls(&self, x: i64, y: i64) -> &[u16] {
        &self.near[(y / CELL * (SIDE_MM / CELL) + x / CELL) as usize]
    }

    /// Pente au point (i, j), en millièmes. Au bord du morceau, d'un seul côté, sauf près d'une paroi
    /// (`walled`), où l'autre côté se lit au-delà.
    fn slope(&self, i: i64, j: i64, walled: bool) -> i64 {
        let last = POINTS as i64 - 1;
        let lean = |low: i64, high: i64, rise: i64| rise * 1_000 / ((high - low) * STEP_MM);
        let within = |k: i64| if walled { k } else { k.clamp(0, last) };
        let (west, east) = (within(i - 1), within(i + 1));
        let (north, south) = (within(j - 1), within(j + 1));
        let dx = lean(west, east, self.point(east, j) - self.point(west, j));
        let dy = lean(north, south, self.point(i, south) - self.point(i, north));
        (dx * dx + dy * dy).isqrt()
    }

    /// Hauteur du sol en un point, dans le morceau ou au-delà. Même triangle que le maillage et la
    /// collision (`world_ground.rs`, `on_triangle`).
    fn height(&self, x: i64, y: i64) -> i64 {
        let (i, j) = (x.div_euclid(STEP_MM), y.div_euclid(STEP_MM));
        let (u, v) = (x.rem_euclid(STEP_MM), y.rem_euclid(STEP_MM));
        let (right, down) = (self.point(i + 1, j), self.point(i, j + 1));
        if u + v <= STEP_MM {
            let near = self.point(i, j);
            near + ((right - near) * u + (down - near) * v) / STEP_MM
        } else {
            let far = self.point(i + 1, j + 1);
            far + ((down - far) * (STEP_MM - u) + (right - far) * (STEP_MM - v)) / STEP_MM
        }
    }

    /// De l'eau douce à `reach` mm du centre d'un tronc, dans l'une de huit directions : son pied
    /// déborderait sur elle. Le niveau d'une vasque ne se lit que jusqu'à 0,4 m de son bord :
    /// [`Self::stand`], qui ne regarde que le centre, n'écarte pas un gros tronc.
    pub fn floods(&self, x: i64, y: i64, reach: i64) -> bool {
        let slant = reach * 5 / 7;
        let ring = [
            (reach, 0),
            (slant, slant),
            (0, reach),
            (-slant, slant),
            (-reach, 0),
            (-slant, -slant),
            (0, -reach),
            (slant, -slant),
        ];
        ring.into_iter().any(|(dx, dy)| {
            let (x, y) = (x + dx, y + dy);
            let (wx, wy) = self.world(x, y);
            (self.lake)(wx, wy).is_some_and(|level| self.height(x, y) < i64::from(level) + FOOT_MM)
        })
    }

    /// Le sol au pied d'une plante du morceau ; `None` là où rien ne prend : eau, plage, lit d'une
    /// gorge, banc ou face d'une paroi.
    pub fn stand(&self, x: i64, y: i64, dry_mm: i64) -> Option<Stand> {
        let (i, j) = (x / STEP_MM, y / STEP_MM);
        let height = self.height(x, y);
        if height < dry_mm {
            return None;
        }
        let (wx, wy) = self.world(x, y);
        if (self.lake)(wx, wy).is_some_and(|level| height < i64::from(level) + SHORE_MM) {
            return None;
        }
        let near = self.near_walls(x, y);
        let walled = !near.is_empty();
        let slope = [(0, 0), (1, 0), (0, 1), (1, 1)]
            .map(|(di, dj)| self.slope(i + di, j + dj, walled))
            .into_iter()
            .max()
            .unwrap_or(0);
        let mut stand = Stand {
            height,
            slope,
            scree: false,
        };
        let mut close = false;
        for &rank in near {
            let link = &self.links[usize::from(rank)];
            let (far, along) = to_segment([x, y], link.ends);
            close |= far < WALL_REACH;
            if let Some(([from, to], half)) = link.bed {
                // Le tracé dessiné ondule de 20 m autour de celui de la carte : c'est la hauteur
                // au-dessus du lit qui dit si l'on est dedans.
                let bed = from + (to - from) * along / ONE;
                if far < half + 25_000 && height < bed + BANK_MM {
                    return None;
                }
            }
        }
        if close {
            let (above, below) = self.sheer(i, j);
            // De la roche dressée au-dessus et au-dessous : un banc de la paroi.
            if above <= 4 && below <= 4 {
                return None;
            }
            stand.scree = above <= 10;
        }
        Some(stand)
    }

    /// Distance, en pas, de la première roche dressée qui monte, puis qui descend ; 99 sinon.
    fn sheer(&self, i: i64, j: i64) -> (i64, i64) {
        let (mut above, mut below) = (99, 99);
        for (di, dj) in [
            (1, 0),
            (1, 1),
            (0, 1),
            (-1, 1),
            (-1, 0),
            (-1, -1),
            (0, -1),
            (1, -1),
        ] {
            let run = if di != 0 && dj != 0 { 2_121 } else { STEP_MM };
            let mut last = self.point(i, j);
            for k in 1..=10 {
                let next = self.point(i + di * k, j + dj * k);
                let rise = (next - last) * 1_000 / run;
                if rise > SHEER_PM {
                    above = above.min(k);
                } else if rise < -SHEER_PM {
                    below = below.min(k);
                }
                last = next;
            }
        }
        (above, below)
    }
}

fn read_cell(map: &WorldMap, cell: usize) -> Cell {
    let (biomes, waters, fields) = (map.biomes(), map.waters(), map.fields());
    let (mut cold, mut land) = (0, 0);
    for (near, _) in disc(cell, 2) {
        if waters[near] != Water::Sea {
            land += 1;
            cold += i64::from(matches!(biomes[near], Biome::Tundra | Biome::Ice));
        }
    }
    Cell {
        biome: biomes[cell],
        water: ONE * i64::from(matches!(waters[cell], Water::Lake | Water::River)),
        cold: cold * ONE / land.max(1),
        river: i64::from(fields.river_distance[cell].min(10_000)),
        trail: i64::from(fields.trail_distance[cell].min(10_000)),
        wet: i64::from(fields.wetness[cell]) * 16,
        warmth: i64::from(map.climate_at(center_of(cell)).temperature) * 16,
    }
}
