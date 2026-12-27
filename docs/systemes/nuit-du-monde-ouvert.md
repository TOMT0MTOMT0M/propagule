# La nuit du monde ouvert

[Spec 037](../specs/037-nuit-du-monde-ouvert.md), décision 201. Fait : allumer la nuit (étape 1) et la lune (étape 2). Restent les étoiles (3) et la mer (4).

## Ce qu'il fait

- Le ciel de nuit était déjà dans le shader affiché (`landscape/shaders/night_sky.gdshaderinc`) : étoiles, Voie lactée, lune, nuages de nuit. `weather/open_sky.gd` l'allume. Il ne dessine rien : il pose quinze réglages sur le ciel, et seulement quand ils changent.
- **Les nuages s'éteignent avec le soleil.** Ils sont cuits une fois au chargement, pour un soleil à 14° ; sans rien faire, ils restaient blancs toute la nuit.
- **Les lacs suivent seuls** : `open_lakes.gd` recopie les réglages du ciel vers leur matière.
- **C'est la lumière qui appelle le ciel**, à la fin de `open_light.apply(heure)`. Toute scène qui pose l'heure par là (jeu, menu debug, caméra de tournage) a donc sa nuit.
- Affichage seulement : aucune règle de jeu ne lit la lune ni les étoiles. Même jour, même heure : mêmes réglages, au bit près.

| Réglage du ciel | Valeur |
|---|---|
| `night` | `_light.night` : 0 quand le soleil est à 4° et plus, 1 à −6° et moins |
| `night_gain` | 1 / énergie du fond, que la lumière baisse la nuit |
| `moon_dir`, `moon_sun` | vers la lune, la même que la lampe ; d'où le soleil l'éclaire |
| `moon_size`, `moon_tone` | taille du disque (0,625 fois celui de la rive : 1,5°) ; teinte, orangée sous 10° de haut |
| `moon_light` | ce qu'elle éclaire du ciel, des nuages et du sol, de 0 à 1 |
| `milky_light` | éclat de la Voie lactée : la pleine lune en efface 65 % |
| `cloud_moon` | 1 : nuages de nuit opaques, éclairés du côté de la lune ; 0 (la rive) : comme avant |
| `cloud_day` | ce qui reste de la lumière directe sur les nuages, par couleur : table `LIT`, selon la hauteur du soleil |
| `cloud_shade` | ce qui reste de la lumière du ciel sur leurs côtés à l'ombre : table `SHADE` |
| `cloud_turn` | vers le vrai soleil, à plat ; sa longueur dit la part des nuages teintée d'après lui, et non d'après la cuisson : 0 le soir et de jour, 1 juste avant le lever |
| `cloud_hides` | 1 : un nuage du jour cache les étoiles et la lune derrière lui ; 0 (la rive) : il n'en cache qu'une part |
| `star_light` | éclat des étoiles : 0 tant que le soleil est à −2° ou plus, 1 à −6° ; la Voie lactée, plus pâle, vient après |
| `dusk_air` | l'air de nuit de la lumière (`NIGHT_AIR` × `NIGHT_POWER`), selon `night`, dans la carte d'ambiance seulement |

**Le mélange de `cloud_day` et `cloud_shade`** (`sky_cover`). Un nuage cuit à l'ombre a une clarté d'environ 0,45 (`CLOUD_SHADED`, mesurée sur la cuisson refaite) ; au soleil, de 1 à 5. Jusqu'à 0,45, la lumière vient du ciel et suit `cloud_shade` ; ce qui dépasse vient du soleil et suit `cloud_day`. Les deux s'ajoutent : le côté au soleil ne passe jamais sous le côté à l'ombre. À 1, leur valeur par défaut, le shader rend le nuage cuit tel quel : la rive, qui ne les écrit pas, ne change pas.

`SHADE` descend plus vite que la table de départ de la spec sous 2° de soleil (0,04 au lieu de 0,10 à −1,8°), puis tombe à zéro à −6° : sinon les nuages restaient plus clairs que le ciel du crépuscule.

**Le sol du crépuscule** (`dusk_air`). Avant, les nuages restés blancs éclairaient le sol toute la nuit, par la carte d'ambiance du ciel. Une fois éteints, le sol tombait au noir entre le soleil et la lune (h = 1,4 et 2,8) : l'éclairage global ne lit l'ambiance que dans cette carte, et la lumière ne le coupe qu'à `night` = 0,85. L'air de nuit y entre donc dès que le soir tombe, puis s'efface de 0,85 à 1, quand la couleur d'ambiance prend le relais. On ne le voit pas dans le ciel. Deux réglages calés en jeu :

- `NEED` : l'éclairage global perd beaucoup de cet air dans l'herbe et sous les arbres ; il en faut de 1,7 (h = 1,25) à 3,1 fois plus (1,5), presque rien de plus au couchant, sinon le sol perd son or. De h = 1,4 à 1,6, relevé d'un cinquième au lot 2 pour le dessous des arbres (la moitié de l'image y était noire) : en prairie, mesuré, un tiers de plus donne 4 L* au sol et 2 à une colline proche ; `FAR` baisse d'autant. La table suit ce que l'œil attend : le sol ne fait que s'assombrir jusqu'à la lune ;
- `FAR` : ce que donne la couleur d'ambiance, par `far_share`. Tant que l'éclairage global tourne, elle n'éclaire que ce qui est hors de sa portée, les collines ; quand il est coupé (`night` au-dessus de 0,85, puis jusqu'à 0,6 à l'aube), elle éclaire tout le sol : pas trop bas, donc.

L'air n'entre qu'en haut de la voûte de la carte (à partir de 12° de haut, entier à 33°).

**La brume du crépuscule.** `fog_aerial_perspective` donne à la brume de distance la couleur de cette même carte, mais dans une version d'autant plus floue que l'objet est près : à un kilomètre, c'est presque la moyenne de la voûte, donc l'air de nuit, que l'énergie du fond ne baisse pas. Les collines luisaient en bleu, deux fois plus claires que le ciel. De `night` = 0,35 à 0,47, la brume cesse de lire la carte et garde sa propre couleur, à une clarté (`HAZE_DUSK`, puis `HAZE_NIGHT`) sous celle du ciel à l'horizon. De jour et au couchant, rien ne change. La vue sous l'eau pose sa brume après, et rend celle-ci en sortant.

**Les nuages de l'aube** (`cloud_turn`). Ils sont cuits pour un soleil au cap 56°, celui du couchant ; il se lève à 208°. Vers h = 2,8, leur liseré rouge entourait donc un point vide. Avant le lever, quand le soleil est à plus de 30° de ce cap (entier à 90°), le shader garde le relief cuit et ne corrige que la teinte : la part de soleil est adoucie (0,7) et presque grise à l'opposé, chaude vers le vrai soleil, avec un voile rouge de ce côté ; les dessous restent froids. De −0,6° à 1,6° de haut, il revient à la cuisson telle quelle : à h = 2,85, le relief compte plus que le côté du liseré. Preuve : l'écart clair-sombre d'un gros nuage garde au moins 50 % à h = 2,8 et 80 % à partir de 2,85. Le vrai rééclairage est dans la [spec 036](../specs/036-nuages-qui-avancent.md).

**L'aube étalée** (`open_light.height_at`). Le ciel ne se refaisait que tous les 0,6° de soleil : près de l'horizon, il sautait de 14 niveaux sur 255 d'une image à l'autre. Sous 9° de haut, le pas est de 0,04° (`LOW_STEP`). Et le soleil montait au plus vite juste à l'horizon : il quitte maintenant son plus bas plus tôt (h = 2,39) et monte à vitesse constante, celle du matin qui suit (`DAWN_PACE`, 0,19° par seconde). De −0,8° à 1,4° : 11,6 s au lieu de 7,5. Le soir a le même pas fin, sa course ne change pas.

## La lune

- **Âge** (`moon_age`) : 0 nouvelle, 0,5 pleine. Entre 0,40 et 0,50 la première nuit, selon la graine, puis un huitième de plus par jour. Deux ou trois nuits sur huit sont presque sans lune.
- **Trajet** (`moon_way`) : un grand cercle, au plus haut à 55°, au cap où le soleil est à midi ; 90° par nuit. Pleine, elle est haute toute la nuit ; au premier quartier elle se couche au milieu de la nuit, au dernier elle s'y lève.
- **Phase** : une boule éclairée depuis `moon_sun`, qui tourne sur le même cercle en avance de l'âge. Le côté éclairé est donc toujours du bon côté. Le reste garde 2 % de clarté (lumière cendrée).
- **Lampe** : `open_light._way` rend `moon_way`, et l'énergie de la lune est multipliée par `moon_light` : part éclairée (0,45 à la moitié) × fondu de 2° à 9° de haut. Nulle sous l'horizon.
- **Changement de jour** : elle vieillit d'un coup à h = 0, quand `night` vaut 0 ; rien ne se voit.

**Les nuages de nuit** (`moonlit_cloud`). La voûte cuite est relue cinq fois de proche en proche vers la lune : ce qu'il y a de nuage en chemin dit l'ombre. Le bord tourné vers elle s'éclaire, le cœur reste plus sombre que le ciel. Le détail des bourgeons vient de la cuisson, affaibli là où le nuage cache la lune. Sans lune : 0,42 fois le ciel derrière, une découpe noire, et les prises ne sont pas faites.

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
| La lune d'avant, fixe et pleine, et ses nuages gris ; l'aube d'avant | `--moon=off` ; `--dawn=off` (les réglages de clarté du crépuscule, `NEED` et `FAR`, restent les neufs : ce n'est pas l'image d'avant au pixel près) |
| Preuve sans fenêtre | `godot --headless --path godot --script res://weather/open_sky_proof.gd`, verdict `OPEN-SKY: PASS` |

## Limites

- **Nuages** : leur forme cuite n'a pas d'épaisseur. Le bord clair est juste, mais un gros nuage garde des bourgeons modelés par le soleil de la cuisson, et ceux qui font face à la lune, dans le dos du joueur, manquent de volume. Vrai rééclairage : [spec 036](../specs/036-nuages-qui-avancent.md).
- **Lune souvent cachée** : à deux nuits sur huit, elle passe derrière le gros nuage du haut, qui ne bouge pas (spec 036). Les croissants (âges 0,2 et 0,8) ne se voient qu'au crépuscule ou juste avant l'aube.
- **Nuit sans lune** : sol à L* 18 en prairie, contre 42 sous la pleine lune ; le corps se détache par ses couleurs plus que par sa clarté.
- **Sous les arbres** (vu le 27/12) : la pleine nuit y est 1,7 fois plus claire que le crépuscule (30 contre 18 sur 255), avec ou sans lune, et les troncs luisent en bleu : l'ambiance (`FAR`) y entre sans être cachée par les feuillages. À corriger.
- **Un cran dans l'aube** : vers h = 2,737, toute l'image gagne 6 % de clarté d'un coup. À corriger.
- **La mer rougit au crépuscule** : une bande rouge sombre à l'horizon à h = 1,5, faute de nuit dans son reflet (étape 4).
- La lune n'existe que la nuit : pas de lune pâle en plein jour. Sous l'eau, la lumière de lune (`landscape/under_water.gd`) ignore encore son âge.
- **Bords en escalier** dans le reflet des rives et des nuages sur les lacs : il vient du lancer de rayon dans l'image (`open_lake.gdshader`), et se traite dans le lot du reflet.
- **Collines** : sous le ciel et de plus en plus sombres de h = 1,3 à 1,5. Restent deux écarts : au lac, à h = 1,25, la brume mauve du couchant les laisse un peu plus claires que le ciel (77 contre 69, sur 255) ; en pleine nuit, leur roche claire sous la lune dépasse un peu le ciel côté couchant (61 contre 52).
- **Liseré de l'aube du mauvais côté** : la forme cuite le garde vers le couchant, bien dessiné dès h = 2,8 (soleil à −0,8°), et il revient tel que cuit une fois le soleil levé. C'est la forme elle-même : seule la spec 036 le corrigera.
- **Deux creux sombres** : juste avant la lune (h = 1,6) et avant l'aube (2,75), le sol est au plus bas (L* 11 à 14 en prairie, moitié moins sous les arbres du lac). Le corps et le sol se lisent encore en terrain ouvert ; sous un arbre, la moitié du bas de l'image est noire.
- **Le sol vire du brun au bleu-vert** en neuf secondes (h = 1,25 à 1,4) : la lumière du soleil part, l'air de nuit est très bleu.
- Une prise à l'autre, le sol varie de 2 à 3 L* (vent dans l'herbe, éclairage global qui se remplit) : ne pas juger un réglage sur moins que cela.
- **Feuillages vert-bleu très saturés sous la lune**, comme avant ce lot. Cause : l'air de nuit (`NIGHT_AIR`, dans `shore/day_light.gd`, commun avec la rive) est, une fois rendu linéaire, sept fois plus bleu que rouge ; sur un feuillage vert, il ne reste que du bleu-vert. La désaturation de la nuit (35 %) n'y suffit pas.
- **Étoiles de la rive** : trop de vives, et les mêmes pour toutes les graines (étape 3).
- **La mer ne reflète ni la nuit ni les nuages** (étape 4).
- La carte d'environnement du ciel ne connaît ni étoiles ni lune, seulement des nuages éteints et l'air du crépuscule.
- Coût non mesuré (décision 119). Ce que la lune ajoute : cinq lectures de la voûte par pixel de nuage, au ciel et dans les lacs, la nuit et quand la lune est levée ; et deux petites cartes d'atmosphère (128 × 256) refaites à chaque pas de 0,04° près de l'horizon.
