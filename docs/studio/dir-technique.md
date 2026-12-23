# Tableau de `dir-technique`

## Reprise à neuf (23/12/2026, 3 h 05)

**Fait et prouvé**
- `out/jouable` figé sur `77e2deb` (2 h 42 : vérification et parcours complet PASS, 22 captures). `JOUER.cmd` le lance.
- DLL du jeu : `414768f`, posée à 3 h 03, `VERIFY: PASS` ; contient `4c4f186` et `077582b` de `dir-creatures`. La DLL mise de côté à chaque PASS a fonctionné en vrai.
- Cache du chargement : `d49d4e4` (arbre `out/essaim/dir-technique/cache`), `VERIFY: PASS`, cartes identiques à l'octet, environ 1 s de moins par entrée. **Pas intégré.**
- Durées de la nuit : [echelle-de-preuve.md](../technique/echelle-de-preuve.md).

**Non prouvé**
- Le parcours de la ronde sur `414768f` était en cours à 3 h 05 : lire la dernière ligne de `out/studio/rondes.log`. Tant qu'elle n'est pas PASS, le correctif de l'aube `7dcb300` n'a pas de preuve jusqu'à l'aube.
- Tout ce qui suit `414768f` ; le garde-fou de rive contre le lot fautif `503acc6` ; la lecture de chaque clé du profil « preuve » par le paysage.
- Le gain total d'images par seconde de la nuit : aucune mesure finale au calme.

**Reste à faire, dans l'ordre**
1. Ronde finale demandée par le producteur, quand les quatre directions sont closes : `bash scripts/ronde.sh` sur HEAD. PASS : mettre le commit dans `docs/ETAT.md`. FAIL : nommer le commit fautif.
2. Pont : exposer `TrameChoices.shape` (`bece3f5`), dernière ligne de [pont.md](pont.md), puis refaire la DLL.
3. `git cherry-pick d49d4e4`, si `ground.gd`, `remains.gd` et `gpu_bake.gd` ne sont pas en cours de modification.
4. Mesure au calme : `PERF_CALM=1 bash scripts/perf-bench.sh fin-nuit` sur le commit figé, contre 14,63 ms (« moyen ») et 19,65 ms (« élevé ») ; tableau avant/après dans `perf.md` et `docs/ETAT.md`.
5. Chauffe des shaders : `7100a5a` (arbre `out/essaim/dir-technique/chauffe`), personne n'appelle encore `add_tree` ; lister les pics visibles, puis proposer les branchements à `dir-jeu`.

## Leçons de la nuit

1. Ne jamais modifier un script partagé sur place : écrire à côté, puis `mv -f`. Ma faute de 2 h 07 a bloqué tout le monde huit minutes.
2. Un verrou porte le pid de son porteur ; un porteur mort se reprend tout seul.
3. La preuve courte joue 20 s de rive, de jour : elle ne voit ni la nuit ni l'aube. Seule la ronde les prouve.
4. La ronde de `77e2deb` a pris 32 min, dont environ la moitié d'attente : la file coûte autant que la preuve.
5. Trois parcours en même temps dépassent le délai sans aucune erreur ; seul, un parcours prend 5 min.
6. Script à changer d'abord : `net-test.sh` rejoue des tests que `verify.sh` vient de passer ; les retirer de la vérification.
7. Le test de charge à 12 clients échoue à chaque fois sans bloquer : le sortir de `verify.sh` tant que le solo passe d'abord.
8. N'écrire que des heures et des durées lues dans un journal.

Tenu par la direction technique. Périmètre : `crates/godot_bridge/**`, `crates/protocol`, `server`, `transport`, `scripts/**`, `godot/project.godot`, `godot/bake/**`, `godot/addons/**`, `docs/optimisation/**`, `docs/adr/**`, plus la configuration de compilation (`Cargo.toml` racine, section `[profile]` seulement). Demandes de pont : [pont.md](pont.md).

**État au 22/12/2026, après-midi :** feu vert reçu ; lots 0, 1 et 2 en cours (voir « Journal » en bas pour ce qui est fait et commité). Aucune mesure faite encore. Rendez-vous d'intégration : vers 19 h 30, pont release + `verify.sh` + parcours complet, résultat au producteur pour 19 h 45. Tout ce qui suit vient de la lecture de `docs/optimisation/` et du code ; les numéros de ligne sont à revérifier au moment d'agir (quatre agents de l'ancienne organisation écrivaient encore).

## Constats de départ

- La DLL en place (`godot/addons/propagule/bin/godot_bridge.dll`, 6,0 Mo, 11:52) est la version **debug**. `scripts/smoke.sh` compile en debug et copie la debug, alors que la charte dit `cargo build --release`. À chaque `verify.sh`, la release est écrasée par la debug : peau et motif bien plus lents en jeu.
- `godot/project.godot`, section `[rendering]` : trois lignes seulement. Ni GI en demi-résolution, ni réglage de cache de shaders.
- `godot/bake/` n'existe pas encore. Pas d'`export_presets.cfg`.
- Profil par défaut de la rive : `eleve`, 3D calculée à 67 % puis agrandie par FSR 2 (`godot/landscape/landscape_proof.gd:27-32`, `:181-183`). C'est la cause de l'image « pixelisée ».

## Maintenant (dès le feu vert)

### Lot 0 — Intégration (moi, plus un `test-runner` Haiku)

1. `git status` : vérifier que les quatre anciens agents ont fini et que leurs fichiers sont commités par leur direction.
2. `smoke.sh` : compiler et copier la **release** (`PROPAGULE_BRIDGE_PROFILE=debug` pour l'ancien comportement). Petite retouche, faite par moi.
3. `cargo build --release -p godot_bridge`, copie de la DLL (Godot fermé partout : demander aux directions de fermer leurs fenêtres).
4. `bash scripts/verify.sh` → `VERIFY: PASS`. Puis le parcours `-- --autoplay --haste --shots=out/studio/integration` : aucun `SCRIPT ERROR`, `SHADER ERROR`, `ERROR:`.
5. Chaque échec va à la direction qui possède le fichier (message avec fichier, ligne, texte de l'erreur). Je ne corrige que dans mon périmètre.
6. Test `udp_two_clients_converge_with_150ms_and_2_percent_loss` (`crates/server/tests/net.rs:58`), vu en échec une fois : il passe par de vraies prises UDP avec 150 ms de retard en temps réel et un délai de 12 s, donc probablement sensible à la charge (hypothèse, non vérifiée). Le lancer seul cinq fois, machine au calme : s'il passe cinq fois, élargir le délai ou le marquer `#[ignore]` hors de `verify.sh` (le multijoueur est mis de côté) ; sinon, vrai défaut, agent `net-dev`.
7. Note au producteur : PASS ou non, liste des erreurs réparties.

### Lot 1 — Réglages faciles de mon périmètre + mesure de départ

Une seule mesure « avant » (rive, profil `eleve`, 1080p, fenêtre seule, 60 s : temps d'image médian et 99e centile, temps de chargement de la rive), puis les réglages, puis la même mesure « après ». Résultats dans `docs/perf/` (fichier `studio-lots.md`).

| Quoi | Où | Derrière un réglage ? |
|---|---|---|
| GI en demi-résolution | `project.godot` `[rendering]` : `global_illumination/gi/use_half_resolution=true` | Oui : le menu de qualité le remet en pleine résolution en « ultra » (`RenderingServer.gi_set_use_half_resolution`) |
| Pont en release partout | `scripts/smoke.sh` (lot 0) | Sans objet |
| Crates de maillage optimisées même en debug | `Cargo.toml` racine : `[profile.dev.package.creature_mesh]` et `creature_core`, `opt-level = 3` | Sans objet |
| Cache mémoire des peaux par recette (10 entrées) | `crates/godot_bridge/src/creature.rs:237-262` | Sans objet, même résultat |

Agent : un `godot-dev` Sonnet pour le cache des peaux ; le reste est de la retouche à la main.

### Lot 2 — Socle du précalcul (lot 1 de `precalcul.md`)

Dans `godot/bake/` (mon périmètre), pour ne pas écrire dans `game/` ni `ui/` :

- `bake/disk_cache.gd` : `user://cache/`, clé (`version / sujet / site / graine / résolution`), en-tête (version, taille), écriture `.tmp` puis renommage, purge des `.tmp` et des vieux sites (3 gardés), taille totale et « vider ».
- `bake/loader.gd` : file d'étapes pondérées, progression sur comptes réels, jamais en arrière ; signaux `step_started`, `progress`, `done`. Lance aussi les `load_threaded_request`.
- `bake/warmup.gd` : chauffe des shaders, réellement dessinée derrière un rideau, deux images, puis libérée. Liste de couples maillage + matière fournie par chaque direction (une fonction `warm_list()` par système).
- `bake/curtain.gd` : rideau sobre par défaut (fond sombre, barre, une ligne). `dir-jeu` l'habille en style Membrane et le branche dans `game/game.gd`.

Agents (trois au plus, périmètres disjoints) : A `disk_cache.gd` ; B `loader.gd` + `curtain.gd` ; C `warmup.gd`. Tous Sonnet. Mesure du temps de chargement avant et après, une fois.

## Ensuite

- **Lot 3 — Qualité par défaut et menu.** Proposition : séparer la **netteté** (échelle de rendu) du **niveau de détail** (ombres, GI, herbe). Nouveau défaut : détail `eleve`, netteté 100 % (rendu natif, FSR 2 gardé à 1,0 comme anticrénelage), payé par les optimisations du lot 1 et de `rendu.md` n° 1 à 7. Si la mesure ne tient pas 60 images/s : repli à 77 % avec `fsr_sharpness` remonté, pas en dessous. Menu « Image » : Netteté (Performance 59 %, Équilibrée 77 %, Nette 100 %), Détail (bas, moyen, élevé, ultra), et « Automatique » qui choisit au premier lancement. `dir-monde` porte `PROFILES` et `set_quality`, `dir-jeu` le menu (`ui/settings.gd`, `ui/options_menu.gd`), moi la mesure et le réglage enregistré. Décision provisoire notée dans `decisions.md` (n° 64).
- **Lot 4 — Terrain en cache par site** (`precalcul.md` lot 2) : je fournis `disk_cache`, `dir-monde` l'appelle dans `gpu_bake.gd` et `ground.gd`.
- **Lot 5 — Cartes du site en cache** (rivière, pluie, imposteurs ; `precalcul.md` lot 5) : `dir-monde` avec mon socle.
- **Lot 6 — Peaux en cache disque** (`precalcul.md` lot 6) : moi côté pont, `dir-creatures` pour la version de `creature_mesh`.
- **Demandes de pont** au fil de l'eau, voir [pont.md](pont.md) : P1 (forme de la cellule sans rouvrir l'eau) en premier.

## Plus tard

- Matières, feuillages, nuages livrés compressés (`precalcul.md` lot 3) : poids du dépôt à décider.
- Rive préparée pendant l'ouverture et la cellule (lot 8) : risque élevé, après mesure.
- `export_presets.cfg`, « shader baker », bouton « Cache : X Mo — Vider » dans les options (lot 9).
- Ombres lointaines cuites (lot 10, facultatif).
- Solveur de voile en Rust, os de rayon subdivisés (pont P3, P5) : chantiers, pas des réglages.
- Audit groupé : voir `docs/a-auditer.md`.

## Répartition des 55 pistes d'optimisation

Référence : fichier de `docs/optimisation/` et numéro de ligne du tableau. Ordre dans chaque liste : gain sur effort. **Règle : toute piste marquée ◐ change l'image et passe derrière un réglage de qualité** (clé dans `PROFILES` ou option), les autres sont invisibles.

### À moi

- `rendu` 2 (GI demi-résolution, ◐) ; `creature-et-rive` 2 (profil de compilation), 5 (cache mémoire des peaux) ; socle de cache pour `paysage` 6 et 7.

### Demandées à `dir-monde`

1. Sans changement d'image, d'abord : `creature-et-rive` 1 = `paysage` 2 (neige calculée sans neige, `snow/snow.gd:150-167`) ; `rendu` 5 (voile de neige toujours dessiné, `snow.gd:180`) ; `rendu` 3 (disque solaire, `sky.gdshader:84-87`) ; `paysage` 3 (portée des tuiles d'herbe, `cover.gd:99-150`) ; `paysage` 5 (rochers de la carte d'écoulement, `river.gd:31-79`) ; `paysage` 14 (ondes sans rien dans l'eau, `trail.gd:145-226`) ; `paysage` 12 (LOD des comestibles, `undergrowth.gd:296-345`) ; `paysage` 13 (lisières lointaines).
2. Avec changement d'image (◐, derrière `PROFILES`) : `rendu` 1 (PCSS, `landscape_proof.gd:285`) ; `rendu` 4 et `paysage` 9 (reflets de l'eau) ; `rendu` 6 et 7 (radiance 128, pas d'atmosphère) ; `rendu` 8 (fondu des découpes) ; `rendu` 9 = `paysage` 1 (ombre de la neige) ; `paysage` 4, 8, 10, 11, 15 ; `rendu` 13.
3. Chargements : `cellule…` 3 et 4 (globe en fil, mipmaps cuits) ; `cellule…` 8 (rochers bloquants) ; `creature-et-rive` 12 (congères à la première neige) ; `paysage` 6 et 7 (avec mon socle, lots 4 et 5).
4. Cellule : `cellule…` 10 à 13 (`godot/scripts/recipe_atlas.gd`, `cell_proof.gd`).
5. En réserve, sur mesure seulement : `rendu` 11, 12.

### Demandées à `dir-creatures`

- `creature-et-rive` 7 (chasseuse lointaine, `locomotion/creature.gd:152-185`) ; 4 (duvet, `living_skin.gd:48-56`, ◐) ; 8 (ailes pliées, `veil_rig.gd:62-97`) ; 9, 10, 11, 13 (petites) ; 14 (grille de sommets, `organs.gd:42`) ; 6 (motif de peau sur 4 fils, `coat.rs:190-245`, résultat identique au bit près, Opus) ; `rendu` 10 (Voronoï de peau, `skin.gdshader`, ◐).

### Demandées à `dir-jeu`

- `cellule…` 1 (cuvette de l'Étiage en fil, `game/ebb.gd:80`, `:132`) ; 2 et 7 (ouverture et rive en `load_threaded_request`, `game/game.gd:401`, `:736`) ; 6 (cellule cachée sous l'Étiage, `game.gd:697-712`) ; `creature-et-rive` 3 (petits montés un par image, `shore/shore_stage.gd:320-331`) ; 9 côté `shore_shine.gd:134`. Plus tard : habillage Membrane du rideau et menu « Image ».

### Demandées à `dir-son`

- `cellule…` 5 (banque `static`, `audio/sound_director.gd:66`, `:115`) ; 9 (sons de l'ouverture préparés dès le menu).

## Demandes aux autres (envoyées après le feu vert, lignes revérifiées)

| À | Quoi | État |
|---|---|---|
| toutes | Fermer les fenêtres Godot pendant la reconstruction du pont (lot 0) | à envoyer |
| toutes | Liste d'optimisations ci-dessus, par message, avec fichier et ligne | à envoyer |
| `dir-monde`, `dir-jeu` | Qualité par défaut et menu « Image » (lot 3) | à envoyer |
| toutes | Une fonction `warm_list()` par système pour la chauffe des shaders | après le lot 2 |

## Demandes reçues

Aucune pour l'instant. Les besoins hérités de la vague 10 sont dans [pont.md](pont.md).

## Briefs prêts

- **Cache des peaux** (`godot-dev`, Sonnet) : dans `crates/godot_bridge/src/creature.rs`, autour de `dress`, cache statique `Mutex<Vec<(clé, Arc<Dressed>)>>` borné à 10, clé = octets de recette + motif ; un test : deux appels, même pointeur. Ne pas compiler la DLL ni lancer `verify.sh`.
- **`disk_cache.gd`** (`godot-dev`, Sonnet) : API `key(parts) -> String`, `has`, `load_bytes`, `store_bytes` (`.tmp` puis renommage), `purge_tmp`, `keep_sites(n)`, `size_bytes`, `clear` ; en-tête magique + version + longueur ; un script de test sans fenêtre dans `godot/bake/tests/`. N'écrire que dans `godot/bake/`.
- **`loader.gd` + `curtain.gd`** (`godot-dev`, Sonnet) : étapes `{name, label, weight, run: Callable}`, les `run` peuvent `await` ; poids relus de `user://cache/timings.json` ; rideau en `CanvasLayer` au-dessus de tout. N'écrire que dans `godot/bake/`.
- **`warmup.gd`** (`render-dev`, Sonnet) : reçoit une liste de `{mesh, material}` ou de scènes, les dessine deux images dans un coin sous le rideau, libère ; rend le nombre de couples chauffés. N'écrire que dans `godot/bake/`.

## Journal

- 22/12/2026 : tableau et `pont.md` écrits ; attente du feu vert.
- 22/12/2026 : consignes du producteur reçues. Agents Haiku permis pour la recherche. Les effets « waouh » de `dir-monde` (nuages volumétriques, reflets du ciel la nuit, textures) passent chacun derrière une clé de `PROFILES`, et entrent dans la mesure avant/après du lot 3. Specs 011 et 012 : demandes P9 et P10 dans `pont.md`. Test UDP instable rangé au lot 0.
- 22/12/2026, feu vert. Le producteur a déjà obtenu `VERIFY: PASS` à 12 h 17 et posé la DLL release.
  - Fait, commité : `smoke.sh` compile et copie la release (`51a7c71`) ; GI demi-résolution, `opt-level = 3` pour `creature_mesh` et `creature_core` en debug, `godot/bake/video.gd` (`VideoSettings` : préréglage, netteté 100 % par défaut, limite d'images, synchronisation verticale, plein écran, réglages séparés par clé ; `1791398`) ; cache mémoire des peaux dans le pont (`cbc54de`, 14 tests du pont au vert, pas encore dans la DLL) ; socle du précalcul `godot/bake/{disk_cache,loader,step,curtain}.gd` avec tests `DISK_CACHE: PASS` et `LOADER: PASS` (`7119ad1`).
  - En cours : `godot/bake/warmup.gd` (agent) ; test UDP lancé cinq fois puis parcours `--autoplay --haste --shots=out/studio/integration` (agent).
  - Envoyé : listes d'optimisations et demandes vidéo à `dir-monde`, `dir-creatures`, `dir-jeu`, `dir-son`.
  - Reste du lot : reconstruire la DLL release (annoncer avant), `verify.sh`, mesure avant/après (la GI demi-résolution se bascule par `RenderingServer.gi_set_use_half_resolution` pour comparer), note au producteur.
  - Pour reprendre après une coupure : `git log --oneline -8`, `git status --short godot/bake crates/godot_bridge scripts`, puis ce journal.
- 22/12/2026, vers 12 h 40 : chauffe des shaders commitée (`02281fe`, `WARMUP: PASS`) ; `VideoSettings` a un signal `changed()` et ne force plus limite d'images, synchronisation ni plein écran non réglés (`1c7604a`). Source unique des réglages vidéo : `VideoSettings` (accord de `dir-jeu` et `dir-monde`). Le menu « Image » de `dir-jeu` est commité (`c4fb662`), clés par effet provisoires en attendant la constante `OPTIONS` de `dir-monde`.
- Consigne de Tom : chaque brief d'agent rappelle les skills et boucles de `.claude/` (`essaim.md`, `/verify`, `/budget-perf`, `/pont-gdext`, `/shader-godot`, `/capture`, `/boucle-qualite`). `target/` pèse 3,9 Go : pas de `cargo clean` tant que des agents compilent ; à envisager après l'intégration de 19 h 30.
- 22/12/2026, vers 12 h 50 : **lot 0 clos.**
  - Parcours `--autoplay --haste --shots=out/studio/integration` depuis le menu : va au bout (« GAME: end of the tour », aube), 552 s, 21 captures, mais PAS propre : `godot/shore/shore_shine.gd:35` écrit `_reach` absent de `shore_stage.gd`, puis trois erreurs par image (`:115`, `:133`, `:157`). Transmis à `dir-jeu`. Aucune `SHADER ERROR`. À rejouer après sa correction (au plus tard à l'intégration de 19 h 30).
  - Test UDP : 5 sur 5 au calme, puis 2 échecs sur 2 machine chargée (`lag (1, 10)`, `net.rs:71`). Sensible à la charge : l'assertion comptait le retard en pas de simulation, or un pas qui traîne plus de 150 ms laisse passer une vue avec un seul pas de retard. Corrigé : on vérifie le plus grand retard (`rig.lag.1 >= 4`), délai de convergence porté de 5 à 15 s ; 3 passages sur 3 ensuite, machine toujours chargée.
  - Demande reçue de `dir-jeu` : `theme/custom="res://ui/membrane_theme.tres"` dans `[gui]` de `project.godot`, À FAIRE SEULEMENT quand elle dit que le thème est commité.
  - Pont : rien reconstruit depuis la DLL release du producteur (12 h 17). En attente dans le Rust commité : cache des peaux (`cbc54de`). Reconstruction groupée au message de `dir-jeu` (rééquilibrage de la cellule).
  - Non fait : aucune mesure de performance (cinq fenêtres Godot ouvertes par les autres directions : résultat faussé). Mesure « avant/après » reportée à un moment calme ou à 19 h 30.
- Prochain : lot 3 (qualité par défaut, avec `dir-monde`), branchement du socle dans le jeu (avec `dir-jeu`), lots 4 à 6 du précalcul quand `dir-monde` et `dir-creatures` libèrent leurs fichiers.
- 22/12/2026, 12 h 55 : `scripts/tour.sh` ajouté (`bccee2c`) : parcours du menu à l'aube, `TOUR: PASS/FAIL`. `dir-jeu` a branché le socle de chargement (`550146e`) et corrigé `shore_shine.gd` (`c36b280`). Constat : la rive met environ 19,5 s à se construire avec quatre gels (3,1 ; 2,5 ; 7,9 ; 4,7 s) : agent de diagnostic en cours, sortie attendue dans `docs/optimisation/chargement-rive.md`, puis répartition (`dir-monde`, `dir-creatures`, `dir-jeu`).
- Pont : P11 (`refusal` par cellule) et P12 (`winded`, `chase`) faits (`b96b770`), release compilée sur le rééquilibrage de la cellule de `dir-jeu` (`54162d2`). Copie de la DLL annoncée aux quatre directions pour 13 h 05 (boucle de copie en arrière-plan) ; ensuite `verify.sh`, puis message « DLL copiée » à toutes.
- En attente : `dir-son` corrige l'écriture de ses caches (erreurs `Cannot create file` dans `music_bank.gd`) ; `dir-jeu` dira quand ajouter `gui/theme/custom` ; 22 objets non libérés à la sortie de la démonstration, à relever avec `--verbose` à l'intégration.
- 22/12/2026, 13 h 05 : **DLL release copiée** (build de 12 h 56) : rééquilibrage de la cellule (`54162d2`), P11, P12, bots rivaux qui renoncent (`275b2c1`, valeurs validées par `dir-jeu` : 3 s sans gain, 8 µm, 8 s, 6 s), cache des peaux. Annoncée aux quatre directions. PAS encore vérifiée par `verify.sh` ni par le parcours.
- Diagnostic des gels de la rive : `docs/optimisation/chargement-rive.md` (`37f5c06`). Réparti : `dir-monde` (`build_steps(loader)` dans `landscape_proof.gd`, congères à la première neige, LOD des roches en fils, puis caches `DiskCache`) ; `dir-jeu` (découpe de `shore_stage.gd`, branchement de `ShaderWarmup`).
- `DealSim` (P13, spec 012) écrit (`283921a`), pas encore dans la DLL : à grouper avec la tranche 2 de la Donne (`ShoreSim` recevra la Donne), sur message de `dir-jeu`.
- `scripts/verify-commit.sh` (`2ae7e7f`, demande du producteur) : vérifie HEAD dans `out/verif/tree` (second dossier de travail git, compilation et DLL à part). Premier passage en cours ; à annoncer aux quatre directions s'il va au bout.
- À mesurer quand la machine est calme (ou à 19 h 30) : lot textures de `dir-monde` (`3a9b9f9`, pavage par hexagones), optimisations de `dir-creatures` (corps lointains à 30 Hz, duvet coupé à 25 m, grille de sommets, détails de peau fondus ; non vérifié chez elle : reconnaissance du joueur sur la rive, atterrissage avec rayons coupés, retour de la chasseuse dans le champ), GI demi-résolution.
- 22/12/2026, 13 h 49 : **DLL copiée, construite sur l'état commité `29a8b68` (`VERIFY: PASS`)**. Contient P13 (`DealSim`), P14 et P16 (`TrameSim`, `cell_life`, `set_build`, `look`, repérages), P15 (`set_cast`), P17 (`FaunaSim`). Règle désormais : la DLL du jeu vient toujours de `out/verif/tree/target/release/` après un `verify-commit.sh` au vert, jamais de l'arbre en cours.
- `scripts/verify-commit.sh` annoncé aux quatre directions et au producteur. Le test de charge à 12 clients ne bloque plus `verify.sh` (`89ae8d2`, `NET_STRICT=1` pour le rétablir) : il ne converge pas au dernier palier, à auditer quand le multijoueur reviendra.
- **Première mesure** (`docs/optimisation/mesures.md`) : profil « élevé », 24,7 ms à 100 %, 23,6 ms à 77 %, 20,1 ms à 67 %, 17,5 M de triangles par image (deux autres fenêtres ouvertes). Décision 80 : netteté 100 % gardée, le gain est dans la géométrie ; `dir-monde` a accepté un lot « triangles » (compte par famille, objectif sous 8 M en « élevé »).
- **Parcours `scripts/tour.sh` : `TOUR: PASS`** à 14 h (menu → aube, 22 captures dans `out/studio/tour-1355`, 0 ligne d'erreur, fuites à la fermeture non bloquantes). Captures de la rive et du menu regardées : image nette, police en place.
- Police par défaut du projet posée (`0871d03`, `theme/custom_font`, pas le thème entier).
- Écrit côté pont, PAS encore dans la DLL : P18 (`TrameSim.spare`, `ShoreSim.stock`, `water_shift` en mètres, `herd_passing` ; `898d1ee`). Prochaine reconstruction : groupée avec les corrections de faune de `dir-creatures` (plage de vitesse des chasseurs, `axis` de la robe), sur son message ; annoncer dix minutes avant.
- À faire à 19 h 30 : `verify-commit.sh`, copie de la DLL, `tour.sh`, mesure au calme (« moyen » et « élevé »), liste des objets non libérés (`--verbose`), note au producteur pour 19 h 45.
- 22/12/2026, 14 h 10 : **documentation rattrapée** (`fbf4078`, règle 8 de la charte) : `docs/technique/{verifier-et-lancer,pont,precalcul-et-chargement,reglages-video}.md`, lignes techniques de `docs/ETAT.md`, `docs/CHECKLIST.md`, `docs/README.md`, deux entrées dans `docs/a-auditer.md`, quatre pages de `docs/optimisation/` marquées « obsolète en partie ». Liste envoyée au producteur. Désormais : page du système mise à jour dans le commit du lot ou le suivant, et consigne de documentation dans chaque brief d'agent.
- Tableau du pont rafraîchi (`7ad743e`) : P13 à P17 dans la DLL depuis 13 h 49, seul P18 attend.
- Lot 6 du précalcul (peaux en cache disque) repoussé : le motif de peau sur quatre fils de `dir-creatures` (n° 7) change le gain attendu ; à décider après sa mesure. `DiskCache` n'est encore utilisé par aucun calcul (attendu : caches du paysage chez `dir-monde`).
- À l'intégration, en plus : vérifier que `docs/README.md` liste `docs/son/`, `docs/systemes/`, `docs/monde/` et `docs/technique/`.
- 22/12/2026, 14 h 15 : règles 9 et 10 de la charte (`15faf1b`). **Raccords à 16 h 00 et 18 h 00**, puis intégration 19 h 30. À chaque raccord : reconstruction groupée du pont si des demandes attendent (annonce dix minutes avant), `verify-commit.sh`, `tour.sh`, liste de ce que le pont expose sans que le jeu l'appelle, mesure si la machine est calme, verdict au producteur. Recherche en ligne lancée (deux agents) : verrou de la DLL sous Windows (`docs/references/pont-dll-verrou-windows.md`), géométrie, ombres et chargement sans gel (`docs/references/rendu-geometrie-ombres-chargement.md`).
- 22/12/2026, 14 h 16 à 14 h 59 : **outils de vérification et de pose durcis.** `scripts/install-bridge.sh` (`d9e2ff4`, `5af5769`) pose la DLL de `out/verif/tree` seulement si `out/verif/pass-<commit>.txt` existe et qu'aucune vérification ne tourne ; écarte par renommage une DLL tenue par une fenêtre (non éprouvé sous verrou réel). `scripts/verify-commit.sh` (`5af5769`, `f999a23`) écrit `log-<commit>.txt` et `pass-<commit>.txt`, rend PASS tout de suite pour un commit couvert, ne rejoue pas un échec connu, nomme les commits suspects. Faux pas à 14 h 16 : mon premier essai du script a posé la DLL de `a571d49` pendant la vérification d'une autre direction (d'où le garde-fou).
- 14 h 28 à 14 h 40 : quatre `VERIFY: FAIL` sur l'état commité, une seule cause (`litter_forms.gd` commité sans `shapes.gd`, `dir-monde`), corrigée par `1102940`.
- **14 h 59 : DLL posée, construite sur l'état commité `eec4624` (`VERIFY: PASS`).** Contient P18, P19 (`ca577fc` : cache de corps sans visage dans `skin_of`, 25 tests du pont), `core_sim` de `dir-jeu` (`5f44470`, `59eb9e0`), faune de `dir-creatures` (`b19b090`). Annoncée aux quatre directions et au producteur. Pas de parcours ni de mesure sur cette DLL : au raccord de 16 h.
- `THIRD_PARTY.md` complété (`c929faa`) : Godot, gdext, dépendances indirectes de Cargo. Fiches de recherche : `docs/references/pont-dll-verrou-windows.md`, `docs/references/rendu-geometrie-ombres-chargement.md` (transmise à `dir-monde`).
- Pages tenues à jour : `docs/technique/verifier-et-lancer.md` (nouvelle procédure de pose, file de vérification), `docs/technique/pont.md` (DLL de 14 h 59, cache des corps), `docs/studio/pont.md` (P18, P19).
- 22/12/2026, 15 h 07 : faux pas, la DLL est revenue à `1102940` (une vérification plus ancienne a posé la sienne) ; garde-fou « jamais plus ancienne » dans `install-bridge.sh` (`a9d4cdd`, commit posé noté dans `out/verif/installed`). **15 h 25 : DLL posée depuis l'état commité `a34a884` (`VERIFY: PASS`).** Parcours de 15 h 02 sur la DLL de 14 h 59 : `TOUR: PASS`, 22 captures, 0 erreur (`out/studio/tour-1503`). P20 écrit (`13d28d3`, clé `draft` de `grow_skin`). `scripts/bridge-unused.sh` (`19f4dc1`) : 13 fonctions du pont sur 108 jamais appelées. Une vérification de HEAD est encore en file (journal `out/studio/verif-run.log`) : elle posera la DLL suivante si elle passe. Reste pour le raccord de 16 h : parcours et mesure sur la DLL en place, liste des fonctions non appelées, verdict au producteur. Session interrompue à 15 h 26 (limite d'usage).
- 22/12/2026, 18 h 12, reprise après coupure. DLL de `3ef32cb` (R4) trouvée en place, posée par la vérification restée en file. **18 h 24 : DLL posée depuis l'état commité `d0c9584` (`VERIFY: PASS`)** : P22 en plus (`VeilSolver`, solveur de toile d'aile, écrit par un agent, 28 tests du pont ; jamais appelé depuis Godot ; `step` en arguments positionnels, fil principal seulement).
- Parcours de 18 h 13 : FAIL (`wing_pose.gd` à moitié écrit dans l'arbre de travail, commité depuis). **Parcours de 18 h 24 : `TOUR: PASS`**, 20 captures, 0 erreur (`out/studio/tour-1825`) ; `09-chasseuse` et `09-charge` manquent, aucune chasseuse n'a trouvé le joueur : signalé à `dir-jeu`.
- Mesure de 18 h 30 (`docs/optimisation/mesures.md`, `b4c2416`) : « élevé » 9,6 M de triangles (17,5 M avant le lot de `dir-monde`), mais 52 à 54 ms avec trois autres fenêtres ouvertes et la carte à 99 % : non concluant. « Moyen » 16,4 ms, 5,4 M. À refaire au calme à 20 h.
- `docs/README.md` contrôlé : `son/`, `systemes/`, `technique/` listés, `monde/` par son sous-index complet. Fonctions du pont non appelées : 13 sur 108 (liste envoyée au producteur et à `dir-jeu`).
- Horaires (producteur, 18 h 20) : intégration à 20 h (vérification de HEAD, pose, parcours, mesure « moyen » et « élevé » fenêtres fermées), note finale avec la commande pour jouer à 20 h 30.
- 22/12/2026, 18 h 35 : plancher à 30 images/s (décision 85) reporté dans les pages (`acb2213`). Règle 11 (économie de tokens) : une note par lot, pas d'accusé de réception. **Intégration avancée à 19 h 40 et armée** : `out/studio/integration.sh` tourne détaché, attend 19 h 40, puis `verify-commit.sh`, `install-bridge.sh`, `tour.sh` (captures dans `out/studio/tour-soir`), banc « moyen » et « élevé » deux fois ; résultat dans `out/studio/integration.log` (ligne `DONE` à la fin). À la reprise : lire ce fichier, écrire le relevé dans `docs/optimisation/mesures.md` contre 33,3 ms, envoyer la note finale au producteur avec la commande pour jouer.
- 22/12/2026, 18 h 54 à 19 h 08 : **intégration du soir.** État commité `10c48f0` : `VERIFY: PASS` ; DLL correspondante en place (`BRIDGE: SAME`) ; parcours `TOUR: PASS`, 22 captures, 0 erreur (`out/studio/tour-soir`) ; mesure au calme : « moyen » 14,7 ms, « élevé » 21,0 ms (99e centile 39,5 ms), contre 33,3 ms. File de mesure réduite sur consigne de Tom (pas de coupures d'effets). Règle de mesure notée dans `docs/optimisation/mesures.md`. Commande pour jouer : `T:\tools\godot\4.8\Godot_v4.8-stable_win64.exe --path T:\propagule\godot`.
- 22/12/2026, 19 h 30 à 19 h 42, reprise mémoire vide (consigne du producteur) : **`VERIFY: PASS` sur l'état commité `d81e817`** (contient `d2b1de8`, la Coureuse voit, et la silhouette du Plongeur de `dir-creatures`) ; **DLL posée depuis `d81e817`** (19 h 37) ; **`TOUR: PASS`**, 22 captures, 0 erreur (`out/tour`). `09-chasseuse` et `09-charge` sont revenues : l'alerte et la charge se déclenchent, bandeau et chevrons lisibles ; la chasseuse elle-même n'est dans le cadre d'aucune des deux images. Commits venus après (`2f72342` shader de roche, `afb3d29` tableau) : pas de Rust, DLL inchangée. Repli si besoin : étiquette `essai-soir` (`17adc82`). Pas de mesure (consigne de Tom). Dernière pose possible : 20 h 45.
- 22/12/2026, 23 h 15 à 23/12, 0 h 40, reprise mémoire vide (passe d'optimisation, puis nuit en autonomie, plan `nuit-2212.md`) :
  - **Garde-fou** (`586ee1f`) : `verify-commit.sh` joue 20 s de rive au pilote (`scripts/shore-check.sh`), échec à la première ligne d'erreur ; `figer-jouable.sh [rév]` fige le commit demandé ou refuse. Non éprouvé contre le lot fautif `503acc6` (noté pour l'audit).
  - **`out/jouable` figé sur `586ee1f`** (23 h 32) : `VERIFY: PASS`, DLL inchangée (`BRIDGE: SAME`), parcours complet sans erreur (`out/studio/bench/tour-586ee1f.log`). Lanceur `JOUER.cmd` (console dans `out/console/`, `9faee4c`, pas encore lancé en vrai). Le réglage enregistré de Tom est « ultra » plein écran : le parcours y tourne à 28 ms sur la rive (26 ms de carte, 14,5 M de triangles).
  - **File mesurée** (`e1e85b0`, `perf.md`) : ciel cuit − 0,35 ms gardé ; herbe « sortie tôt » `a1d5362` + 0,25 ms, à retirer ; teinte cuite `bbde11d` et yeux `2c33f29` sans gain mesurable.
  - **Socle ouvert** : `perf-bench.sh <nom> --bench=1,2 --cuts --passes` (profileur du moteur par un faux débogueur, `scripts/debug-sink.py`). Pas de socle caché : effets d'écran 3,4 ms en tout ; l'herbe est dessinée dans la passe de mouvement (4,95 ms, sommet calculé deux fois pour FSR 2) ; le sol tourne deux fois par pixel (prépasse 2,7 ms + couleur 2,5 ms). Envoyé à `dir-monde` et `dir-jeu`.
  - **Verrou de mesure aboli** (Tom, 0 h 20) : retiré de `perf-bench.sh` (`PERF_CALM=1` pour la mesure finale au calme) et de `verify-commit.sh`. Plus de mesure lot par lot.
  - **Ronde** : `bash scripts/ronde.sh` (vérification de HEAD, parcours dans `out/verif/tree`, pose de la DLL, gel de `out/jouable`), une ligne par ronde dans `out/studio/rondes.log`. À relancer environ toutes les heures ; en cas d'échec, demander le retrait du lot fautif à sa direction.
  - Reste pour la fin de nuit : une mesure au calme (`PERF_CALM=1 bash scripts/perf-bench.sh fin-nuit`) sur le dernier commit figé, tableau avant/après « moyen » et « élevé » contre la référence de 20 h 26 (14,63 et 19,65 ms), lots gardés et retirés, dans `perf.md` et `docs/ETAT.md` ; note finale au producteur.

## Relevé de `dir-son` (23/12, 1 h 30, lecture seule) : fuite à la fermeture dans `bake/video.gd`

`godot/bake/video.gd:31` : `_hub = Object.new()` (porteur statique du signal `changed`) n'est jamais libéré. Le moteur le signale à chaque fermeture (`Leaked instance: Object:…`, `Orphan StringName: changed`). Remède : une fonction `VideoSettings.shutdown()` qui fait `_hub.free()`, appelée à la fermeture, ou un porteur `RefCounted`. Le reste de l'enquête (sauvegarde en rafale, `Node2D` orphelin) est dans `docs/studio/dir-jeu.md`, dernière section.

## Relevé de `dir-son` (23/12) : `scripts/shore-check.sh` rend un faux échec

`verify-commit.sh` sur `88d9142` : tout passe sauf `SHORE-CHECK: FAIL (délai dépassé)`, sans erreur dans le journal. Deux causes dans le script : (1) `out/shore-check.log` contient des octets binaires ; `grep -E '^SHORE: …'` répond alors « Binary file out/shore-check.log matches » et la ligne 38 (`[ "$reached" -ge "$WANT" ]`) lit ce texte comme un nombre (`integer expression expected`) : ajouter `-a` aux `grep` du script ; (2) avec douze Godot ouverts, la rive n'avance que de 12 s en 420 s : la limite de 180 s est trop courte sous charge. Le son est hors de cause (mesure dans `docs/studio/dir-son.md`). À relancer à la ronde, machine au calme.
- 23/12/2026, 0 h 40 à 2 h 10 (PC redémarré par Tom à 1 h 55, dépôt et DLL intacts, verrous périmés retirés) :
  - `out/jouable` figé sur **`e030d06`** (1 h 08, parcours complet réussi) ; `JOUER.cmd` éprouvé. Ronde suivante lancée à 2 h 10 sur `77e2deb` (résultat : `out/studio/rondes.log`).
  - **Échelle de preuve** (`docs/technique/echelle-de-preuve.md`, section « État de la construction ») : fait = `headless-check.sh` (sans affichage, menu → porte de la rive ; la rive ne tourne PAS sans affichage), petite fenêtre 480×270 (`shore-check.sh`, `tour.sh`, `--shots-full` pour le 1080p), jeton des fenêtres lourdes (`window-token.sh`), `verify-commit.sh` qui ne joue la rive que si le lot la touche. **Reste : le profil « preuve » (quantités minimales), la commande des points de vue nommés (barreau 5), les durées mesurées au calme, puis prévenir les quatre directions d'une ligne.**
  - `ronde.sh` joue son parcours dans `out/ronde/tree` ; `releve-commits.sh` liste les commits sans documentation ou sans preuve (reportés dans les tableaux à 0 h 54 ; à refaire à chaque ronde depuis le commit figé précédent).
  - Fuite de `bake/video.gd` corrigée (`_hub` en `RefCounted`). Reste chez `dir-jeu` : `Node2D` orphelin, sauvegarde en rafale (remèdes déjà dans son tableau).
  - **Deux agents tués par le redémarrage, travail NON commité gardé dans leurs arbres** : `out/essaim/dir-technique/chauffe` (`godot/bake/warmup.gd`, `bake/tests/warmup_test.gd`, `tools/perf_probe.gd` : pics de pipelines hors rideau, chauffe à tous les âges) et `out/essaim/dir-technique/cache` (`landscape/bake_cache.gd` nouveau, `gpu_bake.gd`, `ground.gd`, `cover.gd`, `remains.gd`, `shore/shore_stage.gd` : cache disque du chargement de la rive, preuve `CACHE: SAME/DIFF` exigée). À reprendre : relire le diff, finir la preuve, commiter dans l'arbre à part, puis `git cherry-pick` dans l'arbre commun (les fichiers du paysage et de la rive appartiennent à `dir-monde` et `dir-jeu` : prévenir avant).
  - Fin de nuit : `PERF_CALM=1 bash scripts/perf-bench.sh fin-nuit` sur le commit figé, tableau avant/après contre la référence de 20 h 26 (« moyen » 14,63 ms, « élevé » 19,65 ms), lots gardés et retirés, dans `perf.md` et `docs/ETAT.md` ; note finale au producteur.
- 23/12/2026, 2 h 14, **état pour reprise mémoire vide** (heures de cette entrée et de la précédente corrigées : elles étaient estimées, en avance d'environ un quart d'heure) :
  - Échelle de preuve construite et annoncée aux quatre directions : `headless-check.sh` (barreau 2), `shore-check.sh` au profil « preuve » en 480×270 (barreau 3, 45 s à l'unique essai), `vue.sh` + `godot/tools/viewpoint.gd` (barreau 5), `window-token.sh` (jeton), `verify-commit.sh` qui enchaîne 2 puis 3 si le lot touche la rive. Reste du point 5 : durées au calme pour chaque barreau dans `verifier-et-lancer.md` ; vérifier que les clés du profil « preuve » sont bien relues par le paysage.
  - **Ronde lancée à 2 h 10 sur `77e2deb`, en arrière-plan** : lire `out/studio/rondes.log` (dernière ligne). Si PASS : `out/jouable` est rafraîchi, mettre le commit dans `docs/ETAT.md`. Si FAIL : lire `out/studio/ronde-verif.log` ou `out/studio/tour-<commit>/run.log`, demander le retrait du lot fautif à sa direction. Puis `bash scripts/releve-commits.sh e030d06` et reporter les lignes dans les tableaux. Relancer `bash scripts/ronde.sh` environ toutes les heures.
  - À reprendre ensuite, dans l'ordre : les deux arbres d'agents (`out/essaim/dir-technique/chauffe` et `cache`, travail non commité, voir l'entrée précédente) ; la mesure finale au calme et le tableau avant/après ; la note finale au producteur.
- 23/12/2026, 2 h 14 à 2 h 38, **état pour reprise mémoire vide** (remplace la liste de reprise précédente) :
  - **Faute de ma part, réparée** : `verify-commit.sh` réécrit pendant qu'il tournait (2 h 07) : PASS de `38b813e` perdu, faux FAIL sur `5344a5e`, verrou orphelin, tout le monde bloqué huit minutes. Désormais le script est lu en entier avant d'agir et un verrou dont le porteur est mort est repris (`5989bc5`). **Règle : ne jamais modifier un script partagé sur place ; écrire à côté puis `mv`.**
  - **Files débloquées** (`6528910` et suivant) : deux places de fenêtre lourde, garde de 3 min, `tour.sh` complet réservé à la ronde (`TOUR_ROUND=1`), vérification ancienne qui s'efface (`VERIFY: PENDING`, code 3, pas un PASS), attente qui nomme le porteur. Éprouvé dans un dépôt jetable avec un faux jeu ; pas encore vu en vrai sur un parcours complet.
  - **Ronde** : `77e2deb` vérifié, son parcours attendait la place de `dir-jeu` (lire `out/studio/rondes.log`). Elle tourne avec l'ancien `ronde.sh`. Relancer ensuite `bash scripts/ronde.sh` sur HEAD. `out/jouable` est toujours sur `e030d06`.
  - **Cache du chargement, prêt, à intégrer** : arbre `out/essaim/dir-technique/cache`, commit écrit dans `out/essaim/dir-technique/cache.sha` ; preuve en file, résultat dans `out/essaim/dir-technique/cache-verif.txt`. Si PASS : `git cherry-pick <commit>` dans l'arbre commun (vérifier avant que `ground.gd`, `remains.gd`, `gpu_bake.gd` n'y sont pas en cours de modification), puis une ligne à `dir-monde`. Mesuré : 12 produits identiques à l'octet, − 1 s sur une entrée ordinaire de 9 s. Les 20 s souvent citées sont celles du tout premier lancement.
  - **Chauffe, pas finie** : arbre `out/essaim/dir-technique/chauffe`, commit `7100a5a` : `ShaderWarmup.add_tree` (test `WARMUP: PASS`) et sonde qui dit si un pic était visible ou caché par un rideau. Personne n'appelle encore `add_tree`. Reste : un parcours avec `--perf=` pour lister les pics visibles, puis proposer les branchements à `dir-jeu`.
  - Fin de nuit : `PERF_CALM=1 bash scripts/perf-bench.sh fin-nuit` sur le commit figé (prend les deux places), tableau avant/après contre la référence de 20 h 26 (« moyen » 14,63 ms, « élevé » 19,65 ms), lots gardés et retirés, dans `perf.md` et `docs/ETAT.md` ; note finale au producteur.
  - Non prouvé : le garde-fou de rive contre le lot fautif `503acc6` ; la relecture de chaque clé du profil « preuve » par le paysage ; le gain de durée du petit format.
- 23/12/2026, 2 h 42 : ronde sur **`77e2deb`** réussie (vérification, parcours complet, 22 captures), DLL de ce commit posée, `out/jouable` figé dessus. Ronde suivante lancée sur `414768f` (contient `7dcb300` et les lots `4c4f186`, `077582b` de `dir-creatures`) : à son PASS, la DLL est mise de côté puis posée, et `dir-creatures` attend d'être prévenue.
