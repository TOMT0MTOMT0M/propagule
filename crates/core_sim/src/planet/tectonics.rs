//! Continents, mers et massifs d'une planète, tirés par la graine (spec 017, étape 0).
//!
//! On part de vieux continents réunis en un ou plusieurs blocs, faits de noyaux soudés par des
//! chaînes usées. Des plaques les découpent, puis chacune glisse et tourne. On regarde alors ce
//! qui s'est passé en chaque case : une déchirure ouvre une mer dont les deux rives se répondent,
//! un recouvrement dresse une cordillère, un arc d'îles ou un haut plateau. L'idée d'une croûte
//! portée par des plaques vient de Cortial et al. (« Procedural Tectonic Planets », 2019) ; ici le
//! mouvement est appliqué d'un coup, sans pas de temps.

use super::flow::borders_are_sea;
use super::grid::{
    around, blur, column_gap, curve, disc, distance_to, layered, CELLS, COLUMNS, INNER, ROWS,
};
use crate::Rng;
use creature_core::cell::angle::{cos, sin, UNIT};
use std::cmp::Reverse;
use std::collections::BinaryHeap;

/// Aucune plaque : une mer neuve.
const NEW: u8 = u8::MAX;
const HALF: i32 = COLUMNS as i32 / 2;
/// Rangées de part et d'autre de l'équateur où s'ouvre le premier fossé : 15° de latitude.
const TROPIC: i32 = 56;

/// Ce que deux plaques se font à leur frontière.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
#[repr(u8)]
pub enum Margin {
    None,
    /// La plaque passe dessus : cordillère à terre, arc d'îles en mer.
    Over,
    /// Elle plonge : une fosse.
    Under,
    /// Deux continents se heurtent.
    Crash,
    /// Une mer s'ouvre, ou un fossé à terre.
    Rift,
}

/// La croûte d'une planète, avant que la côte soit dessinée.
pub struct Crust {
    /// Altitude en mètres, 0 au niveau de la mer.
    pub real: Vec<i32>,
    /// Plaque de chaque case ; [`NEW`] dans une mer neuve.
    pub plate: Vec<u8>,
    pub margin: Vec<Margin>,
    /// Volcans : centre et rayon en cases.
    pub volcanoes: Vec<(usize, i32)>,
    /// Fond des fossés à terre, une ligne de cases par fossé.
    pub rifts: Vec<Vec<usize>>,
    /// Intérieur calme d'un continent, loin de toute frontière : un fossé peut s'y ouvrir.
    pub calm: Vec<bool>,
}

/// Un noyau de continent : centre, demi-axes en cases, direction du grand axe.
#[derive(Clone, Copy)]
struct Craton {
    at: (i32, i32),
    long: i32,
    wide: i32,
    turn: (i32, i32),
}

/// Le caractère d'une planète.
struct Nature {
    cratons: Vec<Craton>,
    /// Centre de chaque bloc de départ.
    blocks: Vec<(i32, i32)>,
    plates: usize,
    /// Chemin moyen d'une plaque, en cases.
    drift: i32,
    /// Part de croûte continentale et part de terre, en millièmes de la planète.
    crust: i32,
    land: i32,
    /// Ampleur des bombements et des bassins (m).
    swell: i32,
}

/// Une plaque glisse de `slide` cases et tourne autour de `pivot`.
#[derive(Clone, Copy)]
struct Motion {
    pivot: (i32, i32),
    slide: (i32, i32),
    turn: (i32, i32),
    /// Qui passe dessus quand deux fonds de mer se rencontrent.
    rank: i32,
}

fn cell(x: i32, y: i32) -> usize {
    y.clamp(0, ROWS as i32 - 1) as usize * COLUMNS + x.rem_euclid(COLUMNS as i32) as usize
}

fn place(cell: usize) -> (i32, i32) {
    ((cell % COLUMNS) as i32, (cell / COLUMNS) as i32)
}

fn gap(from: i32, to: i32) -> i32 {
    (to - from + HALF).rem_euclid(COLUMNS as i32) - HALF
}

fn heading(rng: &mut Rng) -> (i32, i32) {
    let angle = (rng.next_u64() >> 48) as u16;
    (cos(angle), sin(angle))
}

/// Champ entre 0 et 1 024 : `value` ramené de `low`..`high`, sans cassure.
fn ease(value: i32, low: i32, high: i32) -> i32 {
    let t = (value.clamp(low, high) - low) * 1_024 / (high - low);
    t * t / 1_024 * (3 * 1_024 - 2 * t) / 1_024
}

impl Nature {
    fn draw(rng: &mut Rng) -> Nature {
        let blocks = [1, 1, 2, 2, 3][rng.below(5) as usize];
        let first = rng.below(COLUMNS as u32) as i32;
        let mut nature = Nature {
            cratons: Vec::new(),
            blocks: Vec::new(),
            plates: rng.range(10, 15) as usize,
            drift: rng.range(70, 230),
            crust: rng.range(350, 430),
            land: rng.range(272, 328),
            swell: rng.range(260, 480),
        };
        for block in 0..blocks {
            let x = first + block * COLUMNS as i32 / blocks + rng.range(-90, 90);
            let y = if blocks == 1 {
                rng.range(270, 400)
            } else {
                rng.range(200, 470)
            };
            nature.blocks.push((x, y));
            nature.gather_block((x, y), 9 / blocks + rng.range(0, 2), rng);
        }
        // Terres polaires : une au moins, la glace en a besoin.
        let caps = [1, 2, 2, 3][rng.below(4) as usize];
        for (side, row) in [(1, 62), (2, ROWS as i32 - 63)] {
            if caps & side != 0 {
                for _ in 0..rng.range(1, 3) {
                    let long = rng.range(80, 190);
                    let at = (rng.below(COLUMNS as u32) as i32, row + rng.range(-8, 14));
                    let wide = rng.range(38, 62);
                    let lean = rng.range(-2_500, 2_500) as i16 as u16;
                    nature.cratons.push(Craton {
                        at,
                        long,
                        wide,
                        turn: (cos(lean), sin(lean)),
                    });
                }
            }
        }
        // Éclats de continent, loin des autres.
        for _ in 0..rng.range(3, 7) {
            let at = (rng.below(COLUMNS as u32) as i32, rng.range(110, 560));
            let long = rng.range(26, 62);
            let wide = long * rng.range(35, 75) / 100;
            nature.cratons.push(Craton {
                at,
                long,
                wide,
                turn: heading(rng),
            });
        }
        nature
    }

    /// Un bloc : des noyaux posés l'un contre l'autre.
    fn gather_block(&mut self, center: (i32, i32), count: i32, rng: &mut Rng) {
        let start = self.cratons.len();
        for k in 0..count {
            let long = rng.range(75, 185);
            let wide = long * rng.range(45, 90) / 100;
            let at = if k == 0 {
                center
            } else {
                let pick = start + rng.below(k as u32) as usize;
                let other = self.cratons[pick];
                let (dx, dy) = heading(rng);
                let far = (other.wide + wide) * rng.range(75, 105) / 100;
                let y = other.at.1 + dy * far * 7 / 10 / UNIT;
                (other.at.0 + dx * far * 12 / 10 / UNIT, y.clamp(105, 565))
            };
            self.cratons.push(Craton {
                at,
                long,
                wide,
                turn: heading(rng),
            });
        }
    }
}

/// La croûte d'avant la dérive.
struct Old {
    /// Positif sur un continent, négatif en mer ; environ 8 par case au bord.
    core: Vec<i32>,
    /// Chaînes usées, là où deux noyaux se sont soudés (0 à 1 024).
    belt: Vec<i32>,
}

/// Décalage sinueux des formes, en 256es de case.
fn sway(rng: &mut Rng, layers: &[(usize, i32)], cells: i32) -> [Vec<i32>; 2] {
    std::array::from_fn(|_| {
        let mut shift = layered(rng, layers);
        shift.iter_mut().for_each(|s| *s = *s * cells / 16);
        shift
    })
}

fn old_crust(nature: &Nature, rng: &mut Rng) -> Old {
    let shift = sway(rng, &[(168, 60), (84, 45), (42, 25), (16, 12)], 62);
    let rough = layered(rng, &[(112, 40), (56, 40), (28, 30), (12, 15)]);
    let (mut core, mut belt) = (vec![0; CELLS], vec![0; CELLS]);
    // Plus une chaîne est vieille, plus elle est basse ; certaines ont disparu.
    let ages: Vec<i32> = (0..64).map(|_| rng.range(-15, 125).max(0)).collect();
    for at in 0..CELLS {
        let (x, y) = place(at);
        let (x, y) = (x * 16 + shift[0][at] / 16, y * 16 + shift[1][at] / 16);
        let (mut best, mut next) = (i32::MIN, i32::MIN);
        let mut pair = (0, 0);
        for (rank, craton) in nature.cratons.iter().enumerate() {
            let round = COLUMNS as i32 * 16;
            let dx = (x - craton.at.0 * 16 + round / 2).rem_euclid(round) - round / 2;
            let dy = y - craton.at.1 * 16;
            let (c, s) = craton.turn;
            let bound = |v: i32| v.clamp(-20_000, 20_000);
            let u = bound((dx * c + dy * s) / UNIT * 64 / craton.long);
            let v = bound((dy * c - dx * s) / UNIT * 64 / craton.wide);
            let value = 1_024 - (u * u + v * v).isqrt();
            if value > best {
                (best, next) = (value, best);
                pair = (rank, pair.0);
            } else if value > next {
                next = value;
                pair.1 = rank;
            }
        }
        core[at] = best + rough[at] * 230 / 4_096;
        // Une suture : deux noyaux y pèsent autant, et y sont tous deux chez eux.
        let tie = 1_024 - ease(best - next, 0, 330);
        let age = ages[pair.0.min(pair.1) * 7 % 32 + pair.0.max(pair.1) % 32];
        belt[at] = tie * ease(next, -120, 260) / 1_024 * age / 100;
    }
    // Le seuil donne la part de croûte voulue.
    let level = quantile(&core, nature.crust);
    core.iter_mut().for_each(|value| *value -= level);
    Old { core, belt }
}

/// Valeur que dépassent `share` millièmes des cases.
fn quantile(values: &[i32], share: i32) -> i32 {
    let mut sorted = values.to_vec();
    let rank = CELLS - 1 - CELLS / 1_000 * share as usize;
    *sorted.select_nth_unstable(rank).1
}

/// Plaques de tailles inégales : chacune grandit de proche en proche, à son allure, sur un sol
/// plus ou moins facile. Les frontières suivent donc les faiblesses du terrain.
fn grow_plates(count: usize, rng: &mut Rng) -> (Vec<u8>, Vec<usize>) {
    let grit = layered(rng, &[(84, 60), (42, 60), (16, 40), (6, 25)]);
    let toil: Vec<i32> = grit
        .iter()
        .map(|&g| 40 + (g + 4_096).clamp(0, 8_192) * (g + 4_096).clamp(0, 8_192) / 160_000)
        .collect();
    let mut seeds: Vec<usize> = Vec::new();
    while seeds.len() < count {
        let at = cell(
            rng.below(COLUMNS as u32) as i32,
            rng.range(30, ROWS as i32 - 31),
        );
        let far = |other: &usize| {
            let (dx, dy) = (
                column_gap(at % COLUMNS, other % COLUMNS),
                place(at).1 - place(*other).1,
            );
            dx * dx + dy * dy > 110 * 110
        };
        if seeds.iter().all(far) {
            seeds.push(at);
        }
    }
    let pace: Vec<i32> = seeds.iter().map(|_| rng.range(55, 190)).collect();
    let mut owner = vec![NEW; CELLS];
    let mut open = BinaryHeap::new();
    for (plate, &at) in seeds.iter().enumerate() {
        open.push(Reverse((0i32, at as u32, plate as u8)));
    }
    while let Some(Reverse((far, at, plate))) = open.pop() {
        let at = at as usize;
        if owner[at] != NEW {
            continue;
        }
        owner[at] = plate;
        let (x, y) = place(at);
        for (side, (dx, dy)) in SIDES.into_iter().enumerate() {
            if !(0..ROWS as i32).contains(&(y + dy)) {
                continue;
            }
            let next = cell(x + dx, y + dy);
            // Une plaque ne fait jamais le tour du monde : sa rotation n'aurait plus de sens.
            let wide = column_gap(seeds[plate as usize] % COLUMNS, next % COLUMNS).abs();
            if owner[next] == NEW && wide < HALF - 150 + grit[next] / 30 {
                let step = if side < 4 { 100 } else { 141 };
                let price = toil[next] * step / pace[plate as usize];
                open.push(Reverse((far + price, next as u32, plate)));
            }
        }
    }
    (owner, seeds)
}

const SIDES: [(i32, i32); 8] = [
    (0, -1),
    (-1, 0),
    (1, 0),
    (0, 1),
    (-1, -1),
    (1, -1),
    (-1, 1),
    (1, 1),
];

/// Les blocs se fendent : chaque morceau s'écarte du centre du sien, plus un mouvement propre.
fn motions(
    nature: &Nature,
    old: &Old,
    owner: &[u8],
    seeds: &[usize],
    rng: &mut Rng,
) -> Vec<Motion> {
    let mut sums = vec![[0i64; 3]; seeds.len()];
    for at in 0..CELLS {
        let plate = owner[at] as usize;
        if plate < seeds.len() && old.core[at] > 0 {
            let (x, y) = place(at);
            sums[plate][0] += i64::from(gap(place(seeds[plate]).0, x));
            sums[plate][1] += i64::from(y);
            sums[plate][2] += 1;
        }
    }
    let swing = |sum: &[i64; 3], seed: usize| {
        let (x, y) = place(seed);
        if sum[2] < 400 {
            return ((x, y), false);
        }
        (
            (x + (sum[0] / sum[2]) as i32, (sum[1] / sum[2]) as i32),
            true,
        )
    };
    seeds
        .iter()
        .zip(&sums)
        .enumerate()
        .map(|(plate, (&seed, sum))| {
            let (pivot, carries) = swing(sum, seed);
            let near = nature
                .blocks
                .iter()
                .map(|b| (gap(b.0, pivot.0), pivot.1 - b.1));
            let away = near.min_by_key(|(x, y)| x * x + y * y).unwrap_or((1, 0));
            let long = (away.0 * away.0 + away.1 * away.1).isqrt().max(40);
            let own = heading(rng);
            let speed = nature.drift * rng.range(50, 130) / 100;
            let (out, free) = if carries { (75, 55) } else { (0, 100) };
            let part = |away: i32, own: i32| {
                speed * out / 100 * away / long + speed * free / 100 * own / UNIT
            };
            let slide = (part(away.0, own.0), part(away.1, own.1) * 45 / 100);
            let angle = rng.range(-3_400, 3_400) as i16 as u16;
            let rank = rng.range(0, 99) * 16 + plate as i32;
            Motion {
                pivot,
                slide,
                turn: (cos(angle), sin(angle)),
                rank,
            }
        })
        .collect()
}

impl Motion {
    /// D'où vient ce qui se trouve maintenant en (`x`, `y`).
    fn back(&self, x: i32, y: i32) -> Option<usize> {
        let dx = gap(self.pivot.0 + self.slide.0, x);
        let dy = y - self.pivot.1 - self.slide.1;
        let (c, s) = self.turn;
        let half = UNIT / 2;
        let from_x = self.pivot.0 + (dx * c + dy * s + half).div_euclid(UNIT);
        let from_y = self.pivot.1 + (dy * c - dx * s + half).div_euclid(UNIT);
        (0..ROWS as i32)
            .contains(&from_y)
            .then(|| cell(from_x, from_y))
    }

    /// Vitesse en un point : glissement et rotation.
    fn speed(&self, x: i32, y: i32) -> (i32, i32) {
        let dx = gap(self.pivot.0 + self.slide.0, x);
        let dy = y - self.pivot.1 - self.slide.1;
        (
            self.slide.0 - dy * self.turn.1 / UNIT,
            self.slide.1 + dx * self.turn.1 / UNIT,
        )
    }
}

/// Le monde après la dérive.
struct Now {
    plate: Vec<u8>,
    core: Vec<i32>,
    belt: Vec<i32>,
    /// Une plaque par bit : toutes celles qui se recouvrent ici.
    stack: Vec<u16>,
    /// Second continent sous le premier : sa valeur `core`, négative s'il n'y en a pas.
    crush: Vec<i32>,
}

fn drifted(old: &Old, owner: &[u8], motions: &[Motion]) -> Now {
    let mut now = Now {
        plate: vec![NEW; CELLS],
        core: vec![-1_000; CELLS],
        belt: vec![0; CELLS],
        stack: vec![0; CELLS],
        crush: vec![-1_000; CELLS],
    };
    for at in 0..CELLS {
        let (x, y) = place(at);
        let mut best = i32::MIN;
        for (plate, motion) in motions.iter().enumerate() {
            let Some(from) = motion.back(x, y) else {
                continue;
            };
            // Une case de tolérance : la rotation laisserait sinon des fentes.
            let mine = |at: usize| owner[at] == plate as u8;
            let (fx, fy) = place(from);
            if !mine(from) && !SIDES[..4].iter().any(|s| mine(cell(fx + s.0, fy + s.1))) {
                continue;
            }
            let core = old.core[from];
            // Un continent passe toujours sur un fond de mer.
            let score = if core > -60 {
                10_000 + core
            } else {
                motion.rank
            };
            now.stack[at] |= 1 << plate;
            if score > best {
                now.crush[at] = now.crush[at].max(if best > i32::MIN {
                    now.core[at]
                } else {
                    -1_000
                });
                best = score;
                now.plate[at] = plate as u8;
                now.core[at] = core;
                now.belt[at] = old.belt[from];
            } else {
                now.crush[at] = now.crush[at].max(core);
            }
        }
    }
    now
}

/// Ce que fait chaque frontière, et sa force de 0 à 1 024.
fn borders(now: &Now, motions: &[Motion], rng: &mut Rng) -> (Vec<Margin>, Vec<i32>) {
    // Une plongée sur trois entre deux fonds de mer s'est arrêtée : tout arc n'est pas vivant.
    let count = motions.len();
    let alive: Vec<bool> = (0..count * count).map(|_| rng.below(3) > 0).collect();
    let mut margin = vec![Margin::None; CELLS];
    let mut force = vec![0; CELLS];
    for at in INNER {
        let mine = now.plate[at];
        for next in &around(at)[..4] {
            let theirs = now.plate[*next];
            if theirs == mine {
                continue;
            }
            if mine == NEW || theirs == NEW {
                if mine != NEW {
                    margin[at] = Margin::Rift;
                }
                continue;
            }
            let here = now.stack[at] >> theirs & 1 == 1;
            let there = now.stack[*next] >> mine & 1 == 1;
            if !here && !there {
                continue;
            }
            let ground = now.core[at] > -60;
            let other = now.core[*next] > -60;
            let pair = usize::from(mine.min(theirs)) * count + usize::from(mine.max(theirs));
            if !ground && !other && !alive[pair] {
                continue;
            }
            let over = match (ground, other) {
                (true, false) => true,
                (false, true) => false,
                _ => here,
            };
            margin[at] = match over {
                true if ground && other => Margin::Crash,
                true => Margin::Over,
                false => Margin::Under,
            };
            let (x, y) = place(at);
            let (a, b) = (
                motions[mine as usize].speed(x, y),
                motions[theirs as usize].speed(x, y),
            );
            let (dx, dy) = (a.0 - b.0, a.1 - b.1);
            force[at] = ((dx * dx + dy * dy).isqrt() * 1_024 / 160).min(1_024);
        }
    }
    (margin, force)
}

/// La planète entière. `rng` ne sert qu'à elle.
pub fn crust(rng: &mut Rng) -> Crust {
    let nature = Nature::draw(rng);
    let old = old_crust(&nature, rng);
    let (owner, seeds) = grow_plates(nature.plates, rng);
    let motions = motions(&nature, &old, &owner, &seeds, rng);
    let now = drifted(&old, &owner, &motions);
    let (margin, force) = borders(&now, &motions, rng);
    let mut build = Build {
        nature,
        now,
        margin,
        force,
        motions,
        volcanoes: Vec::new(),
    };
    let mut real = build.platform(rng);
    build.raise_chains(&mut real, rng);
    let calm: Vec<bool> = (0..CELLS).map(|at| build.calm(at)).collect();
    let rifts = build.open_rifts(&mut real, &calm, rng);
    build.light_hotspots(&mut real, rng);
    build.roughen(&mut real, rng);
    build.set_sea(&mut real, rng);
    debug_assert!(borders_are_sea(
        &real.iter().map(|&m| m > 0).collect::<Vec<_>>()
    ));
    let Build {
        now,
        margin,
        volcanoes,
        ..
    } = build;
    Crust {
        real,
        plate: now.plate,
        margin,
        volcanoes,
        rifts,
        calm,
    }
}

/// La case est-elle à plus de `least` cases de tout volcan ?
pub fn apart(volcanoes: &[(usize, i32)], at: usize, least: i32) -> bool {
    volcanoes.iter().all(|&(other, _)| {
        let dx = column_gap(at % COLUMNS, other % COLUMNS);
        let dy = place(at).1 - place(other).1;
        dx * dx + dy * dy > least * least
    })
}

/// La ligne d'un fossé à partir de `start`, tant que la croûte est calme ; rien si elle est courte.
pub fn tear(start: usize, calm: &dyn Fn(usize) -> bool, rng: &mut Rng) -> Option<Vec<usize>> {
    let mut angle = (rng.next_u64() >> 48) as u16;
    let (mut x, mut y) = (place(start).0 * 256, place(start).1 * 256);
    let mut line = Vec::new();
    for _ in 0..rng.range(80, 190) {
        angle = angle.wrapping_add(rng.range(-750, 750) as i16 as u16);
        x += cos(angle) / 16;
        y += sin(angle) / 16;
        let at = cell(x / 256, y / 256);
        if !calm(at) {
            break;
        }
        line.push(at);
    }
    (line.len() >= 70).then_some(line)
}

/// Volcans d'un fossé, sur son épaule.
pub fn light_rift(line: &[usize], volcanoes: &mut Vec<(usize, i32)>, rng: &mut Rng) {
    for &at in line.iter().step_by(28).skip(1) {
        if apart(volcanoes, at, 26) {
            volcanoes.push((
                cell(place(at).0 + 7, place(at).1 + rng.range(-4, 4)),
                rng.range(5, 8),
            ));
        }
    }
}

/// Creuse les fossés et lève leurs épaules, là où `ground` est de la terre.
pub fn carve(
    real: &mut [i32],
    rifts: &[Vec<usize>],
    ground: &dyn Fn(usize) -> bool,
    rng: &mut Rng,
) {
    let mut deep = vec![false; CELLS];
    rifts.iter().flatten().for_each(|&at| deep[at] = true);
    let mut far = distance_to(|at| deep[at]);
    // Le fossé s'ouvre au milieu et se perd à ses deux bouts.
    let mut open = vec![0; CELLS];
    for line in rifts {
        for (k, &at) in line.iter().enumerate() {
            let end = k.min(line.len() - k) as i32;
            for (near, away) in disc(at, 40) {
                open[near] = open[near].max(ease(end, 0, 34) - away * 16);
            }
        }
    }
    blur(&mut open, 4);
    let ragged = layered(rng, &[(42, 50), (21, 40), (12, 30)]);
    for at in 0..CELLS {
        if far[at] < 4_000 && ground(at) {
            let hold = open[at].clamp(0, 1_024);
            far[at] = (far[at] + ragged[at] * 260 / 4_096).max(0);
            let floor = curve(&[(250, 1_024), (600, 0)], far[at]) * hold / 1_024;
            let rise = curve(&[(250, 0), (650, 800), (1_100, 560), (4_000, 0)], far[at]);
            real[at] += (90 - real[at]).min(0) * floor / 1_024;
            real[at] += rise * hold / 1_024 * (3_600 + ragged[at]) / 4_096;
        }
    }
}

struct Build {
    nature: Nature,
    now: Now,
    margin: Vec<Margin>,
    force: Vec<i32>,
    motions: Vec<Motion>,
    volcanoes: Vec<(usize, i32)>,
}

/// Altitude (m) selon `core` : fond de mer, talus, plateau continental, plaines, intérieur.
const PLATFORM: &[(i32, i32)] = &[
    (-420, -4_700),
    (-190, -3_300),
    (-110, -420),
    (-60, -170),
    (0, -40),
    (70, 90),
    (220, 230),
    (600, 420),
];
/// Voir [`wear_down`] : altitude (m) des massifs, et celle qu'il ne touche pas.
const HIGH_M: i32 = 1_000;
const LOW_M: i32 = 350;
/// Profondeur (m) selon la distance à la dorsale (cases).
const SEAFLOOR: &[(i32, i32)] = &[
    (0, -2_500),
    (4, -2_900),
    (30, -3_900),
    (110, -4_800),
    (200, -5_300),
];
/// Profil d'une cordillère ou d'un arc (millièmes) selon la distance à la fosse (cases).
const ARC: &[(i32, i32)] = &[
    (0, 0),
    (5, 150),
    (11, 900),
    (16, 1_000),
    (24, 620),
    (38, 180),
    (56, 0),
];

impl Build {
    /// Continents et fonds de mer, sans montagnes.
    fn platform(&mut self, rng: &mut Rng) -> Vec<i32> {
        let now = &mut self.now;
        let fresh: Vec<bool> = now.plate.iter().map(|&p| p == NEW).collect();
        let to_gap = distance_to(|at| fresh[at]);
        let to_old = distance_to(|at| !fresh[at]);
        let (ridge, shore) = distance_to_ridge(&now.plate);
        let banks = now.core.clone();
        let bulge = layered(rng, &[(224, 55), (112, 45), (56, 30)]);
        let ragged = layered(rng, &[(56, 45), (28, 50), (14, 40), (7, 20)]);
        (0..CELLS)
            .map(|at| {
                let core = &mut now.core[at];
                if fresh[at] {
                    // La déchirure : talus raide, puis fond de plus en plus jeune vers la dorsale.
                    *core = banks[shore[at] as usize].min(-10) - to_old[at] / 100 * 34;
                } else {
                    // Le bord déchiré s'abaisse vers la mer neuve.
                    let torn = to_gap[at] * 9 / 100 - 10 + ragged[at] * 130 / 4_096;
                    *core = (*core).min(torn);
                }
                let shelf = curve(PLATFORM, *core);
                let deep = curve(SEAFLOOR, ridge[at] / 100);
                let base = if *core < -110 && ridge[at] < 90_000 {
                    shelf.max(deep)
                } else {
                    shelf
                };
                let inside = ease(*core, -120, 160);
                base + bulge[at] * self.nature.swell / 4_096 * inside / 1_024
            })
            .collect()
    }

    /// Cordillères, arcs, fosses, chocs de continents et vieilles chaînes.
    fn raise_chains(&mut self, real: &mut [i32], rng: &mut Rng) {
        let along = layered(rng, &[(96, 55), (42, 50), (21, 30)]);
        let spine = layered(rng, &[(28, 60), (14, 45), (7, 25)]);
        let shift = sway(rng, &[(56, 60), (28, 45), (12, 25)], 16);
        let bend = |field: Vec<i32>| -> Vec<i32> {
            let look = |at| super::relief::sample(&field, at, shift[0][at], shift[1][at]);
            (0..CELLS).map(look).collect()
        };
        let margin = &self.margin;
        let over = bend(distance_to(|at| margin[at] == Margin::Over));
        let under = distance_to(|at| margin[at] == Margin::Under);
        let force = spread(&self.force, margin);
        // Le choc : la bande où deux continents se recouvrent, et sa largeur.
        let crash: Vec<bool> = (0..CELLS)
            .map(|at| self.now.crush[at] > -40 && self.now.core[at] > -40)
            .collect();
        let to_crash = bend(distance_to(|at| crash[at]));
        let within = bend(distance_to(|at| !crash[at]));
        for at in 0..CELLS {
            let hold = (1_024 + along[at] / 3).clamp(200, 1_700);
            let ground = ease(self.now.core[at], -90, 40);
            // La distance se compte du même côté : une fosse plus proche que le front est en face.
            let ahead = under[at] < over[at];
            let mut up = 0;
            if !ahead && over[at] < 6_000 {
                let shape = curve(ARC, over[at] / 100);
                let land = shape * 3_700 / 1_000 * ground / 1_024;
                let sea = shape * 4_700 / 1_000 * (1_024 - ground) / 1_024;
                let crest = 1_024 + spine[at] / 6;
                up = (land + sea) * hold / 1_024 * crest / 1_024 * force[at] / 1_024;
            }
            if ahead && under[at] < 900 {
                real[at] -= (900 - under[at]) * 4;
            }
            let crash = if within[at] > 0 {
                // Les plus hautes crêtes au bord, le haut plateau derrière.
                curve(
                    &[
                        (0, 2_400),
                        (800, 4_700),
                        (1_700, 3_500),
                        (3_000, 1_700),
                        (4_500, 700),
                        (7_000, 350),
                    ],
                    within[at],
                )
            } else {
                curve(
                    &[(0, 2_400), (700, 1_200), (1_800, 450), (4_000, 0)],
                    to_crash[at],
                )
            };
            let crash =
                crash * hold.min(1_250) / 1_024 * (1_024 + spine[at] / 8) / 1_024 * ground / 1_024;
            let relic = (1_024 + along[at] * 2 / 5 + spine[at] / 4).clamp(0, 2_400);
            let worn = self.now.belt[at] * relic / 1_024;
            let worn = worn * 1_350 / 1_024 * ground / 1_024;
            real[at] += up.max(crash).max(worn) + up.min(crash) / 4;
        }
        self.light_arcs(&over, &under, &force, rng);
    }

    /// Volcans en arrière des fosses.
    fn light_arcs(&mut self, over: &[i32], under: &[i32], force: &[i32], rng: &mut Rng) {
        for _ in 0..60_000 {
            let at = rng.below(CELLS as u32) as usize;
            let back = (1_000..1_900).contains(&over[at]) && under[at] > over[at];
            if back && force[at] > 420 && apart(&self.volcanoes, at, 44) {
                self.volcanoes.push((at, rng.range(4, 8)));
            }
        }
    }

    fn calm(&self, at: usize) -> bool {
        self.now.core[at] > 110 && self.now.crush[at] < -100 && self.force[at] == 0
    }

    /// Fossés au cœur des continents : une vallée entre deux épaules relevées.
    fn open_rifts(&mut self, real: &mut [i32], calm: &[bool], rng: &mut Rng) -> Vec<Vec<usize>> {
        let mut rifts = Vec::new();
        let wanted = rng.range(1, 2) as usize;
        for time in 0..4_000 {
            if rifts.len() == wanted {
                break;
            }
            let start = rng.below((CELLS - 220 * COLUMNS) as u32) as usize + 110 * COLUMNS;
            // Le premier s'ouvre sous les tropiques, si un continent calme y est : `births.rs` y
            // cherche un grand lac chaud.
            let far = place(start).1 - ROWS as i32 / 2;
            if rifts.is_empty() && time < 3_000 && far.abs() > TROPIC {
                continue;
            }
            if !calm[start] {
                continue;
            }
            let Some(line) = tear(start, &|at| calm[at], rng) else {
                continue;
            };
            light_rift(&line, &mut self.volcanoes, rng);
            rifts.push(line);
        }
        carve(real, &rifts, &|at| self.now.core[at] > 0, rng);
        rifts
    }

    /// Points chauds : un chapelet d'îles de plus en plus basses, à rebours de la plaque.
    fn light_hotspots(&mut self, real: &mut [i32], rng: &mut Rng) {
        let lumps = layered(rng, &[(28, 80), (14, 70), (7, 50)]);
        for _ in 0..rng.range(4, 7) {
            let at = cell(
                rng.below(COLUMNS as u32) as i32,
                rng.range(80, ROWS as i32 - 81),
            );
            let (mut x, mut y) = place(at);
            let motion = self.motions.get(self.now.plate[at] as usize);
            let (dx, dy) = motion.map_or((60, 20), |motion| motion.speed(x, y));
            let long = (dx * dx + dy * dy).isqrt().max(1);
            let mut bend = rng.range(-40, 40);
            let sea = self.now.core[at] < -110;
            for k in 0..if sea { rng.range(4, 8) } else { 1 } {
                let here = cell(x, y);
                let wide = (rng.range(7, 12) - k).max(4);
                let high = if sea {
                    5_900 - k * 420 + rng.range(-500, 400)
                } else {
                    700
                };
                // Sur une dorsale, déjà haute, l'île ne devient pas un continent.
                let high = high.min(1_500 - real[here]).max(300);
                for (near, far) in disc(here, wide * 6) {
                    let away =
                        (far * 10_000).isqrt() * (4_096 + lumps[near] * 5 / 4).max(1_500) / 4_096;
                    let part = (1_000 - away * 10 / (wide * 2)).max(0);
                    real[near] += high * part / 1_000 * part / 1_000;
                }
                if k < 3 && apart(&self.volcanoes, here, 14) {
                    self.volcanoes.push((here, wide.min(8)));
                }
                let step = rng.range(11, 19);
                x -= (dx * 100 - dy * bend) * step / long / 100;
                y -= (dy * 100 + dx * bend) * step / long / 100;
                bend += rng.range(-18, 18);
                if !(40..ROWS as i32 - 40).contains(&y) {
                    break;
                }
            }
        }
    }

    /// Détail des terres et des côtes, plus ou moins fort selon le pays : côtes unies ici,
    /// déchiquetées là, surtout au froid et au pied des montagnes.
    fn roughen(&mut self, real: &mut [i32], rng: &mut Rng) {
        let fine = layered(rng, &[(42, 40), (21, 45), (12, 35), (6, 22)]);
        let mood = layered(rng, &[(168, 60), (84, 60)]);
        for at in 0..CELLS {
            let cold = (place(at).1 - ROWS as i32 / 2).abs().clamp(170, 270) - 170;
            let part = 90 + ease(mood[at], -500, 2_200) * 330 / 1_024 + cold * 2;
            let steep = real[at].clamp(0, 2_000) / 6;
            // Les îles nées au large ont, elles aussi, une côte découpée.
            let sunk = ease(self.now.core[at], -140, -20).max(ease(real[at], -1_800, -200));
            real[at] += fine[at] * (part + steep) / 4_096 * sunk / 1_024;
        }
    }

    /// Mer libre aux deux bords, puis niveau de la mer d'après la part de terre voulue.
    fn set_sea(&mut self, real: &mut [i32], rng: &mut Rng) {
        let floes = layered(rng, &[(168, 60), (84, 50), (42, 40), (16, 20)]);
        for (at, height) in real.iter_mut().enumerate() {
            let y = place(at).1;
            let edge = y.min(ROWS as i32 - 1 - y) - 30 - floes[at] * 30 / 4_096;
            if edge < 22 {
                *height -= (22 - edge) * 60;
            }
            // Rien que de l'eau contre les bords.
            let shut = (16 - y.min(ROWS as i32 - 1 - y)).max(0);
            *height -= shut * 500;
        }
        let level = quantile(real, self.nature.land);
        for height in real.iter_mut() {
            *height -= level;
            // Le large ne bouge pas : seul le plateau continental se couvre ou se découvre.
            if *height == 0 {
                *height = -1;
            }
        }
        wear_down(real);
        for row in [0, ROWS - 1] {
            real[row * COLUMNS..(row + 1) * COLUMNS].fill(-3_000);
        }
    }
}

/// Rabote les massifs d'une planète qui en a trop : un huitième des terres au plus dépasse `HIGH_M`.
/// Les plus hauts sommets restent.
fn wear_down(real: &mut [i32]) {
    let mut dry: Vec<i32> = real.iter().copied().filter(|&metres| metres > 0).collect();
    let rank = dry.len() * 7 / 8;
    let high = *dry.select_nth_unstable(rank).1;
    if high <= HIGH_M {
        return;
    }
    let part = (HIGH_M - LOW_M) * 1_024 / (high - LOW_M);
    for height in real.iter_mut().filter(|height| **height > LOW_M) {
        let kept = part + (1_024 - part) * ease(*height, 3_200, 5_600) / 1_024;
        *height = LOW_M + (*height - LOW_M) * kept / 1_024;
    }
}

/// Distance (centièmes de case) à la dorsale : au milieu d'une mer neuve, là où l'on est aussi
/// près d'une rive que de l'autre. Et, pour chaque case, la rive d'où elle s'est écartée.
fn distance_to_ridge(plate: &[u8]) -> (Vec<i32>, Vec<u32>) {
    let mut near = plate.to_vec();
    let mut from: Vec<u32> = (0..CELLS as u32).collect();
    let mut open: Vec<usize> = INNER.filter(|&at| plate[at] != NEW).collect();
    let mut next = 0;
    while next < open.len() {
        let at = open[next];
        next += 1;
        if !INNER.contains(&at) {
            continue;
        }
        for n in around(at) {
            if near[n] == NEW {
                near[n] = near[at];
                from[n] = from[at];
                open.push(n);
            }
        }
    }
    let ridge = distance_to(|at| {
        INNER.contains(&at)
            && plate[at] == NEW
            && around(at)[..4].iter().any(|&n| near[n] != near[at])
    });
    (ridge, from)
}

/// La force du front le plus proche, en chaque case.
fn spread(force: &[i32], margin: &[Margin]) -> Vec<i32> {
    let mut out = force.to_vec();
    let mut seen: Vec<bool> = margin
        .iter()
        .map(|&m| matches!(m, Margin::Over | Margin::Crash))
        .collect();
    let mut open: Vec<usize> = INNER.filter(|&at| seen[at]).collect();
    let mut next = 0;
    while next < open.len() {
        let at = open[next];
        next += 1;
        if !INNER.contains(&at) {
            continue;
        }
        for n in around(at) {
            if !seen[n] {
                seen[n] = true;
                out[n] = out[at];
                open.push(n);
            }
        }
    }
    blur(&mut out, 4);
    out
}
