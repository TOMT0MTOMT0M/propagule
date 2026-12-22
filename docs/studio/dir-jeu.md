# Tableau de la direction Jeu et interface (`dir-jeu`)

Tenu par la session `dir-jeu`. Périmètre d'écriture : `godot/game/**`, `godot/ui/**`, `godot/editor/**`, `godot/shore/**`, `crates/core_sim/**`, `crates/eco_sim/**`, `docs/specs/**`, `docs/propositions/**`. Charte : [README.md](README.md).

Sources : `docs/ETAT.md`, `docs/CHECKLIST.md`, specs 008 à 010, décisions 40 à 63, `docs/optimisation/reutilisation.md` (les « R n » ci-dessous renvoient à ses numéros).

## Demandes de Tom du 22 décembre (en tête, sans code avant le feu vert)

1. **Un éditeur de créature à la sortie de l'eau** : spec [011, la Trame](../specs/011-la-trame-editeur-de-creature.md), écrite. Régime, bouche et yeux d'abord (tranche 1). Corps, sens calculés et animation de construction : `dir-creatures`.
2. **Chaque partie différente** : spec [012, la Donne](../specs/012-la-donne-tirage-par-partie.md), écrite. Espèces, chasseurs, calendrier, nourriture et abris tirés de la graine. Corps tirés : `dir-creatures` ; places candidates, météo et événements : `dir-monde`.

Décisions 66 à 71. Après les lots 1 à 3, ces deux specs passent devant le reste de « Ensuite » : tranche 1 de la Donne (lot 4 bis), tranche 1 de la Trame (lot 5 bis).

## État

- Consigne du producteur : enchaîner jusqu'à 20 h sans attendre ; pour 19 h 45, tout commité, fenêtres fermées, aucun agent en cours, note finale.
- 22/12/2026, après-midi : **feu vert reçu**. Tom a joué à la main : « bonne ébauche ». Ses retours passent devant les lots prévus.
- **En cours (trois agents, lancés vers 14 h 30)** :
  - **La Donne et les chasseurs sur la rive + chargement par étapes** (`godot-dev`, Sonnet ; `shore/shore_stage.gd`, nouveaux `shore/shore_deal.gd`, `shore_cast.gd`) : `DealSim`, `set_cast`, Affût et Aplomb dessinés, `build_steps` de `dir-monde` (a60e3ae), `ShaderWarmup`. Captures : `out/essaim/dir-jeu-donne/`.
  - **HUD cellule** (`hud-dev`, Sonnet ; `game/**`, `ui/**`) : raison du refus de manger, essoufflement, `cell_cursor`, sons de `dir-son` (pouls, ébauche, boutons, coque, frôlement), préchargement des cartes du globe, menu Image sur `OPTIONS` du paysage. Liste : `out/essaim/dir-jeu-a-faire-game-gd.md`. Captures : `out/essaim/dir-jeu-hud-cellule/`.
  - **Écran de la Trame** (`hud-dev`, Sonnet ; `editor/trame*`) : scène autonome, règles derrière une interface en attendant le pont ; branchement dans `game.gd` ensuite. Captures : `out/essaim/dir-jeu-trame/`.
- **La Trame, règles (1aa32e4)** : `core_sim/src/trame.rs`, `shore/build.rs` (`set_build`, `look`, signalements) ; tests `core_sim` verts. Demande de pont « P? » envoyée à `dir-technique`. À régler avec l'écran : le corps le plus cher coûte juste le budget de base, donc le refus n'arrive jamais (baisser la base ou monter les prix) ; réserves de départ, sens offert, Battant et Grenier non faits.
- **Lot thème et police (25b8ea4)** : police dans le thème Membrane, HUD de la rive, mort, Étiage et passage sur verre, pastilles et couleurs communes ; parcours automatique sans erreur, pas joué à la main, juge pas lancé. Planche : `out/essaim/dir-jeu-theme/planche/` (31 paires). Police par défaut du projet posée par `dir-technique` (0871d03, police seule). Reste : textes du globe et de l'ouverture (demandé à `dir-monde`) ; coût du verre sur la rive à auditer.
- **Lot rive : touches, guide, sons (5342855)** : guide et pastilles suivent la réassignation, sons branchés sauf herbe haute et surfaces, `VideoSettings.apply`, cadrage en virage, nuit d'aurore ; pilote automatique seulement, sons non écoutés. Captures : `out/essaim/dir-jeu-rive/`. Reste : `gdlint` de `shore_stage.gd` (plus de 1000 lignes), pilote de vol qui se noie (spec 015).
- Consigne de Tom : chaque brief d'agent rappelle les skills et boucles du dépôt (`.claude/`, `essaim.md`, boucle capture → regard critique → correction) ; je fais moi-même la boucle sur tout ce qui se voit avant de déclarer un lot fini.
- Ensuite, dans l'ordre : affichage « pourquoi je ne peux pas manger ceci », lots 1 et 2, tranche 1 de la Donne (spec 012), tranche 1 de la Trame (spec 011). À moi aussi sur la rive : chasseurs absents, rien à faire en vol, allures invisibles.
- **Lot B, caméra (c36b280)** : `shore/shore_camera.gd` seul propriétaire du cadrage, horizon droit en vol, réglages du menu Commandes lus ; vérifié au pilote automatique, pas à la main ; captures `out/essaim/dir-jeu-camera/vol2/`. Reste : arbuste qui masque à l'atterrissage, piqué raide non essayé, spec 010 à corriger (elle parle encore de gîte en virage).
- **La Donne, tranche 2 (89cc3fc)** : `shore/cast.rs`, `shore.set_cast` ; tests verts ; sans `Cast`, rive inchangée. Pont : P15 (`set_cast`, `awake`, `hunter_eager`, `speed_bounds`), commité par `dir-technique` (b70a25a), DLL de 13 h 50. Attention : ne mettre `drawn_sky` à vrai que si l'Aplomb est réellement affiché. Ensuite chez moi, dans `shore_stage.gd` : envoyer `temper` et `pools`, appeler `set_cast`, dessiner l'Affût et l'Aplomb d'après `beasts`, faire venir la Coureuse à `cruise_speed` quand `hunter_eager` (détail en fin de spec 012).
- **La Donne, tranche 1 (18fe128)** : `core_sim/src/deal.rs`, `sites.rs`, clés du jeu dans `eco_sim` ; tests verts ; pas branchée. Choix consignés en fin de spec 012. Attend : pont P13 (`DealSim`), listes de places et météo de `dir-monde`, corps tirés de `dir-creatures`. Ensuite chez moi : brancher la Donne dans `shore_stage.gd` et la sauvegarde.
- **Lot A, cellule plus douce (54162d2)** : `RULES_VERSION` 3, tests verts ; détail dans la spec 009 (section du 22/12). **Attend le pont** (`dir-technique`, demandes P11 `refusal` et P12 `winded`/`chase` dans `pont.md`). Reste à faire chez moi : afficher la raison du refus de manger et l'essoufflement dans le HUD de la cellule (`godot/game`, `godot/ui`, après le lot thème) ; lire `cell_cursor`. Bots rivaux : abandon fait par `dir-technique` (275b2c1 : 3 s sans gain de 8 µm, cible ignorée 8 s, 6 s sans chasser), valeurs validées, provisoires ; plus tard, `winded` dans `SelfState` pour un compte exact. Pont : P11 et P12 compilés, copie de la DLL annoncée à 13 h 05.
- **Lot chargement (550146e)** : rideau Membrane (`ui/loading_veil.gd`), `game/loading.gd`, lectures en avance, purge du cache, arrêt du son, ligne Cache ; démonstration jusqu'au bout sans erreur ; décisions 72 à 74. **Problème ouvert : la rive met environ 19,5 s à se construire, avec des gels de 3 à 8 s (rideau figé)** : signalé à `dir-technique`, à découper en étapes.
- Relevé thème et police : `out/essaim/dir-jeu-theme/releve.md` (pas de thème global dans `project.godot` ; police posée seulement par `cell_ui.gd`).
- Fait : tableau, specs 011 et 012, décisions 66 à 71. **Lot C, options (c4fb662)** : panneaux Commandes et Image (`ui/controls_menu.gd`, `image_menu.gd`, `video_presets.gd`), journal propre, non essayé à la main ; captures `out/essaim/dir-jeu-options/`. Reste : clés d'effet provisoires (`shadows`, `grass`, `clouds`, `effects`) à remplacer par la liste du paysage ; `cell_cursor`, `dead_*`, `look_*` à lire par le jeu (caméra : lot B ; cellule : à faire).

## Cap

Tom va jouer à la main, du menu au deuxième jour. Tout ce qui suit est classé d'après cela : d'abord ce qu'il touchera dans ses vingt premières minutes, ensuite ce qui est écrit et jamais branché, ensuite le neuf. Toute règle nouvelle passe par une spec avant le code.

## Maintenant (dès le feu vert, trois agents, périmètres disjoints)

### Lot 1 — La rive se joue à la main (agent `godot-dev`, Sonnet)

Fichiers : `godot/shore/controls.gd`, `shore_lines.gd`, `shore_stage.gd` (guide seulement : `_say`, `_coach`, `_advise`), `godot/game/guide.gd`, `guide_lines.gd`.

- Touches de la rive réassignables : `controls.gd` passe par `ui/bindings.gd` ; `shore_lines.gd:5` n'écrit plus « E », « Maj », « Espace », « Ctrl » en dur mais lit la touche réelle, clavier et manette.
- Le guide de la rive dit qu'on peut voler (tenir Bondir) et plonger (Se baisser), seulement si le corps le permet.
- Un seul guide (R24) : la rive emploie le moteur de `guide.gd` (file, rangs, gestes appris). Si le découpage dépasse le lot, garder au moins les touches réelles et reporter la fusion.
- Fini quand : réassigner « Courir » dans les options change la touche ET la phrase du guide sur la rive ; capture du guide avec une touche réassignée ; journal sans `SCRIPT ERROR`.

### Lot 2 — Aucun écran à moitié branché, du menu à l'aube (agent `hud-dev`, Sonnet)

Fichiers : `godot/ui/**`, `godot/game/main_menu.gd`, `lineage_pick.gd`, `result_card.gd`, `chips.gd`, `marks.gd`, `spores.gd`, `ebb.gd` (couleurs seulement), `godot/shore/shore_hud.gd`, `brood_view.gd`.

- Parcours de tous les écrans avec une capture chacun (menu, lignées, globe, pause, options, touches, confort, Strate, bilan, Étiage, choix du petit, mort, aube) : chaque bouton mène quelque part ou disparaît ; aucun texte de substitution ; aucune touche fausse.
- Menu (déc. 49) : Crédits (licences de `THIRD_PARTY.md`), et à la première ouverture on va droit au jeu.
- Nouvelle lignée : choix de l'allure Calme, Vive, Rude (la règle `Temper` existe, aucun menu) ; le nom attendra.
- Une couleur par sens (R10) : `DANGER` (rouge-orangé) et `GOAL` (jaune) déclarés dans `ui/membrane.gd`, les trois rouges et trois jaunes y renvoient.
- Statistiques en pourcentages partout (barres de traits du Kyste, choix du petit, bilan) ; textes relus : courts, tutoiement, pas de jargon.
- Boucle de qualité : captures 1920×1080 sous `out/essaim/dir-jeu-ecrans/`, le `juge` une fois.

### Lot 3 — Règles écrites, enfin nourries (agent `sim-dev`, Opus ; Rust seul)

Fichiers : `crates/core_sim/**`, `crates/eco_sim/**`. Précédé de la **spec 013** (voir « Specs à écrire »).

- Un seul nom par lieu (R9) : `eco_sim` prend les clés de `globe/sites.gd` (`meltwater_pool`, `chimneys`, `iridescent_slick`, `two_water_lake`) ; tests et empreintes revus.
- La pluie couvre le bruit des pas (R7) : facteur dans `noise()` (`shore.rs:403`), un test.
- Le temps agit sur le corps (R18, spec 006) : sol glissant, brouillard, froid, portés en Rust un terme à la fois, en entiers.
- Affût, Aplomb, tubercules, eau croupie : vérifier que la règle accepte les places fournies par Godot et dire exactement quels champs du pont manquent (`pools`, `open_sky`, `mounds`, `dig`, `foul`).
- Critères 2, 4 et 7 de la spec 008 : déterminisme sur dix minutes, Coureuse juste et nuit finissable sur 200 graines (un test chacun, pas plus).
- Sortie : la liste des besoins de pont, à déposer dans `docs/studio/pont.md` pour `dir-technique`.

## Petits détails qui font « jeu fini » (demande de Tom, 22/12)

À glisser dans les lots 1 et 2 quand le fichier est déjà ouvert, sinon lot à part après eux. Rien ici n'est une règle de jeu.

| Où | Détail |
|---|---|
| Transitions | Aucun changement d'écran sec : fondu par l'eau ou par le verre entre menu, globe, ouverture, bilan, rive ; la pause arrive en verre qui s'épaissit, pas d'un coup |
| Menu | Le fond vit (dernier gîte, déc. 49) ; le bouton survolé se gonfle et répond au son ; « Reprendre » dit le lieu et le jour |
| Boutons et curseurs | Même réponse partout : survol, appui, relâchement, refus (petit recul, jamais de rouge) ; focus manette toujours visible |
| Touches affichées | Toujours la vraie touche ou le vrai bouton (`ui/keycap.gd`), qui change dès qu'on passe du clavier à la manette |
| Actions tenues | Manger, boire, dormir, inspirer : un anneau qui se remplit autour de la touche, et une fin nette (son, léger éclat) |
| Besoins | L'anneau qui apparaît sous 40 % entre en douceur et pulse au rythme du souffle ; il s'en va quand on est remis |
| Danger | La marque de bord d'écran grossit avec la proximité et pointe la direction ; à la morsure, courte secousse (réglable dans Confort) |
| Récompenses | Dépôt de Strate : une seconde de mise en valeur (verre qui s'éclaire, nom, pourcentage qui monte), sans arrêter le jeu |
| Chiffres | Tout pourcentage qui change glisse vers sa valeur au lieu de sauter |
| Choix du petit, ébauches | Les cartes arrivent l'une après l'autre ; celle qu'on garde vient à soi, les autres se dissolvent |
| Mort et aube | La cause dite en une phrase, puis un fondu lent ; l'aube monte avant le texte « un jour de plus » |
| Textes | Une seule voix : tutoiement, phrases courtes, aucun mot technique ; mêmes mots pour les mêmes choses d'un écran à l'autre |
| Chargements | Jamais d'écran figé : un conseil de jeu et la goutte qui respire (étapes fournies par `dir-technique`) |

## Ensuite

| Lot | Quoi | Dépend de |
|---|---|---|
| 4 | **Affût et Aplomb visibles**, tubercules et mares croupies posés sur la rive (R14, R15, déc. 63) : jour 2 la maladie et l'Affût, jour 3 la chaleur et l'Aplomb | lot 3 ; corps de `dir-creatures` ; places de `dir-monde` ; pont |
| 5 | **Kyste** : prix des pièces (spec 014), forme appliquée sans rouvrir l'eau (`send_reshape`, attendu par `game.gd:515`) | pont (`dir-technique`) |
| 6 | **Chasseurs et espèces minimales par site** (déc. 24) et valeur de la nourriture par site (spec 012) | lot 3 (noms de lieux) |
| 7 | **Équilibre face au vol** (déc. 58) : coût du battement, guet, ascendances (R6) ; spec 015, puis réglage sur parties automatiques (`flight_pilot.gd`) | `dir-creatures` (vol), pont (`set_updraft`) |
| 8 | **Écosystème relié** (R31, spec 002) : `eco_sim` peuple la rive, trop chasser raréfie ; spec 012, tranche 4 | lots 6 et 9 ; `dir-creatures` (génome vers recette) |
| 9 | **Odeur portée par le vent, pistes** (R16, R17) : spec, puis règle, puis enseignement par le guide | lot 3 |
| 10 | Caméra unique par état (R23) et `shore_stage.gd` allégé (1 232 lignes) | après que Tom a joué |
| 11 | Parties automatiques en contrôle (R30) : code de sortie par âge | `dir-technique` (`scripts/verify.sh`) |
| 12 | Options d'image, vitesse du monde (accessibilité), nom de la lignée, arbre de lignée | lot 2 |

## Plus tard

- Partenaire à la couvée, trois souches, cinq milieux, Disette (déc. 41 et 42).
- Mort qui coûte ce qui n'a pas été transmis, œuf dormant (déc. 43).
- Cellule : onze organites sans code (Goûteur, Frange, Nasse…), Cuvette en cinq zones, champs locaux, Souffle du soir, défense par la forme, kyste dormant, grappe.
- Progression : conditions de déblocage des organites de base, pistes de Lignée, défis par site, carnet, profil tenu par le serveur.
- Spec 005 (dents, queue, mains, maîtrise), organes reliés aux capacités.
- Anneau Muet : règle d'irradiation et mémoire dans la sauvegarde. Migrations de sauvegarde.
- Tempéraments de la cellule chez les bêtes (R32). Âges III à V.

## Specs à écrire (par moi, avant le code du lot)

| N° | Sujet | Pour le lot |
|---|---|---|
| 013 | Branchements de la rive : pluie et bruit, temps sur le corps, Affût, Aplomb, tubercules, eau croupie ; clé unique des lieux | 3, 4 |
| 014 | Kyste : prix, ce qui s'achète, `send_reshape` | 5 |
| — | Espèces, chasseurs et nourriture par site : couvert par la spec 012 | 6 |
| 015 | Équilibre d'une créature qui vole | 7 |
| — | `eco_sim` relié à la partie : couvert par la spec 012, tranche 4 | 8 |

## Demandes aux autres directions

| À | Demande | État |
|---|---|---|
| `dir-technique` | Pont : `send_reshape` (cellule) ; envoi de `pools`, `open_sky`, `mounds`, `dig`, `foul` et lecture de l'état `beasts` (rive) ; plus tard `wind` dans `Senses`. Reconstruire la DLL après le lot 3. | à envoyer après le feu vert, détail dans `pont.md` |
| `dir-creatures` | Deux corps dessinés pour l'Affût et l'Aplomb (recettes existantes, `creature.rs:83`, `:89`), posés là où la règle le dit ; ascendances de `flight/terrain.gd` nourries par le vrai relief (R6). | à envoyer |
| `dir-monde` | Places des mares (eau croupie), des mottes à tubercules et du ciel ouvert par site, lisibles depuis `landscape/place.gd` ; signaler tout changement de clé de lieu. | à envoyer |
| `dir-creatures` | Spec 011 : `TrameChoices`, `compose`, groupe `senses`, lignes de trame, aperçu en direct, animation de construction. Spec 012 : corps tirés d'un genre de chasseur ou d'un génome. | envoyé le 22/12 |
| `dir-monde` | Spec 012 : places candidates par site et par genre, météo dirigée par la Donne, mise en scène des événements. | envoyé le 22/12 |
| `dir-son` | Pas sur la pierre (R8) et voix des deux nouveaux chasseurs quand ils seront visibles. | à envoyer avec le lot 4 |

## Demandes reçues

| De | Demande | État |
|---|---|---|
| `dir-technique` | Menu Image branché sur `VideoSettings` (`godot/bake/video.gd`) : préréglage, netteté, limite d'images, synchronisation, plein écran, un réglage par effet (liste du paysage) ; `VideoSettings.apply(get_viewport())` au démarrage (`game/game.gd`) ; retirer le `scaling_3d` forcé de `shore_stage.gd` ~225 | menu en cours (lot C) ; les deux appels restent à faire après le lot B |
| `dir-technique` | Signatures de pont attendues : P1 (`send_reshape`), P9 (spec 011), P10 (spec 012), P7 (neige profonde) ; ligne dans `pont.md` et message dès que le lot A est commité | à faire après le lot A |
| `dir-technique` | Optimisations faciles : cuvette de l'Étiage calculée une fois (`game/ebb.gd` ~80, ~132) ; `load_threaded_request` en avance (`game/game.gd` ~401, ~736) ; cacher `_world` et la loupe sous l'Étiage (~697-712) ; `await process_frame` entre deux petits (`shore_stage.gd` `_brood`) ; `span()` une fois (`shore_shine.gd` ~134) | à faire, fichier par fichier, quand aucun agent ne les tient |
| `dir-technique` | Rideau de chargement : habillage Membrane et branchement dans `game/game.gd` quand le socle `godot/bake/` est annoncé | en attente de son message |
| `dir-creatures` | `travel()` et pilotage du vol inchangés aujourd'hui ; liste de ce que `travel()` donne à venir | reçu |
| `dir-son` | Sons de la rive à brancher (`_ambience` de `shore_stage.gd`) : pas sur pierre et neige (`_on_step`), `dive`, `wing` (battement, claquement), `set_glide` (`_carry`), `set_submerged` et retrait de `_hush` (`underwater.gd`), `first_breath` une fois par partie (sauvegarde), `aurora` et `meteor` (`night_sky.gd`), `SoundDirector.shutdown()` avant chaque `quit` (`game/game.gd`) ; détail dans `docs/studio/dir-son.md` | à faire dès que le lot B rend `shore_stage.gd` (lot « sons et finitions de la rive ») |
| `dir-technique` | Socle de chargement commité (7119ad1) : habiller `BakeCurtain` en Membrane depuis `godot/ui/`, brancher `BakeLoader` dans `game/game.gd`, `DiskCache.purge_tmp()` au démarrage, ligne « Cache : X Mo — Vider » dans les options | à lancer dès qu'un agent se libère |
| `dir-technique` | Chargement de la rive (`docs/optimisation/chargement-rive.md`, 37f5c06) : 1) couper `_ready`/`_begin` de `shore_stage.gd` (195-215) en étapes du `BakeLoader` avec un `await` entre `settle`, gîte, météo, puis un corps par étape (section (c) du document) ; 2) brancher `ShaderWarmup` (`godot/bake/warmup.gd`) comme dernière étape avant de lever le rideau (sol, eau, herbe, arbre, peaux du joueur et de la chasseuse, neige, particules de météo ; `compilations()` ne doit plus monter en jeu) ; 3) enchaîner les étapes du paysage quand `dir-monde` les expose | à lancer dès que l'agent rive a rendu `shore_stage.gd` |
| `dir-monde` | `game/game.gd`, `_choose_site` : ajouter les quatre `res://globe/data/*.res` à `_loading.behind([GLOBE], …)` | à faire après le lot thème (qui tient `game/`) |
| `dir-monde` | Sons de neige : relier `dug(force)` et `thrown(force)` de `snow/snow.gd` à `snow_dig` et `snow_throw` | transmis à l'agent rive |
| `dir-monde` | Nuit lisible : `shore/day_light.gd` (air 1,8, SDFGI coupé la nuit, teinte d'aurore) | écrit, à commiter après capture de nuit |
| `dir-monde` | À venir : `build_steps(loader)` du paysage et registre des corps pour les traces (lignes à changer dans `shore_stage.gd`) | en attente de son commit |
| `dir-monde` | Spec 012 : indices et non coordonnées, objets de jeu seuls reconstruits à l'aube, état du sol continu, crue à ± 0,3 m, éboulis posé, un événement de terrain par jour annoncé la veille | porté dans la spec le 22/12 |

## Notes au producteur

Aucune pour l'instant (aucun lot fini).

## Pour dir-creatures (relevé le 22/12 à 18 h 40, pas envoyé par message)

- Construction du corps dans la Trame : un lambeau de chair apparaît seul sur le dos au début des muscles ; la chair est un rouge uni qui fait « peinture » ; sur l'éventail, les rayons d'aile restent des fils nus très longs.
- Des yeux placés sur une ligne laissent les pédoncules ou le mât hérités sans yeux.
- Image figée de `Creature.setup` (0,35-0,45 s) : poids des voiles (`veil_rig.add_bones`, boucle GDScript sur tous les sommets) 175-195 ms ; organes et duvet 90-110 ms ; peau et yeux 50-65 ms.
- `body_plan.gd` ne suit qu'une chaîne par racine de membre : une seconde paire de pattes sur le même bassin n'est posée par personne ; rustine chez moi : `godot/shore/orphan_drive.gd`, à retirer quand c'est corrigé.
