# Tableau de `dir-technique`

> **Fermé le 1/01/2027 (décision 349).** Ce tableau garde l'état du 1er janvier et ne s'écrit plus : le chantier en cours est dans [chantier.md](chantier.md), les lots rangés dans [reste-a-faire.md](reste-a-faire.md).

**Copie locale du dépôt** : `out/studio/depot/propagule.bundle` (autre disque, toutes les branches), refaite après chaque ronde réussie par `bash scripts/copie-depot.sh`. Dernière : 01/01 à 17 h 02, 87 têtes.

**Version jouable de Tom** : `565132aa`, ronde du 01/01 à 16 h 54 (vérification et parcours réussis, 965 essais Rust, 21 images regardées, aucune erreur au journal, pont `07f2d76bb09d`). Elle ajoute la nuit loin du gîte (spec 050) et la première bête posée sans à-coup. Vu dans le parcours : le message de la nuit et l'invite « Te coucher ici ». **Pas joué** : se coucher, puis l'aube. Les sons de la carcasse y sont, mais rien ne les appelle encore. Avant elle : `fe82f8e2`, 11 h 55.

## Fermeture des lots ouverts (décision 337, depuis le 01/01/2027, 13 h 08)

**Ordre des entrées sur `open_world.gd` et `open_herds.gd`, une à la fois** : la nuit (`nuit/n1`), `perf/chauffe`, la 048, le lac, puis la carcasse (D1, C, D2). La marche redressée et la tête de l'Éventail (`dir-creatures`) se glissent entre deux entrées dès que leurs relectures sont bonnes. Fusions à blanc du 01/01 à 13 h 20 : aucun conflit entre la nuit, `perf/chauffe` et ces deux lots ; la 048 et le lac restent à essayer.

| Lot ouvert ici | Ce qui manque |
|---|---|
| `perf/chauffe` | entrée le 01/01 à 15 h 08, derrière la nuit (`0bd60bae`) ; mesures dans [perf.md](perf.md) ; reste la ronde, « Continuer » et un cache de shaders vide, pas mesurés |
| Coût de la 048 | `c0d44881` : +0,99 ms au milieu pour 1 permise ([perf.md](perf.md)) ; version corrigée `7fdcb3dc` : à remesurer |
| Coût de la marche et des ailes | à leur entrée |
| Coût de la carcasse (spec 054, règles 23 et 24) | les bancs attendent le code de `dir-creatures` |
| Veille de la mémoire | relevé arrêté à la pause, 17 h 57 ; aucune seconde fuite vue pendant l'heure de veille |
| Rondes | une par groupe d'entrées, puis la dernière, qui pose la version à essayer |
| Copie `out/perf/tree` | à rendre après la dernière mesure |

**Ce qui est entré le 01/01 après 12 h** (pour la fiche d'essai de Tom, tenu à chaque entrée) :

| Lot | Commit | Dans une ronde réussie |
|---|---|---|
| La nuit loin du gîte (spec 050) | `80619617`, `0bd60bae` | `565132aa`, 16 h 54 |
| La première bête sans à-coup (`perf/chauffe`) | `cfa88920` | `565132aa`, 16 h 54 |
| Sons de la carcasse, **pas encore appelés par le jeu** | `bccc232c`, `879d6387` | `565132aa`, 16 h 54 |
| Les bêtes contournent les troncs (spec 048) | `5256fadc`, `64cdb9ae` (tête `9a36527f`) | **à corriger avant toute ronde** (voir dessous) |
| Lac, herbe, carcasse (D1, C, D2, F1), poitrail, tête de l'Éventail, oreilles, marche | pas entrés | |

**PAUSE demandée par Tom le 01/01 à 17 h 57, jusqu'à son mot.** Aucune ronde, aucune entrée. À 17 h 59 : plus aucun Godot, `cargo` ni `rustc`, files vides. Le drapeau `TOM-JOUE` est retiré depuis pour la seule carte du producteur (exception de Tom) : **ce n'est pas la reprise**, elle viendra d'un message du producteur, en toutes lettres.

- **Version jouable** : `565132aa`, inchangée. La DLL de l'arbre principal est la même (`07f2d76bb09d`), et aucun Rust n'a bougé depuis.
- **Entré depuis, côté jeu** : la 048 seule (`5256fadc`, `64cdb9ae`), avec ses deux défauts connus. Le reste n'est que documents.
- **Première chose à la reprise** : après ce message de reprise, le PC au calme, mesurer la 048 tour à tour : `bash out/essaim/dir-technique/bois-0101/paires.sh /t/propagule /t/propagule/out/essaim/dir-monde/troupeaux-bois/eau/tree` (six minutes). À 1 ms ou moins, `dir-monde` entre `7fdcb3dc` ; au-dessus, elle retire la 048 et la rallège (`048b/allege/1-longueur.patch`, écrit, pas posé).
- **Ce qu'on sait déjà de ce coût, mesuré sur un PC occupé** : `7fdcb3dc` +1,17 ms au milieu de douze blocs, puis +1,03 sur quatre ; l'ancienne version, juste avant, +1,47 sur quatre. Rien ne montre que la correction coûte plus cher, rien ne prouve qu'elle tient la limite.
- **Ordre ensuite** : 048 corrigée ou retirée ; puis, le premier prêt d'abord, plaies de la carcasse (verdict à prendre sur `f94af366`, dans une copie de `godot/` seul, accordée), tête de l'Éventail avec l'onglet de `dir-jeu`, lac, poitrail ; oreilles après la tête ; la marche en dernier. Une ronde dès que la 048 est réglée et qu'un autre lot est entré, puis la dernière, qui pose la version à essayer.

**Avant de donner le mot pour entrer** (depuis le 01/01 à 17 h 30 : la 048 est entrée sans le OUI de `dir-son`, que je n'avais pas demandé) : ces cinq points écrits ici, sinon pas de mot.

| Lot | Numéro définitif | OUI de `dir-son`, sur quel numéro | Preuves sur la base du moment | Coût | DLL |
|---|---|---|---|---|---|
| Correction de la 048 | `7fdcb3dc`, sur `9a36527f` ; retrait prêt à côté | oui, sur `7fdcb3dc` | rouges puis vertes, selon `dir-monde` | **pas tranché**, 1 ms au plus (voir la pause) | sans objet |
| Tête de l'Éventail, avec l'onglet de `dir-jeu` | attendu ; ne prend pas la première ronde de la reprise | oui sous conditions ; il en faut un sur le numéro final | | sans objet | à poser |
| Lac | attendu, pas avant 18 h | | | dire s'il touche la règle des troncs | à poser |
| Poitrail | en correction (chair sous le cou) | | | triangles des 52 bêtes | à poser |

**Après l'entrée de la tête** : `godot/creature/build/fur_keys_check.gd` (`FURKEYS: PASS`, sans fenêtre) s'ajoute aux preuves de `headless-check.sh`, avec dix minutes de délai (demande de `dir-son`).

**À suivre, peut-être déjà dans le jeu** : un processus figé à la sortie, en fenêtre, vu par `dir-creatures` ; deux pistes, l'attente sans limite de `living_skin.gd`, `_close`, ou le cache de pipelines. Elle tranche.

**Aucune ronde avant la correction de la 048** : relue après son entrée, elle laisse une bête cachée à moins de 80 m avancer et mordre sans être vue, et une bête arrêtée contre un tronc ne fait plus face au joueur. `dir-monde` corrige ; coût à remesurer (limite 1 ms, elle est à 0,99). Si la correction manque quand les autres lots sont prêts, la 048 sort avant la dernière ronde.

**Rondes du 01/01, chiffres à garder pour la suite (décision 342)** : 10 h 14 et 11 h 55 réussies avec 0,6 et 1,0 `cargo` de front en moyenne ; 15 h 45 ratée avec 2,6 (4 au plus) : essais Rust 1 987 s, preuves de sauvegarde au-delà de 600 s, plus une vraie erreur de type. 16 h 23 ratée : un essai neuf n'attendait que 60 s (10 minutes depuis). 16 h 54 réussie en 29 minutes, dont 24 d'essais Rust (1 413 s ; 11 minutes pour les têtes de `creature_mesh`, 8 pour `core_sim`, au relevé de 16 h 17). Depuis `fb08f27c`, un seul autre `cargo` pendant une ronde.

Rangés, pas ouverts : images isolées de 157 à 328 ms, toundra à 111 m, herbe à l'arrêt ([perf.md](perf.md)).

## Campagne d'optimisation (depuis le 31/12/2026, 18 h 25)

Reprise sur ordre de Tom, **pour l'optimisation seulement** ; arrêt complet quand c'est fini. Consigne : `out/essaim/producteur/perf-2812/DIRECTIONS.md`. Chiffres et file de mesure : [perf.md](perf.md).

- **Fait** : références de la rive, mesures A et B, point de départ du monde ouvert en « ultra » (53 à 81 ms, soit 12 à 19 images/s), détail par famille, sommets contre pixels, ombres de la forêt, scripts par fonction.
- **Outils** : `scripts/perf-ab.sh` (rive, un commit contre son parent, arbre `out/perf/tree` qui importe lui-même), `scripts/perf-open.sh` (monde ouvert : à l'arrêt, en course, coupes, scripts), `--cuts=<noms>` au banc de la rive.
- **Attendu de `dir-monde`** : le tri de l'herbe (spec 029), puis l'ombre du feuillage. Chacun se mesure en toundra et en forêt, avec témoin, puis en course pour les images longues.
- **Tout se mesure dans le monde ouvert** (décision 291) : plus aucune mesure sur la rive.
- **Après « paquet 1 réuni »** : ronde, monde ouvert et banc des troupeaux en « ultra » et en « élevé » (chiffres demandés par `dir-creatures` dans la file), puis le lot `1-profils`.
- **Pas couvert** : la nuit, la pluie, un lac dans la vue ; 6 à 7 ms par image entre les scripts et le rendu, non attribuées.

### Lots finis et rangés (01/01/2027, décision 314 : un seul lot à la fois pour tout le studio)

- **Lot commun n° 1, mené ici : la fin des arrêts nets. Fini le 01/01/2027 à 3 h 30.** 415 calculs sans type corrigés ; `bash scripts/verif-fils.sh` rend PASS et passe en strict à chaque vérification de commit ; version jouable `7de26a4f`, deux rondes passées. Preuves : outil qui force la panne, 1 550 tours sans arrêt sur les arbres ; 300 chargements réels sans arrêt (3 sur 270 avant). **Pas prouvé** : la cause des quatre arrêts du 31/12, sans rapport de Windows ; un jeu exporté (184 divisions d'entiers, [check-list](../CHECKLIST.md)). **Ouvert ailleurs** : un chargement qui ne s'ouvrait pas à 2 h 26 chez `dir-creatures`, avec leur lot `perf/chauffe`, cause inconnue. [Page](../technique/gdscript-et-fils.md).
- **Rangé : `1-profils`** (compilation du jeu et des tests). Rien n'est changé dans `Cargo.toml`. Ce qu'on sait : une DLL neuve se compile en 191 s aujourd'hui, 360 s avec `codegen-units = 1`, 363 s avec `lto = "thin"` en plus ; après un changement de `core_sim`, 40, 165 et 219 s. Le gain en jeu n'est **pas connu** : les temps relevés variaient de 1 à 3 sur une machine chargée. Pour reprendre : `out/essaim/dir-technique/range/profils.sh temps`, machine au calme ; les programmes des trois variantes sont gardés dans `out/essaim/producteur/perf-2812/1-profils/releves/` ; d'abord corriger les arguments de `rig_replay`, qui rend le code 1. La partie A (`opt-level` des tests) n'est pas commencée.
- **Rangé : temps de processeur sans voisin, plaine et prairie à midi.** Les chiffres marqués provisoires dans [perf.md](perf.md) le restent. Pour reprendre : `out/essaim/dir-technique/range/calme.sh`, environ 25 minutes de machine seule.
- **Passent au lot n° 2 (l'herbe, mené par `dir-monde`)** : la mesure de l'herbe en marche, puis herbe et ombre ensemble.

## Gel de la machine, 01/01/2027, 7 h 29 à 7 h 32 (décision 323)

- **Vrai arrêt du PC, pas une coupure du réseau** : sous `out/essaim`, 133 s puis 107 s sans une seule écriture entre 7 h 28 min 58 et 7 h 32 min 58, avec un fichier isolé à 7 h 31 min 11. Trois programmes sans besoin du réseau ont débordé leur délai. Ni écran ni souris observés.
- **Ce qui tournait** : deux fenêtres (`monde 029 z-check-prairie`, `dir-jeu strate vie`), deux passages cargo (`l4a-mesh` de `dir-creatures`, `dir-jeu nuit n1 essais`, 594 s), un moteur sans fenêtre (`dir-monde troupeaux-bois r-bodies`).
- **Mémoire libre** : 6 Go à 7 h 25 au départ du second cargo, 15 à 16 Go à 7 h 28, 9 Go à 7 h 32 min 56. La mémoire de chaque programme pendant le gel n'a pas été relevée.
- **Mémoire promise par Windows** : pic de 68,1 Go depuis le démarrage du 26/12. Il n'a pu être atteint qu'avec le fichier d'échange agrandi : celui de `T:`, disque mécanique, à 23 Go depuis six jours, 26 Go à 6 h 30, 38 Go à 7 h 30.
- **Rien d'autre** : aucune erreur de la carte graphique ni des disques. La carte réseau se réinitialise à 7 h 32 min 31 et 7 h 33 min 05, à la fin du gel. Les rapports du noyau listés à 7 h 34 sont anciens, le dernier est du 23/12.
- **Cause la plus probable, non prouvée** : la mémoire promise à sa limite. Une seule fenêtre de jeu s'en fait promettre 7 à 9 Go.
- **Qui promet quoi, 7 h 45** : sessions Claude 5,0 Go, leurs outils 0,8, Godot 2,1, cargo 0, le reste des programmes 5,4, le noyau environ 5. **Il manque environ 30 Go que je ne rattache à aucun programme** : à comparer après un redémarrage, décidé par Tom.

- **Garde-fou dans les files depuis 11 h 09 (`9bff0728`)** : 8 Go de marge pour une fenêtre, 5 pour cargo, 1 pour un moteur sans fenêtre ; après 20 minutes de refus, `REFUSED` (75), qui n'accuse pas le commit. Six essais simulés et une vraie prise dans chaque file ; joué dans une ronde entière à 11 h 30, sans refus, pic à 55,3 Go sur 56,9 (la ronde n'a donc pas essayé le cas d'un refus). Reste ouvert : un moteur sans fenêtre parti au même instant qu'une fenêtre peut dépasser de 1 à 3 Go, et un cargo lancé sans jeton échappe à tout.

- **Les 30 Go sans propriétaire : trouvés et prouvés (01/01, 12 h 33)**. Le service Windows `RunSwUSB` (`C:\Windows\runSW.exe`, Realtek, installé avec le pilote de la clé Wi-Fi TP-Link Archer T3U Plus, absente) ouvrait 26,5 zones de mémoire partagée par minute sans les fermer, environ 5 Go par jour. Arrêté par le producteur sur l'accord de Tom : la mémoire promise passe de **48,6 à 19,8 Go** en quinze secondes, et les zones partagées de 243 989 à 14 155. Le réseau n'a pas bougé. Désactivé vers 12 h 35 sur le oui de Tom : il ne repart plus au démarrage. **Pas un logiciel malveillant, d'après ce qu'on a lu** : signature Realtek valide (contrôlée deux fois), 59 Ko, version de 2018, posé en juillet 2021 avec le pilote de la clé ; un utilitaire légitime qui fuit. **Le lien avec le gel de 7 h 30 reste probable, pas prouvé.** Le garde-fou des files reste en place.

- **Plafonds des files relevés (01/01, 13 h 16, `19716572` et `ceefd1d3`, décision 338)**, à la demande de Tom : jusqu'à 6 passages Rust quand rien ne compile (4 d'office), 4 places sans fenêtre, copie neuve dès 90 Go libres ; toujours 2 fenêtres. Ce qui limite maintenant : la mémoire vive (7 à 9 Go libres avec deux fenêtres et deux `cargo`, plancher 8), puis la carte graphique. Six de front : essai simulé seulement.
- **À surveiller** : la mémoire promise sans propriétaire est passée de 7,7 à 10,0 Go entre 12 h 51 et 13 h 17, `RunSwUSB` arrêté. À 13 h 19 elle redescend (9,8 Go, et 18 008 zones partagées au lieu de 22 796) : plutôt l'activité qu'une fuite, à confirmer (`out/studio/fuite.log`).

### Avant et après un redémarrage (décidé par Tom)

1. **Avant** : aucune ronde, mesure, compilation ni copie du dépôt en cours (`bash scripts/machine.sh` : 0 passage Rust, 0 fenêtre, 0 place sans fenêtre ; dernière ligne de `out/studio/rondes.log` terminée).
2. **Avant** : chaque direction a commité ou noté son travail dans sa copie, et le producteur a noté le point d'arrêt dans `session.md`. Les copies de travail restent sur le disque, rien à ranger. Je note la dernière ligne de `out/studio/memoire.log`.
3. **Relancer** : ouvrir l'application Claude, puis écrire « reprends » à la session du producteur ; il réveille les directions. Les verrous d'un script mort sont repris tout seuls. Le mode doux est levé depuis le 01/01 à 10 h 46 (décision 327).
4. **Juste après, avant de relancer quoi que ce soit** : mémoire promise au repos (aujourd'hui 47 Go avant la charge), taille de `T:/pagefile.sys` (24 Go à 7 h 40, 38 au plus haut).
5. **Lire le résultat** : nettement moins de 47 Go au repos, quelque chose s'accumule depuis le 26/12, et on relève chaque jour ; toujours vers 47, c'est l'état normal de ce PC, et on garde une seule charge lourde à la fois.

## État au 27/12/2026, 10 h : journée close

Fait foi avant tout ce qui suit. Note de reprise complète : `out/essaim/dir-technique/REPRISE.md`.

- **Film de présentation : livré** (32 plans, 2 min 53). File de tournage et montage par cette direction ; bilan : [bilan-film-2026-12-26.md](bilan-film-2026-12-26.md). Remonté depuis les prises après le ménage : son identique, images identiques à la compression près.
- **Version jouable : `bd62b4e`**, dernière ronde du jour, PASS (27/12, 9 h 54), 32 captures regardées, aucune erreur au journal ni du pilote, DLL `b2f0dc7db9db`. Tout ce que les cinq directions ont commité ce jour y est. Vu : corps du joueur brun et lisible de jour, pluie fine la nuit, aube et portées de la rive.
- **La ronde joue le monde ouvert** (`dd6bd08`) : nage, plongée, course à travers un recentrage, nuit ; 44 s de plus, une image seulement si le jeu confirme le fait. Pas jouées dans le monde ouvert : dormir, l'aube, une averse de jour, une chasse, la plongée en mer, la page de lignée.
- **Défauts vus aux captures de `bd62b4e`** : de nuit, le bulbe du flanc ne luit plus mais reste une tache pâle, et le corps est encore très sombre (`dir-creatures`) ; le repère « Eau, 27 m » s'affiche pendant qu'on nage dans un lac (`dir-jeu`, à dire si l'eau y est douce) ; les cartes des trois petits ne montrent que le gain, aucun prix (`dir-creatures`, voulu ou non). À la fermeture, 8 objets non rendus (avertissement).
- **Fenêtres : une seule depuis 22 h 04**, jusqu'au retour de Tom (erreur du pilote de la carte : [verifier-et-lancer.md](../technique/verifier-et-lancer.md), « Alerte du 26/12 »). Une seule file aussi, par ordre d'arrivée (`d9cab90`).
- **File des compilations** (décision 205, `92768de`, `6818e44`) : un tour par direction, passages courts d'abord, ronde devant tout, dépassement du double écrit au journal. De 23 h 34 à 23 h 39 : 14 passages, 3 min d'attente en moyenne, 6 min 25 au plus (31 min avant). La troisième place à côté d'une fenêtre n'a pas encore été vue en vrai.
- **Pas prouvé en jeu** : la nuit dormie accélérée dans le monde ouvert (`18f9ebc`), que le parcours ne joue pas ; les nuages en marche (fixes par défaut, `--clouds=move` ; essai du ciel seul réussi, 3,87 ms au pire) ; le coût par image de la pluie, de l'air des pays, de la mer et de l'herbe.
- **Bêtes qui tournent sur place** : corrigé (décision 248), une bête qui ne s'approche plus de sa place renonce et broute. Cas d'origine : 68 rad/min avant, 31 après (limite 40). Prouvé par les essais de `core_sim` sur `5fefceb`, quatre relectures ; jamais vu en jeu, restes dans `a-auditer.md`. Dans la version jouable.
- **Consigne à tout agent** : ne jamais afficher l'environnement du terminal, ni une variable en KEY, TOKEN, SECRET ou PASSWORD, y compris dans un journal.
- **Tests longs** : derniers joués sur `f38983d`, 40 réussis sur 49, trois échecs corrigés depuis par `dir-jeu` (`f60f71f`, `32b0dfd`) mais **pas rejoués par cette suite**, et onze nouveaux (`planet::sky`). Premier geste à la reprise : `bash scripts/tests-longs.sh`, en tâche de fond.
- **Emprunts déclarés** (`27571df`) : huit sources de plus dans `THIRD_PARTY.md`, avis livrés avec le jeu (`godot/THIRD_PARTY_NOTICES.txt`), trois hachages remplacés. Restent : les en-têtes de `godot/landscape/` après le lot de `dir-monde` ; la licence de nimitz (bruit de la houle), que l'écran des crédits dit « à confirmer » ; à l'export Steam, embarquer le `.txt` et ajouter les avis des composants de Godot.
- **Grain sur les corps en course : aucun réglage d'ombre n'y suffit**, rien n'est posé. Mesures et correctif de côté dans `out/essaim/dir-technique/grain-ombre/`. Piste transmise à `dir-creatures` : la voile est posée par une texture, FSR 2 ne la voit pas bouger.
- **À chercher** : sur le globe, stries fines sur la glace dès le deuxième lancement, relief lisse au premier (cache `user://satellite/` soupçonné ; `emprunts/zoom-glace.png`).
- **Files** : captures compressées toutes seules (`5907195`) ; tickets rafraîchis à l'heure réelle (`e67761b`) ; une petite fenêtre passe devant, jamais à côté (`81ab746`) ; annonce de la ronde gardée entre ses parcours (`ff4d609`) ; place à part pour un passage sans fenêtre ni compilation (`720d986`).
- **Image bloquée en course** : cause trouvée (verrou du tri partagé entre fils), réglage `134f84e` gardé : 7 gels en 302 s sans lui, aucun en 438 s avec, sous charge. Pas expliqués : deux arrêts de 26 et 44 s. [image-bloquee.md](../technique/image-bloquee.md).
- **Dix agents par direction** (décision 208) : une copie par lot assemblé, plancher de disque dans la file Rust (80 Go), `COPIE: OUI|NON` dans `machine.sh` (`5f04327`).
- **Antivirus mesuré** : moins d'une seconde sur une petite compilation, 15 à 45 s sur une copie neuve. Pas le goulot ; exclure des dossiers est à Tom, rien n'est touché.
- **Rangement** : les deux copies du 25/12 de `.claude/worktrees` sont retirées, leur contenu étant déjà dans la branche (vérifié par `dir-jeu` et `dir-monde` ; leurs branches locales `worktree-agent-…` restent). Les 238 `.uid` et 6 `.import` manquants sont suivis (`21172d8`).
- **Outils de tournage et de contrôle : lot fini** ([spec 031](../specs/031-outils-de-tournage.md), `1923a4c`, `19295a9`). Pas essayé en fenêtre : voie A, `--rail`, `--betes`, autres allures, `--mode=peau|muscles|os`, plans `depart` et `sous-bois`, 1080p « ultra » depuis les dernières corrections.
- **Stries du joueur en course** : `dir-creatures` soupçonne `down.gdshader`.
- **À venir de `dir-jeu`** : une ronde après ses collisions, la clé `country` dans `open_world.gd`. **Au retour de Tom** : les mesures d'images par seconde.
- **Non résolu** : gels du PC (pilote de la carte à réinstaller par Tom, sa décision).
- **Préchauffage du 25/12 (décision 137) : rangé, pas posé.** Son correctif ne s'applique plus, sa chauffe des shaders n'a jamais été vue à l'écran, et elle se juge aux temps d'image, qu'on ne mesure pas sans Tom. Le monde ouvert a reçu depuis sa propre chauffe (`ShaderWarmup`, eau remuée et lacs). À son retour : repartir de l'idée, pas du correctif (`out/essaim/dir-technique/prechauffe/`, copie dans `d2f53ed`).
- **Pas commencé** : cache de terrain commun aux essais, liste des dossiers orphelins de `out/essaim`.
- **Ménage** : environ 14 Go rendus, plus aucune copie de travail. Les chemins `perf-betes/tree` et `perf-globe/tree` n'existent plus.

## Campagne performances (26/12, décisions 145 et 147)

Phase 1 faite : quatre notes en lecture seule dans `out/essaim/dir-technique/perf/` (`pont.md`, `chargements.md`, `monde-et-reglages.md`, `protocole-serveur.md`), chacune avec lignes de code, risque et preuve. **Leurs gains sont des estimations** sauf mention contraire. Rien pour la rive seule.

Ce qu'elles disent en trois lignes :
- Le monde ouvert **ne passe pas par le serveur** : le pont appelle `core_sim` sur le fil principal. `protocol`, `server` et `transport` ne servent qu'à la cellule et n'y coûtent presque rien.
- Gels : semis des bêtes qui attend la nappe d'un lac (jusqu'à 1,6 s), bêtes habillées une par image (24 à 43 ms, 113 à 122 pour une ailée), herbe reposée d'un bloc tous les 32 m.

**Ce que la mesure a dit depuis (26/12, 4 h 05 à 4 h 40, détail dans [mesures.md](../optimisation/mesures.md))**
- Ronde `04e7cc7` PASS, version figée ; 26 captures regardées en petit, rien de cassé.
- **C'est la carte qui limite** : 34,3 ms en toundra. Herbe 13,9 ms (sommets et triangles, rien des pixels), sol 8,3, ombre du soleil 5,2. Ces trois-là sont à `dir-monde` (M7, M1) ; mes lots visent les gels.
- **Séries de 160 ms en course : la pose des bêtes ailées**, 127 à 140 ms chacune, 7 ou 8 images de suite. T1 étale, T4 accélère, `dir-creatures` garde le résultat par espèce. Recentrage à 245 ms : pas encore expliqué.
- Machine : quatre passages Rust de front, deux mondes ouverts (charte, `machine.sh`, `5dec7c1`).
- Accordé par le producteur : trois passages au plus pour comparer les variantes de M7, arbre `out/essaim/dir-monde/m7-triangles/tree`, à l'annonce de leurs noms.
- **Scripts du lot E de `dir-jeu`** (le parcours finit dans le monde ouvert) : écrits dans `out/essaim/dir-technique/parcours/`, pas essayés. À commiter avec le commit de E, puis les textes : `CLAUDE.md` (producteur), `echelle-de-preuve.md`, `verifier-et-lancer.md`. La ronde jouera ensuite deux parcours, et il faut une ronde sur ce couple.

**Lacs (`e794cfc`), `juge` : 6/10, contre 4,5 avant ; mieux, à reprendre après la campagne**, images dans `out/essaim/dir-technique/perf-chaine/lac-jour/` : (1) mèches blanches laiteuses sur l'eau près du corps (vue 3, en bas à droite), déjà là avant, cause inconnue ; (2) sommet de colline absent de son reflet (vue 4) ; (3) hachures et bords en escalier dans les reflets de feuillage proche ; (4) points blancs dans les rives sombres ; (5) ni bande mouillée ni frange au bord. À vérifier en jeu, de nuit : une bande rouge brique dans l'eau. Pas vus : l'onde à la nage, la mer.

**À reprendre après la campagne, vu en passant** : la première image après un recentrage du monde ouvert est floue sur les bords, nette dès la suivante (`out/essaim/dir-technique/perf-herbe/images/course-apres/9-apres-1.jpg`) ; peut-être le flou de mouvement qui prend le décalage pour un déplacement. En mer, `dir-creatures` a vu un aplat sombre à cette même image (`out/essaim/dir-creatures/k3/`). **Cause probable : leur banc**, qui force un décalage de 730 m (512 au plus en jeu) ; l'image de contrôle, coupée par le crash, reste à faire. Leur feu vert pour le correctif 3 de T1 (pose par le pont) dépend de cette même image.

**Ronde intermédiaire, 06:36, PASS sur `1e15c7d`**, deux parcours (menu → monde ouvert, 17 captures ; ancienne rive → aube, 11 captures), 0 erreur, version jouable refigée. Dedans : lot E de `dir-jeu`, shader du sol M1, `0a104d1` (nappes), `688bf80` (herbe), `e794cfc` (reflets), peau en arrière-plan. Pose d'une bête : 11,7 ms au pire dans ce parcours.

**En cours** : T1, empreintes par espèce et poses étalées (`perf-betes/`, correctifs 4 et 1, course à rejouer) ; T5, chargement du monde ouvert (`perf-chaine/3-chaine.patch`, posé seulement s'il gagne au moins une seconde). Ordre dans `open_world.gd` : version de la planète (`dir-jeu`), puis T5, puis vol et plongée (`dir-jeu`).

**Crash du PC, 26/12 : ce que disent les journaux (lecture seule, rien d'installé). Cause non trouvée.**
- **La machine s'est figée, elle ne s'est pas éteinte.** Dernière trace à 06:42:38 (une image écrite par une fenêtre de `dir-monde` ; dernier événement de Windows à 06:40:31), puis plus rien ; Windows a pourtant enregistré l'appui sur le bouton à 11:23:51, juste avant le redémarrage. Une coupure de courant ou un arrêt par surchauffe ne laisse pas cela.
- **Ce n'est pas la première fois** : même trace (événement 41, bouton appuyé) le 23/12 à 01:55, le 16/11 à 01:12 et deux fois le 12/07. Trois de ces cinq arrêts précèdent la campagne.
- Le 23/12, la carte graphique a signalé 134 erreurs (`nvlddmkm` 13, « FECS Exception ») de 01:28 à 01:55, jusqu'à l'appui sur le bouton. **Le 26/12, aucune** : la dernière est du 25/12 à 10:21. La carte est suspecte le 23, pas prouvée le 26.
- **La carte ou son pilote a un passé, plus vieux que la campagne** (relevé à 17 h 15 dans les rapports de Windows) : 28 rapports depuis août 2025, dont 18 délais dépassés d'un moteur de la carte (code 141) et 3 redémarrages du pilote (117). Les deux arrêts brutaux du 12/07 suivent ces rapports d'une à deux minutes, celui du 23/12 suit les 134 erreurs : **trois arrêts sur cinq viennent juste après des erreurs de la carte**. Rien de tel le 16/11 ni le 26/12. Dernier rapport : 23/12, 13:21.
- Pilote 621.40, daté du 21/11/2026, posé le 30/11 à 22:38. Les rapports existaient avant lui. Le journal répète ces 28 rapports toutes les quatre heures environ : l'heure affichée est celle du renvoi, pas de la panne.
- Rien contre les disques (état sain, SSD à 48 °C, 80 au pire depuis sa mise en service) ni contre le processeur ; aucune alerte de mémoire épuisée. Aucune température gardée pour le moment du crash.
- **Ce qui tournait, établi par les fichiers** : la fenêtre du monde ouvert de `dir-son` (pied des troncs, 1080p, dernière image à 06:40:34, journal sans erreur) et celle de `dir-monde` (arbres, 1080p, dernière image à 06:42:38). Dit par les directions, non vérifié : deux tests Rust longs et un Godot sans affichage chez `dir-monde`, des compilations ou tests Rust et un banc sans affichage chez `dir-creatures`, où une étape de 15 à 30 ms en prenait 320 à 595. Chez moi, T1 et T5 relançaient.
- **Le shader d'écorce de `dir-son`** : sa fenêtre a rendu des images et chargé des bêtes avant de se taire, et celle de `dir-monde` a encore écrit deux minutes après. Il n'est donc pas démontré, ni écarté. **Rejoué seul en fenêtre le 26/12 de 12:34 à 12:49, quatre passages (trois avec le nouveau shader, dont la taïga, un avec l'ancien) : aucun incident**, aucune erreur, carte à 78 °C, 3 142 Mo et 224 W au plus (traces dans `out/essaim/dir-son/pied-troncs/journaux/`). À lui seul, il ne fige donc pas la machine ; reste le cumul avec une autre fenêtre et des compilations.
- **Non établi** : la mémoire vidéo et la mémoire vive à cet instant (rien ne les garde), et quel programme a figé la machine, s'il y en a un.
- À voir par Tom, s'il le veut : BIOS de juillet 2020, deux barrettes de modèles différents (3200 et 3600, réglées à 3200), pilote graphique 621.40. Ce sont des pistes, pas des causes.

**Gel de 4 à 6 s en course, 26/12, 17 h : pas résolu.** Une image du monde ouvert reste bloquée 4 à 5,7 s de temps en temps.
- Mesuré : 3 courses sur 5 avec le lot 2 des bêtes (`d2abd02`), 0 sur 3 sans. Lot **retiré** (`4c19e3a`) avant la version jouable, gardé dans `perf-betes/2-commite-d2abd02.patch`. Peu de courses : le lot n'est pas prouvé coupable.
- Deux courses de la nuit, sans lui, avaient déjà des images de plus d'une seconde (`etale-v1` : 15, pire 4,4 s ; `avant2` : 1,4 s). **Le gel peut donc encore venir dans la version de Tom.**
- Relevé sur les trois gels de 17 h : tout le temps est entre `frame_pre_draw` et `frame_post_draw`, 0 pipeline préparé, mémoire large, rien du pilote dans le journal de Windows. Des passages Rust tournaient à chaque fois, mais aussi pendant la course sans gel.
- Suite : séparer dans le banc `perf-betes/watch.gd` le tri des objets (fils du moteur) de l'attente de la carte ou de l'écran, puis rejouer machine vide. Le lot 3 attend cette réponse.

**Reprise, 26/12, 15 h 45** (pause totale levée par Tom).
- Fait : jeton Rust `21d7340` (suite entière 476 essais PASS, `smoke.sh` PASS ; `net-test.sh` modifié mais **pas essayé**, le réseau est en sommeil) ; exception du tri de l'herbe écrite `4504b18` ; quatre caches de places disparues et trois arbres finis supprimés, 103 Go libres.
- En cours : T1, lot 2 des bêtes relu, à prouver sur la version du jour ; `dir-creatures` essaie ensuite l'ensemble avant le lot 3. T4, images d'après du satellite.
- En attente : tri de l'herbe, `dir-monde` n'a pas encore branché le dessin (sept passages prêts) ; ronde et version jouable dès que la règle de boisson et les collisions de `dir-jeu` sont commitées, avant le départ de Tom le 27/12. La DLL doit être reconstruite : la planète a changé de version (`d0cbaa7`).
- Écart à savoir : le script de T5 avait copié le cache `.godot` de l'arbre de la ronde dans deux copies d'essai, alors que l'accord de Tom ne valait que pour l'arbre du satellite. Copies supprimées, l'arbre de la ronde n'a pas été modifié.

**État après le crash** : commités, rien à refaire : T2 `0a104d1`, T3 `688bf80` (il n'attend plus d'image), reflets `e794cfc`, ronde `2beb7b0`. En correctif, à rejouer : T1, T5. T4 débloqué : Tom a permis la copie du cache `.godot` (26/12, 11:33). Perdu : seulement les essais lancés après 06:36.

**T1, premiers lots commités (26/12, midi)** : empreintes par maillage sur un fil (`5bf9dd1`) et poses étalées (`1488d20`). Banc : 68 plantes sur 7 corps et marques dans la neige identiques, premier pas à 0,65 à 1,63 ms sur le fil principal au lieu de 102 à 555. Course de 1 300 m, les deux ensemble, contre l'ancien code : images de plus de 100 ms de script 25 → 0, pire pose 345 → 43 ms ; images de plus de 40 ms 611 → 695 (mener les bêtes coûte 23,1 ms par image, c'est le poste du lot 3). Limites : l'ancien code était sur une base plus vieille, une partie du gain vient des ailes de `dir-creatures` (course de contrôle en file) ; les poses étalées n'ont été jouées qu'avec les empreintes ; images du recentrage pas encore prises.

**À faire, après le commit des vasques de `dir-monde`** : semis des bois (`world_ground.rs`, `sow`) par le lecteur de zone de M3 (`35fa151`, `579950f`, `9094109`), mêmes valeurs lues plus vite. Mode d'emploi et piège de la couture est-ouest : `out/essaim/dir-monde/m3-sol-fin/pour-dir-technique.md`. Preuve : égalité stricte des bois sur trois graines, couture comprise.

**À mesurer en phase 3, demandé en route** (une mesure à la fois, départ et fin en alternance, le même jour) :
- « élevé » et « ultra », toundra et course, sans le calque de Twitch, version de départ `04e7cc7` contre version finale.
- Herbe : `394539c` contre `394539c~1`, en toundra puis en prairie (`41472,25500`).
- **Forêt : pied des gros troncs, `dcd9520` contre `dcd9520~1`** (demande du producteur). 432 à 592 triangles de plus par gros arbre, pied couché sur la pente dans les sommets de `bark.gdshader`, terre calculée dans les pixels, quatre lectures de hauteur à la pose. Rien n'est mesuré. Une retouche suit : prendre alors le dernier commit du lot. Lieu : la vue de `dir-son` en forêt tempérée (`out/essaim/dir-son/pied-troncs/`).

**Lots de la phase 2, fichiers disjoints**

| Lot | Contenu | Fichiers | Preuve | État |
|---|---|---|---|---|
| T0. Tests plus courts | `opt-level` pour `core_sim` dans les tests (72 % de leur durée) | `Cargo.toml` | même nombre de tests, durée avant et après | à mesurer entre deux lots : fin de `perf/passages-rust.sh` |
| T1. Bêtes | semis et tirage d'espèce sur un fil ; pose par le pont, avec `shift_origin` au recentrage ; poses espacées | `pont/herds.rs`, `world/open_herds.gd` | groupes égaux sur 3 graines ; recentrage avec troupeau regardé | empreintes `5bf9dd1` et semis étalé `1488d20` posés ; lot 2 (fils et dalles) relu, commité `d2abd02` puis retiré `4c19e3a` (gel de 4 à 6 s, plus haut) ; lot 3 (pose par le pont) attend la cause du gel |
| T2. Sol, lacs, fils | lacs les plus proches d'abord ; priorité basse des fils de fond ; copie en trop de l'anneau fin ; sommets de lac préparés hors du fil principal | `pont/world_ground.rs`, `pont/planet_map.rs` | tests du pont, mêmes octets | fait |
| T3. Herbe et ombrage | une carte lue au lieu de cinq, file à budget, cartes des sols et ombrage des pieds dans un fil | `world/open_cover.gd`, `soil_maps.gd`, `open_shade.gd` | mêmes valeurs ; même vue ; course à 20 m/s | fait |
| T4. Satellite et ailes côté pont | planète montrée sous le voile, travail sorti du fil principal, matières du monde cuites pendant le globe ; fonction du pont pour les os des ailes et la peau | `satellite/planet_data.gd`, `planet_view.gd`, `pont/creature.rs` | octets égaux ; branchement par `dir-creatures` | os des ailes posés (`26d67f0`, octets égaux) ; satellite : images d'après en attente de fenêtre, rien de commité |
| T5. Lots en cours, puis chaîne de chargement | dans l'ordre : pose du joueur en Rust (patch), `TOM-JOUE` lu par `window-token.sh`, sol et lacs demandés pendant les arbres, planète lancée plus tôt, planète du satellite rendue, reflets des lacs (patch) et ciel par sommet, préchargement (patch à reporter à la main) | `world/open_world.gd`, `open_land.gd`, `open_ground.gd`, `open_lakes.gd`, `ribbon_*.gd`, shaders d'eau, `scripts/window-token.sh` | essai `shift`, lignes de temps du chargement, vues d'un lac | clos le 26/12. Chaîne de chargement **retirée** : 0,5 s gagnée en moyenne sur 22 (trois paires, 1,05, 0,25 et 0,25 s), moins que l'écart entre deux passages. Type de sol d'avance **retiré** : aucun gain montré. Patchs gardés dans `perf-chaine/`. Pour gagner vraiment : raccourcir la planète (9 à 10 s) ou le calcul du sol (6,5 à 7 s) |

Après ceux-là : arrêt écouté à la fermeture (avec `dir-monde` et `dir-creatures`), grains de la cellule filtrés en Rust (avec `dir-jeu`), profil release (`lto`, `codegen-units`), budget commun par image seulement si la mesure montre des cumuls.

À savoir : une bête posée par le pont a la même pose à 2 mm près, mais ses coups d'œil tombent à d'autres instants. **Faute trouvée en lisant** : un corps dont la surface est refaite passe déjà par le pont sans être décalé au recentrage ; sa pose resterait 1 536 m plus loin (jamais vu à l'écran, corrigé par T1 et T5).

**Mesure de référence et de fin** : `bash out/essaim/dir-technique/perf/reference.sh <nom>`, version figée, graine 1, « élevé », 1080p : la toundra de la naissance à l'arrêt, puis une course de 2 500 m. Le banc plafonne à 60 images/s : on compare le temps de carte et le temps des scripts. Non couverts : nuit, vie du joueur (plantes, gîte, affichage).

## Reprise à neuf (25/12/2026)

Version jouable : dernière ligne « FROZEN » de `out/studio/rondes.log`. À la reprise, relancer `bash scripts/ronde.sh --suite` en tâche de fond, puis après chaque verdict.

**Lot en cours : le satellite, puis les lieux posés par règle, puis le globe d'ouverture**
1. **Satellite : fait** (`893dfa3` pont `PlanetMap`, `8df0e06`, `ce649f0`), barreau 5 PASS, `juge` 7/10. `SATELLITE.cmd` et `scripts/satellite.sh`, page [satellite.md](../technique/satellite.md). Depuis : neige nette de près (`ed16d4c`), bord rond vu de loin (`4bb83b3`, `height_keep`). Reste, sur la planète générée : pôle, petites rivières de forêt, embouchures. Pas essayé : la main en 1080p.
2. **Lieux posés par règle : fait.** Le ruban cherche ses lieux d'essai sur la carte de la graine, autour des dix naissances (`slope_places.rs`, `WorldGround.dry_line`) ; aucune position écrite. Vues pour `dir-monde` : `out/essaim/dir-technique/vues-planete/` (`lieux.gd` choisit les points, `vue-sol.sh` les photographie, `marche.sh` rejoue les épreuves). Les lieux bougeront encore à l'étape 2 de `dir-monde`, sans changement de code. Reste, à sa demande : l'escarpement 150 m en retrait.
3. **Globe d'ouverture : fait** (`9fdb0f5`, reprise `8656ab0`), il montre la planète de la graine, avec sa météo ; `juge` 7,5/10, à garder. Essayé avec affichage par `dir-jeu`, du menu à la naissance (avant la reprise). Ancienne Terre du globe retirée (`1384a17`) ; restent ses deux lignes dans `godot/ui/credits_menu.gd` (`dir-jeu`), à retirer avec celle de l'ouverture. Plus tard : à-coups à l'apparition de la planète (0,1 à 0,4 s, une fois 3,5 s, machine chargée) à revoir au calme ; crénelage de la calotte rasante ; pas d'avancement affiché pendant l'attente ; le repère des Rues-Basses tombe dans les terres alors que sa fiche dit « côte » (places de `dir-monde`, étape 2). Pas essayé : souris et manette réelles.
4. **Arbres sur le ruban : branchés** (spec 022, code de `dir-son` relu ici) : `WorldGround.plant` et `plants`, étape « Les arbres » d'`open_land`, `--no-woods` pour comparer. 48 tests du pont, `--ribbon=walk` PASS avec les arbres. **On traverse les troncs** : `OpenWoods.obstacles` existe, rien ne l'appelle, lot suivant. Chargement plus long de 7 à 9 s. Pas refaite : la course de fluidité. À venir de `dir-son` : le son du monde ouvert (spec 024), `WorldGround.heard` et quelques lignes d'`open_world.gd`, à relire et à commiter ici. Genévriers de la côte refaits par `dir-son` (`a260c65`) : environ 11 Mo de texture en plus, calculés, à compter dans la mesure de fin.
5. `dir-jeu` commite lui-même `solo.rs`, `start_game` et `pond()` dans le pont. Nageur arrêté par un quai : fait (`02b0b5d`), pas essayé en jeu.
6. **Premier plan flou au sol en montagne** : c'est la profondeur de champ (`landscape/lens.gd`, à `dir-monde`), pas la texture. Corrigé par `dir-monde` (`7db0a19`, `NEAR_CLEAR` 0,35) ; images `vues-planete/flou-comparaison.png` et `vues-planete/montagne-reglage/`. Les stries des versants vus à moins de 1 km sont les ravines de `height.rs` (`vues-planete/stries-planche.png`), à `dir-monde` aussi.
7. **Graine de la ronde : fixée à 2882** (`RONDE_SEED` pour une autre). Une même graine rend la même rencontre, à une seconde près : 2882 à 62,1 et 64,7 s sur trois versions du jeu ; 96785 à 62,1 puis 112,2 et 113,0 s sur deux. Avant, avec une graine au hasard : 5 parcours sur 34 sans chasseuse. Revers : la ronde n'essaie plus qu'une planète et un lieu (`brine`) ; en changer de temps en temps.
8. **Film d'ouverture sur la planète générée : fait**, [spec 025](../specs/025-ouverture-planete-generee.md), page [globe-et-ouverture.md](../monde/globe-et-ouverture.md). Accepté par `dir-monde` ; `juge` 7/10 avant la reprise (horizon, crêtes, brume), pas rejugé après. `headless-check` PASS du globe à la rive. Reste : les trois crédits de la Terre dans `credits_menu.gd` (`dir-jeu`), une ronde. Au calme : image figée au départ du film (2,4 s, 8 s au premier lancement), un plantage du pilote graphique vu une fois, mémoire vidéo presque pleine. Pour plus tard : bord de la planète bosselé vu d'orbite, falaise dentelée dans la goutte, outil satellite à revoir au ras du sol (son horizon a changé). À valider par Tom : teinte de la Fosse Rouge, brume crème.
9. **Lacs et troncs du monde ouvert : dans le jeu** (`d7f66fd`, `e540260`). Restent dehors, en patch, faute de fenêtre avant la clôture du 25/12 : (a) **reprise des reflets**, `out/essaim/dir-technique/lacs/lacs-2-sans-voile.patch` : lointain et couleur meilleurs selon le `juge`, voile vert des rives boisées retiré ; il manque une vue de `--lake=8` à `10443,14613`. Défauts connus : onde du nageur trop faible, anneaux près d'un tronc. (b) **pose du joueur en Rust** (glissade de `dir-creatures`), `out/essaim/dir-technique/troncs/glissade-a-prouver.patch` : marche, nage et troncs PASS ; il manque `--ribbon=walk --ribbon-trials=shift`, écrite dans le patch, jamais jouée jusqu'au bout. Chez `dir-monde` : berge, règle commune de l'étendue d'un lac. Mémoire vidéo du monde ouvert : pas lue, l'essai est dans le patch des lacs.
10. **Faune du ruban : dans le jeu** (`cacd4fd`, voix `e0ee956`), chez `dir-jeu`. Elle fera voir les lacs et les troncs aux bêtes, en Rust.
11. **Précharger pendant que la planète se calcule** (rangé le 27/12, voir l'état en tête) (décision 137, demande de Tom), après la glissade. Derrière le voile du globe et pendant le film : shaders et matières du monde ouvert (sol, herbe, arbres, lacs, peau et pelage, traces), ressources lourdes, terrain autour du lieu dès qu'il est choisi, premières espèces du voisinage (corps et duvet : accroc de 0,14 s, première bête sans poil). Fini quand : après « Naître ici », arrivée puis première minute de marche sans gel ; une ligne sobre dit ce qui se fait (texte à demander à `dir-jeu`) ; l'attente n'est pas rallongée ; journal des temps d'image avant et après, sur une graine lente ; page dans `docs/systemes/`. Spec d'abord. **État du 25/12, 11 h 55 : écrit, jamais vu à l'écran, hors de la branche** (`out/essaim/dir-technique/prechauffe/prechauffe.patch`, mode d'emploi `run.sh avant|apres`). La chauffe des shaders y est éteinte (`--warm` l'allume), `settle_on` ne prépare rien encore. Interface convenue avec `dir-jeu` : `start(graine)`, `settle_on(lieu)`, `open_world.warm`. Reprendre par une ouverture du monde à l'écran, puis allumer la chauffe.

**1. Le ruban** ([spec 020](../specs/020-ruban.md), feu vert donné)
- Fait : Rust et pont, dans l'arbre principal (`654402a`), 8 tests `planet` verts. Page : [sol-du-monde.md](../systemes/sol-du-monde.md).
- Fait : scène Godot dans l'arbre principal, derrière `--world=open`. Course de 2 km sans trou, passage est-ouest et un recentrage compris ; hauteurs à 0,51 mm. **Verdict du pilote : FAIL sur la fluidité** (378 images de plus de 33,3 ms sur 7 033), carte graphique à 98 %, d'autres jeux ouverts. Images : `out/essaim/dir-technique/ruban-rendu/c2-serie.jpg`.
- **Course de 4 km au calme (23/12, 15 h 45) : PASS** en « ultra », 14 034 images, pire 28,26 ms, trois recentrages ; journal `out/essaim/dir-technique/ruban-calme/avant.log`, relance par `run.sh` du même dossier.
- **Pose sous 2 ms par image : fait** (1,70 au pire sur 1 600 m, au calme). Pont et scripts vont ensemble : `poll` ne rend plus les tableaux. À refaire sur 4 km avec la carte.
- **Vraie carte branchée (`WorldMap`), mer au niveau 0, naissance à La Mare de Fonte.** Série refaite sur le commit : `out/essaim/dir-technique/ruban-calme/carte-serie-76b7692.jpg` (« ultra » ; l'ancienne `carte-serie.jpg` mélangeait deux versions de la mer). Ronde `76b7692` (16 h 48) : PASS, chasseuse non vue. Course de 4 km au calme, près de La Fosse Rouge : **PASS en « élevé »** (critère de l'ADR ; pire 31,95 ms, pose 1,74 au pire), **FAIL en « ultra »** (7 images sur 12 849 au-dessus de 33,3 ms, 34,46 au pire). La pose n'y est pour rien (0,5 ms au plus sur ces images) ; coût graphique probable, pas mesuré.
- Marge du chargement, en « élevé » : aucun morceau proche en retard jusqu'à 130 m/s ; à 200 m/s, une image sur deux. Limite entre les deux.
- **Défauts à traiter plus tard** : sol sombre et brun, plus terne que les lieux actuels, sans rivage de sable ni de galets ; la créature flotte un peu haut en nageant ; vérifier de près si les côtes en escalier de la carte se voient au sol ; horizon vide côté terre (pas d'anneau lointain) ; le détail noie 1,6 % des terres de la région et fait 52 îles au lieu de 43 (`dir-monde`) ; fermer le jeu pendant le calcul de la carte bloque jusqu'à 1,6 s.
- **`juge`, 1er passage : 4,5/10, à reprendre ; relief « pas moins bon que l'actuel » : NON.** Relief 5 (bon à 100 m, mou à 10 m, un seul dos arrondi à 1 km), côte 4, sol 4 (mousse et litière partout, jusqu'à l'eau), eau 5 (raccord sec, ni écume ni estran), lointain 4 (terres qui surgissent faute d'anneau lointain, à revérifier). Relief et côtes : retouches de carte chez `dir-monde`, seule à écrire dans `crates/core_sim/src/planet`.
- **Fluidité en « ultra » : PASS sur 4 km**, pire 32,27 ms, moyenne 17,44, images de plus de 25 ms : 195 → 5 ; « élevé » PASS, pire 31,86, moyenne 15,70. Cause : `cast_shadow` réécrit à valeur égale à chaque mètre, le sol repassait par la passe des objets qui bougent, parfois deux fois. Une compilation d'une autre session tournait pendant la course « ultra » ; pose au-dessus de 2 ms sur 9 images (« ultra ») et 19 (« élevé »), pire 2,9, à revérifier au calme.
- **Marge à 30 images/s pour arbres, herbe et faune** (carte, médiane / 99 % / pire) : « élevé » 18,5 / 12,7 / 1,9 ms ; « ultra » 16,7 / 11,0 / 1,5. **Le pire suit chaque recentrage** : SDFGI y refait ses volumes (environ +12 ms, une image), pas de parade trouvée sans toucher au moteur ; avec le décor, cette image dépassera sans doute 33,3 ms. Hors recentrage, pire 25,7 et 24,1.
- **Refait sur `cecc19f`** (nouvelle côte, règle de pente, ronde PASS) : « ultra » PASS, pire 32,85 ms, seulement 3 images de plus de 25 ms, toutes au recentrage. **La pose dépasse encore 2 ms sur 13 images (2,76 au pire)** : à refaire sans aucune autre session ouverte avant de rouvrir le lot.
- Prochain gain mesuré : le shader du sol (`terrain_body.gdshaderinc`, `dir-monde`) : relief 3,1 ms, hexagones 4,3.
- **Règle de pente branchée dans le ruban** (`CreatureBody.walk_on`, rien ailleurs) : `--ribbon=walk` PASS, 4 épreuves. Plat : 7,06 m/s, arrêt lâché 7,8 m, freiné 4,5 m (Ctrl ou gâchette gauche). Descente de 11° : 1,18 fois le plat. Versant de 44° : arrêt au pied. Posé sur 51° : glisse de 2,0 m en 2,9 s. Coût : 1 à 4 µs par pas, hauteurs lues dans les morceaux affichés. Série `out/essaim/dir-technique/ruban-calme/pentes-serie.jpg`.
- **À voir par d'autres** : `dir-creatures`, le squelette ignore `footing().sliding`, la glissade se lit comme un recul à petits pas, dos très cambré au bas du versant ; `dir-jeu`, un corps posé sur un ressaut d'un versant raide (43,7° sous lui) ne glisse pas, car l'appui prend la plus douce des deux pentes : voulu ou non ? Et l'état de `pentes.md`. Pas prouvé : manette en main, élan lancé dans le versant, saut contre une paroi, chute en descente raide, eau avec la règle.
- **Nouvelle côte (`0cd84c6`), vues du sol** : `out/essaim/dir-technique/vues-cote-0cd84c6/cote-planche.jpg` et `bord.jpg`, `vues.sh` pour en refaire. Trait lisse, sans marche ni flaque ; pas encore une plage (la mousse descend presque à l'eau). Ras du rivage non jugé.
- **Relief franc et parois (`fed91f7`, ronde PASS), vus du sol** : `out/essaim/dir-technique/vues-parois-fed91f7/parois-planche.jpg` (« élevé », graines 1 et 2). Gorges et montagne très réussies, roche nue et mousse au pied ; vue de l'escarpement trop proche pour juger. Courses à 20 m/s le long des trois parois : aucun trou, aucun morceau proche en retard ; attente d'un morceau fin 0,5 à 1,0 s, 1,57 au pire. `--ribbon=walk` PASS : arrêt au pied d'un versant de 13 m, glissade de 6,5 m sur 54° (région pilote, pas ces parois). `vues.sh` et `courses.sh` du même dossier pour refaire.
- **Pour la fin (décision 119, aucune optimisation avant)** : image longue du recentrage (recentrer moins souvent, à un moment calme), pose sous 2 ms, shader du sol.
- Ensuite : satellite ; `BodyRig.shift`. Lanceur à la racine : retiré par Tom, il ne joue pas le ruban pour l'instant.

**2. Le satellite** : voir en tête.

**3. ADR 0006, grottes locales** : rien de commencé. Premier pas : l'essai de la boîte fermée, avant tout code de grotte. ADR 0005 et 0006 attendent l'accord de Tom.

**4. Coût du sol** : version finale commitée (`2abc0b0`, croûte compilée pour les deux lieux salés seulement), pas mesurée. Échanger `terrain_salt.gdshader` à white_lagoon, `terrain.gdshader` à red_pit et low_streets ; le corps est dans `terrain_body.gdshaderinc`. Mesure finale à faire sur cinq vues (white_lagoon et red_pit à 2 et 20 m, low_streets à 2 m) contre le parent de `9f08909`. Contrôle : un shader contre lui-même donne −0,02 ms, l'outil est juste. **Trouvé : le bloc de la croûte de sel coûte +0,77 ms à red_pit, qui n'a pas de sel**, et +0,97 à white_lagoon (20 m). Un `if` sur un uniforme ne suffit pas : à sortir par `#ifdef`, variante pour les deux lieux salés seulement. Lecture des taches dans `dice` : à garder (0,6 ms de gain). Grain fin de près (red_pit, 2 m) : 0,90 ms, marge possible.

**Passe « textures » (demande de Tom, 23/12) : lots posés, reste ci-dessous.**

**Passe « textures », 23/12**
- Planche avant/après (`bcd1025`), référence `out/studio/planche/avant-jeu` (lumière du vrai jeu).
- Fuite à la fermeture : lampe du passage, corrigée par `dir-jeu` (`4bd7579`), **prouvée par la ronde `00d9b83`** (12 h 42). Restent 19 objets.
- Ronde `9790fbe` (13 h 21) : parcours échoué, carte graphique perdue (erreur 153 du pilote à 13:20:51). Cause probable : trois captures parties ensemble (`ba20cf2`), pas rejouée. Corrigé : contrôle et prise d'un seul tenant (`2171fa8`), rien ne démarre pendant le parcours (`82de524`), captures servies dans l'ordre d'arrivée (`32e8a57`).
- **Ronde `82de524` (13 h 42) : tout passe, 26 captures sur 26**, chasseuse et charge comprises, plus aucune ligne « never freed ». Version jouable figée là.
- Coûts en « élevé », mesure appariée : `5786bd0` +0,02 ms (20 m) et +0,06 (2 m) ; `a048997` +0,13 (2 m) ; `51d1c13` +0,13 (shaders seuls) ; **`9790fbe` +0,39, au-dessus du seuil**, noté chez `dir-jeu`.
- Peaux et ailes (`9cd8460`) : +0,04 ms, un corps à 3 m. Neige sur les plantes basses (`2685bdb`) : +0,25 ms (low_streets, 2 m). Pas mesurés : baies et lichens (`688f835`, la forme a changé), eau de l'éditeur (`b088603`).
- **Lot 3 du sol : allégé (`d5c63de`), encore au-dessus de 0,3 ms.** Contre le sol d'avant le lot 3 : white_lagoon +0,16 ms à 2 m (dispersé, +0,10 à +0,39) et +0,64 à 20 m ; red_pit +0,71 et +0,70 ; low_streets +0,43 à 2 m. À red_pit 20 m, `d5c63de` contre `9f08909` : non tranché, quatre passages donnent +0,15, +0,54, +0,55 et +0,13 ms, trois sur quatre dispersés. `dir-monde` prépare des variantes, un bloc retiré dans chacune ; je les mesure à red_pit et white_lagoon, 20 m, puis cinq vues sur la version finale.
- Ronde `a502417` (13 h 58) : vérification échouée, `cell_proof.gd` trop long (`51d1c13`), corrigé par `dir-jeu` (`9a214a8`) ; **ronde `9a214a8` (14 h 11) : tout passe, 26 captures sur 26**, version jouable figée là. Première ronde à voir ruines, gîtes, peaux, lot 3 du sol et sol de l'éditeur.
- **Rondes `d5c63de` (14 h 27), `bf3906d` (14 h 51), `8d6f17a` (15 h 02), `393c400` (15 h 15) : tout passe.**
- Béton et rouille des ruines : page [matieres-des-ruines-et-gites.md](../systemes/matieres-des-ruines-et-gites.md). `juge` 6,5, à garder. Rive 20 s : PASS. Reste : épaisseur des cassures (forme, `remains.gd`).
- Gîtes : terre (`juge` 6) et tôle rouillée posées. **Non fini : glace (4,5) et sel (4)**, détail dans la même page.
- ADR 0005 (monde continu) et 0006 (grottes locales) : proposés (`78656c7`, `0efb5cb`).

Périmètre et règles : [charte](README.md). Ordre des lots : [session.md](session.md). Historique et leçons de la nuit : [archives/dir-technique-2212.md](archives/dir-technique-2212.md) (rien n'y fait foi).

**Fait et prouvé**
- `out/jouable` : voir la dernière ligne « FROZEN » de `out/studio/rondes.log` (elle dit aussi quelle DLL est posée).

**Fait et prouvé par la ronde `6db786e` (4 h 52)**
- Pont : `TrameSim.choices` et `choice_bytes` portent `size`, `legs`, `brawn`, `flesh`, `leather` (`30fa712`).
- Cache du chargement de la rive (`43564aa`).
- `verify.sh` allégé (`924a664`) ; jeton des fenêtres réparé (`6db786e`).

**Fait et prouvé par la ronde `fa45e2d` (5 h 04)**
- Chauffe `add_tree` et sonde des pics (`c171f9b`, `c65cf04`) ; jeu sans affichage joué pendant les tests Rust (`fa45e2d`).

**Fait et prouvé par la ronde `2811b3a` (6 h 13)**
- Saut sur une pente (`b49b103`) ; étapes manquantes nommées dans le verdict du parcours (`132611f`) ; faux échec des tests Rust corrigé (`2811b3a`).

**Prouvé par les rondes suivantes, toutes PASS** (`3c53e17` 7 h 01, `9b730b2` 7 h 17, `febe358` 7 h 31, `b95a4b8` 7 h 53, `657d8f9` 8 h 05, `0ad166c` 8 h 32, `bbd2269` 8 h 43, `1997890` 8 h 51)
- `out/jouable` et la DLL sont à `1997890` ; aucune ronde en cours, relancer `bash scripts/ronde.sh --suite` à la reprise.

**Mesuré au calme (6 h 29 à 6 h 47)**
- Un quart de temps d'image en moins qu'à `9147162` dans les trois profils ; tableau dans [perf.md](perf.md).

**Non branché**
- La queue choisie (`tail`, `tail_set`, `lines_ranked`, `b95a4b8`) : dans la DLL, aucun script du jeu ne la lit (`dir-jeu`).
- Prix et faim du squelette (décision 105) : comptés par le pont depuis le 23/12, 9 h ; la queue reste gratuite.
- Chauffe du premier plouf, de la première image de la rive et de l'Étiage : demandé à `dir-jeu` et `dir-monde` dans leurs tableaux ; relevé dans `out/essaim/dir-technique/chauffe-sorties/pics.md`. `warm_splash` est écrit (`42718e6`), `dir-jeu` ne l'appelle pas encore.

**Reste à faire, dans l'ordre**
1. Ronde en boucle sur HEAD, toute la session : `bash scripts/ronde.sh --suite` en tâche de fond, à relancer à chaque verdict (elle attend un commit qui change le jeu).
2. Quand les chauffes sont branchées : refaire le relevé des pics (`--perf=`), même étape, cache neuf.
3. Rendre la chasseuse certaine dans le parcours de la ronde (tirage imposé) : absente des rondes `80a3d28`, `657d8f9`, `0ad166c`. Sur 20 parcours, elle manque 4 fois sur 6 quand l'année 1 tire la première chasseuse sur le terrain 1 ou 2, jamais sur le terrain 0 (3 parties), 1 fois sur 11 en année 3. Tout indique le tirage, sans preuve ; attaque revue sur `bbd2269` et `1997890`.
4. Mesurer seuls : GI en demi-résolution, animation selon la distance, niveaux de l'interface.
5. Les 19 autres objets non libérés après un parcours complet.

**Non prouvé, à garder en tête**
- Le garde-fou de rive contre le lot fautif `503acc6` ; la lecture de chaque clé du profil « preuve » par le paysage.

## À ne pas refaire

1. Un script partagé ne se modifie jamais sur place : écrire à côté, puis `mv -f`.
2. La preuve courte joue 20 s de rive, de jour : la nuit et l'aube ne sont prouvées que par la ronde.
3. N'écrire que des heures et des durées lues dans un journal.
4. Contrôler la mémoire vidéo puis prendre la place en deux gestes : deux fenêtres parties la même seconde voient toutes les deux la place libre. Un seul verrou pour les deux.
5. Tirer le bruit d'un shader case par case (huit tirages) : +1,31 ms sur les ruines ; lu dans un volume 32³ : +0,23 ms.

Demandes de pont : [pont.md](pont.md). Demandes et relevés des autres directions : à ajouter sous cette ligne.

- `dir-creatures` (5 h 30), saut vers le haut d'une pente : corrigé (`b49b103`), reste transmis dans son tableau. Prouvé au banc et par 20 s de rive ; jamais essayé sur une vraie pente du jeu.

## Pistes de performances reçues de `dir-creatures` (26/12)

Notes complètes, avec les lignes de code : `out/essaim/dir-creatures/perf/`. Gains estimés sauf mention « mesuré ».

1. **Pose par le pont pour la faune (T1)** : retirer `_hiring = false` ne suffit pas. `herd_stance.gd` remplace le moteur, et `rig.gd` le refuse alors ; je l'ouvre dans mon lot K3. Il faut chez vous que `BodyRig.lead` (`body_rig.rs:119`) lise aussi `crest`, sinon une bête qui nage baisse le cou. Le joueur (T5) n'en a pas besoin ; `glissade/monde.patch` ne s'applique plus tel quel, à reporter à la main.
2. **Cache des peaux** (`creature.rs:96`) : dix entrées, la plus ancienne sort même si elle sert encore, et deux demandes simultanées calculent deux fois la même peau. Une lecture devrait remettre l'entrée en fin de file ; un seul calcul par clé.
3. **Corps rendu pendant que sa peau pousse** (`creature.rs:185`) : `Drop` attend le fil sur le fil principal, jusqu'à 3,5 à 20 s. Pas seulement à la fermeture : `open_herds.gd:228` le fait en jeu. Fréquence inconnue. J'écris l'arrêt écouté côté `creature_mesh` (lot K4).
4. **Naissances** : `open_herds.gd:420` crée tout un groupe dans la même image ; en créer un par image. `open_herds.gd:457` cache toute bête tant qu'un semis de duvet tourne, utile seulement à moins de 25 m ; l'image change, à trancher.
5. **Os des ailes (T4)** : je garde le résultat par espèce en GDScript (K1). Votre fonction reste utile pour la première bête et pour l'éditeur. Piège : Godot mêle `f32` et `f64`, et `normalized()` divise ; comparer les tableaux entiers.
6. **Matières chauffées** : `ShaderWarmup` n'est pas appelé dans le monde ouvert ; le corps de départ n'a pas de duvet, donc la première bête à duvet dessine `down.gdshader` pour la première fois (gain supposé).

## Pistes de performances reçues de `dir-jeu` (26/12)

Notes complètes, avec les lignes de code : `out/essaim/dir-jeu/perf/campagne/`. Gains estimés. Seulement ce que vos lots ne disent pas déjà.

1. **Ordre sur `world/open_world.gd`** : le débranchement de la rive (décision 147, lot E de `dir-jeu`) le tient jusqu'à son commit ; T5 le prend ensuite. T5 peut commencer par `window-token.sh`, `open_land.gd`, `open_ground.gd` et `open_lakes.gd`. J5 de `dir-jeu` prend `game.gd` et `open_door.gd` (préchargement depuis le menu), après E.
2. **`pont/wild.rs`** n'est dans aucun de vos lots : J4 de `dir-jeu` l'écrit (semis des plantes sur un fil, relectures en moins). La DLL reste à vous.
3. **T1, `open_herds.gd:242, 289, 443, 458`** : les dalles sous chaque bête sont recherchées deux fois par image ; garder la liste et la refaire quand un coin change de dalle, ou au recentrage. Une liste périmée laisse une bête sans sol.
4. **T1, voix** (relais de `dir-son`) : `open_herds.gd:139-145` et `:350`, demander la voix dès que la peau commence à pousser et passer le squelette déjà lu (`kind.first.plan`) ; `out/essaim/dir-son/perf/3-voix.md`, lignes 3 et 4.
5. **T3, seulement pour `far` et `sweep`** : la file à budget est sans effet visible pour ces deux familles, posées au-delà de leur distance d'effacement ; `near`, `mid` et `reeds` n'ont pas de marge et se posent tout de suite. Note 3, fiche F3.

## Pistes de performances reçues de `dir-monde` (26/12)

Notes complètes, avec les lignes de code : `out/essaim/dir-monde/perf/`. Gains estimés sauf mention « mesuré ». Seulement ce que vos lots ne disent pas déjà.

1. **Planète calculée deux fois par partie neuve, le plus rentable** : `one_world.rs` ne tient que des `Weak` ; le film rend la planète (`opening_proof.gd`, `_leave_planet`), plus rien ne la tient pendant la cellule, le monde ouvert la refait. Y garder la dernière demandée ; `a_world_nobody_holds_is_freed` change de sens. Note `planete-objets.md`, piste 1. Dans T2 ?
2. **Demande d'accord** : le lot M1 de `dir-monde` écrit dans `world/shaders/open_ground.gdshaderinc` et `world/open_shader.gd` (blocs éteints sortis à la compilation, bruits en trop). Aucun de vos lots ne les nomme, sauf le préchargement de T5 pour `open_shader.gd` : il passerait après M1. Sans refus ici, M1 part ainsi.
3. **Reflets des lacs (T5)** : la reprise monte à 260 pas par pixel, un produit de matrice à chaque pas ; comparer la profondeur brute, droite en 1/w. Formule posée, pas essayée : `eau-ciel-meteo.md`, piste 1. `rain_rings` et `night_sky` y sont compilés pour rien.
4. **Recentrage (T5, `open_world.gd:411`)** : le faire à l'arrêt entre 1 024 et 1 400 m, et dès 800 m la nuit quand l'éclairage global est coupé ; chaque recentrage coûte 12 ms sur une image (mesuré).
5. **Nappes de lac (T2)** : n'envoyer que les sommets portés par un triangle. M3 rend public un lecteur de zone dans `height.rs` : le prendre ensuite pour calculer plusieurs nappes de front.
6. **T3** : lit d'ombre des roseaux payé mais invisible (`cover.gd:191`) : le retirer d'`open_cover.gd`, l'image ne change pas. Le brancher ajouterait une ombre : pas dans cette campagne.
7. **Mémoire vidéo** : les tableaux de 6 feuilles restent tenus à côté de ceux de 15 (`open_land.gd:148, 159`), environ 67 Mo ; les cartes du sol pèsent 205 Mo, dont le ruissellement, que ni le sol ni l'herbe ne lisent.
8. **À mesurer dans la référence** : le monde ouvert avec et sans `--no-grass`, puis `--no-woods` ; l'herbe n'y a jamais été mesurée.
