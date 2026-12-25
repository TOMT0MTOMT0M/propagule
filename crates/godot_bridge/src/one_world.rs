//! Un seul calcul par planète : le sol (`WorldGround`) et la carte (`PlanetMap`) d'une même graine
//! lisent le même monde. Le premier fil prêt le calcule, tous les autres l'attendent. Il est rendu à
//! la mémoire quand plus aucun objet ne le tient.

use std::sync::{Arc, Mutex, OnceLock, PoisonError, Weak};

use core_sim::planet::height::Ground;
use core_sim::planet::WorldMap;

/// La place d'un monde : vide tant qu'il se calcule.
pub(crate) type Slot = OnceLock<Ground<WorldMap>>;

static OPEN: Mutex<Vec<(u64, Weak<Slot>)>> = Mutex::new(Vec::new());

/// La place du monde de `seed`, commune à tous ceux qui la tiennent. Ne calcule rien.
pub(crate) fn slot(seed: u64) -> Arc<Slot> {
    let mut open = OPEN.lock().unwrap_or_else(PoisonError::into_inner);
    open.retain(|(_, slot)| slot.strong_count() > 0);
    let known = open.iter().find(|(kept, _)| *kept == seed);
    if let Some(slot) = known.and_then(|(_, slot)| slot.upgrade()) {
        return slot;
    }
    let slot = Arc::new(Slot::new());
    open.push((seed, Arc::downgrade(&slot)));
    slot
}

#[cfg(test)]
mod tests {
    use super::*;

    // Des graines que nul autre essai ne prend : la liste est commune.
    #[test]
    fn one_seed_has_one_slot() {
        let first = slot(910_001);
        assert!(Arc::ptr_eq(&first, &slot(910_001)));
        assert!(!Arc::ptr_eq(&first, &slot(910_002)));
    }

    #[test]
    fn a_world_nobody_holds_is_freed() {
        let first = slot(910_003);
        let seen = Arc::downgrade(&first);
        drop(first);
        assert!(seen.upgrade().is_none());
        assert!(slot(910_003).get().is_none());
    }
}
