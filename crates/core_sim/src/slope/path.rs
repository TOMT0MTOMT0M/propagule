//! Le chemin de la faune : une petite grille de hauteurs en millimètres, un A* en entiers. Égalités
//! départagées par l'indice de la case : même grille, même chemin.

use std::cmp::Reverse;
use std::collections::BinaryHeap;

/// Cases par côté, au plus.
pub const MAX_SIDE: usize = 64;
/// Tangentes de `TUNING.free` et de `TUNING.limit`, en millièmes, figées en entiers.
pub const FREE_PM: i64 = 577;
pub const LIMIT_PM: i64 = 839;
/// Portée de mesure d'un contrôle sans corps, en mm : la moitié de `TUNING.survey`.
const SURVEY_REACH: i64 = (super::TUNING.survey * 500.0) as i64;
/// Surcoût d'un pas à la limite de montée, en millièmes : le détour vaut mieux que l'effort.
const TOIL_PM: i64 = 3_000;
/// Coût d'un pas droit et d'un pas en diagonale.
const STRAIGHT: i64 = 1_000;
const DIAGONAL: i64 = 1_414;
const AROUND: [[isize; 2]; 8] = [
    [-1, -1],
    [0, -1],
    [1, -1],
    [-1, 0],
    [1, 0],
    [-1, 1],
    [0, 1],
    [1, 1],
];

/// Une case, (x, z).
pub type Tile = [usize; 2];

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Route {
    /// Du départ (compris) à l'arrivée.
    pub tiles: Vec<Tile>,
    /// Faux : le but est hors d'atteinte, le chemin mène à la case atteignable la plus proche.
    pub reached: bool,
}

/// Le premier endroit infranchissable d'un chemin, ou rien. Tout est en millimètres : `height`
/// rend la hauteur en (x, z), `line` est une ligne brisée. Vaut dans les deux sens de marche.
pub fn first_block(height: impl Fn(i64, i64) -> i64, line: &[[i64; 2]]) -> Option<[i64; 2]> {
    follow(height, line, SURVEY_REACH)
}

/// Suit la ligne à pas fin. Deux refus, ceux de la marche : une montée ou un aplomb trop raide sur
/// une portée de chemin, un versant trop raide pour porter le corps, même à flanc.
fn follow(height: impl Fn(i64, i64) -> i64, line: &[[i64; 2]], reach: i64) -> Option<[i64; 2]> {
    let fine = (reach / 6).max(1);
    // Place, distance parcourue, hauteur.
    let mut walk: Vec<([i64; 2], i64, i64)> = Vec::new();
    let mut gone = 0;
    for (i, &a) in line.iter().enumerate() {
        let b = *line.get(i + 1).unwrap_or(&a);
        let [dx, dz] = [b[0] - a[0], b[1] - a[1]];
        let length = (dx * dx + dz * dz).isqrt();
        let count = (length + fine - 1) / fine;
        for k in 0..count.max(1) {
            let k_of = |d: i64| d * k / count.max(1);
            let p = [a[0] + k_of(dx), a[1] + k_of(dz)];
            walk.push((p, gone + k_of(length), height(p[0], p[1])));
        }
        gone += length;
    }
    let mut far = 0;
    for (i, &(p, from, here)) in walk.iter().enumerate() {
        while far + 1 < walk.len() && walk[far].1 < from + reach {
            far += 1;
        }
        let run = (walk[far].1 - from).max(reach);
        if steepness(walk[far].2 - here, run) > LIMIT_PM {
            // L'endroit exact : la plus forte marche de cette portée.
            let step = |k: &usize| ((walk[k + 1].2 - walk[*k].2).abs(), std::cmp::Reverse(*k));
            return (i..far).max_by_key(step).map(|k| walk[k + 1].0);
        }
        let lean = [[reach, 0], [0, reach]].map(|[x, z]| {
            let back = here - height(p[0] - x, p[1] - z);
            gentler(back, height(p[0] + x, p[1] + z) - here)
        });
        if tilt(lean, reach) > LIMIT_PM {
            return Some(p);
        }
    }
    None
}

/// Raideur en millièmes, arrondie vers le haut.
fn steepness(rise: i64, run: i64) -> i64 {
    (rise.abs() * 1_000 + run - 1) / run
}

/// Comme `Relief::support` : le plus doux des deux côtés, nul au pied d'une paroi ou à son bord.
fn gentler(back: i64, front: i64) -> i64 {
    if back.signum() == front.signum() {
        back.abs().min(front.abs())
    } else {
        0
    }
}

/// Raideur, en millièmes, d'un sol qui monte de tant sur chaque axe.
fn tilt(rises: [i64; 2], run: i64) -> i64 {
    let [x, z] = rises.map(|rise| rise * 1_000 / run);
    x.saturating_mul(x)
        .saturating_add(z.saturating_mul(z))
        .isqrt()
}

#[derive(Clone, Debug)]
pub struct Field {
    side: usize,
    cell_mm: i64,
    heights: Vec<i32>,
    /// Raideur qui porte un corps sur chaque case, en millièmes.
    lean: Vec<i64>,
}

impl Field {
    /// `heights` : `side` × `side` hauteurs en mm, rangée par rangée (z, puis x).
    pub fn new(side: usize, cell_mm: i32, heights: Vec<i32>) -> Option<Self> {
        if !(2..=MAX_SIDE).contains(&side) || cell_mm <= 0 || heights.len() != side * side {
            return None;
        }
        let mut field = Self {
            side,
            cell_mm: i64::from(cell_mm),
            heights,
            lean: Vec::new(),
        };
        field.lean = (0..side * side).map(|i| field.support(i)).collect();
        Some(field)
    }

    fn rise(&self, a: usize, b: usize) -> i64 {
        i64::from(self.heights[b]) - i64::from(self.heights[a])
    }

    fn support(&self, i: usize) -> i64 {
        let axis = |place: usize, stride: usize| {
            let back = (place > 0).then(|| self.rise(i - stride, i));
            let front = (place + 1 < self.side).then(|| self.rise(i, i + stride));
            match (back, front) {
                (Some(b), Some(f)) => gentler(b, f),
                (b, f) => b.or(f).unwrap_or(0).abs(),
            }
        };
        let rises = [axis(i % self.side, 1), axis(i / self.side, self.side)];
        tilt(rises, self.cell_mm)
    }

    /// Raideur du pas, en millièmes. `length` : en millièmes de case.
    fn grade(&self, a: usize, b: usize, length: i64) -> i64 {
        steepness(self.rise(a, b) * 1_000, self.cell_mm * length)
    }

    fn open(&self, a: usize, b: usize, length: i64) -> bool {
        self.lean[b] <= LIMIT_PM && self.grade(a, b, length) <= LIMIT_PM
    }

    /// Coût du pas de `a` à une case voisine, si on peut le faire.
    fn step(&self, a: usize, [dx, dz]: [isize; 2]) -> Option<(usize, i64)> {
        let x = (a % self.side).checked_add_signed(dx)?;
        let z = (a / self.side).checked_add_signed(dz)?;
        if x >= self.side || z >= self.side {
            return None;
        }
        let b = z * self.side + x;
        let slanted = dx != 0 && dz != 0;
        let length = if slanted { DIAGONAL } else { STRAIGHT };
        if !self.open(a, b, length) {
            return None;
        }
        if slanted {
            // Pas de coin de paroi coupé : les deux détours droits doivent passer aussi.
            for c in [a / self.side * self.side + x, z * self.side + a % self.side] {
                if !self.open(a, c, STRAIGHT) || !self.open(c, b, STRAIGHT) {
                    return None;
                }
            }
        }
        let steep = self.grade(a, b, length).max(self.lean[b]);
        let toil = (steep - FREE_PM).max(0) * TOIL_PM / (LIMIT_PM - FREE_PM);
        Some((b, length + length * toil / 1_000))
    }

    fn index(&self, tile: Tile) -> usize {
        let [x, z] = tile.map(|v| v.min(self.side - 1));
        z * self.side + x
    }

    fn tile(&self, i: usize) -> Tile {
        [i % self.side, i / self.side]
    }

    fn apart(&self, a: usize, b: usize) -> [i64; 2] {
        let (a, b) = (self.tile(a), self.tile(b));
        [a[0].abs_diff(b[0]) as i64, a[1].abs_diff(b[1]) as i64]
    }

    /// La ligne droite est-elle libre ? À demander avant de chercher un chemin.
    pub fn clear(&self, from: Tile, to: Tile) -> bool {
        let line = [from, to].map(|t| {
            let [x, z] = self.tile(self.index(t));
            [x as i64 * self.cell_mm, z as i64 * self.cell_mm]
        });
        follow(|x, z| self.height_mm(x, z), &line, self.cell_mm).is_none()
    }

    /// Hauteur entre les cases, linéaire sur chaque axe ; le bord se prolonge à plat.
    fn height_mm(&self, x: i64, z: i64) -> i64 {
        let cell = self.cell_mm;
        let [(x, u), (z, v)] = [x, z].map(|p| {
            let p = p.clamp(0, (self.side as i64 - 1) * cell);
            let i = (p / cell).min(self.side as i64 - 2);
            (i as usize, p - i * cell)
        });
        let row = |z: usize| {
            let at = |x: usize| i64::from(self.heights[z * self.side + x]);
            at(x) * (cell - u) + at(x + 1) * u
        };
        (row(z) * (cell - v) + row(z + 1) * v) / (cell * cell)
    }

    /// Le chemin le moins coûteux. Une case hors de la grille est ramenée au bord.
    pub fn route(&self, from: Tile, to: Tile) -> Route {
        let (start, goal) = (self.index(from), self.index(to));
        let guess = |i: usize| {
            let [x, z] = self.apart(i, goal);
            x.min(z) * DIAGONAL + (x.max(z) - x.min(z)) * STRAIGHT
        };
        let mut cost = vec![i64::MAX; self.heights.len()];
        let mut before = vec![start; self.heights.len()];
        let mut open = BinaryHeap::from([Reverse((guess(start), start))]);
        cost[start] = 0;
        while let Some(Reverse((total, a))) = open.pop() {
            if a == goal {
                break;
            }
            if total > cost[a] + guess(a) {
                continue;
            }
            for way in AROUND {
                let Some((b, price)) = self.step(a, way) else {
                    continue;
                };
                if cost[a] + price < cost[b] {
                    cost[b] = cost[a] + price;
                    before[b] = a;
                    open.push(Reverse((cost[b] + guess(b), b)));
                }
            }
        }
        let far = |i: usize| {
            let [x, z] = self.apart(i, goal);
            x * x + z * z
        };
        let mut at = (0..cost.len())
            .filter(|&i| cost[i] < i64::MAX)
            .min_by_key(|&i| (far(i), cost[i], i))
            .unwrap_or(start);
        let reached = at == goal;
        let mut tiles = vec![self.tile(at)];
        while at != start {
            at = before[at];
            tiles.push(self.tile(at));
        }
        tiles.reverse();
        Route { tiles, reached }
    }
}
