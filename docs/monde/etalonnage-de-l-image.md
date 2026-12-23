# L'étalonnage de l'image du paysage

Ce qui règle l'aspect de la rive de jour, une fois le décor en place : ancrage des objets, fonte du lointain, courbe de tons, halo, reflet du soleil sur l'eau et dernière passe d'image. Le tableau complet des réglages du menu est dans `reglages-video-du-paysage.md`.

## Fichiers

| Fichier | Rôle |
|---|---|
| `godot/landscape/landscape_proof.gd` | Environnement, lumière, caméra (`_light`), profils (`PROFILES`, `OPTIONS`, `set_quality`), reflet du soleil sur l'eau (`_process`) |
| `godot/landscape/grade.gd` | Couche d'image (`CanvasLayer -10`, sous l'interface) : teinte selon l'heure, bords, grain. Pilote aussi le halo de brume et le contraste AgX selon l'heure |
| `godot/landscape/shaders/grade.gdshader` | La passe plein écran |
| `godot/shore/day_light.gd` | Fait le jour et la nuit en jeu. Il écrase à chaque image une partie de l'environnement (voir « Limites ») |

## Ce qui est réglé

**Ancrage.** Les ombres de contact du moteur et l'occlusion à rebonds multiples sont actives dans le projet. La clé `contact` les autorise ou non sur le soleil. SSAO : rayon 0,6 m multiplié par la taille du joueur (borné de 0,15 à 1,6), intensité 2,2, puissance 1,6, détail 0,8, effet sur le soleil direct 0,18.

**Lointain.** Perspective aérienne 0,92, densité d'air `AIR_DENSITY` (la météo et la brume du lieu s'ajoutent), halo côté soleil de 0,05 à 0,13 selon sa hauteur, nul la nuit et sous ciel couvert. Profondeur de champ : voir `effets-d-objectif.md`.

**Exposition et balance des blancs de jour** (23/12, `shore/day_light.gd`). `DAY_EXPOSURE` 1,22 (0,95 avant) : de 23 à 50 % du sol tombait sous L* 20. `DAY_BALANCE` 0,45 : part de la teinte orange du soleil rendue au neutre, à luminance égale, quand il est au-dessus de 13° ; nulle sous 5°, le soir reste doré. Un soleil orange fondait verts, bruns et gris en une seule couleur. Écartés par mesure : le brouillard et l'occlusion (presque aucun effet sur le sol proche), la courbe « filmic » (elle brûle les nuages). Banc : `out/essaim/dir-monde/polish/tools/shot.sh`.

**Tons et halo.** AgX, contraste 1,31 le jour et 1,25 (défaut) la nuit. Halo, bords et grain : voir `effets-d-objectif.md`.

**Reflet du soleil et de la lune sur l'eau.** `GLINT` (dans `landscape_proof.gd`) pose `glint_gain` sur la matière de l'eau : 0,17 quand le soleil est à 14° ou plus, 0,34 quand il est à 3° ou moins, 0,55 sous la lune. Au-dessus de ces valeurs de jour, la traînée devient une plaque blanche.

**Nuit couverte et pluie de nuit** (`shore/day_light.gd`). Le voile va de 0 (couverture nuageuse de 0,3 ou moins) à 1 (0,95 ou plus). Au voile complet, la lune directe garde 45 % de sa force (`MOON_VEILED` ; à 22 %, la limite entre l'eau et la rive se perdait dans le noir), sans reflet et avec une ombre portée à 30 % (`VEILED_SHADOW`) : avec la lune directe, le sol et les feuilles mouillés se couvraient de plaques blanches. L'air de nuit gagne 12 % (`VEILED_AIR`) pour garder le relief lisible. Nuit claire, jour et crépuscule : rien ne change.

**Ronds de pluie** (`ring_light`, sur le sol proche et l'eau). Leur éclat est une lumière propre du shader, réglée pour le jour. `day_light.gd` la descend de 1 le jour à 0,15 la nuit (`NIGHT_RINGS`) ; sans cela, l'exposition de nuit (2,0) les faisait briller en blanc.

**Passe d'image.** L'heure est lue sur le soleil (hauteur, côté est ou ouest) et sur le paramètre `night` du ciel, la couverture nuageuse vient de la météo.
- Soir doré : ombres un peu froides, clairs chauds, ombres moyennes relevées.
- Plein jour clair : ombres relevées de 0,18 (le noir reste noir), bords 0,15, contraste rendu 1,03.
- Matin : teinte fraîche.
- Couvert : légèrement froid, ombres relevées.
- Nuit : aucune teinte.

## Réglages

- Clés de profil : `tint` (teinte selon l'heure), `vignette`, `grain`. Coupées en « bas », actives de « moyen » à « ultra ». Les trois coupées, la passe n'est plus dessinée. Aussi : `contact`, `ssao`, `dof`, `fog`.
- Arguments après `--` : `--grain=0`, `--vignette=0`, `--tint=0` (captures sans la passe).
- Uniforms du shader : `shadow_tint`, `light_tint`, `lift`, `richness`, `vignette`, `grain`. `grade.gd` les réécrit à chaque image.

## Capturer

- Scène seule : `godot --path godot res://scenes/landscape_proof.tscn -- --quality=2 --shots=<dossier>`.
- Avec la lumière du jeu (midi, dorée, matin, couvert, nuit) : l'outil jetable `out/essaim/dir-monde/image/tmp/shoot.sh <dossier> [--views=rive,doree]`. Il n'est pas versionné.
- Toujours avec fenêtre, jamais `--headless`. Lire le log : `SHADER ERROR` ne fait pas échouer Godot.

## Limites connues

- Les ombres des nuages dérivent avec le temps : deux captures de la même vue diffèrent selon qu'un nuage passe ou non, surtout sur l'eau. Juger le reflet sur plusieurs instants (`image_shot.gd`, `--phases`).

- `day_light.gd` écrase la saturation du lieu (`Place.saturation` est perdue en jeu), l'exposition, l'énergie du brouillard et la lumière ambiante : ces valeurs ne se règlent pas ici.
- Encore des lumières propres fixes, trop claires la nuit : l'écume de l'eau (`water.gdshader`), les gerbes et la brume des éclaboussures du corps (`splash.gd`). Pas corrigées : elles changeraient aussi la nuit claire.
- La lumière ambiante de `day_light.gd` se mélange à sa propre valeur à chaque image : elle atteint celle de la nuit dès le début du crépuscule, et n'en redescend qu'au changement de temps suivant.
- Pas d'exposition automatique : elle se battrait avec `day_light.gd` et risquait d'éclaircir la nuit.
- Sous l'eau, les bords assombris, le contraste et le halo de brume s'appliquent aussi. Pas vérifié en image.
- Les vues « midi » et « couvert » de l'outil forcent un soleil que la journée de jeu n'atteint pas (elle démarre à 14°).
- Vu seulement sur le lieu `low_streets`, profils « élevé » et « bas ».
- Aucune mesure de performance. La passe coûte une copie de l'écran et un plein écran.
- L'ancrage se voit peu au gros plan : les cailloux et brindilles y sont des formes trop simples, ce qui ne se règle pas par l'image.
