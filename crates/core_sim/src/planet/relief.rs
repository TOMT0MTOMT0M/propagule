//! Des continents à un relief praticable à pied (spec 017, étape 0).
//!
//! L'altitude naturelle (`tectonics.rs`) n'est jamais recopiée : la condensation multiplie les pentes par 50. Elle
//! ne donne que les continents et la place des massifs, sous la forme d'une hauteur visée. Le
//! relief naît de l'équilibre entre une poussée vers cette hauteur, l'érosion par les cours
//! d'eau (loi de puissance, schéma implicite de Braun et Willett, 2013) et un angle de talus.

use super::births::{lies_low, Births, LAKE_RANK, RING_RANK};
use super::flow::flood;
use super::grid::{
    around, blur, curve, disc, distance_to, layered, lower_envelope, noise, round_envelope,
    step_mm, CELLS, CELL_MM, COLUMNS, INNER, ROWS,
};
use super::passages::{join_lands, sink_specks, Links};
use super::shore::{distance_mm, groups, lay_shore, lowest_mm, outline};
use super::tectonics::{crust, Margin};
use super::view::Subject;
use super::water::around_line;
use crate::Rng;

/// Hauteur visée (m) selon l'altitude naturelle lissée (m) : plaines presque plates, massifs qui
/// montent surtout en leur centre.
const HEIGHTS: &[(i32, i32)] = &[
    (0, 5),
    (150, 14),
    (400, 30),
    (800, 62),
    (1_500, 140),
    (2_500, 330),
    (4_000, 760),
    (5_500, 1_000),
];
/// Profondeur (m) selon la profondeur naturelle (m).
const DEPTHS: &[(i32, i32)] = &[(0, 2), (200, 22), (3_000, 90), (6_000, 150), (11_000, 260)];

/// Montée admise par pas de 48 m (mm) pour l'ensemble d'un massif.
const FLANK: i32 = 13_500;

/// Entaille la plus profonde à la sortie d'une cuvette.
const DEEPEST_NOTCH_MM: i32 = 14_000;
/// Pas d'érosion, et pas au bout desquels la poussée atteint toute la hauteur visée. Le réseau de
/// vallées se choisit au début, sur un sol presque plat : il se ramifie au lieu de filer tout
/// droit le long des versants.
const EROSION_STEPS: usize = 22;
const GROWTH_STEPS: usize = 14;
/// Force du courant, en 1 024es, pour une case drainée.
const STREAM_POWER: i64 = 14_000;
/// Racine du débit où naît un cours d'eau : une douzaine de cases drainées. En deçà, un versant.
const SPRING: i32 = 5;

/// Une île plus petite que cela (cases) ne sort pas de l'eau.
const SPECK: usize = 9;

/// Continents et mers, avant toute hauteur jouable.
pub struct Continents {
    pub land: Vec<bool>,
    /// Distance à la côte en millimètres, positive à terre, négative en mer.
    pub reach: Vec<i32>,
    /// Altitude naturelle en mètres au-dessus de la mer.
    pub real: Vec<i32>,
    /// Terres de plus de 10 km², toutes reliées.
    pub main: Vec<bool>,
    /// Rang de la terre de chaque case, `u16::MAX` en mer.
    pub piece: Vec<u16>,
    /// Cases à passer d'île en île sur chaque liaison entre deux terres.
    pub seas: Vec<usize>,
    /// Volcans : centre et rayon en cases.
    pub volcanoes: Vec<(usize, i32)>,
    /// Fossés à terre, une ligne de cases chacun.
    pub rifts: Vec<Vec<usize>>,
    /// Frontières des plaques, et intérieurs calmes : là où un volcan ou un fossé peut naître.
    pub margin: Vec<Margin>,
    pub calm: Vec<bool>,
    /// Fond de la mer (mm, négatif) : il ne doit rien au relief, on le connaît d'avance.
    pub bed: Vec<i32>,
}

/// `draws` : un tirage pour la croûte, un pour la côte, un pour les liaisons. `beach` : celui que
/// recevra [`finish`].
pub fn continents(draws: &mut [Rng; 3], beach: &mut Rng) -> Continents {
    let [rock, coast, links] = draws;
    let crust = crust(rock);
    let mut land: Vec<bool> = crust.real.iter().map(|&metres| metres > 0).collect();
    sink_specks(&mut land, SPECK);
    let mut field = outline(&crust.real, &land, coast);
    let Links { main, seas } = join_lands(&mut field, &crust.real, links);
    let land: Vec<bool> = field.iter().map(|&value| value > 0).collect();
    debug_assert!(super::flow::borders_are_sea(&land));
    let reach = distance_mm(&field);
    let mut bed = vec![0; CELLS];
    lay_shore(&mut bed, &reach, &open_sea(&crust.real), beach);
    Continents {
        bed,
        reach,
        piece: pieces(&land),
        land,
        real: crust.real,
        main,
        seas,
        volcanoes: crust.volcanoes,
        rifts: crust.rifts,
        margin: crust.margin,
        calm: crust.calm,
    }
}

/// Rang de chaque terre, une fois les liaisons posées : deux terres jointes par un isthme n'en font
/// qu'une. `u16::MAX` en mer.
fn pieces(land: &[bool]) -> Vec<u16> {
    let mut piece = vec![u16::MAX; CELLS];
    for (rank, cells) in groups(|cell| land[cell]).iter().enumerate() {
        cells.iter().for_each(|&cell| piece[cell] = rank as u16);
    }
    piece
}

/// Le relief avant les lieux : hauteur (mm) et pente des versants (mm par pas de 48 m).
pub struct Rough {
    pub height: Vec<i32>,
    talus: Vec<i32>,
}

/// Le relief en construction, en millimètres.
pub struct Relief {
    pub height: Vec<i32>,
    /// Matière tombée au pied des pentes.
    pub scree: Vec<i32>,
}

/// Massifs et vallées érodés, avant que les lieux soient choisis. `runoff` : part de pluie qui ruisselle sur chaque case, de 1 à 100. `hard` :
/// dureté de la roche, de 0 à 1 024.
pub fn sculpt(world: &Continents, runoff: &[i32], hard: &[i32], rng: &mut Rng) -> Rough {
    let land = &world.land;
    let Uplift {
        target,
        talus,
        brake,
    } = wanted_height(world, hard, rng);
    let mut height = first_ground(world, rng);
    let warp = Warp::new(rng);
    let (target, slopes) = (warp.bend(&target), warp.bend(&talus));
    let (reach, hardness) = (warp.bend(&world.reach), warp.bend(&brake));
    let dry = |cell: usize| INNER.contains(&cell) && reach[cell] > 0;
    let bent: Vec<bool> = (0..CELLS).map(dry).collect();
    // Blocs et replats qui détournent l'eau : sans eux, elle file tout droit sur un versant uni.
    let snags: Vec<i32> = slopes
        .iter()
        .map(|&slope| slope / 64 * rng.range(-56, 56))
        .collect();
    for step in 1..=EROSION_STEPS {
        let part = (step * 1_024 / GROWTH_STEPS).min(1_024) as i64;
        erode(&mut height, &target, part, &snags, &bent, runoff, &hardness);
        round_envelope(&mut height, &bent, &slopes);
    }
    widen_valleys(&mut height, &bent, runoff, slopes);
    let mut height = warp.straighten(&height);
    for (height, &dry) in height.iter_mut().zip(land) {
        *height = if dry { (*height).max(1_000) } else { 0 };
    }
    round_envelope(&mut height, land, &talus);
    let mut talus = talus;
    super::cones::raise(&mut height, &mut talus, world, rng);
    Rough { height, talus }
}

/// Finit le relief : dix lieux adoucis s'ils sont choisis, éboulis, crêtes, rivage.
pub fn finish(world: &Continents, births: Option<&Births>, rough: &Rough, rng: &mut Rng) -> Relief {
    let land = &world.land;
    let mut height = rough.height.clone();
    let talus = &rough.talus;
    if let Some(births) = births {
        level_places(&mut height, world, births);
    }
    let scree = settle(&mut height, land, talus);
    round_off(&mut height, land);
    lay_shore(&mut height, &world.reach, &open_sea(&world.real), rng);
    breach(&mut height, land);
    for (height, &reach) in height.iter_mut().zip(&world.reach) {
        if reach > 0 {
            *height = (*height).max(lowest_mm(reach)).max(20);
        }
    }
    Relief { height, scree }
}

/// Dureté de la roche, de 0 (tendre) à 1 024 : elle raidit les versants et freine les cours d'eau.
pub fn rock(rng: &mut Rng) -> Vec<i32> {
    let bars = layered(rng, &[(28, 70), (12, 45), (6, 25)]);
    bars.iter().map(|&bar| smooth(bar, -900, 1_500)).collect()
}

/// 0 sous `low`, 1 024 au-dessus de `high`, sans cassure entre les deux.
fn smooth(value: i32, low: i32, high: i32) -> i32 {
    let t = (value.clamp(low, high) - low) * 1_024 / (high - low);
    t * t / 1_024 * (3 * 1_024 - 2 * t) / 1_024
}

/// Déplacement lent et sinueux de la grille. L'érosion se calcule sur une grille courbée puis le
/// relief est redressé : les vallées, qui suivent les huit directions de la grille de calcul,
/// n'en suivent plus aucune dans le monde.
struct Warp([Vec<i32>; 2]);

impl Warp {
    fn new(rng: &mut Rng) -> Warp {
        // En 256es de case : huit cases, puis deux.
        let mut axis = || {
            let shifts = layered(rng, &[(28, 85), (12, 45)]);
            shifts.iter().map(|&s| s * 8 * 256 / 4_096).collect()
        };
        Warp([axis(), axis()])
    }

    /// Le champ du monde vu depuis la grille courbée.
    fn bend(&self, field: &[i32]) -> Vec<i32> {
        (0..CELLS)
            .map(|cell| sample(field, cell, self.0[0][cell], self.0[1][cell]))
            .collect()
    }

    /// L'inverse : pour chaque case du monde, la place de la grille courbée qui la regarde.
    fn straighten(&self, field: &[i32]) -> Vec<i32> {
        (0..CELLS)
            .map(|cell| {
                let (mut x, mut y) = (0, 0);
                for _ in 0..4 {
                    let next = (
                        sample(&self.0[0], cell, x, y),
                        sample(&self.0[1], cell, x, y),
                    );
                    (x, y) = (-next.0, -next.1);
                }
                sample(field, cell, x, y)
            })
            .collect()
    }
}

/// Valeur d'un champ à côté d'une case, à (`x`, `y`) 256es de case : interpolée entre quatre.
pub fn sample(field: &[i32], cell: usize, x: i32, y: i32) -> i32 {
    let row = ((cell / COLUMNS) as i32 * 256 + y).clamp(0, (ROWS as i32 - 1) * 256 - 1);
    let column = ((cell % COLUMNS) as i32 * 256 + x).rem_euclid(COLUMNS as i32 * 256);
    let (top, left) = ((row / 256) as usize * COLUMNS, (column / 256) as usize);
    let right = (left + 1) % COLUMNS;
    let (fy, fx) = (i64::from(row % 256), i64::from(column % 256));
    let line = |start: usize| {
        i64::from(field[start + left]) * (256 - fx) + i64::from(field[start + right]) * fx
    };
    ((line(top) * (256 - fy) + line(top + COLUMNS) * fy) >> 16) as i32
}

/// Le sol d'avant l'érosion : presque plat, bosselé au hasard, à peine penché vers la mer.
fn first_ground(world: &Continents, rng: &mut Rng) -> Vec<i32> {
    let bumps = layered(rng, &[(28, 70), (14, 70), (7, 60), (4, 40)]);
    (0..CELLS)
        .map(|cell| {
            if !world.land[cell] {
                return 0;
            }
            let inland = (world.reach[cell] / 100).min(8_000);
            let grain = rng.range(0, 1_500);
            500 + inland + grain + (bumps[cell] + 4_096).max(0) * 3
        })
        .collect()
}

/// Hauteur du pays autour du lac nommé, au moins.
const LAKE_SHOULDER: i32 = 17_000;

/// Adoucit le sol autour des dix lieux. Ceux du rivage restent au ras de la mer : delta, lagon,
/// rive.
fn level_places(height: &mut [i32], world: &Continents, births: &Births) {
    for (rank, (&center, (subject, _))) in births.cells.iter().zip(births.views).enumerate() {
        if lies_low(rank) {
            sink(height, &world.land, center);
        }
        // Au pied d'un volcan ou d'un versant, une terrasse étroite : le relief est le sujet.
        let steep = [Subject::Volcano, Subject::Slope].contains(&subject);
        let shore = !steep && world.reach[center] < 8 * CELL_MM;
        let ring = if steep { 9 } else { 30 };
        let middle = if shore {
            3_000
        } else if center == births.cells[LAKE_RANK] {
            height[center].max(LAKE_SHOULDER)
        } else {
            height[center].max(8_000)
        };
        for (cell, far) in disc(center, 5) {
            if world.land[cell] {
                let part = (ring - far).max(0);
                height[cell] += (middle - height[cell]) / (ring + 2) * part;
            }
        }
        if center == births.cells[LAKE_RANK] {
            // Le lac du lieu demande un sol égal tout autour : pas de falaise sur sa rive haute. Et
            // les épaules d'un fossé sont hautes : le lac y est profond sans passer sous la mer.
            let middle = middle.max(LAKE_SHOULDER);
            for (cell, far) in around_line(&births.lake, 10) {
                if world.land[cell] {
                    // Plein sous le lac et sa rive, puis un raccord.
                    height[cell] += (middle - height[cell]) / 70 * (100 - far).min(70);
                }
            }
        }
        if center == births.cells[RING_RANK] {
            for (cell, far) in disc(births.crater, 8) {
                height[cell] += (middle - height[cell]) / 80 * (80 - far);
            }
        }
        // Une butte au centre : on ne naît pas dans le lit d'une rivière.
        for (cell, far) in disc(center, 2) {
            height[cell] += 3_000 - far * 600;
        }
    }
}

/// Une plaine autour d'un lieu bas : elle monte de 1,5 m par case, puis rejoint le relief.
fn sink(height: &mut [i32], land: &[bool], center: usize) {
    const PLAIN: i32 = 8;
    const EDGE: i32 = 15;
    for (cell, far) in disc(center, EDGE).filter(|&(cell, _)| land[cell]) {
        let far = far.isqrt();
        let over = (height[cell] - 5_000 - 1_500 * far).max(0);
        height[cell] -= over / (EDGE - PLAIN) * (EDGE - far).min(EDGE - PLAIN);
    }
}

/// Ce qui façonne le relief, case par case.
struct Uplift {
    /// Hauteur vers laquelle le sol est poussé.
    target: Vec<i32>,
    /// Pente des versants, en millimètres par pas de 48 m.
    talus: Vec<i32>,
    /// Ce qui retient l'incision des cours d'eau, de 0 à 1 024.
    brake: Vec<i32>,
}

/// Hauteur vers laquelle le sol est poussé (massifs des continents, collines et crêtes de la graine), et
/// pente des versants, en millimètres par pas de 48 m.
fn wanted_height(world: &Continents, hard: &[i32], rng: &mut Rng) -> Uplift {
    let mut massif: Vec<i32> = world.real.iter().map(|&m| m.max(0)).collect();
    blur(&mut massif, 2);
    let mut broad: Vec<i32> = massif.iter().map(|&m| curve(HEIGHTS, m) * 1000).collect();
    // Le pied des massifs s'étale en contreforts, puis tout est raboté à 14° au plus depuis la
    // mer et les plaines : les versants raides viendront des vallées, pas des massifs.
    let mut foot: Vec<i32> = broad.iter().map(|&h| -h).collect();
    lower_envelope(&mut foot, 2 * FLANK);
    for (cell, height) in broad.iter_mut().enumerate() {
        *height = if world.land[cell] {
            (*height * 2 - foot[cell]) / 3
        } else {
            0
        };
    }
    // Les plus hauts massifs, larges, montent plus fort : ce sont eux qui portent les sommets.
    let mut high = broad.clone();
    lower_envelope(&mut high, FLANK * 4 / 3);
    lower_envelope(&mut broad, FLANK);
    for (cell, height) in broad.iter_mut().enumerate() {
        let part = (massif[cell] - 2_500).clamp(0, 1_500);
        *height += (high[cell] - *height) / 1_500 * part;
    }
    blur(&mut broad, 2);
    // Où le bas pays est vallonné, où il est plat.
    let rolling = layered(rng, &[(56, 75), (28, 50)]);
    let crests = layered(rng, &[(24, 45), (12, 50), (6, 40)]);
    let grain = layered(rng, &[(8, 60), (4, 50)]);
    let shore = noise(rng, 24);
    let mut target = vec![0; CELLS];
    let mut talus = vec![0; CELLS];
    let mut brake = vec![0; CELLS];
    for cell in 0..CELLS {
        if !world.land[cell] {
            continue;
        }
        let base = broad[cell];
        let mountain = smooth(base, 32_000, 130_000);
        let hill = smooth(rolling[cell] + base / 30, 100, 1_700);
        let blend = |plain: i32, hills: i32, peaks: i32| {
            let low = plain + (hills - plain) * hill / 1_024;
            low + (peaks - low) / 64 * mountain / 16
        };
        // Ce que les crêtes dépassent des grandes formes ; il varie, d'où sommets et cols.
        let rough = blend(12_000, 150_000, 380_000);
        let shape = base + rough / 64 * (4_096 + crests[cell]) / 64;
        // Rivage : le relief s'abaisse vers la mer, vite au droit des caps, lentement derrière les
        // plages.
        let reach = 250 + 900 * (shore[cell] + 2_048).clamp(0, 4_096) / 4_096;
        let near = (world.reach[cell] / (CELL_MM / 100)).min(reach);
        let fade = near * (2 * reach - near) / (reach * reach / 1024);
        target[cell] = 1_500 + (i64::from(shape.max(0)) * i64::from(fade) / 1024) as i32;
        // Les hauts massifs gardent des fonds de vallée élevés : peu de grands cours d'eau.
        brake[cell] = 1_024 - (1_250 - hard[cell] * 5 / 8) * (1_024 - mountain * 3 / 4) / 1_250;
        // Pente des versants, par pas de 48 m : 5° en plaine, 15° en colline, 27° en montagne.
        let slope = blend(4_000, 22_000, 34_000);
        let vary = 800 + hard[cell] / 3 + grain[cell] / 18;
        talus[cell] = (i64::from(slope) * i64::from(vary) / 1_024) as i32;
    }
    Uplift {
        target,
        talus,
        brake,
    }
}

/// Un pas : poussée vers la hauteur visée, puis incision implicite de l'aval vers l'amont.
fn erode(
    height: &mut [i32],
    target: &[i32],
    part: i64,
    snags: &[i32],
    land: &[bool],
    runoff: &[i32],
    hard: &[i32],
) {
    let bumpy: Vec<i32> = height
        .iter()
        .zip(snags)
        .map(|(h, s)| (h + s).max(1))
        .collect();
    let flow = flood(&bumpy, land);
    let water = flow.gather(|cell| runoff[cell] + 6);
    for &cell in &flow.order {
        let cell = cell as usize;
        let below = flow.receiver[cell] as usize;
        let floor = if land[below] { height[below] } else { 0 };
        let diagonal = cell % COLUMNS != below % COLUMNS && cell / COLUMNS != below / COLUMNS;
        let stream = (water[cell].isqrt() - SPRING).max(0);
        let mut power = STREAM_POWER * i64::from(stream) / 10;
        power = power * i64::from(1_050 - hard[cell]) / 1_024;
        if diagonal {
            power = power * 181 / 256;
        }
        let aim = i64::from(target[cell]) * part / 1_024;
        let here = i64::from(height[cell]);
        let pushed = here + (aim - here) / 5;
        let cut = (pushed * 1024 + power * i64::from(floor)) / (1024 + power);
        // Une cuvette se comble : l'eau repart toujours vers l'aval.
        height[cell] = (cut as i32).max(floor + 1);
    }
}

/// Un fond plat le long des grands cours d'eau, large de une à trois cases.
fn widen_valleys(height: &mut [i32], land: &[bool], runoff: &[i32], mut slope: Vec<i32>) {
    let flow = flood(height, land);
    let water = flow.gather(|cell| runoff[cell]);
    for cell in INNER {
        if !land[cell] || water[cell] < 400 {
            continue;
        }
        let wide = (water[cell].isqrt() / 25).clamp(1, 3);
        for (near, far) in disc(cell, wide) {
            let flat = 2_000 + 3_000 * far / (wide * wide);
            slope[near] = slope[near].min(flat);
        }
    }
    round_envelope(height, land, &slope);
}

/// Fait glisser ce qui dépasse l'angle de repos, et garde l'épaisseur déposée.
fn settle(height: &mut [i32], land: &[bool], talus: &[i32]) -> Vec<i32> {
    let mut scree = vec![0i32; CELLS];
    for _ in 0..3 {
        let before = height.to_vec();
        for cell in INNER {
            if !land[cell] {
                continue;
            }
            // Repos des éboulis : 31°, plus haut dans les barres dures.
            let rest = 28_800.max(talus[cell] * 9 / 10);
            for (side, n) in around(cell).into_iter().enumerate() {
                let limit =
                    (i64::from(rest) * i64::from(step_mm(side)) / i64::from(CELL_MM)) as i32;
                let slide = (before[cell] - before[n] - limit) / 8;
                if slide > 0 && land[n] {
                    height[cell] -= slide;
                    height[n] += slide;
                    scree[n] += slide;
                }
            }
        }
    }
    scree
}

/// Adoucit crêtes et ruptures de pente, sans toucher à la côte.
fn round_off(height: &mut [i32], land: &[bool]) {
    let before = height.to_vec();
    for cell in INNER {
        let sides = around(cell);
        if land[cell] && sides.iter().all(|&n| land[n]) {
            let sum = |sides: &[usize]| sides.iter().map(|&n| before[n] / 8).sum::<i32>();
            let mean = (sum(&sides[..4]) * 2 + sum(&sides[4..])) * 2 / 3;
            height[cell] = (before[cell] + (mean - before[cell]) / 3).max(1_000);
        }
    }
}

/// Entaille la sortie des cuvettes au lieu de les remplir, pour ne pas noyer les cols. Les lacs
/// sont creusés ensuite, là où il pleut.
pub fn breach(height: &mut [i32], land: &[bool]) {
    let before = height.to_vec();
    let flow = flood(height, land);
    for &cell in flow.order.iter().rev() {
        let cell = cell as usize;
        let below = flow.receiver[cell] as usize;
        if land[below] && height[below] > height[cell] {
            height[below] = height[cell].max(height[below] - DEEPEST_NOTCH_MM);
        }
    }
    // Des rives douces : une entaille large d'une case se verrait comme une tranchée sur la grille.
    let cut: Vec<bool> = (0..CELLS).map(|c| before[c] - height[c] > 1_200).collect();
    let slope: Vec<i32> = distance_to(|cell| cut[cell])
        .iter()
        .map(|&far| 5_000 + (far - 100).max(0) * 60)
        .collect();
    round_envelope(height, land, &slope);
}

/// Profondeur du large, en millimètres : la profondeur naturelle condensée.
fn open_sea(real: &[i32]) -> Vec<i32> {
    let mut deep: Vec<i32> = real
        .iter()
        .map(|&m| curve(DEPTHS, (-m).max(0)) * 1000)
        .collect();
    blur(&mut deep, 2);
    deep
}
