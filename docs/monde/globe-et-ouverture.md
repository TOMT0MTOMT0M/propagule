# Globe et ouverture

Le globe : 25/12/2026. L'ouverture : page lue le 22/12/2026.

## Le globe : choisir son lieu de naissance

On fait tourner la planète de la partie, tirée de sa graine (décision 120), et on choisit un des neuf sites listés. Un clic sur un repère ouvre une fiche (température, salinité, lumière, difficulté) avec le bouton « Naître ici ». Un dixième lieu, caché, n'est pas listé : une lueur au sol, qu'on ne voit et ne clique que de nuit et de près.

La planète est celle du satellite ([technique/satellite.md](../technique/satellite.md)) : même nœud, `satellite/planet_view.gd`, mêmes hauteurs, mêmes couleurs. La place et la température des sites viennent de la carte (`PlanetMap.birthplaces()`, `overview(1)`).

**Attente.** La planète demande 8 à 17 s, davantage sur une machine chargée. La scène montre des étoiles qui tournent et « La planète se forme… » ; les touches n'y font rien. Pour l'appelant : poser `world_seed` avant `add_child` (sinon `--seed=`, sinon 1), puis `is_planet_ready()` et le signal `planet_ready`. Le signal part toujours : après 90 s, ou si le pont manque, une erreur va au journal et les fiches restent, sans planète.

### Fichiers (`godot/`)

| Fichier | Rôle |
|---|---|
| `globe/globe_proof.gd` | scène du choix : caméra, saisie, fiche, confirmation |
| `globe/sites.gd` | les neuf sites (nom, lieu, position, fiche) |
| `globe/site_card.gd`, `globe/site_markers.gd` | fiche et repères |
| `satellite/planet_view.gd` | la planète, commune avec le satellite |
| `globe/planet.gdshader`, `globe/data/*.res`, `globe/tools/` | la Terre d'avant ; plus lus par le globe |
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

## L'ouverture : de l'orbite à la goutte

Une séquence de 60 secondes, en un seul mouvement : la Terre de nuit, la descente, les nuages, la mer au ras de l'eau, une goutte, puis la cellule. La fin est la vraie scène de la partie, sans coupure. Elle arrive sur le site choisi, avec sa teinte de sol et d'eau, ses nuages et son relief (`landscape/place.gd`, `OPENING`). Trois phrases s'affichent.

### Fichiers (`godot/`)

| Fichier | Rôle |
|---|---|
| `opening/opening_proof.gd` | la séquence (clés de vol, textes, passage de la main) |
| `opening/world.gdshader`, `world.gdshaderinc`, `drop.gdshader` | le monde et la goutte |
| `opening/ocean/` | houle par FFT |
| `opening/data/` | cartes et textures, `pack.gd` les prépare |
| `opening/contact_sheet.gd` | captures à plusieurs instants |
| `scenes/opening_proof.tscn` | la scène |
| `audio/ambience/opening_soundtrack.gd` | bande son (direction son) |

### Lancer et capturer

```powershell
& "T:\tools\godot\4.8\Godot_v4.8-stable_win64_console.exe" --path T:\propagule\godot res://scenes/opening_proof.tscn -- --site=red_pit
```

| Argument | Effet |
|---|---|
| `--at=S` | démarre à S secondes |
| `--profile` | écrit le coût graphique par acte (lignes `OPENING:`) |
| `--site=<id>` | lieu d'arrivée |

Plusieurs instants d'un coup (temps croissants, dossier absolu existant) :

```powershell
& "T:\tools\godot\4.8\Godot_v4.8-stable_win64_console.exe" --path T:\propagule\godot --script res://opening/contact_sheet.gd -- --times=2,10,20,30,40,46,55 --dir=T:\propagule\out\ouverture
```

Dans le jeu : `-- --start=opening`. Échap, Entrée, Espace ou A sautent à l'éveil (53,5 s). Si l'ouverture a déjà été vue (`user://memory.cfg`), le jeu la reprend à 46 s.

### Régler

Tout est en constantes dans `opening_proof.gd` : `FLIGHT` (trajectoire), `LINES` (textes et instants), `APPROACH` (entrée dans la goutte), `SWELLS` (vagues), `DURATION`, `WAKE_AT`, `HAND_OVER_AT`. L'aspect de chaque lieu est dans `OPENING` de `landscape/place.gd`. Aucun réglage du menu Image ne la concerne.

## Limites connues

- Le lieu caché n'a jamais été cliqué à la main (CHECKLIST) ; un clic simulé l'ouvre de nuit, pas de jour.
- Fermer la fenêtre pendant le calcul attend la fin de la carte : quelques secondes sans image, sans erreur.
- Les nuages glissent d'un bloc, lentement, d'est en ouest et retour : ils ne se déforment pas.
- Si la carte des nuages ne peut pas être calculée, le globe garde les bancs du satellite.
- L'ouverture n'a pas été jouée de bout en bout à la main (CHECKLIST) ; côte et étoiles non vérifiées.
- La chronologie de la Terre après les humains est peu montrée.
- **Coût non mesuré** pour cette page (`--profile` existe, aucun chiffre relevé ici).
- Sans carte de calcul, la houle retombe sur des vagues simples.

## Sources et licences

| Source | Licence | Usage |
|---|---|---|
| ETOPO1 (NOAA NCEI) | domaine public aux États-Unis | cartes de la Terre d'avant (`globe/data`) |
| Blue Marble (NASA) | images NASA, crédit demandé | carte de l'ouverture, et couleur de la Terre d'avant |
| Poly Haven (trois textures) | CC0 | sable, roche, mousse de l'ouverture |
| [GodotOceanWaves](https://github.com/2Retr0/GodotOceanWaves) (commit a171446) | MIT | `opening/ocean/` |

Détail dans [THIRD_PARTY.md](../../THIRD_PARTY.md). Design : [propositions/ouverture.md](../propositions/ouverture.md), [propositions/monde.md](../propositions/monde.md).
