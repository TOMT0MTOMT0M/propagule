# Silhouettes des arbres lointains (`tree_far.gdshader`)

**Ce qu'il fait.** Au-delà du relais (70 à 94 m), chaque arbre est une carte tournée vers l'œil, qui montre deux des huit photos de son modèle (rang 1) et recalcule la lumière. Pendant le relais, la trame est l'exact complément de celle des vrais arbres (`forest_skins.gd`) : pas de trou.

**Les photos** (`tree_shots.gd`), une ligne d'atlas par modèle, 8 azimuts, case de 256 px :

| Carte | r, g, b | a |
|---|---|---|
| `shots` (sRGB) | albédo / 0,8 × couverture | couverture |
| `shot_normals` (linéaire) | normale x, normale y, ciel vu | lumière à travers la feuille / 2 |

Tout est moyenné **en linéaire et pondéré par la couverture**, à chaque mip ; le shader divise par la couverture. Moyenner des valeurs encodées assombrissait les franges et faussait les normales.

**La lumière.** Même loi que le feuillage proche (`leaf_light`), plus deux choses que les cartes n'ont pas : l'ombre propre de la couronne (`self_shade`, `self_floor`, `self_light` : la face opposée au soleil et les creux sont à l'ombre, aucune carte d'ombre ne les dessine ici ; les creux viennent du canal « ciel vu », bois compris) et l'ombre du bois serré au pied (`shade_floor`, selon l'encombrement).

**D'une photo à l'autre.** Entre deux azimuts, un arbre n'a besoin des deux photos que sur 60 % du trajet (`turned`). Là où les deux ont des feuilles, elles se mélangent ; là où une seule en a, le pixel est tiré au sort : trame fixe d'un pixel, décalée du nombre d'or 60 fois par seconde (immobile dans les ombres). Avant, le tirage était la trame du relais multipliée par 7,13 : cela détruisait sa répartition et dessinait des **bandes obliques**, que FSR2 ne lissait pas. On les a crues venues de la pluie ; elles sont aussi dans un film par temps sec (`nuages-en-marche.mp4`, mêmes arbres), collées à l'écran, et la mise au point floue du corps cadré les cachait ailleurs. Simulé sur une moyenne d'images, le nouveau tirage laisse un grain fin et sans bandes, au pire égal, au mieux un tiers plus faible.

**La carrure.** Chaque arbre est étiré selon sa place : largeur 0,84 à 1,12, hauteur 0,86 à 1,14. **La même formule est dans `forest_skins.gd`** ; changer l'une sans l'autre fait sauter les arbres au relais.

| Paramètre | Valeur | Rôle |
|---|---|---|
| `gain` | 1,0 | correction de clarté ; doit rester à 1, un écart se corrige à sa cause |
| `self_shade`, `self_floor`, `self_light` | (-0,30 ; 0,75), 0,08, 0,62 | ombre propre selon l'angle au soleil ; lumière qui reste à l'ombre, et en plein soleil |
| seuil de découpe | 0,58 | règle la surface : plus bas, les silhouettes débordent |
| `shade_floor` | 0,45 | lumière au pied d'un arbre serré |
| `through` | (1 ; 0,916 ; 0,323) × 0,4 | teinte de la lumière qui traverse ; vue de loin, elle a passé plusieurs feuilles |
| `forest_out` | 70, 94 m | bande du relais, posée par `forest.gd` |

**Images de référence** : `out/essaim/dir-son/lointains/img/final/`, « élevé », 15 h : `taiga-500m`, `taiga-relay-meshes` et `taiga-relay-cards`, `*-walk-sheet`.

**Contrôle du relais.** `--walk` compare vrais arbres et silhouettes à 80-100 m (seuil 5 %). Écart de clarté, « élevé », 15 h : taïga -2,2 %, tempéré +4,2 %, **maquis -8,4 %, en échec** (un seul arbre mesuré). Le banc compte aussi les ombres au sol, que les silhouettes n'ont pas. Sur le ciel seul (`out/essaim/dir-son/lointains/area.py`) : clarté +2,5 / +8,1 / +6,3 %, surface +4,1 / +2,6 / -1,0 %. `self_light` et le facteur 0,4 de `through` sont réglés à la main sur ces mesures.

**Coût.** Connu avant ce lot : 0,55 à 0,8 ms pour les silhouettes seules (spec 019, à confirmer). Pas remesuré depuis (décision 119). Mémoire inchangée : deux atlas RGBA8. Préparation des photos : 5 à 7 s contre 2 à 3 s avant, une fois au chargement.

**Limites.** Aucune ombre portée d'un arbre sur l'autre au-delà du relais ; entre deux azimuts, un léger grain au bord des feuillages, et deux lectures de plus par pixel ; vue plongeante approchée par une inclinaison de la carte.

## Les shaders des arbres lointains de la rive

La rive n'utilise pas `tree_far` : elle a ses propres cartes, plus anciennes, dans `godot/landscape/shaders/`. Le monde ouvert ne les pose pas.

| Shader | Ce qu'il dessine | Qui le pose | Ce qui compte |
|---|---|---|---|
| `impostor.gdshader` | un arbre lointain : une carte tournée vers l'œil, huit prises de vue, éclairée par sa carte de normales | `cover.gd` : le relais des arbres proches et les bois au-delà de 186 m | `enter` et `reach` : distances d'apparition et de disparition ; `tint` : teinte des feuilles du lieu. Les bois lointains ne portent pas d'ombre |
| `impostor_bake.gdshader` | les photographies elles-mêmes : couleur, puis normale | `impostors.gd`, une fois au chargement, 256 px par vue | `as_normal` choisit la carte, `wood` l'écorce ou les rameaux. La couleur est rangée divisée par 0,4, et `impostor.gdshader` la remultiplie : changer les deux |
