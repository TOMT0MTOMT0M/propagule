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

**Lointain.** Perspective aérienne 0,92, densité d'air `AIR_DENSITY` (la météo et la brume du lieu s'ajoutent), halo côté soleil de 0,05 à 0,13 selon sa hauteur, nul la nuit et sous ciel couvert. Flou lointain à partir de 130 m, transition 260 m, force 0,022.

**Tons et halo.** AgX, contraste 1,31 le jour et 1,25 (défaut) la nuit. Halo : intensité 0,3, seuil 1,6, pour le soleil, ses reflets et les lueurs.

**Reflet du soleil et de la lune sur l'eau.** `GLINT` (dans `landscape_proof.gd`) pose `glint_gain` sur la matière de l'eau : 0,17 quand le soleil est à 14° ou plus, 0,34 quand il est à 3° ou moins, 0,55 sous la lune. Au-dessus de ces valeurs de jour, la traînée devient une plaque blanche.

**Passe d'image.** L'heure est lue sur le soleil (hauteur, côté est ou ouest) et sur le paramètre `night` du ciel, la couverture nuageuse vient de la météo.
- Soir doré : ombres un peu froides, clairs chauds, ombres moyennes relevées.
- Matin : teinte fraîche.
- Couvert : légèrement froid, ombres relevées.
- Nuit : aucune teinte.
- Bords assombris : `VIGNETTE` 0,16. Grain : `GRAIN` 0,022, moitié la nuit.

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
- Pas d'exposition automatique : elle se battrait avec `day_light.gd` et risquait d'éclaircir la nuit.
- Sous l'eau, les bords assombris, le contraste et le halo de brume s'appliquent aussi. Pas vérifié en image.
- Les vues « midi » et « couvert » de l'outil forcent un soleil que la journée de jeu n'atteint pas (elle démarre à 14°).
- Vu seulement sur le lieu `low_streets`, profils « élevé » et « bas ».
- Aucune mesure de performance. La passe coûte une copie de l'écran et un plein écran.
- L'ancrage se voit peu au gros plan : les cailloux et brindilles y sont des formes trop simples, ce qui ne se règle pas par l'image.
