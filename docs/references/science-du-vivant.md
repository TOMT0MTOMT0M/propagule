# Science du vivant : données chiffrées pour PROPAGULE

Fiche de référence sur le vivant réel, pour en tirer des règles et des réglages. Recherche faite le 22 décembre 2026. Elle complète `biomecanique.md` (squelette, muscles, saut, vol, nage) sans la remplacer.

## Comment lire cette fiche

| Marque | Sens |
|---|---|
| **[S]** | Lu dans le texte de la source (article original ou manuel), parfois par extraction approximative d'un PDF |
| **[2]** | Source secondaire : Wikipédia, résumé, extrait renvoyé par un moteur de recherche. La source primaire n'a pas été ouverte |
| **[calc]** | Calculé ici à partir d'une loi de la fiche |
| **[NV]** | Non vérifié : hypothèse ou valeur d'usage, à ne pas citer comme un fait |
| **non trouvé** | Cherché, pas de chiffre fiable |

Notation : `M` = masse du corps en kg, sauf mention contraire. Les lois d'échelle donnent une tendance entre espèces, avec une dispersion souvent d'un facteur 2 à 10 : ce sont des centres de réglage, pas des constantes. Les lois tirées des mammifères ne valent pas telles quelles pour d'autres lignées.

---

## 1. La cellule

| Grandeur | Valeur ou loi | Plage | Source |
|---|---|---|---|
| Reynolds, bactérie (*E. coli*, 10 µm/s) | Re ≈ 10⁻⁵ à 10⁻⁴ | L = 1 à 10 µm | **[S]** Lauga & Powers 2009, https://arxiv.org/abs/0812.2887 |
| Reynolds, spermatozoïde humain (200 µm/s, 50 µm) | ≈ 10⁻² | | **[S]** idem |
| Reynolds, grand cilié (paramécie, 1 mm/s, 100 µm) | ≈ 0,1 | | **[S]** idem |
| Glisse après arrêt du moteur (*E. coli*) | ≈ 0,1 nm : aucune inertie | | **[S]** idem |
| Vitesse en longueurs de corps (LC/s), *E. coli* | 1 à 10 LC/s | selon la longueur retenue | **[calc]** d'après idem |
| Vitesse, spermatozoïde | ≈ 4 LC/s | | **[calc]** d'après idem |
| Vitesse, paramécie | 5 à 10 LC/s | 500 à 1000 µm/s | **[calc]** d'après idem |
| Maximum soutenu chez les unicellulaires | jusqu'à ≈ 100 LC/s | cellules de 2 à 1000 µm | **[2]** Yates, *American Scientist*, https://me.psu.edu/cimbala/me521/Yates_microorganisms_article_27854249.pdf |
| Comparaison : thon, nageur humain | ≈ 10 LC/s, ≈ 1 LC/s | | **[2]** idem |
| Coût des flagelles (part du budget de la cellule) | 0,1 % à 40 % | rentable seulement au-dessus d'une certaine taille | **[2]** Schavemaker & Lynch 2022, https://elifesciences.org/articles/77266 |
| Flagelle d'*E. coli* : construction / fonctionnement | ≈ 2 % / ≈ 0,1 % | | **[2]** Macnab 1996, cité par idem |
| Moteur du flagelle bactérien | vrai moteur rotatif, vitesse linéaire avec la force proton-motrice | | **[2]** Gabel & Berg 2003, https://pmc.ncbi.nlm.nih.gov/articles/PMC166384 |
| Phagocytose : définition | ingestion d'une particule ≥ 0,5 µm | | **[2]** https://en.wikipedia.org/wiki/Phagocytosis |
| Rapport linéaire prédateur / proie optimale | dinoflagellés 1:1 ; autres flagellés 3:1 ; ciliés 8:1 ; rotifères et copépodes 18:1 ; cladocères ≈ 50:1 | 28 espèces, 18 études | **[2]** (résumé) Hansen, Bjørnsen & Hansen 1994, https://link.springer.com/article/10.1556/168.2018.19.2.2 et https://bio.uib.no/te/papers/Vage_2013_Successful_strategies.pdf |
| Mitochondrie | 0,75 à 3 µm² en section ; de 1 à plus de 2000 par cellule | hématie mature : 0 | **[2]** https://en.wikipedia.org/wiki/Mitochondrion |
| Vacuole contractile (vide l'excès d'eau) | cycle de quelques secondes ; diamètre ≈ 13 µm (paramécie), 45 µm (amibe), 1,5 µm (*Chlamydomonas*) | 1 à plusieurs par cellule ; cycle plus long en milieu salé | **[2]** https://en.wikipedia.org/wiki/Contractile_vacuole |
| Stigma ("tache oculaire") | donne direction et intensité de la lumière, pas d'image ; ≈ 200 protéines ; forte lumière = arrêt, recul, changement de cap | | **[2]** https://en.wikipedia.org/wiki/Eyespot_apparatus |
| Dépense ATP totale par seconde, fréquence de battement des cils | non trouvé (à la source) | | |

**Ce que le jeu peut en faire**
- Au stade cellule, aucune glisse : on lâche la commande, la cellule s'arrête net. C'est la sensation la plus juste, et elle tranche avec la vie sur la rive.
- À très bas Reynolds, un battement aller-retour symétrique n'avance pas (théorème de la coquille Saint-Jacques, traité par Lauga & Powers) : il faut une hélice ou une onde.
- Choix du mouvement : flagelle (vite, coûteux, petit nombre), cils (vite chez les grosses cellules), pseudopodes (lent, permet d'avaler).
- La bouche fixe la taille de proie : un "flagellé" vise le tiers de sa longueur, un "cilié" le huitième. Une proie de même taille que soi reste possible avec un voile de capture (cas des dinoflagellés).
- Le flagelle comme coût permanent : petit à l'entretien, lourd à construire ou à multiplier.
- Stigma = premier "œil" : un simple cadran clair/sombre avant les yeux.

---

## 2. Lois d'échelle

| Grandeur | Valeur ou loi | Plage | Source |
|---|---|---|---|
| Métabolisme de base | 3,4·M^0,75 W (≈ 70·M^0,75 kcal/j) | exposant entre 2/3 et 3/4 selon les études | **[2]** Kleiber 1932, https://en.wikipedia.org/wiki/Kleiber%27s_law |
| Consommation d'O₂ au repos | 11,6·M^0,76 ml/min | mammifères | **[S]** Stahl 1967, https://pdodds.w3.uvm.edu/files/papers/others/1966/stahl1966a.pdf |
| Rythme cardiaque au repos | 241·M^-0,25 /min | mammifères | **[S]** idem |
| Rythme respiratoire au repos | 53,5·M^-0,26 /min | ≈ 4,5 battements par respiration | **[S]** idem |
| Volume de sang | 65,6·M^1,02 ml | | **[S]** idem |
| Surface du corps | 0,11·M^0,65 m² | | **[S]** idem |
| Longévité maximale | 5,58·M^0,146 ans, **M en grammes** (unité déduite, **[NV]**) | r² = 0,34 : très dispersé | **[2]** AnAge, https://senescence.info/blog-pages/gerontology-information/comparative-biology-of-aging.html |
| Nourriture (matière sèche), mammifères | 0,0687·M^0,822 kg/j | placentaires sauvages | **[S]** Nagy 1987 dans US EPA 1993, https://rais.ornl.gov/documents/WEFHV1.PDF |
| Nourriture, herbivores | 0,577·(masse en g)^0,727 g/j | | **[S]** idem |
| Nourriture, rongeurs | 0,621·(masse en g)^0,564 g/j | | **[S]** idem |
| Nourriture, oiseaux | 0,0582·M^0,651 kg/j | | **[S]** idem |
| Énergie ingérée | herbivores 971·M^0,73 kJ/j ; carnivores 975·M^0,70 kJ/j : pratiquement égales | | **[S]** idem |
| Eau bue, mammifères | 0,099·M^0,90 L/j | | **[S]** Calder & Braun 1983 dans idem |
| Eau bue, oiseaux | 0,059·M^0,67 L/j | 21 espèces, 11 g à 3,15 kg | **[S]** idem |
| Conductance thermique, mammifères | log C = 0,691 − 0,505·log(g) (cal·g⁻¹·h⁻¹·°C⁻¹) | oiseaux : 0,662 − 0,536·log(g) | **[2]** étude de 1967, auteurs non identifiés, trouvée via https://pmc.ncbi.nlm.nih.gov/articles/PMC4702964 |

Table prête à l'emploi (mammifère, **[calc]** depuis les lois ci-dessus) :

| Masse | Repos (W) | Cœur (/min) | Souffle (/min) | Nourriture sèche/j | Eau bue/j | Surface (m²) |
|---|---|---|---|---|---|---|
| 0,1 kg | 0,6 | 430 | 97 | 10 g | 0,012 L | 0,025 |
| 1 kg | 3,4 | 240 | 54 | 69 g | 0,10 L | 0,11 |
| 10 kg | 19 | 136 | 29 | 0,46 kg | 0,8 L | 0,49 |
| 100 kg | 108 | 76 | 16 | 3,0 kg | 6 L | 2,2 |
| 1000 kg | 605 | 43 | 9 | 20 kg | 50 L | 9,8 |

Perte de chaleur **[calc]** : environ 0,17 W par °C d'écart pour 1 kg, 1,7 W par °C pour 100 kg. Cent fois la masse, dix fois la perte.

Longévité **[calc]**, sous réserve de l'unité : ≈ 11 ans à 100 g, 15 ans à 1 kg, 21 ans à 10 kg, 30 ans à 100 kg, 42 ans à 1 t.

Écart à connaître : la loi d'eau donne ≈ 200 L/j pour 5 t, alors que Wikipédia cite 40 L pour un éléphant (**[2]**, https://en.wikipedia.org/wiki/Elephant). Ne pas extrapoler au-delà du domaine mesuré.

**Ce que le jeu peut en faire**
- La faim et la soif se calculent depuis la masse : un petit mange souvent (les plus petits oiseaux et mammifères dépassent leur propre poids par jour, **[S]** US EPA 1993), un grand peut jeûner.
- Cadences d'animation et de son (respiration, cœur à l'alerte) proportionnelles à M^-0,25 : la taille se lit sans interface.
- Froid : la petite créature se refroidit vite (surface/volume), la grande peine à évacuer la chaleur.
- Âge et lignée : la durée de vie croît très lentement avec la taille.

---

## 3. Locomotion

### 3.1 Au sol

| Grandeur | Valeur ou loi | Plage | Source |
|---|---|---|---|
| Nombre de Froude | Fr = v²/(g·h), h = longueur de patte ou hauteur de hanche | allures semblables à Fr égal, avec des exceptions | **[2]** Alexander & Jayes 1983, https://en.wikipedia.org/wiki/Froude_number |
| Marche vers course (bipède) | Fr ≈ 0,5 | marche impossible au-delà de Fr = 1 | **[2]** Alexander 1989, idem |
| Vers le trot ou l'amble (quadrupède) | Fr ≈ 1 selon la page | 0,5 à 1 ; **[NV]** | **[2]** Alexander 1984, idem |
| Vers le galop ou le bond | Fr ≈ 2 à 3 | | **[2]** idem |
| Vitesse au passage trot-galop | 1,54·M^0,216 m/s | souris 30 g ≈ 0,8 m/s ; poney 170 kg ≈ 5 m/s | **[2]** Heglund & Taylor 1988, https://www.originalwisdom.com/tracking-literature/1988-heglund-taylor-speed-stride-frequency-energy/ |
| Fréquence de foulée à ce passage | 4,19·M^-0,150 Hz | | **[2]** idem |
| Fréquence au trot préféré | 3,35·M^-0,130 Hz | | **[2]** idem |
| Vitesse maximale en course | 25,5·M^0,26·(1 − e^(−22·M^−0,6)) km/h | optimum à masse intermédiaire | **[S]** Hirt et al. 2017, https://doi.org/10.1038/s41559-017-0241-4 (tableau supplémentaire 4) |
| Coût du transport (minimum) | 10,7·M^-0,316 J·kg⁻¹·m⁻¹ | mammifères de 7 g à 260 kg | **[2]** Taylor, Heglund & Maloiy 1982, https://journals.biologists.com/jeb/article/215/14/2349/10836/TAYLOR-S-TREADMILL-MENAGERIE |

### 3.2 Vitesse maximale et coût, selon la masse (**[calc]**)

| Masse | Course (km/h) | Vol (km/h) | Nage (km/h) | Coût de 1 km au sol, corps entier |
|---|---|---|---|---|
| 0,1 kg | 14 | 82 | 5 | 2,2 kJ |
| 1 kg | 26 | 130 | 11 | 11 kJ |
| 10 kg | 46 | — | 26 | 52 kJ |
| 100 kg | 63 | — | 45 | 250 kJ |
| 1000 kg | 45 | — | — | 1,2 MJ |

Vol : 142,8·M^0,24·(1 − e^(−2,4·M^−0,72)) km/h. Nage : 11,2·M^0,36·(1 − e^(−19,5·M^−0,56)) km/h (**[S]** Hirt 2017). Ce sont des maxima, pas des vitesses de croisière ; les tirets marquent des masses hors de ce qu'on veut extrapoler.

### 3.3 Vol

| Grandeur | Valeur ou loi | Plage | Source |
|---|---|---|---|
| Charge alaire des oiseaux (masse/surface d'aile) | 1 à 20 kg/m² | 138 espèces, 10 g à 10 kg ; plafond ≈ 25 kg/m² (Meunier 1951) ; papillon monarque 0,17 | **[2]** https://en.wikipedia.org/wiki/Wing_loading |
| Allongement (envergure²/surface), chauves-souris | 5 à 11 | | voir `biomecanique.md` § 4 |
| Allongement, grand albatros | ≈ 15,5 (8,55 kg, 3,01 m, 0,583 m²) | charge ≈ 14,7 kg/m² | **[calc]** sur des mesures **[2]** de Pennycuick 1996, https://cob.silverchair.com/jeb/article-pdf/199/7/1613/3391219/jexbio_199_7_1613.pdf |
| Vitesse de croisière des oiseaux | 8 à 23 m/s ; croît comme M^0,12 et charge^0,32 | 138 espèces | **[2]** Alerstam et al. 2007, https://journals.plos.org/plosbiology/article/info:doi/10.1371/journal.pbio.0050197 |
| Vitesse minimale de vol | V = √(2·M·g / (ρ·S·C_Lmax)) | ≈ 7 m/s à 5 kg/m², ≈ 12 m/s à 15 kg/m² avec C_Lmax = 1,6 **[NV]** | loi d'aérodynamique ; **[calc]** |
| Finesse en plané | moineau 4 ; goéland 10 ; sterne 12 ; albatros 20 | | **[2]** https://en.wikipedia.org/wiki/Lift-to-drag_ratio |
| Finesse, urubu noir en soufflerie | 11,6 à 13,9 m/s | un individu | **[2]** https://cob.silverchair.com/jeb/article/53/2/363/21469/Aerodynamics-of-Gliding-Flight-of-a-Black-Vulture |
| Battement | f = 1,08·M^(1/3)·g^(1/2)·b^-1·S^-1/4·ρ^-1/3 (b envergure m, S surface m²) | donne 2,46 Hz pour l'albatros (mesuré 2,49 ± 0,11) | **[2]** Pennycuick 1990, https://cob.silverchair.com/jeb/article/150/1/171/5695/Predicting-Wingbeat-Frequency-and-Wavelength-of ; contrôle **[calc]** |
| Strouhal en croisière (f·amplitude/vitesse) | 0,2 à 0,4 | oiseaux, chauves-souris, insectes, poissons, cétacés | **[2]** (résumé) Taylor, Nudds & Thomas 2003, https://www.biology.ox.ac.uk/node/1030831 |

**Ce que le jeu peut en faire**
- Choisir l'allure par le Froude, pas par la vitesse : une petite bête trotte quand une grande marche encore. Avec h = 0,5 m : course ou trot dès ≈ 1,6 m/s (Fr 0,5), galop vers 3,5 m/s (Fr 2,5) **[calc]**.
- La plus rapide n'est ni la plus petite ni la plus grosse : autour de 100 kg au sol selon Hirt.
- Grandir rend chaque kilomètre moins cher par kilo mais plus cher au total.
- Vol : la charge alaire fixe la vitesse minimale (décrochage, besoin de courir au décollage) ; l'allongement fixe la finesse et gêne la manœuvre.
- Battement et ondulation de nage : f = St·vitesse/amplitude avec St = 0,3, et l'animation devient crédible sans réglage à la main.

---

## 4. Sens

| Grandeur | Valeur | Plage ou remarque | Source |
|---|---|---|---|
| Champ total, cheval (proie) | ≈ 350°, dont ≈ 65° binoculaires | angle mort devant le nez (jusqu'à ≈ 1 m) et derrière | **[2]** https://en.wikipedia.org/wiki/Horse_eye |
| Champ total, lapin (proie) | ≈ 360° ; binoculaire 24 à 32° | angle mort sous le nez | **[2]** https://en.wikipedia.org/wiki/Rabbit ; recouvrement d'après Heesy 2004, https://pmc.ncbi.nlm.nih.gov/articles/PMC6632579/table/T1 |
| Champ total, chat (prédateur) | ≈ 200° ; binoculaire 98 à 140° | les sources divergent | **[2]** idem (table) et https://www.dvm360.com/view/vision-in-dogs-and-cats |
| Champ, chien | jusqu'à 270° chez les lévriers ; ≈ 180° chez les faces courtes | recouvrement : non trouvé | **[2]** https://en.wikipedia.org/wiki/Dog_anatomy |
| Effraie (hibou) | binoculaire ≈ 44° ; yeux fixes, tête à ±270° | | **[2]** Heesy 2004 (table) ; https://en.wikipedia.org/wiki/Owl |
| Pigeon | binoculaire 22 à 24° | | **[2]** idem ; Walls 1942 |
| Bécasse d'Amérique | ≈ 360° horizontal, 180° vertical | | **[2]** https://en.wikipedia.org/wiki/Bird_vision |
| Recouvrement, rapaces | nocturnes 50 à 70 % ; diurnes 30 à 50 % | pourcentage, pas des degrés | **[2]** idem |
| Forme de pupille | fente verticale : chasseur à l'affût ; horizontale : herbivore proie | 214 espèces terrestres ; des exceptions | **[2]** Banks et al. 2015, https://news.berkeley.edu/2015/08/07/pupil-shape-and-ecological-niche/ (voir aussi `yeux.md`) |
| Acuité (cycles par degré) | aigle d'Australie 140 ; humain ≈ 60 ; la plupart des oiseaux < 30 ; chien et chat 4 à 7 fois moins que l'humain ; insectes ≈ 1 ou moins | écart de 1 à 10 000 entre espèces | **[2]** Caves et al. 2018, https://today.duke.edu/2018/05/details-look-sharp-people-may-be-blurry-their-pets |
| Nuit, chat | voit avec ≈ 1/6 de la lumière nécessaire à l'humain ; tapetum, bâtonnets | au prix de la netteté | **[2]** https://en.wikipedia.org/wiki/Cat_senses |
| Nuit, cheval | ≈ 20 bâtonnets par cône ; adaptation lente au changement de lumière | | **[2]** Horse_eye (ci-dessus) |
| Taille d'œil | rapaces nocturnes ≈ 2,2 fois, rapaces diurnes 1,4 à 2 fois celle d'oiseaux de même masse ; autruche : 50 mm de long | | **[2]** Bird_vision (ci-dessus) |
| Odorat, équipement | chien 125 à 300 millions de récepteurs ; chat 45 à 200 ; humain ≈ 10 (chat) | | **[2]** Dog_anatomy, Cat_senses |
| Odorat, portée | ours polaire : trous de phoques jusqu'à ≈ 3 km (estimation) ; papillon mâle jusqu'à 4,5 km (vulgarisation) | dépend du vent ; fragile | **[2]** https://www.nature.com/articles/srep46332 ; https://www.livescience.com/animals/which-animal-has-the-best-sense-of-smell |
| Ouïe, étendue | humain 20 Hz à 20 kHz ; chien jusqu'à 45–60 kHz ; chat 64 kHz ; éléphant d'Asie 17 Hz à 10,5 kHz | | **[2]** Dog_anatomy, Cat_senses ; Heffner, https://www.utoledo.edu/al/psychology/research/psychobio/audiograms/elephant2.html |
| Tête et aigus | petite tête = aigus plus hauts (r = −0,79 sur 69 mammifères) | entre espèces seulement | **[2]** Heffner & Heffner, https://www.utoledo.edu/al/psychology/pdfs/comphearaudio/High_Freq_Hearing_preprint_version.pdf |
| Portée de cris | hurlement de loup : ≈ 1,4 km (imitation humaine, terrain), 3 km (captifs), > 6 km (loups d'Inde) ; appels d'éléphant ≥ 4 km | selon relief, bruit, météo | **[2]** https://pmc.ncbi.nlm.nih.gov/articles/PMC8909475 , https://pmc.ncbi.nlm.nih.gov/articles/PMC9099685 , https://pmc.ncbi.nlm.nih.gov/articles/PMC5804178 (attribution chiffre par chiffre non contrôlée) ; https://en.wikipedia.org/wiki/Perception_of_infrasound |

**Ce que le jeu peut en faire**
- Le choix des yeux devient un vrai arbitrage : côtés = presque tout le tour, avec peu de relief (≈ 30 à 65°) ; face = 100° et plus de relief, mais 160° d'aveugle dans le dos.
- Grands yeux et tapetum : voir la nuit, mais flou le jour et lent à s'adapter.
- Acuité en trois paliers suffit : "flou" (insecte), "moyen" (chat, chien), "perçant" (rapace).
- Odorat : portée en centaines de mètres à kilomètres, seulement sous le vent, avec retard. Ouïe : quelques kilomètres pour les graves, tout autour. Vue : la seule bloquée par le relief.
- Une petite créature entend des cris que la grosse n'entend pas : canal discret entre petits.

---

## 5. Régimes

### 5.1 Rendement d'assimilation (part de l'énergie de la nourriture qui est métabolisable)

| Mangeur et aliment | Rendement | Écart-type | Source |
|---|---|---|---|
| Mammifère, petits oiseaux et mammifères | 84 % | 6,5 | **[S]** US EPA 1993, tableau 4-3, https://rais.ornl.gov/documents/WEFHV1.PDF |
| Mammifère, poisson | 88 à 91 % | 1,1 | **[S]** idem |
| Mammifère, insectes | 87 % | 4,9 | **[S]** idem |
| Rongeurs, graines et noix | 85 % | 7,3 | **[S]** idem |
| Petits herbivores, herbes tendres | 73 % | 7,6 | **[S]** idem |
| Petits herbivores, herbe mûre | 41 % | 9,1 | **[S]** idem |
| Rapaces, proies à sang chaud | 78 % | 5,2 | **[S]** idem |
| Oiseaux, insectes | 72 % | 5,1 | **[S]** idem |
| Passereaux, graines sauvages | 75 % | 9 | **[S]** idem |
| Oiseaux, pulpe de fruit (avec graines) | 64 % (51 %) | 15 (15) | **[S]** idem |
| Oiseaux, herbes et feuilles | 47 % | 9,6 | **[S]** idem |
| Oiseaux, rameaux et aiguilles | 34 % | 5,3 | **[S]** idem |
| Oiseaux, plantes aquatiques | 23 % | 5,3 | **[S]** idem |
| Cheval, foin (matière sèche) | ≈ 50 % ; éléphant moins | | **[2]** https://www.ker.com/equinews/understanding-digestion-in-the-horse-comparative-approach/ |
| Protéines et graisses seules | pas d'écart net entre carnivores, omnivores, herbivores (157 espèces) | la différence vient surtout des fibres | **[2]** (résumé) 2017, https://read.qxmd.com/read/28627066/little-differences-in-digestive-efficiency-for-protein-and-fat-in-mammals-of-different-trophic-guilds-and-digestive-strategies-data-constraints-or-fundamental-functional-similarity |

### 5.2 Temps, intestin, charogne

| Grandeur | Valeur | Remarque | Source |
|---|---|---|---|
| Lion | ≈ 20 h/j inactif ; ≈ 50 min/j à manger | gros repas espacés | **[2]** https://en.wikipedia.org/wiki/Lion |
| Éléphant | jusqu'à 300 kg/j, moins de la moitié digéré ; cherche à manger jour et nuit à parts à peu près égales | heures par jour : non trouvé de fiable | **[2]** https://en.wikipedia.org/wiki/Elephant ; Owen-Smith 1988 |
| Panda géant (carnivore devenu mangeur de bambou) | 9 à 14 kg de pousses/j, digestion de la cellulose très faible | | **[2]** https://en.wikipedia.org/wiki/Giant_panda |
| Intestin / longueur du corps | chien ≈ 6 ; bœuf ≈ 20 ; mouton et chèvre ≈ 25 | grand recouvrement entre régimes ; ratio dépendant aussi de la taille | **[2]** Habel 1975, https://bionumbers.hms.harvard.edu/bionumber.aspx?id=112407 ; chien : Vever 1918, cité par https://d.lib.msu.edu/etd/13661/FULL_TEXT/view |
| pH de l'estomac des vautours (après repas) | 2,0 à 5,6 (urubu noir) ; 2,9 à 3,5 (urubu à tête rouge) | très acide, pas "pH 1" | **[2]** Roggenbuck et al. 2014, https://repository.si.edu/items/01bf0d13-4d68-46a4-980a-d82a3f640496/full |
| Défenses des charognards | plus d'anticorps antibotuliques chez les charognards obligés ; aucun appui à l'idée que manger vite protège | 4 hypothèses sur 8 un peu soutenues | **[2]** Blumstein et al. 2017, https://blumsteinlab.eeb.ucla.edu/wp-content/uploads/sites/104/2017/05/Blumstein_etal_2017_JWD.pdf |
| Probabilité de tomber malade par repas de charogne | non trouvé | | |
| Temps de repas selon régime, en moyenne | non trouvé | | |

**Ce que le jeu peut en faire**
- Régime = rendement : viande ≈ 85 %, graines ≈ 80 %, herbe tendre ≈ 70 %, herbe mûre et feuilles ≈ 40–50 %, bois fin ≈ 35 %.
- L'herbivore ne manque pas de nourriture mais de temps : il passe la journée à brouter, exposé. Le carnivore mange en une fois et se repose.
- Omnivore : accès à tout, sans le long intestin ; rendement faible sur les fibres. Valeur chiffrée propre à l'omnivore : réglage de jeu **[NV]**.
- Charogne : énergie facile, risque qui croît avec l'âge de la carcasse (forme du risque **[NV]**) ; un estomac "de vautour" en mutation le réduit.

---

## 6. Écologie

| Grandeur | Valeur ou loi | Plage | Source |
|---|---|---|---|
| Transfert entre niveaux trophiques | ≈ 10 % | ordre de grandeur, page sans référence pour ce chiffre | **[2]** https://en.wikipedia.org/wiki/Trophic_level |
| Densité des mammifères herbivores | log D = −0,75·log(masse en g) + 4,23 ; D en individus/km² | 307 espèces, r = −0,86 ; environ un ordre de grandeur de dispersion | **[S]** Damuth 1981, https://pdodds.w3.uvm.edu/files/papers/others/1981/damuth1981a.pdf |
| Énergie utilisée par une population | à peu près indépendante de la taille | herbivores | **[S]** idem |
| Densités **[calc]** | 1 kg : 95/km² ; 10 kg : 17 ; 100 kg : 3 ; 1 t : 0,5 | | d'après idem |
| Carnivores et proies | ≈ 90 kg de carnivore pour 10 000 kg de proies (≈ 0,9 %) ; nombre ∝ masse^-0,75 | toutes tailles de carnivores | **[2]** (résumé) Carbone & Gittleman 2002, https://pmc.ncbi.nlm.nih.gov/articles/PMC3061189 |
| Biomasse prédateurs selon proies | prédateurs ∝ proies^0,75 : les milieux riches ont proportionnellement moins de prédateurs | 2260 écosystèmes | **[2]** Hatton et al. 2015, https://sciencedaily.com/releases/2015/09/150903142039.htm |
| Réussite de chasse : loup, dhole | ≈ 20 % | | **[2]** https://en.wikipedia.org/wiki/Hunting_success (pour toutes ces lignes) |
| Hyène tachetée ; chat | ≈ 30 % | | **[2]** idem |
| Faucon pèlerin ; grand requin blanc | ≈ 47–48 % | | **[2]** idem |
| Lion | 8 à 57 % | groupe, lumière, milieu | **[2]** idem |
| Tigre ; léopard | 5 à 50 % ; 14 à 38 % | | **[2]** idem |
| Guépard ; lycaon | moyennes 43 % et 31 % | 20 à 100 % | **[2]** idem |
| Chat à pieds noirs ; marsouin | 60 % ; 90 % | | **[2]** idem |
| Libellule ; hippocampe | 76–97 % ; 84–94 % | | **[2]** idem |
| Distance de fuite, oiseaux | moyenne 16,8 ± 12,7 m | 3,4 à 65,5 m ; 150 espèces | **[S]** Blumstein 2006, https://blumsteinlab.eeb.ucla.edu/wp-content/uploads/sites/104/2017/05/Blumstein2006-AB.pdf |
| Effet de la taille sur la fuite | les gros fuient de plus loin, mais la masse n'explique que 4 à 7 % de la variation | | **[S]** idem |
| Effet de la distance de départ de l'approche | facteur dominant : repérée de loin, la proie part de plus loin | | **[S]** idem |
| Facteurs d'alerte (toutes proies) | vitesse, taille, approche directe du prédateur, éloignement du refuge, expérience | | **[2]** Stankowich & Blumstein 2005, https://blumsteinlab.eeb.ucla.edu/wp-content/uploads/sites/104/2017/05/Stankowich_etal_2005.pdf |

**Ce que le jeu peut en faire**
- Peuplement de la rive : beaucoup de petits, très peu de grands, et de l'ordre de 1 kg de chasseur pour 100 kg de gibier.
- Chaque échec de chasse est normal : viser 20 à 50 % de réussite pour un chasseur adulte, bien moins pour un débutant (réglage **[NV]**).
- Fuite : distance de base liée à la taille, augmentée par la course, la ligne droite et l'éloignement de l'abri. S'approcher lentement et en biais doit payer.
- Une proie commune ne doit pas fuir à distance fixe : tirer la distance dans une large plage par espèce et par individu.

---

## 7. Bioacoustique

| Grandeur | Valeur ou loi | Plage | Source |
|---|---|---|---|
| Fréquence dominante de l'appel | f ∝ M^-0,4 (optimum de portée) | ajusté sur ≈ 10⁶ d'écart de masse, grande dispersion | **[S]** Fletcher 2004, https://www.phys.unsw.edu.au/music/people/publications/Fletcher2004.pdf |
| Loi concurrente (simple mise à l'échelle) | f ∝ M^-0,33 | les données ne départagent pas les deux | **[S]** idem |
| Portée de communication | ∝ M^0,6 à effort comparable | prédiction, non testée dans l'article | **[S]** idem |
| Insectes stridulants | f ∝ M^-0,36 ; portée ∝ M^0,53 ; souvent 3 à 5 kHz | | **[S]** idem |
| Mammifères aquatiques | f ∝ M^-0,6 (théorie) | | **[S]** idem |
| Formants (résonances du conduit) | centre ≈ 10 fois la fondamentale ; baissent quand le conduit s'allonge | | **[S]** idem |
| Milieu boisé ou herbeux | optimum plus grave qu'en air libre | ajustement discuté par l'auteur | **[S]** idem |
| Repères (lus sur la figure 3, **[NV]**) | souris : quelques kHz ; chat ≈ 1 kHz ; chien 200 à 600 Hz ; éléphant 20 à 70 Hz | | idem |

**Ce que le jeu peut en faire**
- Hauteur d'un cri = f_réf·(M/M_réf)^-0,4 : dix fois plus lourd, 2,5 fois plus grave **[calc]**. Mille fois plus lourd, seize fois plus grave.
- La voix annonce la taille avant qu'on voie la créature ; une résonance rallongée (long cou, sac vocal) permet de "mentir" sur sa taille.
- Portée du cri liée à la masse : doubler la masse porte environ 1,5 fois plus loin **[calc]**.
- Voir `voix-creatures.md` pour la synthèse.

---

## Ce qui reste faible ou manquant

- Non trouvé : budget ATP d'une cellule, battement des cils, recouvrement binoculaire du chien, temps de repas moyen par régime, risque chiffré de la charogne, distances de fuite des mammifères en mètres, portée d'odorat solide.
- À confirmer à la source avant d'en faire une règle dure : rapports proie/prédateur (Hansen 1994), seuils de Froude des quadrupèdes, coût du transport (Taylor 1982), longévité (unité), intestin, réussite de chasse.
- Domaines limités : Stahl et Nagy portent sur les mammifères et oiseaux ; aucune de ces lois ne vaut pour les invertébrés ni pour des corps inventés sans choix explicite.
- Les tables AE de l'EPA et les lois de nourriture sont des moyennes de groupe, issues de travaux des années 1980.
