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
Ajoutés à l'exécution par `weather/globals.gd` (`Globals.ensure()` avant de charger un shader qui les lit). Pour l'éditeur, les déclarer aussi dans `project.godot`, section `[shader_globals]` (non fait : hors périmètre).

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

## Signaux du directeur
`weather_changed(kind)`, `storm_started(kind)`, `storm_ended`, `lightning_struck(at, distance, thunder_delay)`, `thunder(distance, loudness)` (après le délai, à 343 m/s, pour le son), `puddle_formed(at, liters)`, `puddle_dried(at)`, `rare_event(id, data)`.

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

## Références
Aucune photo consultée sur le web pour ce prototype : observations de culture générale (sol mouillé plus sombre et plus lisse, flaques dans les creux ; neige bleutée dans l'ombre, scintillante au soleil, fondant en plaques ; aurore verte à la base, violette en haut, en rideaux striés ; halo à 22°, arc à 42° du point antisolaire). À refaire avec `/reference` avant la passe de finition.

## Hors champ
Lune réelle, ombres de nuages sur le sol, son, traces des vraies créatures, météo sous l'eau et en phase cellule.

## Critères
- `weather_proof.tscn` démarre sans `SCRIPT ERROR`, `SHADER ERROR` ni `ERROR:`.
- Touches : 1 à 9 et 0 pour les temps ; A, E, P, M, H, R pour les événements ; F fonte ; N, T heure ; V temps libre ; C site ; Espace éclair. `-- --tour` enchaîne tout ; `-- --shots=<dossier>` capture et mesure (`--only=nom,bench`).
