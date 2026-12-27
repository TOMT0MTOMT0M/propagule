//! La hauteur du sol, au millimètre, en tout point du monde (spec 020, ADR 0005 § 3).
//!
//! Fonction pure de (graine, version, position), en entiers : l'image, la collision et les règles
//! lisent la même. Un relief lisse donne les grandes formes ([`Relief`]) ; par-dessus viennent des
//! bruits que la pente amortit, des ravines qui suivent la plus grande pente, et la roche des
//! versants raides. Chaque point se calcule seul : deux morceaux voisins se raccordent d'office.
//!
//! Ravines : écriture propre, d'après l'idée publiée par Rune Skovbo Johansen (« Fast and
//! Gorgeous Erosion Filter », 2026) : des rayures orientées par la pente, mêlées de case en case,
//! empilées par octaves. Amortissement par la pente : idée d'Inigo Quilez (« Value noise
//! derivatives »).

#[cfg(test)]
pub(super) mod before;
mod draft;
mod fixed;
mod inlets;
mod noise;
#[cfg(test)]
pub(super) mod tests;
mod tile;
mod wall;

pub use draft::DraftRelief;
pub use tile::{Ring, Tile, POINTS};

use super::basins::Basins;
use super::walls::Walls;
use super::{WorldMap, DEPTH_MM, WIDTH_MM};
use crate::Vec2;
use fixed::{cos, length, milli, mul, ramp, sin, ONE, SHIFT};
pub(super) use inlets::shared as shared_inlets;
use inlets::Inlets;
use noise::{draw, salt, Directions, Memo, Octave, Wave};

/// Monte à chaque changement du détail : l'empreinte figée des tests change avec elle.
pub const HEIGHT_VERSION: u32 = 4;

/// Les grandes formes : altitude lisse, en millimètres, à moins d'un mètre près entre deux points
/// distants de `LATTICE_MM`. Le jeu lit la carte du monde (spec 017) ; [`DraftRelief`], calculé
/// d'un coup, sert aux tests du détail.
pub trait Relief: Send + Sync {
    fn altitude_mm(&self, at: Vec2) -> i32;

    /// Distance au chemin garanti le plus proche, en centièmes de case de la carte.
    fn trail_distance(&self, _at: Vec2) -> i32 {
        i32::MAX
    }

    /// Les parois que la carte a placées.
    fn walls(&self) -> Option<&Walls> {
        None
    }

    /// Les vasques creusées dans le lit des rivières.
    fn basins(&self) -> Option<&Basins> {
        None
    }
}

impl Relief for &WorldMap {
    fn altitude_mm(&self, at: Vec2) -> i32 {
        WorldMap::altitude_mm(self, at)
    }

    fn trail_distance(&self, at: Vec2) -> i32 {
        self.trail_distance_at(at)
    }

    fn walls(&self) -> Option<&Walls> {
        Some(self.wall_lines())
    }

    fn basins(&self) -> Option<&Basins> {
        Some(WorldMap::basins(self))
    }
}

impl Relief for WorldMap {
    fn altitude_mm(&self, at: Vec2) -> i32 {
        WorldMap::altitude_mm(self, at)
    }

    fn trail_distance(&self, at: Vec2) -> i32 {
        self.trail_distance_at(at)
    }

    fn walls(&self) -> Option<&Walls> {
        Some(self.wall_lines())
    }

    fn basins(&self) -> Option<&Basins> {
        Some(WorldMap::basins(self))
    }
}

/// Le relief n'est lu qu'aux nœuds de cette grille ; une spline cubique le lisse entre eux, ce qui
/// efface l'arrondi au millimètre. Divise les deux côtés du monde.
const LATTICE_MM: i64 = 6_000;

/// Hauteurs internes : 1/65 536 de millimètre.
const FINE: u32 = 16;

/// Bruits au-dessus des ravines (elles suivent leur pente), puis en dessous.
/// Angle de la grille, case tournée (mm), amplitude (mm).
const SWELLS: [((i64, i64), i64, i64); 3] = [
    ((1, 0), 63_000, 3_300),
    ((3, 4), 168_000, 1_700),
    ((4, 3), 84_000, 800),
];
const GRAINS: [((i64, i64), i64, i64); 4] = [
    ((12, 5), 112_000, 420),
    ((3, 4), 21_000, 210),
    ((8, 15), 36_000, 110),
    ((5, 12), 14_000, 50),
];
/// Bancs et blocs des versants raides.
const CRAGS: [((i64, i64), i64, i64); 3] = [
    ((4, 3), 42_000, 1_500),
    ((5, 12), 56_000, 800),
    ((8, 15), 28_000, 260),
];
/// Le détail s'éteint vers le niveau 0 sur cette hauteur (mm) : le rivage reste d'un seul tenant.
const SHORE_CALM: i64 = 9_000;
/// Les ravines, plus profondes, s'effacent sur cette hauteur (mm) en arrivant à la plage.
const GULLY_CALM: i64 = 50_000;
/// Ravines et découpe s'éteignent à l'approche d'un chemin garanti (centièmes de case) : le sol
/// fini y garde la pente que la carte promet.
const TRAIL_CALM: (i64, i64) = (40, 300);
/// Cases des cinq octaves de ravines, en millimètres : la plus large fait les éperons et les combes
/// que la carte, au pas de 48 m, ne porte pas.
const GULLIES: [i64; 5] = [96_000, 48_000, 24_000, 12_000, 6_000];
/// Largeur d'une ravine et profondeur de son axe, en millièmes de la case puis de la largeur.
const GULLY_WIDTH_PM: i64 = 1_050;
const GULLY_DEPTH_PM: i64 = 75;

/// Les seize nœuds de la dernière case de ravines lue, et ceux qui portent jusqu'à la dernière
/// rangée lue : une simple mémoire, jamais un état.
#[derive(Clone, Copy)]
struct GullyMemo {
    cell: (i64, i64),
    nodes: [GullyNode; 16],
    row: i64,
    /// Les `held` premiers servent, dans l'ordre des nœuds.
    active: [GullyRow; 16],
    held: usize,
}

/// Ce qu'un nœud garde d'un point à l'autre d'une rangée.
#[derive(Clone, Copy, Default)]
struct GullyRow {
    east: i64,
    phase: u32,
    /// Écart vers le sud (mm), et cloche de cet écart.
    dy: i64,
    down: i64,
}

#[derive(Clone, Copy, Default)]
struct GullyNode {
    /// Place du nœud décalé, depuis le coin de la case (mm).
    east: i64,
    south: i64,
    phase: u32,
}

impl Default for GullyMemo {
    fn default() -> Self {
        Self {
            cell: (i64::MIN, i64::MIN),
            nodes: [GullyNode::default(); 16],
            row: i64::MIN,
            active: [GullyRow::default(); 16],
            held: 0,
        }
    }
}

struct Gully {
    cell: i64,
    around: i64,
    /// Inverse du carré de la portée d'une case (1,5 case), 2^58.
    reach: i64,
    /// Tours par millimètre, 2^32.
    turns: i64,
    /// Demi-profondeur, en unités internes.
    depth: i64,
    /// Pente du flanc.
    flank: i64,
    salt: u64,
}

impl Gully {
    fn new(salt: u64, cell: i64) -> Self {
        let width = cell * GULLY_WIDTH_PM / 1_000;
        let half = width * GULLY_DEPTH_PM / 1_000;
        Self {
            cell,
            around: i64::from(WIDTH_MM) / cell,
            reach: (1_i64 << 58) / (cell * cell * 9 / 4),
            turns: (1_i64 << 32) / width,
            depth: half << FINE,
            // 2 pi, en 2^28.
            flank: 1_686_629_713 / width * half,
            salt,
        }
    }

    /// Rayures perpendiculaires à `across` (unitaire) : valeur (1 sur l'arête, -1 au fond) et sinus
    /// de la phase, qui donne la pente du flanc. Seize cases, neuf actives en moyenne.
    #[inline]
    fn at(&self, memo: &mut GullyMemo, x: i64, y: i64, across: (i64, i64)) -> (i64, i64) {
        let (i, j) = (
            i64::from(x as u32 / self.cell as u32),
            i64::from(y as u32 / self.cell as u32),
        );
        if memo.cell != (i, j) {
            memo.cell = (i, j);
            memo.nodes =
                std::array::from_fn(|k| self.node(i, j, k as i64 % 4 - 1, k as i64 / 4 - 1));
            memo.row = i64::MIN;
        }
        let (fx, fy) = (x - i * self.cell, y - j * self.cell);
        // Cloche (1 - t²)³ par axe : nulle, sans cassure, avant la fin des seize cases.
        let left = |d: i64| ONE - ((d * d * self.reach) >> 30);
        let bell = |left: i64| mul(mul(left, left), left);
        if memo.row != fy {
            memo.row = fy;
            memo.held = 0;
            for node in &memo.nodes {
                let dy = fy - node.south;
                if left(dy) > 0 {
                    memo.active[memo.held] = GullyRow {
                        east: node.east,
                        phase: node.phase,
                        dy,
                        down: bell(left(dy)),
                    };
                    memo.held += 1;
                }
            }
        }
        let (mut even, mut odd) = (0, 0);
        for node in &memo.active[..memo.held] {
            let dx = fx - node.east;
            let left = left(dx);
            if left <= 0 {
                continue;
            }
            let weight = mul(bell(left), node.down);
            let along = ((dx * across.0 + node.dy * across.1) >> 14) * self.turns;
            let phase = ((along >> 14) as u32).wrapping_add(node.phase);
            even += mul(weight, cos(phase));
            odd += mul(weight, sin(phase));
        }
        // Là où les rayures voisines s'annulent, la ravine s'efface au lieu de se casser.
        let size = ((even * even + odd * odd + milli(60) * ONE) as u64).isqrt() as i64;
        let inverse = (ONE * ONE) / size;
        (mul(even, inverse), mul(odd, inverse))
    }

    /// Le nœud à `di`, `dj` cases de la case `i`, `j`.
    fn node(&self, i: i64, j: i64, di: i64, dj: i64) -> GullyNode {
        let bits = draw(
            self.salt,
            (i + di + self.around) as u32 as i64 % self.around,
            j + dj,
        );
        let shift = |bits: u64| (((bits & 0xFFFF) as i64 * self.cell) >> 16) - self.cell / 2;
        GullyNode {
            east: di * self.cell + shift(bits),
            south: dj * self.cell + shift(bits >> 16),
            phase: (bits >> 32) as u32,
        }
    }
}

/// Le sol d'un monde : une graine et ses grandes formes.
pub struct Ground<R> {
    relief: R,
    directions: Directions,
    /// Où les versants sont ravinés, où ils restent lisses.
    wear: Octave,
    swells: [Octave; 3],
    grains: [Octave; 4],
    crags: [Octave; 3],
    gullies: [Gully; 5],
    inlets: &'static Inlets,
    cutter: wall::Cutter,
    tones: tile::Tones,
}

/// Ce que l'on sait d'un point : hauteur interne, et part de ravine (1 au fond d'un lit).
#[derive(Clone, Copy, Default)]
struct Spot {
    height: i64,
    gully: i64,
}

impl Ground<DraftRelief> {
    /// Le sol provisoire du ruban.
    pub fn draft(seed: u64) -> Self {
        Self::new(seed, DraftRelief::new(seed))
    }
}

impl Ground<WorldMap> {
    /// Le sol du monde : compter 1,6 s, le temps de calculer la carte.
    pub fn world(seed: u64) -> Self {
        Self::new(seed, WorldMap::generate(seed))
    }

    pub fn map(&self) -> &WorldMap {
        &self.relief
    }
}

/// Où l'on peut naître : au sec, et presque à plat sur quelques pas.
const LANDING_MM: i32 = 2_000;
const LANDING_REACH: i64 = 6_000;
const LANDING_RISE: i32 = 900;

impl<R: Relief> Ground<R> {
    pub(super) fn relief(&self) -> &R {
        &self.relief
    }

    /// La place la plus proche de `near`, par anneaux de 24 m jusqu'à 6 km, où l'on tient debout au
    /// sec. `near` lui-même si aucune n'existe. Le sol se juge avant les vasques, et rien de la place
    /// n'est creusé : elles ne déplacent donc aucune naissance.
    pub fn landing(&self, near: Vec2) -> Vec2 {
        const STEP: i64 = 24_000;
        let (x, y) = (i64::from(near.x), i64::from(near.y));
        let undug = |x, y| rounded(Probe::over(self, (x, y), (x, y)).undug(x, y));
        let good = |x: i64, y: i64| {
            let middle = undug(x, y);
            middle > LANDING_MM
                && [(1, 0), (-1, 0), (0, 1), (0, -1)].iter().all(|(i, j)| {
                    let side = undug(x + i * LANDING_REACH, y + j * LANDING_REACH);
                    side > LANDING_MM && (side - middle).abs() < LANDING_RISE
                })
                && [(0, 0), (1, 0), (-1, 0), (0, 1), (0, -1)]
                    .iter()
                    .all(|(i, j)| {
                        let (x, y) = (x + i * LANDING_REACH, y + j * LANDING_REACH);
                        self.height_mm(x, y) == undug(x, y)
                    })
        };
        for ring in 0..250_i64 {
            let edge = (-ring..=ring).flat_map(|k| [(k, -ring), (k, ring), (-ring, k), (ring, k)]);
            let found = edge
                .map(|(i, j)| (i * i + j * j, x + i * STEP, y + j * STEP))
                .filter(|(_, _, y)| (0..i64::from(DEPTH_MM)).contains(y))
                .filter(|(_, x, y)| good(*x, *y))
                .min();
            if let Some((_, x, y)) = found {
                return Vec2 {
                    x: x.rem_euclid(i64::from(WIDTH_MM)) as i32,
                    y: y as i32,
                };
            }
        }
        near
    }

    pub fn new(seed: u64, relief: R) -> Self {
        let octaves = |domain: u64, k: usize, (turn, cell, amplitude): ((i64, i64), i64, i64)| {
            Octave::new(salt(seed, domain + k as u64), turn, cell, amplitude)
        };
        Self {
            relief,
            directions: Directions::new(),
            wear: octaves(100, 0, ((3, 4), 1_344_000, 1)),
            swells: std::array::from_fn(|k| octaves(110, k, SWELLS[k])),
            grains: std::array::from_fn(|k| octaves(120, k, GRAINS[k])),
            crags: std::array::from_fn(|k| octaves(130, k, CRAGS[k])),
            gullies: std::array::from_fn(|k| Gully::new(salt(seed, 140 + k as u64), GULLIES[k])),
            inlets: inlets::shared(),
            cutter: wall::Cutter::new(seed),
            tones: tile::Tones::new(seed),
        }
    }

    /// Hauteur du sol en millimètres, 0 au niveau de la mer. `x` peut dépasser un tour ; au-delà
    /// des bords nord et sud, la valeur du bord. Pour lire plusieurs points voisins : [`Ground::zone`].
    pub fn height_mm(&self, x: i64, y: i64) -> i32 {
        rounded(Probe::over(self, (x, y), (x, y)).at(x, y))
    }

    /// Un lecteur du rectangle qui va de `from` à `to`, compris (mm, `x` déroulé vers l'est) : `from`
    /// est le coin nord-ouest.
    pub fn zone(&self, from: (i64, i64), to: (i64, i64)) -> Zone<'_, R> {
        assert!(
            from.0 <= to.0 && from.1 <= to.1,
            "zone à l'envers : de {from:?} à {to:?}"
        );
        let probe = Probe::blank(self, from, to);
        Zone {
            known: vec![false; probe.nodes.len()],
            coast: Default::default(),
            from,
            to,
            probe,
        }
    }
}

fn rounded(spot: Spot) -> i32 {
    ((spot.height + (1 << (FINE - 1))) >> FINE) as i32
}

/// Les hauteurs d'une zone, point par point, dans l'ordre qu'on veut : les mêmes que
/// [`Ground::height_mm`], au millimètre, mais ce qui sert à plusieurs points n'est calculé qu'une
/// fois. Un nœud du relief ne se calcule que si un point lu en a besoin. À garder le temps d'un
/// calcul, un par fil : compter 17 octets par carré de 6 m de la zone.
pub struct Zone<'a, R> {
    probe: Probe<'a, R>,
    known: Vec<bool>,
    coast: inlets::Memos,
    from: (i64, i64),
    to: (i64, i64),
}

impl<'a, R: Relief> Zone<'a, R> {
    /// Comme [`Ground::height_mm`], `x` à un nombre entier de tours près. Hors de la zone, la réponse
    /// est la même, sans le gain.
    pub fn height_mm(&mut self, x: i64, y: i64) -> i32 {
        rounded(self.spot(x, y, Probe::at))
    }

    /// Hauteur du sol d'avant les vasques.
    pub fn undug_mm(&mut self, x: i64, y: i64) -> i32 {
        rounded(self.spot(x, y, Probe::undug))
    }

    fn spot(&mut self, x: i64, y: i64, read: fn(&mut Probe<'a, R>, i64, i64) -> Spot) -> Spot {
        let x = self.from.0 + (x - self.from.0).rem_euclid(i64::from(WIDTH_MM));
        let inside = (self.from.0..=self.to.0).contains(&x)
            && (clamp_y(self.from.1)..=clamp_y(self.to.1)).contains(&clamp_y(y));
        if !inside {
            return read(&mut Probe::over(self.probe.ground, (x, y), (x, y)), x, y);
        }
        let first = self.probe.first(x, clamp_y(y));
        for at in (0..4).flat_map(|row| (0..4).map(move |k| (row, k))) {
            let at = first + at.0 * self.probe.wide + at.1;
            if !self.known[at] {
                self.known[at] = true;
                self.probe.fill(at, &mut self.coast);
            }
        }
        read(&mut self.probe, x, y)
    }
}

/// 0 sur un chemin garanti, 1 loin de lui.
fn off_trail(relief: &impl Relief, x: i32, y: i32) -> i64 {
    let far = relief.trail_distance(Vec2 { x, y });
    ramp(TRAIL_CALM.0, TRAIL_CALM.1, far.into())
}

/// Mémoires des bruits pendant un parcours. N'influence jamais le résultat.
#[derive(Default)]
struct Memos {
    wear: Memo,
    swells: [Memo; 3],
    grains: [Memo; 4],
    crags: [Memo; 3],
    wander: wall::Memos,
    gullies: [GullyMemo; 5],
}

/// Lecture d'une zone : les nœuds du relief y sont tirés une fois.
struct Probe<'a, R> {
    ground: &'a Ground<R>,
    /// Premier nœud, en pas de `LATTICE_MM`, et nœuds par ligne.
    corner: (i64, i64),
    wide: usize,
    nodes: Vec<i64>,
    /// Part des ravines à chaque nœud : nulle sur un chemin garanti.
    open: Vec<i64>,
    memos: Memos,
}

fn clamp_y(y: i64) -> i64 {
    y.clamp(0, i64::from(DEPTH_MM))
}

/// Poids de la spline cubique uniforme, et leurs dérivées par case.
#[inline(always)]
fn spline(f: i64) -> ([i64; 4], [i64; 4]) {
    let back = ONE - f;
    let (f2, b2) = (mul(f, f), mul(back, back));
    let (first, last) = (mul(b2, back) / 6, mul(f2, f) / 6);
    let second = (4 * ONE - 6 * f2 + 3 * mul(f2, f)) / 6;
    let third = ONE - first - second - last;
    let (d0, d3) = (-b2 / 2, f2 / 2);
    let d1 = (3 * f2 - 4 * f) / 2;
    ([first, second, third, last], [d0, d1, -d0 - d1 - d3, d3])
}

impl<'a, R: Relief> Probe<'a, R> {
    fn over(ground: &'a Ground<R>, from: (i64, i64), to: (i64, i64)) -> Self {
        let mut probe = Self::blank(ground, from, to);
        let mut coast = Default::default();
        for at in 0..probe.nodes.len() {
            probe.fill(at, &mut coast);
        }
        probe
    }

    /// La même, sans aucun nœud : [`Probe::fill`] les calcule.
    fn blank(ground: &'a Ground<R>, from: (i64, i64), to: (i64, i64)) -> Self {
        let corner = (
            from.0.div_euclid(LATTICE_MM) - 1,
            clamp_y(from.1).div_euclid(LATTICE_MM) - 1,
        );
        let wide = (to.0.div_euclid(LATTICE_MM) + 3 - corner.0) as usize;
        let tall = (clamp_y(to.1).div_euclid(LATTICE_MM) + 3 - corner.1) as usize;
        Self {
            ground,
            corner,
            wide,
            nodes: vec![0; wide * tall],
            open: vec![0; wide * tall],
            memos: Memos::default(),
        }
    }

    /// Calcule un nœud. Il ne dépend que de sa place dans le monde.
    fn fill(&mut self, at: usize, coast: &mut inlets::Memos) {
        let relief = &self.ground.relief;
        let (i, j) = ((at % self.wide) as i64, (at / self.wide) as i64);
        let x = ((self.corner.0 + i) * LATTICE_MM).rem_euclid(i64::from(WIDTH_MM)) as i32;
        let y = clamp_y((self.corner.1 + j) * LATTICE_MM) as i32;
        self.nodes[at] = i64::from(self.ground.inlets.wide_mm(relief, coast, x, y)) << 12;
        self.open[at] = off_trail(relief, x, y);
    }

    /// Le premier des seize nœuds autour d'un point : [`Probe::at`] ne lit que ceux-là.
    fn first(&self, x: i64, y: i64) -> usize {
        let part = |at: i64, corner: i64| (at.div_euclid(LATTICE_MM) - corner - 1) as usize;
        part(y, self.corner.1) * self.wide + part(x, self.corner.0)
    }

    /// Le relief lisse : hauteur interne et pente.
    fn base(&self, x: i64, y: i64) -> (i64, (i64, i64)) {
        const CELL: u32 = LATTICE_MM as u32;
        let (u, v) = (
            (x - self.corner.0 * LATTICE_MM) as u32,
            (y - self.corner.1 * LATTICE_MM) as u32,
        );
        let part = |rest: u32| (i64::from(rest) << SHIFT) / LATTICE_MM;
        let (wx, dx) = spline(part(u % CELL));
        let (wy, dy) = spline(part(v % CELL));
        let first = (v / CELL - 1) as usize * self.wide + (u / CELL - 1) as usize;
        let (mut height, mut east, mut south) = (0, 0, 0);
        for (row, (w, d)) in wy.iter().zip(&dy).enumerate() {
            let line = &self.nodes[first + row * self.wide..][..4];
            let sum = |weights: &[i64; 4]| -> i64 {
                let total: i64 = line.iter().zip(weights).map(|(n, w)| n * w).sum();
                total >> SHIFT
            };
            let level = sum(&wx);
            height += level * w;
            south += level * d;
            east += sum(&dx) * w;
        }
        // Les nœuds sont en 1/4 096 de millimètre.
        let slope = |sum: i64| (sum >> 12) / LATTICE_MM;
        (height >> (SHIFT + 12 - FINE), (slope(east), slope(south)))
    }

    /// Part des ravines en un point, entre les quatre nœuds voisins.
    fn off_trail(&self, x: i64, y: i64) -> i64 {
        let (u, v) = (
            x - self.corner.0 * LATTICE_MM,
            y - self.corner.1 * LATTICE_MM,
        );
        let part = |rest: i64| ((rest % LATTICE_MM) << SHIFT) / LATTICE_MM;
        let (tx, ty) = (part(u), part(v));
        let first = (v / LATTICE_MM) as usize * self.wide + (u / LATTICE_MM) as usize;
        let line = |k: usize| self.open[k] + mul(self.open[k + 1] - self.open[k], tx);
        let (top, bottom) = (line(first), line(first + self.wide));
        top + mul(bottom - top, ty)
    }

    /// `x` déroulé, dans la zone demandée à `over`.
    fn at(&mut self, x: i64, y: i64) -> Spot {
        let mut spot = self.undug(x, y);
        if let Some(basins) = self.ground.relief.basins() {
            let place = (x.rem_euclid(i64::from(WIDTH_MM)), clamp_y(y));
            spot.height = basins.dig(self.ground, place, spot.height);
        }
        spot
    }

    /// Le même point avant les vasques.
    fn undug(&mut self, x: i64, y: i64) -> Spot {
        let y = clamp_y(y);
        let ground = self.ground;
        let (mut height, mut slope) = self.base(x, y);
        let wide = height;
        let off_trail = self.off_trail(x, y);
        let x = x.rem_euclid(i64::from(WIDTH_MM));
        let mut lift = |wave: Wave, amplitude: i64, part: i64, slope: &mut (i64, i64)| {
            height += (mul(wave.value, part) * amplitude) >> (SHIFT - FINE);
            slope.0 += mul(wave.slope.0, part);
            slope.1 += mul(wave.slope.1, part);
        };
        // Un versant raide se débarrasse de ce qui est meuble : le bruit s'y éteint.
        let damp = |slope: (i64, i64)| {
            let square = mul(slope.0, slope.0) + mul(slope.1, slope.1);
            (ONE * ONE) / (ONE + square)
        };

        let mut steer = slope;
        for (k, octave) in ground.swells.iter().enumerate() {
            let wave = octave.at(&ground.directions, &mut self.memos.swells[k], x, y);
            lift(wave, SWELLS[k].2, damp(slope), &mut slope);
            if k == 0 {
                steer = ((steer.0 + slope.0) / 2, (steer.1 + slope.1) / 2);
            }
        }

        // Les ravines suivent les grandes formes seulement : une pente qui tourne en moins d'une
        // case de ravine les tordrait en volutes.
        let mut bed = 0;
        let mut steep = length(steer.0, steer.1);
        if steep > milli(100) {
            let wear = ground
                .wear
                .value(&ground.directions, &mut self.memos.wear, x, y);
            let wear = milli(250) + mul(ramp(milli(-450), milli(350), wear), milli(750));
            let wear = mul(wear, ramp(0, GULLY_CALM << FINE, wide.abs()));
            let wear = mul(wear, off_trail);
            for (gully, memo) in ground.gullies.iter().zip(&mut self.memos.gullies) {
                if steep <= milli(100) {
                    break;
                }
                let part = mul(ramp(milli(100), milli(620), steep), wear);
                let inverse = (1_i64 << 58) / steep;
                let across = (-(steer.1 * inverse) >> 30, (steer.0 * inverse) >> 30);
                let (value, odd) = gully.at(memo, x, y, across);
                // On creuse seulement : crêtes et pieds de versant gardent leur hauteur.
                let carve = mul((value - ONE) / 2, part);
                height += mul(carve, 2 * gully.depth);
                let flank = mul(mul(odd, part), gully.flank);
                slope.0 -= mul(flank, across.0);
                slope.1 -= mul(flank, across.1);
                // Les ravines plus fines ne tournent qu'à demi vers le flanc de celle-ci.
                steer.0 -= mul(flank, across.0) / 2;
                steer.1 -= mul(flank, across.1) / 2;
                bed = bed.max(mul((ONE - value) / 2, part));
                steep = length(steer.0, steer.1);
            }
        }

        let calm = damp(slope);
        for (k, octave) in ground.grains.iter().enumerate() {
            let wave = octave.value(&ground.directions, &mut self.memos.grains[k], x, y);
            height += (mul(wave, calm) * GRAINS[k].2) >> (SHIFT - FINE);
        }
        let bare = ramp(milli(560), milli(1_100), length(slope.0, slope.1));
        if bare > 0 {
            for (k, octave) in ground.crags.iter().enumerate() {
                let wave = octave.value(&ground.directions, &mut self.memos.crags[k], x, y);
                // Des dos arrondis séparés par des fissures.
                let fold = length(wave, milli(120)) - milli(380);
                height += (mul(fold, bare) * CRAGS[k].2) >> (SHIFT - FINE);
            }
        }
        let shore = ramp(0, SHORE_CALM << FINE, wide.abs());
        if shore < ONE {
            height = wide + mul(height - wide, shore);
        }
        if let Some(walls) = ground.relief.walls() {
            let detail = height - wide;
            height = ground.cutter.cut(
                &ground.directions,
                &mut self.memos.wander,
                walls,
                (x, y),
                wide,
                detail,
            );
        }
        Spot { height, gully: bed }
    }
}
