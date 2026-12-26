# La nuit du monde ouvert

[Spec 037](../specs/037-nuit-du-monde-ouvert.md), décision 201. Fait : l'étape 1 (allumer la nuit). Restent la lune (étape 2), les étoiles (3) et la mer (4).

## Ce qu'il fait

- Le ciel de nuit était déjà dans le shader affiché (`landscape/shaders/night_sky.gdshaderinc`) : étoiles, Voie lactée, lune, nuages de nuit. `weather/open_sky.gd` l'allume. Il ne dessine rien : il pose sept réglages sur le ciel, et seulement quand ils changent.
- **Les nuages s'éteignent avec le soleil.** Ils sont cuits une fois au chargement, pour un soleil à 14° ; sans rien faire, ils restaient blancs toute la nuit.
- **Les lacs suivent seuls** : `open_lakes.gd` recopie les réglages du ciel vers leur matière.
- **C'est la lumière qui appelle le ciel**, à la fin de `open_light.apply(heure)`. Toute scène qui pose l'heure par là (jeu, menu debug, caméra de tournage) a donc sa nuit.
- Affichage seulement : aucune règle de jeu ne lit la lune ni les étoiles. Même jour, même heure : mêmes réglages, au bit près.

| Réglage du ciel | Valeur |
|---|---|
| `night` | `_light.night` : 0 quand le soleil est à 4° et plus, 1 à −6° et moins |
| `night_gain` | 1 / énergie du fond, que la lumière baisse la nuit |
| `moon_dir` | celle de la lampe (`MOON` de `shore/day_light.gd`), fixe jusqu'à l'étape 2 |
| `cloud_day` | ce qui reste de la lumière directe sur les nuages, par couleur : table `LIT`, selon la hauteur du soleil |
| `cloud_shade` | ce qui reste de la lumière du ciel sur leurs côtés à l'ombre : table `SHADE` |
| `star_light` | éclat des étoiles : 0 tant que le soleil est à −2° ou plus, 1 à −6° ; la Voie lactée, plus pâle, vient après |
| `dusk_air` | l'air de nuit de la lumière (`NIGHT_AIR` × `NIGHT_POWER`), selon `night`, dans la carte d'ambiance seulement |

**Le mélange des deux derniers** (`sky_cover`). Un nuage cuit à l'ombre a une clarté d'environ 0,45 (`CLOUD_SHADED`, mesurée sur la cuisson refaite) ; au soleil, de 1 à 5. Jusqu'à 0,45, la lumière vient du ciel et suit `cloud_shade` ; ce qui dépasse vient du soleil et suit `cloud_day`. Les deux s'ajoutent : le côté au soleil ne passe jamais sous le côté à l'ombre. À 1, leur valeur par défaut, le shader rend le nuage cuit tel quel : la rive, qui ne les écrit pas, ne change pas.

`SHADE` descend plus vite que la table de départ de la spec sous 2° de soleil (0,04 au lieu de 0,10 à −1,8°), puis tombe à zéro à −6° : sinon les nuages restaient plus clairs que le ciel du crépuscule.

**Le sol du crépuscule** (`dusk_air`). Avant, les nuages restés blancs éclairaient le sol toute la nuit, par la carte d'ambiance du ciel. Une fois éteints, le sol tombait au noir entre le soleil et la lune (h = 1,4 et 2,8) : l'éclairage global ne lit l'ambiance que dans cette carte, et la lumière ne le coupe qu'à `night` = 0,85. L'air de nuit y entre donc dès que le soir tombe, puis s'efface de 0,85 à 1, quand la couleur d'ambiance prend le relais. On ne le voit pas dans le ciel. Deux réglages calés en jeu :

- `LOST` : l'éclairage global perd beaucoup de cet air dans l'herbe et sous les arbres ; il en faut jusqu'à 3,1 fois plus en plein crépuscule, presque rien de plus au couchant, sinon le sol perd son or ;
- `far_share` : au-delà de l'éclairage global (les collines), le sol reçoit à la fois la carte et la couleur d'ambiance. Le surplus de `LOST` en est retiré, sinon elles luisent, plus claires que le ciel.

L'air n'entre qu'en haut de la voûte de la carte (à partir de 12° de haut, entier à 33°) : la brume de distance prend sa couleur dans la même carte, vers l'horizon, et blanchirait les collines.

La voûte grise du ciel couvert (`wx_cloud`) suit aussi `cloud_shade` : le jour où la météo arrive, un ciel couvert ne sera pas blanc la nuit.

## Ce qui se réveille avec `night`

Ces trois-là lisaient déjà `night` sur le ciel, et se croyaient de jour :

- **étalonnage** (`landscape/grade.gd`) : plus de reflets d'objectif autour de la lune, plus de teinte ni de relevé des ombres de jour, moitié moins de grain ;
- **mise au point** (`landscape/lens.gd`) : le flou de fond perd 85 %, les étoiles restent des points ;
- **chemin de lune** sur l'eau (`glint_gain`) : 0,55, comme sur la rive.

## Lancer et vérifier

| Besoin | Commande |
|---|---|
| Le jeu, sans le ciel de nuit (l'image d'avant) | `-- --world=open --night-sky=off` |
| Changer l'heure en jeu | `--debug`, puis F1, curseur d'heure |
| Preuve sans fenêtre | `godot --headless --path godot --script res://weather/open_sky_proof.gd`, verdict `OPEN-SKY: PASS` |

## Limites

- **Lune fixe et toujours pleine**, trop grosse (2,4° au lieu de 0,5), plantée à 30° de haut. `moon_age`, `moon_way` et `moon_share` existent avec leur forme définitive et rendent ces valeurs fixes : l'étape 2 les remplit.
- **Nuages de nuit plats et gris**, sans relief ni côté éclairé par la lune : `night_sky` ne garde de leur forme cuite que la clarté, et les blanchit partout de la même façon (étape 2).
- **Bords en escalier** dans le reflet des rives et des nuages sur les lacs : il vient du lancer de rayon dans l'image (`open_lake.gdshader`), et se traite dans le lot du reflet.
- **Collines lointaines un peu pâles** entre h = 1,4 et 1,5, encore plus claires que le ciel derrière elles.
- **Feuillages vert-bleu très saturés sous la lune**, comme avant ce lot. Cause : l'air de nuit (`NIGHT_AIR`, dans `shore/day_light.gd`, commun avec la rive) est, une fois rendu linéaire, sept fois plus bleu que rouge ; sur un feuillage vert, il ne reste que du bleu-vert. La désaturation de la nuit (35 %) n'y suffit pas.
- **Étoiles de la rive** : trop de vives, et les mêmes pour toutes les graines (étape 3).
- **La mer ne reflète ni la nuit ni les nuages** (étape 4).
- La carte d'environnement du ciel ne connaît ni étoiles ni lune, seulement des nuages éteints et l'air du crépuscule.
- Coût non mesuré (décision 119).
