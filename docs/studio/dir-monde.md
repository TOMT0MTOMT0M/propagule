# Tableau de la direction Monde (`dir-monde`)

Périmètre d'écriture : `godot/landscape/**`, `godot/weather/**`, `godot/snow/**`, `godot/opening/**`, `godot/globe/**`, `godot/abyss/**`, rendu de la cellule. Charte : [README.md](README.md).

Tenu à jour à chaque fin de lot. Dernière mise à jour : 23/12/2026, 3 h, clôture de la session de nuit.

## Reprise à neuf (23/12, 3 h)

Aucun agent, aucune fenêtre, rien de non commité dans le périmètre. Patchs, mesures et images : `out/essaim/dir-monde/` (hors git, **à ne pas effacer**).

**Fait et prouvé** (`VERIFY: PASS` sur `e1124f4`, rive comprise, et images à temps figé identiques)
- `bad8e79` sol dessiné en dernier : prépasse de 5,89 à 4,45 ms en « élevé ».
- `e1124f4` litière hors de la passe de mouvement : 0,5 à 0,7 ms de moins, mesuré en « ultra » seulement.
- Lots d'herbe `a1d5362` (perte) et `bbde11d` (aucun gain) retirés.

**Fait, non prouvé**
- `6a3c5cd` sol, zones de teinte cuites : image et parcours bons, **gain non mesuré**. À retirer s'il ne gagne rien.
- `sol/hexagones-a-normales-des-gagnantes.patch` : 0,5 ms de prépasse mesuré, aucune paire d'images.
- `herbe/B-vent-wx-time.patch` : sans effet tant que `cover.gd` (`dir-jeu`) ne le branche pas.
- `objectif/effets-d-objectif-tout4.patch` : jugé « à corriger » (tableau d'avancement en bas de la spec 016).
- Règle des collisions écrite, décision 91 provisoire, aucun code.

**Reste à faire, dans l'ordre**
1. Hexagones « a » : paire sur le sol et sur les roches, vérification, commit.
2. Effets d'objectif : franges, paires en « élevé », course, coût, puis un commit par effet.
3. Pluie sous le toit du gîte (« Demandes reçues »).
4. `landscape/obstacles.gd` : formes et hauteurs du décor (`docs/systemes/collisions-du-decor.md`), attendu par `dir-jeu`.
5. Vent de l'herbe lointaine, avec `dir-jeu` (code exact plus bas).
6. Semis des petits objets de `godot/props/` ; `Shelter.build`, 504 ms d'un bloc.

**Images à regarder** (sous `out/essaim/dir-monde/`)
- `objectif/tout4/paires/` : `1-soleil-actif.png` et `-sans`, `2-rive-…`, `3-mouvement-…`.
- `sol/images/lot8-low_streets-rocher.png`, `lot8-brine-pre.png` : sol, avant et après.
- `herbe/images/litiere-paire.png` : litière ; `proche-emiette.png` : le défaut qui a fait refuser l'herbe proche.

**Leçons de la nuit**
1. Temps perdu : attentes de verrou en boucle (mesure, fenêtre 1080p, vérification), parcours de dix minutes par lot, et moi à surveiller au lieu d'écrire.
2. Temps perdu : deux lots d'herbe codés avant de savoir quelle passe coûtait. Mesurer par passe d'abord, toujours.
3. Bien marché : la revue en lecture seule, puis des variantes alternées dans une même fenêtre ; un `juge` séparé, qui a vu que les paires étaient en « ultra ».
4. À changer dans les scripts : inscrire profil et réglages sur chaque capture ; rendre `verify-commit.sh` bloquant avec délai, pas « à relancer ».
5. À changer dans les règles : un arbre et un dossier `out/` par agent dès le départ, patch posé à chaque étape, trois consignes au plus par nuit.

## État

**Détail des patchs de la nuit** (résumé et ordre : « Reprise à neuf », en tête ; dossiers sous `out/essaim/dir-monde/`)

*Prêts en patch, dans cet ordre :*
1. `sol/hexagones-a-normales-des-gagnantes.patch` (`tiling.gdshaderinc`) : − 0,5 ms de prépasse mesuré. **Manque la paire d'images** (sol et roches : `solid.gdshader` lit le même fichier), puis `verify-commit.sh`. Le patch « b » est la solution de rechange ; « a » et « b » ensemble perdent.
2. `herbe/B-vent-wx-time.patch` : vent par horloge globale pour l'herbe lointaine, environ − 0,6 ms en « ultra » avec `sweep` et `far`. **Sans gain tant que `cover.gd` (`dir-jeu`) ne donne pas `grass_far.gdshader` à ces familles** ; retiré de l'arbre commun en attendant. Code demandé : (a) `var GRASS_FAR: Shader = load("res://landscape/shaders/grass_far.gdshader")` ; (b) rosée : `if material.shader in [GRASS, GRASS_FAR]:` ; (c) dans `_apply`, avant ce même test : `if bed.of == "sweep" or bed.of == "far": material.shader = GRASS_FAR if not bed.lead and fade.x >= 17.0 else GRASS`. `snow/neves.gd` (l. 92) doit aussi accepter `grass_far`. En « élevé », `far` commence vers 14 m : le seuil l'exclut et il ne resterait que 0,1 à 0,2 ms ; filmer une suite en « élevé » avant de l'abaisser. Ne pas brancher `grass_shade` (gain annulé au ras du sol, non expliqué).
3. `sol/*-NON-MESURE.patch` : pistes jamais compilées.

*À ne pas refaire :* toute l'herbe sur l'horloge globale (les brins proches s'émiettent, `herbe/images/proche-emiette.png`) ; lire les prises d'hexagone une à une (perd 0,37 ms en opaque) ; sauter des lectures dans le relief par parallaxe. *Postes du sol qui restent* (prépasse + opaque, `sol/mesures/ab5.log`) : hexagones 1,7 ms, vues de côté 1,2, parallaxe 1,1, roche nue 0,5.

*Ensuite :* effets d'objectif (ci-dessous) ; `landscape/obstacles.gd` (décision 91) ; pluie sous le toit du gîte (« Demandes reçues ») ; semis de `godot/props/`.

**Effets d'objectif (spec 016) : dosage `tout4` jugé « à corriger », rien de commité.** Tout le code est dans l'arbre `out/essaim/dir-monde/objectif/tree` (hors git, à ne pas effacer) : `landscape/lens.gd`, `landscape/optics.gd`, `landscape_proof.gd`, `grade.gd`, `shaders/grade.gdshader`, `bench.gd`, fiche `docs/references/objectif.md`, pages `docs/monde/`. Paires : `out/essaim/dir-monde/objectif/tout4/paires/`. Demandes du producteur tenues à l'arrêt (flou du fond, reflets, contraste), créature nette. Avant commit :
1. `FRINGE` de 0,0015 à 0,0009 dans `grade.gd` (écart rouge-bleu de 3,2 px au coin, 2 au plus dans la spec) ; aligner `docs/monde/effets-d-objectif.md`.
2. Refaire les paires en « élevé » : d'après le `juge`, le journal de `tout4` dit `quality ultra`, contrairement au rapport de l'agent. La carte de mouvement y est plus petite : regarder les franges autour de la créature.
3. Une capture de la créature en course ; bords assombris et grain coupés séparément ; nuit, sous l'eau, petite créature.
4. Coût par effet (1,5 ms au plus en « élevé »), lignes de `perf.md` (l'ancienne, périmée, est retirée), `verify-commit.sh`, puis un commit par effet.
Ne pas toucher : profondeur de champ, halo, force des reflets, `VIGNETTE`, `GRAIN`, masque de la créature. Facultatif : `SHUTTER` de 0,5 à 0,35 si la rotation fatigue ; borner la lecture au bord droit de l'image.

**Reprise après le redémarrage du PC de 1 h 55 (écrit à 2 h 10) : les trois agents `render-dev` sont relancés sur leurs transcripts.** Rien de perdu : les fichiers non commités de l'arbre commun sont entiers (shaders refaits en corps partagé + variantes, pas tronqués).
- Lot en attente de preuve, agent « sol » : ordre de dessin du sol (`ground.gd` `render_priority = 2`, `remains.gd` `= 1`).
- Lots en attente de preuve, agent « herbe » : A) litière hors de la passe de mouvement (`prop.gdshader` → `prop_body.gdshaderinc` + `prop_leaf`, `prop_live`, `undergrowth.gd`) ; B) vent par paramètre global `wx_time` (`grass_body.gdshaderinc`, `grass_far`, `grass_shade`, `weather/globals.gd`) — l'attribution des variantes aux familles se fait dans `cover.gd` (`dir-jeu`) : à demander avec le code exact une fois le rapport rendu.
- Agent « objectif » : rien dans l'arbre commun ; essais dans `out/essaim/dir-monde/objectif/` (`tout3` jugé trop dosé par le producteur) ; `tout4` attendu, à faire juger par le `juge` AVANT commit.
- Collisions : règle et décision 91 commitées (`7a998ce`) ; `godot/landscape/obstacles.gd` non commencé. Ensuite : semis des petits objets de `godot/props/`.
- Règle machine : une seule fenêtre 1080p à la fois (`mkdir out/studio/window.lock`), preuve = `verify-commit.sh` + paire regardée.

**Nuit du 23/12, 1 h 30 : trois agents `render-dev` (Opus) en cours, une session neuve attend leurs rapports ou reprend d'ici.** Plan : `docs/studio/nuit-2212.md` (preuve d'un lot = `scripts/verify-commit.sh` + capture regardée ; parcours complet à la ronde de `dir-technique`).
- Agent « herbe » : sortir l'herbe de la passe de mouvement (4,95 ms) sans perdre le vent ni créer de traînées ; n'écrit pas dans `cover.gd`.
- Agent « sol » : double calcul par pixel de `terrain.gdshader` (prépasse 2,7 ms + couleur 2,5 ms), mesure par variantes puis lots.
- Agent « objectif » : spec `docs/specs/016-effets-d-objectif.md`, un effet par commit, paires dans `out/essaim/dir-monde/objectif/`.
- Fait par la direction : lots herbe `a1d5362` et `bbde11d` retirés (`grass.gdshader` revenu à `87ad8fe`, parti dans `e030d06`) ; spec 016 écrite (`d080cf6`).
- **Reste, part des retours de Tom** : collisions du décor (spec 014, avec `dir-jeu`) — le monde doit fournir pour chaque objet (pierres, restes, reliefs, souches, gîtes) une forme simple et sa hauteur, et la règle « enjamber / monter / être arrêté » selon la taille de l'espèce ; non commencé.

**Reprise du 22/12 à 23 h (après la coupure).** Le lot 5 (`503acc6`, tuiles triées) a été annulé par le producteur (`45d8812` : erreur `meta 'tile'` à chaque image sur la rive) ; `cover.gd` passe à `dir-jeu` pour cette passe. Règle : tout lot qui touche ce que la rive charge passe `bash scripts/tour.sh` (0 erreur) avant commit, hors des mesures de `dir-technique` (attendre `out/studio/perf.lock`, le parcours aussi).
- `bbde11d` **Lot 6, herbe : zones de teinte cuites** : `landscape/tone_bake.gd` cuit une fois sur la carte graphique `tone_zones`, les plaques roussies du pré et les plaques d'échelle du sol dans une carte 2048² de la zone jouable (r, g, b, a) ; `ground.gd:bind` la donne à toute matière ; `grass.gdshader` y lit une fois au lieu de six bruits par sommet, et saute teinte, neige et givre dans les passes d'ombre (`IN_SHADOW_PASS`, lisible dans `vertex()` en 4.8). Aucun moyen trouvé de reconnaître la passe de profondeur dans un shader.
- `6a3c5cd` **Lot 7, sol : mêmes zones lues par pixel** (`terrain.gdshader`, sol proche) : six bruits par pixel remplacés par la lecture de la carte, teinte lointaine du pré comprise. Paires identiques au bruit près (`sol-soir/t2-avant` contre `t2-apres2`, planches `optim88/lot7-*.png`).
- **Mesure du lot 6 (0 h 10) : aucun gain.** Leçon de « Socle ouvert » (`perf.md`) : l'herbe coûte par son volume de triangles (prépasse 1,7 ms, passe de mouvement 4,95 ms où le sommet est calculé deux fois, ombres 0,7 ms), pas par le calcul du sommet ; alléger le sommet ne se mesure pas. **Ne plus toucher au sommet de l'herbe ni des feuillages** (essai `foliage.gdshader` écrit puis retiré, non commité). Le levier est le nombre de triangles envoyés (`cover.gd`, chez `dir-jeu`).
- **Piste « variante sans `TIME` pour les tuiles lointaines » (proposée par `dir-technique`) : pas à image identique.** À 50 m un brin de 0,4 m balance de plusieurs pixels (un quart de pixel = 1 200 m) ; figer le vent se verrait. À dire au producteur si elle revient.
- **Suite, sol (2,7 + 2,5 ms par image, le shader tourne deux fois par pixel)** : mesurer par variantes dans un arbre à part (`out/perf/monde`, `scripts/perf-bench.sh`, sous le verrou) ce que pèsent le relief par parallaxe, les lectures des cinq matières en trois vues, les normales de détail sous 8 m, le grain fin sous 3 m, les traces ; n'attaquer que le plus gros. Ensuite : ombres des nuages (`cloud_sun`, trois bruits par pixel éclairé dans toutes les matières : champ fixe dans son repère, cuisable dans une fenêtre autour de la caméra) ; relief de neige cuit (`snow/snow_surface.gdshader`).
- **Banc partagé** : `perf-bench.sh` retire et repose le verrou entre deux passages ; un script qui attend le verrou peut démarrer au milieu d'une vague et fausser la mesure (arrivé à 0 h 06, parcours tué). Avec quatre fenêtres ouvertes, `tour.sh` dépasse son délai : `TOUR_TIMEOUT=2400`.

**Chantier images par seconde (décision 88), depuis 20 h le 22/12 — une session neuve repart d'ici.** Règle : même image ou mieux, pour moins cher ; `dir-technique` seule mesure (`docs/studio/perf.md` : verrou `out/studio/perf.lock`, créneaux de mesure aux minutes 00–10 et 30–40, file des lots en bas de page).
- `1b18ef6` **Lot 1, shader du sol** : matière qui ne peut pas gagner le mélange par hauteur non lue (ordre de lecture roche, mousse, galets, limon, litière ; borne prouvée) ; parallaxe à pas adaptatif (pas plus de pas que de demi-texels du mip lu) ; bruits de la bande mouillée et teinte lointaine du pré calculés seulement où ils comptent ; herbe : teinte du pré une fois par sommet. Preuve : captures à temps figé avant/après identiques au bruit près sur six vues (`sol-soir/fixe-avant` contre `fixe-1`). Inscrit dans la file, gain non mesuré.
- `774ee34` **Lot 2, roches** (`solid.gdshader`) : mousse (trois vues, touffes) lue seulement là où elle peut prendre ; coulures sautées quand `stains` vaut zéro. Identique par construction, prouvé au bruit près.
- `87ad8fe` **Lot 3, ciel cuit** : `landscape/sky_bake.gd` cuit sur la carte graphique les deux intégrales de l'atmosphère dans deux cartes 128×256, refaites quand la hauteur du soleil change ; `shaders/sky_baked.gdshaderinc` les lit (ciel, cuvette, reflet de l'eau) ; `atmosphere.gdshaderinc` reste du GLSL pur, car la cuisson des nuages (`glsl_clouds.gd`) l'inclut tel quel. Ciel identique ; le reflet de l'eau prend les 20 pas du ciel (planche `optim88/lot3-ciel.png`). **Non éprouvé au soleil bas ni de nuit** : `--hour` du banc ne change pas l'image du paysage ; à voir dans le vrai jeu (`shore/day_light.gd` écrit `sun_dir`, relu dans `_process`).
- `a1d5362` **Lot 4, herbe** (`grass.gdshader`) : une touffe hors de portée ne lit aucune carte, une touffe au-dessus de la couverture ne lit ni clairières ni emprises.
- `503acc6` **Lot 5, tuiles d'herbe triées** (`cover.gd`, `_sift`) : un fil de calcul dresse par tuile du monde la liste des touffes que le terrain peut laisser pousser ; liste complète en attendant. Herbe envoyée : -20 % de triangles par passe, image identique sur sept vues.
- Les cinq lots sont dans la file de `perf.md`, gains non mesurés. `verify-commit.sh` pas relancé depuis `70907d3`.
- **Mesures de `dir-technique` (20 h 44)** : herbe 6,1 ms (sommets, 7,4 M de triangles toutes passes), sol 4,7 ms, ombres du soleil 1,8 ms, socle non attribué 6,5 ms ; ciel, rivière, SSAO, brume : non mesurables un par un. Il manque 3,3 ms pour 60 images/s en « élevé ».
- **Comptage de l'herbe** (`out/essaim/dir-monde/optim88/count.gd`, à lancer comme un script Godot avec fenêtre ; compte, ne chronomètre pas) : avant le lot 5, 2,8 M de triangles d'herbe envoyés par passe pour 1,2 M affichés. Après : 2,15 M. Le reste du gaspillage vient des tuiles à cheval sur l'anneau de portée (tuile carrée, portée ronde : 35 à 45 % des touffes d'une famille hors de portée).
- **Essayé et retiré** : seize préfixes de densité au lieu de quatre — sans effet ici, chaque tuile contient un endroit de couverture pleine.
- **Pièges du banc** : `run_fixe.sh` n'est comparable qu'avec la **même liste de vues dans le même ordre** (le temps figé avance avec les vues) ; attendre `out/studio/perf.lock` ; l'argument `--hour` est sans effet sur l'image.
- **Fiche `methode-grands-studios.md`** : l'action n° 3 (borner chaque tuile d'herbe) est déjà faite par `cover.gd:_trim` (masquage par anneau, depuis les optimisations A) — état à corriger dans la fiche. N° 4 : disque solaire fait (lot 3), voile de neige déjà conditionnel (`snow.gd:447`). N° 7 : ciel fait ; reste le relief de neige (`snow/snow_surface.gdshader`, `relief()` cinq fois par pixel).
- **Suite, par gain attendu** : 1) herbe, tuiles à cheval sur l'anneau : découper les listes triées en quatre quarts par tuile et masquer les quarts hors de portée (ou demi-taille de tuile pour `far` et `sweep`), à juger sur le nombre d'appels de dessin ; 2) herbe, coût par sommet : cuire sécheresse et teinte du pré dans une carte (deux canaux, 2048²) au lieu de sept bruits par sommet — l'image change de moins que le bruit, paire à regarder ; 3) sol : le shader tourne deux fois par pixel (passe de profondeur avec normales), tout allègement de la normale compte double — candidats : normales de détail sous 8 m, traces ; 4) n° 6 de la fiche (surdessin des feuillages), n° 8 (doubles d'ombre du gîte et des signes du lieu), n° 9 (cache disque du terrain, avec `dir-technique`) ; 5) relief de neige cuit.

*(Chantier précédent :)*

**Second chantier du soir du 22/12 : les défauts qui cassent l'illusion — une session neuve repart d'ici.** Quatre lots commités, paires regardées par la direction, aucun agent en cours, aucune fenêtre Godot ouverte.
- `2f72342` **Versant de roche** (`terrain.gdshader`) : coulures d'eau sombres, patine par plaques, mousse des creux, bruits seuls. Gain modeste au crépuscule, à revoir en plein jour. **L'arc net de `brine-versant.png` n'est pas une tache** mais la silhouette d'une bosse du relief en segments droits (`sol-soir/tmp/arc4.png`) : il faut un terrain plus fin de près. Paires : `sol-soir/paires/versant-vivant.png`, `travers-vivant.png`.
- `b8644c2` **Front du glacier** (`features.gd`) : paroi bombée, crevassée, normales lissées, shader intégré `FRACTURED_ICE` ; ~8 700 → 17 136 triangles. Reste : aspect « cire drapée » de près, pied brunâtre, pics voisins (`_valley_side`) facettés. Paire : `glace-bleue/paire-front.png`.
- `f27639b` **Feuilles posées** (`prop.gdshader`, `litter_forms.gd`) : la litière suit le terrain sommet par sommet. Reste : feuilles plates et nettes. Paire : `sol-soir/paires/feuilles-posees.png`.
- `70907d3` **Rocher de berge de `low_streets`** (`place.gd` : `bank_boulders` ; `remains.gd`) : posé à la main, assis. Cause de la disparition : lierre et pierres partagent un générateur de hasard — à séparer. Reste : moins moussu, creux marqué autour. Paire : `sol-soir/paires/rocher-berge.png`.
- Vérification : **`VERIFY: PASS` sur `70907d3`** (`scripts/verify-commit.sh`, 19 h 44, `SMOKE: PASS`, journal `out/essaim/dir-monde/sol-soir/verify-soir-2.log` ; charge réseau à 12 clients en échec, non bloquant).
- **Rien n'est mesuré en temps d'image** (à `dir-technique`) : une quinzaine de bruits par pixel de roche nue, deux bruits 3D par pixel du glacier, 3 lectures de texture par sommet de litière.
- Pièges : `gdformat`/`gdlint` signalent des lignes longues dans `features.gd`, `remains.gd`, `place.gd`, `litter_forms.gd` (hors `verify.sh`). Bancs : `sol-soir/tmp/run.sh` (vues ajoutées : `rocher`, `rocher_pres`, option `--probe`), `glace-bleue/tmp/run.sh` (vue `front-pres`).

*(Chantier précédent :)*

**Chantier du soir du 22/12 (19 h 10 – 19 h 30) : réalisme du terrain — une session neuve repart d'ici.** Trois lots commités, images regardées par la direction, aucun agent en cours, aucune fenêtre Godot ouverte.
- `aa4d6a6` **Versants** : roche dominante dès 30°, litière/galets/limon retirés des pentes, mousse jusqu'à ~45°, bascule dessus/côté resserrée (35°–44°). Le versant de roche sombre de `brine` n'a plus de matière baveuse. Paires : `out/essaim/dir-monde/sol-soir/paires/brine-travers.png`, `brine-versant.png`.
- `920845a` **Glace** : surface blanc-gris mate, bleu seulement en épaisseur (`ice.gdshader`, agent Sonnet). Planche : `out/essaim/dir-monde/glace-bleue/paire-glace.png`.
- `f626595` **Albédos et bord d'eau** : mousse éclaircie d'après mesure (0,06 → ~0,10), bande mouillée foncée selon la porosité. Gain discret. Paires : `sol-soir/paires/mousse-albedo.png`, `bord-mouille.png`.
- **`VERIFY: PASS` sur `f626595`** (`scripts/verify-commit.sh`, 19 h 26, journal `out/essaim/dir-monde/sol-soir/verify-soir.log` ; charge réseau à 12 clients en échec, non bloquant).
- Détail et limites : `docs/monde/textures-du-terrain.md`. Aucune lecture de texture ajoutée au sol ; glace ≈ 6 lectures par pixel comme avant ; **rien n'est mesuré en temps d'image** (à `dir-technique`).
- **Restes, par ordre** : 1) berge en pente douce floue à 50 cm : prouvé que ni le relief, ni les hexagones, ni les taches n'en sont la cause (`sol-soir/tmp/c2.png`) ; c'est la définition des matières → scans 2K (fiche terrain, étape 7 ; téléchargement et `THIRD_PARTY.md` à faire). 2) Brins d'herbe et teinte lointaine du pré à recaler sur l'albédo mesuré ; neige à 0,70 au lieu de 0,85 (`SNOW_TINT`, touche tous les shaders, à essayer avec l'exposition). 3) Glace : encoche turquoise, petits blocs mouchetés, front du fond facetté. 4) Feuilles-objets qui flottent au-dessus de la berge (`brine`, vue « bord »). 5) `gdformat` voudrait reformater `matter.gd`, `features.gd`, `shelter.gd` (hors du contrôle de `verify.sh`).
- **Banc du soir** : `out/essaim/dir-monde/sol-soir/tmp/run.sh <dossier> <lieu> <vues> [--debug=a+b]` (vues : versant, travers, depart, sol50, bord, pre, rive ; modes : norelief, nohex, noblot, albedo, g09 à g72 pour mesurer un albédo contre des cartes de gris), `sheet.py` pour les planches.

*(État précédent, avant le chantier du soir :)*

**État au 22/12 au soir — une session neuve repart d'ici.** Décision 85 de Tom : le rendu photoréaliste d'abord, plancher à 30 images/s en 1080p ; son avis : « ça manque de réalisme encore sur le terrain et les textures ». **Terrain et textures sont le chantier n° 1 de demain** (plan : `docs/references/terrain-photorealiste.md`, dix étapes, la première étant de mesurer le coût GPU du sol).

**Commité et vérifié (`VERIFY: PASS` sur `e7c4835`)**
- Sol de près (`130d753`) ; étalonnage de l'image et plein jour resserré (`8502ad9`, `ed97f80`) ; moteur de traces unique (`7667fbc`) ; modèles : pierres assises, rochers ronds, dôme de glace, pied des troncs (`3a65747`) ; glace désaturée (`b769710`).
- Triangles (`3a9653d`) : « élevé » de 17,5 M à 9,6 M (mesure de `dir-technique`), cible de 8 M non atteinte de près ; clés de géométrie par profil, « ultra » garde l'origine.
- Textures, suite (`3b93de1`) ; neige, suite : névés épais à bord mouillé, gerbes rondes (`e639680`) ; herbe tramée près de l'objectif et absente des abris (`321613e`) ; glacier du fond en langue de vallée (`c57fd51`) ; argument de banc `--off=` (`e9cfcef`).

**Relief du sol de près** (`e7c4835`, `VERIFY: PASS`) : parallaxe avec occlusion derrière la clé `ground_relief` (élevé et ultra), coupable au banc par `--off=ground_relief`. Gain net sur le sol moussu (`out/essaim/dir-monde/relief/paires/low_streets-sol50.png`), modeste sur le versant de roche de `brine` ; coulures légères sur les bosses ; glissement en mouvement non vérifié ; coût estimé à 30–80 lectures de texture par pixel proche, non mesuré — à réserver à « ultra » si la mesure de `dir-technique` le demande.

**Aucun agent en cours, aucune fenêtre Godot ouverte, dossier de travail propre dans le périmètre (22/12, 18 h 52).** Le diagnostic du sol étiré (`8344b23`) est commité.

**Défauts ouverts, par ordre**
1. Sol étiré au premier plan des versants (vu par Tom) : cause prouvée = vue rasante d'une surface plate (`out/essaim/dir-monde/etire/preuve-rasance.png`), pas la projection. Réponse : relief vrai (parallaxe, puis grille déplacée, puis débris en petits maillages).
2. Temps d'image en « élevé » : 52–54 ms relevés à 18 h 30 sous charge, contre 24,7 ms à 13 h 50 ; charge ou régression non tranché, remesure de `dir-technique` à 20 h. Suspects : parallaxe des traces (`trace_relief`), lectures ajoutées sur pierres et pentes (`3b93de1`), ombres de contact et passe d'image (`8502ad9`).
3. Rocher moussu du premier plan de `low_streets` disparu depuis le lot modèles : cause non diagnostiquée (les blocs refusés sont désormais assis, mais celui-là manque encore).
4. Glacier encore facetté, flancs anguleux ; feuilles mortes « papier » ; pas faibles sur les galets ; herbe enneigée uniforme (`grass.gdshader`, ligne `snowy`) ; névés qui ne se creusent pas sous les pas et sans clé de profil ; pied des brins effacés visible près de l'objectif ; gerbes peu lisibles.
5. Pas commencé : abri de ruines (fiche `docs/references/ruines-abri.md`), lot « Donne » (places candidates, météo par graine, spec 012), lieu de sable et lieu de cendre à montrer, vues d'arrivée des sites, W3 à W6, contrôle de la légende de l'ouverture, relecture de `docs/ESSAIS.md`.
6. Vu hors périmètre : un long trait noir dans le ciel sur les captures de 18 h (`out/essaim/dir-monde/neige2/paires/gerbe.png`), cause non cherchée.

**Attendu d'une autre direction** : `dir-jeu` — inscription des corps dans `shore/shore_stage.gd` (`land.trail.add_body`, `matter_at`), annoncée, non confirmée. `dir-technique` — mesure de 20 h et marge restante sous 33,3 ms.

**Façon de travailler retenue** : agents sans git, la direction commite après avoir regardé les images ; avant chaque commit, chercher les appels vers des fichiers encore modifiés ailleurs (casse de 14 h 28) ; règle 11 : une note au producteur par lot, huit lignes au plus ; deux agents Sonnet au plus. Images à montrer à Tom : `modeles/planche-modeles.png`, `traces/planche-traces.png`, `image/planche-jour-6.png`, `neige2/paires/plaques-pres.png`, `glaciers/paire-glacier.png`, `herbe/paire-pre.png` (sous `out/essaim/dir-monde/`).

### Points de raccord (règle 10) : 16 h 00, 18 h 00, intégration 19 h 30
À chaque point : lot en cours terminé et commité, rien de nouveau lancé avant d'avoir écrit ici et envoyé au producteur quatre listes (livré ; livré mais pas branché par une autre direction ; attendu d'une autre ; oublis possibles, en relisant `docs/ESSAIS.md`). Recherche en ligne (règle 9) : un agent de recherche avant chaque tâche ; étude en cours pour le lot triangles (`docs/references/reduire-les-triangles.md`).

### Défauts vus en jeu par le producteur (22/12, 14 h)
- Gros rocher moussu qui flotte sur une pente (`out/essaim/dir-jeu-retouches/rive/22-rive-besoins.png`) : priorité du lot modèles.
- Texture du sol étirée au premier plan sur une pente (même image) : `terrain.gdshader`, à reprendre après le moteur de traces (lot T, suite).
- Glaciers du fond en blocs bleus à motif répété, plaques de neige en taches plates aux bords déchiquetés (`out/studio/tour-1355/07-boire.png`) : glaciers au lot modèles, plaques de neige au moteur de traces ou à M2.
- Légende de l'ouverture : contrôle du style à faire.

### Lot « modèles » (retour de Tom : objets « buggés, clippés »)
Pose correcte sur le relief (hauteur sous l'emprise, enfoncement, inclinaison), plus de traversées (distances minimales, rien dans l'abri), formes moins anguleuses, puis première famille de rochers et galets fabriqués par calcul dans Blender (GLB, moins de 3 000 triangles), gardée seulement si elle est nettement meilleure à l'image.

Images jugées au départ :
- `out/essaim/vague-10/sites/planche-sites.png` : les dix vues d'arrivée (2ᵉ colonne) sont le même lac, même cadrage, même soleil ; seule la teinte du sol change. Les rives (3ᵉ colonne) se distinguent bien. Abri de glace (Mare de Fonte) : bleu saturé, lisse, fait jouet. Sel du Lagon Blanc : éclats trop nets, posés sur l'herbe.
- `out/essaim/vague-10/neige/planche-neige.png` : sillons et pas convaincants ; neige projetée en gros carrés blancs ; herbe enneigée d'un blanc uniforme, sans brins qui dépassent ni variation ; fond des mares en taches sombres répétées ; image d'ensemble molle (3D calculée à 67 %).

## Maintenant (lots W et T d'abord, puis M1 à M3 ; trois agents au plus, périmètres disjoints)

### Lot W : l'effet « waouh » (demande de Tom, à côté du lot T)
Étude : [docs/references/effet-waouh.md](../references/effet-waouh.md). Classé par effet sur effort. Chaque effet coûteux derrière le niveau de qualité (`dir-technique`).
1. **W1, le ciel de nuit dans l'eau** : lune, étoiles, voie lactée, aurore et nuages dans le reflet (fonction de ciel commune au ciel et à l'eau, `sky.gdshader:19-74` → `water.gdshader:150`) ; **chemin de lune** et étincelles ; même terme pour le soleil, ce qui règle la traînée blanche. 3 h.
2. **W2, ancrage, lointain et image** : ombres de contact et occlusion de la 4.8, lointain fondu dans le ciel, exposition automatique bornée, étalonnage par heure, grain et vignettage discrets (`landscape_proof.gd`). 2 h.
3. **W3, la nuit vivante** : lucioles (`fauna.gdshader`), lueur de plancton au passage du nageur (`trail.gd`, `water.gdshader`), phases de la lune. 3 h.
4. **W4, rafales visibles** dans l'herbe, les feuilles et sur l'eau (`wind.gdshaderinc`) ; **ombres des nuages vraies** (`cloud_light.gdshaderinc`). 3 h.
5. **W5, nuages qui vivent** : le calcul en volume de `glsl_clouds.gd` relancé par tranches sur une soixantaine d'images, fondu d'une carte à l'autre ; une seule carte pour le ciel, le reflet et les ombres. 1 jour, agent Opus.
6. **W6** : rayons et brume du matin, graines et insectes, rosée, berge mouillée, caustiques selon le soleil. 4 h.
- **Fini quand** : une planche nuit (eau qui reflète lune, étoiles, aurore ; chemin de lune ; lucioles ; sillage lumineux) et une planche jour (aube brumeuse, heure dorée, midi venteux, après la pluie), jugées une fois.
- **Fichiers partagés avec T et M2** : `water.gdshader` (W1, W3 ; M2 n'y passe qu'après W1), `terrain.gdshader` reste au lot T. Ordre de départ au feu vert : T (étapes 1 à 3), W1, W2 en parallèle.

### Lot T : textures (critique principale de Tom, en tête)
Étude : [docs/references/textures.md](../references/textures.md). Classé par gain sur effort. Fichiers : `landscape/shaders/terrain.gdshader`, `solid.gdshader`, `glsl_textures.gd`, `matter.gd`.
1. **Correctifs** : tourner les normales du second échantillon (`terrain.gdshader:50-51`), relief à 1,0 (`:127`), raccord de la roche sur les pentes (`:101-103`). Effort : 1 h.
2. **Mélange par hauteur** entre les deux échelles et entre les trois axes des roches ; second échantillon départagé par un bruit au lieu du 30/70 fixe. 2 h.
3. **Pavage par hexagones** (Mikkelsen, MIT, à noter dans `THIRD_PARTY.md`) dans `sample_flat`. 3 h.
4. **Variation large** (teinte, clarté, rugosité) sur sol et roches ; **normales de détail** de près pour toutes les tailles. 2 h.
5. **Matières complètes** (hauteur, occlusion, rugosité) pour sel, glace, neige, mousse, rouille ; matières CC0 pour sable, vase, cendre, boue. 3 h.
6. **Parallaxe** sur roche et galets sous 6 m, à juger sur image et mesure. 3 h.
- **Fini quand** : paires avant/après au ras du sol, à hauteur de créature et en vol, où l'on ne retrouve plus la tuile ; `juge` une fois.
- **Agent** : `render-dev` (Sonnet), seul sur `terrain.gdshader` : M1 n'y touche qu'après les étapes 1 à 3.

### Lot M1 : un seul moteur de traces, pour tous les sols et tous les corps
- **But** : la carte de `snow/snow_map.gd` (capsules, pattes, souffles, 1024², fenêtre repliée) devient le moteur unique. Chaque matière la lit à sa façon : neige (creux profond, bourrelet), boue et vase (creux qui garde l'eau, bords luisants), sable (creux net qui s'éboule), mousse (tassée, qui se relève lentement), herbe couchée, cendre (creux clair sur fond sombre, bouffée).
- **Fichiers** : `snow/snow_map.gd`, `snow/snow.gd`, `landscape/trail.gd` (ne garde que les ondes de l'eau), `landscape/shaders/terrain.gdshader` (`soft` par sol, lignes 83-88 et 188), `landscape/matter.gd`. `weather/tracks.gd` archivé (prototype remplacé).
- **Tous les corps** : une liste de corps inscrits (groupe ou registre) remplace les `[player, hunter]` écrits à la main. Le côté `godot/shore/**` est à `dir-jeu` : demande ci-dessous.
- **Optimisations du même fichier, faites dans la foulée** (accord `dir-technique`) : carte non calculée sans rien à tracer (paysage n° 2), ombre de la nappe coupée (n° 1), voile de neige posé seulement s'il y a une charge (rendu n° 5).
- **Fini quand** : une planche de six sols (neige, boue, sable, mousse, cendre, vase) avec les traces du joueur et de la chasseuse, lisibles et différentes, sans erreur au log.
- **Agent** : `render-dev` (Opus : moteur partagé, délicat).

### Lot M2 : défauts d'image de la neige, de la pluie et de l'eau
- Neige projetée en gros flocons carrés → grains fins, ronds, tailles variées, poudre qui retombe (`snow/spray.gd`, `spray.gdshader`).
- Herbe enneigée uniforme → brins qui percent, neige en paquets sur les touffes, variation de teinte et d'ombre (`snow/coat.gdshader`, `snow_surface.gdshader`, part neige de `landscape/shaders/` de l'herbe).
- Traits de pluie épais et blancs → fins, gris translucides, étirés par la vitesse, estompés au loin (`weather/renderer.gd`, `weather/shaders/`).
- Fond des mares en taches sombres répétées → fond continu (galets, limon, dégradé de profondeur) (`landscape/shaders/water.gdshader` et le fond du terrain sous l'eau).
- **Références** : `/reference` avant (pluie photographiée, poudreuse projetée, herbe sous la neige, fond de mare).
- Traînée blanche très vive sur l'eau (`out/essaim/vague-10/rive/tour2/0day2.png`) : reflet du soleil resté à pleine force sous ciel couvert et pluie → l'atténuer par la couverture nuageuse et la pluie (`water.gdshader`). Même image : arbres pixelisés dans la brume (voir « Netteté »).
- **Fini quand** : cinq paires avant/après, jugées une fois par le `juge`.
- **Agent** : `render-dev` (Sonnet). Disjoint de M1 : M2 ne touche ni `snow_map.gd`, ni `snow.gd`, ni `terrain.gdshader`, ni `trail.gd`.

### Lot M3 : sites — arrivées distinctes, abri de glace, sel
- Vues d'arrivée trop semblables → par site : cadrage, heure et hauteur du soleil, ciel, relief du rivage et élément-signature visible de loin (cheminées, arbres noyés, nappe irisée, glace, fosse rouge) (`globe/**`, `landscape/place.gd`, `landscape/features.gd`).
- Abri de glace qui fait jouet → glace sale et translucide, givre, neige tassée dessus, fissures, moins de bleu (`landscape/shelter.gd`).
- Cristaux de sel trop nets → croûte irrégulière, bords fondus dans le sol, polygones de dessiccation, éclat discret (`landscape/features.gd`, `matter.gd` côté sel seulement, en accord avec M1 : M1 passe d'abord sur `matter.gd`, sinon M3 n'y touche pas).
- **Fini quand** : nouvelle planche des dix sites où l'on reconnaît chaque arrivée sans lire le nom.
- **Agent** : `render-dev` (Sonnet).

## Chaque partie différente : ce que le monde peut tirer de la graine

Pour la spec du tirage par partie (`dir-jeu`). Le directeur (`weather/director.gd:51`, `setup(seed_value, …)`) tire déjà tout d'un seul générateur ; il suffit que la graine vienne de la partie. À porter en Rust à terme (spec 006).

| Tiré de la graine | Déjà là | À ajouter |
|---|---|---|
| Suite des temps (table par site et saison, `climate.gd`), direction du vent | oui | — |
| Foudre : instants, distance, direction | oui | — |
| Événements rares : aurore, étoile filante, pluie d'étoiles, météorite, halo, arc-en-ciel (`:210-230`) | oui | — |
| Jour de l'année et heure d'arrivée | paramètres fixes (jour 100, 16 h) | tirés : saison, longueur du jour, lune |
| « Temps fort » de la partie | non | un événement marquant garanti par partie, tiré parmi : orage sur la première nuit, crue, première neige, brume épaisse, gel de la mare, canicule et étiage, aurore |
| Position du gîte, des plantes, du lieu caché, congères, niveau de l'eau | fixes par site | petites variantes par graine, le relief restant le même |
| Chute de météorite, arbre foudroyé, branche tombée | météorite seule | traces durables au sol, visibles le lendemain |

Règle proposée : la graine de la partie donne une graine météo, une graine d'événements et une graine de semis, séparées, pour qu'un changement de l'une ne décale pas les autres.

## Ensuite

1. **Netteté de l'image** : le profil par défaut « eleve » calcule la 3D à 67 % (FSR 2) puis agrandit (`landscape/landscape_proof.gd:27-32`, `:181-183`). Proposition à `dir-technique` : passer « eleve » à 0,77 ou 1,0 avec TAA, en payant par les optimisations rapides (PCSS, GI en demi-résolution, radiance 128). Décision sur mesure, portée par `dir-technique`.
2. **Sillage du nageur** : onde continue dans `trail.gd` (`ripple`), appelée par le corps qui nage ou patauge ; lueur de plancton la nuit (réutilisation n° 3 et 4). Appel côté `shore_stage.gd` : `dir-jeu`.
3. **Peau mouillée** par la pluie et la nage, qui sèche : je fournis l'humidité (`wx_wetness`, immersion), `dir-creatures` la lit dans `skin.gdshader`.
4. **Éclats de boue, sable, poussière, vase** par la réserve de `snow/spray.gd` ; une seule réserve de gouttes (`splash.gd` → `spray.gd`) (réutilisation n° 12 et 13).
5. **Orage** : éclairs, ciel, rideaux de pluie, lumière (spec 006).
6. **Optimisations rapides du périmètre**, avec `dir-technique` : paysage n° 3 (tuiles d'herbe), 5, 8, 10, 11, 12, 13, 14, 15 ; rendu n° 1, 3, 4, 6, 7, 8, 13 ; caches du terrain et des congères (paysage n° 6, 7, `precalcul.md`).
7. **Que le lieu change la rive** : plantes, eau, danger par site (ETAT, « cinq prochaines choses » n° 5), partie image.

## Plus tard

- **Lieu caché** de chaque site (lac rond déjà là) : le rendre désirable et lisible de loin.
- **Abysses** (`godot/abyss/**`) : reprise de l'image, lumière du vivant.
- Rivière qui emporte feuilles, écume et graines (réutilisation n° 29) ; lucioles (n° 26) ; lichen, givre et rouille par réaction-diffusion (n° 28).
- Une seule famille de bruits et d'effets météo (`weather.gdshaderinc` et `common.gdshaderinc`, n° 33) ; retrait de `contact_shadows.gd` (n° 22).
- Globe, ouverture, rendu de la cellule : rien de prévu tant que la rive n'est pas au niveau.

## Demandes aux autres

| À | Quoi | État |
|---|---|---|
| `dir-technique` | Quel niveau de qualité par défaut (échelle 3D de « eleve ») ; accord pour faire moi-même les optimisations rapides de mes fichiers, elle mesure | à envoyer au feu vert |
| `dir-jeu` | Dans `godot/shore/**` : inscrire chaque corps (joueur, chasseuse, bêtes) au moteur de traces au lieu des listes à la main (`shore_stage.gd:767`, `shore_shine.gd:36`) ; appeler le sillage depuis `_carry` (`shore_stage.gd:677`) | à envoyer au feu vert |
| `dir-creatures` | Lire une humidité de peau dans `skin.gdshader` (`:43`, `:329`) ; capsules mesurées sur la chair (`flesh.gd:18-22`) pour creuser la neige | à envoyer au feu vert |
| `dir-jeu` | Spec du tirage par partie : reprendre le tableau « Chaque partie différente » ci-dessus ; me donner la graine de partie à l'entrée de `weather/director.gd` | à envoyer |
| `dir-son` | Rien pour l'instant (plus tard : un signal « pas dans telle matière » pour les sons de pas) | — |

## Demandes reçues

- **`dir-jeu`, 23/12 — il pleut sous le toit du gîte** (gouttes et ronds au sol à l'intérieur ; `out/essaim/dir-jeu/captures-2312/11-gite.png`, `10-nuit.png`, Rues basses, orage). Demande : ni gouttes ni ronds dans un disque de 2 m autour de `den.place` (`den.gd` expose `place` et `mouth`). L'intérieur trop noir en plein jour est traité par `dir-jeu`. Non commencé. Rappel : `Shelter.build` fige 504 ms d'un bloc.

| De | Quoi | État |
|---|---|---|
| `dir-jeu` (23/12, 00 h 40) | 1) **Chargement, étape `shore.den` : 504 ms sur 533 sont dans `land.build_shelter` → `Shelter.build` (`landscape/shelter.gd`), d'un bloc** (journal `out/essaim/dir-jeu/perf/trame-avant/short.log`). Demande : en faire une coroutine par morceaux de ~15 ms (soupçons non mesurés : `_make_room`, `Kit.shell`) ; j'attendrai (`await`) dans `den.gd` et `_step_den`. 2) **Murs invisibles (retour de Tom)** : `features.clear` (`features.gd:128-134`) retire les maillages sans retirer leurs entrées de `blockers` ; et les rayons d'arrêt sont larges (ville 1,4 × taille, ruines 1,5 ×, orgues 1,9 m, chevalements dont l'intérieur paraît franchissable). Je reconstruis les cases d'obstacles après la pose du gîte côté rive ; à toi les rayons et `features.clear`, dans ta règle de collisions du décor. Détail : `out/essaim/dir-jeu/retours/diagnostic-rive.md`. | |
| `dir-technique` | **Optimisations A** (sans changement d'image) : `snow.gd` (sortie de `_process` sans neige, voile seulement si charge, congères à la première neige), `sky.gdshader` (`sun_through` sous condition), `cover.gd` (portée des tuiles d'herbe, lisières lointaines), `river.gd` (rochers par ligne), `trail.gd` (ondes sautées), `undergrowth.gd` (`generate_lods`), `globe_proof.gd` et `remains.gd` (chargements), cellule. **B** : chaque piste qui change l'image derrière une clé de `PROFILES`, valeur actuelle gardée en « ultra ». **C** : lire `VideoSettings` (`godot/bake/video.gd`) dans `set_quality`, `VideoSettings.apply(viewport)` à la place de `:181-183`, constante `OPTIONS`. **D** : GI en demi-résolution, pleine en « ultra » | accepté ; lot « optimisations A » sur les fichiers libres dès qu'une place d'agent se libère ; B, C, D après le retour de W1. **Conflit signalé** : `dir-jeu` propose une autre source (`ui/settings.gd`) ; j'attends leur accord, préférence pour `VideoSettings` |
| `dir-technique` (chargement, `docs/optimisation/chargement-rive.md`) | La rive fige l'écran de chargement (11 s mesurées, dont 4,7 s et 2,7 s chez moi). 1) `_ready` de `landscape_proof.gd` découpé en étapes : `build_steps(loader: BakeLoader)` (`godot/bake/loader.gd`, `add_step(id, label, weight, Callable)`), comportement inchangé quand la scène est lancée seule ; 2) congères à la première neige, hors du fil principal (dans le lot optimisations A en cours) ; 3) niveaux de détail des 10 formes de roche en groupe de fils (`remains.gd`) ; 4) caches disque (`godot/bake/disk_cache.gd`) : terrain par site, écoulement, hauteur de pluie, imposteurs | **lot « chargement » : à lancer dès que W1 rend `landscape_proof.gd` et que le lot modèles rend `remains.gd`** ; le plus visible pour Tom ce soir |
| `dir-jeu` (spec 012, tranche 1 écrite en Rust, `18fe128`) | **Lot « Donne »** : 1) places candidates par site et par genre (`plants0`, `plants1`, `plants2`, `mounds`, `foul`, `nests`, `springs`, `dens`), liste stable de triplets d'entiers `x, z, atteignable` (décimètres ; atteignable sans eau profonde), plus le point de départ ; planchers : cinq plantes atteignables à moins de 30 s de course du départ, un point d'eau sûr et un gîte atteignables, deux gîtes au total ; la règle rend des indices par jour, seuls ces objets se reconstruisent à l'aube. 2) météo : `weather.seed`, `warmth` (dixièmes de degré), `weights[7]` en pour cent sur les poids de `climate.gd` (ordre donné : clair, nuageux, couvert, précipitation, tempête, orage, brouillard). 3) 17 événements : rien avant que le pont les expose (P13) | à faire après le lot chargement ; format arrêté : `candidates(genre) -> PackedInt32Array` et `start() -> Vector2i` (décimètres) |
| `dir-technique` (mesure du 22/12, 13 h 49) | **Lot « triangles »** : le paysage dessine 17,5 millions de triangles par image en « élevé » (environ 1 590 appels), aucune échelle ne tient 16,7 ms (24,7 ms à 100 %, 20,1 ms à 67 %, machine chargée) ; netteté gardée à 100 %. Demande : un compte par famille (herbe, arbres, sous-bois, roches, terrain, neige ; avec et sans ombres), puis viser moins de 8 millions en « élevé » : petits objets hors des passes d'ombre, portée et découpes des ombres, densité et portée de l'herbe, dalles lointaines à 64 cases, niveaux de détail des comestibles et des arbres. Remesure à 19 h 30 | à lancer dès qu'une place se libère (après la retouche W2) ; `scripts/verify-commit.sh` vérifie l'état commité à part |
| `dir-son` | Signaux `dug(force)` et `thrown(force)` dans `snow/snow.gd` (pattes profondes ; gerbes, 0,25 s entre deux), reliés par `dir-jeu` à `snow_dig` et `snow_throw` ; plus tard une fonction « matière sous ce point » | accepté, à faire avec le lot « optimisations A » (même fichier) |
| `dir-jeu` (spec 012, « la Donne ») | 1) `candidates(site, genre)` : places candidates ordonnées et stables (plantes, mottes, mares croupies, nids, points d'eau, gîtes, ciel ouvert, couvert), choisies par indice côté Rust ; 2) météo dirigée par une « année » et une graine par jour, état poursuivi d'un jour à l'autre ; 3) mise en scène : brume épaisse, floraison, crue et étiage (plan d'eau ±0,3 m, à vérifier), carcasse échouée (corps de `dir-creatures`), éboulis (tas de blocs posé, relief inchangé) | avis rendu le 22/12, corrections portées à la spec ; ajout de `dir-jeu` : chaque candidat porte une position en entiers, arrondie au décimètre, donnée à la règle au départ ; reste à confirmer ±0,3 m en lisant le code du niveau d'eau ; code après le feu vert, derrière les lots T et M1 |

## Fait

- 22/12, vers 14 h : **`VERIFY: PASS`** sur l'état commité `f72e8d6` (`scripts/verify-commit.sh`, `SMOKE: PASS`) : couvre les lots T (1 à 3), W1, optimisations A, chargement par étapes et réglages vidéo, légendes du globe. Journal : `out/essaim/dir-monde/verify-commit-1.log`. La charge réseau à 12 clients échoue, non bloquant (multijoueur mis de côté).
- 22/12 : **chargement par étapes + réglages vidéo** (`a60e3ae`) : `build_steps(loader)` en 10 étapes, `deferred_build`, `VideoSettings` clé par clé, `OPTIONS`, `apply_video()`, clés `hex_tiling` et `sky_reflection`. Images avant/après identiques (`out/essaim/dir-monde/chargement/planche-avant-apres.png`). Plus longue image relevée 1,4 à 1,7 s (roches), les autres sous 0,85 s, machine chargée. **Reste** : couper `remains.build` (paramètre `pause`), niveaux de détail des roches en fils, caches disque — après le retour du lot modèles. **Alerte** envoyée à `dir-technique` : l'échelle 3D par défaut est passée à 1,0 (natif), coût non mesuré. Branchement dans `shore_stage.gd` envoyé à `dir-jeu`. Vérifié (voir plus haut).
- 22/12 : **optimisations A** (`2ab8392`) : congères en fil à la première neige, tuiles d'herbe masquées à plat, lisières lointaines, rochers par ligne, ondes endormies, niveaux de détail des comestibles, signaux `dug`/`thrown`. Paires identiques à l'œil (`out/essaim/dir-monde/optim/pairs/`). Rien mesuré, non vérifié par `verify.sh`. Non fait : chargement en fil du globe (à faire dans `game/game.gd`, signalé à `dir-jeu` et `dir-technique`).
- 22/12 : **W1** (`18f534d`). Vérifié (voir plus haut). Reste : reflet de lune de près, vue sous l'eau non capturée, nuit trop noire (chez `dir-jeu`).
- 22/12 : **lot T étapes 1 à 3** (`3a9b9f9`), crédit du pavage par hexagones dans `THIRD_PARTY.md`. Vérifié (voir plus haut).
- 22/12 : lecture de la charte, de l'état, de la spec 006 et des notes d'optimisation ; deux planches jugées ; tableau écrit.
- 22/12 : étude des textures (`docs/references/textures.md`), lot T en tête, tirage par graine préparé, traînée blanche ajoutée aux défauts. Recherche seule, aucun code.
- 22/12 : étude « effet waouh » (`docs/references/effet-waouh.md`), lot W en tête. Recherche seule, aucun code.

## Notes au producteur

- **22/12, W1 (ciel de nuit dans l'eau) : commité (`18f534d`), images regardées par la direction, `verify.sh` pas encore lancé.** Fait : lune, étoiles, voie lactée, aurore et nuages dans le reflet ; chemin de lune en éclats couchés ; traînée blanche sous ciel couvert disparue ; uniform `sky_reflection` (coupé en « bas »). Mon regard : l'aurore et la mare sous la lune sont les meilleures images ; près de la caméra le reflet de la lune fait encore « métal liquide » ; avec les réglages réels de la nuit, falaises et berges restent noires — cause : le SDFGI écrase la lumière ambiante de nuit, correction demandée à `dir-jeu` (`godot/shore/day_light.gd`), preuve dans `nuit/essai-nuit/`. Coût non mesuré, lourd de nuit. À montrer à Tom : `out/essaim/dir-monde/nuit/planche-nuit.png` (lignes 1, 2, 4 : avant à gauche, après à droite ; ligne 3 : mare sous la lune, et rive avec la nuit éclaircie proposée ; ligne 5 à droite : aurore avec la nuit éclaircie).

- **22/12, lot T étapes 1 à 3 : commité (`3a9b9f9`), images regardées par la direction, `verify.sh` pas encore lancé** (deux agents tiennent la fenêtre Godot ; à faire au prochain creux). Fait : normales tournées, relief à 1,0, pentes rocheuses sans couture, mélange par hauteur, pavage par hexagones (uniform `hex_tiling`, à relier au profil). Mon regard : gain net sur la pente rocheuse (fissures répétées disparues) et sur la berge (galets en relief, liseré disparu) ; vu de haut, le quadrillage a disparu ; le sol nu d'herbe rase reste un tapis vert mou, et la mousse garde un grain de tissu. Reste (étapes 4 à 6) : variation large, normales de détail, mousse à refaire, parallaxe, cailloux dispersés. À montrer à Tom : `out/essaim/dir-monde/textures/planche-avant-apres.png` (avant à gauche, après à droite).

- Rien à montrer à Tom pour l'instant.

## Relevé de ronde (`dir-technique`, décision 89)

Commits de code arrivés sans documentation dans le commit ou sans preuve `out/verif/pass-<commit>.txt` (`bash scripts/releve-commits.sh <révision>`). À régulariser par la direction ; une preuve arrive d'elle-même à la ronde suivante si HEAD passe.
- 23/12, 0 h 54 : `bbde11d` (teinte cuite de l'herbe) : vérifié, sans documentation dans le commit.
- 23/12, 0 h 54 : `6a3c5cd` (shader du sol, carte de teinte) : sans documentation ni preuve `out/verif/pass-*` à 0 h 54.
- 23/12, 2 h 37 : `1c12b8b` (cellule, lectures du joueur), vérifié, sans documentation dans le commit.
- 23/12, 2 h 37 : `e1124f4` (litière hors de la passe de mouvement), documenté, preuve en cours.

## Demande de `dir-son` (23/12) : rendre `galets` pour le son des pas

Le son de pas sur galets existe (`footstep("galets", …)`, quatre variantes). `godot/landscape/trail.gd` `matter_on` rend aujourd'hui `herbe`, `eau`, `boue`, `vase`, `pierre`, `sable` ou `mousse` : y ajouter `&"galets"` là où la matière 3 (galets) de `terrain.gdshader` domine. `shore_stage.gd` passe déjà ce nom au son : rien d'autre à brancher. Détail : `docs/son/ambiance-de-la-rive.md`.
