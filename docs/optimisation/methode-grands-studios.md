# La méthode d'optimisation des grands studios, appliquée à PROPAGULE

22/12/2026. Recherche web et lecture du code par extraits : **rien n'a été lancé ni mesuré** pour cette fiche. Les gains sont des estimations. Chemins depuis `godot/`, sauf `crates/` et `docs/`.

La méthode tient en une boucle : **mesurer** dans des conditions fixes, **classer** les coûts, **corriger le plus gros**, **remesurer**, et recommencer. On se donne un budget par image (ici 33,3 ms, but 16,7 ms) et on regarde qui le dépense : la carte graphique, le processeur, ou un à-coup isolé. Les techniques ne font presque toutes qu'une chose : ne pas calculer ce qui ne se voit pas, calculer une fois ce qui ne change pas, ou étaler ce qui n'est pas urgent. Elles ne s'appliquent pas « toutes » : chacune ne sert que si elle vise le poste qui coûte.

**Ce que disent les mesures existantes** (`docs/optimisation/mesures.md`, 19 h 07, au calme) : « élevé » 21,0 ms de moyenne dont 20,7 ms de carte graphique, 99e centile 39,5 ms, 9,56 M de triangles, 1 373 appels de dessin ; « moyen » 14,7 ms. Donc la moyenne se gagne **sur la carte graphique** ; le 99e centile est le seul relevé au-dessus du plancher, et sa cause n'est pas établie.

Règle (décision 88) : une technique n'est retenue que si l'image est identique ou meilleure. Baisser une distance, une résolution, une densité ou couper un effet n'en est pas une.

## Tableau

États : **fait**, **partiel**, **absent**, **sans objet**. « Surveiller » : accepté seulement après comparaison de captures. CG : carte graphique ; CPU : processeur.

| # | Technique | Ce qu'elle fait | Dans Godot 4.8 | État dans PROPAGULE (preuve) | Risque qualité | Gain attendu | Direction |
|---|---|---|---|---|---|---|---|
| 1 | Mesurer, classer, corriger, remesurer | Évite d'optimiser au hasard | Profileur et profileur visuel de l'éditeur, `Performance`, `RenderingServer.get_rendering_info`, `viewport_get_measured_render_time_gpu` | **partiel** : banc (`landscape/bench.gd`), sonde (`tools/perf_probe.gd`), protocole `docs/studio/perf.md` ; « Classement des coûts » encore vide | aucun | fort (conditionne tout) | technique |
| 2 | Capture d'une image (RenderDoc, Nsight) | Montre le coût de chaque passe et le surdessin | Outils externes ; vues de débogage de l'éditeur | **absent** (aucune trace dans la doc du dépôt) | aucun | fort sur le diagnostic CG | technique |
| 3 | LOD automatique des maillages | Moins de triangles au loin | Import automatique (glTF, FBX, .blend) ; `ImporterMesh.generate_lods` pour le code (à vérifier : non décrit dans la page lue) ; `mesh_lod_threshold`, `lod_bias` | **partiel** : rochers, ruines, comestibles (`landscape/remains.gd:273`, `undergrowth.gd:398-401`) ; rien trouvé pour le gîte, les signes du lieu, les peaux | surveiller : 1 px est donné comme imperceptible, « élevé » est à 1,5 (`landscape_proof.gd:43`) | moyen (CG) | monde, créatures |
| 4 | LOD faits à la main et fondu | Versions allégées choisies par distance | `visibility_range_begin/end`, marges, `visibility_range_fade_mode` (Self/Dependencies rendent transparent pendant le fondu), ou fondu tramé en shader | **fait** pour arbres (fine/rough, `cover.gd:205-222`, fondu en shader) et sol (`ground.gd:81-100`, `:324`) | surveiller | déjà pris | monde |
| 5 | HLOD (regrouper le lointain) | Un seul objet remplace un groupe | `visibility_parent` + fondu Dependencies | **partiel** : lisières lointaines en cartes `MultiMesh` (`cover.gd:_far_woods`), sans `visibility_parent` | surveiller | faible | monde |
| 6 | Imposteurs | Une photo remplace l'arbre lointain | Pas de nœud dédié : `SubViewport` + shader | **fait** (`landscape/impostors.gd`, 8 vues) ; photos refaites à chaque chargement | surveiller | déjà pris | monde |
| 7 | Élimination hors du champ | Ne dessine pas ce qui est hors caméra | Automatique ; `custom_aabb` juste | **fait** (`cover.gd:416`, `ground.gd:323`) ; boîtes géantes pour neige, pluie, voiles (un seul objet suit le joueur) | aucun | faible | technique |
| 8 | Élimination par occlusion | Ne dessine pas ce qui est caché derrière | `rendering/occlusion_culling/use_occlusion_culling`, `OccluderInstance3D`, `ArrayOccluder3D` créé par code | **absent** (aucun réglage ; `bake/warmup.gd:302` l'ignore seulement) | aucun si les occulteurs sont plus petits que le relief | incertain : vallée ouverte, coût CPU ; à essayer, pas à promettre | monde |
| 9 | Instances et lots | Un appel de dessin pour des milliers d'objets | `MultiMesh` ; instanciation automatique en Forward+ (matière opaque, ciseau ou hachage alpha) | **fait** : herbe, pluie, gerbes, cellules (`cover.gd`, `spray.gd`, `cell_proof.gd`) ; rochers en `MeshInstance3D` regroupés par le moteur | aucun | faible : 1 373 appels, limite côté CG | technique |
| 10 | Tuiles par zone pour les `MultiMesh` | Permet d'éliminer l'herbe par morceau | Un `MultiMeshInstance3D` par tuile ; `visibility_range_end` | **partiel** : tuiles et 4 rangs de densité (`cover.gd:_settle`) ; grille carrée pour une portée ronde, borne de distance par tuile **faite** (`cover.gd:_trim` masque toute tuile hors de l'anneau de portée ; constaté par `dir-monde` le 22/12) ; depuis `cover.gd:_sift`, chaque tuile ne reçoit que les touffes que son terrain peut porter | aucun si la borne reste au-delà du fondu du shader | **fort** (CG, sommets écrasés mais calculés) | monde |
| 11 | Atlas et tableaux de textures | Moins de changements de matière | `Texture2DArray` | **fait** (matières, feuillages, `gpu_bake.gd:83` ; `scripts/recipe_atlas.gd`) | aucun | déjà pris | monde |
| 12 | Mipmaps | Version réduite de la texture au loin | Import « Generate » ; `generate_mipmaps` | **fait** en 3D (`gpu_bake.gd:182`, `matter.gd:21`) ; globe calculé à chaque visite | aucun | faible | monde |
| 13 | Flux de textures | Ne garde en mémoire que les niveaux utiles | 4.8 : `rendering/textures/streaming/enabled`, import « Texture2D Streamed » (**expérimental**) ; exclut les tableaux de textures | **sans objet** pour l'essentiel (textures créées au lancement, en tableaux) ; mémoire à 1,26 Go sur 8 | surveiller : flou possible après un chargement | nul en images/s | technique |
| 14 | Compression GPU (BC7) | Textures 4 fois plus légères à lire | Import « VRAM Compressed » + « High Quality » ; `Image.compress` pour le code | **partiel** : `opening/data/pack.gd` (S3TC) ; matières en RGBA8 (`docs/optimisation/precalcul.md` §1) | surveiller : la doc annonce une perte « modérée » ; BC7 seulement, à comparer | faible à moyen (CG, bande passante ; non mesuré) | monde |
| 15 | Cuire le bruit et le procédural | Lit une texture au lieu de recalculer par pixel | Cuisson GPU (`RenderingDevice`), textures raccordables | **partiel** : terrain, matières, nuages cuits (`gpu_bake.gd`) ; restent ciel, eau, neige, peau (`docs/optimisation/rendu.md` n° 3, 10, 11) | surveiller : résolution et raccord | **moyen à fort** (CG) | monde, créatures |
| 16 | Cuire la lumière et l'occlusion | Éclairage précalculé | `LightmapGI`, SDFGI, SSAO, `gi/use_half_resolution` | `LightmapGI` **sans objet** (monde bâti par code, heure qui change) ; occlusion du terrain cuite ; GI en demi-résolution **fait** (`project.godot`) | surveiller | déjà pris | monde |
| 17 | Cascades d'ombre et distances | Partage la finesse des ombres entre près et loin | `directional_shadow_mode`, `split_1..3`, `max_distance`, `blend_splits` | **fait** (`landscape_proof.gd:382-383`, `:523-530`) | interdit de raccourcir la portée ; régler les coupures : surveiller | faible | monde |
| 18 | Ombres par doubles allégés | L'ombre vient d'une forme simple | `SHADOW_CASTING_SETTING_SHADOWS_ONLY`, `lod_bias`, ombres de contact | **partiel** : rochers, sol, arbres (`remains.gd:299-314`, `ground.gd:96-100`, `cover.gd` rang 2) ; pas le gîte ni les signes du lieu | surveiller : silhouette et auto-ombrage | moyen (CG) | monde |
| 19 | Cache des ombres statiques | Ne redessine pas l'ombre de ce qui ne bouge pas | Atlas des lampes omni et spot seulement d'après la doc ; pour le soleil : rien de documenté (à vérifier) | **sans objet** (un soleil) | - | - | technique |
| 20 | Passe de profondeur préalable | N'éclaire que le pixel visible | Active par défaut en Forward+ | **fait** (défaut ; aucun réglage contraire) | aucun | déjà pris | technique |
| 21 | Surdessin : herbe, feuilles, alpha | Évite d'ombrer dix fois le même pixel | Alpha scissor ou hash plutôt que mélange ; cartes découpées au plus près ; `cull_back` | **partiel, à vérifier** : `depth_prepass_alpha` dans `weather/shaders/foliage.gdshader` ; non mesuré pour l'herbe | surveiller (bords, scintillement) | potentiellement **fort** (CG), à établir par le n° 2 | monde |
| 22 | Complexité des shaders | Moins d'instructions pour le même pixel | Calcul au sommet, `if` sur ce qui est invisible, demi-résolution du ciel | **partiel** : pistes chiffrées dans `rendu.md` (disque solaire, voile de neige, grains de peau sous le pixel) ; ne pas reprendre ses lignes qui baissent la qualité | aucun à surveiller selon la ligne | **moyen à fort** (CG) | monde, créatures |
| 23 | Variantes et matières partagées | Moins de shaders et de changements d'état | Réutiliser `Shader` et `ShaderMaterial` | **partiel** (matières partagées par famille, `cover.gd`) | aucun | faible | technique |
| 24 | Précompilation des pipelines | Supprime les saccades au premier dessin | Automatique depuis 4.4 (ubershaders + précompilation au chargement) ; moniteurs `PIPELINE_COMPILATIONS_*` ; baker de shaders à l'export (4.5+) | **partiel** : `bake/warmup.gd` appelé sur la rive seule (`shore/shore_stage.gd:351`) ; cellule, ouverture, globe et 2D non chauffés (la doc dit que la 2D n'est pas précompilée) | aucun | **fort sur les saccades** | technique |
| 25 | Budget par image, étalement | Coupe un gros travail en tranches | `await get_tree().process_frame`, tâches différées | **partiel** : chargement étagé (`bake/loader.gd`, `ground.gd:build(pause)`) ; en jeu, rien de général | aucun | moyen (saccades) | technique |
| 26 | Fils d'exécution, déport | Sort le calcul du fil principal | `WorkerThreadPool`, `Thread` ; l'arbre de scène et le `RenderingServer` ne sont pas sûrs par défaut | **partiel** : sons, rochers, neige, voiles, cuvette, peaux en Rust (`crates/godot_bridge/src/creature.rs:354`, `coat.rs:328`) ; pose des créatures en GDScript | aucun si résultat identique | faible sur la moyenne (CG limitante), moyen sur les pics | technique |
| 27 | Serveurs bas niveau | Évite le coût des nœuds | `RenderingServer`, `PhysicsServer3D` | **absent** ; utile à partir de dizaines de milliers d'objets mobiles | aucun | faible | technique |
| 28 | Réserves d'objets, allocations | Réutilise au lieu de créer en jeu | Tableaux et nœuds préalloués | **partiel** : réserve de gerbes (`snow/spray.gd`), voix (`trame_sound.gd`) ; `splash.gd` crée des nœuds, `creature.gd:_floor_under` crée une requête de rayon par image | aucun | faible (pics) | technique, jeu |
| 29 | Cadence réduite au loin ou hors champ | Anime moins souvent ce qu'on ne voit pas | À la main, `VisibleOnScreenNotifier3D` | **fait** pour les créatures hors joueur (`locomotion/creature.gd:275-290`, 30 m ou hors champ) | surveiller (ombre hors champ) | déjà pris | créatures |
| 30 | Chargement en arrière-plan, flux du monde | Charge sans figer | `ResourceLoader.load_threaded_request/get` ; tuiles | **partiel** (`game/loading.gd`, `bake/loader.gd`) ; flux du monde **sans objet** (une vallée bornée) | aucun | moyen (chargement) | technique |
| 31 | Cache disque des précalculs | Calcule une fois, relit ensuite | `FileAccess`, `ResourceSaver` | **partiel** : sons, matières, nuages, rochers en `user://` ; `bake/disk_cache.gd` écrit mais sert seulement à purger et vider ; terrain, semis, imposteurs refaits (`precalcul.md`) | aucun si la clé est complète | **fort sur le chargement**, nul en images/s | technique, monde |
| 32 | Physique simple | Formes simples, couches, sommeil | `HeightMapShape3D`, `collision_layer`, sommeil, Jolt | **fait / sans objet** : sol en hauteurs (`shore/landscape_stage.gd:172`), peu de corps | aucun | faible | jeu |
| 33 | Interface redessinée au changement | Pas de redessin inutile | `queue_redraw` à la demande | **partiel** : `shore/shore_hud.gd:251-253` redessine à chaque image | aucun | faible (CPU) | jeu |
| 34 | Audio | Limite les voix, diffuse les longs fichiers | `AudioStreamPlayer`, `max_polyphony`, bus | **fait** pour l'essentiel (banques cuites en fils, `sound_bank.gd`) | interdit de couper des voix audibles | faible | son |
| 35 | Logique lointaine au ralenti | Simule moins ce qui est loin | À la main (Rust) | **sans objet** (cinq créatures au plus) | toucherait aux règles | nul | jeu |
| 36 | Mise à l'échelle et anticrénelage temporel | Dessine moins de pixels puis reconstruit | `scaling_3d_mode` (FSR 1, FSR 2.2), `use_taa`, `mesh` mipmap bias | **réglage de qualité**, pas une optimisation : 100 % par défaut sur la rive (décision 80) | interdit d'en faire un gain | (4,6 ms entre 0,67 et 1,0, mesuré à 13 h 50) | technique |
| 37 | Ombrage à cadence variable (VRS) | Moins de calcul par zone d'écran | `rendering/vrs/mode` | **absent**, à laisser | **interdit** : la doc annonce une baisse de qualité | - | technique |
| 38 | Nanite, ombres virtuelles | Géométrie et ombres pilotées par la carte (Unreal) | Aucun équivalent connu (à vérifier) | **sans objet** | - | - | technique |

## À faire en premier (les dix meilleurs rapports gain / risque)

1. **Une capture d'image au calme en « élevé »** (profileur visuel ou RenderDoc) pour remplir « Classement des coûts ». Technique.
   Un seul passage, sans variantes ni coupures (consigne de mesure de Tom) ; c'est lui qui confirme ou retourne l'ordre des lignes 3 à 7.
2. **Trouver la cause des pics** : `tools/perf_probe.gd` et les moniteurs de compilation de pipelines pendant un parcours. Technique.
   Puis traiter la cause nommée ; le 99e centile (39,5 ms) est le seul relevé hors du plancher.
3. **Borner chaque tuile d'herbe** en distance (`visibility_range_end` au-delà du fondu du shader). Monde.
   Moins de sommets écrasés calculés pour rien ; vérifier en vol, la distance du moteur est en 3D (`paysage.md` n° 3).
4. **Ne plus calculer l'invisible dans les shaders** : disque solaire sous `if`, voile de neige seulement s'il neige, grains de peau plus petits que le pixel. Monde, créatures.
   Image identique ou presque ; lignes 3, 5 et 10 de `rendu.md`, à revérifier dans le code avant.
5. **Étendre la chauffe des shaders** aux autres âges (cellule, ouverture, globe, 2D au premier affichage). Technique.
   `bake/warmup.gd` existe déjà ; rien à inventer, aucun effet à l'image.
6. **Réduire le surdessin de l'herbe et des feuillages** si la capture le désigne. Monde.
   Découpe des cartes au plus près et ciseau ou hachage alpha, avec comparaison de captures (bords, scintillement).
7. **Cuire le procédural restant** (atmosphère, reflet du ciel, relief de neige) à résolution égale ou supérieure. Monde.
   Accepté seulement si la paire avant/après est indiscernable.
8. **Doubles d'ombre pour le gîte, les signes du lieu et les autres gros objets**, sur le modèle de `remains.gd`. Monde.
   Comparer les silhouettes au soleil rasant ; compter les triangles avant et après.
9. **Cache disque du terrain, des semis et des imposteurs** avec `DiskCache`, déjà écrit. Technique, monde.
   N'ajoute pas d'images/s ; raccourcit le chargement à résultat identique.
10. **Étaler et préallouer en jeu** ce que le n° 2 désigne (éclaboussures, rayons au sol, redessin du HUD). Technique, jeu.
    Petits gains, sans effet à l'image ; ne rien faire sans pic constaté.

## Ce qu'on ne fera pas

- Baisser la netteté 3D, ou présenter FSR ou TAA comme un gain ; activer le VRS.
- Raccourcir la portée des ombres, de l'herbe ou des objets là où cela se voit ; réduire densité, flocons, pas de rayons, texels de ciel.
- Couper SDFGI, brume volumétrique, SSAO, ombres douces, profondeur de champ, ombres d'objets visibles.
- Monter `mesh_lod_threshold`, passer à une compression qui marque l'image (S3TC ou Basis sur les matières).
- Fondre des LOD de façon visible, ou afficher des textures floues après un chargement.

## Sources

**Documentation officielle, page ouverte** (lue à travers le résumé automatique de l'outil de lecture, pas mot à mot) :

- https://docs.godotengine.org/en/4.8/tutorials/performance/optimizing_3d_performance.html (culling, prépasse, transparence, LOD, instanciation, lumière cuite, animation)
- https://docs.godotengine.org/en/4.8/tutorials/performance/pipeline_compilations.html (ubershaders, précompilation, moniteurs, 2D non couverte)
- https://docs.godotengine.org/en/4.8/tutorials/3d/mesh_lod.html (seuil 1 px, `lod_bias`, un seul niveau par `MultiMesh`)
- https://docs.godotengine.org/en/4.8/tutorials/3d/visibility_ranges.html
- https://docs.godotengine.org/en/4.8/tutorials/3d/occlusion_culling.html (coût CPU, peu utile en terrain ouvert)
- https://docs.godotengine.org/en/4.8/tutorials/performance/using_multimesh.html (pas d'élimination par instance)
- https://docs.godotengine.org/en/4.8/tutorials/performance/gpu_optimization.html
- https://docs.godotengine.org/en/4.8/tutorials/performance/cpu_optimization.html
- https://docs.godotengine.org/en/4.8/tutorials/performance/general_optimization.html (méthode)
- https://docs.godotengine.org/en/4.8/tutorials/performance/thread_safe_apis.html
- https://docs.godotengine.org/en/4.8/tutorials/performance/using_multiple_threads.html (ne traite pas `WorkerThreadPool`)
- https://docs.godotengine.org/en/4.8/tutorials/performance/using_servers.html
- https://docs.godotengine.org/en/4.8/tutorials/io/background_loading.html
- https://docs.godotengine.org/en/4.8/tutorials/3d/lights_and_shadows.html (cascades, atlas et cache des lampes)
- https://docs.godotengine.org/en/4.8/tutorials/3d/resolution_scaling.html
- https://docs.godotengine.org/en/4.8/tutorials/3d/variable_rate_shading.html
- https://docs.godotengine.org/en/4.8/tutorials/assets_pipeline/importing_images.html (compression, mipmaps)
- https://docs.godotengine.org/en/4.8/tutorials/rendering/texture_streaming.html (expérimental, exclusions)
- https://docs.godotengine.org/en/4.8/classes/class_renderingserver.html (lue en partie seulement)

**Grands studios : vus seulement dans des extraits de recherche**, pages non ouvertes :

- https://dev.epicgames.com/documentation/unreal-engine/pso-precaching-for-unreal-engine
- https://dev.epicgames.com/documentation/unreal-engine/virtual-shadow-maps-in-unreal-engine
- https://dev.epicgames.com/documentation/en-us/unreal-engine/animation-budget-allocator-in-unreal-engine
- https://dev.epicgames.com/documentation/unreal-engine/significance-manager-in-unreal-engine
- https://developers.meta.com/horizon/documentation/unity/po-assetstreaming/
- https://developer.unigine.com/en/docs/2.17/learn/10_optimization/2

Il n'existe pas, à notre connaissance, de liste « AAA » officielle unique : ce tableau assemble la documentation de Godot, ces extraits et l'usage courant du métier. L'étalement par image, les réserves d'objets et RenderDoc relèvent de cet usage courant et **n'ont pas été vérifiés** dans une source lue.
