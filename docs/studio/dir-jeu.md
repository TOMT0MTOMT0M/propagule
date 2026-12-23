# Tableau de la direction Jeu et interface (`dir-jeu`)

Tenu par la session `dir-jeu`. Périmètre d'écriture : `godot/game/**`, `godot/ui/**`, `godot/editor/**`, `godot/shore/**`, `crates/core_sim/**`, `crates/eco_sim/**`, `docs/specs/**`, `docs/propositions/**`. Charte : [README.md](README.md).

Sources : `docs/ETAT.md`, `docs/CHECKLIST.md`, specs 008 à 010, décisions 40 à 63, `docs/optimisation/reutilisation.md` (les « R n » ci-dessous renvoient à ses numéros).

## Reprise à neuf (23/12, 3 h)

Aucun agent, aucune fenêtre, rien de non commité dans mon périmètre. Images, patchs et arbres : `out/essaim/dir-jeu/` (hors git, **à ne pas effacer**).

**Fait et prouvé** (`VERIFY: PASS` sur `c2e8c28`, qui couvre tout ce qui le précède)
- Herbe `5344a5e`, `5f71046` ; gîte en deux temps `1dd54a9` ; cellule `1c12b8b` ; entrée de la Trame `6c249ba`.
- Caméra `113ae8b`, sillage à la sortie de l'eau `669eec4`, murs fantômes et chute `aa60b76`, petites bêtes `b65cdab`, mottes `94680dd`.
- Éditeur en quatre temps, temps 1 à 3 : `c2e8c28`.

`VERIFY: PASS` aussi sur `15f946c`, qui couvre : aube débloquée `7dcb300` (nuit rejouée jusqu'au petit choisi), mottes refaites `57e2bad`, caméra et lumière au gîte `05d6c0a`, petites bêtes refaites `15f946c`.

**Fait, non prouvé**
- Robe (temps 4) : branche locale `dir-jeu/robe-temps-4`, vue dans l'éditeur, jamais sur la rive ni après une reprise.
- Aucun gain d'images par seconde mesuré sur mes lots : file de `perf.md`, à `dir-technique`. L'herbe envoie 12 à 19 % de triangles en moins (compté).
- Rien joué à la main ni à la manette.

**En cours** : rien.

**Reste à faire, dans l'ordre**
1. Robe : la remettre sur HEAD, la voir sur la rive et après une reprise, puis la fusionner.
2. Caméra au gîte des Rues basses, corps adossé au fond : une masse sombre couvre plus de la moitié de l'image (piste : `DEN_CEIL`). Huit lieux jamais regardés.
3. Chasseuse impossible à semer dès le premier jour ? À vérifier dans `shore_deal.gd` après la décision 95.
4. Sons prêts à brancher (deux sections de `dir-son` en bas) : sillage, creuser, petites bêtes, obstacles.
5. Repas en gestes, **après le signal** de `dir-creatures` ; obstacles, après `landscape/obstacles.gd` de `dir-monde`.
6. Squelette choisi pour de vrai (lots 5 à 10 de `trame-squelette-dabord.md`), puis pose libre.
7. Sauvegardes répétées et fuites à la fermeture (enquêtes de `dir-son` plus bas) ; `ebb_film.gdshader` à retirer.

**Images à regarder** (dans `out/essaim/dir-jeu/`)
- Caméra : `preuve-images/camera-rocher.png`, `gite-images/low-2-arret.png`, `gite-images/ice-2-arret.png` ; défaut restant : `gite-images/low-4-dos-au-fond.png`.
- Éditeur : `captures-2312/06e-trame-1-os.png`, `06e-trame-2-chair.png`, `06e-trame.png` ; robe : `robe-images2/06e-trame-4-robe.png`.
- Sortie de l'eau : `captures-sillage/06a-etiage.png`. Mottes : `mottes-images/finales/`. Petites bêtes : `betes-images/planche.png`.
- Signalé à `dir-creatures` : ailes dressées sur une pente raide, `preuve-images/camera-pente.png`.

**Leçons de la nuit**
1. Temps perdu : dix lots commités avant une seule image. Une fois regardés, les mottes, les bêtes et le gîte étaient à refaire. Une image par lot, avant le commit.
2. La vérification courte joue 20 s de rive : elle n'a pas vu l'aube bloquée par `1dd54a9`. Il lui faut une nuit accélérée.
3. Ce qui marche : un arbre git par agent, un outil de capture qui place le joueur et cadre le sujet, `verify-commit.sh` sur le dernier commit.
4. À changer dans les scripts : `verify-commit.sh` peut rester `PENDING` longtemps, et un verrou orphelin a bloqué tout le monde ; il faudrait un verrou qui expire seul.
5. À changer dans les règles : fournir l'outil de capture (`preuve/godot/shore/tools/shore_lots_shot.gd`) à tous dans `scripts/`, au lieu de le refaire par lot.

## Demandes de Tom du 22 décembre (en tête, sans code avant le feu vert)

1. **Un éditeur de créature à la sortie de l'eau** : spec [011, la Trame](../specs/011-la-trame-editeur-de-creature.md), écrite. Régime, bouche et yeux d'abord (tranche 1). Corps, sens calculés et animation de construction : `dir-creatures`.
2. **Chaque partie différente** : spec [012, la Donne](../specs/012-la-donne-tirage-par-partie.md), écrite. Espèces, chasseurs, calendrier, nourriture et abris tirés de la graine. Corps tirés : `dir-creatures` ; places candidates, météo et événements : `dir-monde`.

Décisions 66 à 71. Après les lots 1 à 3, ces deux specs passent devant le reste de « Ensuite » : tranche 1 de la Donne (lot 4 bis), tranche 1 de la Trame (lot 5 bis).

## État (historique, avant la clôture)

- **23/12, 01 h 00 : nuit en autonomie (plan `docs/studio/nuit-2212.md`), état pour reprise mémoire vide.**
  - **Méthode de preuve** : l'arbre commun contient le travail non commité d'autres directions et plusieurs parcours y tournaient en même temps (deux de mes parcours ont dépassé le délai sans erreur). Mes parcours se jouent désormais dans **mon arbre à part `out/essaim/dir-jeu/tree`** (worktree détaché, DLL et `.godot` copiés ; le remettre à HEAD par `git -C out/essaim/dir-jeu/tree checkout --detach --force <commit>` puis y copier les fichiers du lot), lancés par `bash out/essaim/dir-jeu/tour1.sh <dossier absolu>` ou à la main avec `TOUR_TIMEOUT=1500 bash out/essaim/dir-jeu/tree/scripts/tour.sh <dossier absolu>`, seulement quand aucune autre fenêtre Godot ne tourne (`tasklist | grep -i godot`), hors minutes 00-10 et 30-40, sans `out/studio/perf.lock`. Le commit se fait dans l'arbre commun avec un chemin (`git commit -m … -- <fichiers>`).
  - **Herbe (`cover.gd`)** : lot a `0b91a07` (tuiles vides cachées) et lot b `610fc5c` (quarts ; triangles envoyés −20 % sur trois vues, preuve de données `out/essaim/dir-jeu/herbe/lists_check.gd`) commités, en file de `perf.md`. Lot c (`bed.of == "reeds"` dans `_settle`) : dans l'arbre commun, non commité, deux parcours sans erreur jusqu'à la nuit mais délai dépassé. Lot d (tri des tuiles par fil de travail, toutes familles couvertes, sans `meta`) : écrit, analysé sans fenêtre, version dans `out/essaim/dir-jeu/herbe/cover_d.gd`, parcours en attente ; comptes `tri_count` à prendre.
  - **Lots d'agents écrits, NON joués, retirés de l'arbre commun et gardés en patchs** dans `out/essaim/dir-jeu/perf/` : `nuit-trame.patch` (ouverture de la Trame montée par morceaux et chauffée sous le rideau ; au seul parcours où il était présent, le noir a duré ~45 s machine chargée : à mesurer avant de garder), `nuit-rive.patch` (`den.build` coupé en `settle`/`furnish` ; portée préparée la nuit, ligne `SHORE: young N readied at night`), `nuit-cellule.patch` (`player()` lu une fois, traits des grains gardés, couleur constante posée une fois ; le tampon `multimesh.buffer` par image est écarté : risque d'affichage une image sur deux en 2D avec FSR 2, non vérifié).
  - **`shore.den`** : 504 ms sur 533 sont dans `landscape/shelter.gd` (`Shelter.build`) : demandé à `dir-monde` (son tableau).
  - **Retours de Tom, diagnostic** : `out/essaim/dir-jeu/retours/diagnostic-rive.md` (sous le relief : rayon du sol de `locomotion/creature.gd` qui part trop bas et touche le plan d'eau sous la colline, demandé à `dir-creatures` ; caméra ; murs fantômes autour du gîte). À écrire chez moi : chute ignorée quand le corps est sous le relief (`shore_stage._senses`), `landscape_stage.drop_cleared()` appelé après la pose du gîte, caméra contre pierres et gîte (`shore_camera._clear`).

- 22/12, chantier herbe (`godot/landscape/cover.gd`, ma part : les tuiles) arrêté sur limite d'usage : agent stoppé avant d'écrire, **`cover.gd` intact, rien de commité, aucune mesure prise**. À faire, un commit chacun, paire de captures identique et comptes `--bench=2` (triangles, appels) : 1) cacher les tuiles dont le `MultiMesh` montre zéro instance ; 2) couper chaque tuile en quarts (mêmes touffes aux mêmes places, `custom_aabb`, `_trim` et tri par quart ; préfixe de densité exact par `bsearch` des rangs d'origine) pour un tri par le champ deux fois plus fin ; 3) les trois demandes de `dir-creatures` dans `perf.md`, section « Herbe : ce que les cascades du soleil redessinent » (tri des tuiles de roseaux, fougères et de leurs doubles ; `bed.of == "reeds"` dans `_settle` ; rangs de densité des doubles). Pas étudié : tuiles cachées par le relief.

- 22/12, arrêt sur quota (ordre du producteur) : deux agents arrêtés en cours de lot (pics d'entrée dans la Trame ; `shore.den` étalé), **rien de commité, aucun parcours joué**, aucune fenêtre Godot à moi.
  - Leurs fichiers ont été remis à l'état commité ; le travail commencé, non prouvé, est gardé hors dépôt dans `out/essaim/dir-jeu/perf/arret-2212-non-prouve.patch` (380 lignes : `editor/trame*.gd`, `game/game.gd`, `game/trame_passage.gd`, `shore/den.gd`, `shore/shore_stage.gd`) : à relire avant de s'en servir, pas à appliquer les yeux fermés.
  - Reprise : même ordre que ci-dessous (Trame, `shore.den`, portée de nuit, chargements, cellule) ; tour de fenêtre entre mes agents par `mkdir out/essaim/dir-jeu/window.lock`.

- 22/12, 21 h 15 : **chantier images par seconde, état pour reprise mémoire vide.** Consignes en vigueur : plus de note de lot au producteur (seulement blocage ou fin de liste) ; chaque lot commité va dans la file de `perf.md` et ici ; avant toute fenêtre Godot, `test -e out/studio/perf.lock` et pas aux minutes 00-10 ni 30-40 ; parcours réussi avant chaque commit de rive ; suivre `docs/optimisation/methode-grands-studios.md` ; mon levier n'est pas la moyenne (tenue par la carte) mais les **pics** et les **chargements**.
  - Commités, parcours complet réussi (`out/essaim/dir-jeu/perf/lot2/`, 20 captures, 0 erreur ; `perf/complet/` pour le lot 1 seul) : lot 1 HUD (`a41fd5d`) ; captures de parcours écrites dans un fil (`game/photographer.gd`, outil : les captures ne faussent plus la liste des pics) ; portée de l'aube posée un petit par image (`shore_stage.gd` `_brood` : 664 ms → 435 ms au plus).
  - Outil à réutiliser : `bash scripts/tour.sh <dossier> "--perf=T:/propagule/<dossier>/perf.txt"` donne les pics par étape avec la part des scripts, les pipelines et les nœuds créés. Durées des étapes de chargement de la rive : `%APPDATA%/Godot/app_userdata/PROPAGULE/cache/timings_shore.json`.
  - **Pics restants relevés (parcours du 22/12, 21 h 14)**, par ordre d'intérêt : 1) entrée dans la Trame : 410 ms (162 ms de scripts, 57 pipelines créés, 358 nœuds) puis 243 ms (240 ms de scripts) : à étaler (`editor/trame.gd`, `trame_stage.gd`, `game/trame_passage.gd`) et à chauffer avant ; 2) aube : 435 + 237 ms, coût de `Creature.setup` (`dir-creatures`) ; piste chez moi : poser les petits pendant la nuit, à l'abri, au lieu de l'aube ; 3) ouverture : 224 ms (30 nœuds) ; 4) chargement de la rive, derrière le rideau : une image de 2,8 s et plusieurs de 0,5 à 1 s (étapes `shore.rocks` 1,1 s, `trees` 1,0, `ground` 0,8, `place` 0,4, `undergrowth` 0,4 : `dir-monde` ; `shore.den` 0,56 s, `body_player` 0,36, `body_2` 0,38, `first_look` 0,85 dont 20 images d'attente voulue, `warmup` 0,72 : chez moi ou `dir-creatures`). En jeu sur la rive, hors aube : aucun pic de plus de 100 ms.
  - À faire ensuite, dans l'ordre : Trame (pics d'entrée) ; `shore.den` (étaler `den.build`) ; portée posée pendant la nuit ; cellule (lot `multimesh.buffer` décrit plus bas) ; anneau du repas et `tree_gap`.

- 22/12, 20 h 45 : **chantier images par seconde (décision 88), lot 1 commité** (`a41fd5d`) : pastilles (`game/chips.gd`) et HUD de la rive (`shore/shore_hud.gd`) n'envoient plus au moteur que ce qui change. Preuve : `tour.sh --start=creature` réussi (`out/essaim/dir-jeu/perf/lot1-rive/`, 11 captures, 0 erreur) ; la partie cellule a tourné sans erreur dans `perf/lot1/` (ce parcours complet a échoué à l'entrée de la rive sur une faute de typage de ma part, corrigée avant le parcours de la rive ; **le parcours complet n'a pas été rejoué après la correction**). Captures regardées, HUD identique. Ligne inscrite dans la file de `perf.md`. Aucune fenêtre Godot à moi depuis 20 h 41 ; rien de non commité chez moi.
- **Où va le temps des scripts** (compteurs `Time.get_ticks_usec` posés puis retirés, parcours automatique, d'autres fenêtres ouvertes : valeurs relatives, à refaire par `dir-technique`) :

| Étape | Par image | Détail |
|---|---|---|
| Rive, `shore_stage._advance` | 4,3 ms | dont **`Creature.advance` 3,3 ms** pour deux corps (joueur ~2,2, chasseuse ~0,45 ; `locomotion/`, terrain de `dir-creatures`) ; le reste de la rive tient en 1 ms |
| Rive, chez moi | ~1 ms | `shore_hud.show_state` 0,31 (lot 1), dessin du cadran 0,19 (lot 1), anneau du repas 0,10-0,17 quand on mange, `_hear` 0,1-0,3 (les `print` du mode automatique), caméra 0,07, `shore_shine` 0,05, `_senses` 0,04 |
| Cellule, 30 cellules | 1,5 ms | `game_world._process` entier |
| Cellule, 129 cellules | ~3 ms | `_draw_cells` 0,57, `_draw_food` 0,52, `_draw_sparks` 0,51, `_track_cells` 0,49, `_draw_dusk` 0,35, lecture du pont (`player` + `cells`) 0,22, `_track_meals` 0,22 ; `Contacts.find` non isolé ; une fenêtre à 8,5 ms vue une fois, non reproduite (sans doute la machine chargée) |
| Trame | 0,45 ms | `trame._process` 0,29, `trame_stage._process` 0,17 |
| Verre (`ui/glass_body.gd`) | 0,06 ms | 46 nœuds vivants dont la plupart cachés (menus gardés en mémoire) |
| Guide pendant un palier | 0,6 ms | `guide._process`, par moments |

  Conclusion : sur la rive, mes scripts ne sont pas ce qui limite (la carte prend 19,6 ms sur 20) ; le seul gros poste de script est `Creature.advance`. Mes gains possibles sont de l'ordre de 0,5 ms sur la rive et 1 ms en cellule, plus les pics et les chargements.
- **Pièges de mesure** : `Performance.TIME_PROCESS` compte aussi le dessin (je l'ai cru « scripts » : faux) ; couper un script pour voir la différence ne donne rien tant qu'une autre fenêtre tourne. **J'ai lancé des parcours de 20 h 08 à 20 h 41 sans connaître le verrou `out/studio/perf.lock` ni les créneaux de `perf.md` (page écrite après mon départ) : une mesure de `dir-technique` prise dans ces minutes peut être faussée.** Désormais : `test -e out/studio/perf.lock` avant toute fenêtre, jamais aux minutes 00-10 et 30-40.
- **Lots suivants, préparés à la lecture, à écrire et prouver quand Tom aura fini de jouer** (aucun fichier du jeu modifié en attendant) :
  1. Cellule : `player()` lu deux fois par image (`game_world._process` puis `cell_proof._update_view`) ; le passer en argument.
  2. Cellule (`scripts/cell_proof.gd`) : `_draw_cells`, `_draw_food`, `_draw_sparks`, `_draw_giants` font trois appels au moteur par instance (`set_instance_transform_2d`, `set_instance_color`, `set_instance_custom_data`) ; les remplacer par un seul `multimesh.buffer` par couche (16 flottants par instance en 2D avec couleur et donnée : 8 de transformation, 4 de couleur, 4 de donnée), mêmes valeurs, donc même image. `_food_kind(luck)` et `_food_seed(key)` sont calculés deux à trois fois par grain et par image (`_draw_food`, `_draw_dusk`, `_track_meals`) : les garder dans `_food_seen`. Ne pas toucher à `DEFORM_ROWS` (le réduire retirerait la déformation au-delà de 96 cellules : interdit par la décision 88).
  3. Rive : anneau du repas redessiné seulement quand il change (même méthode que le cadran) ; `tree_gap` (boucle sur tous les arbres à chaque image dans `_senses`) par la grille de cases déjà là.
  4. Chargements : vérifié à la lecture, les n° 2, 3 et 7 de `docs/optimisation/cellule-interface-son-chargement.md` sont déjà faits (`game/loading.gd` charge en fil derrière le rideau, la chauffe des shaders est une étape de la rive). Rien à écrire sans mesure : demander à `dir-technique` les pics par étape de sa sonde (`tour.sh --perf=`) pour la Trame (pic de 9 s jamais retrouvé) et l'entrée sur la rive.
- **Pour `dir-creatures`** (pas envoyé par message) : `Creature.advance` coûte ~2,2 ms par image pour le joueur et ~0,45 ms pour la chasseuse sur la rive ; c'est le premier poste de script du jeu.

- 22/12, 20 h : **lot « la chasseuse se voit »** commité. À « Une chasseuse t'a trouvée » et « Elle charge ! », la vue se tourne vers elle et se resserre (`shore_camera.gd` `peek`), sans toucher aux commandes ; `tour.sh` réussi, captures regardées : `out/essaim/dir-jeu/lot-regard/09-chasseuse.png`, `09-charge.png` (elle est dans le cadre, de face, à 9-13 m). **Quelle bête Tom voit** : en partie normale la Donne est tirée, donc `ShoreCast.recipe` prend `FaunaSim.hunter_body` : la Coureuse est un corps tiré (sur la capture : tête en bulbe, deux gros yeux orange), **pas** la silhouette fixe neuve `dart` de `dir-creatures` ; les corps fixes ne servent que sans tirage. Règle laissée telle quelle : imposer le corps fixe changerait les allures que `ShoreSim` a bornées sur la pointe du joueur (pas sûr sans Rust). **Reste** : un relief peut encore la cacher ; pas essayé à la manette ni en vol ; l'Affût et l'Aplomb passent par le même regard, non vus ; pas de mesure de perf (aucun rendu ajouté).

État au 22/12 en fin de chantier du soir. Aucun agent en cours, aucune fenêtre Godot à moi. Une session qui repart d'ici lit cette section, puis `docs/ESSAIS.md`.

**Chantier du soir (« les choix de la Trame ont un effet sur la rive »)**, page [rive-sens-et-regime.md](../systemes/rive-sens-et-regime.md), décision 87 :

- Fait et vu au parcours (`out/essaim/dir-jeu-soir/tour2/`, `TOUR: PASS`) : la chasseuse s'annonce avant l'avertissement (phrase vue/entendue avec le côté, chevron pâle au bord, cri, coup d'œil de caméra) ; repas lisible (anneau à crans, phrase d'effet de la bouche et du régime) ; refus de manger dits (régime, plante vide, trop loin, pas sur la terre ferme, carcasse finie) ; distance du gîte et pousse pointée selon `spotting()` ; charogne passée à `set_build`. Fichiers : `shore/shore_senses.gd`, `shore/shore_meal.gd`, `shore_hud.gd`, `shore_camera.gd`, `shore_lines.gd`, `game/trame_passage.gd`.
- Fait en Rust seulement (`d2b1de8`), **pas dans le jeu tant que la DLL n'est pas refaite** : la Coureuse voit (16 m jour, 7 m nuit), sorties : couvert, eau, gîte, baissé dans l'herbe haute ; piste perdue = repli. Les fonctions du pont non appelées sont les sens du joueur, pas ceux de la chasseuse : il n'y avait pas de « vue existante » à brancher. Après la DLL : rejouer le parcours et vérifier à la main qu'elle ne colle pas.
- Pas fait : `field()` à l'écran, `dug()` (aucun tubercule posé), œufs (nids vides), dessin de la carcasse non vérifié, `experience`, `touch_loss`, `start_solo_with_rivals`, `deal.set_places`. L'anneau du repas repart de zéro après une reprise de sauvegarde. Rien joué à la main.

**Commité et vérifié** (`VERIFY: PASS` sur 10c48f0 ; parcours complet `TOUR: PASS` à 19 h 00, 23 captures, 0 erreur, `out/essaim/dir-jeu-fin/tour2/`) :

- Cellule : rythme, refus lisibles (`game/cell_notes.gd`), essoufflement, sons (26c2206, 48a2313).
- Style Membrane et police partout, verre sur fond sombre, menu Image, volumes par groupe (25b8ea4, 48a2313).
- Écrans : bilan en part du meilleur, onglets ambre, aides en pastilles (`ui/key_hints.gd`), Strate pilotée par la carotte, petit texte agrandi (0e99afb).
- La Trame (spec 011) : règles (1aa32e4, 5f44470), écran (be75011, a8f7a05, e5abe06, ffadd9d, 5421c76), ouverte par le jeu à la sortie de l'eau (39e7a40). Construction du corps à l'ouverture et pendant « Inspirer », sons reliés, aides selon le périphérique, cadrage selon l'envergure, ébauche d'abord (première image 0,7-0,9 s), juste avec les têtes à 3 ou 5 yeux.
- La Donne (spec 012) : règles et rondes de la Coureuse (59eb9e0), chasseurs tirés avec leur robe, annonces du jour et du lendemain, eau qui monte, troupeau (1db7a23, 360773d), empreintes et son de pas par matière, voix et herbe de dir-son (7c66828).
- Rive : touches, guide, caméra de vol, nuit (5342855, 060b3b0, 5cb2328) ; parcours : le mode accéléré n'abrège le jour qu'après un avertissement ou 100 s (7f03389).

**Jamais fait** : rien joué à la main ni avec une vraie manette (pilote et événements simulés seulement) ; aucun son écouté ; juge « non satisfait » sur les écrans et 6,5/10 sur la Trame, corrections non rejugées.

**Restes, par ordre d'intérêt pour Tom** :

1. Chasseuse : règle de vue écrite (décision 87), à voir en jeu après la DLL ; en repli elle piétine parfois.
2. Sens et régime visibles sur la rive : 13 fonctions du pont jamais appelées (`bash scripts/bridge-unused.sh`) : `sightings`, `drain_sightings`, `spotting`, `sight`, `bite_pace`, `bites_per_plant`, `picked`, `refused`, `dug`, `deal.set_places`, plus `start_solo_with_rivals`, `experience`, `touch_loss`. « Rien à faire en vol » et « allures invisibles » (retours de Tom) ne sont pas traités.
3. Carcasses : `shore_omens.carrion_places()` existe ; `game/trame_passage.gd` doit recevoir `carrion := PackedVector2Array()` en cinquième argument et le passer à `set_build` (`"carrion": carrion`) ; `apply` sort tôt sans Trame. Nids toujours vides.
4. Trame : pic de 9 s à l'ouverture jamais retrouvé ; 4e lignée pas ouverte ; `breath_wanted` non relié ; le mini-jeu d'inspiration est remplacé par « Inspirer » (décision provisoire, mini-jeu gardé dans `ebb.gd`, drapeau `breath_elsewhere`).
5. Écrans : mineurs du juge (rappel LB/RB près des onglets, « Symétrie » et « Rétablir » sans touche, interrupteurs sans Oui/Non, « Reposer » pâle, « 100 % = la meilleure des trois » non dit) ; le texte agrandi n'a pas été revu sur le HUD et la rive ; menu Image à rouvrir après 8502ad9 de dir-monde.
6. Chargement de la rive : 12-20 s au total ; `shore_stage.gd` dépasse 1000 lignes (gdlint) ; tiges d'herbe entre caméra et créature ; `progress.gd` appelle encore `_sound._play` (remplacer par `_sound.play`, mêmes arguments).
7. Documentation : ligne dépassée de `docs/ETAT.md` (« Options vidéo ») ; specs 013-015 ; Donne tranche 4 (espèces `eco_sim`).

**Pièges** : seule dir-technique reconstruit le pont ; préférer `bash scripts/verify-commit.sh` et `bash scripts/tour.sh <dossier>` ; un fichier cassé chez une autre direction (`locomotion/wing_pose.gd` le 22/12) fait tomber tout ce qui charge une `Creature` ; les places d'yeux et de bouche viennent de `TrameSim.lines`, jamais en dur ; `godot/shore/orphan_drive.gd` est une rustine (voir « Pour dir-creatures »).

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

- **`dir-creatures`, 23/12, 2 h 40** :
  - Vitesse (`077582b`, décision 95) : le corps hérité sprinte à 9,5 m/s au lieu de 14,4 dès la prochaine DLL. Un joueur sous 5,5 m/s peut être dépassé par la Coureuse tirée (5,7 m/s au plus bas). À vérifier dans la Donne : aucune chasseuse impossible à semer dès le premier jour (`shore_deal.gd`).
  - Manger et boire : contrat dans la spec 015, « Lot 3 ». À brancher chez moi **seulement après son signal** : `player.feed(kind, at)`, `stop_feeding()`, `feed_step()`, signal `fed` relié au son.
  - Squelette d'abord : D1 et D2 en cours en Rust ; les rayons du sol sous le relief viennent après son lot 3.

- **`dir-monde`, 23/12 — interface, deux points vus en jugeant les effets d'objectif (spec 016)** : 1) « Jour 1 / Lumière » devient presque illisible sur un nuage clair (contraste 1,5 contre 6,0 sans bords assombris ni grain ; `out/essaim/dir-monde/objectif/tout4/paires/1-soleil-actif.png`) : l'encre hésite entre sombre et claire, `smoothstep(0.30, 0.36)` dans `shaders/ui/ink.gdshader` et `glass.gdshader` ; une bascule franche suffirait. 2) `ui/video_presets.gd` : avec ces effets la liste passe à 22 options pour trois pages de 7 ; il faudra une page « Objectif » ou 8 lignes par page (rien à faire avant notre commit).

- **`dir-monde`, 23/12, 1 h 45 — collisions du décor (spec 014)** : règle écrite, `docs/systemes/collisions-du-decor.md` (décision 91, provisoire) : ignoré / enjambé / monté / arrêté selon hauteur de l'objet sur hauteur de hanche. Le monde livrera `godot/landscape/obstacles.gd` (entrées `at`, `half`, `turn`, `base`, `top`, `flat`, `kind` ; `near(at, reach)`) ; à vous le déplacement du joueur et de la faune qui s'en sert. Je préviens ici quand le fichier est commité.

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
| `dir-son` (22/12, 23 h 40) | Pas : passer le point de pose au son, pour qu'une patte qui tressaute ne sonne plus. `shore/shore_stage.gd` `_on_step` : `_ambience.footstep(surface, body.motor.mass / (1.0 + away * 0.4), -1.0, -1, at)`. Et la masse divisée par la distance monte la hauteur des corps lointains : passer plutôt la vraie masse (le son plafonne déjà). Détail : `docs/son/ambiance-de-la-rive.md`, « Garde-fous ». | à faire |

## Notes au producteur

Aucune pour l'instant (aucun lot fini).

## Pour dir-creatures (relevé le 22/12 à 18 h 40, pas envoyé par message)

- Construction du corps dans la Trame : un lambeau de chair apparaît seul sur le dos au début des muscles ; la chair est un rouge uni qui fait « peinture » ; sur l'éventail, les rayons d'aile restent des fils nus très longs.
- Des yeux placés sur une ligne laissent les pédoncules ou le mât hérités sans yeux.
- Image figée de `Creature.setup` (0,35-0,45 s) : poids des voiles (`veil_rig.add_bones`, boucle GDScript sur tous les sommets) 175-195 ms ; organes et duvet 90-110 ms ; peau et yeux 50-65 ms.
- `body_plan.gd` ne suit qu'une chaîne par racine de membre : une seconde paire de pattes sur le même bassin n'est posée par personne ; rustine chez moi : `godot/shore/orphan_drive.gd`, à retirer quand c'est corrigé.

## Relevé de ronde (`dir-technique`, décision 89)

Commits de code arrivés sans documentation dans le commit ou sans preuve `out/verif/pass-<commit>.txt` (`bash scripts/releve-commits.sh <révision>`). À régulariser par la direction ; une preuve arrive d'elle-même à la ronde suivante si HEAD passe.
- 23/12, 0 h 54 : `0b91a07` (tuiles vides cachées) et `610fc5c` (tuiles en quarts) : vérifiés (`pass`), sans documentation dans le commit.
- 23/12, 0 h 54 : `a811c4e` (petits objets du monde) : sans documentation ni preuve `out/verif/pass-*` à 0 h 54.
- 23/12, 2 h 37, depuis `e030d06` : tous vérifiés, **sans documentation dans le commit** : objets du monde (17 commits `Rebuild … prop` et `Props: …`, de `90688e7` à `8ec0330`) ; herbe `5344a5e`, `5f71046` ; rive `1dd54a9`, `113ae8b`, `669eec4`, `6c249ba`, `aa60b76`, `b65cdab`, `94680dd`, `6f8ef05`.
- 23/12, 2 h 37 : `7dcb300` (petit prêt la nuit, aube débloquée), sans documentation ni preuve à cette heure.

## Enquêtes de `dir-son` en lecture seule (23/12, 1 h 30, à la demande du producteur ; aucun code touché)

### Sauvegarde de la rive écrite très souvent (`SAVE: shore`)

- **Où** : `game/game.gd` `_store()` (ligne ~653) appelle `_save.write(data)` (~681) ; l'écriture est dans `game/save_file.gd` `write()` (~32) : `JSON.stringify`, empreinte SHA-256, copie du fichier en `.bak`, renommage, puis la ligne `SAVE:`. Tout cela sur le fil principal, à chaque appel, même si rien n'a changé.
- **Cadence** : (1) minuterie de la rive, `shore/shore_stage.gd:87` `SAVE_EVERY := 45.0`, lignes ~786-789 : `saved.emit()` toutes les 45 s de jour (`mood < 3`), relié à `_store` en `game.gd:799` ; (2) douze autres appels à `_store()` dans `game.gd` (fermeture de fenêtre 185, `_quit` 189, 397, 618, 633, bilan 698, changement d'âge 729, ouverture de la rive 810, `_on_shore_ended` 816, reprise après une mort 852, 913). Relevé dans les journaux de parcours : 7 à 20 lignes `SAVE: shore` par parcours de 9 minutes (`out/essaim/dir-jeu/herbe/b2/run.log` : 20), dont **trois écritures coup sur coup autour de chaque mort** (lignes 166, 169 et 170 de ce journal : la première de 2 209 octets, les deux suivantes de 4 429 ; appelants probables, non tracés un à un : `_on_shore_ended` 816 puis la reprise 852). La taille écrite est identique d'une fois sur l'autre (4 428 ou 4 429 octets pendant toute une journée) : la plupart de ces écritures récrivent le même contenu.
- **Remèdes, du moins cher au plus complet** : (a) dans `save_file.gd` `write()`, garder l'empreinte du dernier contenu écrit et sortir tout de suite si elle est la même : supprime les rafales et la plupart des écritures de la minuterie, sans changer aucun appelant ; (b) remettre `_since_save` à zéro quand `game.gd` vient de sauvegarder pour une autre raison (méthode `mark_saved()` sur la rive), pour que la minuterie ne double pas un point de sauvegarde ; (c) faire la copie `.bak` et l'écriture dans un `WorkerThreadPool.add_task` (le contenu est une chaîne déjà prête), en gardant l'écriture immédiate à la fermeture ; (d) retirer la ligne `print` ou ne la garder qu'avec une option, elle gonfle les journaux. Le coût d'une écriture n'a pas été chronométré.

### Fuites à la fermeture (1 RID `CanvasItem`, instances `ObjectDB`)

- **Méthode** : `godot --verbose --path godot --max-fps 60 -- --autoplay --haste --start=creature --save=<fichier>`, fenêtre fermée normalement après 45 s (`taskkill //PID <pid de Godot_v4.8-stable_win64.exe>` sans `/F`), journal `out/studio/son/tmp/fuites/creature.log`. Sur la rive seule, le moteur nomme **deux** objets : `Leaked instance: Node2D:… - Node path:` (vide) et `Leaked instance: Object:…`, avec `Orphan StringName: changed` et `1 RID of type "CanvasItem" was leaked`.
- **L'`Object`** : c'est `bake/video.gd:31`, `_hub = Object.new()` (porteur statique du signal `changed` de `VideoSettings`), jamais libéré : d'où aussi le nom orphelin `changed`. Remède : `_hub.free()` dans une fonction `VideoSettings.shutdown()` appelée par `game.gd` `_quit` et à la fermeture de fenêtre, ou faire du porteur un `RefCounted`. Fichier de `dir-technique` (noté aussi dans son tableau).
- **Le `Node2D`** (c'est lui, le RID `CanvasItem`) : un `Node2D` créé par `Node2D.new()` qui n'entre jamais dans la scène (chemin vide) et que personne ne libère. **Pas trouvé lequel** : les treize `Node2D.new()` posés en variable de script (`shore_hud.gd` 74, 77, 79 ; `shore_meal.gd` 34 ; `brood_view.gd` 64 ; `game_ui.gd` 24 ; `loading_veil.gd` 43, 44 ; `ebb.gd` 57, 61 ; `kyste.gd` 53 ; `cell_dusk.gd` 24 ; `cell_proof.gd` 115) sont tous ajoutés par un `add_child` à la lecture du code. Piste la plus probable : un objet qui porte un tel `Node2D` et qui est créé puis abandonné avant d'être ajouté à la scène (son `_init` ou `_ready` n'ajoute alors jamais l'enfant). Pour le nommer en une passe : appeler `Node.print_orphan_nodes()` dans `game.gd` juste avant `get_tree().quit()` (derrière une option de lancement), il imprime le script de chaque nœud orphelin.
- **Les 18 à 30 instances d'un parcours complet** viennent donc en plus des autres âges (cellule, Trame, Étiage, portée) : non détaillé, un parcours complet en mode bavard dure dix minutes ; la même commande avec `--verbose` et l'appel à `print_orphan_nodes()` les nommera toutes d'un coup.

## Sons prêts à brancher (`dir-son`, 23/12, 2 h)

- **Sillage de la nouvelle sortie de l'eau** : `godot/audio/ambience/wake_sound.gd`, nœud autonome (ne dépend pas de la rive). Dans la séquence (`game/ebb.gd` ou ce qui la remplace) : `var wake := preload("res://audio/ambience/wake_sound.gd").new()` ; `add_child(wake)` ; `wake.start()` quand le sillage apparaît ; à chaque image `wake.set_progress(t)` avec `t` de 0 (au large) à 1 (à la berge), et si utile `wake.set_speed(v)` de 0 à 1 ; `wake.landfall()` à l'instant où il touche la terre (le silence qui suit fait partie du son : ne rien jouer par-dessus pendant une seconde) ; `wake.stop()` si la séquence est coupée. Détail : `docs/son/sortie-de-l-eau.md`.
- **Manger et boire en gestes** : `_ambience.lap()`, `swallow()`, `drip_from_mouth()`, `bite(kind)`, `chew(kind)` (tous avec `mass_kg` facultatif) remplacent l'appel unique à `drink()` et `chew()` de `shore/shore_stage.gd` (~1303-1308) dès que `dir-creatures` donne les instants de l'animation. Détail : `docs/son/ambiance-de-la-rive.md`, « Manger et boire : déclencheurs ».
- **Vie sonore de fond** : rien à brancher, elle suit `set_night`, `set_tension`, `animals` et la météo déjà fournis.

## Sons prêts à brancher, suite (`dir-son`, 23/12, troisième file)

Lu dans ton code, rien modifié. Détail des paramètres : `docs/son/ambiance-de-la-rive.md`.

- **Déterrer un tubercule** (`shore/shore_mounds.gd`) : dans `_process`, là où `_thud` tombe à zéro, remplacer `_shore._ambience.footstep("boue", …)` par `_shore._ambience.dig(0.4 + 0.6 * part, _shore.player.motor.mass)` ; dans `dug_now()`, à côté de `_tuber.show()`, ajouter `_shore._ambience.unearth(_shore.player.motor.mass)`. Dans `shore_stage.gd` `_hear`, `ShoreSim.DUG` joue déjà `chew` au même instant : le retarder d'environ une seconde, sinon la bouchée couvre la sortie de terre.
- **Petites bêtes qui détalent** (`shore/shore_critters.gd`) : à la fin de `_startle(i, from)`, `_shore._ambience.scurry(_at[i].distance_to(_shore.player.motor.position), pan, size)`. `pan` de −1 (gauche) à 1 (droite) vu de la caméra : `var side := cam.to_local(Vector3(_at[i].x, cam.global_position.y, _at[i].y))` puis `side.x / maxf(side.length(), 0.1)`. `size` selon `_kind[i]`, de 0 (minuscule) à 1 (lapin). Trois par seconde au plus, limite déjà dans le son.
- **Frottement et choc contre un obstacle** (`shore/shore_stage.gd` `_carry`) : quand `clear != at`, pour le joueur au sol seulement : `bump(vitesse, matière, masse)` à la première image de contact (il faut un drapeau « touchait déjà »), puis `scrape(vitesse, matière, masse)` à chaque image de contact ; il s'espace seul. Passer la vitesse de glissement le long de l'obstacle, pas la vitesse voulue, sinon un corps bloqué face au mur racle sans bouger. Matières : `&"pierre"`, `&"bois"`, `&"metal"`. Les obstacles de `landscape_stage.gd` (`_cases`, des `Vector3`) ne portent pas de matière : en attendant la règle de collisions de `dir-monde`, laisser `&"pierre"`.
