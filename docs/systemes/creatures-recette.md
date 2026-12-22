# La recette du corps (format 3)

État au 22/12/2026 : code et tests écrits (`099b909`, `dbb2725`), pont fait. Aucun écran du jeu ne s'en sert encore. Entrée : [creatures.md](creatures.md).

## Ce que c'est

Une recette est un arbre de segments (tronc, cou, queue, membres), avec la chair de chacun (os, muscles, voiles, griffes, cuirasse, organes). Le format 3 ajoute :

- des **pièces de surface** posées sur la peau : bouche et yeux ;
- un **régime** : brouteur ou mêle-tout.

Tout est en entiers. On transporte la recette, jamais le maillage.

## Où est le code

| Fichier | Contenu |
|---|---|
| `crates/creature_core/src/recipe.rs` | `Recipe`, `Recipe::new`, `Recipe::with_parts`, `parts()`, `diet()`, `RecipeError`, bornes |
| `crates/creature_core/src/codec.rs` | `encode`, `decode`, `FORMAT_VERSION`, `MAX_ENCODED_BYTES`, `DecodeError` |
| `crates/creature_core/src/part.rs` | `Part`, `PartKind`, `Place`, `Diet`, `Spot::of`, `implied`, `worn` |
| `crates/creature_core/src/trame.rs` | `trame_lines`, `seat`, `LineKind::carries` |
| `crates/creature_mesh/src/trame.rs` | `TrameChoices` (`encode`, `decode`), `compose` |
| `crates/godot_bridge/src/trame.rs` | classe `TrameSim` |

## Format binaire

En-tête `PPGL`, version, nombre de segments. Puis 37 octets par segment. Puis régime (1 octet), nombre de pièces (1 octet), 7 octets par pièce.

- Les formats 1 et 2 se lisent toujours. On n'écrit que le 3.
- Il n'existe qu'une écriture valide par recette : toute autre est refusée.
- `decode` accepte une entrée non fiable et ne panique pas.

## Pièces et places

Une place est `{segment, attach, angle}` : segment d'axe ; 0 à 255 le long du segment (255 = pointe du museau) ; angle en 256 pas (0 dessus, 64 flanc gauche, 128 dessous).

- Genres : `Mouth`, `Eye`. `Nostril` et `Ear` sont réservés : lus et écrits, sans effet.
- La bouche est unique, sur la ligne médiane. Une paire d'yeux s'écrit par son œil gauche.
- Une recette sans bouche ou sans yeux reçoit ceux de `implied` : la place d'avant le format 3.

## `compose` et les choix

`compose(cellule, choix)` : la charpente héritée de la cellule (`families::heir`), plus les choix du joueur. Fonction pure.

| Champ de `TrameChoices` | Valeurs |
|---|---|
| `diet` | aucun, brouteur, mêle-tout |
| `mouth`, `eyes` | place, ou « d'office » |
| `mouth_size` | 60 à 160 % de l'hérité |
| `eyes_size` | 60 à 200 % |
| `eye_pairs` | 1 ou 2 |

Les choix tiennent en 32 octets (21 réservés pour la suite). Une place hors des lignes de trame est refusée (`RecipeError::OffTrame`). Une taille hors bornes est ramenée. La seconde paire fait 60 % de la première et se place à l'opposé. Des choix par défaut rendent le corps hérité, octet pour octet.

## Lignes de trame

Quatre courbes où glisser une pièce : dorsale, haut du crâne, flanc (yeux), ventrale (bouche, du cou au museau). Elles suivent les capsules de la pose de repos, pas la peau. Le pont les rend en mètres (`TrameSim.lines`).

## Essayer

- Tests : `cargo test -p creature_core`, `cargo test -p creature_mesh`.
- Depuis Godot (avec une DLL à jour) : `TrameSim.compose(cell, choix)`, `.lines(recette)`, `.choices(octets)`, `.choice_bytes(dict)`. Signatures : commentaires de `crates/godot_bridge/src/trame.rs`.
- Les règles d'étoffe et de prix (`budget`, `price`, `upkeep`...) sont dans `core_sim` : voir [la-trame.md](la-trame.md).

## Réglages

| Constante | Fichier |
|---|---|
| `MOUTH_SIZE_PC`, `EYES_SIZE_PC`, `MAX_EYE_PAIRS`, `SECOND_PAIR_PC`, `SECOND_PAIR_ATTACH` | `creature_mesh/src/trame.rs` |
| `MAX_PARTS`, `PART_SIZE_RANGE` | `creature_core/src/part.rs` |
| `IMPLIED_*`, `CROWN_ANGLE`, `JAW_PM`, `GRAZER_GUT_PM` | `creature_core/src/tuning.rs` |

Changer `IMPLIED_*` déplace les yeux des corps existants.

## Limites et reste à faire

- Charpente héritée seulement : pas de choix de plan ni de proportions (tranche 2 de la spec 011).
- La forme de la bouche ne change pas avec le régime.
- Le shader de peau dessine encore la fente jusqu'au museau : une bouche basse n'est pas rendue (noté au tableau, non revérifié dans le shader).
- L'écran de l'éditeur est porté par la direction Jeu.
- La [spec 005](../specs/005-corps-et-capacites.md) parle encore du format 2.
