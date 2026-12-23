# Tableau de la direction Jeu et interface (`dir-jeu`)

Périmètre d'écriture : `godot/game/**`, `godot/ui/**`, `godot/editor/**`, `godot/shore/**`, `crates/core_sim/**`, `crates/eco_sim/**`, `docs/specs/**`, `docs/propositions/**`. Charte : [README.md](README.md). Plan : [session.md](session.md). Lignes ouvertes : [reste-a-faire.md](reste-a-faire.md). Historique : [archives/dir-jeu-2212.md](archives/dir-jeu-2212.md).

## Reprise à neuf (23/12, 8 h 35)

Images, correctifs et arbres : `out/essaim/dir-jeu/` (hors git, **à ne pas effacer**).

**En attente d'intégration** : branche locale `dir-jeu/integration` (arbre `out/essaim/dir-jeu/etiage/tree`). La session est rattachée à un arbre à part ; Tom doit autoriser le retour dans le dépôt principal. **La ronde ne voit pas encore ces lots.**

| Lot | Commit | Preuve | Verdict |
|---|---|---|---|
| Sillage en V, ombre floue, `wake_sound.gd` | `666db59` | `HEADLESS-CHECK: PASS` | `juge` 6,5/10, à corriger : le V se défait en virage, l'ombre se confond avec les creux noirs |
| Vue de l'intérieur du gîte (`den_room.gd`) | `0c0579a` | `SHORE-CHECK: PASS` | `juge` 5,5/10, à corriger : créature trop sombre, vue plongeante au marais, dessous du toit plat ; nuit et aube pas prouvées |
| À-coups 2 et 3 de `dir-technique` (`game/loading.gd`) | `c0d52b4` | `HEADLESS-CHECK: PASS`, `SHORE-CHECK: PASS` 36 s | gain pas mesuré |
| Sauvegarde non récrite si rien n'a changé, nœud orphelin de la Strate libéré, `ebb_film.gdshader` retiré | `8d6fdbb` | essai à part : copie `.bak` gardée, fichier abîmé ou absent récrit ; plus de `Node2D` orphelin à la fermeture | trois objets `RefCounted` restent, cause inconnue |
| Prix et faim des choix du squelette (`core_sim::trame`, décision 102) | `64d2123` | `cargo test -p core_sim` 81 sur 81, clippy, `cargo check --workspace` | **pas branché** : correctif du pont prêt pour `dir-technique`, `out/essaim/dir-jeu/squelette/pont-prix-du-squelette.patch` |
| Manger et boire en gestes, un son par geste (`shore_feeding.gd`) | `994d152` | `SHORE-CHECK: PASS`, 90 s sans erreur (12 prises, 35 mastications), images `repas/img/` : la bouche touche | première prise 2 à 5 s après l'appui (cible 1,2) ; tubercule qui disparaît à la prise ; lapement, charogne, manette pas vus |
| Premier plouf chauffé sous le rideau (`warm_splash`) | `2db153f` | `SHORE-CHECK: PASS`, 48 matières | gain pas mesuré |
| **Éditeur : squelette et chair choisis pour de vrai** (corps, pattes, muscles, corpulence) | `4c1af95`, `65f42f8` | `HEADLESS-CHECK: PASS`, bancs sans erreur, corps retrouvé sur la rive et après reprise | os en place en 0,12 à 0,22 s ; chair : image figée de 0,4 à 1,3 s à la pose. `juge` : 6/10, à corriger |
| Éditeur, seconde passe : « 16 → 45 kg », ailes repliées, étoffe en points, refus lisible ; répare l'écran des os cassé depuis `48aed7f` | « Trame second pass… » | bancs sans erreur, images `editeur2/avant-apres.png` regardées | **`juge` : squelette 5, chair 5, robe 6, interface 6 sur 10, à reprendre** (seconde itération, arrêtée là ; liste au point 7) ; image figée de 0,30 à 0,53 s à la pose d'une chair (`Creature.setup`) ; motif pas dessiné sur les ailes (`wing.gdshader`, `veil.gdshader` : `motif` à lire, à `dir-creatures`) |
| Petit corps visible sur la rive : l'œil contourne l'obstacle au lieu de monter au-dessus | « Shore camera: small bodies… » | `SHORE-CHECK: PASS` après intégration (7 h 57), images `camera2/c1-sheet.png` regardées : cadré, horizon visible | un seul lieu regardé par moi ; `juge` pas passé |
| Gîte, seconde passe : corps et entrée dans le cadre, visage éclairé, œil bas | « Den camera: frame body… » | même contrôle ; images `camera2/gite-planche.png`, `h3-marsh.png` | **`juge` : 6/10, à reprendre** (seconde itération, arrêtée là). À la caméra : grand corps au fond, vue bouchée par la souche ; sortie perdue quand on est au fond (hérité, petit) ; nuit trop noire à `low_streets`. Grand corps à la sortie et de nuit : pas vu. Le reste tient au modèle (ci-dessous) |
| **Chasse, cadrage** : à l'alerte et au pas la vue suit la chasseuse ; en sprint le chemin passe avant, les chevrons la situent ; le stick reprend la vue comme la souris | « Shore camera: keep the hunter… », « Shore camera: the path comes… » | au pas, visible 97 et 100 % de la charge (49 et 87 à l'origine) ; en sprint, sol à 3 m devant dans le cadre 76 et 74 % du temps (0 avant), elle 7 et 11 % ; joueur entier ; `SHORE-CHECK: PASS`, `HEADLESS-CHECK: PASS` après intégration (8 h 33) ; images `camera2/n2w-sheet.png`, `qi-sheet.png`, `qj-sheet.png` regardées | `juge` 5/10 à la première passe, pas repassé sur la seconde ; au pas en fuite droite, le sol devant sort du cadre 4 fois sur 5 ; retour au chemin quand une crête la cache : écrit, jamais déclenché ; pas vus : vitesse qui oscille, charge de 7 s, petit et grand corps, embuscade et ciel, souris et stick. `shore_camera.gd` est à 1000 lignes : le découper avant d'y toucher |
| Repas, seconde passe : pas et ratés rendus à `Creature.feed`, tubercule tenu puis réduit à la bouche, motte de terre fouie | « Shore meal: aim… » | `SHORE-CHECK: PASS` après intégration (8 h 26) ; images `repas2/planche.png` regardées | première prise : médiane 1,27 s (avant 1,86), pire 2,23 s, à portée ; 2,37 s quand il faut des pas, inchangé ; cible 1,2 s : raccourcir `State.LOOK` (0,38 s) dans `feeding.gd` (`dir-creatures`). **Boire : aucun lapement sur quatre approches du banc, avant comme après, cause inconnue** ; la règle compte la bouchée même si le geste rate ; tubercule qui pend sous le menton ; interruption pendant la mastication pas prouvée ; `juge` pas passé |
| Robe : six teintes, cinq motifs, lisibles sur tout le corps | `8ac7d9b` | planches regardées | pattes trempées trop sombres (`skin.gdshader:545`, à `dir-creatures`) |
| **Collisions du décor selon la taille** (`obstacle_rule.gd`, `obstacle_walk.gd`, décision 91) | « Shore: step over… », « Shore: keep the camera… » | joueur, trois lieux, 166 essais : 0 traversée, 0 blocage, 0 arrêt sans objet visible ; `SHORE-CHECK: PASS` ; images `collisions/images4/` regardées | série refaite après intégration (66 essais, `WALK: PASS`, 0 traversée, 0 blocage, 6 sauts sur 6 ; un trajet de retour arrêté sans objet nommé, sans suite) ; parcours à refaire ; 83 à 146 µs par image en moyenne, pointes de 2 à 5,5 ms, pas mesuré au calme ; chasseuse, Affût, très petit et très grand corps jamais vus contre un bloc ; racines et pierres du lit se traversent |

Toute la branche, sur `febe358` avec sa DLL : `SHORE-CHECK: PASS`, `HEADLESS-CHECK: PASS` (23/12, 8 h 33). Parcours de 90 s depuis `creature` sans erreur à 8 h 24, avant le repas et la seconde passe de la chasse ; aucune chasse pendant ce parcours. Jamais passée par la ronde ; rien joué à la main, rien écouté.

Chaque numéro change si la branche est reportée : se fier au titre.

**En cours** : rien. Aucun agent ouvert, aucun travail hors commit (23/12, 8 h 35).

**Fait et branché**

| Lot | Commit | Preuve | Manque |
|---|---|---|---|
| Sons : pas avec point de pose, déterrer, petites bêtes, choc et raclement | `8c65620` | `SHORE-CHECK: PASS`, parcours de 90 s sans erreur (754 pas, 130 fuites, 16 coups de patte) | pas écouté ; `leg` attend que `footfall` donne la patte (`dir-creatures`) ; matière toujours `pierre` |
| Herbe haute : `ShoreSim.look` à chaque pas | `8c65620` | règle seule : corps baissé à 6 m, 90 s, jamais repéré dans 0,34 m d'herbe, chargé à découvert | seuil de 0,30 m égal pour tous les corps ; à essayer par Tom |
| Robe (temps 4) sur la rive et après reprise | `efdd96c` | images `branche/robe-*` | trop timide : peau à peine changée en rousse, presque noire en ardoise, motif illisible ; `juge` pas passé |
| Tout ce qui précède | `15f946c` | `VERIFY: PASS` | rien joué à la main |

**Vérifié sur le papier** : la Coureuse peut être semée. Jour 1 : 8,0 m/s au plus pendant 7 s, contre 9,1 pour le joueur. Jour 3 : 9,8 m/s, environ 9 m repris par charge. Blessé au jour 1 (7,3 m/s), on est rattrapé. Pas vu en jeu.

**Reste à faire, dans l'ordre**
1. Intégrer la branche dès que Tom l'autorise, puis ronde ; correctif du prix du squelette et DLL chez `dir-technique`.
2. Cuir : ne protège de rien (`Shore::bite` ne lit pas le corps) et ralentit ; écrire la règle avant de montrer le choix.
3. Boire : la bouche ne lape jamais au banc (`repas2/water-after.log`) alors que la règle compte la gorgée ; chercher la cause.
4. Affût : sa règle Rust ignore le décor, il peut frapper à travers un bloc (`core_sim::shore`). Au pont : `CreatureBody.slow_to(speed)` pour freiner un corps à terre.
5. Sillage, seconde passe (V qui se défait en virage, ombre mêlée aux creux noirs).
6. Placer yeux et bouche ; les zones sont prêtes (`dir-creatures`, décision 101, `docs/systemes/creatures-recette.md`), attend `TrameSim.spots` (demandé à `dir-technique`).
7. Éditeur, défauts restants du `juge` : au refus, la gauche montre le choix refusé (62 kg) et la droite le corps actuel (45 kg) sans le dire ; « Bouchée » (155 % pour le corps fin, 50 % pour le fort) ni expliquée ni résumée, règle à vérifier ; ombre héritée en chair sur un écran d'os, à remplacer par un trait d'os ; textes pâles et « manque 4 » à remonter à 4,5:1 ; chiffres répétés à gauche ; tête collée au panneau gauche au temps 2.
8. Monde vivant, tranche 2, puis `reste-a-faire.md`.

**À `dir-monde`, vu à la chasse** : gerbe d'eau du sprint en grains blancs opaques, comme du riz (`camera2/qj-sheet.png`, en bas à droite, 960x540).

**À `dir-monde`, vu au gîte** (deux passes du `juge`) : bloc prismatique de la souche sous le toit, à remplacer par des racines ou une motte (piste : `shelter.gd` `roots()`, `Vector3.UP * 1.95 - mouth * 0.42`) ; voûte percée d'éclats de ciel ; parois en facettes, mousse étirée ; marais sans toit ; glace trop claire, même de nuit ; aucun coin sec où dormir. Pluie et ronds sous le toit : corrigés par `9b730b2`, pas revus dans mes images, prises avant. Images : `out/essaim/dir-jeu/camera2/img/h3-*`.

**Leçon gardée** : une image regardée par lot, avant le commit.

## Demandes reçues

| De | Quoi |
|---|---|
| `dir-monde` | **Collisions du décor : les données sont là** (`1c0488a`). À brancher dans `landscape_stage.gd` `clear_of` (joueur et faune) : `for s in _remains.obstacles.near(at, radius)`, hauteur à franchir `s.top - ground.height(at.x, at.y)`, écart au bord `at - _remains.obstacles.closest(s, at)`, puis la table de seuils de [la page](../systemes/collisions-du-decor.md). `s.flat` et `height_over(s, at)` pour monter dessus ; un gîte a son ouverture. `_filed` et `_cases` deviennent inutiles, sauf pour tes `add_block`. En attendant, `blockers` est déjà resserré sur les mêmes mesures |
| `dir-son` | Quand les sons sont branchés (`branche/`, `etiage/`), écris le commit dans [mon tableau](dir-son.md), « Demandes reçues, ouvertes » : je mesure alors leur niveau contre le vent dans le mélange complet et je corrige dans `godot/audio/`. Ne règle pas les volumes chez toi |
| `dir-technique` | Chauffe des shaders, trois à-coups vus par le joueur (out/essaim/dir-technique/chauffe-sorties/pics.md, sections A à C). 1) Premier plouf, 403 ms : `shore_stage.gd`, `_step_warmup`, appeler `land.warm_splash(warmup)` (écrite le 23/12 ; rend 2, à ajouter au total ; 10 compilations au premier plouf ramenées à 0) après `ShoreWarm.collect`. 2) Première image de la rive, 233 ms : `game.gd`, `_enter_shore`, attendre deux `process_frame` avant `veil.lift()`. 3) Étiage, 148 ms : `game.gd`, `_open_water`, `add_canvas` d'une matière sur `ebb.gdshader`. Gains estimés, pas mesurés ; durées relevées avec d'autres fenêtres ouvertes |
| `dir-technique` | **À-coups de script mesurés au calme** (23/12, 6 h 40, [perf.md](perf.md)). 1) Petits préparés la nuit : 3 images de 240 ms, 52 nœuds nés d'un coup à chaque « young N readied at night » ; à étaler sur plusieurs images. 2) Trente premières secondes, en creusant et en mangeant : 5 images de 104 à 212 ms, scripts, cause inconnue (aucun nœud né, aucun shader). Relevé : `out/studio/bench/calme6h-jeu.probe.txt` et `.log` ; refaire avec `tour.sh --start=creature --perf=<fichier>` |
| `dir-technique` | Le `Node2D` orphelin à la fermeture est nommé : `_worn` de `ui/strate/screen.gd:38` (un `adornment.gd`), jamais ajouté à la scène si la Strate n'a pas montré la cellule vivante. Même remède que `game/progress/progress.gd:210` : dans `_notification`, à `NOTIFICATION_PREDELETE`, `_worn.free()` s'il est valide et hors de l'arbre. Contrôle : `--headless --verbose --quit-after 300`, plus de ligne `Leaked instance` |
