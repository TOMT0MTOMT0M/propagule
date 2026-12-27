//! Le sol du monde continu, par morceaux (spec 020, « Contrat entre Rust et Godot »). Le calcul
//! est dans `core_sim::planet::height` ; ici, une file à rangs et ses fils. Le fil principal ne
//! fait que demander et recopier des tableaux finis.

use std::collections::{BTreeMap, BTreeSet, VecDeque};
use std::f64::consts::FRAC_PI_2;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::mpsc::{channel, Receiver, Sender};
use std::sync::{Arc, Condvar, Mutex, MutexGuard, OnceLock, PoisonError};
use std::thread::JoinHandle;
use std::time::Instant;

use core_sim::planet::height::{Ground, Ring, Tile, POINTS};
use core_sim::planet::lakes::Lakes;
use core_sim::planet::sky::{Birth, Sky};
use core_sim::planet::{fresh_level_mm, heard, WorldMap, DEPTH_MM, WIDTH_MM};
use core_sim::woods::Woods;
use core_sim::Vec2;
use godot::classes::Os;
use godot::prelude::*;

use crate::banks::{self, Banks};
use crate::lakes::PITCH_M;
use crate::one_world::{slot, Slot};
use crate::pond::{gap, Job, Pond, Water};
use crate::pools::{self, Sheets};
use crate::slope_places;
use crate::weather::{self, View};

/// Un point du monde ; `x` peut dépasser un tour.
fn world_point(x: i64, y: i64) -> Vec2 {
    Vec2 {
        x: x.rem_euclid(i64::from(WIDTH_MM)) as i32,
        y: y.clamp(0, i64::from(DEPTH_MM)) as i32,
    }
}

const THREADS: usize = 4;

/// Un cap de la carte (degrés, de l'est vers le sud) en cap du jeu, `atan2(est, sud)`.
fn course_from(degrees: i32) -> f64 {
    FRAC_PI_2 - f64::from(degrees).to_radians()
}

/// Anneau, `cx`, `cy`. L'ordre départage deux rangs égaux.
type Key = (Ring, i64, i64);

/// Ce qu'un fil rend : le sol, et les plantes d'un morceau moyen si `plant` les a demandées.
struct Load {
    tile: Tile,
    /// Six nombres par plante, dans l'ordre de `WorldGround::plants`.
    plants: Option<Vec<f32>>,
    /// Les vasques d'un morceau moyen, et ce qui pousse à leur bord ; ses arbustes sont dans `plants`.
    pools: Sheets,
    banks: Banks,
}

struct Done {
    key: Key,
    load: Load,
    micros: i64,
}

#[derive(Default)]
struct Desk {
    waiting: BTreeMap<Key, i64>,
    running: BTreeSet<Key>,
    done: Vec<Done>,
    /// Morceaux déjà recopiés : rendre leur mémoire au système coûte, un fil s'en charge.
    scrap: Vec<Load>,
    /// Le semis à faire avec chaque morceau moyen ; `None` tant que Godot ne plante rien.
    woods: Option<Arc<Woods>>,
}

struct Shared {
    seed: u64,
    /// Marquer le sol des lacs ; faux avec `--lake-bed=off`, pour comparer.
    beds: bool,
    /// Calculé par le premier fil prêt, ici ou dans `PlanetMap` ; les autres l'attendent, le fil
    /// principal jamais.
    ground: Arc<Slot>,
    /// Les lacs de la carte, communs aux nappes, aux bois et aux bêtes.
    lakes: OnceLock<Arc<Lakes>>,
    /// Le ciel de la carte, calculé avec elle par le premier fil prêt.
    sky: OnceLock<Arc<Sky>>,
    desk: Mutex<Desk>,
    bell: Condvar,
    /// Les nappes à bâtir, et ce qui réveille leurs deux fils.
    pond: Mutex<Pond>,
    sluice: Condvar,
    stop: AtomicBool,
}

impl Shared {
    fn new(seed: u64, beds: bool) -> Self {
        Self {
            seed,
            beds,
            ground: slot(seed),
            lakes: OnceLock::new(),
            sky: OnceLock::new(),
            desk: Mutex::default(),
            bell: Condvar::new(),
            pond: Mutex::default(),
            sluice: Condvar::new(),
            stop: AtomicBool::new(false),
        }
    }

    fn desk(&self) -> MutexGuard<'_, Desk> {
        self.desk.lock().unwrap_or_else(PoisonError::into_inner)
    }

    fn pond(&self) -> MutexGuard<'_, Pond> {
        self.pond.lock().unwrap_or_else(PoisonError::into_inner)
    }

    /// Le monde et son ciel : calculés ici ou attendus. Pour les fils, jamais pour le fil principal.
    fn world(&self) -> &Ground<WorldMap> {
        let ground = self.ground.get_or_init(|| Ground::world(self.seed));
        self.sky.get_or_init(|| Sky::shared(ground.map()));
        ground
    }

    fn view<'a>(&'a self, births: &'a [Birth]) -> Option<View<'a>> {
        Some(View {
            map: self.ground.get()?.map(),
            sky: self.sky.get()?,
            births,
        })
    }

    fn work(&self) {
        let ground = self.world();
        while let Some(key) = self.next() {
            let start = Instant::now();
            let load = ground
                .tile(key.0, key.1, key.2, &self.stop)
                .and_then(|tile| self.sow(ground, key, tile));
            let micros = start.elapsed().as_micros() as i64;
            let mut desk = self.desk();
            desk.running.remove(&key);
            if let Some(load) = load {
                desk.done.push(Done { key, load, micros });
            }
        }
    }

    fn lakes(&self, ground: &Ground<WorldMap>) -> &Arc<Lakes> {
        self.lakes.get_or_init(|| Lakes::shared(ground.map()))
    }

    /// Un des deux fils des nappes. L'un ne sert que les demandes de Godot ; l'autre (`spare`) les sert
    /// aussi, et prépare entre-temps les autres lacs : les bêtes se sèment sur le fil principal et ne
    /// doivent pas attendre une nappe.
    fn pour(&self, spare: bool, made: &Sender<(usize, Water)>) {
        let ground = self.world();
        let lakes = self.lakes(ground);
        if spare {
            self.pond().prepare(0..lakes.all.len());
        }
        while let Some(job) = self.next_sheet(lakes, spare) {
            let number = match job {
                Job::Asked(number) => number,
                Job::Ahead(number) => {
                    lakes.sheet(ground, number);
                    if !self.pond().prepared() {
                        continue;
                    }
                    number
                }
            };
            if let Some(water) = Water::new(lakes, ground, number) {
                if made.send((number, water)).is_err() {
                    return;
                }
            }
        }
    }

    /// La nappe suivante ; dort s'il n'y a rien. `None` : il faut s'arrêter.
    fn next_sheet(&self, lakes: &Lakes, spare: bool) -> Option<Job> {
        let mut pond = self.pond();
        loop {
            if self.stop.load(Ordering::Relaxed) {
                return None;
            }
            if let Some(job) = pond.next(spare, |number, at| away(lakes, number, at)) {
                return Some(job);
            }
            pond = (self.sluice.wait(pond)).unwrap_or_else(PoisonError::into_inner);
        }
    }

    /// Finit un morceau sur les hauteurs qu'on vient de calculer : mouille les vasques, les lacs et leur
    /// tour, puis, pour un morceau moyen, dresse les nappes des vasques et sème. `None` : le
    /// monde se ferme, et un morceau inachevé ne sort pas d'ici.
    fn sow(&self, ground: &Ground<WorldMap>, key: Key, mut tile: Tile) -> Option<Load> {
        let (ring, cx, cy) = key;
        let pools = pools::around(ground, ring, cx, cy);
        pools::soak(&pools, ring, &mut tile);
        // `flood` peut attendre une nappe : pas quand le monde se ferme.
        if self.beds {
            let stop = &self.stop;
            if stop.load(Ordering::Relaxed)
                || !pools::flood(self.lakes(ground), ground, key, &mut tile, stop)
            {
                return None;
            }
        }
        let (pools, mut banks) = match ring {
            Ring::Middle => (
                Sheets::new(&pools),
                banks::grow(ground, (cx, cy), pools.iter().filter(|pool| pool.is_own())),
            ),
            Ring::Fine => Default::default(),
        };
        let woods = match ring {
            Ring::Middle => self.desk().woods.clone(),
            Ring::Fine => None,
        };
        let plants = woods.map(|woods| {
            let lakes = self.lakes(ground);
            woods
                .sow(
                    ground.map(),
                    cx,
                    cy,
                    &tile.heights,
                    |x, y| ground.height_mm(x, y),
                    |x, y| fresh_level_mm(ground, lakes, world_point(x, y)),
                )
                .iter()
                .flat_map(|p| [p.x, p.y, p.z, p.yaw, p.scale, f32::from(p.kind)])
                .chain(std::mem::take(&mut banks.shrubs))
                .collect()
        });
        Some(Load {
            tile,
            plants,
            pools,
            banks,
        })
    }

    /// Le plus petit rang en attente ; dort s'il n'y a rien. `None` : il faut s'arrêter.
    fn next(&self) -> Option<Key> {
        let mut desk = self.desk();
        loop {
            if self.stop.load(Ordering::Relaxed) {
                return None;
            }
            let first = desk
                .waiting
                .iter()
                .min_by_key(|(key, rank)| (**rank, **key));
            if let Some(key) = first.map(|(key, _)| *key) {
                desk.waiting.remove(&key);
                desk.running.insert(key);
                let scrap = std::mem::take(&mut desk.scrap);
                drop(desk);
                drop(scrap);
                return Some(key);
            }
            if !desk.scrap.is_empty() {
                let scrap = std::mem::take(&mut desk.scrap);
                drop(desk);
                drop(scrap);
                desk = self.desk();
                continue;
            }
            desk = self.bell.wait(desk).unwrap_or_else(PoisonError::into_inner);
        }
    }
}

/// Carré de la distance d'un point au bord d'un lac (mm²).
fn away(lakes: &Lakes, number: usize, at: [i64; 2]) -> i64 {
    let lake = lakes.all.get(number);
    lake.map_or(i64::MAX, |lake| gap(lake.corner, lake.size, at))
}

/// Les fils d'un monde. À la libération, chacun s'arrête à la rangée de points en cours, du sol ou de la marque
/// des lacs, et est attendu : aucun ne survit à l'objet, ni à la bibliothèque. Trois calculs vont jusqu'à leur
/// fin : un semis, la nappe d'un lac et la carte du monde. Un morceau interrompu est jeté : ni montré, ni gardé.
struct Crew {
    shared: Arc<Shared>,
    hands: Vec<JoinHandle<()>>,
    sheets: Receiver<(usize, Water)>,
    /// Nappes finies que Godot n'a pas encore prises.
    ready: BTreeMap<usize, Water>,
}

impl Crew {
    fn new(seed: u64, beds: bool) -> Self {
        let shared = Arc::new(Shared::new(seed, beds));
        // Deux cœurs restent au jeu.
        let cores = std::thread::available_parallelism().map_or(1, usize::from);
        let mut hands: Vec<_> = (0..cores.saturating_sub(2).clamp(1, THREADS))
            .filter_map(|k| {
                let shared = Arc::clone(&shared);
                std::thread::Builder::new()
                    .name(format!("sol {k}"))
                    .spawn(move || shared.work())
                    .ok()
            })
            .collect();
        let (made, sheets) = channel();
        for (name, spare) in [("lacs", false), ("lacs d'avance", true)] {
            let (shared, made) = (Arc::clone(&shared), made.clone());
            hands.extend(
                std::thread::Builder::new()
                    .name(name.into())
                    .spawn(move || shared.pour(spare, &made)),
            );
        }
        Self {
            shared,
            hands,
            sheets,
            ready: BTreeMap::new(),
        }
    }

    /// La plus proche du joueur parmi les nappes finies.
    fn take_sheet(&mut self) -> Option<(usize, Water)> {
        self.ready.extend(self.sheets.try_iter());
        let lakes = self.shared.lakes.get()?;
        let near = self.shared.pond().near();
        let far = |number: usize| near.map_or(0, |at| away(lakes, number, at));
        let number = self.ready.keys().copied().min_by_key(|n| (far(*n), *n))?;
        self.ready.remove_entry(&number)
    }
}

impl Drop for Crew {
    fn drop(&mut self) {
        {
            // Sous les verrous : un fil qui allait s'endormir verra l'arrêt.
            let _desk = self.shared.desk();
            let _pond = self.shared.pond();
            self.shared.stop.store(true, Ordering::Relaxed);
        }
        self.shared.bell.notify_all();
        self.shared.sluice.notify_all();
        for hand in self.hands.drain(..) {
            let _ = hand.join();
        }
    }
}

/// Tableaux de Godot resservis d'un morceau moyen à l'autre : en créer un neuf coûte trois fois la
/// copie. Godot les relâche dès la pose. Il garde ceux de l'anneau fin : resservis, ils se
/// dédoubleraient avant d'être réécrits, une copie de plus.
#[derive(Default)]
struct Shelf {
    spare: VecDeque<PackedByteArray>,
}

impl Shelf {
    const KEPT: usize = 2;

    fn fill(&mut self, bytes: &[u8]) -> PackedByteArray {
        let ready = self.spare.len() >= Self::KEPT;
        let spare = if ready { self.spare.pop_front() } else { None };
        let array = match spare.filter(|a| a.len() == bytes.len()) {
            Some(mut array) => {
                array.as_mut_slice().copy_from_slice(bytes);
                array
            }
            None => PackedByteArray::from(bytes),
        };
        self.spare.push_back(array.clone());
        array
    }
}

/// Morceaux fins par pas de 1 536 m de l'origine, et côté d'un morceau fin en mètres.
const PER_STEP: i64 = 8;
const FINE_SIDE: f64 = 192.0;
/// Un morceau fin demandé à ce rang ou moins porte le joueur (`_rank` d'`open_ground.gd`).
const UNDERFOOT: i64 = 1;

/// Le sol lu autour d'un corps, dans le repère de Godot.
pub(crate) struct Seen<'a> {
    ground: &'a WorldGround,
    /// Premier morceau fin du repère.
    corner: [i64; 2],
    last: Option<((i64, i64), &'a [f32])>,
}

impl Seen<'_> {
    /// Hauteur en mètres, sur le triangle dessiné et touché. Là où le morceau fin n'est pas arrivé,
    /// la même hauteur recalculée.
    pub(crate) fn height(&mut self, x: f32, z: f32) -> f32 {
        let cell = [x, z].map(|v| f64::from(v) / FINE_SIDE);
        let first = cell.map(f64::floor);
        let at = (
            first[0] as i64 + self.corner[0],
            first[1] as i64 + self.corner[1],
        );
        if self.last.is_none_or(|(kept, _)| kept != at) {
            self.last = self.ground.laid.get(&at).map(|h| (at, h.as_slice()));
        }
        if let Some((_, heights)) = self.last {
            let [i, j] = [0, 1].map(|k| (cell[k] - first[k]) * (POINTS - 1) as f64);
            return on_triangle(heights, i, j);
        }
        let mm = [0, 1].map(|k| {
            let metres = cell[k] * FINE_SIDE + self.corner[k] as f64 * FINE_SIDE;
            (metres * 1_000.0).round() as i64
        });
        self.ground.height_mm(mm[0], mm[1]) as f32 / 1_000.0
    }
}

/// Même découpe que `open_ground.gd` (`height`), que le maillage et que la collision.
fn on_triangle(heights: &[f32], i: f64, j: f64) -> f32 {
    let (x, z) = ((i as usize).min(POINTS - 2), (j as usize).min(POINTS - 2));
    let (u, v) = ((i - x as f64) as f32, (j - z as f64) as f32);
    let at = z * POINTS + x;
    let (right, down) = (heights[at + 1], heights[at + POINTS]);
    if u + v <= 1.0 {
        let near = heights[at];
        near + (right - near) * u + (down - near) * v
    } else {
        let far = heights[at + POINTS + 1];
        far + (down - far) * (1.0 - u) + (right - far) * (1.0 - v)
    }
}

/// Le sol nu du monde, demandé par morceaux.
#[derive(GodotClass)]
#[class(base = RefCounted, init)]
pub(crate) struct WorldGround {
    base: Base<RefCounted>,
    crew: Option<Crew>,
    maps: [Shelf; 2],
    /// Morceaux annoncés par `poll`, et ce que Godot en a déjà pris : hauteurs, carte A, carte B,
    /// plantes. Un morceau sans semis compte ses plantes comme prises.
    held: BTreeMap<Key, (Load, [bool; 4])>,
    /// Hauteurs des morceaux fins posés, les tableaux mêmes que tient Godot, jusqu'à `leave`.
    laid: BTreeMap<(i64, i64), PackedFloat32Array>,
}

fn key(ring: i64, cx: i64, cy: i64) -> Option<Key> {
    let ring = match ring {
        0 => Ring::Fine,
        1 => Ring::Middle,
        _ => {
            godot_error!("WorldGround : anneau {ring} inconnu (0 fin, 1 moyen)");
            return None;
        }
    };
    Some((ring, cx, cy))
}

impl WorldGround {
    /// `anchor` : origine de Godot, en pas de 1 536 m.
    pub(crate) fn seen_from(&self, anchor: [i32; 2]) -> Seen<'_> {
        Seen {
            ground: self,
            corner: anchor.map(|k| i64::from(k) * PER_STEP),
            last: None,
        }
    }

    /// Le sol et la carte, une fois calculés.
    pub(crate) fn known(&self) -> Option<&Ground<WorldMap>> {
        self.crew()?.shared.ground.get()
    }

    /// Le ciel de la carte, une fois calculés l'un et l'autre, avec les naissances dont il tient compte.
    pub(crate) fn view<'a>(&'a self, births: &'a [Birth]) -> Option<View<'a>> {
        self.crew()?.shared.view(births)
    }

    fn crew(&self) -> Option<&Crew> {
        if self.crew.is_none() {
            godot_error!("WorldGround : appeler configure(seed) d'abord");
        }
        self.crew.as_ref()
    }

    /// Une part d'un morceau tenu, par `read`. Toutes prises, le morceau part au rebut.
    fn part<T>(
        &mut self,
        at: (i64, i64, i64),
        part: usize,
        read: impl FnOnce(&mut [Shelf; 2], &Load) -> T,
    ) -> Option<T> {
        let key = key(at.0, at.1, at.2)?;
        let Some((load, taken)) = self.held.get_mut(&key) else {
            godot_error!(
                "WorldGround : morceau {at:?} pas tenu (poll d'abord, une prise par part)"
            );
            return None;
        };
        let out = read(&mut self.maps, load);
        taken[part] = true;
        if *taken == [true; 4] {
            self.scrap(key);
        }
        Some(out)
    }

    /// Rend la mémoire d'un morceau tenu, sur un fil.
    fn scrap(&mut self, key: Key) {
        let (Some((load, _)), Some(crew)) = (self.held.remove(&key), &self.crew) else {
            return;
        };
        crew.shared.desk().scrap.push(load);
        crew.shared.bell.notify_one();
    }
}

/// Points par côté d'une dalle de collision, et inverse du pas fin (m).
const SLAB: usize = 129;
const PER_METRE: f32 = 1.0 / 0.375;

#[godot_api]
impl WorldGround {
    /// Choisit le monde et lance les fils. Rappelé, il abandonne l'ancien monde et ses demandes.
    /// `--lake-bed=off` laisse le sol des lacs comme celui des prés.
    #[func]
    fn configure(&mut self, seed: i64) {
        self.crew = None;
        self.held.clear();
        self.laid.clear();
        let words = Os::singleton().get_cmdline_user_args();
        let bare = |word: &GString| *word == "--lake-bed=off";
        self.crew = Some(Crew::new(seed as u64, !words.as_slice().iter().any(bare)));
    }

    /// À partir d'ici, chaque morceau moyen calculé vient avec ses arbres (`plants`) ; à appeler
    /// après `configure`, avant `request`. `home` : la naissance en millimètres (`home_mm`), un
    /// cercle de 25 m y reste libre ; zéro, aucun cercle. `on` faux : plus de semis. Sans cet appel,
    /// rien n'est semé ni retenu. Un morceau déjà calculé ne change pas.
    #[func]
    fn plant(&self, on: bool, home: Vector2i) {
        let Some(crew) = self.crew() else {
            return;
        };
        let woods = on.then(|| {
            let woods = Woods::new(crew.shared.seed);
            Arc::new(if home == Vector2i::ZERO {
                woods
            } else {
                woods.around_birth(Vec2 {
                    x: home.x,
                    y: home.y,
                })
            })
        });
        crew.shared.desk().woods = woods;
        if home != Vector2i::ZERO {
            let home = [home.x, home.y].map(i64::from);
            crew.shared.pond().stand(home);
        }
    }

    /// Demande un morceau ; `ring` : 0 fin, 1 moyen. Le plus petit `rank` passe d'abord. Redemander
    /// un morceau en attente change son rang ; en cours ou prêt, la demande est sans effet. Un morceau
    /// fin de rang 0 ou 1 est celui du joueur : il l'attend, et les lacs se rangent autour de lui.
    #[func]
    fn request(&self, ring: i64, cx: i64, cy: i64, rank: i64) {
        let (Some(key), Some(crew)) = (key(ring, cx, cy), self.crew()) else {
            return;
        };
        let mut desk = crew.shared.desk();
        if desk.running.contains(&key) || desk.done.iter().any(|done| done.key == key) {
            return;
        }
        desk.waiting.insert(key, rank);
        drop(desk);
        if key.0 == Ring::Fine && rank <= UNDERFOOT {
            let middle = [cx, cy].map(|c| ((c as f64 + 0.5) * FINE_SIDE * 1_000.0) as i64);
            crew.shared.pond().stand(middle);
        }
        crew.shared.bell.notify_one();
    }

    /// Annule une demande qui n'est pas commencée. Un morceau en cours ou prêt sera rendu.
    #[func]
    fn forget(&self, ring: i64, cx: i64, cy: i64) {
        if let (Some(key), Some(crew)) = (key(ring, cx, cy), self.crew()) {
            crew.shared.desk().waiting.remove(&key);
        }
    }

    /// Les morceaux finis, `most` au plus, dans l'ordre où ils ont fini : `ring`, `cx`, `cy`, `low`,
    /// `high` (mètres), `micros` (calcul). Rien n'est recopié ici : le morceau reste tenu jusqu'à
    /// ce que `heights`, les deux `map` et, s'il a été semé, `plants` soient pris, ou jusqu'à
    /// `release`. Un morceau moyen qui a des vasques les donne aussitôt, tout est petit : `pools` (`x`, `z`
    /// depuis le coin du morceau, niveau, et jusqu'où va la nappe, en mètres : il y a de l'eau là où le sol y
    /// est sous le niveau), `pool_vertices` et `pool_indices`, leurs nappes en un seul maillage ; `pool_tufts`,
    /// seize nombres par touffe de rive, prêts pour une `MultiMesh` posée au milieu de la vasque et à son
    /// niveau, et `pool_ends`, où finissent celles de chacune.
    #[func]
    fn poll(&mut self, most: i64) -> Array<VarDictionary> {
        let Some(crew) = self.crew() else {
            return Array::new();
        };
        let done: Vec<Done> = {
            let mut desk = crew.shared.desk();
            let count = desk.done.len().min(most.max(0) as usize);
            desk.done.drain(..count).collect()
        };
        done.into_iter()
            .map(|Done { key, load, micros }| {
                let mut out = VarDictionary::new();
                out.set("ring", key.0 as i64);
                out.set("cx", key.1);
                out.set("cy", key.2);
                out.set("low", load.tile.low);
                out.set("high", load.tile.high);
                out.set("micros", micros);
                let pools = &load.pools;
                if !pools.places.is_empty() {
                    let places: PackedVector4Array = (pools.places.iter())
                        .map(|[x, z, level, radius]| Vector4::new(*x, *z, *level, *radius))
                        .collect();
                    out.set("pools", &places);
                    let vertices = PackedVector3Array::from(pools.vertices.as_slice());
                    out.set("pool_vertices", &vertices);
                    let indices = PackedInt32Array::from(pools.indices.as_slice());
                    out.set("pool_indices", &indices);
                    let tufts = PackedFloat32Array::from(load.banks.tufts.as_slice());
                    out.set("pool_tufts", &tufts);
                    let ends = PackedInt32Array::from(load.banks.ends.as_slice());
                    out.set("pool_ends", &ends);
                }
                let bare = load.plants.is_none();
                self.held.insert(key, (load, [false, false, false, bare]));
                out
            })
            .collect()
    }

    /// Hauteurs d'un morceau tenu, en mètres, 513 par rangée. Un morceau fin sert aussi aux corps
    /// qui marchent dessus (`CreatureBody.walk_on`), jusqu'à `leave`.
    #[func]
    fn heights(&mut self, ring: i64, cx: i64, cy: i64) -> PackedFloat32Array {
        let heights = self.part((ring, cx, cy), 0, |_, load| {
            PackedFloat32Array::from(load.tile.heights.as_slice())
        });
        if let (0, Some(heights)) = (ring, &heights) {
            self.laid.insert((cx, cy), heights.clone());
        }
        heights.unwrap_or_default()
    }

    /// Arbres et arbustes d'un morceau moyen tenu, six nombres par plante : `x`, `y`, `z` (mètres ;
    /// `x` et `z` depuis le coin du morceau, `y` absolu), `yaw` (radians), `scale`, `kind`
    /// (essence × 16 + port × 4 + tirage). Vide, avec une erreur, si `plant` n'a pas été appelé avant
    /// la demande.
    #[func]
    fn plants(&mut self, cx: i64, cy: i64) -> PackedFloat32Array {
        if let Some((Load { plants: None, .. }, _)) = self.held.get(&(Ring::Middle, cx, cy)) {
            godot_error!("WorldGround : morceau moyen ({cx}, {cy}) sans semis (plant d'abord)");
            return PackedFloat32Array::new();
        }
        self.part((1, cx, cy), 3, |_, load| {
            PackedFloat32Array::from(load.plants.as_deref().unwrap_or_default())
        })
        .unwrap_or_default()
    }

    /// Godot quitte un morceau fin posé : plus aucun corps ne marche dessus.
    #[func]
    fn leave(&mut self, cx: i64, cy: i64) {
        self.laid.remove(&(cx, cy));
    }

    /// Carte d'un morceau tenu : 0 pour A (RGBAF), 1 pour B (RGBAH). Pour l'anneau moyen, moins cher si
    /// Godot relâche ces octets dès la pose.
    #[func]
    fn map(&mut self, ring: i64, cx: i64, cy: i64, which: i64) -> PackedByteArray {
        let which = usize::from(which != 0);
        self.part((ring, cx, cy), 1 + which, |shelves, load| {
            let bytes = match which {
                0 => &load.tile.map_a,
                _ => &load.tile.map_b,
            };
            match ring {
                0 => PackedByteArray::from(bytes.as_slice()),
                _ => shelves[which].fill(bytes),
            }
        })
        .unwrap_or_default()
    }

    /// Abandonne un morceau tenu. Sans effet s'il ne l'est pas.
    #[func]
    fn release(&mut self, ring: i64, cx: i64, cy: i64) {
        if let Some(key) = key(ring, cx, cy) {
            self.scrap(key);
        }
    }

    /// Une dalle de collision (129 points par côté) découpée dans les hauteurs d'un morceau fin, à
    /// partir du point `i`, `j`, en pas de 0,375 m comme le veut l'échelle du corps.
    #[func]
    fn slab(heights: PackedFloat32Array, i: i64, j: i64) -> PackedFloat32Array {
        let (i, j) = (i.max(0) as usize, j.max(0) as usize);
        let all = heights.as_slice();
        if i + SLAB > POINTS || j + SLAB > POINTS || all.len() != POINTS * POINTS {
            godot_error!("WorldGround : dalle hors du morceau ({i}, {j})");
            return PackedFloat32Array::new();
        }
        let mut out = PackedFloat32Array::new();
        out.resize(SLAB * SLAB);
        let lines = out.as_mut_slice().as_chunks_mut::<SLAB>().0;
        for (row, line) in lines.iter_mut().enumerate() {
            let from = (j + row) * POINTS + i;
            for (to, height) in line.iter_mut().zip(&all[from..from + SLAB]) {
                *to = height * PER_METRE;
            }
        }
        out
    }

    /// La carte du monde est calculée : `height_mm` et `home_mm` répondent. Les morceaux peuvent
    /// être demandés avant.
    #[func]
    fn is_ready(&self) -> bool {
        self.crew()
            .is_some_and(|crew| crew.shared.ground.get().is_some())
    }

    /// Où naître près d'un des dix lieux (`low_streets`…) : la terre ferme et presque plate la plus
    /// proche, en millimètres. Zéro si le lieu est inconnu ou la carte pas prête.
    #[func]
    fn home_mm(&self, site: GString) -> Vector2i {
        let ground = self.crew().and_then(|crew| crew.shared.ground.get());
        let site = site.to_string();
        let place = ground.and_then(|ground| {
            let places = ground.map().birthplaces();
            places.into_iter().find(|(key, _)| *key == site)
        });
        let (Some(ground), Some((_, near))) = (ground, place) else {
            godot_error!("WorldGround : lieu {site} inconnu, ou carte pas prête");
            return Vector2i::ZERO;
        };
        let at = ground.landing(near);
        Vector2i::new(at.x, at.y)
    }

    /// Le cap de départ vers le sujet du lieu ([`WorldMap::outlooks`]), en radians comme le jeu les
    /// compte : `atan2(est, sud)`. Vers l'est si le lieu est inconnu ou la carte pas prête.
    #[func]
    fn home_heading(&self, site: GString) -> f64 {
        let ground = self.crew().and_then(|crew| crew.shared.ground.get());
        let site = site.to_string();
        let rank = ground.and_then(|ground| {
            let places = ground.map().birthplaces();
            places.iter().position(|(key, _)| *key == site)
        });
        let (Some(ground), Some(rank)) = (ground, rank) else {
            godot_error!("WorldGround : lieu {site} inconnu, ou carte pas prête");
            return FRAC_PI_2;
        };
        course_from(ground.map().outlooks()[rank].heading)
    }

    /// Pour le pilote de preuve : où essayer la règle de pente à `metres` à la ronde des dix lieux
    /// de naissance (`slope_places.rs` écrit les critères). Bloque quelques secondes. Par nom
    /// (`wall`, `slide`, `bump`, `down`, `flat`, absent si rien ne convient) : `at` (m, dans le monde),
    /// `course` (radians, de l'est vers le sud), `slope` (degrés), `rise` (m) ; puis `steepest`
    /// (degrés) et `over` (part du sol à plus de 40°).
    #[func]
    fn slope_places(&self, metres: f64) -> VarDictionary {
        let mut out = VarDictionary::new();
        let Some(ground) = self.crew().and_then(|crew| crew.shared.ground.get()) else {
            return out;
        };
        let found = slope_places::search(ground, metres.clamp(100.0, 4_000.0));
        let named = [
            ("wall", &found.wall),
            ("slide", &found.slide),
            ("bump", &found.bump),
            ("down", &found.down),
            ("flat", &found.flat),
        ];
        for (name, place) in named {
            if let Some(place) = place {
                let [x, y] = place.at.map(|mm| (mm / 1_000.0) as f32);
                out.set(
                    name,
                    &vdict! {
                        "at" => Vector2::new(x, y),
                        "course" => place.course,
                        "slope" => place.slope,
                        "rise" => place.rise,
                    },
                );
            }
        }
        out.set("steepest", found.steepest);
        out.set("over", found.over);
        out
    }

    /// Pour les pilotes : `at` (m), `course` (radians, de l'est vers le sud) et `long` (m) de la plus
    /// longue ligne droite au sec depuis un lieu de naissance, `metres` au plus. Vide si aucune.
    #[func]
    fn dry_line(&self, metres: i64) -> VarDictionary {
        let ground = self.crew().and_then(|crew| crew.shared.ground.get());
        let line = ground
            .and_then(|ground| slope_places::dry_line(ground, metres.clamp(100, 8_000) as usize));
        line.map_or_else(VarDictionary::new, |line| {
            let [x, y] = line.at.map(|mm| (mm / 1_000.0) as f32);
            vdict! {
                "at" => Vector2::new(x, y),
                "course" => line.course,
                "long" => line.rise,
            }
        })
    }

    /// Hauteur du sol en millimètres, la même que celle des cartes. `x_mm` peut dépasser un tour.
    /// Zéro tant que la carte n'est pas prête.
    #[func]
    fn height_mm(&self, x_mm: i64, y_mm: i64) -> i64 {
        self.crew()
            .and_then(|crew| crew.shared.ground.get())
            .map_or(0, |ground| i64::from(ground.height_mm(x_mm, y_mm)))
    }

    /// Les lacs de la carte, dans l'ordre de leurs numéros ; vide tant qu'ils ne sont pas comptés.
    /// `level` (m), `corner` et `size` : première case de 48 m et étendue de la nappe, en cases ;
    /// la colonne peut sortir de la carte (lac à cheval sur la couture est-ouest). Calculés une
    /// fois : à garder.
    #[func]
    fn lakes(&self) -> Array<VarDictionary> {
        let lakes = self.crew().and_then(|crew| crew.shared.lakes.get());
        let cells = |(x, y): (i64, i64)| Vector2i::new(x as i32, y as i32);
        lakes
            .into_iter()
            .flat_map(|lakes| &lakes.all)
            .map(|lake| {
                vdict! {
                    "level" => f64::from(lake.level_mm) / 1_000.0,
                    "corner" => cells(lake.corner),
                    "size" => cells(lake.size),
                    "cells" => lake.cells.len() as i64,
                }
            })
            .collect()
    }

    /// Demande la nappe d'un lac, par son numéro. À ne demander qu'une fois, la plus proche d'abord :
    /// elles se bâtissent dans l'ordre reçu, avant celles que nul n'a demandées.
    #[func]
    fn request_lake(&self, number: i64) {
        if let (Some(crew), Ok(number)) = (self.crew(), usize::try_from(number)) {
            crew.shared.pond().ask(number);
            crew.shared.sluice.notify_all();
        }
    }

    /// Une nappe finie, la plus proche du joueur, ou rien. `number`, `pitch` (m), `wide` (points par rangée de `surface`),
    /// `surface` (hauteur de chaque point de la grille au-dessus du niveau du lac, -10 000 hors de la
    /// nappe), `vertices` (m, depuis le coin nord-ouest et le niveau du lac ; ceux des triangles
    /// seulement, sans rapport avec la grille) et `indices`. Tout est prêt : il ne reste qu'à copier.
    #[func]
    fn poll_lake(&mut self) -> VarDictionary {
        let Some((number, water)) = self.crew.as_mut().and_then(Crew::take_sheet) else {
            return VarDictionary::new();
        };
        vdict! {
            "number" => number as i64,
            "pitch" => PITCH_M,
            "wide" => water.wide as i64,
            "vertices" => &PackedVector3Array::from(water.vertices.as_slice()),
            "indices" => &PackedInt32Array::from(water.indices.as_slice()),
            "surface" => &PackedFloat32Array::from(water.surface.as_slice()),
        }
    }

    /// Ce qu'on entend de ce point, pour le son (`core_sim::planet::heard`) ; vide tant que la carte
    /// n'est pas prête. `x_mm` peut dépasser un tour. Clés : `biomes` (douze parts, somme 1), `sea`
    /// et `river` (m, `INF` si rien à portée), `sea_way` et `river_way` (sens, est et sud, nul si
    /// rien), `river_flow` (débit de la carte), `altitude` (m), `ridge` (exposition, 0 à 1). Appelé tant
    /// qu'on joue, il dit aussi où est le joueur : les nappes se rangent autour de lui.
    #[func]
    fn heard(&self, x_mm: i64, y_mm: i64) -> VarDictionary {
        let Some(crew) = self.crew() else {
            return VarDictionary::new();
        };
        crew.shared.pond().stand([x_mm, y_mm]);
        let Some(ground) = crew.shared.ground.get() else {
            return VarDictionary::new();
        };
        let heard = heard::around(ground.map(), world_point(x_mm, y_mm));
        let metres = |mm: Option<i32>| mm.map_or(f64::INFINITY, |mm| f64::from(mm) / 1_000.0);
        let way = |[east, south]: [i32; 2]| Vector2::new(east as f32, south as f32) / 1_000.0;
        let biomes: PackedFloat32Array = heard
            .biomes
            .iter()
            .map(|share| f32::from(*share) / 1_000.0)
            .collect();
        vdict! {
            "biomes" => &biomes,
            "sea" => metres(heard.sea_mm),
            "sea_way" => way(heard.sea_way),
            "river" => metres(heard.river_mm),
            "river_way" => way(heard.river_way),
            "river_flow" => f64::from(heard.river_flow),
            "altitude" => f64::from(heard.altitude_mm) / 1_000.0,
            "ridge" => f64::from(heard.ridge) / 1_000.0,
        }
    }

    /// Le temps qu'il fait en un lieu (mm ; `x` peut dépasser un tour), au jour `day` (à partir de 1) et à
    /// l'horloge `clock` (en pas de la règle, 30 par seconde, 18 000 par jour) ; vide tant que la carte
    /// n'est pas prête. Le monde seul, sans trêve de naissance : dans une partie, `WildSim.weather`.
    /// Clés : `cover`, `rain`, `snowfall`, `fog`, `storm`, `wet`, `puddle`, `ice` (0 à 1), `snow_depth` (m),
    /// `wind` (Vector2, m/s : vers l'est, vers le sud) et `temperature` (°C, heure et nuages compris). Une
    /// lecture : environ 0,04 ms en release, 0,4 ms en debug. Règle : `core_sim::planet::sky`.
    #[func]
    fn weather(&self, at: Vector2i, day: i64, clock: i64) -> VarDictionary {
        let at = world_point(at.x.into(), at.y.into());
        let view = self.view(&[]);
        weather::told(view.map(|view| view.read(at, weather::moment_of(day, clock))))
    }

    /// Secondes de jeu avant la première goutte de la prochaine averse, mêmes arguments que `weather` ; -1 :
    /// pas avant deux jours, ou carte pas prête. La neige ne compte pas, ni l'averse en cours. Au plus 303
    /// lectures du ciel, sur le fil appelant : environ 1,9 ms en release, 26 ms en debug. Réservé aux essais
    /// et aux appels rares, jamais à chaque image. Une averse de moins de quatre secondes peut lui échapper.
    #[func]
    fn next_rain(&self, at: Vector2i, day: i64, clock: i64) -> i64 {
        let at = world_point(at.x.into(), at.y.into());
        let view = self.view(&[]);
        view.and_then(|view| view.next_rain(at, weather::moment_of(day, clock)))
            .unwrap_or(-1)
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::lakes::sheet;
    use crate::pond::tests::check;
    use std::time::Duration;

    /// Pas de ciel tant que la carte ou lui manque : `weather` rend alors un dictionnaire vide. Le fil de
    /// chargement les donne ensemble.
    #[test]
    fn no_weather_before_the_map_and_its_sky() {
        // Un monde que personne n'a calculé.
        assert!(Shared::new(910_012, true).view(&[]).is_none());
        let shared = Shared::new(1, true);
        let map = shared.ground.get_or_init(|| Ground::world(1)).map();
        assert!(shared.view(&[]).is_none());
        shared.world();
        let view = shared.view(&[]).unwrap();
        assert!(std::ptr::eq(view.map, map));
        assert!(std::ptr::eq(view.sky, &*Sky::shared(map)));
    }

    /// Par les fils, deux morceaux de chaque anneau avec leur semis, et toutes les nappes : au bit près
    /// ce que rend l'appel direct, dans l'ordre des numéros, sur trois mondes.
    #[test]
    #[ignore = "trois planètes, une minute en release"]
    fn the_threads_give_what_a_direct_call_gives() {
        for seed in [2, 11, 2_882] {
            let mut crew = Crew::new(seed, true);
            let place = Arc::clone(&crew.shared.ground);
            let ground = place.get_or_init(|| Ground::world(seed));
            let home = ground.landing(ground.map().birthplaces()[0].1);
            let woods = Arc::new(Woods::new(seed).around_birth(home));
            crew.shared.desk().woods = Some(Arc::clone(&woods));
            crew.shared.pond().stand([home.x, home.y].map(i64::from));
            let mut keys = Vec::new();
            for (ring, side) in [(Ring::Fine, 192_000), (Ring::Middle, 768_000)] {
                let (cx, cy) = (home.x.div_euclid(side), home.y.div_euclid(side));
                keys.extend([0, 1].map(|k| (ring, i64::from(cx) + k, i64::from(cy))));
            }
            for (rank, key) in keys.iter().enumerate() {
                crew.shared.desk().waiting.insert(*key, rank as i64);
            }
            crew.shared.bell.notify_all();
            let count = crew.shared.lakes(ground).all.len();
            for number in 0..count {
                crew.shared.pond().ask(number);
                crew.shared.sluice.notify_all();
            }
            let long = Duration::from_secs(120);
            let start = Instant::now();
            let mut waters = BTreeMap::new();
            while waters.len() < count || crew.shared.desk().done.len() < keys.len() {
                assert!(start.elapsed() < long);
                waters.extend(crew.take_sheet());
                std::thread::sleep(Duration::from_millis(1));
            }
            let done = std::mem::take(&mut crew.shared.desk().done);
            // Plus personne ne tient ces lacs : les suivants se refont, un par un.
            drop(crew);
            let lakes = Lakes::shared(ground.map());
            for number in 0..count {
                let direct = sheet(&lakes, ground, number).unwrap();
                check(&waters.remove(&number).unwrap(), &direct);
            }
            assert!(waters.is_empty());
            for Done { key, load, .. } in done {
                let stop = AtomicBool::new(false);
                let mut tile = ground.tile(key.0, key.1, key.2, &stop).unwrap();
                let near = pools::around(ground, key.0, key.1, key.2);
                pools::soak(&near, key.0, &mut tile);
                assert!(pools::flood(&lakes, ground, key, &mut tile, &stop));
                assert!(tile.heights == load.tile.heights);
                assert!(tile.map_a == load.tile.map_a && tile.map_b == load.tile.map_b);
                let plants: Option<Vec<f32>> = (key.0 == Ring::Middle).then(|| {
                    let own = near.iter().filter(|pool| pool.is_own());
                    let banks = banks::grow(ground, (key.1, key.2), own);
                    let plants = woods.sow(
                        ground.map(),
                        key.1,
                        key.2,
                        &tile.heights,
                        |x, y| ground.height_mm(x, y),
                        |x, y| fresh_level_mm(ground, &lakes, world_point(x, y)),
                    );
                    (plants.iter())
                        .flat_map(|p| [p.x, p.y, p.z, p.yaw, p.scale, f32::from(p.kind)])
                        .chain(banks.shrubs)
                        .collect()
                });
                assert_eq!(plants, load.plants);
            }
        }
    }

    /// Même convention que `atan2(course.x, course.y)` dans `open_world.gd`.
    #[test]
    fn a_map_heading_becomes_the_course_of_the_game() {
        for degrees in (0..360).step_by(15) {
            let (south, east) = f64::from(degrees).to_radians().sin_cos();
            let (x, y) = course_from(degrees).sin_cos();
            assert!((x - east).abs() < 1e-12 && (y - south).abs() < 1e-12);
        }
    }
}
