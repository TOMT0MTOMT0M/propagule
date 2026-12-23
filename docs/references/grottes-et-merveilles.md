# Grottes, crevasses et merveilles souterraines

23/12/2026. Recherche web ; rien lancé, rien mesuré, rien téléchargé ni installé. Complète [monde-procedural.md](monde-procedural.md), [science-du-monde.md](science-du-monde.md) (§ 4 glace, profondeur des crevasses), la [spec 017](../specs/017-monde-ouvert.md) et l'[ADR 0005](../adr/0005-monde-continu.md).

**Marques.** Un lien sans marque : page ouverte. **(non vérifié)** : vu seulement dans les résultats d'un moteur de recherche, ou page impossible à ouvrir. **[E]** : mon estimation ou mon choix de conception, sans source.

## Synthèse : dix lieux, classés par effet rapporté au coût

Aucun ne demande de voxels sur toute la carte. Un lieu = un objet local (graphe ou courbe, champ de distance, un maillage), placé par la carte du monde. Effet et coût sont des estimations **[E]**.

| Rang | Lieu | Biomes | Ce qu'on voit | Génération la plus simple | Rendu le plus simple | Coût |
|---|---|---|---|---|---|---|
| 1 | **Voûte aux vers luisants** au-dessus d'une eau noire | forêt humide, forêt tempérée | un faux ciel étoilé bleu-vert, doublé par le reflet | une salle (ellipsoïde bruité) et un couloir coudé | points émissifs instanciés, fils de soie, aucune lumière | très faible |
| 2 | **Puits de lumière** avec sa forêt au fond | forêt humide, maquis, tempérée | un rayon oblique dans le noir, une île verte éclairée | cylindre évasé soustrait au terrain, salle dessous | soleil réel, un `FogVolume`, végétation existante | faible |
| 3 | **Faille étroite** qu'on traverse | montagne, désert, toundra, glacier | parois hautes, ruban de ciel, puis ouverture sur un grand paysage | courbe extrudée, largeur bruitée, ouverte en haut | soleil et ciel déjà là, occlusion précalculée par sommet | faible |
| 4 | **Tube de lave à lucarnes** (le gîte idéal) | terre volcanique, littoral volcanique | couloir rond, banquettes, stalactites noires, taches de jour régulières | balayage d'un profil le long d'une courbe, effondrements au toit | roche sombre, rouille, une salle chaude | faible |
| 5 | **Galerie de glace bleue** et son moulin | glacier, toundra | plafond qui luit en bleu, facettes en cupules, eau qui tombe | tunnel bruité, un puits vertical | couleur = épaisseur de glace au-dessus, calculée à la génération | moyen |
| 6 | **Plage et grotte à plancton** | littoral, mangrove | chaque pas et chaque vague s'allument en bleu | grotte marine le long d'une faille courte, ou aucune grotte | émission dans le shader d'eau et de sable selon le mouvement | faible |
| 7 | **Cristaux géants** (salle rare, unique au monde) | désert, terre volcanique | poutres translucides de 10 m en travers d'un noir chaud, la créature minuscule dessus | prismes instanciés plantés sur les parois, salle par graphe | réfraction d'écran, faux intérieur, arêtes brillantes | moyen à fort |
| 8 | **Sous-bois et bouche de grotte qui luisent** | forêt humide, marais, tempérée | champignons verts la nuit, mousse dorée dans les recoins | aucune : semis dans les souches et les entrées | émission faible, pas de lumière | très faible |
| 9 | **Salle aux gours et draperies** | maquis, tempérée (calcaire) | escaliers de vasques, rideaux ambrés rétroéclairés, gouttes | salle bruitée, terrasses par quantification de la hauteur | roche mouillée, translucidité des draperies | moyen |
| 10 | **Cénote** à eau transparente | forêt humide, savane | trou rond dans la jungle, eau turquoise, voile trouble en profondeur | effondrement cylindrique, nappe plane | eau et sous-marin existants, brume sous l'eau | moyen |

**Trois recommandations.**
1. **Construire un seul outil « grotte locale »** (graphe ou courbe → champ de distance en entiers → surface nets en Rust), et le prouver sur le tube de lave (rang 4) : géométrie la plus simple, et déjà un gîte.
2. **Éclairer par précalcul à la génération** (ciel visible et lueurs par sommet) plutôt que compter sur SDFGI ; les lieux 1, 6 et 8 ne demandent presque pas de lumière.
3. **Une merveille par région, annoncée de loin et cachée de près** (rais de vapeur, courant d'air, gouttes, lueur au fond d'un coude) ; les cristaux géants restent uniques au monde.

À trancher par `dir-jeu` et `dir-technique` : un ADR pour les volumes hors champ de hauteur (l'ADR 0005 ne les prévoit pas) et la mention des grottes dans la spec 017, qui les cite comme « recoins » (règle 10).

## 1. Le réel

Références photo : les catégories Wikimedia Commons citées existent ; la licence se lit **photo par photo**. Elles servent à regarder, pas à entrer dans le jeu.

### 1.1 Cristaux géants

- **Naica (Mexique).** Gypse (sélénite) jusqu'à 11,4 m et environ 12 t, dans une salle d'environ 109 m de long et 5 000 à 6 000 m³ ; air jusqu'à 58 °C et 90 à 99 % d'humidité ([Wikipedia](https://en.wikipedia.org/wiki/Cave_of_the_Crystals)). Salle en fer à cheval, poutres translucides qui jaillissent d'un sol de blocs à facettes ([National Geographic](https://www.nationalgeographic.com/science/article/giant-crystal-cave-mexico-mystery-solved), qui donne jusqu'à 55 t : les masses divergent).
- **Pourquoi.** De l'anhydrite se dissout sous environ 56 à 58 °C et le gypse recristallise ; la température reste juste sous ce seuil pendant au moins 500 000 ans ([Wikipedia](https://en.wikipedia.org/wiki/Cave_of_the_Crystals)). Peu de germes, donc peu de cristaux mais énormes.
- **Géode de Pulpí (Espagne).** Cavité ovoïde d'environ 7,6 × 2,1 × 1,5 m, cristaux de plus de 1,8 m, si clairs qu'ils évoquent des lances de glace ; formée vers 20 °C par dissolutions et recristallisations ([Discover](https://www.discovermagazine.com/giant-geode-of-pulpi-is-25-feet-long-now-scientists-know-how-it-formed-40132)).
- **À l'œil.** L'échelle (marcher SUR un cristal), les directions croisées, des arêtes nettes qui accrochent une seule source, un cœur laiteux et des bouts clairs **[E]**.
- Photos : [Naica Mine sur Commons](https://commons.wikimedia.org/wiki/Category:Naica_Mine) (surtout des échantillons de minéraux).
- **Chez nous.** Désert ou terre volcanique, chaleur d'origine magmatique. La chaleur mortelle peut devenir une règle : on n'y reste pas **[E]**.

### 1.2 Bioluminescences réelles

| Source | Pic | Comportement réel | Source |
|---|---|---|---|
| Vers luisants *Arachnocampa luminosa* (Nouvelle-Zélande) | 487 nm, bleu-vert | larves au plafond, jusqu'à 30 fils à gouttes collantes chacune ; la lueur attire les proies ; les voisines se synchronisent ; grottes et talus humides, près d'eau calme | [Wikipedia](https://en.wikipedia.org/wiki/Arachnocampa_luminosa), [Commons](https://commons.wikimedia.org/wiki/Category:Arachnocampa_luminosa) |
| Champignons (132 espèces, Agaricales) | 520 à 530 nm, vert | continu, jour et nuit, rythme circadien ; bois mort humide | [revue J. of Fungi 2025](https://www.mdpi.com/2309-608X/11/1/19), [Commons](https://commons.wikimedia.org/wiki/Category:Bioluminescent_fungi) |
| Plancton (dinoflagellés) | environ 470 à 476 nm (non vérifié) | éclair bref déclenché par l'agitation de l'eau | [revue des mesures](https://latzlab.ucsd.edu/?p=1149) (ne donne pas les valeurs sur la page), [Hambourg](https://www-archiv.fdm.uni-hamburg.de/b-online/library/bioluminescence/Dino_bl.html) (non vérifié) |
| Bactéries, « mers de lait » | environ 490 nm (non vérifié) | lueur **continue** par mer calme, sur des jours à des semaines, souvent perçue blanche ou grise | [Wikipedia](https://en.wikipedia.org/wiki/Milky_seas_effect) |

- **Mousse lumineuse** *Schistostega* : **pas** bioluminescente. Des cellules en lentilles renvoient la faible lumière reçue, en vert doré ; entrées de grottes, terriers, racines renversées, sol humide ombragé ([Wikipedia](https://en.wikipedia.org/wiki/Schistostega)). En jeu : rétroréflexion (brille quand on regarde dos à la lumière), presque gratuite.
- **Animaux de grotte.** Movile (Roumanie) : un écosystème sans soleil fondé sur des voiles bactériens, environ 57 espèces dont 37 endémiques, beaucoup sans yeux, guidées par le toucher et la chimie ; voiles blancs flottants et couches jaunâtres jusqu'à 2 cm ([Wikipedia](https://en.wikipedia.org/wiki/Movile_Cave)). Ces animaux ne luisent pas : matière pour `dir-creatures` (créatures pâles, aveugles, à longues antennes).
- **À l'œil.** La vraie lueur est faible et se voit après adaptation ; les photos sont des poses longues, plus saturées que le vécu **[E]**. On triche sur l'intensité, pas sur la couleur ni sur le comportement.

### 1.3 Glace : grottes et moulins

- L'eau de fonte creuse des tunnels sous ou dans le glacier, souvent entrée par un moulin, sortie au front ; l'air agrandit ensuite (fonte d'été, sublimation d'hiver). La géothermie en crée aussi : Kverkfjöll (Islande), environ 2,8 km ([Wikipedia](https://en.wikipedia.org/wiki/Glacier_cave)).
- Moulin : puits presque rond et vertical, jusqu'à 10 m de large, de 10 à 40 m jusqu'à plusieurs centaines, sur les zones plates à crevasses transverses ([Wikipedia](https://en.wikipedia.org/wiki/Moulin_(geomorphology))).
- Gouttes glacées, pierres qui se détachent de la voûte ([NPS](https://www.nps.gov/articles/000/glacier-ice-caves.htm)) ; ces grottes s'effondrent et disparaissent ([Wikipedia](https://en.wikipedia.org/wiki/Glacier_cave)).
- **Bleu** : absorption du rouge sur le trajet, coefficients déjà dans `science-du-monde.md` § 4.2 (0,28 / 0,052 / 0,005 par mètre).
- **À l'œil.** Cupules lisses au plafond, bandes sombres de débris, gradient bleu profond (voûte épaisse) vers blanc (bouche) **[E]**. Photos : [Ice caves](https://commons.wikimedia.org/wiki/Category:Ice_caves), sous-catégorie « Glacier caves ».

### 1.4 Tubes de lave

- La surface d'une coulée fige, la lave continue dessous ; à la vidange reste un tunnel peu profond, d'où des effondrements et des entrées fréquents. Stalactites de lave (lavacicles), banquettes et gouttières sur les parois, blocs soudés, embranchements, étages, ressauts ; basalte noir, parfois orangé ou rouge ; glace possible dans les tubes froids ; racines d'arbres qui percent le toit et portent un écosystème ([NPS](https://www.nps.gov/subjects/caves/lava-caves-or-tubes.htm)). De nombreux tubes font des kilomètres (même page).
- **À l'œil.** Section régulière presque circulaire, stries horizontales, lucarnes en série **[E]**. Photos : [Lava tubes](https://commons.wikimedia.org/wiki/Category:Lava_tubes).

### 1.5 Cénotes, grottes noyées, puits de lumière

- Calcaire dissous puis toit effondré sur la nappe ; formes en jarre (bouche étroite), à parois verticales, en cuvette, ou grotte à bassin. L'eau douce flotte sur l'eau salée : à la limite (halocline), un flou tourbillonnant, à 10 à 20 m près de la côte ([Wikipedia](https://en.wikipedia.org/wiki/Cenote)). Photos : [Cenotes](https://commons.wikimedia.org/wiki/Category:Cenotes).
- Nuage d'hydrogène sulfuré qui forme une « rivière » au fond de certains cénotes, venu de la matière végétale pourrie ([Atlas Obscura](https://assets.atlasobscura.com/articles/angelita-cenote-underwater-river), non vérifié).
- **Hang Sơn Đoòng (Vietnam).** Passage de plus de 5 km, 200 m de haut, 150 m de large ; deux effondrements du toit laissent entrer le soleil et portent une forêt ([Wikipedia](https://en.wikipedia.org/wiki/Hang_S%C6%A1n_%C4%90o%C3%B2ng)). Nuages et pluie à l'intérieur ([National Geographic](https://www.nationalgeographic.com/magazine/article/vietnam-cave), non vérifié).
- **À l'œil.** Le faisceau, la forêt au fond, des racines pendantes, l'oiseau ou la créature minuscule qui donne l'échelle **[E]**.

### 1.6 Concrétions

L'eau chargée de CO₂ dissout le calcaire puis, en dégazant dans la salle, redépose la calcite ([NPS](https://www.nps.gov/subjects/caves/speleothems.htm)) :

| Forme | Comment | Pour le générateur |
|---|---|---|
| Fistuleuse puis stalactite | film minéral à chaque goutte, tube creux qui s'épaissit | cônes fins, alignés sur les fissures du plafond |
| Stalagmite, colonne | la goutte éclabousse : plus large, sommet rond ; les deux se rejoignent | toujours à l'aplomb d'une stalactite |
| Draperie | eau qui file sur un plafond incliné ; bords plissés, bandes ocre | ruban le long de la ligne de plus grande pente |
| Coulée | dépôt d'une eau courante, cascades figées | épaississement lisse du champ de distance |
| Perles | couches autour d'un grain dans une vasque | petites sphères instanciées dans les gours |
| Excentriques, fleurs de gypse, coralloïdes | capillarité ; croissance par la base ; bourgeons en grappes | détail instancié ou normale |

- **Gours** (rimstone) : barrages de calcite au débord des vasques, hauts et serrés sur pente forte, bas et sinueux sur pente faible ; terrasses de dizaines de mètres ([Wikipedia](https://en.wikipedia.org/wiki/Rimstone)). Photos : [Speleothems](https://commons.wikimedia.org/wiki/Category:Speleothems) (46 sous-catégories).

### 1.7 Sel

- Cavités par dissolution du sel gemme ([Wikipedia](https://en.wikipedia.org/wiki/Salt_cave)). Malcham (mont Sodome) : plus de 10 km, 24 entrées, stalactites et stalagmites de sel, et elle s'allonge encore ([Wikipedia](https://en.wikipedia.org/wiki/Malcham_Cave)) ; l'aridité et un chapeau rocheux la préservent, les crues la creusent ([Live Science](https://www.livescience.com/65095-longest-salt-cave.html), non vérifié).
- **À l'œil.** Parois à bandes grises, roses et blanches, aiguilles translucides, croûtes scintillantes **[E]**. Désert. Photos : [Salt caves](https://commons.wikimedia.org/wiki/Category:Salt_caves).

### 1.8 Grottes marines

- La houle élargit une faiblesse (souvent une faille) par pression d'eau, air comprimé et abrasion : couloirs droits en canyon, plus complexes au croisement de failles ; le basalte en donne de grandes. Fingal (Écosse), environ 70 m dans des orgues basaltiques ([Wikipedia](https://en.wikipedia.org/wiki/Sea_cave), [Commons](https://commons.wikimedia.org/wiki/Category:Sea_caves)).
- **Grotte Bleue (Capri).** Entrée d'environ 2 m sur 1 m ; la lumière entre surtout par une ouverture sous l'eau, qui en retire le rouge ; les objets immergés paraissent argentés à cause des bulles ([Wikipedia](https://en.wikipedia.org/wiki/Blue_Grotto_(Capri))). Recette directe : noir au-dessus, eau lumineuse en dessous.

### 1.9 Failles, crevasses, canyons en fente

- **Silfra (Islande).** Fissure entre deux plaques qui s'écartent d'environ 2 cm par an, ouverte par les séismes ; des blocs tombés y forment des grottes ; eau à 2 à 4 °C filtrée 30 à 100 ans dans la lave, d'une limpidité exceptionnelle ; 63 m au plus ([Wikipedia](https://en.wikipedia.org/wiki/Silfra)).
- **Canyons en fente.** Crues brèves et violentes en roche tendre aride : très profonds, très étroits, parois ondulées ([résumé](https://sites.google.com/view/sciencerealtruthexpress/blurbs/what-are-slot-canyons), non vérifié).
- **Crevasses de glacier** : 20 à 30 m le plus souvent (`science-du-monde.md`).
- **À l'œil.** Le rapport hauteur sur largeur (5 et plus), la lumière qui rebondit d'une paroi à l'autre, des blocs coincés en pont **[E]**.

### 1.10 Climat d'une grotte (pour les gîtes)

Passé l'entrée, température et humidité varient peu et suivent la moyenne annuelle du lieu ; près de l'entrée elles fluctuent ([NPS](https://home.nps.gov/cave/learn/nature/weather.htm), non vérifié : la page n'a pas répondu). Règle proposée à `dir-jeu` : abri contre la météo, mais noir, humide, et parfois occupé **[E]**.

## 2. Génération procédurale

### 2.1 Pourquoi le champ de hauteur ne suffit pas

Un point (x, z) n'a qu'une hauteur : ni surplomb ni grotte ([classe HeightMapShape3D](https://docs.godotengine.org/en/stable/classes/class_heightmapshape3d.html)). La voie publiée est d'**amplifier** le champ de hauteur par des volumes locaux, là où il y en a, car ces formes couvrent une petite part du paysage : arbres de construction de primitives implicites (fentes, arches, strates, réseaux karstiques), [Paris et al. 2019](https://perso.liris.cnrs.fr/aparis/public_html/projects/paris2019_3D.html), code [Implicit-Volumetric-Terrains](https://github.com/aparis69/Implicit-Volumetric-Terrains) (**MIT**, C++, réimplémentation).

### 2.2 Les briques

| Brique | Ce qu'elle donne | Avis pour nous | Source, licence |
|---|---|---|---|
| **Graphe de salles et de couloirs** | structure voulue : entrée, coude, révélation, gîte, seconde sortie | la base : on contrôle la mise en scène | [E] |
| **Squelette karstique par plus court chemin anisotrope**, puis champ de distance | réseaux qui suivent failles, strates et exutoires | à reprendre en plus simple : A* sur grille grossière, coût selon strate et faille | [Paris 2021](https://perso.liris.cnrs.fr/aparis/public_html/projects/paris2021_Karsts.html), [Karst-Synthesis](https://github.com/aparis69/Karst-Synthesis) (**MIT** ; le maillage implicite n'est pas dans le code) |
| **Courbes à rayon variable** (« perlin worms » si le cap vient d'un bruit) | boyaux sinueux, tubes de lave, failles | le plus simple ; borner la longueur pour générer l'objet d'un bloc | [exemple libnoise](https://libnoise.sourceforge.net/examples/worms/) : **GPL**, à lire seulement (il anime des vers, il ne creuse pas) |
| **Bruit 3D seuillé et déformation du domaine** | surplombs, poches, paroi crédible | en habillage du champ de distance, jamais seul (bulles isolées) | [GPU Gems 3, ch. 1](https://developer.nvidia.com/gpugems/gpugems3/part-i-geometry/chapter-1-generating-complex-procedural-terrains-using-gpu) (à lire) |
| **Automates cellulaires** (règle 4-5) | plans de salles en 2D ; poches déconnectées à relier | peu utile en 3D ; éventuellement pour le plan d'une grande salle | [RogueBasin](https://chizaruu.github.io/roguebasin/cellular_automata_method_for_generating_random_cave-like_levels) (non vérifié) |

**Recette du champ [E]** : `vide = union lisse(salles, couloirs) + bruit déformé`, puis `solide = terrain(x, z, y) moins vide`, puis ajout des reliefs (stalagmites, banquettes, gours par quantification de y près de l'eau). Failles de la carte du monde = plans le long desquels étirer salles et couloirs.

### 2.3 Extraction de surface

| Méthode | Arêtes vives | Effort | Licence et source |
|---|---|---|---|
| **Surface nets** | adoucies | faible, **recommandé** | [fast-surface-nets](https://github.com/bonsairobo/fast-surface-nets-rs), Rust, **MIT ou Apache-2.0** ; l'auteur annonce environ 20 M de triangles/s par cœur ; morceaux sans couture avec un voxel de marge |
| Marching cubes | adoucies, effet de grille | faible | [GPU Gems 3](https://developer.nvidia.com/gpugems/gpugems3/part-i-geometry/chapter-1-generating-complex-procedural-terrains-using-gpu) (à lire) |
| Dual contouring | gardées (données d'Hermite) | moyen, sommets non variétés possibles | [Ju et al. 2002](https://www.cs.wustl.edu/~taoju/research/dualContour.pdf) (non vérifié : connexion refusée) |
| Transvoxel | sans objet : raccorde les niveaux de détail | inutile ici | [transvoxel.org](https://transvoxel.org/), libre de brevets ; licence des tables à lire dans son dépôt |

Les cristaux, orgues basaltiques et stalactites à arêtes vives sont des **maillages instanciés** posés sur la surface, pas des voxels **[E]**. Voxel Tools (MIT) reste écarté, comme dans l'ADR 0005.

### 2.4 Raccord de l'entrée avec le terrain

- Collision : mettre `NaN` sur les sommets du champ de hauteur troue la forme, y compris sous Jolt ; les surplombs viennent d'un maillage à collision propre ([docs](https://docs.godotengine.org/en/stable/classes/class_heightmapshape3d.html)).
- Image : un masque de trou par morceau, `discard` dans le shader de terrain **[E]** (coût à mesurer : `discard` gêne le rejet précoce en profondeur). Les ombres, la brume, l'herbe, les obstacles et les règles doivent lire le même masque.
- Trois raccords, du plus sûr au plus beau **[E]** :
  1. **Bouche dans un affleurement** : un rocher généré, posé sur le terrain, porte l'entrée ; seul le sol sous lui est troué. Aucune couture visible.
  2. **Collier** : le volume recalcule la surface du sol sur une boîte calée sur la grille de 0,375 m, avec les mêmes hauteurs ; son bord descend en « jupe » sous le terrain, les éboulis couvrent le joint.
  3. **Couture exacte** des sommets : inutile au début.
- Même triplanaire et mêmes matières dedans et dehors sur les premiers mètres ([GPU Gems 3](https://developer.nvidia.com/gpugems/gpugems3/part-i-geometry/chapter-1-generating-complex-procedural-terrains-using-gpu) : bande de mélange de 10 à 20°).

### 2.5 Collisions, détail, morceaux, déterminisme

- **Collision** : `ConcavePolygonShape3D` est creuse, à une face et la plus lente, pour du statique seulement ; les petits corps rapides peuvent la traverser ([docs](https://docs.godotengine.org/en/stable/classes/class_concavepolygonshape3d.html)). Découper en dalles de 16 m, maillée à 1 m plutôt que 0,5 ; pour la caméra à la troisième personne, couloirs d'au moins 4 à 5 gabarits **[E]**.
- **Vérité des règles** : le champ de distance **en entiers** dans `core_sim` (dedans, dehors, plafond, eau, pente). Le maillage en `f32` ne sert qu'à l'image et à la collision Godot ; sa reproductibilité entre machines n'est pas à supposer **[E]**.
- **Graine** : `grotte = f(graine du monde, version du générateur, identifiant)`. La grotte est un **objet à part entière**, généré d'un bloc sur un fil quand le joueur approche (200 à 300 m), pas découpé selon l'ordre de chargement des morceaux de 192 m. La carte du monde (48 m) ne stocke que type, position, orientation et rayon englobant **[E]**.
- **Taille** : un volume de 64 × 32 × 64 m à 0,5 m fait environ 1 M d'échantillons ; le bruit coûtera plus que le maillage ; ordre de grandeur visé 100 ms sur un fil, à mesurer **[E]**.
- **Détail** : loin, seule la bouche se voit (tache sombre ou affleurement) ; près, une seule finesse ; au-delà, régénérer à 1 ou 2 m. Pas de raccord entre niveaux dans une même grotte **[E]**. `ImporterMesh.generate_lods` est décrit pour l'import ; son usage à l'exécution n'est pas documenté ([docs](https://docs.godotengine.org/en/stable/classes/class_importermesh.html)).
- **Occlusion** : un `ArrayOccluder3D` produit par script ; l'élagage est le plus efficace avec de nombreuses petites pièces ([docs](https://docs.godotengine.org/en/stable/tutorials/3d/occlusion_culling.html)). Sous terre, couper herbe, arbres et ombres lointaines **[E]** : la grotte peut coûter **moins** que le dehors.

## 3. Rendu

### 3.1 Illumination globale dans Godot 4

| Technique | Monde généré | Pour une grotte | Source |
|---|---|---|---|
| SDFGI | oui, sans précalcul ; Forward+ seul | parmi les plus chères ; fuites (« Use Occlusion » coûte) ; environ 30 images pour converger ; une géométrie modifiée ne s'actualise qu'en s'éloignant ; pas d'occulteurs ni d'émissifs dynamiques ; couper « Read Sky Light » en intérieur | [docs](https://docs.godotengine.org/en/stable/tutorials/3d/global_illumination/using_sdfgi.html) |
| VoxelGI | seulement si généré d'avance ; cuisson de plusieurs secondes | `interior`, murs épais contre les fuites, 8 au plus ; chère | [introduction](https://docs.godotengine.org/en/stable/tutorials/3d/global_illumination/introduction_to_global_illumination.html), [VoxelGI](https://docs.godotengine.org/en/stable/tutorials/3d/global_illumination/using_voxel_gi.html) |
| LightmapGI | **non** (cuisson dans l'éditeur) | écartée | [introduction](https://docs.godotengine.org/en/stable/tutorials/3d/global_illumination/introduction_to_global_illumination.html) |
| ReflectionProbe | oui | `interior` (ignore le ciel), ambiante personnalisée, projection en boîte, mise à jour unique : peu chère | [classe](https://docs.godotengine.org/en/stable/classes/class_reflectionprobe.html) |

**Recommandation [E]** : précalculer dans Rust, à la génération, deux valeurs par sommet, comme l'occlusion par rayons de [GPU Gems 3](https://developer.nvidia.com/gpugems/gpugems3/part-i-geometry/chapter-1-generating-complex-procedural-terrains-using-gpu) : **ciel visible** (rayons vers les ouvertures) et **lueur reçue** des sources fixes. Matériau de grotte en [`ambient_light_disabled`](https://docs.godotengine.org/en/stable/tutorials/shaders/shader_reference/spatial_shader.html), ambiante reconstruite à partir de ces valeurs. Pour la créature : la même donnée échantillonnée en quelques sondes le long du graphe. Ajouter au plus 8 `OmniLight3D` sans ombre (limite Forward+ large : 512 éléments en vue, [docs](https://docs.godotengine.org/en/stable/tutorials/3d/lights_and_shadows.html)). SDFGI reste un bonus du réglage « élevé », à comparer sur image.

**Piège à vérifier en premier [E]** : le soleil qui traverse la roche quand l'ombre directionnelle est hors portée ou que seule une face projette. Essayer l'ombre double face sur le maillage, et exclure les salles profondes du masque de lumière du soleil.

### 3.2 Exposition et adaptation de l'œil

- Réel : les bâtonnets prennent le relais après 5 à 8 min, seuil final vers 10⁻⁵ cd/m² après environ 40 min ; les cônes (couleur) servent au-dessus d'environ 0,03 cd/m² ([Webvision](https://www.webvision.pitt.edu/?p=163)).
- Godot : exposition automatique en **Forward+ seulement**, réglages `scale` et `speed` ([CameraAttributes](https://docs.godotengine.org/en/stable/classes/class_cameraattributes.html)) ; bornes en EV100 avec les unités physiques ; elle ne rattrape pas une dynamique trop grande ([docs](https://docs.godotengine.org/en/stable/tutorials/3d/physical_light_and_camera_units.html)).
- **Recommandation [E]** : une courbe d'exposition pilotée par le « ciel visible » au point de la caméra, plutôt que l'automatique (qui grise le noir et brûle les lueurs). Entrée : 2 à 3 s d'assombrissement ; puis 10 à 20 s pendant lesquelles les lueurs montent. Sortie : éblouissement d'une seconde. Toujours un minimum lisible autour de la créature (le joueur cherche un abri), désaturé.

### 3.3 Matière émissive et bioluminescence

- Godot : `emission_energy_multiplier`, ou intensité en nits avec les unités physiques ; un émissif n'éclaire les autres surfaces qu'avec VoxelGI, SDFGI ou lightmaps ([BaseMaterial3D](https://docs.godotengine.org/en/stable/classes/class_basematerial3d.html)). D'où la lueur précalculée de 3.1.
- Couleurs de départ **[E]** (conversion approximative longueur d'onde vers sRGB, à ajuster sur photo) : vers luisants 487 nm `#2FE6E0` ; plancton 474 nm `#2FB4FF` ; bactéries 490 nm `#6FE8E8` très pâle ; champignons 525 nm `#6BFF5A`. Désaturer de 20 à 40 % : à ce niveau l'œil réel voit peu la couleur.
- Scintillement **[E]** : vers = souffle lent (3 à 8 s), phase par voisinage, extinction par plaques si la créature fait du bruit ou de la lumière (idée de jeu, non vérifiée pour l'animal) ; plancton = éclair de 0,1 à 0,5 s à l'endroit agité, puis noir ; champignons = fixe ; bactéries = nappe immobile.
- Points lumineux : `MultiMesh` de quads face caméra, taille minimale d'environ 1,5 pixel pour éviter le scintillement, halo par le glow. Fils : quelques segments instanciés, visibles seulement près **[E]**.

### 3.4 Cristaux translucides

- Godot offre réfraction (échelle par défaut 0,05), diffusion sous la surface, transmittance, contre-jour ([BaseMaterial3D](https://docs.godotengine.org/en/stable/classes/class_basematerial3d.html)). Écrire `ALPHA` fait passer en transparent, et **les transparents n'apparaissent pas** dans la texture d'écran : un cristal réfractant ne montre pas les cristaux derrière lui ([shaders spatiaux](https://docs.godotengine.org/en/stable/tutorials/shaders/shader_reference/spatial_shader.html)). `BACKLIGHT` est l'approximation bon marché.
- **Recette [E]** : matériau **opaque**. Couleur = faux intérieur (parallaxe sur deux ou trois couches d'inclusions) + réflexion de la sonde + contre-jour aux bouts minces + arêtes chanfreinées à normales dures. Idée des couches de profondeur : [80.lv](https://80.lv/articles/breakdown-how-to-create-an-optimized-and-realistic-crystal-material) (non vérifié, à lire). Vraie réfraction réservée à un ou deux cristaux proches.
- Gemmes taillées en temps réel : [Guy et Soler, SIGGRAPH 2004](https://history.siggraph.org/?p=116121) (non vérifié, sans doute excessif ici).
- Forme : prisme à six pans à pointe biseautée, 3 ou 4 variantes, groupés en éventails ; le gypse réel a une section aplatie et des faces obliques **[E]** (vérifier sur photo).

### 3.5 Glace profonde

**[E]** Opaque. À la génération, épaisseur de glace au-dessus de chaque sommet (rayon dans le champ de distance) ; au shader, `transmission = exp(-k × épaisseur)` avec les k de `science-du-monde.md`, multipliée par la lumière du jour, ajoutée en émission. Par-dessus : normale en cupules, reflet net, quelques bulles en parallaxe. Voûte mince près de la bouche = blanc ; épaisse = bleu profond ; très épaisse = presque noir. Coût par image quasi nul, et aucune ombre ne manque.

### 3.6 Roche mouillée, brume, rayons, particules

- Mouillé : recette Lagarde déjà citée dans [terrain-photorealiste.md](terrain-photorealiste.md) ; sous terre, l'appliquer le long des suintements et sous les stalactites, avec des zones sèches pour le contraste **[E]**.
- Brume volumétrique : Forward+ seul, `FogVolume` en ellipsoïde, cône, cylindre ou boîte ; portée finie, diffusion simple, des volumes minces scintillent, la reprojection laisse des traînées ; une lumière devient un rayon visible avec ombres actives ([docs](https://docs.godotengine.org/en/stable/tutorials/3d/volumetric_fog.html)). Si la brume globale est coupée (profils bas), un cône additif à fondu en profondeur remplace le rayon **[E]**.
- Poussière : particules seulement dans le volume du rayon. Gouttes : une goutte sous chaque grande stalactite, avec onde sur la flaque et son au même instant. Vapeur à la bouche quand l'air diffère **[E]**.
- Eau souterraine : plan immobile, noir, réflexion nette ; la goutte est la seule ride **[E]**.

## 4. Mise en scène

**Sources.**
- **Refuge et panorama** : alterner lieux clos d'où l'on observe et espaces ouverts où l'on est exposé ; plafond bas = refuge, haut = panorama ; la pénombre rend curieux, l'ombre inquiète ([C. Totten, Game Developer](https://gamedeveloper.com/design/designing-better-levels-through-human-survival-instincts)). C'est la définition d'un bon gîte : niche basse au bord d'une grande salle.
- **Cacher et dévoiler** : des masses en triangle dévoilent peu à peu ce qu'elles cachent ; repères de trois tailles ; chaîne d'intérêts où chaque découverte en montre une autre ([traduction d'une conférence CEDEC 2017](https://gist.github.com/idbrii/e39fe96279aa1670319bfa521d907399), à lire pour le principe).
- **Lumière qui guide** : éclairer les sorties et le chemin, hiérarchiser les entrées par l'intensité, contraindre le point de vue par les murs puis éclairer pour ce point de vue ([atelier GDC 2018, Shaver et Yang](http://www.blog.radiator.debacle.us/2018/03/gdc-2018-how-to-light-level-slides-and.html)).

**Gabarit d'une merveille [E]**, à encoder dans le graphe :
1. **Indice dehors** (200 m, règle 11 de la spec) : vapeur, courant d'air, cercle d'arbres plus verts, bruit d'eau, lueur au crépuscule.
2. **Goulet** bas et coudé, 10 à 30 m, qui assombrit, adapte l'œil et interdit de voir la salle trop tôt.
3. **Seuil** : sortie en hauteur sur la salle, caméra qui recule un peu, sons qui s'élargissent.
4. **Étalon d'échelle** : une petite chose connue (plante, ossement, créature) près de la chose immense.
5. **Une seule idée** par salle, une couleur dominante, le reste dans le noir.
6. **Raison d'y revenir** : nourriture rare, gîte, raccourci ; **seconde sortie** ailleurs.
7. **Temps** : un rayon qui n'atteint le fond qu'à midi, des vers qui s'éteignent au bruit, une marée qui ferme la grotte marine.

**Son.** `Area3D` sait envoyer les sons de sa zone vers un bus de réverbération, avec dosage et uniformité ([classe](https://docs.godotengine.org/en/stable/classes/class_area3d.html)) ; une zone par salle, réglée d'après son volume calculé **[E]**. Gouttes spatialisées, passage sec au résonnant sur 5 m, silence du vent dès le coude, chant d'eau lointain qui guide vers la sortie **[E]**. Des zones préréglées par pièce sont aussi la pratique décrite par [Intel et les auteurs d'un moteur commercial](https://www.intel.com/content/www/us/en/developer/articles/case-study/hitman-2-enhancing-reverb-on-modern-cpus.html) (non vérifié).

## Ordre de travail proposé [E]

| Lot | Contenu | Critère visible |
|---|---|---|
| 1 | Champ de distance en entiers, surface nets, trou dans le terrain (hors monde : sur la rive actuelle) | entrer et sortir d'un tube sans couture ni chute ; soleil qui ne traverse pas |
| 2 | Éclairage précalculé par sommet, courbe d'exposition | captures bouche, coude, salle ; 30 images par seconde au moins sur 8 Go |
| 3 | Voûte aux vers luisants | une image jugée « waouh » par le `juge` |
| 4 | Faille et puits de lumière | idem |
| 5 | Glace, puis cristaux | idem |

## Ce que je n'ai pas trouvé ou pas pu vérifier

- Aucune conférence technique dédiée au **raccord entre grottes en volume et champ de hauteur** dans un jeu livré ; les trois raccords du § 2.4 sont les miens.
- Aucune mesure de coût de SDFGI, de la brume ou d'un maillage de grotte sur une carte de 8 Go ; aucun comportement documenté de SDFGI **dans des grottes** précisément.
- Pages refusées, absentes ou muettes : article PMC sur la croissance du gypse (contrôle anti-robot) ; communiqué GSA sur Pulpí ; Live Science (Pulpí, Malcham) ; page NPS sur le climat des grottes ; PDF du dual contouring ; page USGS sur les tubes de lave.
- L'article de 2007 sur Naica (température de croissance d'environ 54 °C d'après une reprise de son résumé) n'a pas été lu.
- Valeurs d'émission du plancton et des bactéries : vues seulement en résultats de recherche. Luminance réelle des vers luisants et des champignons, en cd/m² : non trouvée.
- Le bruit que feraient s'éteindre les vers luisants : non vérifié, à traiter comme une invention de jeu.
- Canyons en fente : aucune source scientifique ouverte.
- Aucune catégorie Commons utile pour Sơn Đoòng (un seul fichier). Aucune photo n'a été ouverte une à une ni sa licence lue.
- Synthèse sonore de gouttes et réverbération calculée d'après la géométrie : non étudiées.
- L'exposition automatique, `ambient_light_disabled` avec la brume, l'ombre double face et `discard` sur le terrain restent à essayer en 4.8 (documentation « stable » lue, pas la version figée).
