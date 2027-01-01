# Images par seconde : référence, classement, cibles, file de mesure

Chantier de la décision 88 (Tom, 22/12/2026) : toutes les directions optimisent les images par seconde **sans jamais réduire la qualité**. Baisser une distance, une résolution, une densité ou couper un effet n'est pas une optimisation. `dir-technique` seule mesure ; les directions inscrivent leurs lots dans la file en bas de page.

> **En vigueur : une seule fenêtre de jeu à la fois sur toute la machine** (alerte du 26/12, `out/studio/UNE-FENETRE`). Toute fenêtre passe par `scripts/window-token.sh`, tout jeu sans affichage par `scripts/leger-token.sh`. `dir-technique` seule mesure ; les autres directions prouvent leurs lots et lui envoient un commit. La consigne du 23/12 (« le verrou est aboli », autant de fenêtres que nécessaire) ne vaut plus.

> **Décision 291 (Tom, 31/12/2026) : tout se mesure dans le monde ouvert.** La référence est la plaine, la prairie et la forêt en « ultra » (`scripts/perf-open.sh`, section « Monde ouvert » plus bas), plus le banc des troupeaux quand il sera réuni. Le banc de la rive (`perf-bench.sh` sans `PERF_SCENE`, `perf-ab.sh`) ne prouve plus rien : ses chiffres, ici, sont de l'histoire.

### Protocole du monde ouvert

- **Soleil : 14° de hauteur**, sauf mention contraire. Sous le pilote, la journée ne démarre pas. Tous les chiffres du 31/12 avant 19 h 55 sont pris ainsi, y compris les 22 ms d'ombre en forêt. `--ribbon-hour=0.5` tient midi (environ 28°) ; une mesure d'ombre se prend aux deux. Forêt à midi : image 67,4 ms au lieu de 80,6, passe d'ombre 11,9 ms au lieu de 22,2 (`midi-1off-1-foret`).
- **Voisins sans fenêtre** : un jeu sans affichage (`leger-token.sh`) ne touche pas la carte, mais fausse les temps de processeur. La ligne finale dit alors `CPU SHARED`. Trouvé par `dir-jeu` le 31/12 à 19 h 55 : presque tous les temps de processeur du jour sont dans ce cas, scripts compris ; **ils sont provisoires et seront refaits**. Les temps de carte tiennent.
- `bash scripts/perf-open.sh <nom> plaine,prairie,foret,plaine` : vrai jeu, 1080p, « ultra », graine 1, à l'arrêt, une fenêtre par lieu, environ une minute chacun. La plaine rejouée à la fin est le témoin.
- **« Plaine » (`24,23784`) est de la prairie à 100 %**, comme « prairie » (`41472,25500`). Jusqu'au 31/12 à 20 h 30 elle s'appelait à tort « toundra », puis « naissance » jusqu'à 21 h 10 : les fichiers `*toundra*` d'avant viennent de là, comme la « toundra » de la spec 029 et de `docs/optimisation/mesures.md`. La vraie toundra (95 %) est la naissance de la graine 1, `48408,27096`, **pas encore mesurée**.
- **Avant et après d'un lot** : le commit d'avant, celui d'après, puis celui d'avant, à la suite, aux mêmes lieux. Gain retenu s'il dépasse l'écart entre les deux témoins, et si le 99e centile et la pire image ne montent pas. Puis `<lieu>-course` : 330 m à 6,6 m/s, pour les images longues.
- Pour chercher un coût : `<lieu>-coupes` (une famille à la fois), `<lieu>-scripts` (temps par fonction).
- Une mesure vaut si la ligne finale dit `CLEAN` et si le processeur est resté au repos ; sinon elle se rejoue.
- **Arrêts nets, cause inconnue** : trois jeux sur 196 journaux du monde ouvert depuis le 28/12 se sont fermés sans un mot, tous le 31/12 au soir (20 h 01 `midi-4both`, 20 h 28 `tdra-3off`, 22 h 11 dans l'arbre du tri de l'herbe), pendant le chargement ou l'arrivée. Le troisième a rendu le code 139, erreur de segmentation, **sans le lot « ombre du feuillage »** : le jeu de base est suspect. Le silence venait de Git Bash, qui coupe les rapports de Windows pour tout ce qu'il lance ; `scripts/lance-rapport.py` les rétablit et `python scripts/lit-rapport.py` dit le module et l'adresse. Rejouer le passage.
- L'arbre mesuré est `out/perf/tree`, préparé par `PERF_PREPARE=1 bash scripts/perf-ab.sh prep <commit> <commit>`. Il prend la DLL du jeu : un lot qui touche au Rust demande la sienne.

## Première bête et bois couchés, 01/01/2027, 13 h 51 à 14 h 36

**`perf/chauffe`** (`be823093` contre `eb76cd09`, même DLL `cac3fb292e58`, monde ouvert, « élevé », 1080p, toundra et forêt, en course sur 110 m, deux séries témoin, neuf, témoin, neuf) :

| | Sans | Avec |
|---|---|---|
| Pose de la première bête (8 prises) | 38 à 66 ms | 3,4 à 5,3 ms |
| Image longue entre 2,2 et 2,7 s après l'ouverture (4 prises) | 66 à 83 ms, à chaque fois | aucune |
| Une ou deux premières images après l'ouverture | 55 à 109 ms | 58 à 85 ms : pas l'affaire des bêtes |
| Lancement du jeu jusqu'au monde ouvert | 22 à 27 s | 23 à 29 s |

Le chargement s'allonge de 0 à 2 s, sans plus de précision : une suite Rust tournait pendant la seconde série. Pas mesurés : la réouverture par « Continuer », le cache de shaders vide.

**048, les bêtes contournent les troncs** (`4482f3c8` contre `7cd40882`, avant ses deux dernières corrections et son allègement) : preuve `--time` de `dir-monde`, 24 bêtes en bois serré, sans affichage, machine calme. Image entière : de +0,67 à +0,97 ms sur les passages 2 et 3, 0,79 en moyenne, **pour 1 ms permise** ; passage 1, +0,83 à +1,47, un tour dérangé. Règle seule : 0,65 à 0,69 ms au milieu, 1,0 à 95 %, 2,1 au pire. En fenêtre, forêt, « élevé » : 29,3 ms avec, 29,6 et 32,6 sans, à l'arrêt ; 28,6 et 28,7 contre 28,5 et 28,9 en course ; la carte graphique y limite l'image, et les bêtes éveillées n'ont pas été comptées.

**048, version finale** (`c0d44881`, corrigée, allégée, rebasée), 16 h 59 à 17 h 02, rien d'autre ne tournait : image entière **+0,99 ms au milieu de douze blocs** (de +0,78 à +1,38), pour 1 ms permise au milieu : dans la limite, sans marge, l'écart entre deux tours identiques va de 0,03 à 0,32 ms. Règle seule : 0,71 à 0,79 ms au milieu, 1,1 à 1,2 à 95 %, **2,35 au pire**. Elle ne coûte pas moins que la version de 14 h (0,65 à 0,69) : les deux corrections ont repris ce que l'allègement a rendu, ou davantage. Les pointes de 18 à 165 ms vues à 15 h 52 venaient d'un `cargo` voisin : aucune au calme.

## Corps neufs des bêtes, 01/01/2027, 7 h 50 (`a2884538`)

Forêt en marche, « ultra », machine seule, trois passages CLEAN.

| | Moyenne | Images lentes (p99) |
|---|---|---|
| Témoin `56c3551e` (48,9 le même matin) | 48,97 ms | 64,0 ms |
| Corps, robes et têtes neufs | 46,87 et 47,20 ms | 61,0 et 61,6 ms |

- **Pas de régression.** L'écart de 2 ms en moins n'est pas un gain prouvé : les espèces tirées ne sont plus les mêmes.
- La première bête posée prend encore 116 ms (153 au témoin) : c'est l'affaire de `perf/chauffe`.
- Espèce tachetée 37 présente : aucune image plus longue que 64 ms. Le temps d'attente de sa peau n'est pas mesuré.
- Reste pour l'après-midi : 24 bêtes éveillées, « élevé » et « ultra » ; prairie de l'espèce 36.

## Protocole de la rive (historique depuis la décision 291)

- Machine de référence : RTX 3060 Ti, 1920×1080, synchronisation verticale coupée. **Aucune autre fenêtre Godot** (ni jeu, ni banc, ni éditeur) : une seule fenêtre ouverte ailleurs double les temps. La carte doit être sous 12 % d'occupation avant le départ.
- **Banc de la rive** (paysage seul, trajet fixe de 10 s à la troisième personne, 3 s de chauffe) :
  `godot --path godot res://scenes/landscape_proof.tscn -- --bench=1,2` (1 = « moyen », 2 = « élevé »). Une ligne `BENCH` par profil (moyenne, médiane, 99e centile, carte graphique, triangles, appels de dessin, mémoire vidéo) et une ligne `BENCH …+` (processeur du rendu, scripts, physique, objets dessinés, image la plus longue, images au-dessus de 33,3 ms).
- **Attribution des coûts** : même commande avec `--cuts`. Après les profils, le banc rejoue le trajet en « élevé » en retirant une famille à la fois (sol, herbe, sous-bois, reliefs et restes, rivière, créature, ombres du soleil, SDFGI, SSAO, SSIL, brume volumétrique, lueur, ciel, profondeur de champ) : une ligne `CUT` par famille, à comparer à `CUT reference`. Outil de mesure seulement : aucune coupure n'est un réglage du jeu.
- **Banc des troupeaux** (monde ouvert, `godot/world/herds_bench.gd`) : 24 bêtes éveillées de 8 espèces, le plus que la règle permette, sur un carré plat et sec près de la naissance ; le joueur en fait le tour sur un cercle fixe, 3 s de chauffe puis 10 s mesurées, mêmes graines, même heure et mêmes places à chaque passage.
  `PERF_SCENE=res://world/herds_bench.tscn bash scripts/perf-bench.sh <nom> --bench=1,2` (3 = « ultra »).
  - Mêmes lignes `BENCH` que la rive, plus `BENCH herds profile N` : bêtes dessinées, pas de la règle (`spent` moyen, `worst`), taille de la fenêtre. `process` se lit avec prudence : il dépasse la moyenne d'image, car le moteur rend la plus longue image de la seconde, pas une moyenne. Un dernier passage, `pose`, chronomètre le calcul de chaque corps (µs par corps, joueur compris, et par étape) : le chronomètre coûte, ses temps d'image ne se comparent pas aux autres.
  - `--cuts` : le même trajet sans les bêtes, puis avec les bêtes figées (dessinées, ni règle ni pose ; leur compte « drawn » reste celui de l'instant où on les fige), à comparer à `CUT reference`. `--no-herds` : un monde sans faune. `--seed=`, `--site=` : un autre lieu.
  - Les bêtes n'obéissent pas à la règle, qui tourne pourtant en entier : un tiers broute, un tiers marche, un tiers trotte. Sinon elles fuiraient et deux passages ne se vaudraient pas. Le banc ne dit donc rien d'une fuite ou d'une attaque.
  - L'attente des peaux avant la mesure n'est pas comptée. `BENCH herds: FAIL` : les 24 bêtes ne sont pas venues, ou la machine ne peut pas dessiner ; le passage est à jeter, même si le script finit par `PERF: CLEAN`.
  - `--small` : petite fenêtre, pour vérifier que le banc tourne ; ses temps ne valent rien.
- **Sonde du vrai jeu** (`godot/tools/perf_probe.gd`, chargée au démarrage, inactive sans argument) : `bash scripts/tour.sh <dossier> --perf=<fichier absolu>` écrit un tableau par étape du jeu (menu, cellule, Trame, rive…) et la liste des images de plus de 33,3 ms avec leur heure, leur étape, la part des scripts et celle de la carte. Le parcours plafonne à 60 images/s : ses moyennes ne valent que comme plancher, ses pics valent mesure.
- Outil : `bash scripts/perf-ab.sh <nom> <commit avant> <commit après> [arguments]` mesure les deux commits dans un arbre à part (`out/perf/tree`), A, B, A, B, sans toucher l'arbre de travail ; avec `PERF_GAME=1` et `--start=creature --seconds=140`, c'est le vrai jeu sur la rive avec la sonde. Bruit constaté entre deux passages identiques du banc : ± 0,1 ms sur la médiane en « élevé ».
- Avant/après d'un lot : deux passages du banc sur le commit d'avant et deux sur le commit du lot, à la suite, mêmes conditions ; on garde la médiane la plus basse de chaque paire. Gain retenu seulement s'il dépasse le bruit entre deux passages identiques (noté à chaque vague) et si le 99e centile et l'image la plus longue ne montent pas. Une capture avant/après au même point de vue accompagne chaque lot : toute perte visible annule le gain.
- Plancher : 33,3 ms (30 images/s, décision 85). But : 16,7 ms (60 images/s) en « élevé ».

## Référence d'avant la passe (22/12/2026, 20 h 26, au calme)

Banc de la rive, arbre de travail au commit `9147162` (contient déjà le lot « sol » `1b18ef6` de `dir-monde`), DLL de `d81e817`. Passage `ref-a`, verrou posé, aucune autre fenêtre pendant la mesure.

| Profil | Moyenne | Médiane | 99e centile | Image la plus longue | Au-dessus de 33,3 ms | Carte graphique | Processeur du rendu | Physique | Triangles | Appels | Objets | Mémoire vidéo |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| moyen | 15,00 ms (67 images/s) | 14,63 | 26,15 | 27,6 ms | 0 | 14,62 ms | 1,29 ms | 0,09 ms | 5,39 M | 963 | 1 725 | 845 Mo |
| élevé | 19,97 ms (50 images/s) | 19,65 | 23,03 | 23,9 ms | 0 | 19,60 ms | 1,41 ms | 0,07 ms | 9,57 M | 1 378 | 2 635 | 1 257 Mo |

- **Confirmé : la carte graphique prend presque tout** (19,6 ms sur 20,0 en « élevé », 14,6 sur 15,0 en « moyen »). Sur ce banc le processeur ne limite rien : 1,4 ms de préparation du rendu, physique négligeable. Le processeur ne compte que pour les pics et les chargements (et pour le vrai jeu avec sa faune : voir la sonde).
- Pour tenir 60 images/s en « élevé » il faut rendre 3,3 ms à la carte (19,97 → 16,7 ms) ; « moyen » les tient déjà en moyenne, mais son 99e centile (26 ms) a des images longues à nommer.
- Deux passages pris avec une fenêtre d'une autre direction ouverte donnaient 31 ms en « moyen » et 46 à 48 ms en « élevé » : faux du simple au double. D'où le verrou.

## Après la passe de nuit (23/12/2026, 6 h 29 à 6 h 47, au calme)

Banc de la rive, paysage seul, 1080p, A-B-A-B dans `out/perf/tree`, DLL de `2811b3a` pour les deux états. Tous les passages « PERF: CLEAN », sans ligne d'erreur. Chaque case donne la moyenne des passages (2 par état ; 4 pour `2811b3a` en « moyen » et « élevé »).

| Profil | État | Moyenne | Médiane | 99e centile | Triangles | Appels | Mémoire vidéo |
|---|---|---|---|---|---|---|---|
| moyen | avant, `9147162` | 15,05 ms (66 images/s) | 14,57 | 27,6 | 5,39 M | 962 | 845 Mo |
| moyen | **après, `2811b3a`** | **11,13 ms (90 images/s)** | 10,78 | 15,5 | 3,93 M | 1 494 | 952 Mo |
| élevé | avant | 19,52 ms (51 images/s) | 19,26 | 22,2 | 9,57 M | 1 378 | 1 257 Mo |
| élevé | **après** | **15,10 ms (66 images/s)** | 14,60 | 18,2 | 6,39 M | 2 239 | 1 393 Mo |
| ultra (réglage de Tom) | avant | 29,57 ms (34 images/s) | 29,34 | 32,9 | 24,8 M | 1 871 | 1 429 Mo |
| ultra (réglage de Tom) | **après** | **22,17 ms (45 images/s)** | 21,52 | 33,9 | 14,9 M | 3 322 | 1 596 Mo |

- Gain : **26 % en « moyen », 23 % en « élevé », 25 % en « ultra »**. Le but de 16,7 ms en « élevé » est tenu sur ce banc.
- « moyen » et « élevé » : aucune image au-dessus de 33,3 ms. **« ultra » : 5 images sur 453 dépassent 33,3 ms** (la plus longue : 35,6 ms) et le 99e centile monte de 1 ms : la moyenne gagne, les images les plus lourdes non.
- Prix payé : 55 à 80 % d'appels de dessin en plus (herbe coupée en quarts) et 110 à 170 Mo de mémoire vidéo.
- Effets d'objectif (`42718e6` contre `2811b3a`) : « élevé » 14,82 → 15,10 ms, soit ≈ 0,3 ms ; « moyen », rien de visible. `dir-monde` avait compté 1,07 à 1,39 ms carte occupée. Pas vérifié que tous les effets tournent dans ce banc : c'est un plancher.
- Ce banc ne juge pas l'image : aucune paire avant/après n'a été regardée pour cette mesure.

**Passes du moteur, « élevé »** (`calme6h-passes`) : prépasse de profondeur et SDFGI 3,72 ms ; opaque 3,47 ; passe de mouvement 3,10 (5,2 à 0 h 15) ; FSR 2 1,09 ; ombres 0,77 ; profondeur de champ 0,41 ; interface 0,29 ; ombres de contact 0,23 ; étalonnage 0,21 ; transparents 0,19 ; lueur 0,18.

**Une famille retirée, « élevé »** (`calme6h-coupes`, un seul passage, référence 15,71 ms) : herbe −3,6 ms ; sol −2,9 ; ombres du soleil −2,2 ; SDFGI −0,4 ; reliefs −0,4 ; le reste dans le bruit. L'herbe reste le premier poste.

**Vrai jeu, « élevé », parcours automatique sur la rive** (`calme6h-jeu`, un seul passage, plafond 60 images/s, caches vides) : ≈ 18 ms de jour (55 images/s), 20 à 22,7 ms au crépuscule et la nuit (44 à 50 images/s). Le jeu avec sa faune n'est donc **pas** à 60. À-coups vus par le joueur, chargement exclu :

| Quand | Durée | Ce qu'on sait | À qui |
|---|---|---|---|
| Petits préparés la nuit | 3 × 240 ms, presque tout en scripts | 52 nœuds nés d'un coup par petit (« young N readied at night ») | `dir-jeu` |
| Premier plouf | 343 ms | 10 shaders compilés, `splash.gd` ; `warm_splash` existe, pas encore appelé | `dir-jeu` |
| Trente premières secondes, en creusant et en mangeant | 5 images de 104 à 212 ms, scripts | cause inconnue ; aucun nœud né, aucun shader compilé | `dir-jeu`, avec la sonde |

Pas mesurés seuls : GI en demi-résolution, animation selon la distance, niveaux de l'interface, cellule, globe.

## Campagne « ultra », ouverte le 28/12/2026

### Rive, références du 28/12 (historique depuis la décision 291)

But de la campagne (décision 287) : « ultra » à 60 images/s, soit 16,7 ms, sans rien perdre à l'image. Banc de la rive, `low_streets`, 1080p, `--passes`, RTX 3060 Ti. « moyen » et « élevé » à 19 h 07 sur `927dc70`, « ultra » à 19 h 13 sur `804323a` (entre les deux, des documents seulement), aucune autre fenêtre. Journaux : `out/studio/bench/ref-2812.log`, `ref-ultra-2812.log`.

| Profil | Moyenne | Médiane | 99e centile | Image la plus longue | Au-dessus de 33,3 ms | Carte | Processeur du rendu | Triangles | Appels | Objets | Mémoire vidéo |
|---|---|---|---|---|---|---|---|---|---|---|---|
| moyen | 12,00 ms (83 images/s) | 11,84 | 13,91 | 21,8 ms | 0 | 11,58 ms | 3,10 ms | 4,91 M | 1 947 | 3 019 | 967 Mo |
| élevé | 15,70 ms (64 images/s) | 15,34 | 19,06 | 19,9 ms | 0 | 15,31 ms | 3,61 ms | 6,53 M | 2 328 | 3 627 | 1 400 Mo |
| **ultra** | **20,50 ms (49 images/s)** | 20,13 | 24,32 | 39,7 ms | 2 | 19,99 ms | 6,13 ms | 12,41 M | 2 728 | 4 099 | 1 574 Mo |

**La carte graphique fixe le temps d'image dans les trois profils.** Il manque 3,8 ms de moyenne en « ultra ».

| Passe (ms de carte) | moyen | élevé | ultra |
|---|---|---|---|
| Prépasse de profondeur | 2,86 | 3,76 | 4,60 |
| Mouvement | 2,34 | 2,98 | 4,41 |
| Opaque | 3,25 | 3,88 | 4,08 |
| Ombres du soleil, et lumière rebondie dès « élevé » | 0,29 | 0,81 | 2,35 |
| FSR 2 | 1,08 | 1,08 | 1,08 |
| Interface | 0,09 | 0,29 | 0,42 |
| Profondeur de champ | sous 0,02 | 0,41 | 0,41 |
| SSIL | sous 0,02 | sous 0,02 | 0,35 |

Ne se comparent pas aux relevés du 23/12 plus haut : le jeu a changé entre-temps. Ce banc n'a qu'une créature, un lieu et le jour ; le monde ouvert, où Tom joue, coûtait 34,3 ms en toundra, en « élevé », le 26/12.

### File de la campagne

Une mesure à la fois, au calme, par `dir-technique`. Un lot se mesure contre son parent, dans le monde ouvert (`scripts/perf-open.sh`).

| Demande | De | Quand | État |
|---|---|---|---|
| Point de départ du monde ouvert, « ultra » : plaine, prairie, forêt (moyenne, 99e centile, pire image, avec témoin) | producteur, `dir-monde` | avant le premier lot d'herbe | **fait**, ci-dessous |
| Place du parent de l'herbe réécrite chaque image (`8d2ac3f`) | `dir-jeu` (trouvé), `dir-monde` (corrigé) | plaine, « ultra » et « élevé » | **mesuré, 19 h 39 à 19 h 50 : gardé**, voir « Lots mesurés » |
| Tri de l'herbe (spec 029) | `dir-monde` | plaine, forêt, toundra, « ultra » | à l'arrêt **fait** : −5,7, −24,0 et −12,0 ms ; en marche, forêt **fait** : −22,3 ms, 99e centile −16,8 ; cumul avec l'ombre, trois lieux, deux réglages **fait** ; reste l'arrêt |
| Ombre du feuillage | `dir-monde` | forêt à midi et à 14° | **livrée** (`ccbae507`) et mesurée : −10,5 ms à 14°, −4,2 ms à midi |
| Temps de processeur sans voisin : `8d2ac3f`, scripts des trois lieux ; plaine et prairie à midi | `dir-technique` | après les images de `dir-creatures` | rangé (décision 314), voir le tableau de `dir-technique` |
| Paquet 1 : ronde, toundra, plaine, forêt et banc des troupeaux | producteur | après « paquet 1 réuni » | **fait** : ronde PASS, pose −1,3 ms, image inchangée ; première ailée +60 ms, corrigée par `4439211` et mesurée |
| Lot « robe » : shaders de peau, de duvet et d'œil | `dir-creatures` | banc des troupeaux et forêt, avant la fusion | attendu |
| Banc des troupeaux, `--cuts`, « élevé » et « ultra » : bêtes éveillées, figées, absentes ; toutes les lignes `BENCH herds pose` ; première ailée de chaque espèce (`HERDS: beast … placed`) ; délai jusqu'à la huitième espèce prête | `dir-creatures` | dans le même passage que le paquet 1 | attendu |

### Monde ouvert, « ultra » : le point de départ (31/12/2026, 18 h 50, commit `66765c0`)

**En « ultra », là où Tom joue, le jeu tourne entre 12 et 19 images/s.** Le vrai jeu, à l'arrêt, de jour, graine 1, 1080p, faune et bois présents, 15 s d'installation puis mesure ; processeur sous 10 %, aucune autre fenêtre. Le jeu est le même que la version jouable `bd62b4e`. Commande : `bash scripts/perf-open.sh depart toundra,prairie,foret,toundra`. Relevés : `out/perf/open/depart-*`.

| Lieu | Moyenne | 99e centile | Pire image | Mouvement | Prépasse | Ombres + lumière rebondie | Opaque | Scripts |
|---|---|---|---|---|---|---|---|---|
| Plaine `24,23784` | **61,2 ms** (16 images/s) | 63,1 | 67,7 | 37,6 | 12,9 | 4,4 | 2,0 | 13,2 |
| Prairie `41472,25500` | **53,3 ms** (19 images/s) | 55,9 | 56,0 | 32,2 | 11,5 | 3,6 | 1,7 | 13,3 |
| Forêt `44544,21000` | **80,6 ms** (12 images/s) | 82,2 | 86,6 | 32,3 | 16,1 | 22,2 | 5,5 | 11,5 |
| Plaine, témoin | 61,4 ms | 63,6 | 65,4 | 37,7 | 12,9 | 4,4 | 2,0 | 11,9 |
| Plaine, « élevé » | 33,6 ms (30 images/s) | 35,1 | 41,0 | 18,5 | 7,4 | 1,4 | 2,5 | 11,8 |

- La carte graphique limite partout. Les deux passages dans la plaine diffèrent de 0,25 ms : c'est le bruit à retenir ici.
- « Élevé » retrouve la mesure du 26/12 au même endroit (34,3 ms).
- Pas couvert : la course, la nuit, la pluie, un lac dans la vue.

#### Lots mesurés dans le monde ouvert

**`8d2ac3f`, l'herbe n'est déplacée que si sa place change** (plaine, à l'arrêt ; seul `open_cover.gd` diffère ; `place-q3-*`, `place-q2-*`). Temps du fil principal entre le début de l'image et le rendu (`cpu.scripts`) :

| | Avant | Après | Avant, rejoué | Gain |
|---|---|---|---|---|
| « Élevé » (voisin sans fenêtre pendant les deux premiers passages) | 8,55 ms | **6,42** | 8,48 | **2,1 ms**, à refaire au calme |
| « Ultra » | 10,97 | **6,86** | 8,38 | 1,5 à 4,1 ; le premier témoin avait un voisin sans fenêtre. Parties au calme seulement : 8,2 → 5,6 |

- Dont 0,9 ms dans le script (`landscape_stage` `_process` : 1,22 → 0,30) ; le reste est la mise à jour des nœuds par le moteur.
- **L'image ne va pas plus vite** : 33,7 → 33,6 ms en « élevé », 61,1 → 61,1 en « ultra ». La carte limite. Le gain se verra quand elle ira plus vite.
- Course de 330 m après le lot : 61,6 ms, 99e centile 66,5, pire 67,0, aucun trou. Elle n'a pas passé de recentrage : ce cas reste à voir à la ronde (étape `16-recentrage`).

**Ombre du feuillage, variantes `--leaf-shade=` de `dir-monde`** (forêt, « ultra », changements du 31/12 à 19 h 52 posés sur `8d2ac3f` ; `midi-*`, `midi2-*`, `bas-*`). Témoins : moyenne de deux passages.

| Variante | Midi (28°) : ombre | Midi : image | 14° : ombre | 14° : image |
|---|---|---|---|---|
| `off`, témoin | 11,9 ms | 67,8 | 22,1 | 80,2 |
| `sort`, cartes du haut vers le bas | 11,2 | 67,6 | pas mesuré | pas mesuré |
| `lean`, matière réduite à la découpe | 10,1 | 65,7 | 18,7 | 75,6 |
| `both` | 9,6 | 65,5 | 18,8 | 76,4 |
| **`tight`**, en plus des cartes coupées au contour | **8,6** | **64,1** | **15,7** | **72,2** |
| **Gain de `tight`** | **−3,3** | **−3,8** | **−6,4** | **−8,0** |

- 99e centile : 69,1 → 65,6 à midi, 83,5 → 74,3 à 14°. Pires images : 68,9 et 71,5 → 74,0 à midi ; 82,1 et 139,4 → 78,3 à 14°. Trop dispersées pour conclure.
- Plaine, 14° : ombre 4,4 → 4,0 ms, image 61,4 → 61,1 : dans le bruit, presque pas d'arbres (`tdra-*`).
- Trier les cartes ne sert qu'à midi. Il reste 5,4 ms de feuillage à midi et environ 11 à 14°, d'après la passe sans feuilles (3,2 ms relevés par `dir-monde`, 4,4 par moi).
- **Ces chiffres sont ceux d'une version écartée** : sous le vent, son ombre s'écartait de la feuille (`dir-monde`, 31/12 à 21 h). La version corrigée porte 8 triangles par carte au lieu de 6, sans l'image d'opacité à part : tout est à remesurer.

**Herbe triée par la carte graphique** (`dir-monde`, spec 029, `ultra/029/tree`, « ultra », soleil à 14°, **à l'arrêt**, 31/12 de 22 h 44 à 23 h 26 ; `h29-*`). Un passage par variante, témoin au début et à la fin.

| ms par image (99e centile) | Plaine | Forêt | Toundra |
|---|---|---|---|
| `off`, témoins | 62,9 et 63,1 (65,7 ; 65,4) | 82,0 et 81,9 (84,1 ; 83,9) | 58,3 et 58,4 (60,6 ; 59,1) |
| **`on`, le tri** | **57,3** (58,2), −5,7 | **57,9** (59,8), −24,0 | **46,4** (48,3), −12,0 |
| `floor-maps` | 51,3 | 55,6 | 43,2 |
| `floor` | 42,0 | 50,7 | 35,1 |

- **Le plus gros gain de la campagne** : la forêt passe de 12 à 17 images/s. Il vient de la passe de mouvement (33,3 → 16,1 ms en forêt) et de la prépasse (16,2 → 10,3).
- `floor-maps` et `floor` ont une image fausse : ils disent ce que l'étape suivante peut rendre **au mieux** en calculant une fois les valeurs de chaque touffe : 15,4 ms de plus en plaine, 11,3 en toundra, 7,1 en forêt. L'essentiel vient des cartes du sol lues au sommet (9,3, 8,1 et 4,8 ms), le reste des bruits.
- Même à ce plafond, « ultra » reste loin des 16,7 ms : il faudra d'autres postes, dont l'ombre des bois (21 ms en forêt) et la prépasse.
- Pas mesuré en marche : des à-coups à la pose sont en correction. Aucune erreur, aucun arrêt net.

**Images longues du monde ouvert : deux causes trouvées, une reste** (`56c3551e`, « élevé », 110 m en marche, 01/01 de 6 h 08 à 6 h 21, six passages instrumentés dans `out/perf/tree`, machine non réservée : les noms sont sûrs, les durées à 20 % près). Sonde : `out/essaim/dir-technique/herbe-0101/sonde.{sh,patch}`.

| Quand | Ce qui tient l'image | Durée | Suite |
|---|---|---|---|
| Première bête posée (dans les 30 passages de la nuit) | `OpenHerds._settle`, la toute première fois | 126 à 186 ms par image, machine seule | **entré** le 01/01 : 3,4 à 5,3 ms |
| Une bête apparaît en train de brouter | `Creature.feed_spot` cherche avant que le pont ne soit branché sur le corps (`Rig._hire`, au premier `advance`) : calcul GDScript, des dizaines de fois plus lent | le plus souvent 1 à 14 ms ; pires **44 ms (67 essais, toundra)** et **67 ms (55 essais, plaine)** | **corrigé**, spec 051 : une image d'attente ; pire 43 → 3,0 ms (toundra) et 57 → 0,6 ms (plaine) |
| Première bête de chaque espèce suivante | `_settle` | 10 à 50 ms, les ailées le plus | `perf/chauffe` n'en couvre que la toute première |
| Isolées, une fois sur plusieurs passages : 157 ms à 100 m, 180 ms à 172 m (forêt), 328 ms à 26 m (plaine) | **inconnu** : pas revues sous la sonde | | à reprendre |

- Ce n'est ni l'herbe ni la pose du sol (2 ms au plus en marche). Aucun shader ne se prépare pendant les images de brouterie.
- La toundra a une image de 55 à 70 ms à 111 m dans ses quatre passages « élevé », avec ou sans tri. Cause pas établie : le trajet de la sonde s'arrêtait là.

**Herbe triée et ombre du feuillage, cumul en marche** (`56c3551e`, version jouable, 330 m, soleil à 14°, 01/01 de 5 h 27 à 6 h 05 ; `h-*-course-*`, 24 passages, machine seule, tous propres). Moyenne et 99e centile, en ms par image.

| Lieu | Réglage | Ni l'une ni l'autre | Ombre seule | **Les deux (le jeu)** | Cumul | Images/s |
|---|---|---|---|---|---|---|
| Forêt | « ultra » | 79,5 (90,6) | 70,8 (79,4) | **48,9 (63,5)** | **−30,6** | 12,6 → 20,4 |
| Plaine | « ultra » | 63,2 (68,0) | 63,1 (67,8) | **55,3 (60,4)** | **−7,9** | 15,8 → 18,1 |
| Toundra | « ultra » | 60,9 (65,1) | 61,0 (64,9) | **49,5 (53,4)** | **−11,4** | 16,4 → 20,2 |
| Forêt | « élevé » | 42,5 (49,0) | 41,2 (47,0) | **30,5 (39,8)** | **−12,0** | 23,5 → 32,8 |
| Plaine | « élevé » | 35,4 (40,0) | 35,2 (40,1) | **32,0 (36,5)** | **−3,4** | 28,2 → 31,3 |
| Toundra | « élevé » | 38,4 (42,2) | 38,7 (42,4) | **33,0 (36,7)** | **−5,4** | 26,0 → 30,3 |

- « Ni l'une ni l'autre » en « élevé », et « les deux » partout : un seul passage. Les témoins doublés s'accordent à 0,8 ms près.
- L'ombre du feuillage ne gagne rien sans arbres, comme attendu.
- « Élevé » passe le plancher de 30 images/s en moyenne, pas encore au 99e centile ; « ultra » reste dessous.
- Le 99e centile en plaine et en toundra baisse avec le tri : les hausses relevées par `dir-monde` venaient des voisins.
- À l'arrêt : reporté (ordre du producteur, l'entrée des bêtes d'abord).

**Tri de l'herbe en marche** (spec 029, `6a793cbf`, forêt `44544,21000`, 330 m, « ultra », soleil à 14°, ombre du feuillage présente des deux côtés, 01/01 de 3 h 56 à 4 h 06 ; `tri-*`). Trois passages chacun, en alternance, machine seule, tous propres.

| ms par image | Sans tri | **Avec tri** | Écart |
|---|---|---|---|
| Moyenne | 71,0 ; 71,6 ; 71,4 | **49,1 ; 48,8 ; 49,2** | **−22,3** |
| 99e centile | 80,6 ; 80,5 ; 80,3 | **64,0 ; 63,1 ; 63,7** | **−16,8** |
| Pire image | 156,8 ; 82,5 ; 82,2 | 65,8 ; 65,4 ; 180,4 | une image isolée de chaque côté |

- Le gain tient sur tout le trajet, par tranche de 30 m : de 17 à 25 ms. Le palier vu par `dir-monde` (46 puis 70 ms) ne revient pas : c'étaient les voisins.
- Les deux images isolées (156,8 ms sans tri à 100 m, 180,4 ms avec tri à 172 m) n'arrivent qu'une fois sur trois, à des endroits différents. Cause inconnue.
- Aucun trou dans le sol, aucune tuile en retard. **Sous 25 images/s, le monde ouvert tourne au ralenti** : `open_world.gd` borne chaque pas à 1/25 s, pour la stabilité. Dans cette forêt, le corps avance à 3,7 m/s au lieu de 6,6 sans le tri, à 5,4 avec. Les deux jeux font donc le même chemin en autant d'images, pas dans le même temps ; le ralenti disparaît sous 40 ms par image.
- **Pas couvert ici** : plaine et toundra en marche, « élevé ». L'image du tri s'écarte encore du témoin en plaine (`dir-monde`, en recherche) ; si la correction change le coût, à remesurer.

**Ombre du feuillage, livrée** (`ccbae507`, forêt, « ultra », 01/01 de 00 h 50 à 01 h 06 ; `liv-*`). Un témoin `--leaf-shade=off` avant et après, tous les passages propres.

| ms par image (99e centile) | Témoins | **Avec** | Gain | Passe des ombres |
|---|---|---|---|---|
| Soleil à 14° | 79,8 et 80,4 (81,4 ; 81,7) | **69,5** (71,0) | **10,5** | 22,1 → 13,4 |
| Midi du jeu (`--ribbon-hour=0.5`, environ 28°) | 68,1 et 68,0 (69,2 ; 69,2) | **63,8** (65,2) | **4,2** | 11,9 → 7,7 |

**Ombre du feuillage, version à livrer** (`dir-monde`, `ultra/ombre-v3/tree`, forêt, « ultra », soleil à 14°, 31/12 de 22 h 20 à 22 h 43 ; `o3-*`). Témoins et `tight` : quatre passages ; `edge` et `full` : deux.

| `--leaf-shade=` | Ombre | Image | 99e centile |
|---|---|---|---|
| `off`, témoin | 22,1 ms | 80,2 | 81,4 à 82,4 |
| `tight` | 16,8 | 74,3 (−5,9) | 75,5 à 80,6 |
| `edge` | 14,9 | 72,3 (−7,9) | 73,3 et 74,5 |
| **`full`** | **13,4** | **70,1 (−10,1)** | 71,5 et 71,9 |

- Les fichiers `o3-28-*` sont **aussi à 14°** : le pilote de cet arbre, d'avant 20 h, ignorait `--ribbon-hour` sans le dire. Midi reste à mesurer sur cette version.
- Aucune erreur de shader, aucun arrêt net. Le premier témoin n'a pas de journal (défaut du lanceur, corrigé par `9f33679`).

**Paquet 1, banc des troupeaux** (24 bêtes et le joueur, 1080p, 31/12 de 21 h 13 à 21 h 20 ; avant `c3aaa3e`, après `2a4b5f1` sans le lot de son `9f23655` ; `out/studio/bench/h1-*`). Aucune compilation pendant « après » ni « avant 2 ».

| ms par image, « ultra » | Avant 1 | Après | Avant 2 |
|---|---|---|---|
| **Pose, processeur** | 8,39 | **7,00** | 8,22 |
| Image, bêtes éveillées | 62,2 | 62,7 | 62,2 |
| Image, bêtes figées | 62,1 | 62,5 | 62,0 |
| Image, sans bêtes | 60,8 | 61,4 | 60,7 |
| « Élevé », bêtes éveillées | 39,9 | 40,2 | 39,9 |

- **Le paquet gagne 1,3 ms de processeur sur la pose, rien sur l'image**, que la carte graphique limite. La relecture attendait 1 à 2 ms et moins de 0,5 : confirmé.
- L'image « après » est 0,5 ms plus longue, mais elle l'est autant sans aucune bête : c'est l'écart d'un lancement à l'autre, pas les peaux.
- Par corps : 334 → 282 µs, dont `rig.rust` 124 → 92, `soft.follow` 34 → 11, `skin.live` 11 → 7. Restent en tête `rig.rust` 92, `veil.solve` 72, `motor` 35.
- 24 bêtes coûtent environ 1,3 ms à l'image en « ultra » (1,4 à 1,5 avant).

**Bêtes neuves, 24 éveillées, et prairie en course** (1080p, 01/01 de 11 h 56 à 12 h 10, machine seule ; avant `56c3551e`, après `fe82f8e2`, donc avec tout ce qui est entré entre les deux ; `out/studio/bench/betes-*`, `out/perf/open/betes-*`, script `out/essaim/dir-technique/betes-0101/mesure.sh`). Quatre passages, tous propres.

| ms par image (99e centile) | Avant 1 | Après 1 | Avant 2 | Après 2 |
|---|---|---|---|---|
| Troupeaux, « élevé » | 37,56 (40,9) | 36,94 (40,4) | 37,39 (41,8) | 37,20 (40,3) |
| Troupeaux, « ultra » | 46,24 (49,2) | 45,78 (48,9) | 46,22 (49,9) | 46,00 (49,4) |
| Prairie en course, « ultra » | 51,26 (55,6) | 51,33 (56,2) | 51,35 (55,9) | 51,24 (55,8) |
| Pose, processeur | 6,97 | 4,61 | 6,88 | 4,55 |

- **Les bêtes neuves ne coûtent rien de plus à l'image** : 0,2 à 0,5 ms de moins au banc, rien en prairie. La carte graphique limite toujours (45 ms sur 46). Écart entre deux passages identiques : 0,3 ms au plus.
- Triangles en « ultra » : 13,1 → 12,0 M. Pose par corps : 278 → 184 µs, dont 71 de `veil.solve`, qui n'apparaît plus. **Ce n'est pas un calcul plus rapide** : avant, une espèce ailée sur huit (n° 26, trois bêtes) ; après, aucune au banc. Ces voiles coûtaient 1,8 ms par image, soit environ 0,6 ms par bête ailée. Voulu : pas d'ailée au-dessus de 20 kg, donc aucune autour d'un joueur lourd (décision 315). Une part des triangles en moins vient aussi de là. Le lot des ailes se comparera aux colonnes « avant ». **Les huit espèces ne sont pas les mêmes avant et après** (la faune a été retirée au sort) : le banc compare deux faunes, pas un même corps.
- Ce banc ne mesure ni l'arrivée d'une bête neuve (`perf/chauffe`), ni la charge, ni des bêtes qui contournent des troncs (048).

**Paquet 1, monde ouvert** (même avant et même après, 31/12 de 21 h 20 à 21 h 44 ; `out/perf/open/p1-*`) : quinze passages propres, aucun arrêt net.

| ms par image (99e centile) | Avant 1 | Après | Avant 2 |
|---|---|---|---|
| **Toundra, « ultra »** (la vraie, première mesure) | 56,8 (59,2) | 56,9 (59,8) | 57,1 (59,2) |
| Plaine, « ultra » | 61,2 (63,5) | 61,1 (63,6) | 61,4 (63,9) |
| Forêt, « ultra » | 80,1 (82,6) | 80,2 (82,0) | 80,2 (82,0) |
| Toundra, « élevé » | 35,1 (37,1) | 35,0 (35,5) | 35,1 (38,0) |
| Forêt, « élevé » | 42,7 (44,3) | 42,3 (44,8) | 41,7 (42,9) |

- **Aucun effet sur les images par seconde.** Dans la vraie toundra aussi, l'herbe domine : 29,8 ms pour la passe de mouvement, 13,6 de prépasse, 3,2 d'ombres.
- **Une régression : la première bête ailée de chaque espèce se pose plus lentement**, en une seule image. Espèce 9 : 159, 159, 171, 139 ms avant, **219 et 236 après**. Espèce 31 : 45, 35, 46, 48 avant, **95 et 115 après**. Cause probable, lue et non chronométrée : `veil_sheet.gd`, `_room`, relit chaque sommet de l'aile en GDScript (`LivingSkin.held_by`) à la première pose. Les suivantes ne changent pas. À corriger par `dir-creatures`, avec son lot « l'aile prête avant la naissance ».
- **Corrigée** (`4439211`, `dir-creatures`), mesurée le 01/01 à 00 h 41 dans la même forêt, DLL de `a4dcb55`, deux passages, « ultra » : espèce 9, **172 et 167 ms** ; espèce 31, **49 et 53 ms**. C'est le niveau d'avant le paquet, dans le haut de ses valeurs. Les bêtes suivantes : 10 à 14 ms. Reste un à-coup de 124 à 172 ms à la toute première bête du monde, ailée ou non (toundra : 141 et 124) : une préparation unique, à faire au chargement.

#### En course, « ultra » (plaine, 330 m, 19 h 17)

61,5 ms en moyenne, 99e centile 66,2, pire image 67,1 : **aucune image longue en se déplaçant**, les tuiles se posent sans à-coup (`course-1-toundra-course`).

**Sous 25 images/s, le jeu passe au ralenti.** `open_world.gd` borne le pas d'une image à 1/25 s : à 61 ms, le temps du jeu avance à 65 %. La course demandée à 6,6 m/s en a fait 4,3 (330 m en 77 s). « Ultra » est sous ce seuil dans les trois lieux ; « élevé » en plaine (33,6 ms) est au-dessus. Une course avant et après un lot se compare donc à distance égale, pas à durée égale.

#### Temps de carte par famille, « ultra » (18 h 58 à 19 h 12)

Une chose cachée ou ramenée au réglage d'« élevé » à la fois, dans la même fenêtre (`<lieu>-coupes`, pilote `godot/world/ribbon_cuts.gd`). Aucune de ces coupes n'est un réglage proposé. Bruit entre références : ± 0,2 ms en plaine, ± 0,5 en forêt. Relevés : `out/perf/open/coupes-*`, `detail*`.

| Ce qu'on retire | Plaine (61,5 ms ; 23,7 M de triangles) | Forêt (80,0 ms ; 28,7 M) |
|---|---|---|
| **Toute l'herbe** | **−38,0** | **−40,1** |
| Lit `near` / `mid` / `far` / `sweep` | −3,2 / −12,3 / −11,4 / −8,7 | −8,5 / −9,2 / −9,4 / −8,1 |
| Lit `shade` (ombre de l'herbe) / roseaux | −2,3 / 0 | −1,9 / 0 |
| Portée × 1,0 au lieu de 1,25 | −14,5 | −12,0 |
| Densité 0,85 | −6,6 | −4,5 |
| Brins allégés | −10,8 | −8,2 |
| **Ombre des bois** | −1,0 | **−19,9** |
| Bois entiers | −1,5 | −19,5 |
| Sous-bois, ou son ombre | 0 | dans le bruit |
| Toutes les ombres du soleil | −5,3 | −25,3 |
| Carte d'ombre de 8192 à 4096 | −1,0 | **−14,7** |
| Sol | −3,6 | −8,4 |
| Lumière rebondie | −1,0 | dans le bruit |

**L'herbe coûte par ses sommets, pas par ses pixels.** Plaine, avec et sans herbe :

| Définition | Avec | Sans | Coût de l'herbe |
|---|---|---|---|
| 100 % | 61,1 ms | 23,5 | 37,6 |
| 50 % (quatre fois moins de pixels) | 54,6 ms | 11,1 | **43,5** |

Quatre fois moins de pixels ne la rend pas moins chère. Il faut envoyer moins de touffes ou de sommets (tri de la [spec 029](../specs/029-herbe-triee-et-cuite.md), touffes hors du champ), pas alléger la matière du brin.

**L'ombre des arbres coûte par les pixels, et par le feuillage seul** (forêt, passe d'ombre de 22,1 ms) :

| Coupe | Passe d'ombre | Carte, écart |
|---|---|---|
| Feuillage retiré des doubles d'ombre | 4,4 ms | −19,6 |
| Écorce retirée | 21,8 | dans le bruit |
| **Mêmes feuilles, pleines : ni découpe, ni texture, ni vent** | **7,2** | **−16,6** |
| Arbres au-delà de 60 m sans ombre | 14,6 | −8,5 |
| Arbres au-delà de 30 m sans ombre | 8,0 | −16,6 |
| Arbres au-delà de 15 m sans ombre | 5,5 | −19,5 |
| Deux cascades au lieu de quatre | 30,6 | +10,1 |
| Portée des ombres 190 m au lieu de 240 | 31,3 | +10,8 |

- Le feuillage coûte 17,8 ms avec sa découpe et 2,8 sans, à triangles égaux : **environ 15 ms viennent du programme de pixel des feuilles** (`foliage.gdshader`) et de ce que la découpe empêche la carte d'écarter d'avance. C'est un plafond de gain, pas une promesse : la découpe elle-même doit rester.
- Les trois quarts viennent d'arbres à plus de 30 m, dont un tiers du total au-delà de 60 m.
- 968 doubles d'ombre, 0,75 M de triangles une fois ; la coupe en retire 1,8 M, donc chaque arbre est redessiné dans **2,4 cascades en moyenne**.
- Resserrer la portée ou les cascades renchérit la passe : les mêmes feuilles y couvrent plus de points de la carte.

#### Temps des scripts (plaine, 19 h 07)

Profileur du moteur pendant 164 images, 12 bêtes et le joueur (`toundra-scripts`). Il ralentit un peu ce qu'il mesure. **6,2 ms de GDScript par image sur le fil principal**, appels à Rust compris ; la sonde en compte 12 à 13 entre le début de l'image et le rendu, donc 6 à 7 ms restent au moteur ou ne sont pas attribuées. `dir-jeu` en a trouvé 2,1 à 2,35 : le moteur y met à jour les 7 224 nœuds de l'herbe, parce que leur parent reçoit chaque image une place pourtant identique (`out/essaim/dir-jeu/opti-monde/herbe-follow.md`).

Corrigé le 31/12 à 19 h 21 (trouvé par `dir-jeu`) : le profileur laisse dans le temps propre d'une fonction ce que coûte son appel à `super()`, qui se comptait donc deux fois. La première version disait 8,1 ms. Six fonctions sont touchées, dont `landscape_stage.gd` `_process` et `herd_stance.gd` `advance`.

| Poste (temps total, appels compris) | ms par image | À qui |
|---|---|---|
| Troupeaux, `open_herds.gd` `follow` | **4,05** | `dir-creatures`, `dir-jeu` |
| dont mener les 12 corps (`_drive`) | 3,10, soit 0,26 par bête | `dir-creatures` |
| Avancer un corps, `creature.gd` `advance`, 13 corps | 2,82, soit 0,22 par corps | `dir-creatures` |
| dont la pose, `rig.gd` `advance` | 1,34 (Rust : 1,30) | `dir-creatures` |
| Paysage, `landscape_stage.gd` `_process` | 1,22 | `dir-monde` |
| dont l'herbe qui suit l'œil, `open_cover.gd` `follow` | 0,95 | `dir-monde`, `dir-jeu` |
| Eau remuée, `water_stir.gd` | 0,30 | `dir-monde` |
| Lacs, `open_lakes.gd` | 0,26 | `dir-monde` |
| Caméra | 0,21 | `dir-jeu` |

Les deux autres lieux, relevés à 19 h 15 (`lieux-1-prairie-scripts`, `lieux-2-foret-scripts`) :

| ms par image | Plaine | Prairie | Forêt |
|---|---|---|---|
| Bêtes menées | 12 | 15 | 10 |
| GDScript, fil principal | 6,2 | 7,5 | 7,4 |
| Troupeaux, `follow` | 4,05 | 5,47 | 3,24 |
| dont par bête menée (`_drive`) | 0,26 | 0,30 | 0,26 |
| Paysage | 1,22 | 1,28 | 1,10 |
| dont l'herbe qui suit l'œil | 0,95 | 1,01 | 0,89 |

**Le coût des scripts suit surtout le nombre de bêtes menées** : environ 0,3 ms chacune.

Ces temps se recouvrent (la pose est dans le corps, le corps dans les troupeaux). La synthèse des voix tourne dans des fils à part : elle n'est pas dans l'image. À 24 bêtes, le banc des troupeaux dira le vrai prix ; ici il n'y en avait que 12.

### Rive : où passe le temps en « ultra » (historique ; 31/12/2026, 18 h 28 à 18 h 42, commit `4248873`)

Une coupe à la fois sur le banc de la rive (`godot/landscape/bench.gd`, `--cuts=<noms>`), processeur sous 10 %, aucune autre fenêtre. Outil d'attribution : aucune de ces coupes n'est un réglage proposé. **Bruit : ± 0,3 ms sur le total** (la référence rejouée va de 20,10 à 20,68 et monte avec la carte, de 50 à 85 °C) ; le temps d'une passe est plus stable, ± 0,05 à 0,1. Journaux : `ultra-gi-3112`, `ultra-ombres-3112`, `ultra-triangles-3112`, `ultra-arbres-3112`.

| Ce qu'on retire en « ultra » | Triangles (M) | Prépasse | Mouvement | Opaque | Ombres + lumière rebondie | Carte, en tout |
|---|---|---|---|---|---|---|
| *référence, ms* | *12,0* | *4,55* | *4,30* | *4,07* | *2,35* | *19,7 à 20,3* |
| Lumière rebondie en demi-définition | 0 | 0 | 0 | 0 | −0,28 | dans le bruit |
| Toute la lumière rebondie | 0 | −0,4 | 0 | 0 | −0,39 | −1,1 |
| Toutes les ombres du soleil | −4,7 | 0 | −0,6 | −0,7 | −1,96 | −3,6 |
| Carte d'ombre de 8192 à 4096 | 0 | 0 | 0 | 0 | **−0,8** | **−1,1** |
| Portée des ombres divisée par deux | −0,2 | 0 | 0 | 0 | 0 | dans le bruit |
| Ombres de fougères et roseaux au-delà de 16 m | −0,8 | 0 | 0 | 0 | −0,2 | dans le bruit |
| Ombre de l'herbe à 11,5 m au lieu de 17 | −0,2 | 0 | 0 | 0 | −0,1 | dans le bruit |
| Double grossier du sol ; ruines ; objets à 14 m | −0,5 ; −0,6 ; −0,1 | 0 | 0 | 0 | −0,1 au plus | dans le bruit |
| Terrain lointain à 64 cases | −0,5 | −0,1 | 0 | 0 | 0 | dans le bruit |
| Litière allégée (celle d'« élevé ») | −0,9 | −0,1 | 0 | −0,1 | 0 | −0,1 à −0,2 |
| Brins allégés (ceux d'« élevé ») | −1,0 | −0,2 | **−0,8** | 0 | 0 | **−0,9** |
| Ombre des arbres | −0,6 | 0 | −0,1 | 0 | −0,39 | −0,6 |
| Arbres entiers | −0,8 | −0,2 | −0,2 | −0,1 | −0,41 | −1,0 |
| Tout le couvert (herbe, litière, fougères, arbres) | −7,5 | −1,2 | **−4,2** | +1,1 | −1,3 | **−5,8** |

Ce que ça dit :
- **Le nombre de triangles ne prédit pas le coût.** Un million de triangles d'herbe coûte 0,9 ms ; un million de litière, 0,1 à 0,2 ; le terrain lointain, rien de mesurable. L'herbe est calculée deux fois par sommet dans la passe de mouvement.
- **La passe de mouvement, 4,3 ms, est presque entièrement le couvert.** C'est là qu'il faut enlever du travail : les touffes envoyées puis écrasées (lot 8-1), puis celles hors du champ.
- **L'ombre du soleil coûte par la définition de sa carte**, pas par le nombre d'objets : ce sont des pixels d'ombre qu'on paie.
- **Les ombres se répartissent sans gros poste** : arbres 0,39 ms, plantes hautes au-delà de 16 m 0,2, reste du couvert environ 0,7, sol, roches et ruines environ 0,65 (ces deux derniers par soustraction).
- **Images longues, sans cause trouvée.** Sur quatre lancements : aucune de plus de 30 ms dans trois d'entre eux (hors une image de 509 ms à la coupe des ombres, propre à la coupe) ; dans `ultra-ombres-3112`, cinq au premier trajet (67,5 ms au pire), puis trois isolées, à des endroits différents. Ni le démarrage à froid ni la pose des tuiles ne suffisent à l'expliquer.

## Classement des coûts (22/12/2026, 20 h 44 et 20 h 55, au calme)

### Carte graphique : banc de la rive en « élevé », une famille retirée à la fois (`cuts-a`)

Témoin du passage : 19,69 ms (carte 19,33 ms), 9,57 M de triangles, 1 376 appels. Bruit entre deux passages identiques : ± 0,5 ms ; tout écart plus petit est « non mesurable ».

| Rang | Famille | Coût (ms) | Part de l'image | Triangles | Appels | Nature du coût |
|---|---|---|---|---|---|---|
| 1 | **Herbe et couvert** (`cover.gd`, `grass.gdshader`) | **6,1** | 31 % | 7,40 M sur 9,57 (77 %) | 926 sur 1 376 (67 %) | sommets : des millions de brins calculés, ombres comprises |
| 2 | **Sol** (`terrain.gdshader`) | **4,7** | 24 % | 0,55 M | 44 | pixels : le shader du sol couvre presque tout l'écran |
| 3 | **Ombres du soleil** (toutes familles) | **1,8** | 9 % | 3,09 M | 543 | sommets redessinés dans les cascades ; en partie compté aussi dans l'herbe |
| 4 | Reliefs, rochers, restes | 0,3 | 2 % | 1,39 M | 229 | à la limite du bruit |
| 5 | SDFGI | 0,2 | 1 % | — | — | à la limite du bruit |
| — | Sous-bois, rivière, créature du joueur, SSAO, SSIL, brume volumétrique, lueur, ciel, profondeur de champ | non mesurable (< 0,5 chacun) | | | | |
| — | **Socle non attribué** | **≈ 6,5** | 33 % | | | ce qui reste quand on a tout retiré une fois : passe de profondeur, mise à l'échelle FSR 2 et anticrénelage, étalonnage, somme des petits effets ci-dessus. À ouvrir par une capture d'image (action n° 2 de la fiche) |

Lecture : **deux familles font 55 % de l'image** (herbe 6,1 ms, sol 4,7 ms). Pour 60 images/s en « élevé » il manque 3,3 ms : elles se trouvent dans l'herbe (sommets) et le sol (pixels), pas dans les effets d'écran, qui ne pèsent presque rien un par un.

### Vrai jeu : parcours automatique avec la sonde, profil « élevé », netteté 100 % (`game-a`)

| Étape | Images | Moyenne | Médiane | 99e centile | Image la plus longue | Au-dessus de 33,3 ms | Scripts (`_process`) | Carte | Appels | Triangles |
|---|---|---|---|---|---|---|---|---|---|---|
| Menu, écrans (`game`) | 2 104 | plafonné à 60 | 16,67 | 21,7 | 838 ms | 18 | 1,8 ms | 4,6 ms | 109 | 0,05 M |
| Cellule (`game_world`) | 494 | plafonné à 60 | 16,67 | 51,0 | 775 ms | 5 | 1,8 ms | 6,0 ms | 130 | 0,01 M |
| Globe (`globe_proof`) | 225 | plafonné à 60 | 16,67 | 25,8 | 494 ms | 2 | 0,3 ms | 2,6 ms | 103 | 0,01 M |
| Ouverture (`opening_proof`) | 677 | plafonné à 60 | 16,67 | 19,0 | 214 ms | 1 | 1,5 ms | 1,0 ms | 54 | 0,01 M |
| **Rive (`shore_stage`)** | 11 473 | **21,84 ms (46 images/s)** | 20,49 | 32,2 | 1 053 ms | 110 | **4,0 ms** | **20,3 ms** | 1 606 | 6,76 M |

- **Seule la rive est sous 60 images/s**, et c'est la carte graphique qui la limite (20,3 ms sur 21,8) : même coût que le banc, donc le classement ci-dessus vaut pour le jeu. Tous les autres âges tiennent 60 images/s avec une marge énorme (1 à 6 ms de carte).
- **Processeur sur la rive : 4,0 ms de scripts par image** (tous les `_process` : créatures, faune, HUD, sons, traces), plus 1,4 ms de préparation du rendu. Ce n'est pas ce qui limite aujourd'hui, mais ce sera le plancher une fois la carte soulagée : 5,4 ms sur 16,7. Pointes de scripts à 8 ms dans les dix premières secondes de la rive. Physique : négligeable (0,1 ms).
- La rive varie selon le lieu regardé : 1 116 à 2 231 appels de dessin, 4,4 à 9,2 M de triangles, carte de 18,4 à 23,1 ms.
- **Pics** : les images de 0,4 à 1 s relevées dans ce passage tombent pour l'essentiel sur les captures du pilote (`save_png`, hors `_process`) et sur les changements d'étape ; un passage sans capture (`game-b`) les sépare : voir « Pics » plus bas.

## Cibles par direction

Rappel : jamais en baissant une distance, une densité, une résolution ou en coupant un effet. Le gain se prouve au banc (file ci-dessous), image identique ou meilleure.

| Direction | Cible | D'où vient le chiffre | Pistes de la fiche `methode-grands-studios.md` |
|---|---|---|---|
| `dir-monde` | **Herbe : 6,1 → 4 ms** ; **sol : 4,7 → 3,5 ms** ; ombres : 1,8 → 1,2 ms. Total visé : − 4 ms en « élevé », soit 60 images/s | coupes `herbe`, `sol`, `ombres-soleil` | n° 3 (borne par tuile d'herbe : sommets écrasés mais calculés), n° 4 (ne pas calculer l'invisible), n° 6 (surdessin), n° 8 (doubles d'ombre) ; pour l'herbe le coût est aux sommets (7,4 M de triangles), pour le sol aux pixels |
| `dir-creatures` | La créature du joueur ne coûte rien de mesurable à la carte (< 0,5 ms). Cible côté processeur : **part des corps dans les 4,0 ms de scripts de la rive, à diviser par deux** (pose, toile, peau : déport en Rust) ; et aucun gel à la naissance d'un corps (pics) | sonde, colonne « scripts » | déports GDScript → Rust, calculs étalés, P22 (`VeilSolver`) à brancher |
| `dir-jeu` | **Scripts de la rive hors corps (HUD, sens, repas, traces, pilote) sous 1 ms** ; aucune image de plus de 33 ms due au jeu (ouverture d'écran, redessin du HUD, naissance de la faune) | sonde, colonne « scripts » et liste des pics | n° 10 (étaler et préallouer) |
| `dir-son` | Le son ne passe pas par la carte. Cible : **moins de 0,3 ms par image sur le fil principal** et aucune allocation de flux en jeu (pics) ; tout le calcul sur le fil audio | sonde ; banc audio de `dir-son` (sans fenêtre, admis sous verrou) | préallocation des voix, bus et flux prêts au chargement |
| `dir-technique` | Socle non attribué (6,5 ms) à ouvrir ; pics et gels de chargement ; fuites à la fermeture ; chauffe des shaders à tous les âges ; cache disque | ce relevé | n° 1, 2, 5, 9, 10 |

## Herbe : ce que les cascades du soleil redessinent (comptage de `dir-creatures`, 22/12, 21 h 45)

Outil : `godot --path godot res://tools/shadow_count.tscn` (compte les triangles et les appels de la passe d'ombre en « élevé », puis retire l'ombre d'une famille à la fois ; aucun temps mesuré). Un seul point de vue (départ de la rive) ; journal supprimé au ménage du 27/12/2026.

| Famille | Triangles dans les cascades | Part | Appels |
|---|---|---|---|
| Passe d'ombre entière | 2,97 M | 100 % | 569 |
| Restes (`_remains`) | 0,62 M | 21 % | 150 |
| **Fougères, double d'ombre** (`ferns ombre`) | **0,49 M** | 16 % | 28 |
| Arbres et arbustes | 0,38 M | 13 % | 138 |
| Reliefs (`_features`) | 0,37 M | 13 % | 36 |
| **Roseaux, double d'ombre** (`reeds ombre`) | **0,37 M** | 12 % | 16 |
| **Herbe, tuiles d'ombre** (`shade`) | **0,29 M** | 10 % | 30 |
| Sous-bois | 0,26 M | 9 % | 71 |
| Sol | 0,18 M | 6 % | 40 |
| Rivière, créature, reste du couvert | 0,03 M | 1 % | 60 |

Lecture : herbe et couvert font 1,15 M de triangles d'ombre (39 %), dont **0,85 M pour les seuls doubles des roseaux et des fougères**, deux plantes qui ne poussent que sur une petite part du terrain. Leurs tuiles envoient donc surtout des touffes que le shader écrase (tirage au-dessus de la couverture), dans chaque cascade.

Changements demandés au propriétaire de `cover.gd` (je n'y touche pas ; image et ombres identiques par construction, le shader garde son test final) :

1. **Trier les tuiles des roseaux, des fougères et de leurs doubles** comme celles du pré. `SIFTED` ne contient que les six familles du pré et `_sift_job` n'applique que la formule du pré (`cover.gd:465-470`). Il faut la couverture de chaque famille (`_cells[COVERED[bed.of]]` donne déjà le majorant par case de 4 m ; la formule exacte est celle du shader pour `kind` roseau et pour les fougères). Le double trie avec la formule de sa plante (`bed.of`) : mêmes touffes, aux mêmes places. Attendu : la plus grande part des 0,85 M.
2. **`_settle` : `if bed.name == "reeds"` ne vaut pas pour le double** (`"reeds ombre"`), qui prend la règle d'eau par défaut : ses tuiles ne sont donc pas les mêmes que celles des roseaux (tuiles d'ombre envoyées là où aucun roseau n'est dessiné, et peut-être l'inverse : roseaux sans ombre). Écrire `bed.of == "reeds"`.
3. **Rang de densité des doubles** : `_ranked` ne garde que quatre rangs (25, 50, 75, 100 %) ; une tuile dont la couverture maximale est de 5 % envoie encore 25 % de ses touffes. Le tri du point 1 le rend sans objet ; sans lui, ajouter des rangs à 5 et 12 %.
4. Tuiles d'ombre de l'herbe (`shade`, 0,29 M) : déjà triées ; rien à demander.

Hors herbe, pour `dir-monde` : les restes (0,62 M, 150 appels) et les reliefs (0,37 M) pèsent plus que toute l'herbe d'ombre ; `remains.gd` a déjà ses doubles, à recompter avec le même outil.

## Herbe

Diagnostic de `dir-monde` (22/12, 21 h 52 à 21 h 58, banc « élevé », arbre à part `out/perf/monde`, journaux `out/studio/bench/monde-diag-*.log`, un passage par variante, non commitées) :

| Variante de `grass.gdshader` | Médiane | Lecture |
|---|---|---|
| témoin (`99c1142`) | 18,70 ms | |
| tout le calcul du sommet, puis brin écrasé | 17,96 ms | découpe et pixels de l'herbe : ≈ 0,75 ms |
| brin écrasé d'entrée, sans aucun calcul | 16,20 ms | **calcul du sommet : ≈ 1,75 ms** (cartes, bruits de teinte, vent) |
| pixels sans éclairage | 17,83 ms | éclairage des brins : ≈ 0,9 ms |

Suite prévue, non commencée : sortir du sommet ce qui ne dépend que de la touffe (sept bruits de teinte, sécheresse, neige, givre), calculé aujourd'hui pour chaque sommet et dans chaque passe (profondeur, couleur, ombre) ; le sauter dans les passes d'ombre et de profondeur.

## Socle ouvert : temps de carte par passe du moteur (23/12/2026, 0 h 15)

Outil : `bash scripts/perf-bench.sh <nom> --bench=1,2 --cuts --passes` (profileur du moteur, une ligne `PASS` par passe, pour chaque profil et chaque coupe ; journal `out/studio/bench/socle-586ee1f.log`, commit `586ee1f`). Les onze premières coupes sont propres ; les trois dernières (lueur, ciel, profondeur de champ) ont été prises avec d'autres fenêtres ouvertes et ne comptent pas.

| Passe, « élevé » (19,3 ms) | Temps | Sans le sol | Sans l'herbe | Sans les ombres | Lecture |
|---|---|---|---|---|---|
| Prépasse de profondeur (écrit aussi normale et rugosité pour SDFGI et SSAO) | **6,1 ms** | 3,4 | 4,4 | 6,5 | le sol y coûte **2,7 ms**, l'herbe **1,7 ms** |
| Passe de mouvement (couleur + vecteurs de mouvement pour FSR 2) | **5,2 ms** | 5,4 | **0,2** | 4,8 | **c'est l'herbe, presque seule : 4,95 ms** |
| Passe opaque (couleur, objets immobiles) | 3,4 ms | 0,85 | 4,7 | 2,9 | le sol : **2,5 ms** |
| Ombres du soleil | 1,1 ms | 1,0 | 0,4 | 0 | l'herbe en fait 0,7 ms |
| FSR 2 (anticrénelage à 100 %) | 1,1 ms | = | = | = | fixe |
| Profondeur de champ 0,4 ; ombres de contact 0,24 ; transparents 0,2 | 0,85 ms | = | = | = | fixe |
| Tout le reste (lueur, ciel, SSAO, copie d'écran, étalonnage, SSS, sondes SDFGI, brume…) | 1,5 ms | = | = | = | aucune passe au-dessus de 0,17 ms |

Ce que cela dit du « socle non attribué de 6,5 ms » :

- **Il n'y a pas de socle caché.** Les effets d'écran fixes font 3,4 ms en tout (FSR 2 1,1 ; profondeur de champ 0,4 ; le reste par miettes de moins de 0,2 ms). Rien ne s'y gagne à image identique : chaque miette est un effet voulu. Le reste du « socle » était la prépasse et la passe opaque des familles encore à l'écran quand on en retire une seule.
- **Piste n° 1, herbe, jusqu'à ≈ 2 ms : l'herbe est dessinée dans la passe de mouvement.** Son shader de sommet lit `TIME` (vent) : le moteur la range parmi les objets qui bougent et **exécute tout le calcul du sommet deux fois par sommet** (position d'avant, position de maintenant) pour FSR 2, en plus de la prépasse et des ombres. C'est pourquoi alléger un peu le sommet ne se voit pas (lots `a1d5362` et `bbde11d` sans gain) alors que le retirer tout entier rend 1,75 ms. À image identique : 1) les tuiles lointaines, où le balancement fait moins d'un quart de pixel, prennent une variante du shader sans `TIME` au sommet (pose figée, écart invisible par construction, même règle que les globes des yeux) : elles quittent la passe de mouvement et leur sommet n'est plus calculé qu'une fois ; 2) dans la variante qui bouge, tout ce qui ne dépend pas du temps (cartes, tirage de couverture, teinte) doit rester hors du chemin recalculé : cuire par touffe ce qui peut l'être dans les données d'instance (`INSTANCE_CUSTOM`), une fois, à la création de la tuile.
- **Piste n° 2, sol, jusqu'à ≈ 1,5 ms : le shader du sol tourne deux fois par pixel** (prépasse 2,7 ms pour la normale et la rugosité, puis couleur 2,5 ms), relief par parallaxe et lectures de normales compris. À image identique : sortir du chemin « normale et rugosité » tout ce qui ne les change pas, et vérifier que le relief n'y fait pas plus de pas qu'en couleur ; le lot « sol » `1b18ef6` a déjà rendu 0,8 ms par la même voie.
- **Piste n° 3, prépasse, ≈ 1,7 ms pour l'herbe** : même cause que la piste n° 1 (sommet entier recalculé), mêmes remèdes.
- « Moyen » (14,4 ms) : passe de mouvement 3,3 ms, passe opaque 2,9 ms, FSR 2 1,2 ms ; mêmes deux familles.

## File de mesure

Une ligne par lot **commité**. La direction remplit les quatre premières colonnes ; `dir-technique` remplit le reste. Un lot sans gain mesuré ou avec perte d'image est retiré par sa direction.

| Lot (direction) | Commit avant → après | Ce qui change, et pourquoi l'image ne perd rien | Où le voir (profil, scène) | Avant | Après | Pics | Verdict |
|---|---|---|---|---|---|---|---|
| Sol : mêmes pixels, moins de lectures (`dir-monde`) | `0196567` → `1b18ef6` | `terrain.gdshader` : 1) une matière qui ne peut pas gagner le mélange par hauteur n'est plus lue (poids final nul, prouvé par borne : résultat identique) ; 2) le relief par parallaxe ne fait pas plus de pas que de demi-texels du mip lu (2 à 18 au lieu de 9 à 18) ; 3) bruits de la bande mouillée et teinte lointaine du pré calculés seulement là où leur poids n'est pas nul. `grass.gdshader` : sécheresse et teinte du pré une fois par sommet au lieu de trois. Paires regardées : `out/essaim/dir-monde/optim88/lot1-sol50.png`, `lot1-versant.png` (seule l'ombre des nuages diffère d'un passage à l'autre) | « élevé » et « moyen », banc de la rive ; coupe `sol` et `herbe` | « élevé » médiane 20,11 et 20,06 ms ; « moyen » 14,99 et 14,68 | « élevé » 19,29 et 19,30 ms ; « moyen » 14,59 et 14,62 | 99e centile « élevé » 22,9 → 22,3 ms, aucune image au-dessus de 33,3 ms | **Gain réel : − 0,8 ms en « élevé » (4 %)**, répété à 0,05 ms près ; « moyen » − 0,1 ms, dans le bruit. Gardé (21 h 06) |
| Roches : mousse lue seulement où elle peut prendre (`dir-monde`) | `1b18ef6` → `774ee34` | `solid.gdshader` : là où la mousse ne peut pas gagner même à sa plus grande hauteur, ses trois vues et ses touffes ne sont plus lues (jusqu'à 18 lectures par pixel de roche, de ruine ou de tronc) ; la lecture des coulures saute quand `stains` vaut zéro. Résultat identique par construction ; captures à temps figé avant/après au bruit près sur cinq vues (`out/essaim/dir-monde/sol-soir/fixe-1s` contre `fixe-2s`) | « élevé » et « moyen », banc de la rive ; coupe `reliefs-et-restes` | « élevé » 19,33 et 19,34 ms ; « moyen » 14,57 et 14,65 | « élevé » 19,26 et 19,48 ms ; « moyen » 14,49 et 14,69 | inchangés (99e centile 22,1 ms) | **Aucun gain mesurable sur ce trajet** (écart dans le bruit, ± 0,1 ms) : peu de roche à l'écran au banc. Sans perte non plus. À garder seulement si `dir-monde` désigne une vue où la roche couvre l'écran, à mesurer alors (21 h 15) |
| Ciel cuit dans deux cartes (`dir-monde`) | `774ee34` → `87ad8fe` | L'atmosphère (`sky_light`) était refaite par pixel : 120 itérations au ciel en demi-résolution, 84 dans la cuvette de reflets, 42 par pixel d'eau. Ses deux intégrales lentes sont cuites sur la carte graphique dans deux cartes 128×256 en 16 bits flottants (`landscape/sky_bake.gd`), refaites seulement quand la hauteur du soleil change ; le halo du soleil (fonctions de phase) reste par pixel. Le disque solaire n'est plus calculé hors de ses pixels. Ciel identique au bruit près ; le reflet de l'eau prend les 20 pas du ciel au lieu de 6 (écart à peine visible, en mieux). Planche avant / après / écart ×10 : `out/essaim/dir-monde/optim88/lot3-ciel.png`. Non éprouvé au soleil bas ni de nuit (le banc ne change pas l'heure) | « élevé » et « moyen », banc de la rive ; coupes `ciel` et `riviere` | « élevé » médiane 19,42 et 19,36 ms ; « moyen » 14,71 et 14,48 | « élevé » 19,72 et 19,00 ms (puis 18,96 et 19,07 comme « avant » du lot suivant) ; « moyen » 14,56 et 14,15 | 99e centile « élevé » 22,2 → 22,0 ms, aucune image au-dessus de 33,3 ms | **Gain réel : − 0,35 ms en « élevé », − 0,2 à − 0,3 ms en « moyen »** (trois passages sur quatre concordants). Gardé (23/12, 0 h 10) |
| Herbe : sortie au plus tôt des touffes écartées (`dir-monde`) | `87ad8fe` → `a1d5362` | Comptage (`out/essaim/dir-monde/optim88/count.log`) : sur 2,8 M de triangles d'herbe envoyés par passe, 1,2 M sont affichés ; le reste est écarté dans le shader de sommet (tirage au-dessus de la couverture du terrain, ou hors de portée). `grass.gdshader` : une touffe hors de portée ne lit plus aucune carte ; une touffe au-dessus de la couverture ne lit plus les clairières ni les emprises (qui ne font que réduire la couverture). Même test final, mêmes touffes : captures à temps figé avant/après au bruit près (`sol-soir/herbe-avant` contre `herbe-apres`) | « élevé » et « moyen », banc de la rive ; coupe `herbe` | « élevé » 18,96 et 19,07 ms ; « moyen » 14,10 et 14,40 | « élevé » 19,21 et 19,32 ms ; « moyen » 14,29 et 14,28 | inchangés | **Perte : + 0,25 ms en « élevé »**, répétée sur les deux paires ; « moyen » sans effet. Les branchements ajoutés coûtent plus que les lectures évitées. À retirer par son propriétaire, ou à garder seulement si la mesure finale la dément (0 h 10) |
| Herbe : tuiles triées par le terrain (`dir-monde`) | `a1d5362` → `503acc6` | `cover.gd` : pour chaque tuile du monde des six familles du pré, un fil de calcul dresse la liste des seules touffes que la couverture du terrain peut laisser pousser (rivière à l'étiage, marge de 0,06) ; la tuile dessine la liste complète tant que la sienne n'est pas prête, et le shader fait toujours le test final : mêmes touffes à l'image. Comptage aux deux mêmes points de vue : herbe envoyée par passe 2,71 → 2,15 M et 3,00 → 2,38 M de triangles (`optim88/count.log` contre `count3.log`). Captures à temps figé au bruit près sur sept vues, deux lieux (`sol-soir/herbe-apres` contre `herbe-tri`, `fixe-1` contre `herbe-tri-b`). À surveiller à la mesure : image la plus longue (création des listes au fil de la marche) | « élevé » et « moyen », banc de la rive ; coupe `herbe` ; triangles | | | | |
| HUD : n'envoyer au moteur que ce qui change (`dir-jeu`) | `0196567` → `a41fd5d` | `game/chips.gd` : `warn`/`fill` renvoyaient à chaque image le liquide du verre, la matière du texte et ses surcharges de thème (6 pastilles sur la rive, 1 en cellule), ce qui relançait mise en page et dessin des textes ; ils ne le font plus que si l'habit change. `shore/shore_hud.gd` : les trois redessins complets par image deviennent des redessins sur changement (le cadran avance par pas de 0,12 pixel ; tout ce qui bat ou bouge redessine à chaque image comme avant). Mêmes ordres de dessin, donc même image : `out/essaim/dir-jeu/perf/probe1/09-charge.jpg` (avant) et `lot1-rive/09-charge.png`, `10-nuit.png`, `lot1/2-manger.png` (après). Compteurs de `dir-jeu` (bruités, relatifs) : `show_state` 0,31 ms et dessin du cadran 0,19 ms par image avant. | Sonde du vrai jeu, étapes rive et cellule (part des scripts) ; invisible sur le banc du paysage (pas d'interface) | vrai jeu, rive (`--start=creature`, 140 s, « élevé », 1080p) : scripts 4,34 ms par image (4,5 à 4,7 par tranche de 10 s) | scripts 3,90 ms (3,8 par tranche) | images au-dessus de 33,3 ms : 72 → 61 ; image moyenne 26,4 → 26,2 ms (la carte limite) | **Gain réel côté processeur : − 0,4 à − 0,7 ms de scripts par image**, une seule paire (la seconde a été interrompue par la demande d'instantané jouable) ; sans effet sur la moyenne tant que la carte limite. Gardé (21 h 23) |
| Yeux : globes à la finesse que l'écran peut montrer (`dir-creatures`) | `d1cef0d` → `2c33f29` | `living_skin.gd` (`sight`) : chaque globe d'œil prend, parmi cinq sphères partagées (48×32 à 12×8), la plus grosse dont l'écart à la sphère vraie reste sous un quart de pixel à l'écran ; le dessin de l'œil est calculé par pixel sur la direction, il ne dépend pas du maillage. Paupières inchangées. Paire agrandie regardée, identique à l'œil : `out/essaim/dir-creatures/yeux-2-1.5-zoom.png`, `yeux-2-4-zoom.png`. Compté au banc des corps : − 84 000 triangles par image pour un corps à dix yeux à 4 m (profondeur, couleur, ombres). Gain attendu faible (moins de 1 % des triangles de la rive par corps) : si c'est sous le bruit, le dire, je le garde pour les scènes à plusieurs bêtes ou je le retire | toute scène avec un corps à l'écran ; coupe `créature` ; comparer avec `LivingSkin.fine_globes = true` | « élevé » 19,44 et 19,46 ms ; « moyen » 14,54 et 14,56 | « élevé » 19,58 et 19,43 ms ; « moyen » 14,77 et 14,55 | inchangés | **Aucun gain mesurable au banc** (un seul corps à l'écran), sans perte. Gardé pour les scènes à plusieurs bêtes, comme proposé par `dir-creatures` (0 h 10) |
| Portée à l'aube posée un petit par image (`dir-jeu`) | `a41fd5d` → HEAD de `shore/shore_stage.gd` (« Shore brood ») | `_brood` : les trois `Creature.setup` tombaient dans la même image (664 ms figés à l'aube, sonde `--perf`) ; ils sont posés un par image, cachés, puis montrés ensemble : même apparition (`out/essaim/dir-jeu/perf/lot2/12-portee.jpg`). Image la plus longue relevée après : 435 ms puis 237 ms. Le reste est le coût de `Creature.setup` lui-même (`dir-creatures`). | `tour.sh --perf=`, étape rive, pics vers la fin de la nuit | | | | |
| Captures de parcours écrites dans un fil (`dir-jeu`, outil) | → « Tour captures » (`game/photographer.gd`) | Ne touche pas le jeu (seulement `--shots`) : chaque capture figeait 0,5 à 0,8 s et remplissait la liste des pics de la sonde (19 pics de plus de 400 ms sur un parcours, tous des captures). Depuis, les pics listés sont ceux du jeu. | `tour.sh --perf=` : liste `SPIKES` | | | | |
| Herbe : zones de teinte cuites, teinte sautée en passe d'ombre (`dir-monde`) | `b868bc8` → `bbde11d` | Par sommet d'herbe gardé, sept bruits (≈ 500 opérations) faisaient la teinte du pré, dans chaque passe. `landscape/tone_bake.gd` cuit une fois sur la carte graphique `tone_zones` et les plaques roussies (mêmes formules) dans une carte 2048² de la zone jouable (0,19 m par texel, 16 bits flottants, 32 Mo) ; `grass.gdshader` y fait une lecture au lieu de six bruits (le bruit de touffe, fin, reste calculé) ; teinte, neige et givre ne sont plus calculés dans les passes d'ombre (`IN_SHADOW_PASS`). Sans carte (pilote sans calcul), les bruits d'avant. Captures à temps figé avant/après sur dix vues, deux lieux : écart moyen 0,02 à 0,3 niveau sur 255, quelques brins isolés (`out/essaim/dir-monde/sol-soir/t1-avant` contre `t1-apres` ; planches avant / après / écart ×10 : `optim88/lot6-herbe-pre.png`, `lot6-herbe-bord.png`). Parcours `tour.sh` : PASS, 0 erreur (`optim88/tour-t1`) | « élevé » et « moyen », banc de la rive ; coupe `herbe` | « élevé » 19,29 et 19,30 ms ; « moyen » 14,35 et 14,30 | « élevé » 19,39 ms ; « moyen » 14,38 (un seul passage, l'autre n'a jamais eu la carte libre) | inchangés | **Aucun gain mesurable** (+ 0,1 ms, dans le bruit). Sans perte d'image signalée. Voir « Socle ouvert » : le calcul du sommet n'est pas là où l'herbe coûte (0 h 10) |
| Herbe : tuiles vides cachées (`dir-jeu`) | `2db0e8a` → `0b91a07` | `cover.gd` `_settle` : une tuile dont la liste ne montre aucune touffe (densité, rang vide) n'est plus un appel de dessin. Rien à l'image par construction (zéro instance). Parcours complet réussi (`out/essaim/dir-jeu/herbe/a/`). Gain attendu : quelques appels, sans doute sous le bruit ; vaut surtout avec le lot suivant | « élevé », banc de la rive ; appels de dessin | | | | |
| Herbe : tuiles coupées en quarts (`dir-jeu`) | `0b91a07` → `610fc5c` | `cover.gd` : chaque tuile devient quatre nœuds, mêmes touffes aux mêmes places (le nœud reste au coin de la tuile, seule la boîte de tri change) ; le tri par le champ de la caméra, par les cascades du soleil, par la portée (`_trim`) et par la couverture nulle se fait quatre fois plus fin. Le préfixe de densité est retrouvé dans chaque quart par le rang d'origine (`bsearch`) : preuve sans fenêtre que les touffes montrées sont exactement celles d'avant, à toute densité (`out/essaim/dir-jeu/herbe/lists_check.gd` : 96 cas, 0 écart). Triangles envoyés, « élevé », trois vues fixes (`tri_count`, `out/essaim/dir-jeu/herbe/count-a.txt` contre `count-b.txt`) : 10,00 → 7,91 M, 6,12 → 4,84 M, 9,64 → 7,80 M (vue 7,21 → 5,63 M, ombres 2,79 → 2,29 M au départ). Captures aux mêmes vues : `grab-a/` contre `grab-b/` (le vent figé diffère d'un lancement à l'autre : pas de comparaison au pixel). Parcours complet réussi (`herbe/b2/`). **À surveiller à la mesure : les nœuds d'herbe passent de ~1 300 à ~5 200 (appels de dessin, processeur du rendu)** ; si le processeur du rendu monte plus que la carte ne descend, je ne coupe en quarts que les grandes tuiles | « élevé » et « moyen », banc de la rive ; coupes `herbe` et `ombres-soleil` ; triangles, appels, processeur du rendu | | | | |
| Sol : zones de teinte lues dans la carte cuite (`dir-monde`) | `a811c4e` → `6a3c5cd` | `terrain.gdshader`, sol proche : par pixel, et dans les deux passes où le sol est ombré (prépasse 2,7 ms, couleur 2,5 ms), `tone_zones` (cinq bruits), le bruit des plaques d'échelle et, au-delà de la portée de l'herbe, celui des plaques roussies deviennent une seule lecture de la carte cuite du lot `bbde11d` (`tone_bake.gd`, canal a ajouté). Mêmes formules, cuites à 0,19 m par texel pour des mailles de 1,2 m au plus fin. Captures à temps figé avant/après sur dix vues, deux lieux : écart moyen 0,08 à 0,39 niveau sur 255, égal au bruit entre deux passages (`out/essaim/dir-monde/sol-soir/t2-avant` contre `t2-apres2` ; planches avant / après / écart ×10 : `optim88/lot7-low_streets-sol50.png`, `lot7-brine-versant.png`). Parcours `tour.sh` : PASS, 0 erreur (`optim88/tour-t2`). Si ce lot gagne et que `bbde11d` reste sans gain, je garde la carte pour le sol et je retire la part herbe | « élevé » et « moyen », banc de la rive ; coupe `sol` ; passes `prépasse` et `opaque` | | | | |
| Herbe : retrait des lots `a1d5362` et `bbde11d` (`dir-monde`) | → `e030d06` (parti par mégarde dans ce commit de `dir-technique`, le fichier était indexé) | `grass.gdshader` revient à son état de `87ad8fe` : la sortie au plus tôt perdait 0,25 ms, la teinte cuite ne gagnait rien (le sommet n'est pas là où l'herbe coûte). La carte cuite (`tone_bake.gd`) reste, pour le sol (`6a3c5cd`). Parcours : 0 erreur, allé au bout (`out/essaim/dir-monde/optim88/tour-t3`) | - | | | | retrait |
| Pose des corps calculée en Rust par défaut (`dir-creatures`) | `11573c5` → `f00bb44` | `rig.gd` confie la pose à `BodyRig` (déjà dans la DLL) dès la première image ; repli GDScript si la classe manque ou si le pont refuse le corps ; `--rig=gdscript` pour comparer. Même calcul : les deux poses comparées à chaque image dans le jeu (`--rig=both`) restent sous 2 mm hors départ d'un corps et coups d'œil au hasard. Film avant/après regardé : `out/essaim/dir-creatures/bascule/planche-avant-apres.jpg`. Compteurs du banc de vol (7 corps, relatifs) : 6,15 → 2,06 ms par image | Sonde du vrai jeu, rive : part des scripts ; `--rig=gdscript` contre défaut | | | | |
| Herbe : doubles d'ombre des roseaux triés comme les roseaux (`dir-jeu`) | `610fc5c` → `5344a5e` | `cover.gd` `_settle` : la règle d'eau des roseaux lisait le nom du lit, donc jamais celui de son double d'ombre. Une ligne. Sur les trois vues fixes, aucun écart de triangles (`out/essaim/dir-jeu/herbe/count-c.txt` égale `count-b.txt`) : correction de cohérence, gain attendu nul sauf au bord des roselières | « élevé », banc de la rive | | | | |
| Herbe : touffes jamais visibles retirées des listes par un fil (`dir-jeu`) | `5344a5e` → `5f71046` | `cover.gd` : pour chaque tuile, un fil de calcul écarte les touffes que le majorant de couverture du terrain ne peut jamais montrer (pré, roseaux, fougères et leurs doubles ; marge 0,06, balancement de l'eau compris) ; listes posées dans un budget de 0,4 ms par image, sans métadonnée de nœud (le défaut de `503acc6`). Le shader garde son test final, donc même image par construction. Preuve de données des listes : 96 cas, 0 écart. Triangles, « élevé », trois vues fixes : 7,91 → 6,98 M, 4,84 → 3,92 M, 7,80 → 6,35 M (`out/essaim/dir-jeu/herbe/count-d.txt` contre `count-b.txt` ; le décor des autres directions a un peu changé entre les deux). À la vue `depart`, un quart exactement des doubles d'ombre est compté en « vue » : sans doute une passe d'ombre mal rangée par le compteur, à confirmer | « élevé », banc de la rive ; triangles, ligne herbe et ombres ; pics à l'arrivée | | | | |
| Gîte et portée préparés la nuit (`dir-jeu`) | `5f71046` → `1dd54a9`, à mesurer avec `7dcb300` (sans lui, l'aube se bloque) | `shore/den.gd`, `shore_stage.gd` : `den.build` coupé en deux étapes qui rendent la main ; petits préparés pendant la nuit, seulement posés à l'aube. Reste `Shelter.build` (504 ms, demandé à `dir-monde`) | sonde, pics du chargement et de l'aube | | | | |
| Cellule : lectures et couleurs répétées (`dir-jeu`) | `1dd54a9` → `1c12b8b` | `game/game_world.gd` : joueur lu une fois par image, traits de nourriture gardés, couleurs constantes envoyées une seule fois | sonde, cellule, part des scripts | | | | |
| Entrée dans la Trame par morceaux (`dir-jeu`) | `669eec4` → `6c249ba` | `editor/trame*.gd`, `game/trame_passage.gd` : écran monté pièce par pièce sous le rideau noir, corps chauffés avant qu'il se lève. À surveiller : la durée du noir (longue une fois, machine saturée) | sonde, pics de l'entrée ; durée du noir | | | | |
| Corps hors de l'écran : rien de ce qui ne sert qu'à l'image (`dir-creatures`) | `f00bb44` → `c6c61d3` | `creature.gd` : un corps (hors joueur) que ni l'écran ni un portrait ne peut montrer, ombre comprise (corps balayé le long du soleil contre le champ de chaque caméra), ne calcule plus chair souple, écriture des os, voiles ni uniformes de peau ; pose, pas, bruits, voix continuent. Reposé dans l'image de son retour. Champ lu une fois par image, rayon du sol réutilisé. `--unseen=all` pour comparer. Compteurs du banc de vol (relatifs) : 1,56 → 1,29 ms | Sonde du vrai jeu, rive, surtout à plusieurs bêtes ; `--unseen=all` contre défaut | | | | |

| Sol dessiné en dernier dans la prépasse (`dir-monde`) | `474fd23` → « Ground drawn last » | `ground.gd` : `render_priority = 2` sur les deux matières du sol ; `remains.gd` : 1 sur les roches et les ruines. Le moteur 4.8 trie les objets opaques par priorité avant tout (`sort_key2`, prépasse comprise) : le sol passait en premier, son shader entier (relief, hexagones) était calculé puis recouvert par l'herbe. Il passe maintenant en dernier et la profondeur déjà posée écarte ses pixels cachés. Mêmes surfaces, même profondeur, aucun shader touché : image identique par construction. Captures à temps figé, dix vues, deux lieux : écart moyen 0,09 à 0,31 niveau sur 255, du même ordre que deux passages identiques (`out/essaim/dir-monde/sol-soir/s1-avant` contre `s1-apres`, bruit `s1-avant2` ; planches avant / après / écart ×10 : `optim88/lot8-low_streets-rocher.png`, `lot8-brine-pre.png`). Mesure de la direction, sol seul (pas les roches), carte au calme, quatre points fixes de la rive, variantes alternées dans un même lancement : prépasse 5,89 → 4,45 ms, passes opaque et mouvement inchangées | « élevé », banc de la rive ; passe `prépasse` | | | | |
| Objets du sol immobiles hors de la passe de mouvement (`dir-monde`) | `5344a5e` → « Ground litter leaves the motion pass » | `prop.gdshader` coupé en trois variantes d'un même corps (`prop_body.gdshaderinc`), choisies dans `undergrowth.gd` : immobile (aucun `TIME` au sommet, aucun `discard`), feuilles mortes (découpe par `ALPHA_SCISSOR` au lieu de `discard`), insectes et plantes qui balancent (inchangés). Règle du moteur (`scene_shader_forward_clustered.cpp`, `is_animated()`) : `TIME` au sommet, ou `discard` avec `TIME` au pixel ou dans `light()`, range l'objet parmi ceux qui bougent et calcule son sommet deux fois. Mêmes pixels : shaders échangés à temps arrêté, écart égal au bruit entre deux images du même shader (1,42 contre 1,43 niveau en vue du sol ; 1,87 contre 1,90 au ras du sol) ; insecte à la même place. Suite en mouvement regardée, FSR 2 actif : aucune traînée. Preuves : `out/essaim/dir-monde/optim88/herbe-mouvement/` (`litiere-paire.png`, `litiere-marche.png`, `insecte-paire.png`) | « élevé » ou au-dessus, toute vue avec de l'herbe rase ou de la litière ; passes « mouvement » et « opaque » | | | | Relevé de `dir-monde`, carte calme, variantes alternées dans la même fenêtre (5 tours) : 24,0 → 23,5 ms en marche, 24,7 → 24,0 ms au ras du sol. À confirmer au banc |
| Effets d'objectif (`dir-monde`, spec 016) | `42718e6` → « Lens reflections when the sun is in frame » | six commits, un par effet ; clés `dof`, `glow`, `motion_blur`, `flare`, `fringe`, `vignette`, `grain`. **Lot qui coûte** : 1,07 ms (passes) à 1,39 ms (écart apparié, 10 tours) en « élevé » avant la seconde itération, carte occupée par d'autres ; budget 1,5 ms. À remesurer au calme, chaque clé éteinte seule | rive, « élevé », 1080p | 14,82 ms | 15,10 ms | 99e centile 17,9 → 18,2 | gardé : ≈ 0,3 ms au calme, sous le budget ; clés pas mesurées une à une |
