//! Le monde entier pour le satellite, outil de studio (`docs/technique/satellite.md`) : la carte,
//! une valeur par case, et des carrés de hauteurs vraies à n'importe quel pas, calculés sur des
//! fils. Lecture seule : tout vient de l'interface publique de `core_sim::planet`.

use std::collections::BTreeMap;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Condvar, Mutex, MutexGuard, PoisonError};
use std::thread::JoinHandle;

use core_sim::planet::grid::{CELLS, COLUMNS, ROWS};
use core_sim::planet::height::Ground;
use core_sim::planet::{
    center_of, globe_from_world, world_from_globe, LonLat, WorldMap, DEPTH_MM, PLANET_VERSION,
    WIDTH_MM,
};
use core_sim::Vec2;
use godot::prelude::*;

use crate::one_world::{slot, Slot};

const THREADS: usize = 4;
/// Bornes d'une demande : au-delà, c'est une erreur d'appel.
const MOST_POINTS: i64 = 2_049;
/// À ce pas et au-delà, le sol se lit sans ses vasques : elles n'ont que huit à seize mètres, et il
/// faudrait chercher toutes celles du monde.
const FAR_STEP: i64 = 24_000;

/// Un carré de hauteurs : coin nord-ouest, pas, points par côté, bord inclus.
#[derive(Clone, Copy, PartialEq, Eq)]
struct Square {
    left: i64,
    top: i64,
    step: i64,
    points: i64,
}

impl Square {
    /// Hauteurs en mètres, f32 petit-boutiste, d'ouest en est puis du nord au sud. Chaque point est
    /// exact : deux pas emboîtés donnent la même valeur aux points communs, sauf dans une vasque, qui
    /// manque à partir de [`FAR_STEP`]. `dropped` est relu à
    /// chaque ligne ; `None` s'il répond oui.
    fn heights(&self, ground: &Ground<WorldMap>, dropped: impl Fn() -> bool) -> Option<Vec<u8>> {
        let left = self.left.rem_euclid(i64::from(WIDTH_MM));
        let mut out = Vec::with_capacity((self.points * self.points * 4) as usize);
        for j in 0..self.points {
            if dropped() {
                return None;
            }
            let y = self.top.saturating_add(j * self.step);
            let last = left + (self.points - 1) * self.step;
            let mut line = ground.zone((left, y), (last, y));
            for x in (0..self.points).map(|i| left + i * self.step) {
                let height = if self.step < FAR_STEP {
                    line.height_mm(x, y)
                } else {
                    line.undug_mm(x, y)
                };
                push_metres(&mut out, height);
            }
        }
        Some(out)
    }
}

fn push_metres(out: &mut Vec<u8>, millimetres: i32) {
    out.extend_from_slice(&(millimetres as f32 / 1_000.0).to_le_bytes());
}

/// Une demande qui attend, avec son rang.
struct Wish {
    square: Square,
    rank: i64,
}

/// Une demande en cours. `dropped` est à elle seule : redemander le même numéro en crée une autre.
struct Job {
    square: Square,
    dropped: Arc<AtomicBool>,
}

/// Un numéro n'est qu'à un seul des trois endroits à la fois.
#[derive(Default)]
struct Desk {
    waiting: BTreeMap<i64, Wish>,
    running: BTreeMap<i64, Job>,
    done: Vec<(i64, Square, Vec<u8>)>,
}

impl Desk {
    fn forget(&mut self, id: i64) {
        self.waiting.remove(&id);
        if let Some(job) = self.running.remove(&id) {
            job.dropped.store(true, Ordering::Relaxed);
        }
        self.done.retain(|(other, ..)| *other != id);
    }

    /// `false` : le même carré est déjà en cours ou prêt, rien à faire.
    fn wish(&mut self, id: i64, square: Square, rank: i64) -> bool {
        let running = self.running.get(&id).map(|job| job.square);
        let done = self.done.iter().find(|(other, ..)| *other == id);
        if running.or(done.map(|(_, square, _)| *square)) == Some(square) {
            return false;
        }
        self.forget(id);
        self.waiting.insert(id, Wish { square, rank });
        true
    }
}

struct Shared {
    seed: u64,
    /// Calculé par le premier fil prêt, ici ou dans `WorldGround` ; les autres l'attendent, le fil
    /// principal jamais.
    ground: Arc<Slot>,
    desk: Mutex<Desk>,
    bell: Condvar,
    stop: AtomicBool,
}

impl Shared {
    fn desk(&self) -> MutexGuard<'_, Desk> {
        self.desk.lock().unwrap_or_else(PoisonError::into_inner)
    }

    fn work(&self) {
        let ground = self.ground.get_or_init(|| Ground::world(self.seed));
        while let Some((id, square, dropped)) = self.next() {
            let heights = square.heights(ground, || {
                dropped.load(Ordering::Relaxed) || self.stop.load(Ordering::Relaxed)
            });
            let mut desk = self.desk();
            // Sous le verrou : un carré oublié entre-temps n'est plus dans `running`, ou un autre
            // y porte son numéro.
            if dropped.load(Ordering::Relaxed) {
                continue;
            }
            desk.running.remove(&id);
            if let Some(heights) = heights {
                desk.done.push((id, square, heights));
            }
        }
    }

    /// Le plus petit rang en attente ; dort s'il n'y a rien. `None` : il faut s'arrêter.
    fn next(&self) -> Option<(i64, Square, Arc<AtomicBool>)> {
        let mut desk = self.desk();
        loop {
            if self.stop.load(Ordering::Relaxed) {
                return None;
            }
            let first = desk.waiting.iter().min_by_key(|(id, w)| (w.rank, **id));
            if let Some((id, square)) = first.map(|(id, wish)| (*id, wish.square)) {
                desk.waiting.remove(&id);
                let dropped = Arc::new(AtomicBool::new(false));
                let job = Job {
                    square,
                    dropped: Arc::clone(&dropped),
                };
                desk.running.insert(id, job);
                return Some((id, square, dropped));
            }
            desk = self.bell.wait(desk).unwrap_or_else(PoisonError::into_inner);
        }
    }
}

/// Les fils d'un monde, comme ceux de `world_ground.rs`. À la libération, chacun s'arrête à la
/// ligne en cours, ou à la fin de la carte si elle se calcule encore, et est attendu.
struct Crew {
    shared: Arc<Shared>,
    hands: Vec<JoinHandle<()>>,
}

impl Crew {
    fn new(seed: u64) -> Self {
        let shared = Arc::new(Shared {
            seed,
            ground: slot(seed),
            desk: Mutex::default(),
            bell: Condvar::new(),
            stop: AtomicBool::new(false),
        });
        // Deux cœurs restent à l'image.
        let cores = std::thread::available_parallelism().map_or(1, usize::from);
        let hands = (0..cores.saturating_sub(2).clamp(1, THREADS))
            .filter_map(|k| {
                let shared = Arc::clone(&shared);
                std::thread::Builder::new()
                    .name(format!("satellite {k}"))
                    .spawn(move || shared.work())
                    .ok()
            })
            .collect();
        Self { shared, hands }
    }
}

impl Drop for Crew {
    fn drop(&mut self) {
        {
            // Sous le verrou : un fil qui allait s'endormir verra l'arrêt.
            let _desk = self.shared.desk();
            self.shared.stop.store(true, Ordering::Relaxed);
        }
        self.shared.bell.notify_all();
        for hand in self.hands.drain(..) {
            let _ = hand.join();
        }
    }
}

/// Niveau écrit là où il n'y a pas de lac, en mètres.
const NO_LAKE: f32 = -10_000.0;
/// Distances à la rivière et à la crête : 255 à huit cases, en centièmes de case.
const FAR: i32 = 800;
/// Éboulis : 255 à cette épaisseur, en millimètres.
const DEEP_SCREE_MM: i32 = 6_000;
/// Débit : 255 à 2^17. Un octet vaut donc 15 × log2(1 + débit).
const FLOW_STEPS: f32 = 15.0;

/// `value` de 0 à `full`, étiré sur un octet.
fn byte(value: i32, full: i32) -> u8 {
    (value.clamp(0, full) * 255 / full) as u8
}

/// Une couche de la carte, quatre octets par case, d'ouest en est puis du nord au sud.
fn layer(map: &WorldMap, which: i64) -> Option<Vec<u8>> {
    let fields = map.fields();
    let cell_bytes: &dyn Fn(usize) -> [u8; 4] = match which {
        0 => &|cell| (map.altitudes_mm()[cell] as f32 / 1_000.0).to_le_bytes(),
        1 => &|cell| {
            let climate = map.climate_at(center_of(cell));
            [
                byte(climate.temperature, 100),
                byte(climate.water, 100),
                byte(climate.light, 100),
                climate.biome as u8,
            ]
        },
        2 => &|cell| {
            let flow = (1.0 + map.discharge(cell).max(0) as f32).log2() * FLOW_STEPS;
            [
                map.waters()[cell] as u8,
                flow.min(255.0) as u8,
                byte(fields.wetness[cell], 100),
                byte(fields.hardness[cell], 1_024),
            ]
        },
        3 => &|cell| {
            map.lake_level_mm(cell)
                .map_or(NO_LAKE, |level| level as f32 / 1_000.0)
                .to_le_bytes()
        },
        4 => &|cell| {
            [
                byte(fields.river_distance[cell], FAR),
                byte(fields.ridge_distance[cell], FAR),
                byte(fields.scree_mm[cell], DEEP_SCREE_MM),
                byte(fields.sunlight[cell], 100),
            ]
        },
        _ => return None,
    };
    Some((0..CELLS).flat_map(cell_bytes).collect())
}

/// La planète d'une graine, lue par le satellite.
#[derive(GodotClass)]
#[class(base = RefCounted, init)]
struct PlanetMap {
    base: Base<RefCounted>,
    crew: Option<Crew>,
}

impl PlanetMap {
    fn crew(&self) -> Option<&Crew> {
        if self.crew.is_none() {
            godot_error!("PlanetMap : appeler configure(seed) d'abord");
        }
        self.crew.as_ref()
    }

    fn ground(&self) -> Option<&Ground<WorldMap>> {
        self.crew.as_ref()?.shared.ground.get()
    }
}

#[godot_api]
impl PlanetMap {
    /// Choisit le monde et lance les fils ; la carte se calcule sur l'un d'eux. Rappelé, il
    /// abandonne l'ancien monde et ses demandes.
    #[func]
    fn configure(&mut self, seed: i64) {
        self.crew = None;
        self.crew = Some(Crew::new(seed as u64));
    }

    /// La carte est calculée. Les carrés peuvent être demandés avant.
    #[func]
    fn is_ready(&self) -> bool {
        self.ground().is_some()
    }

    /// Version de la carte du monde (`PLANET_VERSION`).
    #[func]
    fn version(&self) -> i64 {
        i64::from(PLANET_VERSION)
    }

    /// Colonnes et rangées de la carte.
    #[func]
    fn cells(&self) -> Vector2i {
        Vector2i::new(COLUMNS as i32, ROWS as i32)
    }

    /// Largeur est-ouest et profondeur nord-sud, en mètres.
    #[func]
    fn size_m(&self) -> Vector2 {
        Vector2::new(WIDTH_MM as f32 / 1_000.0, DEPTH_MM as f32 / 1_000.0)
    }

    /// Une couche de la carte entière, quatre octets par case, la première rangée au nord :
    /// - 0 : altitude (m, f32) ;
    /// - 1 : température, eau, lumière (0 à 100 sur un octet), code du biome ;
    /// - 2 : code de l'eau (0 terre, 1 mer, 2 lac, 3 rivière), débit (15 × log2(1 + débit)),
    ///   humidité, dureté de la roche ;
    /// - 3 : niveau du lac (m, f32), -10 000 sans lac ;
    /// - 4 : distance à la rivière, à la crête (255 = huit cases), éboulis (255 = 6 m),
    ///   ensoleillement.
    ///
    /// Vide si la carte n'est pas prête. Calculé à l'appel : à garder, pas à redemander.
    #[func]
    fn overview(&self, which: i64) -> PackedByteArray {
        let Some(ground) = self.ground() else {
            godot_error!("PlanetMap : carte pas prête (is_ready d'abord)");
            return PackedByteArray::new();
        };
        let Some(bytes) = layer(ground.map(), which) else {
            godot_error!("PlanetMap : couche {which} inconnue (0 à 4)");
            return PackedByteArray::new();
        };
        PackedByteArray::from(bytes.as_slice())
    }

    /// Demande un carré de hauteurs, bord inclus, `points` par côté. Le plus petit `rank` passe
    /// d'abord. `left_mm` boucle ; au-delà des bords nord et sud, la hauteur du bord. Redemander un
    /// numéro en attente change son rang ; avec un autre carré, il remplace l'ancien.
    #[func]
    fn request_patch(
        &self,
        id: i64,
        left_mm: i64,
        top_mm: i64,
        step_mm: i64,
        points: i64,
        rank: i64,
    ) {
        let Some(crew) = self.crew() else {
            return;
        };
        if !(1..=i64::from(WIDTH_MM)).contains(&step_mm) || !(1..=MOST_POINTS).contains(&points) {
            godot_error!("PlanetMap : carré {id} refusé (pas {step_mm} mm, {points} points)");
            return;
        }
        let square = Square {
            left: left_mm,
            top: top_mm,
            step: step_mm,
            points,
        };
        if crew.shared.desk().wish(id, square, rank) {
            crew.shared.bell.notify_one();
        }
    }

    /// N'en veut plus : ni en attente, ni en cours (le fil s'arrête à la ligne), ni déjà prêt.
    #[func]
    fn forget(&self, id: i64) {
        if let Some(crew) = self.crew() {
            crew.shared.desk().forget(id);
        }
    }

    /// Les carrés finis, `most` au plus, dans l'ordre où ils ont fini : `id`, `heights` (m, f32,
    /// d'ouest en est puis du nord au sud). Chacun n'est rendu qu'une fois.
    #[func]
    fn poll(&self, most: i64) -> Array<VarDictionary> {
        let Some(crew) = self.crew() else {
            return Array::new();
        };
        let done: Vec<_> = {
            let mut desk = crew.shared.desk();
            let count = desk.done.len().min(most.max(0) as usize);
            desk.done.drain(..count).collect()
        };
        done.into_iter()
            .map(|(id, _, heights)| {
                let mut out = VarDictionary::new();
                out.set("id", id);
                out.set("heights", &PackedByteArray::from(heights.as_slice()));
                out
            })
            .collect()
    }

    /// Hauteur du sol en millimètres, la même que celle des carrés. Zéro tant que la carte n'est
    /// pas prête.
    #[func]
    fn height_mm(&self, x_mm: i64, y_mm: i64) -> i64 {
        self.ground()
            .map_or(0, |ground| i64::from(ground.height_mm(x_mm, y_mm)))
    }

    /// Longitude (est) et latitude (nord) d'un point du monde, en degrés.
    #[func]
    fn lonlat(&self, x_mm: i64, y_mm: i64) -> Vector2 {
        let at = globe_from_world(Vec2 {
            x: x_mm.rem_euclid(i64::from(WIDTH_MM)) as i32,
            y: y_mm.clamp(0, i64::from(DEPTH_MM)) as i32,
        });
        let degrees = |millionths: i32| (f64::from(millionths) / 1e6) as f32;
        Vector2::new(degrees(at.lon), degrees(at.lat))
    }

    /// Point du monde (mm) d'une longitude et d'une latitude en degrés.
    #[func]
    fn place_mm(&self, lon: f64, lat: f64) -> Vector2i {
        let turned = (lon + 180.0).rem_euclid(360.0) - 180.0;
        let millionths = |degrees: f64| (degrees * 1e6).round() as i32;
        let at = world_from_globe(LonLat {
            lon: millionths(turned),
            lat: millionths(lat.clamp(-90.0, 90.0)),
        });
        Vector2i::new(at.x, at.y)
    }

    /// Les dix lieux de naissance de ce monde, dans l'ordre de `SITE_KEYS` : `id`, `at` (mm) et
    /// `lonlat` (degrés). Le lieu caché en fait partie : à l'écran de le taire. Vide tant que la
    /// carte n'est pas prête.
    #[func]
    fn birthplaces(&self) -> Array<VarDictionary> {
        let Some(ground) = self.ground() else {
            return Array::new();
        };
        let places = ground.map().birthplaces();
        places
            .into_iter()
            .map(|(key, at)| {
                let mut out = VarDictionary::new();
                out.set("id", &StringName::from(key));
                out.set("at", Vector2i::new(at.x, at.y));
                out.set("lonlat", self.lonlat(i64::from(at.x), i64::from(at.y)));
                out
            })
            .collect()
    }
}

#[cfg(test)]
mod tests {
    use std::sync::OnceLock;

    use super::*;
    use std::time::Instant;

    fn ground() -> &'static Ground<WorldMap> {
        static GROUND: OnceLock<Ground<WorldMap>> = OnceLock::new();
        GROUND.get_or_init(|| Ground::world(7))
    }

    fn metres(bytes: &[u8]) -> Vec<f32> {
        let words = bytes.as_chunks::<4>().0;
        words.iter().map(|word| f32::from_le_bytes(*word)).collect()
    }

    #[test]
    fn square_is_the_ground_and_wraps() {
        let turn = i64::from(WIDTH_MM);
        // À cheval sur la couture est-ouest.
        let square = Square {
            left: -4 * 24_000,
            top: 12_345_678,
            step: 24_000,
            points: 9,
        };
        let here = square.heights(ground(), || false).unwrap();
        for (k, height) in metres(&here).into_iter().enumerate() {
            let (i, j) = (k as i64 % 9, k as i64 / 9);
            let x = (square.left + i * square.step).rem_euclid(turn);
            let y = square.top + j * square.step;
            let mm = ground().zone((x, y), (x, y)).undug_mm(x, y);
            assert_eq!(height, mm as f32 / 1_000.0, "point {i}, {j}");
        }
        let left = square.left + 3 * turn;
        let around = Square { left, ..square }.heights(ground(), || false);
        assert_eq!(around, Some(here));
        assert_eq!(square.heights(ground(), || true), None);
    }

    #[test]
    fn overview_neighbours_are_in_place() {
        let map = ground().map();
        let altitude = metres(&layer(map, 0).unwrap());
        assert_eq!(altitude.len(), CELLS);
        // Au milieu, puis sur la couture : les voisins ouest et est changent de bout de rangée.
        for (column, row) in [(700, 300), (0, 200), (COLUMNS - 1, 400)] {
            let at = center_of(row * COLUMNS + column);
            let west = (column + COLUMNS - 1) % COLUMNS;
            let east = (column + 1) % COLUMNS;
            let sides = [
                (west, row, -48_000, 0),
                (east, row, 48_000, 0),
                (column, row - 1, 0, -48_000),
                (column, row + 1, 0, 48_000),
            ];
            for (i, j, dx, dy) in sides {
                let mm = map.altitude_mm(Vec2 {
                    x: at.x + dx,
                    y: at.y + dy,
                });
                assert_eq!(altitude[j * COLUMNS + i], mm as f32 / 1_000.0);
            }
        }
    }

    /// Mesure, à lancer en release : `--ignored --nocapture`.
    #[test]
    #[ignore = "mesure"]
    fn time_squares() {
        let start = Instant::now();
        let map = ground().map();
        println!("carte : {:?}", start.elapsed());
        let most = |values: &[i32]| *values.iter().max().unwrap();
        let mut flows: Vec<i32> = (0..CELLS).map(|cell| map.discharge(cell)).collect();
        flows.sort_unstable();
        println!(
            "débit max {}, 99 % {}",
            most(&flows),
            flows[CELLS / 100 * 99]
        );
        println!("éboulis max {} mm", most(&map.fields().scree_mm));
        for which in 0..5 {
            let start = Instant::now();
            layer(map, which);
            println!("couche {which} : {:?}", start.elapsed());
        }
        // Le point le plus haut : pente, ravines et roche, le cas cher.
        let heights = map.altitudes_mm();
        let top = (0..CELLS).max_by_key(|cell| heights[*cell]).unwrap();
        let sea = (0..CELLS).min_by_key(|cell| heights[*cell]).unwrap();
        for (name, cell) in [("sommet", top), ("mer", sea)] {
            for step in [375, 24_000] {
                let at = center_of(cell);
                let square = Square {
                    left: i64::from(at.x) - 128 * step,
                    top: i64::from(at.y) - 128 * step,
                    step,
                    points: 257,
                };
                let start = Instant::now();
                square.heights(ground(), || false);
                println!("{name}, pas {step} mm : {:?}", start.elapsed());
            }
        }
    }
}
