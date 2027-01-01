# Les sens, mesurés sur le corps

État au 22/12/2026 : calcul et tests écrits, rendu par le pont. Aucun effet en jeu pour l'instant : la rive ne les reçoit pas encore depuis Godot. Entrée : [creatures.md](creatures.md).

## Principe

Personne n'écrit « cette bête voit large ». On le mesure à partir de la place et de la taille des yeux et de la bouche, sur les **capsules** de la pose de repos, en entiers. Jamais sur le maillage : le résultat est donc déterministe.

Code : `crates/creature_core/src/senses.rs` (`Senses::measure`, `look`, `gaze`, `sees`, `reach`), appelé par `Capabilities::of` (champ `senses`). Constantes : `crates/creature_core/src/tuning.rs`, section « Pièces de surface et sens ».

## Les champs

| Champ | Sens | Comment il est mesuré |
|---|---|---|
| `field_deg` | part de l'horizon vue par au moins un œil | 120 directions horizontales (une tous les 3°) ; il faut être dans le cône de l'œil sans qu'une capsule barre |
| `overlap_deg` | part vue par un œil gauche **et** un droit : juger les distances | même balayage ; un œil médian ne compte pas |
| `blind_rear` | arc aveugle d'un seul tenant derrière | 0 si le plein arrière est vu |
| `eye_height_mm` | œil le plus haut au-dessus du sol, au repos | place de l'œil |
| `night_pm` | portée de nuit, en millièmes de celle de jour | diamètre du plus grand œil à la puissance 2/3, plafonné à 1000 |
| `mouth_reach_mm` | jusqu'où la bouche va devant l'appui avant | longueur de l'épaule à la bouche, cou penché vers le sol |
| `bite_pm` | masse d'une bouchée, en millièmes de la masse du corps | longueur de fente au carré, fois la largeur que la tête permet ; sous un type de tête écrit, la fente s'arrête à la commissure (`full_mouth_mm`) |
| `head_down` | faux si la bouche est sous la tête | bouche à 128 (dessous) et pas trop au bout |
| `diet` | régime écrit dans la recette, ou rien | recette |

Côté Godot (`CreatureBody.capabilities()["senses"]`), les noms et unités changent : `field`, `overlap`, `blind_rear` en radians, `eye_height` et `mouth_reach` en mètres, `night` et `bite` en parts, plus `head_down` et `diet`.

## Ce que le regard suppose

La capsule de la tête est presque un cylindre. Pour avoir un « crâne ovoïde », l'orbite se redresse vers l'horizon et s'ouvre vers l'avant quand l'œil avance sur la tête. Le museau devant l'œil ne barre pas la vue.

## Valeurs types

| Cas | Valeurs | Source |
|---|---|---|
| Yeux franchement en avant | champ 150 à 195°, recouvrement 85 à 120° (le commit annonce environ 171° et 99°) | test `crates/creature_mesh/tests/trame.rs` |
| Yeux de côté | champ plus large, recouvrement et angle aveugle arrière plus petits | même test |
| Faune tirée, graines 1 à 3 | champ 66 à 303°, recouvrement 0 à 111°, nuit 150 à 1000 | journaux du lot R2 sous `out/essaim/dir-creatures/lot-r2/` |
| Œil de 20 mm | environ 45 % de la portée de jour | commentaire de `tuning.rs` |

**L'Éventail, avant et après son crâne de roussette** (spec 047, mesuré le 01/01 sur le corps hérité, yeux à 100 %) :

| | Yeux sur le mât | Crâne de roussette | Pour le joueur |
|---|---|---|---|
| Champ total | 255° | 219° | perd 36° : 18° de plus derrière lui, de chaque côté, échappent à sa vue |
| Vu des deux yeux | 27° | 57° | gagne 30° droit devant, là où il vise un fruit ou un saut |
| Portée de nuit | 701 | 677 | perd 3 % (règle 11 de la spec : 20 % au plus) |
| Hauteur des yeux | 530 mm | 565 mm | voit de 35 mm plus haut |
| Bouche devant l'épaule | 252 mm | 387 mm | atteint plus loin, mais baisse la tête pour manger au sol |
| Bouchée | 21 | 22 | inchangée, à un millième près |

Les valeurs des trois autres plans de `families.rs` ne sont pas relevées ici (non vérifié). Pour les imprimer : `cargo run -p creature_mesh --example senses`.

## Réglages

| Constante | Rôle |
|---|---|
| `EYE_HALF_ANGLE_DEG` (80, 68) | demi-cône d'un œil de côté, puis tourné vers l'avant |
| `GAZE_TILT_PM`, `FRONT_EYE_PM` | à quelle vitesse le regard passe vers l'avant |
| `NIGHT_SIGHT_PM` | portée de nuit d'un œil de 1 mm |
| `BITE_FILL_PM` | masse d'une bouchée |
| `LOW_MOUTH_PM` | à partir de quand une bouche compte comme basse |
| `REACH_DROP_PM` | jusqu'où le cou pique vers le sol |

Ce sont des choix de jeu, sans source : « à régler ».

## Limites et reste à faire

- Horizon seulement : rien sur la vue vers le haut ou le bas.
- Seul le corps au repos compte : tourner la tête n'est pas pris en compte.
- Narines et oreilles : aucun calcul.
- En jeu : `ShoreSim.set_build` existe côté pont (P16 de [pont.md](../studio/pont.md)) ; aucun script Godot commité ne l'appelle au moment de la rédaction.
- La cellule peut « affûter » ces sens (`TrameSim.sharpen`) : règle de `core_sim`, voir [la-trame.md](la-trame.md).
