# Demandes d'accès au pont Rust

Seule `dir-technique` compile `godot_bridge` et copie la DLL. Une direction qui a changé du Rust dans son périmètre, ou qui a besoin d'une fonction du pont, ajoute une ligne ici et prévient `dir-technique` par message.

Une ligne = qui demande, ce qu'il faut (entrées, sorties), pourquoi, et l'état : `demandé`, `en cours`, `livré (commit)`, `refusé (raison)`.

## Reconstructions de la DLL

| Date | Raison | Profil | État |
|---|---|---|---|
| 22/12/2026 | Intégration après les quatre agents de l'ancienne organisation | release | attend le feu vert |
| 22/12/2026 | `dir-jeu` : rééquilibrage de la cellule (`core_sim`, `RULES_VERSION` 3, commit 54162d2), `cargo test --workspace` vert ; avec P11 et P12 si possible | release | compilée à 12 h 53 avec P8, P11, P12 ; copie annoncée pour 13 h 05 |

À noter : la DLL en place le 22/12 à 11:52 est une version debug, copiée par `scripts/smoke.sh`.

## Demandes

| # | Demandé par | Quoi | Pourquoi | Priorité | État |
|---|---|---|---|---|---|
| P1 | `dir-jeu` (éditeur) | Commande pour **appliquer la forme de la cellule depuis l'éditeur sans rouvrir l'eau** : une `Command` qui remplace la recette du joueur dans la simulation en cours, sans recréer le monde ni rejouer l'entrée dans l'eau. | Aujourd'hui, valider une forme dans l'éditeur relance la scène de l'eau. | haute | demandé ; signature à fixer avec `dir-jeu` (règle dans `core_sim`, accès dans le pont) |
| P2 | `dir-creatures` | `bones()` donne `skin_radius_head` et `skin_radius_tail` par os. | `godot/locomotion/flesh.gd` mesure la peau au chargement (93e centile) alors que Rust connaît les formes. | moyenne | demandé |
| P3 | `dir-creatures` | `CreatureBody.veils()` : par aile, liste ordonnée des rayons, longueurs au repos (en travers et le long) sur une grille choisie, pinces du flanc avec leur os. | `veil_sheet.gd` (`blocks`) retrouve les panneaux en relisant les UV : fragile. | moyenne | demandé |
| P4 | `dir-creatures` | Poids de peau « chair molle » par sommet (ventre, gorge, fanon, cuisse). | Aujourd'hui déduit de la valeur dos-ventre (`coat.y`). | basse | demandé |
| P5 | `dir-creatures` | Os de rayon subdivisés dans `skin.rs`, fondu de poids aux joints (rangs 3, 5 et 7 sur 9). | `veil_rig.gd` (`add_bones`) ajoute quatre os par rayon et réattribue la peau sommet par sommet au chargement. | basse (chantier) | demandé |
| P6 | `dir-creatures` | Solveur de voile en Rust, fonction pure (entrées par aile : cibles des rayons, pinces, bras, capsules, sol, vent, inertie, ouverture, humidité, pas de temps ; sorties : points et plis en `PackedVector4Array`, points des rayons). | `veil_cloth.gd` (`solve`) : environ 590 points en GDScript. | basse (chantier) | demandé |
| P7 | `dir-monde` → `dir-jeu` | `ShoreSim.tick` reçoit l'épaisseur de neige (`senses["snow"]`, en mètres) ; la règle (allure et souffle selon l'enfoncement) est à écrire dans `core_sim::shore` par `dir-jeu`, spec d'abord. Formule proposée dans `out/essaim/vague-10/besoins-pont.md`. | L'effet de la neige profonde n'est qu'à l'écran. | moyenne | demandé ; attend la spec de `dir-jeu` |
| P8 | `dir-technique` | Cache mémoire des peaux par recette dans `creature.rs` (`dress`), 10 entrées. | La chasseuse a toujours la même recette : peau recalculée à chaque retour sur la rive. | haute | fait (`cbc54de`), dans la DLL du 22/12 à 13 h |
| P9 | spec 011 (`dir-jeu`, `dir-creatures`) | `CreatureBody.compose(cellule, choix)` rendant recette, capacités, sens et prix ; commande `Compose(choix)` refusée par le serveur si le corps est trop cher ; `ShoreSim` configuré par les sens. | Éditeur de créature « la Trame » (`docs/specs/011-la-trame-editeur-de-creature.md:149-159`). | haute | demandé ; attend `price()` dans `core_sim` et la recette côté `creature_core` |
| P10 | spec 012 (`dir-jeu`) | Lire la Donne et le jour depuis Godot ; graine sur 64 bits de bout en bout (pas de passage par un `int` tronqué ni un flottant). | Tirage par partie (`docs/specs/012-la-donne-tirage-par-partie.md:98`). | haute | demandé ; attend le tirage dans `core_sim` |
| P11 | `dir-jeu` (cellule, retour de Tom) | Dans `cell_dictionary` (`crates/godot_bridge/src/lib.rs`), une clé **`"refusal"` (int)** par cellule, via `Solo::insight()` : `world.meal_refusal(me.id, cell.id).map_or(0, \|r\| r as i64)`. 0 mangeable ou disparue, 1 trop grosse, 2 trop petite (elle file hors de la bouche), 3 même lignée, 4 protégée à la naissance. | Tom ne comprenait pas pourquoi il ne pouvait plus manger certaines cellules ; l'écran dira la raison au contact. | haute | fait (`b96b770`), dans la DLL du 22/12 à 13 h |
| P12 | `dir-jeu` (cellule) | Dans l'état du joueur : **`"winded"` (0 à 1)** = `cell.winded / rules::WINDED`, et **`"chase"` (0 à 1)** = `cell.chase / rules::CHASE_LIMIT`. | Nouvel essoufflement de poursuite : sans cela le joueur ralentit sans comprendre. | haute | fait (`b96b770`), dans la DLL du 22/12 à 13 h |
| P13 | `dir-jeu` (spec 012, précise P10) | Classe **`DealSim`** (RefCounted) sur `core_sim::deal` (commit de la tranche 1) : `draw(seed: i64, site: GString, temper: i64, welcome: bool) -> bool` (faux si clé de site inconnue) ; `describe() -> VarDictionary` (Deal : version, seed, site, temper, welcome, year, hunters [kind, body_seed, watch, patience, ground, enters], pack) ; `set_places(places: VarDictionary)` (`start` Vector2i en dm, `pace` en dm/s, et par genre `plants0`, `plants1`, `plants2`, `mounds`, `foul`, `nests`, `springs`, `dens` un PackedInt32Array de triplets `x, z, atteignable`) ; `day(day: i64) -> VarDictionary` (DayDeal : day, event, tomorrow, weather {seed, warmth, weights[7]}, indices retenus par genre, safe_den, floors) ; `fingerprint() -> i64`, `day_fingerprint(day) -> i64`, `version() -> i64` statique. Graines : toujours l'`int` de Godot (`as u64` à l'entrée, `as i64` à la sortie), jamais de flottant. Côté Rust : `Deal::draw(u64, &str, Temper, bool) -> Option<Deal>`, `deal.day(u32, &Candidates) -> DayDeal`. | Chaque partie différente (demande de Tom). | haute | demandé le 22/12 ; Rust prêt et testé |

Source des demandes P2 à P7 : `out/essaim/vague-10/besoins-pont.md`. Rien n'y est bloquant : tout est calculé côté Godot en attendant.
