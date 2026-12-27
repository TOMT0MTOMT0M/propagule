# Le son du monde ouvert

Mis à jour le 26/12/2026. Spec : [024](../specs/024-son-du-monde-ouvert.md). Retour à [la vue d'ensemble](README.md).

`godot/audio/ambience/open_world_sound.gd` fait le son du monde continu (`--world=open`). Il possède le nœud de la rive (`world_ambience`) pour le vent de fond, la pluie, le tonnerre, la faune, la vie proche et les pas, et ajoute les couches d'ici. Il ne connaît aucune règle. **Personne ne l'a écouté** : tout ce qui suit est mesuré.

## API

```gdscript
var sound := preload("res://audio/ambience/open_world_sound.gd").new()
add_child(sound)
sound.setup(land.weather.sky, world_seed)
```

| Appel | Quand | Effet |
|---|---|---|
| `hear(around)` | deux fois par seconde au plus | le résultat de `WorldGround.heard` ; vide : on garde l'état |
| `trees(aiguilles, larges, dures)` | au même rythme | densités 0..1 à 40 m, données par `open_woods.densities` |
| `follow(delta, yaw, corps)` | à chaque image | `speed`, `sliding`, `slide_speed`, `matter`, `mass`, `night` ; `yaw` place les eaux à gauche ou à droite |
| `step(matière, masse, impact, patte, place)` | chaque patte posée | relayé à `footstep`, matière précisée par le lieu |
| `moved(by)` | au recentrage | les points de pose retenus suivent |
| `quiet()` | au voyage | les couches s'effacent et restent muettes jusqu'au prochain `follow` |
| `ambience()` | | le nœud de la rive : atterrir, voler, planer, plonger (`world/open_moves.gd`, `_voice`) |

Sans `heard` dans le pont, le monde sonne comme une prairie : vent, arbres réels, pas, glissade. Ni mer ni bêtes du lieu.

## Couches

| Couche | Ce qui la commande |
|---|---|
| vent de fond (boucle de la rive) | vent ; plus faible sous les arbres, au désert et sur la glace, plus fort sur une crête haute |
| `aiguilles`, `feuilles`, `dures` | densité des arbres posés (épicéa, pins, genévrier ; les autres ; chêne vert et maquis) et vent |
| `herbe`, `roche` | vent à découvert, selon le biome, l'altitude et la crête ; l'herbe passe par ondes d'un côté à l'autre |
| `sable` | désert : un vent sec et bas qui pousse des grains, puis de longs silences (le vent de fond y est presque coupé) |
| `cigales` | maquis (et un peu savane), de jour, au sec : grésillement pulsé entre 2,5 et 4 kHz, à bas niveau |
| `sauterelles` | prairie (et un peu savane, marais), à découvert, au sec : nappes de trilles ; plus rares la nuit |
| `vague` (8), `ressac` (4) | à moins de 180 m (`WAVE_REACH`) : une vague toutes les 6 à 14 s, par séries de grosses et de petites, souvent doublée d'une plus lointaine ; montée, rupture, écume, retrait ; sous 55 m le retrait se détaille, en fondu ; sous 12 m la mer entoure au lieu de venir d'un côté (`sea_way` se retourne au trait de côte) |
| `houle` | souffle large de la mer au loin, à plein sous 60 m, deux fois moins fort à chaque doublement de la distance, éteint à 500 m (`SEA_REACH`) ; au bord, il s'efface devant les vagues |
| `filet`, `ruisseau`, `riviere` | volume tiré de la force `√débit × (1 − d/300)² / (d + 12)` (continue, à la différence de la distance et du débit) ; le genre suit le débit en fondu (filet sous 200, rivière au-delà de 1 100 environ) |

Hors le vent, le corps et les insectes, trois couches tenues au plus, deux quand les vagues jouent : les plus faibles se taisent. Un changement de milieu se fond en 5 s environ (`BLEND_S`). Un lecteur éteint est rendu.

**Rivières** : `RIVERS_SHOWN = false`. Prêtes et mesurées, muettes en jeu tant que le ruban ne les dessine pas.

**Glissade** : boucle tenue selon la matière (terre ; herbe et mousse ; pierre et galets ; neige), retombée en 0,3 s, pierres qui roulent sur la terre et la pierre.

**Pas** : le sol qui domine sous la patte (`world/soil.gd`, `step_sound`) : sable, galets, vase, pierre, mousse ; l'eau, la neige, la cendre et la boue de pluie passent devant (`trail.matter_at`). La litière et la terre nue y rendent `herbe`, que `surface_of` précise par le lieu : neige sur la glace, `litiere` sous les arbres, `cailloutis` au maquis, en haute montagne et sur le volcan, `sable` au désert.

## La vie par biome

`open_biomes.gd` : pour chacun des douze biomes, les corps qui appellent (de jour, de nuit), la fréquence des appels, les familles de la vie proche et leur fréquence, l'insecte. Glace, désert et volcan sont presque muets ; au-dessus de 1 400 m tout se raréfie, plus rien à 2 300 m. Les corps sont ceux de la rive : les voix de la vraie faune viennent au lot 2.

## Les sons préparés

`setup` donne au nœud de la rive la liste de ce qui sert ici (`wanted`), avant de l'ajouter à la scène : 160 sons au lieu de 284, 58 Mo au lieu de 100. Ni météo, ni gestes de rive hors vol, plongée et atterrissage (`TRAVELS`, pour `world/open_moves.gd`), ni annonces, ni troupeau, ni feuilles et rivière de la rive. Les anciennes bêtes de secours n'y sont pas non plus : à cache vide, un appel tiré avant que les voix soient prêtes reste muet.

L'ordre est celui où l'on risque d'entendre : pas et vent, houle, vagues, ressac, plantes, puis faune, glissades, vol et plongée, repas, vie proche, insectes.

**Brancher un geste de plus** (creuser, s'ébrouer, annoncer…) : ajouter sa famille aux listes `TRAVELS`, `CALLERS`, `LIFE`, `MEALS` ou `WEATHER` de `open_world_sound.gd`. Oublié, il reste muet, et le journal le dit une fois par nom : `AmbienceBank: 'land_2' is played but in no list, it stays silent`. La météo s'ajoute seule dès que `setup` reçoit un directeur ; les rivières, dès que `rivers_shown` est vrai avant `setup`.

## Ouvertures ajoutées au nœud de la rive

`bed_scale`, `day_callers`, `night_callers`, `call_spacing`, `life_spacing`, `life_scale`, `fly_rate`, `extra_steps`, `wanted`, et `sounds_of`, `wind_now`, `bed_hold`, `move_sound`, `shift_steps`, `forget_places`. Par défaut, la rive ne change pas.

## Preuves

```bash
godot --headless --path godot -s res://audio/ambience/open_world_proof.gd -- --mode=export --out=<dossier>
python godot/audio/ambience/open_world_measure.py wav <dossier>
godot --path godot --resolution 160x90 --write-movie <x.avi> --fixed-fps 60 \
  -s res://audio/ambience/open_world_proof.gd -- --mode=tour --marks=<x.json>
python godot/audio/ambience/open_world_measure.py film <x.avi> <x.json> <dossier des extraits>
```

`--mode=long --minutes=5 --seed=<n>` (à `--fixed-fps 30` ; quatre passes font vingt minutes) tire au sort milieux, météo, nuit, pas, glissades, recentrages et voyages. Avec `--game`, il garde la liste de sons du jeu (ni météo ni rivières) et joue des repas. Il finit par `OPENSOUND: MISSED` : les sons demandés sans être prêts ; `in no list` doit être vide. `--places=<x.json>` remplace les dictionnaires écrits dans la preuve par de vraies places.

## Extraits et mesures

Dans `out/studio/son/ouvert/` (MP3, la dernière version de chaque milieu). Les lieux des extraits par milieu viennent de la graine 1, carte d'avant la version 6 (`ecoute/lieux-graine1.txt` du dossier de `dir-son`) ; chaque milieu y est pur, les valeurs restent représentatives. Vent moyen, de jour, 25 s.

| Milieu | LUFS | crête (dBFS) | énergie > 8 kHz |
|---|---|---|---|
| forêt tempérée | -29,8 | -12,2 | 0,12 % |
| taïga | -26,7 | -11,0 | 0,02 % |
| maquis | -29,6 | -12,7 | |
| prairie | -27,0 | -10,5 | |
| désert | -30,4 | -12,2 | |
| côte (60 s) | -24,9 | -10,4 | |
| montagne | -28,6 | -13,2 | 0,03 % |

Les lignes maquis, prairie, désert et côte datent des recettes retouchées (mélange en jeu) ; énergie au-dessus de 4 kHz : maquis 0,99 %, prairie 2,35 %, désert 0,19 %, côte 0,41 %, pas sur le sable 0,93 % (aucun clic).

Écart de couleur prairie / désert (tiers d'octave, volume retiré) : 6,7 dB (1,2 dB avant). Les autres paires n'ont pas été recalculées. Les vingt minutes simulées datent d'avant ces retouches et n'ont pas été refaites.

## Limites

- Jamais écouté. Doutes : le maquis (froissements par bouffées), les vagues et les insectes sont à juger à l'oreille.
- `quiet()` rend les couches d'ici, pas le fond de météo de la rive (vent, pluie) : il reste audible pendant un voyage (-26 à -36 dB efficaces dans les essais).
- La musique du monde ouvert a sa page : [musique.md](musique.md), « Le monde ouvert ».
- **Une mer lointaine et sourde se prend pour une oreille sous l'eau** (partie de Tom, 26/12 : désert à 310 m d'une côte). La houle était un fond sous 400 Hz, presque pas baissé par la distance, 15 dB au-dessus du vent et du sable, et des vagues entières sonnaient à 700 m avec les bulles de la cellule. Garder du souffle au-dessus de 400 Hz, un filtre jamais sous 2 600 Hz (`SEA_FAR_HZ`), et des bulles d'écume au-dessus de 1 800 Hz.
- Au premier lancement, la mer n'est pas là tout de suite : une vague se calcule en une seconde ou deux, mais elle attend son tour derrière les pas et le vent. Tant qu'aucune n'est prête, le tirage réessaie toutes les secondes ; ensuite il ne prend que parmi les vagues prêtes.
- Rivières : muettes en jeu ; leurs extraits sont rendus avec l'interrupteur ouvert.
- Pas sur le sable : adoucis le 25/12/2026 (de 69 % à 1,9 % d'énergie au-dessus de 4 kHz sur la recette seule), à écouter quand même.
- La neige au sol ne vient que de la météo ou de la glace : la toundra enneigée par le biome sonne en terre ou en litière.
- Vol, plané, atterrissage, plongée et sourdine de l'eau : branchés (`3879639`), pas encore écoutés en jeu. Le souffle (`breath_in`, `breath_out`) ne l'est pas.
- Extrait du vol et de la plongée : `out/studio/son/vol-plongee.mp3`. Pour le refaire : `world/open_moves_proof.gd` avec `--write-movie <x.avi> --fixed-fps 30 --resolution 160x90` et `-- --moves=wings` ou `--moves=bare` (3 min 40 de fenêtre pour `bare`). En plongeant depuis la nage, l'entrée dans l'eau se perd sous la boucle sourde.
- Au premier lancement, les sons se calculent en fond ; les couches entrent à mesure qu'ils sont prêts.
