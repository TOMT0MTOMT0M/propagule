# Précalcul et écran de chargement

> **Obsolète en partie (22/12/2026).** Le socle (lot 1) est construit dans `godot/bake/`, pas sous les noms de fichiers proposés au § 4. Pour ce qui existe et ce qui est branché, lire [docs/technique/precalcul-et-chargement.md](../technique/precalcul-et-chargement.md).

22/12/2026. Lecture du code seule (modifié en parallèle : les numéros de ligne peuvent bouger), rien lancé ni mesuré. Chemins depuis `godot/` sauf `crates/`. Complète les quatre listes voisines sans les répéter.

**À savoir avant.** Les seuls temps de chargement relevés pour le paysage : 10 à 14 s la première fois, 4 à 5 s ensuite (`docs/perf/landscape-proof.md:78`, machine partagée). Rien ne justifie aujourd'hui « quelques minutes » : n'allonger le chargement que pour ce qui se mesure. Le précalcul raccourcit les attentes et supprime des à-coups ; il accélère peu l'image par seconde.

## 1. Inventaire

Destinations : **(a)** cuit une fois, livré avec le jeu ; **(b)** premier passage, gardé dans `user://cache/` ; **(c)** à chaque chargement, derrière le rideau, dans des fils ; **(d)** temps réel.

### Déjà en cache

| Élément | Où | Cache actuel | Aller vers |
|---|---|---|---|
| Matières (9 couches 1024²) et feuillages (6) | `landscape/gpu_bake.gd:86`, appelés `landscape_proof.gd:84-85` | `user://landscape_*_{0_9,16_6}_1024.bin`, RGBA8 non compressé, 96 + 64 Mo | **(a)** : ne dépendent que du code et des scans |
| Voûte de nuages 1536² | `gpu_bake.gd:116`, appelée `landscape_proof.gd:100` | `*_clouds.bin`, 18 Mo | **(a)** : soleil fixe (`SUN_HEIGHT`, `SUN_TURN`, `:24-25`) |
| Champs de distance des rochers et ruines (7 formes) | `landscape/remains.gd:81-126` | `*_solids.bin`, 14 Mo | **(a)** : indépendants du site |
| LOD de ces 7 formes | `remains.gd:127-129`, `:141-146` | refaits à chaque chargement | **(a)** avec les formes |
| Sons, musique, ambiances | `audio/sound_bank.gd:6`, `music/music_bank.gd:9`, `ambience/ambience_bank.gd:6` | trois dossiers `user://audio_cache*`, 86 Mo, rendus dans des fils | **(b)**, tels quels |
| Shaders et pipelines | Godot | `user://shader_cache`, `user://vulkan` | voir §3 |

### Sans cache

| Élément | Où | Refait | Dépend de | Aller vers |
|---|---|---|---|---|
| Terrain et érosion (1 400 + 420 itérations GPU, deux cartes 1024²) | `landscape/ground.gd:54-55`, `gpu_bake.gd:28-80`, `glsl_terrain.gd:9-21` | chaque arrivée sur la rive | site | **(b)**, binaire, environ 64 Mo par site |
| Buttes, radiers, bornes des cases | `ground.gd:62-66`, `:91`, `:115`, `:136` | idem | site | **(b)** avec le terrain |
| Grilles de dalles | `ground.gd:81-85` | idem | rien | **(a)** ou laisser (petit) |
| Maillages d'herbe, fougères, tapis, arbres (GDScript) | `landscape/cover.gd:54-73`, `:269-285` | idem | site, graines 2200 et 7000+ | **(b)**, `.res` |
| Semis des arbres et lisières (jusqu'à 128 000 essais) | `cover.gd:294-336`, `:404-429` | idem | site | **(b)**, binaire |
| Imposteurs d'arbres (8 vues, couleur et normale) | `landscape/impostors.gd:14-65`, `cover.gd:339-345` | idem | site | **(b)**, images |
| Sous-bois, comestibles, bois mort, litière | `landscape/undergrowth.gd:22-33` | idem | site, graine 7300 | **(c)** ; **(b)** si mesuré lourd (des règles lisent les positions) |
| Signes du lieu, gîte | `landscape/features.gd:15-18`, `shelter.gd:11-18`, `shore/den.gd:16-48` | idem | site | **(c)** |
| Carte d'écoulement de la rivière (24 576 cases) | `landscape/river.gd:31-99` | idem | site | **(b)**, RGBAF, 384 Ko |
| Carte de hauteur de la pluie (256², 65 536 appels) | `weather/weather_director.gd:115-127`, appelée `landscape_proof.gd:145` | idem | site | **(b)**, RGF, 512 Ko |
| Congères (512², deux passes) | `snow/snow.gd:60-103` | idem, même sans neige | site, obstacles, **vent du jour** | **(c)** en fil, à la première neige (un cache par vent sert peu) |
| Peaux (maillage cuit + motif à 3 000 pas) | `locomotion/creature.gd:66`, `crates/godot_bridge/src/creature.rs:~245-262`, `crates/creature_mesh/src/coat.rs:~190-260` | joueur, chasseuse, chaque petit ; chaque chargement | recette, motif, version de `creature_mesh` | **(b)**, binaire côté Rust. La chasseuse (recette fixe) : **(a)** possible |
| Cris des créatures (4 variantes par émotion) | `audio/voice/creature_voice.gd:25-45` | au premier cri, mémoire seule | corps, émotion, numéro | **(c)** pour le joueur et la chasseuse |
| Textures de bruit des matières (sel, glace, neige) | `landscape/matter.gd:8-37` | à chaque appel de `mineral` | graines fixes | **(a)** ; au minimum `static` |
| Bruits des débris et de l'eau météo | `weather/renderer.gd:179`, `:598` | chaque scène | rien | **(a)** |
| Cuvette de l'Étiage (480 × 270, GDScript) | `game/ebb.gd:132-159` | chaque sortie de l'eau | graines 7 et 23 | **(a)**, image RGF d'environ 1 Mo |
| Mipmaps du relief du globe (5400 × 2700) | `globe/globe_proof.gd:141-143` | chaque visite | rien | **(a)**, dans `globe/tools/pack_globe.gd` |
| Contours des cellules | `scripts/recipe_atlas.gd:30-60` | par recette, en mémoire | recette | **(d)** (correctif prévu dans la liste « interface ») |

Reste **(d)** : simulation, météo, vagues de l'ouverture (`opening/ocean/wave_generator.gd`), traces et ondes (`landscape/trail.gd`, `snow/snow_map.gd`), voiles et chair, ombres de contact, ciel de nuit, herbe suivant la caméra.

### Format et clés

- **Livré :** textures importées compressées GPU. `Image.compress` n'existe **que dans l'éditeur** ([Image](https://docs.godotengine.org/en/4.8/classes/class_image.html)) : la compression se fait chez nous, par un outil à la manière de `pack_globe.gd` (`ResourceSaver` + `FLAG_COMPRESS`, zstd, [doc](https://docs.godotengine.org/en/4.8/classes/class_resourcesaver.html)). En BC7, les 160 Mo de matières tomberaient à environ 40 Mo, sur disque et en mémoire vidéo (calcul : 1 octet par pixel contre 4). Perte à juger à l'image. Coût : des binaires lourds dans le dépôt, à régénérer quand les shaders de cuisson changent.
- **Cache joueur :** non compressible en BC au lancement. Binaire brut avec en-tête (version, taille) ; zstd seulement si une mesure sur disque dur montre un gain.
- **Clé :** `version de recette / sujet / site / graine / résolution`, plus l'empreinte du code quand elle est lisible. Les banques sonores ne l'ajoutent que `if FileAccess.file_exists(path)` : dans un jeu exporté, ne pas compter dessus (à vérifier), d'où un numéro de version écrit en dur. Le pilote graphique n'entre pas dans la clé des données.
- **Invalidation :** un fichier dont l'en-tête, la clé ou la taille ne colle pas est recalculé. Écriture dans un `.tmp` puis renommage, partout (seuls les sons et la musique le font aujourd'hui).

## 2. Effets à figer

| Effet | Faisable dans Godot 4.8 ? | Conseil |
|---|---|---|
| Lightmaps cuites par site | **Non.** La cuisson n'existe que dans l'éditeur, pas dans un jeu exporté ([LightmapGI](https://docs.godotengine.org/en/4.8/classes/class_lightmapgi.html)). De plus le relief est déplacé par le shader sur des grilles plates, et le ciel change. | Abandonner |
| `VoxelGI` cuit au chargement | Oui, `bake()` marche dans un jeu exporté, en 5 à 20 s dans la plupart des scènes ([VoxelGI](https://docs.godotengine.org/en/4.8/classes/class_voxelgi.html)). 8 nœuds affichés au plus ([tutoriel](https://docs.godotengine.org/en/4.8/tutorials/3d/global_illumination/using_voxel_gi.html)) pour une carte de 384 m ; qualité qui baisse avec la taille. | Un seul essai possible autour du gîte ; sinon non |
| SDFGI | Déjà actif en « eleve » ; fait pour les mondes procéduraux, coûteux, et converge en 30 images par défaut ([SDFGI](https://docs.godotengine.org/en/4.8/tutorials/3d/global_illumination/using_sdfgi.html)) | Garder, derrière le rideau le temps de converger ; demi-résolution (liste « rendu ») |
| Occlusion du terrain | Déjà cuite : troisième canal de la seconde carte du terrain (`gpu_bake.gd:27`) | Rien |
| Ombres lointaines | Simple avec notre shader : carte d'ombre du relief par site pour le soleil fixe, lue au-delà de la portée des cascades (190 m en « eleve »). Fait maison, pas une fonction de Godot. La nuit demande une autre direction : l'éteindre alors. | **(b)**, à côté du terrain |
| Occlusion culling | Oui : `ArrayOccluder3D` créé par script et réglage projet à activer ; rastérisé sur le CPU, peu utile en grand espace ouvert ([doc](https://docs.godotengine.org/en/4.8/tutorials/3d/occlusion_culling.html)) | Non pour la vallée, sauf mesure contraire |
| Reflets (sondes) | `ReflectionProbe` en `UPDATE_ONCE` : peu coûteux, mais ne suit ni la géométrie ni la lumière qui change ([doc](https://docs.godotengine.org/en/4.8/classes/class_reflectionprobe.html)) | Pas sur la rive (jour et nuit) |
| Nuages | Déjà en texture | Livrer (a) |
| Ciel | Le shader lit `TIME` (`sky.gdshader:29`, `:43`). Radiance réglable, déjà en `INCREMENTAL` ([Sky](https://docs.godotengine.org/en/4.8/classes/class_sky.html)). Une table de l'atmosphère par hauteur de soleil est possible (idée 13) | Radiance 128 et moins de pas (liste « rendu ») ; table plus tard, après mesure |
| Brouillard | Aucune cuisson documentée pour le brouillard volumétrique ; une texture de densité 3D, petite (64³ au plus), est possible ([doc](https://docs.godotengine.org/en/4.8/tutorials/3d/volumetric_fog.html)) | **(d)** ; si `mist.gdshader` pèse, lire une texture 3D cuite |
| Caustiques | Deux bruits animés (`water.gdshader:133`, `ebb.gdshader:89`) ; une texture raccordable en boucle les remplace | (a), seulement si mesuré |
| Vent de l'herbe | Calculé dans le shader ; une texture de bruit de vent peut remplacer le bruit | **(d)** |
| Écoulement de l'eau | Déjà une carte | La mettre en cache |
| Imposteurs | Déjà là | Les mettre en cache |
| Niveaux de détail | LOD automatiques (déjà sur les rochers) et plages de visibilité se cumulent ; le fondu rend l'objet transparent et coûte ([doc](https://docs.godotengine.org/en/4.8/tutorials/3d/visibility_ranges.html)) | Pas de HLOD fusionné ici (buissons déplacés par `clear_brush`) |
| Shaders et pipelines (69 `.gdshader`) | Oui. Godot précompile au chargement des ressources (« ubershaders »), mais **pas** ce que portent les nœuds, comme `material_override`, très utilisé ici ; activer une fonction en jeu (SDFGI, brouillard...) provoque un à-coup ([doc](https://docs.godotengine.org/en/4.8/tutorials/performance/pipeline_compilations.html)) | Scène de chauffe (§4). « Shader baker » à cocher à l'export (désactivé par défaut) : raccourcit le premier lancement, ne supprime pas les à-coups. Pas encore d'`export_presets.cfg` |

## 3. L'écran de chargement

**Deux moments.**

1. **Démarrage** (avant le menu) : cache vérifié ; banques sonores et musique ; chauffe des shaders ; globe en `load_threaded_request` (on peut suivre la progression, [doc](https://docs.godotengine.org/en/4.8/tutorials/io/background_loading.html)).
2. **Après le choix du site :** préparer la rive de ce site pendant l'ouverture et la phase cellule, qui durent longtemps : terrain, rivière, semis, imposteurs, peau de la chasseuse. Au passage à la rive il ne reste qu'à monter les nœuds. Sur une reprise de partie, les mêmes étapes derrière le rideau.

**Ordre (rive) :** textures livrées (`load_threaded_request`) → terrain (GPU) → rivière, pluie → rochers → couvert, imposteurs → eau, sous-bois → peaux → nœuds → 30 images pour le SDFGI → lever du rideau.

**Fils.**
- `WorkerThreadPool` : calculs purs (rivière, congères, cuvette, semis, lecture et écriture des fichiers). Peaux : déjà dans un fil Rust.
- Fil principal : tout nœud ajouté à l'arbre, imposteurs (`SubViewport`), création des textures. La scène active n'est pas sûre entre fils et il faut éviter d'y toucher le GPU depuis un autre fil ([doc](https://docs.godotengine.org/en/4.8/tutorials/performance/thread_safe_apis.html)).
- `GpuBake` : utilise un `RenderingDevice` local, prévu pour calculer sur un fil séparé ([doc](https://docs.godotengine.org/en/4.8/classes/class_renderingdevice.html)). Le créer, l'utiliser et le libérer dans le même fil ; à prototyper. Sinon rester sur le fil principal avec un `await` entre les lots.

**Chauffe des shaders.** Derrière le rideau, mais réellement dessinée (un rideau par-dessus, pas des nœuds cachés par `hide()`) : un exemplaire de chaque couple maillage + matière, particules et `MultiMesh` compris, avec les réglages de qualité du joueur déjà appliqués. Deux images, puis libérer. Contrôle : les compteurs « Surface » et « Draw » des moniteurs ne doivent plus monter en jeu.

**Barre honnête.** Étapes pondérées par leur durée relevée au dernier passage sur cette machine (défaut livré pour la première fois) ; chaque étape avance sur un compte réel (notes rendues, lots GPU, fichiers). Elle ne recule pas et n'avance pas au temps écoulé. Aucune durée annoncée tant qu'elle n'est pas connue.

**Ce qu'on montre (style Membrane).** Fond sombre du jeu, la cellule ou la goutte du joueur au centre, la progression en `vesicle_gauge` qui se remplit, une ligne de vérité sur l'étape (« L'eau creuse la vallée »), et au premier lancement « Cette préparation n'a lieu qu'une fois ». Reprendre `game/passage.gd` pour les transitions. Rien de coûteux à l'écran pendant la cuisson.

**Reprise.** Chaque produit est un fichier complet, écrit en `.tmp` puis renommé. En relançant, les fichiers présents sont sautés ; les `.tmp` sont supprimés. Quitter attend la fin du lot en cours (`cancel` des banques). Aujourd'hui `ambience_bank.gd:61` et `gpu_bake.gd:101-106`, `:143-145` écrivent directement, et une voûte de nuages tronquée n'est pas détectée.

**Taille et bouton.** Relevé sur la machine de développement : paysage environ 224 Mo (un site, restes d'essais compris), sons 86 Mo, caches Godot environ 250 Mo. Avec (a), le cache du joueur tombe à environ 65 Mo de terrain par site plus les sons : garder les 3 derniers sites (environ 300 Mo au total, caches Godot en plus) ; les 10 sites d'avance prendraient environ 640 Mo. Dans les options : « Cache : X Mo — Vider » (nos dossiers seulement, jamais les sauvegardes ni `shader_cache`), avec « il sera refait au prochain lancement ».

## 4. Lots (une demi-journée au plus chacun)

| Lot | Contenu | Fichiers | Risque |
|---|---|---|---|
| **1. Socle** | `user://cache/` (clé, en-tête, `.tmp`, purge) ; écran de chargement à étapes ; chauffe des shaders. Mesurer avant et après | nouveaux `game/disk_cache.gd`, `ui/loading_screen.gd`, `game/warmup.gd` ; `game/game.gd` | Moyen : `game.gd` est très modifié ; la chauffe peut oublier des variantes |
| 2. Terrain en cache | Cartes par site, `_measure_cells` compris ; 3 sites gardés | `landscape/gpu_bake.gd`, `ground.gd` | Faible |
| 3. Matières, feuillages, nuages livrés | Outil de cuisson, compression, chargement ; secours sur la cuisson actuelle | nouveau `landscape/tools/pack_bake.gd`, `gpu_bake.gd`, `landscape_proof.gd` | Moyen : artefacts de compression (normales, alpha des feuilles), poids du dépôt |
| 4. Autres données livrées | Formes et LOD des rochers, cuvette, mipmaps du globe, bruits | `remains.gd`, `game/ebb.gd`, `globe/tools/pack_globe.gd`, `globe_proof.gd`, `matter.gd` | Faible |
| 5. Cartes du site en cache | Rivière, hauteur de pluie, imposteurs | `river.gd`, `weather/weather_director.gd`, `impostors.gd`, `cover.gd` | Faible ; clé incomplète = vieux décor |
| 6. Peaux en cache | Sérialiser le résultat de `dress` ; chauffe des cris | `crates/godot_bridge/src/creature.rs`, `crates/creature_mesh/src/coat.rs`, `audio/voice/creature_voice.gd` | Moyen : version à incrémenter à chaque changement du maillage |
| 7. Arbres et semis en cache | Maillages et positions | `cover.gd`, `shapes.gd` | Moyen : `_lods` et les collisions doivent retrouver la même structure |
| 8. Rive préparée en avance | Lancer les étapes 2 à 7 dès le choix du site | `game/game.gd`, `shore/shore_stage.gd`, `landscape_proof.gd` | Élevé : à-coups pendant le jeu, fil GPU, mémoire |
| 9. Options et export | Taille du cache et bouton ; `export_presets.cfg` (inclure `landscape/textures/`, shader baker) | `ui/options_menu.gd`, projet | Faible |
| 10. Ombres lointaines (facultatif) | Carte d'ombre du relief par site | `gpu_bake.gd`, `landscape/shaders/terrain.gdshader` | Moyen : raccord avec les cascades |

**Les trois qui rapporteraient le plus (estimation, à confirmer par la mesure du lot 1) :** la chauffe des shaders (à-coups au premier affichage) ; matières, feuillages et nuages livrés (premier chargement, et environ 120 Mo de mémoire vidéo de moins) ; terrain en cache par site (1 820 itérations GPU évitées à chaque retour sur la rive). Les peaux viennent juste après.
