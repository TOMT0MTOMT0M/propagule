# La construction du corps

État au 23/12/2026 : la construction entière sert dans l'éditeur (la Trame, spec [011](../specs/011-la-trame-editeur-de-creature.md)) ; le mode « os seuls » est écrit et prouvé au banc, **pas encore appelé** par l'éditeur. Non jugé par Tom. Mise en image vérifiée sur planches (`out/essaim/dir-creatures/lot-t/tour-final/`), son non entendu. Entrée : [creatures.md](creatures.md).

## Ce que fait l'animation

Pour une recette donnée, le corps calculé se construit sous les yeux du joueur, en 7 s par défaut, sans recalculer de maillage. Tout l'aspect ne dépend que de l'avancement `t` (0 à 1) : on peut avancer, s'arrêter et reculer.

| Étape | `t` | Ce qu'on voit |
|---|---|---|
| `bones` | 0 à 0,30 | colonne vertèbre par vertèbre avec ses côtes, membres qui bourgeonnent à leur attache, crâne, orbites, mandibules, doigts ; chaque os dure selon sa longueur et se pose avec un petit rebond |
| `muscles` | 0,30 à 0,60 | la chair « écorchée » gagne sur les os, fibres dans le plan de la peau le long des os qu'elle recouvre, tendons clairs aux bouts des os des membres, fascia clair sur l'échine, gros muscles en avance ; puis les pattes se replient l'une après l'autre, ou les ailes battent |
| `parts` | 0,60 à 0,71 | la mâchoire s'ouvre ; les globes des yeux apparaissent et cherchent la caméra |
| `skin` | 0,71 à 0,91 | la peau se referme du ventre vers le dos, bord humide ; duvet, organes et voiles arrivent en fondu à la fin |
| `breath` | 0,91 à 1 | le motif finit de s'étaler, la cage se soulève, deux clignements, le corps se tasse sur ses pattes |

## Os seuls (D5)

`setup_bones(recette, apparence, pièces)` montre le squelette sans calculer de peau ; `t` s'arrête à 0,30.

- Rappelé avec une autre recette, il garde les os montrés jusqu'à ce que les suivants soient prêts. Les os de même rôle glissent alors de l'un à l'autre en `glide_seconds` (0,25 s) ; un rameau neuf sort de son attache, un rameau qui n'existe plus y rentre. Avec les animations réduites (`Membrane.reduced`), l'échange est immédiat.
- Plusieurs demandes de suite : seule la dernière est montrée.
- `grow_flesh()` lance la peau. Les os ne bougent pas pendant l'attente ; quand `has_flesh()` devient vrai, `advance` dépasse 0,30. À redemander après chaque changement de squelette. Demander un autre squelette sur un corps en chair ramène `t` à 0,30 d'un coup : rembobiner avant.
- Le crâne a besoin des yeux et de la bouche, que seule la peau donne exactement. `head_guess.gd` les estime avec les règles de `creature_mesh::coat` ; écart mesuré avec la peau : 9 mm au plus sur les quatre familles, rattrapé par un glissement. Si `coat.rs` change ses règles, ce fichier doit suivre.
- Le calcul des pièces se fait dans un fil, pour les deux modes. La peau se monte en trois images au lieu d'une.

Mesures sans affichage, machine occupée, à confirmer au calme (23/12/2026). Squelette montré en 22 à 64 ms (une fois 222 ms, avec le jeu lancé à côté), contre 3,5 à 20 s de peau à froid ; pire image du fil principal : moins de 9 ms (121 ms cette même fois, au premier corps). Montage de la peau : 37 à 306 ms sur la pire image, contre 376 à 2 263 ms avant ; le reste est surtout dans `LivingSkin.dress`, à découper.

## Fichiers

| Fichier | Rôle |
|---|---|
| `godot/creature/build/body_build.gd` | le nœud `BodyBuild` : montage, étapes, signaux |
| `godot/creature/build/body_job.gd` | ce qui se calcule dans un fil : pièces, ordre de pousse, boîtes |
| `godot/creature/build/bone_view.gd` | maillages des os, leur pousse, passage d'un squelette à l'autre |
| `godot/creature/build/head_guess.gd` | yeux et bouche estimés sans la peau |
| `godot/creature/build/build_bone.gdshader` | ivoire mat, pores, cartilage |
| `godot/creature/build/build_muscle.gdshader` | chair écorchée, front de croissance, bouche |
| `godot/creature/build/build_proof.gd`, `.tscn` | scène de preuve |
| `godot/creature/shaders/skin.gdshader` | crochet de révélation (groupe `build`) |

Réutilisés sans changement : `living_skin.gd` (peau, yeux, duvet, organes), `veil_sheet.gd` (voiles), `locomotion/body_plan.gd` (os, pattes, ailes).

## API du nœud

`const BodyBuild := preload("res://creature/build/body_build.gd")`, puis `add_child(BodyBuild.new())`.

| Fonction | Effet |
|---|---|
| `setup(recipe, look) -> bool` | lit la recette et lance la peau dans un fil ; `look` : la même apparence que pour `LivingSkin` (`SkinPresets.walker`, avec `organs` ou `heritage`) ; faux si la recette est invalide |
| `setup_bones(recipe, look, parts := []) -> bool` | les os seuls ; `parts` : celles de `TrameSim.compose()`, sinon yeux et bouche d'office ; faux si la recette est invalide, ce qui est montré ne bouge pas |
| `grow_flesh()` | demande la chair et la peau des os montrés |
| `has_flesh()` | chair et peau montées, `t` peut dépasser 0,30 |
| `is_ready()` | après `setup` : le corps est monté ; après `setup_bones` : les os sont montrés |
| `advance(delta)` | avance de `delta` secondes à la vitesse `rate` |
| `seek(t)` | saute à `t` ; n'émet pas les os ni les pièces franchis |
| `replay(seconds := 2.0)` | repart de zéro, en `seconds` |
| `bounds()` | boîte du corps au repos, pour cadrer |
| `current_stage()` | nom de l'étape |

| Propriété | Défaut | Sens |
|---|---|---|
| `duration` | 7,0 | secondes à `rate` = 1 |
| `rate` | 1,0 | vitesse ; 0 arrête, négatif recule |
| `auto` | vrai | avance seul ; faux si l'appelant appelle `advance` |
| `glide_seconds` | 0,25 | passage d'un squelette au suivant ; 0 : immédiat |
| `gaze_target` | `INF` | point regardé (monde) ; `INF` : la caméra |
| `t` | 0 | avancement, en lecture |

| Signal | Quand |
|---|---|
| `built` | le corps est prêt, chair et peau comprises |
| `bones_shown` | os seuls : le squelette demandé est à l'écran, son glissement commence |
| `stage_started(nom)` | à l'entrée d'une étape, en avant comme en recul |
| `stage(nom, progression)` | à chaque `advance` ; la progression peut reculer |
| `stage_finished(nom)` | à la sortie d'une étape en avançant |
| `bone_set(longueur_m, position)` | un os se pose ; une fois par os et par passage vers l'avant ; repère du corps |
| `part_set(kind)` | `&"mouth"` ou `&"eye"` |

Les noms sont ceux de `godot/audio/trame/trame_sound.gd` : relier chaque signal à la méthode de même nom. Le signal `breath_wanted` du son reste à relier par l'écran.

## Régler

- Durée : `duration`, ou `replay(2.0)` pour la version accélérée.
- Part de chaque étape : `EDGES` dans `body_build.gd`.
- Couleurs de la chair : `deep_color`, `red_color`, `rose_color`, `tendon_color` de `build_muscle.gdshader`.
- Couleurs des os : `ivory`, `marrow`, `cartilage` de `build_bone.gdshader`.
- Crochet de la peau : `build_front` (0 à 1,4 ; 2 = finie, défaut), `build_reveal` (1 = motif partout, défaut), `build_foci`, `build_span`. Ces quatre réglages n'existent que dans `skin_build.gdshader`, que `body_build.gd` (`_pose`) met tant que la peau ou le motif gagne le corps ; fini, il reprend `skin.gdshader`, celui du jeu, sans `discard`. Les deux partagent leur code et leurs réglages.

## Scène de preuve

`godot --path godot res://creature/build/build_proof.tscn` (Godot 4.8, fenêtre obligatoire).

Touches : 1 à 5 change de corps (héritière, chasseuse, Aplomb de `FaunaSim`, espèce de `FaunaSim`, éventail), Espace rejoue, F rejoue en 2 s, R recule, P pause, flèches gauche et droite font glisser.

Arguments après `--` :

| Argument | Effet |
|---|---|
| `--body=n` | corps de départ, 0 à 4 |
| `--sheet=<dossier absolu>` | écrit `planche_<corps>.png` (12 vignettes, 3 × 4, 1920×1440), imprime le compte des signaux, quitte |
| `--at=0.2,0.5` | images pleines à ces instants dans `--out`, quitte |
| `--film` | écrit une construction en images (30 par seconde) dans `--out=<dossier>`, quitte |
| `--bones` | quatre familles, sept choix de squelette chacune, temps imprimés, `BONES: PASS` ou `FAIL` ; marche avec `--headless`, environ 20 s |
| `--bones-sheet=<dossier>` | `planche-os.png` : une famille par rangée ; hérité, petit, grand, pattes longues |
| `--bones-film=<dossier>` | images d'une suite de changements puis de la peau qui se referme ; `--body=0..3` choisit la famille |
| `--out=<dossier absolu>` | dossier des images de `--at` et `--film` |
| `--zoom=f` | distance de la caméra, 1 par défaut |
| `--views=deg` | azimut de la caméra |

Planche : `godot --path godot res://creature/build/build_proof.tscn -- --body=0 --sheet=<dossier>`.

Film :

```
godot --path godot res://creature/build/build_proof.tscn -- --body=0 --film --out=<dossier>
ffmpeg -framerate 30 -i <dossier>/film_%04d.jpg -vf "crop=trunc(iw/2)*2:trunc(ih/2)*2" -c:v libx264 -pix_fmt yuv420p construction.mp4
```

Le film est muet. `--write-movie` de Godot marche aussi mais sort en 1152×648.

## Limites connues

- La « chair » est la peau rendue autrement : pas de muscles en volume, et ils ne se gonflent que de ce que la peau sait déjà (`tone`).
- Les ventres musculaires sont une règle générale (dix quartiers au plus autour de chaque segment), pas des muscles nommés : ne pas y chercher le deltoïde. Un os en travers de la peau (épaule, bassin) laisse sa place à ses voisins. Vu sur trois corps : quadrupède (graine 1, espèce 32), bipède (39), la Filante.
- La mâchoire s'ouvre en déformant le museau ; la cavité est peinte, pas creusée.
- Les os sont déduits des capsules de la recette : ce n'est pas une anatomie exacte.
- Les voiles sont montrées au repos, sans les plis d'aile de la rive ; elles arrivent en simple fondu.
- Les rayons d'aile restent des os nus jusqu'à la peau, très fins vus de loin.
- Les yeux portés par un pédoncule (éventail) donnent des anneaux au bout d'une tige, sans crâne autour.
- `setup_bones` ne tue pas un calcul de peau en cours : il finit dans son fil, sans être montré. Seuls un nouveau `grow_skin` et la fin du corps l'arrêtent (`Stop`).
- Une grande voilure sort un peu du cadre de la scène de preuve : la caméra suit le corps.
- La peau de construction n'est chauffée que par les étapes 0,66 et 0,86 de `WARM_STEPS` (`editor/trame_stage.gd`), et celle du jeu par le corps vivant montré juste après : ne pas retirer l'un ou l'autre, le passage de l'une à l'autre (vers 0,94) se compilerait à l'écran.
- Performance non mesurée.
