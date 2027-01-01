---
name: pont-gdext
description: Expose un type ou une fonction Rust à Godot par la crate godot_bridge (gdext). Utiliser dès qu'il faut faire passer une donnée de la simulation vers l'affichage, ou une commande de Godot vers le serveur.
---

## Règles

- `crates/godot_bridge` est la seule crate liée à Godot. Les autres restent en Rust pur et testables sans moteur.
- Le pont est étroit : il lit des `Snapshot`, envoie des `Command`, remet des maillages. Aucune règle de jeu.
- Le solo passe par le serveur local et le canal mémoire, jamais par un accès direct à l'état.
- Les conversions en flottants se font ici, à la sortie. La simulation reste en entiers.
- Versions figées (ADR 0001) : Godot 4.8, `godot = "=0.5.6"` avec `api-4-7`.

## Marche à suivre

1. Écris la logique dans la crate Rust pure concernée, avec ses tests.
2. Dans `godot_bridge`, ajoute une méthode `#[func]` sur `PropaguleBridge` (ou une nouvelle classe `#[derive(GodotClass)]`). Types d'échange : `Dictionary`, `Array`, `PackedVector2Array`, `PackedByteArray`, `Vector2`, `GString`.
3. Note la signature dans la spec de la tâche, côté GDScript.
4. L'auteur écrit sans rien lancer. La session compile le pont dans la copie du jet : `bash scripts/rust.sh build --release --locked -p godot_bridge`, copie `target/release/godot_bridge.dll` dans `godot/addons/propagule/bin/` de la copie, puis fait les trois contrôles (`/verify`).
5. Le pont du jeu, dans l'arbre principal, n'est construit et posé que par la session d'essai, à la pose de la version jouable.

## Pièges constatés

- Godot sort en code 0 même si la classe manque ou si un script est cassé : seul le log compte.
- Le tout premier import du projet a planté une fois (erreur de segmentation à la sortie), sans se reproduire. Si `--import` échoue, relance une fois avant de chercher plus loin, et signale-le.
- Tant que Godot tourne, la DLL est verrouillée sous Windows : ferme toutes les fenêtres du jeu avant de recompiler.
- Les triangles sortis de `creature_mesh` sont en sens antihoraire : inverse l'ordre pour Godot.
- Un appel du pont à chaque image coûte : regroupe les données en tableaux plutôt qu'un appel par entité.
