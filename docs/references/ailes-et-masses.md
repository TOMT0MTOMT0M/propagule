# Ailes et masses : quelle aile pour quel poids

Date : 01/01/2027. Éclaireur de la direction Créatures. Lecture et calculs seulement, rien essayé en jeu. Complète [grands voiliers et dragons](grands-voiliers-et-dragons.md) (au-delà de 20 kg, six membres), [ailes repliées](ailes-repliees.md) et [biomécanique](biomecanique.md) §4.

**Réponse.**
1. **Deux nombres suffisent** pour une aile : le facteur d'envergure **k** et l'allongement **A**. Envergure `b = k·∛M`, surface `S = b²/A`, corde `c = b/A` (M en kg, mètres). k va de 0,7 (canard) à 1,7 (sterne), A de 4,5 à 15. Valeurs par plan au §8.
2. **Contrôle** : charge `Q = 9,81·A·∛M / k²`. Viser 160 N/m² au plus, refuser au-delà de 200. À forme égale, Q monte avec le poids : une petite aile qui va à 1 kg ne va plus à 15 kg.
3. **« 20 kg au plus » tient, mais comme record, pas comme poids ordinaire.** Les plus lourds voleurs vivants pèsent en moyenne 10 à 13 kg. Proposition : plumes 12 kg au plus en courant, 12 à 20 kg rare et avec élan ; **aile de chauve-souris 1,6 kg au plus**.

**Marques.** **[M]** mesuré, source ouverte · **[C]** calculé ici depuis des chiffres sourcés · **[Œ]** estimé à l'œil sur une photo regardée (§6), à 10 % près au mieux · **[D]** déduit par moi, à régler sur image · **[R]** vu dans un résultat de recherche, page non ouverte. *S1* etc. : sources en fin de fiche.

**Définitions.** M masse. b envergure, **d'un bout à l'autre, corps compris**. S surface des deux ailes, **avec le corps entre elles**. Q = poids / S, en N/m² (diviser par 9,81 pour des kg/m²). A = b²/S. L = longueur du corps, du bec au bout de la queue (oiseau) ou tête et tronc (chauve-souris).

**Piège dans notre code.** `body.rs` prend `wing_span_mm` = 2 × la longueur du membre et `wing_area_mm2` = la voile seule, sans le corps. Les chiffres publiés comptent le corps. Sa largeur vaut environ 10 % de b chez la buse [Œ]. Donc longueur d'un membre ≈ 0,45 b [D], et notre Q sort un peu trop haut.

## 1. Oiseaux
M, b, S : [M, S1] (moyennes de l'espèce) sauf mention ; Q, A, b/L : [C]. L : pages Wikipédia [W].

| Forme | Espèce | M (kg) | b (m) | S (m²) | Q | A | b/L |
|---|---|---|---|---|---|---|---|
| **Elliptique** (forêt) | mésange noire | 0,009 | 0,18 | 0,0073 | 12 | 4,4 | 1,7 |
| | geai | 0,162 | 0,54 | 0,0644 | 25 | 4,5 | 1,6 |
| | épervier | 0,277 | 0,67 | 0,0768 | 35 | 5,8 | 1,9 |
| | corneille noire | 0,566 | 0,91 | 0,138 | 40 | 6,0 | 1,8 |
| **Pointue** (air, vitesse) | martinet noir | 0,038 | 0,40 | 0,0168 | 22 | 9,5 | 2,4 |
| | faucon pèlerin | 0,789 | 1,02 | 0,126 | 62 | 8,3 | 2,2 |
| **Courte et chargée** (eau) | colvert | 1,08 | 0,88 | 0,106 | 100 | 7,3 | 1,5 |
| | plongeon arctique | 2,54 | 1,20 | 0,120 | **209** | 12,0 | – |
| | cygne tuberculé | 10,6 | 2,30 | 0,650 | 160 | 8,1 | 1,5 |
| **Longue et étroite** (mer) | sterne arctique | 0,110 | 0,80 | 0,0571 | 19 | 11,2 | 2,3 |
| | goéland argenté | 1,14 | 1,34 | 0,197 | 57 | 9,1 | 2,2 |
| | albatros hurleur [S2] | 8,64 | 3,05 | 0,606 | 140 | 15,4 | 2,5 |
| **Large, rémiges écartées** | buse variable | 0,885 | 1,24 | 0,269 | 32 | 5,7 | 2,6 |
| | cigogne blanche | 3,43 | 1,91 | 0,533 | 63 | 6,8 | 1,8 |
| | pygargue à queue blanche | 4,97 | 2,18 | 0,882 | 55 | 5,4 | 2,7 |
| | pélican blanc | 8,50 | 2,91 | 0,955 | 87 | 8,9 | 1,8 |
| | condor de Californie [S2] | 9,50 | 2,74 | 1,32 | 71 | 5,7 | 2,2 |
| **Lourd au sol** | outarde kori [S2] | 11,9 | 2,47 | 1,06 | 110 | 5,8 | 2,1 |

- Grande outarde mâle : 5,8 à 18 kg pour 2,1 à 2,7 m [M, W], soit 2,1 L [C]. Surface : pas trouvée. Colibris : à gorge rubis 3,4 g (mâle), 8 à 11 cm d'envergure, 7 à 9 cm de long ; géant 18 à 24 g, 21,5 cm, 23 cm de long [M, W]. **Surface d'aile par espèce : pas trouvée.** Ils font exception : leur surface monte comme M^1,01 et non M^0,7 environ [M, S3]. Ne pas leur appliquer la règle du §4. Deux lignes de S1 reposent sur un seul oiseau et sont suspectes : aigle pomarin (A de 4,2) et bernache nonnette (1,08 m, contre 1,34 m dans S4). Je ne les montre pas ; elles restent dans le calcul du §4.

**Forme et mode de vie** [D, d'après le tableau et les photos]. **Elliptique** (bout rond, 4 à 6 plumes en doigts) : départ sec, virages entre les troncs, trajets courts ; plane mal. **Pointue** (une pointe, en faux) : poursuite, migration ; mal à l'aise lent ou au sol. **Courte et chargée** (pointe mousse) : vol droit, rapide, battu sans pause ; élan sur l'eau. **Longue et étroite** (pointe fine, coude loin du corps) : vent de mer, plané sans fin ; gênée au sol, arbres interdits. **Large** (5 à 7 doigts séparés) : ascendances, charognes, marais ; lente, dépend de l'air qui monte.

## 2. Chauves-souris
M, A, Q : [M, S5], qui reprend surtout Norberg et Rayner 1987 ; S et b : [C] (`S = 9,81·M/Q`, `b = √(A·S)`). Dernières lignes : b et M [M, S6]. Surface avec corps et membrane des pattes.

| Espèce | M (g) | b (m) | S (m²) | Q | A | Vie |
|---|---|---|---|---|---|---|
| Kitti (la plus petite) | 1,9 | 0,16 | 0,0036 | 5,2 | 7,1 | glane près des feuilles |
| pipistrelle commune | 5,2 | 0,22 | 0,0063 | 8,1 | 7,5 | lisières |
| oreillard roux | 9,0 | 0,27 | 0,0124 | 7,1 | 5,7 | sous-bois, lente |
| grand rhinolophe | 22,6 | 0,33 | 0,0182 | 12,2 | 6,1 | sous-bois |
| molosse de Cestoni | 25,0 | 0,36 | 0,0129 | 19,0 | 9,8 | plein ciel, rapide |
| noctule commune | 26,5 | 0,35 | 0,0161 | 16,1 | 7,4 | plein ciel |
| *Tadarida fulminans* | 33 | 0,48 | 0,0160 | 20,2 | **14,3** | plein ciel |
| *Cynopterus* (3 bêtes, tout mesuré [S7]) | 35 à 42 | 0,36 à 0,41 | 0,020 à 0,025 | 16 à 17 | 6,6 à 7,0 | fruits |
| grand faux vampire | 158 | 0,67 | 0,084 | 18,4 | 5,4 | chasse, aile large |
| *Pteropus pumilus* ; *P. hypomelanus* | 190 ; 480 | 0,74 ; 1,05 | – | – | – | fruits |
| *Pteropus vampyrus* | 1 080 | 1,45 | 0,26 (0,21 à 0,31) [C] | 41 (34 à 51) [C] | 8,2 (6,8 à 10) [C] | fruits, grands trajets |

- Surface de *P. vampyrus* : équation publiée pour les roussettes, log S = 0,065 + 1,049·log(longueur tête et tronc × 4 avant-bras) [M, S8], avec 27 à 32 cm et 18 à 22 cm [M, W]. Aucune mesure directe trouvée. Plafond réel : roussette indienne 1,6 kg, 1,2 à 1,5 m ; roussette à couronne dorée 1,4 kg, 1,5 à 1,7 m [M, W].
- Sur les 146 espèces de S5 : A de 4,4 à 14,3, neuf sur dix sous 8,1 ; Q de 4,3 à 26 N/m² [M, C].
- **b vaut environ 5 fois tête et tronc**, du Kitti (5,2) à *P. vampyrus* (4,9), en passant par l'oreillard (5,7) [C]. L'aile d'un oiseau ne dépasse pas 2,7 L : voilà pourquoi une chauve-souris paraît toute en ailes.

**Ce qui fait l'aile** [M, S9 ; proportions Œ] Cinq doigts. Le pouce est libre, griffu, au poignet, sur le bord avant. Les doigts 2 à 5 portent la toile ; seules les roussettes ont une griffe au doigt 2. Quatre toiles : épaule-poignet devant le coude ; entre les doigts 2 à 5 ; du 5e doigt au flanc ; entre les pattes, tenue par un éperon de la cheville et, souvent, par la queue. Attache : tout le flanc, puis la cheville, parfois les orteils. Quelques espèces s'attachent vers le milieu du dos. Roussette en vol : du poignet au bout, **50 à 58 % de l'aile** ; corde à la racine d'environ 1,2 fois tête et tronc, car la toile descend jusqu'à la cheville ; pieds libres ; aucune queue ; bord arrière en 3 ou 4 festons [Œ].

**Pourquoi pas plus d'un kilo et demi** [M, S10]. Le muscle qui abaisse l'aile pèse 9,1 % du corps, contre 15,5 % en moyenne chez l'oiseau. Le battement est aussi plus lent à masse égale. En grandissant, la fréquence possible baisse plus vite que la fréquence nécessaire : les deux courbes se croisent vers 2 kg. Estimation des auteurs : **1,1 à 2,3 kg** selon l'oiseau de référence.

## 3. Planeurs sans vol battu
| Animal | Masse | Voile | Plané | Source |
|---|---|---|---|---|
| *Draco* (lézard) | 3 à 35 g | côtes allongées | 28° en moyenne sur 5,5 m, finesse proche de 2 ; 60 m pour 10 m perdus au mieux | [M, S11, W] |
| Écureuil volant de Virginie | non relevée | poignet à cheville, queue plate | 30 à 40° | [M, W] |
| Pétauriste roux géant | 1,0 à **3,2 kg** | idem | 14 à 22°, soit finesse 2,5 à 4 [C] ; 3,1 mesuré [R] | [M, W] |
| Colugo | 1 à 2 kg | du cou aux doigts, aux orteils **et au bout de la queue** | jusqu'à 150 m | [M, W] |

- Écureuils volants : A de 1,0 à 2,2, charge d'environ 30 N/m² (petits) à 110 (grands), finesse sous 3 [R, S12]. Les gros planent plus vite, pas forcément moins loin. *Draco* : les grandes espèces planent moins bien, et rien ne compense leur charge plus forte [M, S13]. Masse maximale vue : 3,2 kg. Plafond proposé **4 kg** [D]. Surface de la toile du colugo et sa finesse mesurée : pas trouvées (Wikipédia dit « 100 m pour moins de 10 m perdus », ce qui me paraît trop beau). **Ce n'est pas une aile** : A proche de 1 à 2, un carré tendu entre quatre pattes. Ne jamais la faire battre.

## 4. La règle
**Exposants publiés.** Oiseaux : b ∝ M^0,39, S ∝ M^0,72. Chauves-souris : b ∝ M^0,32, S ∝ M^0,64 [M, S14]. Roussettes filmées en vol, 28 g à 1,15 kg : b ∝ M^0,42, S ∝ M^0,77, Q ∝ M^0,23 [M, S15] ; elles ouvrent mieux l'aile en grandissant. Autre étude d'oiseaux : b ∝ M^0,34 [M, S16]. Forme égale : 1/3, 2/3 et 1/3.

**Ajustement fait ici** [C] (droite en log ; M en kg, b en m, S en m² ; dispersion = un écart type, en facteur)

| | Envergure | Surface | Charge | Domaine |
|---|---|---|---|---|
| Oiseaux, 129 espèces de S1 | 1,12·M^0,353 (×/÷ 1,22) | 0,156·M^0,652 (×/÷ 1,54) | 63·M^0,35 (×/÷ 1,54) | 9 g à 10,6 kg, sans colibris |
| Chauves-souris, 146 espèces de S5 | 1,15·M^0,309 (×/÷ 1,10) | 0,158·M^0,562 (×/÷ 1,26) | 62·M^0,44 (×/÷ 1,26) | 2 à 160 g |
| Roussettes, 6 espèces de S6 | 1,39·M^0,41 | b²/A, A de 7 à 8,2 | – | 34 g à 1,1 kg |

En entiers, pour l'oiseau moyen : `b_mm ≈ 100 · g^0,353` et `S_mm² ≈ 1 730 · g^0,652`. Mais **la dispersion est la vraie information** : à masse égale, l'envergure varie du simple au double et la surface de 1 à 5. Une loi unique donnerait partout la même bête. D'où le couple (k, A) par plan.
**Masse → plage.** Jusqu'à 3 kg : deux écarts types autour de la loi, soit environ 95 % des espèces [C]. À 8 kg : valeurs d'espèces réelles de 6,6 à 9,5 kg [M]. À 15 et 20 kg : cygne, condor et albatros agrandis à forme égale, **hors du domaine mesuré** [C].

| M | Oiseau : b (m) | Oiseau : S (m²) | Q | Membrane : b (m) | Membrane : S (m²) |
|---|---|---|---|---|---|
| 10 g | 0,22 (0,15 à 0,33) | 0,008 (0,003 à 0,018) | 5 à 30 | 0,28 (0,23 à 0,33) | 0,012 (0,007 à 0,019) |
| 50 g | 0,39 (0,26 à 0,58) | 0,022 (0,009 à 0,052) | 9 à 52 | 0,45 (0,37 à 0,55) | 0,029 (0,018 à 0,047) |
| 200 g | 0,64 (0,43 à 0,95) | 0,055 (0,023 à 0,13) | 15 à 85 | 0,72 | 0,06 à 0,08 |
| 1 kg | 1,12 (0,75 à 1,67) | 0,16 (0,07 à 0,37) | 26 à 150 | 1,4 | 0,24 à 0,28 |
| 3 kg | 1,65 (1,1 à 2,5) | 0,32 (0,13 à 0,76) | 39 à 220 | aucune bête vivante | – |
| 8 kg | 2,0 à 3,05 | 0,46 à 1,32 | 70 à 160 | – | – |
| 15 kg | 2,6 à 3,7 | 0,82 à 1,8 | 83 à 180 | – | – |
| 20 kg | 2,85 à 4,0 | 1,0 à 2,15 | 91 à 196 | – | – |

À 20 kg, un cygne simplement agrandi arrive à **196 N/m²**, juste sous le `MAX_WING_LOADING_MN_M2` du jeu (200). Ce seuil est bien placé : la plus forte charge de S1 est 209 (plongeon arctique) [M].

## 5. Les seuils
| Masse | Ce que fait le vivant |
|---|---|
| jusqu'à 3 kg | tout est possible (membrane : jusqu'à 1,6 kg) ; le saut et quelques battements suffisent [D] |
| 4 à 8 kg | départ contre le vent, d'un perchoir ou avec quelques pas ; plané recherché [D] |
| 10 à 13 kg | **poids moyen des plus lourds** : cygne 10,6 à 11,9 (mâle), outarde kori 11,3 à 12,2 (mâle), condor des Andes 11,3 [M, W] |
| 13 à 16 kg | gros mâles ; un condor de 9,5 à 13,9 kg ne bat que 1,3 % du temps de vol [M, S17] |
| 16 à 23 kg | exceptions : mâles d'outardes de 16 à 19 kg ; record vérifié vers 21 kg ; un cygne de 23 kg, **capacité de voler mise en doute** [M, W] |
| au-delà | planeurs disparus, puis ptérosaures : voir la fiche grands voiliers, §1 |

**Ce qui change au-dessus de 10 kg.** **Plus de réserve.** Le cygne vole à peu près à sa vitesse de moindre puissance (0,97 fois), avec très peu de puissance en trop ; les auteurs le disent proche de la limite de masse du vol en palier [M, S4]. Montée d'environ 0,32 m/s, la plus faible de 15 espèces [R, S18]. **Il faut de la place.** Le cygne court sur l'eau jusqu'à environ 48 km/h. L'outarde kori court d'abord, décolle avec peine, évite les bois [M, W]. Longueur de la course : pas trouvée. **Limites théoriques publiées.** 12 kg pour un oiseau qui garde de quoi manœuvrer, 16 kg pour un vol battu tenu de justesse [M, S10]. 41 kg et 5,1 m pour un planeur de type albatros, 12 kg pour garder une marge [M, S19]. **Le départ vient des pattes.** Petits oiseaux : 94 à 95 % de la vitesse au décollage [M, S20, espèces de 15 et 50 g]. Une bête lourde a donc besoin de **vraies cuisses** [D].

**« 20 kg au plus » : verdict.** Vrai comme plafond absolu, à ces conditions [D]. (1) Aile à plumes, ou à grand doigt unique de ptérosaure (18 à 40 kg chez *Pteranodon*, fiche grands voiliers) ; une aile à quatre doigts de chauve-souris de plus de 2,3 kg n'a aucun appui dans le réel. (2) S d'au moins 1,0 m² à 20 kg, et 1,25 m² pour rester à 160 N/m². (3) Terrain ouvert, élan, vol court ou porté par l'air ; jamais de départ vertical ni de vol sur place. (4) Rareté : centrer le tirage sous 5 kg, avec une queue fine au-delà de 12 kg. Le ciel réel est léger : 124 des 129 espèces de S1 pèsent moins de 5 kg. Des ailées de 0,2 à 5 kg autour d'un joueur de 230 kg sont donc normales, et répondent à la décision 315.

## 6. Le corps autour de l'aile
Photos regardées, copies de travail dans `out/refs/ailes/` : [buse](https://commons.wikimedia.org/wiki/File:Buteo_buteo_flying.jpg) (CC BY-SA 2.5), [cigogne](https://commons.wikimedia.org/wiki/File:Ciconia_ciconia_in_flight_(Germany,Eppelheim).jpg) (CC BY-SA 3.0), [épervier](https://commons.wikimedia.org/wiki/File:Accipiter_nisus_-Lake_District_-England_-flying-8.jpg) (CC BY 2.0), [cygne](https://commons.wikimedia.org/wiki/File:Mute_swan_flying.jpg) (CC BY 4.0), [albatros](https://commons.wikimedia.org/wiki/File:Wandering_Albatross-_east_of_the_Tasman_Peninsula.jpg) (CC BY-SA 3.0), [roussette indienne](https://commons.wikimedia.org/wiki/File:Indian_flying_fox_(Pteropus_giganteus_giganteus)_in_flight.jpg) (CC BY-SA 4.0), [roussette de Maurice](https://commons.wikimedia.org/wiki/File:Mauritian_flying_fox_(Pteropus_niger)_in_flight_2.jpg) (CC BY-SA 4.0), [petit rhinolophe](https://commons.wikimedia.org/wiki/File:Kleine_Hufeisennase.jpg) (CC BY-SA 3.0).

| Partie | Règle | Appui |
|---|---|---|
| Muscle qui abaisse l'aile | oiseau 8 à 25 % de la masse, **15,5 % en moyenne** ; chauve-souris 9,1 % ; colibri, tous muscles du vol, 25 à 30 % | [M, S10 ; W] |
| Bréchet | quille haute chez le petit, **relativement plus basse chez le grand** ; rapaces planeurs : quille basse, sternum large et plein | [M, S21] |
| Poitrine | point le plus profond **sous l'épaule**, puis le ventre remonte ; profondeur du tronc du cygne : 0,35 de la distance poitrine-queue | [Œ] |
| Épaule | en haut de la poitrine, juste derrière la base du cou, jamais au milieu du dos | [Œ] |
| Racine de l'aile | corde de **0,4 à 0,5 L** (épervier, buse), toute collée au flanc ; roussette : du cou à la cheville | [Œ] |
| Cou et tête | cygne : environ la moitié de la longueur totale, tendus ; cigogne : environ la moitié, bec compris ; buse : 0,15 L devant l'aile | [Œ] |
| Queue | buse et épervier : 0,38 L, en éventail ou en barre ; cygne et cigogne : courte ; roussette : aucune | [Œ] |
| Pattes | repliées sous la queue (buse, épervier, cygne) ou tendues, dépassant de 0,16 L (cigogne) ; jamais pendantes en croisière | [Œ] |

**Ce qui dit « cette bête peut voler »** [D] : poitrine plus large que les hanches ; aile plus longue que le corps ; racine large qui continue le flanc ; os épais à l'épaule et fins au bout ; arrière-train léger ; tête dans l'axe du dos.

## 7. Battement
**Fréquence.** Oiseaux sauf colibris 3,98·M^-0,27 Hz ; chauves-souris 2,95·M^-0,267 Hz [M, S10]. Notre code utilise la formule de Pennycuick (biomécanique §4.3), meilleure car elle voit la forme de l'aile.
**Amplitude** (angle total) : θ ≈ 67°·b^-0,24, sur 60 espèces d'oiseaux [M, S22]. Chez les roussettes, l'angle ne dépend pas de la taille [M, S15].

| | f, loi [C] | f, Pennycuick [C] | θ [C] | Style |
|---|---|---|---|---|
| mésange 9 g | 14 Hz | 13 Hz | 101° | rafales, ailes fermées entre deux |
| noctule 27 g | 7,8 Hz | – | – | battu, courts glissés |
| épervier 0,28 kg | 5,6 Hz | 5,9 Hz | 74° | quelques coups, un glissé |
| buse 0,9 kg | 4,1 Hz | 3,4 Hz | 64° | plane surtout |
| colvert 1,1 kg | 3,9 Hz | 6,5 Hz | 69° | battu sans pause |
| roussette 1,1 kg | 2,9 Hz | – | – | battu lent et ample |
| cigogne 3,4 kg | 2,9 Hz | 2,9 Hz | 57° | plane, bat 17 % en migration [M, S17] |
| cygne 10,6 kg | 2,1 Hz | 3,4 Hz | 55° | battu sans pause |
| volant de 20 kg (b 3,1, S 1,2) | 1,8 Hz | 2,7 Hz | 51° | élan, puis plané |

Repère mesuré : condor des Andes, environ 2,7 coups par seconde au départ, 99 % de plané ensuite [M, S17]. Le balbuzard bat 25 % du temps en migration [M, S17]. Vol en bonds (rafale, ailes fermées) : petits oiseaux ; il s'efface vers 5 Hz. Battu-plané : plutôt les grands, mais aussi hirondelles et étourneaux [M, S23]. Vol sur place tenu : colibris seulement [M, S24]. Les styles sans source sont mon jugement [D].

## 8. Tableau directement utilisable
k et A : plages relevées dans S1, S2, S5 et S6 [C], arrondies et resserrées pour le jeu [D]. Masses : [D], bornées par le §5. « b / corps » : bec-queue (plumes), tête et tronc (membrane).

| Plan | Masse | k | A | b / corps | Q visée | Bout | Milieu | Signe qui distingue |
|---|---|---|---|---|---|---|---|---|
| **Forestier** | 10 g à 1,2 kg | 0,8 à 1,2 | 4,5 à 6,5 | 1,6 à 1,9 | 12 à 50 | rond, 4 à 6 doigts | bois, fourrés | aile courte et large, longue queue |
| **Rapide** | 15 g à 1 kg | 0,95 à 1,3 | 7 à 10,5 | 2,2 à 2,4 | 12 à 65 | une pointe, en faux | ciel, falaise, plaine | poignet saillant, corps en fuseau |
| **Rameur d'eau** | 0,3 à 12 kg | 0,85 à 1,1 | 7,5 à 11 | 1,5 | 80 à 160 | pointe mousse | lacs, rivages | ailes petites, poitrine lourde, cou tendu |
| **Voilier de mer** | 50 g à 10 kg | 1,3 à 1,7 | 9 à 15 | 2,2 à 2,5 | 10 à 140 | pointe fine | côte, falaise au vent | bras très longs, corde de 0,16 L environ |
| **Voilier de terre** | 0,3 à 15 kg | 1,1 à 1,6 | 5,5 à 9 | 1,8 à 2,7 | 25 à 100 | 5 à 7 doigts écartés | plaine, montagne | planche large, doigts qui se relèvent |
| **Lourd au sol** | 4 à 20 kg | 1,05 à 1,2 | 5,5 à 7 | 2,1 | 75 à 160 | large, doigts courts | steppe ouverte | fortes pattes, court avant de partir |
| **Membrane de sous-bois** | 2 à 160 g | 1,1 à 1,45 | 4,5 à 7 | 5 à 5,8 | 4 à 18 | rond, festons profonds | grotte, bois | grande toile entre les pattes |
| **Membrane de plein ciel** | 5 à 60 g | 1,05 à 1,4 | 6,5 à 10 | 4,5 à 5 [D] | 6 à 26 | étroit, pointu | au-dessus des arbres | doigt 5 court, aile en lame |
| **Roussette** | 30 g à **1,6 kg** | 1,1 à 1,45 | 7 à 8,5 | 4,5 à 5 | 15 à 45 | pointe mousse, 3 ou 4 festons | arbres à fruits | pouce griffu, pieds libres, pas de queue |
| **Voile de planeur** | 3 g à 4 kg | – | 1 à 2 | 1 à 1,5 [D] | 10 à 110 | aucun | canopée | carré entre quatre pattes, ne bat jamais |

**Les coins de ce tableau ne se combinent pas tous** [C] : un rameur de 12 kg au milieu de ses plages donne 220 N/m². En haut de la plage de masse, prendre k en haut et A en bas.
**Ordre de tirage proposé** [D] : milieu → plan → masse (tirée dans la plage du plan, **pas dans celle du joueur**) → k et A → `b = k·∛M`, `S = b²/A` → contrôle de Q → si Q dépasse 160, **monter k**, jamais descendre la masse en silence → un membre = 0,45 b.

Vérification [C] : cygne k 1,05 et A 8,1, à 10,6 kg : Q = 9,81 × 8,1 × 2,20 / 1,10 = 159. Mesuré : 160.

**Nos bornes actuelles.** `WING_PM` (`brood.rs`) autorise à 16 kg une aile de 4,67 troncs, soit environ **5,1 m** d'envergure [C, avec le tronc de sa propre note]. Le condor des Andes, 15 kg au plus, ne dépasse pas 3,3 m [M, W]. À 1 kg elle autorise 1,7 m : juste pour une roussette. `WINGED_MASS_G` (`fauna.rs`) vaut 30 kg, la spec 045 dit 20.

## 9. Les fautes qui se voient tout de suite
| Faute | Seuil | Remède |
|---|---|---|
| Aile trop petite | b < 1,5 corps (plumes) ou < 4 fois tête et tronc (membrane) ; Q > 200 | monter k ; à 15 kg, jamais sous 2,5 m |
| Aile agrandie sans y penser | même dessin à 1 kg et à 15 kg : Q × 2,5 [C] | k plus grand ou A plus petit avec la masse |
| Posée sur le dos, ou accrochée par un point | racine au-dessus de l'échine, creux entre aile et flanc, éventail sur une tige | épaule en haut de la poitrine, corde collée au flanc sur 0,4 à 0,5 L, jusqu'à la cheville pour la membrane |
| Poitrine plate, hanches lourdes | poitrine pas plus large que le bassin | muscle du vol à 15 % de la masse, arrière-train allégé |
| Mauvais mélange | quatre doigts de chauve-souris sur une bête de 10 kg ; A de 14 en forêt | un plan, son poids, son milieu |
| Tige au lieu d'un bras | un seul os droit, ou bout aussi gros que l'épaule | coude et poignet visibles, main fine (la moitié de l'aile chez la roussette) |
| Toile en parapluie | bord arrière droit ou convexe | festons **creux** entre les doigts |
| Pattes qui pendent | – | sous la queue, tendues, ou prises dans la toile |
| Battement de jouet | 20 kg à 6 Hz, ou 20 g à 2 Hz | §7 |

## Ce qui reste incertain
**Pas trouvé** : surface d'aile des colibris, de la grande outarde et du colugo ; surface mesurée d'une roussette de plus de 50 g ; longueur de course au décollage ; longueurs de patte rapportées au tronc. Le grand faux vampire sort à 0,67 m par calcul, Wikipédia donne 0,7 à 1,0 m : masses et ailes compilées ne viennent pas des mêmes bêtes. §6 : une photo par espèce, perspective non corrigée. 15 et 20 kg : prolongement, pas mesure.

## Sources
**Ouvertes et lues.** S1 Alerstam et al. 2007, annexe S1, [PDF](https://journals.plos.org/plosbiology/article/file?type=supplementary&id=10.1371/journal.pbio.0050197.sd001) · S2 Goto et al. 2022, tableau 1, [texte](https://www.ebi.ac.uk/europepmc/webservices/rest/PMC9802081/fullTextXML) · S3 Skandalis et al. 2017, [texte](https://www.ebi.ac.uk/europepmc/webservices/rest/PMC5715027/fullTextXML) · S4 Pennycuick et al. 2013, [texte](https://www.ebi.ac.uk/europepmc/webservices/rest/PMC3730693/fullTextXML) · S5 Zou et al. 2022, [annexe, tableau S1](https://www.frontiersin.org/api/v4/articles/1031548/file/Data_Sheet_1.DOCX/1031548_supplementary-materials_datasheets_1_docx/1) · S6 Riskin et al. 2012, tableau 1, [page](https://pmc.ncbi.nlm.nih.gov/articles/PMC3385481) · S7 [PMC3352941](https://www.ebi.ac.uk/europepmc/webservices/rest/PMC3352941/fullTextXML), tableau 1 · S8 Hayssen et Kunz 1996, tableau 1, [PDF](https://www.science.smith.edu/departments/biology/VHAYSSEN/littermass.pdf) · S9 [Animal Diversity Web](https://animaldiversity.org/collections/mammal_anatomy/bat_wings/) · S10 Norberg et Norberg 2012, [page](https://journals.biologists.com/jeb/article/215/5/711/11225/Scaling-of-wingbeat-frequency-with-body-mass-in), lue par un outil qui résume ; [résumé](https://www.ebi.ac.uk/europepmc/webservices/rest/search?query=DOI:10.1242/jeb.059865&format=json&resultType=core) · S11 *Draco* 2022, [texte](https://www.ebi.ac.uk/europepmc/webservices/rest/PMC8811005/fullTextXML) · S14 Hedenström et al. 2009, qui cite Rayner 1988 et Norberg et Rayner 1987, [PDF](https://sites.usc.edu/drydenwt/files/2022/06/HJS_BB_09.pdf) · S16 [PMC6357743](https://www.ebi.ac.uk/europepmc/webservices/rest/PMC6357743/fullTextXML), qui cite Nudds · S17 Williams et al. 2020, [texte](https://www.ebi.ac.uk/europepmc/webservices/rest/PMC7395523/fullTextXML) · S19 Sato et al. 2009, [texte](https://www.ebi.ac.uk/europepmc/webservices/rest/PMC2670537/fullTextXML) · S21 Deeming 2027, [texte](https://www.ebi.ac.uk/europepmc/webservices/rest/PMC13398643/fullTextXML) · S23 Usherwood 2016, [texte](https://www.ebi.ac.uk/europepmc/webservices/rest/PMC5042028/fullTextXML)
**Résumé d'auteur seul.** S13 McGuire et Dudley 2005, [résumé](https://www.ebi.ac.uk/europepmc/webservices/rest/search?query=DOI:10.1086/430725&format=json&resultType=core) · S15 Riskin et al. 2010, [résumé](https://www.ebi.ac.uk/europepmc/webservices/rest/search?query=DOI:10.1242/jeb.043091&format=json&resultType=core) · S20 Provini et al. 2012, [résumé](https://www.ebi.ac.uk/europepmc/webservices/rest/search?query=DOI:10.1242/jeb.074484&format=json&resultType=core) · S22 Nudds et al. 2004, [résumé](https://www.ebi.ac.uk/europepmc/webservices/rest/search?query=DOI:10.1098/rspb.2004.2838&format=json&resultType=core) · S24 Tobalske 2016, [résumé](https://www.ebi.ac.uk/europepmc/webservices/rest/search?query=DOI:10.1098/rstb.2015.0383&format=json&resultType=core)
**[W] Wikipédia**, `https://en.wikipedia.org/wiki/` suivi de : Coal_tit, Eurasian_jay, Eurasian_sparrowhawk, Carrion_crow, Common_swift, Peregrine_falcon, Mallard, Mute_swan, Arctic_tern, European_herring_gull, Snowy_albatross, Common_buzzard, White_stork, White-tailed_eagle, Great_white_pelican, California_condor, Andean_condor, Kori_bustard, Great_bustard, Ruby-throated_hummingbird, Patagona, Kitti's_hog-nosed_bat, Brown_long-eared_bat, Spectral_bat, Large_flying_fox, Indian_flying_fox, Giant_golden-crowned_flying_fox, Draco_(lizard), Southern_flying_squirrel, Red_giant_flying_squirrel, Colugo, Sunda_flying_lemur.
**[R] Résultat de recherche, page fermée ou vide.** S12 Thorington et Heaney 1981, https://repository.si.edu/server/api/core/bitstreams/3d721059-24e4-4192-83e0-2f2f9749f4a2/content · S18 Hedenström et Alerstam 1992, https://cob.silverchair.com/jeb/article-pdf/2465153/jexbio_164_1_19.pdf · finesse de 3,1 du pétauriste : Krishna et al. 2016, https://bioone.org/journals/wildlife-biology/volume-22/issue-1/wlb.00120/Gliding-performance-of-the-red-giant-gliding-squirrel-Petaurista-petaurista/10.2981/wlb.00120.full · Les liens `europepmc` répondent parfois « erreur 500 » : recharger.
