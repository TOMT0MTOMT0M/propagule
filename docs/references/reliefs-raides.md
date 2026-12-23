# Reliefs raides : falaises, canyons, parois, et ce qui se franchit à pied

Recherche web du 23/12/2026 pour la [spec 017](../specs/017-monde-ouvert.md), règle 13 bis. Rien n'a été installé, codé ni mesuré. Ne répète pas [generation-du-monde-ouvert.md](generation-du-monde-ouvert.md) (condensation des pentes § 1.1, érosion fluviale § 1.3, érosion thermique § 1.5, terrasses et failles § 2.1, volumes et surplombs § 2.2, crevasses § 2.4) ni [science-du-monde.md](science-du-monde.md) (angles de repos).

**Marques** : [L] page ouverte ; [R] vu dans un résultat de recherche seulement, donc **non vérifié** ; [G] connaissance générale, sans source ouverte ici ; [C] calcul fait ici ; [P] proposition à nous. Les liens photo mènent à des pages illustrées : leur adresse répond, les images n'ont pas été regardées, aucune n'a été téléchargée.

## En bref

- Nos seuils de 30° et 40° tiennent, à condition de mesurer la pente du sol (pas celle du trajet) et d'éviter les longues surfaces entre 38 et 45°.
- La règle côté code est décrite dans [systemes/pentes.md](../systemes/pentes.md), écrit pendant cette recherche : mêmes seuils de 30° et 40°, dans `core_sim/src/slope.rs`, pas encore branchée d'après ce document (non vérifié ici).
- La forme qui se lit : un haut net, une paroi de roche nue litée, un talus d'éboulis au pied.

## 1. Le réel, avec des chiffres

Climats et biomes cités dans ce tableau : [G].

| Famille | Hauteur, largeur, pente | Roche et processus | Où | Au pied | Photos |
|---|---|---|---|---|---|
| Falaise littorale | Moher environ 214 m sur 14 km [R] ; record cité : Kalaupapa, environ 1 010 m [L] | la mer sape un trait de côte qui recule [L] ; craie, calcaire, grès, granite, basalte [L] | tous les climats | blocs, plate-forme rocheuse, plage [G] | [Moher](https://en.wikipedia.org/wiki/Cliffs_of_Moher) |
| Escarpement, cuesta | revers sous 20°, front bien plus raide [R] ; hauteur typique non trouvée | couches inclinées : la roche dure résiste, la tendre part ; ou faille [L] | bassins sédimentaires, rifts | talus puis glacis | [escarpement](https://en.wikipedia.org/wiki/Escarpment), [cuesta](https://en.wikipedia.org/wiki/Cuesta) |
| Canyon en gradins | Grand Canyon : 1,6 km de profondeur moyenne, 16 km de large en moyenne, 28,8 au plus [R] | grès et calcaire en parois, argilites en pentes, qui sapent la couche dure [R] | plateaux arides | talus sur chaque banc tendre, rivière au fond | [Grand Canyon](https://en.wikipedia.org/wiki/Grand_Canyon) |
| Gorge à parois verticales | Black Canyon : jusqu'à 829 m de profond, 12 m de large à la rivière aux Narrows ; pente du lit 8 m/km, 45 au plus [L] | rivière rapide qui incise une roche dure [G] | toute zone soulevée | éboulis par endroits, eau | [Black Canyon](https://en.wikipedia.org/wiki/Black_Canyon_of_the_Gunnison_National_Park) |
| Canyon en fente | plus de 10 fois plus profond que large ; Antelope : environ 40 m, moins de 1 m par endroits [R, sites touristiques] | crues brèves dans le grès [G] | déserts | sable lisse | [slot canyon](https://en.wikipedia.org/wiki/Slot_canyon) |
| Mesa, butte | mesa : sommet plus large que haut ; butte : plus étroit que haut [R] ; hauteurs typiques non trouvées | chapeau de roche dure sur couches tendres [R] | déserts, steppes | cône d'éboulis tout autour | [mesa](https://en.wikipedia.org/wiki/Mesa), [Monument Valley](https://en.wikipedia.org/wiki/Monument_Valley) |
| Vallée en auge | profil parabolique, parois très raides, fond plat ; des centaines de mètres [L] | glacier qui élargit une vallée [L] | montagnes englacées ou qui l'ont été | cônes d'éboulis, cascades des vallées suspendues | [vallée en U](https://en.wikipedia.org/wiki/U-shaped_valley), [Lauterbrunnen](https://en.wikipedia.org/wiki/Lauterbrunnen) |
| Fjord | Sognefjord : 1 308 m de fond, parois jusqu'à environ 900 m [R] | auge glaciaire envahie par la mer, seuil à l'embouchure [R] | côtes froides | eau profonde, deltas des torrents | [Sognefjord](https://en.wikipedia.org/wiki/Sognefjord) |
| Tours de karst | flancs presque verticaux, base sous 1,5 fois la hauteur [R] ; pitons d'environ 200 m à Guilin [R] | calcaire massif dissous et sapé par les rivières [R] | surtout tropiques humides | plaine d'alluvions plate, rivière | [Li](https://en.wikipedia.org/wiki/Li_River), [karst à tours](https://en.wikipedia.org/wiki/Tower_karst) |
| Cirque | paroi de fond plus raide qu'un talus (au-delà de 31 à 36°), plancher sous 20° [R] ; la paroi fait environ 72 % de la surface [R] | creusement par un petit glacier [G] | hautes montagnes | lac ou tourbière [R] | [cirque](https://en.wikipedia.org/wiki/Cirque), [Gavarnie](https://en.wikipedia.org/wiki/Cirque_de_Gavarnie) |
| Crête en lame | chiffres non trouvés | deux cirques ou deux vallées qui se rejoignent [G] | hautes montagnes | éboulis des deux côtés | [arête](https://en.wikipedia.org/wiki/Ar%C3%AAte), [Crib Goch](https://en.wikipedia.org/wiki/Crib_Goch) |
| Grande paroi | Trango : environ 1 340 m ; Troll : environ 1 100 m [L] | granite et roches massives, glace [G] | hautes latitudes et altitudes | champ de blocs, glacier | [Troll](https://en.wikipedia.org/wiki/Troll_Wall) |
| Éboulis | angle de repos proche de 35° [R] ; profil concave, raide en haut, doux au pied [L] | chutes de pierres d'une paroi [L] ; les gros blocs roulent le plus loin [L] | surtout froid et sec | lui-même ; souvent moins raide que l'angle de repos [L] | [scree](https://en.wikipedia.org/wiki/Scree) |
| Ravines, badlands | à Tainan : 9 ± 7,7 m de la vallée à la crête, versants à 48 ± 9° (43° après les typhons) [L] | argile peu consolidée, pluie violente, peu de végétation [L] | semi-aride, ou argiles en climat humide [L] | fond de ravine plat, cônes de boue | [badlands](https://en.wikipedia.org/wiki/Badlands), [ravine](https://en.wikipedia.org/wiki/Gully) |

- Sur carte d'altitude, les géologues prennent pour « falaise » des seuils différents : plus de 37°, 45° ou 60° selon les études [R] [Loye et al. 2009](https://nhess.copernicus.org/articles/9/1643/2009/nhess-9-1643-2009.pdf). Le seuil dépend de la roche et de la finesse de la carte.
- Les côtes à falaises représenteraient environ 52 % du littoral mondial (Young et Carilli 2019) [R] [fiche](https://openpolar.no/Record/crwiley:10.1002%2Fesp.4574) : une falaise au bord de mer est banale.
- Angles de repos : sable sec 34°, neige 38°, gravier concassé 45°, gravier naturel mêlé de sable 25 à 30° [L] [tableau](https://en.wikipedia.org/wiki/Angle_of_repose).

## 2. Ce qu'on peut franchir à pied

### Humains

- **Énergie** (tapis, −45 % à +45 %, soit ±24°) : la marche coûte au minimum 1,6 J/kg/m à plat et environ 17 J/kg/m à +45 %, dix fois plus. La pente la plus économique pour gagner de la hauteur en montagne est de 20 à 30 %, soit 11 à 17° [R] [Minetti et al. 2002](https://iris.unibs.it/handle/11379/540545).
- **Vitesse** (formule de Tobler, tirée des données d'Imhof) : `6·e^(−3,5·|pente + 0,05|)` km/h, pente = tangente. 5 km/h à plat, 1,4 à 20° [L] [Tobler](https://en.wikipedia.org/wiki/Tobler%27s_hiking_function) ; 0,7 à 30° et 0,27 à 40° [C, hors du domaine d'observation probable].
- **Lacets** : au-delà d'une pente critique, monter en zigzag coûte moins que monter droit (Llobera et Sluckin 2007) [R] [résumé](https://www.washington.edu/news/2008/02/21/zigzag-not-the-shortest-route-but-often-the-most-efficient/).
- **Sentiers** : les sentiers accessibles de l'US Forest Service restent sous 5 % sans limite de longueur, avec 12 % pour plafond [R] [norme](https://www.fs.usda.gov/t-d/pubs/htmlpubs/htm12232806/page21.htm). La pente maximale d'un sentier de randonnée ordinaire : non trouvée.
- **Avec les mains** : l'échelle de Yosemite classe de 1 (sentier) à 5 (escalade), par les gestes et non par l'angle [R] [YDS](https://en.wikipedia.org/wiki/Yosemite_Decimal_System).

### Animaux

- **Chevaux** : 20 % (11°) de pente maximale conseillée sur une piste équestre [R] [Forest Service](https://www.fs.usda.gov/t-d/pubs/htmlpubs/htm07232816/page08.htm). C'est une norme de piste, pas la limite de l'animal (non trouvée).
- **Bovins** : évitent les pentes de plus de 20 % (11°), observés jusqu'à 30 à 39 % [R] [Ganskopp et Vavra](https://www.greatoldbroads.org/wp-content/uploads/formidable/44/Ganskopp-and-Vavra_Slope_cattle_seOregon_highlighted.pdf).
- **Girafes** : tolèrent environ 12°, limite au-delà de 20° [R] [étude GPS](https://scienceblog.com/550246/steep-slopes-pose-unexpected-challenge-for-giraffe-conservation/). **Éléphants** : 5 % des positions sur plus de 30° dans une réserve [R].
- **Cerfs** : seuil non trouvé.
- **Chèvres des Rocheuses** : leur « terrain de fuite » est défini de plus de 25° à plus de 50° selon les auteurs ; en fuite, elles gagnaient des pentes de 56° en moyenne [R] [Sarmento et Berger 2020](https://peerj.com/articles/9296).
- **Bouquetins** : ils grimpent le parement presque vertical du barrage de Cingino pour lécher les sels [R] [National Geographic](https://www.nationalgeographic.com/science/article/101101-ibex-goats-dam-italy-bighorn-sheep-wyoming-science).
- **Geckos** : adhérence sèche par des millions de poils fins (forces de van der Waals), sur paroi lisse et verticale [R] [Autumn et al. 2000](https://www.nature.com/articles/35015073).

### Quand on glisse

| Sol | Repère | Source |
|---|---|---|
| Éboulis | instable vers 33 à 38° | § 1 |
| Glace mouillée, chaussures d'hiver | on ne tient plus vers 19° au mieux, 9° avec certaines bottes | [R] [étude](https://pubmed.ncbi.nlm.nih.gov/26555738/) |
| Neige | plaques d'avalanche surtout de 30 à 50°, coulées fréquentes au-delà de 50° | [R] [avalanche.org](https://avalanche.org/avalanche-encyclopedia/terrain/slope-characteristics/slope-angle/) |
| Herbe mouillée, roche mouillée, boue | non trouvé | |

### Seuils proposés pour le jeu [P]

| Pente du sol | Effet | Vitesse conseillée |
|---|---|---|
| 0 à 20° | marche | de 100 à 70 %, continue |
| 20 à 30° | marche essoufflée | de 70 à 45 % |
| 30 à 40° | montée lente et coûteuse : plus de course ni de saut vers l'amont, effort qui vide la réserve | de 45 à 20 % |
| plus de 40° | infranchissable en montée ; en descente, on glisse ou on tombe | 0 |

- **30° et 40° tiennent.** Un talus au repos (33 à 35°) tombe dans la bande lente, comme dans le réel, et la paroi reste au-dessus. Un randonneur réel passe parfois plus raide en s'aidant des mains : c'est justement ce qu'on réserve à l'évolution.
- Les vitesses sont volontairement plus généreuses que Tobler : à 13 % de la vitesse à 30°, le jeu serait pénible.
- Par sol : sur glace, abaisser le blocage vers 20° ; sur éboulis et neige, garder 40° mais faire redescendre lentement entre 30 et 40°.

## 3. Comment les jeux empêchent d'escalader (techniques)

### La règle

- **Limite de pente du contrôleur.** Godot : `CharacterBody3D.floor_max_angle`, 45° par défaut ; au-delà la surface est un mur (`floor_block_on_wall`) ; `floor_snap_length` colle au sol en descente [L] [doc](https://docs.godotengine.org/en/stable/classes/class_characterbody3d.html). Rapier sépare l'angle maximal de montée et l'angle minimal de glissade (exemple : 45° et 30°) [L] [doc](https://rapier.rs/docs/user_guides/rust/character_controller_slopes/).
- **Chez nous** [P] : la règle vit dans `core_sim` (serveur autoritaire, hauteur au pas de 0,375 m, entiers), appliquée par **une seule fonction à toute créature**, joueurs et bêtes, y compris dans leur recherche de chemin. Godot ne décide rien.
- **Coût et endurance** : le coût par mètre croît avec la pente (Minetti) ; `creature_core` calcule déjà un coût d'escalade (`climb_mj_per_m`).

### Les pièges

- **Zigzag** : en biais, la pente du trajet est plus faible que celle du sol. Bloquer sur la pente du sol (norme du gradient) ; si elle dépasse 40°, retirer du déplacement toute la part qui monte, garder la part en travers [P].
- **Sauts répétés** : pas d'impulsion depuis un sol de plus de 40°, et la chute continue en glissade. Un développeur signale qu'une infime vitesse verticale restante suffit à gravir un mur [R] [forum Unity](https://discussions.unity.com/t/character-controller-climbs-everything-thats-not-perpendicular/845631).
- **Bords et arêtes de maille** : une normale lue sur une seule face peut offrir un « plancher » d'un triangle. Mesurer la pente sur la longueur du corps (environ 1,5 m), pas sur 0,375 m, et laisser passer les marches plus basses qu'une fraction de la patte [P].
- **Coins rentrants, rochers posés contre la paroi** : vérifier la hauteur d'arrivée, pas seulement l'angle sous les pieds ; la collision des rochers suit la même règle [P].
- **Fond sans sortie** : test automatique que toute zone où l'on peut descendre a une sortie (voir § 5).

### La lisibilité

- Un studio interdit toute surface entre 30 et 45° pour que le joueur n'ait jamais de pente ambiguë [L] [80.lv](https://80.lv/articles/defining-environment-language-for-video-games/). Un autre vise à ce qu'on voie dès l'entrée ce qui se grimpe [L] [Blendo](https://blendogames.com/news/post/2026-06-xx-leveldesign_readability/).
- **Pour nous** [P] : rupture de pente nette en haut et en bas ; roche nue au-delà de 40°, végétation seulement sur les vires ; strates horizontales visibles ; talus au pied qui annonce le mur de loin ; ombre propre dans la paroi. Aucune matière de falaise sur une pente franchissable, et l'inverse. Ces indices suffisent, sans marquage artificiel sur la roche.

## 4. Comment les générer dans un champ de hauteurs

| Technique | Principe | Coût | Source et licence |
|---|---|---|---|
| **Dureté par couches** | une dureté selon la cote (bancs inclinés) ; l'érosion et l'angle limite dépendent de la couche : replats sur le tendre, parois sur le dur | faible à moyen | [R] [Benes et Forsbach 2001](https://www.cs.purdue.edu/homes/bbenes/papers/Benes01SCCG.pdf), sans code trouvé : à réécrire |
| **Terrasse à fonction de marche** | remplacer `h` par une marche adoucie dans un masque de région ; voir § 2.1 de l'autre page | très faible | [L] [symbios-ground](https://docs.rs/crate/symbios-ground/0.3.0), Rust **MIT** (terrasses par cellules de Voronoi ; flottant probable : idée à porter) |
| **Mesas par couches et failles** | disques et failles empilent un champ à couches, puis érosion selon la dureté | faible | [R] [Warszawski et al. 2019](https://www.mdpi.com/2076-3417/9/11/2352/html), sans code trouvé : à réécrire |
| **Érosion thermique et talus** | au-delà d'un angle propre à chaque matière, la matière descend ; angle haut = falaise gardée, 33 à 37° = éboulis | moyen (itératif, carte seulement) | [L] symbios-ground (angle réglable), **MIT** ; § 1.5 de l'autre page |
| **Incision de canyon** | loi du courant avec érodabilité `K` faible dans la roche dure et soulèvement : gorges et ruptures de pente du lit | moyen (déjà prévu) | [R] [ruptures et lithologie](https://esurf.copernicus.org/articles/10/229/2022/esurf-10-229-2022.xml) ; fastscapelib **GPL-3.0 : à réécrire** |
| **Falaise par carte de placement** | un tracé (côte exposée, faille, bord de plateau) et une distance signée : saut de hauteur sur une faible largeur, bruité le long du tracé, talus ajouté au pied | très faible | [P], aucune source : c'est la nôtre |
| **Falaise par seuil de pente** | là où la pente dépasse un seuil dans la roche dure, l'accentuer (et aplatir autour) | très faible | [P] ; piège : murs partout si le masque manque |
| **Bruit à crêtes** | `1 − abs(bruit)` empilé, pour arêtes et lames | très faible | [G] ; idée générale, à écrire en entiers |
| **Stratigraphie plissée** | les couches sont déformées avant l'érosion | moyen | [R] [Cordonnier et al. 2018](https://www.cs.purdue.edu/homes/bbenes/papers/Cordonnier18TVCG.pdf), sans code : à réécrire |
| **Simulation de grès** (arches, mesas) | altération physique en volume | fort, hors ligne | [R] [Yang et al. 2025](https://cs.purdue.edu/homes/bbenes/papers/Yang25ToG.pdf), aucun code trouvé |

Autres codes d'érosion annoncés **MIT**, sans gestion de dureté constatée [R] : [SimpleHydrology](https://github.com/weigert/SimpleHydrology), [SoilMachine](https://github.com/weigert/SoilMachine). Relire le fichier LICENSE avant tout emprunt.

**Limites du champ de hauteurs.**
- Une seule hauteur par point : ni surplomb ni fente en dévers. Poser des maillages de falaise avec leur collision, et garder les volumes pour les lieux singuliers (§ 2.2 de l'autre page).
- Sur une paroi à 80°, une case de 0,375 m s'étire sur 2,2 m [C] : projection triplanaire (texture projetée selon les trois axes) [R] [Golus](https://bgolus.medium.com/normal-mapping-for-a-triplanar-shader-10bf39dca05a), licence du code non vérifiée, à réécrire.
- Les arêtes hautes et basses suivent la grille et font des dents : bruiter le tracé à 2 à 5 m et cacher la lèvre sous des blocs [P].
- La carte à 48 m ne contient pas les parois : elle en donne la place (dureté, tracé, type) ; le morceau fin les dessine, point par point, sans itération [P].

## 5. Recommandations pour PROPAGULE [P]

### Les cinq reliefs à faire en premier

Classés par gain rapporté au travail. Les hauteurs sont en mètres de jeu, choisies et non mesurées ; elles respectent la règle 13 (pas de face nue de plus de 60 × 60 m).

| Rang | Relief | Biomes | Comment | Taille |
|---|---|---|---|---|
| 1 | **Escarpement à bancs** (faille ou couche dure) avec talus | prairie, savane, maquis, forêts | carte de placement + talus | 8 à 30 m, long de 200 à 800 m |
| 2 | **Falaise littorale** | littoral, toundra | côte exposée et roche dure : saut au trait de côte, blocs, piliers posés | 10 à 40 m |
| 3 | **Mesas, buttes et canyon à gradins** | désert, savane | terrasses et dureté par couches | 15 à 40 m ; canyon de 30 à 150 m de large |
| 4 | **Gorge de rivière** | montagnes, taïga, forêt humide | sur les tronçons en forte pente et roche dure, rapprocher les berges en parois | 10 à 50 m de profond, 8 à 25 m de large |
| 5 | **Paroi de cirque et auge** | glace, toundra, hautes montagnes | profil en U sur les drains froids, paroi en tête | 30 à 60 m par ressaut |

Ensuite : tours de karst (forêt humide, très beau mais demande des maillages), ravines de badlands (désert), coulées à bord raide (volcanique). Les marais n'en ont pas besoin.

### La règle de pente conseillée

Celle du § 2, plus une règle de génération : **évider la bande 38 à 45°**. Une courbe appliquée à la pente des parois les pousse au-delà de 50°, et les versants ordinaires restent sous 38°. À vérifier sur l'histogramme : part des terres entre 38 et 45° faible, part au-delà de 40° non nulle.

### Garder tous les lieux reliés

1. Tracer d'abord les chemins garantis (la carte les calcule déjà, sous 20° entre voisins).
2. Appliquer les opérateurs de falaise avec un masque qui s'annule à moins de 20 à 30 m d'un chemin.
3. Là où un chemin doit franchir un mur, tailler une brèche : éboulement en rampe (28° au plus), ravine, col, gué. Le canyon a ses ponts naturels ou ses fonds remontants.
4. Sur chaque ligne de falaise, une brèche tous les 200 à 400 m, pour que le détour reste court (règle des 200 m).
5. Test Rust, au pas fin, sur dix graines : parcours en largeur depuis les dix lieux avec la même fonction de pente que la marche ; aucune zone atteignable sans retour, aucun lieu enfermé. La connexité testée sur la carte à 48 m (`planet/walk.rs`) ne voit pas les parois.

### Ce qui peut devenir une capacité d'évolution

`creature_core::capabilities` a déjà `ClimbMode` (aucune, griffes, pelotes).

| Capacité | Effet proposé | Modèle réel |
|---|---|---|
| Pattes de montagne (sabots à bord dur, membres courts et forts) | blocage repoussé de 40 à 55° sur roche | chèvre, bouquetin |
| Griffes | paroi rugueuse et fissurée, lent, coûteux, chute possible | bouquetins, lézards |
| Pelotes adhésives | paroi lisse et verticale, petites masses seulement (l'adhérence croît avec la surface, le poids avec le volume) | gecko |
| Nage, vol plané | contourner ou descendre les falaises | déjà dans d'autres références |

Les roches lisses, friables ou mouillées restent fermées à certaines capacités : la falaise garde un sens après l'évolution.

## Ce que je n'ai pas trouvé

- Hauteurs et largeurs typiques des cuestas, mesas, crêtes en lame, et pentes mesurées des parois de cirque et d'auge.
- Limite de pente des chevaux et des cerfs ; glissade sur herbe, roche mouillée et boue ; pente maximale d'un sentier de randonnée ordinaire.
- Aucun code sous licence permissive qui produise des falaises par dureté de roche en entiers.
- Pages refusées : PDF de Minetti, fiche PubMed, article PeerJ (403) ; le PDF de Loye et al. n'a pas pu être lu.
