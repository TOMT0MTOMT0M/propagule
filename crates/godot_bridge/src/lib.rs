//! godot_bridge — pont gdext. Seule crate qui dépend de Godot.
//! Rôle : lire l'état de la simulation, envoyer des commandes, remettre des maillages.

use godot::prelude::*;

struct PropaguleExtension;

#[gdextension]
unsafe impl ExtensionLibrary for PropaguleExtension {}

/// Point d'entrée du pont, instanciable depuis GDScript.
#[derive(GodotClass)]
#[class(base = RefCounted, init)]
struct PropaguleBridge {
    base: Base<RefCounted>,
}

#[godot_api]
impl PropaguleBridge {
    /// Version du pont, pour la scène de fumée.
    #[func]
    fn bridge_version(&self) -> GString {
        GString::from(env!("CARGO_PKG_VERSION"))
    }
}
