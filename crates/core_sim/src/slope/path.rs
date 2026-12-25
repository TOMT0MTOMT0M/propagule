//! Le chemin de la faune : une petite grille de hauteurs en millimètres, un A* en entiers. Égalités
//! départagées par l'indice de la case : même grille, même chemin.

use std::cmp::Reverse;
use std::collections::BinaryHeap;

/// Cases par côté, au plus.
pub const MAX_SIDE: usize = 64;
/// Tangentes de `TUNING.free` et de `TUNING.limit`, en millièmes, figées en entiers.
pub const FREE_PM: i64 = 577;
pub const LIMIT_PM: i64 = 839;
/// Tangente de `TUNING.perch`.
pub const PERCH_PM: i64 = 700;
/// Où se lit le versant, en portées : `TUNING.broad`.
const BROAD: i64 = super::TUNING.broad as i64;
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
        let around = |x: i64, z: i64| Some(height(p[0] + x * reach, p[1] + z * reach));
        if lean(around, reach) > LIMIT_PM {
            return Some(p);
        }
    }
    None
}

/// Raideur en millièmes, arrondie vers le haut.
fn steepness(rise: i64, run: i64) -> i64 {
    (rise.abs() * 1_000 + run - 1) / run
}

/// La plus douce de deux pentes ; nulle si elles s'opposent.
fn gentler(back: i64, front: i64) -> i64 {
    if back.signum() != front.signum() {
        0
    } else if back.abs() < front.abs() {
        back
    } else {
        front
    }
}

/// Raideur d'une pente donnée par axe, en millièmes.
fn tilt([x, z]: [i64; 2]) -> i64 {
    x.saturating_mul(x)
        .saturating_add(z.saturating_mul(z))
        .isqrt()
}

/// Comme `Relief::support` : le replat le plus doux qui touche le corps, sinon le versant. Plus
/// prudent que lui : la pente sous les pattes compte aussi. En millièmes ; `height` se lit en
/// portées autour du corps, et ne rend rien hors de la grille.
fn lean(height: impl Fn(i64, i64) -> Option<i64>, reach: i64) -> i64 {
    // La plus douce des deux côtés, sur chaque axe, à tant de portées et sur tant de rangées de part
    // et d'autre. Au bord de la grille, un seul côté se lit ; sans aucun, l'axe est plat.
    let sides = |step: i64, rows: i64| {
        [false, true].map(|turned| {
            let mean = |side: i64| {
                let at = |a: i64, k: i64| {
                    let (a, k) = (a * step, k * step);
                    if turned {
                        height(k, a)
                    } else {
                        height(a, k)
                    }
                };
                let rises = (-rows..=rows).filter_map(|k| Some(at(side, k)? - at(0, k)?));
                let (sum, count) = rises.fold((0, 0), |(s, n), rise| (s + rise * side, n + 1));
                (count > 0).then(|| sum * 1_000 / (count * step * reach))
            };
            match (mean(-1), mean(1)) {
                (Some(back), Some(front)) => gentler(back, front),
                (back, front) => back.or(front).unwrap_or(0),
            }
        })
    };
    // Pente moyenne d'un carré de deux portées de côté.
    let patch = |x: i64, z: i64| -> Option<[i64; 2]> {
        let mut sum = [0; 2];
        for k in -1..=1 {
            sum[0] += height(x + 1, z + k)? - height(x - 1, z + k)?;
            sum[1] += height(x + k, z + 1)? - height(x + k, z - 1)?;
        }
        Some(sum.map(|rise| rise * 1_000 / (6 * reach)))
    };
    let local = tilt(sides(1, 0));
    let mut perch = patch(0, 0);
    if perch.is_none_or(|slope| tilt(slope) > FREE_PM) {
        let near = (0..9).filter_map(|i| patch(i % 3 - 1, i / 3 - 1));
        perch = perch.into_iter().chain(near).min_by_key(|&s| tilt(s));
    }
    if perch.is_some_and(|slope| tilt(slope) <= FREE_PM) {
        return local;
    }
    let broad = sides(BROAD, 1);
    let slope = perch.unwrap_or(broad);
    let steeper = if tilt(broad) > tilt(slope) {
        broad
    } else {
        slope
    };
    let share = (tilt(slope) - FREE_PM).clamp(0, PERCH_PM - FREE_PM);
    let blend = |i: usize| slope[i] + (steeper[i] - slope[i]) * share / (PERCH_PM - FREE_PM);
    tilt([blend(0), blend(1)]).max(local)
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
        let at = |x: i64, z: i64| {
            let place = [(i % self.side) as i64 + x, (i / self.side) as i64 + z];
            let [x, z] = place.map(|v| usize::try_from(v).ok().filter(|&v| v < self.side));
            Some(i64::from(self.heights[z? * self.side + x?]))
        };
        lean(at, self.cell_mm)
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
