# Herbe devant l'objectif, sous les pierres et dans le gîte

## Ce que ça fait

- **Objectif** : les brins, roseaux, fougères et feuillages trop proches de la caméra s'effacent par
  tramage. Le pied (`lens.z`, un quart de `clear`) reste, et la passe d'ombre (orthographique) les garde
  entiers.
- **Emprises** : aucune touffe sous une pierre ou une dalle de rayon 25 cm ou plus, ni dans le gîte, ni
  là où ses parois et racines touchent le sol. Masque de 1536² (25 cm par pixel).

## Fichiers et réglages

- `godot/landscape/cover.gd` : `_lens_fade` (distance : `clear * 3.4`, donc selon la taille du joueur,
  bornée à 0,8 fois la distance caméra-créature), `_footprints`, `_press_stone`, `_press_den`.
- `shaders/grass.gdshader`, `shaders/foliage.gdshader` : uniforms `lens` (début, fin, hauteur gardée) et
  `footprint`.
- Aucune clé de profil. Le masque ne fait que réduire la couverture : `ground.cover_cells` reste juste.

## Capturer

`bash out/essaim/dir-monde/herbe/tmp/run.sh apres low_streets` (script jetable, non versionné) ;
paires avant/après dans `out/essaim/dir-monde/herbe/`.

## Limites

- Le masque est calculé au premier affichage, puis quand le gîte change. Une pierre posée ensuite n'y est
  pas.
- Il lit `_remains`, `_features`, `_den` et `walker` de la scène mère.
- Les brins effacés laissent leur pied, qui peut ressembler à de l'herbe rase.
- Coût non mesuré en images par seconde : un `discard` dans le shader d'herbe.
