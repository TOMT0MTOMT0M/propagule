# Ne pas payer ce qu'on ne voit pas

Lot O (`d72084e`), 22/12/2026. **Aucun gain mesuré** : la mesure revient à la direction Technique. Entrée : [creatures.md](creatures.md). Pistes d'origine : [creature-et-rive.md](../optimisation/creature-et-rive.md).

## Corps lointains (`godot/locomotion/creature.gd`)

Le corps du joueur est toujours à plein régime. Il est reconnu par `get_parent().player == self`.

Un autre corps passe en régime allégé :

- au-delà de `FAR_AWAY` (30 m) de la caméra ;
- ou hors du champ au-delà de `UNSEEN_AWAY` (12 m).

En régime allégé :

| Coupé ou réduit | Gardé |
|---|---|
| pose une image sur deux, jamais à plus de `LONG_STEP` (1/30 s) d'écart | le mouvement en Rust, à chaque image |
| organes, souffle et buée non animés | les ailes visibles gardent leur drapé |
| voiles hors champ non résolues | la météo et la mouillure |

## Autres coupes

| Quoi | Où | Règle |
|---|---|---|
| Duvet au loin | `living_skin.gd`, `dress` | `visibility_range_end` = réglage vidéo `down_range` (25 m) |
| Paupières, buée | `living_skin.gd` | portée de 40 m et 15 m |
| Uniformes `tone`, `soak`, `night`, `lid` | `living_skin.gd`, `organs.gd` | écrits seulement s'ils changent |
| Rayons au sol des pattes en vol | `rig.gd`, `_high_above` | aucun au-delà de `AIRBORNE_HIPS` (3) hauteurs de hanche et à plus de `LANDING_S` (0,6 s) du sol |
| Recherche du sommet le plus proche | `organs.gd`, `_sort_points`, `nearest` | grille de cases (`GRID`), même résultat qu'un parcours complet |
| Détails de peau sous le pixel | `skin.gdshader` (`cell_fade` et fondus voisins) | écailles, plis, verrues s'effacent quand ils tiennent dans un ou deux pixels |
| Cache de peau par recette | pont, `creature.rs` (`cbc54de`, direction Technique) | la chasseuse n'est plus recalculée à chaque retour |

## Ce qui a été vu

Image de près identique avant et après : `out/essaim/dir-creatures/lot-o/planche-pres.png`.

## Pas vérifié en jeu

- La reconnaissance du joueur sur la rive (`get_parent().player`).
- L'atterrissage après un vrai vol, les rayons au sol ayant été coupés en l'air.
- Le retour de la chasseuse dans le champ (saut de pose possible).
- Tout gain de temps par image.

Ces trois premiers points devaient être contrôlés au film de vol du lot C2.

## Pas fait

- Ailes fermées résolues une image sur deux.
- Motif de peau calculé sur quatre fils, identique au bit près.
- Niveaux de détail du maillage des créatures à l'écran : non vérifié.

## Où part le temps d'un corps (mesure du 22/12/2026, 20 h 15, chantier de la décision 88)

Compteurs de temps par étape dans `godot/locomotion/clock.gd`, éteints sauf `--clock` sur les bancs (`film.tscn`, `flight_film.tscn`, `locomotion_proof.tscn`). Chaque `Clock.mark("étape")` de `creature.gd` et de `rig.gd` ferme une étape ; le banc écrit à la fermeture une ligne `CLOCK` par étape (millisecondes par image tous corps confondus, part, microsecondes par appel).

```bash
"$PROPAGULE_GODOT" --path godot res://locomotion/film.tscn --fixed-fps 60 -- --clock
```

Mesure sur les sept corps des bancs, fenêtre ouverte, machine non réservée (ordre de grandeur, pas une référence : la référence est à `dir-technique`, `docs/studio/perf.md`). Journaux : `out/essaim/dir-creatures/perf-1/base-film.log` et `base-vol.log`.

| Étape | Film de marche (ms par image, 7 corps) | Film de vol | Par appel |
|---|---|---|---|
| **Total des scripts des corps** | **4,33** | **3,51** | environ 0,8 ms par corps posé |
| `rig.legs` (pattes : cinématique inverse, sortie du tronc) | 1,00 | 0,76 | 190 µs |
| `rig.wings` (pose des ailes et des os portés) | 0,50 | 0,51 | 100 à 125 µs |
| `veil.solve` (toile : visée, rayons au sol, solveur Rust) | 0,39 | 0,39 | 360 à 470 µs par corps ailé |
| `rig.spine` + `rig.supports` + `rig.feet` | 0,87 | 0,63 | 170 µs |
| `rig.tail` + `rig.head` + `rig.drive` + `rig.carried` | 0,51 | 0,39 | 100 µs |
| `write.bones` (écriture des os dans le squelette) | 0,21 | 0,16 | 40 µs |
| `soft.follow` (chairs molles) | 0,19 | 0,14 | 35 µs |
| `motor` (mouvement, en Rust) | 0,18 | 0,17 | 25 µs |
| peau vivante, météo, voix (tout le reste) | 0,35 | 0,30 | moins de 15 µs chacune |

Ce qu'on en tire :

- **La pose (`rig.gd` et `wing_pose.gd`) pèse 70 % du temps d'un corps**, soit environ 0,55 ms par corps et par image. C'est du calcul pur en GDScript, sans allocation fautive ni travail refait : il ne se gagne pas par retouches, mais par un déport en Rust de toute la pose, comme la toile des ailes (13,7 ms → 0,6 ms).
- L'écriture des os (40 µs par corps) et le déplacement du nœud (1 µs) ne coûtent presque rien : « écrire les os en un seul envoi » ne rapporterait pas.
- Une première mesure donnait 60 % du temps à l'écriture des os : c'était une erreur de l'outil (le premier `_write_pose`, à la naissance, comptait tout le chargement). `Clock.start()` au début de `_write_pose` l'a corrigée.

## Trace de référence de la pose (`godot/locomotion/rig_trace.gd`)

Pour porter la pose en Rust sans changer un seul mouvement, les bancs savent enregistrer tout ce que `rig.gd` lit du monde et la pose qu'il rend, image par image :

```bash
"$PROPAGULE_GODOT" --path godot res://locomotion/film.tscn --fixed-fps 60 -- --trace=C:/chemin/absolu
```

Un fichier `corps-N.rig` par corps. Format décrit en tête de `rig_trace.gd` : recette, capacités, os au repos, capsules des chairs, puis par image le mouvement (`M`), chaque rayon au sol avec sa réponse (`C`), les tirages du regard (`W`) et la pose rendue (`S`). Le portage rejoue les entrées et doit rendre les mêmes os. Traces du 22/12 : `out/essaim/dir-creatures/perf-1/trace-film/` (marche, trot, galop, sauts) et `trace-vol/` (envol, plané, atterrissage, plongée), 2 à 6 Mo par corps, non commitées.

Les crochets dans `rig.gd` (`if trace:`) ne coûtent qu'un test quand l'enregistreur est absent. À retirer avec le chemin GDScript quand le portage aura été éprouvé en jeu.
