//! Les parois : où elles passent, quelle hauteur, quel type (spec 017, règle 13 bis).
//!
//! La carte à 48 m ne porte pas une paroi : elle en rend le tracé, une ligne brisée au pas de 10 m
//! environ, et `height/wall.rs` la dresse au mètre. Une paroi n'ajoute pas de hauteur au pays : elle
//! rassemble en un mur la descente que le versant fait déjà sur `SPREAD_MM` de chaque côté. Sa
//! hauteur vient donc du relief, et l'eau n'est jamais barrée.
//!
//! Deux types : l'escarpement, là où une roche dure domine une roche tendre, et la gorge, le long
//! d'une rivière raide en roche dure ([`super::Fields::gorge`]).

use super::biome::Biome;
use super::grid::{disc, distance_to, CELLS, CELL_MM, COLUMNS, INNER, ROWS};
use super::height::Ground;
use super::map::{Water, WorldMap};
use super::places::cell_at;
use super::{DEPTH_MM, WIDTH_MM};
use crate::slope::path::LIMIT_PM;
use crate::{Rng, Vec2};

/// Portée d'une paroi de chaque côté de son tracé : le versant s'y adoucit d'autant.
pub const SPREAD_MM: i64 = 120_000;
/// Même portée au-dessus d'une gorge, comptée depuis sa lèvre.
pub const GORGE_SPREAD_MM: i64 = 150_000;
/// Largeur au plus d'une demi-gorge, de l'eau à la lèvre.
const GORGE_SIDE_MM: i64 = 45_000;
/// Les formes de deux points du tracé se mêlent quand leurs distances diffèrent de moins que cela.
const BLEND_MM: i64 = 16_000;
/// Écart au plus que le bruit de `height/wall.rs` donne au tracé.
pub const WANDER_MM: i64 = 20_000;

/// Hauteur d'un escarpement (mm), au moins et au plus.
const SCARP_MM: (i64, i64) = (8_000, 30_000);
/// Pente du versant (millièmes) au-delà de laquelle aucun escarpement ne se pose : 26°.
const SCARP_LEAN: i64 = 490;
/// Longueur d'un escarpement (mm).
const SCARP_LONG: (i64, i64) = (240_000, 800_000);
/// Duretés dont la ligne porte un escarpement : le bord des bancs durs.
const LEDGES: [i32; 5] = [512, 260, 780, 390, 640];
/// Ce qu'une gorge ajoute à la rive (mm), au moins et au plus.
const GORGE_MM: (i64, i64) = (7_000, 44_000);
/// Une gorge fait au moins tant de cases, et saute les trous plus courts que cela.
const GORGE_CELLS: u32 = 4;
const GORGE_GAP: u32 = 2;
/// Pas des tracés avant lissage (mm).
const PACE_MM: i64 = 40_000;
/// Une brèche tous les tant de millimètres, de demi-largeur plate `BREACH_MM` ; la paroi y remonte
/// de `BREACH_PM` millièmes.
const BREACHES: (i64, i64) = (160_000, 340_000);
const BREACH_MM: i64 = 27_000;
const BREACH_PM: i64 = 800;
/// Distances à garder, en centièmes de case : chemin garanti, mer ou lac.
const FROM_TRAIL: i32 = 260;
const FROM_WATER: i32 = 500;
/// Et en cases : lieu de naissance, autre paroi.
const FROM_PLACE: i32 = 9;
const FROM_GORGE: i32 = 8;
const FROM_SCARP: i32 = 6;
/// Un escarpement s'ouvre là où passe un cours d'eau de ce débit.
const STREAM: i32 = 60;
/// On doit pouvoir longer une paroi jusqu'à sa brèche. Où le sol fini se relit de chaque côté (mm),
/// et part des lectures (millièmes) au-delà de 40° que l'on admet, sur 160 m de part et d'autre.
const BESIDE_MM: [i64; 2] = [40_000, 60_000];
const SCARP_GULLIED: i64 = 250;
const GORGE_GULLIED: i64 = 400;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
#[repr(u8)]
pub enum WallKind {
    /// Le pays haut est à droite du tracé (au sud quand on va vers l'est).
    Scarp,
    /// Le tracé suit l'eau, de l'amont vers l'aval.
    Gorge,
}

/// Ce que porte un point du tracé. Tout est en millimètres, sauf mention.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Shape {
    /// Hauteur de la paroi à gauche et à droite ; égales pour un escarpement.
    pub raise: [i64; 2],
    /// Escarpement : pente du versant en travers, en millièmes.
    pub lean: i64,
    /// Gorge : niveau du lit, toujours plus bas vers l'aval, et demi-largeur du fond.
    pub bed: i64,
    /// Un bruit la fait varier au sol : de 8 à 25 m de large en tout.
    pub half: i64,
    /// En millièmes : part de roche nue, 0 dans une brèche ; part de la forme, 0 aux deux bouts.
    pub firm: i64,
    pub hold: i64,
}

impl Shape {
    fn add(&mut self, other: &Shape, weight: i64) {
        for side in 0..2 {
            self.raise[side] += other.raise[side] * weight;
        }
        self.lean += other.lean * weight;
        self.bed += other.bed * weight;
        self.half += other.half * weight;
        self.firm += other.firm * weight;
        self.hold += other.hold * weight;
    }

    fn over(self, whole: i64) -> Shape {
        Shape {
            raise: self.raise.map(|v| v / whole),
            lean: self.lean / whole,
            bed: self.bed.div_euclid(whole),
            half: self.half / whole,
            firm: self.firm / whole,
            hold: self.hold / whole,
        }
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Post {
    /// Est, sud, en millimètres. L'est se déroule au-delà de la couture.
    pub at: [i64; 2],
    pub shape: Shape,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Wall {
    pub kind: WallKind,
    pub posts: Vec<Post>,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
struct Link {
    kind: WallKind,
    ends: [Post; 2],
}

/// Les parois d'un monde, et pour chaque case les bouts de tracé qui la touchent.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct Walls {
    walls: Vec<Wall>,
    links: Vec<Link>,
    /// `near[first[cell]..first[cell + 1]]` : rangs dans `links`.
    first: Vec<u32>,
    near: Vec<u32>,
}

/// Longueurs de lecture : 1/256 de millimètre.
pub const Q: u32 = 8;

/// La paroi vue d'un point.
pub struct Sight {
    pub kind: WallKind,
    /// Distance au tracé, en 1/256 de millimètre, positive à droite.
    pub far: i64,
    /// Formes voisines mêlées, longueurs en 1/256 de millimètre.
    pub shape: Shape,
}

/// Place de travail de [`Walls::sight`], gardée d'un point à l'autre pour ne rien allouer. Ce
/// qu'elle contient n'influence jamais le résultat.
#[derive(Default)]
pub struct Reads {
    /// Par bout de la case : carré de la distance à son milieu, et sa demi-longueur au plus.
    middles: Vec<(i64, i64)>,
    /// Par bout retenu : distance, place dessus en 2^20, rang.
    kept: Vec<(i64, i64, u32)>,
}

impl Walls {
    pub fn all(&self) -> &[Wall] {
        &self.walls
    }

    /// Une paroi porte-t-elle jusqu'à cette case ?
    pub fn touch(&self, cell: usize) -> bool {
        !self.first.is_empty() && self.first[cell] < self.first[cell + 1]
    }

    /// La paroi vue du point `at` (1/256 de millimètre), à `WANDER_MM` au plus de la case `cell`.
    ///
    /// Un bout plus loin que le plus proche de `BLEND_MM` ne compte pas : un premier passage, sans
    /// racine ni division, écarte ceux dont c'est sûr ; les autres gardent leur ordre.
    pub fn sight(&self, cell: usize, at: [i64; 2], reads: &mut Reads) -> Option<Sight> {
        let near = &self.near[self.first[cell] as usize..self.first[cell + 1] as usize];
        let turn = i64::from(WIDTH_MM) << Q;
        reads.middles.clear();
        reads.kept.clear();
        let mut closest = i64::MAX;
        for &rank in near {
            let [a, b] = self.links[rank as usize].ends.map(|post| post.at);
            // Le milieu tombe juste : `Q` vaut plus que 1.
            let middle = |axis: usize| (a[axis] + b[axis]) << (Q - 1);
            let dx = (at[0] - middle(0) + turn / 2).rem_euclid(turn) - turn / 2;
            let dy = at[1] - middle(1);
            let square = dx * dx + dy * dy;
            closest = closest.min(square);
            let (ex, ey) = ((b[0] - a[0]).abs() << Q, (b[1] - a[1]).abs() << Q);
            // Au moins la moitié de l'hypoténuse : grand côté, plus la moitié du petit.
            reads
                .middles
                .push((square, (ex.max(ey) + ex.min(ey) / 2 + 1) / 2));
        }
        // Le plus proche n'est pas plus loin que ce milieu ; un centimètre couvre les arrondis.
        let most = closest.isqrt() + ((BLEND_MM + 10) << Q);
        let mut best = (i64::MAX, 0, WallKind::Scarp);
        for (&rank, &(square, half)) in near.iter().zip(&reads.middles) {
            if square > (most + half) * (most + half) {
                continue;
            }
            let link = &self.links[rank as usize];
            let [a, b] = link.ends.map(|post| post.at.map(|v| v << Q));
            let (ex, ey) = (b[0] - a[0], b[1] - a[1]);
            let px = (at[0] - a[0] + turn / 2).rem_euclid(turn) - turn / 2;
            let py = at[1] - a[1];
            // Place sur le bout, en 2^20.
            let along = (px * ex + py * ey) / ((ex * ex + ey * ey) >> 20).max(1);
            let along = along.clamp(0, 1 << 20);
            let (rx, ry) = (px - ((ex * along) >> 20), py - ((ey * along) >> 20));
            let far = (rx * rx + ry * ry).isqrt();
            if far < best.0 {
                let side = if ex * py - ey * px >= 0 { 1 } else { -1 };
                best = (far, side, link.kind);
            }
            reads.kept.push((far, along, rank));
        }
        let (nearest, side, kind) = best;
        if nearest == i64::MAX {
            return None;
        }
        // Mêler les voisins, plutôt que prendre le plus proche : aucune marche là où deux bouts du
        // tracé sont à égale distance.
        let (mut shape, mut whole) = (Shape::default(), 0);
        for &(far, along, rank) in &reads.kept {
            let left = (BLEND_MM << Q) - (far - nearest);
            if left <= 0 {
                continue;
            }
            let link = &self.links[rank as usize];
            let weight = ((left >> 4) * (left >> 4)) >> 14;
            shape.add(&link.ends[0].shape, (weight * ((1 << 20) - along)) >> 12);
            shape.add(&link.ends[1].shape, (weight * along) >> 12);
            whole += weight;
        }
        // Les deux parts pèsent 2^8 : le quotient rend les longueurs en 1/256 de millimètre.
        let mut shape = shape.over(whole);
        shape.firm >>= Q;
        shape.hold >>= Q;
        Some(Sight {
            kind,
            far: nearest * side,
            shape,
        })
    }

    /// [`Walls::sight`] d'avant le 26/12/2026, mot pour mot : témoin des tests.
    #[cfg(test)]
    pub fn sight_before(&self, cell: usize, at: [i64; 2]) -> Option<Sight> {
        let range = self.first[cell] as usize..self.first[cell + 1] as usize;
        let turn = i64::from(WIDTH_MM) << Q;
        let mut reads = Vec::with_capacity(range.len());
        let mut best = (i64::MAX, 0, WallKind::Scarp);
        for &rank in &self.near[range] {
            let link = &self.links[rank as usize];
            let [a, b] = link.ends.map(|post| post.at.map(|v| v << Q));
            let (ex, ey) = (b[0] - a[0], b[1] - a[1]);
            let px = (at[0] - a[0] + turn / 2).rem_euclid(turn) - turn / 2;
            let py = at[1] - a[1];
            // Place sur le bout, en 2^20.
            let along = (px * ex + py * ey) / ((ex * ex + ey * ey) >> 20).max(1);
            let along = along.clamp(0, 1 << 20);
            let (rx, ry) = (px - ((ex * along) >> 20), py - ((ey * along) >> 20));
            let far = (rx * rx + ry * ry).isqrt();
            if far < best.0 {
                let side = if ex * py - ey * px >= 0 { 1 } else { -1 };
                best = (far, side, link.kind);
            }
            reads.push((far, along, link));
        }
        let (nearest, side, kind) = best;
        if nearest == i64::MAX {
            return None;
        }
        // Mêler les voisins, plutôt que prendre le plus proche : aucune marche là où deux bouts du
        // tracé sont à égale distance.
        let (mut shape, mut whole) = (Shape::default(), 0);
        for (far, along, link) in reads {
            let left = (BLEND_MM << Q) - (far - nearest);
            if left <= 0 {
                continue;
            }
            let weight = ((left >> 4) * (left >> 4)) >> 14;
            shape.add(&link.ends[0].shape, (weight * ((1 << 20) - along)) >> 12);
            shape.add(&link.ends[1].shape, (weight * along) >> 12);
            whole += weight;
        }
        // Les deux parts pèsent 2^8 : le quotient rend les longueurs en 1/256 de millimètre.
        let mut shape = shape.over(whole);
        shape.firm >>= Q;
        shape.hold >>= Q;
        Some(Sight {
            kind,
            far: nearest * side,
            shape,
        })
    }

    /// Les parois de la carte. `rng` : le tirage de cette seule étape.
    pub(super) fn place(map: &WorldMap, rng: &mut Rng) -> Walls {
        let mut taken = vec![false; CELLS];
        for &place in map.birth_cells() {
            disc(place, FROM_PLACE).for_each(|(cell, _)| taken[cell] = true);
        }
        let mut walls = Vec::new();
        // Aucune paroi n'est encore dressée : c'est le sol raviné, nu.
        let ground = Ground::new(map.seed(), map);
        gorges(map, &ground, rng, &mut taken, &mut walls);
        scarps(map, &ground, rng, &mut taken, &mut walls);
        Walls::index(walls)
    }

    fn index(walls: Vec<Wall>) -> Walls {
        let mut links = Vec::new();
        let mut pairs: Vec<(u32, u32)> = Vec::new();
        for wall in &walls {
            let reach = BLEND_MM
                + WANDER_MM
                + match wall.kind {
                    WallKind::Scarp => SPREAD_MM,
                    WallKind::Gorge => GORGE_SPREAD_MM + GORGE_SIDE_MM,
                };
            for ends in wall.posts.windows(2) {
                let cell = i64::from(CELL_MM);
                let span = |axis: usize| {
                    let (a, b) = (ends[0].at[axis], ends[1].at[axis]);
                    (a.min(b) - reach).div_euclid(cell)..=(a.max(b) + reach).div_euclid(cell)
                };
                for row in span(1).filter(|row| (0..ROWS as i64).contains(row)) {
                    for column in span(0) {
                        // Écarter les coins du rectangle : distance du centre au premier bout.
                        let dx = column * cell + cell / 2 - ends[0].at[0];
                        let dy = row * cell + cell / 2 - ends[0].at[1];
                        let most = reach + cell + PACE_MM;
                        if dx * dx + dy * dy <= most * most {
                            let column = column.rem_euclid(COLUMNS as i64);
                            let at = row * COLUMNS as i64 + column;
                            pairs.push((at as u32, links.len() as u32));
                        }
                    }
                }
                links.push(Link {
                    kind: wall.kind,
                    ends: [ends[0], ends[1]],
                });
            }
        }
        pairs.sort_unstable();
        let mut first = vec![0u32; CELLS + 1];
        pairs
            .iter()
            .for_each(|&(cell, _)| first[cell as usize + 1] += 1);
        for cell in 0..CELLS {
            first[cell + 1] += first[cell];
        }
        Walls {
            walls,
            links,
            first,
            near: pairs.into_iter().map(|(_, link)| link).collect(),
        }
    }
}

fn altitude(map: &WorldMap, [x, y]: [i64; 2]) -> i64 {
    map.altitude_mm(point([x, y])).max(0).into()
}

fn point([x, y]: [i64; 2]) -> Vec2 {
    Vec2 {
        x: x.rem_euclid(i64::from(WIDTH_MM)) as i32,
        y: y.clamp(0, i64::from(DEPTH_MM) - 1) as i32,
    }
}

fn cell_of(at: [i64; 2]) -> usize {
    cell_at(point(at))
}

fn gap(a: [i64; 2], b: [i64; 2]) -> i64 {
    let (dx, dy) = (b[0] - a[0], b[1] - a[1]);
    (dx * dx + dy * dy).isqrt()
}

/// Le point à `far` millimètres à droite du tracé, au rang `k`.
fn beside(line: &[[i64; 2]], k: usize, far: i64) -> [i64; 2] {
    let (a, b) = (line[k.saturating_sub(2)], line[(k + 2).min(line.len() - 1)]);
    let long = gap(a, b).max(1);
    let [x, y] = line[k];
    [
        x - (b[1] - a[1]) * far / long,
        y + (b[0] - a[0]) * far / long,
    ]
}

/// Pente du versant en travers du tracé, en millièmes, positive si la droite est plus haute.
fn lean(map: &WorldMap, line: &[[i64; 2]], k: usize) -> i64 {
    let half = i64::from(CELL_MM) / 2;
    let rise = altitude(map, beside(line, k, half)) - altitude(map, beside(line, k, -half));
    rise * 1_000 / (2 * half)
}

/// Part des lectures trop raides pour un marcheur, en millièmes, de chaque côté du tracé.
fn gullied(ground: &Ground<&WorldMap>, line: &[[i64; 2]], k: usize) -> [i64; 2] {
    const REACH: i64 = 1_500;
    let steep = |[x, y]: [i64; 2]| {
        let height = |x: i64, y: i64| i64::from(ground.height_mm(x, y));
        let east = height(x + REACH, y) - height(x - REACH, y);
        let south = height(x, y + REACH) - height(x, y - REACH);
        (east * east + south * south).isqrt() * 1_000 > LIMIT_PM * 2 * REACH
    };
    [-1, 1].map(|side| {
        let over = BESIDE_MM.map(|far| i64::from(steep(beside(line, k, side * far))));
        over.iter().sum::<i64>() * 1_000 / over.len() as i64
    })
}

/// La même ligne, un point tous les `PACE_MM` ; le dernier point est gardé.
fn paced(line: &[[i64; 2]]) -> Vec<[i64; 2]> {
    let mut out = vec![line[0]];
    let mut left = PACE_MM;
    for pair in line.windows(2) {
        let long = gap(pair[0], pair[1]);
        let mut gone = left;
        while gone <= long {
            let at = |k: usize| pair[0][k] + (pair[1][k] - pair[0][k]) * gone / long;
            out.push([at(0), at(1)]);
            gone += PACE_MM;
        }
        left = gone - long;
    }
    let last = line[line.len() - 1];
    if gap(out[out.len() - 1], last) > PACE_MM / 4 {
        out.push(last);
    }
    out
}

/// Coins coupés deux fois (Chaikin, 1974) : une courbe lisse au pas de 10 m, mêmes bouts.
fn rounded(mut line: Vec<[i64; 2]>) -> Vec<[i64; 2]> {
    for _ in 0..2 {
        let mut out = vec![line[0]];
        for pair in line.windows(2) {
            let at = |k: usize, part: i64| (pair[0][k] * (4 - part) + pair[1][k] * part) / 4;
            out.push([at(0, 1), at(1, 1)]);
            out.push([at(0, 3), at(1, 3)]);
        }
        out.push(line[line.len() - 1]);
        line = out;
    }
    line
}

/// Distance de chaque point au bout ou à la brèche les plus proches, moins le plat de la brèche.
/// La brèche s'ouvre là où le versant est le plus doux.
fn breaches(map: &WorldMap, line: &[[i64; 2]]) -> Vec<i64> {
    let mut gone = vec![0];
    for pair in line.windows(2) {
        gone.push(gone[gone.len() - 1] + gap(pair[0], pair[1]));
    }
    let long = gone[gone.len() - 1];
    let steep = |k: usize| {
        let cut: Vec<i64> = (-3..=3)
            .map(|step| altitude(map, beside(line, k, step * 24_000)))
            .collect();
        cut.windows(2).map(|w| (w[1] - w[0]).abs()).max()
    };
    let mut gaps = vec![0];
    loop {
        let last = gaps[gaps.len() - 1];
        // Un bout trop court ne serait qu'un moignon.
        let most = (last + BREACHES.1).min(long - BREACHES.0 * 3 / 4);
        let place = (0..line.len())
            .filter(|&k| (last + BREACHES.0..=most).contains(&gone[k]))
            .min_by_key(|&k| (steep(k), k));
        match place {
            Some(k) => gaps.push(gone[k]),
            None => break,
        }
    }
    gaps.push(long);
    let least = |&at: &i64| gaps.iter().map(|g| (g - at).abs()).min().unwrap_or(0);
    gone.iter()
        .map(|at| (least(at) - BREACH_MM).max(0))
        .collect()
}

/// Part de la forme au rang `k` : 0 aux deux bouts, entière au quatrième point.
fn ends(k: usize, count: usize) -> i64 {
    (k.min(count - 1 - k) as i64 * 250).min(1_000)
}

/// Moyenne glissante sur `reach` points de chaque côté.
fn eased(values: &[i64], reach: usize) -> Vec<i64> {
    (0..values.len())
        .map(|k| {
            let near = &values[k.saturating_sub(reach)..(k + reach + 1).min(values.len())];
            near.iter().sum::<i64>() / near.len() as i64
        })
        .collect()
}

fn claim(taken: &mut [bool], line: &[[i64; 2]], radius: i32) {
    for &at in line.iter().step_by(4) {
        disc(cell_of(at), radius).for_each(|(cell, _)| taken[cell] = true);
    }
}

/// Les tronçons de rivière raides en roche dure, du plus long au plus court.
fn gorges(
    map: &WorldMap,
    ground: &Ground<&WorldMap>,
    rng: &mut Rng,
    taken: &mut [bool],
    walls: &mut Vec<Wall>,
) {
    let fields = map.fields();
    let mut order: Vec<u32> = INNER
        .map(|cell| cell as u32)
        .filter(|&cell| map.waters()[cell as usize] != Water::Sea)
        .collect();
    // De l'amont vers l'aval : l'eau descend toujours.
    order
        .sort_unstable_by_key(|&cell| (std::cmp::Reverse(map.altitudes_mm()[cell as usize]), cell));
    // Longueur du tronçon qui finit ici, trous depuis la dernière case de gorge, case d'amont.
    let mut run = vec![(0u32, 0u32, u32::MAX); CELLS];
    let mut ends = Vec::new();
    for &cell in &order {
        let cell = cell as usize;
        let (mut long, mut holes, _) = run[cell];
        if map.waters()[cell] == Water::Lake {
            continue;
        }
        // Dans la glace, les parois sont celles d'une auge : un autre outil.
        if fields.gorge[cell] && map.biomes()[cell] != Biome::Ice {
            holes = 0;
        } else if long == 0 || holes == GORGE_GAP {
            continue;
        } else {
            holes += 1;
        }
        long += 1;
        run[cell].0 = long;
        run[cell].1 = holes;
        if holes == 0 && long >= GORGE_CELLS {
            ends.push((long, cell));
        }
        let below = map.downstream(cell);
        if below != cell && long > run[below].0 {
            run[below] = (long, holes, cell as u32);
        }
    }
    ends.sort_unstable_by_key(|&(long, cell)| (std::cmp::Reverse(long), cell));
    for (_, end) in ends {
        let mut cells = vec![end];
        while run[cells[cells.len() - 1]].2 != u32::MAX {
            cells.push(run[cells[cells.len() - 1]].2 as usize);
        }
        cells.reverse();
        // Une paroi déjà posée coupe le tronçon : on garde l'amont.
        let free = cells.iter().take_while(|&&cell| !taken[cell]).count();
        if free < GORGE_CELLS as usize {
            continue;
        }
        let mut line: Vec<[i64; 2]> = Vec::new();
        for &cell in &cells[..free] {
            let half = i64::from(CELL_MM) / 2;
            let mut x = (cell % COLUMNS) as i64 * i64::from(CELL_MM) + half;
            if let Some(last) = line.last() {
                let turn = i64::from(WIDTH_MM);
                x += (last[0] - x + turn / 2).div_euclid(turn) * turn;
            }
            line.push([x, (cell / COLUMNS) as i64 * i64::from(CELL_MM) + half]);
        }
        if let Some(wall) = gorge(map, ground, rng, rounded(paced(&line))) {
            let line: Vec<_> = wall.posts.iter().map(|post| post.at).collect();
            claim(taken, &line, FROM_GORGE);
            walls.push(wall);
        }
    }
}

fn gorge(
    map: &WorldMap,
    ground: &Ground<&WorldMap>,
    rng: &mut Rng,
    mut line: Vec<[i64; 2]>,
) -> Option<Wall> {
    // Le lit ne remonte jamais ; le tracé s'arrête là où le sol le rejoint.
    let mut beds: Vec<i64> = Vec::new();
    let mut above = Vec::new();
    let mut end = 0;
    for (k, &at) in line.iter().enumerate() {
        let here = altitude(map, at);
        // Le plus bas de la coupe : la rive n'est jamais sous l'eau.
        let sides = [-24_000, -12_000, 12_000, 24_000];
        let low = sides.map(|far| altitude(map, beside(&line, k, far)));
        let low = low.into_iter().fold(here, i64::min);
        let last = beds.last().map_or(i64::MAX, |bed| bed - 5);
        beds.push(low.min(last));
        above.push(here - beds[k]);
        // Aux quatre derniers points le sol du dehors revient peu à peu (`ends`) : ce qu'il a de plus
        // haut que le lit retient l'eau d'autant. Presque rien.
        let sill = |back: usize| above[k - back] * (4 - back as i64) / 4;
        if k >= 3 && (0..4).all(|back| sill(back) <= 200) {
            end = k + 1;
        }
    }
    line.truncate(end);
    if line.len() < 4 * GORGE_CELLS as usize {
        return None;
    }
    let mut raise = [1, -1].map(|side: i64| {
        let one = |k: usize| {
            let rise = |far: i64| altitude(map, beside(&line, k, -side * far)) - beds[k];
            let whole = rise(GORGE_SPREAD_MM).min(2 * rise(GORGE_SPREAD_MM / 2));
            // Au plus ce que le versant monte : la rive ne devient jamais une digue.
            (whole * 7 / 10).clamp(0, GORGE_MM.1)
        };
        let raw: Vec<i64> = (0..line.len()).map(one).collect();
        eased(&raw, 4)
    });
    let deep = |k: usize| raise[0][k].min(raise[1][k]);
    let good = (0..line.len()).filter(|&k| deep(k) > GORGE_MM.0).count();
    if good * 2 < line.len() {
        return None;
    }
    let sides: Vec<[i64; 2]> = (0..line.len())
        .step_by(4)
        .map(|k| gullied(ground, &line, k))
        .collect();
    let share = |side: usize| sides.iter().map(|at| at[side]).sum::<i64>();
    if share(0).max(share(1)) > GORGE_GULLIED * sides.len() as i64 {
        return None;
    }
    // Les rives ne se relèvent qu'une fois la forme entière (`ends`) : plus tôt, elles laisseraient
    // un seuil en travers du lit.
    let far: Vec<i64> = breaches(map, &line)
        .into_iter()
        .enumerate()
        .map(|(k, far)| far.min((k.min(line.len() - 1 - k) as i64 - 4).max(0) * PACE_MM / 4))
        .collect();
    let wide = 4_000 + i64::from(rng.below(3_000));
    for side in &mut raise {
        for (value, far) in side.iter_mut().zip(&far) {
            *value = (*value).min(far * BREACH_PM / 1_000);
        }
    }
    let posts = (0..line.len())
        .map(|k| {
            let flow = i64::from(map.discharge(cell_of(line[k])));
            Post {
                at: line[k],
                shape: Shape {
                    raise: [raise[0][k], raise[1][k]],
                    bed: beds[k],
                    half: (wide + flow.isqrt() * 100).clamp(5_500, 9_000),
                    firm: (far[k] / 25).min(1_000),
                    hold: ends(k, line.len()),
                    ..Shape::default()
                },
            }
        })
        .collect();
    Some(Wall {
        kind: WallKind::Gorge,
        posts,
    })
}

/// Un escarpement possible : son tracé au pas de `PACE_MM`, la hauteur que le versant lui donne.
struct Ledge {
    line: Vec<[i64; 2]>,
    drop: Vec<i64>,
}

/// Le bord des bancs durs, là où il domine la roche tendre. Les plus hauts sont servis d'abord.
fn scarps(
    map: &WorldMap,
    ground: &Ground<&WorldMap>,
    rng: &mut Rng,
    taken: &mut [bool],
    walls: &mut Vec<Wall>,
) {
    let fields = map.fields();
    let water = distance_to(|cell| matches!(map.waters()[cell], Water::Sea | Water::Lake));
    let closed = |cell: usize| {
        !INNER.contains(&cell)
            || water[cell] < FROM_WATER
            || fields.trail_distance[cell] < FROM_TRAIL
            || map.biomes()[cell] == Biome::Ice
    };
    let mut ledges = Vec::new();
    for level in LEDGES {
        for mut line in contours(&fields.hardness, level) {
            if line.len() < 3 {
                continue;
            }
            // Le côté dur à droite.
            line = paced(&line);
            let hard = |line: &[[i64; 2]], far: i64| -> i64 {
                (0..line.len())
                    .map(|k| i64::from(fields.hardness[cell_of(beside(line, k, far))]))
                    .sum()
            };
            if hard(&line, CELL_MM.into()) < hard(&line, -i64::from(CELL_MM)) {
                line.reverse();
            }
            let mut drops: Vec<i64> = (0..line.len())
                .map(|k| {
                    if closed(cell_of(line[k])) {
                        return -1;
                    }
                    if map.discharge(cell_of(line[k])) >= STREAM {
                        return 0;
                    }
                    // Un versant déjà raide et raviné noierait la paroi.
                    if lean(map, &line, k) > SCARP_LEAN {
                        return 0;
                    }
                    let here = altitude(map, line[k]);
                    let up = |far: i64| altitude(map, beside(&line, k, far)) - here;
                    let (full, half) = (SPREAD_MM, SPREAD_MM / 2);
                    let least = up(full)
                        .min(-up(-full))
                        .min(2 * up(half))
                        .min(-2 * up(-half));
                    // La descente du versant sur la portée, moins un reste : le haut penche encore
                    // vers le bas, jamais en cuvette.
                    (least * 13 / 10).clamp(0, SCARP_MM.1)
                })
                .collect();
            let sides: Vec<Option<[i64; 2]>> = (0..line.len())
                .map(|k| (drops[k] >= SCARP_MM.0).then(|| gullied(ground, &line, k)))
                .collect();
            for (k, drop) in drops.iter_mut().enumerate() {
                let near = &sides[k.saturating_sub(4)..(k + 5).min(sides.len())];
                let share = |side: usize| near.iter().flatten().map(|at| at[side]).sum::<i64>();
                let count = near.iter().flatten().count() as i64;
                if sides[k].is_some() && share(0).max(share(1)) > SCARP_GULLIED * count {
                    *drop = -1;
                }
            }
            cut_ledges(&line, &drops, rng, &mut ledges);
        }
    }
    let size = |ledge: &Ledge| ledge.drop.iter().sum::<i64>();
    ledges.sort_by_key(|ledge| (std::cmp::Reverse(size(ledge)), ledge.line[0]));
    for ledge in ledges {
        if ledge.line.iter().any(|&at| taken[cell_of(at)]) {
            continue;
        }
        let line = rounded(ledge.line);
        claim(taken, &line, FROM_SCARP);
        let far = breaches(map, &line);
        let posts = (0..line.len())
            .map(|k| {
                // Deux coupes de coins : quatre points fins par point du tracé.
                let place = (k * (ledge.drop.len() - 1), line.len() - 1);
                let (i, rest) = (place.0 / place.1, (place.0 % place.1) as i64);
                let next = ledge.drop[(i + 1).min(ledge.drop.len() - 1)];
                let drop = ledge.drop[i] + (next - ledge.drop[i]) * rest / place.1 as i64;
                let drop = drop.min(far[k] * BREACH_PM / 1_000);
                Post {
                    at: line[k],
                    shape: Shape {
                        raise: [drop; 2],
                        lean: lean(map, &line, k).max(0),
                        firm: 1_000,
                        hold: ends(k, line.len()),
                        ..Shape::default()
                    },
                }
            })
            .collect();
        walls.push(Wall {
            kind: WallKind::Scarp,
            posts,
        });
    }
}

/// Découpe une ligne de banc dur en escarpements de longueur tirée. Un creux de deux points au plus
/// reste dans l'escarpement : ce sera une brèche. −1 : place interdite.
fn cut_ledges(line: &[[i64; 2]], drops: &[i64], rng: &mut Rng, ledges: &mut Vec<Ledge>) {
    let high = |k: usize| drops[k] >= SCARP_MM.0;
    let mut start = 0;
    while start < line.len() {
        if !high(start) {
            start += 1;
            continue;
        }
        let long = SCARP_LONG.0 + i64::from(rng.below((SCARP_LONG.1 - SCARP_LONG.0) as u32));
        let (mut end, mut k) = (start, start);
        while k < line.len() && drops[k] >= 0 && k - end <= 2 {
            if (k - start) as i64 * PACE_MM > long {
                break;
            }
            if high(k) {
                end = k;
            }
            k += 1;
        }
        if (end - start) as i64 * PACE_MM >= SCARP_LONG.0 - PACE_MM {
            ledges.push(Ledge {
                line: line[start..=end].to_vec(),
                drop: eased(&drops[start..=end], 1),
            });
        }
        start = end + 1;
    }
}

/// Les lignes où un champ passe par `level`, entre les centres des cases, bouts à bouts.
fn contours(field: &[i32], level: i32) -> Vec<Vec<[i64; 2]>> {
    const NONE: u32 = u32::MAX;
    let above = |cell: usize| field[cell] >= level;
    let east = |cell: usize| {
        if cell % COLUMNS == COLUMNS - 1 {
            cell + 1 - COLUMNS
        } else {
            cell + 1
        }
    };
    // Un passage par arête de la grille : 2 × case vers l'est, 2 × case + 1 vers le sud.
    let mut sides = vec![[NONE; 2]; 2 * CELLS];
    let mut join = |a: usize, b: usize| {
        for (from, to) in [(a, b), (b, a)] {
            let free = usize::from(sides[from][0] != NONE);
            sides[from][free] = to as u32;
        }
    };
    for cell in 0..CELLS - COLUMNS {
        let (right, below) = (east(cell), cell + COLUMNS);
        let corners = [cell, right, below, east(below)].map(above);
        let (top, left) = (2 * cell, 2 * cell + 1);
        let (bottom, far) = (2 * below, 2 * right + 1);
        let cuts = [
            (corners[0] != corners[1], top),
            (corners[0] != corners[2], left),
            (corners[2] != corners[3], bottom),
            (corners[1] != corners[3], far),
        ];
        let mut found = cuts.iter().filter(|cut| cut.0).map(|cut| cut.1);
        while let (Some(a), Some(b)) = (found.next(), found.next()) {
            join(a, b);
        }
    }
    let place = |edge: usize| {
        let (cell, down) = (edge / 2, edge % 2 == 1);
        let next = if down { cell + COLUMNS } else { east(cell) };
        let (a, b) = (i64::from(field[cell]), i64::from(field[next]));
        let part = i64::from(CELL_MM) * (i64::from(level) - a) / (b - a);
        let middle = i64::from(CELL_MM) / 2;
        let x = (cell % COLUMNS) as i64 * i64::from(CELL_MM) + middle;
        let y = (cell / COLUMNS) as i64 * i64::from(CELL_MM) + middle;
        if down {
            [x, y + part]
        } else {
            [x + part, y]
        }
    };
    let mut seen = vec![false; 2 * CELLS];
    let mut lines = Vec::new();
    // Les lignes ouvertes d'abord, par un de leurs bouts ; puis les boucles.
    for open in [true, false] {
        for start in 0..2 * CELLS {
            let ends = sides[start];
            if seen[start] || ends[0] == NONE || (open && ends[1] != NONE) {
                continue;
            }
            let mut line = Vec::new();
            let mut edge = start;
            loop {
                seen[edge] = true;
                let mut at = place(edge);
                if let Some(last) = line.last() {
                    let turn = i64::from(WIDTH_MM);
                    let last: &[i64; 2] = last;
                    at[0] += (last[0] - at[0] + turn / 2).div_euclid(turn) * turn;
                }
                line.push(at);
                let next = sides[edge]
                    .into_iter()
                    .find(|&n| n != NONE && !seen[n as usize]);
                match next {
                    Some(n) => edge = n as usize,
                    None => break,
                }
            }
            lines.push(line);
        }
    }
    lines
}

#[cfg(test)]
mod tests {
    use super::*;

    /// Un cercle de dureté donne une seule ligne fermée, sans point hors du cercle.
    #[test]
    fn contours_follow_the_field_across_the_seam() {
        let center = 100 * COLUMNS;
        let mut field = vec![0; CELLS];
        for (cell, far) in disc(center, 12) {
            field[cell] = 1_000 - far * 5;
        }
        let lines = contours(&field, 500);
        assert_eq!(lines.len(), 1);
        let middle = [
            i64::from(CELL_MM) / 2,
            100 * i64::from(CELL_MM) + i64::from(CELL_MM) / 2,
        ];
        let turn = i64::from(WIDTH_MM);
        for &[x, y] in &lines[0] {
            let x = (x - middle[0] + turn / 2).rem_euclid(turn) - turn / 2 + middle[0];
            assert!((gap([x, y], middle) - 480_000).abs() < 3_000);
        }
        assert!(gap(lines[0][0], lines[0][lines[0].len() - 1]) < 100_000);
    }
}
