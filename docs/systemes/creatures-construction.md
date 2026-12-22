# La construction du corps

État au 22/12/2026 : écrit, **pas encore branché** dans l'éditeur (la Trame, spec [011](../specs/011-la-trame-editeur-de-creature.md)), non jugé par Tom. Mise en image vérifiée sur planches (`out/essaim/dir-creatures/lot-t/tour-final/`), son non entendu. Entrée : [creatures.md](creatures.md).

## Ce que fait l'animation

Pour une recette donnée, le corps calculé se construit sous les yeux du joueur, en 7 s par défaut, sans recalculer de maillage. Tout l'aspect ne dépend que de l'avancement `t` (0 à 1) : on peut avancer, s'arrêter et reculer.

| Étape | `t` | Ce qu'on voit |
|---|---|---|
| `bones` | 0 à 0,30 | colonne vertèbre par vertèbre avec ses côtes, membres qui bourgeonnent à leur attache, crâne, orbites, mandibules, doigts ; chaque os dure selon sa longueur et se pose avec un petit rebond |
| `muscles` | 0,30 à 0,60 | la chair « écorchée » gagne sur les os, fibres le long de l'os porteur, tendons clairs, gros muscles en avance ; puis les pattes se replient l'une après l'autre, ou les ailes battent |
| `parts` | 0,60 à 0,71 | la mâchoire s'ouvre ; les globes des yeux apparaissent et cherchent la caméra |
| `skin` | 0,71 à 0,91 | la peau se referme du ventre vers le dos, bord humide ; duvet, organes et voiles arrivent en fondu à la fin |
| `breath` | 0,91 à 1 | le motif finit de s'étaler, la cage se soulève, deux clignements, le corps se tasse sur ses pattes |

## Fichiers

| Fichier | Rôle |
|---|---|
| `godot/creature/build/body_build.gd` | le nœud `BodyBuild` : montage, étapes, signaux |
| `godot/creature/build/bone_view.gd` | maillages des os et leur pousse |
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
| `is_ready()` | le corps est monté |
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
| `gaze_target` | `INF` | point regardé (monde) ; `INF` : la caméra |
| `t` | 0 | avancement, en lecture |

| Signal | Quand |
|---|---|
| `built` | le corps est prêt |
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
- Crochet de la peau : `build_front` (0 à 1,4 ; 2 = finie, défaut), `build_reveal` (1 = motif partout, défaut), `build_foci`, `build_span`. Aux défauts la peau du jeu a le même aspect qu'avant.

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
- La mâchoire s'ouvre en déformant le museau ; la cavité est peinte, pas creusée.
- Les os sont déduits des capsules de la recette : ce n'est pas une anatomie exacte.
- Les voiles sont montrées au repos, sans les plis d'aile de la rive ; elles arrivent en simple fondu.
- Les rayons d'aile restent des os nus jusqu'à la peau, très fins vus de loin.
- Une grande voilure sort un peu du cadre de la scène de preuve : la caméra suit le corps.
- Le crochet de `skin.gdshader` ajoute un `discard` au shader de tous les corps : coût non mesuré (à auditer).
- Performance non mesurée.
