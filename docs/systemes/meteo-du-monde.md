# Météo du monde ouvert

`crates/core_sim/src/planet/sky.rs` (spec [028](../specs/028-meteo-du-monde-ouvert.md), étape 1). Le temps qu'il fait en un lieu de la planète, à une heure du monde. Tout est en entiers, rien n'est gardé : une sauvegarde n'a que l'horloge à écrire.

**État : la règle est écrite, Godot la lit, et le monde ouvert en montre la pluie** : ciel couvert, gouttes, sol mouillé, flaques ([pluie-du-monde-ouvert.md](pluie-du-monde-ouvert.md)). Neige, brume, glace et orage sont calculés mais pas montrés, et ni la vie ni le son n'en savent rien (reste des étapes 2 à 5 de la spec). La météo de la rive (`godot/weather/director.gd`, spec [006](../specs/006-meteo.md)) est à part et ne change pas.

## Ce qu'elle rend

```rust
let sky = Sky::shared(&map);                               // Arc<Sky>, à garder avec la carte
let now = Moment::of(clock.day(), clock.time());            // horloge du pays (`Country::clock`) ; jour à partir de 1, pas du jour
let births = [Birth { at, moment: Moment::default() }];    // une par joueur ; &[] sans joueur
let weather = sky.weather(&map, at, now, &births);         // le ciel
let soil = sky.soil(&map, at, now, &births);               // ce qui reste au sol
let soon = sky.weather(&map, at, now.after(300), &births); // dix secondes plus tard
```

| `Weather` | Unité | Global de la rive |
|---|---|---|
| `cover`, `rain`, `snowfall`, `fog` | millièmes | `wx_cloud`, `wx_rain`, `wx_snowfall`, `wx_fog` |
| `storm` | millièmes ; au-dessus de 0, il peut tonner | temps « thunder » |
| `wind` | mm/s, x vers l'est, y vers le sud (le z de Godot) | `wx_wind` |
| `temperature` | dixièmes de °C, heure et nuages compris | `wx_temp` |

| `Soil` | Unité | Global de la rive |
|---|---|---|
| `wet`, `puddle`, `ice` | millièmes | `wx_wetness`, `wx_puddle`, `wx_ice` |
| `snow_mm` | mm, 450 au plus | `wx_snow_depth` (m) |

`Sky` garde le climat de la carte vu de loin (3 612 nœuds, un tous les 768 m) : il ne dépend que de la planète et ne change jamais. Il retient la graine de sa carte : le lire avec une autre arrête le programme en debug. L'éclair lui-même (où, quand) n'est pas décidé ici.

## Depuis Godot

`crates/godot_bridge/src/weather.rs`. Deux portes, une seule lecture : `WildSim` dans une partie, `WorldGround` sans vie ouverte (pilote, preuves). `at` : un `Vector2i` en millimètres du monde ; `x` peut dépasser un tour.

| Appel | Ce qu'il rend | Coût (release, debug) | Quand |
|---|---|---|---|
| `WildSim.weather(at)` | le temps à l'heure de la partie, avec la trêve de naissance | 0,04 ms, 0,4 ms | deux fois par seconde, au lieu du joueur |
| `WildSim.next_rain(at)` | secondes de jeu avant la prochaine averse, ou −1 | 1,9 ms, 26 ms | essais et appels rares, jamais à chaque image |
| `WildSim.weather_ahead(seconds)` | rien : `weather` lira le ciel tant de secondes plus tard (plus tôt si c'est négatif) | nul | essais ; 0 remet l'heure de la partie |
| `WorldGround.weather(at, day, clock)` | le même dictionnaire, sans trêve ; `day` à partir de 1, `clock` en pas (30 par seconde, 18 000 par jour) | 0,04 ms, 0,4 ms | pilote et preuves |
| `WorldGround.next_rain(at, day, clock)` | comme ci-dessus, sans trêve | 1,9 ms, 26 ms | pilote et preuves |

Tant que le ciel n'est pas prêt (juste après la carte), `weather` rend un dictionnaire vide et `next_rain` −1, comme « pas d'averse avant deux jours » : lire d'abord `weather`.

Les coûts sont calculés sur ceux de la règle (« Mesures »), pas mesurés à travers le pont. Tout se passe sur le fil appelant.

| Clé du dictionnaire | Unité |
|---|---|
| `cover`, `rain`, `snowfall`, `fog`, `storm`, `wet`, `puddle`, `ice` | de 0 à 1 |
| `snow_depth` | mètres, 0,45 au plus |
| `wind` | `Vector2`, m/s : vers l'est, vers le sud |
| `temperature` | °C, heure et nuages compris |

- Le dictionnaire est vide tant que la carte et son ciel ne sont pas prêts, ou, pour `WildSim`, tant que la vie n'est pas ouverte : tester `is_empty()`.
- `next_rain` cherche sur deux jours du monde (vingt minutes de jeu), toutes les quatre secondes. Il ignore l'averse en cours et la neige, et peut manquer une averse de moins de quatre secondes. −1 : rien d'ici là, ou carte pas prête.
- `weather_ahead(next_rain(at))` mène à la première goutte. `next_rain` ne tient pas compte du décalage : on peut le refaire autant de fois qu'on veut. Ni la vie, ni les bêtes, ni la sauvegarde n'en savent rien.

## Comment elle marche

- **Trois ceintures de vent**, celles du climat de la carte (`climate.rs`) : vents d'ouest au-delà de 32,5° nord et sud environ, alizés entre les deux. La limite serpente de 3 km au plus de part et d'autre, change en quatre jours, et le passage fait 5 km de large. Pas de vent d'est polaire : le climat n'en a pas.
- **Les fronts.** Dans chaque ceinture, trois places de 21,5 km font le tour du monde, à 66 m/s vers l'est ou 63 m/s vers l'ouest. Trois fois 21,5 km font exactement un tour : pas de couture. Chaque place porte au plus un front, de 4 à 11 km de pluie en pays arrosé, qui change de forme et de place en deux jours du monde. Vers un pays sec, la bande se resserre jusqu'à rien. Un front étroit a plus de jeu dans sa place : c'est ce qui rend les averses irrégulières. Il est entouré de 6 km de nuages, qui arrivent une minute et demie avant la première goutte.
- **La part de pluie (règle 4) est une division** : largeur moyenne de la pluie sur 21,5 km. Chaque front a un rang, tiré à parts égales ; il pleut là où ce rang est sous un seuil lu dans `RAIN_SHARE` d'après l'eau du climat. Le mélange de deux tirages, d'un jour ou d'un lieu à l'autre, est ramené à parts égales par sa répartition exacte (`level`) : la part reste juste entre deux nœuds.
- **Au bord des pays secs**, la part de pluie ne change pas de plus de 11 points sur 100 d'un nœud au suivant (`SPREAD`, `even_out`). Entre pays arrosés, le plus humide arrose l'autre ; autour d'un désert, c'est le désert qui l'emporte. Entre les nœuds, la surface est lisse. Là où un front s'éteint, sa force part de rien (`DRIZZLE`) : une bruine d'abord, une averse plus loin.
- **La durée (règle 7) en est une autre** : 11 km au plus, à 63 m/s, moins la dérive du front. Entre deux fronts, 2 km restent secs. Ni la mousson ni le blizzard n'ont besoin des huit minutes.
- **Entre deux ceintures**, deux vents opposés se croisent. Les deux pluies à la suite passeraient la règle 7 : chacun a donc son tour, sur quinze minutes, avec un temps sec entre les deux. Les deux ciels, eux, se rejoignent.
- **Pluie ou neige** : seuil de 1 °C étalé de 0,5 à 1,5 °C, avec la température du lieu (moyenne sur 200 m : la carte la donne par degrés entiers), de l'heure (3 à 8 °C de part et d'autre de la moyenne, plus au sec) et des nuages (−3 °C).
- **Orage** : un front fort, 17 °C au moins et de l'eau dans le climat. **Brouillard** : de 450 s au milieu de la matinée, par vent faible et ciel sans front, près d'une rivière, d'un lac ou de la mer, par nappes.
- **Le sol** relit les 48 dernières heures du monde (deux jours, 20 minutes de jeu), de la plus vieille à la dernière, avec les taux de la rive. Les heures sont celles de l'horloge, et chacune est jugée à son milieu (front, air, soleil), même quand elle n'est pas finie : le passé rejoué est le même d'une lecture à l'autre, le sol ne palpite pas et une flaque ne remonte pas une fois l'averse passée. Les douze heures les plus vieilles s'effacent peu à peu.
- **La naissance** (règle 6) : ni pluie ni orage pendant trois minutes à 6 km autour, puis de moins en moins de trêve jusqu'à 10 km. Les nuages passent quand même. Rien n'est caché : c'est l'argument `births`. À plusieurs, la trêve la plus forte l'emporte.

## Mesures

Planète version 8, dix graines, trente jours, une lecture toutes les deux secondes ; seize lieux par biome et par graine, quarante-huit pour le désert et la forêt humide, que la règle 4 nomme. Parts du temps en millièmes ; « plus qu'une bruine », « brume » et « orage » : au moins 200 sur 1 000 ; vent fort : 9 m/s et plus.

| Biome | Pluie | Neige | Plus qu'une bruine | Brume | Orage | Vent fort | Pluie et neige, par graine | Lieu le plus sec, le plus arrosé | Averse médiane, la plus longue (s) |
|---|---|---|---|---|---|---|---|---|---|
| Glace | 0 | 119 | 65 | 41 | 0 | 77 | 74 à 182 | 0, 273 | 100, 200 |
| Toundra | 0 | 178 | 113 | 33 | 0 | 93 | 52 à 255 | 0, 307 | 104, 196 |
| Taïga | 61 | 161 | 150 | 35 | 0 | 99 | 111 à 277 | 6, 360 | 104, 206 |
| Forêt tempérée | 254 | 20 | 182 | 34 | 4 | 95 | 217 à 303 | 95, 359 | 102, 210 |
| Forêt humide | 282 | 0 | 204 | 40 | 82 | 131 | 254 à 302 | 110, 360 | 110, 214 |
| Prairie, steppe | 78 | 13 | 46 | 15 | 0 | 46 | 51 à 117 | 0, 318 | 88, 202 |
| Maquis | 140 | 0 | 70 | 24 | 1 | 60 | 108 à 171 | 2, 334 | 96, 204 |
| Savane | 131 | 0 | 75 | 31 | 19 | 76 | 80 à 200 | 0, 327 | 102, 204 |
| Désert | 6 | 0 | 0 | 0 | 0 | 20 | 1 à 11 | 0, 111 | 38, 182 |
| Marais | 255 | 19 | 190 | 42 | 43 | 115 | 248 à 299 | 4, 366 | 106, 212 |
| Littoral | 127 | 80 | 134 | 35 | 3 | 87 | 172 à 248 | 0, 353 | 104, 212 |
| Volcan | 126 | 73 | 129 | 33 | 15 | 90 | 171 à 257 | 0, 333 | 104, 206 |

Temps sec entre deux averses, en secondes : une fois sur dix il est plus court que le premier nombre, trois fois sur dix que le deuxième, et ainsi de suite (5, 7 et 9 fois sur dix).

| Biome | 1, 3, 5, 7, 9 fois sur dix |
|---|---|
| Glace | 150, 240, 364, 606, 1194 |
| Toundra | 134, 204, 262, 388, 820 |
| Taïga | 126, 190, 242, 316, 618 |
| Forêt tempérée | 114, 178, 228, 286, 414 |
| Forêt humide | 132, 190, 238, 294, 432 |
| Prairie, steppe | 144, 220, 328, 624, 1418 |
| Maquis | 138, 224, 314, 560, 996 |
| Savane | 154, 234, 330, 600, 1232 |
| Désert | 324, 870, 1014, 2822, 6566 |
| Marais | 120, 184, 234, 292, 434 |
| Littoral | 120, 192, 246, 322, 634 |
| Volcan | 126, 200, 254, 338, 680 |

- **Régularité.** En pays humide, un front passe toutes les cinq minutes et demie environ : trois places par tour du monde, à vitesse fixe. Ce qui varie est sa place dans la sienne, sa largeur, et les passages sans pluie. L'écart entre le troisième et le septième dixième des temps secs est de 104 s en forêt humide (62 s avant la reprise du 27/12). Aller plus loin demanderait de toucher aux 25 à 33 % de pluie ou à la vitesse des fronts.
- **Durée.** Graines 1 à 3, cent lieux chacune, trente jours : 11 400 averses, la plus longue 210 s ; 214 s sur les dix graines du tableau. Borne calculée : moins de 360 s.
- **Continuité.** Plus grand saut pour une demi-seconde et 16 m de côté. Sur dix graines, aux trois cents bords les plus raides de chacune (120 000 lectures par graine) : couverture 40 millièmes (borne 50), brouillard 33, chute 77, vent 0,54 m/s. Au hasard, graines 1 à 3 : couverture 26, chute 56. Au sol, sur place, pour une demi-seconde : mouillé 76, flaques 23.
- **La pluie comptée au sol** est celle qu'on a vue tomber : 999 millièmes au total sur 1 500 heures, 16 d'écart au plus pour une heure.
- **Lieux de naissance**, dix graines : ceux qui sont en désert ont de 0 à 38 millièmes de pluie. `two_water_lake`, en forêt humide, va de 154 à 326.
- **Neige.** Un pays à −8 °C ou moins où il neige un dixième du temps est blanc plus de huit fois sur dix (83 à 89 % selon la graine). Le reste n'a rien reçu depuis un jour et demi, ce que l'essai vérifie.
- Coût d'un appel, machine partagée, moyenne sur 2 000 lectures (`sky_cost`, un seul fil) :

| | `Sky::new`, une fois | `weather` | `soil` |
|---|---|---|---|
| release | 20 ms | 6,2 µs | 36 µs |
| debug | 620 ms | 85 µs | 290 µs |

  Deux lectures par seconde tiennent sur le fil principal, même en debug ; `Sky::new` va avec le chargement de la carte.

## La lancer

Les essais sont dans `crates/core_sim/src/planet/sky/tests.rs`.

- Court, à chaque `cargo test -p core_sim` : `cargo test -p core_sim --lib planet::sky`. Un petit échantillon de la graine 1, dont la carte sert déjà aux essais du sol : il n'ajoute presque rien. C'est la carte qui coûte (deux à trois minutes en debug, 15 à 30 s en release, machine partagée), pas la météo.
- Complet, après tout changement de la règle : `cargo test --release -p core_sim --lib planet::sky -- --ignored --nocapture`, deux minutes et demie. Les mêmes règles sur les échantillons de la spec (`whole_…`), le tableau des biomes sur dix graines, le coût d'un appel (à lancer seul : `sky_cost`).
- Des cartes à regarder : `cargo run --release -p core_sim --example sky_view -- <dossier> [graine] [jour] [horloge s]`, couverture et chutes à trois heures d'écart, en PPM.

## La régler

Tout changement monte `SKY_VERSION` et change les empreintes figées des tests. La carte (`PLANET_VERSION`) n'en dépend pas ; l'inverse est vrai : quand la carte change, refiger les deux empreintes et relancer les essais complets. En tête de `sky.rs` :

- combien il pleut : `RAIN_SHARE`, et `COLD_SHARE` pour les pays froids. Relancer le tableau des biomes : la forêt humide (25 à 33 % sur chaque graine) est près de sa borne basse, le désert (moins de 2 %) a de la marge ;
- jusqu'où un pays sec se fait sentir : `SPREAD`, et `PARCHED`, la part de pluie sous laquelle un nœud assèche ses voisins. À 7,5 points sur 100, la forêt humide perd un sixième de sa pluie ; plus haut que 11, la couverture (40 millièmes) arrive à sa borne ;
- durée des averses : `NARROW`, `BROAD` et `SPEED`. `BROAD` + `GAP` doit rester sous `SLOT` ;
- nuages qui précèdent la pluie : `SHIELD` ; fronts sans pluie : `VEIL`. Plus petits, la couverture saute ; force au bord d'un front : `SWELL`, `DRIZZLE` ;
- heure du brouillard : `MIST` ; mémoire du sol : `MEMORY`, qui fait le coût de `soil` ;
- trêve de naissance : `TRUCE`, `TRUCE_REACH`.

## Limites

- Vu sur les cartes (planète version 8, graine 1, jour 12) ; en jeu, la pluie est montrée ([pluie-du-monde-ouvert.md](pluie-du-monde-ouvert.md)), mais ces passages n'y ont pas été regardés : la limite entre deux ceintures ondule, mais un front s'y arrête encore en quelques centaines de mètres. Au bord d'un désert, le ciel passe du gris au bleu sur deux ou trois kilomètres. Les nuages débordent plus loin de la pluie qu'avant (6 km au lieu de 4) : le ciel est plus souvent gris en pays humide.
- La part de pluie est tenue par biome, pas en chaque lieu : au bord d'un pays humide, un lieu de désert reçoit jusqu'à 11 % de pluie, presque toute en bruine, et une forêt humide près d'un désert descend à 11 %.
- Les fronts vont à 63 et 66 m/s, le vent au sol à 18 m/s au plus (presque nul là où deux ceintures se rencontrent et s'annulent) : c'est le prix d'une averse de une à trois minutes.
- L'horloge du pays recule : seul, une reprise après une mort la ramène avant le crépuscule, et le temps qu'il fait revient avec elle. Au gîte, elle court huit fois plus vite : la météo aussi. Le rendu doit lisser.
- Le front change un peu de forme pendant qu'il passe : une flaque peut monter de 0,5 % après l'averse (c'est aussi la borne de l'essai).
- À 16 m d'écart au même instant, le mouillé ou les flaques diffèrent de 28 % au plus sans neige, et de 35 % là où elle fond : le sol garde l'écart de deux jours d'averses. Un rendu qui lit la règle au joueur seul ne le verra pas ; une carte du sol devra lisser.
- Un pays froid peut rester sans neige : un front vit deux jours, autant que la mémoire du sol.
- Une naissance ajoutée en cours de partie arrête d'un coup l'averse qui tombe là : la trêve est entière dès l'heure de naissance. Elle monte pendant l'heure du monde qui précède (25 s de jeu) : l'hôte devra donc annoncer la naissance une heure à l'avance.
- À plusieurs, chaque joueur lit encore sa propre horloge : deux joueurs côte à côte n'auraient pas le même temps. Il faudra l'heure de l'hôte.
- La glace éternelle n'est pas dans `Soil` : seulement ce qui est tombé depuis deux jours.
- **La vie ne sait pas encore qu'il pleut** : `WildSim.tick` reçoit la pluie et le soleil de Godot, qui ne les tient pas du ciel d'ici. À l'étape 5, `WildSim` les lira lui-même, à l'heure de la partie et sans l'avance de `weather_ahead` ; Godot ne dira plus que l'abri. Ne jamais recopier la pluie affichée, lissée, dans la règle.
- `weather.temperature` compte l'heure et les nuages ; `Senses::warmth` du monde ouvert, non. À accorder à l'étape 5, sinon le froid compterait deux fois la nuit.
