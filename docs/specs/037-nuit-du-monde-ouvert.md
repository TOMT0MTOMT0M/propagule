# Spec 037 : la nuit du monde ouvert

Écrite le 26/12/2026, validée par `dir-monde` (provisoire, décision 201). Origine : [bilan du film](../studio/bilan-film-2026-12-26.md), rang 4. Étude : `out/essaim/dir-monde/eclaireur/ciel-nuit/ETUDE.md`. Direction : `dir-monde`. Agent : `render-dev`, un seul à la fois.

## But

Dans le monde ouvert, les nuages s'éteignent avec le soleil, puis viennent les étoiles et une lune qui change de forme d'une nuit à l'autre. On y voit toujours assez pour jouer. La rive ne change pas.

**Principe.** Le ciel de nuit existe déjà dans le shader que porte le monde ouvert (`landscape/shaders/night_sky.gdshaderinc`) ; personne ne l'allume. On l'allume, puis on corrige sa lune et ses étoiles. Pas de second ciel.

**Fichiers et directions.** Neufs, à `dir-monde` : `godot/weather/open_sky.gd` (heure, lune, réglages du ciel), `godot/weather/open_sky_proof.gd`. À `dir-monde` aussi : `landscape/shaders/night_sky.gdshaderinc`, `landscape/shaders/sky.gdshader`. À `dir-technique`, **la prévenir** : `world/open_world.gd` (la création et le jour), `world/open_light.gd` (l'appel), `world/open_sea.gd`, `world/shaders/open_sea.gdshader`. `shore/day_light.gd` et `shore/night_sky.gd` (`dir-jeu`) ne changent pas.

**Témoin commun.** `--night-sky=off --sea-sky=off --far-sea=off` s'approche de l'image d'avant : les deux derniers coupent le ciel dans la mer (étape 4) et la mer jusqu'à l'horizon, que le premier ne connaît pas. Les nuages sont fixes par défaut (`--clouds=move` les met en marche, spec 036), mais leur voûte a changé : celle d'avant ne sert plus que sur la rive, et le monde ouvert a la sienne (`weather/open_clouds_glsl.gd`), sans option pour revenir. Le témoin n'est donc plus l'image d'avant au pixel près. Lieux, graine 1 : lac au couchant `10640,15030`, grand lac `9850,14658`, prairie `39178,24452`, plus une plage. Heures : 1,15 ; 1,4 ; 1,6 ; 2,2 ; 2,8.

| Étape | Donne | Dépend de |
|---|---|---|
| 1. Allumer la nuit | plus de nuages blancs ; lune, étoiles et leurs reflets dans les lacs | rien |
| 2. La lune | trajet, phases, lumière qui la suit, nuits sans lune | 1 |
| 3. Les étoiles | le bon nombre, propres à la graine, qui tournent | 1 |
| 4. La mer | elle reflète le ciel qu'on voit, jour et nuit | 1 ; pas de front avec la spec 032, étape 3 |

## Règles vérifiables

1. **Affichage seulement.** Aucune règle de jeu ne lit la lune ni les étoiles. Le jour où une bête verra mieux sous la lune, sa phase passera en Rust d'abord.
2. **Même graine, même jour, même heure, même lieu : même ciel** (le lieu compte par le couvert des arbres, la nuit), au bit près pour les réglages envoyés, après reprise, voyage ou mort. Aucun tirage au moment de l'affichage, aucune horloge de la machine, sauf le scintillement.
3. **Plus de nuage blanc une fois le soleil sous −2°.** Sans lune, un nuage est plus sombre que le ciel derrière lui. Sous la lune, 3,5 fois plus clair au plus (calculé avec le shader de la rive : 2 à 3 fois ; aujourd'hui : 128 fois à −3°).
4. **De l'ordre dans le soir** : nuages dorés, puis rouges, gris vers −1,5°, sombres sur un ciel encore clair, puis les premières étoiles, les plus vives d'abord, pas avant −2°.
5. **La lune** : même place dans le ciel, dans l'eau et pour la lampe, à 1° près. Côté éclairé tourné vers le soleil. Une lune sous l'horizon n'éclaire rien.
6. **La première nuit d'une vie a une lune plus qu'à moitié pleine**, haute au début de la nuit.
7. **Toute nuit reste jouable.** Sans lune, à 10 m, le corps et une bête se détachent du sol. L'air de la nuit (`NIGHT_POWER`) n'est jamais plus bas qu'aujourd'hui.
8. **Étoiles** : de 3 500 à 5 500 au-dessus de l'horizon sans lune, 500 à 1 000 sous la pleine lune ; pas plus de 25 vraiment vives. Aucune ne traverse un nuage ni la lune. Aucune constellation de la Terre.
9. **Rien ne fourmille** : caméra fixe, les étoiles au-dessus de 30° ne changent pas de plus de 15 % d'une image à l'autre ; caméra qui tourne, pas de traînée.
10. **Le jour ne change pas** : image identique au témoin quand le soleil est à 14° ou plus.
11. Aucun saut au changement de jour (h de 3 à 0), au recentrage, au sommeil (l'heure va huit fois plus vite), au curseur d'heure du menu debug.

## Interface

```gdscript
func _init(world_seed: int, dome: ShaderMaterial, light: RefCounted) -> void
func follow(day: int, hour: float) -> void        ## une image, appelé à la fin de `open_light.apply`
static func moon_age(world_seed: int, day: int) -> float      ## 0 nouvelle, 0,5 pleine
static func moon_way(age: float, hour: float) -> Vector3      ## vers la lune
static func moon_share(age: float) -> float                   ## part de lumière, 0 à 1
```

- Il n'écrit un réglage que s'il change. `open_lakes.gd` recopie déjà ceux du ciel vers les lacs : rien à y faire.
- **C'est la lumière qui l'appelle**, à la fin de `open_light.apply(heure)`, par deux champs : `sky` (null par défaut) et `day` (1 par défaut). Une caméra de tournage qui arrête le monde et appelle seulement `_light.apply(heure)` a donc aussi sa nuit. La rive a sa propre lumière (`shore/day_light.gd`), sans ces champs : elle ne change pas.
- **À `dir-technique`** (`open_world.gd`) : créer le nœud après `_light`, le poser dans `_light.sky`, et tenir `_light.day` à jour juste avant `_light.apply`. Le jour vient de `_life`, 1 sans partie. Noms à garder, les caméras s'en servent : `_light.apply`, `_light.night`, `_light._seen`, `_sea.follow`.

## Étape 1. Allumer la nuit

- Poser sur le ciel `night` (`_light.night`), `night_gain` (`1 / background_energy_multiplier`) et `moon_dir` (celle de `day_light.gd`), comme `shore/night_sky.gd:43-55`.
- **Cela ne suffit pas** : au milieu du crépuscule, la moitié du ciel de jour reste visible, avec ses nuages cuits pour un soleil à 14°. Ajouter dans `sky_cover` deux réglages, à 1 par défaut, donc la rive ne bouge pas : `cloud_day` (vec3) pour les parties éclairées des nuages, `cloud_shade` (un gris) pour leurs parties à l'ombre. Les deux **s'additionnent** : jusqu'à une clarté de 0,45, celle d'un nuage cuit à l'ombre, la lumière vient du ciel et suit `cloud_shade` ; ce qui dépasse vient du soleil et suit `cloud_day`. Un mélange simple rendrait à −1,8° le côté à l'ombre plus clair que le côté éclairé. Avec le seul `cloud_day`, le côté à l'ombre vire au brun (`images/calcul-avant-apres.jpg`, première ligne, à droite). Valeurs de départ, calculées avec l'atmosphère du jeu (`essai/ciel.py`) :

| Soleil | 14° et plus | 10,6° | 5° | 3° | 1,8° | 0,6° | −0,6° | −1,8° et moins |
|---|---|---|---|---|---|---|---|---|
| rouge | 1 | 0,95 | 0,78 | 0,66 | 0,54 | 0,39 | 0,19 | 0,005 |
| vert | 1 | 0,88 | 0,56 | 0,37 | 0,24 | 0,11 | 0,03 | 0,004 |
| bleu | 1 | 0,80 | 0,33 | 0,15 | 0,07 | 0,03 | 0,014 | 0,007 |
| `cloud_shade` | 1 | 0,91 | 0,68 | 0,54 | 0,42 | 0,28 | 0,13 | 0,04 |

  Il continue de descendre : 0,012 à −3°, 0 à −6°. Il éteint aussi la voûte grise du ciel couvert (`wx_cloud`).
- **Le sol du crépuscule.** Les nuages restés blancs l'éclairaient par la carte d'ambiance ; éteints, il tombe au noir entre le soleil et la lune. `dusk_air`, l'air de nuit de `day_light.gd`, entre donc dans cette carte seule (`sky.gdshader`, 0 par défaut). À h = 1,4 et 2,8, le bas de l'image n'est pas plus noir que dans le témoin, et il s'assombrit sans creux de 1,15 à 1,6.
- **Pas d'étoile avant −2°** : `star_light` (1 par défaut) monte de 0 à −2° à 1 à −6°. L'étape 3 le remplacera par une limite de magnitude.
- **Étape 1 bis**, d'après le `juge` (6/10) :
  - une colline du fond n'est jamais plus claire que le ciel derrière elle de h = 1,25 à 1,6 et à l'aube, et ne fait que s'assombrir : `far_share`, et une brume qui ne lit plus la carte du ciel au crépuscule ;
  - un nuage du jour cache les étoiles et la lune (`cloud_hides`, 0 par défaut) ;
  - à l'aube, le liseré cuit perd son rouge du côté du couchant avant le lever, et la teinte vient du vrai soleil (`cloud_turn`, nul par défaut) ; le relief cuit reste : au moins 50 % de l'écart clair-sombre d'un gros nuage à h = 2,8, 80 % à 2,85 et après. Rééclairage : spec 036.

- Vérifier ce qui se réveille avec `night` : étalonnage (`grade.gd:83`), mise au point (`landscape_proof.gd:525`), chemin de lune (`glint_gain`).
- **Preuve** : `open_sky_proof.gd` sans fenêtre (règles 2, 3 et 10 sur des heures écrites) ; une fenêtre, cinq heures, deux regards (couchant, lune), au lac et en prairie, avec le témoin ; `juge`.

## Étape 2. La lune

- **Phase** : un cycle de huit nuits. Âge de la première nuit tiré de la graine entre 0,40 et 0,50 (gibbeuse à pleine), puis + 1/8 par jour. Sur huit nuits, deux ou trois presque sans lune : ce sont les plus belles pour les étoiles.
- **Trajet** : autour d'un axe incliné, 55° au plus haut. Angle depuis ce plus haut, à l'heure `u = (h − 1) / 2` : `H = 180° × (1 − 2 × âge) + 45° × (2u − 1)`, ramené entre −180 et 180°. La pleine lune traverse le haut du ciel, le premier quartier se couche au milieu de la nuit, le dernier s'y lève. Vitesse : 0,43° par seconde, celle du soleil du jeu.
- **Disque** : 1,5° au lieu de 2,4 (la vraie : 0,5). Phase calculée sur une boule éclairée, mers gardées, lumière cendrée à 2 %, teinte orangée sous 10° de hauteur.
- **Lampe** : `open_light._way` détourne déjà la direction de la lune (`open_light.gd:42`) ; y rendre `moon_way`, puis multiplier l'énergie par `moon_share`, adoucie : 0,45 à la demi-lune, quand la vraie donne moins de 0,1. Nulle sous 2° de hauteur, en fondu.
- **Nuages et fond** : `night_sky` les éclaire comme sous une pleine lune. Tout multiplier par un réglage `moon_light` : à 0, nuages presque noirs, fond sombre, Voie lactée entière. Avec lune, éclaircir moins les nuages au-delà de 20° d'elle : les photos les montrent noirs, le shader les laisse gris-bleu partout.
- **Nuages, écrit** : `cloud_moon` (0 par défaut) les rend opaques ; la voûte cuite est relue cinq fois vers la lune, bord clair et cœur sombre. Un bord reste sous 3,5 fois le ciel à côté de lui.
- **Lot 2, d'après le `juge` (7,5/10)** : l'aube monte à vitesse constante et le ciel la suit par pas de 0,04° au lieu de 0,6 ; `NEED` relevé de h = 1,4 à 1,6 pour le dessous des arbres, sans remonter les collines du calcul. Le liseré vers le couchant à h = 2,8 est dans la forme cuite : spec 036.
- La règle 5 se juge au crépuscule pour une lune croissante, à l'aube pour une décroissante : presque pleine, elle a son côté sombre du côté où le soleil passe sous la Terre.
- **Preuve** : règles 2, 5, 6 et 11 sans fenêtre, sur seize nuits et trois graines ; planche des huit phases ; mêmes vues avec et sans lune, dont une bête à 10 m (règle 7) ; `juge`.

## Étape 3. Les étoiles

- Remplacer les deux couches de `wide_stars` par une seule, sur les faces d'un cube : 6 × 64 × 64 cases, une étoile dans 37 %, tenue à 15 % du bord de sa case. Exemple qui tourne : `stars_new` dans `essai/planche.py`.
- Éclat : magnitude `6,5 + 2,1 × log10(u)`, bornée à −1. Limite visible : 6,5 sans lune, 4,5 sous la pleine lune ; 0 à −2° de soleil, puis elle monte avec le soir. Sans cela, des étoiles percent dès le couchant (défaut du calcul, première ligne). Couleur, de l'orangé au bleuté, sur les plus vives seulement.
- Taille : une pastille douce d'au moins un pixel de rendu, éclat total gardé.
- Scintillement selon la hauteur : fort sous 15°, presque nul au-dessus de 40°.
- La graine tourne la voûte et la Voie lactée d'un angle à elle. Pendant la nuit, étoiles et lune tournent du même pas.
- La rive garde les siennes par un réglage : elle ne change pas dans cette spec.
- **D'abord un essai d'une heure** : FSR 2 ne sait pas que ces étoiles bougent. Film de 10 s à la vitesse prévue, caméra fixe puis tournante, en « élevé » et en « moyen ». Traînées ou fourmillement : ralentir de quatre fois les étoiles, pas la lune.
- **Preuve** : décompte de la règle 8 par `essai/etoiles.py` ; règle 9 sur les images ; deux graines, deux ciels ; `juge`.

## Étape 4. La mer

- `open_sea.gdshader` reflète un ciel sans nuages, sans nuit et sans la baisse d'énergie du soir. Mettre en commun le `sky_seen` des lacs dans un `.gdshaderinc` et l'y appeler, étoiles éteintes au-delà de 200 m.
- **Preuve** : la plage aux cinq heures, avec le témoin ; un lac et la mer dans la même image si un lieu le permet ; `juge`.

## Ce que cette spec attend des autres

- **Nuages qui avancent** ([spec 036](036-nuages-qui-avancent.md)) : que `dome_at` garde son nom et rende lumière et transmission ; étoiles et lune passent derrière. Quand sa voûte sera rééclairée par `light(at_ms)`, `cloud_day` et `cloud_shade` reviennent à 1, et `light` rend la lune (`moon_way`, `moon_share`) après −2,5°. Ses nuages fixes suffisent d'ici là. Les deux lots écrivent `night_sky.gdshaderinc` : **pas de front**. L'étape 1 d'ici passe la première : elle est petite et corrige ce qui se voit.
- **Météo** (spec 028) : elle posera les mêmes `wx_cloud` et `wx_fog`, déjà lus ici. Ciel couvert : ni étoiles ni disque, lampe voilée comme aujourd'hui (`MOON_VEILED`). Rien d'autre à prévoir.

## Hors périmètre

Mouvement des nuages ; aurore, étoiles filantes, bolides et leurs sons (ils viendront avec la météo : `night_sky.gd` a déjà tout, mais dépend de la rive) ; planètes, éclipses, lune visible le jour ; latitude et saisons ; lumière plus forte des yeux ou de la peau la nuit ; toute règle liée à la lune ; la rive et le globe ; carte d'environnement refaite pour la nuit.

## Preuves de fin

- `--night-sky=off --sea-sky=off --far-sea=off` rend l'image de référence, nuages mis à part (voir « Témoin commun ») ; `shore-check` PASS, aucune image de la rive ne change.
- Film de 40 s en « élevé », de h = 0,95 à 2,2, au bord d'un lac, en marchant ; un autre sans lune. `juge` dessus.
- Page `docs/systemes/nuit-du-monde-ouvert.md` : réglages, formules, limites. Chiffres du réel dans `docs/references/`. Décision provisoire notée.
- Un lot de nuit n'est prouvé que par la ronde.
- Coût : pas mesuré ici (décision 119). Estimation : 0,1 à 0,4 ms pour le ciel, 1 ms de plus au pire devant un lac plein cadre. Repli si le lac dépasse : y couper la Voie lactée et ses trois bruits, invisibles dans une eau ridée.
