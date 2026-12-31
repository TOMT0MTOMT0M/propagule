# Ombre des arbres (`tree_shades.gd`, `leaf_outlines.gd`, `Skins.shade`)

**Ce qu'il fait.** Dans le monde ouvert, chaque arbre à moins de 94 m porte un double qui ne fait que de l'ombre (`ROLE_SHADE`, maillage simple). Son feuillage coûtait 17,8 des 22,2 ms de la passe d'ombre en forêt (« ultra », `docs/studio/perf.md`). Cinq changements, sans toucher à ce qui est gardé ou coupé :

| | Ce qui change | Ce qui ne change pas |
|---|---|---|
| **Matière à part** (`Skins.shade`) | `fragment()` réduit à la découpe | même opacité, même niveau de réduction, même `mip_gain`, même effacement par la tranche, même trame de relais, même seuil ; `vertex()` est celui de la feuille visible : le vent est le même |
| **Ordre des cartes** (`Shades._from_the_top`) | les cartes sont dessinées du haut de l'arbre vers le bas | la carte d'ombre garde la feuille la plus proche du soleil, quel que soit l'ordre |
| **Cartes ajustées** (`leaf_outlines.gd`) | chaque carte devient un polygone convexe de 8 côtés, coupé sur la diagonale de la carte (10 sommets, 8 triangles au lieu de 2), au plus près de la feuille | le polygone contient tout ce que la découpe peut garder, et suit le vent comme la carte entière |
| **Une fois par triangle** (`CARD_PLANE`) | plan de la carte et échelle de la texture calculés au sommet, plus par point ; une demi-carte vue par la tranche, dont aucun point ne passerait le seuil, est repliée | même effacement, même niveau de réduction : voir « Une fois par triangle » |
| **Sans trame avant le relais** (`ROLE_SMOOTH`, `tree_pool.gd`) | feuilles et écorce des arbres à moins de 65 m : ni trame, ni calcul par point sur l'écorce | la bande de relais commence à 70 m : en deçà, la trame ne rejette rien |

Le sol, les arbres qu'on voit (feuilles et écorce), la rive, le sous-bois : rien ne change. `foliage.gdshader` n'est pas modifié, la matière d'ombre en est tirée au chargement.

## Ce que cela rend

Banc de `dir-technique`, forêt `44544,21000`, « ultra », soleil à 14°, 31/12/2026 (`docs/studio/perf.md`) :

| Version | Passe d'ombre | Image entière | 99e centile |
|---|---|---|---|
| Avant (`--leaf-shade=off`), quatre passages | 22,1 ms | 80,2 ms | 81,4 à 82,4 |
| Trois premiers changements (`tight`), quatre passages | 16,8 | 74,3 (−5,9) | 75,5 à 80,6 |
| Et le plan au sommet seul (`edge`), deux passages | 14,9 | 72,3 (−7,9) | 73,3 et 74,5 |
| **Les cinq (`full`), version livrée**, deux passages | **13,4** | **70,1 (−10,1)** | 71,5 et 71,9 |

**Midi (28°) : à mesurer.** Seule une première version, écartée, y a été mesurée : passe d'ombre 11,9 → 8,6 ms, image 67,8 → 64,1 ms.

La mesure porte sur `full` avant sa réunion avec la correction du chargement et avant la marge selon la vitesse (« Passage de la trame »). Depuis, un seul changement dans le texte des matières : la taille d'une cascade vient d'un uniforme et non plus de `VIEWPORT_SIZE`, avec la même valeur (« Une fois par triangle ») ; `tight` et `edge` ne sont plus dans le jeu.

## Où est le coût

Relevés **indicatifs** (fenêtre d'agent, même lieu, variantes échangées dans la même fenêtre), passe d'ombre entière. La version livrée n'y est pas, son chiffre est au tableau précédent :

| Feuillage des doubles | 28° | 15,6° |
|---|---|---|
| Avant | 11,9 ms | 16,1 ms |
| Matière à part seule | 10,2 | 13,7 |
| Matière à part, cartes du haut vers le bas | 9,8 | 12,7 |
| Avec les cartes ajustées, première version, écartée | 8,6 | 10,3 |
| Pour comprendre : lecture de l'opacité et seuil seuls, sans réduction, tranche ni trame | 8,9 | 10,8 |
| Pour comprendre : trois points sur quatre rejetés, sans lecture ni calcul | 7,8 | 8,9 |
| Pour comprendre : feuilles pleines, avec le vent | 5,0 | |
| Pour comprendre : aucune feuille | 3,2 | |

Le nombre de points lancés compte d'abord : d'où le contour. Vient ensuite le calcul par point (dérivées, réduction, tranche) : d'où le calcul par triangle.

**L'ordre aide peu** : 0,4 à 0,6 ms à 28° ; à soleil bas, 1,0 ms ici et rien au banc de `dir-technique`. Il est gardé parce qu'il ne coûte rien par image. Une simulation au processeur, où une feuille cachée est rejetée avant son calcul, annonçait 36 % de points en moins à 28° : la carte ne fait pas ce rejet complet. Ne pas préparer un ordre par direction du soleil sur la foi de ce calcul.

## Le contour

`tools/leaf_outlines.py` le calcule hors du jeu, à partir des textures, et le vérifie (`--check`). À relancer dès qu'une texture `leaf_*_c.webp` ou un `mip_gain` change : `leaf_outlines.gd` garde l'empreinte de chaque texture et le plus fort `mip_gain` prévu, et le jeu les compare au chargement (`Shades.check`). S'ils diffèrent : `ERROR: TREE SHADES: …`, lu par tout lancement en fenêtre du monde ouvert. `scripts/headless-check.sh` s'arrête à la porte du monde et ne le voit pas : le contrôle sans affichage est `tools/check_shades.gd` (`SHADES: PASS` ou `FAIL`, qui compare aussi `as_read` à la relecture du moteur ; il se passe des piles de textures, illisibles sans carte graphique et cause de deux `SCRIPT ERROR` jusque-là : son journal doit maintenant être propre, à confirmer à son prochain lancement), à lancer après toute retouche de `foliage.gdshader`, d'une feuille ou de `species.gd`. Il contient la feuille à tous les niveaux de réduction de 0 à 6, filtrage entre points compris, avec 1,5 niveau de marge sur `mip_gain`. Part de la carte gardée : épicéa 39 %, bouleau 45 %, pins 66 à 70 %, chêne vert 66 à 76 %, hêtre 73 %, chêne 70 à 76 %.

Au-delà du niveau 6, une carte n'a plus que quelques points de large et la feuille s'étale jusqu'au bord : le sommet reprend alors les quatre coins de la carte (`CUSTOM0`, `UV2`). Le seuil dépend de la finesse de la carte d'ombre, que `open_land.gd` donne à chaque changement de qualité (`tell_shade_map`).

La boîte du maillage reste celle des cartes entières : le moteur règle la profondeur de la carte d'ombre sur ces boîtes.

**Sous le vent**, seuls les quatre coins de la carte visible bougent ; ses deux triangles suivent. Chaque sommet du contour connaît donc les trois coins de son triangle (`CUSTOM0` à `CUSTOM3`) ; la matière d'ombre leur applique les lignes de vent de `foliage.gdshader`, reprises telles quelles, puis fait la moyenne pondérée. Le contour est coupé sur la diagonale, là où la carte plie. Les coins gardent la longueur de la normale du premier : le moteur ne ramène pas la normale à un (`model_normal_matrix`), elle a la taille de l'arbre, ou son inverse en pente. Vérifié au processeur sur les 49 variantes à contour, arbres de 0,6 à 1,15 fois leur taille, sol plat et pente, `sway` de chaque essence, une carte sur cinq : 0,09 mm d'écart au plus par vent ordinaire, 0,30 mm au plus fort du jeu (`wind_force()` = 3,4). Une première version calculait le vent au sommet lui-même : jusqu'à 18 mm d'écart, et des taches de lumière qui changeaient de place dans les feuillages proches.

La découpe (`SHADE`) et le vent (`GUSTS`) sont recopiés de `foliage.gdshader`. `LEAF_PRINT` (`forest_skins.gd`) est l'empreinte de ce qui a servi : tout `vertex()`, `fragment()` jusqu'au seuil, toute ligne plus basse qui touche `ALPHA` ou rejette un point, et `CUT`. Si l'un change, le jeu écrit au chargement `ERROR: FOREST SKINS: the cut or the wind of foliage.gdshader has changed (print …)`. Reprendre alors `SHADE` et `GUSTS`, comparer les cartes d'ombre avec `--leaf-shade=off`, puis écrire la nouvelle empreinte. L'empreinte ne suit pas les fichiers inclus (`wind.gdshaderinc`, `weather.gdshaderinc`) : l'ombre les inclut aussi, elle change avec eux.

`forest_bench` prend le même maillage et la même matière que le jeu : le choix est fait au même endroit (`Stock.mesh_of`), pour les arbres seuls et pour les groupes.

## Une fois par triangle

| Ce que le programme fait par point | Avant | Maintenant | Pourquoi c'est la même ombre |
|---|---|---|---|
| Plan de la carte | deux dérivées de la position | au sommet | une demi-carte est plate, même pliée par le vent : un plan par triangle |
| Effacement par la tranche | une division, une longueur, un fondu | pareil | voir plus bas |
| Niveau de réduction et `mip_gain` | dérivées de l'UV, logarithme | au sommet | carte d'ombre droite, sans perspective : une seule échelle par triangle, comptée en points de la carte (`shade_map`) |
| Trame du relais | par point | absente avant 65 m, gardée au-delà | la bande commence à 70 m |
| Lecture de la texture, seuil | par point | par point | c'est la découpe elle-même |
| Demi-carte trop de profil pour qu'un point passe le seuil | tous ses points calculés puis rejetés | repliée sur son pli, aucun point | borne prudente : seuil 0,40 au lieu de 0,42, distance la plus courte |
| Teinte, hauteur, apparition, transmises aux points sans servir | oui | non | rien ne les lit |
| Écorce avant 65 m | rejet tramé | aucun calcul | même raison que la trame |

Les feuilles sans contour (`Shades.is_cut` faux) gardent le calcul par point (`SHADE`) : elles n'ont pas les trois coins de leur carte.

**La lumière n'est pas parallèle pour la tranche.** Dans la passe d'ombre, `VIEW` est la direction du centre de la carte d'ombre (moteur 4.8, `scene_forward_clustered.glsl`), pas celle du soleil : l'effacement change d'un point à l'autre d'une même carte. Ce qui ne change pas, c'est la distance de ce centre au plan de la carte. Elle est donc donnée une fois par triangle (`leaf_off`, `flat`), et le point ne divise plus que par sa propre distance. Chaque triangle commence par un sommet hors du pli (`Shades._cut`), qui ne connaît qu'une moitié.

**Le calcul** (bois tiré au hasard, 94 830 cartes sous le vent, arbres de 0,6 à 1,15, 28° et 14°, les quatre cascades, cartes de 1024 à 4096 par cascade, 120 000 points par cas) :

- une fois par triangle : écart à la formule exacte de 0,001 au plus ; 0,0025 % des points au plus changent d'avis, autant qu'avec la formule exacte. C'est l'arrondi des anciennes dérivées, pas une différence de méthode ;
- niveau de réduction : écart de 0,00001 au plus ;
- fondu entre les trois coins, écarté : jusqu'à 0,05 d'écart et 0,024 % des points, dans les deux premières cascades, là où l'arbre est près du centre de la carte ;
- demi-cartes repliées : 15 à 17 % d'entre elles, 8 à 12 % des points lancés par les cartes entières ; aucun point gardé n'y tombe.

**La taille d'une cascade** (`shade_map`, en points) est donnée aux matières par `Stock.tell_shade_map`, à l'ouverture et à chaque changement de réglage : un quart de la carte à quatre cascades (« élevé », « ultra »), une moitié, large et basse, à deux (« bas », « moyen »). La version mesurée la lisait dans `VIEWPORT_SIZE`. Le moteur 4.8 y met bien la part de la carte où la cascade se dessine, pas la taille de l'image (`_render_shadow_append`, `p_rect`), et les cartes d'ombre enregistrées le confirment : avec 1920 × 1080, 1 à 3 % de leurs points auraient basculé (calculé) ; il en change 0,012 % au plus. La mesure et ces cartes restent donc valables. Qui change la taille de la carte ou le nombre de cascades sans passer par `set_quality` doit appeler `tell_shade_map`.

**Passage de la trame** (`tree_pool.gd`, `_dress`). Une ombre sans trame doit la reprendre avant 70 m, sinon elle reste pleine au début de la bande. Les arbres sont revus par une file, à 2 ms par image : entre deux regards sur le même arbre, l'œil avance.

| Cas | Ce qui arrivait avec une marge fixe de 3 m |
|---|---|
| Course (7 m/s), « ultra » à 14 images/s | un demi-mètre par image : retard possible si un tour de file dure plus de six images. Un ou deux mètres dans la bande : 0,5 à 2 % de l'ombre en trop, invisible |
| Voyage (`travel`) et ouverture | rien : tout est posé derrière le rideau, la file entière d'un coup |
| Vol du menu de debug (25 à 120 m/s) | des dizaines de mètres : ombre pleine sur toute la bande. Aucun vol ailleurs dans le jeu |

La marge suit maintenant l'œil (`_margin`) : deux fois le chemin fait d'un regard à l'autre, ou depuis le dernier regard s'il est plus long, 3 m au moins. Et la file n'attend plus sans fin : pendant qu'un morceau se pose (jusqu'à 16 images), elle était arrêtée ; elle reprend dès que l'œil a fait le quart de la marge (`is_behind`), au prix de ses 2 ms au plus sur ces images-là. La marge seule ne suffisait pas : un arbre que la file ne visite pas ne change pas de matière. À l'arrêt et en marche, presque rien ne change. Plus vite, les arbres reprennent la trame plus tôt ; elle ne rejette rien avant 70 m, donc l'image est la même et seul un peu de gain se perd.

Simulation de la file (huit arbres par carré, aller et retour de 400 m, pire de trois départs), la plus lointaine des ombres sans trame ; la bande commence à 70 m :

| Pas de l'œil par image, carrés vus par image | Pause de 16 images toutes les | File arrêtée pendant la pause | File qui reprend (livré) |
|---|---|---|---|
| 0,11 m (6,6 m/s à 60 images/s), 8 | 200 images | 69,6 m | 68,6 m |
| 0,47 m (course à 14 images/s), 8 | 200 images | 74,5 m | 69,8 m |
| 0,47 m, 8 | 60 images | 74,6 m | 68,6 m |
| 0,47 m, 4 (file très en retard) | 60 images | 72,5 m | 66,9 m |
| 1,8 m (25 m/s), 8 | 200 images | 89,6 m | 69,4 m |
| 8,6 m (120 m/s), 8 | 200 images | aucune | aucune |

**Vu en jeu**, contrôle final en fenêtre (01/01/2027, course en épicéas et en forêt) : l'ombre sans trame la plus loin est à 68,7 m, aucune au-delà de 70 m sur 70 210 relevés en forêt.

## Ce que montrent les images

Trois prises, « ultra », temps arrêté, forêt `44544,21000` et plaine `24,23784`, jugées 9,5/10. Elles datent d'avant la correction de la normale ci-dessus, qui déplace l'ombre de quelques millimètres sur les arbres petits ou grands : cartes d'ombre à refaire avec elle.

- **Carte d'ombre**, première cascade : deux prises « avant » sont identiques point pour point. La matière seule : 0. L'ordre seul : 0. Le contour sans vent : 0,009 à 0,018 % des points. Avec le vent : 0,012 à 0,064 %. Le reste vient donc du contour seul.
- **Images** (œil, sol, cime, 25 m de haut) : l'écart avant/après reste celui de deux prises « avant », sauf quelques vues de la plaine, à peine au-dessus (4,2 % de points contre 3,6 %).
- **Marche de 90 pas** : même variation d'une image à l'autre (20,41 % avant, 20,45 % après).

**Version livrée** (`full`), jugée 9,5/10 : aucun défaut visible, les cartes d'ombre valent celles de `tight`. Bois d'épicéas, première cascade, soleil à 10° : 0,004 % des points changés contre `tight`, 0,041 % contre l'ombre d'avant ; les trois autres cascades : 0,001 % au plus.

L'**image** de `full` s'écarte pourtant de celle d'avant plus que deux témoins entre eux : 0,34 à 0,86 % des points au-delà de 16 niveaux (six vues), contre 0,003 à 0,115 % entre deux prises « avant ». `tight` et `edge`, dont les cartes d'ombre ne diffèrent que de 0,011 % des points au plus, s'écartent autant (0,28 à 0,97 %) : l'écart ne vient donc pas de l'ombre. Au contrôle final, chaque version dans son propre lancement et à la même phase du lissage, il disparaît en forêt et aux réglages « élevé », « moyen » et retour ; il ne reste que l'écart suivant.

**Un écart connu, dans la première cascade, sous de grands arbres.** En traversant les épicéas (soleil à 28°), à deux endroits du chemin, un tronc ou un jeune sapin proche est un peu plus clair en entier : 0,8 à 4,8 % des points, 7 niveaux au plus, toujours dans ce sens. Ce n'est ni la file des arbres ni l'habillage : l'écart tient au lieu, il est le même à l'aller et au retour, et d'un lancement à l'autre. Cause, lue dans le moteur et refaite par le calcul (pas en fenêtre) :

- La caméra du soleil se place à 20 m seulement (`directional_shadow_pancake_size`) devant ce que la cascade couvre. Les cimes plus proches du soleil sont ramenées à son plan proche, **coin par coin** (`gl_Position.z = 0.9999`). Une carte à cheval sur ce plan prend donc une profondeur qui dépend de ses coins ; un contour en a plus, il tombe plus près de la profondeur exacte.
- Le moteur divise ensuite la largeur du flou par la distance de la feuille à ce même plan (`1.0 - blocker_average`, `scene_forward_lights_inc.glsl`). Près du plan, un rien de profondeur change beaucoup le flou.
- Bois tiré au hasard, refait par le calcul, treize vues : le contour ne rend jamais une profondeur plus lointaine du soleil. La lumière ne change qu'à une vue, la plus chargée en cartes à cheval : +0,6 % en moyenne, 10,7 % des points changés, du côté de la valeur exacte. Avec 60 m au lieu de 20, l'écart est nul, à cette vue comme aux sept autres refaites.

Rien n'est corrigé ici : la découpe des feuilles est la même. **Le vrai défaut est plus ancien et vaut aussi pour `off`** : sous de grands arbres, quand toutes les feuilles qui cachent le soleil sont à ce plan, le flou calculé dépasse la carte et l'ombre proche se dissout. À traiter à part, en allongeant `directional_shadow_pancake_size` : l'ombre proche changera, il faut une image et une mesure.

## Comparer

`--leaf-shade=off` rend l'ombre d'avant : maillage simple, matière de la feuille visible, trame partout. Sans elle, ou avec `full`, l'ombre livrée ; toute autre valeur aussi, avec un avertissement au journal.

## Ce que cela coûte

- **Triangles d'ombre** : 8 par carte au lieu de 2. En forêt, la première version (6 par carte) ajoutait 1,8 M de triangles par image à 23,9 M ; celle-ci en ajoute donc environ 2,7 M (calculé). L'écorce ne change pas.
- **Mémoire** : 13,5 Mo de maillages d'ombre pour les 62 rangs.
- **Chargement** : la version vue en fenêtre ajoutait 1,2 à 1,6 s (`trees ready`, une prise chacune). `surface_get_arrays` relisait les 62 maillages simples depuis la carte graphique, sur le fil principal : six relectures par maillage, 372 en tout, et chacune arrête la carte (`RenderingDevice::buffer_get_data`, moteur 4.8). Les tableaux sont maintenant gardés à la naissance du maillage (`Species.mesh`, `kept`) et remis tels que le moteur les aurait rendus (`Shades.as_read`) : les maillages d'ombre sont les mêmes à l'octet près. Ils se taillent sur les fils libres pendant que les essences suivantes poussent, soit 1 à 2 s de travail réparti (sans affichage). En fenêtre, bois d'épicéas, « élevé », une prise chacune : `trees ready` 6,9 s sans le lot, 7,6 s avec, dont 85 ms retenues sur le fil principal. Au contrôle final, sur la tête de la branche : épicéas 6,6 à 6,7 s sans le lot, 7,3 à 7,9 s avec ; aux réglages, 7,1 et 7,6 s sans, 7,4 et 7,1 s avec. **Surcoût : de rien à 1 s environ**, machine partagée, dont 137 à 163 ms retenues sur le fil principal. Le journal dit ce que le lot retient sur le fil principal : `TREE SHADES: 62 meshes, loading held up … ms` ; il ne voit pas ce que ces fils prennent aux autres, seul `trees ready` avec et sans `--leaf-shade=off` le dit.

## Les arrêts nets du 31/12/2026

Le jeu s'est arrêté net deux fois au banc de `dir-technique` avec la copie de la première version (20 h 01 ombre neuve, 20 h 28 `--leaf-shade=off`). **Ce lot n'est pas en cause** : le chargement des arbres en boucle, sur tous les cœurs, s'arrête aussi sans lui (1 fois sur 120 ; 2 sur 150 avec), au même endroit du moteur. C'est un défaut de Godot sur les calculs GDScript sans type dans les fils : `docs/technique/gdscript-et-fils.md`. Pas prouvé pour les deux arrêts du banc, qui n'ont laissé aucun rapport.

## Écarté

- **Cœur plein** (une surface sans découpe là où la feuille est pleine, dessinée d'abord) : les cartes du maillage simple montrent des branches entières, où les feuilles sont petites. Une fois retirés les 4 points de bord, il reste 1 à 2 % de carte pleine pour le hêtre, le chêne, le chêne vert et l'épicéa, 0 % pour les pins, 7 % pour le genévrier, 13 à 19 % pour le bouleau et la petite feuille ovale. Trop peu pour cacher quoi que ce soit.
- **L'opacité seule dans une image à part** (un canal au lieu de quatre) : 0,13 ms de moins pour 21 Mo de mémoire vidéo. Retirée.
- **Une ombre sans découpe** (la feuille en triangles pleins) : 97 à 144 triangles par carte de hêtre ou de chêne pour suivre la tache à un point d'ombre près dans la troisième cascade, environ 27 millions pour la forêt. Calculé, pas essayé.
- **Réduire la portée, le nombre de cascades ou la carte** : mesuré par `dir-technique`, plus cher ou visible (`docs/studio/perf.md`).

Le moteur (4.8, `scene_forward_clustered.glsl`) exécute tout `fragment()` dans la passe d'ombre, puis le rejet de `ALPHA_SCISSOR`. Ce qui ne sert ni à `ALPHA` ni à un `discard` doit être retiré par le pilote : lu, pas vérifié dans le code compilé.
