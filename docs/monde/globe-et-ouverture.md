# Globe et ouverture

Page lue le 22/12/2026 vers 14 h.

## Le globe : choisir son lieu de naissance

On fait tourner la Terre vers l'an 6200 et on choisit un des neuf sites listés. Un clic sur un repère ouvre une fiche (température, salinité, lumière, difficulté) avec le bouton « Naître ici ». Un dixième lieu, caché, n'est pas listé : un lac parfaitement rond qu'on ne peut cliquer que de nuit et de près. Le trait de côte vient du relief réel et d'un niveau de mer, calculé au pixel.

### Fichiers (`godot/`)

| Fichier | Rôle |
|---|---|
| `globe/globe_proof.gd` | scène du choix : caméra, saisie, fiche, confirmation |
| `globe/sites.gd` | les neuf sites (nom, lieu, position, fiche) |
| `globe/site_card.gd`, `globe/site_markers.gd` | fiche et repères |
| `globe/planet.gdshader` | la planète |
| `globe/data/*.res` | altitude, couleur, masques, nuages |
| `globe/tools/bake_globe.py`, `pack_globe.gd` | préparent ces cartes |
| `ui/caption.gd` | légendes en vésicule de verre (titre et aide) |
| `scenes/globe_proof.tscn` | la scène |

### Sites

`low_streets`, `meltwater_pool`, `red_pit`, `chimneys`, `brine`, `sunken_marsh`, `white_lagoon`, `iridescent_slick`, `two_water_lake`. Caché : `silent_ring`. Les positions sont notées « provisoires » dans le code.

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
| `--site=<id>` | ouvre la fiche du site |
| `--night` | côté nuit |
| `--at=lon,lat` | direction du regard |
| `--far=2.6` | distance (1,55 à 5,5) |

Capture (Git Bash) :

```bash
SHOT_ARGS="--site=brine --night" bash scripts/shot.sh scenes/globe_proof.tscn out/globe.png
```

Dans le jeu : `-- --start=globe`. À la confirmation, la scène émet `site_chosen(id)` et écrit `GLOBE: site <id>`.

Refaire les cartes (seulement si les sources changent) : `python -P godot/globe/tools/bake_globe.py <etopo1.nc> <blue_marble.jpg> <dossier>`, puis Godot avec `--headless --script res://globe/tools/pack_globe.gd -- <dossier>`.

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

- Le lieu caché n'a jamais été cliqué à la main (CHECKLIST).
- L'ouverture n'a pas été jouée de bout en bout à la main (CHECKLIST) ; côte et étoiles non vérifiées.
- La chronologie de la Terre après les humains est peu montrée.
- Le chargement des cartes du globe n'est pas découpé ; le jeu les lit pendant le voile.
- **Coût non mesuré** pour cette page (`--profile` existe, aucun chiffre relevé ici).
- Sans carte de calcul, la houle retombe sur des vagues simples.

## Sources et licences

| Source | Licence | Usage |
|---|---|---|
| ETOPO1 (NOAA NCEI) | domaine public aux États-Unis | relief et masques du globe |
| Blue Marble (NASA) | images NASA, crédit demandé | couleur du globe, carte de l'ouverture |
| Poly Haven (trois textures) | CC0 | sable, roche, mousse de l'ouverture |
| [GodotOceanWaves](https://github.com/2Retr0/GodotOceanWaves) (commit a171446) | MIT | `opening/ocean/` |

Détail dans [THIRD_PARTY.md](../../THIRD_PARTY.md). Design : [propositions/ouverture.md](../propositions/ouverture.md), [propositions/monde.md](../propositions/monde.md).
