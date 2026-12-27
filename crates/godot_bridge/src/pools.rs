//! Les vasques d'un morceau de sol : leurs nappes prêtes à dessiner, et la terre mouillée autour. Où est
//! l'eau se décide dans `core_sim::planet::basins` ; ici, des mètres et des triangles. Tout se fait sur le
//! fil qui vient de calculer le morceau : ses vasques sont déjà cherchées, les relire ne coûte rien.

use core_sim::planet::height::{Ground, Ring, Tile, POINTS};
use core_sim::planet::{basins_near, WorldMap, DEPTH_MM, WIDEST_MM, WIDTH_MM};
use core_sim::Vec2;
use godot::prelude::Vector3;
use std::f32::consts::TAU;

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
                let wet = soaked(over, past);
                if wet > 0.0 {
                    let byte = at * 16 + 4;
                    tile.map_a[byte..byte + 4].copy_from_slice(&(-wet).to_le_bytes());
                }
            }
        }
    }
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
    use std::sync::atomic::AtomicBool;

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
        let read = |tile: &Tile, at: usize| {
            f32::from_le_bytes(tile.map_a[at * 16 + 4..at * 16 + 8].try_into().unwrap())
        };
        let mut deepest = 0.0_f32;
        for at in 0..POINTS * POINTS {
            let (x, z) = ((at % POINTS) as f32 * 1.5, (at / POINTS) as f32 * 1.5);
            let close = |pool: &Pool| (x - pool.x).hypot(z - pool.z) < pool.radius + SOAK_REACH;
            if pools.iter().any(close) {
                deepest = deepest.min(read(&tile, at));
            } else {
                assert_eq!(read(&tile, at).to_bits(), read(&bare, at).to_bits());
            }
        }
        assert!((-2.0..-1.5).contains(&deepest), "{deepest}");
        assert_eq!(tile.map_b, bare.map_b);
    }

    #[test]
    fn a_low_meadow_beside_the_water_stays_dry() {
        assert_eq!(soaked(0.1, SOAK_REACH), 0.0);
        assert_eq!(soaked(SOAK, -1.0), 0.0);
        assert_eq!(soaked(0.0, 0.0), 1.0);
        assert_eq!(soaked(-DEEP, -4.0), 2.0);
    }
}
