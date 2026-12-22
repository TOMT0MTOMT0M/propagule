# Biomécanique des créatures : faits, formules, ordres de grandeur

Fiche de référence pour le corps, les allures et les compétences. Elle sert à `docs/propositions/corps-et-competences.md`.

## Comment lire cette fiche

Niveau de confiance de chaque affirmation :

- **[V]** vu dans une recherche web de cette étude (résumé ou extrait de la source liée ; l'article n'a en général **pas** été lu en entier) ;
- **[C]** connaissance classique de manuel, citée de mémoire, à vérifier avant de graver un chiffre ;
- **[?]** incertain, approximation grossière ou calibrage possible seulement pour le jeu.

Notations : M masse (kg), L longueur de patte, hanche au sol (m), v vitesse (m/s), g = 9,81 m/s², ρ masse volumique (air 1,2 ; eau 1000 kg/m³), S surface (m²), b envergure (m), f fréquence (Hz).

## 1. Lois d'échelle

### 1.1 Carré et cube

À forme égale, une longueur ℓ donne une surface en ℓ² et une masse en ℓ³. La force d'un muscle ou la résistance d'un os suit sa section (ℓ²), le poids suit le volume (ℓ³). Le rapport force / poids varie donc comme M^(-1/3) : multiplier la masse par 1000 divise ce rapport par 10. [C]

- Contrainte dans un os d'appui : σ ≈ k · M · g / A (A section de l'os, m²).
- Trois modèles d'allométrie pour le diamètre d et la longueur l d'un os : similitude géométrique (d ∝ M^0,33, l ∝ M^0,33), similitude élastique de McMahon, résistance au flambage (d ∝ M^0,375, l ∝ M^0,25), similitude de contrainte. [V]
- Les bovidés suivent à peu près la similitude élastique ; sur toute la gamme des mammifères et des oiseaux, les os sont plutôt proches de la similitude géométrique. [V]
- La compensation vient surtout de la **posture** : les grands animaux se tiennent plus droits, ce qui augmente le bras de levier utile des muscles et réduit la force à fournir. Le coefficient de sécurité des os reste d'environ 2 à 4 quelle que soit la masse (Biewener 1989, 1990, 2005). [V] Au-delà d'environ 300 kg, la posture ne suffit plus et les os épaississent plus que la forme ne le voudrait. [V]

Sources : [Biewener, sécurité des os des mammifères](https://www.sccs.swarthmore.edu/users/08/bblonder/phys120/docs/biewener.pdf) ; [posture et allométrie, synthèse](https://pmc.ncbi.nlm.nih.gov/articles/PMC3390530).

Conséquence de jeu : une grande bête doit avoir des pattes en colonne et plus épaisses ; une petite peut avoir des pattes grêles et écartées.

### 1.2 Fréquence de foulée et similitude dynamique

Le **nombre de Froude** compare l'inertie à la pesanteur dans une patte qui agit comme un pendule inversé :

  Fr = v² / (g · L)  (sans unité)

Alexander et Jayes (1983) posent que des animaux de forme voisine se déplacent de façon semblable à Fr égal. [V] L'hypothèse tient surtout pour les mammifères coureurs de plus d'environ 5 kg ; elle est nécessaire mais pas suffisante. [V] Sources : [Alexander & Jayes 1983, J. Zool.](https://doi.org/10.1111/j.1469-7998.1983.tb04266.x) ; [discussion](https://pmc.ncbi.nlm.nih.gov/articles/PMC6224478).

| Transition | Fr | Confiance |
|---|---|---|
| marche → course chez l'humain | ≈ 0,5 | [V] |
| marche → trot chez un quadrupède | ≈ 0,3 à 0,5 | [C] |
| trot → galop | ≈ 2 à 3 | [C] |
| plafond mécanique de la marche à pendule inversé | 1 | [C] |

Longueur de foulée relative (Alexander 1976, pistes de dinosaures) : λ / L ≈ 2,3 · Fr^0,3. [C] La fréquence s'en déduit : f = v / λ.

Fréquence à allure équivalente (dont la transition trot-galop) : f ∝ M^(-0,14 à -0,15), mesurée de 16 g à 200 kg ; l'énergie par kilogramme et par foulée y est à peu près indépendante de la masse (Heglund & Taylor 1988). [V] Un article de synthèse donne -0,21 : à vérifier sur l'original. [?] Source : [Heglund & Taylor 1988](https://cob.silverchair.com/jeb/article-split/138/1/301/5532/Speed-Stride-Frequency-and-Energy-Cost-Per-Stride).

Exemples : une souris trotte vers 8 à 10 foulées par seconde, un chien vers 2 à 3, un cheval vers 1,3 à 1,5. [C]

### 1.3 Vitesse maximale

Elle ne croît pas sans fin avec la taille. Hirt et al. (2017) montrent une courbe en cloche, valable pour la course, le vol et la nage : les muscles rapides ont une réserve d'énergie limitée, et les très gros animaux l'épuisent avant d'atteindre leur vitesse théorique. Les plus rapides sont de taille intermédiaire (guépard, faucon, marlin). [V] Source : [Hirt et al. 2017, Nature Ecol. Evol.](https://www.nature.com/articles/s41559-017-0241-4). Les coefficients de l'article n'ont pas été récupérés.

Ordres de grandeur [C] : lézard de 20 g, 3 à 5 m/s ; lièvre, 18 m/s ; guépard (50 kg), 25 à 29 m/s ; cheval, 18 m/s ; éléphant, 6 à 7 m/s.

### 1.4 Coût du transport

Énergie pour déplacer 1 kg sur 1 m (J·kg⁻¹·m⁻¹). Course sur pattes (Taylor, Heglund & Maloiy 1982, plus de 90 espèces, 7 g à 260 kg) :

  CoT ≈ 10,7 · M^(-0,32)

L'exposant est confirmé [V] ; le coefficient vient d'une citation de seconde main [V, indirect]. Source : [Taylor et al. 1982](https://cob.silverchair.com/jeb/article-pdf/2432742/jexbio_115_1_253.pdf).

| M | CoT | Puissance métabolique à 2 m/s (hors repos) |
|---|---|---|
| 0,1 kg | 22 | 4,5 W |
| 1 kg | 11 | 21 W |
| 30 kg | 3,6 | 216 W |
| 600 kg | 1,4 | 1,7 kW |

Comparaison [C] : à masse égale, nager en profondeur (poisson) coûte moins que voler, qui coûte moins que courir. Nager en surface coûte cher (vagues).

Métabolisme de repos (Kleiber) : P ≈ 3,4 · M^0,75 W. [C] C'est déjà la formule du code (`creature_core/src/stats.rs`). La capacité aérobie maximale vaut souvent 10 fois le repos, jusqu'à 30 chez les athlètes (chien, cheval, antilope). [C]

## 2. Squelette

### 2.1 Segments et articulations

Un membre de tétrapode : ceinture (épaule, bassin), segment proximal (humérus, fémur), segment moyen (radius-ulna, tibia-fibula), autopode (main, pied). [C]

| Articulation | Degrés de liberté | Exemple |
|---|---|---|
| sphérique | 3 | hanche, épaule |
| charnière | 1 | coude, genou (surtout) |
| condylienne ou en selle | 2 | poignet, base du pouce |
| pivot | 1 (torsion) | cou, avant-bras |
| vertébrale | petits angles sur 3 axes, cumulés sur la colonne | tronc, queue |

Trois manières de poser le pied [C] : plantigrade (toute la plante, stabilité et appui, ours), digitigrade (sur les doigts, patte fonctionnelle plus longue, chien), onguligrade (sur la pointe, sabot, coureurs d'endurance). Les coureurs allongent les segments distaux et les allègent (muscles groupés près du tronc, longs tendons) ; les fouisseurs et les animaux de force font l'inverse.

### 2.2 Posture écartée ou dressée

- **Écartée** (lézard, salamandre) : membres sur le côté, corps qui ondule latéralement, centre de masse bas, très stable ; les muscles travaillent pour ne pas s'effondrer. Allures à séquence diagonale. [V pour la séquence]
- **Dressée** (mammifères, oiseaux, dinosaures) : membres sous le corps, os en compression, supporte de grandes masses et l'endurance. Mammifères : surtout séquence latérale ; singes arboricoles : séquence diagonale. [V]
- **Contrainte de Carrier** : beaucoup de reptiles écartés peinent à courir et respirer en même temps, la flexion latérale comprimant un poumon puis l'autre ; ils courent par à-coups. [V partiel] Certains la contournent (varans). Source : [article « Gait », synthèse](https://en.wikipedia.org/wiki/Gait).

### 2.3 Colonne et queue

- Au galop, la flexion-extension de la colonne allonge la foulée et agit sur les viscères comme un piston respiratoire ; les muscles du dos sont recrutés pour étendre la colonne. [V] Source : [Schilling, muscles épaxiaux](https://carrier.biology.utah.edu/Dave's%20PDF/Schilling%20epaxial%20muscles.pdf).
- Au pas, la flexion latérale se propage en onde le long du tronc. [V]
- La queue règle l'attitude : des lézards bondissants la balancent pour transférer du moment cinétique et corriger le tangage en l'air (Libby et al. 2012). [V] Source : [Libby et al. 2012, Nature](https://faculty.washington.edu/minster/bio_inspired_robotics_2018/papers/libby_moore_siu_li_cohen_justufi_full_tail_assisted_pitch_lizards_robots_nature2012.pdf). Le guépard s'en sert pour les virages et le freinage (Patel et al. 2016, vu de seconde main). [V, indirect]
- Autres rôles [C] : contrepoids d'un bipède, nageoire, cinquième appui (kangourou), préhension, gouvernail en vol plané.

## 3. Muscles

### 3.1 Force, vitesse, longueur

- **Force maximale** = tension spécifique × section physiologique : F = σ · A. Valeur usuelle chez les vertébrés : σ ≈ 0,2 à 0,3 MPa (200 à 300 mN/mm²) [C] ; arthropodes 0,3 à 0,7 MPa, certains mollusques jusqu'à 1,4 MPa (Rospars & Meyer-Vernet 2016, 329 valeurs publiées). [V] Source : [Rospars & Meyer-Vernet 2016](https://pmc.ncbi.nlm.nih.gov/articles/PMC4968477).
- **Raccourcissement** : environ 20 à 30 % de la longueur des fibres est utile par contraction. [C] Plus les fibres sont longues, plus le muscle va loin et vite ; plus elles sont nombreuses et courtes (muscle penné), plus il est fort.
- **Vitesse maximale** : de l'ordre de 2 à 10 longueurs de fibre par seconde selon le type de fibre et la taille (plus rapide chez les petits). [?]
- **Courbe force-vitesse de Hill** : (F + a)(v + b) = (F₀ + a) · b. La force chute quand la vitesse monte ; la puissance est maximale autour de 0,3 F₀. [V] Source : [revue sur l'équation de Hill](https://rupress.org/jgp/article/142/6/561/43161/Hill-s-equation-of-muscle-performance-and-its). En freinage (muscle étiré), la force dépasse F₀ d'environ 40 %. [V]
- **Travail par contraction** : 50 à 80 J par kg de muscle. [C]

### 3.2 Puissance

- Ordre de grandeur classique du maximum : environ 250 W/kg (Weis-Fogh & Alexander 1977). [V] Des muscles spécialisés font davantage (caille au décollage : environ 400 W/kg en moyenne sur un cycle, Askew & Marsh). [V]
- Oiseaux : 60 à 150 W/kg en croisière, jusqu'à 400 au décollage ; insectes et colibris en stationnaire : environ 100 W/kg. [V] Source : [Tobalske 2007](https://cob.silverchair.com/jeb/article-pdf/210/18/3135/1258667/3135.pdf).
- Rendement du muscle (métabolique → mécanique) : 20 à 25 % au mieux. [C]

### 3.3 Bras de levier

À une articulation : couple τ = F · r_in. Force au bout du membre : F_out = F · r_in / r_out. Vitesse au bout : v_out = v_muscle · r_out / r_in. Le produit force × vitesse ne change pas : un levier choisit entre force et vitesse, il ne crée pas de puissance. [C]

- Fouisseur : r_in / r_out ≈ 0,2 à 0,3 (olécrane long). Coureur : ≈ 0,05 à 0,1. [?]

### 3.4 Tendons et ressorts

Un tendon étiré stocke de l'énergie (environ 2 à 3 kJ par kg de tendon, avec environ 90 % restitués) [C] et la rend plus vite que le muscle ne pourrait la produire. Deux usages :

- **économie** : rebond en course (kangourou, cheval), qui réduit le travail musculaire ;
- **amplification** : catapulte chargée lentement puis libérée (puce, criquet, cercope). [V]

## 4. Vol

### 4.1 Grandeurs de base

- **Charge alaire** : Q = M·g / S (N/m²). Forte charge : vol rapide, décollage et atterrissage difficiles.
- **Allongement** : AR = b² / S. Fort (long et étroit) : plané économique ; faible (court et large) : manœuvrable, décollage facile.
- **Vitesse minimale** : v_min = √(2·M·g / (ρ·S·C_Lmax)), C_Lmax ≈ 1,5 en régime stationnaire. [C]
- **Traînée** : C_D = C_D0 + C_L² / (π·e·AR). [C]
- **Finesse maximale** (distance parcourue / hauteur perdue) : (L/D)max = ½·√(π·e·AR / C_D0). [C]

Chez les chauves-souris, l'allongement et la charge alaire prédisent largement le mode de vie en vol (Norberg & Rayner 1987, plus de 200 espèces) ; AR typique de 5 à 11 ; S ∝ M^0,64 environ. [V] Source : [vol des chauves-souris, synthèse](https://en.wikipedia.org/wiki/Bat_flight).

| Animal [C] | M | S (m²) | b (m) | Q (N/m²) | AR |
|---|---|---|---|---|---|
| pigeon | 0,35 kg | 0,063 | 0,67 | 55 | 7 |
| cygne | 10 kg | 0,65 | 2,4 | 150 | 9 |
| vautour | 8 kg | 1,0 | 2,6 | 80 | 7 |
| albatros | 8,5 kg | 0,6 | 3,1 | 140 | 15 |

### 4.2 Puissance et limite de masse

La courbe de puissance en fonction de la vitesse est en U : induite (porter le poids, forte à basse vitesse) + profil + parasite (croissant en v³). [V] Source : [Tobalske 2007](https://cob.silverchair.com/jeb/article-pdf/210/18/3135/1258667/3135.pdf).

- Puissance induite idéale en stationnaire : P = √((M·g)³ / (2·ρ·A)), A = π·b²/4 (disque balayé). [C]
- La puissance requise croît à peu près comme M^(7/6), la puissance disponible moins vite (la fréquence de battement baisse avec la taille). Il existe donc un plafond. [C]
- Les plus lourds oiseaux volants actuels : outardes, environ 11 à 19 kg (record signalé vers 21 kg). [V] Source : [outarde kori](https://en.wikipedia.org/wiki/Kori_bustard). Les ptérosaures géants ont peut-être dépassé 200 kg, avec un décollage à quatre membres et surtout du vol plané (Witton & Habib 2010) ; hypothèse discutée, non revérifiée ici. [?]

### 4.3 Battement

Fréquence en croisière (Pennycuick 1990, 32 espèces d'oiseaux) : f = 1,08 · M^(1/3) · g^(1/2) · b^(-1) · S^(-1/4) · ρ^(-1/3). [V] Sources : [Pennycuick 1990](https://cob.silverchair.com/jeb/article/150/1/171/5695/Predicting-Wingbeat-Frequency-and-Wavelength-of), révisé en [1996](https://cob.silverchair.com/jeb/article-pdf/199/7/1613/3391219/jexbio_199_7_1613.pdf). Ordres de grandeur [C] : moustique 500 Hz, abeille 230 Hz, colibri 50 Hz, pigeon 6 à 8 Hz, cygne 3 Hz, grand papillon 8 à 10 Hz.

Le Strouhal en croisière (voir 5.2) est aussi de 0,2 à 0,4 chez les oiseaux, chauves-souris et insectes. [V]

### 4.4 Plané et ascendances

- Taux de chute w = v · (C_D / C_L). Le plané devient un vol « gratuit » si l'air monte plus vite que w.
- Dans un thermique, l'oiseau vole près de la vitesse de chute minimale et vire incliné (environ 24° calculés par Pennycuick pour les vautours). [V] Source : [vautours et thermiques](https://hal.umontpellier.fr/hal-02393999/document).
- **Vol de pente** : vent qui remonte sur une falaise. **Vol dynamique** (albatros) : énergie tirée du gradient de vent au-dessus de la mer. [C] Cadre commun : [Taylor et al. 2016](https://www.biology.ox.ac.uk/node/1031751). [V]

### 4.5 Décollage

[C] Les petits sautent et battent (le saut donne l'essentiel de la vitesse initiale chez beaucoup d'oiseaux) ; les gros courent contre le vent, pataugent sur l'eau ou se laissent tomber d'un perchoir. Les chauves-souris se lâchent souvent, ou bondissent avec leurs avant-bras.

### 4.6 Types d'ailes

- **Insecte** : membrane sans muscle interne, mue à la base ; bas nombre de Reynolds, portance augmentée par un **tourbillon de bord d'attaque** (Ellington et al. 1996) ; claquement-séparation chez les tout petits ; muscles de vol synchrones (5 à 200 Hz) ou asynchrones (jusqu'à plus de 1000 Hz). [V] Source : [Ellington et al. 1996](https://www.doi.org/10.1038/384626A0).
- **Oiseau** : bras court, plumes remplaçables, envergure et forme réglables, pattes libres. [C]
- **Chauve-souris** : membrane tendue entre des doigts très longs, nombreuses articulations, très manœuvrable ; marche possible mais contrainte. [C]
- **Membrane de planeur** (patagium entre membres et flancs) : écureuils volants, phalangers, colugos, lézards *Draco* (côtes allongées). [C]

### 4.7 Planeurs

- Phalangers volants : finesse d'environ 1,8 à 2,2 (Jackson 2000 et travaux voisins). [V] Écureuils volants : charge alaire d'environ 30 (petits) à 110 N/m² (grands), finesse sous 3 ; les gros doivent planer plus vite. [V] Source : [plané des écureuils volants](https://pmc.ncbi.nlm.nih.gov/articles/PMC3565731).
- *Draco* règle les forces surtout en inclinant son corps. [V] Une charge alaire faible permet d'atteindre un plané stabilisé plus vite. [V]

## 5. Nage

### 5.1 Modes de propulsion

| Mode | Principe | Exemples | Rendement |
|---|---|---|---|
| anguilliforme | onde sur tout le corps | anguille | bon à basse vitesse, manœuvrable [C] |
| carangiforme | onde sur le tiers arrière | la plupart des poissons | bon compromis [C] |
| thunniforme | queue en croissant qui oscille, corps rigide | thon, requin rapide, dauphin (battement vertical) | hydrofoil, plus de 80 % [V] |
| rame (pagaie) | traînée des pattes | chien, canard | environ 33 % [V] |
| ailes sous l'eau | portance | manchot, tortue marine | élevé [C] |
| jet | expulsion d'eau | calmar, méduse | coûteux ; 20 à 40 % chez de très petits calmars [V] |

Sources : [Fish 1996, de la rame à la portance](https://health-sciences.wcupa.edu/sciences-mathematics/biology/fFish/documents/1996AZ-Transitions.pdf) ; [propulsion par jet des calmars](https://strathprints.strath.ac.uk/81737/1/Zhu_Xiao_BB_2022_Physics_and_applications_of_squid_inspired_jetting.pdf). Le classement anguilliforme à thunniforme est classique (Sfakiotakis et al. 1999). [C]

### 5.2 Nombre de Strouhal

  St = f · A / U  (f fréquence de battement, A amplitude crête à crête, U vitesse)

Dauphins, requins et poissons en croisière : 0,2 < St < 0,4, zone de meilleur rendement (Taylor, Nudds & Thomas 2003). [V] Source : [Taylor et al. 2003, Nature](https://doi.org/10.1038/nature02000). Pour le jeu : U ≈ f · A / 0,3. Amplitude de queue d'un poisson : environ 0,2 longueur de corps. [C]

### 5.3 Traînée, forme, flottabilité

- D = ½ · ρ · U² · S_mouillée · C_D. Puissance à fournir P = D · U / η. La vitesse croît donc comme la racine **cubique** de la puissance.
- Corps fuselé : longueur / diamètre ≈ 4,5 minimise la traînée à volume donné. [C]
- En surface, la traînée de vague peut être plusieurs fois plus forte qu'en profondeur. [C]
- Densité : tissus ≈ 1,05 à 1,06 g/cm³, os ≈ 1,8, graisse ≈ 0,9, eau douce 1,0, mer 1,025. [C] Compensation : vessie natatoire (environ 5 % du volume en mer, 7 % en eau douce), gros foie huileux (requins), poumons, air sous le plumage. Sans compensation, il faut nager pour ne pas couler, ou marcher au fond. [C]

## 6. Saut

### 6.1 Pourquoi la hauteur dépend peu de la taille (Borelli)

Énergie fournie ∝ masse de muscle ∝ M ; énergie nécessaire = M·g·h. Donc

  h ≈ w · φ / g

avec w le travail par kg de muscle (J/kg), φ la fraction de la masse qui est muscle sauteur. Avec w = 60 J/kg et φ = 0,15 : h ≈ 0,9 m, quelle que soit la taille. [C] pour les chiffres ; [V] pour le principe (Borelli 1680). Source : [effet de l'échelle sur le saut](https://www.ncbi.nlm.nih.gov/pmc/articles/PMC3731318/).

### 6.2 La puissance change tout chez les petits

La durée de poussée est t = 2·s / v (s course de poussée des pattes, v vitesse de décollage). Les petits ont s minuscule, donc t très court, donc une puissance impossible pour un muscle direct. Solution : **catapulte élastique** (puce, criquet, cercope), la puissance dépassant de très loin celle du muscle seul (Bennet-Clark & Lucey 1967 ; Bennet-Clark 1975 ; Burrows 2003). [V] Source : [Burrows 2003, cercope](https://doi.org/10.1038/424509a).

Puissance comme seule limite : ½·M·v² = P_spec·φ·M·(2s/v), d'où v³ = 4·P_spec·φ·s.

L'air freine les petits sauteurs : la puce atteint environ 0,1 m avec 80 % de l'idéal, le criquet 0,35 m avec plus de 90 % (Bennet-Clark & Alder 1979). [V] Galago (petit primate, environ 0,25 kg) : saut de plus de 2 m grâce à l'amplification élastique. [C]

## 7. Fouissage

- Le fouissage coûte 360 à 3400 fois plus d'énergie par mètre que la marche (selon taille, adaptations et sol). [V] Vleck (1979, gaufre) modélise le coût selon le sol et la géométrie du terrier, et observe que l'animal choisit des galeries proches du coût minimal. [V] Source : [revue sur les fouisseurs](https://pmc.ncbi.nlm.nih.gov/articles/PMC5057207).
- Techniques [C], appuyées sur [V] pour les dents et l'humérus : **gratter** (griffes longues, olécrane long, chien, blaireau), **rotation de l'humérus** (taupe, mains larges en pelle), **dents** (rats-taupes, certains gaufres, plus économiques en sol dur), **tête-bélier** (amphisbènes), **corps hydrostatique** (vers), **nage dans le sable** (lézards des sables).
- Griffes de fouisseur [C] : longues, larges, peu courbées. Griffes de grimpeur : courtes, très courbées, pointues.
- Résistance du sol à la pénétration [?] (ordres de grandeur d'agronomie, non revérifiés) : sable meuble ou litière 0,1 à 0,5 MPa ; terre franche 0,5 à 2 MPa ; argile sèche tassée 2 à 5 MPa ; roche plus de 10 MPa. Les racines sont arrêtées vers 2 à 3 MPa.
- Pression sous la griffe : p = F_out / A_contact. Si p dépasse la résistance, le sol est entamé.
- Débit : V̇ ≈ η · P / R (R résistance en Pa = J/m³, η rendement 0,1 à 0,3 [?]). Avance = V̇ / section du tunnel.
- Des animaux fluidisent ou desserrent le sol par mouvements cycliques (couteau, mollusque bivalve), bien plus économes qu'une poussée statique. [V]

## 8. Grimper et s'accrocher

| Mécanisme | Principe | Limite |
|---|---|---|
| griffes | accrochage dans les aspérités | surfaces rugueuses ; usure [V] |
| préhension (mains, queue) | pince autour d'une branche | diamètre de branche [C] |
| pelotes adhésives | forces moléculaires, poils très fins | gecko, environ 100 à 300 g au maximum [C] |
| ventouses, mucus | succion, adhésion humide | surfaces lisses, petites masses [C] |

- La surface adhésive doit croître bien plus vite que le corps (225 espèces, sept ordres de grandeur de masse) ; un humain devrait avoir environ 40 % de sa peau en pelotes (Labonte et al. 2016). [V] Source : [Labonte et al. 2016, PNAS](https://pmc.ncbi.nlm.nih.gov/articles/PMC4747726).
- Les griffes, plus raides, résistent mieux à l'usure que les pelotes. [V] Source : [Labonte & Federle 2015](https://pmc.ncbi.nlm.nih.gov/articles/PMC4275900).
- Coût : chez des primates de moins de 0,5 kg, grimper 1 m coûte autant par kg que marcher 1 m ; chez les grands, grimper coûte relativement bien plus (Hanna et al. 2008). [V] Source : [résumé SICB](https://sicb.org/?p=31328). La puissance verticale minimale est M·g·v.

## 9. Marche à 0, 2, 4, 6, 8 pattes

**Vocabulaire** [C] : facteur d'appui β = fraction du cycle où un pied touche le sol (marche β > 0,5 ; course β < 0,5) ; phase = décalage d'une patte dans le cycle. Stabilité statique : la projection du centre de masse reste dans le polygone d'appui (au moins trois points). Stabilité dynamique : tient grâce à l'élan.

| Pattes | Allures | Stabilité |
|---|---|---|
| 2 | marche, course, saut à pieds joints | dynamique ; larges pieds ou queue contrepoids |
| 4 | pas (β ≈ 0,75 ; arrière gauche, avant gauche, arrière droit, avant droit, décalés d'un quart), trot (diagonales), amble, galop, bond | statique au pas lent, dynamique ensuite |
| 6 | tripode alterné ; en lent, onde métachronale de l'arrière vers l'avant | statique en permanence à β ≥ 0,5 |
| 8 | tétrapodes alternés | très stable |
| nombreuses | ondes métachronales le long du corps | très stable |

Les allures symétriques se décrivent par le facteur d'appui et le décalage avant-arrière (Hildebrand) ; galop et bond, asymétriques, non. [V]

**Sans pattes** [V] : ondulation latérale (serpentin) ; accordéon (concertina), plus coûteux que les autres ; déplacement latéral en boucles (sidewinding), sur sable meuble ou chaud ; rectiligne, par glissement de la peau sur les côtes. Jayne (2020) en distingue en fait onze variantes. Source : [Jayne 2020](https://pmc.ncbi.nlm.nih.gov/articles/PMC7391877/).

## Ce qui reste incertain

- Les chiffres marqués [C] et [?] n'ont pas été revérifiés sur source primaire ; en priorité : σ musculaire, vitesse maximale des fibres, résistance des sols, rapports de levier, seuils de Froude des quadrupèdes.
- La plupart des sources [V] n'ont été vues qu'en résumé.
- La courbe de vitesse maximale de Hirt et al. et le lancement des grands ptérosaures n'ont pas été examinés en détail.
- Les lois d'échelle sont des tendances à un facteur 2 près : pour le jeu, ce sont des formes de courbes, pas des vérités au pour cent.
