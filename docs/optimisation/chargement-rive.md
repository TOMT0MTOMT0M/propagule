# Chargement de la rive : où passe le temps

> **Obsolète en partie (22/12/2026).** Depuis ce diagnostic, la rive se construit par étapes (`build_steps`) et la chauffe des shaders est branchée. Pour l'état actuel, lire [docs/technique/precalcul-et-chargement.md](../technique/precalcul-et-chargement.md). Les durées ci-dessous datent d'avant.

22/12/2026. Diagnostic seul : aucun fichier du jeu n'a été modifié. Chemins depuis `godot/`. Les numéros de ligne datent de 12 h 55 et peuvent bouger (d'autres agents écrivent dans ces fichiers).

## Comment on a mesuré

- Script jetable `out/studio/tech-rive/tmp/rive_timing.gd`. Il lance le vrai jeu (`--start=creature`), note chaque image de plus de 100 ms et l'heure d'entrée de chaque nœud. Puis il rejoue seules quelques fonctions.
- Journaux : `run1.log` et `run2.log`, même dossier. Les chiffres ci-dessous viennent du second passage, seul à être allé au bout.
- Caches disque chauds. Lieu par défaut (`low_streets`), pas d'héritière venue de la cellule.
- D'autres fenêtres Godot tournaient. **Les durées sont gonflées. Comparer les proportions.**
- Résultat : de l'ajout de la rive à `opened`, 11,0 s. Trois gels : **4,7 s, 2,7 s, 2,4 s** (premier passage : 5,2 s, 3,1 s, puis arrêt).
- La demande parlait de quatre gels (3,1 / 2,5 / 7,9 / 4,7 s, 19,5 s au total). On n'en retrouve que trois. La correspondance un à un n'est **pas établie**. Le quatrième est sans doute le premier dessin de la rive (compilation des shaders) : **estimé**.

Pendant le premier passage, `shore_stage.gd` tombait en erreur (`hunter._voice.body.genre` avant `setup`) et la rive ne s'ouvrait jamais. La version de 12 h 55 a déplacé la ligne après `_begin()` (`shore/shore_stage.gd:213`). Pour le second passage, le script jetable contournait l'erreur.

## (a) Les étapes dans l'ordre

Tout est sur le fil principal et bloquant, sauf mention. « Site » : le résultat dépend du lieu.

Déroulé : `game/game.gd` `_enter_shore` → `_loading.behind` → `_build_shore` → `shore_stage.gd:160` `_ready` → `add_child(land)` (`:190`) → `landscape_proof.gd:64` `_ready`. Le seul `await` du paysage est dans les imposteurs (deux images).

| # | Étape | Fichier:ligne | Durée | Gel | Site | Cache |
|---|---|---|---:|:--:|:--:|---|
| 0 | Corps du joueur et de la chasseuse : recette, peau lancée | `shore/shore_stage.gd:183-189` | ~10 ms ; peau 1,6 s **dans un fil Rust**, non bloquante | A | non | non |
| 1 | Matières et feuillages | `landscape/landscape_proof.gd:89-90` | 290 ms | A | non | **oui** |
| 2 | Trace au sol | `landscape_proof.gd` (avant `:97`) | 135 ms | A | non | non |
| 3 | Terrain et érosion (GPU), buttes, cases, tuiles | `landscape/ground.gd:53-82` | 1,06 s (GPU 0,83 rejoué ; cases 0,06) | A | oui | non |
| 4 | Rochers : formes lues, niveaux de détail | `landscape/remains.gd:103-135` | 840 ms (niveaux de détail 0,92 rejoués) | A | non | formes **oui**, niveaux non |
| 5 | Ruines, lierre, pierres semées | `remains.gd:140-142` | 1,05 s | A | oui | non |
| 6 | Nuages | `landscape_proof.gd:105` | 20 ms | A | non | **oui** |
| 7 | Herbes, maillages et semis des arbres | `landscape/cover.gd:62-73`, `:256-340` | 1,04 s (maillages 0,4 rejoués) | A | oui | non |
| 8 | Imposteurs (`SubViewport`, 2 images) | `cover.gd:341`, `landscape/impostors.gd` | 0,4 s à cheval | A / B | oui | non |
| 9 | Forêts lointaines | `cover.gd:344`, `:404` | 350 ms | B | oui | non |
| 10 | Marcheur, lumière, eau | `landscape_proof.gd:121-122` | 160 ms | B | oui | non |
| 11 | Signes du lieu | `landscape_proof.gd:125` → `landscape/features.gd` | **870 ms** (0,58 rejoué) | B | oui | non |
| 12 | Rivière : carte d'écoulement | `landscape_proof.gd:129` → `landscape/river.gd` | 270 ms (0,39 rejoué) | B | oui | non |
| 13 | Sous-bois, comestibles | `landscape_proof.gd:133` | 380 ms (0,44 rejoué) | B | oui | non |
| 14 | Météo, carte de pluie | `landscape_proof.gd:143-147` | 200 ms (pluie 0,11) | B | oui | non |
| 15 | Qualité, échelle | `landscape_proof.gd:150-151` | 200 ms | B | non | non |
| 16 | `settle` : sol de collision, obstacles | `shore_stage.gd:195`, `shore/landscape_stage.gd:40` | 135 ms (sol 0,09) | C | oui | non |
| 17 | Sous l'eau, sensations d'air | `shore_stage.gd:196-199` | 120 ms | C | non | non |
| 18 | Gîte | `shore_stage.gd:201` → `shore/den.gd`, `landscape/shelter.gd` | ~200 ms | C | oui | non |
| 19 | Temps qu'il fait, lumière du jour | `shore_stage.gd:202-203` | ~500 ms | C | oui | non |
| 20 | `_begin` : ambiance, `setup` des deux corps (os, peau, voiles, voix) | `shore_stage.gd:431-460`, `locomotion/creature.gd:89` | ~620 ms (un `setup` de chasseuse : 60 ms) | C | non | non |
| 21 | Ciel de nuit, neige (`_bake_field`) | `shore_stage.gd:214-215`, `snow/snow.gd:61` | ~830 ms (neige **0,94** rejouée) | C | oui + vent | non |
| 22 | 20 images d'attente | `shore_stage.gd:218` | 1,2 s, images de 50 à 200 ms | — | non | non |
| 23 | Lueurs des corps, sauvegarde | `game/game.gd` `_build_shore` | ~130 ms | — | non | non |

L'attente de la peau (`shore_stage.gd`, boucle `is_grown`) n'a rien coûté : la peau était prête.

## (b) Que faire, gel par gel

Règle commune : **d'abord des `await` entre les lots**. Cela ne fait rien gagner au total, mais le rideau bouge. Ensuite seulement retirer du temps.

### Gel A : textures → arbres (4,7 s)

| Quoi | Correction | Gain | Effort | Risque |
|---|---|---:|---:|---|
| Étapes 1 à 7 d'un bloc | `await` après les textures, le terrain, les rochers lus, les pierres semées, les herbes, les arbres | gel max ~1 s | 45 min | Faible. L'ordre ne change pas, donc les tirages non plus |
| Terrain (3) | `DiskCache` par site : `key("terrain", [md5(source de glsl_terrain), FAR_RES, NEAR_RES, itérations], 1, Place.id)`. Garder les 4 tableaux bruts de `bake.terrain`, avant les buttes | 0,8 s | 30 min | Faible. 64 Mo par site, `keep_sites(3)` |
| Niveaux de détail des 10 formes (4) | `WorkerThreadPool.add_group_task` sur `_with_lods` (`remains.gd:135`), comme l'extraction voisine | ~0,7 s | 20 min | Moyen : `ImporterMesh` hors fil principal à essayer. Repli : enregistrer les maillages en `.res` |
| Maillages d'arbres (7) | 20 appels `Shapes.tree` indépendants (chacun sa graine) : groupe de fils | ~0,3 s | 30 min | Moyen : ne calculer que des tableaux dans le fil, créer l'`ArrayMesh` sur le fil principal |
| Pierres, ruines, semis (5, 7) | Découper, sinon à laisser : ce sont des nœuds | — | — | — |

### Gel B : imposteurs → paysage prêt (2,7 s)

| Quoi | Correction | Gain | Effort | Risque |
|---|---|---:|---:|---|
| Étapes 9 à 15 d'un bloc | `await` avant et après les signes du lieu, avant rivière, sous-bois, météo | gel max ~0,9 s | 20 min | Faible. Vérifier que `_process` du paysage supporte un état à moitié construit (il sort si `walker` ou `_profile` manquent) |
| Signes du lieu (11) | Découper par signe : `await` dans la boucle `for name in features` (`features.gd`, `build`) | lissage | 15 min | Faible |
| Forêts lointaines (9) | Calcul des positions dans un fil (lecture seule du relief), `MultiMesh` sur le fil principal | 0,3 s | 30 min | Faible si le même générateur est utilisé dans le même ordre |
| Carte d'écoulement (12) | `DiskCache` par site : `key("river", [md5(river.gd), discharge, blocs placés], 1, Place.id)` | 0,25 s | 20 min | Faible. Clé incomplète = vieux courant |
| Imposteurs (8) | `DiskCache.store_image` des deux images, par site | 0,25 s | 30 min | Faible à moyen (clé : espèces, teintes, shader) |
| Carte de pluie (14) | À laisser | 0,1 s | — | — |

### Gel C : `settle` → neige (2,4 s)

| Quoi | Correction | Gain | Effort | Risque |
|---|---|---:|---:|---|
| Neige (21) | Ne calculer `_bake_field` que s'il neige (`snow_depth > 0.002`), dans `WorkerThreadPool`, à la première neige. La rive est en été (jour 195) | **0,9 s** | 30 min | Faible. Il faut une carte neutre en attendant. La texture se crée sur le fil principal |
| Étapes 16 à 21 d'un bloc | `await` après `settle`, après le gîte, après la météo, entre le `setup` du joueur et celui de la chasseuse | gel max ~0,6 s | 20 min | Moyen : `_ready_to_play` doit rester faux jusqu'au bout. La boucle vient d'être modifiée par un autre agent |
| Lumière et météo (19) | À laisser, juste découper | — | — | — |

### Gel D : premiers dessins (estimé, non reproduit)

`bake/warmup.gd` (`ShaderWarmup`) existe et n'est branché nulle part. Le brancher comme dernière étape, réglages de qualité appliqués. Effort 60 min, risque moyen (variantes oubliées). Mesurer d'abord, caches Godot vidés sur une copie du profil.

### Ce qui est sûr hors du fil principal

- **Sûr :** lire `ground.height`, `sample`, `sample_extra` (tableaux en lecture seule, une fois le terrain fini), `Place.get_value`, calculer des tableaux, créer une `Image`, `DiskCache`.
- **Pas sûr :** tout nœud de l'arbre, `SubViewport`, `create_from_data` de texture ou `ArrayMesh` sans essai préalable.
- `GpuBake` a son propre `RenderingDevice`. Il peut vivre dans un fil, mais créé, utilisé et libéré dans ce fil. À prototyper, pas en premier.

## (c) Découpage proposé en étapes de `BakeLoader`

Poids relatifs tirés du second passage (dixièmes de seconde).

| Identifiant | Libellé | Poids | Étapes |
|---|---|---:|---|
| `shore.matter` | La pierre et les feuilles | 4 | 0-2 |
| `shore.ground` | L'eau creuse la vallée | 11 | 3 |
| `shore.rocks` | Les rochers s'installent | 9 | 4 |
| `shore.ruins` | Le lierre reprend les ruines | 11 | 5-6 |
| `shore.trees` | Les arbres poussent | 16 | 7-9 |
| `shore.place` | Le lieu prend ses marques | 10 | 10-11 |
| `shore.river` | La rivière trouve son lit | 7 | 12-13 |
| `shore.sky` | Le temps se lève | 9 | 14-15, 19 |
| `shore.den` | Un abri sur l'autre rive | 5 | 16-18 |
| `shore.bodies` | Deux corps s'éveillent | 7 | attente de la peau, 20 |
| `shore.first_look` | Premier regard | 12 | 21-23, puis chauffe des shaders |

Ce que chaque fichier doit exposer :

| Fichier | À exposer |
|---|---|
| `landscape/landscape_proof.gd` | `var deferred := false` (`_ready` ne construit rien si vrai) ; `_ready` coupé en `build_matter`, `build_ground`, `build_rocks`, `build_ruins`, `build_trees`, `build_place`, `build_river`, `build_sky`. Les variables locales `bake`, `solids`, `plants` deviennent des membres. La scène seule appelle tout à la suite |
| `landscape/remains.gd` | `build` coupé en `build_shapes` et `place` |
| `landscape/cover.gd` | déjà une coroutine ; un `await` entre herbes, espèces d'arbres, imposteurs, forêts |
| `landscape/features.gd` | `build` coroutine, un `await` par signe |
| `shore/shore_stage.gd` | `build_steps(loader: BakeLoader)` qui appelle `add_step` pour chaque ligne ; `opened` émis par la dernière étape |
| `game/game.gd` | `_build_shore` ajoute le nœud puis appelle `_shore.build_steps(loader)`. `BakeLoader` accepte des étapes ajoutées en cours de route (`bake/loader.gd`, boucle de `run`) |
| `game/loading.gd` | passer le chargeur à `build`, et relier `loader.step_started` à `veil.set_label` |

Chaque étape longue annonce son compte réel (`step.set_total`, `step.advance`) : espèces d'arbres, signes du lieu, formes de roche.

## (d) Les trois premières corrections

1. **Découper avec `await`** (gels A, B, C). Environ 90 min. Le plus long gel passe de 4,7 s à environ 1 s. C'est le défaut visible.
2. **Neige à la demande, dans un fil.** 30 min, 0,9 s gagnée (8 % du total), presque sans risque.
3. **Niveaux de détail des rochers dans un groupe de fils.** 20 min, environ 0,7 s gagnée sur tous les lieux et tous les chargements.

Juste après : le terrain en cache par site (30 min, 0,8 s, seulement au retour sur un lieu déjà vu).

## (e) Ce qui n'a pas été mesuré

- Le quatrième gel, et les durées annoncées de 7,9 s et 19,5 s.
- Le cas froid (caches disque et caches de shaders vides) : matières, nuages et formes à recalculer.
- Une reprise de partie, le passage depuis la cellule, les autres lieux.
- La compilation des shaders et le coût du premier dessin.
- Les étapes marquées « ~ » : déduites de l'heure d'entrée des nœuds, à 100 ms près.
- Les gains et les efforts : des estimations. La sûreté en fil de `ImporterMesh` et `ArrayMesh` reste à essayer.
