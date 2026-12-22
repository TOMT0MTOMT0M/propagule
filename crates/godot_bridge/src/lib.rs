//! godot_bridge — pont gdext. Seule crate qui dépend de Godot.
//! Rôle : héberger la partie locale, lire ce que le client a reçu, envoyer des commandes.
//! Interface : `docs/specs/001-preuve-phase-cellule.md`, « Interface du pont ».

mod presenter;
mod solo;

use std::collections::BTreeMap;

use creature_core::cell::angle::UNIT;
use creature_core::cell::{self, CellRecipe};
use godot::prelude::*;

use presenter::CellPose;
use solo::Solo;

struct PropaguleExtension;

#[gdextension]
unsafe impl ExtensionLibrary for PropaguleExtension {}

/// Point d'entrée du pont, instanciable depuis GDScript. Positions en micromètres, angles en
/// radians de +X vers +Y (le sens des aiguilles d'une montre à l'écran de Godot).
#[derive(GodotClass)]
#[class(base = RefCounted, init)]
struct PropaguleBridge {
    base: Base<RefCounted>,
    solo: Option<Solo>,
    /// Recettes déjà converties ; Godot partage ensuite le même tampon.
    recipes: BTreeMap<u8, PackedByteArray>,
}

#[godot_api]
impl PropaguleBridge {
    /// Version du pont, pour la scène de fumée.
    #[func]
    fn bridge_version(&self) -> GString {
        GString::from(env!("CARGO_PKG_VERSION"))
    }

    /// Lance une partie locale. Au retour, `player()` décrit déjà une cellule vivante.
    #[func]
    fn start_solo(&mut self, seed: i64) {
        self.start(seed, false);
    }

    /// Comme `start_solo`, avec un client robot dans le même monde.
    #[func]
    fn start_solo_with_bot(&mut self, seed: i64) {
        self.start(seed, true);
    }

    /// Direction voulue, longueur de 0 à 1. Elle reste valable jusqu'à la suivante.
    #[func]
    fn send_move(&mut self, direction: Vector2) {
        if let Some(solo) = &mut self.solo {
            solo.set_wish(direction.x, direction.y);
        }
    }

    /// Avance de `delta` secondes, un tiers de seconde au plus par appel.
    #[func]
    fn tick(&mut self, delta: f64) {
        if let Some(solo) = &mut self.solo {
            solo.advance(delta);
        }
    }

    /// Vide tant qu'aucune partie n'est lancée. `id` vaut 0 entre la mort et la renaissance.
    #[func]
    fn player(&self) -> VarDictionary {
        let Some(solo) = &self.solo else {
            return VarDictionary::new();
        };
        let player = solo.presenter.player();
        vdict! {
            "id" => i64::from(player.cell.id),
            "pos" => vector(player.cell.pos),
            "heading" => player.cell.heading,
            "radius" => player.cell.radius,
            "tier" => i64::from(player.cell.tier),
            "energy" => player.energy,
        }
    }

    /// Toutes les cellules visibles, celle du joueur comprise.
    #[func]
    fn cells(&mut self) -> Array<VarDictionary> {
        let Some(solo) = &self.solo else {
            return Array::new();
        };
        let mut out = Array::new();
        for cell in solo.presenter.cells() {
            // La recette arrive avant toute vue ; si elle manque, il n'y a rien à dessiner.
            let Some(bytes) = solo.recipe(cell.species) else {
                continue;
            };
            let recipe = self
                .recipes
                .entry(cell.species)
                .or_insert_with(|| PackedByteArray::from(bytes));
            out.push(&cell_dictionary(&cell, recipe));
        }
        out
    }

    #[func]
    fn food(&self) -> PackedVector2Array {
        let solo = self.solo.iter();
        solo.flat_map(|s| s.presenter.food()).map(vector).collect()
    }

    /// Contour de la membrane, dans le cercle de rayon 1, à partir de l'avant. Vide si la
    /// recette est invalide.
    #[func]
    fn cell_outline(&self, recipe: PackedByteArray, points: i64) -> PackedVector2Array {
        let Some(recipe) = decode(&recipe) else {
            return PackedVector2Array::new();
        };
        let points = points.clamp(3, 4_096);
        (0..points)
            .map(|i| unit_vector(recipe.rim_point((i * 65_536 / points) as u16)))
            .collect()
    }

    /// Organites : `kind` 0 battant, 1 cornue, 2 grenier, 3 braise. Vide si la recette est
    /// invalide.
    #[func]
    fn cell_organelles(&self, recipe: PackedByteArray) -> Array<VarDictionary> {
        let mut out = Array::new();
        let Some(recipe) = decode(&recipe) else {
            return out;
        };
        for o in recipe.organelles() {
            out.push(&vdict! {
                "kind" => o.kind as i64,
                "pos" => unit_vector(recipe.position(o)),
                "size" => cell::size_units(o) as f32 / UNIT as f32,
                "angle" => f32::from(o.angle) / 256.0 * std::f32::consts::TAU,
            });
        }
        out
    }

    /// Empreinte de l'état du serveur local, pour les tests. 0 sans partie.
    #[func]
    fn debug_state_hash(&self) -> i64 {
        self.solo.as_ref().map_or(0, |s| s.state_hash() as i64)
    }

    fn start(&mut self, seed: i64, with_bot: bool) {
        self.recipes.clear();
        self.solo = Some(Solo::start(seed as u64, with_bot));
    }
}

fn decode(recipe: &PackedByteArray) -> Option<CellRecipe> {
    cell::decode(recipe.as_slice()).ok()
}

fn vector([x, y]: [f32; 2]) -> Vector2 {
    Vector2::new(x, y)
}

fn unit_vector((x, y): (i32, i32)) -> Vector2 {
    Vector2::new(x as f32, y as f32) / UNIT as f32
}

fn cell_dictionary(cell: &CellPose, recipe: &PackedByteArray) -> VarDictionary {
    vdict! {
        "id" => i64::from(cell.id),
        "species" => i64::from(cell.species),
        "pos" => vector(cell.pos),
        "heading" => cell.heading,
        "radius" => cell.radius,
        "recipe" => recipe,
    }
}
