# Ne pas payer ce qu'on ne voit pas

Lot O (`d72084e`), 22/12/2026. **Aucun gain mesuré** : la mesure revient à la direction Technique. Entrée : [creatures.md](creatures.md). Pistes d'origine : [creature-et-rive.md](../optimisation/creature-et-rive.md).

## Corps lointains (`godot/locomotion/creature.gd`)

Le corps du joueur est toujours à plein régime. Il est reconnu par `get_parent().player == self`.

Un autre corps passe en régime allégé :

- au-delà de `FAR_AWAY` (30 m) de la caméra ;
- ou hors du champ au-delà de `UNSEEN_AWAY` (12 m).

En régime allégé :

| Coupé ou réduit | Gardé |
|---|---|
| pose une image sur deux, jamais à plus de `LONG_STEP` (1/30 s) d'écart | le mouvement en Rust, à chaque image |
| organes, souffle et buée non animés | les ailes visibles gardent leur drapé |
| voiles hors champ non résolues | la météo et la mouillure |

## Corps que l'écran ne peut pas montrer (23/12/2026)

Un corps qui n'est pas celui du joueur est **caché** quand ni lui ni son ombre ne peuvent toucher le champ de la caméra, à n'importe quelle distance :

- le corps : sphère large (demi-envergure ou trois hauteurs de hanche, plus 1 m) contre les six faces du champ (`_in_view`) ; le champ est lu une fois par image pour tous les corps (`_field`) ;
- l'ombre : la même sphère balayée le long de chaque soleil qui porte une ombre, jusqu'au sol (400 m au plus), contre les mêmes faces (`_shade_in_view`). Les soleils sont cherchés dans la scène toutes les 600 images.

Caché, le corps garde tout ce qui compte hors de l'image : mouvement, pose (donc pas, traces, bruits de pas, regard), mouillure, voix et place du nœud. Il ne calcule plus ce qui ne sert qu'à l'image : chair souple, écriture des os, voiles, uniformes de peau, finesse des yeux, souffle. À son retour il est posé dans l'image même, et la chair repart sans secousse (`SoftFlesh.skip`).

`--unseen=all` calcule tout comme si chaque corps était à l'écran : c'est la référence pour comparer. Banc de vol, 7 corps dont un seul suivi par la caméra, sans fenêtre : 1,56 ms par image avec `--unseen=all`, 1,29 ms sans.

## Autres coupes

| Quoi | Où | Règle |
|---|---|---|
| Pelage au loin | `living_skin.gd`, `dress` | `visibility_range_end` = réglage vidéo `down_range` (25 m) ; avant cette portée, les touffes se font moins nombreuses et plus larges, puis rentrent dans la peau (`reach` de `down.gdshader`) |
| Semis du pelage | `living_skin.gd`, `_plant` ; `fur.gd`, `sow` | un pelage par peau, partagé par tous les individus (`DOWNS_KEPT`, 16 gardés), semé dans un fil à part. Le premier corps reste peint en poil couché, sans touffes, une fraction de seconde (0,16 à 0,30 s au studio) ; un banc attend `down_ready()` avant de photographier |
| Paupières, buée | `living_skin.gd` | portée de 40 m et 15 m |
| Uniformes `tone`, `soak`, `night`, `lid`, `water_y`, `squash`, `jolt` | `living_skin.gd`, `organs.gd` | écrits seulement s'ils changent |
| Rayons au sol des pattes en vol | `rig.gd`, `_high_above` | aucun au-delà de `AIRBORNE_HIPS` (3) hauteurs de hanche et à plus de `LANDING_S` (0,6 s) du sol |
| Recherche du sommet le plus proche | `organs.gd`, `_sort_points`, `nearest` | grille de cases (`GRID`), même résultat qu'un parcours complet |
| Détails de peau sous le pixel | `skin.gdshader` (`cell_fade` et fondus voisins) | écailles, plis, verrues s'effacent quand ils tiennent dans un ou deux pixels |
| Cache de peau par recette | pont, `creature.rs` (`cbc54de`, direction Technique) | la chasseuse n'est plus recalculée à chaque retour ; depuis le 31/12/2026, la peau la moins récemment **servie** sort, et 16 places (`SKINS_KEPT`, environ 80 Mo, contre 50 pour les 10 d'avant) couvrent les 9 espèces à portée au pire, le joueur et l'éditeur |

## Recentrage du monde ouvert (26/12/2026)

`Creature.feet_mesh` est en lecture seule après `setup` : `rebase.gd` parcourait un à un tous ses sommets, pour chaque corps, à chaque recentrage, alors qu'aucun n'est une place du monde. Mesuré par `dir-technique` corps par corps, machine chargée : quadrupède 26,2 ms à 1,5 ; ailé 80,6 ms à 4,9. Rien ne doit écrire dans `feet_mesh` après `setup`.

## Peau montée une fois par espèce (lot K2, 26/12/2026)

`LivingSkin.dress` garde par espèce le maillage de la peau, le tri des sommets (`organs.gd`) et la teinte des paupières ; matières, squelette et `Skin` restent propres à chaque bête. La clé se calcule après `VeilRig.add_bones`, qui réécrit les os. Un maillage gardé est partagé : ne pas l'écrire. La première bête d'une espèce paie encore tout.

Preuve, sans affichage : sept corps, 34 220 valeurs comparées à l'ancien script, aucun écart, aucune fuite.

## Naissance d'une ailée (lot K1, 26/12/2026)

La pose d'une ailée figeait l'image : `VeilRig.add_bones` cherche, sommet par sommet, à quel os de rendu confier la peau des rayons, et `VeilSheet` refaisait la grille de ses ailes. Ni l'un ni l'autre ne dépend de l'individu.

| Quoi | Où | Clé de la mémoire (12 entrées, la plus anciennement servie sort) |
|---|---|---|
| os de la peau, rayons servis | `veil_rig.gd`, `add_bones` | empreintes de tout ce que lit le calcul : sommets, os et poids de la peau (donc la recette, aperçu ou cuit), os du plan, rayons, premiers os de rendu, longueurs |
| maillage plat des ailes | `veil_sheet.gd`, `_wing_mesh` | largeur de chaque panneau, dans l'ordre |
| coins et triangles des panneaux | `veil_sheet.gd`, `_weave_more` | aucune : les mêmes pour toute aile ; seize panneaux tissés au chargement du script, allongés au besoin |

- Restent propres à chaque bête : les os ajoutés au squelette, l'image de l'étoffe, la matière.
- Le tableau gardé n'est jamais donné : chaque peau reçoit une copie. Le maillage gardé, lui, est partagé : ne pas l'écrire.
- Les deux mémoires se vident à la fermeture (`tree_exiting`).
- Première bête d'une espèce et retouche dans l'éditeur : `_seat_skin` appelle `CreatureBody.wing_bones` (pont) si la DLL le porte, 1 à 2 ms pour 40 000 sommets ; sinon le même calcul en GDScript (`_seat_here`), 60 à 100 ms.
- Les boîtes de tri (`dd2fb7b`) avaient ajouté 25 à 60 ms à cette première pose : la peau d'une ailée était relue sommet par sommet en GDScript. Corrigé, voir [la peau](creatures-peau.md), « Boîtes de tri ».
- Les shaders des voiles sont lus au chargement du script (`_static_init`), pas à la première ailée.
- Les rayons au sol des ailes (`_feel_ground`) réécrivent un seul objet par corps au lieu d'en créer 16 à 28 par image.

Preuve, sans affichage (rend `VEIL-BIRTH: PASS`) : compare octet à octet à l'ancien calcul, recopié dans le banc, pour l'espèce 9 de la graine 1 (la 42 n'a plus d'ailes) et pour l'éventail, en cuit et en aperçu. Le pont y est aussi appelé directement (`path RUST` ou `path GDSCRIPT`), pour qu'un repli ne passe pas pour une preuve ; `shader_bones` et `bone_room` y sont comparés aux boucles de `living_skin.gd`.

```bash
"$PROPAGULE_GODOT" --headless --path godot res://locomotion/veil_birth_proof.tscn --fixed-fps 60 -- --unseen=all --births=4
```

## Ce qui a été vu

Image de près identique avant et après : `out/essaim/dir-creatures/lot-o/planche-pres.png`.

## Pas vérifié en jeu

- La reconnaissance du joueur sur la rive (`get_parent().player`).
- L'atterrissage après un vrai vol, les rayons au sol ayant été coupés en l'air.
- Le retour de la chasseuse dans le champ (saut de pose possible).
- Tout gain de temps par image.

Ces trois premiers points devaient être contrôlés au film de vol du lot C2.

## Pas fait

- Ailes fermées résolues une image sur deux.
- Motif de peau calculé sur quatre fils, identique au bit près.
- Niveaux de détail du maillage : fabriqués en Rust le 26/12 (plus bas), pas encore branchés.

## Où part le temps d'un corps (mesure du 22/12/2026, 20 h 15, chantier de la décision 88)

Compteurs de temps par étape dans `godot/locomotion/clock.gd`, éteints sauf `--clock` sur les bancs (`film.tscn`, `flight_film.tscn`, `locomotion_proof.tscn`). Chaque `Clock.mark("étape")` de `creature.gd` et de `rig.gd` ferme une étape ; le banc écrit à la fermeture une ligne `CLOCK` par étape (millisecondes par image tous corps confondus, part, microsecondes par appel).

```bash
"$PROPAGULE_GODOT" --path godot res://locomotion/film.tscn --fixed-fps 60 -- --clock
```

Mesure sur les sept corps des bancs, fenêtre ouverte, machine non réservée (ordre de grandeur, pas une référence : la référence est à `dir-technique`, `docs/studio/perf.md`). Journaux supprimés au ménage du 27/12/2026 : les chiffres utiles sont ci-dessous.

| Étape | Film de marche (ms par image, 7 corps) | Film de vol | Par appel |
|---|---|---|---|
| **Total des scripts des corps** | **4,33** | **3,51** | environ 0,8 ms par corps posé |
| `rig.legs` (pattes : cinématique inverse, sortie du tronc) | 1,00 | 0,76 | 190 µs |
| `rig.wings` (pose des ailes et des os portés) | 0,50 | 0,51 | 100 à 125 µs |
| `veil.solve` (toile : visée, rayons au sol, solveur Rust) | 0,39 | 0,39 | 360 à 470 µs par corps ailé |
| `rig.spine` + `rig.supports` + `rig.feet` | 0,87 | 0,63 | 170 µs |
| `rig.tail` + `rig.head` + `rig.drive` + `rig.carried` | 0,51 | 0,39 | 100 µs |
| `write.bones` (écriture des os dans le squelette) | 0,21 | 0,16 | 40 µs |
| `soft.follow` (chairs molles) | 0,19 | 0,14 | 35 µs |
| `motor` (mouvement, en Rust) | 0,18 | 0,17 | 25 µs |
| peau vivante, météo, voix (tout le reste) | 0,35 | 0,30 | moins de 15 µs chacune |

Ce qu'on en tire :

- **La pose (`rig.gd` et `wing_pose.gd`) pèse 70 % du temps d'un corps**, soit environ 0,55 ms par corps et par image. C'est du calcul pur en GDScript, sans allocation fautive ni travail refait : il ne se gagne pas par retouches, mais par un déport en Rust de toute la pose, comme la toile des ailes (13,7 ms → 0,6 ms).
- L'écriture des os (40 µs par corps) et le déplacement du nœud (1 µs) ne coûtent presque rien : « écrire les os en un seul envoi » ne rapporterait pas.
- Une première mesure donnait 60 % du temps à l'écriture des os : c'était une erreur de l'outil (le premier `_write_pose`, à la naissance, comptait tout le chargement). `Clock.start()` au début de `_write_pose` l'a corrigée.

## Trace de référence de la pose (`godot/locomotion/rig_trace.gd`)

Pour porter la pose en Rust sans changer un seul mouvement, les bancs savent enregistrer tout ce que `rig.gd` lit du monde et la pose qu'il rend, image par image :

```bash
"$PROPAGULE_GODOT" --path godot res://locomotion/film.tscn --fixed-fps 60 -- --trace=C:/chemin/absolu
```

Un fichier `corps-N.rig` par corps. Format décrit en tête de `rig_trace.gd` : recette, capacités, os au repos, capsules des chairs, puis par image le mouvement (`M`), chaque rayon au sol avec sa réponse (`C`), les tirages du regard (`W`) et la pose rendue (`S`). Le portage rejoue les entrées et doit rendre les mêmes os. Traces du 22/12 : `out/essaim/dir-creatures/perf-1/trace-film/` (marche, trot, galop, sauts) et `trace-vol/` (envol, plané, atterrissage, plongée), 2 à 6 Mo par corps, non commitées.

Les crochets dans `rig.gd` (`if trace:`) ne coûtent qu'un test quand l'enregistreur est absent. À retirer avec le chemin GDScript quand le portage aura été éprouvé en jeu.

## Globes des yeux à la finesse que l'écran peut montrer (lot G1, 22/12/2026)

Chaque œil dessinait deux sphères de 48 secteurs sur 32 anneaux (3 000 triangles chacune : le globe et sa paupière), quelle que soit sa taille à l'écran : un corps à dix yeux envoyait 60 000 triangles pour quelques centaines de pixels, dans chaque passe (profondeur, couleur, quatre cascades d'ombre pour les globes).

`living_skin.gd` (`sight`, appelé à chaque image par `creature.gd`) choisit maintenant pour chaque **globe** la sphère la plus grosse, parmi cinq (48×32, 32×20, 24×16, 16×10, 12×8, partagées par tous les corps), dont l'écart à la sphère vraie reste **sous un quart de pixel** à l'écran (`GLOBE_SLIP`) : flèche de la corde × rayon du globe × pixels par mètre à sa distance. Le dessin de l'œil (iris, pupille, reflet, bord de la paupière) se calcule par pixel sur la direction (`normalize(local)` dans `eye.gdshader`) : il ne dépend pas du maillage, seul le contour bouge, de moins d'un quart de pixel. Une marge (`GLOBE_CALM`) évite les allers-retours à la limite. Les paupières gardent la sphère fine : leur relief (bourrelet, arcade, rides) est porté par les sommets.

- Vu par moi, paire au même instant (`--fixed-fps 60`), Six pattes à 1,5 m et à 4 m, agrandie 3 et 4 fois : identique à l'œil (`out/essaim/dir-creatures/yeux-2-1.5-zoom.png`, `yeux-2-4-zoom.png` : avant, après, écart × 8 ; l'écart se réduit à un liseré d'un pixel sur le contour des globes).
- Compté (pas un temps) : image du banc à 4 m, 2 539 344 → 2 455 200 triangles (− 84 000 pour un corps à dix yeux) ; à 1,5 m, − 8 000. Sur la rive (9,6 millions de triangles), c'est moins de 1 % par corps : gain attendu faible, peut-être sous le bruit de mesure.
- Ombre (31/12) : un globe enfoncé dans la tête ne porte plus d'ombre quand son rayon tient dans 1,5 pixel (`GLOBE_SHADE`) : un appel de dessin en moins par œil et par cascade touchée. De près rien ne change ; un globe porté par un mât garde toujours la sienne. Essayé sur les 7 corps connus : toutes présentes à 1,5 m, presque toutes coupées à 30 m.
- Comparer : `--fine-eyes` sur `gpu_probe.tscn` garde les globes au plus fin (`LivingSkin.fine_globes`).

## Sonde du coût d'un corps sur la carte graphique (`godot/locomotion/gpu_probe.tscn`)

```bash
"$PROPAGULE_GODOT" --path godot res://locomotion/gpu_probe.tscn --disable-vsync --resolution 1920x1080 -- --creature=0 --away=4
```

Le corps attend sur place, caméra fixe ; la sonde mesure l'image entière puis la même en retirant une famille à la fois (yeux, paupières, duvet, organes, voiles, ombres portées, matière de la peau remplacée par une matière unie, corps entier). Une ligne `GPU_PROBE` par coupe : temps de la carte, écart à la référence, triangles, appels de dessin. `--shot=fichier.png` écrit l'image de référence et s'arrête. **Les temps ne valent que si aucune autre fenêtre Godot ne tourne** (règle de `docs/studio/perf.md` : seule `dir-technique` mesure des temps d'image) ; mon seul passage complet a été pris pendant un banc d'une autre direction et ne vaut rien. Les nombres de triangles et d'appels, eux, valent toujours. Outil de mesure seulement : aucune coupe n'est un réglage du jeu.

## Niveaux de détail de la peau (lot K4, 26/12/2026)

`creature_mesh::lod` fabrique, pour une peau cuite, des listes de triangles plus courtes **sur les mêmes sommets** : positions, poids et robe ne bougent pas. Chaque niveau vise la moitié des triangles du précédent, cinq niveaux au plus. Un sommet s'efface sur un voisin, le moins cher d'abord (erreur quadratique de Garland et Heckbert, 1997 ; meshoptimizer procède de même, aucune ligne reprise). Aucun hasard, aucune table de hachage : même peau, mêmes niveaux. Les effacements se suivent sur un seul fil ; les premiers avis et le relevé des écarts se partagent entre quatre, sans changer un bit.

Tenu à chaque niveau, et vérifié par `tests/lod.rs` sur 200 corps au hasard et les quatre corps du joueur :

- une peau fermée reste fermée ; un bord ouvert (paupière) reste une boucle, sur des sommets de ce bord ;
- chaque os garde de la peau, et la couture entre deux os reste entre ces deux os ;
- aucune face retournée ni dédoublée. La peau entière a déjà quelques faces que ses normales lissées contredisent, au fond de plis : un niveau peut les garder, pas en faire d'autres.

Chaque niveau porte ses écarts, en mètres, mesurés au pire sommet de la peau entière :

| Champ | Sens |
|---|---|
| `gap` | écart de forme au repos |
| `posed` | le même, toutes articulations pliées de 0,5 rad (quatre poses d'essai) |
| `tint` | écart de teinte du motif (0 à 1) × distance au sommet gardé le plus proche |
| `reach` | le pire des trois, strictement croissant : la clé que Godot compare au pixel |

Relevé sur 17 corps cuits (les sept corps du joueur et d'exemple, dix espèces des mondes 2312 et 7841), motif entier, au milieu et au pire ; 46 000 triangles environ au départ, 87 000 au plus :

| Niveau | Triangles | `gap` (mm) | `posed` (mm) | `tint` (mm) | Clé (mm) | Pris au-delà de, au milieu | au plus tôt | au plus tard |
|---|---|---|---|---|---|---|---|---|
| 1 | 23 000 | 1,1 (5,9) | 1,2 (5,9) | 3,1 (9,3) | 3,1 (9,3) | 6 m | 1,8 m | 17 m |
| 2 | 11 500 | 2,9 (10,1) | 2,9 (10,1) | 6,5 (17,2) | 6,5 (17,2) | 12 m | 4,2 m | 32 m |
| 3 | 5 800 | 6,5 (20,6) | 6,5 (20,6) | 12,8 (32,2) | 12,8 (32,2) | 24 m | 6,8 m | 60 m |
| 4 | 2 900 | 11,3 (32,3) | 11,3 (32,3) | 20,8 (54,1) | 20,8 (54,1) | 39 m | 13 m | 101 m |
| 5 | 1 400 | 18,2 (41,9) | 23,5 (47,2) | 46,7 (129) | 46,7 (129) | 87 m | 27 m | 242 m |

« Pris au-delà de » est un calcul, pas un relevé : clé, seuil d'un demi-pixel, image de 1080 lignes, champ vertical de 60°. « Au plus tôt » est le corps le plus fin du relevé de chaque niveau (2312-13 aux niveaux 1, 4 et 5), « au plus tard » le plus difficile. Un corps peut avoir moins de cinq niveaux : un niveau qui s'écarterait de plus de 50 mm, ou de 2 % du corps s'il est grand, est refusé avec les suivants (un corps sur 17 ici, au niveau 5 ; des corps extrêmes du hasard n'en ont aucun). Durée : 1,6 s au milieu contre 1,0 s pour le maillage, 6,2 s au pire, sur le fil de fond, machine partagée (à confirmer au calme).

Refaire ce relevé : `cargo run --release -p creature_mesh --example mesh_print -- <fichier> niveaux`. Le même exemple sans `niveaux` écrit l'empreinte au bit près de 47 peaux, à comparer avant et après tout changement du maillage, sur la même machine.

### Dans le jeu

Le moteur prend le dernier niveau dont `clé × échelle ÷ distance` reste sous le seuil en pixels de la vue ([`mesh_surface_get_lod`](https://github.com/godotengine/godot/blob/master/servers/rendering/renderer_rd/storage_rd/mesh_storage.h), lu sur la branche `master`, pas sur la 4.8) : la clé est donc un écart en mètres. `lod_bias = 3` divise ce seuil par trois : un demi-pixel pour 1,5 px, celui du profil « élevé » du banc de paysage (`landscape_proof.gd`), sous lequel les images ont été prises. Le monde ouvert ne règle pas ce seuil et garde celui du moteur, 1 px par défaut : il change de niveau plus loin, donc avec un écart plus petit et moins de triangles épargnés que dans le tableau.

- **Demande** : clé `levels` du motif donné à `CreatureBody.grow_skin`, posée par `open_herds.gd` seulement. Elle entre dans `SkinKey` : une peau avec niveaux et une peau sans niveau se gardent à part. L'éditeur et l'ébauche n'en demandent pas.
- **Pont** : `levelled_until(stop)` après `wear`, puis une clé `lods` dans `take_skin` (`reach` → index, retournés comme `indices`). Rien pour un corps ailé : `wing_bones` y change l'os de certains sommets après coup, l'écart mesuré ne vaudrait plus.
- **Godot** : `living_skin.gd` donne `lods` à `add_surface_from_arrays` et le met dans l'empreinte du maillage partagé ; `body_build.gd` donne aux muscles le même `lod_bias` que la peau.
- La peau attend ses niveaux : les ajouter après coup voudrait refaire et renvoyer le maillage sur le fil principal.

Limites :

- la carte pose toujours **tous** les sommets de chaque bête, quel que soit le niveau : seuls les triangles diminuent (couleur, profondeur, ombres) ;
- la distance se compte jusqu'à la boîte du nœud, et `custom_aabb` (la portée du corps dans toutes ses poses, voir [la peau](creatures-peau.md), « Boîtes de tri ») la raccourcit d'autant : le niveau choisi est plus fin que nécessaire, jamais plus grossier ;
- un corps ailé n'a pas de niveaux une fois branché ;
- pas prouvé : une foule de bêtes à l'écran, la nuit, et les corps extrêmes (38 sur 100 tirés au hasard n'ont aucun niveau et gardent leur peau entière) ;
- aucun gain en images par seconde n'a été mesuré.

Vu à l'écran (26/12/2026, 1080p, « élevé », espèces 9, 13 et 17 du monde 2312) : photos juste avant et juste après un passage, puis à 10, 30 et 80 m, et films d'approche à l'arrêt et au pas. L'écart entre peau entière et niveaux est du même ordre que l'écart entre deux prises identiques, et aucun saut ne se mesure aux passages filmés (11,9, 8,9 et 6,3 m). Planches : `out/essaim/dir-creatures/k4/images/planche-09.png`, `-13.png`, `-17.png`.

Deux amphibies (monde 977, espèces 17 et 20), dont la limite entre dos et ventre est franche alors que la clé des niveaux ne la mesure pas : photos seules, mêmes distances. La limite ne bouge pas à l'œil. L'écart dépasse un peu le bruit après le passage et à 10 m (99 pixels contre 61 et 97 contre 55 au-dessus de 16 sur 255, pour l'espèce 20), éparpillé sur le corps et jamais le long d'une ligne. Pas filmées en approche. Planches : `planche-977-17.png`, `planche-977-20.png`.

## Étapes de la peau réparties sur quatre fils (lot 4-C, 31/12/2026)

Avec `std::thread::scope` et `WORKERS = 4` (`field.rs`), comme le reste du maillage. Chaque sommet ne lit que des données figées ou la passe d'avant : le nombre de fils ne change pas un bit.

| Étape | Où | Découpage |
|---|---|---|
| Poids bruts, 24 passes de diffusion, choix des os gardés | `skin.rs` | une tranche de sommets par fil (`refine::by_slices`) |
| Limites d'arête de `subdivide` | `refine.rs` | une tranche par fil |
| Premiers avis des niveaux | `lod.rs`, `Cut::new` | une tranche par fil, avis rangés ensuite dans l'ordre des sommets |
| Relevé des écarts d'un niveau | `lod.rs`, `measure` | un sommet sur quatre par fil, puis le maximum |
| Lissages du dos, de l'épaisseur et du creux | `coat.rs` | un fil par lissage : trop courts pour être découpés (23 ms en tout par corps) |

Restent sur un seul fil : l'effacement des sommets (`down_to`, l'ordre compte), `weigh` et les six passes du bruit de départ du motif.

**Preuve** : `mesh_print` avant et après, 47 peaux (aperçu et cuites) et les niveaux de 17 corps : fichiers identiques. Tests `weights_`, `edge_limits_` et `levels_ignore_the_number_of_workers` : mêmes bits à 1, 2, 3, 4 et 7 fils.

**Durée** d'une peau cuite, motif entier, avant et après en alternance dans un même processus, médiane de six passages en `--release` :

| Corps de `families::all()` | Maillage (ms) | Robe (ms) | Niveaux (ms) | Total (ms) |
|---|---|---|---|---|
| 0 | 707 → 480 | 1 142 → 1 069 | 2 036 → 1 457 | 3 877 → 2 941 (−24 %) |
| 2 | 478 → 373 | 912 → 762 | 1 083 → 751 | 2 494 → 1 830 (−27 %) |

Le total baisse aux six passages sur six. Le gain sur la robe est dans le bruit. Machine partagée avec d'autres sessions : lire l'ordre de grandeur, pas le chiffre. Les corps 1 et 3 n'ont pas de relevé au calme. Machine chargée, le motif (`gray_scott`, attente active à chaque tour) passe d'une seconde à 17 s, 36 s au pire, avant ce lot déjà : c'est là qu'il reste le plus à gagner.

## Arrêter une peau que plus personne n'attend (lot K4, 26/12/2026)

`Stop` est un drapeau partagé entre celui qui attend et le fil qui calcule. `build_until`, `grow_until` et `Dressed::levelled_until` le lisent entre deux étapes (tranche de grille, passe d'affinage, tour du motif, niveau) et ne rendent alors **aucune** peau : rien ne peut entrer dans un cache. `build`, `grow` et `dress` donnent les mêmes octets qu'avant. Tous les fils du motif quittent au même tour (`Rendezvous`). Ne s'interrompent pas : la diffusion des poids (`skin.rs`), le choix de la grille, les lissages d'avant le motif et la pose du visage ; l'attente la plus longue d'un arrêt n'a pas été mesurée.

Dans le pont : un champ `stop` dans `CreatureBody`. `grow_skin` rappelé et `Drop` lèvent l'arrêt en cours, attendent le fil, puis repartent (ou s'en vont).
