# Checklist des recherches et des idées

**Mise à jour le 31 décembre 2026 à 20 h**, au commit `a5adfa0`. Le relevé d'avant datait du 27 décembre à 3 h (`1d978f9`) ; quelques lignes des créatures avaient bougé le matin même. Des lots avancent en ce moment : revérifier une ligne avant de s'y fier.

Établie en lisant l'historique, les tableaux du [studio](studio/README.md) et, pour trancher, le code. Ni Godot ni cargo n'ont été lancés : ✅ veut dire « commité et branché », pas « rejoué ». Une ligne dit quand la preuve manque. Les lignes que rien n'a touché depuis le 27 décembre n'ont pas été relues ; leur mention « tri 27/12 » est de l'histoire. **Le solo est à l'arrêt** depuis le 27 décembre : seules avancent l'optimisation (décision 285) et la reprise des bêtes (293 et 294). L'[état du jeu](ETAT.md) a été refait en même temps ; le [reste à faire par direction](studio/reste-a-faire.md) date encore du 27 décembre à 2 h 15.

**Version jouable** (`JOUER.cmd`) : `bd62b4e`, ronde du 27/12 à 9 h 54, tout PASS. Dernière partie connue de Tom : le 26/12 à 11 h 45, sur `1e15c7d`.

## Légende

- ✅ utilisé et fini (dans le code, et visible ou vérifiable dans le jeu ou une scène)
- 🟧 commencé ou à moitié (démonstration seule, partiel, ou pas relié au jeu)
- ⬜ pas encore utilisé (document seulement)
- ❌ écarté

« Le jeu » = `scenes/game.tscn` (menu, globe, ouverture, cellule, La Trame), puis le monde ouvert (`godot/world/`) depuis `a4d4de5`. « La rive » = `godot/shore/`, l'ancienne scène de la créature : encore au menu sous « Ancienne rive », appelée à disparaître (décisions 140 et 150). **Le monde ouvert est le seul lieu de jeu et de preuve** (décision 291, 31/12) ; la rive n'est plus qu'une réserve de pièces à y reprendre. Une ligne ✅ prouvée sur la rive seule ne dit rien du monde ouvert. Chemins : `godot/` et `crates/` sont omis quand le nom suffit.

## Synthèse

Nombre de lignes, recompté le 31 décembre à 20 h. Le tableau des fichiers 01 à 38 n'est pas compté. Un sujet peut être suivi à deux endroits : une ligne d'origine et un chantier.

| Section | ✅ | 🟧 | ⬜ | ❌ | Total |
|---|---|---|---|---|---|
| 1. Sélection des idées | 30 | 37 | 8 | 0 | 75 |
| 2. Études | 35 | 40 | 5 | 0 | 80 |
| 3. Audits | 13 | 10 | 0 | 0 | 23 |
| 4. Propositions | 44 | 47 | 38 | 0 | 129 |
| 5. Specs | 29 | 9 | 2 | 0 | 40 |
| 6. Décisions | 9 | 7 | 0 | 0 | 16 |
| 7. Demandes de Tom | 8 | 10 | 0 | 0 | 18 |
| Ajouts de Tom du 22 décembre | 3 | 7 | 0 | 0 | 10 |
| Retours de l'essai du 22 au soir | 9 | 18 | 0 | 0 | 27 |
| Chantiers des 26 et 27 décembre, et après | 31 | 28 | 15 | 0 | 74 |
| **Total à suivre** | **211** | **213** | **68** | **0** | **492** |
| Optimisation | 2 | 10 | 4 | 0 | 16 |
| Annulées | 0 | 0 | 0 | 46 | 46 |
| **Toutes les lignes** | **213** | **223** | **72** | **46** | **554** |

## Tri du 27 décembre, 3 h

**Gardé pour l'histoire** : les comptes et les lots ci-dessous sont ceux du 27 décembre. Depuis, « boire », l'horloge du pays et la pluie sont commités, et les autres lots sont à l'arrêt.

Les 295 lignes ouvertes ont été triées par quatre agents, dans le code, les commits et les tableaux ; rien lancé, aucune image regardée. Le verdict est en fin de ligne : « (tri 27/12 : …) ».

| Verdict | Lignes | Ce que ça veut dire |
|---|---|---|
| À lancer | 34 | du travail neuf, une direction est nommée |
| Fusion | 43 | à faire dans un lot déjà ouvert |
| En cours | 27 | déjà dans les mains d'une direction |
| Attend | 72 | bloqué par autre chose, qui est nommé |
| Gelé | 93 | phase cellule fermée (53 lignes), ancienne rive, optimisation, choix de Tom |
| Doublon | 15 | suivi par une autre ligne |
| Fait | 11 | passé à ✅ cette nuit |
| **Total** | **295** | |

**Ce qui retient le plus de lignes en attente** (une ligne peut avoir deux causes) :
- **Tom** : 26 lignes attendent qu'il joue, choisisse, écoute ou lance une mesure.
- **Les rivières à dessiner et le relief de la planète 3a** (P14) : 19 lignes, dont les neuf lieux.
- **La météo du monde ouvert** (P13) : 8 lignes.
- **« Boire »** (P2) : le commit du lot 2 de `dir-monde`, le lot O, la pause et l'horloge du pays passent derrière.

**Lots envoyés aux directions cette nuit**
- `dir-jeu`, dans le lot 1 : l'allure Calme, Vive ou Rude transmise aux bêtes.
- `dir-jeu`, dans l'horloge du pays : un essai de déterminisme.
- `dir-jeu`, dans La Trame : pourquoi un corps ne vole pas, et le réglage « puissance ou élan ».
- `dir-jeu`, dans le lot 2 : l'herbe haute qui cache.
- `dir-jeu`, avec « pause, noms, gîte », en deux séances : souches, troncs couchés, parois du gîte, signes avant une charge, gros troncs devant la caméra.
- `dir-jeu`, ensuite : la Strate dans le monde ouvert, les boutons de La Trame, le sillage à la sortie de l'eau.
- `dir-monde`, d'abord : les fusions dans ses lots 2 et 3.
- `dir-monde`, sans fenêtre : la liste fait / manquant du rendu réaliste, la spec des lieux remarquables, la météo étape 1 à recaler.
- `dir-monde`, ensuite : sols et touffes, fougères qui répondent au corps, pied des troncs, petite vie, petits objets et vestiges, départ du film d'ouverture.
- `dir-creatures` : aucun lot neuf, tout est fondu dans ses lots 1 à 3, la marche et les peaux ; en plus, les branchies dans la recette et ses shaders à documenter (ceux du monde ont leur ligne depuis `1d978f9`).
- `dir-son` : silence et musique de danger, bruits fins selon la taille ; musiques remises au niveau ; branche qui craque.

**Tranché depuis** : la contradiction entre les décisions 33 et 42, par la décision 221 (provisoire, sur délégation de Tom) : on débloque des pièces, jamais des pouvoirs.

## Les éléments ⬜ ou 🟧 qui rapporteraient le plus

1. **L'herbe et l'ombre du feuillage** : « ultra » tourne à 12 à 19 images/s. L'herbe coûte 38 à 40 ms, l'ombre du feuillage 17,8 ms en forêt. En cours.
2. **L'allure des bêtes** : jugées « moches » (décision 293). Études faites, code à commencer.
3. **Que Tom joue** la version `bd62b4e` : elle porte la nuit du 26 au 27, qu'aucune partie connue n'a essayée. Ses dix réponses de gameplay ouvrent la suite.
4. **Mordre, tuer, manger** : les règles et les sons sont commités, il manque le pont et le geste.
5. **La couvée dans le monde ouvert** : après La Trame, le corps ne change plus. C'est le cœur du genre.
6. **Une eau à portée de chaque naissance** : une minute perdue peut tuer.
7. **Les signes avant une charge** : une mort sans signe est injuste. Écrits, rangés.
8. **Le pays vivant** : `eco_sim` n'est relié à rien ; l'horloge et le pays simulé sont prêts, reste E7-1b.
9. **Le bestiaire** : la règle et la bête en 3D sont là, l'écran manque.
10. **La Trame** : boutons de la queue et des appuis, places libres des yeux et de la bouche ; le Rust est là.
11. **Rivières, neige et orage** : rien ne se voit.
12. **Les amis à l'écran** : le corps d'un ami est écrit, `open_world.gd` ne l'appelle pas.

---

## 1. Sélection des idées (`docs/idees/00-selection.md`)

### 1.1 Phase cellule (25)

| État | Idée | Preuve |
|---|---|---|
| ✅ | C1 Cytoplasme qui circule | `shaders/cell.gdshader` (grains en flux, brownien) |
| ✅ | C2 Affamée ou repue | `cell.gdshader` (`hungry`, `full`) |
| ✅ | C3 Vacuole qui respire | `cell.gdshader` `vacuoles()` |
| ✅ | C4 Fuite de granules au dégât | `scripts/cell_proof.gd` `strike` (`KIND_SPILL`) |
| 🟧 | C5 Gouttelettes lipidiques | nourriture « goutte » (`rules.rs`, `food.gdshader`) ; ne se dissout pas vite (tri 27/12 : gelé, cellule fermée) |
| ✅ | C6 Diatomées | en décor du jeu (`particles.gdshader` `relics`, `cell_proof.gd` `_relics`) |
| ✅ | C7 Grains de pollen (pollen orné) | idem, grains de pollen en décor |
| 🟧 | C8 Mort qui nourrit | lambeaux avalés par les voisines (`scripts/cell_remains.gd`), visuel seul ; aucune nourriture rendue en Rust (tri 27/12 : gelé, cellule fermée) |
| ✅ | C10 Nuée de bâtonnets | `particles.gdshader` (`rods`) |
| ✅ | C12 Particules browniennes | `particles.gdshader` |
| ✅ | C13 Optique imparfaite (microscope, cellule seule) | `lens.gdshader` (`dust`, grain) |
| ✅ | C14 Mise au point qui respire | `lens.gdshader`, `particles.gdshader` |
| 🟧 | C15 Aberration et barillet | aberration faite (`lens.gdshader`) ; pas de barillet (tri 27/12 : gelé, cellule fermée) |
| ✅ | C16 Bulles d'oxygène | bulles en décor (`particles.gdshader` `bubble`) |
| 🟧 | C17 Verre roulé (abri) | éclats en décor (`particles.gdshader`) ; pas d'abri en Rust (tri 27/12 : gelé, cellule fermée) |
| ⬜ | C19 Pluie de nourriture | aucun code (`forage.rs` : nappes fixes) (tri 27/12 : gelé, cellule fermée) |
| ⬜ | C20 Goutte et courant de fond (événement) | courant visuel seul, pas d'événement (tri 27/12 : gelé, cellule fermée) |
| 🟧 | C21 Ombre géante | silhouettes floues permanentes (`_draw_giants`) ; pas d'événement (tri 27/12 : gelé, cellule fermée) |
| ⬜ | C22 Nuit soudaine | aucun code (tri 27/12 : gelé, cellule fermée) |
| 🟧 | C23 Éclair bleu au contact | éclats (`cell_proof.gd`), alarme dans `abyss/` seulement (tri 27/12 : gelé, cellule fermée) |
| ✅ | C24 Pouls selon l'énergie | `set_energy` (`sound_director.gd`), appelé par `game.gd` ; jamais écouté |
| ✅ | C25 Voix de la membrane | bouchées, effort, halètement, choc (`sound_director.gd`) |

### 1.2 Paysage et créature (25)

| État | Idée | Preuve |
|---|---|---|
| ✅ | P1 Vent à plusieurs échelles | `wind.gdshaderinc` ; bruissement des feuilles selon le vent (`world_ambience.gd` `leaves`, joué sur la rive) |
| 🟧 | P2 Caustiques (reflets occultés par la berge, passe 6) | `landscape/shaders/water.gdshader` (caustiques) (27/12, relevé de `dir-monde` : vrai sur l'ancienne rive ou dans le paysage seulement, pas dans le monde ouvert ; voir [fait / manquant](monde/rendu-realiste-fait-manquant.md)) |
| ✅ | P3 Eau qui absorbe | `water.gdshader` (`absorb`) |
| 🟧 | P4 Reflets du ciel | `water.gdshader` (`reflection_steps`) (27/12, relevé de `dir-monde` : vrai sur l'ancienne rive ou dans le paysage seulement, pas dans le monde ouvert ; voir [fait / manquant](monde/rendu-realiste-fait-manquant.md)) |
| ✅ | P5 Sol sec, mouillé, boueux | rive, puis monde ouvert : le sol se mouille, garde des flaques et sèche selon la vraie météo (`c2010e0`, `juge` : flaques 8/10), boue et rives sombres (`6cd051e`) ; dans la version jouable ; coût pas mesuré |
| 🟧 | P6 Pluie et pas dans l'eau | rive : `landscape/splash.gd`, ondes, son de pas dans l'eau ; monde ouvert : pluie visible (`c2010e0`), sillage, gouttes et sons de l'eau touchée (`ff408bd`) ; ronds de pluie sur les lacs pas vérifiés |
| 🟧 | P7 Ombres de nuages | `cloud_light.gdshaderinc`, inclus dans les matières du paysage (27/12, relevé de `dir-monde` : vrai sur l'ancienne rive ou dans le paysage seulement, pas dans le monde ouvert ; voir [fait / manquant](monde/rendu-realiste-fait-manquant.md)) |
| ✅ | P8 Feuilles translucides (feuille vive à contre-jour) | `leaf_light.gdshaderinc` |
| ✅ | P9 Ciel et heure dorée | `sky.gdshader`, `glsl_clouds.gd` |
| ✅ | P10 Nuit étoilée et Voie lactée (ciel unique, audit monde n° 10) | monde ouvert : lune à phases et étoiles (`d213e31`, `b061b1d`), sol lisible sans lune, étoiles pâlies près de l'horizon (`98ccc7f`) ; aurore et étoiles filantes sur l'ancienne rive seulement |
| 🟧 | P11 Lumière du vivant | lueurs sur la rive : yeux de la chasseuse (`shore_shine.gd`), peau du chapelet (`skin_presets.gd`) ; aucune plante ni animalcule lumineux (tri 27/12 : à lancer, dir-monde, petite vie) |
| ✅ | P12 Végétation qui plie | `grass.gdshader` (`crush`), `foliage.gdshader` |
| 🟧 | P13 Sillons et empreintes (trame et empreintes, audit monde n° 12) | un seul moteur de traces (`landscape/traces.gd`) ; vraie forme du pied, profondeur selon le poids, seize sols et plus, branché dans le monde ouvert (`49d2abd`, `7da8db9`, `b56f286`) ; galets et roche peu lisibles, nuit et neige du monde ouvert jamais vues ([page](systemes/empreintes.md)) (tri 27/12 : fusion, lot 3, dir-monde) |
| ✅ | P14 Pas selon le sol | herbe, boue, neige, eau (`shore_stage.gd` `_on_step`, `world_ambience.gd` `footstep`) |
| 🟧 | P15 Silence qui trahit | monde ouvert : le silence avant une charge est écrit et commité (`adf5ac4`, décision 239), **le jeu ne l'appelle pas** ; jamais écouté (à l'arrêt depuis le 27/12) |
| ✅ | P16 Mousse et lichen | mousse (`solid.gdshader`) ; lichen en buisson semé sur l'ancienne rive (`landscape/props_sow.gd`), taches de lichen dans la toundra du monde ouvert (`2498bce`) |
| ⬜ | P17 Croûte calcaire | aucun code (tri 27/12 : attend les vestiges immergés) |
| ⬜ | P20 Strate humaine dans la falaise | aucun code (tri 27/12 : attend les falaises (P14)) |
| 🟧 | P21 Nuées d'insectes (essaim, monde procédural n° 29) | `undergrowth.gd` `_flying`, bourdonnements (`life_buzz`) ; pas de papillons ; jamais écouté (tri 27/12 : à lancer, dir-monde, petite vie) |
| 🟧 | P22 Ce qui vole (poussière, pollen, aigrettes) (poussière dans les rayons) | `fauna.gdshader` ; aigrettes dans `flight/` seulement (tri 27/12 : à lancer, dir-monde, petite vie) |
| ✅ | P23 Souffle et clignement | souffle (`locomotion/creature.gd`) et clignement (`creature/scripts/organs.gd`), sur la rive |
| ✅ | P24 Regard qui suit | regard vers la nourriture et la proie selon l'état rendu par Rust (`shore_stage.gd` `look_target`) |

### 1.3 Couches de détail selon la taille (16 rangées)

| État | Couche | Preuve |
|---|---|---|
| 🟧 | Organites et membrane (minuscule) | jeu de cellule ; passage joué à part, pas de bascule continue (tri 27/12 : gelé, cellule fermée) |
| 🟧 | Bactéries, diatomées, ciliés | bâtonnets et diatomées en décor ; pas de ciliés (tri 27/12 : gelé, cellule fermée) |
| 🟧 | Moucherons, larves, vers, cloportes | moucherons, scarabée, sauteurs et filantes qui fuient (`shore/shore_critters.gd`) ; ni larves, ni vers, ni cloportes ; non essayé à la main (tri 27/12 : à lancer, dir-monde, petite vie) |
| 🟧 | Sable et petits tessons | `grain`, `pebbles` (`detail_layers.gd`) ; pas de tessons (tri 27/12 : à lancer, dir-monde, petits objets et vestiges) |
| 🟧 | Rosée, ménisques | rosée en points (`landscape-proof.md`, code `cover.gd`) (tri 27/12 : attend la météo (P13)) |
| ✅ | Brins et feuilles mortes | couches `micro`, `litter` |
| ✅ | Clignement et frissons des autres | la chasseuse cligne et regarde (`organs.gd`, `shore_stage.gd`) |
| 🟧 | Branches et arbres qui plient | le vent fait bouger les arbres du monde ouvert (`trees/bark.gdshader`) ; ils ne plient pas au passage d'un corps (tri 27/12 : doublon de la ligne sur les pousseurs pour buissons et arbre abattu) |
| 🟧 | Nuages, horizon, relief lointain | `relief`, `canopy`, ombres de nuages (`cloud_light.gdshaderinc`) (27/12, relevé de `dir-monde` : vrai sur l'ancienne rive ou dans le paysage seulement, pas dans le monde ouvert ; voir [fait / manquant](monde/rendu-realiste-fait-manquant.md)) |
| 🟧 | Grands vols, hordes au loin | troupeaux de trois à huit bêtes dans le monde ouvert (`cacd4fd`) ; ni vols, ni hordes au loin (tri 27/12 : à lancer, dir-monde, petite vie) |
| ✅ | Sons fins selon la taille | pas selon le sol et la masse (`e018438`), pas des troupeaux (`60a5e92`), petits bruits selon la taille du corps (`adf5ac4`), joués dans le jeu ; `juge` 7,5/10 sur mesures ; jamais écoutés |

### 1.4 « Plus tard » (20)

| État | Idée | Preuve |
|---|---|---|
| 🟧 | L1 Sillon de division avec fuseau | étranglement à la division (`game_world.gd`), sans fuseau (tri 27/12 : gelé, cellule fermée) |
| ⬜ | L2 Blessure qui se referme | blessure visuelle brève, sans guérison liée aux réserves (tri 27/12 : gelé, cellule fermée) |
| ✅ | L3 Membrane qui frémit et pseudopodes (silhouettes d'amibes, audit cellule n° 11) | `cell.gdshader` (pseudopodes) |
| 🟧 | L4 Flagelle, cils, rotifère | cils en vagues ; pas de rotifère (tri 27/12 : gelé, cellule fermée) |
| ✅ | L5 Grands organismes flous en fond | `_draw_giants` |
| 🟧 | L6 Halo de phase propre à chaque lieu | halo commun, pas par lieu (tri 27/12 : gelé, cellule fermée) |
| 🟧 | L9 Lueur qui répond par espèce | lueurs par espèce dans les zones sombres (`cell_dusk.gd`) ; pas de réponse (tri 27/12 : gelé, cellule fermée) |
| ⬜ | L10 Banc d'alevins | aucun code (tri 27/12 : à lancer, dir-monde, petite vie) |
| 🟧 | L13 Parade, sommeil, fuite de groupe | un groupe donne l'alerte et fuit ensemble (`cacd4fd`, voix `e0ee956`) ; dormir au gîte est une règle ; ni pose de sommeil, ni parade (tri 27/12 : attend la pose couchée du corps mort (P6)) |
| 🟧 | L14 Sillage par carte de hauteur | vraie carte d'ondes autour du joueur dans les lacs (`landscape/water_stir.gd`, `ff408bd`), vue en jeu ; ni la mer, ni les vasques (tri 27/12 : fusion, lot 3, dir-monde) |
| 🟧 | L15 Brume basse et vapeur | rive : `mist.gdshader`, vapeur de source ; monde ouvert : brume du matin en marais et vapeur de forêt humide, par la distance et non en nappe (`573346f`), pas vues avec la vraie météo |
| 🟧 | L17 Éboulement qui ouvre un passage | événement « éboulis » de la Donne : annonce et son (`shore_omens.gd`) ; aucun bloc à l'image, aucun passage (tri 27/12 : gelé, ancienne rive) |
| 🟧 | L18 Marée et crue | crue et étiage selon la météo et la Donne (`water_shift`) ; aucun passage ouvert (tri 27/12 : gelé, ancienne rive) |
| 🟧 | L19 Saisons | neige et fonte dans `weather/` ; pas de floraison (tri 27/12 : attend que Tom joue la première vague (P16)) |

### 1.5 Vestiges crédibles (section 6 de la sélection)

| État | Élément | Preuve ou raison |
|---|---|---|
| ⬜ | Pierre taillée, carrières, terrassements | aucun code (tri 27/12 : attend les lieux remarquables) |
| 🟧 | Verre dépoli ou irisé | éclats au microscope et dans `abyss/` (tri 27/12 : à lancer, dir-monde, petits objets et vestiges) |
| 🟧 | Bois et acier enfouis | tôle rouillée et béton armé semés sur l'ancienne rive (`657d8f9`, `props/_sow_table.gd`) ; bois flotté à refaire avant de le semer ; rien dans le monde ouvert (tri 27/12 : à lancer, dir-monde, petits objets et vestiges) |
| 🟧 | Silhouettes lisibles (bouteille, pile de pont) | piles de pont dans `opening/` ; verre poli semé sur l'ancienne rive (`657d8f9`) ; rien dans le monde ouvert (tri 27/12 : à lancer, dir-monde, petits objets et vestiges) |
| ✅ | Éclats de plastique au microscope | `particles.gdshader` `shard` |
| 🟧 | Rouille en trace brune | vide rouillé dans le béton (`landscape-proof.md`, `solid.gdshader`) (tri 27/12 : à lancer, dir-monde, petits objets et vestiges) |

### 1.6 Fichiers d'idées 01 à 38 : combien ont été reprises dans la sélection

Compté sur la colonne « Origine » (une idée retenue peut compter pour plusieurs fichiers). Reprise ne veut pas dire codée.

| Fichier | Reprises | Fichier | Reprises | Fichier | Reprises |
|---|---|---|---|---|---|
| 01 nourriture cellule | 6 | 11 microbes ambiance | 8 | 21 événements cellule | 6 |
| 02 flore aquatique | 4 | 12 eau | 9 | 22 événements créature | 2 |
| 03 plantes comestibles | 1 | 13 lumière et ciel | 8 | 23 comportements | 5 |
| 04 champignons, mousses | 2 | 14 sol et traces | 7 | 24 secrets | 1 |
| 05 arbres, forêts | 1 | 15 végétation | 4 | 25 interface vivante | 0 |
| 06 vestiges quotidien | 2 | 16 microscope | 8 | 26 site irradié | 1 |
| 07 vestiges bâtis | 2 | 17 créatures | 6 | 27 abysses lumineux | 3 |
| 08 vestiges machines | 0 | 18 cellules | 8 | 28 géologie | 2 |
| 09 vestiges microscope | 1 | 19 météo, cycles | 6 | 29 cycle de la matière | 2 |
| 10 petite faune | 3 | 20 détails sonores | 5 | 30 traces des joueurs | 3 |

Les fichiers **31 à 38** (descendants, mutations, voler, nager, prédateurs, vivant et vestiges, compétences, plans de corps) ne sont **pas triés** dans la sélection. `corps-et-competences.md` §7 en cite quelques-uns « en réserve ».

---

## 2. Études (`docs/references/`)

### 2.1 Biomécanique

| État | Élément | Preuve |
|---|---|---|
| ✅ | Lois d'échelle en entiers (masse, puissance) | `creature_core/src/capabilities.rs` |
| ✅ | Nombre de Froude et allures | `capabilities.rs` `gait`, `tuning.rs` |
| ✅ | Coût du transport et endurance | `capabilities.rs` `run_cost`, `endurance` |
| 🟧 | Squelette : articulations, amplitudes, posture | `tissue.rs`, `skeleton.rs` ; la recette porte une seule amplitude pour toute la patte : il en manque une par articulation (hanche, genou, cheville), à écrire par espèce |
| 🟧 | Muscles : leviers, fibres, tendons | recette format 2 ; le joueur choisit la force et la corpulence dans La Trame (`30d83ba`), avec un prix (`8f67580`) ; les deux gènes, leviers et tendons, sont dans la recette et comptent déjà dans la course (`capabilities.rs`) ; manque le choix du joueur (tri 27/12 : fusion, La Trame, dir-jeu) |
| 🟧 | Marche à 0, 2, 4, 6, 8 pattes | `gait.gd` : bipède à dix pattes (chapelet) ; sans pattes : `rig` refuse le corps ; cadence du galop refaite à quatre pattes (R6, 27/12) ; à six et dix pattes elle reste trop haute pour la masse (2,72 contre 1,66 ; 4,58 contre 2,14) |

### 2.2 Locomotion

| État | Élément | Preuve |
|---|---|---|
| ✅ | Phases et facteur d'appui, loi unique d'allure | `locomotion/gait.gd` |
| ✅ | Pieds par lancer de rayon et cinématique à deux os | `locomotion/rig.gd` |
| ✅ | Colonne, queue à ressorts, tête stabilisée | `rig.gd` |
| 🟧 | Couche musculaire `joint_drive` | porté en Rust (`rig/drive.rs`), toujours le tonus seul, pas de modèle musculaire (tri 27/12 : attend la marche R6) |
| ✅ | Mouvement et limites venus de Rust (scène) (spec 005 : le pont lit les capacités) | `godot_bridge/src/{creature,walker}.rs`, `motor.gd` |
| ✅ | Relié à la partie | la rive joue la même créature (`shore/shore_stage.gd`) |

### 2.3 Voix des créatures

| État | Élément | Preuve |
|---|---|---|
| ✅ | Source-filtre d'après le corps | `audio/voice/voice_body.gd`, `voice_synth.gd` |
| ✅ | Cordes, syrinx, stridulation, clics, sac | `voice_synth.gd` |
| ✅ | Six émotions à contour tiré | `voice_gestures.gd`, `voice_proof.tscn` |
| ✅ | Branchée sur la créature qui marche | voix de la joueuse et de la chasseuse sur l'ancienne rive (`creature.gd` `cry`, touche V), voix des troupeaux dans le monde ouvert (`abd0da1`, `e0ee956`) ; dans le monde ouvert, « Crier » ne fait rien et n'est plus proposé dans les touches (décision 255) |

### 2.4 Passes de rendu retenues (§2.2)

| État | Passe | Preuve |
|---|---|---|
| ✅ | 1 Tramage temporel | `tone.gdshaderinc` |
| ✅ | 2 Teintes par touffes et zones | `ground.gdshaderinc`, `grass.gdshader` |
| ✅ | 3 Occlusion analytique sous la créature | `terrain.gdshader` l. 204 |
| 🟧 | 4 Vraies matières de créature avec LOD (audit monde n° 4) | cuir, écaille, coque et corne distincts (`21e2feb`), pelage (`c94f7d1`), niveaux de détail du maillage (`fbfd1d1`, `b23fbdf`) ; le `juge` renvoie peaux (5/10) et pelage (6/10) le 27/12 ; repris par la décision 294 |
| 🟧 | 5 Brume structurée | rive : `mist.gdshader` ; monde ouvert : un air par pays (`573346f`, `juge` : matins 8, midis 8), mais pas de nappe |
| 🟧 | 7 Transmittance et peau mouillée (P25, peau qui sèche) | `skin.gdshader`, `creature.gd` : mouillée par la pluie et la nage, sèche du dos au ventre ; fait et vu sur planche, stade à moitié sec peu lisible, non essayé en jeu (tri 27/12 : fusion, lot 1, dir-creatures) |
| 🟧 | 8 Absorption cumulée entre corps | alpha prémultiplié dans `cell.gdshader`, pas d'absorption vraie (tri 27/12 : gelé, cellule fermée) |
| ⬜ | 9 Réfraction du fond par les cellules | aucune lecture d'écran dans `cell.gdshader` (tri 27/12 : gelé, cellule fermée) |
| ⬜ | 10 Débandage et anisotrope | filtrage anisotrope demandé par les shaders du paysage ; le débandage manque (tri 27/12 : fusion, lot 3, dir-monde) |
| ✅ | 11 Discipline de l'éclat et de la lentille | `landscape_proof.gd` (seuil 1, bloom 0) |

### 2.5 Veille textures et éclairage : les 10 ajouts

| État | Ajout | Preuve |
|---|---|---|
| ✅ | 2 Macro-variation à trois échelles | sol : teinte, clarté et rugosité à 2, 20 et 200 m (`terrain.gdshader`, `macro_tint`, `macro_rough`) ; teinte appliquée après le mélange, roche du terrain comprise, monde ouvert aussi (`terrain_body.gdshaderinc`) ; les rochers posés de l'ancienne rive ne l'ont pas ; établi par le code, pas jugé en image |
| 🟧 | 3 Kit de matériaux par biome | monde ouvert : un sol par pays (`ac50701`, `2498bce`), dix-huit types de sol (`world/soil.gd`), galets, boue et algues repris (`6cd051e`) ; sols jugés 5/10 le 25/12, pas rejugés ; maquis, glace, forêt humide et volcan jamais vus (tri 27/12 : à lancer, dir-monde, sols et touffes) |
| 🟧 | 4 Mouillé et flaques, un seul include | le sol et l'herbe du monde ouvert partagent un seul calcul de flaque (`open_puddle`, `c2010e0`) ; le corps ne s'y mouille pas sous la pluie (étape 5 de la spec 028) |
| 🟧 | 5 Exposition, LUT, brouillard par heure ; nuit désaturée | exposition 1,22 et balance des blancs de jour (`DAY_EXPOSURE`, `DAY_BALANCE`) ; lumière, brouillard, exposition et nuit désaturée selon l'heure (`shore/day_light.gd`) ; pas de LUT (tri 27/12 : fusion, lot 3, dir-monde) |
| ✅ | 6 Contre-jour avec ambiante transmise | `leaf_light.gdshaderinc` ; une part du ciel traverse le limbe (`foliage.gdshader`), au loin aussi (`tree_far.gdshader`), sur les arbres du monde ouvert (`e76bf60`) ; pas sur l'herbe ; établi par le code, pas jugé en image |
| 🟧 | 7 Normales de détail et vernis de la peau | `skin.gdshader` (CLEARCOAT), en jeu ; couleurs et mouillé repris le 23/12, brillance encore faible ; raccords aux articulations non examinés (tri 27/12 : fusion, lot 1, dir-creatures) |
| ✅ | 8 Pavage hexagonal près de la caméra | `landscape/shaders/tiling.gdshaderinc`, sol et roche (`3a9b9f9`) ; au loin, deux prises au hasard (`far_pair`) ; coût non mesuré |

### 2.6 Kit de matériaux cible (30 matières)

| État | Famille | Preuve |
|---|---|---|
| 🟧 | Sols (1 à 12) | treize matières et dix-huit types de sol dans le monde ouvert (tri 27/12 : doublon de la ligne sur le kit de matériaux par biome) |
| 🟧 | Roche (13 à 16) | idem, partiel (tri 27/12 : attend les falaises (P14)) |
| ✅ | Écorces (17 à 20) | dix écorces (`trees/textures`), prises par les essences que sème le monde ouvert (`species.gd`), pour quatre visées ; établi par le code, pas jugé en image |
| 🟧 | Ruine (21 à 24) | béton calculé (`remains.gd`) (tri 27/12 : attend les lieux remarquables, ADR 0006 à valider par Tom) |
| 🟧 | Métal (25, 26) | rouille et béton refaits sur les ruines (`8f94f84`, `juge` 6,5), tôle et fers semés sur l'ancienne rive (`657d8f9`) ; rien dans le monde ouvert (tri 27/12 : attend les lieux remarquables, ADR 0006 à valider par Tom) |
| 🟧 | Mousse et neige (27, 28) | mousse et neige surtout procédurales (tri 27/12 : attend la météo (P13)) |
| ✅ | Feuilles (29, 30) | `leaf_0` à `leaf_5`, puis neuf couches de plus, fougère comprise (`species.gd`), en jeu, pour deux visées ; établi par le code, pas jugé en image |

### 2.7 Monde procédural : outils retenus (idées, pas de greffons)

| État | Technique | Preuve |
|---|---|---|
| ✅ | Densité par pente, humidité, eau ; associations | semis en Rust d'après le biome, la température, l'eau et la pente (`core_sim/src/woods.rs`, `8c2ec60`), branché (`80eceab`) ; herbe par biome et par sol (`1451d77`) |
| 🟧 | Galets roulés, éboulis par tassement | blocs de rivière (`river.gd`), gravats (`remains.gd`) (tri 27/12 : attend les rivières (P14)) |
| ✅ | Carte d'écoulement | `river.gd` (32 × 768) |
| ✅ | Radiers et vasques | `river.gd` |
| 🟧 | Affluents, lacs, « priority flood » | écoulement par « priority flood » (`core_sim/src/planet/flow.rs`), lacs dessinés à leur vrai niveau (`d7f66fd`, `8483d33`) ; **rivières pas dessinées** : 74 % des tronçons remontaient sur le sol fini (tri 27/12 : attend les rivières (P14)) |
| 🟧 | Pousseurs pour buissons, secousses, arbre abattu (lot 4 « Tout réagit ») | couchage seul (tri 27/12 : à lancer, dir-monde, fougères qui répondent au corps) |
| ✅ | Bois mort, brindilles, litière | `undergrowth.gd` |
| 🟧 | Table de rivière définie en Rust | les rivières existent dans la carte en Rust (`planet/flow.rs`), entendues par le son (`planet/heard.rs`) ; ni ligne lissée, ni dessin (tri 27/12 : attend les rivières (P14)) |

### 2.8 Monde procédural : les 30 éléments interactifs

Aucune règle Rust d'objet interactif n'existe. 🟧 = le décor est là, sans interaction.

| État | Élément | Preuve |
|---|---|---|
| 🟧 | 1 Galet à pousser | cailloux en décor (tri 27/12 : attend un choix de Tom) |
| ⬜ | 2 Pierre à retourner | aucun code (tri 27/12 : attend un choix de Tom) |
| 🟧 | 3 Brindille à casser | brindilles en décor (tri 27/12 : à lancer, dir-son, branche qui craque) |
| 🟧 | 4 Arbuste à secouer | baies mangées sur la rive (règle Rust), buisson qui se vide ; pas de secousse (tri 27/12 : à lancer, dir-monde, fougères qui répondent au corps) |
| 🟧 | 6 Hautes herbes pour se cacher | branché sur l'ancienne rive (`8c65620`) ; monde ouvert : la règle est commitée (`5fefceb`), le pont ne la passe pas encore aux bêtes, se tapir ne cache donc pas (à l'arrêt depuis le 27/12) |
| ⬜ | 7 Sous-bois réservé aux petits | aucun code (tri 27/12 : attend la troisième vague) |
| 🟧 | 9 Terrier | gîte de rochers ; mottes à creuser à côté (`shore_mounds.gd`), pas de terrier (tri 27/12 : attend la troisième vague) |
| 🟧 | 10 Nid | règle et repas d'œufs prêts, mais `game/trame_passage.gd` envoie une liste de nids vide ; aucun nid à l'image (tri 27/12 : attend la couvée (P7 et P8)) |
| 🟧 | 12 Gué | la profondeur décide qui passe (`landscape_stage.gd` `depth_at`) ; aucun gué garanti (tri 27/12 : attend les rivières (P14)) |
| ✅ | 15 Boire | lacs et vasques : on boit là où l'on voit de l'eau (`422a727`, décision 155) ; `LIFE: PASS` dans le monde ouvert, `DRINK: PASS` ; dans la version jouable. Second tour (boire et nager) rangé |
| 🟧 | 16 Boue | boue des rives et des vasques visible dans le monde ouvert (`6cd051e`), son de pas ; aucune règle |
| ⬜ | 17 Arbre mort à pousser | aucun code (tri 27/12 : attend un choix de Tom) |
| 🟧 | 18 Tronc-passerelle | troncs en décor (tri 27/12 : attend les rivières (P14)) |
| 🟧 | 19 Tronc creux | troncs couchés et souches semés dans le monde ouvert (`6934c3a`) ; on les traverse, aucun n'est creux (tri 27/12 : à lancer, dir-jeu, avec « pause, noms, gîte ») |
| ✅ | 21 Champignons à manger | mangeables (`undergrowth.gd` `edibles`, règle `shore.rs`) |
| 🟧 | 23 Falaise et ascendance | `flight/` (démo) (tri 27/12 : attend les règles du vol, par Tom, et les falaises (P14)) |
| 🟧 | 27 Vestige creux, abri | collisions et couvert contre la vue de la Coureuse (`cover`) ; pas d'intérieur (tri 27/12 : attend les lieux remarquables, ADR 0006 à valider par Tom) |

### 2.9 Monde procédural : les 8 lots

| État | Lot | Preuve |
|---|---|---|
| 🟧 | 1 La rivière vit | courant, écume, caustiques, anneaux, son de rivière, sur la rive (27/12, relevé de `dir-monde` : vrai sur l'ancienne rive ou dans le paysage seulement, pas dans le monde ouvert ; voir [fait / manquant](monde/rendu-realiste-fait-manquant.md)) |
| 🟧 | 2 Le sol raconte | `undergrowth.gd`, `splash.gd` ; non jugé à la main (tri 27/12 : doublon des lignes sur les traces de pas et l'eau touchée) |
| 🟧 | 3 De vraies forêts | monde ouvert : forêts semées, jeunes feuillus, fougères de plusieurs âges, troncs couchés, souches (`80eceab`, `6934c3a`), pieds évasés (`da54721`, `juge` 7) ; arbres jugés 6/10, arbres morts sur pied semés, un sur quinze hors arbustes (`woods.rs`, `open_woods.gd`), pas vérifiés en image (tri 27/12 : à lancer, dir-monde, pied des troncs) |
| 🟧 | 5 Premières actions | manger, boire, dormir, creuser les mottes ; ni pousser ni casser (tri 27/12 : doublon des lignes sur le galet, la pierre, la brindille et l'arbuste, et sur « Mordre, tuer, manger ») |
| 🟧 | 7 Eaux dormantes | lacs du monde ouvert (`d7f66fd`), reflet 7,5/10 (`493ebfd`), vasques 7 à 8/10 (`422a727`), berge mouillée et fond de vase (`6cd051e`) ; ni plage de lac, ni végétation d'eau |

### 2.10 Paysage (observations), polices, son, vol et nage

| État | Élément | Preuve |
|---|---|---|
| ✅ | Couronne en paquets, rameaux de vraies feuilles | `shapes.gd` |
| 🟧 | Lierre feuille par feuille, béton en éclats, terre au pied | `remains.gd` ; béton vieilli, gravats de brique et de mortier (`8f94f84`), `juge` 6,5 ; épaisseur des cassures à revoir (tri 27/12 : gelé, ancienne rive) |
| ✅ | Polices Bricolage Grotesque et Atkinson (OFL, déc. 38) | `ui/fonts.gd`, OFL |
| ✅ | Paires alternatives (Young Serif, Unbounded, Onest) | `ui/fonts/` |
| ✅ | Variation à chaque son | `sound_director.gd` |
| ✅ | Détails en événements irréguliers, silences | `_update_life` |
| ✅ | Bulles, crépitements type crevettes | `sound_bank.gd` (`bubble_*`, `crackle_*`) |
| 🟧 | Rendu « enregistré » (décision 26) (palier sonore raccourci) | à juger à l'oreille (tri 27/12 : attend l'oreille de Tom) |
| ✅ | Trois gestes propres (voix d'eau, craquement, claquement) | `voice_*`, `creak_*`, `shell_clap` (joué au Kyste) ; jamais écouté |
| ✅ | Traînée du corps et fréquence de battement dans `Capabilities` | `capabilities.rs` `body_drag_mm2`, `beat_mhz` |

---

## 3. Audits d'image

### 3.1 Cellule (12 corrections, commit `0410fa7`)

| État | Correction | Preuve |
|---|---|---|
| ✅ | 1 Effet « pneu » du fond | `cell.gdshader` mode `distant` |
| ✅ | 2 Rectangle gris des options | `cell_proof.gd` `_fit_screen` (capture non rejouée) |
| ✅ | 3 Nourriture plus grosse, décor allégé | plancher 9 px, `FAR_GRAINS` 1600 |
| 🟧 | 4 Halo de phase et franges | halo à deux termes ; franges non constatées (tri 27/12 : gelé, cellule fermée) |
| ✅ | 5 Fond plus clair | `backdrop.gdshader`, vignettage 0,25 |
| ✅ | 6 Grains nets du cytoplasme | `cell.gdshader` (coût non mesuré) |
| 🟧 | 7 Organites moins « schéma » | flou des organites ; crêtes réduites, à juger (tri 27/12 : gelé, cellule fermée) |
| ✅ | 8 Rivales différentes | variation par individu (`v_rank`) |
| ✅ | 9 Dire qui est dangereux | liseré de menace renforcé (`9790fbe`), `juge` : menace 9/10 sur la mare tirée ; chevrons toujours là |
| 🟧 | 10 Calmer les effets « jeu mobile » | `food.gdshader` revu ; éclats et anneaux restent (tri 27/12 : gelé, cellule fermée) |
| 🟧 | 12 Interface : épaisseur et choix lisibles | organite désigné sur les cartes, voile de mort allégé, capuchons ; non revu à l'image (tri 27/12 : gelé, cellule fermée) |

### 3.2 Monde (15 corrections)

| État | Correction | Preuve |
|---|---|---|
| ✅ | 1 Noirs et blancs du paysage | exposition 0,95, `SCREEN`, bloom 0 |
| ✅ | 2 Pied de l'herbe | `grass.gdshader` (-0,04, `AO_LIGHT_AFFECT` 0,20) |
| 🟧 | 3 Arbres à l'échelle | rameaux recomposés (`gpu_bake.gd`) ; non revu à l'image (tri 27/12 : doublon de la ligne sur les vraies forêts) |
| ✅ | 5 Pluie fine | monde ouvert : traits fins près de l'œil, voile au loin (`c2010e0`, `weather/open_rain.gd`), `juge` : ensemble 7/10 ; pluie de nuit vue à la ronde, pluie de jour avec la vraie météo pas vue |
| 🟧 | 6 Neige en relief | surface déplacée et congères (`godot/snow/`) (27/12, relevé de `dir-monde` : vrai sur l'ancienne rive ou dans le paysage seulement, pas dans le monde ouvert ; voir [fait / manquant](monde/rendu-realiste-fait-manquant.md)) |
| ✅ | 7 Mousse sur trois axes | `solid.gdshader` |
| ✅ | 8 Vraie rive | `water.gdshader` `edge` 0,12 |
| ✅ | 9 Nuit qui reste la nuit | monde ouvert : crépuscule continu (`d213e31`, `89cb78c`), même clarté sous les arbres et dehors (`98ccc7f`), taches de lune et lacs de nuit (`7a542a1`) ; `juge` 7,5 à 8/10 ; dans la version jouable |
| 🟧 | 11 Éclair depuis le nuage | énergie 1,2 ; forme non vérifiée (tri 27/12 : attend la météo (P13)) |
| 🟧 | 13 Écailles bombées | `plate_edge` 0,34 à 0,50 au lieu de 0,10 (tri 27/12 : fusion, lot 2, dir-creatures) |
| 🟧 | 14 Plans d'ouverture | commit `9c0a800` (goutte, éclat, vignettage) ; le film descend sur la planète tirée depuis `a449646` ; côte et étoiles non vérifiées (tri 27/12 : à lancer, dir-monde, départ du film d'ouverture) |
| 🟧 | 15 Cratère | herbe soufflée, débris, fumée (`weather/`) ; blocs et rayons non vérifiés (tri 27/12 : gelé, ancienne rive) |

---

## 4. Propositions

### 4.1 Phase cellule

Phase fermée par Tom le 25 décembre : plus de retouche. Les lignes ouvertes restent notées, aucune n'est au programme.

| État | Élément | Preuve |
|---|---|---|
| 🟧 | Cuvette : plan en pente, cinq zones (zones sombres et soir, boucle de jeu choix 6) | aucune zone dans `core_sim` (tri 27/12 : gelé, cellule fermée) |
| 🟧 | Champs lumière, oxygène, température, sucs, courant | température, lumière, richesse et courant par site, uniformes (`WorldConfig::site`) ; aucun champ local (tri 27/12 : gelé, cellule fermée) |
| ⬜ | Souffle du soir | aucun code (tri 27/12 : gelé, cellule fermée) |
| ✅ | Énergie et étoffe | les deux réserves sont dans `core_sim/src/rules.rs` et jouées ; établi par le code |
| 🟧 | La forme agit (poussée, couple, appétit, défense) (spec 001) | `creature_core/src/cell/stats.rs` ; pas de défense par la forme (tri 27/12 : gelé, cellule fermée) |
| ✅ | Fenêtre des bouches (déc. 6) | `core_sim` `too_small`, allumée par `start_game` (`Complements::ALL`) |
| ✅ | Organites par le vécu (ébauches, déc. 5) | ébauches pondérées par le vécu (spec 009 §5), allumées en jeu |
| ✅ | Battant, Cornue, Grenier, Braise | les quatre agissent (`creature_core/src/cell/stats.rs`) ; la Braise ne se gagne pas, elle est là d'office ; établi par le code |
| ⬜ | Goûteur | aucun code (tri 27/12 : gelé, cellule fermée) |
| ⬜ | Frange | aucun code (tri 27/12 : gelé, cellule fermée) |
| ⬜ | Nasse | aucun code (tri 27/12 : gelé, cellule fermée) |
| ⬜ | Crampon | aucun code (tri 27/12 : gelé, cellule fermée) |
| ⬜ | Voile | aucun code (tri 27/12 : gelé, cellule fermée) |
| ⬜ | Écharde | aucun code (tri 27/12 : gelé, cellule fermée) |
| ⬜ | Bardeau | aucun code (tri 27/12 : gelé, cellule fermée) |
| ⬜ | Suint | aucun code (tri 27/12 : gelé, cellule fermée) |
| ⬜ | Lest | aucun code (tri 27/12 : gelé, cellule fermée) |
| ⬜ | Loge | aucun code (tri 27/12 : gelé, cellule fermée) |
| ⬜ | Suture | aucun code (tri 27/12 : gelé, cellule fermée) |
| 🟧 | Le Kyste (éditeur) (panneau maquette, spec 003) | en jeu : touche E / X à l'abri, une fois par palier (`editor/kyste.gd`) ; rien ne s'y achète, et la forme est appliquée en rouvrant l'eau faute de commande `send_reshape` (tri 27/12 : gelé, cellule fermée) |
| ✅ | Paliers et recul de vue (spec 001) | `TIER_RADIUS_UM`, `cell_proof.gd` |
| ⬜ | Grappe pluricellulaire | aucun code (tri 27/12 : gelé, cellule fermée) |
| 🟧 | Mort : vue vers une sœur, cause désignée | `lineage.rs`, `death_veil.gd` ; pas de kyste dormant (tri 27/12 : gelé, cellule fermée) |
| 🟧 | 5 à 8 espèces à niches distinctes | quatre ou cinq espèces sauvages tirées de la graine, plus les rivales, rôles garantis à chaque palier, huit plans de corps (`cf22d99`, `8dfa9b7`, décisions 122 et 128) ; phase fermée par Tom le 25/12 (tri 27/12 : gelé, cellule fermée) |
| 🟧 | Jeu à plusieurs (déc. 30, puis 211) | remplacé par des parties entre amis, deux à quatre joueurs (décisions 211 à 213) ; voir la section des 26 et 27 décembre (tri 27/12 : doublon de la section sur les parties entre amis) |
| ✅ | Héritage vers la créature | `CreatureBody.heir` : la forme de la cellule choisit le plan de corps (`families.rs`) |

### 4.2 Boucle de jeu

| État | Élément | Preuve |
|---|---|---|
| ✅ | Effort (déc. 22, spec 004) | `rules.rs` `BURST_*`, `send_burst` |
| ✅ | Retours de bouchée (image et son) | `game_world.gd`, `play_bite` |
| ✅ | Série et appétit | `STREAK_WINDOW`, `appetite` |
| 🟧 | Proie vivante : resserrement, tourbillon | engloutissement ; pas tout (tri 27/12 : gelé, cellule fermée) |
| ✅ | Frôlement | `graze_reward` |
| ✅ | Division, surcroît (déc. 21, spec 004 ; sœurs dans le monde) | `lineage.rs` |
| 🟧 | Perles près des dangers | perle isolée hors des amas (`forage.rs`) (tri 27/12 : gelé, cellule fermée) |
| 🟧 | Découvertes (mise au point sur une espèce) | dans le monde ouvert, ce sera le bestiaire (spec 035) : la règle est commitée (`5fefceb`), aucun écran, le jeu ne l'appelle pas (à l'arrêt depuis le 27/12) |
| 🟧 | Règles de justice (1,5 s, répit) (tout s'annonce, règle des deux) | répit ; la chasseuse de l'ancienne rive s'annonce ; monde ouvert : durées d'annonce et premiers jours ménagés réglés en Rust (`5fefceb`, `c77257b`, décisions 240 et 241), pas appelés ; signes à l'écran rangés, pas commités |
| ✅ | La mort coûte ce qui n'est pas transmis (déc. 3 et 20) | `lineage_tier` |
| ✅ | Première mort offerte | `Shore::spare` (`shore.rs`), testé |
| 🟧 | Courbe des vingt premières minutes | réglée (`shore/curve.rs`), pas jouée à la main (tri 27/12 : attend que Tom joue (P16)) |
| 🟧 | Allures Calme, Vive, Rude | dans le monde ouvert elle règle le corps et les bêtes (décision 240 ; `HerdSim.set_temper`, 01/01) ; pas encore jugée en jeu |
| 🟧 | Accessibilité | taille du texte, contraste, secousses, éclairs, touches, sensibilités, inversions, zones mortes (`ui/comfort_menu.gd`, `ui/bindings_menu.gd`, `ui/controls_menu.gd`) ; pas de vitesse du monde ; manette non essayée (tri 27/12 : à lancer, dir-jeu, signes avant une charge) |
| 🟧 | Arbre de lignée et bilan de fin | bilan de fin de la cellule (`game.gd` `_show_report`) ; page de lignée branchée (`7250e4d`, `ab9e335`, spec 039) : premier et dernier corps, jours, lieu ; `juge` 7/10 ; pas d'arbre |
| ✅ | Rivales (bots) et classement (déc. 23) | trois lignées et classement au bilan (`_ranking`) |
| ⬜ | Dix moments : séparation, ombre, renversement mis en scène (dont le renversement) | non produits (tri 27/12 : gelé, par `reste-a-faire.md`) |
| ✅ | Guide en jeu (ajout, décision 36) (déc. 36) | `guide.gd`, `guide_lines.gd` ; monde ouvert : premiers pas, leçons de vol et de plongée (`99266a8`, `3879639`), phrases et repères refaits (`174d5f1`) |

### 4.3 Progression : les 72 déblocages (par famille)

La décision 221 a tranché entre les décisions 33 et 42 et récrit les 72 déblocages en pièces et en traits ([pièces et traits](specs/pieces-et-traits.md)). Aucun code : là où une ligne dit « gelé, décisions 33 et 42 », lire « attend la couvée du monde ouvert ».

| État | Famille (numéros) | Preuve |
|---|---|---|
| 🟧 | Deux étages Lignée et Strate | Strate faite ; pistes de Lignée non (tri 27/12 : gelé, décisions 33 et 42) |
| 🟧 | Organites de base (1 à 10) | aucun des dix n'a sa condition de déblocage (tri 27/12 : gelé, cellule fermée) |
| ⬜ | Variantes (11 à 17) | aucun code (tri 27/12 : gelé, cellule fermée) |
| ⬜ | Membranes (18 à 21) | aucun code (tri 27/12 : gelé, cellule fermée) |
| 🟧 | Pigments et motifs (22 à 26) (livrées et parures) | 23, 25, 26 faits (tri 27/12 : gelé, décisions 33 et 42) |
| 🟧 | Lueurs (27 à 29) | 27 et 29 faits (tri 27/12 : gelé, décisions 33 et 42) |
| 🟧 | Sons (30 à 33) | 32 fait (tri 27/12 : gelé, décisions 33 et 42) |
| ⬜ | Berceaux (34 à 37) | aucun code (tri 27/12 : gelé, cellule fermée) |
| ⬜ | Facultés (38 à 42) | aucun code (tri 27/12 : gelé, décisions 33 et 42) |
| ⬜ | Parties du corps (43 à 52) | aucun code (tri 27/12 : gelé, décisions 33 et 42) |
| ⬜ | Compétences (53 à 60) | aucun code (tri 27/12 : gelé, décisions 33 et 42) |
| ⬜ | Cris (61 à 66) | aucun code (tri 27/12 : gelé, décisions 33 et 42) |
| ⬜ | Peaux (67 à 72) | aucun code (tri 27/12 : gelé, décisions 33 et 42) |

Les six du premier lot, auxquels s'ajoutent trois dépôts de la rive (Anneaux de veille, Boue de fuyarde, Limon d'en face) (`game/progress/catalog.gd`, `tracker.gd`, `ui/strate/`, journaux dans `out/essaim/deblocages/` ; commit `3727fbf`) :

| État | Déblocage | Preuve |
|---|---|---|
| ✅ | 23 Stries de rescapée | `stripes`, compteur `grazed` |
| ✅ | 25 Mouchetures de suie | `soot`, `deaths` |
| ✅ | 26 Liseré des sœurs | `sisters`, `sister_met` |
| ✅ | 27 Braise d'eau | `ember`, `streak` |
| ✅ | 29 Orient pâle | `nacre`, `ate.pearl` |
| ✅ | 32 Soupir d'étranglement | `sigh`, `divided` |

| État | Autre exigence de progression | Preuve |
|---|---|---|
| ✅ | Annonce au calme, rappel « encore N » (spec 007) | `ui/strate/announce.gd`, `progress.gd` |
| ⬜ | Défis par site (trois marques) | aucun code (tri 27/12 : gelé, par `reste-a-faire.md`) |
| ✅ | Profil écrit avec copie (spec 007, avec débogage) | fichier temporaire, renommage, copie `.bak`, relecture (`profile.gd`), branché dans `game.gd` ; tenu par Godot, pas par le serveur, écart noté dans la spec 007 ; établi par le code |
| ✅ | Aucun achat ni tirage | catalogue fixe |

### 4.4 Corps et compétences

| État | Élément | Preuve |
|---|---|---|
| ✅ | La recette ne dit jamais « peut voler » (déc. 34, spec 005 ; `Capabilities` règle la créature jouée) | `capabilities.rs` |
| ✅ | Recette format 2 : os, muscles, voiles, griffes, cuirasse, organes (déc. 31, spec 005 ; format 1 encore lu) | `tissue.rs`, `codec.rs` |
| ✅ | Marche, course, allure | sur la rive (`walker.rs`) |
| ✅ | Endurance, souffle | souffle affiché quand il baisse (`shore_hud.gd`) |
| ✅ | Saut (biomécanique) | sur la rive |
| ✅ | Vol et plané (biomécanique ; échange hauteur-vitesse, battement, piqué) | sur la rive (`aloft.rs`) |
| ✅ | Nage (biomécanique ; glisse, rythme, apnée, bond) | sur la rive (`walker.rs`) |
| 🟧 | Fouissage (biomécanique ; terre à creuser, monde procédural n° 8) | mottes à tubercules creusées sur l'ancienne rive (`shore_mounds.gd`), son branché (`8c65620`) ; dans le monde ouvert, racines mangées sans geste ; non essayé à la main (tri 27/12 : attend la troisième vague) |
| 🟧 | Grimpe (biomécanique ; grimper à un arbre, monde procédural n° 22) | calcul seul (tri 27/12 : gelé, pas repris) |
| ⬜ | Phrase « pourquoi » chiffrée dans un éditeur | `FlightLimit` existe dans `capabilities.rs` ; la Trame montre les écarts, pas la raison d'une limite (tri 27/12 : fusion, La Trame, dir-jeu) |
| ✅ | Commandes de vol et de nage en jeu | rive, puis monde ouvert avec les mêmes touches (`open_moves.gd`, `3879639`) ; `juge` 5,5/10, à reprendre : suivi en fin de fichier |
| 🟧 | Muscles visibles sous la peau (L11 : pas de fourrure au vent) | première version dans le jeu (`7af5f89`) : **refusée** par le `juge` le 27/12 (fibres 6, ventres 4, tendons 5, matière 6, trois corps 4) ; deuxième version rangée, à voir dans Godot |

Les 15 organes étranges :

| État | Organe | Preuve |
|---|---|---|
| ⬜ | 1 Peau noire des radiations | aucun code (tri 27/12 : gelé, pas repris) |
| ⬜ | 2 Estomac à plastique | aucun code (tri 27/12 : gelé, pas repris) |
| ⬜ | 3 Cuirasse de métal | cuirasse ordinaire seule (tri 27/12 : gelé, pas repris) |
| ⬜ | 4 Flancs électriques | aucun code (tri 27/12 : gelé, pas repris) |
| 🟧 | 5 Outres de gaz | sac à gaz pris dans le calcul (spec 005) (tri 27/12 : attend le choix 3 de Tom) |
| 🟧 | 6 Voile de vent | voiles dans la recette ; la rive n'envoie à `set_updraft` que les rafales du gros temps (tri 27/12 : attend la météo (P13)) |
| ✅ | 7 Membres en surnombre | le chapelet à dix pattes peut être l'héritière (`families::heir`) |
| 🟧 | 8 Lanternes commandées | bulbes et leurre sur la créature jouée (`organs.gd`, `organs_heritage.gd`), pâlissent avec la faim ; non commandées (tri 27/12 : gelé, pas repris) |
| ⬜ | 9 Gorge à échos | aucun code (tri 27/12 : gelé, pas repris) |
| ⬜ | 11 Venin | aucun code (tri 27/12 : gelé, pas repris) |
| ⬜ | 12 Grande mue | aucun code (tri 27/12 : gelé, pas repris) |
| 🟧 | 13 Branchies-plumes | branchies dans le calcul ; visibles sur la créature jouée selon l'héritage, sans lien avec le calcul (tri 27/12 : fusion, lot 3, dir-creatures) |

### 4.5 Monde

| État | Élément | Preuve |
|---|---|---|
| ✅ | Globe et choix du site | `globe/`, `game.gd` ; le globe montre la planète de la partie (`9fdb0f5`), dix lieux posés par règle (`706facf`) |
| ✅ | Planète générée en entier à chaque partie (déc. 120, remplace la vraie Terre de la déc. 13) | continents, climat, reliefs et lieux tirés de la graine (`311308f`, `706facf`), dix graines en test ; plus aucune donnée de la vraie Terre (`1384a17`, `9e09966`) ; les textes de `monde.md` § 4 la nomment encore |
| 🟧 | 1 Les Rues-Basses | rive propre à chaque lieu (`place.gd`) ; monde ouvert : naissance dans une région de la planète, espèces, plantes et climat du pays (`cacd4fd`, `97ec556`) ; ruines, relief et dangers propres au lieu seulement sur l'ancienne rive (tri 27/12 : attend la planète 3a (P14), puis la spec des lieux remarquables) |
| 🟧 | 2 La Mare de Fonte | idem (tri 27/12 : attend la planète 3a (P14), puis la spec des lieux remarquables) |
| 🟧 | 3 La Fosse Rouge | idem (tri 27/12 : attend la planète 3a (P14), puis la spec des lieux remarquables) |
| 🟧 | 4 Les Cheminées | idem (tri 27/12 : attend la planète 3a (P14), puis la spec des lieux remarquables) |
| 🟧 | 5 La Saumure | idem (tri 27/12 : attend la planète 3a (P14), puis la spec des lieux remarquables) |
| 🟧 | 6 Le Marais Affaissé | idem (tri 27/12 : attend la planète 3a (P14), puis la spec des lieux remarquables) |
| 🟧 | 7 Le Lagon Blanc | idem (tri 27/12 : attend la planète 3a (P14), puis la spec des lieux remarquables) |
| 🟧 | 8 La Nappe Irisée | idem (tri 27/12 : attend la planète 3a (P14), puis la spec des lieux remarquables) |
| 🟧 | 9 Le Lac à Deux Eaux | idem (tri 27/12 : attend la planète 3a (P14), puis la spec des lieux remarquables) |
| ⬜ | Cinq organites de site | aucun code (tri 27/12 : gelé, cellule fermée) |
| 🟧 | Famille de huit pièces de vestiges (béton en blocs et dalles encroûtés) | dalle, mur, semelle (`remains.gd`) sur l'ancienne rive ; [spec 042](specs/042-lieux-remarquables.md) écrite (`77f8ddc`), banc des ruines rangé ; aucune ruine dans le monde ouvert |
| ✅ | Du site aux règles | `core_sim` `SiteModifiers`, passé par `start_game` |
| ⬜ | Héritage selon le site | aucun code (tri 27/12 : gelé, cellule fermée) |
| ⬜ | La Cuvette déclinée par site | aucun code (tri 27/12 : gelé, cellule fermée) |

### 4.6 Ouverture

| État | Élément | Preuve |
|---|---|---|
| ✅ | Descente continue de l'orbite à la cellule | `opening/`, jouée par `game.gd` ; descend sur la planète de la partie (`a449646`, [spec 025](specs/025-ouverture-planete-generee.md)) |
| ✅ | Trois lignes de texte | `opening_proof.gd` |
| ✅ | Entière la première fois, puis courte ; passable | `game.gd` `_knows_opening` |
| ✅ | Son de l'ouverture | `audio/ambience/opening_soundtrack.gd`, chargé par `opening_proof.gd` |

### 4.7 Le jeu complet

| État | Élément | Preuve |
|---|---|---|
| 🟧 | Âge I, la Goutte | jouable avec fin, bilan, Étiage et Trame ; rythme adouci après l'essai de Tom, non rejoué à la main (tri 27/12 : gelé, essai de Tom) |
| 🟧 | Âge II, le Souffle (première nuit, déc. 51) | se joue dans le monde ouvert, jour après jour (`6233fb3`, `a4d4de5`) ; après La Trame le corps ne change plus et il n'y a pas de fin ; proposition en trois vagues chez Tom (tri 27/12 : attend la première vague, puis que Tom joue (P16)) |
| ⬜ | Âge III, l'Écho (arc en cinq âges, provisoire, déc. 40) | aucun code (tri 27/12 : gelé, choix 9) |
| ⬜ | Âge IV, l'Empreinte | aucun code (tri 27/12 : gelé, choix 9) |
| ⬜ | Âge V, l'Autre (Lamelles, Legs) (déc. 46 et 47) | aucun code, pas même les Lamelles (tri 27/12 : gelé, choix 9) |
| ⬜ | Trois souches, cinq milieux, Disette (déc. 41) | aucun code (tri 27/12 : gelé, à annuler) |
| 🟧 | Couvée, choix de son petit, partenaire (ponte à l'aube ; déc. 42, spec 008 critère 8) | ponte et choix à l'aube sur l'ancienne rive, trois petits distincts (`5f5c3c9`) ; **rien dans le monde ouvert** : [spec 040](specs/040-couvee-du-monde-ouvert.md) écrite, aucun code ; pas de partenaire |
| 🟧 | Six chasseurs (Affût, Coureuse, Éventail, Aplomb, Pilleuse, Rivale) | trois sur l'ancienne rive ; dans le monde ouvert, ce sont des espèces tirées qui avertissent, chargent et frappent (`930443d`) ; Éventail, Pilleuse et Rivale sans code (tri 27/12 : attend la deuxième vague (P16)) |
| ✅ | Dangers : faim, soif, froid, chaleur | `core_sim/src/vitals.rs`, `shore.rs` |
| 🟧 | Dangers du monde : tempête, froid, visibilité | monde ouvert : pluie et vent selon la vraie météo (`e070ebb`, `c2010e0`), sans effet sur le corps ; ni orage, ni neige, ni tempête |
| 🟧 | Chute, noyade, maladie, zone irradiée, nuit | chute, noyade, maladie de plaie, nuit, eau croupie (mares passées à la règle quand l'Affût est tiré) ; pas de zone irradiée ; non essayé à la main (tri 27/12 : fusion, « boire », dir-jeu) |
| ✅ | Menu principal (déc. 49) | `game/main_menu.gd` : Nouvelle lignée, Continuer, Monde ouvert, Ancienne rive, Crédits (`20823be`, `a4d4de5`) ; la première ouverture va droit au jeu |
| 🟧 | Nouvelle lignée (globe, allure, nom) | globe, allure, page de la lignée qu'on quitte (`7250e4d`) ; le joueur ne nomme pas encore son espèce (nom tiré par la règle, décision 255) |
| ✅ | Sauvegarde automatique, trois lignées, migrations (déc. 48, spec 008 critère 9 ; reprise complète sans test) | trois lignées, une vie du monde ouvert par lignée, copies de secours (`a4d4de5`, `d0cbaa7`) ; `SAVE SAFETY: PASS` sur 908 cas (`2e2e3ff`) ; décision 214 : une partie d'une version passée ne se rouvre pas, son fichier est copié à côté |
| 🟧 | Options (image, son, commandes, accessibilité) (touches modifiables) | verre, taille, volume, guide, réduction, confort, touches réassignables, panneaux Commandes et Image ; guide de la rive aux touches réelles ; non essayé à la main ([page](systemes/options-commandes-image.md)) (tri 27/12 : fusion, « pause, noms, gîte », dir-jeu) |
| ✅ | Pause, fin, crédits | vraie pause dans le monde ouvert (`2e2e3ff`, décisions 253 et 254) : tout s'arrête, la partie est gardée ; `PAUSE BARE` et `SAVE SAFETY` PASS, `juge` : pause 9/10 ; bilan de fin dans la cellule, crédits au menu ; manette jamais essayée |
| 🟧 | Musique : motif de quatre notes | `audio/music/` ; joue aussi dans le monde ouvert (`e6fb3c4`, `1bf31a3`), archet corrigé (`94d1357`) ; validée de confiance par Tom (décision 167), jamais écoutée en jeu (tri 27/12 : à lancer, dir-son, silence et musique de danger) |
| 🟧 | Récompenses par âge | six dépôts en cellule, trois sur la rive (`progress/catalog.gd`) ; rien ne compte dans le monde ouvert, pas même les trois de la rive (tri 27/12 : à lancer, dir-jeu, la Strate dans le monde ouvert) |

---

## 5. Specs

### 001 Preuve de la phase cellule

| État | Critère | Preuve |
|---|---|---|
| ✅ | Recette de cellule canonique | `creature_core/src/cell/` |
| ✅ | Manger, grandir, être mangé | `rules.rs`, `world.rs` |
| ✅ | Milieu vivant, Godot sans règle | `server`, `godot_bridge` |
| ✅ | `VERIFY: PASS` (script) | `scripts/verify-commit.sh` au vert le 22 déc. (commit `29a8b68`) |
| ✅ | Capture lisible, membranes, profondeur | `cell.gdshader` |

### 002 Écosystème

| État | Critère | Preuve |
|---|---|---|
| ✅ | Déterminisme, conservation, 20 graines, évolution | `eco_sim/tests/ecosystem.rs` (non relancés) |
| ✅ | Lieux de départ (dix sites) | `site.rs` |
| 🟧 | Lien avec la partie (écosystème, mutation et extinction en partie) | pays simulé à terre commité (`37d7c7c`), horloge du pays branchée (`18f9ebc`), une partie garde ses espèces (`998869f`) ; **aucune crate ne dépend encore d'`eco_sim`** (vérifié le 31/12) |

### 003 HUD « Membrane »

| État | Critère | Preuve |
|---|---|---|
| ✅ | Shader de verre, trois niveaux, composants (interface « Membrane », déc. 15) | `shaders/ui/glass.gdshader`, `ui/` |
| ✅ | HUD, pause, options, scène de démonstration | `cell_hud.gd`, `hud_proof.tscn` |
| 🟧 | Contraste 4,5:1 et réfraction mesurés | `hud-membrane.md`, non revérifié (tri 27/12 : fusion, lot O, dir-jeu) |
| ✅ | Rien n'évoque la glace, formes organiques | `membrane.gd` |

### 004 Récompenses et effort

| État | Exigence | Preuve |
|---|---|---|
| ✅ | Quatre nourritures, série, énergie | `rules.rs` |
| ✅ | Méthodes et champs du pont | `godot_bridge/src/lib.rs` |
| ✅ | Événements 0 à 9 et affichage | `game.gd`, `game_world.gd` |
| ✅ | Touches déclarées | `project.godot` |

### 005 Corps et capacités

| État | Exigence | Preuve |
|---|---|---|
| ⬜ | Dents, queue et mains préhensiles, maîtrise, « il manque tant » (maîtrise 0 à 100, corps et compétences) | aucun code (tri 27/12 : attend un choix de Tom) |

### 006 Météo

| État | Exigence | Preuve |
|---|---|---|
| ✅ | État, directeur, rendu, `weather_proof` | `weather/` |
| ✅ | Globaux `wx_*` dans `project.godot` | section `[shader_globals]` |
| ✅ | Six événements rares | `director.gd` |
| ✅ | Règles portées en Rust | pluie, vent, sol mouillé et neige suivent de la graine, du lieu et de l'heure, en entiers (`e070ebb`) ; lus par Godot (`76091a8`, `c2010e0`) ; la neige et l'orage ne se voient pas encore |
| 🟧 | Météo ajoutée aux autres scènes | paysage, ancienne rive, et maintenant la pluie dans le monde ouvert (`c2010e0`) ; ni neige, ni orage, le corps reste sec |

### 007 Déblocages

| État | Exigence | Preuve |
|---|---|---|
| ✅ | Écran Strate depuis la pause et le globe | `progress.gd` |

### 008 Créature jouable (critères « fini quand »)

| État | Critère | Preuve |
|---|---|---|
| ✅ | 1 D'un seul tenant, du globe au bilan | menu, globe, ouverture, cellule, Étiage, La Trame, monde ouvert (`a4d4de5`) ; rejoué par la ronde du 27/12 à 9 h 54 |
| ✅ | 2 Déterminisme | `core_sim/tests/shore.rs` sur 3 000 pas ; monde ouvert : dix minutes jouées deux fois et à travers une sauvegarde, même empreinte (`core_sim/tests/country.rs`, `18f9ebc`), pas relancé pour ce relevé |
| ✅ | 3 Le corps décide | test `motion_reaches_what_the_body_allows` (`walker.rs`) |
| ✅ | 4 La Coureuse est juste | avertissement et fuite testés sur 200 graines (`the_first_meeting_comes_early_and_can_be_fled`, non relancé) |
| 🟧 | 5 Le courant porte (le courant porte joueuse et chasseuse ; monde procédural n° 11 et lot 6) | test `deep_water_carries_and_slows` ; traversée par le gué non testée (tri 27/12 : attend les rivières (P14)) |
| ✅ | 6 La nuit compte | test `a_night_outside_kills_and_the_den_saves` |
| 🟧 | 7 Toujours finissable | ancienne rive : aucun essai sur 200 graines ; le monde ouvert n'a pas de fin de nuit, on se relève au gîte (tri 27/12 : gelé, ancienne rive) |
| 🟧 | 10 Manette et clavier (HUD compris, spec 003) | commandes déclarées pour les deux (`shore/controls.gd`) ; manette jamais essayée (tri 27/12 : attend Tom, dix minutes à la manette) |
| 🟧 | 12 Plaisir (Tom) (test des cinq questions, boucle de jeu) | deux essais le 22/12, puis quatre minutes de monde ouvert le 26/12 à 11 h 45 (`1e15c7d`) : quatre défauts ; aucune partie connue depuis ; le test des cinq questions n'est pas fait (attend que Tom joue) |
| ✅ | Passage depuis la cellule, `inherit` (Étiage court, déc. 52) | Étiage joué et première inspiration tenue (`game/ebb.gd`), puis héritage (`CreatureBody.heir`) ; pas d'essai à la manette réelle |

### 011 à 016 et chantiers ouverts depuis le 22 (hors retours de Tom, plus bas)

| État | Élément | Ce qu'on trouve |
|---|---|---|
| ✅ | 011 La Trame : écran à la sortie de l'eau, corps composé, sens et régime sur la rive | `game/trame_passage.gd`, `editor/trame.gd`, `set_build` |
| ✅ | 012 La Donne : chasseurs, plantes, gîtes, temps et annonces tirés par partie | `shore/shore_deal.gd`, `set_cast` |
| 🟧 | 012 Événements visibles (troupeau, carcasse, éboulis, éclosion) | phrase et son ; aucune image ([page](systemes/la-donne.md)) (tri 27/12 : gelé, ancienne rive) |
| ⬜ | 013 Spec des branchements de la rive (pluie qui couvre les pas, temps sur le corps) | spec jamais écrite ; la pluie qui couvre les pas est reprise par la proposition de gameplay, le reste tombera avec l'ancienne rive (tri 27/12 : doublon de la ligne sur la météo du monde ouvert) |
| ✅ | Sons du repas, du sillage, du déterrage, des petites bêtes, des chocs | pas, déterrage, petites bêtes, chocs (`8c65620`), repas (`b3ccc35`), sillage (`22d0315`) : branchés et mesurés dans le mélange ; jamais écoutés |
| 🟧 | Chargement : cache disque de la rive et chauffe des shaders à tous les âges | cache de la rive (`43564aa`), premier plouf et Étiage chauffés (`bddfd08`, `8efcad7`) ; monde ouvert : 22,5 s d'entrée mesurées le 26/12, préchargement pendant la planète (décision 137) rangé (`5907195`), il ne s'applique plus (tri 27/12 : gelé, optimisation) |
| ✅ | Pont et version jouable à jour | `bd62b4e`, ronde du 27/12 à 9 h 54, tout PASS, DLL posée ; depuis, seulement des lots d'optimisation, des outils et douze textes, pas encore dans la version jouable |

---

## 6. Décisions

Une décision absente de ce tableau est suivie par la ligne de son sujet, ailleurs dans ce fichier (renvoi « déc. N »).

| État | N° | Décision | Preuve |
|---|---|---|---|
| ✅ | 1 | Commencer par la cellule | jeu |
| 🟧 | 2 | Même lignée par défaut à plusieurs | remplacée par les parties entre amis (décision 211) ; rien de jouable (tri 27/12 : doublon de la section sur les parties entre amis) |
| ✅ | 4 | Jalon 1 au quatrième palier | palier 6 : bilan puis sortie de l'eau (`game.gd`) |
| ✅ | 7 | Pilotage par direction voulue | `motion.rs` |
| ✅ | 8 | Godot 4.7.2, gdext 0.5.6 | remplacée pour Godot par l'ADR 0004 : 4.8 ; gdext 0.5.6 gardé |
| ✅ | 9 | Aucun code de Thrive | aucun |
| 🟧 | 10 | Aucune dépendance Steamworks ; programme séparé | remplacée par les décisions 212 et 213 : Steam lié dans `crates/transport` seule, option éteinte par défaut ; `steam.rs` toujours vide, dépendance pas ajoutée (tri 27/12 : attend Steam (P18)) |
| ✅ | 12 | Design dans `docs/propositions/` | dossier |
| 🟧 | 16 | Explosion de 2200, vestiges | texte et quelques vestiges (tri 27/12 : à lancer, dir-monde, petits objets et vestiges) |
| ✅ | 18 | Dessus puis troisième personne | dessus en cellule, troisième personne sur la rive |
| 🟧 | 25 | Abysses : éclair adouci | option de démonstration non appliquée (tri 27/12 : gelé, cellule fermée) |
| ✅ | 28 | Recette format 2 et motifs par réaction-diffusion | motif calculé en Rust sur chaque corps (`coat.rs`, `gray_scott`), passé par le pont, posé par `living_skin.gd` ; la suite est au lot des robes ; établi par le code, pas jugé en image |
| 🟧 | 35 | Corps étranges justifiés | document seulement, sauf six pattes (tri 27/12 : fusion, lot 2, dir-creatures) |
| 🟧 | 43 | Mort d'une créature | monde ouvert : retour au dernier gîte, même corps, le monde ne recule pas (`6233fb3`) ; rien n'est perdu ; choix 1 de Tom en attente (tri 27/12 : attend le choix 1 de Tom (P15)) |
| 🟧 | 44 | Dureté, allures | trois allures au choix (`lineage_pick.gd`) ; dans le monde ouvert, l'allure ne change toujours rien aux bêtes : règle écrite (décision 240), pont manquant |
| ✅ | 45 | Souffle seul à l'écran | rive et monde ouvert (`shore_hud.gd`) : souffle toujours, les autres jauges sous 40 % |

---

## 7. Demandes de Tom

Les numéros renvoient aux décisions.

### Pas encore servies

| État | Demande | Ce qu'on trouve |
|---|---|---|
| 🟧 | Le lieu de naissance change eau, nourriture, dangers (14) (choix 8, déc. 14) | monde ouvert : plantes semées selon le sol et le biome, espèces et froid du pays (`97ec556`, `cacd4fd`) ; jamais comparé en jeu d'un lieu à l'autre ; dangers propres au lieu à écrire (tri 27/12 : attend la planète 8 (P2) et la météo (P13)) |
| 🟧 | Abysses noirs, bioluminescence (25, 19) (lumière du vivant en cellule) | lueurs en zones sombres dans le jeu ; noir profond seulement dans `abyss/` (tri 27/12 : gelé, cellule fermée) |
| 🟧 | Voix des créatures (37) | déduite du corps ; chaque espèce a ses quatre cris (`abd0da1`, `e0ee956`) ; le régime passe dans la voix (`herds.rs`), pas la largeur de bouche ; jamais écoutée (tri 27/12 : fusion, réponses des bêtes, dir-son) |
| 🟧 | Météo par région avec conséquences (39) (déc. 39, spec 006 ; aurore, étoiles filantes, météorite visibles la nuit) | monde ouvert : pluie par région et air de chaque pays (`c2010e0`, `573346f`) ; la pluie couvre le bruit des pas à l'oreille ; aucune conséquence sur le corps ; aurore et étoiles filantes sur l'ancienne rive seulement |
| 🟧 | Détail selon la taille (27) (déc. 27) | paysage réglé sur la taille de la créature ; décor de la cellule (tri 27/12 : à lancer, dir-monde, petite vie) |
| 🟧 | Lieu caché (17) (l'Anneau Muet) | l'Anneau Muet est l'un des lieux posés par règle (`planet/births.rs`) ; rive irradiée d'avant (`silent_ring`) ; ni règle d'irradiation, ni mémoire dans la sauvegarde ; jamais cliqué à la main (tri 27/12 : attend que Tom joue (P16)) |
| 🟧 | Un seul monde : le monde ouvert, l'ancienne rive supprimée (140, 25/12) | le monde ouvert est le lieu de jeu et de preuve (décision 291, 31/12) ; pause et pluie y sont ; l'ancienne rive reste au menu tant que manquent la couvée et les signes de charge ([liste](systemes/rive-vers-monde-ouvert.md)) ; sa suppression attend le choix 10 de Tom |
| 🟧 | Des créatures crédibles, d'après les études d'anatomie (130, 154 ; retours des 25 et 26/12) | marche, têtes, peaux, pelage, corps morts commités le 27/12, **renvoyés par le `juge`** (3,5 à 6,5/10) ; toutes les bêtes sont reprises (décisions 293 et 294) : études faites, aucun code |
| 🟧 | Profiter de la création de la planète pour précharger (137) | correctif rangé (`5907195`), il ne s'applique plus ; la chaîne de chargement a été retirée faute de gain (tri 27/12 : attend le retour de Tom (P17)) |
| 🟧 | Bestiaire (172), écosystème (168), parties entre amis (211) | ouverts, à l'arrêt : voir « Chantiers ouverts les 26 et 27 décembre » (doublon des lignes sur le bestiaire, l'écosystème et les parties entre amis) |

### Servies

| État | Demande | Ce qu'on trouve |
|---|---|---|
| ✅ | Déblocages et écran de complétion (33) (Strate à cinq couches et carnet ; boucle de jeu, progression) | Strate à cinq couches, silhouettes et pourcentage global (`game/progress/finds.gd`, `ui/strate/`) ; pas de carnet |
| ✅ | L'ouverture suit le site choisi (29) | le film descend sur la planète de la partie, de l'orbite au lieu choisi (`a449646`, `juge` 7/10 avant reprise), joué par la ronde |
| ✅ | Chasseurs et espèces minimales par site (24) (spec 002 : aucun plancher dans `site.rs` ni `world.rs`) | garanties du tirage par province tenues sur cent tirages (`core_sim/src/fauna.rs`, `cc652cc`, `d24da46`) ; troupeaux et bêtes fortes en jeu (`cacd4fd`, `930443d`) |
| ✅ | Faune étrange de l'an 6200 (32) (voiles, yeux en plus, dix pattes, antennes, leurre, branchies) | quatre plans de corps inédits ; organes hérités sur la créature jouée et la chasseuse ; tirage par graine à part (ligne « Faune tirée ») |
| ✅ | Plus de sons de bactéries ni de dessous de l'eau dans le monde ouvert (retour du 26/12) | c'était la houle, entendue de trop loin (`0822029`) ; mesuré, pas réécouté par Tom |
| ✅ | Collisions entre créatures (retour du 26/12) | `5b5f3ad`, `ddb7eaa` ; détail dans les chantiers des 26 et 27 décembre |
| ✅ | Boire là où l'eau se voit (155, retour du 26/12) | `422a727` : lacs et vasques, repère qui mène à l'eau ; `LIFE: PASS`, `DRINK: PASS` ; pas rejoué par Tom |
| ✅ | Film de présentation (164 à 166) | livré et accepté par Tom le 26/12 (« Parfait ») |

---

## Optimisation, reportée

Reportée par Tom à la fin (décision 119), rouverte par lui le 26/12 (décision 145), puis le 28/12 : c'est désormais le chantier principal (décisions 285 à 287), mesuré dans le monde ouvert seulement (291). Hors des comptes « à faire ».

| État | Origine | Élément | Preuve |
|---|---|---|---|
| ⬜ | 2.4 | 12 Géants en demi-résolution | aucun code (tri 27/12 : gelé, optimisation) |
| 🟧 | 2.4 | 13 Indirect en demi-résolution et mesure | GI en demi-résolution faite (`project.godot`) ; son gain seul n'est pas mesuré (`optimisation/mesures.md`) (tri 27/12 : gelé, optimisation) |
| ⬜ | 2.5 | 1 BC7 et couverture alpha dans les mips | `gpu_bake.gd` : `generate_mipmaps` sans `compress` (tri 27/12 : gelé, optimisation) |
| 🟧 | 4.4 | Niveaux d'animation selon la distance | corps lointains allégés et corps hors champ sautés (`d72084e`, `c6c61d3`), niveaux de détail du maillage (`b23fbdf`) ; banc des troupeaux attendu avec le « paquet 1 » |
| 🟧 | spec 003 | Coût sous 1 ms à chaque niveau | niveaux allégé et minimal non mesurés (tri 27/12 : gelé, optimisation) |
| 🟧 | déc. 11, déc. 85 | Photoréaliste à 30 images/s au moins (33,3 ms ; 60 n'est plus un critère de refus) | **plancher pas tenu dans le monde ouvert** en « ultra » : prairie 53,3 ms, toundra 61,2, forêt 80,6 (12 à 19 images/s) ; « élevé », toundra : 33,6 ms, juste au-dessus du plancher ; 31/12, 18 h 50, 1080p, de jour ([perf.md](studio/perf.md)). Nuit, pluie et lac pas mesurés |
| 🟧 | déc. 145 | Campagne du 26/12 : herbe, sol, bêtes, sons, chargement | lots commités à image égale ; la toundra en « élevé » n'a presque pas bougé (34,3 ms le 26/12, 33,6 le 31/12) ; suite dans la campagne « ultra » |
| 🟧 | spec 029 | Herbe triée puis cuite sur la carte graphique | [ADR 0007](adr/0007-herbe-triee-et-cuite.md) ; en cours chez `dir-monde` ; l'herbe coûte 38 ms sur 61 en toundra, 40 sur 80 en forêt ; hors de la branche |
| 🟧 | déc. 287 | Campagne « ultra » : 16,7 ms par image sans rien perdre à l'image | point de départ et coût par famille mesurés dans le monde ouvert (`2527158`, `29acf62`) ; **aucun lot commité n'a encore rendu l'image plus rapide** |
| ✅ | déc. 287 | Place de l'herbe écrite seulement si elle change | `8d2ac3f`, mesuré et gardé : 2,1 ms de processeur en moins en « élevé », temps d'image inchangé |
| ✅ | déc. 287 | La Trame : pose lue une fois par image | `d75f4f3` : scripts de l'écran de 2,75 à 0,77 ms, relevé sans affichage ; sans effet sur le monde ouvert |
| 🟧 | déc. 287 | Recentrage du monde ouvert | `a5adfa0` : scripts de 38 à 10 ms en toundra, machine chargée ; preuve en fenêtre et images par seconde pas faites |
| 🟧 | déc. 287 | Ombre du feuillage des arbres | en cours chez `dir-monde` ; 17,8 ms en forêt, environ 15 à prendre au plus |
| 🟧 | déc. 287 | « Paquet 1 » : pose, peau, troupeaux, corps, fils, mémoire, banc | réuni sur `perf/paquet-1`, pas dans la branche de travail ; gain pas mesuré |
| ⬜ | déc. 292 | Ralenti sous 25 images/s (`open_world.gd` borne le pas à 1/25 s) | laissé tel quel ; à revoir à la fin de la campagne |
| ⬜ | déc. 288 | « Frame Warp » de NVIDIA | pas activable : NVIDIA n'a pas publié le kit ; à revoir à sa sortie |

---

## Ajouts de Tom du 22 décembre

| État | Élément | Ce qu'on trouve |
|---|---|---|
| 🟧 | Neige volumétrique : épaisseur réelle, le corps s'y enfonce | `snow/snow.gd` : manteau à congères, surface déplacée près de la créature, enfoncement selon la masse ; ralentissement et coût à porter en Rust (`out/essaim/vague-10/besoins-pont.md`) (27/12, relevé de `dir-monde` : vrai sur l'ancienne rive ou dans le paysage seulement, pas dans le monde ouvert ; voir [fait / manquant](monde/rendu-realiste-fait-manquant.md)) |
| 🟧 | Neige détruite par la créature : sillon du corps, empreintes profondes, neige poussée et projetée, traces qui se recomblent sous la chute | fait et vu sur captures (`snow/snow_map.gd`, `spray.gd`) ; poudre au battement d'ailes et neige des branches peu visibles, boue et herbe : le corps couche l'herbe seulement (tri 27/12 : attend la météo (P13)) |
| 🟧 | Ailes sans traversée du corps : collisions voiles/corps/sol au repos, au pliage et en vol | à moitié : aile fermée propre sur planche (`9d467f0`) ; contact à l'atterrissage et piqué corrigés depuis (`8409b11`, `a34a884`), sans preuve trouvée, 1,5 cm de traversée sous l'eau, rayons qui se croisent ; chantier en cours (`veil_cloth.gd`, `wing_pose.gd`) ; non revu en jeu (tri 27/12 : fusion, lot 2, dir-creatures) |
| 🟧 | Voiles et peaux simulées comme un tissu : tension, plis, flottement au vent et à la vitesse, inertie au battement | ailes : fait et vu sur planche (`veil_cloth.gd`, `veil_rig.gd`, `wing.gdshader`) ; atterrissage et piqué à finir ; nageoires non simulées ; vent fort sur la rive à juger (tri 27/12 : fusion, lot 2, dir-creatures) |
| 🟧 | Peau souple : glissement sur les muscles, plis aux articulations, tremblement des chairs à l'impact | fait et vu sur planche pour les plis (`soft_flesh.gd`, `skin.gdshader`) ; chair à l'impact trop discrète, à juger en film ; non essayé en jeu (tri 27/12 : fusion, lot 2, dir-creatures) |
| ✅ | Recette format 3 : bouche, yeux, régime, `compose`, sens mesurés | la Trame appelle `TrameSim.compose` (`game/trame_passage.gd`, `editor/trame.gd`) et la rive reçoit les sens (`set_build`) |
| ✅ | Faune tirée par graine : chasseurs, espèces, robes | 56 espèces au plus par planète, corps, robe et niveau tirés de la graine (`d24da46`, `24a53cc`), vivantes dans le monde ouvert (`cacd4fd`, `930443d`) ; `juge` jamais passé sur les troupeaux |
| 🟧 | Yeux crédibles : paupières, éclat de nuit, une orbite par œil | paupière ajustée au globe, commitée le 27/12 et vue de près dans le monde, de jour ; reste l'œil de près la nuit et les pupilles ([page](systemes/creatures-peau.md)), dir-creatures |
| 🟧 | Pattes traînées en vol, genoux sans à-coups | vol et pas vus sur planche ; nage refaite (`54a45aa`) ; foulée et cadence selon la masse (`4059ab7`), `juge` 4,5/10 : à reprendre ([page](systemes/creatures-pose-et-allures.md)) |
| ✅ | Animation de construction du corps | `creature/build/body_build.gd`, jouée dans la Trame (`trame_stage.gd`, `trame_breath.gd`), vue sur les captures |

## Retours de l'essai de Tom du 22 décembre au soir

Source : `docs/propositions/retours-tom-2212-soir.md`. Une ligne par retour.

| État | Retour | Où on en est |
|---|---|---|
| 🟧 | Trame : le squelette d'abord (queue, pattes, taille, bipède ou quadrupède) | taille, pattes, muscles et corpulence choisis pour de vrai, avec prix (`30d83ba`, `8f67580`) ; `juge` : à reprendre (5 à 6/10) ; queue (`b95a4b8`) et deux ou quatre pattes (`bbd2269`) codées, **sans bouton** (tri 27/12 : à lancer, dir-jeu, boutons de La Trame) |
| 🟧 | Trame : muscles et peau construits ensuite sur ce squelette | choix de chair à l'écran (`30d83ba`) ; `juge` 5/10, à reprendre ; image figée 0,3 à 0,5 s à la pose d'une chair ; non essayé à la main (tri 27/12 : à lancer, dir-jeu, boutons de La Trame) |
| ✅ | Trame : plus rien à travers le corps | repères du côté caché non dessinés (`c2e8c28`) ; branché, vu sur captures ; jamais essayé à la main |
| 🟧 | Trame : placer librement les yeux et la bouche | zones libres écrites en Rust (`bec0e20`, décision 101), œil posé juste (`07cf3a6`) ; l'écran n'offre toujours que les lignes à crans : `TrameSim.spots` et la visée manquent (tri 27/12 : à lancer, dir-jeu, boutons de La Trame) |
| 🟧 | Trame : couleur et personnalisation | six teintes, cinq motifs, duvet et iris, gardés avec la lignée (`efdd96c`, `12fde8a`) et jusque dans le monde ouvert ; `juge` : robe 6/10, à reprendre (tri 27/12 : fusion, peaux R2 et C5, dir-creatures) |
| 🟧 | Trame : éditeur jugé buggé | refait en quatre temps ; aucun défaut nommé confirmé ni rejoué à la main (tri 27/12 : doublon des lignes sur le squelette, la chair, les yeux et la bouche dans La Trame) |
| ✅ | Quadrupède trop rapide (13,8 m/s) | plafond à 9,5 m/s (`077582b`), dans la version jouable ; pas encore rejugé par Tom |
| 🟧 | On passe sous la montagne (joueur) | corrigé (`7b7a5eb`, `b49b103`) : 0 image sous le relief au banc ; né au-dessus de 140 m, le corps n'est plus enfoui (`37af205`) ; jamais vu sur une vraie pente |
| 🟧 | Les chasseurs passent sous la montagne | même correction, par les mêmes rayons du sol (`7b7a5eb`) ; jamais vu en jeu (tri 27/12 : attend une chasse sur forte pente, après la correction au-dessus de 140 m) |
| 🟧 | Collisions sur tout le décor (enjamber, monter, être arrêté) | ancienne rive : enjamber, monter, glisser (`379b76e`) ; monde ouvert : troncs (`e540260`) ; on y traverse encore le gîte et le bois mort : lot écrit, rangé, jamais compilé |
| 🟧 | Murs invisibles | plus d'arrêt sans objet sur 166 essais (`379b76e`) ; un seul arrêt sans objet nommé à la série suivante ; à confirmer à la main (tri 27/12 : attend que Tom joue) |
| ✅ | Pattes qui tressautent à l'arrêt | chaque patte se range une fois (`4c4f186`), dans la DLL et la version jouable ; aucun écart au repos, film regardé |
| 🟧 | Un son de pas à chaque tressautement | garde-fous (`27f13fd`), point de pose passé (`8c65620`), un `footfall` est un vrai pas et dit quelle patte (`footfall_leg`, à lire pendant le signal) ; le son ne s'en sert pas encore ; pas écouté (tri 27/12 : fusion, marche R6, dir-creatures) |
| ✅ | Sons de mouvement aigus et saturés | aigus et voix plafonnés, mesurés, pas du sable adoucis, clos (`a9d6059`) ; Tom valide de confiance (décision 167), sans avoir écouté |
| 🟧 | La caméra traverse le décor | terrain, pierres, gîte et troncs du monde ouvert (`113ae8b`, `e540260`) ; caméra dans le gîte reprise (`2e2e3ff`), **refusée** par le `juge` (5/10) ; herbe et fougères s'écartent (`b061b1d`, `d647948`) ; pied des gros troncs encore devant l'œil |
| 🟧 | Sortie de l'eau : une petite ombre et son sillage | vrai sillage en V, ombre floue et son branché (`22d0315`) ; `juge` 6,5/10, à corriger ; non jugé à la main (tri 27/12 : à lancer, dir-jeu, sillage à la sortie de l'eau) |
| ✅ | Effets d'objectif absents ou invisibles en « ultra » | profondeur de champ, halo, vignettage, grain, franges, flou de bougé, un réglage par effet (`b364bb9`, `46dd4f8`, `d8a6949`, `3d5e354`, `8cae61e`), nets en cas de danger (`febe358`) ; `juge` 8,5/10 |
| ✅ | Rendu réaliste : dresser depuis les fiches la liste fait / manquant, avec coût | liste dressée pour le monde ouvert (`760b455`, [fait / manquant](monde/rendu-realiste-fait-manquant.md)) ; la colonne « coût » y est vide, et la page date d'avant la pluie et l'air des pays |
| 🟧 | Monde trop vide : bêtes et choses à faire (première tranche) | monde ouvert : troupeaux paisibles et bêtes fortes (`cacd4fd`, `930443d`), avec un nom (`2e2e3ff`) ; toujours aucun geste envers elles ; [spec 041](specs/041-se-montrer.md), se montrer, écrite, aucun code |
| 🟧 | Monde trop vide : carcasse visible, nids, troupeau, volées, poissons, libellules | troupeaux en jeu dans le monde ouvert (`cacd4fd`) ; ni carcasse, ni nids, ni volées, ni poissons, ni libellules (tri 27/12 : à lancer, dir-monde, petite vie) |
| 🟧 | Monde trop vide : proies, happer en vol, découvertes, rivaux, congénère | règle de la chasse et de la morsure commitée (`5fefceb`, `c77257b`), pas appelée par le jeu ; congénère, rivaux et happer en vol : rien |
| 🟧 | Manger et boire à refaire | geste branché dans le monde ouvert (`6233fb3`), la bouche va à la surface de l'eau (`422a727`) ; second tour rangé ; pas rejoué par Tom |
| ✅ | Console inondée par l'herbe | lot annulé (`45d8812`) |
| ✅ | Écrire la console dans un fichier | `JOUER.cmd` écrit `out/console/` (`9faee4c`) |
| ✅ | Sauvegarde de la rive écrite très souvent | un contenu identique n'est plus récrit (`b7c980d`) |
| 🟧 | Objets non libérés à la fermeture | le nœud orphelin de la Strate est libéré (`b7c980d`) ; restent des objets du moteur à la fermeture, notés sans bloquer (`3a02c70`) (tri 27/12 : gelé, non bloquant) |
| 🟧 | D'abord finir la passe d'optimisation | nouvelle campagne ouverte par Tom (décisions 285 à 287), mesures de nouveau permises (286) ; en cours |

---

## Chantiers ouverts les 26 et 27 décembre

Le socle du monde ouvert (23 au 25 décembre), jamais inscrit ici avant, est compris. « Écrit » ou « rangé » veut dire hors de la branche : rien n'est acquis tant que ce n'est pas commité. Les lignes nées jusqu'au 31 décembre sont ajoutées à leur place.

### Vivre dans le monde ouvert

| État | Élément | Où on en est |
|---|---|---|
| ✅ | « Nouvelle lignée » mène au monde ouvert, avec le corps de La Trame | `a4d4de5` ; du menu au monde et retour, trois `reviewer` ; les réserves promises par La Trame n'y valent pas encore |
| ✅ | Faim, soif, nuit, gîte, mort et reprise | `6233fb3` ; `LIFE: PASS` ; une vie survit à un changement de planète (`d0cbaa7`) ; la mort par une bête et la manette pas essayées |
| ✅ | Menu de debug du monde ouvert (décision 140) | `24a53cc` à `ef4a31a`, `MONDE-OUVERT-DEBUG.cmd` ([page](systemes/debug-monde-ouvert.md)) |
| 🟧 | Voler et plonger | `3879639`, `MOVES: PASS` ; `juge` 5,5/10 ; noyade et repères repris (`174d5f1`) ; à bout de souffle, la créature monte encore ; suite rangée (`boire2`) |
| 🟧 | Premiers pas : une phrase, un repère | phrases et repères refaits (`174d5f1`), `MARK` et `DRINK` PASS, `juge` 6 à 8/10 ; défaut vu à la ronde : « Eau, 27 m » pendant qu'on nage dans un lac |
| ✅ | Collisions entre créatures (décision 203) | `5b5f3ad`, clos par `ddb7eaa` : charge, troupeau, vol et nage prouvés en jeu, `juge` 8/10, trois `reviewer`, ronde ; pattes, cous et queues se croisent encore |
| ✅ | Boire et vasques (décision 155) | `422a727`, planète version 8 ; image 7 à 8/10, `LIFE: PASS`, `DRINK: PASS`, dans la version jouable |
| 🟧 | Mordre, tuer, manger (spec 026, règles 18 à 40) | règles et réponses des bêtes commitées (`5fefceb`, `c77257b`), sons prêts (`db551fe`, `cf6f4aa`) ; **le pont manque, rien n'est jouable** ; à l'arrêt |
| 🟧 | Corps mort ([spec 034](specs/034-corps-mort.md)) | pose et chute dans le jeu (`166b747`, `12130e4`), appelées par personne : aucune bête ne meurt ; `juge` 3,5/10, le tronc ne repose pas au sol |
| 🟧 | Bestiaire ([spec 035](specs/035-bestiaire.md), décision 172) | règle (`5fefceb`), bête en 3D et silhouettes (`85e4404`, `fd92768`) commitées ; regard et écran rangés, jamais lancés ; rien dans le jeu |
| 🟧 | Menu de pause, signes avant une charge | pause faite (`2e2e3ff`) ; signes avant une charge écrits, rangés, pas commités |
| ⬜ | Couvée dans le monde ouvert | [spec 040](specs/040-couvee-du-monde-ouvert.md) écrite, aucun code de la scène ; la règle des petits est commitée (`5f5c3c9`, [page](systemes/portees.md)) ; à l'arrêt |
| ✅ | Naître au-dessus de 140 m d'altitude | `37af205` : prouvé sans fenêtre de -70 à 300 m, joueur et bête ; dans la version jouable ; jamais vu en jeu sur une montagne |
| ✅ | Page de lignée ([spec 039](specs/039-page-de-lignee.md)) | `7250e4d`, `ab9e335` ; douze cas sans fenêtre, `juge` 7/10 ; durée des images pas prouvée |
| ✅ | Un nom pour chaque espèce (décision 255) | `2e2e3ff`, tiré de la graine ; deux essais Rust ; le nôtre aussi, tant que le joueur ne le choisit pas |
| ✅ | Bêtes qui tournent sur place, groupes qui disparaissent près de l'eau (248, 270) | `63e30aa`, `32b0dfd` ; essais Rust, dans la version jouable ; pas regardés en jeu |
| ⬜ | Une eau à portée de chaque naissance | par calcul, une minute perdue tue à 3 à 5 naissances sur 250 (`f60f71f`) ; premier lot à reprendre par `dir-jeu`, aucun code |
| ⬜ | Le gîte grandit avec le corps ([spec 043](specs/043-le-gite-grandit.md)) | spec seule (`cb8d741`) ; au-delà de 186 kg le corps dépasse du toit |
| ⬜ | Pièces rares tirées à la couvée (décision 221, [pièces et traits](specs/pieces-et-traits.md)) | règle écrite (`f85b493`, `b498179`), aucun code ; attend la couvée |

### Écosystème branché au jeu (décisions 168 et 173 à 184)

| État | Étape | Où on en est |
|---|---|---|
| ✅ | E7-1c, une partie garde ses espèces | `998869f`, dans la version jouable ; `SPECIES KEPT: PASS` dans le vrai monde, trois relectures ; pas prouvé : la planète suivante, une lignée rouverte en fenêtre |
| 🟧 | E7-1a, le pays simulé à terre | commité (`37d7c7c`) : essais verts à 18 kg, 57 naissances sur 60 où le pays bouge ; à 2,7 kg la règle de l'herbe tombe (851 provinces sur 1 112) ; **rien ne l'appelle** |
| ✅ | L'horloge du pays, sortie de la vie du joueur | `18f9ebc` : heure, jour et plantes sont au pays ; nuit dormie jusqu'à huit fois plus vite ; relue ; 33 à 37 ms par image en dormant, machine chargée ; le parcours automatique ne la joue pas |
| ⬜ | E7-1b, brancher le pays | pas commencé ; ses deux préalables sont commités ; à l'arrêt |
| ⬜ | E7-3b, E7-2, E7-4, E7-5 : mémoire du pays, prédation, dérive, espèces nouvelles | plan seulement (spec 018, section 5 bis) ; la dérive attend `species_kin` (tri 27/12 : attend les deuxième et troisième vagues (P16)) |

### Le monde

| État | Élément | Où on en est |
|---|---|---|
| 🟧 | Nuit ([spec 037](specs/037-nuit-du-monde-ouvert.md)) | étapes 1 et 2, sol lisible sans lune, lacs de nuit, mer (`d213e31`, `b061b1d`, `98ccc7f`, `7a542a1`), `juge` 7,5 à 8/10, dans la version jouable ; reste l'étape des étoiles |
| ✅ | Vue sous l'eau, grains en suspension | `a815932`, `0bbdeef`, `e240a4b` ; `juge` 8/10, accepté ; restent l'herbe de prairie au fond des lacs et l'interface presque illisible en mer |
| ✅ | Reflet des lacs | `493ebfd` ; `juge` 7,5/10, contre 4 avant ; éclats blancs près des bois, bords en escalier la nuit |
| 🟧 | Eau touchée ([spec 032](specs/032-eau-qui-reagit.md)) | sillage, gouttes, ronds et sons (`ff408bd`), grandes chutes (`d647948`, `juge` 8/10) ; jamais vus : troupeau dans l'eau, mer agitée ; gerbe rangée |
| 🟧 | Nuages qui avancent ([spec 036](specs/036-nuages-qui-avancent.md)) | mouvement commité mais **éteint par défaut** (`d647948`, `--clouds=move`) : dans le jeu, ils sont immobiles |
| ✅ | Traces de pas des petits corps et sur le sable sec | `740aa03`, `ae45a4a`, vues en jeu ; `juge` pas passé ; à 4 kg, rien de visible sur le sable sec |
| 🟧 | Herbe et sols par pays | `1451d77`, `ac50701`, `2498bce` ; sols jugés 5/10 le 25/12, pas rejugés ; galets au ras du sol corrigés (`6cd051e`), herbe près de l'œil 8,5/10 (`d647948`) |
| ✅ | Fond des lacs et des vasques, galets, boue (lot 2) | `6cd051e`, dans la version jouable ; essais du pont, `SOIL: PASS` ; algues jamais vues sur une vraie plage |
| 🟧 | Météo du monde ouvert ([spec 028](specs/028-meteo-du-monde-ouvert.md)) | règle, pont et pluie visible commités (`e070ebb`, `76091a8`, `c2010e0`), flaques 8/10 ; restent la neige, l'orage et le corps mouillé (étapes 3 à 5) ; averse de jour avec la vraie météo pas vue |
| ✅ | Un air par pays (décision 271) | `573346f`, `juge` : matins 8, midis 8 ; brume du matin pas vue avec la vraie météo ([page](systemes/air-des-pays.md)) |
| ✅ | Mer jusqu'à l'horizon et terres lointaines | `d647948`, `7a542a1`, `OPEN SEA: PASS`, `juge` 8/10 ; terres sans relief |
| ⬜ | Lieux remarquables ([spec 042](specs/042-lieux-remarquables.md), décisions 222 à 226) | spec écrite (`77f8ddc`) ; ruines R1 et petits objets rangés, jamais vus en jeu |

### Les créatures

| État | Élément | Où on en est |
|---|---|---|
| ✅ | Joueur et bêtes posés par le pont Rust (K3) | `f57956f`, dans la version jouable ; même pose que l'ancien moteur à 3 mm près ; pas vu : un corps retenu contre un arbre en pente |
| 🟧 | Sept arthropodes de 1 à 50 kg (décisions 200 et 202) | codés (`b4bd7f7`), masses corrigées et **sortis du tirage** (`1cee20d`) : le `juge` refuse les sept ; retour un par un (tri 27/12 : en cours, lot 2 de dir-creatures) |
| 🟧 | Cuirasse et matière (R4), pièces d'arthropode (R11) | R4 commité (`21e2feb`), `juge` 5/10 ; R11 écrit (`arthropodes.patch`), rangé |
| 🟧 | Têtes (D2) | `f373f62`, dans la version jouable ; `juge` 5/10 : ni oreilles, ni cornes (lot rangé, jamais compilé) |
| 🟧 | Pattes avant du joueur (R7) | rangées, pas commitées (`hanche/en-cours.patch`) |
| 🟧 | Marche (R6) : cuisse, foulée, cadence | `4059ab7`, dans la version jouable ; `juge` 4,5/10, à reprendre ; pas vue en mouvement dans le jeu |
| 🟧 | Peaux qui font jouet (décisions 186 et 207) | matières et organes (`21e2feb`), pelage (`c94f7d1`), robes moins noires (`0d6c9f6`) dans la version jouable ; `juge` 5 ; 6 ; 6,5/10 : pièces d'une autre couleur que le corps, couture à la hanche ; robe commune rangée |
| 🟧 | Douze plans de corps de plus (décision 209) | dix rendus sur douze, pas commités ; chacun naît **fermé au tirage**, ouvert après un regard (tri 27/12 : en cours, lot 2 de dir-creatures) |
| 🟧 | Reprise de toutes les bêtes : faune, corps du joueur, bête du film (décisions 293 et 294) | cinq études et l'ordre de travail (`38002a8`), fiches corrigées (`8a02f52`) ; aucun code commité ; cible « presque connu » à confirmer par Tom sur image |

### Les sons

Personne n'a écouté ces lots : tout est mesuré. Tom les valide de confiance (décision 167) et corrigera en jouant.

| État | Élément | Où on en est |
|---|---|---|
| ✅ | Pas des troupeaux | `60a5e92`, preuve `3162a4d` ; la fuite boite, à cause de la foulée (R6) |
| ✅ | Niveaux d'une scène à l'autre ([spec 030](specs/030-niveaux-d-une-scene-a-l-autre.md)) | `6485165`, mesurés dans le vrai jeu ; l'écart entre musique et eau n'est pas mesuré |
| 🟧 | La planète s'entend ([spec 033](specs/033-la-planete-s-entend.md)) | `3199553`, branchée sur « Où naître ? » ; jamais essayée avec l'image (tri 27/12 : attend une séance d'images déjà prévue) |
| ✅ | Archet de la musique | `94d1357` : seconde attaque, ré 3 remis à sa note |
| 🟧 | Sons de la première vague de gameplay | morsure, bête mordue, silence du danger, sommeil dehors : commités, **pas appelés par le jeu** ; petits, se montrer, gestes avant la charge : rangés |
| ✅ | Grandes chutes dans l'eau, pluie qui couvre les pas | `5dc8321`, `adf5ac4`, joués dans le jeu ; `juge` 7 et 8/10 sur mesures ; jamais écoutés |
| ⬜ | Reprise complète des sons | décision de Tom (31/12, `90cb98a`) : quand tout le jeu aura ses sons ; d'ici là, rien n'est retouché |

### La technique

| État | Élément | Où on en est |
|---|---|---|
| ✅ | File des compilations (décision 205), ronde devant tout | `92768de`, `6818e44` ; 3 min d'attente en moyenne, contre 31 au pire avant |
| ✅ | Garde du disque, une copie par lot assemblé | `5f04327` : plus de compilation sous 80 Go ; copies au-dessus de la limite à 1 h 25 |
| 🟧 | Image bloquée 1 à 6 s en course (décision 206) | cause trouvée (`8ab1f7f`), réglage `134f84e` dans la version jouable : 7 gels en 302 s sans lui, aucun en 438 s avec ; deux arrêts de 26 et 44 s inexpliqués (tri 27/12 : attend que les deux longs arrêts se reproduisent) |
| 🟧 | Une seule fenêtre depuis l'erreur du pilote du 26/12 à 22 h 04 | alerte toujours posée, seul Tom la lève ; mesures de nouveau permises par lui (décision 286) ; gels du PC non expliqués, pilote à réinstaller |
| ✅ | Fichiers `.uid` suivis | `21172d8`, `3e23dc5` ; `uid.sh` les écrit (`ffbd4eb`) |
| ✅ | Outils de tournage et de contrôle ([spec 031](specs/031-outils-de-tournage.md)) | `1923a4c`, `19295a9` ; `vue.sh` et `tour.sh` compressent leurs images (`5907195`, pas essayé en fenêtre) ; quelques options pas essayées en fenêtre |
| ✅ | La ronde joue le monde ouvert | `dd6bd08` : nage, plongée, recentrage, nuit ; ne joue ni le sommeil, ni l'aube, ni une chasse |
| ✅ | Banc du monde ouvert | `scripts/perf-open.sh` (`2527158`, `29acf62`) : toundra, prairie, forêt, à l'arrêt, en course, par famille |
| 🟧 | Tests longs, deux fois par jour | `f024769` ; dernier passage 40 sur 49, trois échecs corrigés (`f60f71f`, `32b0dfd`), suite pas rejouée |
| ✅ | Relecture des textes du jeu (décision 289) | `scripts/textes.py` et page privée (`eb4218f`, [page](technique/textes.md)) ; douze lignes reprises (`9790c3e`) ; la relecture de Tom reste à faire |
| ⬜ | Film : garder ou non l'essai HEVC | film clos et accepté ; `out/studio/film` supprimé sur ordre de Tom (`5519204`), la question est sans doute sans objet |

### Avant l'export Steam

| État | Élément | Où on en est |
|---|---|---|
| ⬜ | 184 divisions d'entiers sur des fils de travail | **pas essayé** : d'après le code de Godot 4.8, une division de deux entiers, même typés, passe par le chemin qui ferme le jeu, mais seulement dans un jeu exporté. À essayer sur un export, puis à corriger. Liste : `bash scripts/verif-fils.sh --notes` ; [page](technique/gdscript-et-fils.md) |
| ✅ | 55 appels indirects que le contrôle des fils ne suit pas | relus le 01/01/2027 par `dir-son` (son) et `dir-technique` (le reste) ; `bash scripts/verif-fils.sh --notes` les nomme |
| ✅ | Plus aucun calcul sans type sur un fil | zéro depuis `d3d1ef0a` ; contrôle strict à chaque vérification de commit |

### L'organisation

| État | Élément | Où on en est |
|---|---|---|
| ✅ | Dix agents par direction, un lot assemblé, une seule séance d'images (décision 208) | appliqué le 27/12 ; pendant la campagne d'optimisation, deux agents par direction |
| ✅ | Le `juge` sur les images déjà prises, six nouveautés par séance, un `reviewer` par lot (décision 210) | en service ; provisoire |

### Parties entre amis (décisions 211 à 213)

Mené par le producteur seul. Deux à quatre amis, l'un héberge, aucun serveur en ligne. [Spec 038](specs/038-parties-entre-amis.md), [page](systemes/parties-entre-amis.md).

| État | Étape | Où on en est |
|---|---|---|
| 🟧 | M1 à M3 : lien, processus séparés, rencontre | `9a686f3`, `NET-AMIS: PASS` à trois processus ; rien à l'écran, jamais essayé entre deux machines ; à l'arrêt |
| 🟧 | M4 : le corps d'un ami dans le monde ouvert | commité côté Rust (`52df7cc`) et Godot (`532c3cb`), `NET-AMIS-GODOT: PASS` sur une doublure ; **`open_world.gd` ne l'appelle pas**, rien vu à l'écran ; à l'arrêt |
| ⬜ | M5 : « Héberger, Rejoindre » | à faire (tri 27/12 : attend M4) |
| ⬜ | M6 : la cellule à deux | attend une demande de Tom (tri 27/12 : gelé, cellule fermée) |
| ⬜ | M7 : Steam | [ADR 0003](adr/0003-gpl-et-steamworks.md) validé (`36c64bf`) ; oui de Tom attendu pour télécharger `steamworks`, compte et contrat de Valve chez lui ; avis juridique avant la vente |

### Proposition de gameplay

[gameplay-complet.md](propositions/gameplay-complet.md) (`bc32ab6`). **Rien n'y est une règle tant que Tom n'a pas répondu.**

| État | Élément | Où on en est |
|---|---|---|
| ⬜ | Dix choix de Tom | en attente ; seul le choix 1 (mourir coûte) touche la première vague (tri 27/12 : attend Tom) |
| 🟧 | Première vague : mon corps change et j'ai des gestes | règles commitées (perception, morsure, bestiaire, portées), page de lignée, pause et horloge branchées ; gestes et couvée pas dans le jeu ; à l'arrêt |
| ⬜ | Deuxième vague : le pays vit et se souvient | ne s'ouvre pas avant que Tom ait joué la première (tri 27/12 : attend que Tom joue la première vague (P16)) |
| ⬜ | Troisième vague : les formes divergent, et ça finit | plus tard (tri 27/12 : attend la deuxième vague (P16)) |

---

## Annulées

| État | Origine | Élément | Preuve ou raison |
|---|---|---|---|
| ❌ | 1.1 | C9 Bactéries grignoteuses | aucun code — annulé le 22 déc. : détail, la cellule a assez de dangers |
| ❌ | 1.1 | C11 Biofilm selon la salinité | aucun code — annulé le 22 déc. : détail peu visible |
| ❌ | 1.1 | C18 Éclats colonisés | aucun code — annulé le 22 déc. : détail peu visible |
| ❌ | 1.2 | P18 Tessons au sol | cailloux oui, pas de tessons — annulé le 22 déc. : regroupé dans les ruines |
| ❌ | 1.2 | P19 Bouteille irisée | aucun code — annulé le 22 déc. : regroupé dans les ruines |
| ❌ | 1.3 | Collemboles, tardigrades | aucun code — annulé le 22 déc. : détail invisible à l'échelle jouée |
| ❌ | 1.4 | L7 Gel, contamination, vortex | aucun code — annulé le 22 déc. : trop vague, couvert par la météo et les dangers |
| ❌ | 1.4 | L8 Édifices de sédiments des parties | aucun code (la carotte de la Strate est un écran) — annulé le 22 déc. : l'écran de la Strate suffit |
| ❌ | 1.4 | L12 Boue qui colle, toilettage | saleté fixe dans `skin.gdshader`, aucune règle — annulé le 22 déc. : corvée sans plaisir |
| ❌ | 1.4 | L16 Lianes-cordes | aucun code — annulé le 22 déc. : gadget |
| ❌ | 1.5 | Doublons entre fichiers | une version suffit |
| ❌ | 1.5 | Acier, tours, lampe, satellite | non crédibles 4 000 ans |
| ❌ | 1.5 | Virus visibles, nectar bactérien | scientifiquement faux |
| ❌ | 1.5 | Fluides, verre réfractant, incendies, hordes | trop coûteux |
| ❌ | 1.5 | Carcasses et mouches | trop macabre |
| ❌ | 1.5 | Objets dorés ou orange | couleurs réservées |
| ❌ | 1.5 | Gravures-indices, jungle réactive | proche d'autres jeux |
| ❌ | 1.5 | Micro-effets de menu | hors sobriété |
| ❌ | 1.5 | Céramique, faïence, grès | aucun code — annulé le 22 déc. : regroupé dans les ruines |
| ❌ | 1.5 | Or, bronze, cuivre | aucun code — annulé le 22 déc. : regroupé dans les ruines |
| ❌ | 1.5 | Charbon et suie | aucun code (hors parure « suie ») — annulé le 22 déc. : regroupé dans les ruines |
| ❌ | 1.5 | Aluminium, plastiques enfouis, fonte | aucun code au paysage — annulé le 22 déc. : regroupé dans les ruines |
| ❌ | 2.2 | Créature entièrement physique | chutes, coût, licence |
| ❌ | 2.3 | Portage en Rust ou précalcul à la naissance | aucun code — annulé le 22 déc. : inutile, la voix marche en jeu |
| ❌ | 2.3 | Vocodeurs, RAVE, granulaire | licence, données, coût |
| ❌ | 2.5 | 9 Nuages volumétriques de smdexw | non essayé (nuages maison précalculés) — annulé le 22 déc. : nos nuages suffisent |
| ❌ | 2.5 | 10 Essai XeGTAO | aucun code — annulé le 22 déc. : remplacé par l'occlusion de Godot 4.8 |
| ❌ | 2.7 | Colonisation de l'espace pour les feuillus | aucun code — annulé le 22 déc. : les arbres actuels suffisent |
| ❌ | 2.7 | L-systèmes | aucun code — annulé le 22 déc. : les arbres actuels suffisent |
| ❌ | 2.7 | Terrain3D, MTerrain | terrain déjà calculé |
| ❌ | 2.7 | Eau peu profonde partout | coût, non déterministe |
| ❌ | 2.8 | 5 Tige à graines à plier | aucun code — annulé le 22 déc. : gadget |
| ❌ | 2.8 | 13 Bois flottant-radeau | aucun code — annulé le 22 déc. : gadget |
| ❌ | 2.8 | 14 Feuille-radeau | aucun code — annulé le 22 déc. : gadget |
| ❌ | 2.8 | 20 Écorce à arracher | aucun code — annulé le 22 déc. : gadget |
| ❌ | 2.8 | 24 Branche-catapulte | aucun code — annulé le 22 déc. : gadget |
| ❌ | 2.8 | 26 Vestige à traîner | aucun code — annulé le 22 déc. : gadget |
| ❌ | 2.8 | 28 Éboulis déclenché | aucun code — annulé le 22 déc. : doublon de L17 |
| ❌ | 2.8 | 30 Marque de territoire | aucun code — annulé le 22 déc. : sans objet en solo |
| ❌ | 2.9 | 8 Creuser et bâtir | aucun code — annulé le 22 déc. : creuser est suivi ailleurs ; bâtir attend les âges suivants |
| ❌ | 4.4 | Le muscle s'adapte à l'usage | aucun code — annulé le 22 déc. : la lignée change par la couvée, pas par l'usage |
| ❌ | 4.4 | 10 Fil et toile (monde procédural n° 25) | aucun code — annulé le 22 déc. : gadget |
| ❌ | 4.4 | 14 Colonie attelée | aucun code — annulé le 22 déc. : trop loin du reste du corps |
| ❌ | 4.4 | 15 Corps de pression | aucun code — annulé le 22 déc. : sans objet tant que les abysses ne se jouent pas |
| ❌ | 4.5 | Vraie Terre de l'an 6200 (déc. 13) | remplacée le 23 déc. par une planète générée en entier (décision 120) |
| ❌ | 7 | Outil 3D « bob » | non installé (exécutable Linux seul) — annulé le 22 déc. : irréalisable ici (exécutable Linux seul) |

Voir [ETAT.md](ETAT.md) pour la vue d'ensemble et [ROADMAP.md](ROADMAP.md) pour les jalons.
