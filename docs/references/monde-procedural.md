# Monde procédural : existant, outils, interactions, cours d'eau

Étude du 22/12/2026. Aucun code ni asset n'a été téléchargé ni modifié. Les budgets en millisecondes sont des **estimations non mesurées** (le paysage lui-même n'a pas encore de mesure d'images par seconde).

## 1. Ce qu'on a déjà

D'après le code de `godot/landscape/` (un autre agent y travaille : l'état peut avoir changé), `docs/perf/landscape-proof.md` et les captures `out/essaim/paysage-2/`.

**En place**

- **Terrain** : carte lointaine de 6 km et carte proche de 384 m (37 cm par point), érosion calculée sur GPU au chargement, avec pentes, humidité, ruissellement et roche par point. Rives alternant talus raide et grève.
- **Rivière** : une seule, au tracé **imposé par une formule** (`river_x`, `river_half`, `water_y`), pas tracée par l'érosion. Elle descend d'une pente régulière.
- **Eau** : réfraction, absorption, reflets, écoulement à deux phases le long du lit, un peu d'écume au bord, ondes laissées par la créature.
- **Arbres et arbustes** : trois arbres (feuillu large, feuillu aéré, pin) et deux buissons, construits par `shapes.gd` (tronc, charpentières, rameaux de vraies feuilles), deux variantes chacun, deux niveaux de géométrie puis imposteurs à huit vues, lisières lointaines.
- **Herbe et sol** : prés par tuiles qui suivent la caméra, roseaux, fougères, tapis de feuilles basses, vent à deux échelles.
- **Cailloux et vestiges** : quatre formes de roche (champs de distance), semées le long des berges et sur les zones rocheuses, gravats, dalle, poutre, mur, lierre.
- **Traces** : empreintes, herbe couchée qui se relève, ondes dans l'eau (`trail.gd`).
- **Couches de détail par taille** (`detail_layers.gd`), de 6 cm à 12 m.
- **Textures** : Poly Haven et ambientCG (CC0), notées dans `THIRD_PARTY.md`.

**Ce que les captures montrent comme manques**

- La rivière est un ruban lisse : pas de pierre dans le lit, pas de sillage, pas de rapide, rien qui flotte. Le courant ne se voit presque pas.
- Les arbres sont espacés comme un verger, les troncs nus, sans sous-bois, souches, branches tombées ni jeunes pousses.
- À petite taille, l'herbe forme un rideau uniforme : ni litière, ni brindilles, ni gravier, ni rien à toucher.
- Rien n'est interactif hormis les traces. Seuls les gros rochers et les vestiges bloquent la marche (les arbres se traversent). L'eau profonde arrête la créature : pas de nage.
- La créature est encore une capsule, déplacée en GDScript : la preuve de paysage n'est pas reliée aux règles en Rust.

## Ce qui est déjà prévu

- **Sélection des idées** (`docs/idees/00-selection.md`) : végétation qui plie, sillons, pas selon le sol, silence qui trahit, mousse et lichen, nuées d'insectes, graines qui volent, pluie et éclaboussures, caustiques, silhouette des vestiges. Plus tard : sillage par carte de hauteur, lianes-cordes, éboulement qui ouvre un passage, marée et crue, boue qui colle, saisons, brume.
- **Couches de détail** : brins et feuilles mortes un par un sous 30 cm, buissons qui plient à taille moyenne, jeunes arbres pour les grands.
- **Monde** (`monde.md`) : sites avec température, lumière, trouble, sel, acidité, oxygène, nutriments, **courant** (« s'ancrer, filtrer ou dériver », champ prévu dans `core_sim`) et saisons. Rien de cela n'est encore dans les règles.
- **Arbres** (`idees/05`) : tronc-passerelle, bois mort sonore, fruits fermentés, champignons-consoles, liane qui cède, graines volantes.
- **Corps** (`corps-et-competences.md`) : sauter, courir, planer, voler, nager, creuser, grimper, avec des capacités déduites de la morphologie.

En résumé : le décor de base existe et il est bon de loin. Le sous-bois, le bois mort, le courant lisible et presque toute l'interaction restent à faire, et l'interaction demande d'abord des règles Rust pour la phase créature.

## 2. Outils et techniques

Règle appliquée : MIT, BSD, Apache-2.0, MPL-2.0, CC0 ou domaine public. « Dernière activité » = dernier envoi sur le dépôt, relevé le 22/12/2026 par l'API GitHub. La licence vient de la même source ou du texte de licence ; relire le fichier de licence au moment de tout emprunt. La compatibilité avec **notre** Godot 4.7.2 n'a été essayée pour aucun.

Constat général : notre paysage est déjà écrit sur mesure (tuiles, shaders lisant les cartes, érosion). Les greffons d'éditeur, faits pour placer à la main dans une scène, s'y branchent mal. **On reprend surtout des idées et quelques fonctions, rarement un greffon entier.**

### Arbres et buissons

| Outil | Licence | Godot | Activité | Ce qu'on reprendrait |
|---|---|---|---|---|
| [Cosmo Tree Gen](https://github.com/FrogCosmonaut/cosmo_tree_gen) | MIT | 4.6+ | 22/11/2026 | LOD du tronc, imposteur octaédrique, réglages par courbes. Code à lire ; inspiré d'EZ-Tree |
| [EZ-Tree](https://github.com/dgreenheck/ez-tree) | MIT (textures à vérifier à part) | non (JavaScript) | 16/07/2026 | Paramètres de branchement : noueux, torsion, effilement. Idée et formules |
| [Tree3D (gdTree3D)](https://github.com/JekSun97/gdTree3D) | MIT (LICENSE.md lu) | 4.5+, extension C++ | 06/10/2026 | Idée seulement : une extension native ajoute une chaîne de compilation |
| [Colonisation de l'espace, Runions et al. 2007](https://algorithmicbotany.org/papers/colonization.egwnp2007.html) | article : méthode | à écrire | 2007 | **La meilleure technique pour nos feuillus** |
| L-systèmes | domaine des idées | à écrire | | Fougères, herbes à tiges, ronces : formes régulières et peu chères |
| [Générateur d'arbres de Zylann](https://github.com/Zylann/godot_tree_generator_plugin) | non reconnue : incertain | Godot 3 | 2021 | Rien |

**Colonisation de l'espace** en deux lignes : on sème des points d'attraction dans le volume de la couronne, les branches poussent pas à pas vers les points les plus proches et les consomment ; l'épaisseur se déduit du nombre de branches portées. Elle donne les couronnes irrégulières, les charpentes de chêne et l'évitement entre voisins que nos branches en spirale ne donnent pas. Elle se calcule une fois par variante au chargement : aucun coût par image à triangles égaux. Je n'ai trouvé aucun greffon Godot 4 sous MIT qui la fournisse : une centaine de lignes à écrire.

### Rochers et cailloux

| Outil ou technique | Licence | Activité | Usage |
|---|---|---|---|
| [ProceduralRocks](https://github.com/Fyrecean/ProceduralRocks) | MIT, Godot 4.4 | 27/06/2025 | Idées de découpe ; notre générateur à champs de distance est déjà plus complet |
| Quarry (itch.io) | payant | | Inutilisable |
| Bruit cellulaire et plans de coupe | idée | | Arêtes franches, dalles stratifiées |
| Galet roulé : lisser le champ puis aplatir un axe | idée | | Galets de rivière |
| Empilement par tassement : poser, faire descendre selon la pente, caler sur les voisins | idée | | Éboulis, amas au pied des talus, sans moteur physique |

### Dispersion par règles

| Outil | Licence | Godot | Activité | Ce qu'on reprendrait |
|---|---|---|---|---|
| [ProtonScatter](https://github.com/HungryProton/scatter) | MIT (démos : textures non redistribuables) | 4.x (boutique : 4.4+, dernière version signalée instable) | 27/09/2026 | L'idée de pile de filtres |
| [Spatial Gardener](https://github.com/dreadpon/godot_spatial_gardener) | MIT | 4.2+ | 05/03/2025 | Rien : outil de peinture à la main |
| [Gaea](https://github.com/gaea-godot/gaea) | MIT | 4.x | 11/12/2026 | Rien pour le paysage ; graphe de génération |

Ce qu'il nous faut tient en une fonction : `densité(espèce) = pente × humidité × hauteur au-dessus de l'eau × roche × taches de bruit × ombre du couvert`. Nos cartes donnent déjà tout sauf le couvert. Ajouter :

- un tirage à distance minimale (grille perturbée ou disques de Poisson) pour éviter les alignements et les paquets ;
- des **associations** : champignons sur bois mort, litière sous les feuillus, mousse au nord des pierres, roseaux dans l'eau lente, bois flotté dans l'intérieur des méandres. C'est ce qui fait « vrai », bien plus que le nombre d'objets.

### Herbe, feuillage en masse, imposteurs

| Outil | Licence | Activité | Ce qu'on reprendrait |
|---|---|---|---|
| MultiMesh, plages de visibilité, LOD automatiques de Godot | MIT | intégré | Déjà utilisé |
| [GodotGrass (2Retr0)](https://github.com/2Retr0/GodotGrass) | MIT | 16/08/2024 | Touffes par bruit cellulaire, brins élargis de profil. Déconseille son ombre, très chère |
| [SimpleGrassTextured](https://github.com/IcterusGames/SimpleGrassTextured) | MIT sur GitHub, texture CC0 ; une fiche de la bibliothèque Godot affiche AGPL : **contradiction à lever avant tout emprunt** | 14/12/2026 | Rien : `trail.gd` fait mieux |
| [godot-imposter](https://github.com/zhangjt93/godot-imposter) | MIT, vérifié sur 4.5 bêta | 15/08/2025 | Encodage octaédrique, vues de dessus justes pour le vol |
| [Godot-Octahedral-Impostors](https://github.com/wojtekpil/Godot-Octahedral-Impostors) | MIT | 2021 | Référence d'origine |
| hdrsniped/octahedral-impostor-lod-godot | licence maison avec crédit : **inutilisable** | | Rien |

Nos imposteurs à huit vues horizontales suffisent au sol. Ils seront faux vus de haut : à changer avec le vol, pas avant.

### Bois mort, brindilles, litière

Aucun greffon utile trouvé. Tout se fait avec ce qu'on a :

- **tronc couché et souche** : `Shapes.tube` avec une courbe, une cassure en échardes, l'écorce existante, de la mousse selon la face tournée vers le ciel ;
- **brindilles** : quatre maillages de 30 à 60 triangles, en MultiMesh par tuiles, sous les arbres seulement ;
- **litière** : une matière au sol (déjà là) plus des feuilles mortes en volume, seulement à petite et moyenne taille ;
- **feuilles qui tombent** : `GPUParticles3D` avec la [collision sur carte de hauteur](https://docs.godotengine.org/en/stable/classes/class_gpuparticlescollisionheightfield3d.html) intégrée (pas de surplombs ; coûteuse si mise à jour en continu : la rafraîchir au déplacement seulement).

### Rivières, lacs, eau

| Outil ou technique | Licence | Godot | Activité | Ce qu'on reprendrait |
|---|---|---|---|---|
| [Waterways](https://github.com/Arnklit/Waterways) | MIT | branche `godot4_0`, état à vérifier | 17/12/2025 | **La recette de sa carte d'écoulement** : pente + distance à la rive + pression dans les étranglements, écume depuis un champ de distance aux obstacles. Pas le greffon (cuisson dans l'éditeur, courbes à la main) |
| [Water Flow in Portal 2, Vlachos 2010](https://advances.realtimerendering.com/s2010/index.html) | exposé : méthode | | 2010 | Carte d'écoulement à deux phases, décalées par bruit. Nous avons déjà les deux phases |
| [BeachSandbox](https://github.com/kanaworksai-hue/beach-sandbox) | MIT (nom et mascotte exclus) | 4.7.2, Forward+ | 19/10/2026 | Eau peu profonde avec sable érodable. Environ 3 ms sur RTX 3060 pour une grille 512² selon l'auteur. Trop cher pour toute la rivière ; à garder pour une plage ou un événement |
| Realistic Shoreline Waves (REBOOT16, itch.io) | code MIT, assets CC0 d'après la page (non vérifié) | 4.7 | | Mousse et déferlement de rive, pour la côte |
| [godot-interactive-water](https://github.com/Namey5/godot-interactive-water) | MIT | 4.3 | 06/02/2025 | Rien : `trail.gd` simule déjà les ondes |
| [rivergen](https://github.com/monoamin/rivergen) | MIT | non | 05/09/2024 | Idée de tracé source vers exutoire |
| [terrainHydrology](https://github.com/wattzhikang/terrainHydrology) | **aucune licence : inutilisable** | | 2023 | Lire l'article d'origine (Génevaux et al. 2013) |
| [Bassins versants, Red Blob Games](https://redblobgames.com/x/1723-procedural-river-growing/) | article | | | Arbre des affluents, ordre de Strahler pour la largeur |

**Lacs et mares** : remplir les cuvettes du relief jusqu'à leur col (algorithme « priority flood », connu et court), un plan d'eau par cuvette, sans courant, rides de vent. **Marées et crues** : faire monter lentement `water_y` ; les rives mouillées et les abris découverts suivent sans simulation.

### Végétation qui réagit

Tout est affaire de shader, sans simulation :

- **herbe couchée** : déjà fait ;
- **buissons et branches qui plient** : un tableau de 8 « pousseurs » (position, rayon, force) envoyé aux shaders de feuillage, déplacement pondéré par la distance au tronc, retour amorti ;
- **arbuste secoué** : une impulsion par plante (instant et force du choc), oscillation amortie, puis chute de fruits et de feuilles ;
- **arbre abattu** : bascule autour du pied, animation calculée, pas de physique rigide.

### Terrain

| Outil | Licence | Activité | Avis |
|---|---|---|---|
| [Terrain3D](https://github.com/TokisanGames/Terrain3D) | MIT | 14/12/2026 | Excellent pour sculpter à la main, avec semis à 10 LOD. **Ne pas migrer** : notre terrain est calculé |
| [MTerrain](https://github.com/mohsenph69/Godot-MTerrain-plugin) | MIT | 06/09/2026 | Idem |
| [Heightmap terrain de Zylann](https://github.com/Zylann/godot_heightmap_plugin) | MIT (texte lu) | 13/11/2026 | Idem |
| [Voxel Tools de Zylann](https://github.com/Zylann/godot_voxel) | MIT | 11/12/2026 | La piste si on veut creuser de vraies galeries ; module natif, grosse décision (ADR) |

### Textures et modèles libres

| Source | Licence | À y prendre |
|---|---|---|
| [Poly Haven](https://polyhaven.com/license) | CC0 | Écorces, sols ; scans de rochers, branches mortes, souches, racines |
| [ambientCG](https://docs.ambientcg.com/license/) | CC0 | Feuilles, écorces, mousses |
| [Quaternius](https://quaternius.com/), [Kenney](https://kenney.nl/support) | CC0 | Style à facettes, incompatible avec notre rendu réaliste |
| Sketchfab, OpenGameArt, godotshaders | variable, fiche par fiche (CC BY-NC et GPL fréquents) | Vérifier chaque fichier |

Les scans sont lourds : les décimer, et préférer notre génération quand elle suffit.

## 3. Les éléments interactifs

Tailles : **P** moins de 30 cm, **M** de 30 cm à 1,5 m, **G** plus de 1,5 m. Coût : **F** faible (un état et une animation), **M** moyen (règle, rendu et son), **E** élevé (modifie le terrain ou demande une animation de corps). Les compétences renvoient à `corps-et-competences.md` ; « force » et « masse » sont les grandeurs déduites du corps.

| # | Élément | Ce qu'on fait et ce que ça rapporte | Compétence du corps | Coût | Tailles |
|---|---|---|---|---|---|
| 1 | Galet | Le pousser, le faire rouler dans la pente ou dans l'eau ; bruit qui attire | force selon la masse | F | P M G |
| 2 | Pierre plate | La retourner : cloportes, vers, parfois un prédateur | force, patte ou museau | M | P M |
| 3 | Brindille | La casser : craquement entendu ; marcher sans la casser en furtif | masse (les légers ne la cassent pas) | F | P M |
| 4 | Arbuste à fruits | Le secouer : fruits à terre, qui attirent aussi les autres | force, élan | M | M G |
| 5 | Tige à graines | La plier pour atteindre la tête | masse, ou grimpe | F | P |
| 6 | Hautes herbes | Se cacher ; l'herbe qui bouge trahit la course | taille, allure lente | M | P M |
| 7 | Sous-bois dense | Passage réservé aux petits, les gros poursuivants contournent | largeur du corps | F | P M |
| 8 | Terre meuble | Creuser : larves, tubercules | creuser (griffes, leviers) | E | P M G |
| 9 | Terrier | S'y réfugier, dormir, mettre ses petits | creuser, ou occuper un vide | M | P M |
| 10 | Nid | Rassembler brindilles et feuilles, pondre ; les autres pillent | saisir (gueule, main) | E | P M |
| 11 | Courant | Se laisser porter, voyager sans fatigue | nage, flottabilité | M | P M G |
| 12 | Gué | Traverser en luttant ; les légers sont emportés | masse contre courant | F | P M G |
| 13 | Bois flottant | Monter dessus comme sur un radeau | équilibre, masse | M | P M |
| 14 | Feuille sur l'eau | Radeau des tout petits | masse très faible | F | P |
| 15 | Boire | À la rive, en s'exposant : l'embuscade naturelle | aucune | F | P M G |
| 16 | Boue | S'y rouler : masque l'odeur, rafraîchit, alourdit un temps | aucune | M | M G |
| 17 | Mort sur pied | Le pousser : il tombe et fait un pont | force et masse élevées | E | G |
| 18 | Tronc-passerelle | Traverser l'eau ; glissant | équilibre, grimpe | F | P M |
| 19 | Tronc creux | S'y cacher ; frapper dessus appelle au loin | taille | M | P M |
| 20 | Écorce morte | L'arracher : insectes, champignons | griffes | F | P M |
| 21 | Champignons | Manger, certains toxiques ; les spores partent au choc | digestion | F | P M G |
| 22 | Arbre | Grimper vers un perchoir : vue et départ de vol | grimpe | E | P M |
| 23 | Falaise et ascendance | S'élancer, planer | planer, voler | M | P M |
| 24 | Branche souple | Se faire catapulter | masse, saut | M | P |
| 25 | Toile ou fil tendu | La contourner, la rompre ou y piéger | taille, organe à soie plus tard | M | P |
| 26 | Vestige mobile (verre, tesson, petit bloc) | Le traîner : boucher un terrier, faire une marche | saisir, force | M | M G |
| 27 | Vestige creux | Abri ; se remplit à la crue | taille | F | P M |
| 28 | Éboulis instable | Le déclencher sur un poursuivant | masse | E | M G |
| 29 | Essaim d'insectes | Le traverser ou le happer | vitesse de bouche | F | P M |
| 30 | Marque au sol ou sur tronc | Marquer son territoire, lire celui des autres | odorat | M | P M G |

**Pour que ce soit un plaisir et pas un décor cliquable**

- Une seule action contextuelle (clic ou bouton A) plus le corps lui-même : marcher, pousser, heurter. Jouable à la manette comme au clavier.
- Toute action répond en moins de 0,1 s : mouvement, son, quelques débris.
- Le corps décide : ce qui résiste se voit (l'arbuste frémit sans rien lâcher), ce qui donne envie de changer de corps.
- Chaque action a un risque ou une conséquence : bruit, exposition, temps.
- Les règles vivent en Rust : objets d'état (position, état, repousse) créés à la demande autour du joueur, les bots passant par les mêmes commandes. Le décor non modifié n'est pas stocké : il se recalcule depuis la graine ; on ne sauvegarde que les différences.
- Commencer par six : 1, 3, 4, 6, 11, 15.

## 4. Les cours d'eau

### Un point à trancher d'abord

Le relief est calculé **sur GPU côté Godot**, en flottants. Le serveur ne peut pas s'en servir : le résultat n'est pas garanti identique d'une carte à l'autre, et les règles sont en Rust. Proposition : **le cours de l'eau est défini en Rust** (table en entiers : axe, largeur, niveau, débit, tous les 50 cm) et transmis à Godot, qui creuse le lit à partir de cette table. La formule actuelle de `ground.gd` et `glsl_terrain.gd` devient la première table. Cela mérite un ADR.

### Tracé

1. **Maintenant** : garder la rivière principale, mais varier largeur et pente le long de l'axe : deux ou trois **seuils** (pente forte, lit étroit, peu profond) entre des **vasques** calmes. Sans cela, il n'y a pas de rapides possibles.
2. **Ensuite** : affluents tirés du ruissellement déjà calculé par l'érosion (surface drainée par point). Il suffit de suivre la descente depuis les points au-delà d'un seuil ; la largeur croît comme la racine du débit. À porter en Rust si le courant y agit sur le jeu ; sinon les ruisselets restent décoratifs.

### Carte d'écoulement

Calculée une fois au chargement, en coordonnées de la rivière (le long, en travers) : 1024 × 32 cases, soit environ 128 Ko. Par case : vitesse (2 composantes), profondeur, écume.

- **Vitesse moyenne** : débit divisé par la section (largeur × profondeur). Étroit ou peu profond : rapide.
- **En travers** : nulle aux rives, maximale au-dessus du plus profond, décalée vers l'extérieur des méandres.
- **Obstacles** : pour chaque rocher ou tronc du lit, contournement analytique (écoulement autour d'un cylindre), zone calme avec léger contre-courant derrière. Quelques centaines d'obstacles, sans simulation de fluide.
- **Écume** : forte en amont de l'obstacle, traînée en aval qui s'efface, et partout où la pente dépasse un seuil.

### Effet sur les corps

À chaque pas du serveur, lecture d'une case, en entiers :

`vitesse_corps += (vitesse_eau − vitesse_corps) × prise × immersion / masse`

- `immersion` va de 0 à 1 selon la profondeur par rapport à la taille.
- Pieds au fond : tant que le courant reste sous un seuil lié à la masse, on tient ; au-delà, on décroche et on dérive.
- Flottants de jeu (tronc, fruit, proie morte) : même formule, ils s'échouent dans les zones calmes et s'accumulent à l'intérieur des méandres.
- Flottants de décor (feuilles, pollen, bulles) : 200 à 500 instances advectées côté affichage, autour du joueur seulement.

### Rendu

On garde `water.gdshader`, qui a déjà les deux phases. Changements :

- remplacer la direction calculée par la lecture de la carte, et ajouter un bruit sur la phase pour casser le battement ;
- **eau calme** : normales faibles, reflet net ; **rapides** : normales fortes et plus serrées, rugosité plus haute, écume blanche à bulles ; **obstacles** : bourrelet en amont, sillage en V ;
- **berges mouillées** : bande sombre et brillante de 10 à 40 cm au-dessus de l'eau, plus large dans les rapides ;
- **son** : clapot aux obstacles, grondement aux seuils, placés depuis la même carte ;
- caustiques sur les hauts-fonds (déjà retenues).

### Coût (estimé)

| Poste | Coût |
|---|---|
| Carte d'écoulement au chargement | moins de 100 ms |
| Lecture par corps au serveur | négligeable (une case par pas) |
| Shader d'eau | +0,1 à 0,3 ms |
| Pierres du lit | +0,2 ms |
| Flottants et éclaboussures | +0,2 ms |
| Mémoire | moins de 1 Mo |

Écarté : la simulation d'eau peu profonde partout. Elle coûte environ dix fois plus, n'est pas déterministe entre machines et apporte peu sur une rivière au régime stable. À réserver à un événement local (crue, barrage de branches qui cède).

## 5. Plan en lots

**Règle du projet : un détail invisible à la taille du joueur n'est pas généré.** Ni créé, ni simulé, ni joué ; marge entre allumage et extinction, fondu. Chaque lot déclare ses couches dans `detail_layers.gd`.

Image à 60 par seconde : 16,7 ms. Enveloppe proposée pour tout ce qui suit : **3 ms**. Le profil élevé affiche déjà environ 17 millions de triangles, sans mesure de temps : **mesurer la base avant le lot 1**, et si elle dépasse 13 ms, alléger d'abord (ombres des arbres, herbe).

| Lot | Contenu | Ce qu'on voit à l'écran | Budget |
|---|---|---|---|
| **1. La rivière vit** | Pierres et galets dans le lit et sur les grèves, deux seuils, carte d'écoulement, écume et sillages, feuilles et bois qui filent, berges mouillées | Au premier regard : l'eau coule, se brise sur les pierres, gronde aux rapides, puis dort dans les vasques | 0,7 ms |
| **2. Le sol raconte** | Troncs couchés, souches, branches, brindilles, litière, champignons, associations de semis | Un sous-bois encombré et crédible ; à 20 cm, un paysage d'obstacles | 0,7 ms |
| **3. De vraies forêts** | Colonisation de l'espace, 3 âges par essence, arbres morts, bosquets et clairières, feuilles qui tombent | Couronnes différentes, fin de l'effet verger | 0,6 ms |
| **4. Tout réagit** | Pousseurs pour buissons et branches, secousses, fruits qui tombent, silence puis insectes | La forêt s'écarte et se referme au passage | 0,4 ms |
| **5. Premières actions** | Règles Rust de la phase créature pour 1, 3, 4, 6, 15 ; collisions des troncs | Pousser, casser, secouer, se cacher, boire : la faim baisse, des bots réagissent | 0,2 ms + serveur sous 0,5 ms |
| **6. Le courant porte** | Dérive, gué, radeau (11 à 14), nage de base | On se jette à l'eau et on voyage | 0,2 ms |
| **7. Eaux dormantes** | Mares et cuvettes, affluents, niveau qui monte et descend | Des oasis, des passages qui s'ouvrent | 0,3 ms |
| **8. Creuser et bâtir** | Terriers, nids, vestiges déplacés (8, 9, 10, 26) | Le joueur laisse sa marque | 0,2 ms ; nouvel ADR si galeries |

Total visé : 3,3 ms, à ramener sous 3 ms à la mesure (premiers candidats : lots 3 et 1).

Les lots 1 à 4 sont purement visuels et peuvent commencer tout de suite. Les lots 5 à 8 dépendent de la spec 005 (corps et capacités) et demandent chacun une spec.

## Incertitudes

- Aucun outil essayé sous Godot 4.7.2 ; les dates sont des derniers envois, pas des garanties de maintenance.
- Licences relevées par l'API GitHub ou le texte de licence ; contradiction connue pour SimpleGrassTextured (fiche AGPL). Les conditions de REBOOT16 n'ont pas été lues à la source.
- Le PDF de Vlachos n'a pas pu être lu par l'outil : la méthode est résumée d'après la connaissance courante et le résultat de recherche.
- Tous les budgets sont des ordres de grandeur.
- L'ajout de seuils oblige à remplacer `water_y` (pente constante) dans le terrain, l'herbe, les arbres et la marche : travail de reprise à ne pas sous-estimer.
