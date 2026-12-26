//! L'eau à boire du monde ouvert (spec 026, règles 7 et 8), lue sur la carte : lacs, rivières, mer.

use super::Water;
use crate::herds::apart;
use crate::planet::grid::{around, disc, foot, CELL_MM, COLUMNS, INNER, ROWS};
use crate::planet::height::Ground;
use crate::planet::{cell_at, center_of, Water as Cover, WorldMap, WIDTH_MM};
use crate::Vec2;
use std::collections::BTreeSet;

/// Quelles eaux douces comptent. Les rivières de la carte ne sont pas encore dessinées : tant qu'on
/// ne les voit pas, on n'y boit pas.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Fresh {
    Lakes,
    LakesAndRivers,
}

/// Demi-largeur d'une rivière autour de son tracé, de centre de case à centre de case. À remplacer
/// par le lit, quand il sera dessiné.
const RIVER_MM: i64 = 4_000;

/// Les eaux d'une planète. À lire une fois, au chargement ; tout le reste est pur.
#[derive(Clone, Debug)]
pub struct Springs {
    fresh: Fresh,
    /// Cases des lacs d'où ne sort aucune rivière : l'eau y dort, elle est croupie.
    foul: BTreeSet<usize>,
}

/// Le plus haut lac parmi cette case et ses huit voisines : sa case et son niveau (mm). La nappe
/// dessinée déborde de ses cases, d'où la prudence.
pub(super) fn lake_beside(map: &WorldMap, cell: usize) -> Option<(usize, i32)> {
    disc(cell, 2)
        .filter(|(_, far)| *far <= 2)
        .filter_map(|(near, _)| Some((near, map.lake_level_mm(near)?)))
        .max_by_key(|(_, level)| *level)
}

/// Une rivière de la carte passe-t-elle à `gap` mm au plus de ce point ? Moins d'une case.
pub(super) fn river_within(map: &WorldMap, at: Vec2, gap: i64) -> bool {
    disc(cell_at(at), 2)
        .filter(|(near, far)| *far <= 2 && map.waters()[*near] == Cover::River)
        .any(|(near, _)| length(to_river(map, near, at)) <= gap)
}

impl Springs {
    pub fn read(map: &WorldMap, fresh: Fresh) -> Self {
        let (mut seen, mut foul) = (BTreeSet::new(), BTreeSet::new());
        for start in INNER {
            let Some(level) = map.lake_level_mm(start) else {
                continue;
            };
            if !seen.insert(start) {
                continue;
            }
            // Une nappe d'un seul tenant, et tout ce où ses cases s'écoulent.
            let (mut lake, mut next, mut runs) = (vec![start], 0, false);
            while let Some(&cell) = lake.get(next) {
                next += 1;
                let out = map.downstream(cell);
                runs |= map.lake_level_mm(out) != Some(level) && map.waters()[out] != Cover::Land;
                for near in around(cell) {
                    if map.lake_level_mm(near) == Some(level) && seen.insert(near) {
                        lake.push(near);
                    }
                }
            }
            if !runs {
                foul.extend(lake);
            }
        }
        Self { fresh, foul }
    }

    /// L'eau à portée de bouche d'un corps posé là, pour [`super::Senses::water`] : sous lui ou à
    /// `reach` mm autour de lui ([`crate::vitals::Body::mouth_reach`]) ; la douce d'abord, puis la
    /// croupie, puis la mer. Loin de toute eau de la carte, ne lit pas le sol ; près d'elle, neuf
    /// hauteurs.
    pub fn at_hand(&self, ground: &Ground<WorldMap>, at: Vec2, reach: i32) -> Option<Water> {
        let ring = (0..8u16).map(|k| Vec2 { x: reach, y: 0 }.rotated(k * 8_192));
        std::iter::once(Vec2::default())
            .chain(ring)
            .filter_map(|by| {
                let x = i64::from(at.x) + i64::from(by.x);
                self.under(ground, x, at.y + by.y)
            })
            .min_by_key(|water| match water {
                Water::Fresh => 0,
                Water::Foul => 1,
                Water::Salt => 2,
            })
    }

    fn under(&self, ground: &Ground<WorldMap>, x: i64, y: i32) -> Option<Water> {
        let map = ground.map();
        let at = Vec2 {
            x: x.rem_euclid(i64::from(WIDTH_MM)) as i32,
            y,
        };
        let cell = cell_at(at);
        if self.fresh == Fresh::LakesAndRivers && river_within(map, at, RIVER_MM) {
            return Some(Water::Fresh);
        }
        // Sous la banquise, l'eau ne s'atteint pas.
        let open = |near: usize| map.waters()[near] == Cover::Sea && map.altitudes_mm()[near] <= 0;
        let sea = disc(cell, 2).any(|(near, far)| far <= 2 && open(near));
        let lake = lake_beside(map, cell);
        if lake.is_none() && !sea {
            return None;
        }
        let height = ground.height_mm(i64::from(at.x), i64::from(at.y));
        if height < 0 && open(cell) {
            return Some(Water::Salt);
        }
        match lake {
            Some((lake, level)) if height < level && self.foul.contains(&lake) => Some(Water::Foul),
            Some((_, level)) if height < level => Some(Water::Fresh),
            _ => (height < 0 && sea).then_some(Water::Salt),
        }
    }

    /// Une case de rivière où l'on boit.
    fn runs(&self, map: &WorldMap, cell: usize) -> bool {
        self.fresh == Fresh::LakesAndRivers && map.waters()[cell] == Cover::River
    }

    /// L'eau douce la plus proche à `limit` mm au plus : sa distance à vol d'oiseau (mm), et sa
    /// place, le centre d'une case de lac ou un point du tracé d'une rivière. L'eau croupie ne compte
    /// pas. Ne lit que la carte.
    pub fn nearest(&self, map: &WorldMap, at: Vec2, limit: i32) -> Option<(i32, Vec2)> {
        let cell = cell_at(at);
        let (column, row) = ((cell % COLUMNS) as i32, (cell / COLUMNS) as i32);
        let span = limit / CELL_MM + 2;
        let mut best: Option<(i64, [i64; 2])> = None;
        for j in (row - span).max(0)..=(row + span).min(ROWS as i32 - 1) {
            for i in column - span..=column + span {
                let near = j as usize * COLUMNS + i.rem_euclid(COLUMNS as i32) as usize;
                let by = if map.waters()[near] == Cover::Lake && !self.foul.contains(&near) {
                    let by = apart(at, center_of(near));
                    [i64::from(by.x), i64::from(by.y)]
                } else if self.runs(map, near) {
                    to_river(map, near, at)
                } else {
                    continue;
                };
                let far = length(by);
                if far <= i64::from(limit) && best.is_none_or(|(least, _)| far < least) {
                    best = Some((far, by));
                }
            }
        }
        best.map(|(far, [x, y])| {
            let place = Vec2 {
                x: (i64::from(at.x) + x).rem_euclid(i64::from(WIDTH_MM)) as i32,
                y: at.y + y as i32,
            };
            (far as i32, place)
        })
    }
}

/// D'un point au plus proche du tracé d'une rivière, de cette case à la suivante (mm).
fn to_river(map: &WorldMap, cell: usize, at: Vec2) -> [i64; 2] {
    let from = |cell: usize| {
        let by = apart(at, center_of(cell));
        [i64::from(by.x), i64::from(by.y)]
    };
    foot([0, 0], [from(cell), from(map.downstream(cell))]).0
}

fn length([x, y]: [i64; 2]) -> i64 {
    (x * x + y * y).isqrt()
}
