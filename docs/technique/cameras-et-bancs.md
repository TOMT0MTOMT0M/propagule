# Caméras, bancs de bêtes et sonde du relief

État au 26/12/2026 ([spec 031](../specs/031-outils-de-tournage.md)). Des scripts pour regarder ou filmer de près un bout du jeu. Ils posent une caméra, un corps, une heure : aucune règle, et aucun fichier du jeu ne les charge. Pour en tirer un film monté, voir [tourner-un-film.md](tourner-un-film.md).

## Lequel prendre

| Besoin | Script (`godot/tools/film/`) |
|---|---|
| Un lieu du monde ouvert, à la caméra libre, à une heure donnée | `monde.gd` |
| Pareil, quand l'heure avance vite (coucher, aube) : le soleil ne saute pas | `crepuscule.gd` |
| Un paysage dont le sol dévoile ses vrais triangles | `monde_maillage.gd` |
| Une bête de la faune dans sa vraie allure, suivie de côté | `faune_allures.gd` |
| Une bête en marche, coupée en peau, muscles et os | `corps_transparence.gd` |
| Le joueur suivi de près, avec ses vraies commandes | `jeu_pas.gd` |

Quatre fichiers ne se lancent pas seuls : `prise.gd` (options, garde-fou, monde ouvert sans enregistrement), `faune_outils.gd` (ouvrir le monde, trouver un groupe, mener la caméra), `studio_creature.gd` (lumière et sol du studio), `corps_film.gd` (le corps et la vie d'essai du joueur).

**Le mode d'emploi et un exemple de commande, essayé le 26/12/2026, sont en tête de chaque script.** Chaque option a une valeur par défaut : sans aucune option, `monde.gd` montre le lieu de naissance (une lande herbeuse, vue fixe) et `faune_allures.gd` y suit l'espèce 7 au pas, avec deux compagnes ; les deux ont été lancés ainsi et regardés le 26/12/2026.

## Lancer

Toujours par le jeton de fenêtre, avec des réglages à part : soit par la file de tournage (elle fait tout cela), soit à la main :

```bash
bash scripts/machine.sh                       # IMAGE: OUI ?
. scripts/window-token.sh && window_token_take "essai caméra" 120
mkdir -p out/film/essai/appdata
APPDATA="$(cd out/film/essai/appdata && pwd -W)" timeout 118 "${PROPAGULE_GODOT:-T:/tools/godot/4.8/Godot_v4.8-stable_win64_console.exe}" --path godot \
  --windowed --resolution 960x540 --fixed-fps 60 \
  --script res://tools/film/monde.gd -- --fresh --seed=1 --no-music --no-herds --at=7823,13243 --hour=0.6
window_token_release
```

- Le chargement du monde ouvert prend 20 à 40 s avant la première image utile.
- `--fixed-fps 60` est nécessaire : les scripts comptent le temps en images.
- `APPDATA` à part, toujours : sans lui, réglages vidéo et caches sont ceux de Tom.
- **La partie gardée n'est ni lue ni écrite.** Le monde s'ouvre toujours neuf (`--fresh` est admis, mais ne change rien), et `prise.gd` détourne ce qu'il enregistrerait vers `user://film-jetable.sav` avant de le tenir fermé. `jeu_pas.gd` écrit sa vie d'essai dans `user://film-joueur.sav.monde`, à lui seul.
- **Une option fausse arrête tout avant de charger le monde** : `FILM: FAIL <raison>`, code 1. Inconnue, donnée deux fois, sans sa valeur, nombre illisible, en trop ou hors bornes, mot hors liste, clés dont les instants reculent. Une option nouvelle se déclare dans les règles du script (`_rules`, ou au début de `_run`) ; celles que lit le décor sont dans `SCENERY` et `PLACE` (`prise.gd`).
- **Garde-fou de temps** : 400 s pour en arriver à `DEBUT` (100 s pour `--blanc`), puis le nombre d'images attendu plus trois secondes. Au-delà, `FILM: FAIL`, code 1.

**Lignes du journal, à ne pas changer** (la file de tournage les lit) : `FILM: DEBUT <image>` et `FILM: FIN <image>` bornent la partie utile, `FILM: FAIL <raison>` dit l'échec ; puis le script quitte. `MARK <repère> <image>`, `FAUNE:` et `CORPS:` sont des relevés.

## Bon à savoir

- **Faune** : le numéro d'espèce dépend de la graine **et** du lieu de naissance (`--seed`, `--site`). Garder `--off=dof` : le flou suit le joueur, caché, et brouille la bête.
- **`especes/`** (68 Ko) : les 52 espèces de la graine 1, lieu `meltwater_pool` (recettes et `species.json`), pour `corps_transparence.gd`. Mêmes numéros que `faune_allures.gd --seed=1 --site=meltwater_pool`. C'est un relevé du 26/12/2026 : si le générateur de faune change, il ne suit pas. Le refaire, ou relever une autre graine (dossier en `T:/…`), puis `--dossier=<dossier>` :

  ```bash
  bash scripts/sonde/sonde.sh faune.gd -- --seed=1 --site=meltwater_pool --sortie=T:/propagule/out/film/especes
  ```

  Ne pas prendre `cargo run --example species` à la place : il tire vingt espèces au lieu de 52, face à un autre corps de joueur et sans la carte du monde, donc ses numéros désignent d'autres bêtes. Pour la même raison, une vraie lignée, née d'un autre corps, a d'autres espèces que ce relevé.
- **`jeu_pas.gd --blanc`**, avec `--headless` : répétition sans fenêtre, qui dit si l'œil touche le sol ou une plante. À faire avant tout nouveau `--lieu`.
- **`monde_maillage.gd`** recopie le pas (0,375, 1,5 et 6 m) et la diagonale de la grille du sol (`_grid`, `open_ground.gd`). Si la grille change, les lignes ne tombent plus sur les triangles, sans erreur au journal. Limite connue : les arbustes et arbres tout proches, dessinés un par un, restent visibles après l'onde (c'était déjà le cas dans le film).
- **Muscles de la coupe** : une peinture sur la forme de la peau, dans un corps montré plein. Le jeu ne calcule ni viscères ni muscles un par un.

## La sonde : le relief sans ouvrir le jeu

`scripts/sonde/sonde.sh` interroge le monde (hauteur, lacs, arbres) sans affichage, en 30 s environ. Elle se fait un petit projet sous `out/sonde/` avec une copie du pont : le projet du jeu n'est pas ouvert, sa DLL reste libre.

| Commande | Rend |
|---|---|
| `bash scripts/sonde/sonde.sh lieux.gd -- --seed=1` | les lacs, les points hauts face à un lac, les rives profondes, les arbres autour |
| `bash scripts/sonde/sonde.sh faune.gd -- --lieux="41553,25431"` | les espèces de la graine, avec leur numéro, et les groupes autour de chaque lieu |
| `bash scripts/sonde/sonde.sh verif-plans.gd -- <fichier>` | pour chaque ligne à `--at=` et `--cles=` (une ligne finie par `\` se lit avec la suivante) : hauteur du sol et de l'eau, garde au sol et sur l'eau, plante la plus proche, horizon |

Verdict : `SONDE: PASS` ou `SONDE: FAIL <raison>`. Un script muet n'est pas cru : il doit finir par `<NOM>: PASS` ou `V fini`. Un fichier de plans sans trajet lisible est un échec. `INCOMPLET` sur une ligne `BOIS` : des arbres n'étaient pas arrivés, le compte est trop petit. Repère connu, graine 1 : sol à 32,3 m en `9850,14658`, au bord du grand lac (n° 8) ; cent mètres à l'est, en `9950,14658`, le fond est à 19,1 m sous une eau à 28,1 m.

`verif-plans.gd` recopie la courbe de `monde.gd` (`_along`) et la forme des clés de `prise.gd` (`keys`) : changer l'un, c'est changer l'autre.

## Ce que ces scripts lisent dans le jeu

GDScript n'interdit pas de lire un champ privé (`_nom`) : ces scripts le font, faute d'autre accès, et personne n'est prévenu quand le jeu change. Après un changement dans un fichier de gauche, chercher ici, puis lancer un essai court.

| Fichier du jeu | Champs et fonctions privés lus | Par |
|---|---|---|
| `world/open_world.gd` | `_light`, `_life`, `_herds`, `_lakes`, `_sea`, `_listen()` | `monde.gd` et ses deux filles, `faune_outils.gd` |
| | `_save`, `_file` (détournés, avec `launch`) | `prise.gd` |
| | `_since_save` | `jeu_pas.gd` |
| | `_camera`, `_trunks`, `_sound`, `_seed`, `_site` | `faune_outils.gd`, `faune_allures.gd` |
| | `_camera` (remplacée), `_den`, `_moves`, `_life`, `_lakes` | `jeu_pas.gd` |
| `world/open_life.gd` | `_layer` (l'interface, cachée), `_sim` | les trois, `jeu_pas.gd` |
| `world/open_herds.gd` | `_beasts`, `_kinds`, `_sim`, `_voices`, `_to_local()` | `faune_outils.gd` |
| | `_beasts` | `monde.gd` |
| | `_beasts`, `_kinds`, `_voices`, `_grow_kind()`, `_grow()`, `_obey()`, `_speak()`, `_to_world()` | `faune_allures.gd` |
| `world/open_camera.gd`, `shore/shore_camera.gd` | la signature de `follow()`, `_land` (classe fille) | `jeu_pas.gd` |
| `world/open_ground.gd` | `_near_tiles`, `_wide_tiles`, le pas de `_grid` | `monde_maillage.gd` |
| `world/open_land.gd`, `landscape/landscape_proof.gd` | `_cover`, `_sun` | `monde_maillage.gd`, `faune_outils.gd` |
| `landscape/trees/open_woods.gd` | `_tall` | `faune_allures.gd` |
| `landscape/trees/forest_skins.gd` | `_wrap()` | `monde_maillage.gd` |
| `shore/day_light.gd` | `_seen` (remis à zéro à chaque image) | `crepuscule.gd` |
| `locomotion/creature.gd` | `_skin`, `_skeleton`, `_taken` | `corps_transparence.gd` |
| | `_length()` | `faune_outils.gd` |
| `locomotion/rig.gd` | `_hiring` | `faune_outils.gd`, `jeu_pas.gd` |
| `creature/build/bone_view.gd` | `_material` | `corps_transparence.gd` |

Ils refont aussi, dans le même ordre, l'image d'`open_world.gd` (`_process`) : lumière, mer, bois, bêtes, sol, son, lacs. Un système ajouté à `_process` n'avance pas dans ces scripts tant qu'il n'est pas ajouté à `_stand` (`monde.gd`) et à `beat` (`faune_outils.gd`). `corps_transparence.gd` et `monde_maillage.gd` recopient en mémoire des shaders du jeu et y insèrent du code : un shader dont `fragment()` change de forme donne une `SHADER ERROR` ou un `FILM: FAIL`.

## Avant un export Steam

Ces scripts sont dans `godot/`, donc un export les emporterait. Il n'y a pas encore de fichier d'export (`export_presets.cfg`) : le jour où il est écrit, mettre `tools/film/*` dans ses filtres d'exclusion.
