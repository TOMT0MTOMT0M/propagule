//! Un seul calcul par planète : le sol (`WorldGround`) et la carte (`PlanetMap`) d'une même graine
//! lisent le même monde. Le premier fil prêt le calcule, tous les autres l'attendent.
//!
//! La dernière planète demandée reste en mémoire même si plus aucun objet ne la tient : entre le globe
//! et le monde ouvert se joue la cellule, où personne n'en a besoin, et la refaire coûte des secondes.
//! Une autre graine la remplace ; l'ancienne est rendue dès que son dernier objet la lâche.

use std::sync::{Arc, Mutex, OnceLock, PoisonError, Weak};

use core_sim::planet::height::Ground;
use core_sim::planet::WorldMap;

/// La place d'un monde : vide tant qu'il se calcule.
pub(crate) type Slot = OnceLock<Ground<WorldMap>>;

struct Worlds {
    open: Vec<(u64, Weak<Slot>)>,
    /// La dernière demandée. Des nombres seulement, aucun fil : rien à attendre à la fermeture.
    last: Option<Arc<Slot>>,
}

static WORLDS: Mutex<Worlds> = Mutex::new(Worlds::new());

/// La place du monde de `seed`, commune à tous ceux qui la tiennent. Ne calcule rien.
pub(crate) fn slot(seed: u64) -> Arc<Slot> {
    let mut worlds = WORLDS.lock().unwrap_or_else(PoisonError::into_inner);
    let (slot, before) = worlds.slot(seed);
    drop(worlds);
    // Hors du verrou : c'est peut-être une planète entière à rendre.
    drop(before);
    slot
}

impl Worlds {
    const fn new() -> Self {
        Self {
            open: Vec::new(),
            last: None,
        }
    }

    /// La place demandée, et celle qui était gardée jusqu'ici.
    fn slot(&mut self, seed: u64) -> (Arc<Slot>, Option<Arc<Slot>>) {
        self.open.retain(|(_, slot)| slot.strong_count() > 0);
        let known = self.open.iter().find(|(kept, _)| *kept == seed);
        let slot = known.and_then(|(_, slot)| slot.upgrade());
        let slot = slot.unwrap_or_else(|| {
            let slot = Arc::new(Slot::new());
            self.open.push((seed, Arc::downgrade(&slot)));
            slot
        });
        let before = self.last.replace(Arc::clone(&slot));
        (slot, before)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn one_seed_has_one_slot() {
        let mut worlds = Worlds::new();
        let first = worlds.slot(1).0;
        let second = worlds.slot(2).0;
        assert!(!Arc::ptr_eq(&first, &second));
        assert!(Arc::ptr_eq(&first, &worlds.slot(1).0));
    }

    #[test]
    fn the_last_world_stays_and_the_one_before_is_freed() {
        let mut worlds = Worlds::new();
        let first = Arc::downgrade(&worlds.slot(1).0);
        assert!(first.upgrade().is_some());
        assert!(first.ptr_eq(&Arc::downgrade(&worlds.slot(1).0)));
        let second = Arc::downgrade(&worlds.slot(2).0);
        assert!(first.upgrade().is_none());
        assert!(second.upgrade().is_some());
    }
}
