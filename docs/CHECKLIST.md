# Checklist des recherches et des idées

**Mise à jour le 27 décembre 2026 à 3 h**, au commit `1d978f9`, après le tri des lignes ouvertes. Le relevé qui le précède, à 2 h 25, était au commit `c427ee4`. Le relevé complet d'avant datait du 23 décembre (`ee41f09`) : le 25, une seule ligne avait bougé (`4bc5df3`). Celui de cette nuit couvre donc aussi le monde ouvert, né entre les deux. Cinq directions commitent en continu : revérifier une ligne avant de s'y fier.

Établie en lisant l'historique, le code et les tableaux du [studio](studio/README.md). Ni Godot ni cargo n'ont été lancés : ✅ veut dire « commité et branché », pas « rejoué ». Une ligne dit quand la preuve manque. Une ligne du 23 décembre qu'aucun changement ne touchait n'a pas été relue. L'[état du jeu](ETAT.md) et le [reste à faire par direction](studio/reste-a-faire.md) ont été refaits la même nuit.

**Version jouable** (`JOUER.cmd`) : `4ad71df`, ronde du 27/12 à 2 h 13, tout PASS. Dernière partie de Tom : le 26/12 à 11 h 45, sur `1e15c7d`. Tout ce qui est venu après n'a été joué par personne.

## Légende

- ✅ utilisé et fini (dans le code, et visible ou vérifiable dans le jeu ou une scène)
- 🟧 commencé ou à moitié (démonstration seule, partiel, ou pas relié au jeu)
- ⬜ pas encore utilisé (document seulement)
- ❌ écarté

« Le jeu » = `scenes/game.tscn` (menu, globe, ouverture, cellule, La Trame), puis le monde ouvert (`godot/world/`) depuis `a4d4de5`. « La rive » = `godot/shore/`, l'ancienne scène de la créature : encore au menu sous « Ancienne rive », appelée à disparaître (décisions 140 et 150). Une ligne ✅ prouvée sur la rive seule ne dit rien du monde ouvert. Chemins : `godot/` et `crates/` sont omis quand le nom suffit.

## Synthèse

Nombre de lignes, recompté le 27 décembre à 3 h. Le tableau des fichiers 01 à 38 n'est pas compté. Un sujet peut être suivi à deux endroits : une ligne d'origine et un chantier.

| Section | ✅ | 🟧 | ⬜ | ❌ | Total |
|---|---|---|---|---|---|
| 1. Sélection des idées | 28 | 39 | 8 | 0 | 75 |
| 2. Études | 34 | 41 | 5 | 0 | 80 |
| 3. Audits | 11 | 12 | 0 | 0 | 23 |
| 4. Propositions | 43 | 48 | 38 | 0 | 129 |
| 5. Specs | 27 | 11 | 2 | 0 | 40 |
| 6. Décisions | 9 | 7 | 0 | 0 | 16 |
| 7. Demandes de Tom | 7 | 11 | 0 | 0 | 18 |
| Ajouts de Tom du 22 décembre | 3 | 7 | 0 | 0 | 10 |
| Retours de l'essai du 22 au soir | 8 | 18 | 1 | 0 | 27 |
| Chantiers des 26 et 27 décembre | 18 | 28 | 12 | 0 | 58 |
| **Total à suivre** | **188** | **222** | **66** | **0** | **476** |
| Optimisation, reportée | 0 | 6 | 2 | 0 | 8 |
| Annulées | 0 | 0 | 0 | 46 | 46 |
| **Toutes les lignes** | **188** | **228** | **68** | **46** | **530** |

## Tri du 27 décembre, 3 h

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

**À trancher par Tom** : la contradiction entre les décisions 33 et 42, qui gèle les 72 déblocages.

## Les éléments ⬜ ou 🟧 qui rapporteraient le plus

1. **Que Tom joue** : la version `4ad71df` porte tout le travail du 26 et de la nuit, personne ne l'a jouée. Ses dix réponses de gameplay ouvrent la suite.
2. **Boire seulement où l'on voit de l'eau** : défaut joué par Tom, encore dans le jeu livré. Règle, vasques et repère sont écrits ; restent les preuves et le commit commun.
3. **Mordre, tuer, manger** : aucun geste envers les bêtes aujourd'hui. Règle et corps mort écrits, à assembler.
4. **La couvée dans le monde ouvert** : après La Trame, le corps ne change plus. C'est le cœur du genre.
5. **Le pays vivant** : `eco_sim` n'est relié à rien. Sortir l'horloge de la vie du joueur, puis E7-1a et E7-1b.
6. **Corps crédibles** : peaux, têtes (D2), pattes avant (R7), marche (R6). Tom, le 26/12 : « assemblage de pièces, pas une vraie bête ».
7. **Naître en altitude** : au-dessus de 140 m, le corps est enfoui. Correction en cours.
8. **Trente images par seconde** : 29 en toundra à la dernière mesure. L'herbe triée (spec 029) attend ses mesures, donc Tom.
9. **Pause, signes avant une charge, messages** : une mort sans signe est injuste. Écrits ou prêts à écrire.
10. **La Trame** : boutons de la queue et des appuis, places libres des yeux et de la bouche ; le Rust est là.
11. **Rivières et météo du monde ouvert** : la carte et la règle existent, rien ne se voit.
12. **Écouter** : aucun son n'a été entendu en jeu depuis la refonte ; extraits dans `out/studio/son/`.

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
| 🟧 | P5 Sol sec, mouillé, boueux | `terrain.gdshader`, `weather.gdshaderinc` (27/12, relevé de `dir-monde` : vrai sur l'ancienne rive ou dans le paysage seulement, pas dans le monde ouvert ; voir [fait / manquant](monde/rendu-realiste-fait-manquant.md)) |
| 🟧 | P6 Pluie et pas dans l'eau | `landscape/splash.gd`, ondes (`trail.gd`), son de pas dans l'eau (`shore_stage.gd` `_carry`) (27/12, relevé de `dir-monde` : vrai sur l'ancienne rive ou dans le paysage seulement, pas dans le monde ouvert ; voir [fait / manquant](monde/rendu-realiste-fait-manquant.md)) |
| 🟧 | P7 Ombres de nuages | `cloud_light.gdshaderinc`, inclus dans les matières du paysage (27/12, relevé de `dir-monde` : vrai sur l'ancienne rive ou dans le paysage seulement, pas dans le monde ouvert ; voir [fait / manquant](monde/rendu-realiste-fait-manquant.md)) |
| ✅ | P8 Feuilles translucides (feuille vive à contre-jour) | `leaf_light.gdshaderinc` |
| ✅ | P9 Ciel et heure dorée | `sky.gdshader`, `glsl_clouds.gd` |
| ✅ | P10 Nuit étoilée et Voie lactée (ciel unique, audit monde n° 10) | rive (`landscape/shaders/sky.gdshader`, `shore/night_sky.gd`) ; monde ouvert : lune à phases et étoiles (`d213e31`, `b061b1d`), suite en fin de fichier ; aurore et étoiles filantes sur la rive seulement |
| 🟧 | P11 Lumière du vivant | lueurs sur la rive : yeux de la chasseuse (`shore_shine.gd`), peau du chapelet (`skin_presets.gd`) ; aucune plante ni animalcule lumineux (tri 27/12 : à lancer, dir-monde, petite vie) |
| ✅ | P12 Végétation qui plie | `grass.gdshader` (`crush`), `foliage.gdshader` |
| 🟧 | P13 Sillons et empreintes (trame et empreintes, audit monde n° 12) | un seul moteur de traces (`landscape/traces.gd`) ; vraie forme du pied, profondeur selon le poids, seize sols et plus, branché dans le monde ouvert (`49d2abd`, `7da8db9`, `b56f286`) ; galets et roche peu lisibles, nuit et neige du monde ouvert jamais vues ([page](systemes/empreintes.md)) (tri 27/12 : fusion, lot 3, dir-monde) |
| ✅ | P14 Pas selon le sol | herbe, boue, neige, eau (`shore_stage.gd` `_on_step`, `world_ambience.gd` `footstep`) |
| 🟧 | P15 Silence qui trahit | la faune et la vie de fond se taisent sous tension, sur l'ancienne rive seulement (`world_ambience.gd` `_update_life`) ; jamais écouté (tri 27/12 : à lancer, dir-son, silence et musique de danger) |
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
| 🟧 | Sons fins selon la taille | pas selon le sol et la masse, galets compris (`e018438`), pas des troupeaux (`60a5e92`) ; jamais écoutés (tri 27/12 : à lancer, dir-son, bruits fins selon la taille) |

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
| 🟧 | L15 Brume basse et vapeur | `mist.gdshader` ; vapeur de source écrite pour l'ancienne rive (`features.gd`, `_steam`) ; rien dans le monde ouvert (tri 27/12 : attend la météo (P13), les sources chaudes (P14)) |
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
| ✅ | Branchée sur la créature qui marche | cris de la joueuse et de la chasseuse sur l'ancienne rive (`creature.gd` `cry`, touche V), voix des troupeaux dans le monde ouvert (`abd0da1`, `e0ee956`) ; dans le monde ouvert, « Crier » ne fait rien |

### 2.4 Passes de rendu retenues (§2.2)

| État | Passe | Preuve |
|---|---|---|
| ✅ | 1 Tramage temporel | `tone.gdshaderinc` |
| ✅ | 2 Teintes par touffes et zones | `ground.gdshaderinc`, `grass.gdshader` |
| ✅ | 3 Occlusion analytique sous la créature | `terrain.gdshader` l. 204 |
| 🟧 | 4 Vraies matières de créature avec LOD (audit monde n° 4) | `living_skin.gd` sur tout corps ; niveaux de détail du maillage, branchés dans le monde ouvert (`fbfd1d1`, `b23fbdf`), gain non mesuré ; les peaux « font jouet » (décision 186) (tri 27/12 : fusion, lot 1, dir-creatures) |
| 🟧 | 5 Brume structurée | `mist.gdshader` (27/12, relevé de `dir-monde` : vrai sur l'ancienne rive ou dans le paysage seulement, pas dans le monde ouvert ; voir [fait / manquant](monde/rendu-realiste-fait-manquant.md)) |
| 🟧 | 7 Transmittance et peau mouillée (P25, peau qui sèche) | `skin.gdshader`, `creature.gd` : mouillée par la pluie et la nage, sèche du dos au ventre ; fait et vu sur planche, stade à moitié sec peu lisible, non essayé en jeu (tri 27/12 : fusion, lot 1, dir-creatures) |
| 🟧 | 8 Absorption cumulée entre corps | alpha prémultiplié dans `cell.gdshader`, pas d'absorption vraie (tri 27/12 : gelé, cellule fermée) |
| ⬜ | 9 Réfraction du fond par les cellules | aucune lecture d'écran dans `cell.gdshader` (tri 27/12 : gelé, cellule fermée) |
| ⬜ | 10 Débandage et anisotrope | filtrage anisotrope demandé par les shaders du paysage ; le débandage manque (tri 27/12 : fusion, lot 3, dir-monde) |
| ✅ | 11 Discipline de l'éclat et de la lentille | `landscape_proof.gd` (seuil 1, bloom 0) |

### 2.5 Veille textures et éclairage : les 10 ajouts

| État | Ajout | Preuve |
|---|---|---|
| ✅ | 2 Macro-variation à trois échelles | sol : teinte, clarté et rugosité à 2, 20 et 200 m (`terrain.gdshader`, `macro_tint`, `macro_rough`) ; teinte appliquée après le mélange, roche du terrain comprise, monde ouvert aussi (`terrain_body.gdshaderinc`) ; les rochers posés de l'ancienne rive ne l'ont pas ; établi par le code, pas jugé en image |
| 🟧 | 3 Kit de matériaux par biome | monde ouvert : un sol par pays (`ac50701`, `2498bce`), dix-huit types de sol (`world/soil.gd`) ; `juge` 5/10 le 25/12, retouché, pas rejugé ; maquis, glace, forêt humide et volcan jamais vus (tri 27/12 : à lancer, dir-monde, sols et touffes) |
| 🟧 | 4 Mouillé et flaques, un seul include | deux includes (`weather/common`, `landscape/weather`) ; la créature lit la météo de la scène (`creature.gd` `_weather_step`) mais avec son propre shader (tri 27/12 : attend la météo (P13)) |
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
| 🟧 | 6 Hautes herbes pour se cacher | branché sur l'ancienne rive : `ShoreSim.look` à chaque pas (`8c65620`), non essayé à la main ; dans le monde ouvert, se tapir ne cache pas (correctif écrit, pas commité) (tri 27/12 : fusion, lot 2, dir-jeu) |
| ⬜ | 7 Sous-bois réservé aux petits | aucun code (tri 27/12 : attend la troisième vague) |
| 🟧 | 9 Terrier | gîte de rochers ; mottes à creuser à côté (`shore_mounds.gd`), pas de terrier (tri 27/12 : attend la troisième vague) |
| 🟧 | 10 Nid | règle et repas d'œufs prêts, mais `game/trame_passage.gd` envoie une liste de nids vide ; aucun nid à l'image (tri 27/12 : attend la couvée (P7 et P8)) |
| 🟧 | 12 Gué | la profondeur décide qui passe (`landscape_stage.gd` `depth_at`) ; aucun gué garanti (tri 27/12 : attend les rivières (P14)) |
| 🟧 | 15 Boire | marche sur la rive et aux lacs, mais Tom a bu sur un lit de rivière à sec le 26/12 : le jeu livré le permet encore ; vasques et règle « seulement où l'on voit de l'eau » (décision 155) écrites, pas commitées (tri 27/12 : fusion, « boire », dir-jeu) |
| 🟧 | 16 Boue | son de pas dans la boue près de l'eau ; aucune règle (tri 27/12 : fusion, lot 2, dir-monde) |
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
| 🟧 | 7 Eaux dormantes | lacs du monde ouvert (`d7f66fd`), reflet 7,5/10 (`493ebfd`) ; ni bande mouillée, ni sable de rive ; vasques acceptées en image, pas commitées (tri 27/12 : fusion, lot 2, dir-monde) |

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
| 🟧 | 5 Pluie fine | `rain.gdshader` 2 mm (27/12, relevé de `dir-monde` : vrai sur l'ancienne rive ou dans le paysage seulement, pas dans le monde ouvert ; voir [fait / manquant](monde/rendu-realiste-fait-manquant.md)) |
| 🟧 | 6 Neige en relief | surface déplacée et congères (`godot/snow/`) (27/12, relevé de `dir-monde` : vrai sur l'ancienne rive ou dans le paysage seulement, pas dans le monde ouvert ; voir [fait / manquant](monde/rendu-realiste-fait-manquant.md)) |
| ✅ | 7 Mousse sur trois axes | `solid.gdshader` |
| ✅ | 8 Vraie rive | `water.gdshader` `edge` 0,12 |
| 🟧 | 9 Nuit qui reste la nuit | rive : lune et liseré ; monde ouvert : nuages éteints avec le soleil, crépuscule continu (`d213e31`, `89cb78c`, `juge` 7,5/10) ; sous les arbres, pleine nuit plus claire que le crépuscule (tri 27/12 : fusion, lot 2, dir-monde) |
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
| 🟧 | Découvertes (mise au point sur une espèce) | aucun code de découverte ; dans le monde ouvert, ce sera le bestiaire (spec 035), codé dans la copie du lot 1 de `dir-jeu`, pas commité (tri 27/12 : fusion, page de lignée et bestiaire, dir-jeu) |
| 🟧 | Règles de justice (1,5 s, répit) (tout s'annonce, règle des deux) | répit ; la chasseuse s'annonce puis avertit (`shore_senses.gd`), refus de manger dits ; en cellule, seule la raison du refus ; non rejoué à la main (tri 27/12 : à lancer, dir-jeu, signes avant une charge) |
| ✅ | La mort coûte ce qui n'est pas transmis (déc. 3 et 20) | `lineage_tier` |
| ✅ | Première mort offerte | `Shore::spare` (`shore.rs`), testé |
| 🟧 | Courbe des vingt premières minutes | réglée (`shore/curve.rs`), pas jouée à la main (tri 27/12 : attend que Tom joue (P16)) |
| 🟧 | Allures Calme, Vive, Rude | demandée à la nouvelle lignée et passée à la rive ; dans le monde ouvert elle règle le corps (`open_world.gd`), pas les bêtes : `HerdSim` ne la reçoit pas (tri 27/12 : fusion, lot 1, dir-jeu) |
| 🟧 | Accessibilité | taille du texte, contraste, secousses, éclairs, touches, sensibilités, inversions, zones mortes (`ui/comfort_menu.gd`, `ui/bindings_menu.gd`, `ui/controls_menu.gd`) ; pas de vitesse du monde ; manette non essayée (tri 27/12 : à lancer, dir-jeu, signes avant une charge) |
| 🟧 | Arbre de lignée et bilan de fin | bilan de fin affiché (`game.gd` `_show_report`) ; page de lignée (spec 039) codée dans la copie du lot 1 de `dir-jeu`, pas commitée ; pas d'arbre (tri 27/12 : fusion, page de lignée et bestiaire, dir-jeu) |
| ✅ | Rivales (bots) et classement (déc. 23) | trois lignées et classement au bilan (`_ranking`) |
| ⬜ | Dix moments : séparation, ombre, renversement mis en scène (dont le renversement) | non produits (tri 27/12 : gelé, par `reste-a-faire.md`) |
| ✅ | Guide en jeu (ajout, décision 36) (déc. 36) | `guide.gd`, `guide_lines.gd` ; rive : `shore_lines.gd` ; monde ouvert : premiers pas et leçons de vol et de plongée seulement (`99266a8`, `3879639`) |

### 4.3 Progression : les 72 déblocages (par famille)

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
| 🟧 | Muscles visibles sous la peau (L11 : pas de fourrure au vent) | `anatomy.rs`, tonus, première version dans le jeu (`7af5f89`) : **refusée** par le `juge` le 27/12 (fibres 6, ventres 4, tendons 5, matière 6, trois corps 4) ; deuxième version bonne au banc, à voir dans Godot puis à commiter |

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
| 🟧 | Famille de huit pièces de vestiges (béton en blocs et dalles encroûtés) | dalle, mur, semelle (`remains.gd`) ; tôle, béton et brique semés sur l'ancienne rive (`657d8f9`) ; aucune ruine dans le monde ouvert (tri 27/12 : à lancer, dir-monde, spec des lieux remarquables) |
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
| 🟧 | Couvée, choix de son petit, partenaire (ponte à l'aube ; déc. 42, spec 008 critère 8) | ponte et choix à l'aube sur l'ancienne rive (`brood.rs`, `brood_view.gd`) ; **rien dans le monde ouvert** ; [spec 040](specs/040-couvee-du-monde-ouvert.md) écrite (`e60c8b3`), aucun code ; pas de partenaire (tri 27/12 : attend P7, P8 et l'horloge du pays (P3)) |
| 🟧 | Six chasseurs (Affût, Coureuse, Éventail, Aplomb, Pilleuse, Rivale) | trois sur l'ancienne rive ; dans le monde ouvert, ce sont des espèces tirées qui avertissent, chargent et frappent (`930443d`) ; Éventail, Pilleuse et Rivale sans code (tri 27/12 : attend la deuxième vague (P16)) |
| ✅ | Dangers : faim, soif, froid, chaleur | `core_sim/src/vitals.rs`, `shore.rs` |
| 🟧 | Dangers du monde : tempête, froid, visibilité | froid, pluie, brume sur l'ancienne rive (`omens.rs`) ; aucune météo dans le monde ouvert ; tempête sans règle (tri 27/12 : doublon de la ligne sur la météo du monde ouvert) |
| 🟧 | Chute, noyade, maladie, zone irradiée, nuit | chute, noyade, maladie de plaie, nuit, eau croupie (mares passées à la règle quand l'Affût est tiré) ; pas de zone irradiée ; non essayé à la main (tri 27/12 : fusion, « boire », dir-jeu) |
| ✅ | Menu principal (déc. 49) | `game/main_menu.gd` : Nouvelle lignée, Continuer, Monde ouvert, Ancienne rive, Crédits (`20823be`, `a4d4de5`) ; la première ouverture va droit au jeu |
| 🟧 | Nouvelle lignée (globe, allure, nom) | globe et allure ; nom sur la page de lignée, codé dans la copie du lot 1 de `dir-jeu`, pas commité (tri 27/12 : fusion, page de lignée et bestiaire, dir-jeu) |
| ✅ | Sauvegarde automatique, trois lignées, migrations (déc. 48, spec 008 critère 9 ; reprise complète sans test) | trois lignées, une vie du monde ouvert par lignée, copies de secours, changement de version et de planète prévus (`a4d4de5`, `d0cbaa7`) ; `SAVE SAFETY: PASS` sur 556 pannes ; décision 214 : les parties des versions passées ne se rouvrent pas avant la vente, aucune migration |
| 🟧 | Options (image, son, commandes, accessibilité) (touches modifiables) | verre, taille, volume, guide, réduction, confort, touches réassignables, panneaux Commandes et Image ; guide de la rive aux touches réelles ; non essayé à la main ([page](systemes/options-commandes-image.md)) (tri 27/12 : fusion, « pause, noms, gîte », dir-jeu) |
| 🟧 | Pause, fin, crédits | pause, bilan et crédits dans la cellule et sur la rive ; **pas de menu de pause dans le monde ouvert** : Échap deux fois rend au menu ; lot écrit, pas commité ; la musique sait déjà baisser en pause (`conductor.gd`) (tri 27/12 : fusion, « pause, noms, gîte », dir-jeu) |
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
| 🟧 | Lien avec la partie (écosystème, mutation et extinction en partie) | ordre de Tom (décision 168), plan écrit ([ADR 0008](adr/0008-le-pays-vit-dans-core-sim.md)), une partie garde ses espèces (`998869f`) ; **aucune crate ne dépend encore d'`eco_sim`** (tri 27/12 : doublon de la section sur l'écosystème branché au jeu) |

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
| 🟧 | Règles portées en Rust | temps du jour tiré et froid en Rust ; règle de la météo du monde ouvert écrite ([spec 028](specs/028-meteo-du-monde-ouvert.md)), pas commitée (tri 27/12 : fusion, météo étape 1, dir-monde) |
| 🟧 | Météo ajoutée aux autres scènes | dans le paysage et sur l'ancienne rive ; **pas dans le monde ouvert**, toujours au sec (27/12, relevé de `dir-monde` : vrai sur l'ancienne rive ou dans le paysage seulement, pas dans le monde ouvert ; voir [fait / manquant](monde/rendu-realiste-fait-manquant.md)) |

### 007 Déblocages

| État | Exigence | Preuve |
|---|---|---|
| ✅ | Écran Strate depuis la pause et le globe | `progress.gd` |

### 008 Créature jouable (critères « fini quand »)

| État | Critère | Preuve |
|---|---|---|
| ✅ | 1 D'un seul tenant, du globe au bilan | menu, globe, ouverture, cellule, Étiage, La Trame, monde ouvert (`a4d4de5`) ; rejoué par la ronde du 27/12 à 2 h 13 |
| 🟧 | 2 Déterminisme | `core_sim/tests/shore.rs` sur 3 000 pas, pas sur 10 minutes (tri 27/12 : fusion, horloge du pays, dir-jeu) |
| ✅ | 3 Le corps décide | test `motion_reaches_what_the_body_allows` (`walker.rs`) |
| ✅ | 4 La Coureuse est juste | avertissement et fuite testés sur 200 graines (`the_first_meeting_comes_early_and_can_be_fled`, non relancé) |
| 🟧 | 5 Le courant porte (le courant porte joueuse et chasseuse ; monde procédural n° 11 et lot 6) | test `deep_water_carries_and_slows` ; traversée par le gué non testée (tri 27/12 : attend les rivières (P14)) |
| ✅ | 6 La nuit compte | test `a_night_outside_kills_and_the_den_saves` |
| 🟧 | 7 Toujours finissable | ancienne rive : aucun essai sur 200 graines ; le monde ouvert n'a pas de fin de nuit, on se relève au gîte (tri 27/12 : gelé, ancienne rive) |
| 🟧 | 10 Manette et clavier (HUD compris, spec 003) | commandes déclarées pour les deux (`shore/controls.gd`) ; manette jamais essayée (tri 27/12 : attend Tom, dix minutes à la manette) |
| 🟧 | 12 Plaisir (Tom) (test des cinq questions, boucle de jeu) | deux essais le 22/12, puis quatre minutes de monde ouvert le 26/12 à 11 h 45 (`1e15c7d`) : quatre défauts ; rien joué depuis ; le test des cinq questions n'est pas fait (tri 27/12 : attend que Tom joue (P16)) |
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
| ✅ | Pont et version jouable à jour | `4ad71df`, ronde du 27/12 à 2 h 13, tout PASS, DLL posée ; il n'y manque que `b061b1d` (lune, aube, fougères) et `f57956f` (pose par le pont) |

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
| 🟧 | 44 | Dureté, allures | trois allures au choix (`lineage_pick.gd`) et avertissement de 1,8 s sur la rive ; dans le monde ouvert, l'allure ne change rien aux bêtes (tri 27/12 : fusion, lot 1, dir-jeu) |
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
| 🟧 | Météo par région avec conséquences (39) (déc. 39, spec 006 ; aurore, étoiles filantes, météorite visibles la nuit) | ancienne rive seulement : climat du site, temps tiré, froid et pluie dans la règle ; **rien dans le monde ouvert**, règle écrite (spec 028), pas commitée (tri 27/12 : doublon de la ligne sur la météo du monde ouvert) |
| 🟧 | Détail selon la taille (27) (déc. 27) | paysage réglé sur la taille de la créature ; décor de la cellule (tri 27/12 : à lancer, dir-monde, petite vie) |
| 🟧 | Lieu caché (17) (l'Anneau Muet) | l'Anneau Muet est l'un des lieux posés par règle (`planet/births.rs`) ; rive irradiée d'avant (`silent_ring`) ; ni règle d'irradiation, ni mémoire dans la sauvegarde ; jamais cliqué à la main (tri 27/12 : attend que Tom joue (P16)) |
| 🟧 | Un seul monde : le monde ouvert, l'ancienne rive supprimée (140, 25/12) | premier temps fait (`a4d4de5`) ; la rive reste au menu tant que manquent la couvée, la pause, les signes de charge et la météo ([liste](systemes/rive-vers-monde-ouvert.md)) (tri 27/12 : attend le choix 10 de Tom, la couvée, la pause et la météo) |
| 🟧 | Des créatures crédibles, d'après les études d'anatomie (130, 154 ; retours des 25 et 26/12) | chair, pieds et têtes de la faune (`04f7f98`, `3fa0ab7`, `4d5c0e4`), organes aux teintes de la robe (`4c1a219`) ; le film les montre encore « jouet » ; peaux, têtes et marche en cours (tri 27/12 : en cours, lots 1 à 3 de dir-creatures) |
| 🟧 | Boire là où l'eau se voit (155, retour du 26/12) | écrit chez `dir-jeu` et `dir-monde`, commit commun attendu (tri 27/12 : doublon de la ligne sur boire et les vasques) |
| 🟧 | Profiter de la création de la planète pour précharger (137) | correctif rangé (`5907195`), il ne s'applique plus ; la chaîne de chargement a été retirée faute de gain (tri 27/12 : attend le retour de Tom (P17)) |
| 🟧 | Bestiaire (172), écosystème (168), parties entre amis (211) | ouverts : voir « Chantiers ouverts les 26 et 27 décembre » (tri 27/12 : doublon des lignes sur le bestiaire, l'écosystème et les parties entre amis) |

### Servies

| État | Demande | Ce qu'on trouve |
|---|---|---|
| ✅ | Déblocages et écran de complétion (33) (Strate à cinq couches et carnet ; boucle de jeu, progression) | Strate à cinq couches, silhouettes et pourcentage global (`game/progress/finds.gd`, `ui/strate/`) ; pas de carnet |
| ✅ | L'ouverture suit le site choisi (29) | le film descend sur la planète de la partie, de l'orbite au lieu choisi (`a449646`, `juge` 7/10 avant reprise), joué par la ronde |
| ✅ | Chasseurs et espèces minimales par site (24) (spec 002 : aucun plancher dans `site.rs` ni `world.rs`) | garanties du tirage par province tenues sur cent tirages (`core_sim/src/fauna.rs`, `cc652cc`, `d24da46`) ; troupeaux et bêtes fortes en jeu (`cacd4fd`, `930443d`) |
| ✅ | Faune étrange de l'an 6200 (32) (voiles, yeux en plus, dix pattes, antennes, leurre, branchies) | quatre plans de corps inédits ; organes hérités sur la créature jouée et la chasseuse ; tirage par graine à part (ligne « Faune tirée ») |
| ✅ | Plus de sons de bactéries ni de dessous de l'eau dans le monde ouvert (retour du 26/12) | c'était la houle, entendue de trop loin (`0822029`) ; mesuré, pas réécouté par Tom |
| ✅ | Collisions entre créatures (retour du 26/12) | `5b5f3ad`, `ddb7eaa` ; détail dans les chantiers des 26 et 27 décembre |
| ✅ | Film de présentation (164 à 166) | livré et accepté par Tom le 26/12 (« Parfait ») |

---

## Optimisation, reportée

Reportée par Tom à la fin (décision 119), rouverte par lui le 26/12 pour une campagne (décision 145), mesures en attente de son retour. Hors des comptes « à faire ».

| État | Origine | Élément | Preuve |
|---|---|---|---|
| ⬜ | 2.4 | 12 Géants en demi-résolution | aucun code (tri 27/12 : gelé, optimisation) |
| 🟧 | 2.4 | 13 Indirect en demi-résolution et mesure | GI en demi-résolution faite (`project.godot`) ; son gain seul n'est pas mesuré (`optimisation/mesures.md`) (tri 27/12 : gelé, optimisation) |
| ⬜ | 2.5 | 1 BC7 et couverture alpha dans les mips | `gpu_bake.gd` : `generate_mipmaps` sans `compress` (tri 27/12 : gelé, optimisation) |
| 🟧 | 4.4 | Niveaux d'animation selon la distance | corps lointains allégés et corps hors champ sautés (`d72084e`, `c6c61d3`), niveaux de détail du maillage (`b23fbdf`) ; non mesuré en jeu (tri 27/12 : gelé, optimisation) |
| 🟧 | spec 003 | Coût sous 1 ms à chaque niveau | niveaux allégé et minimal non mesurés (tri 27/12 : gelé, optimisation) |
| 🟧 | déc. 11, déc. 85 | Photoréaliste à 30 images/s au moins (33,3 ms ; 60 n'est plus un critère de refus) | **plancher pas tenu dans le monde ouvert** : toundra 34,4 ms, 29 images/s, « élevé », 1080p, le 26/12 à 4 h 13 sur `04e7cc7` ([mesures](optimisation/mesures.md)) ; herbe 13,9 ms, sol 8,3, ombre du soleil 5,2 ; rien de mesuré après les lots de la campagne. Ancienne rive au calme le 23/12 : 11,1, 15,1 et 22,2 ms (tri 27/12 : gelé, optimisation) |
| 🟧 | déc. 145 | Campagne du 26/12 : herbe, sol, bêtes, sons, chargement | lots commités à image égale, sans mesure finale ; semis des troupeaux hors du fil principal retiré après des gels de 4 à 6 s (`4c19e3a`) (tri 27/12 : gelé, optimisation) |
| 🟧 | spec 029 | Herbe triée puis cuite sur la carte graphique | [ADR 0007](adr/0007-herbe-triee-et-cuite.md) ; hors de la branche tant que les sept mesures ne sont pas faites (tri 27/12 : attend les mesures, au retour de Tom (P17)) |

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
| 🟧 | Yeux crédibles : paupières, éclat de nuit, une orbite par œil | paupière ajustée au globe, commitée le 27/12 et vue de près dans le monde, de jour ; reste l'œil de près la nuit ([page](systemes/creatures-peau.md)), dir-creatures |
| 🟧 | Pattes traînées en vol, genoux sans à-coups | vol et pas vus sur planche ; nage refaite, le corps est assis dans l'eau (`54a45aa`) ; galop refait (R6, 27/12) ([page](systemes/creatures-pose-et-allures.md)) (tri 27/12 : fusion, marche R6, dir-creatures) |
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
| 🟧 | On passe sous la montagne (joueur) | corrigé (`7b7a5eb`, `b49b103`) : 0 image sous le relief au banc, huit corps, pentes de 30 à 65° ; jamais vu sur une vraie pente. **Défaut neuf** : né au-dessus de 140 m d'altitude, le corps est enfoui (correction en cours) (tri 27/12 : doublon de la ligne sur naître au-dessus de 140 m) |
| 🟧 | Les chasseurs passent sous la montagne | même correction, par les mêmes rayons du sol (`7b7a5eb`) ; jamais vu en jeu (tri 27/12 : attend une chasse sur forte pente, après la correction au-dessus de 140 m) |
| 🟧 | Collisions sur tout le décor (enjamber, monter, être arrêté) | ancienne rive : enjamber, monter, glisser (`379b76e`), 166 essais sans traversée ; monde ouvert : troncs (`e540260`) ; on y traverse encore le gîte, le bois mort (tri 27/12 : fusion, « pause, noms, gîte », dir-jeu) |
| 🟧 | Murs invisibles | plus d'arrêt sans objet sur 166 essais (`379b76e`) ; un seul arrêt sans objet nommé à la série suivante ; à confirmer à la main (tri 27/12 : attend que Tom joue) |
| ✅ | Pattes qui tressautent à l'arrêt | chaque patte se range une fois (`4c4f186`), dans la DLL et la version jouable ; aucun écart au repos, film regardé |
| 🟧 | Un son de pas à chaque tressautement | garde-fous (`27f13fd`), point de pose passé (`8c65620`), un `footfall` est un vrai pas et dit quelle patte (`footfall_leg`, à lire pendant le signal) ; le son ne s'en sert pas encore ; pas écouté (tri 27/12 : fusion, marche R6, dir-creatures) |
| ✅ | Sons de mouvement aigus et saturés | aigus et voix plafonnés, mesurés, pas du sable adoucis, clos (`a9d6059`) ; Tom valide de confiance (décision 167), sans avoir écouté |
| 🟧 | La caméra traverse le décor | terrain, pierres, gîte et troncs du monde ouvert (`113ae8b`, `e540260`) ; petits corps cadrés (`1248050`) ; intérieur du gîte 6/10 ; fougères qui s'écartent (`b061b1d`, `4ad3819`) ; pied des gros troncs encore devant l'œil dans le monde ouvert (tri 27/12 : fusion, « pause, noms, gîte », dir-jeu) |
| 🟧 | Sortie de l'eau : une petite ombre et son sillage | vrai sillage en V, ombre floue et son branché (`22d0315`) ; `juge` 6,5/10, à corriger ; non jugé à la main (tri 27/12 : à lancer, dir-jeu, sillage à la sortie de l'eau) |
| ✅ | Effets d'objectif absents ou invisibles en « ultra » | profondeur de champ, halo, vignettage, grain, franges, flou de bougé, un réglage par effet (`b364bb9`, `46dd4f8`, `d8a6949`, `3d5e354`, `8cae61e`), nets en cas de danger (`febe358`) ; `juge` 8,5/10 |
| ⬜ | Rendu réaliste : dresser depuis les fiches la liste fait / manquant, avec coût | la liste d'ensemble n'est pas dressée (tri 27/12 : à lancer, dir-monde, liste du rendu réaliste) |
| 🟧 | Monde trop vide : bêtes et choses à faire (première tranche) | ancienne rive : petites bêtes et mottes ; monde ouvert : troupeaux paisibles et bêtes fortes (`cacd4fd`, `930443d`), mais aucun geste envers elles ; [spec 041](specs/041-se-montrer.md), se montrer, écrite (`e60c8b3`), aucun code (tri 27/12 : en cours, lot 1 de dir-jeu) |
| 🟧 | Monde trop vide : carcasse visible, nids, troupeau, volées, poissons, libellules | troupeaux en jeu dans le monde ouvert (`cacd4fd`) ; ni carcasse, ni nids, ni volées, ni poissons, ni libellules (tri 27/12 : à lancer, dir-monde, petite vie) |
| 🟧 | Monde trop vide : proies, happer en vol, découvertes, rivaux, congénère | spec des proies écrite (spec 026, règles 18 à 40), règle écrite hors de la branche ; congénère, rivaux et happer en vol : rien (tri 27/12 : en cours, lot 1 de dir-jeu) |
| 🟧 | Manger et boire à refaire | geste branché sur la rive (`b3ccc35`, `4417df4`) et dans le monde ouvert (`6233fb3`) ; au banc la bouche ne lape jamais en buvant, cause inconnue (tri 27/12 : fusion, « boire », dir-jeu) |
| ✅ | Console inondée par l'herbe | lot annulé (`45d8812`) |
| ✅ | Écrire la console dans un fichier | `JOUER.cmd` écrit `out/console/` (`9faee4c`) |
| ✅ | Sauvegarde de la rive écrite très souvent | un contenu identique n'est plus récrit (`b7c980d`) |
| 🟧 | Objets non libérés à la fermeture | le nœud orphelin de la Strate est libéré (`b7c980d`) ; restent des objets du moteur à la fermeture, notés sans bloquer (`3a02c70`) (tri 27/12 : gelé, non bloquant) |
| 🟧 | D'abord finir la passe d'optimisation | campagne relancée par Tom le 26/12 (décision 145), lots commités ; mesures finales à faire à son retour (tri 27/12 : attend le retour de Tom (P17)) |

---

## Chantiers ouverts les 26 et 27 décembre

Le socle du monde ouvert (23 au 25 décembre), jamais inscrit ici avant, est compris. « Écrit » veut dire hors de la branche, dans une copie de travail : rien n'est acquis tant que ce n'est pas commité.

### Vivre dans le monde ouvert

| État | Élément | Où on en est |
|---|---|---|
| ✅ | « Nouvelle lignée » mène au monde ouvert, avec le corps de La Trame | `a4d4de5` ; du menu au monde et retour, trois `reviewer` ; les réserves promises par La Trame n'y valent pas encore |
| ✅ | Faim, soif, nuit, gîte, mort et reprise | `6233fb3` ; `LIFE: PASS` ; une vie survit à un changement de planète (`d0cbaa7`) ; la mort par une bête et la manette pas essayées |
| ✅ | Menu de debug du monde ouvert (décision 140) | `24a53cc` à `ef4a31a`, `MONDE-OUVERT-DEBUG.cmd` ([page](systemes/debug-monde-ouvert.md)) |
| 🟧 | Voler et plonger | `3879639`, `MOVES: PASS` ; `juge` 5,5/10, à reprendre ; à bout de souffle, la créature monte encore (tri 27/12 : en cours, lot O de dir-jeu) |
| 🟧 | Premiers pas : une phrase, un repère | `99266a8`, `STEPS: PASS` ; `juge` 6,5/10, à reprendre ; suite dans le lot « messages et repères », écrit, pas joué (tri 27/12 : en cours, lot O de dir-jeu) |
| ✅ | Collisions entre créatures (décision 203) | `5b5f3ad`, clos par `ddb7eaa` : charge, troupeau, vol et nage prouvés en jeu, `juge` 8/10, trois `reviewer`, ronde ; pattes, cous et queues se croisent encore |
| 🟧 | Boire et vasques (décision 155) | en cours : règle, dessin et repère écrits, image acceptée par le `juge` (7 à 8/10) ; preuves en jeu et commit commun à faire (tri 27/12 : en cours, « boire », dir-jeu et dir-monde) |
| 🟧 | Mordre, tuer, manger (spec 026, règles 18 à 40) | sept lots ; la règle (T1) est écrite, rien n'est commité ni joué (tri 27/12 : en cours, lot 1 de dir-jeu) |
| 🟧 | Corps mort ([spec 034](specs/034-corps-mort.md)) | pose et chute commitées le 27/12, bonnes sur coureur, bipède et tortue (images regardées dans Godot) ; DLL à poser ; aile et bête à dix pattes reprises le 27/12 ; le corps à longues pattes reste en arche au-dessus du sol ; personne ne tue encore une bête (dir-jeu) |
| 🟧 | Bestiaire ([spec 035](specs/035-bestiaire.md), décision 172) | spec commitée (`ff44c57`) ; bête en 3D et silhouettes commitées le 27/12 (B2, `creature/sheet_stage.gd`, `outline.gd`), aucun écran ne les appelle encore : B4, dir-jeu |
| 🟧 | Menu de pause, signes avant une charge | pause écrite, pas commitée ; signes : consigne seule (tri 27/12 : fusion, « pause, noms, gîte », dir-jeu) |
| ⬜ | Couvée dans le monde ouvert | [spec 040](specs/040-couvee-du-monde-ouvert.md) écrite (`e60c8b3`), aucun code de la scène ; la règle des petits est refaite et commitée le 27/12, trois petits distincts ([page](systemes/portees.md)) (tri 27/12 : en cours, spec 040 ; code après P7 et P8) |
| 🟧 | Naître au-dessus de 140 m d'altitude | le corps est enfoui, sous -60 m il flotte ; prouvé sans fenêtre, correction en cours (`9f0965a`) (tri 27/12 : en cours, dir-technique) |

### Écosystème branché au jeu (décisions 168 et 173 à 184)

| État | Étape | Où on en est |
|---|---|---|
| ✅ | E7-1c, une partie garde ses espèces | `998869f`, dans la version jouable ; `SPECIES KEPT: PASS` dans le vrai monde, trois relectures ; pas prouvé : la planète suivante, une lignée rouverte en fenêtre |
| 🟧 | E7-1a, le pays simulé à terre | écrit ; 30 faunes sur 100 jours, aucune population perdue sur 3 216 ; dernier passage et commit à faire (décision 204) (tri 27/12 : en cours, E7-1a, dir-jeu) |
| ⬜ | L'horloge du pays, sortie de la vie du joueur | heure, jour et plantes mangées sont encore dans la vie ; préalable à E7-1b et au jeu à plusieurs ; après « boire » (tri 27/12 : en cours, horloge du pays, dir-jeu, après « boire ») |
| ⬜ | E7-1b, brancher le pays | pas commencé (tri 27/12 : attend l'horloge du pays (P3) et E7-1a (P5)) |
| ⬜ | E7-3b, E7-2, E7-4, E7-5 : mémoire du pays, prédation, dérive, espèces nouvelles | plan seulement (spec 018, section 5 bis) ; la dérive attend `species_kin` (tri 27/12 : attend les deuxième et troisième vagues (P16)) |

### Le monde

| État | Élément | Où on en est |
|---|---|---|
| 🟧 | Nuit ([spec 037](specs/037-nuit-du-monde-ouvert.md)) | étape 1 `d213e31`, corrections `89cb78c` (`juge` 7,5/10), lune et aube `b061b1d` (pas dans la version jouable) ; restent les étoiles, la mer, la nuit trop claire sous les arbres (tri 27/12 : en cours, lots 2 et 3 de dir-monde) |
| ✅ | Vue sous l'eau, grains en suspension | `a815932`, `0bbdeef`, `e240a4b` ; `juge` 8/10, accepté ; restent l'herbe de prairie au fond des lacs et l'interface presque illisible en mer |
| ✅ | Reflet des lacs | `493ebfd` ; `juge` 7,5/10, contre 4 avant ; éclats blancs près des bois, bords en escalier la nuit |
| 🟧 | Eau touchée ([spec 032](specs/032-eau-qui-reagit.md)) | étape 1 `ff408bd` : sillage, gouttes, ronds et sons, vus en jeu dans un lac ; jamais vus : troupeau dans l'eau, vasque, mer ; étapes 3 et 4 à faire (tri 27/12 : en cours, lot 3 de dir-monde) |
| 🟧 | Nuages qui avancent ([spec 036](specs/036-nuages-qui-avancent.md)) | grain corrigé (`7f35385`), `juge` pas passé ; ils sont encore immobiles, le mouvement est écrit et en preuve (tri 27/12 : en cours, lot 3 de dir-monde) |
| ✅ | Traces de pas des petits corps et sur le sable sec | `740aa03`, `ae45a4a`, vues en jeu ; `juge` pas passé ; à 4 kg, rien de visible sur le sable sec |
| 🟧 | Herbe et sols par pays | `1451d77`, `ac50701`, `2498bce` ; `juge` 5/10 le 25/12, à reprendre ; touffes en rangs, galets étirés au ras du sol (tri 27/12 : à lancer, dir-monde, sols et touffes) |
| 🟧 | Fond des lacs et des vasques, galets, boue (lot 2) | vus en images, pas commités ; attendent la règle des vasques (tri 27/12 : en cours, lot 2 de dir-monde) |
| 🟧 | Météo du monde ouvert ([spec 028](specs/028-meteo-du-monde-ouvert.md)) | règle écrite, pas commitée ; rien à l'image (tri 27/12 : en cours, météo étape 1, dir-monde) |

### Les créatures

| État | Élément | Où on en est |
|---|---|---|
| ✅ | Joueur et bêtes posés par le pont Rust (K3) | `f57956f`, branché, dans la version jouable à la prochaine ronde ; même pose que l'ancien moteur à 3 mm près, recentrage vu en jeu ; pas vu : un corps retenu contre un arbre en pente |
| 🟧 | Sept arthropodes de 1 à 50 kg (décisions 200 et 202) | codés (`b4bd7f7`), masses corrigées et **sortis du tirage** (`1cee20d`) : le `juge` refuse les sept ; retour un par un (tri 27/12 : en cours, lot 2 de dir-creatures) |
| 🟧 | Cuirasse et matière (R4), pièces d'arthropode (R11) | R4 commité le 27/12 (matières, cuticule, tatou, tortue), vu au studio, pas en jeu ; R11 écrit (`arthropodes.patch`, spec `46d94a6`), pas commité : lot 2 de dir-creatures |
| 🟧 | Têtes (D2) | commitées le 27/12, acceptées sur planches du banc ; DLL à poser, puis à voir dans le jeu (yeux trop petits sur un corps grandi à revérifier) |
| 🟧 | Pattes avant du joueur (R7) | en reprise, pas commitées (tri 27/12 : en cours, lot 2 de dir-creatures) |
| 🟧 | Marche (R6) : cuisse, foulée, cadence | commitée le 27/12 avec le cou en fuite et la patte d'amont ; vue sur planches fixes, pas encore en mouvement dans le jeu |
| 🟧 | Peaux qui font jouet (décisions 186 et 207) | organes et matières commités le 27/12 (œil, collerette, nageoire, branchies), vus dans le monde ; pelage refait et commité (`fur.gd`), vu au studio, jamais dans une scène du jeu ; robes et grain de peau à faire (R2, C5), dir-creatures |
| 🟧 | Douze plans de corps de plus (décision 209) | dix rendus sur douze, pas commités ; chacun naît **fermé au tirage**, ouvert après un regard (tri 27/12 : en cours, lot 2 de dir-creatures) |

### Les sons

Personne n'a écouté ces lots : tout est mesuré. Tom les valide de confiance (décision 167) et corrigera en jouant.

| État | Élément | Où on en est |
|---|---|---|
| ✅ | Pas des troupeaux | `60a5e92`, preuve `3162a4d` ; la fuite boite, à cause de la foulée (R6) |
| ✅ | Niveaux d'une scène à l'autre ([spec 030](specs/030-niveaux-d-une-scene-a-l-autre.md)) | `6485165`, mesurés dans le vrai jeu ; l'écart entre musique et eau n'est pas mesuré |
| 🟧 | La planète s'entend ([spec 033](specs/033-la-planete-s-entend.md)) | `3199553`, branchée sur « Où naître ? » ; jamais essayée avec l'image (tri 27/12 : attend une séance d'images déjà prévue) |
| ✅ | Archet de la musique | `94d1357` : seconde attaque, ré 3 remis à sa note |
| 🟧 | Sons de la première vague de gameplay | se montrer, réponses, morsure, nuit dehors, petits : cinq agents ; specs 040 et 041 écrites (`e60c8b3`) ; attendent leurs règles (tri 27/12 : en cours, dir-son, avec les règles de dir-jeu) |

### La technique

| État | Élément | Où on en est |
|---|---|---|
| ✅ | File des compilations (décision 205), ronde devant tout | `92768de`, `6818e44` ; 3 min d'attente en moyenne, contre 31 au pire avant |
| ✅ | Garde du disque, une copie par lot assemblé | `5f04327` : plus de compilation sous 80 Go ; copies au-dessus de la limite à 1 h 25 |
| 🟧 | Image bloquée 1 à 6 s en course (décision 206) | cause trouvée (`8ab1f7f`), réglage `134f84e` dans la version jouable : 7 gels en 302 s sans lui, aucun en 438 s avec ; deux arrêts de 26 et 44 s inexpliqués (tri 27/12 : attend que les deux longs arrêts se reproduisent) |
| 🟧 | Une seule fenêtre depuis l'erreur du pilote du 26/12 à 22 h 04 | seul Tom lève l'alerte ; gels du PC non expliqués, pilote à réinstaller par lui (tri 27/12 : attend Tom (P17)) |
| ✅ | Fichiers `.uid` suivis | `21172d8`, `3e23dc5` ; `uid.sh` les écrit (`ffbd4eb`) |
| ✅ | Outils de tournage et de contrôle ([spec 031](specs/031-outils-de-tournage.md)) | `1923a4c`, `19295a9` ; `vue.sh` et `tour.sh` compressent leurs images (`5907195`, pas essayé en fenêtre) ; quelques options pas essayées en fenêtre |
| ⬜ | Film : garder ou non l'essai HEVC | film clos ; à trancher par Tom (tri 27/12 : attend le choix de Tom) |

### L'organisation

| État | Élément | Où on en est |
|---|---|---|
| ✅ | Dix agents par direction, un lot assemblé, une seule séance d'images (décision 208) | en service dans les cinq directions depuis le 27/12 |
| ✅ | Le `juge` sur les images déjà prises, six nouveautés par séance, un `reviewer` par lot (décision 210) | en service ; provisoire |

### Parties entre amis (décisions 211 à 213)

Mené par le producteur seul. Deux à quatre amis, l'un héberge, aucun serveur en ligne. [Spec 038](specs/038-parties-entre-amis.md), [page](systemes/parties-entre-amis.md).

| État | Étape | Où on en est |
|---|---|---|
| 🟧 | M1 à M3 : lien, processus séparés, rencontre | `9a686f3` : 68 tests, `NET-AMIS: PASS` à trois processus ; rien à l'écran, jamais essayé entre deux machines (tri 27/12 : attend un essai entre deux machines) |
| ⬜ | M4 : le corps d'un ami dans le monde ouvert | à faire ; 58 appels directs aux règles à faire passer par un serveur (tri 27/12 : attend le lot 1 de dir-jeu) |
| ⬜ | M5 : « Héberger, Rejoindre » | à faire (tri 27/12 : attend M4) |
| ⬜ | M6 : la cellule à deux | attend une demande de Tom (tri 27/12 : gelé, cellule fermée) |
| ⬜ | M7 : Steam | [ADR 0003](adr/0003-gpl-et-steamworks.md) validé (`36c64bf`) ; compte Steamworks et contrat du SDK chez Tom ; avis juridique avant la vente (tri 27/12 : attend Steam (P18)) |

### Proposition de gameplay

[gameplay-complet.md](propositions/gameplay-complet.md) (`bc32ab6`). **Rien n'y est une règle tant que Tom n'a pas répondu.**

| État | Élément | Où on en est |
|---|---|---|
| ⬜ | Dix choix de Tom | en attente ; seul le choix 1 (mourir coûte) touche la première vague (tri 27/12 : attend Tom) |
| 🟧 | Première vague : mon corps change et j'ai des gestes | lancée chez `dir-jeu` pour ce qui ne dépend pas de lui : perception, morsure, bestiaire, portées ; rien de commité (tri 27/12 : en cours, lots 1 et 2 de dir-jeu) |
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
