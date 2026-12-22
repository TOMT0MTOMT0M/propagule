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
