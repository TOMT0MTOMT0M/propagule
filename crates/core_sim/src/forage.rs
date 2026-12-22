//! Où pousse la nourriture : des nappes larges, faites d'amas serrés, et quelques grains isolés.
//!
//! Une nappe s'épuise après un certain nombre d'amas, puis une autre se forme ailleurs : rester
//! sur place ne nourrit pas longtemps.

use crate::rules::{FOOD_CRUMB, FOOD_DROP, FOOD_FIBER, FOOD_PEARL};
use crate::{Rng, Vec2, UNITS_PER_UM};

/// Une nappe pour chaque carré de ce côté, en moyenne.
const PATCH_SPACING: i32 = 450 * UNITS_PER_UM;
const MAX_PATCHES: i64 = 256;
const PATCH_RADIUS_UM: (i32, i32) = (90, 200);
/// Amas qu'une nappe produit avant de se déplacer.
const PATCH_CLUMPS: (i32, i32) = (30, 60);
/// Grains par amas.
const CLUMP_GRAINS: (i32, i32) = (5, 10);
const CLUMP_RADIUS: i32 = 18 * UNITS_PER_UM;
/// Un amas sur `STRAY` se réduit à un grain isolé, hors des nappes : toujours une perle.
const STRAY: u32 = 4;
/// Sur dix grains d'un amas : des miettes, des fibres, et le reste en gouttes.
const CRUMBS: u32 = 6;
const FIBERS: u32 = 3;
/// Tirages au plus pour trouver un amas qui convient.
const TRIES: u32 = 16;

#[derive(Clone, Debug, PartialEq, Eq)]
struct Patch {
    center: Vec2,
    radius: i32,
    clumps_left: i32,
}

impl Patch {
    fn random(size: i32, rng: &mut Rng) -> Self {
        let (low, high) = PATCH_RADIUS_UM;
        Self {
            center: anywhere(size, rng),
            radius: rng.range(low, high) * UNITS_PER_UM,
            clumps_left: rng.range(PATCH_CLUMPS.0, PATCH_CLUMPS.1),
        }
    }
}

/// Nappes en cours, et amas en train de se remplir.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct Forage {
    patches: Vec<Patch>,
    clump: Vec2,
    grains_left: i32,
}

impl Forage {
    pub fn new(size: i32, rng: &mut Rng) -> Self {
        let across = i64::from(size / PATCH_SPACING);
        let count = (across * across).clamp(1, MAX_PATCHES);
        Self {
            patches: (0..count).map(|_| Patch::random(size, rng)).collect(),
            ..Self::default()
        }
    }

    /// Place et sorte du prochain grain. `fits` juge le centre d'un nouvel amas ; à défaut, le dernier
    /// tiré est gardé.
    pub fn next(&mut self, size: i32, rng: &mut Rng, fits: impl Fn(Vec2) -> bool) -> (Vec2, u8) {
        if self.grains_left > 0 {
            self.grains_left -= 1;
            return self.grain(size, rng);
        }
        let stray = rng.below(STRAY) == 0;
        let mut index = 0;
        for _ in 0..TRIES {
            self.clump = if stray {
                anywhere(size, rng)
            } else {
                index = rng.below(self.patches.len() as u32) as usize;
                let patch = &self.patches[index];
                scatter(patch.center, patch.radius, size, rng)
            };
            if fits(self.clump) {
                break;
            }
        }
        if stray {
            return (self.clump, FOOD_PEARL);
        }
        self.grains_left = rng.range(CLUMP_GRAINS.0, CLUMP_GRAINS.1) - 1;
        self.patches[index].clumps_left -= 1;
        if self.patches[index].clumps_left == 0 {
            self.patches[index] = Patch::random(size, rng);
        }
        self.grain(size, rng)
    }

    fn grain(&self, size: i32, rng: &mut Rng) -> (Vec2, u8) {
        let pos = scatter(self.clump, CLUMP_RADIUS, size, rng);
        (pos, grain_kind(rng))
    }

    /// Tout l'état, pour l'empreinte du monde.
    pub fn state(&self) -> impl Iterator<Item = i32> + '_ {
        let patches = self.patches.iter();
        [self.clump.x, self.clump.y, self.grains_left]
            .into_iter()
            .chain(patches.flat_map(|p| [p.center.x, p.center.y, p.radius, p.clumps_left]))
    }
}

/// Sorte d'un grain d'amas.
pub fn grain_kind(rng: &mut Rng) -> u8 {
    match rng.below(10) {
        n if n < CRUMBS => FOOD_CRUMB,
        n if n < CRUMBS + FIBERS => FOOD_FIBER,
        _ => FOOD_DROP,
    }
}

fn anywhere(size: i32, rng: &mut Rng) -> Vec2 {
    Vec2 {
        x: rng.range(0, size - 1),
        y: rng.range(0, size - 1),
    }
}

/// Un point à `radius` ou moins de `center`, plus souvent près du centre, dans le monde.
pub fn scatter(center: Vec2, radius: i32, size: i32, rng: &mut Rng) -> Vec2 {
    let arm = Vec2 {
        x: rng.range(0, radius),
        y: 0,
    };
    let offset = arm.rotated(rng.next_u64() as u16);
    Vec2 {
        x: (center.x + offset.x).clamp(0, size - 1),
        y: (center.y + offset.y).clamp(0, size - 1),
    }
}
