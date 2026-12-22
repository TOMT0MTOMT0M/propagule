# Géométrie, ombres et chargement : ce qu'on peut faire en Godot 4.8

**État au 22/12/2026.** Recherche en ligne et lecture du code. Rien n'a été lancé ni mesuré. Les gains marqués « estimation » ne viennent d'aucune source. Aucun code n'a été copié.

Complète [rendu.md](../optimisation/rendu.md) et [paysage.md](../optimisation/paysage.md) sans reprendre leurs pistes. Point de départ, dans [mesures.md](../optimisation/mesures.md) : 24,7 ms, 17,5 M de triangles par image, environ 1 590 appels de dessin, objectif sous 8 M.

## Les cinq à essayer d'abord

Classées par gain attendu rapporté à l'effort.

| # | Quoi | Direction | Effort | Gain attendu | Risque visuel |
|---|---|---|---|---|---|
| 1 | Ajouter au banc le compte **visible / ombres**, puis couper une famille à la fois (herbe, arbres, buissons, rochers, terrain, créatures) | `dir-technique` | 1 h | Aucun direct, mais dit où sont les 17,5 M | Nul |
| 2 | Essayer en « élevé » `SHADOW_PARALLEL_2_SPLITS`, et à part `directional_shadow_max_distance` à 110-130 m au lieu de 190 | `dir-monde` | 15 min | Fort sur les triangles d'ombre (estimation : 20 à 40 % de ces triangles) | Moyen : ombres proches moins fines avec 2 découpes, lointain sans ombre |
| 3 | Niveaux de détail automatiques (`ImporterMesh.generate_lods`) sur les arbres et buissons, qui n'en ont pas | `dir-monde` | 1 h | Fort probable (estimation) : les ombres en profitent aussi | Moyen : feuillage en cartes, à juger de près |
| 4 | Moins de triangles par brin d'herbe (rangs `near` et `mid`) | `dir-monde` | 30 min | Fort : environ 2 M de moins sur 360° avec un segment de moins (calcul) | Faible à moyen : brins moins courbes |
| 5 | SDFGI moins pressé (`ENV_SDFGI_UPDATE_LIGHT_IN_16_FRAMES`, convergence en 30 images) et mesure des pics en mouvement | `dir-monde`, mesure `dir-technique` | 10 min | Moyen, surtout sur le 99e centile à 63 ms (estimation : lien non prouvé) | Faible : la lumière rebondie suit moins vite |

Pour le n° 2 : changer un seul réglage à la fois et comparer deux captures. Les ombres de contact du moteur (4.8) sont déjà actives et peuvent cacher la perte sur les petits objets.

Pour le n° 3 : le même traitement peut servir aux corps lointains (`dir-creatures`), avec prudence : la doc signale des défauts possibles sur les maillages animés par squelette.

## Ce que le code montre

| Constat | Où | Conséquence |
|---|---|---|
| Jusqu'à 1 590 arbres et buissons (nombres visés dans `KINDS`), 3 `MeshInstance3D` chacun : proche, lointain, ombre seule | `landscape/cover.gd` | Beaucoup de nœuds ; aucun niveau de détail de maillage, seulement deux rangs par distance |
| Aucun `shadow_mesh` dans le projet | maillages procéduraux | Les ombres et la pré-passe lisent le maillage complet |
| `generate_lods` sert aux rochers et aux plantes comestibles seulement | `remains.gd`, `undergrowth.gd` | Arbres, herbe et fougères sont toujours dessinés complets |
| Herbe en « élevé », calcul théorique sur 360° : environ 7 M de triangles (`near` 1,9 M, `mid` 2,3 M, `far` 1,1 M, `sweep` 1,2 M, `micro` 0,6 M), plus 0,4 M d'ombre seule (`shade`) par découpe traversée. Sans doute 2 à 4 M dans le champ | `cover.gd`, `shapes.gd` | Poste probable n° 1 ou 2, à confirmer par le banc |
| Découpes d'ombre à environ 7, 23, 68 et 190 m | `landscape_proof.gd` | La 4e redessine arbres lointains et terrain jusqu'à 190 m |

## 1. Mesurer

| Technique | Ce qu'elle fait | Gain | Coût ou risque | Version | Source |
|---|---|---|---|---|---|
| `get_viewport().get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)`, puis `..._TYPE_VISIBLE` | Sépare ombres et passe principale ; marche aussi pour les objets et les appels de dessin | Diagnostic | Nul | 4.x | [Viewport](https://docs.godotengine.org/en/4.8/classes/class_viewport.html) |
| Ne pas lire 17,5 M comme le total du GPU | D'après le code du moteur, on compte la liste visible et la liste d'ombre ; la pré-passe de profondeur n'est pas recomptée, mouvement et transparents non plus | Le travail réel sur les sommets est sans doute plus élevé | Lecture de la branche `master`, à vérifier sur 4.8 | 4.x | [render_forward_clustered.cpp](https://github.com/godotengine/godot/blob/master/servers/rendering/renderer_rd/forward_clustered/render_forward_clustered.cpp) |
| Profileur visuel (Débogueur > Visual Profiler), ou `--gpu-profile` en ligne de commande | Temps GPU par passe : ombres, pré-passe, opaque, SDFGI | Diagnostic | Nul | 4.x | [Ligne de commande](https://docs.godotengine.org/en/4.8/tutorials/editor/command_line_tutorial.html) |
| `DEBUG_DRAW_PSSM_SPLITS`, `DEBUG_DRAW_DIRECTIONAL_SHADOW_ATLAS`, `DEBUG_DRAW_DISABLE_LOD` | Montre les découpes, l'atlas d'ombre, et l'effet des niveaux de détail (actif / coupé) | Diagnostic | Nul | 4.x | [Viewport](https://docs.godotengine.org/en/4.8/classes/class_viewport.html) |
| Couper par famille avec `visible`, puis `cast_shadow` seul | Deux écarts par famille : coût dans l'image, coût dans les ombres | Diagnostic | Refaire au calme | 4.x | méthode, sans source |

## 2. Ombres du soleil

Chaque découpe redessine ce qu'elle contient : un grand objet présent dans les quatre est dessiné cinq fois ([doc](https://docs.godotengine.org/en/4.8/tutorials/3d/lights_and_shadows.html)). Réduire la taille d'atlas (`directional_shadow_atlas_set_size`) baisse les pixels d'ombre, pas les triangles : peu utile ici.

| Technique | Ce qu'elle fait | Gain | Coût ou risque | Version | Source |
|---|---|---|---|---|---|
| `directional_shadow_mode` à 2 découpes ; distance réduite ; `directional_shadow_fade_start` | Moins de redessins, moins d'objets | Fort (estimation) | Voir n° 2 | 4.x | [Ombres](https://docs.godotengine.org/en/4.8/tutorials/3d/lights_and_shadows.html) |
| `ArrayMesh.shadow_mesh` : sommets fusionnés, positions seules | Maillage allégé pour les ombres et la pré-passe | Modéré : environ 11 % dans la mesure d'une PR d'optimisation du moteur, moins sur des maillages simples | Les positions doivent être **exactement** celles du maillage source, niveaux de détail compris. Pour un feuillage à découpe ou un vertex shader qui déforme, à vérifier | 4.x | [ArrayMesh](https://docs.godotengine.org/en/4.8/classes/class_arraymesh.html), [PR 94241](https://github.com/godotengine/godot/pull/94241) |
| Doublure d'ombre : un second nœud grossier en `SHADOW_CASTING_SETTING_SHADOWS_ONLY`, le visible en `OFF` | Vraie ombre simplifiée (autre géométrie permise) | Fort pour les corps et les rochers lourds (estimation). Les arbres proches le font déjà, avec le rang lointain | Ombre décalée de la forme : acné possible ; un nœud de plus | 4.x | [proposition 2600](https://github.com/godotengine/godot-proposals/issues/2600) |
| Couper `cast_shadow` à partir d'une distance (second rang sans ombre, choisi par `visibility_range`) | Portée d'ombre propre à chaque famille : le moteur n'a pas de réglage pour cela | Moyen (estimation) | Changement d'ombre visible si trop près | 4.x | [Portées de visibilité](https://docs.godotengine.org/en/4.8/tutorials/3d/visibility_ranges.html) |
| `mesh_lod_threshold` (1 par défaut) | Choisit plus tôt des niveaux plus grossiers, pour l'image **et** les ombres : le niveau des ombres est calculé depuis la caméra principale | Moyen. Ne sert qu'aux maillages qui ont des niveaux | 2 à 3 : défauts peu visibles, à vérifier à l'œil | 4.x | [Niveaux de détail](https://docs.godotengine.org/en/4.8/tutorials/3d/mesh_lod.html) |
| Seuil de détail différent pour les ombres | N'existe pas dans Godot officiel | Faible dans l'essai d'un mainteneur (seuil x4 : environ 3 à 9 % d'images en plus) | Demande de modifier le moteur : non | proposition ouverte | [proposition 2600](https://github.com/godotengine/godot-proposals/issues/2600) |
| Ne pas redessiner les découpes lointaines à chaque image | N'existe pas en 4.8 : PR non fusionnée | Sans objet | Attendre | PR ouverte | [PR 76291](https://github.com/godotengine/godot/pull/76291), [proposition 2745](https://github.com/godotengine/godot-proposals/issues/2745) |

`light_angular_distance` et PCSS : déjà dans `rendu.md`.

## 3. Géométrie

| Technique | Ce qu'elle fait | Gain | Coût ou risque | Version | Source |
|---|---|---|---|---|---|
| `generate_lods(normal_merge_angle, normal_split_angle, bone_transform_array)` sur `Shapes.tree` | Niveaux d'index choisis selon la taille à l'écran | Voir n° 3 | Les cartes de feuilles se simplifient mal : si rien ne baisse, construire le niveau à la main (une carte sur deux, agrandie) | 4.x | [ImporterMesh](https://docs.godotengine.org/en/4.8/classes/class_importermesh.html) |
| Niveaux écrits soi-même : paramètre `lods` de `add_surface_from_arrays` | Dictionnaire distance vers index ; idéal pour herbe et feuillage (on retire des brins entiers, rangés en fin de liste) | Fort sur l'herbe (estimation) | À régler à l'œil | 4.x | [ArrayMesh](https://docs.godotengine.org/en/4.8/classes/class_arraymesh.html) |
| `lod_bias` par nœud | Moins de 1 : passe plus tôt au grossier, famille par famille | Moyen | Sauts visibles | 4.x | [Niveaux de détail](https://docs.godotengine.org/en/4.8/tutorials/3d/mesh_lod.html) |
| Un `MultiMesh` est testé en bloc, et tout le nœud prend le même niveau de détail | L'herbe est déjà en tuiles. À regarder : la tuile `sweep` de 32 m et la forêt lointaine `_spread`, d'un seul bloc | Faible | Plus de tuiles = plus d'appels | 4.x | [MultiMesh](https://docs.godotengine.org/en/4.8/tutorials/performance/using_multimesh.html), [LOD](https://docs.godotengine.org/en/4.8/tutorials/3d/mesh_lod.html) |
| HLOD : `visibility_parent` | Un bosquet lointain devient un seul maillage ou un seul `MultiMesh` | Surtout les appels de dessin et le travail du processeur | Fondu en transparence coûteux : préférer sans fondu, avec marge | 4.x | [Portées de visibilité](https://docs.godotengine.org/en/4.8/tutorials/3d/visibility_ranges.html) |
| Buissons lointains en imposteurs (l'outil des arbres existe déjà) | 2 triangles au lieu du maillage de rang lointain, de 25 à 75 m | Fort s'ils pèsent au banc (estimation) | Recouvrement de cartes transparentes ; `paysage.md` le jugeait incertain : décider après mesure | 4.x | [Optimiser la 3D](https://docs.godotengine.org/en/4.8/tutorials/performance/optimizing_3d_performance.html) |
| Terrain proche : 128 cases par dalle de 48 m, soit environ 34 000 triangles par dalle fine | Essayer 96 cases (environ 19 000), ou niveaux d'index | Moyen (calcul : quelques centaines de milliers, plus les ombres) | Raccords et silhouettes à vérifier | 4.x | calcul d'après `ground.gd` |
| Occlusion culling (`ArrayOccluder3D`) | Masque ce qui est derrière un relief, calculé sur le processeur | Faible en vallée ouverte ; le relief en pente est le meilleur cas | Coût processeur ; effet sur les casteurs d'ombre à vérifier. Pas avant mesure | 4.x | [Occlusion](https://docs.godotengine.org/en/4.8/tutorials/3d/occlusion_culling.html) |
| Herbe triée par le GPU (compute + dessin indirect) | Écarte les brins hors champ un par un | Fort sur le principe | Gros chantier ; API indirecte de Godot à vérifier. Dernier recours | 4.4+ (à vérifier) | [2Retr0/GodotGrass](https://github.com/2Retr0/GodotGrass) (herbe instanciée, licence à vérifier) |

## SDFGI et pics en mouvement

| Technique | Détail | Source |
|---|---|---|
| Le coût monte quand la caméra va vite ; la doc conseille 4 cascades ou moins (on en a 4) | Essayer 3 pour une petite créature | [SDFGI](https://docs.godotengine.org/en/4.8/tutorials/3d/global_illumination/using_sdfgi.html) |
| Frames To Update Light à 16, Frames To Converge à 30 | Conseil de la doc quand aucune lumière ne bouge vite | même page |
| `gi_mode = GI_MODE_DISABLED` retire un maillage du SDFGI | Déjà fait sur le couvert. Vérifier rochers et ruines | même page |

## 4. Chargement sans gel

`WorkerThreadPool`, le cache disque, `load_threaded_request` et la chauffe des shaders sont déjà utilisés (voir [precalcul.md](../optimisation/precalcul.md)). Compléments seulement.

| Technique | Ce qu'elle fait | Gain | Coût ou risque | Version | Source |
|---|---|---|---|---|---|
| Tableaux de sommets et d'index calculés dans un fil, `ArrayMesh` et nœuds créés sur le fil principal par petits lots | La partie sûre du travail hors fil principal (arbres, touffes, grilles) | Moins de gels, même durée totale | Une ressource ne doit être modifiée que par un seul fil | 4.x | [Fils et sécurité](https://docs.godotengine.org/en/4.8/tutorials/performance/thread_safe_apis.html) |
| Ne pas créer de textures ni lire d'images depuis un fil | Cela force une synchronisation avec le rendu | Évite des à-coups | Aucun | 4.x | même page |
| `rendering/driver/threads/thread_model` = « Separate » | Rendu sur son propre fil | Non chiffré | La doc signale des bogues connus : ne pas activer sans essai complet | 4.x | même page |
| `load_threaded_request(path, "", use_sub_threads)` | `true` charge plus vite mais peut ralentir le fil principal | Au choix | `false` pendant une scène animée | 4.x | [ResourceLoader](https://docs.godotengine.org/en/4.8/classes/class_resourceloader.html) |
| Lire en jeu `RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW` | Toute hausse hors écran de chargement est un à-coup ; `warmup.gd` sait déjà lire ces compteurs | Diagnostic | Nul | 4.4+ | [Pipelines](https://docs.godotengine.org/en/4.8/tutorials/performance/pipeline_compilations.html) |
| La précompilation au chargement d'un maillage ne couvre pas `material_override` | Poser la matière sur la surface (`surface_set_material`) quand c'est possible | Moins d'à-coups au premier affichage | Aucun | 4.4+ | même page |
| Réglages qui changent les pipelines (MSAA, SDFGI, ombres 16 ou 32 bits) | Les fixer avant la chauffe, les changer derrière un écran | Évite une recompilation en jeu | Aucun | 4.4+ | même page |
| Shader Baker (case dans l'export) | Raccourcit le premier lancement ; ne supprime pas les à-coups | Premier lancement seulement | Déjà noté dans `precalcul.md` | 4.5+ (à vérifier) | même page |

## Limites de cette recherche

- Les gains « estimation » et « calcul » ne sont pas des mesures.
- Aucune source ne dit si l'occlusion écarte les casteurs d'ombre du soleil : à vérifier.
- Le nouveau chargement progressif des textures de 4.8 (mipmaps) vise la mémoire vidéo, pas notre problème de géométrie ; noms de réglages à vérifier.
