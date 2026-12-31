---
name: verify
description: Choisit et lance la preuve d'un lot de PROPAGULE selon l'échelle de preuve, et rend PASS, FAIL ou UNVERIFIED avec preuves. Utiliser avant de dire qu'une tâche est finie.
---

Règle : **la preuve la moins chère qui répond à la question** (`docs/technique/echelle-de-preuve.md`). Monte l'échelle seulement jusqu'au barreau du lot, et arrête-toi au premier échec. Avant de lancer : `bash scripts/machine.sh`.

| Lot | Preuve |
|---|---|
| Règle Rust | `cargo test -p <crate>` |
| Script hors du monde ouvert (menu, globe, cellule, éditeur) | `bash scripts/headless-check.sh [--start=…]` |
| Monde ouvert, shader, matériau, paysage | `bash scripts/world-check.sh` (décision 291 : la rive ne prouve plus rien) |
| Beau, seul | le banc du métier (scène isolée, `godot/props/_preview.gd`, banc des créatures, rendu sonore hors ligne) |
| Beau dans le jeu | `bash scripts/vue-monde.sh <lieu> <png>` (pleine qualité, place de capture prise toute seule) |
| Nuit, aube, portée, changement d'âge | aucun parcours automatique ne le prouve depuis la décision 291 : dis « non prouvé en jeu » |

Ce que tu ne lances pas pour un lot : `verify-commit.sh`, un parcours complet, une mesure d'images par seconde. La ronde de `dir-technique` vérifie HEAD avant chaque version jouable ; son verdict est dans `out/studio/rondes.log` et `out/verif/pass-<commit>.txt`.

Verdict :
- **PASS** : le barreau du lot a tourné et réussi. Dis lequel.
- **FAIL** : la commande, la ligne utile du journal, le fichier et la ligne.
- **UNVERIFIED** : le barreau n'a pas pu tourner, ou le lot touche ce que seule la ronde prouve. Dis lequel et pourquoi. Ce n'est pas un PASS.

Un code de sortie 0 de Godot ne prouve rien : journal sans `SCRIPT ERROR`, `SHADER ERROR` ni `ERROR:`. Sans affichage, aucune erreur de shader n'apparaît. Au plus 5 tentatives de correction, puis explique le blocage. N'attends jamais un verrou en boucle : au bout de cinq minutes, rends UNVERIFIED avec ce qui reste à prouver.
