# Spec 006 : météo et ciel selon les régions

**Statut : prototype de rendu (`godot/scenes/weather_proof.tscn`), décisions prises par défaut.** 22/12/2026.

## But
Une météo qui change selon le site et la saison, se voit (pluie, neige, brouillard, orage) et laisse des traces (flaques, neige, sol glissant, rivière haute), avec quelques événements rares.

## Découpage
- **État** (`weather/state.gd`) : couverture nuageuse, pluie, neige, brouillard, vent (vitesse, direction), température, humidité du sol, épaisseur de neige, niveau des flaques, gel, crue. Quelques nombres, sérialisables (`to_dict`).
- **Directeur** (`weather/director.gd`) : fait évoluer l'état par transitions douces vers un temps tiré d'une table par site et par saison (`climate.gd`), avec un tirage à graine. Pluie ou neige selon la température (seuil 1 °C).
- **Rendu** (`weather/renderer.gd`, `shaders/`) : lit l'état, ne décide de rien.

**À porter en Rust** : le directeur est une règle de jeu (« les règles vivent en Rust »). Il est en GDScript le temps de la preuve ; le serveur enverra ensuite `State` dans ses `Snapshot`, les événements dans ses `Event`. Le déterminisme n'est pas garanti en l'état (flottants, pas de temps variable).

## Interface : paramètres globaux de shader
Déclarés avec des valeurs neutres dans `project.godot` (`[shader_globals]`) : toute scène peut les lire. Les trois textures y sont sans image ; `Globals.ensure()` pose les neutres (sol à -10 000 m, aucune trace). Un décor qui fournit sa carte appelle `ensure()` (ou ajoute le nœud météo) **avant** de la poser.

| Global | Type | Sens |
|---|---|---|
| `wx_wetness` | float 0..1 | sol et surfaces mouillés |
| `wx_rain`, `wx_snowfall` | float 0..1 | intensité de ce qui tombe |
| `wx_snow` | float 0..1 | part couverte (plaques quand elle baisse) |
| `wx_snow_depth` | float m | épaisseur de neige |
| `wx_puddle` | float 0..1 | remplissage des creux |
| `wx_ice` | float 0..1 | gel des flaques et de l'eau |
| `wx_river` | float m | montée de la rivière |
| `wx_wind` | vec3 m/s | direction et force du vent |
| `wx_gust` | float 0..1 | rafale du moment |
| `wx_cloud`, `wx_fog` | float 0..1 | ciel, brouillard |
| `wx_temp` | float °C | température |
| `wx_flash` | float | éclair en cours |

Fournis **par le décor** à la météo (pluie, impacts, neige et abri s'en servent) :

| Global | Type | Sens |
|---|---|---|
| `wx_height_map` | sampler2D RGF | R = hauteur du sol, G = hauteur de l'abri au-dessus (= R à découvert) |
| `wx_frame` | vec3 | centre x, centre z, côté en mètres de la carte |
| `wx_track_map` | sampler2D RF | enfoncement 0..1 des traces (`weather/tracks.gd`) |

## Ajouter la météo à une scène
```gdscript
var weather: Node3D = preload("res://weather/weather_director.tscn").instantiate()
weather.site = "marais_affaisse"; weather.automatic = false  # réglages avant add_child
add_child(weather)                       # suit la caméra active ; `weather.camera` pour l'imposer
weather.set_ground(func(x, z): return terrain_height(x, z), Vector2.ZERO, 64.0)  # carré couvert, en m
weather.set_season(1); weather.set_hour(18.0)        # 0 printemps ... 3 hiver
weather.force("thunder")  # clear cloudy overcast precip storm thunder fog rain snow blizzard lightning
weather.force("aurora")   # aurora rainbow halo meteorite shooting_star meteor_shower
weather.thunder.connect(func(distance, loudness): pass)  # et rain_level, wind_level (0..1)
```
Une scène qui a déjà son `WorldEnvironment` et son soleil (détecté, ou `manage_sky = false`) ne reçoit que les effets : son ciel inclut alors `shaders/sky_phenomena.gdshaderinc` pour l'aurore, le halo, l'arc et l'éclair. Sans `set_ground`, pas d'éclaboussures ni de chasse-neige. Le sol du décor lit les `wx_*` lui-même.

## Signaux du directeur
`weather_changed(kind)`, `storm_started(kind)`, `storm_ended`, `lightning_struck(at, distance, thunder_delay)`, `thunder(distance, loudness)` (après le délai, à 343 m/s, pour le son), `rain_level(level)` et `wind_level(level)` (0..1, rafales comprises, à chaque variation d'au moins 0,01 ; pour le son), `puddle_formed(at, liters)`, `puddle_dried(at)`, `rare_event(id, data)`.

## Conséquences de jeu (données, aucune règle côté Godot)
`director.gameplay()` : `drinkable` (flaques : position, litres, gelée), `slippery` 0..1, `visibility_m`, `energy_cost` (facteur dû au froid, au vent et à l'eau), `track_depth_m`, `river_rise_m`.

## Événements rares (tirage par nuit ou jour de jeu ; valeurs à régler)
| Événement | Conditions | Chance |
|---|---|---|
| Aurore boréale | latitude 55° ou plus, nuit, ciel dégagé | 20 % |
| Étoile filante | nuit dégagée | 60 % |
| Pluie d'étoiles filantes | nuit dégagée, jours 3, 224, 347 de l'année (sinon 2 %) | rare |
| Météorite et cratère fumant (lieu à découvrir) | n'importe quand | 1,2 % |
| Halo à 22° et faux soleils | soleil bas ou moyen, froid, voile fin | 30 % |
| Arc-en-ciel | pluie qui vient de cesser, soleil entre 2 et 42°, trouées | dès que possible |

## Les shaders
Dans `godot/weather/shaders/`. `weather/renderer.gd` les pose et règle leur nombre et leur `light` d'après l'état ; ils lisent les `wx_*`. En jeu, seule la rive charge ce module (`landscape_proof.gd`) ; le monde ouvert ne le charge pas.

| Shader | Ce qu'il dessine | Réglages et limites |
|---|---|---|
| `rain.gdshader` | les traits de pluie, deux champs qui suivent la caméra | `box` (14 m de côté, 36 m pour le lointain), `RAIN` et `RAIN_FAR` dans `renderer.gd` ; un trait garde au moins un pixel de large, sinon la mise à l'échelle temporelle l'efface |
| `splash.gdshader` | les gouttelettes des impacts au sol | `reach` (12 m), `SPLASHES` ; invisible au-delà de 11 m et sans carte des hauteurs |
| `snow.gdshader` | les flocons, en trois couches | `box`, `size`, `soft`, `opacity` par couche ; ils deviennent des traits par grand vent |
| `curtain.gdshader` | les rideaux lointains de pluie ou de neige, sur deux cylindres autour de la caméra | `radius` (14 et 30 m) ; remplace des gouttes qu'on ne dessine pas |
| `drift.gdshader` | la chasse-neige et les embruns au ras du sol | 420 voiles, au-dessus de 6 m/s de vent ; ne se dessine pas sans carte des hauteurs |
| `debris.gdshader` | les feuilles arrachées par la tempête | 260 au plus, au-dessus de 10 m/s de vent et sous 3 cm de neige |
| `puff.gdshader` | la poussière et la fumée d'une météorite | `kind` : 0 colonne qui dure, 1 mur de poussière, 2 panache ; `age` depuis l'impact |
| `shock.gdshader` | l'onde de choc dans l'air, une bulle qui déforme le fond à son bord | `strength`, de 1 à 0 en 0,9 s ; dessinée avant la poussière, qu'elle recopierait sinon |
| `lens.gdshader` | les gouttes sur l'objectif | `amount`, d'après la pluie ; rien sous le toit du gîte |
| `river.gdshader` | l'eau du bras mort : crue, trouble, ronds de pluie, gel | terrain d'essai seulement (`test_ground.gd`) ; l'eau du jeu est ailleurs |

## Références
Passe du 22/12 : coup d'œil aux vignettes de Wikimedia Commons (poussière d'explosion au sol : volutes opaques, dessus clair, dessous sombre, jupe basse qui s'étale) ; pas de fiche `docs/references/`, rien de téléchargé. Le reste vient d'observations de culture générale (sol mouillé plus sombre et plus lisse, flaques dans les creux ; neige bleutée dans l'ombre, scintillante au soleil, fondant en plaques ; aurore verte à la base, violette en haut, en rideaux striés ; halo à 22°, arc à 42° du point antisolaire). À refaire avec `/reference` avant la passe de finition.

## Hors champ
Lune réelle, ombres de nuages sur le sol, son, traces des vraies créatures, météo sous l'eau et en phase cellule.

## Reste faible (22/12/2026)
Ronds de pluie fins mais presque effacés par FSR 2 (pas de vecteurs de mouvement) ; blocs éjectés anguleux et sombres ; boule de feu en taches ; pas de congères au pied des objets ; nuages toujours en bruit 2D (le ciel du paysage doit les remplacer).

## Critères
- `weather_proof.tscn` démarre sans `SCRIPT ERROR`, `SHADER ERROR` ni `ERROR:`.
- Touches : 1 à 9 et 0 pour les temps ; A, E, P, M, H, R pour les événements ; F fonte ; N, T heure ; V temps libre ; C site ; Espace éclair. `-- --tour` enchaîne tout ; `-- --shots=<dossier>` capture et mesure (`--only=nom,bench`).
