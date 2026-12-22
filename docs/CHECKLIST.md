# Checklist des recherches et des idées

État au commit `529d4ec`, le 22 décembre 2026, **plus les fichiers non commités** (`creature_mesh`, `godot_bridge`, `locomotion`, `creature`). La lecture a commencé au commit `9c0a800` ; la Strate, la météo et le paysage ont été commités pendant ce temps.

Établie en lisant le code. Ni Godot ni cargo n'ont été lancés : ✅ veut dire « le code est là et branché dans le jeu ou dans une scène », pas « rejoué ».

## Légende

- ✅ utilisé et fini (dans le code, et visible ou vérifiable dans le jeu ou une scène)
- 🟧 commencé ou à moitié (démonstration seule, partiel, ou pas relié au jeu)
- ⬜ pas encore utilisé (document seulement)
- ❌ écarté
- **(en cours)** : dossier que d'autres agents modifient en ce moment (`landscape`, `weather`, `game/progress`, `ui/strate`, `locomotion`, `creature`, `godot_bridge`, `creature_mesh`). À revérifier.

« Le jeu » = `scenes/game.tscn`. Chemins : `godot/` et `crates/` sont omis quand le nom suffit.

## Synthèse

Nombre de lignes. Un même sujet revient dans plusieurs sources : les totaux comptent des lignes, pas des fonctions distinctes. Le tableau des fichiers 01 à 38 n'est pas compté.

| Section | ✅ | 🟧 | ⬜ | ❌ | Total |
|---|---|---|---|---|---|
| 1. Sélection des idées | 22 | 39 | 36 | 8 | 105 |
| 2. Études | 27 | 48 | 39 | 4 | 118 |
| 3. Audits | 12 | 15 | 0 | 0 | 27 |
| 4. Propositions | 23 | 61 | 67 | 0 | 151 |
| 5. Specs | 26 | 11 | 14 | 0 | 51 |
| 6. Décisions | 14 | 23 | 15 | 0 | 52 |
| 7. Demandes de Tom | 0 | 8 | 4 | 0 | 12 |
| **Total** | **124** | **205** | **175** | **12** | **516** |

## Les 15 éléments ⬜ ou 🟧 qui rapporteraient le plus

1. **La créature jouable « première nuit »** (spec 008) : aucun `core_sim/shore` ; toutes les briques existent à part.
2. **Créature calculée en Rust dans le vrai paysage** : `walker.gd` est encore une capsule, alors que `locomotion_proof` a os, peau et voix.
3. **Jouer à la main, clavier et manette, et régler** (spec 008 critère 12, boucle §9) : jamais fait.
4. **Sauvegarde et reprise** (décision 48) : aucune partie n'est sauvegardée.
5. **Le site change les règles** (décision 14) : `core_sim` et `server` ignorent le site.
6. **Fenêtre des bouches** (décision 6) : `can_eat` n'a que le seuil haut.
7. **Fin de phase et bilan** (décisions 4 et 23) : une partie ne se termine pas.
8. **Caractères d'espèces** : une seule conduite dans `behavior.rs`.
9. **Zones, creux sombre et soir** : la bioluminescence (décision 19) reste en démonstration.
10. **Ébauches liées au vécu** (décision 5) : tirées au hasard parmi quatre organites.
11. **Écosystème relié au jeu** (spec 002, décision 24) : `eco_sim` n'a aucun utilisateur.
12. **Météo portée en Rust et avec conséquences** (spec 006) : GDScript, scène à part.
13. **Voler et nager dans les règles** (décision 31) : `flight_proof` seulement.
14. **Caustiques et ombres de nuages** : aucun code, coût faible, gain visuel net sur l'eau et le relief.
15. **Sons du paysage** (pas selon le sol, silence qui trahit, vent, pluie) : aucun son dans `landscape`.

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
| ⬜ | C6 Diatomées | genre tiré dans `cell_proof.gd`, remplacé en jeu par les quatre sortes Rust |
| ⬜ | C7 Grains de pollen | aucun code |
| 🟧 | C8 Mort qui nourrit | lambeaux et nuage (`cell_proof.gd` `_mourn`) ; aucune nourriture rendue en Rust |
| ⬜ | C9 Bactéries grignoteuses | aucun code |
| ✅ | C10 Nuée de bâtonnets | `particles.gdshader` (`rods`) |
| ⬜ | C11 Biofilm selon la salinité | aucun code |
| ✅ | C12 Particules browniennes | `particles.gdshader` |
| ✅ | C13 Optique imparfaite | `lens.gdshader` (`dust`, grain) |
| ✅ | C14 Mise au point qui respire | `lens.gdshader`, `particles.gdshader` |
| 🟧 | C15 Aberration et barillet | aberration faite (`lens.gdshader`) ; pas de barillet |
| ⬜ | C16 Bulles d'oxygène | aucun code |
| 🟧 | C17 Verre roulé (abri) | éclats en décor (`particles.gdshader`) ; pas d'abri en Rust |
| ⬜ | C18 Éclats colonisés | aucun code |
| ⬜ | C19 Pluie de nourriture | aucun code (`forage.rs` : nappes fixes) |
| ⬜ | C20 Goutte et courant de fond (événement) | courant visuel seul, pas d'événement |
| 🟧 | C21 Ombre géante | silhouettes floues permanentes (`_draw_giants`) ; pas d'événement |
| ⬜ | C22 Nuit soudaine | aucun code |
| 🟧 | C23 Éclair bleu au contact | éclats (`cell_proof.gd`), alarme dans `abyss/` seulement |
| 🟧 | C24 Pouls selon l'énergie | son `pulse` lié au danger, pas à l'énergie (`sound_director.gd`) |
| ✅ | C25 Voix de la membrane | bouchées, effort, halètement, choc (`sound_director.gd`) |

### 1.2 Paysage et créature (25)

| État | Idée | Preuve |
|---|---|---|
| 🟧 | P1 Vent à plusieurs échelles | `wind.gdshaderinc` (en cours) ; aucun bruissement |
| ⬜ | P2 Caustiques | aucun code dans `landscape/shaders` (en cours) |
| ✅ | P3 Eau qui absorbe | `water.gdshader` (`absorb`) |
| ✅ | P4 Reflets du ciel | `water.gdshader` (`reflection_steps`) |
| ✅ | P5 Sol sec, mouillé, boueux | `terrain.gdshader`, `weather.gdshaderinc` |
| 🟧 | P6 Pluie et pas dans l'eau | anneaux et ondes (`walker.gd`, `water.gdshader`) ; pas d'éclaboussures ni de son |
| ⬜ | P7 Ombres de nuages | aucun code |
| ✅ | P8 Feuilles translucides | `leaf_light.gdshaderinc` |
| ✅ | P9 Ciel et heure dorée | `sky.gdshader`, `glsl_clouds.gd` |
| 🟧 | P10 Nuit étoilée et Voie lactée | `weather/shaders/sky.gdshader` seulement |
| ⬜ | P11 Lumière du vivant | rien au paysage ; `abyss/` est en phase cellule |
| ✅ | P12 Végétation qui plie | `grass.gdshader` (`crush`), `foliage.gdshader` |
| 🟧 | P13 Sillons et empreintes | `trail.gd` ; empreintes peu lisibles (`landscape-proof.md`) |
| ⬜ | P14 Pas selon le sol | aucun son dans `landscape` |
| ⬜ | P15 Silence qui trahit | aucun code au paysage |
| 🟧 | P16 Mousse et lichen | mousse (`solid.gdshader`) ; pas de lichen |
| ⬜ | P17 Croûte calcaire | aucun code |
| ⬜ | P18 Tessons au sol | cailloux oui, pas de tessons |
| ⬜ | P19 Bouteille irisée | aucun code |
| ⬜ | P20 Strate humaine dans la falaise | aucun code |
| 🟧 | P21 Nuées d'insectes | `undergrowth.gd` `_flying` ; pas de son ni de papillons |
| 🟧 | P22 Ce qui vole (poussière, pollen, aigrettes) | `fauna.gdshader` ; aigrettes dans `flight/` seulement |
| 🟧 | P23 Souffle et clignement | souffle (`locomotion/creature.gd`) ; aucun clignement |
| 🟧 | P24 Regard qui suit | `rig.gd` `_advance_gaze` (démonstration, cible non lue de Rust) |
| 🟧 | P25 Peau mouillée qui sèche | `skin.gdshader` `wetness` fixé par préréglage, ne sèche pas |

### 1.3 Couches de détail selon la taille (16 rangées)

| État | Couche | Preuve |
|---|---|---|
| 🟧 | Organites et membrane (minuscule) | jeu de cellule ; pas de bascule avec la créature |
| 🟧 | Bactéries, diatomées, ciliés | bâtonnets seuls |
| ✅ | Optique de microscope (cellule seule) | `lens.gdshader` |
| 🟧 | Pollen orné | points qui volent seulement |
| 🟧 | Poussière dans les rayons | `fauna.gdshader` (en cours) |
| ⬜ | Collemboles, tardigrades | aucun code |
| 🟧 | Moucherons, larves, vers, cloportes | moucherons et un scarabée (`undergrowth.gd`) |
| 🟧 | Sable et petits tessons | `grain`, `pebbles` (`detail_layers.gd`) ; pas de tessons |
| 🟧 | Rosée, ménisques | rosée en points (`landscape-proof.md`, code `cover.gd`) |
| ✅ | Brins et feuilles mortes | couches `micro`, `litter` |
| ✅ | Empreintes fines | couche `prints` |
| ⬜ | Clignement et frissons des autres | aucune autre créature au paysage |
| 🟧 | Branches et arbres qui plient | buissons seuls |
| 🟧 | Nuages, horizon, relief lointain | `relief`, `canopy` ; pas d'ombres de nuages |
| ⬜ | Grands vols, hordes au loin | aucun code |
| ⬜ | Sons fins selon la taille | aucun code |

### 1.4 « Plus tard » (20)

| État | Idée | Preuve |
|---|---|---|
| 🟧 | L1 Sillon de division avec fuseau | étranglement à la division (`game_world.gd`), sans fuseau |
| ⬜ | L2 Blessure qui se referme | blessure visuelle brève, sans guérison liée aux réserves |
| ✅ | L3 Membrane qui frémit et pseudopodes | `cell.gdshader` (pseudopodes) |
| 🟧 | L4 Flagelle, cils, rotifère | cils en vagues ; pas de rotifère |
| ✅ | L5 Grands organismes flous en fond | `_draw_giants` |
| 🟧 | L6 Halo de phase propre à chaque lieu | halo commun, pas par lieu |
| ⬜ | L7 Gel, contamination, vortex | aucun code |
| ⬜ | L8 Édifices de sédiments des parties | aucun code (la carotte de la Strate est un écran) |
| 🟧 | L9 Lueur qui répond par espèce | `abyss/` seulement |
| ⬜ | L10 Banc d'alevins | aucun code |
| 🟧 | L11 Muscles sous la peau, fourrure au vent | gonflement (`joint_drive.gd`), duvet (`down.gdshader`), en démonstration |
| ⬜ | L12 Boue qui colle, toilettage | saleté fixe dans `skin.gdshader`, aucune règle |
| ⬜ | L13 Parade, sommeil, fuite de groupe | aucun code |
| 🟧 | L14 Sillage par carte de hauteur | ondes (`trail.gd`), carte d'écoulement (`river.gd`) |
| 🟧 | L15 Brume basse et vapeur | `mist.gdshader` ; pas de vapeur de source |
| ⬜ | L16 Lianes-cordes | aucun code |
| ⬜ | L17 Éboulement qui ouvre un passage | aucun code |
| 🟧 | L18 Marée et crue | `river.rise` (touche 0, `weather_hook.gd`) ; aucun passage ouvert |
| 🟧 | L19 Saisons | neige et fonte dans `weather/` ; pas de floraison |
| 🟧 | L20 Site irradié | préréglage dans `eco_sim/src/site.rs` seulement |

### 1.5 Écartées (section 5) et vestiges crédibles (section 6)

| État | Élément | Preuve ou raison |
|---|---|---|
| ❌ | Doublons entre fichiers | une version suffit |
| ❌ | Acier, tours, lampe, satellite | non crédibles 4 000 ans |
| ❌ | Virus visibles, nectar bactérien | scientifiquement faux |
| ❌ | Fluides, verre réfractant, incendies, hordes | trop coûteux |
| ❌ | Carcasses et mouches | trop macabre |
| ❌ | Objets dorés ou orange | couleurs réservées |
| ❌ | Gravures-indices, jungle réactive | proche d'autres jeux |
| ❌ | Micro-effets de menu | hors sobriété |
| ⬜ | Pierre taillée, carrières, terrassements | aucun code |
| ⬜ | Céramique, faïence, grès | aucun code |
| 🟧 | Verre dépoli ou irisé | éclats au microscope et dans `abyss/` |
| ⬜ | Or, bronze, cuivre | aucun code |
| ✅ | Béton en blocs et dalles encroûtés | `remains.gd` (mousse) |
| ⬜ | Charbon et suie | aucun code (hors parure « suie ») |
| ⬜ | Bois et acier enfouis | aucun vestige de ce genre |
| ⬜ | Aluminium, plastiques enfouis, fonte | aucun code au paysage |
| 🟧 | Silhouettes lisibles (bouteille, pile de pont) | piles de pont dans `opening/` ; pas de bouteille |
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
| 🟧 | Muscles : leviers, fibres, tendons | recette format 2 ; pas d'éditeur |
| 🟧 | Vol et plané (charge alaire, puissance) | `capabilities.rs` `flight`, `flight/sim.gd` (démo) |
| 🟧 | Nage (modes, Strouhal, flottabilité) | `capabilities.rs` `swim`, `flight/sim.gd` |
| 🟧 | Saut (travail et puissance) | `jump`, `walker.rs` (démo `locomotion_proof`) |
| 🟧 | Fouissage | calculé (`dig`), aucun mouvement |
| 🟧 | Grimpe | calculée (`climb`), aucun mouvement |
| 🟧 | Marche à 0, 2, 4, 6, 8 pattes | `gait.gd` : 2, 4, 6 ; sans pattes non fait |

### 2.2 Locomotion (en cours)

| État | Élément | Preuve |
|---|---|---|
| ✅ | Phases et facteur d'appui, loi unique d'allure | `locomotion/gait.gd` |
| ✅ | Pieds par lancer de rayon et cinématique à deux os | `locomotion/rig.gd` |
| ✅ | Colonne, queue à ressorts, tête stabilisée | `rig.gd` |
| 🟧 | Couche musculaire `joint_drive` | `joint_drive.gd`, tonus seul, pas de modèle musculaire |
| ✅ | Mouvement et limites venus de Rust (scène) | `godot_bridge/src/{creature,walker}.rs`, `motor.gd` (non commités) |
| 🟧 | Relié à la partie | `locomotion_proof` seulement |
| ❌ | Créature entièrement physique | chutes, coût, licence |

### 2.3 Voix des créatures

| État | Élément | Preuve |
|---|---|---|
| ✅ | Source-filtre d'après le corps | `audio/voice/voice_body.gd`, `voice_synth.gd` |
| ✅ | Cordes, syrinx, stridulation, clics, sac | `voice_synth.gd` |
| ✅ | Six émotions à contour tiré | `voice_gestures.gd`, `voice_proof.tscn` |
| 🟧 | Branchée sur la créature qui marche | `locomotion/creature.gd` (scène seule, valeurs du préréglage) |
| ⬜ | Portage en Rust ou précalcul à la naissance | aucun code |
| ❌ | Vocodeurs, RAVE, granulaire | licence, données, coût |

### 2.4 Passes de rendu retenues (§2.2)

| État | Passe | Preuve |
|---|---|---|
| ✅ | 1 Tramage temporel | `tone.gdshaderinc` (en cours) |
| ✅ | 2 Teintes par touffes et zones | `ground.gdshaderinc`, `grass.gdshader` |
| ✅ | 3 Occlusion analytique sous la créature | `terrain.gdshader` l. 204 |
| 🟧 | 4 Vraies matières de créature avec LOD | `living_skin.gd` en locomotion ; capsule au paysage ; pas de LOD |
| ✅ | 5 Brume structurée | `mist.gdshader` |
| 🟧 | 6 Caustiques et reflets occultés par la berge | reflets faits ; pas de caustiques |
| 🟧 | 7 Transmittance et peau mouillée | `skin.gdshader` ; mouillé non lié à l'eau |
| 🟧 | 8 Absorption cumulée entre corps | alpha prémultiplié dans `cell.gdshader`, pas d'absorption vraie |
| ⬜ | 9 Réfraction du fond par les cellules | aucune lecture d'écran dans `cell.gdshader` |
| 🟧 | 10 Débandage et anisotrope | non vérifiés dans `project.godot` |
| ✅ | 11 Discipline de l'éclat et de la lentille | `landscape_proof.gd` (seuil 1, bloom 0) |
| ⬜ | 12 Géants en demi-résolution | aucun code |
| 🟧 | 13 Indirect en demi-résolution et mesure | `bench.gd` ; mesures périmées |

### 2.5 Veille textures et éclairage : les 10 ajouts

| État | Ajout | Preuve |
|---|---|---|
| ⬜ | 1 BC7 et couverture alpha dans les mips | `gpu_bake.gd` : `generate_mipmaps` sans `compress` |
| 🟧 | 2 Macro-variation à trois échelles | teintes partagées, rugosité non variée partout |
| ⬜ | 3 Kit de matériaux par biome | 7 à 9 matières chargées, pas de biomes |
| 🟧 | 4 Mouillé et flaques, un seul include | deux includes (`weather/common`, `landscape/weather`), créature exclue |
| 🟧 | 5 Exposition, LUT, brouillard par heure ; nuit désaturée | exposition et brouillard (`renderer.gd`) ; pas de LUT |
| 🟧 | 6 Contre-jour avec ambiante transmise | `leaf_light.gdshaderinc` |
| 🟧 | 7 Normales de détail et vernis de la peau | `skin.gdshader` (CLEARCOAT) ; hors jeu |
| ⬜ | 8 Pavage hexagonal près de la caméra | aucun code |
| ⬜ | 9 Nuages volumétriques de smdexw | non essayé (nuages maison précalculés) |
| ⬜ | 10 Essai XeGTAO | aucun code |

### 2.6 Kit de matériaux cible (30 matières)

| État | Famille | Preuve |
|---|---|---|
| 🟧 | Sols (1 à 12) | quelques matières dans `landscape/textures/mat_*` |
| 🟧 | Roche (13 à 16) | idem, partiel |
| 🟧 | Écorces (17 à 20) | idem, partiel |
| 🟧 | Ruine (21 à 24) | béton calculé (`remains.gd`) |
| ⬜ | Métal (25, 26) | aucun |
| 🟧 | Mousse et neige (27, 28) | mousse et neige surtout procédurales |
| 🟧 | Feuilles (29, 30) | `leaf_0` à `leaf_5` |

### 2.7 Monde procédural : outils retenus (idées, pas de greffons)

| État | Technique | Preuve |
|---|---|---|
| ⬜ | Colonisation de l'espace pour les feuillus | aucun code |
| ⬜ | L-systèmes | aucun code |
| 🟧 | Densité par pente, humidité, eau ; associations | `cover.gd`, `undergrowth.gd` (en cours) |
| 🟧 | Galets roulés, éboulis par tassement | blocs de rivière (`river.gd`), gravats (`remains.gd`) |
| ✅ | Carte d'écoulement | `river.gd` (32 × 768) |
| ✅ | Radiers et vasques | `river.gd` |
| ⬜ | Affluents, lacs, « priority flood » | aucun code |
| 🟧 | Pousseurs pour buissons, secousses, arbre abattu | couchage seul |
| ✅ | Bois mort, brindilles, litière | `undergrowth.gd` |
| ⬜ | Table de rivière définie en Rust | aucun code |
| ❌ | Terrain3D, MTerrain | terrain déjà calculé |
| ❌ | Eau peu profonde partout | coût, non déterministe |

### 2.8 Monde procédural : les 30 éléments interactifs

Aucune règle Rust d'objet interactif n'existe. 🟧 = le décor est là, sans interaction.

| État | Élément | Preuve |
|---|---|---|
| 🟧 | 1 Galet à pousser | cailloux en décor |
| ⬜ | 2 Pierre à retourner | aucun code |
| 🟧 | 3 Brindille à casser | brindilles en décor |
| 🟧 | 4 Arbuste à secouer | baies (`undergrowth.gd`, `edibles`) |
| ⬜ | 5 Tige à graines à plier | aucun code |
| 🟧 | 6 Hautes herbes pour se cacher | herbes sans règle |
| ⬜ | 7 Sous-bois réservé aux petits | aucun code |
| ⬜ | 8 Terre à creuser | aucun code |
| ⬜ | 9 Terrier | aucun code |
| ⬜ | 10 Nid | aucun code |
| 🟧 | 11 Se laisser porter par le courant | `river.flow_at`, personne n'est emporté |
| ⬜ | 12 Gué | aucune règle |
| ⬜ | 13 Bois flottant-radeau | aucun code |
| ⬜ | 14 Feuille-radeau | aucun code |
| ⬜ | 15 Boire | aucun code |
| ⬜ | 16 Boue | aucun code |
| ⬜ | 17 Arbre mort à pousser | aucun code |
| 🟧 | 18 Tronc-passerelle | troncs en décor |
| 🟧 | 19 Tronc creux | idem |
| ⬜ | 20 Écorce à arracher | aucun code |
| 🟧 | 21 Champignons à manger | en décor (`_mushrooms`) |
| ⬜ | 22 Grimper à un arbre | aucun code |
| 🟧 | 23 Falaise et ascendance | `flight/` (démo) |
| ⬜ | 24 Branche-catapulte | aucun code |
| ⬜ | 25 Toile ou fil | aucun code |
| ⬜ | 26 Vestige à traîner | aucun code |
| 🟧 | 27 Vestige creux, abri | collisions (`blockers`) seulement |
| ⬜ | 28 Éboulis déclenché | aucun code |
| 🟧 | 29 Essaim d'insectes | insectes en décor |
| ⬜ | 30 Marque de territoire | aucun code |

### 2.9 Monde procédural : les 8 lots

| État | Lot | Preuve |
|---|---|---|
| 🟧 | 1 La rivière vit | `river.gd` ; écume peu lisible, sans son (en cours) |
| 🟧 | 2 Le sol raconte | `undergrowth.gd` ; jamais mesuré |
| ⬜ | 3 De vraies forêts | aucun âge ni arbre mort sur pied |
| ⬜ | 4 Tout réagit | couchage seul |
| ⬜ | 5 Premières actions | aucune règle |
| ⬜ | 6 Le courant porte | aucune règle |
| ⬜ | 7 Eaux dormantes | aucun code |
| ⬜ | 8 Creuser et bâtir | aucun code |

### 2.10 Paysage (observations), polices, son, vol et nage

| État | Élément | Preuve |
|---|---|---|
| ✅ | Feuille plus vive à contre-jour | `leaf_light.gdshaderinc` |
| ✅ | Couronne en paquets, rameaux de vraies feuilles | `shapes.gd` |
| 🟧 | Lierre feuille par feuille, béton en éclats, terre au pied | `remains.gd` (en cours) |
| ✅ | Polices Bricolage Grotesque et Atkinson | `ui/fonts.gd`, OFL |
| ✅ | Paires alternatives (Young Serif, Unbounded, Onest) | `ui/fonts/` |
| ✅ | Variation à chaque son | `sound_director.gd` |
| ✅ | Détails en événements irréguliers, silences | `_update_life` |
| ✅ | Bulles, crépitements type crevettes | `sound_bank.gd` (`bubble_*`, `crackle_*`) |
| 🟧 | Rendu « enregistré » (décision 26) | à juger à l'oreille |
| 🟧 | Trois gestes propres (voix d'eau, craquement, claquement) | `voice_*`, `creak_*` ; claquement de coque non identifié |
| ✅ | Vol : échange hauteur-vitesse, battement, piqué | `flight/sim.gd` |
| ✅ | Nage : glisse, rythme, air, bond | `flight/sim.gd` |
| ⬜ | Traînée du corps et fréquence de battement dans `Capabilities` | aucun code |
| 🟧 | Branchement sur `Capabilities` | `flight/body.gd` recopie les formules en flottants |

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
| 🟧 | 9 Dire qui est dangereux | paroi et liseré faits ; chevrons toujours là (`marks.gd`) |
| 🟧 | 10 Calmer les effets « jeu mobile » | `food.gdshader` revu ; éclats et anneaux restent |
| ✅ | 11 Silhouettes d'amibes | pseudopodes (`cell.gdshader`) |
| 🟧 | 12 Interface : épaisseur et choix lisibles | non vérifié point par point (vignettes, voile de mort) |

### 3.2 Monde (15 corrections)

| État | Correction | Preuve |
|---|---|---|
| ✅ | 1 Noirs et blancs du paysage | exposition 0,95, `SCREEN`, bloom 0 (en cours) |
| ✅ | 2 Pied de l'herbe | `grass.gdshader` (-0,04, `AO_LIGHT_AFFECT` 0,20) |
| 🟧 | 3 Arbres à l'échelle | rameaux recomposés (`gpu_bake.gd`) ; non revu à l'image |
| 🟧 | 4 Vraie peau sur la créature qui marche | `living_skin.gd` (en cours, non commité) |
| ✅ | 5 Pluie fine | `rain.gdshader` 2 mm |
| 🟧 | 6 Neige en relief | bourrelet et éclats (`ground.gdshader`) ; congères non vues |
| ✅ | 7 Mousse sur trois axes | `solid.gdshader` |
| ✅ | 8 Vraie rive | `water.gdshader` `edge` 0,12 |
| 🟧 | 9 Nuit qui reste la nuit | ambiance 1,8 et exposition 1,4 (visé 1,0 et 1,2) |
| 🟧 | 10 Un seul ciel | phénomènes isolés (`sky_phenomena.gdshaderinc`) ; pas raccordés au paysage |
| 🟧 | 11 Éclair depuis le nuage | énergie 1,2 ; forme non vérifiée |
| 🟧 | 12 Trame et empreintes | `print_depth` et `MEDIUM` ; lisibilité non revue |
| 🟧 | 13 Écailles bombées | `plate_edge` 0,34 à 0,50 au lieu de 0,10 (en cours) |
| 🟧 | 14 Plans d'ouverture | commit `9c0a800` (goutte, éclat, vignettage) ; côte et étoiles non vérifiées |
| 🟧 | 15 Cratère | herbe soufflée, débris, fumée (`weather/`) ; blocs et rayons non vérifiés |

---

## 4. Propositions

### 4.1 Phase cellule

| État | Élément | Preuve |
|---|---|---|
| 🟧 | Cuvette : plan en pente, cinq zones | aucune zone dans `core_sim` |
| ⬜ | Champs lumière, oxygène, température, sucs, courant | aucun dans `core_sim` |
| ⬜ | Souffle du soir | aucun code |
| 🟧 | Énergie et étoffe | `rules.rs` |
| 🟧 | La forme agit (poussée, couple, appétit, défense) | `creature_core/src/cell/stats.rs` ; pas de défense par la forme |
| ⬜ | Fenêtre des bouches | `can_eat` : seuil haut seul |
| 🟧 | Organites par le vécu | ébauches au hasard (`draft.rs`) |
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
| 🟧 | Le Kyste (éditeur) | `kyste_proof` sans serveur ; en jeu E est neutralisé (`game_ui.gd`) |
| ✅ | Paliers et recul de vue | `TIER_RADIUS_UM`, `cell_proof.gd` |
| ✅ | Division et sœurs dans le monde | `world/lineage.rs` |
| ⬜ | Grappe pluricellulaire | aucun code |
| ⬜ | Étiage | aucun code |
| 🟧 | Mort : vue vers une sœur, cause désignée | `lineage.rs`, `death_veil.gd` ; pas de kyste dormant |
| 🟧 | 5 à 8 espèces à niches distinctes | espèces par taille, une conduite |
| ⬜ | Mutation et extinction en partie | `eco_sim` non relié |
| 🟧 | Jeu de 1 à 12 joueurs | `server`, `transport` ; mis de côté (décision 30) |
| 🟧 | Contrôles et touches modifiables | `project.godot` ; pas de réattribution |
| ⬜ | Héritage vers la créature | aucun code |

### 4.2 Boucle de jeu

| État | Élément | Preuve |
|---|---|---|
| ✅ | Effort | `rules.rs` `BURST_*`, `send_burst` |
| ✅ | Retours de bouchée (image et son) | `game_world.gd`, `play_bite` |
| ✅ | Série et appétit | `STREAK_WINDOW`, `appetite` |
| 🟧 | Proie vivante : resserrement, tourbillon | engloutissement ; pas tout |
| ✅ | Frôlement | `graze_reward` |
| ✅ | Division, surcroît | `lineage.rs` |
| ✅ | Ébauches, version simple | `draft.rs`, `draft_cards.gd` |
| 🟧 | Perles près des dangers | perle isolée hors des amas (`forage.rs`) |
| 🟧 | Découvertes (mise au point sur une espèce) | aucun code de découverte ; guide seul |
| ⬜ | Renversement mis en scène | aucun code |
| 🟧 | Règles de justice (1,5 s, répit) | répit 8 s ; annonce non garantie par une règle |
| ✅ | La mort coûte ce qui n'est pas transmis | `lineage_tier` |
| ⬜ | Première mort offerte | aucun code |
| ⬜ | Courbe des vingt premières minutes | non réglée ni jouée |
| ⬜ | Allures Calme, Vive, Rude | aucun code |
| 🟧 | Accessibilité | « réduire » dans les options ; pas de vitesse du monde |
| ⬜ | Zones et soir (choix 6) | aucun code |
| 🟧 | Choix du site (choix 8) | globe, sans effet sur les règles |
| 🟧 | Livrées gagnées (pigment, motif, reflet) | parures de la Strate ; pas dans la recette |
| ⬜ | Arbre de lignée et bilan de fin | aucun code |
| 🟧 | Carnet | Strate |
| 🟧 | Rivales (bots) et classement | trois lignées ; pas de classement |
| ⬜ | Dix moments : séparation, ombre, renversement mis en scène | non produits |
| ⬜ | Test des cinq questions avec Tom | jamais fait |
| 🟧 | Guide en jeu (ajout, décision 36) | `guide.gd` (voir décisions) |

### 4.3 Progression : les 72 déblocages (par famille)

| État | Famille (numéros) | Preuve |
|---|---|---|
| 🟧 | Deux étages Lignée et Strate | Strate faite ; pistes de Lignée non |
| 🟧 | Organites de base (1 à 10) | aucun des dix n'a sa condition |
| ⬜ | Variantes (11 à 17) | aucun code |
| ⬜ | Membranes (18 à 21) | aucun code |
| 🟧 | Pigments et motifs (22 à 26) | 23, 25, 26 faits |
| 🟧 | Lueurs (27 à 29) | 27 et 29 faits |
| 🟧 | Sons (30 à 33) | 32 fait |
| ⬜ | Berceaux (34 à 37) | aucun code |
| ⬜ | Facultés (38 à 42) | aucun code |
| ⬜ | Parties du corps (43 à 52) | aucun code |
| ⬜ | Compétences (53 à 60) | aucun code |
| ⬜ | Cris (61 à 66) | aucun code |
| ⬜ | Peaux (67 à 72) | aucun code |

Les six du premier lot (`game/progress/catalog.gd`, `tracker.gd`, `ui/strate/`, journaux dans `out/essaim/deblocages/` ; commit `3727fbf`) :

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
| ✅ | Annonce au calme, rappel « encore N » | `ui/strate/announce.gd`, `progress.gd` |
| 🟧 | Écran Strate à cinq couches et pourcentage | `screen.gd` : seule « Parures » est ouverte |
| ⬜ | Défis par site (trois marques) | aucun code |
| 🟧 | Profil écrit avec copie | `profile.gd` (tenu par Godot, pas par le serveur) |
| ✅ | Aucun achat ni tirage | catalogue fixe |

### 4.4 Corps et compétences

| État | Élément | Preuve |
|---|---|---|
| ✅ | La recette ne dit jamais « peut voler » | `capabilities.rs` |
| ✅ | Recette format 2 : os, muscles, voiles, griffes, cuirasse, organes | `tissue.rs`, `codec.rs` |
| 🟧 | Marche, course, allure | calcul et `locomotion_proof` |
| 🟧 | Endurance, souffle | `endurance`, `walker.rs` |
| 🟧 | Saut | `walker.rs` |
| 🟧 | Vol et plané | calcul, `flight_proof` |
| 🟧 | Nage | calcul, `flight_proof` |
| 🟧 | Fouissage | calcul seul |
| 🟧 | Grimpe | calcul seul |
| ⬜ | Maîtrise (0 à 100) | aucun code |
| ⬜ | Le muscle s'adapte à l'usage | aucun code |
| ⬜ | Phrase « pourquoi » chiffrée dans un éditeur | `FlightLimit` existe, pas d'éditeur |
| ⬜ | Commandes de vol et de nage en jeu | démonstration seule |
| 🟧 | Muscles visibles sous la peau | `creature_mesh/src/anatomy.rs` |
| 🟧 | Niveaux d'animation selon la distance | non fait |

Les 15 organes étranges :

| État | Organe | Preuve |
|---|---|---|
| ⬜ | 1 Peau noire des radiations | aucun code |
| ⬜ | 2 Estomac à plastique | aucun code |
| ⬜ | 3 Cuirasse de métal | cuirasse ordinaire seule |
| ⬜ | 4 Flancs électriques | aucun code |
| 🟧 | 5 Outres de gaz | sac à gaz pris dans le calcul (spec 005) |
| 🟧 | 6 Voile de vent | voiles dans la recette, pas de traction au vent |
| 🟧 | 7 Membres en surnombre | six pattes (`samples.rs`) |
| ⬜ | 8 Lanternes commandées | aucun code |
| ⬜ | 9 Gorge à échos | aucun code |
| ⬜ | 10 Fil et toile | aucun code |
| ⬜ | 11 Venin | aucun code |
| ⬜ | 12 Grande mue | aucun code |
| 🟧 | 13 Branchies-plumes | branchies suppriment l'apnée (`capabilities.rs`) |
| ⬜ | 14 Colonie attelée | aucun code |
| ⬜ | 15 Corps de pression | aucun code |

### 4.5 Monde

| État | Élément | Preuve |
|---|---|---|
| ✅ | Globe et choix du site | `globe/`, `game.gd` |
| 🟧 | Terre vers 6200 (mer, glaces) | données du globe ; chronologie peu montrée |
| 🟧 | 1 Les Rues-Basses | globe, son, phrase d'accueil, `eco_sim` |
| 🟧 | 2 La Mare de Fonte | idem |
| 🟧 | 3 La Fosse Rouge | idem |
| 🟧 | 4 Les Cheminées | idem |
| 🟧 | 5 La Saumure | idem |
| 🟧 | 6 Le Marais Affaissé | idem |
| 🟧 | 7 Le Lagon Blanc | idem |
| 🟧 | 8 La Nappe Irisée | idem |
| 🟧 | 9 Le Lac à Deux Eaux | idem |
| 🟧 | Site irradié, l'Anneau Muet | préréglage `eco_sim` seul (pouls, perles, grains chauds : aucun code) |
| ⬜ | Cinq organites de site | aucun code |
| 🟧 | Lumière du vivant | `abyss_proof` (faux monde) |
| 🟧 | Famille de huit pièces de vestiges | dalle, mur, semelle (`remains.gd`) |
| 🟧 | Du site aux règles | `eco_sim` oui, `core_sim` non |
| ⬜ | Héritage selon le site | aucun code |
| ⬜ | La Cuvette déclinée par site | aucun code |

### 4.6 Ouverture

| État | Élément | Preuve |
|---|---|---|
| ✅ | Descente continue de l'orbite à la cellule | `opening/`, jouée par `game.gd` |
| ✅ | Trois lignes de texte | `opening_proof.gd` |
| ✅ | Entière la première fois, puis courte ; passable | `game.gd` `_knows_opening` |
| ⬜ | La vue suit le site choisi (décision 29) | `LONGITUDE`, `LATITUDE` constantes |
| ⬜ | Son de l'ouverture | aucun `AudioStream` dans `opening_proof.gd` |

### 4.7 Le jeu complet

| État | Élément | Preuve |
|---|---|---|
| 🟧 | Âge I, la Goutte | jouable, sans fin ni Étiage |
| ⬜ | Âge II, le Souffle | aucune partie |
| ⬜ | Âge III, l'Écho | aucun code |
| ⬜ | Âge IV, l'Empreinte | aucun code |
| ⬜ | Âge V, l'Autre (Lamelles, Legs) | aucun code, pas même les Lamelles |
| ⬜ | Trois souches, cinq milieux, Disette | aucun code |
| ⬜ | Couvée, choix de son petit, partenaire | aucun code |
| ⬜ | Six chasseurs (Affût, Coureuse, Éventail, Aplomb, Pilleuse, Rivale) | aucun code |
| ⬜ | Dangers : faim, soif, froid, chaleur | aucun code créature |
| 🟧 | Dangers du monde : tempête, froid, visibilité | données `gameplay()` (`weather/director.gd`), sans règle |
| ⬜ | Chute, noyade, maladie, zone irradiée, nuit | aucun code |
| 🟧 | Règle « tout s'annonce », règle des deux | guide et chevrons ; pas de règle |
| ⬜ | Menu principal | seulement globe et pause |
| 🟧 | Nouvelle lignée (globe, allure, nom) | globe seul |
| ⬜ | Sauvegarde automatique, trois lignées, migrations | profil de la Strate seul |
| 🟧 | Options (image, son, commandes, accessibilité) | verre, taille, réduction ; pas de son ni de touches |
| 🟧 | Pause, fin, crédits | pause faite ; ni fin ni crédits |
| 🟧 | Musique : motif de quatre notes | accords génératifs, pas de motif |
| ⬜ | Récompenses par âge | premier lot seul |

---

## 5. Specs

### 001 Preuve de la phase cellule

| État | Critère | Preuve |
|---|---|---|
| ✅ | Recette de cellule canonique | `creature_core/src/cell/` |
| ✅ | La forme a des conséquences (tests 1 et 2) | `core_sim/tests/rules.rs`, `tests/cell.rs` (non relancés) |
| ✅ | Manger, grandir, être mangé | `rules.rs`, `world.rs` |
| ✅ | Milieu vivant, Godot sans règle | `server`, `godot_bridge` |
| ✅ | `VERIFY: PASS` (script) | `scripts/verify.sh` (non relancé) |
| ✅ | Capture lisible, membranes, profondeur | `cell.gdshader` |
| ✅ | Recul de vue au palier | `ZOOM_SECONDS` |
| 🟧 | 60 images/s mesurées | mesure d'avant la refonte du rendu |

### 002 Écosystème

| État | Critère | Preuve |
|---|---|---|
| ✅ | Déterminisme, conservation, 20 graines, évolution | `eco_sim/tests/ecosystem.rs` (non relancés) |
| ✅ | Lieux de départ (dix sites) | `site.rs` |
| 🟧 | Chasseurs et minimum d'espèces (décision 24) | aucun plancher trouvé dans `site.rs` ni `world.rs` |
| ⬜ | Lien avec la partie | aucune crate ne dépend d'`eco_sim` |

### 003 HUD « Membrane »

| État | Critère | Preuve |
|---|---|---|
| ✅ | Shader de verre, trois niveaux, composants | `shaders/ui/glass.gdshader`, `ui/` |
| ✅ | HUD, pause, options, scène de démonstration | `cell_hud.gd`, `hud_proof.tscn` |
| 🟧 | Panneau du Kyste (maquette) | `cyst_panel.gd`, inaccessible en jeu |
| 🟧 | Contraste 4,5:1 et réfraction mesurés | `hud-membrane.md`, non revérifié |
| 🟧 | Coût sous 1 ms à chaque niveau | niveaux allégé et minimal non mesurés |
| 🟧 | Manette (test automatique) | jamais essayé à la main |
| ✅ | Rien n'évoque la glace, formes organiques | `membrane.gd` |

### 004 Récompenses et effort

| État | Exigence | Preuve |
|---|---|---|
| ✅ | Quatre nourritures, série, énergie | `rules.rs` |
| ✅ | Effort, frôlement | `rules.rs`, `lineage.rs` |
| ✅ | Division, surcroît, mort, ébauches | `lineage.rs` |
| ✅ | Méthodes et champs du pont | `godot_bridge/src/lib.rs` |
| ✅ | Événements 0 à 9 et affichage | `game.gd`, `game_world.gd` |
| ✅ | Touches déclarées | `project.godot` |

### 005 Corps et capacités

| État | Exigence | Preuve |
|---|---|---|
| ✅ | `Capabilities::of`, pur, en entiers, testé | `tests/capabilities.rs` |
| ✅ | Recette format 2, format 1 lu | `codec.rs` |
| 🟧 | Le pont lit les capacités | `creature.rs` (non commité, scène seule) |
| ⬜ | Dents, queue et mains préhensiles, maîtrise, « il manque tant » | aucun code |

### 006 Météo

| État | Exigence | Preuve |
|---|---|---|
| ✅ | État, directeur, rendu, `weather_proof` | `weather/` (en cours) |
| ✅ | Globaux `wx_*` dans `project.godot` | section `[shader_globals]` |
| ✅ | Six événements rares | `director.gd` |
| 🟧 | Conséquences de jeu | données seules (`gameplay()`) |
| ⬜ | Règles portées en Rust | aucun code |
| 🟧 | Météo ajoutée aux autres scènes | `weather_director.tscn` utilisé par `weather/proof.gd` seul |

### 007 Déblocages

| État | Exigence | Preuve |
|---|---|---|
| ✅ | Six dépôts, parures, annonce, rappel, récapitulatif | `game/progress/`, `ui/strate/` (en cours) |
| ✅ | Écran Strate depuis la pause et le globe | `progress.gd` |
| ✅ | Profil avec copie et débogage | `profile.gd` |

### 008 Créature jouable (critères « fini quand »)

| État | Critère | Preuve |
|---|---|---|
| ⬜ | 1 D'un seul tenant, du globe au bilan | aucun code |
| ⬜ | 2 Déterminisme | pas de `core_sim/shore` |
| 🟧 | 3 Le corps décide | `walker.rs` lit `Capabilities` ; pas de test à 5 % |
| ⬜ | 4 La Coureuse est juste | aucun code |
| ⬜ | 5 Le courant porte | aucun code |
| ⬜ | 6 La nuit compte | aucun code |
| ⬜ | 7 Toujours finissable | aucun code |
| ⬜ | 8 Le choix du petit change le jeu | aucun code |
| ⬜ | 9 Sauvegarde | aucun code |
| ⬜ | 10 Manette et clavier | tranche inexistante |
| ⬜ | 11 Image et 60 images/s | tranche inexistante |
| ⬜ | 12 Plaisir (Tom) | tranche inexistante |
| 🟧 | Passage depuis la cellule, `inherit` | aucun code ; `MAX_RECIPE_BYTES` encore à 256 |

---

## 6. Décisions

| État | N° | Décision | Preuve |
|---|---|---|---|
| ✅ | 1 | Commencer par la cellule | jeu |
| 🟧 | 2 | Même lignée par défaut à plusieurs | pas de multijoueur jouable |
| ✅ | 3 | Perte du non transmis | `lineage.rs` |
| 🟧 | 4 | Jalon 1 au quatrième palier | pas de fin |
| 🟧 | 5 | Organites par le vécu | au hasard |
| ⬜ | 6 | Fenêtre des bouches | `can_eat` |
| ✅ | 7 | Pilotage par direction voulue | `motion.rs` |
| ✅ | 8 | Godot 4.7.2, gdext 0.5.6 | ADR 0001 |
| ✅ | 9 | Aucun code de Thrive | aucun |
| 🟧 | 10 | Aucune dépendance Steamworks ; programme séparé | `steam.rs` vide, pas de programme |
| 🟧 | 11 | 60 images/s photoréaliste | mesures périmées |
| ✅ | 12 | Design dans `docs/propositions/` | dossier |
| ✅ | 13 | Vraie Terre après les humains | globe, ouverture |
| 🟧 | 14 | Le lieu de départ compte | choix oui, règles non |
| ✅ | 15 | Interface « Membrane » | `ui/` |
| 🟧 | 16 | Explosion de 2200, vestiges | texte et quelques vestiges |
| 🟧 | 17 | Lieu caché | `eco_sim` seul |
| 🟧 | 18 | Dessus puis troisième personne | 3D en démonstration |
| 🟧 | 19 | Bioluminescence dans le noir | `abyss_proof` |
| ✅ | 20 | La mort ne coûte que le non transmis | `lineage_tier` |
| ✅ | 21 | Surcroît | `SURPLUS_SHARE` |
| ✅ | 22 | Effort dès le début | `rules.rs` |
| ⬜ | 23 | Classement entre rivales | aucun code |
| 🟧 | 24 | Chasseurs et espèces minimales | non appliqué |
| 🟧 | 25 | Abysses : éclair adouci | option de démonstration non appliquée |
| 🟧 | 26 | Son moins générique, palier raccourci | direction faite, à juger |
| 🟧 | 27 | Détail selon la taille | paysage seul |
| 🟧 | 28 | Recette format 2 et motifs par réaction-diffusion | recette oui ; motifs cuits (`bake_skin.py`), peu en jeu |
| 🟧 | 29 | Ouverture courte, vue selon le site | courte oui, site non |
| ✅ | 30 | Multijoueur mis de côté | respecté |
| 🟧 | 31 | Os et muscles, compétences, vol et nage | calcul et démonstrations |
| ⬜ | 32 | Faune étrange de l'an 6200 | aucun organe étrange codé |
| 🟧 | 33 | Déblocages et complétion | premier lot |
| 🟧 | 34 | Capacités déduites du corps | Rust fait ; hors jeu |
| 🟧 | 35 | Corps étranges justifiés | document seulement, sauf six pattes |
| ✅ | 36 | Guide présent tout le jeu, coupable | `guide.gd`, `guide_lines.gd` |
| 🟧 | 37 | Voix procédurale | démonstrations |
| ✅ | 38 | Polices OFL | `ui/fonts/` |
| 🟧 | 39 | Météo régionale, conséquences, événements | démonstration |
| 🟧 | 40 | Cinq âges (provisoire) | premier âge seul |
| ⬜ | 41 | Trois souches puis la Disette | aucun code |
| ⬜ | 42 | Changer de corps par la couvée | aucun code |
| ⬜ | 43 | Mort d'une créature | aucun code |
| ⬜ | 44 | Dureté, allures | aucun code |
| ⬜ | 45 | Souffle seul à l'écran | aucun HUD créature |
| ⬜ | 46 | Le Legs et les Lamelles | aucun code |
| ⬜ | 47 | La fin : l'Autre | aucun code |
| ⬜ | 48 | Sauvegarde automatique | aucun code |
| ⬜ | 49 | Menu principal | aucun code |
| ⬜ | 50 | Motif de quatre notes | aucun code |
| ⬜ | 51 | La première nuit | aucun code |
| ⬜ | 52 | Étiage court vers la créature | aucun code |

---

## 7. Demandes de Tom pas encore servies

Les numéros renvoient aux décisions.

| État | Demande | Ce qu'on trouve |
|---|---|---|
| 🟧 | Le lieu de naissance change eau, nourriture, dangers (14) | son et accueil seulement |
| 🟧 | Déblocages et écran de complétion (33) | premier lot en jeu ; la ROADMAP le dit absent |
| ⬜ | L'ouverture suit le site choisi (29) | lieu fixe |
| ⬜ | Chasseurs et espèces minimales par site (24) | non fait |
| 🟧 | Abysses noirs, bioluminescence (25, 19) | démonstration |
| 🟧 | Corps à os et muscles, compétences, vol et nage (31, 34) | calcul, `locomotion_proof`, `flight_proof` |
| ⬜ | Faune étrange de l'an 6200 (32) | idées seules |
| 🟧 | Voix des créatures (37) | démonstrations |
| 🟧 | Météo par région avec conséquences (39) | démonstration |
| 🟧 | Détail selon la taille (27) | paysage ; insectes et pollen désormais présents |
| 🟧 | Lieu caché (17) | rien en jeu |
| ⬜ | Outil 3D « bob » | non installé (exécutable Linux seul) |

Note : `docs/ROADMAP.md` est en retard sur la Strate, la créature reliée, le vol et le sous-bois.
