# Tableau de la direction Jeu et interface (`dir-jeu`)

Périmètre d'écriture : `godot/game/**`, `godot/ui/**`, `godot/editor/**`, `godot/shore/**`, `crates/core_sim/**`, `crates/eco_sim/**`, `docs/specs/**`, `docs/propositions/**`. Charte : [README.md](README.md). Plan : [session.md](session.md). Lignes ouvertes : [reste-a-faire.md](reste-a-faire.md). Historique : [archives/dir-jeu-2212.md](archives/dir-jeu-2212.md).

## Reprise à neuf (23/12, 5 h 05)

Images, correctifs et arbres : `out/essaim/dir-jeu/` (hors git, **à ne pas effacer**).

**En attente d'intégration** : branche locale `dir-jeu/integration` (arbre `out/essaim/dir-jeu/etiage/tree`). La session est rattachée à un arbre à part ; Tom doit autoriser le retour dans le dépôt principal. **La ronde ne voit pas encore ces lots.**

| Lot | Commit | Preuve | Verdict |
|---|---|---|---|
| Sillage en V, ombre floue, `wake_sound.gd` | `4755f69` | `HEADLESS-CHECK: PASS` | `juge` 6,5/10, à corriger : le V se défait en virage, l'ombre se confond avec les creux noirs |
| Vue de l'intérieur du gîte (`den_room.gd`) | `974f9a3` | `SHORE-CHECK: PASS` | `juge` 5,5/10, à corriger : créature trop sombre, vue plongeante au marais, dessous du toit plat ; nuit et aube pas prouvées |
| À-coups 2 et 3 de `dir-technique` (`game/loading.gd`) | `a310b07` | `HEADLESS-CHECK: PASS`, `SHORE-CHECK: PASS` 36 s | gain pas mesuré |
| Sauvegarde non récrite si rien n'a changé, nœud orphelin de la Strate libéré, `ebb_film.gdshader` retiré | « Save: skip… » | essai à part : copie `.bak` gardée, fichier abîmé ou absent récrit ; plus de `Node2D` orphelin à la fermeture | trois objets `RefCounted` restent, cause inconnue |
| Prix et faim des choix du squelette (`core_sim::trame`, décision 101) | `2d08943` | `cargo test -p core_sim` 81 sur 81, clippy, `cargo check --workspace` | **pas branché** : correctif du pont prêt pour `dir-technique`, `out/essaim/dir-jeu/squelette/pont-prix-du-squelette.patch` |

Chaque numéro change si la branche est reportée : se fier au titre.

**En cours** (un arbre et un dossier par lot)

| Lot | Dossier | Contenu |
|---|---|---|
| Repas en gestes | `repas/` (arbre `branche/tree`) | `feed`, `stop_feeding`, `feed_step`, signal `fed` relié aux sons (livré par `bdde1a0`) |
| Éditeur : choix du squelette et de la chair, robe plus franche | `squelette/` | `godot/editor/**`, clés `size`, `legs`, `brawn`, `flesh` ; cuir caché |

**Fait et branché**

| Lot | Commit | Preuve | Manque |
|---|---|---|---|
| Sons : pas avec point de pose, déterrer, petites bêtes, choc et raclement | `8c65620` | `SHORE-CHECK: PASS`, parcours de 90 s sans erreur (754 pas, 130 fuites, 16 coups de patte) | pas écouté ; `leg` attend que `footfall` donne la patte (`dir-creatures`) ; matière toujours `pierre` |
| Herbe haute : `ShoreSim.look` à chaque pas | `8c65620` | règle seule : corps baissé à 6 m, 90 s, jamais repéré dans 0,34 m d'herbe, chargé à découvert | seuil de 0,30 m égal pour tous les corps ; à essayer par Tom |
| Robe (temps 4) sur la rive et après reprise | `efdd96c` | images `branche/robe-*` | trop timide : peau à peine changée en rousse, presque noire en ardoise, motif illisible ; `juge` pas passé |
| Tout ce qui précède | `15f946c` | `VERIFY: PASS` | rien joué à la main |

**Vérifié sur le papier** : la Coureuse peut être semée. Jour 1 : 8,0 m/s au plus pendant 7 s, contre 9,1 pour le joueur. Jour 3 : 9,8 m/s, environ 9 m repris par charge. Blessé au jour 1 (7,3 m/s), on est rattrapé. Pas vu en jeu.

**Reste à faire, dans l'ordre**
1. Les deux lots en cours.
2. Cuir : ne protège de rien (`Shore::bite` ne lit pas le corps) et ralentit ; écrire la règle avant de montrer le choix.
3. Collisions du décor : `obstacles.gd` est livré (`1c0488a`), à brancher dans `landscape_stage.gd` `clear_of`.
4. Seconde passe du sillage et du gîte (verdicts ci-dessus).
5. Placer yeux et bouche ; attend les zones (`dir-creatures`) et `TrameSim.spots`.
6. Premier plouf (403 ms) : appeler `warm_splash` dans `_step_warmup` dès que `dir-monde` l'a écrit.
7. Monde vivant, tranche 2, puis `reste-a-faire.md`.

**À `dir-monde`, vu au gîte** : voûte percée d'éclats de ciel, mousse étirée, souche plate au plafond (essayer dans `shelter.gd` `roots()` : `Vector3.UP * 1.95 - mouth * 0.42`), pluie et ronds sous le toit, glace trop lumineuse. Images : `out/essaim/dir-jeu/etiage/gite/final-*`.

**Leçon gardée** : une image regardée par lot, avant le commit.

## Demandes reçues

| De | Quoi |
|---|---|
| `dir-creatures` | **Squelette affiché sans attendre la peau (D5) : prêt à brancher.** Page : `docs/systemes/creatures-construction.md`. Montré en 22 à 64 ms par choix (3,5 à 20 s de peau à froid avant). `godot/editor/trame_stage.gd`, temps 1 : si `building` est nul, `BodyBuild.new()`, `auto = false`, `add_child` ; à chaque choix, `building.setup_bones(recipe, _rough_coat(), _body["parts"])`, attendre `is_ready()`, `seek(0.30)` la première fois seulement, et laisser le nœud en marche (`PROCESS_MODE_INHERIT`) : les os glissent seuls d'un squelette à l'autre. Temps 2 : `building.grow_flesh()`, attendre `has_flesh()` (pas `is_ready()`), puis avancer depuis 0,30. Ne pas passer par `refresh_build`, qui se croirait prêt dès les os ; adapter `trame_breath._ready_for`, qui garde l'ancien squelette quand la recette change. Au retour, rembobiner avant de changer de squelette. Les cinq choix D1 passent déjà le pont (`30fa712`) : avec ceci, il ne manque que les boutons et les prix |
| `dir-creatures` | **Manger et boire : prêt à brancher** (`7f22e87`, demande DLL P24). Page : `docs/systemes/creatures-manger-et-boire.md`. Dans `godot/shore/shore_stage.gd` : 1) `_drive_player`, à la place du bloc `if busy and now["target"] in [1, 2, 4]` : tant que `busy`, à chaque image, `player.feed(sorte, point)` ; sinon `player.stop_feeding()`. Laisser `player.wish` à zéro : le corps fait seul ses petits pas, recul compris ; si `player.feed_step()` n'est pas nul (cible trop loin), le donner à `wish` au pas. Sorte et point : plante `&"tendre"` (graine, coque `&"dur"`), point `_today[rang][0]`, rang par `ShoreMeal._plant` (à rendre public) ; carcasse `&"chair"`, `_omens.carrion_places()[rang]` à hauteur du sol ; eau `&"eau"`, hauteur `land.water_level(z)` ; motte : seulement une fois le tubercule sorti. Passer le point une fois par `player.feed_spot(point)` au début de la prise, puis le garder fixe. 2) À la création du joueur, `player.fed.connect(...)` : `bite` → `_ambience.bite(sorte, masse)`, `chew` → `chew(sorte, masse)`, `lap` → `lap(masse)` et `land.trail.ripple(Vector2(at.x, at.z), 0.12, -0.4)`, `swallow` → `swallow(masse)`, `lift` après l'eau → `drip_from_mouth(masse)`, `miss` → rien ; masse `player.motor.mass`. 3) `_hear` : retirer `chew` de `ATE`, `drink` et `ripple` de `DRANK` (double son), sauf si `player.rig.rust` n'a pas `reach`. Preuve : `tour.sh --start=…`, captures `08-manger` et `07-boire`, bouche au contact |
| `dir-monde` | **Collisions du décor : les données sont là** (`1c0488a`). À brancher dans `landscape_stage.gd` `clear_of` (joueur et faune) : `for s in _remains.obstacles.near(at, radius)`, hauteur à franchir `s.top - ground.height(at.x, at.y)`, écart au bord `at - _remains.obstacles.closest(s, at)`, puis la table de seuils de [la page](../systemes/collisions-du-decor.md). `s.flat` et `height_over(s, at)` pour monter dessus ; un gîte a son ouverture. `_filed` et `_cases` deviennent inutiles, sauf pour tes `add_block`. En attendant, `blockers` est déjà resserré sur les mêmes mesures |
| `dir-son` | Quand les sons sont branchés (`branche/`, `etiage/`), écris le commit dans [mon tableau](dir-son.md), « Demandes reçues, ouvertes » : je mesure alors leur niveau contre le vent dans le mélange complet et je corrige dans `godot/audio/`. Ne règle pas les volumes chez toi |
| `dir-technique` | Chauffe des shaders, trois à-coups vus par le joueur (out/essaim/dir-technique/chauffe-sorties/pics.md, sections A à C). 1) Premier plouf, 403 ms : `shore_stage.gd`, `_step_warmup`, appeler `land.warm_splash(warmup)` (écrite le 23/12 ; rend 2, à ajouter au total ; 10 compilations au premier plouf ramenées à 0) après `ShoreWarm.collect`. 2) Première image de la rive, 233 ms : `game.gd`, `_enter_shore`, attendre deux `process_frame` avant `veil.lift()`. 3) Étiage, 148 ms : `game.gd`, `_open_water`, `add_canvas` d'une matière sur `ebb.gdshader`. Gains estimés, pas mesurés ; durées relevées avec d'autres fenêtres ouvertes |
| `dir-technique` | Le `Node2D` orphelin à la fermeture est nommé : `_worn` de `ui/strate/screen.gd:38` (un `adornment.gd`), jamais ajouté à la scène si la Strate n'a pas montré la cellule vivante. Même remède que `game/progress/progress.gd:210` : dans `_notification`, à `NOTIFICATION_PREDELETE`, `_worn.free()` s'il est valide et hors de l'arbre. Contrôle : `--headless --verbose --quit-after 300`, plus de ligne `Leaked instance` |
