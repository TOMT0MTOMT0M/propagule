//! Les vasques d'un morceau de sol : leurs nappes prêtes à dessiner, et la terre mouillée autour. Où est
//! l'eau se décide dans `core_sim::planet::basins` ; ici, des mètres et des triangles. Tout se fait sur le
//! fil qui vient de calculer le morceau : ses vasques sont déjà cherchées, les relire ne coûte rien.
//! Le sol des lacs y reçoit la même marque que celui des vasques ([`flood`]).

use core_sim::planet::height::{Ground, Ring, Tile, POINTS};
use core_sim::planet::lakes::Lakes;
use core_sim::planet::{basins_near, WorldMap, DEPTH_MM, WIDEST_MM, WIDTH_MM};
use core_sim::Vec2;
use godot::prelude::Vector3;
use std::f32::consts::TAU;
use std::sync::atomic::{AtomicBool, Ordering};

use crate::pond::gap;

/// Côtés du disque d'une nappe. Le sol le découpe : seule compte la marge sous la berge.
const SIDES: usize = 24;
/// La nappe passe d'autant sous la berge (m), qui a déjà monté de dix centimètres.
const UNDER: f32 = 0.5;
/// La terre est mouillée jusqu'à cette hauteur au-dessus de l'eau (m) : un mètre et demi de berge raide, trois de
/// berge douce.
const SOAK: f32 = 0.55;
/// Elle ne l'est plus à cette distance du bord de l'eau (m) : un pré bas à côté reste sec.
const SOAK_REACH: f32 = 3.0;
/// Profondeur (m) où le fond est tout à fait vaseux.
const DEEP: f32 = 0.4;
/// Directions où le contour de l'eau est relu, et pas de cette lecture (m), du large vers l'eau.
const WAYS: usize = 48;
const STRIDE: f32 = 0.3;

/// Une vasque vue d'un morceau : milieu depuis son coin nord-ouest, niveau, et l'eau la plus lointaine (m).
#[derive(Clone, Copy, Debug, PartialEq)]
pub(crate) struct Pool {
    pub(crate) x: f32,
    pub(crate) z: f32,
    pub(crate) level: f32,
    pub(crate) radius: f32,
    /// Du milieu vers la berge douce, là où l'on descend boire (radians, de l'est vers le sud).
    pub(crate) gentle: f32,
    /// Du milieu au bord de l'eau dans chaque direction (m), relu sur le sol creusé.
    edge: [f32; WAYS],
}

impl Pool {
    /// Du milieu au bord de l'eau dans cette direction (m).
    pub(crate) fn edge_at(&self, turn: f32) -> f32 {
        let at = turn.rem_euclid(TAU) / TAU * WAYS as f32;
        let (k, part) = (at as usize % WAYS, at.fract());
        self.edge[k] + (self.edge[(k + 1) % WAYS] - self.edge[k]) * part
    }

    /// Relit le contour ; `home` : le milieu dans le monde (mm).
    fn trace(&mut self, ground: &Ground<WorldMap>, home: Vec2) {
        let (x, y) = (i64::from(home.x), i64::from(home.y));
        let mm = |at: f32| (at * 1_000.0) as i64;
        let out = mm(self.radius + STRIDE) + 1;
        let mut zone = ground.zone((x - out, y - out), (x + out, y + out));
        self.edge = std::array::from_fn(|k| {
            let (sin, cos) = (k as f32 / WAYS as f32 * TAU).sin_cos();
            let mut dry = |far: f32| {
                let earth = zone.height_mm(x + mm(cos * far), y + mm(sin * far));
                metres_of(earth.into()) > self.level
            };
            let mut far = self.radius;
            while far > STRIDE && dry(far) {
                far -= STRIDE;
            }
            // `far` est dans l'eau, un pas plus loin n'y est plus.
            let (mut wet, mut past) = (far, far + STRIDE);
            for _ in 0..3 {
                let half = (wet + past) / 2.0;
                if dry(half) {
                    past = half;
                } else {
                    wet = half;
                }
            }
            wet
        });
    }

    /// Une vasque à cheval sur deux morceaux est au seul morceau moyen de son milieu.
    pub(crate) fn is_own(&self) -> bool {
        let side = metres_of(Ring::Middle.side_mm());
        [self.x, self.z].iter().all(|at| (0.0..side).contains(at))
    }
}

/// Les vasques dont l'eau ou la berge mouillée touche ce morceau.
pub(crate) fn around(ground: &Ground<WorldMap>, ring: Ring, cx: i64, cy: i64) -> Vec<Pool> {
    let side = ring.side_mm();
    let (left, top) = (cx * side, cy * side);
    let middle = Vec2 {
        x: (left + side / 2).rem_euclid(WIDTH_MM.into()) as i32,
        y: (top + side / 2).clamp(0, i64::from(DEPTH_MM) - 1) as i32,
    };
    // La demi-diagonale, puis l'eau et la terre mouillée d'une vasque.
    let soaked = i64::from(WIDEST_MM) + (SOAK_REACH * 1_000.0) as i64;
    let limit = side * 71 / 100 + soaked;
    let turn = i64::from(WIDTH_MM);
    let apart = |a: i32, b: i64| (i64::from(a) - b + turn / 2).rem_euclid(turn) - turn / 2;
    (basins_near(ground, middle, limit as i32).iter())
        .filter_map(|basin| {
            let bank = [
                apart(basin.bank.x, basin.at.x.into()),
                i64::from(basin.bank.y - basin.at.y),
            ];
            let mut pool = Pool {
                x: metres_of(apart(basin.at.x, left)),
                z: metres_of(i64::from(basin.at.y) - top),
                level: metres_of(basin.level_mm.into()),
                radius: metres_of(basin.radius_mm.into()),
                gentle: metres_of(bank[1]).atan2(metres_of(bank[0])),
                edge: [0.0; WAYS],
            };
            let out = pool.radius + SOAK_REACH;
            let side = metres_of(side);
            let near = |at: f32| at > -out && at < side + out;
            (near(pool.x) && near(pool.z)).then(|| {
                pool.trace(ground, basin.at);
                pool
            })
        })
        .collect()
}

fn metres_of(mm: i64) -> f32 {
    mm as f32 / 1_000.0
}

/// Mouille la terre des vasques dans la carte A du morceau : à la place de l'humidité, qui va de 0 à 1,
/// un nombre négatif. De 0 à -1, la berge, de plus en plus mouillée ; de -1 à -2, le fond, de plus en
/// plus profond. Les cartes gardent leur taille et le shader ne lit rien de plus.
pub(crate) fn soak(pools: &[Pool], ring: Ring, tile: &mut Tile) {
    let step = metres_of(ring.step_mm());
    let last = POINTS as f32 - 1.0;
    for pool in pools {
        let out = pool.radius + SOAK_REACH;
        let span = |at: f32| {
            let from = ((at - out) / step).ceil().clamp(0.0, last + 1.0) as usize;
            let to = ((at + out) / step).floor().clamp(-1.0, last) as i64 + 1;
            from..to as usize
        };
        for j in span(pool.z) {
            for i in span(pool.x) {
                let (x, z) = (i as f32 * step - pool.x, j as f32 * step - pool.z);
                let far = x.hypot(z);
                if far >= out {
                    continue;
                }
                let at = j * POINTS + i;
                // Au-delà du bord vu d'ici, mais sans mordre sur l'eau : elle va où le sol est dessous.
                let over = tile.heights[at] - pool.level;
                let past = if over <= 0.0 && far <= pool.radius {
                    0.0
                } else {
                    far - pool.edge_at(z.atan2(x))
                };
                wetten(tile, at, soaked(over, past));
            }
        }
    }
}

/// Écrit de combien ce point est mouillé ; le plus mouillé l'emporte.
fn wetten(tile: &mut Tile, at: usize, wet: f32) {
    let damp = &mut tile.map_a[at * 16 + 4..at * 16 + 8];
    let known = f32::from_le_bytes([damp[0], damp[1], damp[2], damp[3]]);
    if wet > 0.0 && -wet < known {
        damp.copy_from_slice(&(-wet).to_le_bytes());
    }
}

/// Marque le sol des lacs comme celui des vasques, d'après la seule règle de l'eau (`Lakes::level_mm`) : le
/// fond, puis la berge mouillée. Rien d'autre que la carte A ne change. Loin ou au-dessus de tout lac, aucune
/// nappe n'est demandée ; sinon, le premier morceau attend celle qui se calcule. `stop` est lu à chaque rangée ;
/// `false` : il s'est levé avant la fin, et ce morceau, marqué en partie, ne doit pas servir.
#[must_use]
pub(crate) fn flood(
    lakes: &Lakes,
    ground: &Ground<WorldMap>,
    (ring, cx, cy): (Ring, i64, i64),
    tile: &mut Tile,
    stop: &AtomicBool,
) -> bool {
    let (step, side) = (ring.step_mm(), ring.side_mm());
    let (left, top) = (cx * side, cy * side);
    let middle = [left + side / 2, top + side / 2];
    let half = side * 71 / 100;
    let near = (lakes.all.iter()).filter(|lake| gap(lake.corner, lake.size, middle) <= half * half);
    let Some(highest) = near.map(|lake| lake.level_mm).max() else {
        return true;
    };
    // Aucun bras ne monte plus haut que son lac.
    let high = metres_of(highest.into()) + SOAK;
    if tile.low >= high {
        return true;
    }
    // Du sol à l'eau, dans le morceau et autour : l'eau du voisin mouille la berge d'ici, et les deux
    // écrivent le même nombre au bord commun.
    let pace = metres_of(step);
    let apron = reach(pace);
    let points = POINTS as i64;
    let wide = points + 2 * apron;
    let out = apron * step;
    let mut zone = ground.zone(
        (left - out, top - out),
        (left + side + out, top + side + out),
    );
    let mut over: Vec<f32> = Vec::with_capacity((wide * wide) as usize);
    for j in -apron..points + apron {
        if stop.load(Ordering::Relaxed) {
            return false;
        }
        over.extend((-apron..points + apron).map(|i| {
            let inside = (0..points).contains(&i) && (0..points).contains(&j);
            let own = inside.then(|| tile.heights[(j * points + i) as usize]);
            if own.is_some_and(|earth| earth >= high) {
                return f32::INFINITY;
            }
            let (x, y) = (left + i * step, top + j * step);
            let Some(level) = lakes.level_mm(ground, x, y) else {
                return f32::INFINITY;
            };
            let earth = match own {
                Some(earth) => (earth * 1_000.0).round() as i64,
                None => zone.height_mm(x, y).into(),
            };
            metres_of(earth - i64::from(level))
        }));
    }
    for j in 0..points {
        if stop.load(Ordering::Relaxed) {
            return false;
        }
        for i in 0..points {
            let here = (j + apron) * wide + i + apron;
            let wet = by_lake(&over, wide, here, pace);
            wetten(tile, (j * points + i) as usize, wet);
        }
    }
    true
}

/// Points à lire autour d'une berge : la portée de la terre mouillée, et un pas de plus.
fn reach(pace: f32) -> i64 {
    (SOAK_REACH / pace) as i64 + 1
}

/// De combien un point est mouillé par un lac. `over` : du sol à l'eau (m) en chaque point d'une grille de
/// `wide` par rangée, au pas de `pace` ; infini hors de la nappe.
fn by_lake(over: &[f32], wide: i64, at: i64, pace: f32) -> f32 {
    let here = over[at as usize];
    if here >= SOAK {
        return 0.0;
    }
    let mut past = if here <= 0.0 { 0.0 } else { SOAK_REACH };
    if here > 0.0 {
        let reach = reach(pace);
        for (i, j) in (-reach..=reach).flat_map(|j| (-reach..=reach).map(move |i| (i, j))) {
            let there = over[(at + j * wide + i) as usize];
            if there <= 0.0 {
                // Le bord est entre ce point d'eau et le précédent, là où la pente croise l'eau.
                let far = (i as f32).hypot(j as f32) * pace;
                past = past.min((far * here / (here - there)).max(far - pace));
            }
        }
    }
    soaked(here, past)
}

/// `over` : du sol au niveau de l'eau ; `past` : au-delà du bord de l'eau (m).
fn soaked(over: f32, past: f32) -> f32 {
    if past <= 0.0 && over <= 0.0 {
        return 1.0 + (-over / DEEP).min(1.0);
    }
    let fade = (1.0 - past / SOAK_REACH).clamp(0.0, 1.0);
    (1.0 - over / SOAK).clamp(0.0, 1.0) * fade
}

/// Les nappes d'un morceau moyen, en un seul maillage : un disque par vasque, à son niveau.
#[derive(Default)]
pub(crate) struct Sheets {
    /// `x`, `z`, niveau, et jusqu'où va la nappe : là où le sol y est sous le niveau, il y a de l'eau.
    pub(crate) places: Vec<[f32; 4]>,
    /// Depuis le coin du morceau ; `y` absolu.
    pub(crate) vertices: Vec<Vector3>,
    pub(crate) indices: Vec<i32>,
}

impl Sheets {
    pub(crate) fn new(pools: &[Pool]) -> Self {
        let mut out = Self::default();
        for pool in pools.iter().filter(|pool| pool.is_own()) {
            out.places
                .push([pool.x, pool.z, pool.level, pool.radius + UNDER]);
            let first = out.vertices.len() as i32;
            // Le milieu d'un côté est à cette distance-là, pas ses bouts.
            let half = std::f32::consts::PI / SIDES as f32;
            let reach = (pool.radius + UNDER) / half.cos();
            out.vertices.extend((0..SIDES).map(|k| {
                let (sin, cos) = (2.0 * half * k as f32).sin_cos();
                Vector3::new(pool.x + reach * cos, pool.level, pool.z + reach * sin)
            }));
            // En bandes plutôt qu'en éventail : aucun triangle en aiguille.
            let (mut low, mut high) = (0, SIDES as i32 - 1);
            while low + 1 < high {
                out.indices.extend([low, low + 1, high].map(|k| first + k));
                low += 1;
                if low + 1 < high {
                    out.indices.extend([low, high - 1, high].map(|k| first + k));
                    high -= 1;
                }
            }
        }
        out
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use core_sim::planet::grid::CELL_MM;
    use core_sim::planet::lakes::Lake;

    /// Le morceau moyen de la première vasque trouvée : le bord de sa nappe est sous terre, le fond est
    /// marqué profond, et hors des vasques rien ne change.
    #[test]
    fn a_pool_ends_in_the_ground_and_wets_it() {
        let ground = Ground::world(1);
        let (_, birth) = ground.map().birthplaces()[0];
        let basin = basins_near(&ground, birth, 2_000_000)[0];
        let [cx, cy] = [basin.at.x, basin.at.y].map(|mm| i64::from(mm) / Ring::Middle.side_mm());
        let never = AtomicBool::new(false);
        let bare = ground.tile(Ring::Middle, cx, cy, &never).unwrap();
        let mut tile = ground.tile(Ring::Middle, cx, cy, &never).unwrap();
        let pools = around(&ground, Ring::Middle, cx, cy);
        soak(&pools, Ring::Middle, &mut tile);
        let sheets = Sheets::new(&pools);
        assert!(!sheets.places.is_empty());
        assert_eq!(sheets.vertices.len(), sheets.places.len() * SIDES);
        assert_eq!(sheets.indices.len(), sheets.places.len() * (SIDES - 2) * 3);
        let side = Ring::Middle.side_mm();
        for v in &sheets.vertices {
            let mm = |at: f32, tile: i64| tile * side + (f64::from(at) * 1_000.0) as i64;
            let earth = ground.height_mm(mm(v.x, cx), mm(v.z, cy)) as f32 / 1_000.0;
            assert!(earth > v.y + 0.03, "{v} sur {earth}");
        }
        let mut deepest = 0.0_f32;
        for at in 0..POINTS * POINTS {
            let (x, z) = ((at % POINTS) as f32 * 1.5, (at / POINTS) as f32 * 1.5);
            let close = |pool: &Pool| (x - pool.x).hypot(z - pool.z) < pool.radius + SOAK_REACH;
            if pools.iter().any(close) {
                deepest = deepest.min(damp(&tile, at));
            } else {
                assert_eq!(damp(&tile, at).to_bits(), damp(&bare, at).to_bits());
            }
        }
        assert!((-2.0..-1.5).contains(&deepest), "{deepest}");
        assert_eq!(tile.map_b, bare.map_b);
        // Les lacs passent ensuite : ils n'assèchent ni ne remontent le fond d'une vasque.
        let mut both = ground.tile(Ring::Middle, cx, cy, &never).unwrap();
        soak(&pools, Ring::Middle, &mut both);
        let lakes = Lakes::shared(ground.map());
        let key = (Ring::Middle, cx, cy);
        assert!(flood(&lakes, &ground, key, &mut both, &never));
        for at in 0..POINTS * POINTS {
            assert!(damp(&both, at) <= damp(&tile, at));
        }
    }

    fn damp(tile: &Tile, at: usize) -> f32 {
        f32::from_le_bytes(tile.map_a[at * 16 + 4..at * 16 + 8].try_into().unwrap())
    }

    /// Le milieu de chaque case d'un lac (mm).
    fn middles(lake: &Lake) -> impl Iterator<Item = (i64, i64)> + '_ {
        let cell = i64::from(CELL_MM);
        let middle = move |at: i64| at * cell + cell / 2;
        (lake.cells.iter()).map(move |(column, row)| (middle(*column), middle(*row)))
    }

    /// Le morceau fin d'une rive et son voisin de l'est, avant et après la marque des lacs.
    #[test]
    fn a_lake_bed_is_marked_and_the_dry_land_is_not() {
        let ground = Ground::world(1);
        let lakes = Lakes::shared(ground.map());
        let step = Ring::Fine.step_mm();
        let side = Ring::Fine.side_mm();
        // Un petit lac : du milieu d'une de ses cases, dans l'eau, vers l'est jusqu'à la rive.
        let mut small: Vec<&Lake> = lakes.all.iter().collect();
        small.sort_by_key(|lake| lake.cells.len());
        let wet = |x: i64, y: i64| {
            let level = lakes.level_mm(&ground, x, y);
            level.is_some_and(|level| ground.height_mm(x, y) < level)
        };
        let (mut x, y) = (small.into_iter().flat_map(middles))
            .find(|(x, y)| wet(*x, *y))
            .unwrap();
        while wet(x, y) {
            x += step;
        }
        let (cx, cy) = (x.div_euclid(side), y.div_euclid(side));
        let never = AtomicBool::new(false);
        let made = |cx: i64| {
            let bare = ground.tile(Ring::Fine, cx, cy, &never).unwrap();
            let mut tile = ground.tile(Ring::Fine, cx, cy, &never).unwrap();
            let key = (Ring::Fine, cx, cy);
            assert!(flood(&lakes, &ground, key, &mut tile, &never));
            (bare, tile)
        };
        let (bare, tile) = made(cx);
        // Le monde se ferme : la marque s'arrête et le dit.
        let closing = AtomicBool::new(true);
        let mut cut = ground.tile(Ring::Fine, cx, cy, &never).unwrap();
        let key = (Ring::Fine, cx, cy);
        assert!(!flood(&lakes, &ground, key, &mut cut, &closing));
        assert!(tile.heights == bare.heights && tile.map_b == bare.map_b);
        let (mut under, mut bank, mut dry) = (0, 0, 0);
        for at in 0..POINTS * POINTS {
            let (i, j) = ((at % POINTS) as i64, (at / POINTS) as i64);
            let level = lakes.level_mm(&ground, cx * side + i * step, cy * side + j * step);
            let over = level.map_or(f32::INFINITY, |level| {
                tile.heights[at] - metres_of(level.into())
            });
            let (before, after) = (damp(&bare, at), damp(&tile, at));
            assert!(before >= 0.0);
            // Hauteur, ruissellement et roche ne bougent jamais.
            assert!(bare.map_a[at * 16..at * 16 + 4] == tile.map_a[at * 16..at * 16 + 4]);
            assert!(bare.map_a[at * 16 + 8..at * 16 + 16] == tile.map_a[at * 16 + 8..at * 16 + 16]);
            if over < -0.001 {
                let bed = -1.0 - (-over / DEEP).min(1.0);
                assert!((after - bed).abs() < 0.01, "{after} à {over} m de l'eau");
                under += 1;
            } else if over > SOAK {
                assert_eq!(before.to_bits(), after.to_bits());
                dry += 1;
            } else if over > 0.001 && after < 0.0 {
                assert!(after > -1.0, "{after} à {over} m de l'eau");
                bank += 1;
            }
        }
        assert!(under > 0 && bank > 0 && dry > 0, "{under} {bank} {dry}");
        // Les deux voisins écrivent la même chose à leur bord commun.
        let (_, east) = made(cx + 1);
        for j in 0..POINTS {
            let (here, there) = (damp(&tile, (j + 1) * POINTS - 1), damp(&east, j * POINTS));
            assert!((here - there).abs() < 0.01, "{here} contre {there}");
        }
    }

    /// La mer garde sa carte : le premier morceau noyé trouvé loin de tout lac.
    #[test]
    fn the_sea_bed_is_left_alone() {
        let ground = Ground::world(1);
        let lakes = Lakes::shared(ground.map());
        let side = Ring::Fine.side_mm();
        let across = i64::from(WIDTH_MM) / side;
        let (cx, cy) = (0..i64::from(DEPTH_MM) / side)
            .flat_map(|cy| (0..across).step_by(8).map(move |cx| (cx, cy)))
            .find(|(cx, cy)| {
                let deep = ground.height_mm(cx * side + side / 2, cy * side + side / 2) < -15_000;
                let at = [cx * side, cy * side];
                deep && (lakes.all.iter())
                    .all(|lake| gap(lake.corner, lake.size, at) > 4 * side * side)
            })
            .unwrap();
        let never = AtomicBool::new(false);
        let bare = ground.tile(Ring::Fine, cx, cy, &never).unwrap();
        let mut tile = ground.tile(Ring::Fine, cx, cy, &never).unwrap();
        let key = (Ring::Fine, cx, cy);
        assert!(flood(&lakes, &ground, key, &mut tile, &never));
        assert!(tile.map_a == bare.map_a && tile.map_b == bare.map_b);
    }

    /// Des rives droites, de presque plates à raides, aux deux pas du sol : la marque descend du bord au sec
    /// sans marche, et s'arrête à trois mètres au plus.
    #[test]
    fn a_shore_dries_without_a_step() {
        for ring in [Ring::Fine, Ring::Middle] {
            let pace = metres_of(ring.step_mm());
            let apron = reach(pace);
            let count = (12.0 / pace) as i64;
            let wide = count + 2 * apron;
            for slope in [0.01, 0.05, 0.17, 0.38, 1.0] {
                // Le bord de l'eau est à quatre mètres et des poussières du premier point relevé.
                let away = |i: i64| (i - apron) as f32 * pace - 4.1;
                let over: Vec<f32> = (0..(2 * apron + 1) * wide)
                    .map(|at| slope * away(at % wide))
                    .collect();
                let line: Vec<f32> = (0..count)
                    .map(|i| by_lake(&over, wide, apron * wide + apron + i, pace))
                    .collect();
                for (i, pair) in line.windows(2).enumerate() {
                    let (near, far) = (pair[0], pair[1]);
                    assert!(far <= near + 1e-3, "pente {slope} : {near} puis {far}");
                    let most = pace * (1.0 / SOAK_REACH + slope / DEEP) + 1e-3;
                    assert!(
                        near - far <= most,
                        "pente {slope}, point {i} : {near} puis {far}"
                    );
                }
                for (i, wet) in line.iter().enumerate() {
                    let away = away(i as i64 + apron);
                    assert_eq!(*wet >= 1.0, away <= 0.0);
                    assert!(away < SOAK_REACH || *wet == 0.0);
                }
            }
        }
    }

    /// Où regarder : par lac de la graine 1, sa rive la plus douce et la plus raide, sur 40 m. Une ligne `RIVE`
    /// chacune : place au bord (m), cap vers l'eau (degrés, de l'est vers le sud), profondeurs à 5, 10, 20 et 40 m.
    #[test]
    #[ignore = "one world: run in release"]
    fn lake_shores_to_look_at() {
        let ground = Ground::world(1);
        let lakes = Lakes::shared(ground.map());
        for (number, lake) in lakes.all.iter().enumerate() {
            let mut shores: Vec<(f64, String)> = Vec::new();
            for (x, y) in middles(lake) {
                let deep = |x: i64, y: i64| {
                    let level = lakes.level_mm(&ground, x, y);
                    level.map_or(-1.0, |level| {
                        f64::from(level - ground.height_mm(x, y)) / 1_000.0
                    })
                };
                // Les quatre points cardinaux : de l'eau de cette case vers la rive, 60 m au plus.
                for (turn, (i, j)) in [(1, 0), (0, 1), (-1, 0), (0, -1)].into_iter().enumerate() {
                    let at = |mm: i64| deep(x + i * mm, y + j * mm);
                    let Some(edge) = (1..60).map(|m| m * 1_000).find(|mm| at(*mm) <= 0.0) else {
                        continue;
                    };
                    let depths = [5_000, 10_000, 20_000, 40_000].map(|mm| at(edge - mm));
                    if at(0) > 0.0 && depths.iter().all(|deep| *deep > 0.0) {
                        let (x, y) = ((x + i * edge) / 1_000, (y + j * edge) / 1_000);
                        let course = (turn * 90 + 180) % 360;
                        let line = format!("RIVE {number} {x},{y} cap {course} : {depths:.1?} m");
                        shores.push((depths[2], line));
                    }
                }
            }
            shores.sort_by(|a, b| a.0.total_cmp(&b.0));
            for (_, line) in shores.first().iter().chain(&shores.last()) {
                println!("{line}");
            }
        }
    }

    #[test]
    fn a_low_meadow_beside_the_water_stays_dry() {
        assert_eq!(soaked(0.1, SOAK_REACH), 0.0);
        assert_eq!(soaked(SOAK, -1.0), 0.0);
        assert_eq!(soaked(0.0, 0.0), 1.0);
        assert_eq!(soaked(-DEEP, -4.0), 2.0);
    }
}
