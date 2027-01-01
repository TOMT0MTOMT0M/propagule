# Chargement de la rive

État au 22/12/2026, écrit et essayé, pas commité. Pièces générales (`BakeLoader`, `ShaderWarmup`) : [precalcul-et-chargement.md](../technique/precalcul-et-chargement.md). Diagnostic de départ : [chargement-rive.md](../optimisation/chargement-rive.md).

## Ce que ça fait

`shore/shore_stage.gd` construit la rive par étapes dans son propre `BakeLoader`, au lieu d'un seul bloc. `opened` est émis après la dernière.

| Étapes | Contenu |
|---|---|
| `shore.matter` à `shore.weather` (10) | le paysage (`landscape_proof.gd` `build_steps`, avec `deferred_build`) |
| `shore.draw_runner`, `shore.draw_1`, `shore.draw_2` | recette d'un chasseur tiré, sa peau lancée en fil (1 à 10 ms la recette) |
| `shore.settle`, `shore.den`, `shore.sky_day` | sol et obstacles ; sous l'eau et gîte ; météo et lumière |
| `shore.skins` | attente des peaux |
| `shore.day`, `shore.body_player`, `shore.body_runner`, `shore.body_1`, `shore.body_2` | la journée, puis un corps par étape |
| `shore.night`, `shore.first_look` | ciel de nuit et neige ; vingt images |
| `shore.warmup` | `ShaderWarmup` sur les couples maillage et matière de la rive (`shore/shore_warm.gd`, 38 couples à la graine 23) |

## Gîte et portée étalés (`1dd54a9`, 23/12)

- `den.build` est coupé en `settle` (place) et `furnish` (parois, lit), qui rendent la main entre deux images.
- La portée est préparée pendant la nuit, un petit à la fois, et seulement posée à l'aube (journal : `SHORE: young N readied at night`).
- **Piège** : attendre `Creature.is_grown()` sur un petit déjà posé bloquait l'aube pour toujours (corrigé par `7dcb300`, qui teste aussi `is_inside_tree()`) : il redevenait faux une fois la peau prise. Depuis le 01/01/2027, il reste vrai. Il est vrai aussi pour une peau ratée : lire alors `has_failed`, ce que la rive ne fait pas encore. La vérification courte ne joue que 20 s de rive et ne voit pas la nuit.
- Reste : `Shelter.build` d'un bloc (504 ms mesurés), demandé à `dir-monde`.

## Brancher le rideau

La rive émet `loading_progress(ratio, label)`. **Rien ne l'écoute encore** : le rideau du jeu reste sur « La rive se dessine… » (il reste animé entre les étapes). Il faut, dans `game/`, relier ce signal à `set_label` et `set_ratio` du rideau.

## Mesurer

- Durées par étape de la dernière construction, en ms : `user://cache/timings_shore.json` (fichier à part : le chargeur du jeu réécrit `timings.json`).
- Chaque étape attend deux images avant de travailler : les durées du fichier ne les comptent pas.

## Temps obtenus

PC de Tom, d'autres fenêtres Godot et des compilations tournaient : **comparer les proportions, pas les durées**. Graine 23, scène d'essai jetable qui ouvre la rive seule.

| | Total | Image la plus longue |
|---|---|---|
| Avant (bloc) | 9,1 à 10,1 s | 3,4 à 4,1 s |
| Après (étapes et chauffe) | 11,9 à 19,7 s | 1,3 à 2,0 s en général, 4,5 à 4,8 s sur deux passages chargés |

## Limites

- Le total augmente : une cinquantaine d'images dessinées entre les étapes, plus la chauffe.
- Restent au-dessus d'une demi-seconde : relief, nuages, couvert, eau, rivière.
- La chauffe n'a pas été mesurée à part, caches de shaders vides.
- Sans calcul graphique (sans fenêtre), le paysage ne finit jamais et la rive non plus, comme avant.
