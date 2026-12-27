# La pluie du monde ouvert

État au 27/12/2026. Direction : `dir-monde`. Spec : [028](../specs/028-meteo-du-monde-ouvert.md), étape 2, lot 1. Vue en jeu avec le temps d'essai et jugée le 27/12 : flaques 8, arbres 8, ensemble 7. **Pas encore vus en image** : le premier plan éclairci (`SHUT_GROUND`), le bord des flaques, et la pluie de la vraie règle. La règle (où et quand il pleut) est dans `core_sim::planet::sky` ; ici, on la montre.

## Ce que ça fait

Le ciel se ferme pendant la minute qui précède, la pluie commence par quelques gouttes, se renforce, faiblit et s'arrête. Le sol se mouille, garde ses flaques, puis sèche. Près de l'œil on voit des traits fins ; au loin, un voile inégal que le vent emporte.

| Fichier (`godot/`) | Rôle |
|---|---|
| `world/open_world.gd` | lit la règle deux fois par seconde (`_read_weather`), la fait suivre avant la lumière (`_heed_weather`) |
| `landscape/weather_hook.gd` | `shown` : ce que la règle dit, en réglages d'image ; `follow` : une image de lissage |
| `weather/open_rain.gd` | les gouttes et le voile ; ne tourne pas par temps sec |
| `weather/shaders/open_rain.gdshader`, `open_rain_haze.gdshader` | les gouttes ; le voile |
| `weather/open_rain_proof.gd` | la preuve : une averse entière avec un faux pont |

## D'où vient le temps

- **Vie ouverte** : `WildSim.weather(place)`, trêve du premier matin comprise.
- **Sans vie** (pilotes `--ribbon=`) : `WorldGround.weather(place, jour, horloge)`, au jour et à l'heure que la lumière affiche. Cette heure est figée : le temps aussi. Pour une mesure comparable d'un jour à l'autre, ajouter `--weather=sec`.
- **Pont d'avant**, sans `weather` : le monde reste sec, avec l'ancienne variante du sol.

Le temps se pose **d'un coup** à l'ouverture, après un voyage, et quand l'horloge recule (une mort) ou saute de plus de vingt secondes. Une partie rouverte sous l'averse s'ouvre sous l'averse. Le ciel de la règle peut être prêt un peu après la carte : à l'ouverture, on l'attend trois secondes au plus (`WEATHER_WAIT`). Partout ailleurs il est lissé : 1,5 s pour le ciel et la pluie, 4 s pour le sol, le vent, les flaques. Au gîte, où l'heure va huit fois plus vite, les mêmes durées suffisent.

Le pont est décrit dans [meteo-du-monde.md](meteo-du-monde.md), « Depuis Godot » : un dictionnaire vide veut dire « ciel pas prêt », on garde alors le dernier temps lu. `next_rain` coûte 1,9 ms : `--rain-now` l'appelle une fois par partie, rien d'autre.

**L'image ne dit rien à la vie.** Ce qui est montré ici est lissé, retardé et corrigé pour l'œil : `wx_rain`, `wx_wetness` ou `_weather` ne doivent jamais être recopiés dans la règle. Le corps mouillé viendra à l'étape 5 de la spec 028, en Rust, depuis la règle elle-même.

## Le beau temps ne change rien à l'image

La règle donne toujours des nuages, 32 % en moyenne en pays humide et jusqu'à 70 % sans qu'aucune averse n'approche. Ces petits nuages sont déjà dans la voûte (`nuages.md`) : les compter une seconde fois éteindrait le soleil par beau temps.

- Couverture de **0,70 ou moins** (`VEILED`) : le ciel reste celui du beau temps. Aucun réglage n'est écrit, la lumière n'est pas refaite. 0,70 est la borne du beau temps dans la règle (`fair`) : si elle change, changer les deux.
- De **0,70 à 0,96** (`CLOSED`) : le ciel se ferme, le soleil faiblit, les ombres s'effacent.
- Au-delà : le ciel couvert du temps d'essai « pluie » (`OVERCAST`, 0,92), soleil à 8 %, sans reflet.

**Le soleil se ferme pour de bon** (`world/open_light.gd`, `shut`). `_on_weather` laisse 26 % de la lampe, et `day_light.gd` lui rend chaque image un reflet entier : dans une flaque, une tache blanche. Ici, dès que le ciel se ferme, la lampe perd son reflet (zéro exactement à `wx_cloud` 0,85) et descend à 8 % du beau temps ; l'air du ciel gagne 30 % en échange (`SHUT_AIR`). L'ombre garde sa force : allégée, le jour entrerait sous les arbres. La lune n'est pas touchée.

**Ce que le ciel couvert donne au sol proche** (`SHUT_GROUND`, 1,9, `world/open_light.gd`). `SHUT_AIR` règle l'ambiance du moteur ; or, à moins de 128 m environ, l'éclairage global la remplace et ne la lit pas (`gi.cpp`). Le sol proche restait donc sombre, comme à la tombée du jour. `SHUT_GROUND` multiplie la lumière que rend l'éclairage global (`sdfgi_energy`) : sol, herbe, arbres et corps proches. Le ciel, le voile et les traits ne la lisent pas. Il vaut 1 par beau temps et la nuit : rien n'y change. Sous les arbres il s'éteint, au carré du couvert autour du corps (`covered`, `open_sky.gd`) : 1 sous un couvert plein. Sans éclairage global (petits réglages), il ne fait rien.

| Calculé sur les images jugées (sRVB, 0 à 255) | Avant | Avec 1,9 |
|---|---|---|
| bas de `pluie3-jour` (dernier dixième) | 44 | 66 au plus |
| bas de `pluie3-flaque-2m` (dernier dixième) | 27 | 43 au plus |
| `pluie3-flaque-2m`, part sous 15 | 7,5 % | 2 % environ |
| nuit de pluie | 25 | 25 |
| sous-bois (`pluie2-bois`), couvert compté 0,8 ; 0,6 ; 0,4 | 39 | 40 ; 43 ; 47 |

« Au plus » : le calcul suppose que toute cette lumière vient de l'éclairage global, et ne connaît pas l'étalonnage des couleurs. Le couvert compté au point de vue du sous-bois n'est pas mesuré.

**Une seule couche de nuages** (`rain_layer`, `night_sky.gdshaderinc`). Le voile d'avant ne couvrait que 87 % : le disque du soleil et les cumulus passaient à travers. Avec `rain_lid` (1 dans le monde ouvert, 0 sur la rive), la couche remplace tout : gris moyen à l'horizon, un peu plus clair au zénith, marbrée d'un dixième. La voûte n'est alors plus lue. Lacs et mer reçoivent le même réglage.

Le nombre de petits nuages de la voûte ne suit donc pas encore la règle : un ciel à 5 % et un ciel à 60 % se ressemblent.

## Le sol

Mouillé et flaques viennent de la règle, à une correction près. Une fois l'averse passée, l'eau libre s'égoutte : on montre 60 % du mouillé (`DAMP`), et la totalité dès qu'il pleut (`SOAKING`). En forêt humide, le sol est mouillé presque tout le temps entre deux averses ; il reste ainsi plus sombre qu'au sec, sans luire partout. `wx_wetness` vaut pour le sol, les troncs, les feuilles et l'herbe à la fois.

**Les flaques** (`open_puddle`, `world/shaders/open_ground.gdshaderinc`). Un seul calcul, que `puddle_at` rend au sol et à l'herbe. L'eau tient là où le sol remonte de tous côtés à 1,5 m à la ronde, d'après la carte des hauteurs ; un bruit de quelques centimètres y découpe le bord. Rien passé 5 à 6,5 % de pente, ni au-delà de 90 à 150 m ; presque rien sous un couvert plein, et peu sur la litière, le sable et la plage. Au bord, un film laisse d'abord voir la boue, des mottes de 4 à 11 cm percent (à moins de 40 m), puis vient une bande de boue gorgée, large de 5 à 10 cm et un quart plus sombre que la terre autour. Le fond est brun, et se trouble avec la profondeur. Un brin d'herbe sur cinq sort presque entier de l'eau. La rive garde sa formule.

**Ce qu'une flaque renvoie.** Elles avaient l'air de goudron parce que `SPECULAR` valait 0,28 : le moteur plafonne le reflet rasant à 50 fois le reflet de face, soit ici 63 %. L'eau demande 0,354, où ce plafond disparaît. La cuvette de reflets n'y était pour rien, elle contient bien la couche de pluie : avec 0,28, le calcul retrouve à 20 % près les clartés mesurées sur l'image refusée, sauf la flaque la plus lointaine, 28 % sous le calcul (cause non cherchée). Sous la pluie, le reflet est donc calculé dans le sol (`open_mirror`) : la couleur de `rain_layer`, donnée par `open_sky.gd`, fois le reflet exact de l'eau. Au sec et la nuit, le moteur garde la main, avec le vrai ciel.

| Flaque de l'image (œil à 1,3 m) | Angle | Mesurée | Attendue maintenant | Ciel |
|---|---|---|---|---|
| à 3,0 m | 25° | 0,034 | 0,046 | 0,51 |
| à 4,2 m | 18° | 0,067 | 0,090 | 0,50 |
| à 5,4 m | 14° | 0,090 | 0,135 | 0,49 |
| à 7,1 m | 11° | 0,082 | 0,186 | 0,48 |

Clartés avant la courbe d'image (l'étalonnage des couleurs n'est pas défait). Œil à 2 m : 13 % du ciel à 5 m, 51 % à 15 m, 72 % à 30 m. **Une flaque proche reste donc sombre, et c'est juste** : elle n'approche la clarté du ciel qu'au-delà d'une quinzaine de mètres. Le reflet ne contient ni les arbres ni l'herbe autour.

Part du sol sous l'eau, calculée sur les hauteurs réelles de quatre morceaux de 192 m, avant l'effet des arbres et de la litière (`wx_puddle` 0,85 ; à 1 entre parenthèses) :

| Lieu | Formule de la rive | Flaques du monde ouvert | Largeur médiane, 99 % sous |
|---|---|---|---|
| prairie (39178, 24452) | 54 % | 4,2 % (5,4) | 0,8 m, 2,9 m |
| bois (7001, 16807) | 53 % | 3,6 % (4,2) ; 0,2 % sous un couvert plein | 0,9 m, 2,7 m |
| départ (48408, 27096) | 49 % | 2,3 % (2,7) | 0,9 m, 2,6 m |
| montagne (37204, 6795) | 24 % | 0,6 % (0,7) | 0,7 m, 2,6 m |

**Les ronds** (`rain_dimples`, `weather.gdshaderinc`), dans les flaques et les lacs : 3 à 15 cm de large, un tiers à une demi-seconde, une centaine à la fois par mètre carré. Dans les flaques, deux semis se superposent et la pente est double de celle du second lot, pour se lire à 3 m. Au-delà de 3,5 à 9 m ils passent sous le pixel : l'eau est dépolie à la place.

Le sol prend la **variante entière** en jeu (`open_shader.is_dry`), par temps sec aussi : voir [sol-du-monde.md](sol-du-monde.md).

## Les gouttes

Références : Garg et Nayar, [Photometric Model of a Rain Drop](https://www.cs.columbia.edu/CAVE/publications/pdfs/Garg_TR04.pdf) (2004) ; Microsoft, [RealTimeRain](https://www.microsoft.com/en-us/research/wp-content/uploads/2016/02/RealTimeRain_MSTR.pdf) ; conseils de photographes ([Adobe](https://www.adobe.com/creativecloud/photography/type/rain-photography.html)). Seules les idées en viennent, aucun code.

- **Une goutte rend la lumière de ce qui l'entoure**, sur 165° : claire devant un sous-bois, un peu plus sombre que lui devant un ciel gris. Sa couleur est celle de l'air du paysage (`fog_light_color`, `fog_light_energy`), fois 1,9 de jour, fois 1 la nuit : la nuit, elle n'est jamais plus claire que le lointain.
- **Un trait** : 1,2 à 4 mm de large, le chemin fait en un trentième de seconde, soit 15 à 30 cm. Plus fin qu'un pixel, il en garde un et quart et pâlit, mais deux fois moins vite que sa largeur : un trait en vaut plusieurs, car on dessine bien moins de gouttes qu'il n'en tombe. Les grosses gouttes sont rares et tombent plus vite.
- **En courant**, les traits penchent vers le corps, s'allongent et pâlissent : on voit la goutte par rapport à l'œil.
- **Sous les arbres**, une goutte sur cinq passe un couvert plein (carte du couvert de `open_shade.gd`), jusqu'à 14 m au-dessus du sol de l'œil. **Sous le toit du gîte** et **quand l'œil est sous l'eau** : rien.
- **Trois profondeurs** : une boîte de 14 m, une de 48 m, puis le voile.
- **Le voile** : deux passes plein écran, trois rideaux à 26, 55 et 110 m, plus ou moins serrés selon l'endroit. Chacun ne voile que ce qui est derrière lui, d'après la profondeur de l'image : pas de bord là où il toucherait le sol. Il tient au monde, penche et part avec le vent, et n'a pas de motif répété. S'y ajoute la brume de pluie d'`_on_weather`.

**Le voile et FSR2.** Godot donne à FSR2 l'alpha de l'image comme masque des pixels à ne pas lisser dans le temps (`get_internal_texture_reactive`). Un fondu plein écran y écrirait son opacité partout ; le voile se fait donc en deux dessins qui ne touchent pas l'alpha : il multiplie, puis il ajoute. Ce n'était **pas** la cause des arbres hachurés, comme cette page l'a dit : les mêmes arbres ont les mêmes hachures par temps sec. Elle est dans leur shader, voir [tree_far.md](../monde/arbres/tree_far.md).

**Le piège évité.** `rain.gdshader`, celui de la rive, place ses gouttes à vitesse × TIME : quand le vent change, tout le chemin fait depuis le lancement change d'un coup. Ici, le script cumule le chemin image par image (`_fallen`, `_drift`) et le donne au shader. La rive garde le sien, au vent fixe. `cloud_light.gdshaderinc` a le même défaut pour les ombres des nuages : c'est pourquoi `wx_wind` et `wx_gust` ne suivent pas encore la règle, et le vent de la pluie passe à part (`weather.wind`).

## Options

| Option | Effet |
|---|---|
| `--rain=off` | le monde d'avant : jamais de pluie, sol sec, ni lecture ni gouttes |
| `--weather=pluie` (`sec`, `neige`, `crue`) | temps d'essai figé, la règle se tait ; les gouttes suivent l'essai |
| `--rain-sky=thin` | pour comparer : sous la pluie, le ciel et le soleil d'avant (voile à 87 %, soleil net) |
| `--rain-now` | avance l'heure du ciel pour arriver vingt secondes avant la prochaine averse d'ici ; sans effet s'il pleut déjà, ou s'il n'y en a pas avant deux jours |

## Ce que ça ajoute à chaque image

Compté dans le code, pas mesuré.

- **Par temps sec** : la variante entière du sol (les lectures de `wx_*`, les tests de flaques et de neige) ; deux lectures du pont par seconde ; quatre comparaisons. Aucun dessin, `open_rain.gd` ne tourne pas.
- **Sous la pluie** : jusqu'à 70 000 traits (deux dessins), deux passes plein écran (une lecture de profondeur et trois bruits à trois octaves chacune) ; pour les flaques, cinq hauteurs, trois bruits (cinq à moins de 40 m, près de l'eau) et trois cartes par pixel de sol presque plat et par sommet d'herbe à moins de 150 m, une vingtaine de réglages, une hauteur de sol et un niveau d'eau à la place de l'œil ; plus les ronds dans l'eau et sur le sol, qui existaient déjà.

## Les limites

- **Pour `dir-son`** : pas encore de son de pluie. Lire `land.weather.now.wx_rain` (0 à 1, lissé) et `land.weather.wind` (m/s), signal `land.weather.changed` ; le toit du gîte et l'oreille sous l'eau sont à traiter côté son.
- Pas d'éclats au sol, pas de gouttes sur l'objectif, pas de gouttes qui tombent des feuilles après l'averse.
- La neige, la brume, la glace et l'orage de la règle ne se montrent pas : dans un pays froid, le ciel se ferme et rien ne tombe.
- La règle de la vie ne sait pas qu'il pleut : ni froid, ni soif étanchée. Les empreintes non plus : pas de boue de pluie.
- Le couvert des arbres est une carte à cases de 4 m : le bord d'un bois est flou pour la pluie. Au-delà de 66 m du corps, elle n'est plus sûre ; les gouttes s'arrêtent à 36 m.
- En vol au-dessus de l'eau ou d'un ravin, la hauteur des couronnes est prise au sol sous l'œil.
- Une frange pâle et pointillée borde le groupe d'arbres de droite dans `pluie3-jour` (vers x 1265, y 330). Elle y est aussi au sec : elle vient des silhouettes lointaines (`tree_far.gdshader`), pas de la pluie. Cause non cherchée.
- Sous le toit du gîte, le sol reste sec et sans flaque (pas encore vu en image) ; ce qui y est posé (troncs, feuilles) prend quand même le mouillé du dehors.
- Allocations évitables, laissées : `follow` et `shown` (`weather_hook.gd`) font un dictionnaire par image, `_mirror` (`open_sky.gd`) un tableau.
- L'averse n'a pas de forme au loin : on ne la voit pas arriver comme une colonne sombre à l'horizon.
