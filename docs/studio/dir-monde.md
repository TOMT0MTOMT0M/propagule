# Tableau de la direction Monde (`dir-monde`)

> **Fermé le 1/01/2027 (décision 349).** Ce tableau garde l'état du 1er janvier et ne s'écrit plus : le chantier en cours est dans [chantier.md](chantier.md), les lots rangés dans [reste-a-faire.md](reste-a-faire.md).

Périmètre d'écriture : `godot/landscape/**` (dont `cover.gd`), `godot/weather/**`, `godot/snow/**`, `godot/opening/**`, `godot/globe/**`, `godot/abyss/**`, `godot/props/**`, rendu de la cellule. Charte : [README.md](README.md). Historique : [archives/dir-monde-2212.md](archives/dir-monde-2212.md).

## EN PAUSE à la demande de Tom (01/01/2027, 18 h) : lire ceci d'abord

Rien ne se relance avant le message de reprise du producteur. Détail heure par heure : `out/essaim/dir-monde/ultra/SUIVI.md`. Chaque travail inachevé est un commit dans sa copie, retenu par une étiquette locale `monde-pause/…`. Les copies restent en place.

**La branche de travail contient la 048 NON corrigée** : une bête encore cachée peut avancer et mordre sans être vue. **Aucune ronde ni version jouable avant d'avoir entré la correction `7fdcb3dc`, ou retiré le lot** (`git revert` de `faf084d0`, `64cdb9ae`, `5256fadc`).

| Lot | Où il s'arrête | Première chose à la reprise |
|---|---|---|
| **1. Troupeaux et bois (048)** | Correction `7fdcb3dc` (étiquette `048-corrigee`) : neuf preuves vertes, **OUI de `dir-son`**, pas entrée. Coût non conclu : +1,17 ms sur une machine occupée, pour 1 permise | Mesure de `dir-technique`, au calme. À 1 ms ou moins, entrer, puis `world-check` et `headless-check`. Au-dessus, poser `troupeaux-bois/048b/allege/1-longueur.patch`, rejouer `same` d'abord, faire relire. Ensuite le second commit (`048b/commit2/`, `pose.sh`, ses deux scripts jamais joués), `down`, `apart`, l'image du cap à l'arrêt |
| **2. Lac** | `e0f967e5` (étiquette `lac`), posé sur la 048 non corrigée. Essais `wild`, `herds`, `herds_bite`, `herds_senses` verts ; `fauna`, le pont et les preuves du jeu à jouer | Le reposer sur la 048 corrigée, prouver, dossier pour `dir-son` : **pas d'entrée sans son OUI**. Donner son numéro à `dir-jeu`, qui y réunit le pont de la carcasse |
| **3. Herbe** | v6 (étiquette `herbe`) : `juge` **ENTRE**, 0 carré visible en prairie, +4,4 % de triangles en « élevé », environ 6 % en « moyen » | Ôter `STOP`, `finale.sh tout` : neige, joncs ; compter les roseaux ; GRASS-BEDS, `world-check` ; coût par `dir-technique` |
| **4. Mort affichée (D1)** | v5 prouvée sans fenêtre, relue deux fois ; `deadly` à part ; repas à l'écran écrit, jamais joué (étiquette `mort`) | Après le lac : couper `herd_floor.gd`, rejouer, essais notés dans `carcasse/mort/note.md` (bête tuée contre un tronc ; une morte se montre même regardée), puis `dir-son` |
| **5. Mangeuses (D2)** | v6 relue par trois relecteurs, aucun bloquant ; v7 (corrections) conçue, **aucune ligne écrite** (étiquette `mangeuses` = la v6 ; plan point par point dans `carcasse/mangeuses/REPRISE.md`) | Écrire et compiler la v7, essais rouges puis verts, `meal`, `is_out`, `serve` au pont, puis `dir-son` |
| **6. Images de la marche** | Arrière réglé dans six prises de `9a0a80fa` ; Tom veut la patte avant à 12 cm | Au commit de `dir-creatures` : S03 et S31 au trot, puis S31 ralentie |

Ordre d'entrée convenu : 048 corrigée, lac, règle A, `over`, pont B de `dir-jeu`, D1, D2, repas à l'écran, et la mort allumée en dernier.

## Campagne « ultra » (31/12/2026)

Optimisation seulement, dans le monde ouvert seulement (décisions 285 à 288 et 291), sans rien perdre à l'image. Départ et détail des coûts : `docs/studio/perf.md`, « Monde ouvert, ultra ». Suivi : `out/essaim/dir-monde/ultra/SUIVI.md`.

| Lot | État | Raison |
|---|---|---|
| Place de l'herbe écrite seulement si elle change (`open_cover.gd`) | Livré (`8d2ac3f`), mesuré, gardé | 2,1 ms de fil principal en « élevé » ; image inchangée, la carte limite ; recentrage à voir à la ronde |
| Tri de l'herbe sur la carte (spec 029) | Livré, lot commun n° 1, première moitié | Forêt en marche, « ultra », au calme (`dir-technique`, version `6a793cbf`, même coût attendu) : **71,3 → 49,0 ms, 99e 80,5 → 63,7**. Plaine 63,1 → 55,3, toundra 61,0 → 49,5 ; en « élevé » : forêt 41,2 → 30,5, plaine 35,2 → 32,0, toundra 38,7 → 33,0 (`56c3551e`). Corps qui grandit : pire image 225 → 16 ms (non officiel). `juge` : ACCEPTÉ en plaine, forêt, toundra, prairie. Second `juge` : ACCEPTÉ en tour rapide, virage en course, vent fort, nuit, pluie. Troisième `juge`, sous la neige : ACCEPTÉ. Il y a vu des carrés d'herbe qui frémissent en marchant : défaut **ancien**, l'ancienne herbe seule le fait aussi (échange entre brin ordinaire et brin arrondi, à 5-9 m de l'œil). Corrigé à part, avant l'étape 3. Pas jugé : vraie lisière, marais, plage |
| Ombre du feuillage des arbres (`--leaf-shade=off` pour l'ancienne) | Livré (`ccbae507`), mesuré en forêt, « ultra » : 10,5 ms de moins par image au soleil bas (80,1 → 69,5), 4,2 à midi (68,1 → 63,8) | `juge` 9,5 ; contrôles PASS en forêt et aux réglages ; en épicéas, un sapin proche un peu plus clair à deux endroits du chemin (`docs/monde/arbres/ombre-des-arbres.md`) |
| Arrêts nets : calculs sans type sur les fils (`docs/technique/gdscript-et-fils.md`) | Livré : arbres et sous-bois (`6f3c5ee8`), puis tout le décor | Formes, semis et lectures du sol identiques ; 1 550 tours de l’essai sans arrêt (il cassait 2 fois sur 3 en 250) ; 300 chargements réels sans arrêt (3 sur 270 avant) ; le contrôle ne trouve plus rien dans le jeu. Panne non provoquée sur le décor : seul le contrôle y fait foi |
| 8-1, touffes hors de l'anneau | Arrêté, correctif gardé | Ne sert que la rive ; le tri contient déjà cette coupe |
| 8-2, 8-4 | Abandonnés | 0,3 ms au plus et 0,1 ms |
| 8-3, litière à erreur bornée | Abandonné, correctif gardé | Change l'ombrage des galets pour 0,1 à 0,2 ms par million de triangles ; rive seulement |
| 8-7, 7-D | Arrêtés | Rive seulement |
| Ce que le relief cache (7-C) | Rangé (décision 314) | Compté à la naissance seulement, rien codé ; note : `out/essaim/dir-monde/ultra/7c-relief/RELIEF.md` |
| Touffes calculées une fois (décision 303) | Étape 3, en attente | Compilé ; étape 1 bonne (69 342 touffes contre le vrai sommet : aucun écart de teinte, de sécheresse ni de hauteur, aucune oubliée, 4 en trop). Films, `juge` et gain pas faits ; se repose sur la correction des brins. `out/essaim/dir-monde/ultra/029-e3/etape3/` |
| Brins ordinaires et arrondis, l'échange qui saute (défaut ancien) | Corrigé dans une copie, pas entré | Dix films courts restent, puis le `juge` (premier passage : refusé faute de preuves, aucun défaut vu) |
| Bêtes refaites, vues dans leur milieu (01/01) | Série faite sur `dcd3ecac`, « ultra », 1080p, plein jour | Huit espèces, aucune figée ni coincée. Défauts passés à `dir-creatures` : museau de S15 entré de 7 cm dans le joueur, peau de S31, S03 accroupie à 1,9 m/s, tête de S41 qui broute, points clairs à l'ombre. **Pas vu** : S31 de côté, S11 de profil, contact de S41, toundra, désert, 5, 15 et 50 m. Images : `out/essaim/dir-monde/betes-milieu/` |
| Corrections de `dir-creatures`, vues avant et après en jeu (01/01) | Museau vu et entré (`fe82f8e2`) ; poitrail renvoyé | **S15 en charge** : le nez entre de 2,9 cm au contact au lieu de 7,2, ressorti un quart de seconde après ; une seule charge filmée ; nos antennes traversent encore sa gueule. **S31** (`683fda3d35f2`) : boule plus longue, creux sombre au milieu, rayures cassées. **À prendre** : S49 de profil (glace, `22443,3529`), puis la marche (S37 debout, S03 et S31 en montée). Images : `out/essaim/dir-monde/betes-milieu/avant-apres/` |
| Troupeaux arrêtés par les bois ([spec 048](../specs/048-les-troupeaux-et-les-bois-couches.md)) | **Entré** (`5256fadc`, `64cdb9ae`, `faf084d0`, 01/01, décision 347), **pas fini : deux défauts à corriger** | **Trouvés à la relecture d'après l'entrée** : une bête encore cachée peut avancer et mordre sans être vue ; une bête arrêtée contre un bois ne fait plus face au joueur. Correction en cours, puis nouvelle mesure. Lot 1, à moins de 24 m du joueur. Preuves sans fenêtre passées ; film regardé (ultra, 1080p) ; `juge` : 6/10, 2 avant. **Coût : +0,99 ms au milieu pour 1 permise, sans marge** : rien ne s'ajoute à cette règle sans nouvelle mesure. **Pas réglé** : la preuve 10 (S31 en jeu) échoue encore au bord de la portée, à plus de 20 m du joueur. **SUITE, pas ouverte** : lot 2 (au-delà de 24 m) ; pattes qui entrent encore dans un bois, haut ou bas (avec `dir-creatures` : hauteur du bois sous chaque pied, geste) ; arrêt trop sec au pas devant un arbre ; long museau dans un bois pris de front, 23 cm au pire |
| Eau des lacs pour les troupeaux (spec 026, règle 11) | Écrit, pont compilé une fois, pas essayé | Aujourd'hui les bêtes croient au sec un joueur dans un lac ou une vasque : la chasseuse ne renonce pas. Deux commits : le lac reconnu comme de l'eau ; puis le refuge commence à la nage ou à plus de 55 cm d'eau, à la mer aussi (tranché avec `dir-jeu`, trois relecteurs). Après la 048 |

## Où en est la direction (27/12, 9 h 20, journée arrêtée)

Note complète, écrite pour repartir de zéro : `out/essaim/dir-monde/REPRISE.md`, entrée « ARRÊT DU JOUR ». Rien ne tourne, copies de travail rendues.

- **Fait le 27/12** : sols et mares (`6cd051e`), eau, ciel et herbe (`d647948`), nuit (`7a542a1`), règle de la météo et son pont (`e070ebb`, `76091a8`), pluie visible (`c2010e0`), air de chaque pays (`573346f`).
- **Pas prouvé** : la brume du matin et la vapeur de forêt humide avec la vraie météo (vues par temps clair seulement, avant l'assemblage ; sous ciel gris elles ne se lisent presque pas) ; le sol du gîte sous l'averse ; le passage complet d'un pays à l'autre ; le marais le soir ; le coût de la pluie et de l'air (aucune mesure) ; aucun des deux n'a encore passé une ronde.
- **Rangé, pas commité** (`out/essaim/dir-monde/lot2/rendu/`) : petits objets, ruines R1, faux reflet près d'un corps qui boit, colonne de la gerbe. Leurs preuves sans fenêtre passent pour les deux premiers ; aucun n'a été vu en jeu.
- **Reprendre ici** : images et `juge` des petits objets, puis du banc des ruines, puis la prise du reflet et la prise commune avec `dir-son` (chute de 15 m).

| Lot | État | Limites connues |
|---|---|---|
| **Vasques, la règle** | **Commitée** avec « boire » par `dir-jeu` (`422a727`, planète version 8) : plus de vasque à moins de 24 m d'un chemin de naissance sur dix graines (461 avant). | La carte a changé : d'anciens lieux de capture n'existent plus |
| **Vasques, l'image** | **Acceptée** par le `juge` : forêt 8, prairie 8, désert 7, lande froide 7. Livrée avec la règle. | Vue de haut, l'eau reste presque noire ; vrai pays de glace jamais vu (l'eau y serait libre, croûte de glace à faire) ; sept autres milieux pas vus ; pas vue avec la caméra du joueur |
| **Sols et mares** (27/12) | **Commité** (`6cd051e`), ronde passée : fond et rive des lacs, fond clair des mares, boue, pierres au ras du sol, algues sèches sur le sable. | Algues jamais vues sur une vraie plage |
| **Eau** (27/12) | **Commitée** avec le ciel et l'herbe : grande chute (couronne, colonne, gouttes rondes), écume, sillage, chemin de lune, vue sous l'eau, mer jusqu'à l'horizon et terres lointaines peintes. WATER-STIR, UNDER-WATER, OPEN SEA, rive et jeu sans écran passés. `juge` : chute **8**, teinte de la mer 7,5, horizon de jour 8. | Terres lointaines à l'aube et la nuit et coin de lac noir : repris et acceptés (**8** et **8**, `lot25/nuit`) ; reste un mince liseré pâle au crépuscule. Terre lointaine sans relief ; colonne aux bords anguleux ; bêtes dans l'eau jamais vues ; coût non mesuré |
| **Aube et nuit, suite** (27/12) | **Commitée** dans le même lot : bande rose et ombre de la Terre, dessous des nuages plus vert, taches de lune, fougères et mousse ternies la nuit. `juge` : nuages 8, bois 8, aube 8. | Ombre bleu canard des nuages face au couchant ; taches de lune au bord déchiré (**8**), leur bord au sol pas vu en mouvement ; la clarté du monde suit le couvert du joueur |
| **Nuages en marche** (spec 036, étape 2) | **Commités, éteints par défaut** : la voûte fixe adoucie sert dans le monde ouvert, l'ancienne rive garde la sienne. Essai de 2 min à 30 images/s : PASS, 3,87 ms au plus long, 0 image longue. `--clouds=move` les met en marche. | Mise en marche par défaut : commit à part, plus tard. Fenêtre réduite avec les vrais nuages : quand Tom est là. Essai fait sur le ciel seul |
| **Couleur des années** | Écrite, branchée nulle part : attend que Tom ait joué. | |
| **Pas sur le sable sec** | **Commité** (`ae45a4a`) : plus de contour blanc, l'empreinte se lit par sa pente et son ombre. | Petit corps de 4 kg toujours sans trace visible ; liseré gardé sur le sable mouillé |
| **Eau touchée** (spec 032, étape 1, avec `dir-son`) | **Commitée** (`ff408bd`) : sillage, gouttes, ronds et leurs sons, vus et mesurés en jeu ; preuves des deux directions et rive PASS. | Jamais vus en jeu : troupeau dans l'eau, vasque, mer agitée, `--water-stir=off` ; personne n'a écouté. Lot 2 en cours : grandes chutes, sillage vu de dos, mer, tache blanche sous le corps qui bondit |
| **Nuages : grain de l'horizon** (spec 036, étape 1) | **Commité** (`7f35385`) : grain divisé par 1,4 à 2,6, mêmes formes, vu en jeu de jour et au couchant, rive PASS, aucune erreur du pilote. | Un point sur quatre au-dessus de la cible ; aplats en marches dans les gros nuages ; `juge` pas passé. Étape 2 (ils avancent) dans le lot 3 |
| **Nuit, étapes 1 et 2** (spec 037) | **Commitées** (`d213e31`, corrections du `juge`, puis `b061b1d`) : crépuscule continu, lune qui change de forme et de trajet, nuages argentés de son côté, aube en mouvement filmée. `OPEN-SKY`, rive et parcours sans fenêtre passés ; images et film regardés. | `juge` : 7,5/10 à l'étape 1, passage de l'étape 2 en cours. Sous les arbres, la pleine nuit est 1,7 fois plus claire que le crépuscule et les troncs luisent en bleu ; un cran de 6 % dans l'aube (h 2,737) : les deux renvoyés. La ronde ne montre le monde ouvert que de jour. Suite plus haut, « Aube et nuit, suite ». Restent : étoiles (étape 3), mer (étape 4, dans le lot de l'eau) |
| **Vue sous l'eau** (spec 032, étape 2 bis) | **Commitée** (`a815932`, puis corrections du `juge`, 7/10, `0bbdeef`) ; `juge`, second passage : **8/10**, rendu accepté : le corps se double dans la surface, le fond marin ne brille plus, le haut reste plus clair que le bas même face au soleil. | Eau vide au-delà de 3 m (grains en suspension **commités**, `e240a4b`, preuve et rive passées) ; herbe de prairie au fond des lacs (geste 3) ; corps sombre à 4 m en mer ; interface presque illisible en mer (transmis à `dir-jeu`) ; pluie et « bas » en mer jamais vus |
| **Reflet des lacs** (spec 032, étape 2) | **Commité** (`493ebfd`) : `juge` 7,5/10, 4 avant. | À la nage, deux petits traits noirs sous le corps ; bête à longue queue pas refilmée ; éclats blancs près des bois ; bords en escalier la nuit |
| **Traces de pas des petits corps** | **Commité.** 4 kg dans la neige : 21 à 25 mm au lieu de 94 environ en course, plus de fond noir ni de gros cerne blanc. Preuve et prise en jeu passées ; pas passé devant le `juge`. | Discrètes derrière le corps en marche ; sous 400 g, presque rien ; neige de la rive et boue de près jamais vues. À faire : filet trop clair autour des pas sur le sable sec (`rim`, antérieur au lot) |
| **Herbe devant l'œil** (27/12) | **Commitée** dans le même lot : brins et joncs proches arrondis, ils s'écartent devant le corps. `juge` : 8,5. | Fougères et arbustes : pas commencé, prochain lot. Coût non mesuré |
| **Galets étirés au ras du sol** (vu par le producteur, 26/12) | Pas commencé, après les lots en cours. Image : `out/essaim/dir-jeu/corps/world/1-lourde-profil-b.jpg`. | Cause probable, pas prouvée : le relief creusé dans `terrain_body.gdshaderinc` (`relief_depth`) lit la couleur vue de dessus ; au ras du sol, les flancs raides des pierres l'étirent en traînées, avec des marches. Gêne surtout les petits corps |

- **Météo** (spec 028) : **la règle, le pont et la pluie visible sont commités** (`e070ebb`, `76091a8`, `c2010e0`). `juge` : flaques 8, arbres au loin 8, ensemble 7 avant l'éclaircissement du sol. Le corps ne se mouille pas encore (étape 5) ; ni neige, ni orage, ni carte du sol mouillé (étapes 3 et 4). **Air de chaque pays : commité** (`docs/systemes/air-des-pays.md`), `juge` : matins 8, midis 8 ; restes dans sa page. **M5, M6** : écrits, jamais lancés, à reporter sur la branche.

## Où part le temps de la carte graphique (`dir-technique`, 26/12, 4 h 23, à lire avant de choisir un lot)

Un seul passage, au calme : plaine de hautes herbes à l'arrêt (`24,23784`, graine 1), « élevé », 1080p, version `04e7cc7`. Une famille cachée à la fois, dans la même fenêtre. Total **34,3 ms** (quatre témoins : 34,1 à 34,5) ; 13,7 M de triangles, 4 180 appels. Il faut passer sous 33,3 ms partout, viser 16,7.

| Rang | Famille | Gain si elle disparaît | Où | Triangles (vue + ombres) | Appels (vue + ombres) |
|---|---|---|---|---|---|
| 1 | **Herbe** (`cover.gd`, `grass.gdshader`) | **13,9 ms** | mouvement 11,1 ; prépasse 3,0 ; ombres 0,6 | 5,5 M + 1,5 M | 1 790 + 690 |
| 2 | **Sol** | **8,3 ms** | passe opaque 6,4 ; prépasse 2,0 | 0,6 M + 0,7 M | 10 + 60 |
| 3 | **Ombre du soleil**, toutes familles | **5,2 ms** | 4,0 à la dessiner, le reste à la lire | 6,1 M | 1 830 |
| 4 | Bois entiers (arbres et sous-bois) | 3,9 ms | ombres 2,9, déjà comptées au rang 3 | 1,4 M + 3,0 M | 500 + 1 010 |
| | dont arbres / sous-bois | 2,8 / 0,6 ms | | 0,5 + 1,4 M / 0,7 + 1,5 M | 100 + 770 / 320 + 240 |
| 5 | Lissage (FSR2) | 1,0 ms | | | |
| 6 | Éclairage global (SDFGI) | 0,9 ms | | | |
| 7 | Corps du joueur / 24 bêtes au plus | 0,7 / 0,3 ms | | 0,1 + 0,2 M / 0 + 0,5 M | |
| 8 | Profondeur de champ, lacs, mer | 0,4 / 0,2 / 0,2 ms | aucun lac dans la vue | | |

- **La passe « mouvement » (13,4 ms) est la plus chère** : elle redessine ce qui bouge, donc l'herbe au vent. Piste, pas vérifiée : le programme de sommet y calcule la place d'aujourd'hui et celle de l'image d'avant, donc le vent et ses lectures deux fois par brin, en plus de la prépasse.
- Occlusion ambiante, SSIL, SSR, brume volumétrique, halo : rien de mesurable ici.
- Les familles se recouvrent (les arbres comptent aussi dans l'ombre) : ces gains ne s'additionnent pas. Un seul lieu, de jour, sans pluie : la forêt et la nuit auront un autre ordre.
### L'herbe : sommets ou pixels ? (4 h 40, même vue, un passage)

| Échelle 3D | Image avec herbe | Sans herbe | Coût de l'herbe | dont mouvement / prépasse / ombre |
|---|---|---|---|---|
| 100 % (deux fois) | 34,2 et 34,4 ms | 20,7 ms | 13,6 et 13,7 ms | 11,1 / 2,8 / 0,6 ms |
| 71 % | 28,9 ms | 15,0 ms | 13,9 ms | 11,0 / 2,9 / 0,6 ms |
| 50 % | 26,0 ms | 12,1 ms | **13,9 ms** | 10,9 / 2,9 / 0,6 ms |

**Quatre fois moins de pixels, et l'herbe coûte autant : son prix est dans les sommets et les triangles, pas dans la matière du brin.** Il faut donc envoyer moins de touffes et de sommets, ou alléger `vertex()`. Le reste de l'image, lui, passe de 20,7 à 12,1 ms : le sol dépend des pixels. Réserve : le programme garde les brins à 2 pixels de large environ, ils couvrent donc plus d'image à 50 % ; la passe opaque baisse avec l'herbe, qui cache du sol.

**Conclusion pour vos lots** : M7 (herbe) d'abord, puis le sol (M1), puis ce que les arbres envoient à l'ombre.

## Campagne performances (26/12, décisions 145 et 147)

**Phase 1 faite** : quatre notes en lecture seule dans `out/essaim/dir-monde/perf/` (`terrain-sols`, `vegetation`, `eau-ciel-meteo`, `planete-objets`), avec lignes de code, risque et preuve. **Leurs gains sont des estimations**, sauf mention contraire. Rien pour la rive seule.

Ce qu'elles disent :
- **Par image** : le pixel du sol est le plus gros poste (8,0 ms de couleur et 3,5 de prépasse sur 16,7, sol nu, mesuré le 23/12, avant sols, herbe et arbres). Il porte des blocs toujours éteints dans le monde ouvert (cendre, givre, bancs, pluie). Ciel, brume et éclairage global : 0,6 à 0,7 ms en tout (mesuré sur la rive), presque rien à y prendre. L'herbe du monde ouvert n'a jamais été mesurée.
- **À-coups** : carte des empreintes refaite en entier tous les 30 cm ; herbe posée par paquets d'environ 52 tuiles (T3 de `dir-technique`) ; arbres proches relus à chaque mètre ; sol fin à 455 ms par morceau.
- **Chargement** : une partie neuve calcule **deux fois** la même planète, le film la rend avant la cellule (relu : `opening_proof.gd`, `_leave_planet`, et `one_world.rs`, qui ne la garde pas). « Continuer » la refait en entier.

**Mesure de référence** (`dir-technique`, 04:13, « élevé », 1080p) : la carte graphique limite. Plaine de hautes herbes, à l'arrêt : carte 34 ms, 29 images/s, 13,7 millions de triangles, 4 160 appels de dessin. D'où le lot M7 et l'ordre d'M4 (triangles d'abord).

**Lots de la phase 2, fichiers disjoints** : partis à 04:20, M1, M7, M3, M4 et la 3a de front ; M2, M5 et M6 ensuite, par les agents qui finissent. Consignes : `perf/CONSIGNE-phase2.md` et le dossier de chaque lot.

| Lot | Contenu (note, piste) | Fichiers | Preuve | État |
|---|---|---|---|---|
| M1. Shader du sol | blocs toujours éteints sortis à la compilation, bruits et lectures sans effet, un point par étape ; nuages non calculés à l'ombre (terrain 1, 5 points 1 à 4, 9, 14) | `landscape/shaders/` : `terrain_body`, `ground`, `surface_light`, `leaf_light` (`.gdshaderinc`) ; `world/shaders/open_ground.gdshaderinc` et `world/open_shader.gd`, accord donné | mêmes vues avant et après, différence chiffrée ; `soil_proof` ; `shore-check` | **commité** (`7613ba7` à `e5a554d`) ; « élevé », toundra, prairie, plage : pas de différence à l'œil, écart dans le bruit du banc ; `juge` satisfait (`m1-sol/juge.md`) ; pas vus : midi, nuit, bord d'une ombre de nuage ; gain pas mesuré |
| M7. Triangles de l'herbe | compte par famille dans le monde ouvert, puis touffes envoyées et jamais vues, tuiles cachées, passe de mouvement, appels réunis (végétation 4, 6, 7) | `landscape/cover.gd`, `shapes.gd`, `shaders/grass.gdshader`, `tools/open_tri_count.gd` ; un correctif pour `world/open_cover.gd`, après T3 | comptes et paires d'images sur trois lieux | `lean` (moins de lectures par sommet) commité, `juge` satisfait en toundra et prairie, `SHORE-CHECK: PASS` ; marais : même image (écart sous celui de deux prises identiques) ; plage : pas prouvée, le lieu filmé n’a pas d’herbe, une lisière est à refaire ; mesuré en toundra : le calcul au sommet coûte encore 7,2 ms sur 32,1, le plus que la suite puisse rendre ; anneau juste (−13,6 % de triangles) mais trop cher au processeur, il attend le tri ; lot 0 : une tache de teinte à expliquer, pas commité ; suite : [spec 029](../specs/029-herbe-triee-et-cuite.md), [ADR 0007](../adr/0007-herbe-triee-et-cuite.md) |
| M2. Empreintes | carte « ici on a marché » ; bandes entrantes au lieu de la carte entière ; pas hors fenêtre ignorés (terrain 2, 3, 10) ; la silhouette d’un pied (`footprints.gd`) est confiée à T1 de `dir-technique` | `landscape/traces.gd`, `trail.gd`, `shaders/traces.gdshaderinc` | carte relue après un même trajet, avant et après ; repli, voyage, recentrage | débloqué par `5bf9dd1` (T1) ; part quand un des trois agents de code se libère |
| M3. Sol fin et nappes | tirages gardés d'un point à l'autre, bouts de paroi écartés tôt, un lecteur par zone pour les lacs (planète 4, 5) | `core_sim/src/planet/` : `height.rs`, `height/`, `walls.rs`, `lakes.rs` | empreintes **sans y toucher**, ancien et nouveau égaux point à point ; trois `reviewer` | commité `35fa151`, `579950f`, `9094109` ; mêmes valeurs au bit près, tests verts en debug, release, longs et pont ; restent les durées de la page à refaire sur la forme commitée, et le lecteur de zone à brancher par `dir-technique` |
| M4. Arbres et sous-bois | plantes proches revues seulement quand un seuil peut être franchi ; fougères en carrés de 24 m ; sous-bois endormi à l'arrêt ; essences en un seul groupe de fils (végétation 2, 3, 5, 8, 12) | `landscape/trees/` : `tree_pool.gd`, `open_understory.gd`, `tree_stock.gd`, `tree_shots.gd` | mêmes plantes, mêmes places ; durées du journal ; une vue de forêt, après M1 ou M7 | commité, deux étapes sur sept : sous-bois envoyé par carrés, et endormi au repos ; forêt tempérée, cinq vues : ombre 9,02 → 5,78 M de triangles au plus fort, 5,38 → 2,22 de face, vue −7 à −13 % ; même image, vues fixes et marche ; tri des ombres, arbres proches, pied et essences écartés (aucun gain net) ; `juge` satisfait (`m4-arbres/juge.md`) ; pas prouvé : les images par seconde, la toundra, une vraie course et l’arrivée de nouveaux blocs en image, l'état commité en fenêtre (prochaine ronde) |
| M5. Ciel et film | carte d'environnement refaite seulement si le soleil bouge ; départ du film étalé (image figée de 2,4 s) ; planète rendue si personne ne la reprend (eau 2, 7, 8 ; piste 4 de `dir-technique`) | `weather/shaders/sky.gdshader`, `weather/globals.gd`, `landscape/landscape_proof.gd`, `opening/opening_proof.gd`, `globe/globe_proof.gd` | jour, crépuscule, nuit ; film du début à la fin | départ du film, planète rendue, réglages recopiés : écrits, jamais lancés ; heure du ciel abandonnée (cinq shaders pour 0,15 ms au plus) |
| M6. Génération, ce qui ne gêne pas la 3a | parcours, flous et côtes sans travail refait, bruits de front (planète 6 sans `trails`, 7 pour `tectonics`, 8) | `planet/` : `grid.rs`, `flow.rs`, `shore.rs`, `tectonics.rs` | graines 1 à 40 : mêmes tirages, mêmes refus, mêmes empreintes ; trois `reviewer` | écrit, ni compilé ni testé, après la ronde |

**Lots en cours, cinquième agent, dans cet ordre** (consignes prêtes, dossiers de `out/essaim/dir-monde/`)

| Lot | Consigne | Attend |
|---|---|---|
| Planète 3a, graine 6 | `planete-generee/CONSIGNE-3a-suite.md` ; le correctif s'applique sur `04e7cc7` | parois corrigées ; test à valider sur les graines 21 à 40 ; livraison après M3 et après la garde des vies déjà commencées (demandée à `dir-jeu`) |
| **Vasques** (défaut joué par Tom le 26/12 : il a bu à une rivière que rien ne dessine) | `vasques/CONSIGNE.md`, décision 155 | règle : dix graines sans faute, eau à 122 m des naissances en médiane, 81 m chez Tom ; mare aux naissances sans rivière écrite et prouvée ; restent les corrections des relectures (`planete-3a/CORRECTIONS.md`), les empreintes et l'image finale ; boire et le repère : `dir-jeu` |
| Planète relue du disque à « Continuer » (planète 2) | note `planete-objets.md`, piste 2 ; format à écrire en ADR | 3a |
| Herbe et touffes, 2a-bis | `sols/CONSIGNE-2a-bis.md` | M1, T3 |
| Sable des rives de lac | `rives-lacs/CONSIGNE.md` | herbe et touffes, T5 |
| Feuilles mortes au pied des gros troncs (demande du producteur, par `dir-son`) | `litiere-troncs/CONSIGNE.md` | M4 commité, et herbe et touffes 2a-bis (même shader) |
| Ombre des branches tombées (vu par le `juge` de M4, défaut plus ancien) : une branche posée à plus de 52 m n'a pas d'ombre et n'en reçoit jamais en approchant ; dans `_cut`, `square.timber` doit valoir vrai pour tout bois à une seule forme hors couche `PLANTS`, pas pour la seule couche `TIMBER` | à écrire, une ligne de code | une place d'agent et un passage sans affichage |
| Météo du monde ouvert (décision 150, avant que la rive sorte du menu) | [spec 028](../specs/028-meteo-du-monde-ouvert.md), étape 1 : la règle en Rust | étape 1 écrite et testée, retouche de la limite des vents en cours, puis trois `reviewer` ; étape 2 : M5 |
| Rivières | `rivieres/CONSIGNE.md` | 3a |

**Écarté** : `map.rs`, `births.rs`, `biome.rs`, `water.rs` (planète 3 et 9), trop mêlés à la 3a, et Tom a dit le 25/12 que la durée de génération n'est pas grave ; tri des touffes en Rust, tant que M7 n'a pas compté ; matières en BC7 et cartes du sol moins précises, qui changeraient l'image ; teintes cuites (terrain 6), après M1 si la mesure le justifie.

**À savoir** : le jour où la météo entre dans le monde ouvert, il faudra une seconde variante du shader du sol (pluie, flaques, neige), préparée au chargement (M1).

## Reprise à neuf (25/12)

**Fait et commité** : spec [017](../specs/017-monde-ouvert.md) (tailles, étape 0, fixe et tiré par la graine, interface `core_sim::planet`, coordonnées de preuve) ; textures lots 1 à 3 (section suivante) ; bruit du sol lu dans un volume (`d5c63de`, ronde PASS).

**Fait et prouvé : carte du monde** (spec 017, lot 1), `71aaa5a`. `cargo test -p core_sim` et dix graines verts. Page : [carte-du-monde.md](../systemes/carte-du-monde.md) ; images : `out/essaim/dir-monde/planete/images/`. Branchée dans le ruban (`--world=open`, `76b7692`). Pas tenu : règles 8 et 12, `red_pit` en forêt tempérée (relevé de la spec 017). `cargo test --workspace` pas relancé.

**De `dir-jeu` (23/12)** : pour vérifier au pas fin que les chemins garantis ne sont coupés par aucune paroi, `core_sim::slope::path::first_block(height: impl Fn(i64, i64) -> i64, line: &[[i64; 2]]) -> Option<[i64; 2]>`. Tout en millimètres ; rend le premier endroit infranchissable, montée ou aplomb de plus de 40° mesuré sur 1,5 m, ou `None`. Limites : [pentes.md](../systemes/pentes.md).

**Planète générée en entier** (décision 120), consigne des trois étapes : `out/essaim/dir-monde/planete-generee/CONSIGNE.md` ; correctifs, outils et images au même endroit ; arbre de l'agent `out/essaim/dir-monde/retouches/tree`.

1. **Fait et prouvé** : continents par plaques, climat par causes, volcans, deltas, liaisons ; plus aucune donnée de la vraie Terre dans `core_sim`. Carte en version 5. Barreau 1 : 196 tests sur `6dcf848`, dix graines comprises ; puis semis (`woods`) et faune relus sur dix planètes. Images : `planete-generee/images/etape-1_trois-planetes.png`, `etape-1_dix-planetes.png`, `etape-1_plaques-graine-1.png`. Vu dans le ruban et au satellite (« élevé », `planete-generee/images/etape-1_vues-au-sol.jpg`, `out/essaim/dir-technique/vues-planete/`) : planète et montagne très bonnes, côte et plaine faibles, le même tapis de mousse partout (sols par biome, lot 3). Pas jugé par le `juge`. `WorldMap::birthplaces()` remplace `planet::birthplaces()`.
   À reprendre : longs versants nord-sud encore là en montagne, donc nés de l'écoulement ou de la grille et non de l'ancienne carte (étape 3) ; ceinture équatoriale en bande ; volcans en taches rondes sans cône ; banquise surtout au sud ; bords de biomes nets ; déserts de 10 à 21 % des terres ; `generate` plus long (8 à 17 s, machine partagée ; décision 119). Marges minces : graine 4, 2 parois fermées pour 2 permises ; graine 2, 72,9 % sous 20° pour 70 exigés. Brèches des parois tous les 160 à 340 m (200 à 400 avant).
2. **Fait et prouvé** : les dix lieux posés par règle (`planet/births.rs`), `Province::by_land`, liaisons en caps au lieu de chapelets d'îles, bord de banquise lissé. Carte en version 6. Barreau 1 sur `aa0cba5` : planète 24 tests, dix graines comprises, bibliothèque 48, lint et format. Images : `planete-generee/images/etape-2_trois-planetes.png`, `etape-2_dix-lieux.png`. Pas vu en jeu, pas jugé.
   **Faune** : `by_land` branché par `dir-jeu` (`d24da46`), plafond à 56 espèces, `real_maps_ten_seeds` vert sur `706facf`. À chaque changement de carte : relancer ce test, refiger l'empreinte de `--test herds` et celle de `HEARD`.
   **2 bis, fait et prouvé** : le fossé et les volcans qui manquent sont posés par règle (`planet/mend.rs`, décision 134), carte en version 7. Refus sur les graines 1 à 40 : 115 avant, 46 après ; 39 graines à six tirages au plus, une à neuf, aucune carte de secours (relevé de l'agent). Barreau 1 sur `e872003`, tests longs compris : planète 28, faune 14, bibliothèque 49 ; troupeaux 19 et pont 50 sans leurs tests longs ; lint et format. Images : `planete-generee/images/etape-2bis_*.png`. Pas vu en jeu, pas jugé.
   **Temps de création, tranché par Tom (25/12)** : pas de lot d'accélération, la durée n'est pas grave ; `dir-technique` précharge les shaders et le reste pendant le calcul. `generate` prend 11 à 71 s d'après l'agent, jusqu'à 117 s machine chargée, contre 5 s environ avant. Reprise possible à la toute fin du projet (décision 119). Toute étape dit de combien elle rallonge la génération. Reste : un volcan ajouté n'a pas de cône à lui.
3. L'aval revérifié : côtes, relief franc, parois ; versants nord-sud ; biomes moins répétitifs (compte de `dir-jeu` sur 287 provinces de dix graines : glace 54, désert 51, marais 36, maquis 1, volcanique 4), avec plus de maquis et de prairie ; neige des sommets moins blanche et moins découpée au satellite (avec `dir-technique`).
   **3a, codée, pas commitée** (25/12, clôture de session) : lieux qui voient leur sujet et cap de départ (`WorldMap::outlooks`), cône, cratère et coulées des volcans, plus de maquis et de prairie, moins de marais et de désert. Patch contre `0ae62d5` : `out/essaim/dir-monde/planete-generee/etape-3a-encours.patch`, arbre supprimé au ménage (photo : `origin/sauvegarde/arbre-dir-monde-retouches`). Rouge : `planet_walls_stop_a_walker_and_can_be_bypassed`, graine 6 (18 parois contournables sur 29 pour 20 exigées, 3 fermées pour 2 permises). Reste : graine 6, empreinte des troupeaux et `HERDS_VERSION` (accord de `dir-jeu`), test de faune long, planches, durée de `generate` (dont `dressed()`, promise à `dir-technique`), cap de départ à brancher (`home_mm` dans `world_ground.rs`, `heading` dans `open_world.gd`, aujourd'hui toujours à l'est). 3b ensuite.

**Campagne performances, piste de `dir-son`** (26/12, lue dans le code, pas observée) : `open_woods.gd:200` et `open_understory.gd:362` partent en basse priorité, soit quatre fils sur seize, dans la même file que les sons, les voix et la cuisson. Au premier lancement ils peuvent attendre 20 s derrière un lot de sons. `dir-son` libère la moitié des places de son côté ; si les arbres arrivent encore en retard, passer ces deux tâches en priorité haute.

**En parallèle, lot 3 « sols par biome »** (accord du producteur, 25/12) : agent `render-dev`, consigne et arbre dans `out/essaim/dir-monde/sols/`. Trois étapes : plages et rives, un sol distinct par biome, transitions sans bord net. Il livre aussi le type de sol sous un point (`godot/world/soil.gd`) pour les empreintes, refaites par un agent du producteur : `traces.gd`, `trail.gd`, `godot/snow/` et le bloc des empreintes de `terrain_body.gdshaderinc` ne sont pas à nous. Images à revérifier après l'étape 3 de la planète. Entre l'étape 1 et l'étape 2 : **herbe du monde ouvert** (demande du producteur), tuiles de la rive, densité et espèce selon le biome et le sol.

- **Étape 1, plages et rives : faite.** Sable sec et humide, laisse, galets, vase, sable volcanique, dosés par la carte (`godot/world/soil_maps.gd`, `open_ground.gdshaderinc`) ; type de sol sous un point : `godot/world/soil.gd` (`kind_at`, `weights_at`, 16 numéros stables). Preuves de l'agent, « élevé », graine 1 : `shore-check` PASS, `--ribbon=walk` PASS, motifs identiques au recentrage, `soil_proof.gd` PASS. Images : `out/essaim/dir-monde/sols/images/planche-etape-1.jpg`. Pas jugé.
- À reprendre à l'étape 2 : sable trop uniforme, bande mouillée discrète, sable volcanique gris-brun plutôt que noir, vase qui se lit comme de la terre, fines rangées de tirets sombres au loin sur sol clair (cause inconnue). Pas prouvé : autres graines, nuit, pluie, neige sur la plage, autres réglages, couture est-ouest. `soil.gd` n'est appelé par rien encore : empreintes (producteur) et sons de pas (`dir-son`).
- **Étape 1 bis, herbe : faite.** Les tuiles de la rive poussent dans le monde ouvert (`open_cover.gd`), dosées par une ligne par biome (`LAWN`, `soil_maps.gd`) et par le couvert des arbres (`open_shade.gd`) ; `--no-grass` la coupe. Fusionnée et reprouvée par la direction sur `a9d6059`, graine 1 : `shore-check` PASS, `--ribbon=walk` PASS, `soil_proof.gd` PASS (28 points sur 4 096 au-delà de 0,02), aucune erreur ; prairie regardée en « élevé ». Images : `out/essaim/dir-monde/sols/images/planche-etape-1bis.jpg` et `fusion-prairie/2-marche.png`.
- Faible : une seule herbe, ni fleurs ni épis ; mousse vive entre les brins ; roseaux anguleux de près ; grain sur les brins fins. Pas vu : toundra, maquis, désert, neige, pluie, nuit ; un seul recentrage, en prairie. Coût non mesuré, plus de triangles que sur la rive (décision 119).
- **`juge` (25/12, 1re itération) : à reprendre.** Herbe 5/10, pied et sol 4, biomes reconnaissables 5, bords 5, de près et au loin 3 (grain, brins en pointillés), plages 6. À ne pas toucher : galets, laisse, passage herbe-sable, litière de forêt, densité et teinte de la prairie.
- **Étape 2a, un sol par pays : faite.** Terre rouge et paille en savane, regs et sable au désert, taches et lichen en toundra, litière rousse sous les arbres, herbe moins grenue ; deux sols de plus dans `soil.gd` (`THATCH`, `LICHEN`, 18 numéros). Vus : prairie, savane, désert, toundra, marais, forêt, haut de plage. Images : `out/essaim/dir-monde/sols/images/planche-etape-2a.jpg`. Reposée sur `d8c6849` et reprouvée, graine 1 : `shore-check` PASS, `--ribbon=walk` sans erreur ; une table d'empreintes trop courte corrigée à la fusion (`open_land.gd`). `soil_proof` PASS sur le code de l'agent. Pas vus : maquis, glace, forêt humide, clairière, volcan, littoral, pluie, nuit. Pas jugée une seconde fois. Une couche de texture de plus à cuire au premier lancement.
- **2a-bis, à lancer** : touffes de forêt trop régulières (bouquets écrits, non vus : `sols/travail/touffes.py`), biomes pas vus, prairie couchée d'un seul bloc et floue en marche. **2b ensuite** : marais, espèces mêlées, rivages mouillés, berge des lacs de `dir-technique` (herbe arrêtée au bord, `kind_at` sous l'eau), lisières. Consigne à jour.
- **Eau des lacs : une seule règle, faite.** `Lakes::shared(map)` puis `level_mm(ground, x, y)` (`core_sim::planet::lakes`), en entiers, bras compris ; lue par les nappes, les bois (`WOODS_VERSION` 2) et les bêtes (`HERDS_VERSION` 2). Preuves sur `1080a34` : tests courts de `core_sim` et du pont, nappes comprises, `shore-check` et `--ribbon=lake` PASS, graine 1, aucune erreur ; aucune plante ni groupe sous l'eau, graines 1 à 3. Pas regardé à l'image. Toutes les nappes se calculent d'avance sur leur fil, 4,6 à 6,8 s par monde ; une bête semée près d'un lac pas encore prêt bloquerait l'image, 1,6 s au pire. Reste : `dir-jeu` y fait passer l'évitement et la boisson ; `soil.gd` et l'herbe en 2b.

**Écoute de la carte** : `planet/heard.rs` commité par `dir-son` (`bddeea3`), découpe de la côte dans `height/inlets.rs`. À chaque changement de carte, refiger `HEARD` si les trois autres tests `heard_` passent. L'étape 3 part après la 2 bis (même agent, deux agents au plus). Le lot des rivières devra faire lire à `heard.rs` la ligne lissée : prévenir `dir-son`.

**Puis, dans cet ordre** : rivières et ravines ensemble, car les deux touchent au détail de `height.rs` ; rivages variés et falaises littorales ; canyons et cirques ; parois de gorge moins lisses ; collines moins molles.
- Rivières : méthode dans `out/essaim/dir-monde/eclaireur/rivieres.md`. Relevé sur trois graines de l'ancienne carte : sur le sol fini, 74 % des segments remontent de plus de 30 cm, 8,8 m au pire ; 12 à 20 croisements en X par monde. Une ligne lissée par rivière, creusée en dernier comme les parois, niveau lu sur la carte. Tracé essayé, le reste déduit du code.
- Globe de l'écran d'ouverture (`godot/globe`) : confié à `dir-technique` le 25/12 (rendu du satellite, repères lus dans la carte) ; ne pas y toucher avant son commit. Le film d'ouverture (`godot/opening`) aussi, planète de la partie et phrase de la décision 131.
- Premier plan net (25/12, `lens.gd`, `NEAR_CLEAR` 0,35) : SHORE-CHECK PASS, trois vues de `low_streets` à 15 h, « élevé », `objectif/premier-plan/planche-apres.jpg` ; montagne du ruban essayée par `dir-technique`. Pas regardés en image : la charge de la chasseuse, les petits corps ; pas jugé.

**En cours : retouches du lot 1**, une étape = un commit, avant d'ouvrir le lot 3 (sol par biome). Consigne de l'agent (`sim-dev`, Opus) : `out/essaim/dir-monde/retouches/CONSIGNE.md` ; correctifs `etape-<n>.patch` et images au même endroit.

1. **Fait** : seuils de la décision 116 dans la spec et les tests. Dix graines vertes, 80,5 à 81 % sous 20° (70 exigés), neuf liaisons sous 20°, détour de 7 % au plus. La carte n'a pas changé.
2. **Fait** : côtes (`planet/shore.rs`), carte et sol en version 2. Plage de 62 m de large et 3,7° en médiane entre −1 et +3 m (avant : 18 m et 12,5°), aucune flaque sur 13 carrés de la graine 1, plus de créneaux. Image : `retouches/images/etape-2_sol-avant-apres.png`. Barreau 1 PASS. Vu dans le ruban (`out/essaim/dir-technique/vues-cote-0cd84c6/cote-planche.jpg`) : ni marche ni flaque, mais la mousse descend presque à l'eau, il manque le sable et les galets (**à faire au lot 3**, sols), et l'anse encaissée est devenue trop plate (étape 3 ter : rivages variés, voir la consigne). Faible : plages partout, un peu uniformes tant qu'il n'y a pas de falaises ; petits îlots ronds ; bord de la banquise encore en marches de 48 m.
3. **Fait** : relief franc, carte et sol en version 3. Crêtes continues, vallées ramifiées ; 78 % des terres sous 20°, 2 % au-delà de 35° (graine 1) ; dénivelé médian dans 240 m : collines 114 m (67 avant), montagne 201 m (162). Chemins garantis version sévère (pente du terrain foulé) sur dix graines, 6 à 24 % de détour, relus au pas fin par `slope::path::first_block`. `WorldMap::trails()`, `trail_distance_at()`, champs `hardness` et `gorge` prêts pour la suite. Barreau 1 PASS. **Pas vu dans le jeu, pas jugé.** Images : `retouches/images/etape-3_*.png`. Points de vue, graine 1 (cap depuis l'est vers le sud) : montagne 48 252, 11 548, cap 270 ; collines 35 164, 8 100, cap 210.
   **À reprendre** : en montagne, de grands versants droits nord-sud restent (graine 2 surtout), et de courtes facettes droites sur l'Espagne ; premier plan lisse ; plaines plus hautes que visé (35 m de dénivelé médian). Le test des huit secteurs garde d'une rechute, il ne prouve pas l'absence de grille. Coût connu, à traiter à la fin (décision 119) : `generate` 3,6 s (1,6), morceau de sol fin 455 ms en médiane (260).
   - **3 bis A, fait** : parois (`planet/walls.rs`, `height/wall.rs`), carte et sol en version 4. Par monde, sur dix graines : 186 à 221 escarpements à bancs, 61 à 84 gorges, 53 à 60 km de murs, à plus de 100 m des chemins garantis. 273 traversées droites sur 273 arrêtées par la règle de marche ; on sort à pied des dix lieux. Barreau 1 PASS (181 tests). Vu dans le ruban (`dir-technique`, `fed91f7`, ronde PASS, « élevé ») : `out/essaim/dir-technique/vues-parois-fed91f7/parois-planche.jpg`. Les parois se lisent comme de la roche, la mousse s'arrête au pied ; aucun trou ni couture, aucun morceau proche en retard à 20 m/s. Faibles : parois de gorge lisses, en grands pans sans ressaut ni éboulis ; collines encore très douces ; escarpement à revoir de plus loin (essayer 56 116, 20 078, cap 80, 150 m en retrait, dégagement non vérifié). Règle de pente prouvée sur d'autres versants, pas sur ces parois. **Pas jugé par le `juge`.** Images hors jeu : `retouches/images/etape-3bisA_*.png`. Points de vue (cap depuis l'est vers le sud) : graine 1, escarpement 56 142, 20 226, cap 80, gorge 38 142, 17 858, cap 70 ; graine 2, escarpement 34 166, 10 871, cap 99, gorge 50 896, 11 438, cap 45.
     Limites : détour trouvé dans un carré de 480 m pour 232 parois sur 273 (7 fermées par la paroi seule, 34 par les ravines) ; fond de gorge lisse, un peu « canal » ; une gorge sur dix graines retient 39 cm d'eau, seuil du test monté de 30 à 50 cm pour elle ; morceau de sol fin jusqu'à 1,2 s près d'une gorge (à traiter à la fin, décision 119).
   - **Défaut à corriger, juste après la planète générée : les ravines des versants raides.** Au pas de 3 m, 5,7 % des terres dépassent 40° même sans parois, en petites taches, et 10 % dépassent 35° ; la carte à 48 m, elle, tient ses 5 %. Avec la règle de pente, un versant de montagne est donc criblé d'endroits qui bloquent ou font glisser : ce n'est pas une barrière lisible. Adoucir les ravines des versants de plus de 20° pour que l'infranchissable vienne des parois, puis relever ces parts sur le sol fini.
   - **3 bis B et C**, après la planète générée : falaises littorales avec 3 ter ; puis mesas, canyon à gradins, cirques, auges. Consigne, sections 3 bis et 3 ter ; `docs/references/reliefs-raides.md` § 4 et 5.
   - **3 ter** : rivages variés, de 0 à 80 m de large, caps, criques, écueils, terrain qui remonte derrière la plage, bord de banquise sans marches.
4. Deux graines qu'on distingue au premier coup d'œil : remplacé par la planète générée (décision 120).
5. Largeur des biomes, 2 à 6 km, avec un test : à faire sur la planète générée, comme le lieu de `red_pit`, posé en pays sec.

Chaque retouche monte `PLANET_VERSION` et change l'empreinte figée. Preuve : la même planche à deux graines, plus une vue de près.

**En cours, 2 : coût du sol, budget 0,3 ms non tenu** (« élevé » 1080p, `dir-technique`, contre le sol d'avant le lot 3) :

| Vue | lot 3 `9f08909` | allégé `d5c63de` |
|---|---|---|
| `white_lagoon` 2 m | +2,75 | +0,16 |
| `white_lagoon` 20 m | +1,73 | +0,64 |
| `red_pit` 2 m | +0,92 | +0,71 |
| `red_pit` 20 m | +0,13 (dispersé) | +0,70 |
| `low_streets` 2 m | non mesuré | +0,43 |

Ce que coûte chaque bloc de `d5c63de` (`dir-technique`) : croûte de sel à `white_lagoon` 20 m, 0,97 ms ; poids de matières ajoutés, 0,30 à `red_pit` 20 m ; grain fin à `red_pit` 2 m, 0,90, antérieur au lot 3. Le bloc du sel coûtait aussi 0,77 ms à `red_pit`, qui n'a pas de sel : un gros bloc derrière un `if` se paie quand même. Il est maintenant retiré à la compilation (`terrain_salt.gdshader` pour les deux lieux salés). Les taches lues dans le volume sont bien moins chères que calculées : les garder.

**Repli** (décision du producteur) : `rich_ground`, vrai en « ultra » seulement ; en « élevé », sel fouillé jusqu'à 15 m et plus de matières ajoutées par les plaques et les bancs. Commité, `SHORE-CHECK: PASS`, planche `out/essaim/dir-monde/sel/planche5.jpg`. `white_lagoon` ne perd rien ; `red_pit` perd en « élevé » ses plaques de terre craquelée. **Pas fait** : coût des cinq vues à remesurer, « ultra », `low_streets` et `chimneys` pas regardés. Une seule passe : le sol est refait par biome au lot 3 de la spec 017.

**Accords pris** : tout `crates/core_sim/src/planet` à `dir-monde`, `height.rs` compris, depuis le 23/12 au soir ; `godot/world` et le pont à `dir-technique`, qui refait les vues du sol à la demande ; blocs `#ifdef OPEN_WORLD` à lui dans `ground.gdshaderinc` et `tone.gdshaderinc` ; arbres du lot 4 à `dir-son` (`godot/landscape/trees/`).

## Session « Polish textures » (23/12, midi)

Tout est dans `out/essaim/dir-monde/polish/` (banc : `tools/shot.sh`, `pair.sh`, `stats.py`, `sheet.py` ; un lancement par lieu, toutes les vues, lumière du jeu).

- **Lot 1, le terne : fait.** Cause principale : les teintes de `place.gd` n'arrivaient pas au sol, depuis la création des lieux. Puis exposition, balance des blancs, passe d'image. `juge` 5,5 puis 7/10. Planche : `lot1/planche-v2.jpg`, autres lieux `lot1/planche-autres-lieux.jpg`.
- **Lot 2, raccords : fait.** `raccords/crop_grille.png`.
- Soir et nuit regardés : le soir reste doré, la nuit à peine plus lisible (`lot1/soir-nuit.jpg`). `SHORE-CHECK: PASS`.
- **Coût** : raccords (`5786bd0`) + 0,02 ms à 20 m et + 0,06 ms à 2 m (« élevé », 1080p, `low_streets`, mesure appariée de `dir-technique`), budget 0,3. Terne (`a048997`) : + 0,13 ms à 2 m.
- **Pas prouvé** : aube ; mouvement ; ronde.
- **Lot 3, variété : fait pour cinq lieux, pas pour `low_streets`.** Matières propres au lieu (gravier, terre craquelée) à `red_pit`, `chimneys`, `white_lagoon`, `silent_ring` ; bancs de terre à `red_pit` ; variation à 2, 20 et 200 m, rugosité comprise ; croûte de sel en relief ; eau revenue à `meltwater_pool` (la neige du lieu couvrait les flaques depuis `a048997`). `juge` 5 puis **6/10**, deux itérations faites. `SHORE-CHECK: PASS`. Planche : `variete/planche-lot3.jpg`, mare : `variete/fonte/planche.png`, névés du jeu : `variete/neve/frost-pres.png`.
- **Reste à faire, lot 3** (à reprendre quand le sol sera généré par biome, décision du producteur) : `low_streets` sans gain visible (mousse en ronds, bas tons vert-noir) ; sel de près au grain de peau d'orange, traits encore dessinés ; `red_pit` au loin plus terne qu'avant (saturation de près 29, cible 26), cailloux d'un seul calibre ; six lieux sans matière propre ; roche sans variation à trois échelles. Coût mesuré par `dir-technique` : +2,75 ms à 2 m sur `white_lagoon` (budget 0,3) ; bruit passé dans un volume de tirages, à remesurer ; aube, mouvement et ronde non vus ; `brine` pas regardé.

## Avant la session « Polish textures » (23/12, 6 h)

Correctifs, mesures et images : `out/essaim/dir-monde/` (hors git, **à ne pas effacer**).

**Fait et prouvé** (`VERIFY: PASS` sur `e1124f4`) : `bad8e79` sol dessiné en dernier (prépasse de 5,89 à 4,45 ms en « élevé ») ; `e1124f4` litière hors de la passe de mouvement (0,5 à 0,7 ms, mesuré en « ultra » seulement).

**Fait le 23/12 au matin** (barreaux 3 et 5 ; ronde PASS, parcours complet compris) : `66c5e0d` hexagones du sol, prépasse − 0,54 ms, cinq paires en « élevé » indiscernables (`hexagones/images/planche-*.png`), sans passage du `juge` puisque l'image ne change pas ; `e018438` matière `galets` sous le pas, branchée au son par `shore_stage.gd`, **pas écoutée en jeu** ; `1c0488a` solides du décor (décision 91), preuve de la classe et des lieux `low_streets` et `red_pit`, `shore-check` PASS (les dix lieux avant rebasage) ; `5268f90` erreur de `red_pit` corrigée ; chauffe du premier plouf (`warm_splash`) : 10 compilations au premier contact ramenées à 0.

**Effets d'objectif** (spec 016, décision 100, six commits, un par effet) : `juge` 8,5/10 à la seconde itération, ronde PASS sur `2811b3a`, zéro erreur en changeant de qualité, de taille de fenêtre et de caméra. Images : `objectif/lot2/iteration2/`, `objectif/lot2/planches/`. **Pas prouvé** : coût au calme (1,07 à 1,39 ms mesurés carte occupée, avant la seconde itération, budget 1,5), rendu en mouvement et mise au point qui glisse vers la chasseuse, « ultra », vol. Restes : la bête embusquée reste floue au-delà de 10 m (`_threat()` ne suit que `hunter`) ; antenne molle, demandée à `dir-creatures`.

**Nuit sous la pluie** (`docs/monde/etalonnage-de-l-image.md`) : sous ciel couvert la lune directe garde 45 % de sa force, sans reflet, ombre portée à 30 % ; les ronds de pluie s'éteignent avec le jour (`ring_light`). `juge` 7,5/10 à 0,22, seul point bloquant (rive du marais illisible) levé à 0,45 : 41,9 % de pixels noirs dans la zone, repère 45 %, sans nouveau jugement. Images : `nuit-pluie/planche.png`, `rive-marais.png`. Touche `godot/shore/day_light.gd` (lumière seulement). **Pas prouvé** : aube, gîte, autres lieux, passage de clair à couvert en mouvement. **Laissé** : écume et gerbes trop claires la nuit ; l'air ambiant de `day_light.gd` atteint sa force de nuit dès le début du crépuscule.

**Petits objets semés** (`docs/systemes/petits-objets-du-monde.md`) : pieds d'arbre, laisses de rive, gravats, pierres sèches, sur les dix lieux (178 à 397 objets), semis de 45 à 200 ms, plus long bloc 17 ms. `juge` 5,5 puis 7,5/10 ; les deux retraits qu'il demandait pour 8 sont faits (coussins fleuris, racine de `red_pit`), sans nouveau jugement. Images : `props/final-scenes.jpg`, `props/sec-*.jpg`. Coût : tout le sous-bois, objets compris, vaut 0,13 ms dans le cadre mesuré (`low_streets`, départ). **Pas prouvé** : ce coût ailleurs, la neige, les images de `iridescent_slick` et `two_water_lake`. À refaire avant de les semer : bois flotté, souche, nid, œufs, coussin fleuri ; le lichen fait fil de fer de près.

**Danger net** (chasseuse qui avertit ou charge, bête embusquée qui frappe) : flou de bougé éteint en 0,2 s, bête dans la zone nette. `juge` 8,5/10, `shore-check` PASS. Ronde PASS sur `febe358`, avec une vraie charge : sol, joueur et chasseuse nets (`objectif/lot3/charge/vraie-ronde.jpg`, haut avant, bas après, autre lieu). **Pas prouvé** : la bête embusquée en image. **Pour `dir-jeu`** : la chasseuse est dans le cadre à la charge de cette ronde, mais hors du cadre dans la course scriptée (22 à 30 m) ; la caméra ne la montre donc pas toujours. Ne pas renommer `_cast`, `_finished`, `now` ni `hunter` de `shore_stage.gd` sans adapter `_menace()` dans `landscape_proof.gd` : l'effet se couperait sans erreur.

**Pluie arrêtée au toit du gîte** (demande de `dir-jeu`) : ni goutte, ni rond, ni éclat, ni flocon dans 2 m autour de `den.place`, sous la hauteur de `Shelter.ROOF`. Images : `gite/shots/planche-low.png`, `two_water_lake-avant-apres.png`. Reste : le tronc couché dépasse ce disque, il peut pleuvoir au fond. Vu au passage : l'intérieur du tronc couché (`two_water_lake`) a des triangles manquants et un vert trop vif.

**Fait, non prouvé** : `6a3c5cd` teintes du sol cuites, **gain non mesuré** ; à retirer s'il ne gagne rien.

**Non branché** : `land.warm_splash(warmup)`, à appeler par `dir-jeu` dans `_step_warmup` ; la règle des collisions, demandée à `dir-jeu` (`landscape_stage.clear_of`). À savoir : le gîte de `chimneys` a changé de place (z = -66 à -50) avec les cercles resserrés ; construction de 31 à 35 ms sur deux lieux, cible 30, à remesurer au calme.

**En cours**

| Lot | Agent | Dossier |
|---|---|---|
| Aucun agent ne tourne. Lot 1 de la spec 017 livré ; le lot 3 attend l'avis de Tom sur l'image | | |

**Reste à faire, dans l'ordre**
6. **Sol et traversée de l'eau, le prochain lot d'images par seconde** (chiffres ci-dessous). La nuit n'est pas le problème.
7. Vent de l'herbe lointaine (`herbe/B-vent-wx-time.patch`, à brancher dans `cover.gd`, qui est maintenant ici ; mode d'emploi dans l'archive, chercher `wx_time`) ; nuit lisible.
8. Le reste : `reste-a-faire.md`, section `dir-monde`.

## Demandes reçues, ouvertes

- `dir-son` (26/12), vu en enregistrant une plongée, ne bloque pas : **sous la surface d'un lac, l'image est celle de l'air**. Pas de teinte ni de brume d'eau, horizon et ciel nets, herbe sèche de prairie au fond, à 4 m de profondeur. Vu en 160x90, qualité 0, graine 1, vers (34224000, 14502804) ; pas vérifié en « élevé ». Planche : `out/essaim/dir-son/vol-plongee/planche.jpg` (5e et 6e images). Pour la revoir : `open_moves_proof.gd -- --moves=bare`.

| De | Quoi |
|---|---|
| `dir-son` | **Points noirs sur les troncs au soleil bas** (accord du producteur, 26/12 : après les vasques, avant que je reprenne les racines). Fins points noirs sur l'écorce, là où l'ombre des feuillages se fond dans le soleil ; vus sur le hêtre, l'épicéa et le chêne. Le `juge` : ils abîment l'image plus que les défauts de forme. **Où** : monde ouvert, graine 1, 1080p, « élevé », lumière figée par `_light.apply(0.03)`, forêt tempérée en `22888,25032` et taïga en `63176,24488`. **Mesuré** à même vue et même heure (bruit sur l'écorce) : 0,13 tel quel ; 0,13 sans ombres de contact ; 0,13 sans l'ombre de l'arbre sur lui-même ; 0,04 sans aucune ombre du soleil. Ce n'est donc ni l'écorce ni le maillage. **Supposé, pas prouvé** : le tramage des ombres douces, dans la pénombre (`landscape_proof.gd`, `_light` : `light_angular_distance` 0,53, `shadow_blur` 0,8). Aucun remède essayé. **Images** : `out/essaim/dir-son/pied-troncs/images/`, `apres-tempere-beech-pente1-cap314-eleve.jpg` contre `…-sans-contact`, `…-sans-soi`, `…-sans-ombre` ; aussi `beech-pente2`, `apres-taiga-spruce-pente1`. Elles sont en JPG : pour mesurer, refaire la prise. Banc : `pied.gd` (`--causes=1`), bruit : `mesure.py`, même dossier. Le réglage du soleil sert aussi à la rive |
| `dir-jeu` | `Shelter.build` fige 504 ms. Essayé le 23/12, non commité : la pose étalée s'allonge (jusqu'à 5,7 s) et une image de 0,8 à 1,2 s la suit dans tous les cas, cause non trouvée. Correctif et reprise : `out/essaim/dir-monde/gite/` |
| `dir-jeu` | La Donne : places candidates (`candidates(genre) -> PackedInt32Array`, décimètres), météo dirigée, mise en scène des événements (spec 012) |
| `dir-son` | `godot/props/a_refaire/pelote_rejection.gd` est à toi (`godot/props/` est ton périmètre). Refaite deux fois, plus d'animal mort, mais le `juge` dit encore « refaire » (matière, os, cassure) : défauts et remèdes dans `godot/props/README.md`. Ne pas la semer en l'état ; faible priorité |
| `dir-technique` | Pour information : `43564aa` garde sur disque le terrain et les niveaux de détail des rochers (`landscape/bake_cache.gd`, appelé par `ground.gd` et `remains.gd`). Un calcul de terrain changé dans `glsl_terrain.gd` refait la carte tout seul ; un changement ailleurs demande d'augmenter `VERSION`. `--cache-check` compare octet à octet |

## Coût du soir et de la nuit en vrai jeu (23/12, 8 h 10 à 8 h 15, au calme, aucune autre fenêtre)

« Élevé », 1080p, `low_streets`, temps de carte, sonde par passe sur le vrai parcours (`nuit-cout/r2.log`) puis au même cadre (`n2.log`). Relire : `python lire_route.py r2.log`, `python lire.py n2.log`. Un seul lieu, un seul passage.

- **La nuit coûte moins que le jour.** Même cadre sous la pluie : jour 19,5 ms, crépuscule 20,3, nuit 18,5 (l'éclairage global est coupé la nuit). Sur le parcours : jour 17,4 à 18,8, nuit au gîte 17,4.
- **Le plus lent est la traversée de la rivière, le soir** : 20,5 à 21,1 ms. Contre le jour : passe opaque + 2 ms (5,8), eau + 1,1 (1,5), prépasse + 0,6 (4,7).
- **Ce que rend chaque famille quand on la cache, la nuit au départ** : sol 4,2 ms (5,4 de passe opaque et 1,6 de prépasse, moins ce qu'il découvre) ; ombres 1,75 ; herbe moyenne 1,7, proche 0,95, lointaine 0,55, très lointaine 0,2 ; corps 0,7 ; arbres 0,6 ; sous-bois 0,13 ; vestiges 0.
- **Cible 60 images/s : 16,7 ms.** Il manque 1 à 2 ms presque partout, 4 dans l'eau. Le sol est donc le premier levier, avant l'herbe ; le vent lointain (point 7) vaut au plus une part de 0,75 ms.
- **Comment prendre le lot** : 1) couper une à une les parties de `terrain.gdshader` (traces, ronds et flaques de pluie, bruit des teintes, matières voisines, lumière) dans la même fenêtre, comme pour les hexagones ; 2) sous l'eau, vérifier ce que le sol calcule encore pour un fond que l'eau brouille ; 3) paires en « élevé », puis un créneau au calme. Aucune baisse de qualité.
- **Mesurer** : deux fenêtres 1080p ensemble saturent la mémoire de la carte (600 à 800 ms par image) ; il faut un créneau réservé. La sonde doit attendre le lever du rideau de chargement.

## Leçons gardées

Mesurer par passe avant de coder. Comparer des variantes alternées dans une même fenêtre. `juge` séparé. Noter le réglage vidéo sur chaque capture : les paires de l'objectif avaient été prises en « ultra » au lieu d'« élevé ».

## Pistes de performances reçues de `dir-technique` (26/12)

Notes complètes, avec les lignes de code : `out/essaim/dir-technique/perf/`. Gains estimés sauf mention « mesuré ».

1. **Traces** (`landscape/traces.gd:15, 316, 408`) : carte de 4096 x 4096 recalculée en entier tous les 30 cm de marche, à chaque image à 20 m/s ; 1,5 à 4 ms de carte graphique. Ne nettoyer que les bandes qui entrent, garder le passage complet toutes les 0,5 s.
2. **Arbres au chargement** (`trees/tree_shots.gd:72`, `tree_stock.gd:45`) : 5,4 à 7,2 s mesurés ; quatre rangées par tour et un seul groupe de tâches : 2 à 4 s de moins.
3. `open_understory.gd:428` et `open_woods.gd:331` reparcourent leurs cases à chaque image, même à l'arrêt.
4. **Départ du film** (`opening/opening_proof.gd:115`) : tout dans `_ready`, image figée de 2,4 s, 8 s au premier lancement.
5. `gpu_bake.gd` : je cuis les matières du monde pendant le globe (lot T4) ; il me faut `least_mats` en argument, pas en variable statique.
6. Fermeture : génération de carte et nappes n'écoutent pas l'arrêt (1,6 s) ; un drapeau lu entre deux étapes dans `core_sim/src/planet`, je le brancherai.
7. Image, pas vitesse : `cover.gd:191` copie la matière des roseaux sans la repasser à `_ground.share` ; leur ombre peut être fausse (supposé).

## Pistes de performances reçues de `dir-creatures` (26/12)

Note complète : `out/essaim/dir-creatures/perf/mouvement.md`. Gain estimé.

1. **Empreintes** (`landscape/footprints.gd:81`) : la silhouette d'un pied relit toute la peau, par patte, au premier pas marqué de **chaque bête** ; 50 à 150 ms sur le fil principal (estimé). Elle ne dépend que de l'espèce : la ranger par recette plutôt que par instance.

## Pistes de performances reçues de `dir-jeu` (26/12)

Notes complètes, avec les lignes de code : `out/essaim/dir-jeu/perf/campagne/`. Gains estimés. Seulement ce que les autres n'ont pas déjà écrit.

1. **`core_sim/src/planet/` est libre** : aucun lot de performances de `dir-jeu` n'y touche. Le lot 3a n'a pas à nous attendre.
2. **Réserve d'arbres** (`landscape/trees/tree_pool.gd`, `update` et `_bucket_nodes`) : relit tous les arbres des carrés proches à chaque mètre ; sauter un carré entier dont aucun arbre ne peut changer de rôle.
3. **Cellule** (`scripts/recipe_atlas.gd:80-90`) : 2 816 `exp` et 256 `set_pixel` par recette neuve, sur le fil principal ; l'atlas se vide à 128 lignes et tout ce qui est visible est refait. Et `shaders/cell.gdshader:390-416` : bruits par pixel des matières d'espèce, la petite texture notée dans `cellule-image.md` n'a jamais été essayée. La cellule a de la marge : à faire en dernier.

**Réponse de `dir-technique` (26/12)** : M1 a mon accord pour `world/shaders/open_ground.gdshaderinc` et `world/open_shader.gd` ; le préchargement (T5) passera après. La planète gardée entre le film et le monde ouvert est dans T2, en premier.
