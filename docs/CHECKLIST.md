# Checklist des recherches et des idées

État au commit `ee41f09`, le 23 décembre 2026. Des sessions écrivaient encore : le travail non commité (manger et boire : `feeding.gd`, pose de la bouche) est compté comme en cours.

Doublons retirés, annulations et optimisation regroupées en fin de fichier, comptes recalculés le 23 décembre. Le reste à faire par direction : [studio/reste-a-faire.md](studio/reste-a-faire.md).

Établie en lisant le code. Ni Godot ni cargo n'ont été lancés : ✅ veut dire « le code est là et branché dans le jeu ou dans une scène », pas « rejoué » ; un test cité n'a pas été relancé.

**La version jouable est en retard** : la DLL du jeu et `out/jouable` (celle que lance `JOUER.cmd`) sont à `77e2deb`. Les corrections des retours de Tom commitées depuis n'y sont pas, et les changements Rust (pattes, vitesse, squelette) ne sont pas dans la DLL.

## Légende

- ✅ utilisé et fini (dans le code, et visible ou vérifiable dans le jeu ou une scène)
- 🟧 commencé ou à moitié (démonstration seule, partiel, ou pas relié au jeu)
- ⬜ pas encore utilisé (document seulement)
- ❌ écarté

« Le jeu » = `scenes/game.tscn` (menu, globe, ouverture, cellule, bilan, rive). « La rive » = `godot/shore/`, l'âge de la créature. Chemins : `godot/` et `crates/` sont omis quand le nom suffit.

## Synthèse

Nombre de lignes, compté après nettoyage : **99 lignes retirées comme doublons** (le sujet reste suivi par une seule ligne, avec ses renvois). Le tableau des fichiers 01 à 38 n'est pas compté. Les retours de Tom redisent parfois un sujet suivi ailleurs.

| Section | ✅ | 🟧 | ⬜ | ❌ | Total |
|---|---|---|---|---|---|
| 1. Sélection des idées | 33 | 33 | 9 | 0 | 75 |
| 2. Études | 32 | 38 | 10 | 0 | 80 |
| 3. Audits | 12 | 11 | 0 | 0 | 23 |
| 4. Propositions | 40 | 51 | 38 | 0 | 129 |
| 5. Specs | 26 | 11 | 3 | 0 | 40 |
| 6. Décisions | 9 | 7 | 0 | 0 | 16 |
| 7. Demandes de Tom | 2 | 8 | 0 | 0 | 10 |
| Ajouts de Tom du 22 décembre | 3 | 7 | 0 | 0 | 10 |
| Retours de l'essai du 22 au soir | 2 | 17 | 8 | 0 | 27 |
| **Total à suivre** | **159** | **183** | **68** | **0** | **410** |
| Optimisation, reportée | 0 | 4 | 2 | 0 | 6 |
| Annulées | 0 | 0 | 0 | 45 | 45 |
| **Toutes les lignes** | **159** | **187** | **70** | **45** | **461** |

## Les éléments ⬜ ou 🟧 qui rapporteraient le plus

1. **Version jouable à jour** : reconstruire la DLL et refiger `out/jouable` ; sans cela Tom n'essaie ni la vitesse corrigée, ni les pattes, ni la caméra, ni l'éditeur en quatre temps.
2. **Trame, le squelette d'abord** (décision 90) : queue, pattes, taille, appuis réellement choisis ; puis muscles et peau.
3. **Collisions du décor et passage sous la montagne** (décision 91) : règle écrite pour les premières, cause connue pour le second ; les chasseurs passent encore dessous.
4. **Monde vivant** : carcasse visible, nids, troupeau, ciel et eau habités, puis des proies à attraper.
5. **Manger et boire** : finir le geste en cours et l'appeler depuis la rive, avec ses sons.
6. **Sons prêts, non branchés** : gestes du repas, sillage, déterrage, petites bêtes, frottement et choc.
7. **Effets d'objectif** (spec 016) : en patch, jugés « à corriger ».
8. **Placement libre des yeux et de la bouche, couleur** dans la Trame.
9. **Se cacher dans l'herbe haute** : `ShoreSim.look` n'est jamais appelé, la règle écrite ne sert pas. Petit branchement.
10. **Jouer à la main, manette comprise, et écouter** : la courbe des vingt premières minutes n'a jamais été jouée, aucun son n'a été entendu.
11. **Chasseurs** : voir l'Affût et l'Aplomb en jeu, et rendre visibles les événements de la Donne.
12. **Écosystème relié et espèces par site** (spec 012, tranche 4) : la faune tirée n'habite pas la rive.

---

## 1. Sélection des idées (`docs/idees/00-selection.md`)

### 1.1 Phase cellule (25)

| État | Idée | Preuve |
|---|---|---|
| ✅ | C1 Cytoplasme qui circule | `shaders/cell.gdshader` (grains en flux, brownien) |
| ✅ | C2 Affamée ou repue | `cell.gdshader` (`hungry`, `full`) |
| ✅ | C3 Vacuole qui respire | `cell.gdshader` `vacuoles()` |
| ✅ | C4 Fuite de granules au dégât | `scripts/cell_proof.gd` `strike` (`KIND_SPILL`) |
| 🟧 | C5 Gouttelettes lipidiques | nourriture « goutte » (`rules.rs`, `food.gdshader`) ; ne se dissout pas vite |
| ✅ | C6 Diatomées | en décor du jeu (`particles.gdshader` `relics`, `cell_proof.gd` `_relics`) |
| ✅ | C7 Grains de pollen (pollen orné) | idem, grains de pollen en décor |
| 🟧 | C8 Mort qui nourrit | lambeaux avalés par les voisines (`scripts/cell_remains.gd`), visuel seul ; aucune nourriture rendue en Rust |
| ✅ | C10 Nuée de bâtonnets | `particles.gdshader` (`rods`) |
| ✅ | C12 Particules browniennes | `particles.gdshader` |
| ✅ | C13 Optique imparfaite (microscope, cellule seule) | `lens.gdshader` (`dust`, grain) |
| ✅ | C14 Mise au point qui respire | `lens.gdshader`, `particles.gdshader` |
| 🟧 | C15 Aberration et barillet | aberration faite (`lens.gdshader`) ; pas de barillet |
| ✅ | C16 Bulles d'oxygène | bulles en décor (`particles.gdshader` `bubble`) |
| 🟧 | C17 Verre roulé (abri) | éclats en décor (`particles.gdshader`) ; pas d'abri en Rust |
| ⬜ | C19 Pluie de nourriture | aucun code (`forage.rs` : nappes fixes) |
| ⬜ | C20 Goutte et courant de fond (événement) | courant visuel seul, pas d'événement |
| 🟧 | C21 Ombre géante | silhouettes floues permanentes (`_draw_giants`) ; pas d'événement |
| ⬜ | C22 Nuit soudaine | aucun code |
| 🟧 | C23 Éclair bleu au contact | éclats (`cell_proof.gd`), alarme dans `abyss/` seulement |
| ✅ | C24 Pouls selon l'énergie | `set_energy` (`sound_director.gd`), appelé par `game.gd` ; jamais écouté |
| ✅ | C25 Voix de la membrane | bouchées, effort, halètement, choc (`sound_director.gd`) |

### 1.2 Paysage et créature (25)

| État | Idée | Preuve |
|---|---|---|
| ✅ | P1 Vent à plusieurs échelles | `wind.gdshaderinc` ; bruissement des feuilles selon le vent (`world_ambience.gd` `leaves`, joué sur la rive) |
| ✅ | P2 Caustiques (reflets occultés par la berge, passe 6) | `landscape/shaders/water.gdshader` (caustiques) |
| ✅ | P3 Eau qui absorbe | `water.gdshader` (`absorb`) |
| ✅ | P4 Reflets du ciel | `water.gdshader` (`reflection_steps`) |
| ✅ | P5 Sol sec, mouillé, boueux | `terrain.gdshader`, `weather.gdshaderinc` |
| ✅ | P6 Pluie et pas dans l'eau | `landscape/splash.gd`, ondes (`trail.gd`), son de pas dans l'eau (`shore_stage.gd` `_carry`) |
| ✅ | P7 Ombres de nuages | `cloud_light.gdshaderinc`, inclus dans les matières du paysage |
| ✅ | P8 Feuilles translucides (feuille vive à contre-jour) | `leaf_light.gdshaderinc` |
| ✅ | P9 Ciel et heure dorée | `sky.gdshader`, `glsl_clouds.gd` |
| ✅ | P10 Nuit étoilée et Voie lactée (ciel unique, audit monde n° 10) | étoiles, lune et voie lactée la nuit sur la rive (`landscape/shaders/sky.gdshader`, `shore/night_sky.gd`) |
| 🟧 | P11 Lumière du vivant | lueurs sur la rive : yeux de la chasseuse (`shore_shine.gd`), peau du chapelet (`skin_presets.gd`) ; aucune plante ni animalcule lumineux |
| ✅ | P12 Végétation qui plie | `grass.gdshader` (`crush`), `foliage.gdshader` |
| 🟧 | P13 Sillons et empreintes (trame et empreintes, audit monde n° 12) | un seul moteur de traces pour boue, terre, mousse, cendre et neige (`landscape/traces.gd`), ondes sous la créature (`shore_stage.gd` `_on_step`) ; lisibilité non jugée en jeu |
| ✅ | P14 Pas selon le sol | herbe, boue, neige, eau (`shore_stage.gd` `_on_step`, `world_ambience.gd` `footstep`) |
| 🟧 | P15 Silence qui trahit | la faune et la vie de fond se taisent sous tension (`world_ambience.gd` `_update_life`) ; jamais écouté |
| 🟧 | P16 Mousse et lichen | mousse (`solid.gdshader`) ; pas de lichen |
| ⬜ | P17 Croûte calcaire | aucun code |
| ⬜ | P20 Strate humaine dans la falaise | aucun code |
| 🟧 | P21 Nuées d'insectes (essaim, monde procédural n° 29) | `undergrowth.gd` `_flying`, bourdonnements (`life_buzz`) ; pas de papillons ; jamais écouté |
| 🟧 | P22 Ce qui vole (poussière, pollen, aigrettes) (poussière dans les rayons) | `fauna.gdshader` ; aigrettes dans `flight/` seulement |
| ✅ | P23 Souffle et clignement | souffle (`locomotion/creature.gd`) et clignement (`creature/scripts/organs.gd`), sur la rive |
| ✅ | P24 Regard qui suit | regard vers la nourriture et la proie selon l'état rendu par Rust (`shore_stage.gd` `look_target`) |

### 1.3 Couches de détail selon la taille (16 rangées)

| État | Couche | Preuve |
|---|---|---|
| 🟧 | Organites et membrane (minuscule) | jeu de cellule ; passage joué à part, pas de bascule continue |
| 🟧 | Bactéries, diatomées, ciliés | bâtonnets et diatomées en décor ; pas de ciliés |
| 🟧 | Moucherons, larves, vers, cloportes | moucherons, scarabée, sauteurs et filantes qui fuient (`shore/shore_critters.gd`) ; ni larves, ni vers, ni cloportes ; non essayé à la main |
| 🟧 | Sable et petits tessons | `grain`, `pebbles` (`detail_layers.gd`) ; pas de tessons |
| 🟧 | Rosée, ménisques | rosée en points (`landscape-proof.md`, code `cover.gd`) |
| ✅ | Brins et feuilles mortes | couches `micro`, `litter` |
| ✅ | Clignement et frissons des autres | la chasseuse cligne et regarde (`organs.gd`, `shore_stage.gd`) |
| 🟧 | Branches et arbres qui plient | buissons seuls |
| ✅ | Nuages, horizon, relief lointain | `relief`, `canopy`, ombres de nuages (`cloud_light.gdshaderinc`) |
| ⬜ | Grands vols, hordes au loin | aucun code |
| 🟧 | Sons fins selon la taille | pas selon le sol et la masse, bruits de détail ; jamais écoutés ; `trail.gd` `matter_on` ne rend jamais « galets » |

### 1.4 « Plus tard » (20)

| État | Idée | Preuve |
|---|---|---|
| 🟧 | L1 Sillon de division avec fuseau | étranglement à la division (`game_world.gd`), sans fuseau |
| ⬜ | L2 Blessure qui se referme | blessure visuelle brève, sans guérison liée aux réserves |
| ✅ | L3 Membrane qui frémit et pseudopodes (silhouettes d'amibes, audit cellule n° 11) | `cell.gdshader` (pseudopodes) |
| 🟧 | L4 Flagelle, cils, rotifère | cils en vagues ; pas de rotifère |
| ✅ | L5 Grands organismes flous en fond | `_draw_giants` |
| 🟧 | L6 Halo de phase propre à chaque lieu | halo commun, pas par lieu |
| 🟧 | L9 Lueur qui répond par espèce | lueurs par espèce dans les zones sombres (`cell_dusk.gd`) ; pas de réponse |
| ⬜ | L10 Banc d'alevins | aucun code |
| 🟧 | L13 Parade, sommeil, fuite de groupe | dormir au gîte est une règle, son du coucher ; aucune pose de sommeil, ni parade ni groupe |
| 🟧 | L14 Sillage par carte de hauteur | ondes (`trail.gd`), carte d'écoulement (`river.gd`) |
| 🟧 | L15 Brume basse et vapeur | `mist.gdshader` ; pas de vapeur de source |
| 🟧 | L17 Éboulement qui ouvre un passage | événement « éboulis » de la Donne : annonce et son (`shore_omens.gd`) ; aucun bloc à l'image, aucun passage |
| 🟧 | L18 Marée et crue | crue et étiage selon la météo et la Donne (`water_shift`) ; aucun passage ouvert |
| 🟧 | L19 Saisons | neige et fonte dans `weather/` ; pas de floraison |

### 1.5 Vestiges crédibles (section 6 de la sélection)

| État | Élément | Preuve ou raison |
|---|---|---|
| ⬜ | Pierre taillée, carrières, terrassements | aucun code |
| 🟧 | Verre dépoli ou irisé | éclats au microscope et dans `abyss/` |
| 🟧 | Bois et acier enfouis | objets faits (`godot/props/` : tôle rouillée, béton armé, bois flotté), pas semés : aucun appel depuis le jeu |
| 🟧 | Silhouettes lisibles (bouteille, pile de pont) | piles de pont dans `opening/` ; goulot dans `props/verre_poli.gd`, pas semé |
| ✅ | Éclats de plastique au microscope | `particles.gdshader` `shard` |
| 🟧 | Rouille en trace brune | vide rouillé dans le béton (`landscape-proof.md`, `solid.gdshader`) |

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
| 🟧 | Squelette : articulations, amplitudes, posture | `tissue.rs`, `skeleton.rs` ; amplitudes peu animées |
| 🟧 | Muscles : leviers, fibres, tendons | recette format 2 ; la Trame montre leur construction sans les laisser choisir (choix écrit en Rust, `bece3f5`, pas au pont) |
| 🟧 | Marche à 0, 2, 4, 6, 8 pattes | `gait.gd` : bipède à dix pattes (chapelet) ; sans pattes non fait |

### 2.2 Locomotion

| État | Élément | Preuve |
|---|---|---|
| ✅ | Phases et facteur d'appui, loi unique d'allure | `locomotion/gait.gd` |
| ✅ | Pieds par lancer de rayon et cinématique à deux os | `locomotion/rig.gd` |
| ✅ | Colonne, queue à ressorts, tête stabilisée | `rig.gd` |
| 🟧 | Couche musculaire `joint_drive` | `joint_drive.gd`, tonus seul, pas de modèle musculaire |
| ✅ | Mouvement et limites venus de Rust (scène) (spec 005 : le pont lit les capacités) | `godot_bridge/src/{creature,walker}.rs`, `motor.gd` |
| ✅ | Relié à la partie | la rive joue la même créature (`shore/shore_stage.gd`) |

### 2.3 Voix des créatures

| État | Élément | Preuve |
|---|---|---|
| ✅ | Source-filtre d'après le corps | `audio/voice/voice_body.gd`, `voice_synth.gd` |
| ✅ | Cordes, syrinx, stridulation, clics, sac | `voice_synth.gd` |
| ✅ | Six émotions à contour tiré | `voice_gestures.gd`, `voice_proof.tscn` |
| ✅ | Branchée sur la créature qui marche | cris de la joueuse et de la chasseuse sur la rive (`creature.gd` `cry`, touche V) |

### 2.4 Passes de rendu retenues (§2.2)

| État | Passe | Preuve |
|---|---|---|
| ✅ | 1 Tramage temporel | `tone.gdshaderinc` |
| ✅ | 2 Teintes par touffes et zones | `ground.gdshaderinc`, `grass.gdshader` |
| ✅ | 3 Occlusion analytique sous la créature | `terrain.gdshader` l. 204 |
| 🟧 | 4 Vraies matières de créature avec LOD (audit monde n° 4) | `living_skin.gd` sur tout corps ; détails sous le pixel effacés et corps lointains allégés (`d72084e`), non mesuré ; pas de LOD de maillage trouvé |
| ✅ | 5 Brume structurée | `mist.gdshader` |
| 🟧 | 7 Transmittance et peau mouillée (P25, peau qui sèche) | `skin.gdshader`, `creature.gd` : mouillée par la pluie et la nage, sèche du dos au ventre ; fait et vu sur planche, stade à moitié sec peu lisible, non essayé en jeu |
| 🟧 | 8 Absorption cumulée entre corps | alpha prémultiplié dans `cell.gdshader`, pas d'absorption vraie |
| ⬜ | 9 Réfraction du fond par les cellules | aucune lecture d'écran dans `cell.gdshader` |
| ⬜ | 10 Débandage et anisotrope | aucun réglage ni shader trouvé (`project.godot`, `godot/landscape/`, `godot/creature/`) |
| ✅ | 11 Discipline de l'éclat et de la lentille | `landscape_proof.gd` (seuil 1, bloom 0) |

### 2.5 Veille textures et éclairage : les 10 ajouts

| État | Ajout | Preuve |
|---|---|---|
| 🟧 | 2 Macro-variation à trois échelles | sol : teinte, clarté et rugosité à 2, 20 et 200 m (`terrain.gdshader`, `macro_tint`, `macro_rough`) ; pas encore sur la roche |
| 🟧 | 3 Kit de matériaux par biome | teintes du lieu sur le sol des dix lieux ; matières propres à quatre lieux (`ground_kit` : gravier, terre craquelée), les six autres partagent encore les mêmes |
| 🟧 | 4 Mouillé et flaques, un seul include | deux includes (`weather/common`, `landscape/weather`) ; la créature lit la météo de la scène (`creature.gd` `_weather_step`) mais avec son propre shader |
| 🟧 | 5 Exposition, LUT, brouillard par heure ; nuit désaturée | exposition 1,22 et balance des blancs de jour (`DAY_EXPOSURE`, `DAY_BALANCE`) ; lumière, brouillard, exposition et nuit désaturée selon l'heure (`shore/day_light.gd`) ; pas de LUT |
| 🟧 | 6 Contre-jour avec ambiante transmise | `leaf_light.gdshaderinc` |
| 🟧 | 7 Normales de détail et vernis de la peau | `skin.gdshader` (CLEARCOAT), en jeu ; couleurs et mouillé repris le 23/12, brillance encore faible ; raccords aux articulations non examinés |
| ✅ | 8 Pavage hexagonal près de la caméra | `landscape/shaders/tiling.gdshaderinc`, sol et roche (`3a9b9f9`) ; au loin, deux prises au hasard (`far_pair`) ; coût non mesuré |

### 2.6 Kit de matériaux cible (30 matières)

| État | Famille | Preuve |
|---|---|---|
| 🟧 | Sols (1 à 12) | quelques matières dans `landscape/textures/mat_*` |
| 🟧 | Roche (13 à 16) | idem, partiel |
| 🟧 | Écorces (17 à 20) | idem, partiel |
| 🟧 | Ruine (21 à 24) | béton calculé (`remains.gd`) |
| 🟧 | Métal (25, 26) | tôle et fers rouillés dans `godot/props/`, pas semés ; au paysage, rouille calculée seulement |
| 🟧 | Mousse et neige (27, 28) | mousse et neige surtout procédurales |
| 🟧 | Feuilles (29, 30) | `leaf_0` à `leaf_5` |

### 2.7 Monde procédural : outils retenus (idées, pas de greffons)

| État | Technique | Preuve |
|---|---|---|
| 🟧 | Densité par pente, humidité, eau ; associations | `cover.gd`, `undergrowth.gd` |
| 🟧 | Galets roulés, éboulis par tassement | blocs de rivière (`river.gd`), gravats (`remains.gd`) |
| ✅ | Carte d'écoulement | `river.gd` (32 × 768) |
| ✅ | Radiers et vasques | `river.gd` |
| ⬜ | Affluents, lacs, « priority flood » | aucun code |
| 🟧 | Pousseurs pour buissons, secousses, arbre abattu (lot 4 « Tout réagit ») | couchage seul |
| ✅ | Bois mort, brindilles, litière | `undergrowth.gd` |
| ⬜ | Table de rivière définie en Rust | aucun code |

### 2.8 Monde procédural : les 30 éléments interactifs

Aucune règle Rust d'objet interactif n'existe. 🟧 = le décor est là, sans interaction.

| État | Élément | Preuve |
|---|---|---|
| 🟧 | 1 Galet à pousser | cailloux en décor |
| ⬜ | 2 Pierre à retourner | aucun code |
| 🟧 | 3 Brindille à casser | brindilles en décor |
| 🟧 | 4 Arbuste à secouer | baies mangées sur la rive (règle Rust), buisson qui se vide ; pas de secousse |
| 🟧 | 6 Hautes herbes pour se cacher | règle écrite (baissé dans l'herbe haute, on n'est plus vu) mais `ShoreSim.look` n'est appelé nulle part dans `godot/` : la règle reçoit une herbe rase ; à brancher |
| ⬜ | 7 Sous-bois réservé aux petits | aucun code |
| 🟧 | 9 Terrier | gîte de rochers ; mottes à creuser à côté (`shore_mounds.gd`), pas de terrier |
| 🟧 | 10 Nid | règle et repas d'œufs prêts, mais `game/trame_passage.gd` envoie une liste de nids vide ; aucun nid à l'image |
| 🟧 | 12 Gué | la profondeur décide qui passe (`landscape_stage.gd` `depth_at`) ; aucun gué garanti |
| ✅ | 15 Boire | `core_sim/src/shore.rs`, invite « Boire » |
| 🟧 | 16 Boue | son de pas dans la boue près de l'eau ; aucune règle |
| ⬜ | 17 Arbre mort à pousser | aucun code |
| 🟧 | 18 Tronc-passerelle | troncs en décor |
| 🟧 | 19 Tronc creux | idem |
| ✅ | 21 Champignons à manger | mangeables (`undergrowth.gd` `edibles`, règle `shore.rs`) |
| 🟧 | 23 Falaise et ascendance | `flight/` (démo) |
| 🟧 | 27 Vestige creux, abri | collisions et couvert contre la vue de la Coureuse (`cover`) ; pas d'intérieur |

### 2.9 Monde procédural : les 8 lots

| État | Lot | Preuve |
|---|---|---|
| ✅ | 1 La rivière vit | courant, écume, caustiques, anneaux, son de rivière, sur la rive |
| 🟧 | 2 Le sol raconte | `undergrowth.gd`, `splash.gd` ; non jugé à la main |
| ⬜ | 3 De vraies forêts | aucun âge ni arbre mort sur pied |
| 🟧 | 5 Premières actions | manger, boire, dormir, creuser les mottes ; ni pousser ni casser |
| ⬜ | 7 Eaux dormantes | aucun code |

### 2.10 Paysage (observations), polices, son, vol et nage

| État | Élément | Preuve |
|---|---|---|
| ✅ | Couronne en paquets, rameaux de vraies feuilles | `shapes.gd` |
| 🟧 | Lierre feuille par feuille, béton en éclats, terre au pied | `remains.gd` |
| ✅ | Polices Bricolage Grotesque et Atkinson (OFL, déc. 38) | `ui/fonts.gd`, OFL |
| ✅ | Paires alternatives (Young Serif, Unbounded, Onest) | `ui/fonts/` |
| ✅ | Variation à chaque son | `sound_director.gd` |
| ✅ | Détails en événements irréguliers, silences | `_update_life` |
| ✅ | Bulles, crépitements type crevettes | `sound_bank.gd` (`bubble_*`, `crackle_*`) |
| 🟧 | Rendu « enregistré » (décision 26) (palier sonore raccourci) | à juger à l'oreille |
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
| 🟧 | 4 Halo de phase et franges | halo à deux termes ; franges non constatées |
| ✅ | 5 Fond plus clair | `backdrop.gdshader`, vignettage 0,25 |
| ✅ | 6 Grains nets du cytoplasme | `cell.gdshader` (coût non mesuré) |
| 🟧 | 7 Organites moins « schéma » | flou des organites ; crêtes réduites, à juger |
| ✅ | 8 Rivales différentes | variation par individu (`v_rank`) |
| 🟧 | 9 Dire qui est dangereux | paroi et liseré ; chevrons plus petits et plus tardifs, toujours là (`marks.gd`) |
| 🟧 | 10 Calmer les effets « jeu mobile » | `food.gdshader` revu ; éclats et anneaux restent |
| 🟧 | 12 Interface : épaisseur et choix lisibles | organite désigné sur les cartes, voile de mort allégé, capuchons ; non revu à l'image |

### 3.2 Monde (15 corrections)

| État | Correction | Preuve |
|---|---|---|
| ✅ | 1 Noirs et blancs du paysage | exposition 0,95, `SCREEN`, bloom 0 |
| ✅ | 2 Pied de l'herbe | `grass.gdshader` (-0,04, `AO_LIGHT_AFFECT` 0,20) |
| 🟧 | 3 Arbres à l'échelle | rameaux recomposés (`gpu_bake.gd`) ; non revu à l'image |
| ✅ | 5 Pluie fine | `rain.gdshader` 2 mm |
| ✅ | 6 Neige en relief | surface déplacée et congères (`godot/snow/`) |
| ✅ | 7 Mousse sur trois axes | `solid.gdshader` |
| ✅ | 8 Vraie rive | `water.gdshader` `edge` 0,12 |
| 🟧 | 9 Nuit qui reste la nuit | lune et liseré (`day_light.gd`, `shore_shine.gd`), exposition 2,0 et ambiance 1,5 ; lisibilité choisie avant la noirceur |
| 🟧 | 11 Éclair depuis le nuage | énergie 1,2 ; forme non vérifiée |
| 🟧 | 13 Écailles bombées | `plate_edge` 0,34 à 0,50 au lieu de 0,10 |
| 🟧 | 14 Plans d'ouverture | commit `9c0a800` (goutte, éclat, vignettage) ; côte et étoiles non vérifiées |
| 🟧 | 15 Cratère | herbe soufflée, débris, fumée (`weather/`) ; blocs et rayons non vérifiés |

---

## 4. Propositions

### 4.1 Phase cellule

| État | Élément | Preuve |
|---|---|---|
| 🟧 | Cuvette : plan en pente, cinq zones (zones sombres et soir, boucle de jeu choix 6) | aucune zone dans `core_sim` |
| 🟧 | Champs lumière, oxygène, température, sucs, courant | température, lumière, richesse et courant par site, uniformes (`WorldConfig::site`) ; aucun champ local |
| ⬜ | Souffle du soir | aucun code |
| 🟧 | Énergie et étoffe | `rules.rs` |
| 🟧 | La forme agit (poussée, couple, appétit, défense) (spec 001) | `creature_core/src/cell/stats.rs` ; pas de défense par la forme |
| ✅ | Fenêtre des bouches (déc. 6) | `core_sim` `too_small`, allumée par `start_game` (`Complements::ALL`) |
| ✅ | Organites par le vécu (ébauches, déc. 5) | ébauches pondérées par le vécu (spec 009 §5), allumées en jeu |
| 🟧 | Battant, Cornue, Grenier, Braise | `OrganelleKind` (4) |
| ⬜ | Goûteur | aucun code |
| ⬜ | Frange | aucun code |
| ⬜ | Nasse | aucun code |
| ⬜ | Crampon | aucun code |
| ⬜ | Voile | aucun code |
| ⬜ | Écharde | aucun code |
| ⬜ | Bardeau | aucun code |
| ⬜ | Suint | aucun code |
| ⬜ | Lest | aucun code |
| ⬜ | Loge | aucun code |
| ⬜ | Suture | aucun code |
| 🟧 | Le Kyste (éditeur) (panneau maquette, spec 003) | en jeu : touche E / X à l'abri, une fois par palier (`editor/kyste.gd`) ; rien ne s'y achète, et la forme est appliquée en rouvrant l'eau faute de commande `send_reshape` |
| ✅ | Paliers et recul de vue (spec 001) | `TIER_RADIUS_UM`, `cell_proof.gd` |
| ⬜ | Grappe pluricellulaire | aucun code |
| 🟧 | Mort : vue vers une sœur, cause désignée | `lineage.rs`, `death_veil.gd` ; pas de kyste dormant |
| 🟧 | 5 à 8 espèces à niches distinctes | quatre espèces sauvages, avec tempéraments tirés (spec 009 §4) |
| 🟧 | Jeu de 1 à 12 joueurs (mis de côté, déc. 30) | `server`, `transport` ; mis de côté (décision 30) |
| ✅ | Héritage vers la créature | `CreatureBody.heir` : la forme de la cellule choisit le plan de corps (`families.rs`) |

### 4.2 Boucle de jeu

| État | Élément | Preuve |
|---|---|---|
| ✅ | Effort (déc. 22, spec 004) | `rules.rs` `BURST_*`, `send_burst` |
| ✅ | Retours de bouchée (image et son) | `game_world.gd`, `play_bite` |
| ✅ | Série et appétit | `STREAK_WINDOW`, `appetite` |
| 🟧 | Proie vivante : resserrement, tourbillon | engloutissement ; pas tout |
| ✅ | Frôlement | `graze_reward` |
| ✅ | Division, surcroît (déc. 21, spec 004 ; sœurs dans le monde) | `lineage.rs` |
| 🟧 | Perles près des dangers | perle isolée hors des amas (`forage.rs`) |
| 🟧 | Découvertes (mise au point sur une espèce) | aucun code de découverte ; guide seul |
| 🟧 | Règles de justice (1,5 s, répit) (tout s'annonce, règle des deux) | répit ; la chasseuse s'annonce puis avertit (`shore_senses.gd`), refus de manger dits ; en cellule, seule la raison du refus ; non rejoué à la main |
| ✅ | La mort coûte ce qui n'est pas transmis (déc. 3 et 20) | `lineage_tier` |
| ✅ | Première mort offerte | `Shore::spare` (`shore.rs`), testé |
| 🟧 | Courbe des vingt premières minutes | réglée (`shore/curve.rs`), pas jouée à la main |
| ✅ | Allures Calme, Vive, Rude | allure demandée à la nouvelle lignée (`lineage_pick.gd` `ask_temper`), passée à la rive (`state.temper`, `game.gd`) |
| 🟧 | Accessibilité | taille du texte, contraste, secousses, éclairs, touches, sensibilités, inversions, zones mortes (`ui/comfort_menu.gd`, `ui/bindings_menu.gd`, `ui/controls_menu.gd`) ; pas de vitesse du monde ; manette non essayée |
| 🟧 | Arbre de lignée et bilan de fin | bilan de fin affiché (`game.gd` `_show_report`) ; pas d'arbre |
| ✅ | Rivales (bots) et classement (déc. 23) | trois lignées et classement au bilan (`_ranking`) |
| ⬜ | Dix moments : séparation, ombre, renversement mis en scène (dont le renversement) | non produits |
| ✅ | Guide en jeu (ajout, décision 36) (déc. 36) | `guide.gd`, `guide_lines.gd` ; rive : `shore_lines.gd`, touches réassignées affichées |

### 4.3 Progression : les 72 déblocages (par famille)

| État | Famille (numéros) | Preuve |
|---|---|---|
| 🟧 | Deux étages Lignée et Strate | Strate faite ; pistes de Lignée non |
| 🟧 | Organites de base (1 à 10) | aucun des dix n'a sa condition de déblocage |
| ⬜ | Variantes (11 à 17) | aucun code |
| ⬜ | Membranes (18 à 21) | aucun code |
| 🟧 | Pigments et motifs (22 à 26) (livrées et parures) | 23, 25, 26 faits |
| 🟧 | Lueurs (27 à 29) | 27 et 29 faits |
| 🟧 | Sons (30 à 33) | 32 fait |
| ⬜ | Berceaux (34 à 37) | aucun code |
| ⬜ | Facultés (38 à 42) | aucun code |
| ⬜ | Parties du corps (43 à 52) | aucun code |
| ⬜ | Compétences (53 à 60) | aucun code |
| ⬜ | Cris (61 à 66) | aucun code |
| ⬜ | Peaux (67 à 72) | aucun code |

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
| ⬜ | Défis par site (trois marques) | aucun code |
| 🟧 | Profil écrit avec copie (spec 007, avec débogage) | `profile.gd` (tenu par Godot, pas par le serveur) |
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
| 🟧 | Fouissage (biomécanique ; terre à creuser, monde procédural n° 8) | mottes à tubercules creusées en jeu (`shore_mounds.gd`, force `dig_soft`) ; aucun geste des pattes ; non essayé à la main |
| 🟧 | Grimpe (biomécanique ; grimper à un arbre, monde procédural n° 22) | calcul seul |
| ⬜ | Phrase « pourquoi » chiffrée dans un éditeur | `FlightLimit` existe dans `capabilities.rs` ; la Trame montre les écarts, pas la raison d'une limite |
| ✅ | Commandes de vol et de nage en jeu | tenir « bondir » pour voler ou remonter, « se baisser » pour piquer ou plonger (`shore_stage.gd`) |
| 🟧 | Muscles visibles sous la peau (L11 : pas de fourrure au vent) | `creature_mesh/src/anatomy.rs` et tonus (`joint_drive.gd`) ; non jugé en jeu |

Les 15 organes étranges :

| État | Organe | Preuve |
|---|---|---|
| ⬜ | 1 Peau noire des radiations | aucun code |
| ⬜ | 2 Estomac à plastique | aucun code |
| ⬜ | 3 Cuirasse de métal | cuirasse ordinaire seule |
| ⬜ | 4 Flancs électriques | aucun code |
| 🟧 | 5 Outres de gaz | sac à gaz pris dans le calcul (spec 005) |
| 🟧 | 6 Voile de vent | voiles dans la recette ; la rive n'envoie à `set_updraft` que les rafales du gros temps |
| ✅ | 7 Membres en surnombre | le chapelet à dix pattes peut être l'héritière (`families::heir`) |
| 🟧 | 8 Lanternes commandées | bulbes et leurre sur la créature jouée (`organs.gd`, `organs_heritage.gd`), pâlissent avec la faim ; non commandées |
| ⬜ | 9 Gorge à échos | aucun code |
| ⬜ | 11 Venin | aucun code |
| ⬜ | 12 Grande mue | aucun code |
| 🟧 | 13 Branchies-plumes | branchies dans le calcul ; visibles sur la créature jouée selon l'héritage, sans lien avec le calcul |

### 4.5 Monde

| État | Élément | Preuve |
|---|---|---|
| ✅ | Globe et choix du site | `globe/`, `game.gd` |
| 🟧 | Terre vers 6200 (mer, glaces) (vraie Terre après les humains, déc. 13) | données du globe ; chronologie peu montrée |
| 🟧 | 1 Les Rues-Basses | globe, son, accueil, règles (`SiteModifiers`), climat, rive propre (`place.gd`), jour tiré (`shore_deal.gd`) ; ni espèces ni dangers propres |
| 🟧 | 2 La Mare de Fonte | idem |
| 🟧 | 3 La Fosse Rouge | idem |
| 🟧 | 4 Les Cheminées | idem |
| 🟧 | 5 La Saumure | idem |
| 🟧 | 6 Le Marais Affaissé | idem |
| 🟧 | 7 Le Lagon Blanc | idem |
| 🟧 | 8 La Nappe Irisée | idem |
| 🟧 | 9 Le Lac à Deux Eaux | idem |
| ⬜ | Cinq organites de site | aucun code |
| 🟧 | Famille de huit pièces de vestiges (béton en blocs et dalles encroûtés) | dalle, mur, semelle (`remains.gd`) ; les objets de `godot/props/` ne sont pas semés |
| ✅ | Du site aux règles | `core_sim` `SiteModifiers`, passé par `start_game` |
| ⬜ | Héritage selon le site | aucun code |
| ⬜ | La Cuvette déclinée par site | aucun code |

### 4.6 Ouverture

| État | Élément | Preuve |
|---|---|---|
| ✅ | Descente continue de l'orbite à la cellule | `opening/`, jouée par `game.gd` |
| ✅ | Trois lignes de texte | `opening_proof.gd` |
| ✅ | Entière la première fois, puis courte ; passable | `game.gd` `_knows_opening` |
| ✅ | Son de l'ouverture | `audio/ambience/opening_soundtrack.gd`, chargé par `opening_proof.gd` |

### 4.7 Le jeu complet

| État | Élément | Preuve |
|---|---|---|
| 🟧 | Âge I, la Goutte | jouable avec fin, bilan, Étiage et Trame ; rythme adouci après l'essai de Tom, non rejoué à la main |
| 🟧 | Âge II, le Souffle (première nuit, déc. 51) | première nuit et jours suivants, chasseurs, temps et événements tirés (`shore_deal.gd`) ; rien au-delà |
| ⬜ | Âge III, l'Écho (arc en cinq âges, provisoire, déc. 40) | aucun code |
| ⬜ | Âge IV, l'Empreinte | aucun code |
| ⬜ | Âge V, l'Autre (Lamelles, Legs) (déc. 46 et 47) | aucun code, pas même les Lamelles |
| ⬜ | Trois souches, cinq milieux, Disette (déc. 41) | aucun code |
| 🟧 | Couvée, choix de son petit, partenaire (ponte à l'aube ; déc. 42, spec 008 critère 8) | ponte et choix à l'aube (`brood.rs`, `brood_view.gd`) ; pas de partenaire |
| 🟧 | Six chasseurs (Affût, Coureuse, Éventail, Aplomb, Pilleuse, Rivale) | Coureuse, Affût et Aplomb en règle et posés sur la rive (`shore_cast.gd`, `beast_motor.gd`) ; Affût et Aplomb jamais vus à l'image ; les trois autres absents |
| ✅ | Dangers : faim, soif, froid, chaleur | `core_sim/src/vitals.rs`, `shore.rs` |
| 🟧 | Dangers du monde : tempête, froid, visibilité | froid, pluie, brume qui réduit la vue des chasseurs (`omens.rs`) ; tempête sans règle |
| 🟧 | Chute, noyade, maladie, zone irradiée, nuit | chute, noyade, maladie de plaie, nuit, eau croupie (mares passées à la règle quand l'Affût est tiré) ; pas de zone irradiée ; non essayé à la main |
| ✅ | Menu principal (déc. 49) | `game/main_menu.gd` avec Crédits ; la première ouverture va droit au jeu (`game/first_run.gd`) |
| 🟧 | Nouvelle lignée (globe, allure, nom) | globe et allure ; pas de nom |
| 🟧 | Sauvegarde automatique, trois lignées, migrations (déc. 48, spec 008 critère 9 ; reprise complète sans test) | trois lignées au choix, une partie par lignée (`game/lineage_pick.gd`) ; reprise sans test, pas de migration |
| 🟧 | Options (image, son, commandes, accessibilité) (touches modifiables) | verre, taille, volume, guide, réduction, confort, touches réassignables, panneaux Commandes et Image ; guide de la rive aux touches réelles ; non essayé à la main ([page](systemes/options-commandes-image.md)) |
| ✅ | Pause, fin, crédits | pause, bilan, fins de nuit, crédits (`ui/credits_menu.gd`) |
| 🟧 | Musique : motif de quatre notes | `audio/music/` ; joue dès le menu, scène du globe, bascules sur la mesure ; à écouter |
| 🟧 | Récompenses par âge | six dépôts en cellule, trois sur la rive (`progress/catalog.gd`) ; rien au-delà |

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
| ⬜ | Lien avec la partie (écosystème, mutation et extinction en partie) | aucune crate ne dépend d'`eco_sim` |

### 003 HUD « Membrane »

| État | Critère | Preuve |
|---|---|---|
| ✅ | Shader de verre, trois niveaux, composants (interface « Membrane », déc. 15) | `shaders/ui/glass.gdshader`, `ui/` |
| ✅ | HUD, pause, options, scène de démonstration | `cell_hud.gd`, `hud_proof.tscn` |
| 🟧 | Contraste 4,5:1 et réfraction mesurés | `hud-membrane.md`, non revérifié |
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
| ⬜ | Dents, queue et mains préhensiles, maîtrise, « il manque tant » (maîtrise 0 à 100, corps et compétences) | aucun code |

### 006 Météo

| État | Exigence | Preuve |
|---|---|---|
| ✅ | État, directeur, rendu, `weather_proof` | `weather/` |
| ✅ | Globaux `wx_*` dans `project.godot` | section `[shader_globals]` |
| ✅ | Six événements rares | `director.gd` |
| 🟧 | Règles portées en Rust | temps du jour tiré et froid en Rust (`core_sim::deal`, `omens.rs`) ; directeur de météo, sol glissant et pluie qui couvre les pas hors règle |
| ✅ | Météo ajoutée aux autres scènes | dans le paysage et sur la rive (`landscape_proof.gd`, `shore_stage.gd` `_set_weather`) |

### 007 Déblocages

| État | Exigence | Preuve |
|---|---|---|
| ✅ | Écran Strate depuis la pause et le globe | `progress.gd` |

### 008 Créature jouable (critères « fini quand »)

| État | Critère | Preuve |
|---|---|---|
| ✅ | 1 D'un seul tenant, du globe au bilan | `game/game.gd` : menu, globe, ouverture, cellule, bilan, passage, rive, fin |
| 🟧 | 2 Déterminisme | `core_sim/tests/shore.rs` sur 3 000 pas, pas sur 10 minutes |
| ✅ | 3 Le corps décide | test `motion_reaches_what_the_body_allows` (`walker.rs`) |
| ✅ | 4 La Coureuse est juste | avertissement et fuite testés sur 200 graines (`the_first_meeting_comes_early_and_can_be_fled`, non relancé) |
| 🟧 | 5 Le courant porte (le courant porte joueuse et chasseuse ; monde procédural n° 11 et lot 6) | test `deep_water_carries_and_slows` ; traversée par le gué non testée |
| ✅ | 6 La nuit compte | test `a_night_outside_kills_and_the_den_saves` |
| 🟧 | 7 Toujours finissable | gîte cherché sur la rive d'en face (`den.gd`) ; aucun essai sur 200 graines, pas de ponte |
| 🟧 | 10 Manette et clavier (HUD compris, spec 003) | commandes déclarées pour les deux (`shore/controls.gd`) ; manette jamais essayée |
| 🟧 | 12 Plaisir (Tom) (test des cinq questions, boucle de jeu) | deux essais de Tom le 22/12 (« bonne ébauche », puis « on est sur la bonne voie ») ; le test des cinq questions n'est pas fait |
| ✅ | Passage depuis la cellule, `inherit` (Étiage court, déc. 52) | Étiage joué et première inspiration tenue (`game/ebb.gd`), puis héritage (`CreatureBody.heir`) ; pas d'essai à la manette réelle |

### 011 à 016 et chantiers ouverts depuis le 22 (hors retours de Tom, plus bas)

| État | Élément | Ce qu'on trouve |
|---|---|---|
| ✅ | 011 La Trame : écran à la sortie de l'eau, corps composé, sens et régime sur la rive | `game/trame_passage.gd`, `editor/trame.gd`, `set_build` |
| ✅ | 012 La Donne : chasseurs, plantes, gîtes, temps et annonces tirés par partie | `shore/shore_deal.gd`, `set_cast` |
| 🟧 | 012 Événements visibles (troupeau, carcasse, éboulis, éclosion) | phrase et son ; aucune image ([page](systemes/la-donne.md)) |
| ⬜ | 013 Spec des branchements de la rive (pluie qui couvre les pas, temps sur le corps) | spec à écrire ; règle à écrire |
| 🟧 | Sons prêts, non branchés : manger et boire en gestes, sillage, déterrage, petites bêtes, frottement et choc | dans `godot/audio/ambience/`, aucun appel depuis le jeu ; jamais écoutés |
| 🟧 | Chargement : cache disque de la rive et chauffe des shaders à tous les âges | travail dans `out/essaim/dir-technique/` (arbres à part), pas dans le dépôt |
| 🟧 | Pont et version jouable à jour avec HEAD | DLL et `out/jouable` à `77e2deb` : ni la caméra, ni les murs, ni le sillage, ni les petites bêtes, ni les mottes, ni la Trame en quatre temps, ni les pattes, ni la vitesse corrigées n'y sont |

---

## 6. Décisions

Une décision absente de ce tableau est suivie par la ligne de son sujet, ailleurs dans ce fichier (renvoi « déc. N »).

| État | N° | Décision | Preuve |
|---|---|---|---|
| ✅ | 1 | Commencer par la cellule | jeu |
| 🟧 | 2 | Même lignée par défaut à plusieurs | pas de multijoueur jouable |
| ✅ | 4 | Jalon 1 au quatrième palier | palier 6 : bilan puis sortie de l'eau (`game.gd`) |
| ✅ | 7 | Pilotage par direction voulue | `motion.rs` |
| ✅ | 8 | Godot 4.7.2, gdext 0.5.6 | remplacée pour Godot par l'ADR 0004 : 4.8 ; gdext 0.5.6 gardé |
| ✅ | 9 | Aucun code de Thrive | aucun |
| 🟧 | 10 | Aucune dépendance Steamworks ; programme séparé | `steam.rs` vide, pas de programme |
| ✅ | 12 | Design dans `docs/propositions/` | dossier |
| 🟧 | 16 | Explosion de 2200, vestiges | texte et quelques vestiges |
| ✅ | 18 | Dessus puis troisième personne | dessus en cellule, troisième personne sur la rive |
| 🟧 | 25 | Abysses : éclair adouci | option de démonstration non appliquée |
| 🟧 | 28 | Recette format 2 et motifs par réaction-diffusion | recette oui ; motifs cuits (`bake_skin.py`), peu en jeu |
| 🟧 | 35 | Corps étranges justifiés | document seulement, sauf six pattes |
| 🟧 | 43 | Mort d'une créature | la mort ramène le même corps à la rive (décision 55) ; rien n'est perdu |
| ✅ | 44 | Dureté, allures | avertissement de 1,8 s et trois allures au choix (`lineage_pick.gd`) |
| ✅ | 45 | Souffle seul à l'écran | souffle en permanence, un anneau seulement sous 40 %, le corps le montre avant (`shore_hud.gd`, `shore_stage.gd`) |

---

## 7. Demandes de Tom pas encore servies

Les numéros renvoient aux décisions.

| État | Demande | Ce qu'on trouve |
|---|---|---|
| 🟧 | Le lieu de naissance change eau, nourriture, dangers (14) (choix 8, déc. 14) | rive propre à chaque site (`landscape/place.gd`), places de nourriture tirées ; valeur nutritive et dangers identiques |
| ✅ | Déblocages et écran de complétion (33) (Strate à cinq couches et carnet ; boucle de jeu, progression) | Strate à cinq couches, silhouettes et pourcentage global (`game/progress/finds.gd`, `ui/strate/`) ; pas de carnet |
| 🟧 | L'ouverture suit le site choisi (29) | arrivée au bon point de la Terre avec nuages, sol, eau et relief du lieu (`place.gd`, `opening_proof.gd`) ; pas jouée de bout en bout à la main |
| 🟧 | Chasseurs et espèces minimales par site (24) (spec 002 : aucun plancher dans `site.rs` ni `world.rs`) | la Donne garde un chasseur dehors et une nourriture atteignable (tests sur 200 graines) ; aucune espèce d'`eco_sim` par site |
| 🟧 | Abysses noirs, bioluminescence (25, 19) (lumière du vivant en cellule) | lueurs en zones sombres dans le jeu ; noir profond seulement dans `abyss/` |
| ✅ | Faune étrange de l'an 6200 (32) (voiles, yeux en plus, dix pattes, antennes, leurre, branchies) | quatre plans de corps inédits ; organes hérités sur la créature jouée et la chasseuse ; tirage par graine à part (ligne « Faune tirée ») |
| 🟧 | Voix des créatures (37) | déduite du corps, de l'état et du genre du chasseur (`voice_body.gd`) ; régime et bouche pas passés ; jamais écoutée |
| 🟧 | Météo par région avec conséquences (39) (déc. 39, spec 006 ; aurore, étoiles filantes, météorite visibles la nuit) | climat du site, temps du jour tiré, événements annoncés ; froid et pluie dans la règle ; non essayé en jeu de bout en bout |
| 🟧 | Détail selon la taille (27) (déc. 27) | paysage réglé sur la taille de la créature ; décor de la cellule |
| 🟧 | Lieu caché (17) (l'Anneau Muet) | lueur de nuit au sud-ouest de la baie d'Hudson sur le globe, fiche « Sans nom », rive irradiée (`silent_ring`) ; jamais cliqué à la main, pas de règle d'irradiation ni de mémoire dans la sauvegarde |

---

## Optimisation, reportée

Décision de Tom : après l'intégration complète. Hors des comptes « à faire ».

| État | Origine | Élément | Preuve |
|---|---|---|---|
| ⬜ | 2.4 | 12 Géants en demi-résolution | aucun code |
| 🟧 | 2.4 | 13 Indirect en demi-résolution et mesure | GI en demi-résolution faite (`project.godot`) ; son gain seul n'est pas mesuré (`optimisation/mesures.md`) |
| ⬜ | 2.5 | 1 BC7 et couverture alpha dans les mips | `gpu_bake.gd` : `generate_mipmaps` sans `compress` |
| 🟧 | 4.4 | Niveaux d'animation selon la distance | corps lointains allégés et corps hors champ sautés (`d72084e`, `c6c61d3`) ; non mesuré en jeu |
| 🟧 | spec 003 | Coût sous 1 ms à chaque niveau | niveaux allégé et minimal non mesurés |
| 🟧 | déc. 11, déc. 85 | Photoréaliste à 30 images/s au moins (33,3 ms ; 60 n'est plus un critère de refus) | mesurée le 22/12 à 19 h 07 (`10c48f0`) : « moyen » 14,7 ms, « élevé » 21,0 ms ; 28 ms au parcours en « ultra », réglage de Tom ; au calme le 23/12 à 6 h 29 (`2811b3a`), banc de la rive : 11,1, 15,1 et 22,2 ms en « ultra » (5 images sur 453 au-dessus de 33,3) ; vrai jeu en « élevé » : 18 à 23 ms, à-coups de 100 à 340 ms (`studio/perf.md`) |

---

## Ajouts de Tom du 22 décembre

| État | Élément | Ce qu'on trouve |
|---|---|---|
| ✅ | Neige volumétrique : épaisseur réelle, le corps s'y enfonce | `snow/snow.gd` : manteau à congères, surface déplacée près de la créature, enfoncement selon la masse ; ralentissement et coût à porter en Rust (`out/essaim/vague-10/besoins-pont.md`) |
| 🟧 | Neige détruite par la créature : sillon du corps, empreintes profondes, neige poussée et projetée, traces qui se recomblent sous la chute | fait et vu sur captures (`snow/snow_map.gd`, `spray.gd`) ; poudre au battement d'ailes et neige des branches peu visibles, boue et herbe : le corps couche l'herbe seulement |
| 🟧 | Ailes sans traversée du corps : collisions voiles/corps/sol au repos, au pliage et en vol | à moitié : aile fermée propre sur planche (`9d467f0`) ; contact à l'atterrissage et piqué faux, 1,5 cm de traversée sous l'eau, rayons qui se croisent ; chantier en cours (`veil_cloth.gd`, `wing_pose.gd`) ; non revu en jeu |
| 🟧 | Voiles et peaux simulées comme un tissu : tension, plis, flottement au vent et à la vitesse, inertie au battement | ailes : fait et vu sur planche (`veil_cloth.gd`, `veil_rig.gd`, `wing.gdshader`) ; atterrissage et piqué à finir ; nageoires non simulées ; vent fort sur la rive à juger |
| 🟧 | Peau souple : glissement sur les muscles, plis aux articulations, tremblement des chairs à l'impact | fait et vu sur planche pour les plis (`soft_flesh.gd`, `skin.gdshader`) ; chair à l'impact trop discrète, à juger en film ; non essayé en jeu |
| ✅ | Recette format 3 : bouche, yeux, régime, `compose`, sens mesurés | la Trame appelle `TrameSim.compose` (`game/trame_passage.gd`, `editor/trame.gd`) et la rive reçoit les sens (`set_build`) |
| 🟧 | Faune tirée par graine : chasseurs, espèces, robes | chasseurs tirés et teints en jeu (`shore_cast.gd`) ; `species_body` (les espèces) n'est appelé nulle part en jeu ([page](systemes/creatures-faune.md)) |
| 🟧 | Yeux crédibles : paupières, éclat de nuit, une orbite par œil | fait, en jeu sur la rive ; vu sur planche (`e8f7826`), pas jugé en jeu ([page](systemes/creatures-peau.md)) |
| 🟧 | Pattes traînées en vol, genoux sans à-coups | vol et pas vus sur planche (`431a2bc`) ; galop et nage en chantier ([page](systemes/creatures-pose-et-allures.md)) |
| ✅ | Animation de construction du corps | `creature/build/body_build.gd`, jouée dans la Trame (`trame_stage.gd`, `trame_breath.gd`), vue sur les captures |

## Retours de l'essai de Tom du 22 décembre au soir

Source : `docs/propositions/retours-tom-2212-soir.md`. Une ligne par retour.

| État | Retour | Où on en est |
|---|---|---|
| 🟧 | Trame : le squelette d'abord (queue, pattes, taille, bipède ou quadrupède) | quatre temps à l'écran (`c2e8c28`), os au temps 1 sans aucun choix ; taille, pattes, muscles, chair, cuir écrits en Rust (`bece3f5`), pas au pont ; queue, appuis, forme des jambes à écrire |
| 🟧 | Trame : muscles et peau construits ensuite sur ce squelette | construction jouée au temps 2 ; choix de chair pas au pont ni à l'écran ; non essayé à la main |
| 🟧 | Trame : plus rien à travers le corps | repères du côté caché non dessinés (`c2e8c28`) ; vu sur captures, non essayé à la main |
| ⬜ | Trame : placer librement les yeux et la bouche | quatre lignes à crans ; zones libres (`senses.rs`), `TrameSim.spots` et visée à écrire ([plan](systemes/trame-squelette-dabord.md)) |
| ⬜ | Trame : couleur et personnalisation | temps « Robe » sans choix ; essai rangé hors dépôt (`out/essaim/dir-jeu/robe`) |
| 🟧 | Trame : éditeur jugé buggé | refait en quatre temps ; aucun défaut nommé confirmé ni rejoué à la main |
| 🟧 | Quadrupède trop rapide (13,8 m/s) | plafond à 9,5 m/s en Rust (`077582b`) ; pas dans la DLL du jeu |
| 🟧 | On passe sous la montagne (joueur) | plus de blessure (`aa60b76`, garde-fou) ; la cause (rayons du sol, `creature.gd` `_floor_under`) n'est pas corrigée |
| ⬜ | Les chasseurs passent sous la montagne | rien de fait : même cause |
| ⬜ | Collisions sur tout le décor (enjamber, monter, être arrêté) | règle écrite (décision 91) ; `landscape/obstacles.gd` et le déplacement à écrire |
| 🟧 | Murs invisibles | pierres dégagées autour du gîte corrigées (`drop_cleared`) ; rayons des ruines et `features.clear` non revus |
| 🟧 | Pattes qui tressautent à l'arrêt | règle écrite en Rust et GDScript (`4c4f186`) ; la pose Rust par défaut attend la DLL |
| 🟧 | Un son de pas à chaque tressautement | garde-fous (`27f13fd`) ; `shore_stage.gd` `_on_step` ne passe pas le point de pose ; `footfall` vrai pas attend la DLL |
| 🟧 | Sons de mouvement aigus et saturés | aigus et voix plafonnés, mesurés ; jamais écoutés |
| 🟧 | La caméra traverse le décor | jamais sous le terrain ni à travers pierres et gîte (`113ae8b`, `05d6c0a`) ; vu au pilote, non essayé à la main |
| 🟧 | Sortie de l'eau : une petite ombre et son sillage | image en jeu (`game/ebb.gd`, `669eec4`), non jugée à la main ; son du sillage pas branché |
| 🟧 | Effets d'objectif absents ou invisibles en « ultra » | profondeur de champ, halo, vignettage, grain présents et discrets ; flou de mouvement, franges, reflets et réglage par effet en patch non commité (spec 016, jugé « à corriger ») |
| ⬜ | Rendu réaliste : dresser depuis les fiches la liste fait / manquant, avec coût | la liste d'ensemble n'est pas dressée |
| 🟧 | Monde trop vide : bêtes et choses à faire (première tranche) | petites bêtes (`shore_critters.gd`) et mottes (`shore_mounds.gd`) branchées, non essayées à la main |
| ⬜ | Monde trop vide : carcasse visible, nids, troupeau, volées, poissons, libellules | plan écrit ([page](systemes/rive-monde-vivant.md)), rien de codé |
| ⬜ | Monde trop vide : proies, happer en vol, découvertes, rivaux, congénère | spec puis règle à écrire (tranche 2) |
| 🟧 | Manger et boire à refaire | geste, pose de la bouche et peau en cours (`feeding.gd`, non commité) ; la rive n'appelle pas `feed` |
| ✅ | Console inondée par l'herbe | lot annulé (`45d8812`) |
| ✅ | Écrire la console dans un fichier | `JOUER.cmd` écrit `out/console/` (`9faee4c`) |
| ⬜ | Sauvegarde de la rive écrite très souvent | cause trouvée (`game/save_file.gd` récrit un contenu identique) ; rien de corrigé |
| 🟧 | Objets non libérés à la fermeture | `bake/video.gd` corrigé ; un `Node2D` orphelin reste à nommer |
| 🟧 | D'abord finir la passe d'optimisation | lots de nuit commités ou retirés ; mesure finale au calme faite le 23/12 à 6 h 29 : un quart de temps d'image en moins (`studio/perf.md`) ; restent les à-coups de script et de shader |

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
| ❌ | 7 | Outil 3D « bob » | non installé (exécutable Linux seul) — annulé le 22 déc. : irréalisable ici (exécutable Linux seul) |

Voir [ETAT.md](ETAT.md) pour la vue d'ensemble et [ROADMAP.md](ROADMAP.md) pour les jalons.
