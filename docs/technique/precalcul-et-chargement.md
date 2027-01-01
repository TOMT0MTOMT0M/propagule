# Précalcul et chargement

État au 22/12/2026. Lu dans `godot/bake/`, `godot/game/`, `godot/shore/`, `godot/landscape/`, `godot/ui/`. Rien n'a été lancé pour écrire cette page.

Plan des lots : [precalcul.md](../optimisation/precalcul.md). Diagnostic des gels de la rive : [chargement-rive.md](../optimisation/chargement-rive.md).

## Les pièces

| Fichier | Classe | Rôle |
|---|---|---|
| `bake/disk_cache.gd` | `DiskCache` | cache sur disque, `user://cache/` |
| `bake/loader.gd`, `bake/step.gd` | `BakeLoader`, `BakeStep` | chargement par étapes avec progression |
| `bake/curtain.gd` | `BakeCurtain` | rideau de chargement sobre |
| `ui/loading_veil.gd` | (hérite de `BakeCurtain`) | rideau « Membrane », celui que voit le joueur |
| `game/loading.gd` | | les chargements du jeu |
| `bake/warmup.gd` | `ShaderWarmup` | compile les shaders avant le jeu |
| `shore/shore_warm.gd` | | liste ce que la rive doit chauffer |

## Ce qui est branché aujourd'hui

| Quoi | Où | État |
|---|---|---|
| Rideau et étapes entre les écrans (menu, globe, ouverture, eau, rive) | `game/game.gd` par `Loading.behind` | branché |
| Paysage construit par étapes | `landscape_proof.gd` `build_steps`, appelé par `shore/shore_stage.gd` | branché |
| Étapes propres à la rive (chasseurs, gîte, météo, peaux, neige) | `shore_stage.gd` `_add_steps` | branché |
| Chauffe des shaders | dernière étape de la rive (`_step_warmup`) | branché, **rive seulement** |
| Chauffe du monde ouvert | l'eau (`open_world.gd`, `_warm_waters`, `under_water.gd`), la pluie (`open_rain.gd`), les nuages (`open_clouds.gd`), les bêtes (`world/herd_warmth.gd`, [troupeaux.md](../systemes/troupeaux.md)) | branché |
| Purge des `.tmp` au démarrage | `game.gd` `_ready` | branché |
| « Cache : X Mo — Vider » | `ui/image_menu.gd`, onglet Général | branché |
| Mettre un résultat de calcul en cache disque | | **pas branché** : aucun appel à `key`, `store_*` ou `load_*` hors des tests |
| `keep_sites` | | jamais appelé |
| `BakeLoader.add_task` et `add_resource` | | pas utilisés par le jeu |
| Chauffe pour la cellule, l'ouverture, le globe | | pas branché |

Terrain, rivière, pluie, imposteurs et peaux ne sont donc pas encore gardés sur disque. Les caches qui existaient avant (`user://landscape_*`, `user://audio_cache*`, shaders de Godot) sont à part : `DiskCache` ne les compte pas et ne les vide pas.

## `DiskCache`

Que des fonctions static, sans accès à la scène : utilisable depuis un fil.

```gdscript
var path := DiskCache.key("terrain", [resolution, iterations], 1, "low_streets")
var bytes := DiskCache.load_bytes(path)
if bytes.is_empty():
	bytes = compute()
	DiskCache.store_bytes(path, bytes)
```

| Fonction | Effet |
|---|---|
| `key(subject, parts: Array, version: int, site := "") -> String` | nom stable `<sujet>/[<site>/]<empreinte>.bin`. L'ordre des clés d'un dictionnaire ne change pas l'empreinte |
| `has(path) -> bool` | présent, en-tête et longueur cohérents (le contenu n'est pas relu) |
| `load_bytes(path)`, `load_image(path)`, `load_var(path, fallback)` | lire ; vide, `null` ou `fallback` si absent ou abîmé |
| `store_bytes(path, bytes, compress := false) -> bool` | écrire ; `compress` : zstd |
| `store_image(path, image, compress)`, `store_var(path, value, compress)` | idem ; `store_var` refuse les objets, `Callable`, `Signal`, `RID` |
| `purge_tmp()` | supprime les écritures interrompues |
| `keep_sites(count := 3)` | ne garde que les sites utilisés le plus récemment |
| `size_bytes() -> int` | poids total du cache |
| `clear()` | vide le cache, et rien d'autre |

- **Version** : à augmenter à la main quand le calcul change. Elle entre dans l'empreinte.
- **En-tête** (32 octets) : `PGCH`, version du format, drapeau zstd, longueurs, somme de contrôle.
- **Écriture** : dans un `.tmp`, puis renommage. L'entrée est complète ou absente.
- **Fichier invalide** : supprimé à la lecture, et le résultat est « absent ».
- **Chemins** : hors du cache, refusés.

Limites :

- la somme de contrôle détecte la corruption accidentelle, pas une falsification ;
- pas de taille maximale : seul `keep_sites` limiterait, et il n'est pas appelé ;
- `purge_tmp`, `keep_sites` et `clear` supposent qu'aucun fil n'écrit.

Dans le menu, « Vider » demande deux appuis. Il efface aussi les durées de chargement relevées.

## `BakeLoader` et `BakeStep`

```gdscript
var loader := BakeLoader.new()
add_child(loader)                 # obligatoire avant run()
veil.bind(loader)
loader.add_step(&"monde.sol", "Le sol prend forme", 2.0, _step_sol)
await loader.run()
loader.queue_free()
```

| Membre | Effet |
|---|---|
| `add_step(id, label, weight, run)` | `run` peut recevoir un `BakeStep` et peut attendre (`await`) |
| `add_resource(path, weight, label)` | lecture en fil, reprise par `resource(path)` |
| `add_task(id, label, weight, work)` | `work` dans `WorkerThreadPool` ; ni scène ni GPU |
| `run()` | exécute dans l'ordre ; des étapes peuvent être ajoutées en route |
| signaux | `step_started(id, label)`, `progress(ratio)`, `finished(timings)` |
| `failed` | étapes en échec au dernier `run()` |
| `timings_path` | durées relevées ; défaut `user://cache/timings.json` |

`BakeStep` : `set_total(n)`, `advance(n)`, `fail(raison)`, `ratio()`. Utilisable depuis un fil.

Règles de la progression :

- le poids d'une étape est sa durée du passage précédent sur cette machine ; au premier passage, le poids donné ;
- la barre ne recule pas, et n'avance que sur des comptes réels (jamais sur le temps écoulé) ;
- le chargeur attend deux images avant chaque étape, pour que le texte soit affiché ;
- une étape en échec donne un avertissement, et le chargement continue.

Le paysage de la rive a ses étapes dans `STAGES` (`landscape_proof.gd`). Poser `deferred_build = true` **avant** `add_child`, puis appeler `build_steps(loader)`. Sans cela, la scène se construit seule, d'un bloc. La rive écrit ses durées dans `user://cache/timings_shore.json`.

## `BakeCurtain`

Un `CanvasLayer` (couche 128) : fond opaque, une ligne, une barre fine. Il avale le clavier et la manette tant qu'il est baissé (`blocks_input`). `bind(loader)`, `set_label`, `set_ratio`, `lift(0.6)` (fondu puis libération).

Le jeu utilise `ui/loading_veil.gd` : goutte, barre en capillaire, conseils toutes les 7 s. `drop()` le fait apparaître en fondu. Il reste au moins 0,8 s.

`game/loading.gd` : `prefetch(path)` lit un fichier en avance ; `behind(paths, id, words, build)` baisse le rideau, lit, appelle `build`, et rend le rideau à lever.

**Limite** : sur la rive, le chargeur interne de `shore_stage.gd` n'est pas relié au rideau. La barre et le texte du joueur ne suivent que les étapes du jeu (lecture, attente, construction) : la construction de la rive, la plus longue, n'est pas détaillée. Le rideau reste animé entre les étapes.

## `ShaderWarmup`

Il dessine pour de vrai, derrière le rideau, un petit exemplaire de chaque couple maillage + matière, deux images, puis le libère. Huit couples par image.

```gdscript
var warmup := ShaderWarmup.new()
add_child(warmup)          # le garder : un shader libéré perd ses pipelines
warmup.add(mesh, material, {"multimesh": true, "shadows": true})
await warmup.run()
```

Autres entrées : `add_scene`, `add_node` (le nœud est adopté), `add_canvas`. Drapeaux de `add` : `shadows`, `skinned`, `multimesh`, `colors`, `custom_data`, `overlay`. `ShaderWarmup.compilations()` donne les compteurs de compilation du moteur. `run()` rend le nombre de couples.

Les réglages de qualité doivent être appliqués **avant** `run()`.

### Ce qu'elle peut manquer

D'après la lecture de `shore_warm.gd` et `warmup.gd`. L'effet réel n'a pas été mesuré.

- `shore_warm` ne ramasse que les `MeshInstance3D` et `MultiMeshInstance3D` : ni particules, ni shaders 2D, ni ciel, ni brouillard, ni passes de calcul ;
- ce qui est créé après le chargement ;
- `material_overlay`, et les matières des surfaces autres que la première ;
- un seul couple par shader, drapeaux et nombre de surfaces : deux formats de sommet différents peuvent passer pour un seul (**à vérifier**) ;
- un réglage de qualité changé en cours de jeu peut recompiler ;
- sans affichage (`--headless`), elle ne fait rien.

## Tests

Dans `godot/bake/tests/`. Ils ne sont **pas** lancés par `verify.sh`.

```bash
G="${PROPAGULE_GODOT:-T:/tools/godot/4.8/Godot_v4.8-stable_win64_console.exe}"
"$G" --headless --path godot -s res://bake/tests/disk_cache_test.gd    # DISK_CACHE: PASS
"$G" --headless --path godot -s res://bake/tests/loader_test.gd        # LOADER: PASS
"$G" --path godot res://bake/tests/warmup_test.tscn                    # WARMUP: PASS (avec fenêtre)
```

Lire le log : un code 0 ne suffit pas. Les tests du cache travaillent dans `user://cache/disk_cache_test/`.

`godot/landscape/tools/load_steps_test.gd` essaie les étapes du paysage (arguments en tête du fichier).

## Autres limites

- Sans calcul GPU (sans fenêtre), le paysage ne finit jamais de se construire, et la rive non plus.
- La durée de chargement de la rive après découpage n'a pas été mesurée (voir [mesures.md](../optimisation/mesures.md)).

## Terrain et niveaux de détail des rochers sur disque (23/12/2026)

`godot/landscape/bake_cache.gd` garde dans `user://cache/` (`DiskCache`) deux produits recalculés jusque-là à chaque entrée sur la rive :

| Sujet | Contenu | Clé | Relu / calculé |
|---|---|---|---|
| `terrain_far`, `terrain_near` | cartes de hauteur et dérivées (`ground.gd`) | code du calcul (qui contient le lieu), tous les arguments, empreinte de la carte guide, carte graphique et pilote, version du moteur ; rangé par lieu, trois lieux gardés | 85 / 309 ms |
| `rock_lods` | sommets et niveaux de détail simplifiés des 10 formes de rochers et de pièces (`remains.gd`) | empreinte des sommets d'entrée, réglages de simplification, version du moteur | 50 / 814 ms |

- **Identité** : `-- --cache-check` recalcule, compare octet à octet et écrit `CACHE: SAME` ou `CACHE: DIFF`. Relevé : 12 `SAME`, 0 `DIFF`, sur un seul lieu (`low_streets`). Sinon le journal dit `CACHE: HIT` ou `CACHE: MISS` avec la durée.
- **Gain** : environ 1 s sur une entrée ordinaire de 9 s (relu et calculé dans le même lancement ; un total d'entrée varie de 0,5 s d'un lancement à l'autre).
- **Une entrée ordinaire dure 9 s, le tout premier lancement 21 à 26 s** : les matières (5,8 s) et les formes des rochers (4 s) sont cuites une fois, puis gardées dans `user://landscape_*.bin`. Tout essai qui vide `user://` mesure ce premier lancement. Étapes les plus longues ensuite : arbres 1,1 à 1,5 s, gîte 0,9 s, lieu 0,7 s, corps du joueur 0,5 à 0,7 s.
- Vider : le bouton du cache des options, ou effacer `user://cache/`. Si le calcul change sans que la clé le voie, augmenter `BakeCache.VERSION`.
