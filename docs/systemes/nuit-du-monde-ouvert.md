# La nuit du monde ouvert

[Spec 037](../specs/037-nuit-du-monde-ouvert.md), décision 201. Fait : allumer la nuit (étape 1), la lune (2) et le reflet du ciel dans la mer (4, `open_sea.gdshader`). Restent les étoiles (3).

## Ce qu'il fait

- Le ciel de nuit était déjà dans le shader affiché (`landscape/shaders/night_sky.gdshaderinc`) : étoiles, Voie lactée, lune, nuages de nuit. `weather/open_sky.gd` l'allume. Il ne dessine rien : il pose dix-neuf réglages sur le ciel et quatre réglages communs à tous les shaders (`leaf_sky`, `leaf_dull`, `moon_gaps`, `moon_torn`), et seulement quand ils changent.
- **Les nuages s'éteignent avec le soleil.** Ils sont cuits une fois au chargement, pour un soleil à 14° ; sans rien faire, ils restaient blancs toute la nuit.
- **Les lacs suivent seuls** : `open_lakes.gd` recopie les réglages du ciel vers leur matière.
- **C'est la lumière qui appelle le ciel**, à la fin de `open_light.apply(heure)`. Toute scène qui pose l'heure par là (jeu, menu debug, caméra de tournage) a donc sa nuit.
- Affichage seulement : aucune règle de jeu ne lit la lune ni les étoiles. Même jour, même heure, même lieu : mêmes réglages, au bit près. Le lieu compte par le couvert des arbres autour du joueur, une fois la nuit venue.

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
| `cloud_dusk` | le soir, vers le soleil, à plat ; sa longueur dit la part de la teinte du crépuscule sur le côté des nuages à l'ombre, dos au couchant : 1 sous 2° de soleil, 0 à 7°, à l'aube et sur la rive |
| `cloud_turn` | vers le vrai soleil, à plat ; sa longueur dit la part des nuages teintée d'après lui, et non d'après la cuisson : 0 le soir et de jour, 1 juste avant le lever |
| `cloud_hides` | 1 : un nuage du jour cache les étoiles et la lune derrière lui ; 0 (la rive) : il n'en cache qu'une part |
| `star_light` | éclat des étoiles : 0 tant que le soleil est à −2° ou plus, 1 à −6° ; la Voie lactée, plus pâle, vient après |
| `star_air` | 1 : l'air mange les étoiles et la Voie lactée près de l'horizon ; 0 (la rive) : elles y descendent entières |
| `low_sky` | part du remplissage du ciel bas loin du soleil, plus bas ; 0 au-dessus de 7° de soleil, en pleine nuit et sur la rive |
| `dusk_belt` | la ceinture de Vénus, dos au soleil bas : part, hauteur de l'ombre de la Terre (sinus), force de l'ombre, force du rose ; nul au-dessus de 11° de soleil, en pleine nuit et sur la rive |
| `dusk_air` | l'air de nuit de la lumière (`NIGHT_AIR` × `NIGHT_POWER`), selon `night`, dans la carte d'ambiance seulement |

**Le mélange de `cloud_day` et `cloud_shade`** (`sky_cover`). Un nuage cuit à l'ombre a une clarté d'environ 0,45 (`CLOUD_SHADED`, mesurée sur la cuisson refaite) ; au soleil, de 1 à 5. Jusqu'à 0,45, la lumière vient du ciel et suit `cloud_shade` ; ce qui dépasse vient du soleil et suit `cloud_day`. Les deux s'ajoutent : le côté au soleil ne passe jamais sous le côté à l'ombre. À 1, leur valeur par défaut, le shader rend le nuage cuit tel quel : la rive, qui ne les écrit pas, ne change pas.

`SHADE` descend plus vite que la table de départ de la spec sous 2° de soleil (0,04 au lieu de 0,10 à −1,8°), puis tombe à zéro à −6° : sinon les nuages restaient plus clairs que le ciel du crépuscule.

**Le sol du crépuscule** (`dusk_air`). Avant, les nuages restés blancs éclairaient le sol toute la nuit, par la carte d'ambiance du ciel. Une fois éteints, le sol tombait au noir entre le soleil et la lune (h = 1,4 et 2,8) : l'éclairage global ne lit l'ambiance que dans cette carte. L'air de nuit y entre donc dès que le soir tombe et y reste toute la nuit. L'éclairage global aussi (`open_light._set_bounce`) : la rive le coupe à `night` = 0,85, mais lui seul cache l'ambiance sous les arbres. Coupé, elle entrait partout et les troncs luisaient en bleu. On ne le voit pas dans le ciel. Deux réglages calés en jeu :

- `HELD` : le moteur met l'énergie du fond dans la carte du ciel, puis l'éclairage global multiplie la carte par elle une seconde fois. L'air de nuit baissait donc avec son carré : à 0,075, le quart de ce que `NEED` voulait, et un premier plan noir sans lune (vu le 27/12). Elle ne descend plus sous 0,275, celle de h = 1,5 ; `night_gain` en défait l'effet sur le ciel qu'on voit. À découvert sous la lune, elle descend jusqu'à 0,095 (`MOONLIT`) : la lampe éclaire et les ombres restent profondes. À 0,075, l'air était deux fois plus fort sans lune qu'avec elle, et 3,7 fois plus en entrant dans un bois ; il l'est de 1,5 et 2,9 fois. Resserrer davantage éclaircirait de plus de 5 % les prairies sous la lune. La lisière va de 0,2 à 0,85 de couvert (`COVER_FROM`, `COVER_FULL`), à pas égaux en rapport. Ces chiffres ne comptent pas les couronnes, qui cachent une part de la carte sous les arbres. Un corps à qui le monde ne donne pas la nuit la lit sur cette énergie (`creature.gd`), donc 0,8 au lieu de 1 loin de la lune : sa peau mouillée brille trop ;
- `NEED` : à cause de ce double compte, il en faut de 1,7 (h = 1,25) à 3,1 fois plus (1,5), presque rien de plus au couchant, sinon le sol perd son or. De h = 1,4 à 1,6, relevé d'un cinquième au lot 2 pour le dessous des arbres (la moitié de l'image y était noire) : en prairie, mesuré, un tiers de plus donne 4 L* au sol et 2 à une colline proche ; `FAR` baisse d'autant. La table suit ce que l'œil attend : le sol ne fait que s'assombrir jusqu'à la lune ;
- `FAR` : ce que donne la couleur d'ambiance, par `far_share`. L'éclairage global ne porte qu'à 128 m : elle éclaire donc les collines, et tout le reste aux réglages vidéo qui n'en ont pas. Plafonnée (`UNDER`) quand le joueur est à couvert (`open_shade.canopy_at`, moyenne de neuf points), car rien ne la cache alors.
- `MOONLESS` : sans lune, l'air de nuit tombe de moitié à découvert, d'un dixième sous les arbres (`UNDER_MOONLESS`), où la lune entrait peu. En prise, le sol était aussi clair sans elle. Sans éclairage global, la couleur d'ambiance est seule à éclairer : à découvert, elle garde ses 1,66 d'avant ce ciel (`MOONLESS_FLAT`, règle 7 de la spec) ;
- `DAWN_KEEP` : à l'aube, l'air de nuit s'en va moins vite qu'il n'est venu, sinon le sol baisse d'un sixième entre h = 2,74 et 2,80, avant que le soleil n'éclaire. Le soir ne change pas. Elle ne touche que l'air de nuit et la couleur d'ambiance : le moteur multiplie la part du ciel de jour par l'énergie du fond, pas par `ambient_light_energy`.

**L'étalonnage lit le soleil du ciel** (`grade.gd`, `sky_sun`). Il lisait la lampe, qui devient lune à −2,5° : le soleil bas y paraissait soudain haut, et toute l'image faisait un cran de 6 % (h = 1,46 et 2,74). La lampe, elle, est éteinte à cet instant. Sur la rive, et avec `--night-sky=off`, il lit encore la lampe.

L'air n'entre qu'en haut de la voûte de la carte (à partir de 12° de haut, entier à 33°).

**La brume du crépuscule.** `fog_aerial_perspective` donne à la brume de distance la couleur de cette même carte, mais dans une version d'autant plus floue que l'objet est près : à un kilomètre, c'est presque la moyenne de la voûte, donc l'air de nuit, que l'énergie du fond ne baisse pas. Les collines luisaient en bleu, deux fois plus claires que le ciel. De `night` = 0,12 à 0,32 (soleil de +1,7° à +0,2°), la brume cesse de lire la carte et garde sa propre couleur, à une clarté (`HAZE`, par part de nuit) sous celle du ciel à l'horizon. Le passage se faisait de 0,35 à 0,47 : entre −0,7° et +1°, la brume valait jusqu'à trois fois le ciel opposé au soleil, et la mer au loin y faisait une bande rose. Le soir, elle baisse moins vite qu'à l'aube (`HAZE_DUSK`) : l'air de nuit monte sur les pentes pendant qu'elle s'en va, et une colline s'assombrissait jusqu'à h = 1,33 pour s'éclaircir de 11 % ensuite. Soleil au-dessus de 1,8°, rien ne change. La vue sous l'eau pose sa brume après, et rend celle-ci en sortant.

**Le bas du ciel loin du soleil** (`low_sky`, dans `sky_baked.gdshaderinc`, lu par le ciel, les lacs et la mer). Le calcul du ciel ne suit qu'un rebond de la lumière. À l'opposé d'un soleil au ras de l'horizon, l'ombre de la Terre y éteignait le ciel de moitié entre 4° de haut et l'horizon : rouge sombre, puis bleu nuit par le fond de nuit. En vrai, cette ombre existe (une bande terne sous le rose, dans les minutes qui entourent le lever), mais l'air éclairé au-dessus la remplit presque. Sous 7° de haut et à plus de 18° du soleil (entier à 57°), le ciel reprend donc jusqu'à 80 % de celui de 7,5° : la baisse passe de 60 % à 11 % au plus. Nul au-dessus de 7° de soleil et en pleine nuit. Du côté du soleil, le bas du ciel était déjà le plus clair : rien n'y change. Sur la rive, l'uniforme reste à 0.

**Dos au soleil bas** (`dusk_belt`, `belt_air` dans `sky_baked.gdshaderinc`), à l'aube et le soir. Avec un seul rebond, le ciel opposé au soleil était aussi orange que le vrai couchant : on croyait que le soleil se levait là. En vrai, c'est la ceinture de Vénus : une bande rougeâtre au-dessus de l'horizon opposé au soleil, et sous elle un segment gris-bleu, l'ombre de la Terre (R. L. Lee, « Measuring and modeling twilight's Belt of Venus », Applied Optics 54, B194, 2015, [résumé](https://pubmed.ncbi.nlm.nih.gov/25967826)). Son rose vient de la lumière rougie du soleil mêlée au bleu diffusé, et la bande sombre monte quand le soleil s'enfonce (L. Cowley, [Atmospheric Optics](https://www.atoptics.org.uk/fz584.htm)). Le shader change donc la couleur du ciel, jamais sa clarté : le bas du ciel ne creuse pas. De bas en haut : gris-bleu, rose pâle, puis bleu vers 20°. Le bord de l'ombre vient de la géométrie : 1,5° de haut quand le soleil est à l'horizon, 2,7° quand il est à −1°, 5° environ à −2° ; elle s'efface entre −0,2° et 1,4°, puis le rose pâlit. Rien ne change à moins de 70° du soleil. La carte qui éclaire le sol garde l'ancien ciel : la lumière du paysage ne bouge pas.

**Les feuillages la nuit** (`leaf_sky`, lu par `leaf_glow` dans `cloud_light.gdshaderinc`). La part du ciel qui traverse une feuille était une lumière fixe, la même à midi et à minuit : elle faisait les deux tiers de la clarté d'une fougère, d'où des feuillages vert-jaune qui luisaient sur un sol noir. De `night` = 0 à 0,5, elle perd 60 % de sa couleur, et d'autant plus de clarté que la feuille est claire : il en reste un tiers sur une fougère, deux tiers sur une couronne sombre, pour ne pas noircir le fond du bois. Arbres proches et lointains lisent la même fonction. De jour et sur la rive, (1, 1, 1, 0) : rien ne change.

Cela ne suffisait pas : le reste de l'éclat des fougères vient de l'air de nuit sur leur couleur claire. De `night` = 0,5 à 0,85, donc après le crépuscule, les feuilles elles-mêmes (`leaf_dull`, `night_limb`) perdent 65 % de leur teinte, vers un gris chaud que l'air bleu rend neutre, et d'autant plus de clarté qu'elles sont claires : moitié moins pour une fougère, rien pour une couronne sombre. L'herbe perd 30 % de sa teinte et garde sa clarté.

La mousse des troncs, du bois mort et des pierres passe par la même fonction (80 % de sa teinte) : ce n'est pas une feuille, elle est peinte sur l'écorce, et restait seule vert vif au pied d'un arbre devenu gris.

**L'éclat rasant** (`glint_kept`, `cloud_light.gdshaderinc` ; sol et herbe du monde ouvert). Face à une lune basse, le sol et l'herbe renvoient sa lumière comme un miroir. De près, brins et grains se cachent l'un l'autre ; de loin, la matière n'est plus qu'un plan lisse, et cet éclat valait dix à trente fois sa couleur : la rive du fond paraissait enneigée. Il est maintenant plafonné, à 0,05 pour une lumière de 1, entre 25 et 70 m de l'œil, et selon la lune : entier quand elle est en face et sous 25°, nul au-dessus de 40°. Il dépend de `leaf_dull` : ni le jour, ni le crépuscule, ni l'aube ne changent. La prairie sous la pleine lune (47° de haut à h = 2,2) non plus. Le chemin de lune sur l'eau n'y passe pas.

**Les taches de lune** (`moon_gaps`, `moon_gap`). Les couronnes dessinées sont plus pleines que les vraies : à l'ombre d'un bois, il n'arrivait rien de la lampe. Sous un couvert, une fois la nuit faite, 12 % de la surface à l'ombre reçoit 80 % (`GAPS`) de la lumière de la lune, par taches de 1 à 2 m² le plus souvent, quatre pour 100 m², plus quelques miettes autour : sol, troncs, rochers. Leur bord est déchiré par un bruit de 26 cm (`moon_torn`, 0,2) ; lisse, il dessinait des ovales. La part de 12 % n'en change pas (calculée sur 9 hectares). Les corps n'en reçoivent pas (voir « Limites »). Les feuilles n'en prennent que 35 %, sinon une fougère y luirait. L'ambiance ne bouge pas. Les taches sont fixes, et sans lune la lampe est éteinte : il n'y en a pas. Aucune sous le toit du gîte (`moon_roof`, posé par `world/open_den.gd` : 2,6 m autour du centre, jusqu'au-dessus du toit) : la règle pose des gîtes en forêt, et l'ombre y vient des parois, pas des arbres. Leur bruit (`moon_noise`) revient tous les 1 536 m, comme l'origine du monde : sol, troncs, rochers et parois lisent le même dessin, et rien ne saute au recentrage.

**Le dessous des nuages le soir** (`cloud_dusk`, `DUSK_SHADE` dans `night_sky.gdshaderinc`). Le côté à l'ombre gardait la teinte de sa cuisson, celle d'un ciel de jour (0,30, 0,35, 0,39) ; à côté des sommets orange, il virait au bleu-vert (58, 68, 78 à l'écran). Sur de vraies photos au coucher, l'ombre d'un cumulus éclairé en orange est un gris chaud ou un peu mauve, où le vert ne dépasse pas le rouge : (75, 58, 54) et (97, 66, 54) au Paraná, (59, 53, 56) et (62, 60, 59) à Brisbane (Wikimedia Commons, CC0 : [Paraná, 29/08/2026](https://commons.wikimedia.org/wiki/File:Cumulus_at_sunset,_Paran%C3%A1,_2026-08-29_(1).jpg), [Meeandah](https://commons.wikimedia.org/wiki/File:Cumulus_congestus_at_sunset_101_Sugarmill_Rd_Meeandah_P1250950.jpg) ; moyennes de zones lues dans l'image, balance des blancs de l'appareil inconnue). Par le calcul, on passe de (53, 65, 81) à (65, 62, 73) à h = 1,25, à clarté égale. Le soir seulement, et dos au couchant seulement : vers lui (moins de 69°), rien ne change. Le ciel, les lacs et la mer lisent le même réglage ; la cuisson des nuages (`glsl_clouds.gd`) et leurs ombres au sol (`cloud_light.gdshaderinc`) n'y touchent pas.

**Les nuages de l'aube** (`cloud_turn`). Avec les [voûtes en marche](nuages.md), la cuisson suit le vrai soleil et ce réglage ne sert plus. Ce qui suit vaut pour la voûte fixe (`--clouds=still`). Ils y sont cuits pour un soleil au cap 56°, celui du couchant ; il se lève à 208°. Vers h = 2,8, leur liseré rouge entourait donc un point vide. Avant le lever, quand le soleil est à plus de 30° de ce cap (entier à 90°), le shader garde le relief cuit et ne corrige que la teinte : la part de soleil est adoucie (0,7) et presque grise à l'opposé, chaude vers le vrai soleil, avec un voile rouge de ce côté ; les dessous restent froids. De −0,6° à 1,6° de haut, il revient à la cuisson telle quelle : à h = 2,85, le relief compte plus que le côté du liseré. Preuve : l'écart clair-sombre d'un gros nuage garde au moins 50 % à h = 2,8 et 80 % à partir de 2,85. Le vrai rééclairage est dans la [spec 036](../specs/036-nuages-qui-avancent.md).

**L'aube étalée** (`open_light.height_at`). Le ciel ne se refaisait que tous les 0,6° de soleil : près de l'horizon, il sautait de 14 niveaux sur 255 d'une image à l'autre. Sous 9° de haut, le pas est de 0,04° (`LOW_STEP`). Et le soleil montait au plus vite juste à l'horizon : il quitte maintenant son plus bas plus tôt (h = 2,39) et monte à vitesse constante, celle du matin qui suit (`DAWN_PACE`, 0,19° par seconde). De −0,8° à 1,4° : 11,6 s au lieu de 7,5. Le soir a le même pas fin, sa course ne change pas.

## La lune

- **Âge** (`moon_age`) : 0 nouvelle, 0,5 pleine. Entre 0,40 et 0,50 la première nuit, selon la graine, puis un huitième de plus par jour. Deux ou trois nuits sur huit sont presque sans lune.
- **Trajet** (`moon_way`) : un grand cercle, au plus haut à 55°, au cap où le soleil est à midi ; 90° par nuit. Pleine, elle est haute toute la nuit ; au premier quartier elle se couche au milieu de la nuit, au dernier elle s'y lève.
- **Phase** : une boule éclairée depuis `moon_sun`, qui tourne sur le même cercle en avance de l'âge. Le côté éclairé est donc toujours du bon côté. Le reste garde 2 % de clarté (lumière cendrée).
- **Lampe** : `open_light._way` rend `moon_way`, et l'énergie de la lune est multipliée par `moon_light` : part éclairée (0,45 à la moitié) × fondu de 2° à 9° de haut. Nulle sous l'horizon.
- **Changement de jour** : elle vieillit d'un coup à h = 0, quand `night` vaut 0 ; rien ne se voit.

**Les nuages de nuit** (`moonlit_cloud`). La voûte cuite est relue cinq fois de proche en proche vers la lune : ce qu'il y a de nuage en chemin dit l'ombre. Le bord tourné vers elle s'éclaire, le cœur reste plus sombre que le ciel. Le détail des bourgeons vient de la cuisson, affaibli là où le nuage cache la lune. Sans lune : 0,42 fois le ciel derrière, une découpe noire, et les prises ne sont pas faites.

**L'aube étalée** (`open_light.height_at`). Le ciel ne se refaisait que tous les 0,6° de soleil : près de l'horizon, il sautait de 14 niveaux sur 255 d'une image à l'autre. Sous 9° de haut, le pas est de 0,04° (`LOW_STEP`). Et le soleil montait au plus vite juste à l'horizon : il quitte maintenant son plus bas plus tôt (h = 2,39) et monte à vitesse constante, celle du matin qui suit (`DAWN_PACE`, 0,19° par seconde). De −0,8° à 1,4° : 11,6 s au lieu de 7,5. Le soir a le même pas fin, sa course ne change pas.

## La lune

- **Âge** (`moon_age`) : 0 nouvelle, 0,5 pleine. Entre 0,40 et 0,50 la première nuit, selon la graine, puis un huitième de plus par jour. Deux ou trois nuits sur huit sont presque sans lune.
- **Trajet** (`moon_way`) : un grand cercle, au plus haut à 55°, au cap où le soleil est à midi ; 90° par nuit. Pleine, elle est haute toute la nuit ; au premier quartier elle se couche au milieu de la nuit, au dernier elle s'y lève.
- **Phase** : une boule éclairée depuis `moon_sun`, qui tourne sur le même cercle en avance de l'âge. Le côté éclairé est donc toujours du bon côté. Le reste garde 2 % de clarté (lumière cendrée).
- **Lampe** : `open_light._way` rend `moon_way`, et l'énergie de la lune est multipliée par `moon_light` : part éclairée (0,45 à la moitié) × fondu de 2° à 9° de haut. Nulle sous l'horizon.
- **Changement de jour** : elle vieillit d'un coup à h = 0, quand `night` vaut 0 ; rien ne se voit.

**Les nuages de nuit** (`moonlit_cloud`). La voûte cuite est relue cinq fois de proche en proche vers la lune : ce qu'il y a de nuage en chemin dit l'ombre. Le bord tourné vers elle s'éclaire, le cœur reste plus sombre que le ciel. Le détail des bourgeons vient de la cuisson, affaibli là où le nuage cache la lune. Sans lune : 0,42 fois le ciel derrière, une découpe noire, et les prises ne sont pas faites.

La voûte grise du ciel couvert (`wx_cloud`) suit aussi `cloud_shade` : un ciel couvert n'est pas blanc la nuit. Les gouttes de pluie prennent la couleur de l'air de nuit, jamais plus claires ([pluie-du-monde-ouvert.md](pluie-du-monde-ouvert.md)).

## Ce qui se réveille avec `night`

Ces trois-là lisaient déjà `night` sur le ciel, et se croyaient de jour :

- **étalonnage** (`landscape/grade.gd`) : plus de reflets d'objectif autour de la lune, plus de teinte ni de relevé des ombres de jour, moitié moins de grain ;
- **mise au point** (`landscape/lens.gd`) : le flou de fond perd 85 %, les étoiles restent des points ;
- **chemin de lune** sur l'eau (`glint_gain`) : 0,55, comme sur la rive.

## Lancer et vérifier

| Besoin | Commande |
|---|---|
| Le jeu, sans le ciel de nuit (proche de l'image d'avant) | `-- --world=open --night-sky=off --sea-sky=off --far-sea=off` : `--night-sky=off` seul laisse le nouveau reflet du ciel dans la mer, et la mer jusqu'à l'horizon. Les nuages sont fixes par défaut, mais l'ancienne voûte n'est plus accessible dans le monde ouvert : la sienne est cuite par `weather/open_clouds_glsl.gd` ([nuages.md](nuages.md)) |
| Changer l'heure en jeu | `--debug`, puis F1, curseur d'heure |
| La lune d'avant, fixe et pleine, et ses nuages gris ; l'aube d'avant | `--moon=off` ; `--dawn=off` (les réglages de clarté du crépuscule, `NEED` et `FAR`, restent les neufs : ce n'est pas l'image d'avant au pixel près) |
| L'éclairage global coupé la nuit, comme sur la rive | `--night-bounce=off` |
| L'énergie du fond qui descend à 0,075 partout, d'où le premier plan noir | `--night-floor=off` |
| Le bas du ciel sombre loin du soleil, et la brume plus claire que lui | `--low-sky=off` |
| Le ciel orange dos au soleil | `--dusk-belt=off` |
| Le dessous des nuages bleu-vert le soir | `--cloud-dusk=off` |
| Les feuillages qui luisent, la mousse verte et l'éclat rasant ; les bois sans taches de lune ; ces taches au bord lisse | `--leaf-sky=off` ; `--moon-gaps=off` ; `--moon-torn=off` |
| Le trou noir dans l'eau proche d'un lac | `--night-water=off` |
| Preuve sans fenêtre | `godot --headless --path godot --script res://weather/open_sky_proof.gd`, verdict `OPEN-SKY: PASS` |

## Limites

- **À h = 1,5, la lune n'éclaire pas encore** : le soleil est à −3° et la lampe ne devient lune qu'entre −2,5° et −7°. Pleine lune et nuit sans lune se ressemblent donc jusque vers h = 1,7, sous les arbres comme ailleurs.
- **Taches de lune** : elles suivent le couvert du joueur. Vu de la prairie, un bois n'en montre pas ; sous un arbre, l'ombre d'un rocher en reçoit aussi. **Les corps n'en reçoivent pas** : leur peau (`creature/shaders/skin.gdshader`) garde l'éclairage du moteur, qui ne laisse rien ajouter à l'ombre sans tout réécrire (vernis mouillé, lumière sous la peau).
- **Coût des taches** (non mesuré) : la nuit, en forêt, deux bruits de plus par pixel de sol, de tronc, de rocher et de feuille, même à l'ombre ; un troisième, celui du bord, sur un tiers d'entre eux ; et l'ombre du nuage là où une tache tombe. Au-delà d'une vingtaine de mètres, ce bord est plus fin qu'un pixel et pourrait scintiller en marchant : rien vu sur les troncs dans un film de 3 s, le bord net au sol n'a pas été vu en mouvement. Rien hors des bois ni de jour. L'éclat rasant n'ajoute qu'une distance.
- **À l'aube, le dessous des nuages reste bleu-vert** dos au soleil (68, 90, 107 à h = 2,85) : la même cause que le soir, laissée telle quelle parce que l'aube est acceptée. Pour l'y étendre : retirer `hour > 2.3` dans `open_sky.follow`.
- **Nuages** : avec la voûte fixe (`--clouds=still`), un gros nuage garde des bourgeons modelés par le soleil de la cuisson, ceux qui font face à la lune manquent de volume, et le liseré de l'aube reste du côté du couchant. Les voûtes en marche sont sculptées par le vrai soleil, puis par la lune.
- **Lune parfois cachée** par un gros nuage : avec la voûte fixe, à deux nuits sur huit, toute la nuit. Les croissants (âges 0,2 et 0,8) ne se voient qu'au crépuscule ou juste avant l'aube.
- **Nuit sans lune** : sol à L* 18 en prairie, contre 42 sous la pleine lune ; le corps se détache par ses couleurs plus que par sa clarté.
- **Sous les arbres** (vu en jeu le 27/12, « élevé ») : la clarté ne saute plus d'une heure à l'autre, 17, 19, 19 et 19 sur 255 à h = 1,3, 1,5, 1,6 et 2,2 sous la pleine lune ; 19, 18 et 15 sans lune de h = 1,5 à 2,2. En échange, **la lune n'y change presque rien** : même image avec et sans elle à h = 1,5.
- **Coût** : l'éclairage global tourne la nuit comme le jour (0,2 à 0,4 ms d'après `docs/studio/perf.md`, pas remesuré la nuit).
- **Voie lactée** : elle est basse aux caps 147 et 327 (0 à l'est, 90 au sud), où l'air l'éteint avant l'horizon. Ailleurs, une vue basse n'en montre qu'un coin.
- **Deux petits sauts dans l'aube** : 3 % de clarté sur les versants éclairés, en une image. La lampe, l'ambiance et l'exposition varient sans à-coup, et rien ne saute sans ombres portées : cela vient de l'ombre du soleil rasant, cause exacte inconnue. Le cran de 6 % à h = 2,737 a disparu.
- La lune n'existe que la nuit : pas de lune pâle en plein jour. Sous l'eau, la lumière de lune (`landscape/under_water.gd`) suit son âge et sa hauteur par `moon_light` ; sans ciel de nuit, elle est pleine.
- **Bords en escalier** dans le reflet des rives et des nuages sur les lacs : il vient du lancer de rayon dans l'image (`open_lake.gdshader`), et se traite dans le lot du reflet.
- **Collines** : sous le ciel et de plus en plus sombres de h = 1,3 à 1,5. Restent deux écarts : en pleine nuit, leur roche claire sous la lune dépasse un peu le ciel côté couchant (61 contre 52) ; avant l'aube, de h = 2,74 à 2,77, elles passent de 3 à 14 % au-dessus du ciel opposé au soleil, par le calcul.
- **Creux d'avant l'aube** (h = 2,75) : le sol y est au plus bas. À découvert et sans lune, à h = 2,2, 6 % de l'image est presque noire, contre 31 % avant le plancher de fond (`--night-floor=off`).
- **Le sol vire du brun au bleu-vert** en neuf secondes (h = 1,25 à 1,4) : la lumière du soleil part, l'air de nuit est très bleu.
- Une prise à l'autre, le sol varie de 2 à 3 L* (vent dans l'herbe, éclairage global qui se remplit) : ne pas juger un réglage sur moins que cela.
- **Feuillages vert-bleu sous la lune** : l'air de nuit (`NIGHT_AIR`, dans `shore/day_light.gd`, commun avec la rive) est, une fois rendu linéaire, sept fois plus bleu que rouge. `leaf_sky` et `leaf_dull` le compensent sur les feuilles et l'herbe, pas sur le sol lointain ni sur les plantes de `props/`. Par le calcul, à revoir en jeu.
- **Dos au soleil**, les nuages gardent leur liseré doré devant un ciel devenu rose, et la carte qui éclaire le sol y est encore orange. Par le calcul, à revoir en jeu.
- **Étoiles de la rive** : trop de vives, et les mêmes pour toutes les graines (étape 3).
- **Mer sous la pleine lune** : son corps ne rend plus ce que son miroir prend (`open_sea.gdshader`) ; elle passait devant le ciel en ruban bleu, 1,6 fois plus claire, et serait à 0,84. Par le calcul, à revoir en jeu.
- **Lisière sous la pleine lune** : tout l'air du monde suit le couvert du joueur. En entrant dans un bois, la prairie qu'on voit encore derrière soi s'éclaircit un peu.
- La carte d'environnement du ciel ne connaît ni étoiles ni lune, seulement des nuages éteints et l'air du crépuscule.
- Coût non mesuré (décision 119). Ce que la lune ajoute : cinq lectures de la voûte par pixel de nuage, au ciel et dans les lacs, la nuit et quand la lune est levée ; et deux petites cartes d'atmosphère (128 × 256) refaites à chaque pas de 0,04° près de l'horizon.
