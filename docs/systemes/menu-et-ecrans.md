# Menu et écrans

État au 22/12/2026, complété depuis (dates dans le texte). Décision 49, lot 2 de [dir-jeu.md](../studio/dir-jeu.md). Style : [ecran-style-membrane.md](ecran-style-membrane.md).

## Ce que ça fait

- **Menu** (`game/main_menu.gd`) : Continuer (s'il y a une partie), Nouvelle lignée, le monde ouvert sans lignée, Strate, Options, Crédits, Quitter, Ancienne rive (si une lignée est sortie de l'eau).
- **Crédits** (`ui/credits_menu.gd`) : licence GPL v3 en tête, emprunts, texte de la licence de Godot (`Engine.get_license_text()`). Molette, flèches, Page haut et bas, stick gauche ou droit, croix. « Retour », Échap, B ou Start ramènent au menu.
- La liste est une **copie** de `THIRD_PARTY.md`, qui est hors de `res://` et manquerait à un jeu exporté. Toute ligne ajoutée là-bas s'ajoute à `SECTIONS`.
- **Première ouverture** (`game/first_run.gd`) : ni fichier de partie, ni lignée dans `memory.cfg`. L'ouverture démarre sans menu, avec la première lignée (La Filante), l'allure Vive et le premier lieu (Basses rues). Ensuite, le menu. Décision 84.
- **Page de lignée** (`game/lineage_page.gd`, [spec 039](../specs/039-page-de-lignee.md), 27/12) : « Recommencer » ouvre une page au lieu de demander « Effacer et recommencer ? ». Elle montre ce que la partie contient (`born`, `body`, `day`, `site`, ou `recipe` et `tier` pour une cellule), rien d'autre ; ce qui manque ou ne se lit plus n'est pas montré. « Laisser vivre sans toi » dit sa conséquence sous son nom et mène à l'allure ; « Retour », Échap ou B défont chaque pas. Aucun fichier ne bouge avant la première écriture de la vie neuve ([vivre-dans-le-monde.md](vivre-dans-le-monde.md), « Recommencer »).
  - **Portraits** (`game/body_portrait.gd`) : un `SubViewport` posé sous la racine, un corps par portrait, bâti dans un fil par `BodyBuild`. L'écran fermé (`let_go`), plus rien ne se monte et le corps s'en va quand ses fils ont fini : le libérer tout de suite ferait attendre le menu. Ailes repliées par `editor/trame_bones.gd` (`folded`), comme dans La Trame. Le cadre se calcule sur les os (`need`, `height`), l'écran donne à tous le même recul et le même sol (`frame`). L'angle (`facing`) est choisi à la fin du calcul : seize angles essayés, un par image, notés sur la part des yeux et de la tête qu'aucun os ne cache, avec une préférence pour le trois quarts (`HABIT`) ; `agree` donne le même à plusieurs corps, `face` l'impose et fait suivre les lampes. L'ombre est faite de disques fondus, sans lumière ; celle d'une patte se pose sous la patte lue sur la peau (`_find_soles`), pas au point d'appui du plan, qui est la cheville ; `grounds` dit où poser les pieds pour qu'aucune ombre ne soit coupée, et la page recule s'il n'y a pas de place. `has_failed` : la peau est refusée ; un calcul lent n'est pas un refus, la carte dit « Ton corps se prépare. ». Un corps prêt se montre seul ; le cadre commun se refait quand l'autre arrive et y glisse en `GLIDE` secondes (`lineage_page.gd`). Réglages en tête du fichier : `FILL`, `EDGE`, `CROWN`, `FOV`, `TURN`, `RISE`, `SWAY`, `SHADE`, `PAW_SHADE`.
  - **Fond** : page ouverte, le calque des cellules du menu (`_world` de `game_world.gd`) s'efface en `HUSH` (0,25 s) et revient par tous les chemins ; `lineage_pick.gd` suit l'état de la page, pas les gestes.
  - **Double appui** : `CALM` (0,45 s) dans `lineage_pick.gd`, compté en images. Un bouton agit au relâchement, mais seulement si l'appui a commencé dans le calme (`_listen`). Il vaut pour les cartes, à l'ouverture comme au retour, la page, l'allure, et le retour au menu (`leave`).
  - **Aujourd'hui, un seul corps** pour toute vraie partie : rien ne change encore le corps dans le monde ouvert (`born` et `body` sont les mêmes). Le second paraîtra seul avec la couvée. Une partie de cellule ou de rive ne garde pas son premier corps.
  - **Preuve** : `godot/game/lineage_page_proof.gd`, sans affichage, `LINEAGE: PASS`, `APPDATA` dans un dossier d'essai dont le nom contient `lignee`. En fenêtre, `--only=images --out=<dossier>` : seize images et le contraste. Pas prouvé : la durée des images sur la vraie carte.
- **Allure** (`game/lineage_pick.gd`) : après « Choisir » ou « Laisser vivre sans toi » : Calme, Vive, Rude. Elle est gardée dans la partie (`temper` : 0, 1, 2) et passée à la rive (`ShoreSim` et `DealSim`) et à la vie du monde ouvert (`WildSim`, par `open_life.gd`) ; les troupeaux, eux, ne la lisent pas. « Reprendre » garde l'allure de la partie ; une partie ancienne est Vive. Elle ne change rien à la phase cellule.
- **Pour cent** : mesures des lignées (part de la meilleure des trois ; « Autonomie » est la réserve rapportée à l'entretien), ébauches, Kyste, choix du petit (les valeurs brutes en m/s et en secondes sont retirées).

- **Kyste** (`game/game.gd`, `_open_kyste`) : l'eau et le guide attendent tant qu'il est ouvert, comme sous la pause. Jusqu'au 31/12, changer d'écran les remettait en marche aussitôt : on pouvait être mangé derrière, et pousser un organite faisait nager la cellule.
- **Preuve du menu et des parties, sans affichage** : `godot --headless --path godot --script res://game/world_passage_proof.gd -- --passage=bare --out=<dossier>`, `PASSAGE: PASS` ; `APPDATA` dans un dossier dont le nom contient `essai`, où elle écrit ses propres parties. `--only=<cas>` ne joue qu'un cas (`_bare`).

## Lisibilité (22/12, après jugement)

- **Bilan** : le classement montre chaque lignée en part de la meilleure, avec une barre. Les décomptes d'actes restent des nombres (décision 83).
- **Onglets** (Image, Commandes, Touches) : l'onglet ouvert se remplit d'ambre (`Colony.mark_tab`), les autres restent pleins.
- **Strate** : plus d'onglets, la carotte est le seul sélecteur (clic sur une couche, LB et RB, Page haut et bas). Elle ne montre les dépôts que de la couche ouverte ; seule la ligne sous le focus dit comment l'obtenir. La cellule de la lignée est dessinée vivante avec ses parures (`show_cell`, appelée par `game/progress/progress.gd`) ; sans monde de cellule (la rive), le médaillon reste.
- **Aides de commandes** : `ui/key_hints.gd` (Kyste, Strate). L'invite qui propose un Kyste après une ébauche nomme la touche ou le bouton, selon le dernier appareil touché (`game.gd`).
- **Options** : chaque curseur dit sa valeur en pour cent.
- **Texte** : `Detail` à 22, `Small` à 21 (20 et 18 avant).

## Essayer

- Parcours des écrans, une capture chacun et la liste des boutons sans effet : `godot --path godot --windowed --resolution 1920x1080 res://ui/screens_tour.tscn -- --out=<dossier>`.
- Détourner `APPDATA` vers un dossier d'essai avant de lancer : la sauvegarde réelle n'est pas touchée, et un dossier neuf rejoue la première ouverture.
- `--autoplay` et `--save=` gardent le menu. `--temper=0|1|2` règle l'allure du pilote.

## Limites

- Manette et molette non essayées à la main ; le défilement est vérifié par action simulée.
- Une partie commencée puis quittée pendant l'ouverture n'a pas de sauvegarde : le menu s'affiche, sans « Continuer ».
- `snapshot()` de la rive ne garde pas `temper` : c'est `game.gd` qui l'ajoute à l'écriture.
- Les textes de licence sont dans `godot/THIRD_PARTY_NOTICES.txt`, livré avec le jeu, pas affiché par l'écran ; Godot n'emporte pas les `.txt` à l'export sans un filtre (`docs/a-auditer.md`).
- Après la sortie de l'eau, dans la même séance, `_store` (`game.gd`) écrit encore la cellule : `_world` n'est pas libéré. La nuit sur la rive n'est donc pas sauvegardée avant une reprise. Antérieur à ce lot, à corriger.
- Jugement du 22/12 (second passage) : **non satisfait** ; ses deux points graves (Strate en double, petit texte) sont corrigés, sans nouveau passage du juge.
- Restent : la phrase des lignées à aligner à l'œil après tout changement de texte ; rappel LB et RB absent près des onglets d'Image, Commandes et Touches ; « Symétrie » et « Rétablir » sans touche dans l'aide du Kyste ; interrupteurs sans « Oui / Non » ; « Reposer » désactivé très pâle ; le Kyste n'a été capturé qu'à +0 % ; « 100 % = la meilleure des trois » n'est pas dit sur les lignées ; fiche du globe en verre presque nu (`globe/`).
- Le texte agrandi n'a pas été revu hors de ces écrans (HUD, rive, Trame).

## Réglages et mémoire

- `user://settings.cfg` (image, son, confort, touches, guide) et `user://memory.cfg` (dernière lignée, film d'ouverture déjà vu) se lisent et s'écrivent par un seul script, `ui/prefs.gd`. Un nouveau réglage passe par lui.
- **Absent** : tout est d'origine, sans un mot. **Abîmé** (coupé en plein mot, rempli de zéros) : pareil, le fichier est mis de côté (`.illisible`, puis `-2`, `-3`…), et le menu le dit une fois : « Tes réglages étaient abîmés : ceux d'origine sont revenus. »
- **Tenu par un autre programme** : réglages d'origine pour cette séance, fichier ni déplacé ni récrit. Un réglage changé pendant ce temps vaut pour la séance et n'est pas gardé ; rien ne le dit.
- **Écrire** : à côté (`.tmp`), relu, puis renommé. Un réglage changé garde tous les autres.
- **Une valeur d'un autre genre** (un mot à la place d'un nombre) : la valeur d'origine pour elle seule, le fichier reste. Une valeur du bon genre mais absurde passe.
- **`memory.cfg` perdu** : « Continuer » ouvre la première lignée qui a une partie, dans l'ordre des cartes et non la dernière jouée ; le film d'ouverture se rejoue en entier. Sans aucune partie, c'est la première ouverture.
- Un fichier coupé juste entre deux lignes se lit sans ses dernières lignes : rien ne le montre.
- Preuve : `game/cell_keep_proof.gd`, `--only=files`.

## Où naître : la graine et le globe

- La graine d'une partie neuve est tirée **avant** le globe (`_choose_site`, `game/game.gd`), puis sert à la planète que l'on fait tourner, à la mare et à toute la suite. `--seed=` l'impose.
- Le jeu pose `world_seed` sur la scène du globe et garde le voile jusqu'à `planet_ready`. Sans ces noms, l'ancien globe s'ouvre comme avant.
- **Renoncer** : Échap ou B referme la fiche du lieu ; sans fiche ouverte, retour au menu (`cancelled`, `_leave_globe`). Rien n'est encore écrit : « Continuer » reste à la dernière lignée jouée, retenue dans `memory.cfg` au choix du lieu et non plus avant le globe.
- Le globe montre la planète générée (`9fdb0f5`, `dir-technique`), avec les textes de la décision 126. L'ouverture qui suit descend au même lieu de cette planète (`birthplaces`, `opening/planet_stage.gd`).
- Preuve : la graine jouée est celle tirée avant le globe, avec et sans `--seed=`. Du menu à la naissance avec affichage (25/12, `tour.sh --start=menu`, PARTIAL sans erreur) : planète prête en 10,4 s derrière le voile. Pas essayé : l'échec du calcul ou plus de 90 s.

## Entrer dans le monde ouvert

- « Monde ouvert » : le globe, un des dix lieux, puis le monde continu à cet endroit (`game/open_door.gd`). Le jeu entier laisse sa place au monde ; un rideau couvre l'attente, environ 40 à 55 s sur la machine de Tom.
- S'il y a déjà une vie sans lignée, une carte le dit avant le globe, avec son jour : « Retour » a la main, « Commencer une autre vie » continue. Une vie qui ne se lit plus n'est pas demandée.
- « Reprendre le monde ouvert » : visible s'il y a une vie en cours. Une vie neuve copie l'ancienne à côté (`partie-monde.sav.ancienne`, puis `-2`, `-3`…) à sa première écriture.
- Dans le monde : la souris est prise à l'ouverture ; Échap ou Start ouvre la pause (plus bas), d'où l'on revient au menu. La partie se garde en sortant.
- `MONDE-OUVERT.cmd`, à la racine, y va droit, sans menu ni choix du lieu ; sa pause n'a pas « Menu principal ».
- « Monde ouvert » et « Reprendre le monde ouvert » sont une vie à part, sans lignée, avec le corps d'essai.
- **Les lignées y vont aussi** : « Nouvelle lignée » passe par le globe, la cellule, l'Étiage et La Trame, puis le monde ouvert ; « Continuer » y ramène. Une vie par lignée : [vivre-dans-le-monde.md](vivre-dans-le-monde.md), « Une vie par lignée ».
- « Ancienne rive : La Filante » : petite entrée en bas, visible si une lignée est sortie de l'eau (décision 150) ; elle nomme la sienne, qui peut ne pas être celle de « Continuer ». Elle partira quand le monde ouvert aura repris ce que la rive a de plus.
- Le menu dit où en est la lignée : « Cellule, palier IV », « Sur la rive, jour 2 », « Monde ouvert, jour 3 », « Occupée par un autre programme », « Cette vie ne se lit plus ». Une vie abîmée se dit par une carte, jamais en ouvrant autre chose à sa place ; une phrase en haut du menu prévient quand c'est la copie d'avant qui s'ouvrira : [vivre-dans-le-monde.md](vivre-dans-le-monde.md), « Une vie qui ne se lit plus ». Elle ne parle que de la lignée de « Continuer » et de la vie sans lignée, pas des autres.
- Limites : le choix de l'allure parle encore de la rive (`lineage_pick.gd`), deux conseils du rideau aussi (`loading_veil.gd`).

## La pause de la cellule

- **Elle garde la partie en s'ouvrant** (`game/game.gd`, `_keep_at_pause`), depuis le jeu seulement : revenir des options ou de la Strate n'écrit rien. Un plantage rend donc la dernière pause, plus la dernière transmission. Une lignée neuve existe sur le disque dès sa première pause ; celle qu'elle remplace est alors copiée à côté, comme à la première transmission.
- **Ce qui est gardé** : la graine, le lieu, la forme et le palier **transmis**, l'allure, le Kyste, le bilan. Relire rend la lignée à ce palier, vivante, à une autre place. Un palier atteint et pas transmis est perdu, comme en quittant. Après une mort, elle est comptée au bilan et la lignée garde son palier.
- **Entre une division et le choix de son ébauche, la pause n'écrit pas** : la lignée aurait le palier sans l'organite. Le choix écrit. « Menu principal » et « Quitter » écrivent quand même à ce moment-là : l'organite à choisir est alors perdu (à corriger dans la règle).
- **Autre fenêtre** (Alt+Tab, `game/window_watch.gd`) : la pause s'ouvre, et garde la partie. Perdue pendant un chargement, l'ouverture, un passage ou une carte, rien ne bouge ; la pause s'ouvre au premier moment jouable si la fenêtre n'est pas revenue. Le Kyste, la Strate et les options arrêtent déjà l'eau : rien de plus. Reprendre à la manette sans rendre la main à la fenêtre est permis. La rive n'écoute pas.
- **Jamais sans joueur** : ni sans affichage, ni avec `--script`, ni quand le jeu est posé dans une autre scène (`ui/screens_tour.tscn`), ni pendant un film (`--write-movie`), ni avec une option de `PILOTED` (`--autoplay`, `--start=`, `--shots=`, `--save=`…). `JOUER.cmd` n'en passe aucune.
- **La rive** passe par le même code : sa pause écrit aussi. Pas essayé.
- **Preuve sans fenêtre** : `godot --headless --path godot --script res://game/cell_keep_proof.gd -- --out=<dossier>`, `KEEP: PASS` ; `APPDATA` dans un dossier dont le nom contient `essai`, `--only=<cas>` pour un seul cas (`pause`, `death`, `window`).

## La pause du monde ouvert

`godot/world/open_pause.gd` : l'interface de la cellule et de la rive (`ui/cell_ui.gd`), telle quelle, sans HUD de cellule. `open_world.gd` arrête le monde et garde la vie.

- **Deux choses distinctes** : « un menu est ouvert » (`show_menu`, `in_menu` : la vie s'écrit, son affichage se retire, la souris est rendue) et « le monde attend » (`set_paused`, `paused`). Seul à jouer, l'un entraîne l'autre, à une seule ligne d'`open_pause.gd`. Dans un pays partagé, la pause d'un joueur n'arrêtera pas les autres : il suffira de ne pas appeler `set_paused`, et de faire taire les commandes du corps sous le menu. Rien n'est fait pour le réseau.
- **Touches** : Échap ou Start ouvre ; Échap, Start, B ou « Reprendre » ferme et rend la souris à la caméra. En jeu, B n'ouvre rien. Avec le menu de debug ouvert, Échap ferme d'abord celui-ci. Rien ne s'ouvre pendant un voyage ou l'attente du monde.
- **Pendant la mort**, le menu s'ouvre sans arrêter le monde : on peut partir. La mort s'écrit dès qu'elle arrive (`open_life.gd`, `_die`) ; « Continuer » ramène devant son voile. Le voile n'écoute pas une touche pressée dans le menu (`hears`). Le monde, lui, n'entend ni clic ni molette tant qu'un menu est ouvert (`in_menu`).
- **Tout s'arrête** (`set_paused`) : `SceneTree.paused`, donc l'heure, les besoins, le corps, les bêtes, les sons et le compteur de sauvegarde. Le sol solide reste en place, et rien ne se rattrape à la reprise. Restent en marche : les menus, le rideau, la musique, et les fils qui préparent le sol, dont le travail se pose à la reprise. **À l'image, tout ne se fige pas** : l'herbe, les feuilles, l'eau, les nuages et les étoiles continuent (temps des shaders), comme derrière la pause de la rive. Pour l'eau : les ronds, les sillages, les gerbes et les gouttes s'arrêtent avec le corps (`_stir.follow`) ; les rides du vent et le ressac continuent. Le duvet aussi se pose ou se retire selon la caméra (`living_skin.gd`). Rien de cela ne touche la partie.
- **Règle pour la suite** : jamais de `get_tree().create_timer()` nu dans le monde ouvert, il court pendant la pause ; compter en temps de jeu (`_time`), ou passer `false` en deuxième argument. Un nœud qui doit vivre pendant la pause s'ajoute à la liste `AWAKE` d'`open_pause_proof.gd`, avec sa raison : tout autre nœud du monde qui tourne fait échouer les deux preuves.
- **Un coup reçu à l'instant de la pause** compte une fois, à la reprise : la règle avance dix fois par seconde.
- **La vie se garde** à l'ouverture. **Si elle ne s'écrit pas**, à l'ouverture ou en partant, le menu reste ouvert et le dit (`pause_menu.gd`, `tell`) : un avis orange avec un signe, sous « Pause », « La partie n'a pas pu être gardée. » ; « Réessayer de garder », sous « Reprendre », prend le focus ; les deux départs deviennent « Menu principal, sans garder » et « Quitter sans garder ». Réessayer ne quitte jamais : raté, l'avis se rallume et compte (« Essai 2. ») ; réussi, « Partie gardée. » et le menu de tous les jours. Un départ sans garder part au premier appui, après une dernière écriture ; il n'écoute pas pendant 0,45 s quand le menu vient de changer, pour qu'un double-clic sur « Quitter » ne perde rien. Avant, « Réessaie » et « pars sans elle » étaient le même bouton (décision 254).
- **À l'aube**, une vie qui ne s'écrit pas se dit après « Jour N » : c'est l'échec que l'on lit.
- **En cellule et sur la rive aussi** (31/12, `game/game.gd`, `_may_leave` et `_keep_again`) : même avis, mêmes boutons, mêmes règles. Une transmission ou une nuit qui ne s'écrit pas se dit à l'écran de jeu, puis dans la pause, jamais aux deux à la fois. Devant une carte (bilan, aube) ou un passage, la pause ne s'ouvre pas : le premier départ est retenu, une phrase dit que le suivant part sans garder.
- **La croix de la fenêtre** écrit aussi. Ratée, elle est retenue une fois et ouvre ce menu ; la seconde ferme le jeu.
- **Dormir** : la pause ne réveille pas. À la reprise, le corps dort encore, touche relâchée ou non, jusqu'au premier geste du joueur ou à l'aube. Quitter le jeu endormi, c'est revenir éveillé : la sauvegarde garde l'heure et la place, pas le sommeil.
- **Rien ne part tout seul** : une commande du corps pressée dans le menu et encore enfoncée quand il se ferme est ignorée ; il faut la relâcher et la presser de nouveau (`_drop_new_keys`, `_mute`). Une touche que le système répète, un stick ou une gâchette qui tremble ne la réveillent pas ; un stick est lâché quand il est revenu au centre. Celle qu'on tient depuis avant la pause reprend avec le monde ; lâchée pendant la pause, elle s'arrête.
- **Changer de page** : un menu qui s'efface (0,18 s) ne prend plus ni le focus ni la souris (`colony.gd`, `_answer_hands`). Avant, une flèche pressée aussitôt après « Commandes » pouvait partir dans la page d'avant, et plus rien n'avait le focus. Vaut pour tous les menus du jeu.
- **Réglages** : ils valent tout de suite, menu ouvert ; l'image et l'herbe se refont derrière, et la taille de l'interface vaut aussi pour l'affichage de la vie. Le grain, les bords, les franges, la teinte, les reflets du soleil, la profondeur de champ et les reflets des lacs ne vont à l'image que par le `_process` du paysage, arrêté : `open_pause.gd` les pousse une fois après chaque réglage, sans temps (`_push_picture`) ; sous l'eau, `under_water.gd` reprend ensuite l'air, le soleil et la lentille. Cachés, car ils ne règlent rien ici : le pointeur de la cellule, les touches de la nage en cellule, les secousses et les éclairs (pas d'orage dans ce monde ; à remontrer avec la météo, `IDLE_ROWS`).
- **« Crier »** n'est proposé dans aucun menu « Touches » (`Bindings.UNOFFERED`) : le monde ouvert n'écoute pas cette action. Elle garde sa touche (V, Y) et le réglage enregistré, mais donner cette touche à un autre geste l'échange, sans que le menu le montre ; et l'ancienne rive l'entend. À remettre avec le lot S6 de la [spec 041](../specs/041-se-montrer.md), sous le nom « Se montrer ».
- **Musique** : elle baisse sans se couper ; `conductor.gd` lit `paused`.
- **Autre fenêtre** (Alt+Tab) : la pause s'ouvre. Perdue pendant l'attente du monde ou pendant le voyage du relèvement, elle s'ouvre à la première image jouable (`_heed_window`) ; avant, le monde vivait sans personne. Seulement s'il y a un joueur (`watched`) : un parcours automatique ou une preuve ne perd que la souris, sinon une seconde fenêtre l'arrêterait. `PILOTED` nomme les options sans joueur ; `--quality=` en est une, car `scripts/world-check.sh` n'en a pas d'autre. **Un outil qui ouvre le monde sans `--script` ni l'une de ces options s'ouvrira en pause** si sa fenêtre n'a pas la main.
- **Manette débranchée** : la pause s'ouvre, tout ce qu'elle tenait est relâché, et rien ne reprend sans un geste neuf.
- **Preuve sans fenêtre** : `godot/world/open_pause_bare_proof.gd`, vraies touches, vraie règle, vrai corps, vrai menu et vraie sauvegarde sur un sol plat d'essai ; `PAUSE BARE: PASS`. Une pause en marchant, après un coup, en vol, sous l'eau, à la nage, en buvant et en dormant : l'heure, les besoins, la vie entière, le corps, le souffle et le compteur de sauvegarde sont les mêmes après deux secondes, et rien ne se rattrape. Aussi : la manette, et la même débranchée, les touches gardées enfoncées ou répétées, la fenêtre perdue, la mort, une vie qui ne s'écrit pas, « Menu principal », et la croix de la fenêtre. `--only=_echoes` ne joue qu'un de ces contrôles.
- **Preuve dans une fenêtre** : `godot/world/open_pause_proof.gd`, `--pause=menu`, `leave`, `air` ou `night`, avec `--save=user://essai-vol.sav` et un `APPDATA` d'essai ; `PAUSE: PASS`. Elle ajoute les vraies bêtes, les sons, la souris, le changement de fenêtre, la mort, et cinq réglages d'image basculés en pause et relus dans le shader. Le 27/12 au matin, `leave`, `night` et `air` passent ; `menu` est à rejouer depuis « Réessayer de garder ».
- **Limites** : la taille de l'interface n'est pas retenue d'un écran à l'autre (`cell_ui.gd` ne l'enregistre pas). La profondeur de champ rallumée en pause pendant une course est celle d'un corps immobile : l'allure la reprend à la reprise.
