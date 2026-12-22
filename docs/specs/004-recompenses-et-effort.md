# 004 — Récompenses, effort, division et ébauches

**Statut :** règles, protocole (version 3), pont et affichage faits, 22/12/2026 (`game/chips.gd` et `game/draft_cards.gd`, branchés dans `game/game_ui.gd`).
**Source :** `docs/propositions/boucle-de-jeu.md` (lignes 1, 2, 4, 6 et 7), décisions 20 à 22.
Complète l'interface du pont de la spec 001, qui ne change pas.

## Règles

| Mécanique | Règle | Où régler |
|---|---|---|
| **Nourriture** | 0 miette (45 000), 1 fibre (65 000), 2 goutte (100 000), 3 perle (240 000, rare, isolée hors des amas) | `rules.rs`, `forage.rs` |
| **Série** | Une bouchée moins de 1,6 s après la précédente la prolonge ; sinon elle retombe à 0. Dès la 5e : digestion un quart plus rapide, sans cumul | `STREAK_WINDOW`, `appetite` |
| **Énergie** | Un quart seulement de la matière digérée par un joueur devient de l'énergie | `energy_from` |
| **Effort** | Poussée × 1,6 pendant 1 à 2,5 s selon la braise (1,5 s au départ), environ 18 % de la réserve, puis 3 s d'attente. Il faut nager et avoir 10 % d'énergie | `burst_*`, `BURST_*` |
| **Frôlement** | Passer à moins d'un tiers de son rayon d'un prédateur, puis s'en éloigner d'un rayon : un dixième de la réserve, une fois par minute et par prédateur | `graze_reward`, `GRAZE_MEMORY` |
| **Division** | Possible dès qu'un palier est gagné. Le palier devient celui de la lignée ; une sœur part avec la matière du palier en cours et un tiers de l'énergie | `world/lineage.rs` |
| **Surcroît** | Ne pas se diviser et manger jusqu'à la moitié du palier suivant : 3 ébauches au lieu de 2 | `SURPLUS_SHARE` |
| **Mort** | On renaît au palier de la lignée, avec sa forme, à la place de la sœur vivante la plus récente ; sans sœur, dans un endroit calme | `spawn_player_cell` |
| **Ébauche** | Un organite de plus (ou plus gros s'il n'y a plus de place). Tant qu'aucune n'est choisie, pas de nouvelle division | `draft.rs` |

Un joueur et ses sœurs ne se mangent pas. Une sœur vit seule, ne grandit pas et peut mourir.

## Méthodes ajoutées au pont

- `start_solo(seed)` lance maintenant **trois lignées rivales** tenues par des bots, qui jouent par les mêmes commandes que le joueur (effort, division et ébauches comprises). `start_solo_with_rivals(seed: int, rivals: int)` en fixe le nombre, de 0 à 11.
- `cells()` a un champ de plus, `owner: int` : 0 pour une cellule sans maître (sauvage ou sœur), sinon le numéro du joueur ou du bot.
- `send_burst(active: bool)` : `true` à l'appui, `false` au relâchement ; appelable à chaque image. Garder la touche enfoncée ne relance pas l'effort.
- `send_divide()` : à proposer quand `player().drafts_ready > 0`.
- `send_choose(index: int)` : garde l'ébauche de ce rang dans `drafts()`.
- `events() -> Array[Dictionary]` : événements depuis le dernier appel, dans l'ordre. À lire une fois par image, à un seul endroit (256 gardés au plus).
- `drafts() -> Array[Dictionary]` : ébauches en attente, `kind: int` (0 battant, 1 cornue, 2 grenier, 3 braise) et `recipe: PackedByteArray`, à dessiner avec `cell_outline` et `cell_organelles`. Vide sinon.
- `food_kinds() -> PackedByteArray` : sorte de chaque nourriture, dans l'ordre de `food()`. Lire les deux dans la même image, sans `tick` entre les deux.
- `force_tier(tier: int)` : captures seulement, partie locale. Prend effet au `tick` suivant ; le palier de la lignée ne bouge pas, donc une division devient possible.

## Champs ajoutés à `player()`

| Champ | Type | Sens |
|---|---|---|
| `progress` | float, 0 à 1 | Vers le palier suivant ; retombe au passage du palier et à la division |
| `gut` | float, 0 à 1 | Panse. Pleine, elle perd ce qui dépasse |
| `protected`, `protected_left` | bool, secondes | Répit de naissance (8 s) |
| `streak`, `appetite` | int, bool | Série en cours ; bonus actif |
| `bursting`, `burst_left`, `burst_wait` | bool, secondes, secondes | Effort en cours, temps restant, attente avant le prochain |
| `lineage_tier` | int | Palier mis à l'abri. `tier - lineage_tier` = ce que la mort coûterait |
| `drafts_ready` | int | Ébauches que donnerait une division maintenant : 0 (impossible), 2 ou 3 |
| `drafts_open` | int | Ébauches qui attendent un choix |

`energy` existait déjà (0 à 1). `progress`, `gut` et `energy` arrivent 15 fois par seconde : lisser à l'affichage.

## Événements

Chaque dictionnaire a un champ `type`, égal à une constante de la classe (`PropaguleBridge.EVENT_ATE`…). `pos` est en micromètres.

| `type` | Constante | Champs | Quand |
|---|---|---|---|
| 0 | `EVENT_BORN` | `id`, `sister: bool`, `pos` | Naissance ou renaissance ; `sister` : on reprend une sœur |
| 1 | `EVENT_ATE` | `id`, `kind` (0 à 3, ou 4 = `KIND_PREY`), `value`, `gained`, `streak`, `pos` | Bouchée. `gained < value` : panse pleine. `streak` commence à 1 |
| 2 | `EVENT_TIER_UP` | `tier`, `pos` | Palier gagné |
| 3 | `EVENT_TOUCHED` | `id`, `species`, `pos` | Un prédateur touche la membrane : alerte, sans dégât. Une fois par rencontre |
| 4 | `EVENT_DIED` | `id`, `species` (du mangeur), `lost` (paliers perdus), `pos` | Mort |
| 5 | `EVENT_GRAZED` | `id` (prédateur), `gained` (énergie), `pos` | Frôlement réussi, au moment où l'on s'échappe |
| 6 | `EVENT_DIVIDED` | `id` (sœur), `tier` (mis à l'abri), `pos` | Division |
| 7 | `EVENT_DRAFTS` | `count` | Des ébauches attendent dans `drafts()` |
| 8 | `EVENT_DRAFTED` | `kind` | Ébauche gardée ; la recette de la cellule change |
| 9 | `EVENT_REFUSED` | `reason` : 0 joueur inconnu, 1 hors bornes, 2 trop de commandes, 3 pas prêt | Commande refusée |

## Pour l'affichage

- Une rivale a `owner` non nul et un `id` différent de celui du joueur. Elle peut manger le joueur, et l'inverse, selon la taille.
- Une sœur garde l'espèce qu'avait le joueur à la division, avec `owner` 0. Son `id` est donné par `EVENT_DIVIDED` : c'est le moyen de reconnaître les siennes, celles d'un rival pouvant avoir la même forme.
- Quand l'ébauche est choisie, la cellule garde son `id` et change de `species` et de `recipe`.
- Les événements ont un vingtième de seconde d'avance sur les positions affichées, qui sont interpolées.
- `mock_world.gd` doit offrir les mêmes méthodes, ou l'appelant doit vérifier `has_method`.
- Les touches (effort, division, choix) se déclarent dans `project.godot`.

## Hors de ce lot

Fenêtre des bouches, première mort offerte, choix de la sœur, corps ralenti et plus visible pendant le surcroît, ébauches liées au vécu (elles sont tirées parmi les quatre organites), effort chez les cellules sauvages.
