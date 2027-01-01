# De la rive au monde ouvert : ce qu'il faut emporter

Lot A, relevé du 26/12/2026, par lecture du code seule : rien n'a été lancé. Décisions 140 et 147.

**En bref.** Changer l'aiguillage ne suffit pas. Le monde ouvert ignore le corps composé dans La Trame, n'a qu'une sauvegarde pour trois lignées, et un corps ailé n'y vole pas hors du menu de debug. Le joueur perd surtout la couvée (seule façon dont son corps change après La Trame), le guide, la musique et le temps qu'il fait. Le monde ouvert hérite de cinq scripts de la rive et en charge d'autres : la rive ne peut pas être supprimée avant un déménagement.

Conventions : les chemins partent de `T:\propagule`. `SS` = `godot/shore/shore_stage.gd`, `OW` = `godot/world/open_world.gd`, `OL` = `godot/world/open_life.gd`, `G` = `godot/game/game.gd`. Taille : S = une partie de lot, M = un lot, L = plusieurs lots (estimation, non mesurée). « Supposé » marque ce que le code ne prouve pas.

## Tableau 1. Ce qui n'existe que sur la rive

### Le corps et la lignée

| Quoi | Où | Proposition | Raison | Taille |
|---|---|---|---|---|
| Corps composé dans La Trame, avec sa robe et les gènes de la cellule | SS:224, SS:603, SS:626 ; en face, corps fixe OW:118 et OW:122 | déménager | Sans lui, l'éditeur ne sert à rien. `OW:273` et `OL:219` savent déjà changer de corps | M |
| Sens aiguisés et coût en faim du corps composé | `godot/game/trame_passage.gd:209` ; en face `OL:202` ne passe pas `upkeep` | déménager | `WildSim.open` accepte déjà `senses` et `upkeep` (`crates/godot_bridge/src/wild.rs:116`) | S |
| Étoffe non dépensée, changée en réserves de départ | `godot/game/trame_passage.gd:235`, `crates/core_sim/src/shore.rs:307` | refaire autrement | `wild` n'a pas d'équivalent de `stock` : petite règle Rust à ajouter | S |
| Couvée : trois petits à l'aube, on en choisit un, le corps change de génération | SS:472, SS:530, SS:571, `godot/shore/brood_view.gd:15` | refaire autrement | C'est le cœur du genre ; elle est liée à la fin de nuit de la rive, il lui faut un moment à elle au gîte | L |
| Mues | introuvables dans le code | rien à faire | Aucune mue n'existe ; la couvée est le seul changement de corps après La Trame | - |
| Allure choisie (Calme, Vive, Rude) | `G:832`, `godot/game/lineage_pick.gd:22` ; en face `crates/godot_bridge/src/herds.rs:26` (constantes) | déménager | Le choix resterait affiché sans effet ; `WildSim` l'accepte, `HerdSim` demande un paramètre de pont | S |
| Résistance gardée après une guérison | SS:1437 | déménager | `WildSim.open` accepte `hardy` ; il suffit de le garder | S |
| Vol | SS:963, SS:992 ; en face, permis en debug seulement : `OW:457` | déménager | Un corps ailé, payé dans La Trame, ne ferait que bondir | M |
| Plongée volontaire | SS:992 ; `OW:457` | déménager | Même condition de debug que le vol | S |
| Rencontre des arbres en vol, rafales, fil d'air au bout des voiles | SS:1142, SS:1175 | déménager | Sans cela, on vole à travers les houppiers | M |

### Le danger

| Quoi | Où | Proposition | Raison | Taille |
|---|---|---|---|---|
| La Coureuse, chasseuse attitrée | SS:311, SS:1006, `crates/core_sim/src/shore.rs:72` | abandonner | Les espèces tirées et leurs attaques la remplacent ; garder l'idée d'une façon de chasser portée par une espèce | - |
| L'Affût (guette la berge) et l'Aplomb (fond du ciel) | `godot/shore/shore_cast.gd:10`, `crates/core_sim/src/shore/beasts.rs` | refaire autrement | En faire deux façons de chasser d'espèces tirées, pas deux bêtes à part | L |
| Avertissement avant la charge : phrase, cri, regard par-dessus l'épaule | SS:1386, `godot/shore/shore_camera.gd:223` | déménager | Une mort sans signe est injuste ; la caméra du monde ouvert hérite déjà de ce regard, personne ne l'appelle | S |
| Chevrons de menace, chasseurs perçus | `godot/shore/shore_hud.gd:202`, `:208` | déménager | L'affichage est déjà chargé par le monde ouvert, qui n'y montre que le coup reçu (`OL:342`) | S |
| Se cacher dans l'herbe haute | SS:854, `crates/core_sim/src/shore.rs:678` ; en face `godot/world/open_herds.gd:151` | refaire autrement | Se tapir n'y réduit que le bruit et l'allure ; la règle est à écrire dans `herds` | M |
| Secousse de caméra au coup reçu | SS:1403 ; en face, zéro fixe `OW:330` | déménager | Le coup doit se sentir | S |

### Le temps, le ciel, le lieu

| Quoi | Où | Proposition | Raison | Taille |
|---|---|---|---|---|
| Météo qui change : pluie, crue, brume, orage, froid | SS:813, SS:1239, SS:1255 ; en face, figée au sec : `godot/world/open_land.gd:189`, `OL:305` | refaire autrement | Le nœud météo y est déjà ; il faut une règle par région, hors périmètre de la spec 026 | L |
| Neige qui se creuse sous les corps | `godot/snow/snow.gd:49`, branchée après SS:365 | déménager | Elle lit la carte des traces de la rive : à adapter au sol du monde ouvert, après la météo | M |
| Ciel de nuit : aurore, étoiles filantes, météorite | SS:366 | déménager | Le monde ouvert a la nuit et la lune, pas ces événements | M |
| Événement du jour et présages (matin, soir) | `godot/shore/shore_omens.gd:22`, SS:1461, `crates/core_sim/src/shore/omens.rs:42`, `:51` | refaire autrement | Ils donnent une raison de vivre un jour de plus, mais supposent un seul lieu | L |
| Plantes, temps et bêtes du jour tirés par la Donne | `godot/shore/shore_deal.gd:62`, `crates/core_sim/src/deal.rs:16` | abandonner | Les plantes et les espèces du monde ouvert ont leur propre tirage | - |
| Première arrivée adoucie (Donne d'accueil) | `godot/game/first_run.gd:23` | refaire autrement | La première demi-heure doit rester clémente, par `temper` et `mercy` | S |
| Paysage façonné : ruines, voûtes, rivière dessinée, sous-bois | en face, vides : `godot/world/open_land.gd:143` ; climats SS:57 | refaire autrement | Ce sont les images les plus travaillées du jeu : en faire des lieux de la planète | L |
| Courant qui emporte, éclaboussures | SS:1040, SS:1081 ; en face `OW:394` | déménager | Attendre que les rivières du monde ouvert se voient | M |
| Image et son sous l'eau | SS:338 | déménager | À faire avec la plongée | S |

### Manger, dormir, mourir

| Quoi | Où | Proposition | Raison | Taille |
|---|---|---|---|---|
| Creuser les tubercules | SS:1373, `godot/shore/shore_mounds.gd` ; en face, racines mangées sans geste `OL:479` | déménager | Un geste de plus, et les maillages sont déjà utilisés là-bas | M |
| Anneau de bouchées et refus dits | SS:667 ; en face, une phrase `OL:661` | déménager | On ne sait pas pourquoi une bouche refuse une plante | S |
| Charogne et œufs | `godot/shore/shore_omens.gd:110`, `crates/core_sim/src/shore/build.rs` | refaire autrement | La charogne n'a pas de corps dessiné et les nids sont toujours vides : à faire avec « tuer et manger une bête » | L |
| Bilan de la nuit, « Vivre un jour de plus », nouveau départ | SS:1483, SS:439, `G:855`, `G:865` | abandonner | Dans le monde ouvert les jours s'enchaînent et la mort ramène au gîte (`OL:409`) | - |
| Aube montrée en entier | SS:863 | refaire autrement | Beau moment, à lier au réveil au gîte et à la couvée | S |
| Dureté qui monte chaque jour | SS:748 | refaire autrement | Le monde ouvert a déjà les espèces fortes qui reviennent après le troisième jour | S |

### Entendre et comprendre

| Quoi | Où | Proposition | Raison | Taille |
|---|---|---|---|---|
| Guide : une cinquantaine de phrases, conseils et leçons | `godot/shore/shore_lines.gd:23`, SS:1512, SS:1529, SS:1570 | refaire autrement | Beaucoup parlent de la chasseuse et de la première nuit ; reprendre les gestes (vol, plongée, plaie, froid) | M |
| Interrupteur « guide » | SS:120, `G:846`, `G:906` | déménager | Les phrases du monde ouvert (`OL:333`) ne se coupent pas | S |
| Musique qui suit le jour, le danger, le vol, l'aube | `godot/audio/music/conductor.gd:199`, `:388` | déménager | Le chef d'orchestre lit `_shore` ; il lui faut une source commune | M |
| Voix selon la faim, le froid, la peur ; crier | SS:1306, SS:1640 | déménager | La touche « Crier » est dans les réglages et ne ferait rien | S |
| Sons du corps : souffle, tension, se coucher, frottement, herbe, ailes | SS:1053, SS:1095, SS:1125, SS:1300, SS:1327 | déménager | Le monde ouvert n'a que pas, glissade, repas, ambiance et troupeaux | M |
| Première inspiration hors de l'eau | SS:1118 | déménager | Le passage de l'eau à l'air est le moment fort du jeu | S |
| Sauteurs et filantes (petites bêtes qui fuient) | SS:662, `godot/shore/shore_critters.gd:10` | déménager | Vie à peu de frais, sans règle | M |
| Lueur, yeux, éclairage d'appoint des corps | `godot/shore/shore_shine.gd` | refaire autrement | À juger en image : le monde ouvert a sa propre lumière | S |
| Pause, options, Strate en jeu | `G:977` ; en face, `godot/world/open_pause.gd` | pause et options faites ; Strate à déménager | [La pause du monde ouvert](menu-et-ecrans.md#la-pause-du-monde-ouvert) | S |
| Secousses et éclairs réduits | `godot/game/comfort.gd:16` | déménager | Ne lit que `_shore` : réglage sans effet ailleurs | S |

## Tableau 2. Ce que le monde ouvert emprunte à la rive

À déplacer avant toute suppression.

### Godot

| Emprunt | Où | À faire |
|---|---|---|
| `shore_stage.gd` entier, pour la seule classe `KeyHud` | `OL:20`, `OL:138`, `OL:591` ; classe à SS:1645 | Sortir `KeyHud` en premier : cette ligne charge toute la rive (`shore_hud.gd` et `shore_lines.gd` suivent) |
| `shore_camera.gd` (héritage) | `godot/world/open_camera.gd:1` | Déplacer ; elle charge elle-même `controls`, `den`, `landscape_stage`, `shore_contact` (`shore_camera.gd:6` à `:10`) |
| `landscape_stage.gd` (héritage) | `godot/world/open_land.gd:1` | Déplacer ; il hérite de `godot/landscape/landscape_proof.gd` |
| `day_light.gd` (héritage) | `godot/world/open_light.gd:1` | Déplacer |
| `shore_feeding.gd` (héritage) | `godot/world/open_table.gd:1` | Déplacer |
| `obstacle_walk.gd` (héritage), avec `obstacle_rule.gd` | `godot/world/open_trunks.gd:1` | Déplacer |
| `den.gd`, avec `den_room.gd` | `OW:18`, `OL:15`, `godot/world/open_den.gd:6` | Déplacer |
| `shore_mounds.gd` (deux maillages) et ses shaders | `OL:17`, `OL:479` | Sortir les deux maillages |
| `controls.gd` | `OW:15` ; hors du monde ouvert : `godot/ui/bindings.gd:5`, `godot/editor/trame.gd:15` | Déplacer : La Trame et le menu des touches en dépendent aussi |

### Rust

| Emprunt | Où | À faire |
|---|---|---|
| `Pressure`, `Target`, `Temper`, `DEN_REACH`, `HUNTER_DEPTH` | `crates/core_sim/src/wild.rs:20` | Module commun ; définitions : `shore/curve.rs:14`, `:23`, `shore.rs:42`, `:66`, `:84` |
| `MEALS` | `crates/core_sim/src/wild/forage.rs:12` ; défini `shore.rs:40` | Vers `vitals` |
| `checksum` | `crates/core_sim/src/wild/save.rs:9` ; défini `shore/save.rs:188` | Module commun, à l'octet près : les sauvegardes en dépendent |
| `Temper`, `Pressure` | `crates/core_sim/src/herds.rs:19`, `crates/core_sim/src/fauna/react.rs:5` | Module commun |
| `plenty`, `Kind`, `Temper`, `MEALS`… | `crates/core_sim/src/deal.rs:16` | La Donne dépend de la rive |
| `seed_for`, `Domain`, `Watch`, pris à la Donne | `crates/core_sim/src/fauna.rs:20`, `crates/core_sim/src/pond.rs:14` | La Donne ne peut pas partir d'un bloc : sortir ce tirage, sans changer un dé |
| Pont : `Gait`, `Temper`, `Kind` | `crates/godot_bridge/src/herds.rs:15`, `wild.rs:10`, `deal.rs:6` | Suivent le module commun |
| Tests | `crates/core_sim/tests/wild.rs:6`, `herds.rs:11`, `fauna.rs:9` | `wild.rs` compare le monde ouvert à la rive : remplacer par des empreintes figées |

`core_sim::planet::shore` n'a rien à voir : ce sont les rivages de la carte. Ne pas le supprimer.

## Tableau 3. Ce qui dépend de la rive ailleurs

### Déroulement et sauvegardes

| Quoi | Où | Effet du débranchement |
|---|---|---|
| Sortie de l'eau : Étiage, La Trame, puis la rive | `G:765`, `G:800`, `G:829` | Le point d'aiguillage |
| `--start=trame` | `G:150`, `godot/game/trame_passage.gd:134` | Finit sur la rive par un autre chemin : à changer aussi |
| `--start=creature` | `G:148` | Reste, par argument |
| Préchargement pendant le bilan de la cellule | `G:740` | Chargerait la rive pour rien |
| Reprise d'une lignée à l'âge `shore` | `G:404` | Rouvrirait la rive |
| Écriture de la lignée | `G:715` | N'écrit l'âge `shore` que si `_shore` existe |
| Âges lisibles : `cell`, `shore` | `godot/game/save_file.gd:9`, `:78` | Tout autre âge est jugé illisible et mis de côté |
| Vie du monde ouvert : un seul fichier | `OW:35`, `OW:499` | Trois lignées, une seule vie |
| Contenu de cette vie | `OW:506` | Ni corps, ni robe, ni lignée, ni allure |
| Taille des espèces, réglée sur le corps de départ | `OW:198`, `crates/core_sim/src/fauna.rs:179` | Il faut garder la recette de départ, sinon la faune change à la reprise |
| Le monde ouvert remplace toute la scène du jeu | `godot/game/open_door.gd:41` | Strate, musique, pause et écriture de la lignée disparaissent |
| Résumé au menu (« La première nuit », « Jour N ») | `G:285` | Texte faux |

### La Strate

| Exploit ou trouvaille | Où | Compté sur la rive à | Dans le monde ouvert ([spec 049](../specs/049-strate-du-monde-ouvert.md)) |
|---|---|---|---|
| « Anneaux de veille », « La nuit intacte » | `godot/game/progress/catalog.gd:77`, `finds.gd:22` | SS:1506 | un jour et une nuit sans morsure ni mort |
| « Boue de fuyarde », « Les traces de fuite » | `catalog.gd:89`, `finds.gd:23` | SS:1399 | une bête qui chargeait renonce |
| « Le premier gîte » | `finds.gd:24` | SS:1420 | une nuit dormie au gîte jusqu'à l'aube |
| « Limon d'en face » | `catalog.gd:101` | SS:1420 | une autre berge gagnée à la nage |
| Toute la couche des lieux | `finds.gd:51` | `G:834` | pas fait |
| Première inspiration | - | `G:786` : survit si l'on garde `_leave_water` | pas concernée |
| Annonce en jeu | `progress.gd:192`, `:295` | Écran `shore` seulement | `godot/world/open_strate.gd` |

Écran : [vivre-dans-le-monde.md](vivre-dans-le-monde.md#ce-que-la-strate-compte). Tant que la couche des lieux n'est pas comptée, le pourcentage de la Strate (`finds.gd`, `percent`) ne peut pas atteindre 100 % pour qui ne l'a pas déjà.

### Textes

`godot/ui/loading_veil.gd:14` et `:15` (« Sur la rive », « La chasseuse »), `godot/game/lineage_pick.gd:22`, `godot/ui/bindings_menu.gd:28`, `G:804` (« ses filles marchent sur la rive »). Aucun mot de rive trouvé dans `godot/game/guide_lines.gd` : le guide de la cellule reste juste.

### Preuves et outils

| Quoi | Où | Effet |
|---|---|---|
| Fin de parcours « GAME: end of the tour » | `G:878` | N'est écrite qu'au bilan de la rive : tour et ronde n'auraient plus de fin |
| `headless-check.sh` | `scripts/headless-check.sh:34` | Attend cette ligne ou « LANDSCAPE: no compute device » ; le monde ouvert écrit autre chose (`OW:133`) et, sans carte graphique, la porte attend 240 s |
| `tour.sh`, `ronde.sh` | `scripts/tour.sh:78`, `scripts/ronde.sh:63` | Parcours à refaire jusqu'au monde ouvert |
| `verify-commit.sh` | `scripts/verify-commit.sh:173`, `:175` | Appelle les deux contrôles courts |
| `shore-check.sh` | `scripts/shore-check.sh:63` | Marche tant que `--start=creature` reste ; il manque son jumeau pour le monde ouvert |
| `vue.sh`, `planche-textures.sh` | `scripts/vue.sh:20`, `godot/tools/viewpoint.gd:32`, `:41` | Photographient la rive, pas ce que le joueur verra |
| `perf-bench.sh`, `perf-ab.sh` | `scripts/perf-bench.sh:41`, `scripts/perf-ab.sh:29` | Le banc « jeu » joue le parcours, donc la rive |
| Petits bancs | `godot/tools/shader_pair.gd:36`, `godot/locomotion/skin_shot.gd:9`, `godot/props/_sow_proof.gd:27`, `godot/landscape/obstacles_proof.gd:201` | À reprendre au second temps |
| Tests Rust de la rive | `crates/core_sim/tests/shore.rs`, `shore_build.rs`, `shore_prints.rs` | `shore_prints.rs` garde aussi les besoins (`vitals`) : le refaire sur `wild` avant de le perdre |

## Ordre conseillé des lots

Premier temps (autorisé) :

1. **Naître au monde ouvert avec le corps de la lignée** : corps, robe, sens, faim, allure ; recette gardée dans la sauvegarde et donnée à `HerdSim` ; un fichier par lignée ; puis l'aiguillage, le préchargement et `--start=trame`. C'est le lot E. (M à L)
2. **Vol et plongée hors debug**, tout de suite après, ou dans le même envoi à Tom. (M)
3. **Pause, options et couper-guide** : lot D. (M)
4. **Preuves** : une ligne de fin dans le monde ouvert, contrôle court, ronde. (M)
5. **Strate** comptée depuis le monde ouvert, et textes « rive ». (S à M)

Ensuite, ce qui rend le monde vivant : signes avant la charge et secousse ; guide des premiers gestes ; musique ; voix et sons du corps ; couvée ; météo, puis neige et ciel de nuit ; événements du jour ; petites bêtes ; lieux façonnés.

Second temps (après l'accord de Tom) : `KeyHud`, puis `controls`, puis les cinq scripts hérités, le gîte et les mottes ; module Rust commun, empreintes identiques ; bancs et `vue.sh` ; suppression en dernier.

## Questions à Tom

1. La couvée revient-elle, et quand : à chaque aube au gîte, ou quand le joueur le décide ? Proposé : quand il le décide, au gîte.
2. Une lignée déjà arrivée à la rive renaît-elle au monde ouvert, même corps, au premier jour ? Proposé : oui, avec une copie de l'ancien fichier.
3. Garde-t-on des chasseuses reconnaissables, ou les espèces tirées suffisent-elles ? Proposé : les espèces, avec des façons de chasser variées.
4. Les neuf paysages façonnés deviennent-ils des lieux de la planète ? Proposé : oui, un à la fois.
5. Une fois les emprunts déménagés, peut-on supprimer le code de la rive ?

## Ce que le premier temps fait perdre au joueur

Du plus gênant au moins gênant (classement proposé) :

1. **Voler et plonger**, si le lot 2 ne suit pas : les voiles achetées dans La Trame ne servent plus.
2. **La couvée** : le corps ne change plus jamais après La Trame.
3. **La pause et les options en jeu** : le monde continue pendant qu'on cherche la sortie.
4. **Les signes du danger** : cri, chevrons, regard en arrière, herbe qui cache.
5. **Le guide** des premiers gestes et ses leçons.
6. **La musique**, puis la voix et les sons du corps.
7. **La pluie, la neige, l'orage** : ciel toujours clair.
8. **Un but et une fin** : bilan de la nuit, présages, événement du jour.
9. **Les beaux lieux** : ruines, voûtes, rivière, sous-bois.
10. **Les exploits** de la rive, qui ne se gagnent plus.
11. Creuser, anneau de bouchées, réserves de départ, petites bêtes, aurores, secousses.

Il y gagne une planète entière, des troupeaux d'espèces tirées et des jours qui s'enchaînent.

### Ce qui casserait si l'on ne changeait que l'aiguillage

- **La Trame** : on composerait un corps, puis on naîtrait dans le corps fixe (`OW:122`), sans robe, ni sens, ni réserves.
- **Sauvegardes de lignée** : la lignée resterait enregistrée comme cellule, puisque la scène du jeu est détruite (`open_door.gd:41`) ; la reprendre ramènerait dans l'eau. Celles déjà à l'âge `shore` rouvriraient la rive (`G:404`). Une deuxième lignée mettrait de côté la vie de la première (`OW:499`) ; une troisième écraserait sans doute cette copie (supposé : effet de `rename_absolute` non essayé).
- **Format** : ajouter un âge à `save_file.gd:9` rend le fichier illisible pour l'ancien code après un retour en arrière. Mieux vaut un fichier à part pour le monde ouvert.
- **Exploits de la Strate** : recomptés depuis le monde ouvert (spec 049), sauf les lieux.
- **Couvées** : aucun code du monde ouvert ne les appelle ; pas d'erreur, elles disparaissent.
- **Textes du guide** : ceux de la cellule restent justes ; ceux de la rive ne se disent plus ; restent faux les textes listés au tableau 3.
- **Corps ailé et changement d'origine** : le corps actuel est choisi exprès sans voiles (`OW:46`). Un éventail issu de La Trame doit être essayé en passant un recentrage ; je n'ai pas vérifié si la toile le supporte.
- **Preuves** : `headless-check.sh`, `tour.sh` et la ronde n'atteindraient plus leur ligne de fin.

## Contrôle

La plupart des références ont été relues ligne à ligne dans le code. Puis dix lignes tirées au hasard, dix justes : `shore_lines.gd:23`, SS:1053, SS:1118, SS:1125, `G:740`, `G:855`, `G:865`, `OW:18`, `OW:35`, `OW:330`. Rien n'a été essayé en jeu : les effets annoncés se déduisent du code. Lu seulement en partie : `shore_hud.gd`, `shore_meal.gd`, `shore_critters.gd`, `guide.gd`, `ebb.gd`.

## Où on en est au 31/12/2026

Lu dans le code, rien relancé. Les tableaux ci-dessus restent le relevé du 26/12 : leurs numéros de ligne ont bougé.

- **Fait** : le corps de La Trame, sa robe, ses sens, sa faim et l'allure, pour la vie et pour les troupeaux (`open_world.gd`, `open_life.gd`, `open_herds.gd`) ; une vie par lignée (`game/open_door.gd`) ; vol et plongée (`open_moves.gd`) ; pause et options (`open_pause.gd`) ; musique, pluie et ciel de nuit.
- **Pas fait** : la couvée ([portees.md](portees.md)).
- **La rive reste nécessaire** : le monde ouvert hérite encore de ses scripts (`open_camera.gd`, `open_table.gd`, `open_trunks.gd`) et prend `KeyHud` dans `shore_stage.gd`.
