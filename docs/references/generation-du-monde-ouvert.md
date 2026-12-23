# Génération du monde ouvert : relief et transitions entre biomes

Recherche web du 23/12/2026 pour la [spec 017](../specs/017-monde-ouvert.md) et l'[ADR 0005](../adr/0005-monde-continu.md). Rien n'a été installé, codé ni mesuré ; des pages et des PDF ont été consultés, aucun code récupéré. Ne répète pas [monde-procedural.md](monde-procedural.md) (outils Godot, carte d'écoulement), [terrain-photorealiste.md](terrain-photorealiste.md) (matières, déplacement proche) ni [science-du-monde.md](science-du-monde.md) (angles de repos, méandres, neige).

**Marques** : [L] page ou PDF ouvert ; [R] vu dans un résultat de recherche seulement, donc **non vérifié** ; [C] calcul fait ici ; [P] proposition à nous, sans source. Les coûts sans [L] sont des estimations. Licences acceptées : MIT, BSD, Apache-2.0, MPL-2.0, CC0, domaine public ; le reste est « à lire seulement ».

## Synthèse

### Le point à régler avant toute technique [C]

La condensation multiplie les pentes réelles par environ 50 : distances divisées par 620 (40 075 km en 64,5 km), hauteurs par 12,6 (8 849 m en 700 m). Une pente réelle moyenne de 1 % devient 26°, 2 % deviennent 44°, 5 % deviennent 68°. Recopier l'altitude du globe donne un monde de murs, contraire aux règles 4 et 13 de la spec.

Seconde conséquence : une maille de notre source (5 400 × 2 700, ETOPO1) vaut environ 7,4 km réels, soit 12 m en jeu. Une chaîne de 200 km de large tient en 320 m. **La donnée réelle ne fournit que les continents et la place des massifs. Vallées, cols, rivières et crêtes sont à inventer.**

### Recommandations, du meilleur rapport gain / coût au moins bon

| Rang | Technique | À l'image | Coût | § |
|---|---|---|---|---|
| 1 | Passe-bas, courbe de hauteur et limite de pente sur le globe | des massifs qu'on gravit au lieu de parois, des cols partout | faible | 1.1 |
| 2 | Vallées et lacs sur la carte à 48 m : priority-flood puis loi de puissance du courant implicite | de vrais réseaux de vallées qui descendent jusqu'à la mer | moyen | 1.3, 4.1 |
| 3 | Mélange des matières par leur hauteur, avec bruit de bord | le sable entre les cailloux, la neige dans les creux, plus de fondu mou | très faible | 3.2 |
| 4 | Un seul jeu de champs (climat, humidité de relief, ensoleillement) pour sol et végétation | faces nord boisées, combes vertes, crêtes sèches, sans ligne de biome | faible | 3.3, 3.4 |
| 5 | Filtre d'érosion point par point, piloté par le drainage | ravines ramifiées sur tous les versants, sans raccord | déjà prévu | 1.4 |
| 6 | Éboulis et talus par règle d'angle de repos | pieds de falaise encombrés de blocs, silhouettes crédibles, abris | faible | 1.5 |
| 7 | Strates et terrasses déformées sur les seules pentes fortes | falaises litées, vires praticables, fin des faces lisses | faible | 2.1 |
| 8 | Mélange de biomes par points dispersés | taches organiques, sans frontières droites ni carrées | faible | 3.1 |
| 9 | Morphing entre anneaux de détail | plus de relief qui saute en courant | moyen | 5.1 |
| 10 | Maillages et volumes locaux posés sur le champ de hauteur | surplombs, arches, entrées de grottes, gorges étroites | fort | 2.2 |
| 11 | Crevasses orientées par l'étirement de la glace | glaciers lisibles, champs de fentes parallèles et séracs | moyen | 2.4 |

## 1. Relief réaliste à partir d'une carte grossière

### 1.1 Condenser sans dresser des murs [P, C]
- **Quoi** : (a) passe-bas du globe pour ne garder que continents et massifs ; (b) courbe de hauteur concave (plaines presque plates, montagnes qui montent surtout au centre) ; (c) relaxation de pente : tant que l'écart entre voisines dépasse `tan(angle max) × 48 m`, transférer la moitié de l'excès, angle max selon roche ou sol.
- **Insertion** : étape 0 de la carte du monde en Rust, 1 344 × 672 cases (0,9 M). Quelques dizaines de passes en entiers, moins d'une seconde (estimation).
- **Pièges** : la relaxation efface les sommets si l'angle est trop bas ; préserver les dix lieux et les passages de la règle 4. Le centre des grands massifs restera plat après limite de pente : c'est l'érosion (1.3) qui le découpe. La règle 6 doit continuer à lire l'altitude **réelle**, avant condensation.

### 1.2 Traiter le globe comme une carte de soulèvement [R]
- **Quoi** : au lieu d'éroder l'altitude, on l'utilise comme vitesse de soulèvement ; l'érosion fluviale équilibre le tout et le réseau de rivières sort de la simulation. Cordonnier et al. 2016, graphe d'écoulement et lacs : https://hal.archives-ouvertes.fr/hal-01262376 (non vérifié).
- **Code lisible et réutilisable** : Schott et al. 2023, peinture du soulèvement, licence **MIT** [L] https://github.com/H-Schott/StreamPowerErosion (C++ et shaders ; à porter, pas à lier).
- **Insertion** : carte du monde, une fois par graine. Difficulté moyenne.
- **Pièges** : les sommets ne tombent plus exactement où le globe les montre ; garder une contrainte douce vers la hauteur cible.

### 1.3 Érosion fluviale par loi de puissance du courant
- **Quoi** : l'incision en un point dépend de la surface drainée et de la pente (`E = K·A^m·S^n`). Le schéma implicite de Braun et Willett résout en O(n) avec de grands pas de temps [R] https://landlab.readthedocs.io/en/latest/generated/api/landlab.components.stream_power.fastscape_stream_power.html
- **Coût** : sur 512 × 512 cases, dix itérations prennent 2,6 s avec l'implémentation CPU de 2016 contre 0,1 s sur GPU [L], Jain et al. 2024, https://people.cs.uct.ac.za/~Jgain/wp-content/papercite-data/pdf/jain2024.pdf . Notre carte est 3,4 fois plus grande : de l'ordre de 10 s à la création du monde [C, proportionnel], puis lecture du cache.
- **Insertion** : Rust, virgule fixe, un fil ; ordre de parcours fixé (tri par hauteur puis par indice) pour le déterminisme.
- **Code** : fastscapelib est **GPL-3.0, à lire seulement** [L] https://github.com/fastscape-lem/fastscapelib . La formule est à réécrire.
- **Pièges** : `A^m` demande une racine en entiers (m = 0,5 : `isqrt`) ; la loi seule donne des crêtes en lame de couteau, à adoucir par diffusion et talus (1.5).
- **Variante analytique** : Tzathas et al. 2024 résolvent la même loi en prenant le temps comme paramètre, avec accélération multigrille [R] https://diglib.eg.org/handle/10.1111/cgf15033 (page refusée, non vérifié ; aucun code trouvé). Intéressant en théorie, pas pour un premier lot.
- **GPU** : FastFlow calcule débit et sortie des cuvettes sur GPU [L, article ci-dessus]. Écarté : la carte du monde doit être identique partout (ADR 0005).

### 1.4 Filtre d'érosion point par point (retenu par l'ADR) : compléments
- **Source** [L] : https://blog.runevision.com/2026/03/fast-and-gorgeous-erosion-filter.html . Rayures orientées par le gradient, par cellules mélangées, en octaves qui se ramifient. Code **MPL-2.0** selon l'auteur.
- **Ce qu'il lui faut** : hauteur **et dérivées** de la base, une « cible de fondu » de −1 (fond) à +1 (crête), taille de cellule, arrondis.
- **Pièges dits par l'auteur** : la cible de fondu tirée de l'altitude est fragile (un fond de vallée peut être plus haut qu'un sommet voisin) ; les dérivées de sortie sont approximatives ; les lignes de drainage peuvent s'arrêter à mi-pente.
- **Notre amélioration [P]** : tirer la cible de fondu de la carte à 48 m, `distance à la rivière / (distance à la rivière + distance à la crête)`. Les ravines se raccordent alors aux vraies vallées. Calculer la pente à partir de la hauteur finale, pas des dérivées du filtre.
- **Coût** : par point, donc parallèle ; un morceau fin de 513² fait 263 000 points [C]. Durée en virgule fixe inconnue : c'est le premier risque à mesurer.

### 1.5 Érosion thermique, éboulis
- **Quoi** : au-delà de l'angle de repos, la matière descend ; méthode de Musgrave et al. 1989 [R] https://docs.rs/crate/symbios-ground/0.3.0/source/src/erosion/thermal.rs (implémentation tierce, licence non vérifiée).
- **Couches de matériaux** : Peytavie et al. 2009 empilent par case roc, sable, rochers, air, et stabilisent chaque couche selon son angle [L] https://perso.liris.cnrs.fr/egalin/Articles/2009-arches.pdf
- **Insertion** : sur la carte à 48 m seulement (l'ADR exclut l'érosion itérée par morceau : le bord dépendrait du voisin). Sortie : un champ « épaisseur d'éboulis », qui au niveau fin pilote matière, bruit de blocs et semis de rochers. Cela sert la règle 13 et les « éboulis à passages » de la règle 10.
- **Pièges** : un champ à 48 m ne dessine pas un cône d'éboulis de 20 m ; au niveau fin, le reconstruire par règle locale (sous une paroi, pente vers 33 à 37°, gros blocs au pied, voir science-du-monde § 5).

### 1.6 Bruit dirigé par la pente et déformation de domaine
- **Amortissement par les dérivées** : `a += b*n.x/(1.0+dot(d,d))`, où `d` cumule les gradients des octaves : versants raides lisses, replats détaillés [L] https://iquilezles.org/articles/morenoise/ . Licence du code non indiquée : reprendre l'idée.
- **Déformation de domaine** : évaluer `f(p + h(p))` pour tordre crêtes et limites [L] https://iquilezles.org/articles/warp/ (même remarque).
- **Coût** : faible ; en entiers, les dérivées analytiques évitent des évaluations en plus.
- **Pièges** : la déformation casse la pente calculée et la périodicité est-ouest si `h` n'est pas périodique aussi ; rester sous une demi-longueur d'onde.

### 1.7 Amplification multi-échelle [L]
- Schott et al. 2024 : alterner érosion fluviale, thermique et dépôt puis doubler la résolution, pour un terrain qui reste cohérent sous l'eau. https://aparis69.github.io/public_html/projects/schott2024_Erosion.html ; code **MIT** https://github.com/H-Schott/MultiScaleErosion (OpenGL 4.3, pas de temps publié sur ces pages).
- **Pour nous** : possible hors ligne sur la carte entière (48 m vers 24 m : 3,6 M de cases) ; pas par morceau. Intérêt : les recettes d'ordre (érosion, thermique, dépôt, puis sur-échantillonnage).
- Érosion par tuiles en graphe de drainage, arXiv 2210.14496 [L, résumé seulement] : https://arxiv.org/abs/2210.14496 ; la tenue des raccords n'y est pas dite.

### 1.8 Vallées glaciaires
- Cordonnier et al. 2023 : écoulement de glace estimé par réseau de neurones, vallées en U, vallées suspendues, fjords, lacs ; environ 5 min pour 16 × 16 km [R] https://www.cs.purdue.edu/homes/bbenes/papers/Cordonnier23ToG.pdf (PDF trop lourd, non vérifié).
- **Trop cher pour nous.** Substitut [P] : là où la carte est froide et haute, prendre les grands tronçons de drainage et creuser un profil en U (`profondeur × (1 − (d/L)^4)`), verrous et cuvettes le long de l'axe, puis laisser le remplissage de cuvettes créer les lacs. Coût faible ; piège : les affluents doivent rester plus hauts (vallées suspendues, cascades).

## 2. Hauteur et verticalité

### 2.1 Terrasses, strates, crêtes [P]
- **Quoi** : sur les pentes au-delà d'environ 35°, remplacer `h` par une marche adoucie `b(h + bruit_bas(x,z))`, épaisseur et dureté des bancs variables, plan de stratification incliné par région. La même cote `h + décalage` sert à la couleur des bancs.
- **Référence** : Houdini sépare replats et falaises et déforme le motif pour obtenir des strates plissées [R] https://www.sidefx.com/docs/houdini/heightfields/terracing.html . Plissements et strates réalistes par soulèvement et érosion : Cordonnier et al. 2018 [L, résumé] https://www.cs.purdue.edu/homes/bbenes/papers/Cordonnier18TVCG.pdf
- **Coût** : négligeable, point par point.
- **Pièges** : marches en escalier de géomètre si l'épaisseur est constante ; au pas de 0,375 m une paroi à 80° étire une case sur 2 m [C] : triplanaire obligatoire (déjà fait) et blocs posés pour le contour. Laisser une vire ou une faille tous les 60 m (règle 13).
- **Failles [P]** : ligne tracée sur la carte, décalage vertical de part et d'autre, atténué aux deux bouts, avec bande broyée (éboulis, source, végétation). Bon marché, très lisible.

### 2.2 Surplombs, arches, gorges : ajouter des volumes
Un champ de hauteur n'a qu'une valeur par point. Trois voies, de la moins chère à la plus chère.
- **a. Maillages posés** (blocs, corniches, linteaux d'arche) sur les pentes fortes, choisis par graine, avec leur collision. La doc Godot le recommande pour surplombs et grottes, et `HeightMapShape3D` se troue en mettant NaN à un sommet [L] https://docs.godotengine.org/en/stable/classes/class_heightmapshape3d.html . Far Cry 5 génère ses rochers de falaise par outils procéduraux au-dessus du terrain en hauteur [L] https://gdcvault.com/play/1025261/Terrain-Rendering-in-Far-Cry (résumé de conférence seulement).
- **b. Volumes implicites locaux** : arbres de primitives implicites greffés sur un terrain en hauteur, pour canyons en fente, arches marines, strates, cheminées de fée, réseaux karstiques. Paris et al. 2019 [L] https://perso.liris.cnrs.fr/aparis/public_html/projects/paris2019_3D.html ; code **MIT** https://github.com/aparis69/Implicit-Volumetric-Terrains (l'auteur précise que ce n'est pas celui des images de l'article).
- **c. Maillage d'un volume** : `fast-surface-nets` (Rust, **MIT ou Apache-2.0**), morceaux de 16³ avec une marge d'une case, raccords sans trou à résolution égale [L] https://docs.rs/crate/fast-surface-nets/latest . Entre résolutions différentes il faut Transvoxel ; crate `transvoxel` MIT ou Apache-2.0 [R] https://docs.rs/transvoxel .
- **Conseil** : a partout, b et c réservés à des « lieux à volume » de 30 à 100 m, maillés en Rust dans le morceau, à une seule résolution, fondus au sol à leur bord. Difficulté forte (collision, caméra à la troisième personne, lumière à l'intérieur).
- **Pièges** : la hauteur unique de l'ADR ne suffit plus sous un surplomb (règles et serveur doivent connaître le volume) ; couture visible entre volume et sol si les matières ne partagent pas la projection.

### 2.3 Modèle en couches comme compromis
Peytavie 2009 [L] : des piles (matériau, épaisseur) par case permettent cavités et arches en intercalant une couche d'air ; effectif annoncé de 1 000 × 750 × 8 000, moins de 21 Mo. Même lien que 1.5. Utile si l'on veut **une seule** structure lue par les règles et l'image ; demande son propre mailleur.

### 2.4 Crevasses
- **Science** : elles s'ouvrent à peu près perpendiculairement à la contrainte principale maximale, à environ 45° de l'écoulement dans les marges cisaillées [L] https://tc.copernicus.org/articles/19/5045/2025/ . Transversales là où la pente augmente, longitudinales là où la vallée s'élargit, en éventail aux bords ; jusqu'à environ 45 m de profondeur et 20 m de large ; la rimaye sépare la glace mobile du névé ; des ponts de neige les cachent [L] https://en.wikipedia.org/wiki/Crevasse
- **Recette [P]** : sur chaque glacier de la carte, calculer la direction d'écoulement (descente), l'allongement (la pente augmente, la largeur change) ; si au-dessus d'un seuil, tracer des fentes espacées, perpendiculaires à l'étirement, en coin, longueur et profondeur tirées de la graine.
- **Travaux graphiques** : Argudo et al. 2020 ajoutent crevasses, séracs et moraines par règles sur une simulation de glacier [R] https://hal.archives-ouvertes.fr/hal-02929531 (non vérifié).
- **Insertion** : encoches dans le champ de hauteur (lèvres au pas de 0,375 m) ; parois profondes, lèvres en surplomb et ponts de neige en maillages posés. Bleu : voir science-du-monde § 4.2.
- **Pièges** : une crevasse de moins de 1 m disparaît dans la grille ; chute mortelle ou piège sans sortie à décider par `dir-jeu` ; banquise et glacier exigent quand même un abri tous les 300 m (règle 11).

## 3. Transitions de biomes sans ligne visible

### 3.1 Des poids, jamais un identifiant
- **Climat** : AutoBiomes calcule température (latitude, altitude), vents, puis humidité transportée depuis la mer, avec ombre pluviométrique, et lit un diagramme de Whittaker ; les bords sont tordus par un bruit fractal puis fondus par un noyau de convolution [L] https://cgvr.cs.uni-bremen.de/papers/cgi20/AutoBiomes.pdf . C'est presque exactement la règle 6.
- **Points dispersés** : biomes échantillonnés sur une grille hexagonale perturbée, poids `max(0, r² − dx² − dy²)²` normalisés : pas d'angles carrés. Banc de l'auteur : environ 196 à 2 662 ns par point selon l'espacement et le rayon [L] https://noiseposti.ng/posts/2021-03-13-Fast-Biome-Blending-Without-Squareness.html ; code **CC0** [L] https://github.com/KdotJPG/Scattered-Biome-Blender (à porter en Rust).
- **Insertion** : chaque case de la carte garde température et humidité ; les poids des douze biomes s'en déduisent au morceau, par fonctions continues (triangles sur le diagramme). Stocker les trois ou quatre plus forts et leurs poids.
- **Pièges** : 263 000 points × 0,2 à 2,7 µs = 0,05 à 0,7 s par morceau [C] : échantillonner les poids tous les 3 m et interpoler. Les voisins interdits (règle 9) se garantissent en lissant le **climat**, pas les biomes : un désert ne passe alors à la taïga qu'en traversant la prairie, à vérifier par test. Jamais de seuil dur dans le shader.

### 3.2 Mélange des matières par hauteur
- **Formule** [L] https://www.gamedeveloper.com/programming/advanced-terrain-texture-splatting : `s_i = h_i + a_i` ; `m = max(s_i) − d` ; `w_i = max(s_i − m, 0)` ; couleur = `Σc_i·w_i / Σw_i`, avec `d ≈ 0,2`. Licence du code de l'article non indiquée : la formule est à réécrire.
- **Déjà fait chez nous** (textures-du-terrain) ; l'apport pour les biomes : injecter dans `a_i` le poids de biome **plus** un bruit à 3 échelles (30 m, 4 m, 0,5 m [P]), ce qui donne les « plaques » de la règle 9 sur 150 à 400 m.
- **Coût** : nul en lectures si la hauteur est dans la texture. Limiter à 3 matières par pixel.
- **Pièges** : au loin, les mipmaps moyennent les hauteurs et le bord redevient un fondu : garder le bruit large dans la couleur lointaine.

### 3.3 Champs dérivés du relief
- **Indice d'humidité topographique** `ln(a / tan β)` (a = surface drainée par unité de contour, β = pente) : signale les sols saturés, lié à la végétation et à l'épaisseur du sol ; peu pertinent sur les plats [L] https://en.wikipedia.org/wiki/Topographic_wetness_index . Calculé une fois sur la carte à 48 m, puis renforcé localement par la courbure.
- **Charge thermique selon l'exposition** : McCune et Keon 2002, à partir de latitude, pente et orientation repliée autour de l'axe nord-est / sud-ouest [R] pour les formules ; errata sur la page de l'auteur [L] https://sites.science.oregonstate.edu/~mccuneb/radiation.htm . Version jeu [P] : table entière de `cos(orientation − 225°) × sin(pente)`, signe inversé au sud de l'équateur.
- **Vent et abri [P]** : masque de neige, de sable et de litière par comparaison de la hauteur avec le point au vent.
- **Pièges** : la condensation gonfle les pentes ; utiliser les pentes en jeu pour les effets locaux (roche, ombre, neige) et le climat réel pour le biome.

### 3.4 Végétation répartie par les mêmes champs
- **Écotype** (Guerrilla, Horizon Zero Dawn) : un paquet unique qui commande essences, couleurs, météo, sons et faune ; cartes de densité, placement par tramage sur GPU [R] https://www.guerrilla-games.com/read/gpu-based-procedural-placement-in-horizon-zero-dawn (PDF de plus de 10 Mo non lu).
- **Far Cry 5** [L] https://blog.playstation.com/2018/03/22/the-procedural-world-generation-of-far-cry-5/ : « recettes » de biome qui réagissent au relief ; prairies sur les collines exposées, forêts en vallée, plus denses sur les versants nord ; là où les conditions se recouvrent, les espèces se disputent la place ; l'herbe lit l'humidité et une carte de vent.
- **Écotone réel** : zone de mélange en taches, avec des espèces des deux côtés plus des espèces propres à la lisière, et parfois une ligne franche quand une cause physique est franche [L] https://en.wikipedia.org/wiki/Ecotone
- **Recette [P]** : densité de l'espèce = poids de biome × aptitude (humidité, pente, ensoleillement, altitude) × taches. Dans l'écotone, tirer l'espèce de chaque plant **au prorata des poids** sur un bruit basse fréquence propre à l'espèce (bosquets avancés, clairières) au lieu de réduire les deux densités. Ajouter les espèces de lisière (arbustes) où les deux plus forts poids sont proches. Arbres rabougris avant la limite des arbres.
- **Insertion** : semis en Rust par morceau (ADR), identifiants stables. Coût faible.
- **Pièges** : les planchers du tableau (spec) sont un minimum **par km²** : appliquer le plancher après le mélange ; un arbre ne doit pas changer d'espèce quand le morceau change d'anneau.

## 4. Rivières, lacs, côtes

### 4.1 Priority-flood (cuvettes et lacs)
- Barnes, Lehman, Mulla 2014 : inonder depuis les bords avec une file de priorité ; O(n) sur des entiers, environ 20 lignes de pseudo-code, avec bassins versants et directions d'écoulement [L] https://arxiv.org/abs/1511.04463
- **Code** : RichDEM est **GPL-3.0, à lire seulement** [L] https://github.com/r-barnes/richdem . Écrire la nôtre.
- **Variante** : relier les bassins par un arbre couvrant minimal, puis choisir de remplir (lac) ou de creuser (gorge) ; O(n log n) ou O(n) (Cordonnier et al. 2019, article CC BY 4.0) [L] https://esurf.copernicus.org/articles/7/549/2019/
- **Insertion** : carte à 48 m, départ depuis la mer. Niveau d'eau par lac, à mettre dans chaque morceau (l'ADR le prévoit).
- **Pièges** : tout remplir noie les cols ; remplir si la cuvette est grande et humide, creuser sinon. Égalités départagées par l'indice pour le déterminisme. L'est rejoint l'ouest : voisinage circulaire.

### 4.2 Rivières d'abord, relief ensuite [L]
- Génevaux et al. 2013 https://www.cs.purdue.edu/homes/bbenes/papers/Genevaux13ToG.pdf : le réseau pousse depuis la côte selon les ordres de Horton-Strahler, les cellules de Voronoi de ses nœuds donnent les bassins, chaque tronçon reçoit un type de Rosgen (profil du lit, sinuosité) puis le relief est composé par primitives fondues et creusées. Quelques centaines de km² en quelques secondes.
- **Pour nous** : l'ordre reste relief puis drainage (le globe impose les massifs), mais on reprend deux idées : **tracé fin par type** (chaque segment à 48 m devient une courbe avec méandres selon pente et débit) et **profil de lit posé comme primitive** par-dessus le champ. Évalué point par point : aucun raccord.
- Affluents par croissance d'arbre et largeur selon Strahler [L] https://www.redblobgames.com/x/1723-procedural-river-growing/ (pas de licence : idée seulement).
- **Motifs dendritiques locaux** : Dendry, évaluable en tout point ; dépôt **GPL-3.0, à lire seulement** [L] https://raw.githubusercontent.com/mgaillard/Noise/master/LICENSE (article : https://cs.purdue.edu/cgvlab/www/publications/Gaillard19I3D [R]). Utile à comprendre pour les ruisselets sous 48 m.
- **Pièges** : le lit doit descendre de façon stricte après ajout du détail (le filtre 1.4 ne doit pas y poser de bosse : l'éteindre près de l'eau) ; test Rust de la règle 14 sur dix graines.

### 4.3 Côtes [P]
- Trait de côte : bruit ajouté à la hauteur **avant** la mise à niveau de la mer, plus fort en roche dure (caps) qu'en sédiment (baies lisses).
- Profil selon l'exposition à la houle (longueur de mer libre dans la direction du vent) : exposé et raide donne falaise, plateforme et blocs ; abrité et plat donne plage, vasière ou mangrove. L'idée « érosion selon fetch et angle » vient d'un modèle pour lacs [R] https://gmd.copernicus.org/articles/17/3433/2024/
- Arches et piliers marins : volumes de 2.2. Hauts-fonds de la règle 4 : imposés après l'érosion et protégés par test.
- Aucune source graphique récente et solide trouvée sur les côtes.

## 5. Monde continu par morceaux

L'ADR 0005 a tranché coordonnées, anneaux, fils et hauteur unique. Compléments seulement.

### 5.1 Raccords et morphing entre anneaux [L]
- GPU Gems 2, ch. 2 : bande de transition au bord de chaque niveau, `z' = (1 − α)·z_fin + α·z_grossier`, largeur d'un dixième de la grille, `z_grossier` précalculé à la mise à jour ; normales mélangées de même. https://developer.nvidia.com/gpugems/gpugems2/part-i-geometric-complexity/chapter-2-terrain-rendering-using-gpu-based-geometry
- Raccords : maillage de couture calé sur le niveau grossier (fissures aux jonctions en T), bordures en L pour que l'intérieur glisse sans recouvrement https://mikejsavage.co.uk/geometry-clipmaps/ (licence du code non indiquée). Terrain3D (MIT) crée ses maillages une fois et les recentre https://terrain3d.readthedocs.io/en/latest/docs/system_architecture.html
- CDLOD : quadtree de grilles régulières, niveau selon la distance 3D, transition sans couture ; code **MIT** https://github.com/fstrugar/CDLOD . À lire même si l'ADR écarte le quadtree : son morphing s'applique à nos anneaux.
- **Insertion** : Rust livre dans chaque morceau la hauteur du niveau au-dessus aux mêmes points ; le shader de sommets interpole.
- **Piège propre à notre découpage** : nos pas sont 0,375, 1,5 et 6 m, soit un rapport de 4, alors que ces méthodes supposent 2. Prévoir un maillage intermédiaire (0,75 et 3 m) lisant la même carte, ou un morphing sur une bande plus large. Les sommets grossiers doivent être un sous-ensemble exact des fins, et les hauteurs grossières **prélevées**, pas recalculées avec moins d'octaves (sinon le relief saute).

### 5.2 Fil de travail et envoi à Godot [L]
- L'arbre de scène n'est pas sûr entre fils ; créer des textures ou modifier des images hors du fil principal est déconseillé (synchronisation avec le serveur de rendu) ; la sûreté du serveur de rendu doit être activée et reste partielle. https://docs.godotengine.org/en/stable/tutorials/performance/thread_safe_apis.html
- **Conséquence** : les fils Rust ne produisent que des tableaux d'octets ; le fil principal fait `update_layer` et pose les nœuds dans les 2 ms de l'ADR. Annuler les tâches devenues inutiles, priorité à l'avant de la marche.

### 5.3 Déterminisme
- En Rust, la précision de `sin`, `exp`, `powf` de la bibliothèque standard varie selon la plateforme [R] https://doc.rust-lang.org/nightly/std/primitive.f64.html . L'ADR impose les entiers : tables pour les angles, `isqrt`, interdiction de ces fonctions par `clippy::disallowed_methods` et test d'empreinte en debug et release.
- Bruit : `fastnoise-lite` est MIT [R] https://lib.rs/crates/fastnoise-lite mais flottant ; à n'utiliser que comme référence d'aspect.

### 5.4 Ordre conseillé [P]
1. Test de pentes sur la carte (1.1) avant tout rendu : histogramme, part au-delà de 35°, lieux reliés.
2. Priority-flood et drainage (4.1), image 2D des rivières (lot 1).
3. Loi de puissance (1.3), comparer avant / après.
4. Morceau fin : mesurer le filtre en virgule fixe (1.4), ajouter talus et strates.
5. Poids de biome et matières (3.1, 3.2) sur la région pilote.
6. Un seul « lieu à volume » d'essai (2.2) après que le ruban tient.

## Ce que je n'ai pas trouvé ou pas pu vérifier

- **PDF trop lourds (plus de 10 Mo), non lus** : Cordonnier 2016 (soulèvement), Cordonnier 2023 (glaciaire), Paris 2019 (article), Far Cry 5 « Challenges of Rendering an Open World » (mélange de matières et falaises), diapositives Horizon Zero Dawn. À lire à l'écran par quelqu'un.
- **Pages refusées ou absentes** : Eurographics (Tzathas 2024), ACM (Génevaux, Schott 2023), HAL (protection anti-robot), Argudo 2020 (404).
- **Fonctionnement détaillé de Far Cry 5** (recettes, falaises, réseau d'eau) : seuls le billet grand public et les résumés ont été ouverts.
- **Licences non vérifiées** : FastFlow (code), Mike Savage (maillages), shaders de Shadertoy, exemples d'Inigo Quilez, crate `transvoxel` (vue en recherche). Pour les dépôts MIT cités, le texte du fichier LICENSE n'a pas été lu : le relire avant tout emprunt.
- **Aucun temps publié** pour le code de Schott, les volumes implicites de Paris ni le filtre de runevision.
- **Pas de source** pour : condensation d'un relief réel en carte jouable (§ 1.1 est à nous et à mesurer), terrasses et failles en champ de hauteur, côtes procédurales, mélange de végétation en écotone pour le jeu.
- **ADR 0005** : ma lecture des données du globe (ETOPO1, domaine public aux États-Unis, `THIRD_PARTY.md`) confirme qu'aucune nouvelle donnée n'est nécessaire. Aucune autre source d'altitude n'a été évaluée.
- Les grottes et leurs effets (cristaux géants, bioluminescence) ne sont pas traités ici au-delà des volumes du § 2.2.
