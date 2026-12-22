# Corps et compétences

Proposition pour la phase créature (décision 31). La biologie de référence est dans `docs/references/biomecanique.md`. Les chiffres marqués « calibrage » sont des choix de jeu, inspirés de la biologie mais réglables.

## 1. Principe

**La recette ne contient jamais « peut voler ».** Elle contient des os, des muscles, des surfaces, des griffes et des organes. Les règles en Rust calculent ce que ce corps sait faire ; Godot l'anime. Trois conséquences :

1. Changer une longueur dans l'éditeur change aussitôt les chiffres et la démarche.
2. Chaque capacité a une **raison lisible** : « ailes trop petites pour ce poids », pas « compétence verrouillée ».
3. Les compromis viennent de la physique, pas d'interdictions arbitraires.

Ce n'est pas un simulateur dynamique d'os et de muscles. C'est un modèle de **bilans** (force, puissance, levier, surface, masse) : assez vrai pour que les bons corps fassent les bonnes choses, assez simple pour être déterministe et rapide.

## 2. Ce que la recette contient (format 2)

On garde l'arbre de segments actuel (`recipe.rs` : parent, genre, miroir, attache, direction, longueur, deux rayons) et on ajoute des gènes courts, en entiers.

### 2.1 Os et articulations (par segment)

| Gène | Type | Rôle |
|---|---|---|
| `bone` | u8, fraction du rayon | épaisseur de l'os : résistance contre masse |
| `joint` | énumération | rotule, charnière, pivot, soudé |
| `range` | 2 × u8 | amplitude en flexion et en extension |
| `foot` | énumération | plante, doigts, sabot (sur les extrémités) |

### 2.2 Muscles (par articulation, deux groupes antagonistes)

| Gène | Type | Sens |
|---|---|---|
| `bulk` | u8 | section physiologique, en fraction de la section de l'enveloppe du segment |
| `lever` | u8 | bras de levier d'insertion, 5 à 30 % de la longueur de l'os : court = vitesse, long = force |
| `fast` | u8 | part de fibres rapides : puissance contre endurance |
| `tendon` | u8 | part élastique : rebond, catapulte, économie de course |

La section se déduit : `A = bulk × π r² / 255`, et la masse du muscle : `A × longueur de fibre × 1,06 g/cm³`. Le muscle pèse : plus de muscle n'est jamais gratuit.

### 2.3 Surfaces, griffes, organes

- **Voile** : membrane, plumage, palmure ou nageoire tendue entre deux segments ou le long d'un seul (largeur à chaque bout, type). Surface S et envergure b calculées par triangles sur la pose déployée (entiers, mm²).
- **Griffes** : longueur, courbure, largeur, nombre. Courbe et fine : grimpe. Longue, large et droite : fouissage.
- **Cuirasse** : épaisseur par segment, densité 1,8 (calibrage) ; alourdit et protège.
- **Organes** : liste courte (genre, segment porteur, taille) : sac à air, pelotes, et ceux de la section 7.

Budget : une dizaine d'octets de plus par segment au plus, donc dans les 8 Ko de la recette.

### 2.4 Grandeurs dérivées et déterminisme

Calculées à la naissance ou après mutation, puis mises en cache :

- masse M (g), densité, centre de masse, longueur de patte L (mm) ;
- par membre : force de sortie (mN) = `250 mN/mm² × A × r_levier / r_sortie` ;
- masses musculaires par fonction : appui, saut, vol, nage, fouissage, prise ;
- S et b des voiles ; section frontale ; surface mouillée.

Tout en `i64` ou virgule fixe Q16, avec `isqrt` et une racine cubique entière. Les puissances fractionnaires (M^-0,17, M^-0,32, M^0,75) viennent d'une **table figée et versionnée** interpolée sur la masse : aucun flottant dans les règles. L'animation, côté Godot, reste en flottants.

## 3. Déduire les capacités

### 3.1 Puissance musculaire (la brique commune)

- soutenue : `p_s = 100 × M^-0,17` W par kg de muscle (calibrage ; 100 W/kg est l'ordre de grandeur d'un oiseau en vol, la baisse avec la taille suit celle de la fréquence) ;
- de pointe : `p_p = 2,5 × p_s` ;
- la part `fast` augmente la pointe de ± 30 % et réduit l'endurance d'autant.

Chaque capacité prend les muscles **qu'elle utilise** : un bras musclé n'aide pas à sauter.

### 3.2 Marche, course, allure

- `Fr = v² / (g L)`.
- Marche confortable Fr 0,25 ; passage au trot (ou à la course à deux pattes) Fr 0,5 ; passage au galop Fr 2,5 (quadrupèdes à colonne flexible).
- Sprint : `v_max = √(Fr_max × g × L)`, avec `Fr_max` tiré d'une courbe en cloche selon la masse (calibrage : 0,01 kg : 15 ; 1 kg : 40 ; 30 kg : 50 ; 100 kg : 45 ; 600 kg : 15 ; 5 t : 3), multiplié par la fraction de muscle d'appui (référence 20 %, bornée 0,4 à 1,5), la posture (dressée 1 ; écartée 0,5), le levier et la cuirasse.
- Sécurité des os : si `poids / section des os d'appui` dépasse le seuil, plus de galop ni de saut, et les chutes blessent.
- Nombre de pattes : 2, 4, 6, 8 choisissent le jeu d'allures (table des phases, référence section 9). Zéro patte : ondulation, accordéon ou boucles latérales selon la longueur du corps et le sol.

### 3.3 Endurance et énergie

- Repos : `3,4 × M^0,75` W (déjà dans le code). Plafond aérobie : 10 × repos, × 0,7 à 1,5 selon `fast` (calibrage).
- Coût de course : `P = 10,7 × M^-0,32 × M × v` W (métabolique).
- **Vitesse de croisière** : celle où le coût atteint le plafond aérobie. Au-dessus, on puise dans un **souffle** (réserve = 8 s de pointe musculaire, calibrage), qui se refait au calme. Une seule jauge à l'écran.
- L'énergie vient de la nourriture (lien avec la spec 004 sur l'effort). Le temps de jeu compresse l'échelle : on digère et on se repose en secondes.

### 3.4 Saut

- Limite du travail : `v_t = √(2 × 70 J/kg × φ)`, φ = masse des muscles sauteurs / M.
- Limite de puissance : `v_p = ∛(4 × 250 W/kg × φ × s × E)`, s = course de poussée des pattes (m), E = amplification du tendon (1 à 4).
- `v = min(v_t, v_p)` ; hauteur `h = v² / 2g` ; longueur à 45° ≈ `2h` à l'arrêt, plus l'élan.

Un petit sans ressort saute mal ; avec un tendon, il devient un champion. Un gros est limité par son muscle.

### 3.5 Vol et plané

Avec `W = M g`, `Q = W / S`, `AR = b² / S`, `e = 0,8`, `C_D0 = 0,03` :

- vitesse minimale : `v_min = √(2 Q / (1,2 × 1,5))` ;
- finesse : `½ √(π e AR / C_D0)` ;
- puissance de croisière (à `v = 1,4 à 1,5 v_min`) : `P_c = D × v / 0,7`, `D` issu de `C_D = C_D0 + C_L² / (π e AR)` ;
- puissance stationnaire : `P_h = √(W³ / (2 × 1,2 × π b²/4)) / 0,7` ;
- disponibles : masse des muscles de vol × `p_s` (soutenue, P_s) ou `p_p` (pointe, P_p).

| Condition (dans l'ordre) | Résultat |
|---|---|
| `Q > 200` N/m² | ni vol ni plané ; les voiles amortissent au mieux les chutes |
| `P_s ≥ P_h` | stationnaire durable (petits, insectes) |
| `P_s ≥ P_c` | **vol battu** soutenu ; si en plus `P_p ≥ P_h`, décollage sur place |
| `P_p ≥ P_c` | vol par à-coups, plané entre deux ; décollage avec élan ou hauteur |
| sinon | **plané** seulement (et thermiques si la chute est lente) |

Ce tableau donne naturellement un plafond vers 15 à 20 kg, comme chez les oiseaux. Proposition : une constante de générosité `flight_bonus = 1,2` sur la puissance, pour qu'un joueur appliqué vole un peu plus gros que nature. Une seule constante, visible dans le code.

### 3.6 Nage

- `v = ∛(2 η P / (1000 × S_m × C_D))`, P puissance des muscles de nage, S_m ≈ `0,1 M^(2/3)` m².
- η et C_D selon le mode, **déduit de la forme** : rame (pattes palmées) η 0,33, en surface C_D 0,05 ; ondulation (corps long et souple) η 0,6, C_D 0,02 ; queue en lame (pédoncule fin, voile verticale, corps fuselé) η 0,8, C_D 0,008 à 0,02 ; ailes sous l'eau η 0,7 ; jet (poche musculaire) η 0,3, départ fulgurant.
- Battement : `f = 0,3 v / A` (Strouhal), ce qui anime la queue au bon rythme.
- Flottabilité : densité moyenne contre l'eau. Trop dense : on coule et on marche au fond. Trop léger : difficile de plonger.
- Apnée selon poumons et masse ; des branchies (organe) la suppriment.

### 3.7 Fouissage

- Pression : `p = F_sortie / surface de contact des griffes (ou dents)`. On creuse un sol si `p ≥ R` : meuble 0,3 MPa, terre 1 MPa, argile 3 MPa, roche 10 MPa (calibrage).
- Avance : `v = 0,2 × P / (R × section du corps)`, **× 100 en temps de jeu** (calibrage : la réalité donne quelques centimètres par minute).
- Petit corps = petit tunnel = rapide. Les gros grattent des abris et déterrent des racines.

### 3.8 Grimpe

- Griffes courbes : `force des fléchisseurs en contact / poids ≥ 2`, et chaque griffe supporte sa part.
- Pelotes : `surface adhésive × 0,1 N/mm² ≥ 2 W` (calibrage) ; la surface étant bornée par celle des pieds, cela ne marche qu'en petit.
- Vitesse : `0,5 × P_s des muscles de prise / W`, plafonnée par la croisière.
- Mains ou queue préhensiles : branches, sans griffes.

## 4. Trois créatures chiffrées

Calculs à la main avec les formules ci-dessus (arrondis, sans `flight_bonus`) ; ils seront les premiers tests unitaires.

| | **A : petite ailée** | **B : moyenne à griffes** | **C : grande cuirassée** |
|---|---|---|---|
| Masse | 0,3 kg | 25 kg | 600 kg |
| Corps | 2 pattes, 2 ailes | 4 pattes palmées et griffues | 4 pattes en colonne |
| Patte L | 0,08 m | 0,5 m | 1,3 m |
| `p_s` / `p_p` (W/kg) | 123 / 307 | 58 / 145 | 34 / 84 |
| Marche / trot / galop dès | 0,4 / 0,6 / — m/s | 1,1 / 1,6 / 3,5 m/s | 1,8 / 2,5 / 5,6 m/s |
| Sprint (Fr_max retenu) | 4 m/s (20) | 14 m/s (40) | 11 m/s (10) |
| Croisière à pied | 2,6 m/s | 3,6 m/s | 4,5 m/s |
| Saut : φ, s, E | 0,2 ; 0,06 m ; 3 | 0,18 ; 0,3 m ; 2 | 0,1 ; 0,6 m ; 1 |
| Saut : hauteur | 0,55 m | 1,15 m | 0,7 m |
| Voiles | S 0,06 m², b 0,66 m | aucune | aucune |
| Vol | **oui** | non | non |
| Nage (surface) | rame, 1 m/s | rame, 1,7 m/s | rame 2 m/s, mais coule |
| Fouissage (terre 1 MPa) | p ≈ 2,5 MPa, très lent | p ≈ 2,8 MPa, **oui** (7 cm/s en jeu) | p ≈ 1 MPa, sols meubles |
| Grimpe | oui (griffes fines) | oui, environ 0,9 m/s | non |

**Vol de A** : `W` = 2,9 N, `Q` = 49, `AR` = 7,3, `v_min` = 7,4 m/s, finesse 12. Croisière à 11 m/s : 3,8 W. Stationnaire : 8 W. Muscles de vol 17 % (51 g) : 6,3 W soutenus, 16 W en pointe. Elle décolle sur place, croise longtemps, ne tient le stationnaire que quelques secondes.

**Et si B voulait voler ?** Avec de simples membranes (S 0,25 m²) : `Q` = 980, il faudrait 33 m/s : rien. Avec des ailes géantes (S 2,5 m², b 4,5 m, 5 kg de muscle de vol) : croisière environ 360 W contre 290 W soutenus et 725 en pointe. Il vole par à-coups, décolle avec élan, plane en thermique, et perd sa nage et ses griffes de fouisseur. C'est exactement le genre de choix voulu.

## 5. Des muscles à l'animation

### 5.1 Qui fait quoi

- **Serveur (Rust)** : mode de déplacement (au sol, en l'air, dans l'eau, accroché, sous terre), vitesse, direction, inclinaison, allure et intensité d'effort. C'est tout ce qui passe dans le `Snapshot`.
- **Client (Godot)** : poses. La phase du cycle avance avec `f = v / λ`, `λ = 2,3 × L × Fr^0,3`. Aucune règle.

### 5.2 Comment les muscles se voient dans le mouvement

Pas de simulation de couples en temps réel. Les muscles règlent les **paramètres** de l'animation :

- couple maximal / inertie du segment → vivacité : accélération des membres, temps de réaction, lourdeur ;
- poids / force d'appui → flexion des pattes à la réception, affaissement du tronc ;
- tendon → rebond vertical de la course et accroupissement avant le saut ;
- levier → amplitude ample et rapide, ou courte et puissante.

Techniques : pieds posés par **cinématique inverse** (solution exacte à deux os, FABRIK au-delà), bassin et tronc sur ressorts amortis, colonne et queue en onde (flexion latérale au pas, verticale au galop, queue en contrepoids dans les virages et les sauts). Ailes : cycle paramétrique (amplitude, repli à la remontée, torsion). Nage : onde progressive le long des os. Le prototype `godot/locomotion/` est la base.

### 5.3 Muscles sous la peau

Chaque groupe est une capsule du champ implicite (`Muscle` existe déjà dans `creature_mesh`). Gonflement à volume constant : `r(t) = r₀ × √(l₀ / l(t))`, accentué par l'activation. En jeu : deux ou trois « os de gonflement » par membre pilotés par l'angle de l'articulation, au lieu de remailler. La cuirasse et la graisse masquent l'effet.

### 5.4 Tenir 60 images/s avec des dizaines de créatures

| Distance ou taille à l'écran | Animation |
|---|---|
| joueur et proches | IK complète, ressorts, gonflement, queue dynamique |
| moyenne (jusqu'à environ 12 créatures) | IK des pieds à 30 Hz, pas de gonflement |
| lointaine | cycle précalculé par espèce, joué par le GPU |
| minuscule | silhouette ou rien (décision 27) |

Performance à auditer.

## 6. Les compétences comme plaisir

### 6.1 Débloquer, améliorer, payer

- **Débloquer par le corps** : la compétence apparaît dès que le calcul le permet, annoncée par un premier essai maladroit (un bond qui devient un court plané). Dans l'éditeur, chaque capacité a une barre et la phrase qui l'explique : « il manque 0,02 m² d'aile, ou 80 g de moins ».
- **Améliorer par l'usage** : une **maîtrise** de 0 à 100 par compétence. Elle améliore le contrôle (virage serré, atterrissage propre, jusqu'à 20 % d'énergie gaspillée en moins) et ouvre des gestes. Elle ne contourne jamais la physique.
- **Le muscle s'adapte** : à force d'usage, la section des muscles sollicités gagne jusqu'à 15 % (visible sur le corps), et fond lentement sans usage.
- **Héritage** : la maîtrise ne passe qu'à moitié à la descendance (calibrage) ; les gènes, eux, se transmettent.
- **Coût** : du souffle en action, de la nourriture au repos, car le muscle entretenu coûte.

### 6.2 Vol (priorité)

**Sensations** : l'élan qui se gagne et se perd (hauteur et vitesse s'échangent), le battement qui pousse par pulsations, le silence du plané, le vent qui siffle en piqué, le champ de vision qui s'élargit, les bouts d'ailes qui fléchissent.

| Geste | Clavier-souris | Manette |
|---|---|---|
| direction | la souris vise, le corps suit avec son inertie | stick gauche : cabrer, piquer, incliner |
| battre | Espace (maintenu ou en rythme) | A |
| planer | relâcher | relâcher |
| piquer (ailes repliées) | Maj | gâchette droite |
| freiner, atterrir | clic droit ou Ctrl | gâchette gauche |
| regarder | Alt + souris | stick droit |

- **Décollage** : appui long = accroupissement, relâché = bond puis battements. Sans puissance suffisante, il faut courir face au vent ou se jeter d'une hauteur ; l'interface montre une aiguille « élan ».
- **Plané** : assisté par défaut (pas de décrochage brutal). Ascendances lisibles dans le monde : poussières, graines, bêtes qui tournent, au-dessus des dalles sombres chauffées par le soleil ; vent de pente sur les falaises.
- **Piqué** : convertit la hauteur en vitesse ; une ressource ouverte trop tard fait tomber. Attaque en piqué si des serres.
- **Atterrissage** : cabrer près du sol ; réussi = souffle préservé, raté = roulade ou blessure selon la masse.
- **Gestes de maîtrise** : virage sur l'aile (20), piqué-ressource (40), stationnaire prolongé (60, si le corps le permet), saisie en vol (80).

### 6.3 Nage (priorité)

**Sensations** : glisse qui se prolonge après le coup de queue, lumière qui s'éteint avec la profondeur, bioluminescence dans le noir, sons étouffés, bulles, corps qui ondule.

| Geste | Clavier-souris | Manette |
|---|---|---|
| nager | ZQSD, la souris donne le cap en trois dimensions | stick gauche, stick droit |
| coup de propulsion | Espace en rythme | A en rythme |
| plonger / remonter | Ctrl / Espace maintenu, ou viser | gâchettes |
| bondir hors de l'eau | remonter vite vers la surface | idem |

- **Plongée** : jauge d'air discrète, battement de cœur audible à la fin ; les grands tiennent plus longtemps.
- Battre au bon rythme (Strouhal) donne une petite prime de vitesse : de l'adresse sans obligation.
- **Gestes** : virage fouetté (20), accélération d'embuscade (40), bond (60), traque sans remous (80).
- Corps mixtes : course sur l'eau avant décollage, plongeon depuis le vol.

### 6.4 Les autres

- **Courir** : la caméra descend, le galop s'entend ; maîtrise = virages et freinage à la queue.
- **Sauter** : jauge d'accroupissement, arc prévisualisé les premières fois.
- **Creuser** : maintenir l'action, la terre vole, on suit odeurs ou vibrations ; récompenses enfouies (tubercules, larves, vestiges, abri).
- **Grimper** : automatique au contact si la prise suffit ; perchoirs qui offrent vue et départ de vol.
- **Planer** : la porte d'entrée du vol, accessible tôt à une petite créature à membranes.

### 6.5 Compromis

| On gagne | On paie |
|---|---|
| cuirasse | masse : vol, saut, endurance |
| grandes ailes | gêne au sol, dans les terriers, sous l'eau ; fragiles |
| bras de fouisseur (leviers longs) | course lente |
| fibres rapides | endurance |
| os fins (vol) | ils cassent |
| grande taille | force absolue, mais ni vol ni grimpe, faim énorme |
| petite taille | agilité et grimpe, mais froid et proie pour tous |

On ne peut pas être lourd, cuirassé et volant : `Q` et la puissance le disent sans règle spéciale. Un corps mixte (voler et nager) reste possible, mais moyen partout.

## 7. Ce qui n'existe pas encore

### 7.1 L'honnêteté d'abord

Nous sommes vers 6200, 4 000 ans après l'explosion de 2200. Pour les grands animaux, c'est **presque rien** : quelques centaines à quelques milliers de générations. Cela suffit pour changer une taille, une couleur, une digestion (des lézards transplantés en Croatie ont développé des valves intestinales en 36 ans environ, Herrel et al. 2008), pas pour inventer une aile ou une sixième patte fonctionnelle. La radioactivité, elle, a en grande partie décru, et les mutations dues aux radiations sont surtout nuisibles.

On ne fait donc pas semblant. La justification du monde, à proposer à Tom, tient en trois points :

1. **La lignée du joueur repart de la cellule.** Elle part d'organismes à génération de quelques heures : des dizaines de millions de générations possibles en 4 000 ans, et des échanges de gènes entre espèces.
2. **Pression extrême** sur les sites : poisons, métaux, nourriture nouvelle, niches vides.
3. **Quelque chose au site de l'explosion** (décision 17) accélère et mélange : des porteurs de gènes qui sautent d'une espèce à l'autre. C'est une **licence assumée**, inexpliquée au début, à découvrir. C'est elle qui rend possibles les corps impossibles, et le malaise qui va avec.

Ton voulu : ces organes sont beaux et dérangeants à la fois. Ils ont un prix visible (cicatrices, asymétries, fièvre, faim), et le monde humain reste présent comme matière à manger, à porter ou à craindre.

### 7.2 Quinze organes, plans de corps et compétences

Faits de départ tirés de la connaissance classique, non revérifiés dans cette étude sauf mention dans la fiche. Coût : ce qu'il faut entretenir.

**1. Peau noire des radiations.** *Réel* : des champignons riches en mélanine poussent mieux sous rayonnement en laboratoire ([Dadachova et al. 2007](https://doi.org/10.1371/journal.pone.0000457)) ; l'interprétation reste discutée. *Exagéré* : la peau en tire une vraie énergie. *Jeu* : dans les zones contaminées, le souffle remonte tout seul ; on explore où nul ne tient. *Compromis* : visible sur fond clair, surchauffe au soleil, faiblit loin du site, et donne envie de rester là où vivent les pires choses.

**2. Estomac à plastique.** *Réel* : la bactérie *Ideonella sakaiensis* dégrade le PET, lentement ([Yoshida et al. 2016](https://doi.org/10.1126/science.aad6359)). *Exagéré* : une panse de bactéries qui le digère vite. *Jeu* : les couches enfouies deviennent des garde-mangers que personne ne dispute. *Compromis* : grosse panse lourde ; les bactéries meurent si on les affame, et il faut les « réensemencer ».

**3. Cuirasse de métal.** *Réel* : des bactéries réduisent et précipitent des métaux ; un escargot des sources hydrothermales porte des écailles au sulfure de fer. *Exagéré* : on mange la rouille et on la dépose dans ses plaques. *Jeu* : armure qui se répare en broutant des vestiges, teinte selon le métal mangé. *Compromis* : très lourde (ni vol ni nage facile), toxique à forte dose, attire la foudre dans l'orage (licence).

**4. Flancs électriques.** *Réel* : les organes électriques sont apparus au moins six fois chez les poissons à partir de muscle ([Gallant et al. 2014](https://doi.org/10.1126/science.1254432)). *Exagéré* : ils marchent sur terre humide. *Jeu* : repérage par champ dans l'eau trouble, décharge de défense, rallumage d'un vestige endormi. *Compromis* : remplace du muscle, donc moins de vitesse ; longue recharge ; inutile sur sol sec.

**5. Outres de gaz.** *Réel* : vessies natatoires, flotteurs de physalie, bactéries productrices d'hydrogène. *Exagéré* : assez de gaz pour quitter le sol. La physique est dure : l'hydrogène porte environ 1,1 kg par m³, il faut donc une outre énorme pour une petite bête. *Jeu* : les petits dérivent au vent au-dessus des marais ; les moyens allègent leurs bonds, une gravité de rêve. *Compromis* : au gré du vent, un coup de griffe crève tout, et le feu est mortel.

**6. Voile de vent.** *Réel* : la vélelle flotte avec une voile rigide ; des lézards courent sur l'eau. *Exagéré* : une grande voile dorsale orientable sur terre et sur l'eau. *Jeu* : filer sur les lacs et les plaines de verre, tirer des bords. *Compromis* : se déchire, encombre en forêt, se voit de très loin.

**7. Membres en surnombre.** *Réel* : des grenouilles naissent avec des pattes en trop à cause d'un ver parasite ([Johnson et al. 1999](https://doi.org/10.1126/science.284.5415.802)) ; chez l'animal normal, rien de tel ne devient vite utile. *Exagéré* : la paire en trop est câblée et musclée. *Jeu* : marche en tripode, tenir une proie en courant, grimper. *Compromis* : nourriture, coordination à apprendre (la maîtrise la démêle), démarche d'abord boiteuse et inquiétante.

**8. Lanternes commandées.** *Réel* : lucioles, champignons luisants, poissons abyssaux à organes lumineux (bactéries hébergées). *Exagéré* : toute la peau devient un écran sur terre. *Jeu* : parler, leurrer, éclairer le noir, aveugler. *Compromis* : énergie, et tout ce qui chasse vous voit.

**9. Gorge à échos.** *Réel* : l'écholocation est apparue indépendamment chez les chauves-souris et les dauphins. *Exagéré* : la lignée l'acquiert, avec une portée confortable. *Jeu* : le noir se dessine en ondes, on perçoit à travers le feuillage. *Compromis* : grandes oreilles fragiles, on crie sa position, brouillé par la pluie.

**10. Fil et toile.** *Réel* : soie des araignées et des chenilles, filaments de la myxine. *Exagéré* : un fil assez fort pour une bête de plusieurs kilos. *Jeu* : filet, pont, descente en rappel, voile tissée pour planer, abri. *Compromis* : coûte beaucoup de protéines ; on remange son fil pour récupérer.

**11. Venin recomposé.** *Réel* : le venin a évolué de très nombreuses fois, plus d'une centaine ([Schendel et al. 2019](https://doi.org/10.3390/toxins11110666)). *Exagéré* : sa recette change avec ce qu'on mange (métaux, plantes). *Jeu* : paralyser, endormir, ronger le métal. *Compromis* : réserve lente à refaire ; contre une proie immunisée, rien.

**12. Grande mue.** *Réel* : les arthropodes muent ; certaines salamandres refont un membre. *Exagéré* : on sort de sa peau avec une variante de son corps. *Jeu* : réparer, retirer les toxines accumulées, modifier un organe sans attendre la génération suivante ; l'ancienne peau reste et sert de leurre. *Compromis* : une heure de jeu en chair molle, sans course ni vol, et une faim féroce.

**13. Branchies-plumes.** *Réel* : l'axolotl garde ses branchies externes à l'âge adulte. *Exagéré* : branchies et poumons complets dans un grand corps. *Jeu* : vivre entre ville noyée et rive sans jauge d'air. *Compromis* : proie facile à saisir, se dessèchent au vent.

**14. Colonie attelée.** *Réel* : les siphonophores sont des individus spécialisés soudés en un seul animal. *Exagéré* : une colonie terrestre qui marche. *Jeu* : détacher un éclaireur, sacrifier un module, se recomposer pour passer une fente. *Compromis* : lente, chaque module mange, la perte du module central est fatale.

**15. Corps de pression.** *Réel* : trompes, langues et vers se tiennent et bougent sans os, par l'eau sous pression dans les tissus. *Exagéré* : une grande bête entière ainsi bâtie. *Jeu* : se couler sous une porte, s'allonger pour frapper, encaisser les chutes. *Compromis* : affaissé hors de l'eau, lent, se vide s'il est percé.

Pistes en réserve, venues de `docs/idees/31` à `38` : yeux en grappe, fosses à chaleur, glandes à sel, antigel, kyste de dormance, sac à encre, planeur de chitine, trépied de vase, pied-vague. La « roue impossible » et l'anneau roulant font de bons décors étranges, pas des corps à incarner au début.

Chaque organe est un gène : il se mute, pèse, coûte, et entre dans les mêmes formules (masse, densité, puissance, S, b). Aucun n'est un bonus gratuit. Commencer par quatre qui se voient tout de suite : lanternes, voile de vent, estomac à plastique, flancs électriques.

## 8. Ordre de réalisation

1. **Sauter et courir avec son corps.** `creature_core` calcule masse, L, allures, sprint, souffle et saut à partir de la recette actuelle (muscles estimés d'après les rayons, sans format 2). Terrain d'essai avec les créatures A, B, C : les différences se sentent. Les trois exemples deviennent des tests. **Jouable tout de suite.**
2. **Planer.** Voiles dans la recette, finesse et vitesse minimale, une falaise et deux ascendances.
3. **Voler.** Puissance, décollage, battement, souffle, atterrissage. La sensation est jugée avant tout le reste.
4. **Nager et plonger.** Flottabilité, modes, air.
5. **Format 2 complet.** Muscles, leviers, tendons dans la recette et l'éditeur ; panneau « pourquoi » ; gonflement visible.
6. **Griffes : creuser et grimper.**
7. **Maîtrise et adaptation musculaire.**
8. **Premiers organes étranges** (quatre), puis les autres.
9. **Pattes à 6 et 8, corps sans pattes, audit de performance.**

## 9. Points fragiles

- Beaucoup de constantes sont des calibrages : les trois créatures de référence restent des tests, et tout réglage repasse par elles.
- Le plafond de vol réaliste exclut les grandes montures volantes ; `flight_bonus` se décidera à l'essai.
- S et b sur un corps quelconque demandent des règles simples : on ne compte que les voiles paires latérales, la plus large paire donne l'envergure.
- L'animation d'un corps arbitraire (et encore plus des organes étranges et de la colonie) est le plus gros risque ; l'étape 1 doit le montrer tôt.
- Les vitesses réelles (10 à 30 m/s) demandent un terrain vaste ; pour une petite créature, la caméra doit rendre l'échelle.
- La licence du « quelque chose » au site irradié touche au monde (`monde.md`) : à faire valider par Tom.
