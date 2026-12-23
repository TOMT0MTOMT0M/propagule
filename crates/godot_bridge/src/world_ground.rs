//! Le sol du monde continu, par morceaux (spec 020, « Contrat entre Rust et Godot »). Le calcul
//! est dans `core_sim::planet::height` ; ici, une file à rangs et ses fils. Le fil principal ne
//! fait que demander et recopier des tableaux finis.

use std::collections::{BTreeMap, BTreeSet, VecDeque};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Condvar, Mutex, MutexGuard, OnceLock, PoisonError};
use std::thread::JoinHandle;
use std::time::Instant;

use core_sim::planet::height::{Ground, Ring, Tile, POINTS};
use core_sim::planet::{birthplaces, WorldMap};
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
    seed: u64,
    /// Calculé par le premier fil prêt (1,6 s) ; les autres l'attendent, le fil principal jamais.
    ground: OnceLock<Ground<WorldMap>>,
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
        while let Some(key) = self.next() {
            let start = Instant::now();
            let tile = ground.tile(key.0, key.1, key.2, &self.stop);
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
/// millisecondes, ou la fin de la carte si elle se calcule encore) et est attendu : aucun ne survit à l'objet, ni à la bibliothèque.
struct Crew {
    shared: Arc<Shared>,
    hands: Vec<JoinHandle<()>>,
}

impl Crew {
    fn new(seed: u64) -> Self {
        let shared = Arc::new(Shared {
            seed,
            ground: OnceLock::new(),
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
    /// Morceaux annoncés par `poll`, et ce que Godot en a déjà pris : hauteurs, carte A, carte B.
    held: BTreeMap<Key, (Tile, [bool; 3])>,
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

    /// Une part d'un morceau tenu, par `read`. Les trois prises, le morceau part au rebut.
    fn part<T>(
        &mut self,
        at: (i64, i64, i64),
        part: usize,
        read: impl FnOnce(&mut [Shelf; 2], &Tile) -> T,
    ) -> Option<T> {
        let key = key(at.0, at.1, at.2)?;
        let Some((tile, taken)) = self.held.get_mut(&key) else {
            godot_error!(
                "WorldGround : morceau {at:?} pas tenu (poll d'abord, une prise par part)"
            );
            return None;
        };
        let out = read(&mut self.maps, tile);
        taken[part] = true;
        if *taken == [true; 3] {
            self.scrap(key);
        }
        Some(out)
    }

    /// Rend la mémoire d'un morceau tenu, sur un fil.
    fn scrap(&mut self, key: Key) {
        let (Some((tile, _)), Some(crew)) = (self.held.remove(&key), &self.crew) else {
            return;
        };
        crew.shared.desk().scrap.push(tile);
        crew.shared.bell.notify_one();
    }
}

/// Points par côté d'une dalle de collision, et inverse du pas fin (m).
const SLAB: usize = 129;
const PER_METRE: f32 = 1.0 / 0.375;

#[godot_api]
impl WorldGround {
    /// Choisit le monde et lance les fils. Rappelé, il abandonne l'ancien monde et ses demandes.
    #[func]
    fn configure(&mut self, seed: i64) {
        self.crew = None;
        self.held.clear();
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

    /// Les morceaux finis, `most` au plus, dans l'ordre où ils ont fini : `ring`, `cx`, `cy`, `low`,
    /// `high` (mètres), `micros` (calcul). Rien n'est recopié ici : le morceau reste tenu jusqu'à
    /// ce que `heights` et les deux `map` soient pris, ou jusqu'à `release`.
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
            .map(|Done { key, tile, micros }| {
                let mut out = VarDictionary::new();
                out.set("ring", key.0 as i64);
                out.set("cx", key.1);
                out.set("cy", key.2);
                out.set("low", tile.low);
                out.set("high", tile.high);
                out.set("micros", micros);
                self.held.insert(key, (tile, [false; 3]));
                out
            })
            .collect()
    }

    /// Hauteurs d'un morceau tenu, en mètres, 513 par rangée.
    #[func]
    fn heights(&mut self, ring: i64, cx: i64, cy: i64) -> PackedFloat32Array {
        self.part((ring, cx, cy), 0, |_, tile| {
            PackedFloat32Array::from(tile.heights.as_slice())
        })
        .unwrap_or_default()
    }

    /// Carte d'un morceau tenu : 0 pour A (RGBAF), 1 pour B (RGBAH). Moins cher si Godot relâche
    /// ces octets dès la pose.
    #[func]
    fn map(&mut self, ring: i64, cx: i64, cy: i64, which: i64) -> PackedByteArray {
        let which = usize::from(which != 0);
        self.part((ring, cx, cy), 1 + which, |shelves, tile| {
            shelves[which].fill(if which == 0 { &tile.map_a } else { &tile.map_b })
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
        let place = birthplaces().into_iter().find(|(key, _)| *key == site);
        let (Some(ground), Some((_, near))) = (ground, place) else {
            godot_error!("WorldGround : lieu {site} inconnu, ou carte pas prête");
            return Vector2i::ZERO;
        };
        let at = ground.landing(near);
        Vector2i::new(at.x, at.y)
    }

    /// Hauteur du sol en millimètres, la même que celle des cartes. `x_mm` peut dépasser un tour.
    /// Zéro tant que la carte n'est pas prête.
    #[func]
    fn height_mm(&self, x_mm: i64, y_mm: i64) -> i64 {
        self.crew()
            .and_then(|crew| crew.shared.ground.get())
            .map_or(0, |ground| i64::from(ground.height_mm(x_mm, y_mm)))
    }
}
