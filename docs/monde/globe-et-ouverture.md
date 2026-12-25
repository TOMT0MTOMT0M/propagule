# Globe et ouverture

Le globe et l'ouverture : 25/12/2026.

## Le globe : choisir son lieu de naissance

On fait tourner la planète de la partie, tirée de sa graine (décision 120), et on choisit un des neuf sites listés. Un clic sur un repère ouvre une fiche (température, salinité, lumière, difficulté) avec le bouton « Naître ici ». Un dixième lieu, caché, n'est pas listé : une lueur au sol, qu'on ne voit et ne clique que de nuit et de près.

La planète est celle du satellite ([technique/satellite.md](../technique/satellite.md)) : même nœud, `satellite/planet_view.gd`, mêmes hauteurs, mêmes couleurs. La place et la température des sites viennent de la carte (`PlanetMap.birthplaces()`, `overview(1)`).

**Attente.** La planète demande 8 à 17 s sur une machine libre, jusqu'à une minute quand elle est chargée. La scène montre des étoiles qui tournent et « La planète se forme… » ; les touches n'y font rien. Pour l'appelant : poser `world_seed` avant `add_child` (sinon `--seed=`, sinon 1), puis `is_planet_ready()` et le signal `planet_ready`. Le signal part toujours : après 240 s, ou si le pont manque, une erreur va au journal et les fiches restent, sans planète.

### Fichiers (`godot/`)

| Fichier | Rôle |
|---|---|
| `globe/globe_proof.gd` | scène du choix : caméra, saisie, fiche, confirmation |
| `globe/sites.gd` | les neuf sites (nom, lieu, position, fiche) |
| `globe/site_card.gd`, `globe/site_markers.gd` | fiche et repères |
| `satellite/planet_view.gd` | la planète, commune avec le satellite et l'ouverture |
| `ui/caption.gd` | légendes en vésicule de verre (titre et aide) |
| `scenes/globe_proof.tscn` | la scène |

### Sites

`low_streets`, `meltwater_pool`, `red_pit`, `chimneys`, `brine`, `sunken_marsh`, `white_lagoon`, `iridescent_slick`, `two_water_lake`. Caché : `silent_ring`. Leur place change avec la graine.

### Commandes

| Action | Souris et clavier | Manette |
|---|---|---|
| Tourner | glisser | stick gauche |
| Approcher | molette | gâchettes |
| Site voisin | flèches | croix ou LB / RB |
| Jour et nuit | N | Y |
| Choisir, fermer | clic, Entrée, Échap | A |

### Lancer et capturer

```powershell
& "T:\tools\godot\4.8\Godot_v4.8-stable_win64_console.exe" --path T:\propagule\godot res://scenes/globe_proof.tscn -- --site=brine
```

| Argument | Effet |
|---|---|
| `--seed=2` | la planète montrée |
| `--site=<id>` | ouvre la fiche du site |
| `--night` | côté nuit |
| `--at=lon,lat` | direction du regard |
| `--far=2.6` | distance (1,55 à 5,5) |

Capture (Git Bash) :

```bash
SHOT_ARGS="--site=brine --night" bash scripts/shot.sh scenes/globe_proof.tscn out/globe.png
```

Dans le jeu : `-- --start=globe`. À la confirmation, la scène émet `site_chosen(id)` et écrit `GLOBE: site <id>`.

`scripts/shot.sh` compte des images et non des secondes : lui en demander assez pour que la planète arrive (quatrième argument).

### Régler

En tête de `globe_proof.gd` : `CLOUDS` et `CLOUD_HIGH`, `FILM` (exposition de jour, de nuit), `STARS`, `GLOW` (rayon de la lueur cachée), `DRIFT` (va-et-vient des nuages), `SUN_DAY` et `SUN_NIGHT` (soleil dans le repère de l'œil), `HOME`, `CLOSE`, `NEAR`, `FAR` (en rayons). La nuit du globe (`moon` dans `planet_air.gdshaderinc` et `ground.gdshader`) ajoute au satellite un peu de lune, le vivant qui luit sur quelques côtes et une aurore autour de chaque pôle, et raccourcit le crépuscule ; le satellite garde sa nuit vraie. Un repère s'efface sous le titre et sous la barre d'aide. La silhouette ronde vient de la même règle que lui (`height_keep` dans `orbit.gd`).

Les nuages viennent d'une carte propre à la graine (`globe/weather.gd`, 4096 x 2048, calculée pendant l'attente) : un bruit transporté par des vents, 15 dépressions (`LOWS`) et 5 cyclones (`STORMS`). Le ciel se dégage au-dessus des sites et des calottes. La quantité se règle par la constante de `shape` (-0.25).

## L'ouverture : du globe à la goutte

Une séquence de 60 secondes, en un seul mouvement (spec [025](../specs/025-ouverture-planete-generee.md)) : la planète de la partie, de nuit, depuis la dernière altitude du globe ; la descente sur le lieu choisi pendant que le jour se lève ; un banc de brume ; la rive au ras de l'eau, une goutte, puis la cellule. La fin est la vraie scène de la partie, sans coupure. Trois phrases s'affichent.

**Deux images, un seul vol.** Jusqu'à la brume, l'image est la planète du satellite. Dessous, c'est le décor du bord de l'eau (`world.gdshader`), qui garde les teintes et le type du lieu (`landscape/place.gd`, `OPENING`) mais pas la forme exacte de sa rive. `FLIGHT` donne une seule place d'œil, un seul cap et une seule focale aux deux, dans le même repère : altitude, vitesse et horizon sont donc les mêmes de part et d'autre. Le soleil aussi. Le changement tombe au cœur du banc (`CROSSING`, 34 à 34,4 s, vers 340 m), quand la brume bouche toute l'image. Une brume égale (`FILL`) comble les trouées entre les bancs : l'image ne s'ouvre qu'une fois, vers 35,5 s.

**La planète n'est calculée qu'une fois.** À la confirmation, le globe confie la sienne (`PlanetStage.hand`) ; le film la reprend si la graine est la même (`take`). Elle est libérée dès la brume passée, ou au bout de 120 s si personne ne la reprend. Lancé seul (ou à la toute première partie), le film la calcule : étoiles, « La planète se forme… », et le temps du film attend. Au-delà de 240 s, ou si le pont manque, il part sans elle : étoiles, brume, rive. Le film court (déjà vu, à partir de 46 s) n'en veut pas.

**Réglage vidéo.** Ni le globe ni le film ne lisent la qualité choisie dans les options : même image pour tous. `contact_sheet.gd` écrit au journal ce qui est en vigueur (ligne `SHEET:`).

Le cap d'arrivée se choisit sur la carte (`_best_bearing`) : sol bas sous la descente, de l'eau devant. Aucune coordonnée n'est écrite dans le code.

### Fichiers (`godot/`)

| Fichier | Rôle |
|---|---|
| `opening/opening_proof.gd` | la séquence (clés de vol, textes, passage de la main) |
| `opening/planet_stage.gd` | la planète du film : reprise du globe ou calculée, cap d'arrivée, œil |
| `opening/world.gdshader` | la planète, le banc de brume, puis le bord de l'eau |
| `opening/world.gdshaderinc`, `drop.gdshader` | le bord de l'eau et la goutte |
| `opening/ocean/` | houle par FFT |
| `opening/data/` | trois textures de sol (Poly Haven) |
| `opening/contact_sheet.gd` | captures à plusieurs instants |
| `scenes/opening_proof.tscn` | la scène |
| `audio/ambience/opening_soundtrack.gd` | bande son (direction son) |

### Lancer et capturer

```powershell
& "T:\tools\godot\4.8\Godot_v4.8-stable_win64_console.exe" --path T:\propagule\godot res://scenes/opening_proof.tscn -- --site=red_pit --seed=1
```

| Argument | Effet |
|---|---|
| `--at=S` | démarre à S secondes (après 34,4 s : sans planète) |
| `--profile` | écrit le coût graphique par acte (lignes `OPENING:`) |
| `--seed=N` | la planète, si le film est lancé seul |
| `--site=<id>` | lieu d'arrivée |

Plusieurs instants d'un coup (temps croissants, dossier absolu existant). Tant que la planète est à l'image, chaque instant attend que le sol soit arrivé :

```powershell
& "T:\tools\godot\4.8\Godot_v4.8-stable_win64_console.exe" --path T:\propagule\godot --script res://opening/contact_sheet.gd -- --times=2,10,20,30,40,46,55 --dir=T:\propagule\out\ouverture --seed=1 --site=red_pit
```

Dans le jeu : `-- --start=opening`. Échap, Entrée, Espace ou A sautent à l'éveil (53,5 s), même pendant l'attente. Si l'ouverture a déjà été vue (`user://memory.cfg`), le jeu la reprend à 46 s.

### Régler

Dans `opening_proof.gd` : `FLIGHT` (trajectoire), `START` (altitudes de départ admises), `DAWN` et `SUN` (lever du jour), `BANK` et `CROSSING` (brume, instant du changement), `LINES` (textes), `APPROACH` (entrée dans la goutte), `SWELLS` (vagues), `DURATION`, `WAKE_AT`, `HAND_OVER_AT`. **`BANK`, `CROSSING` et le vol de 33 à 36 s se règlent ensemble** : le banc (`PUFF`, `WIDE` dans `world.gdshader`) est posé sur la route de l'œil. Dans `planet_stage.gd` : `FILM` (exposition de nuit et de jour, accordée à celle du bord de l'eau), `TURNING`. L'aspect de chaque lieu est dans `OPENING` de `landscape/place.gd`. Aucun réglage du menu Image ne concerne l'ouverture.

## Limites connues

- Le lieu caché n'a jamais été cliqué à la main (CHECKLIST) ; un clic simulé l'ouvre de nuit, pas de jour.
- Fermer la fenêtre pendant le calcul attend la fin de la carte : quelques secondes sans image, sans erreur.
- Les nuages glissent d'un bloc, lentement, d'est en ouest et retour : ils ne se déforment pas.
- Si la carte des nuages ne peut pas être calculée, le globe garde les bancs du satellite.
- L'ouverture n'a pas été jouée de bout en bout à la main (CHECKLIST).
- La rive vue sous la brume a le type du lieu, pas sa forme : une anse vue de haut n'est pas celle où l'on arrive.
- La chronologie d'après les bâtisseurs est peu montrée.
- **Coût non mesuré** pour cette page (`--profile` existe, aucun chiffre relevé ici).
- Sans carte de calcul, la houle retombe sur des vagues simples.

## Sources et licences

| Source | Licence | Usage |
|---|---|---|
| Poly Haven (trois textures) | CC0 | sable, roche, mousse de l'ouverture |
| [GodotOceanWaves](https://github.com/2Retr0/GodotOceanWaves) (commit a171446) | MIT | `opening/ocean/` |

Détail dans [THIRD_PARTY.md](../../THIRD_PARTY.md). Design : [propositions/ouverture.md](../propositions/ouverture.md), [propositions/monde.md](../propositions/monde.md).
