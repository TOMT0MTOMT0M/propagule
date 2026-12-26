# Le son de la Trame

Mis à jour le 26/12/2026.

La Trame est l'éditeur de créature à la sortie de l'eau ([spec 011](../specs/011-la-trame-editeur-de-creature.md)). `godot/audio/trame/trame_sound.gd` sonorise ses gestes et la construction du corps (os, muscles, peau, première inspiration). Retour à [la vue d'ensemble](README.md).

```gdscript
const Sound := preload("res://audio/trame/trame_sound.gd")

var sound := Sound.new()
add_child(sound)
sound.breath_wanted.connect(_first_breath)   # à vous de jouer l'inspiration
sound.open()
sound.gesture(&"diet", 0.4)                  # prix dépensé, 0 à 1
sound.stage(&"bones", 0.2)                   # à chaque image pendant la construction
sound.bone_set(0.25, Vector3(0.4, 0.0, 0.0))
```

Les sons sont préparés à l'entrée du nœud dans l'arbre, dans des fils de travail (voir [Banque et cache](#banque-et-cache)). **Tout appel avant la fin est sans effet** (`is_ready()`). Le nœud continue en pause.

## L'API

| Appel | Effet |
|---|---|
| `open()`, `close()` | eau à l'ouverture et à la fermeture de l'écran |
| `gesture(kind, cost)` | `kind` : `diet`, `mouth`, `eyes`, `frame` ; `cost` 0 à 1, trois paliers de hauteur (plus cher, plus grave) |
| `refuse()` | choix trop cher |
| `stage_started(nom)`, `stage(nom, progression)`, `stage_finished(nom)` | étapes de construction, progression 0 à 1 |
| `bone_set(length_m, position)` | un os se dépose |
| `part_set(kind)` | `mouth` ou `eye` (au singulier) |
| `is_ready()` | les sons sont prêts |
| signal `breath_wanted` | 0,5 s de silence après le début de l'étape `breath` : jouer l'inspiration |

## Les étapes et les plages

- `bones` : un grain continu. `muscles` : un frottement. `skin` : un souffle qui s'assombrit (de 1900 à 170 Hz) et s'éteint en se fermant. `breath` : silence puis le signal. L'étape `parts` de l'animation n'a pas de couche continue : ses sons viennent de `part_set`.
- Les couches suivent la **vitesse** de la progression : plein niveau à 0,55 par seconde, muettes si la progression s'arrête. Relâcher, reprendre ou reculer ne fait pas de clic.
- **Longueur d'os** : de 0,03 m (note la plus aiguë) à 1,2 m (la plus grave), sur les notes du motif.
- **Largeur** : `position.x` à ±1,5 m place l'os tout à fait sur le côté.

Les os et les pièces vont sur le bus `Sfx`, les gestes, `refuse`, `open` et `close` sur `Ui`.

## Ce qui est branché

- **L'écran** `godot/editor/trame.gd` appelle `open`, `close`, `refuse` et `gesture` ; le jeu l'ouvre à la sortie de l'eau.
- **La construction** (`godot/creature/build/body_build.gd`) émet des signaux de mêmes noms et signatures, reliés au son par `godot/editor/trame_breath.gd`.

## Banque et cache

- 134 sons, une tâche par son en basse priorité (`Voices.names()`, `Voices.render(nom)`). Chaque son a sa propre graine : l'ordre et le fil ne changent rien au résultat.
- **Disque** : `user://audio_cache_trame`, fichiers `<nom>.<empreinte>.res`. L'empreinte est `v<VERSION>` plus un MD5 de `trame_voices.gd` et `sound_canvas.gd`. Dans un jeu exporté, augmenter `VERSION` (`trame_sound.gd`) quand une recette change.
- **Mémoire** : la banque est `static`, gardée d'une ouverture à l'autre et rendue quand la racine de l'arbre se ferme.
- **Fermer avant la fin** n'attend rien : les sons pas commencés sont abandonnés, ceux en cours finissent dans leur fil et resservent. L'ouverture suivante ne demande que ce qui manque. Quitter le jeu attend au plus les sons en cours.
- **Ménage** : l'empreinte en cours et la plus récente des autres sont gardées (`drop_stale_files` de `sound_bank.gd`), pour que deux versions du jeu lancées tour à tour ne se vident pas le cache.

## Essayer

```bash
godot --headless --path godot --script res://audio/trame/trame_proof.gd -- --out=T:/propagule/out/studio/son/wav
```

Écrit chaque recette (`trame_*.wav`), les gestes (`trame_gestes`), une construction (`trame_construction`) et une construction interrompue (`trame_interrompue`), avec les mêmes règles que le nœud. Échos et réverbération n'y sont pas.

## Régler

Niveaux des couches : `LAYER_DB` (`trame_mix.gd`), réglé pour que muscles et peau passent 2 à 5 LU sous les os au pas de la Trame (chair en 2,4 s) ; mesures dans [mixage-et-bus.md](mixage-et-bus.md#la-cellule-la-goutte-et-la-construction). À un pas plus lent, une couche suit moins haut : c'est la loi de vitesse (`FULL_SPEED`), pas un défaut de réglage. Niveaux des sons brefs : les méthodes du même fichier. Recettes : `trame_voices.gd`.

## Limites connues

- Jamais écoutée. Doutes : succion de la bouche (assombrie au lot 10), peau qui peut sonner « whoosh ».
- Niveaux non calés contre la musique (vers -27 LUFS).
- Variantes des gestes jugées presque identiques : en cours de correction au 22/12/2026.

## Sur la vraie animation (lot 14, `304d6c8`)

Mesuré sur `BodyBuild` (`creature/build/body_build.gd`) par la preuve `audio/trame/trame_live_proof.gd` : le contrat de signaux est respecté. L'étape des os dure 2,5 s pour environ 49 os (22 ms d'écart médian, jusqu'à 14 en un dixième de seconde) : un os qui arrive moins de 28 ms après le précédent est tu (`BONE_GAP_S`, 45 ms à l'origine dans `trame_mix.gd`). Les prises d'un même geste restent à 23 cents au plus les unes des autres (le jeu est accordé en ré). Extrait : `out/studio/son/29-trame-vraie-construction.mp3`. Non écouté.

Depuis `31589d2` (direction créatures) les `bone_set` sortent espacés d'au moins 60 ms : le filtre `BONE_GAP_S` ne coupe plus rien et reste un garde-fou. Remesuré : écart médian 67 à 71 ms ; pour 48 à 51 os, les derniers chocs sortent 1,4 à 2 s après la fin de l'étape `bones`.
