//! Le sol du monde continu, par morceaux (spec 020, « Contrat entre Rust et Godot »). Le calcul
//! est dans `core_sim::planet::height` ; ici, une file à rangs et ses fils. Le fil principal ne
//! fait que demander et recopier des tableaux finis.

use std::collections::{BTreeMap, BTreeSet, VecDeque};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Condvar, Mutex, MutexGuard, PoisonError};
use std::thread::JoinHandle;
use std::time::Instant;

use core_sim::planet::height::{DraftRelief, Ground, Ring, Tile};
use godot::prelude::*;

const THREADS: usize = 4;

/// Anneau, `cx`, `cy`. L'ordre départage deux rangs égaux.
type Key = (Ring, i64, i64);

struct Done {
    key: Key,
    tile: Tile,
    micros: i64,
}

#[derive(Default)]
struct Desk {
    waiting: BTreeMap<Key, i64>,
    running: BTreeSet<Key>,
    done: Vec<Done>,
    /// Morceaux déjà recopiés : rendre leur mémoire au système coûte, un fil s'en charge.
    scrap: Vec<Tile>,
}

struct Shared {
    ground: Ground<DraftRelief>,
    desk: Mutex<Desk>,
    bell: Condvar,
    stop: AtomicBool,
}

impl Shared {
    fn desk(&self) -> MutexGuard<'_, Desk> {
        self.desk.lock().unwrap_or_else(PoisonError::into_inner)
    }

    fn work(&self) {
        while let Some(key) = self.next() {
            let start = Instant::now();
            let tile = self.ground.tile(key.0, key.1, key.2, &self.stop);
            let micros = start.elapsed().as_micros() as i64;
            let mut desk = self.desk();
            desk.running.remove(&key);
            if let Some(tile) = tile {
                desk.done.push(Done { key, tile, micros });
            }
        }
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

/// Les fils d'un monde. À la libération, chacun s'arrête à la ligne de points en cours (quelques
/// millisecondes au plus) et est attendu : aucun ne survit à l'objet, ni à la bibliothèque.
struct Crew {
    shared: Arc<Shared>,
    hands: Vec<JoinHandle<()>>,
}

impl Crew {
    fn new(seed: u64) -> Self {
        let shared = Arc::new(Shared {
            ground: Ground::draft(seed),
            desk: Mutex::default(),
            bell: Condvar::new(),
            stop: AtomicBool::new(false),
        });
        // Deux cœurs restent au jeu.
        let cores = std::thread::available_parallelism().map_or(1, usize::from);
        let hands = (0..cores.saturating_sub(2).clamp(1, THREADS))
            .filter_map(|k| {
                let shared = Arc::clone(&shared);
                std::thread::Builder::new()
                    .name(format!("sol {k}"))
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

/// Tableaux de Godot resservis d'un morceau à l'autre : en créer un neuf coûte trois fois la copie.
/// Un tableau que Godot tient encore se dédouble tout seul (rien n'est écrasé), mais au prix fort ;
/// après quelques essais manqués on n'en garde plus, pour un temps.
#[derive(Default)]
struct Shelf {
    spare: VecDeque<PackedByteArray>,
    missed: u32,
}

impl Shelf {
    const KEPT: usize = 2;
    const TRIES: u32 = 4;
    const PAUSE: u32 = 40;

    fn fill(&mut self, bytes: &[u8]) -> PackedByteArray {
        let ready = self.spare.len() >= Self::KEPT;
        let spare = if ready { self.spare.pop_front() } else { None };
        let array = match spare.filter(|a| a.len() == bytes.len()) {
            Some(mut array) => {
                let before = array.as_slice().as_ptr();
                let room = array.as_mut_slice();
                if room.as_ptr() == before {
                    self.missed = 0;
                } else {
                    self.missed += 1;
                }
                room.copy_from_slice(bytes);
                array
            }
            None => PackedByteArray::from(bytes),
        };
        if self.missed < Self::TRIES {
            self.spare.push_back(array.clone());
        } else {
            self.spare.clear();
            self.missed = (self.missed + 1) % Self::PAUSE;
        }
        array
    }
}

/// Le sol nu du monde, demandé par morceaux.
#[derive(GodotClass)]
#[class(base = RefCounted, init)]
struct WorldGround {
    base: Base<RefCounted>,
    crew: Option<Crew>,
    maps: [Shelf; 2],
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
    fn crew(&self) -> Option<&Crew> {
        if self.crew.is_none() {
            godot_error!("WorldGround : appeler configure(seed) d'abord");
        }
        self.crew.as_ref()
    }
}

#[godot_api]
impl WorldGround {
    /// Choisit le monde et lance les fils. Rappelé, il abandonne l'ancien monde et ses demandes.
    #[func]
    fn configure(&mut self, seed: i64) {
        self.crew = None;
        self.crew = Some(Crew::new(seed as u64));
    }

    /// Demande un morceau ; `ring` : 0 fin, 1 moyen. Le plus petit `rank` passe d'abord. Redemander
    /// un morceau en attente change son rang ; en cours ou prêt, la demande est sans effet.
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
        crew.shared.bell.notify_one();
    }

    /// Annule une demande qui n'est pas commencée. Un morceau en cours ou prêt sera rendu.
    #[func]
    fn forget(&self, ring: i64, cx: i64, cy: i64) {
        if let (Some(key), Some(crew)) = (key(ring, cx, cy), self.crew()) {
            crew.shared.desk().waiting.remove(&key);
        }
    }

    /// Les morceaux finis, `most` au plus, dans l'ordre où ils ont fini : `ring`, `cx`, `cy`,
    /// `map_a` (RGBAF), `map_b` (RGBAH), `heights`, `low`, `high` (mètres), `micros` (calcul).
    /// Compter 1 ms par morceau si `map_a` et `map_b` sont relâchés dès la pose, 2 ms sinon.
    #[func]
    fn poll(&mut self, most: i64) -> Array<VarDictionary> {
        let Some(shared) = self.crew().map(|crew| Arc::clone(&crew.shared)) else {
            return Array::new();
        };
        // La copie se fait hors du verrou : les fils ne l'attendent pas.
        let done: Vec<Done> = {
            let mut desk = shared.desk();
            let count = desk.done.len().min(most.max(0) as usize);
            desk.done.drain(..count).collect()
        };
        let mut scrap = Vec::with_capacity(done.len());
        let tiles = done
            .into_iter()
            .map(|Done { key, tile, micros }| {
                let mut out = VarDictionary::new();
                out.set("ring", key.0 as i64);
                out.set("cx", key.1);
                out.set("cy", key.2);
                out.set("map_a", &self.maps[0].fill(&tile.map_a));
                out.set("map_b", &self.maps[1].fill(&tile.map_b));
                out.set(
                    "heights",
                    &PackedFloat32Array::from(tile.heights.as_slice()),
                );
                out.set("low", tile.low);
                out.set("high", tile.high);
                out.set("micros", micros);
                scrap.push(tile);
                out
            })
            .collect();
        if !scrap.is_empty() {
            shared.desk().scrap.append(&mut scrap);
            shared.bell.notify_one();
        }
        tiles
    }

    /// Hauteur du sol en millimètres, la même que celle des cartes. `x_mm` peut dépasser un tour.
    #[func]
    fn height_mm(&self, x_mm: i64, y_mm: i64) -> i64 {
        self.crew().map_or(0, |crew| {
            i64::from(crew.shared.ground.height_mm(x_mm, y_mm))
        })
    }
}
