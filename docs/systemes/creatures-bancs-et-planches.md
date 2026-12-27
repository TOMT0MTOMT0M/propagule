# Bancs d'essai et planches

Entrée : [creatures.md](creatures.md). `film.gd`, `flight_film.gd` et `veil_film.gd` sont en cours de modification : les arguments ci-dessous sont ceux de l'état commité.

## Avant de lancer

1. **DLL à jour** : seule `dir-technique` la construit ([pont.md](../studio/pont.md)).
2. **Une seule fenêtre Godot à la fois** pour la direction. Le verrou est le dossier `out/essaim/dir-creatures/godot.lock` : le créer (`mkdir`, qui échoue s'il existe) avant de lancer, le supprimer après. Pendant la copie de la DLL, il est tenu avec un fichier `PAUSE-DLL.txt`. Cet usage n'est écrit que dans le tableau de la direction.
3. Godot : variable `PROPAGULE_GODOT`, sinon `T:/tools/godot/4.8/Godot_v4.8-stable_win64_console.exe`.
4. `--headless` ne dessine rien : il faut une fenêtre.

Forme générale (Git Bash), arguments de la scène après `--` :

```bash
"$PROPAGULE_GODOT" --path godot res://locomotion/veil_film.tscn --fixed-fps 60 -- --shots=C:/chemin/absolu
```

## Les scènes

| Scène | Montre |
|---|---|
| `scenes/locomotion_proof.tscn` | sept corps pilotables |
| `locomotion/film.tscn` | 30 s : pas, trot, galop, sauts, quadrupède, bipède, six pattes |
| `locomotion/flight_film.tscn` | 43 s : envol, battu, plané, virage, atterrissage, plongée |
| `locomotion/veil_film.tscn` | douze vignettes des ailes et des chairs |
| `scenes/creature_proof.tscn` | studio photo de peaux fixes précalculées |

## Shaders des bancs seulement

Aucun ne sert dans le jeu.

- `godot/creature/shaders/hair.gdshader` : le duvet des peaux fixes, un ruban courbé par instance. Appelé par `creature_proof.gd` (`_hair`), pour la seule créature 1 (`hair` = 18 000 dans `skin_presets.gd`). Réglages : `width`, `root_color`, `tip_color`. Limite : ni vent, ni eau, ni os ; le pelage du jeu est `down.gdshader` ([peau](creatures-peau.md)).
- `godot/creature/shaders/studio_sky.gdshader` : le ciel du studio photo, une boîte à lumière et une bande froide sur fond sombre. Appelé par `creature_proof.gd` (`_environment`). Réglages : `tint`, `level`. Limite : place et taille des lumières écrites dans le shader.
- `godot/locomotion/shaders/soil.gdshader` : le sol d'essai, terre sèche et mousse rase sur le plat. Appelé par `locomotion/ground.gd`, que chargent `locomotion_proof.gd`, les films qui en héritent et `creature_proof.gd` (corps qui marchent). Réglage : la texture `grain`. Limite : couleurs écrites dans le shader, ni pluie ni trace ; le sol du jeu est ailleurs ([sol du monde](sol-du-monde.md)).

## Touches de `locomotion_proof`

ZQSD ou flèches ; Maj courir ; Espace sauter, tenu : voler ; Ctrl piquer ou plonger ; X freiner ; souris et molette ; V crier ; 1 à 7 ou Tab changer de corps ; B voir les appuis ; Échap libère la souris. Manette : stick gauche, gâchettes, A, B, X, Y.

La 4 (éventail) vole, la 5 (dalle) nage. La mare est en x = 40, z = -46.

## Arguments

| Scène | Arguments |
|---|---|
| `locomotion_proof` | `--creature=0..6`, `--gait=walk\|trot\|gallop\|run`, `--view=chase\|side`, `--sheet=chemin.png`, `--jump=seconde`, `--metrics=secondes`, `--demo`, `--clock` (temps par étape, lignes `CLOCK` à la fermeture), `--trace=dossier` (pose enregistrée image par image, voir [creatures-optimisations.md](creatures-optimisations.md)) |
| `film` | ceux du dessus ; se ferme seule. Pour enregistrer : `--write-movie fichier` et `--fixed-fps 30` (avant `--`) |
| `flight_film` | idem, plus `--shots=dossier` (une image par demi-seconde) |
| `veil_film` | `--shots=dossier`, `--only=repos,depliage,plane...`, `--film` (sans arrêt, pour `--write-movie`), `--end=secondes`, `--wind=x,z`, `--body=numéro` (3 par défaut) |
| `creature_proof` | `--creature=0..2`, `--view=wide\|close\|macro` ; au clavier : flèches, Tab |

Créer le dossier de `--shots` avant (non vérifié : s'il est créé par le script).

Prise de vue des peaux fixes : `godot/creature/tools/shoot.sh <0..2> <vue> <sortie.png>`. Capture générale : `bash scripts/shot.sh <scène> <sortie.png>`.

Sans fenêtre : `cargo run -p creature_mesh --example families`, `--example senses`, `--example fauna` (voir [faune](creatures-faune.md)).

## Où vont les captures

`out/essaim/dir-creatures/lot-<nom>/` (un dossier par lot : `a`, `a2`, `b`, `b2`, `c`, `c2`, `o`, `r2`, `t`), avec des sous-dossiers `tour-1`, `tour-2`... et une planche d'ensemble. `out/` n'est pas dans le dépôt.

## Juger une planche

1. **Lire le journal d'abord** : aucun `SCRIPT ERROR`, `SHADER ERROR` ni `ERROR:`. Un code 0 de Godot ne prouve rien.
2. **Lire les mesures** : `VEIL_FAULTS`, `VEIL crossed`, lignes `LOCO`.
3. **Ouvrir soi-même chaque image.** La parole de l'agent qui l'a produite ne suffit pas.
4. Dire, vignette par vignette, ce qui est bon et ce qui est faux, avec le numéro.
5. Questions utiles : comprend-on le geste sans légende ? rien ne traverse ni ne flotte ? lisible à la distance de jeu ? étrange sans être un animal connu ? cela fait-il encore « prototype » ?
6. Une planche fixe ne juge pas la fluidité : film pour les allures, les chairs et l'atterrissage.
7. Noter le verdict dans [dir-creatures.md](../studio/dir-creatures.md), avec le chemin de la planche.
