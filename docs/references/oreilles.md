# Oreilles : tailles, attaches et formes, par type de tête

**Réponse.** La fourchette de la spec 045 (règle 18 : 0,25 à 0,35 de la tête) convient à sept types : cheval, bélier, bœuf d'Europe, puma, ours, gerbille, blaireau. Elle est **trop petite** pour la gazelle, l'élan, la hyène, le renard, le lévrier, le tatou (0,35 à 0,55), et plus encore pour l'âne et le lièvre (0,5 à 0,9) ; **trop grande** pour ce qu'on voit d'un castor (0,15). « Nulles chez un fouisseur » n'est vrai que de ceux qui **vivent sous terre** (taupe, rat-taupe) : le blaireau a 0,34, le tatou 0,42. L'échidné est un mammifère sans pavillon. La règle 16 (oreille derrière l'articulation de la mâchoire) tient : la racine est en moyenne à **0,35 tête derrière l'œil**, de 0,16 à 0,46 selon le type, jamais à son aplomb.

**Marques.** **[M]** mesuré, source lue. **[C]** calculé par moi à partir de mesures [M]. **[P]** relevé à l'œil sur une photo regardée, avec une grille posée dessus (± 10 % au mieux, plus si la tête est de trois quarts). **[D]** déduit, à régler sur image. **[R]** lu dans un résultat de recherche, page non ouverte.

Repères. `L` = du nez à la nuque, tête en chair. « Axe » = la droite nez → nuque. Angle sur l'axe : 0° = l'oreille prolonge la nuque, couchée ; 90° = dressée d'équerre. Angle de face : depuis la verticale, vers l'extérieur.

**Trois pièges de mesure, à lire avant les tableaux**
1. Les zoologistes mesurent depuis **l'échancrure du bas** (près du conduit) jusqu'à la pointe. La fourrure en cache une partie. Mesuré contre visible : renard 0,65 contre 0,38 ; castor 0,27 contre 0,15 ; hyène 0,42 à 0,51 contre 0,43 ; cheval 0,23 à 0,31 contre 0,30. Poil épais : on voit 0,55 à 0,6 de la mesure ; poil ras : presque tout. **Dans le générateur, la lame part du conduit et la fourrure en mange le bas.**
2. Plusieurs rapports [C] divisent par le **crâne** sec, un peu plus court que la tête : ils surestiment de quelques centièmes [D].
3. Une base de crânes ne donne souvent qu'un à six spécimens : ordre de grandeur, pas moyenne d'espèce.

## 1. Le tableau à coder : une ligne par type du générateur

« Retenu » = longueur **visible** de la lame / L, à mettre dans le code. Recul = de l'œil au milieu de la racine, le long de l'axe, en L. Hauteur = même chose, d'équerre à l'axe (négatif = du côté de la mâchoire). Les couples « repos » sont [D] sauf mention ; « alerte » et « couchée » sont [P] quand un angle est donné sans marque.

| Type | Longueur / L, preuve | **Retenu** | Largeur / longueur | Recul ; hauteur [P] | Forme | Repos → alerte → couchée |
|---|---|---|---|---|---|---|
| **Cheval** | 0,31 [M, S1] ; 0,23 [R, S2] ; 0,30 [P1] | **0,23-0,31** | 0,46 [P1] | 0,27 ; 0 | cornet étroit, bords parallèles puis pointe un peu rentrée, ouverture en fente | ouverture sur le côté → 58° sur l'axe, ouverture en avant [P1] → 0 à 10° [D, d'après l'âne], plaquée sur la nuque |
| **Bélier** | moutons domestiques 0,36 à 0,52 [C, S3] ; mouflon 0,21 à 0,33 [P2, P3] ; canadien ≤ 0,30 [P4] | **0,25-0,32** | 0,45-0,50 [P3, P4] | 0,26 ; -0,11, **sous la corne** | feuille courte à pointe émoussée, épaisse | à l'horizontale, 55 à 60° de face [P4] → 72° → en arrière sous la corne |
| **Élan** | oreille 25 cm [guide de chasse, S4], tête non trouvée ; 0,39 en raccourci [P5] | **0,35-0,40** | 0,48 [P5] | 0,27 ; +0,03 | grande feuille pointue, large au milieu | sur le côté → 44° de face [P5] → en arrière |
| **Gazelle** | 0,45 à 0,57, quatre espèces [P6 à P8] ; dorcas 15,0 cm [M, S5] | **0,45-0,55** | 0,30-0,40 [P6 à P9] | 0,35 ; -0,12 | feuille longue, étroite, pointue, base en tube | 36° en marche [P6] → 61°, 49 à 55° de face [P7, P9] → le long du cou |
| **Bœuf** | Europe (Sussex) 0,335 [C, S6] ; banteng et zébus 0,50 à 0,62 [C, S7] | **0,33** ; pays chaud **0,55** | 0,71 [C, S6] ; 0,56-0,64 [C, S7] | 0,36 ; -0,11, **derrière et sous la corne** | pagaie ronde, poil long sortant du creux | **horizontale, 90° de face** [P10] → tournée vers l'avant, même hauteur → basse en arrière ; zébu : pend, 45° sous l'horizontale [P11] |
| **Puma** | mesure non trouvée ; environ 0,26 [C sur P12] | **0,25-0,30** | 0,62 [P12] | 0,46 ; -0,08 | courte, pointe ronde, sans pinceau [R] | 16 à 34° de face [P12, P13] → racines rapprochées, ouverture en avant → à plat sur les côtés |
| **Ours** | mesure non trouvée ; 0,23 à 0,27 [P14, P15] | **0,22-0,27** | 0,90-0,95 [P14, P15] | 0,39 ; -0,07 | demi-disque épais, noyé dans le poil | 45° de face [P16] → peu de changement → rabattue en arrière |
| **Hyène (tachetée)** | 112 à 115 mm [M, S8] sur un crâne de 225 à 265 mm [M, S8, S9] : 0,42 à 0,51 [C] ; 0,43 [P17] | **0,43-0,48** | 0,5 de trois quarts, 0,7 de face [P17, P18] | 0,37 ; -0,13 | grande pelle ronde, creux sombre et nu ; les hyènes rayée et brune l'ont plus longue et pointue [M, S8b] | 72°, 12° de face → pareil, ouverture en avant → en arrière |
| **Blaireau** | 45,0 mm (34 à 50) et 44,2 mm [M, S10] sur 132 à 136 mm de crâne [R, S10b] : 0,33 [C] | **0,17-0,30** | 0,8 [P19] | 0,35 ; -0,22, **basse, sur le côté** | rond, court, **liseré blanc** | sur le côté, sous la ligne du crâne [P20] → peu → plaquée |
| **Castor** | 33 à 35 mm sur 124 à 129 mm : 0,27 [C, S11] ; visible 0,15 [P21] | **0,15** | 1,0 [P21] | 0,43 ; -0,05, au niveau de l'œil | petit cornet rond, sombre, bord net | 50°, dépasse à peine du poil → idem → fermée dans l'eau [M, `anatomie-aquatique.md`] |
| **Gerbille** | 13 à 15 mm [M, S12], crâne non trouvé ; 0,27 à 0,33 [P22] | **0,28-0,33** | 0,65 [P22] | 0,31 ; -0,14 | ovale fin, presque nu, translucide | 57° → 75° [D] → aplatie dans un terrier [D] |
| **Lévrier** | mesure non trouvée ; 0,32 à 0,34 pliée, 0,42 à 0,45 dépliée [P23, P24] | **0,42, pliée à mi-longueur** | 0,4 dépliée [P23] | 0,35 à 0,40 ; 0 | petite, fine, **jetée en arrière et pliée** [M, S13] | pliée, pointe à l'horizontale ou vers le bas → **à demi dressée, pointe retombante** [M, S13] → collée au cou |
| **Renard** | 77 à 125 mm [M, S14] sur environ 147 mm de crâne [M, S9] : 0,52 à 0,85 [C] ; visible 0,38 [P25], 0,42 de face [P26] | **0,40-0,48** | 0,63-0,68 [P25, P26] | 0,40 ; -0,05 | triangle à pointe peu aiguë, **dos noir**, poils blancs devant le creux | 59°, 25° de face → racines rapprochées → **15° sur l'axe**, gueule ouverte [P27] |
| **Varan** | **pas de pavillon** | trou **0,13-0,15** | ouverture 0,4 à 0,65 fois sa hauteur [P28 à P30] | à l'extrémité de la tête, juste sous le niveau de l'œil | fente ovale **oblique**, sombre, en creux, sans écaille dessus | fixe |
| **Tatou (neuf bandes)** | 25 à 57 mm [M, S15] sur environ 99 mm de crâne [M, S9] : 0,25 à 0,58, milieu 0,42 [C] ; 0,30 et 0,47 [P31, P32] | **0,35-0,45** | 0,50-0,65 [P31, P32] | 0,21 à 0,35 ; **au sommet, racines presque jointes** | ovale en cuir nu, grain d'écailles, bord mince | 25 à 57° → dressées [P32] → contre le bouclier [D] |
| **Tapir** | terrestre 137 et 125 mm sur 370 et 385 mm de crâne, mêmes bêtes : 0,37 et 0,32 [C, S60] ; Baird 140 mm [M, S60] sur 39 à 42 cm d'autres bêtes : 0,33 à 0,36 [C] ; laineux 170 mm, une femelle [M, S60]. Visible avec trompe 0,20 à 0,23, sans 0,24 à 0,28 [P70 à P72, P74] | **0,20-0,24** ; sans trompe **0,24-0,28** | 0,65-0,90 [P70 à P74] | 0,34 ; -0,06. Sans trompe 0,39 ; -0,07 [P70 à P72, P74, P77, P78] | ovale large à bout rond, creux nu et sombre ; **liseré blanc au bord du haut et petite marque blanche en bas** [P71 à P75], parfois absent [M, S60] | 25 à 38° sur l'axe, ouverture sur le côté [P71, P72, P74] → 62 à 72° [P70, P77], 45 à 64° de face [P72, P75] → 10 à 20° [D] |
| **Saïga** | mâle 110 mm (80 à 120) sur 240 mm de crâne : 0,46 ; femelle 85 mm (70 à 110) sur 218 : 0,39 [C, S61]. Visible avec nez : mâles 0,20 à 0,21, femelles 0,21 à 0,27 ; sans : 0,23 à 0,25 et 0,26 à 0,30 [P79 à P84] | **0,20-0,27** ; sans nez mou **0,23-0,30** | 0,50-0,80 [P79 à P85] ; à plat, presque 1 [M, S61] | 0,22 (0,17 à 0,30) ; -0,12. Sans nez mou 0,25 ; -0,15 [P79 à P84] | courte, **bout rond**, laine dedans et dehors, **bord externe brun** [M, S61] ; racine derrière la corne, plus bas qu'elle | 18 à 22° en marche, tête basse [P80, P81] → 47 à 60° [P79, P83, P84], 27 à 40° de face [P83, P85] → contre le cou, environ 25° **sous** l'axe [P87, un jeune au sol] |
| **Tamanoir** | 46,7 mm (35 à 50, 9 bêtes) sur 359 mm de crâne (313 à 409, 52 bêtes) : 0,13 [C, S63] ; 35 à 60 mm [M, S64] ; 49 mm sur 353 mm, une femelle : 0,14 [R, S65]. Visible 0,12 à 0,20 [P88 à P92] | **0,13-0,17** | 0,45-0,60 [P88 à P92] | 0,16 (0,11 à 0,20) ; -0,08 (-0,05 à -0,13) | petite feuille ovale à bout rond, peu de poil, bord clair sur cou sombre ; la bande noire du cou commence juste dessous [M, S63] | 41 à 51° [P88, P90, P92] → 63 à 67° [P91], environ 30° de face [P88] → 11° [P89, en marche] |
| **Échidné** | **pas de pavillon** [M, S16] | fente verticale, 0,3 à 0,4 [P33] | très étroite | 0,6 derrière l'œil [P33] | sillon vertical dans le poil et les piquants [R, S17], bord de poils plus clairs | fixe à l'œil |
| **Marabout** | **pas de pavillon** | fente **0,04**, environ 0,9 fois l'œil [P34] | 0,25 [P34] | 0,13, à la hauteur de l'œil | fente verticale sombre sur **peau nue** rouge orangé, bourrelet clair | fixe |
| **Oie** | **pas de pavillon, rien ne se voit** [P35] | 0 | - | sous les plumes, derrière l'œil [R, S18] | plumage lisse, sans creux ni marque | - |
| **Vautour (fauve)** | **pas de pavillon, rien ne se voit** sous le duvet [P36] | 0 | - | idem | duvet ras continu | - |
| **Oiseau-terreur** | fossile ; d'après le **cariama**, son plus proche parent vivant [R, S19] : rien ne se voit [P37] | 0 | - | idem | plumes fines rabattues derrière l'œil ; la huppe est au **front**, pas sur l'oreille | - |

**Attache [P]** : **pas de règle unique, prendre le recul de chaque type.** La racine est à 0,74-1,0 L du nez (0,68 chez la gerbille et le blaireau), mais la place de l'œil change tout : 0,16 L derrière lui chez le tamanoir, 0,22 chez le saïga, 0,26 à 0,40 chez la plupart, 0,43 à 0,46 chez le castor, le lièvre et le puma. D'équerre à l'axe, elle est au niveau de l'œil ou jusqu'à 0,14 L du côté de la mâchoire (blaireau 0,22) ; un peu au-dessus (+0,02 à +0,07) chez l'élan, et souvent chez le lièvre et le loup. Attention : l'axe monte du nez vers la nuque ; sur une tête tenue normalement, la racine paraît donc **plus haute** que l'œil, et c'est juste. Seul le tatou la porte franchement au sommet. L'articulation de la mâchoire ne se voit pas sur une photo : le conduit s'ouvre derrière elle [connaissance générale, appuyée par une légende d'anatomie du chien, R]. Poser la racine sur le bord arrière de la mâchoire, pas sur le front.

**Écartement des racines, de face [P]** (bord interne à bord interne / largeur de la face) : âne 0,15 ; tatou 0,1 ; renard 0,33 ; puma 0,46 ; hyène 0,6 ; blaireau 0,58 ; ours 0,75 ; gazelle, bœuf et bélier 1,0, sur les côtés ; tamanoir 0,85 ; saïga 0,75 ; castor 0,7 (fragile) ; gerbille, tapir et lévrier dressé 0,55 à 0,60, lévrier plié environ 1,0. Cheval : 12,1 cm entre les oreilles pour 20,4 cm de large, 0,59 [C, S1].

## 2. Ce qu'on voit dans le creux et sur le bord [P, sauf mention]

| Détail | Qui | Où le mettre |
|---|---|---|
| Rangées de longs poils clairs couchés, séparant des bandes sombres | gazelles, mouflon, bœuf | depuis le bord avant vers le fond ; la bande sombre est le creux nu |
| Touffe claire qui ferme le bas du creux | renard, puma | racine, bord avant |
| Creux nu, sombre, sans poil | hyène, castor, tatou | tout l'intérieur |
| Liseré clair ou foncé | blaireau (blanc), renard (noir au dos), lièvre (pointe noire) | bord et dos de la pointe |
| Bord qui se replie en fente vers la racine | cheval, âne, lièvre | le tiers bas est un **tube**, pas une feuille |
| Petit repli devant le conduit (tragus) | net chez la chauve-souris ; non distingué sur nos photos d'ongulés | à sauter au-delà de 3 m [D] |

Épaisseur du bord : **pas trouvée**. À l'œil : mince et translucide chez la gerbille, le tatou et la chauve-souris ; épaissie par le poil chez l'ours, le bœuf et le bélier.

## 3. Ce qui fait varier la taille

**Climat.** La règle d'Allen est nette entre espèces sœurs, faible en moyenne générale.

| Comparaison | Chiffres | Effet |
|---|---|---|
| Lièvres de même corps, de l'Arctique au désert [M, S20] | oreille / corps [C] : arctique 80-90 mm, 0,14 ; d'Europe 100-140 mm, 0,20 ; de Californie 100-130 mm, 0,20 ; antilope (désert) 140-170 mm, 0,25 | **× 1,8** |
| Renards | roux 0,65 du crâne ; fennec 86 à 97 mm (`pieces-rares.md` § 10) sur 69 mm de crâne [M, S9, un seul] : 1,2 à 1,4 [C] | × 2 |
| Renard polaire | 0,30 de la face contre 0,42 pour le roux, ronde, largeur / longueur 0,9 [P26, P38] ; mesure non trouvée | le pôle froid de la famille |
| Gazelle dorcas, une seule espèce | 14,8 à 17,7 % du corps au Sahara, 14,0 à 15,8 % au Sinaï [M, cité par S5] | + 9 % |
| Souris élevées au froid | oreilles plus courtes d'environ 5 % [M, S21] | 5 % |
| Bœufs (races, l'origine compte aussi) | 0,33 en Europe, 0,50 à 0,62 sous les tropiques [C, S6, S7] | × 1,7 |
| 360 petits mammifères d'Amérique | oreille plus courte vers les pôles, lien faible ; aucun lien avec la température moyenne [R, S22] | presque nul |
| Rongeurs du monde entier | règle confirmée pour la **queue** seulement ; oreilles plus longues là où il pleut peu [R, S23] | le sec plus que le chaud |

**Mode de vie.**

| Vie | Effet | Preuve |
|---|---|---|
| Sous terre en permanence | pavillon **nul** : taupes dorées, rats-taupes et autres, lignées indépendantes ; minuscule chez le rat-taupe nu | [M, S24, S25] |
| Creuse mais mange dehors | pavillon **gardé**, court à moyen : blaireau 0,33, tatou 0,42, gerbille 0,3 | [C], tableau 1 |
| Dans l'eau | petite, ronde, qui se ferme (castor, loutre) ; nulle chez le phoque, petite chez l'otarie | `anatomie-aquatique.md` |
| Nuit et désert ouvert | très grande : gerboise à longues oreilles, 39 à 49 mm pour un crâne de 25 à 28 mm, soit 1,4 à 2,0 | [C, S26] |

**Masse.** Aucune loi générale trouvée, malgré trois recherches. Nos chiffres donnent une tendance [C], pas une règle : lièvre 0,9 (4 kg), renard 0,65 (6 kg), hyène 0,5 (60 kg), bœuf 0,33, cheval 0,27 (500 kg). Entre deux gerbilles, la grosse (169-275 g) n'a pas l'oreille plus longue (12-19 mm) que la petite (52-60 g, 13-15 mm) [M, S12]. Contre-exemples : castor et blaireau, petits et à petites oreilles ; éléphant d'Afrique, énorme et à oreilles hautes comme la tête. **Famille et mode de vie d'abord, climat ensuite, masse en dernier.**

**Réglage proposé [D]** : longueur = valeur « retenu » × climat (0,75 au froid, 1 au tempéré, 1,35 au désert, soit × 1,8 d'un bout à l'autre) × 1,1 au plus pour une vie de nuit en terrain ouvert. Au froid, élargir aussi : largeur / longueur + 0,2.

## 4. Mouvement

| État | Ce que fait l'oreille | Preuve |
|---|---|---|
| Repos | ouverture sur le côté ; les deux oreilles **ne sont pas d'accord** | [P] gazelles, renards |
| Alerte | pivote vers l'avant, les racines se rapprochent, l'angle sur l'axe monte à 55-75° | [P] ; cheval décrit ainsi [M, S27] |
| Menace, peur | deux gestes distincts : **aplatir** contre la nuque, et **tourner** l'ouverture vers l'arrière ; les deux ensemble, l'oreille disparaît de face | [M, S27], cheval |
| Braiment, gueule grande ouverte | 2° (âne) à 15° (renard) sur l'axe | [P27, P39] |
| Course | à demi en arrière [D] ; non mesuré | - |

Amplitude : 180° de rotation pour le cheval et le serval, donné par l'encyclopédie [M au sens « lu », S28, sans méthode de mesure]. Chat : réaction à un son en 30 à 40 ms, avant l'œil et la tête [R, S29]. Amplitude mesurée en degrés : pas trouvée. Ours, blaireau et castor bougent peu l'oreille à l'œil [D].

## 5. Les autres familles, en court

| Famille | Longueur / L | Forme, signe |
|---|---|---|
| Loup | 90-110 mm / 230-280 mm de crâne : 0,32 à 0,48 [C, S30] ; visible **0,30** [P98 à P101] | triangle dressé à pointe ronde ; recul 0,33 ; -0,03 |
| Serval, caracal | non trouvé | grandes et rapprochées (serval) ; pinceau noir de 4,5 cm (caracal) [S28, S31] |
| Âne | 0,45 de face, 0,53 de profil [P39, P40] | largeur / longueur 0,29 à 0,37, pointe noire, racines presque jointes |
| Lièvre | 0,81 à 0,94, retenu **0,88** [P41, P105 à P107] | recul 0,43 ; +0,02 ; largeur / longueur 0,25, tube en bas, pointe noire, 32° sur l'axe au calme |
| Éléphant d'Afrique | autant que la hauteur de la tête, largeur 0,68 [P42] ; jusqu'à 2 × 1,5 m (`pieces-de-surface.md` § 3) | éventail attaché tout le long de la joue, bord bas en pointe |
| Roussette (modèle de l'Éventail) | **0,30 à 0,38**, départ 0,34 [C, P] | largeur / longueur 0,6, sans tragus, racines écartées (0,58) et reculées : [fiche à part](oreille-de-roussette.md) |
| Chauve-souris (oreillard) | 33-39 mm pour environ 5 cm de corps [S32] ; 2 fois la largeur de la face [P43] | feuille plissée en travers, tragus en lame, 39° de face |
| Oryctérope | 20 à 25 cm [S33] ; tête non trouvée | tube de lièvre sur un groin |
| Thylacine | environ 8 cm [S34] ; tête non trouvée | ronde, dressée, poil court |
| Suidés, primates, kangourou, koala, bilby, girafe | **pas trouvé**, aucune photo regardée | ne pas inventer : chercher avant de coder |

**Sans pavillon**

| Animal | Ce qui se voit | Taille et place |
|---|---|---|
| Grenouille taureau | disque lisse **à fleur de peau**, anneau plus sombre, centre en relief, sous un pli qui part de l'œil | diamètre / œil : mâle 1,3 à 1,7, femelle 0,9 à 1,2 [M, S35] ; 1,5, 1,25 et 0,65 [P44] ; juste derrière l'œil et plus bas, à moins d'un demi-œil |
| Lézards, varan | trou ou creux sombre, tympan au fond | 1,1 à 1,4 fois l'œil ouvert [P28 à P30] |
| Crocodile | fente sous le bord du toit du crâne, fermée par un volet du haut | fente 0,16 de la tête [P45] ; ouverture 3,6 × 6,7 mm derrière l'œil, sur un jeune de 1 kg [M, S36] |
| Chouettes | disque de plumes autour de la face, oreilles souvent à des hauteurs différentes ; **les aigrettes sont des plumes, pas des oreilles** | taille de l'ouverture : pas trouvée [R, S37] |
| Serpents | rien du tout | [connaissance générale] |

## 6. Les fautes qui font « faux » ou « peluche »

1. **Racine trop haute et trop en avant** (sur le front, à l'aplomb de l'œil) : c'est l'ourson. La reculer de la valeur du type (colonne « Recul »).
2. **La même oreille triangulaire pour tous.** Largeur / longueur va de 0,25 (lièvre) à 1,0 (castor) : c'est ce rapport qui dit la famille, avant la longueur.
3. **Une plaque posée sur le crâne.** Le tiers bas est un tube ; la lame s'ouvre ensuite, et le poil couvre la couture.
4. **Oreilles de vache dressées** comme un chien : elles sont à l'horizontale, derrière et sous la corne.
5. **Corne et oreille au même point.** La corne est devant et au-dessus.
6. **Symétrie parfaite**, même angle, même ouverture. Décaler de 10 à 20° au repos [D].
7. **Creux peint en rose vif.** Il est sombre, avec des poils clairs devant.
8. **Un pavillon sur un oiseau, un varan ou un échidné**, ou une huppe placée comme une oreille.
9. **Oreille d'ours pointue**, ou longue de plus de 0,3 : on lit un chien.
10. **Lévrier aux oreilles de berger.** Pliées en arrière, sinon c'est un loup maigre.

## Sources

Tapir, saïga, tamanoir, et places ou écarts marqués S60 et plus, P70 et plus : sources, détail et limites dans le [complément](oreilles-complement.md).

**Textes.** S1 [cheval Darehshori, 20 bêtes, 16,89 / 55,26 cm](https://agris.fao.org/search/en/records/6633e066307bd36abfa93757) · S2 [R] [chevaux turcs, 13,4 / 57,3 cm, cités par un préprint](https://www.preprints.org/manuscript/202607.1517) · S3 [moutons du Bangladesh, tableau 2](https://pmc.ncbi.nlm.nih.gov/articles/PMC9868798) · S4 [guide de chasse : 10 pouces](https://alaskaadventureoutfitters.com/judging-bull-moose.html), source faible · S5 [dorcas du Soudan, 12 bêtes](https://www.nature.com/articles/s41598-022-20156-0) ; sa « tête », 15,25 cm, s'arrête entre les cornes : ne pas en tirer un rapport · S6 [Sussex, 151 bêtes : 13,95 × 9,95 cm, tête 41,58](https://pmc.ncbi.nlm.nih.gov/articles/PMC10522019) · S7 [bœufs d'Indonésie, tableau 2](https://aab.copernicus.org/articles/66/153/2023/aab-66-153-2023.pdf) ; race Madura écartée, longueur et largeur y semblent inversées · S8 [hyène tachetée, d'après Mammalian Species](https://tb.plazi.org/GgServer/html/03C4ED519725BE376BAB92F2F7C6294F) ; S8b [fiche du zoo de San Diego](https://ielc.libguides.com/sdzg/factsheets/spottedhyena/characteristics-page) · S9 [crânes, université Dokkyo](https://dept.dokkyomed.ac.jp/dep-m/macro/mammal/en/species_all/crocuta_crocuta.html) (même adresse avec `vulpes_vulpes`, `vulpes_zerda`, `dasypus_novemcinctus`, `felis_concolor`) · S10 [blaireaux de Doñana, 21 mâles et 35 femelles](https://archive.org/download/biostor-183776/biostor-183776.pdf) ; S10b [R] [crânes de Suisse](https://rcin.org.pl/ibs//Content/11281/PDF/BI002_2613_Cz-40-2_Acta-T33-nr2-21-33_o.pdf) · S11 [castors de l'Utah, trois types](https://gutenberg.org/cache/epub/34340/pg34340-images.html) · S12 [gerbille de Mongolie](https://zenodo.org/records/6868250), [grande gerbille](https://zenodo.org/records/6788117) · S13 [standard du greyhound](https://greyhoundclubofamericainc.org/akc-standard) · S14 [renard roux](https://en.wikipedia.org/wiki/Red_fox) · S15 [tatou à neuf bandes](https://zenodo.org/records/6629400) · S16 [conduit auditif, monotrèmes](https://pmc.ncbi.nlm.nih.gov/articles/PMC7857502) · S17 [échidné, zoo de San Diego](https://ielc.libguides.com/sdzg/factsheets/short-beaked-echidna/characteristics) · S18 [R] [oreilles des oiseaux](https://www.discoverwildlife.com/animal-facts/birds/do-birds-have-ears) · S19 [R] [Audubon](https://audubon.org/news/terror-bird-vs-modern-bird) · S20 [arctique](https://zenodo.org/records/6625486), [Europe](https://zenodo.org/records/6625478), [Californie](https://zenodo.org/records/6625462), [antilope](https://zenodo.org/records/6625470) · S21 [souris, deux élevages](https://www.biorxiv.org/content/10.1101/2021.06.14.448454v1.full) · S22 [R] [Alroy 2019](https://researchers.mq.edu.au/en/publications/small-mammals-have-big-tails-in-the-tropics/) · S23 [R] [Alhajeri et coll. 2020](https://hal.u-pec.fr/hal-03820244) · S24 [mammifères souterrains](https://pmc.ncbi.nlm.nih.gov/articles/PMC6188548) · S25 [rat-taupe nu](https://zenodo.org/records/6607016) · S26 [gerboise à longues oreilles](https://zenodo.org/records/6591606) · S27 [EquiFACS, mouvements EAD101 à 104](https://journals.plos.org/plosone/article?id=10.1371/journal.pone.0131738) · S28 [cheval](https://en.wikipedia.org/wiki/Horse), [serval](https://en.wikipedia.org/wiki/Serval) · S29 [R] [chat](https://pubmed.ncbi.nlm.nih.gov/19889848/) · S30 [loup](https://en.wikipedia.org/wiki/Wolf) · S31 [caracal](https://en.wikipedia.org/wiki/Caracal) · S32 [oreillard roux](https://en.wikipedia.org/wiki/Brown_long-eared_bat) ; corps d'après une espèce voisine, [oreillard d'Ognev](https://zenodo.org/records/6403604) · S33 [oryctérope](https://en.wikipedia.org/wiki/Aardvark) · S34 [thylacine](https://en.wikipedia.org/wiki/Thylacine) · S35 [grenouille taureau](https://pmc.ncbi.nlm.nih.gov/articles/PMC7468074) · S36 [oreille du crocodile](https://pmc.ncbi.nlm.nih.gov/articles/PMC11538886) · S37 [R] [BTO](https://bto.org/volunteer-surveys/project-owl/learn-about-owls/owl-hearing).

Zenodo et iNaturalist refusent les robots sur leurs pages : leur contenu a été lu par leur service de données, pas par la page liée. Les articles PMC ont été lus en texte intégral par Europe PMC.

**Photos regardées** (iNaturalist, adresse `https://www.inaturalist.org/observations/<numéro>` ; CC BY sauf mention). P1 cheval de Przewalski 386764421 (T. Field) · P2 mouflon 287728766 (C. Hurtado Cusnir) · P3 mouflon femelle 307279732 (Gioele, CC BY-SA) · P4 mouflon canadien 252156920 (J. Krampl), 264760112 (CC0) · P5 élan 122589133 (A. Kneidel) · P6 gazelle de Thomson 188460600 (CC0) · P7 chinkara 343588021 (R. Shenai) · P8 gazelle de Sömmering 28854292 (F. Botial-Jarvis) · P9 gazelles des sables 21921777 (S. Shaik) et dorcas 55317033 (T. Galewski) · P10 bœufs 302002368 (J. Pruett), 18981595 (P. Rupšas) · P11 zébu 153181257 (R. Busquets Reverte) · P12 puma 124335121 (D. De la Fuente) · P13 puma 111058237 (C. Croft) · P14 ours brun 223421173 (В. Ковалева) · P15 ours brun 7383584 (A. Lindqvist) · P16 ours blanc 179552115 (CC0) · P17 hyène 300659865 (E. Turteltaub Nelson) · P18 jeune hyène 186023829 (P. Hoekman) · P19 blaireau d'**Amérique** 332890412 (J. Saucier) · P20 blaireau d'Europe 5723 (mark.wilkinson1) · P21 castor 337321454 (A. Aga) · P22 gerbille, espèce non précisée 281624744 (olmagon) · P25 renard 268381799 (L. A. Payne) · P26 renard 327531235 (CC0) · P27 renard 74581918 (K. Lynch) · P28 varan 128394211 (T. Mesaglio) · P29 varan 129242661 (P. Crowcroft) · P30 varan 133066120 (CC0) · P31 tatou 324075284 (T. Field) · P32 tatou 36701730 (L. Lagos) · P33 échidné 332602366 (gwynmwilliams) · P34 marabout 39821976 (D. Luiz) · P35 oies **hybrides** 413979988, 413979929 (D. González Dopico) · P36 vautour 139133361 (Bart) · P37 cariama 259909891 (CC0), 103112064 (R. de Oliveira Elias), 321347301 (D. F. Belmonte) · P38 renard polaire 4785 (D. Avery) · P39, P40 ânes 326310604, 39643415 (M. Harzallah) · P41 lièvre 66766370 (koha1) · P42 éléphant 58665742 (dhfischer) · P43 oreillard 213267949 (B. Ó Maoláin) · P44 grenouilles 97376714 (N. Cant), 230327627 (M. J. Papay), 105058408 (CC0) · P45 crocodile 341574883 (T. King).
Wikimedia Commons : P23 [greyhound debout](https://commons.wikimedia.org/wiki/File:GraceTheGreyhound.jpg) (Neurodoc, CC BY-SA 3.0) · P24 [greyhound couché](https://commons.wikimedia.org/wiki/File:Blue_greyhound.JPG) (Shaz91, CC BY 3.0).

## À la place de la direction

Remplacer la fourchette unique de la règle 18 par la colonne « Retenu » et le rapport largeur / longueur, une paire par type ; écrire, à la place de « nulles chez un fouisseur », « nulles chez une bête qui vit sous terre, et chez l'échidné ». Le piège : régler la longueur et garder la même forme ; à 15 m, c'est la largeur et la place de la racine qui font l'espèce.
