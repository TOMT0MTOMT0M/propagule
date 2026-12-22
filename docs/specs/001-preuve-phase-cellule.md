# 001 — Preuve de la phase cellule

**Jalon :** 0 (preuve technique et de sensation, pas le jalon 1 complet).
**Statut :** fait, 22/12/2026 (scène `godot/scenes/cell_proof.tscn`, script `godot/scripts/cell_proof.gd`). Décision de Tom : on commence par la phase cellule.

## But

Montrer dans Godot une cellule originale, générée depuis une recette, qui nage, mange et grandit dans un milieu vivant, en passant par le serveur autoritaire. Vérifier tôt les deux ressorts de l'ouverture (`docs/gdd/ouverture-effet-wow.md`) : la forme a des conséquences, et grandir change le monde.

## Comportement attendu

1. **Recette de cellule** (`crates/creature_core`, module `cell`) : contour de membrane (rayons quantifiés autour d'un centre) et organites posés dessus ou dedans, en binaire versionné, canonique et validé. Organites à noms et formes originaux, inventés pour PROPAGULE. Au moins trois rôles : propulsion, digestion, réserve.
2. **La forme a des conséquences** (`crates/core_sim`, en entiers, côté serveur) : chaque organite de propulsion pousse depuis sa position ; la somme donne une poussée et un couple. Un propulseur décentré fait tourner la cellule. La traînée dépend de la taille et de la forme. La masse et le coût d'entretien dépendent de la surface et des organites.
3. **Manger et grandir** : toucher une particule de nourriture, ou une cellule assez petite, rend de l'énergie. La taille monte par paliers. Une cellule nettement plus grande peut manger le joueur ; il renaît alors plus petit, sans autre punition.
4. **Un milieu vivant** : au moins deux autres espèces, une plus petite et une plus grande que le joueur au départ, qui mangent et se déplacent sans attendre le joueur.
5. **Architecture** : le client Godot envoie des `Command` par le canal mémoire et affiche les `Snapshot`. Aucune règle de jeu en GDScript. Un client robot peut jouer dans le même monde.
6. **Changement d'échelle** : à chaque palier, la vue recule en douceur ; ce qui était grand paraît plus petit. On devine en profondeur, floues, des formes bien plus grandes.
7. **Image** : un microscope de documentaire, pas un dessin animé. Membranes translucides, organites visibles à l'intérieur, particules en suspension, profondeur de champ, lumière diffusée.

## Interface du pont (`PropaguleBridge`, vue de GDScript)

Positions en micromètres, angles en radians.

- `start_solo(seed: int) -> void`
- `send_move(direction: Vector2) -> void` : direction voulue, longueur de 0 à 1.
- `tick(delta: float) -> void` : fait avancer serveur et client à pas fixe.
- `player() -> Dictionary` : `id`, `pos: Vector2`, `heading: float`, `radius: float`, `tier: int`, `energy: float` (0 à 1).
- `cells() -> Array[Dictionary]` : pour chaque cellule visible, `id`, `species: int`, `pos`, `heading`, `radius`, `recipe: PackedByteArray`.
- `food() -> PackedVector2Array`
- `cell_outline(recipe: PackedByteArray, points: int) -> PackedVector2Array` : contour de la membrane, rayon unité.
- `cell_organelles(recipe: PackedByteArray) -> Array[Dictionary]` : `kind: int`, `pos: Vector2` (rayon unité), `size: float`, `angle: float`.

Le côté Godot se développe contre un faux monde en GDScript qui offre la même interface (`godot/scripts/mock_world.gd`), puis bascule sur le pont.

## Critères d'acceptation

1. Un test Rust prouve qu'une cellule à propulseur décentré tourne, et qu'une cellule symétrique va droit, à commande égale.
2. Un test Rust prouve que deux recettes de formes différentes donnent des vitesses de croisière différentes, et que l'empreinte d'état reste déterministe.
3. `bash scripts/verify.sh` rend `VERIFY: PASS`, tests réseau compris.
4. Sur la capture de référence, on distingue sans légende : la cellule du joueur, au moins une cellule plus petite et une plus grande, de la nourriture, et des organites à l'intérieur des membranes.
5. Sur la capture, les membranes sont translucides et lisses (aucune facette visible), le fond n'est pas uni, et des formes floues plus grandes sont visibles en profondeur.
6. Deux captures prises avant et après un palier montrent le recul de la vue : la cellule du joueur occupe une part comparable de l'écran, le reste du monde paraît plus petit.
7. La scène tient 60 images/s sur la machine de Tom, mesure à l'appui dans `docs/perf/`.

## Hors périmètre

Éditeur de cellule, division, composés et métabolisme détaillé, évolution des autres espèces, sons, multijoueur humain, sauvegarde.

## Preuves de fin

`VERIFY: PASS`, captures sous `out/boucle/preuve-cellule/iter-N/`, verdict du `juge`, relecture du `reviewer`.

## Questions ouvertes pour Tom

- La cellule se pilote-t-elle par direction voulue (elle s'oriente seule) ou par poussée directe de chaque propulseur ?
- Renaître plus petit après avoir été mangé : assez, ou trop peu punitif ?
