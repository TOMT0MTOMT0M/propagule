# La Donne : chaque partie est tirée de sa graine

État au 22/12/2026. Commits `18fe128`, `89cc3fc`, `5f44470`. Règle : [spec 012](../specs/012-la-donne-tirage-par-partie.md). `DEAL_VERSION` = 2.

La rive est branchée (voir « Sur la rive »), pas encore commitée.

## Ce que ça fait

Même graine et même site : même partie. Tout est en entiers, une suite de nombres par domaine.

- Une fois par partie (`Deal::draw`) : l'année (sèche, humide, froide, douce), les chasseurs (corps, heures, patience, terrain, jour d'entrée), le paquet d'événements.
- Chaque jour (`Deal::day`) : événement du jour et du lendemain, biais de météo, indices des places de nourriture et de gîtes parmi les candidats fournis.
- La rive obéit aux chasseurs tirés si on lui donne un `Cast` (`Shore::set_cast`). Sans `Cast`, elle se comporte comme avant.
- Un chasseur est toujours dehors, ou l'a été il y a moins de 120 s : hors de sa garde, la Coureuse fait des rondes (0 à 120 s, 210 à 270, 390 à 450, 540 à 600). Les gardes restent tirées.
- Au jour 1, la Coureuse peut chasser dès 45 s (60 s en Calme et en accueil) ; les annonces gardent leur durée.
- 17 événements. Leurs effets sur la règle : tableau de la spec 012 (« Tranche 3 »).

## Où est le code

- `crates/core_sim/src/deal.rs` : tirage ; `sites.rs` : un seul nom par lieu.
- `crates/core_sim/src/shore/cast.rs` : chasseurs sur la rive, `speed_bounds`.
- `crates/core_sim/src/shore/omens.rs` : effets des événements.
- Pont : `DealSim` (`crates/godot_bridge/src/deal.rs`), `ShoreSim.set_cast`, `water_shift`, `herd_passing` : demandes P13, P15, P18 de [pont.md](../studio/pont.md). `water_shift()` rend des mètres.

La sauvegarde n'a besoin que de la graine, la version, le site, l'allure et « profil vierge ». Le `Cast` n'est pas sauvegardé : le redonner à la reprise.

## Sur la rive

`shore_stage.gd` tire la Donne dans `_ready`, avec `state.seed`, `state.site`, `state.temper` (1 par défaut) et `state.welcome` (faux par défaut : `game/` ne les passe pas encore). Sans `DealSim` dans le pont, ou pour un site inconnu, la rive reste celle d'avant.

`godot/shore/shore_deal.gd` (aucun tirage côté Godot, seulement la traduction) :

- `pick_day` donne à `DealSim` les plantes du paysage (par sorte), le départ, l'allure de croisière et le gîte, puis rend les plantes retenues du jour. Les autres sont cachées. Seul gîte candidat : celui que `den.gd` a bâti. Ni mottes, ni mares, ni nids, ni sources ne sont fournis.
- `pick_weather` choisit le ciel du matin avec la graine et les poids de la journée. `warmth` s'ajoute à la température envoyée à la règle.
- `cast` remplit `ShoreSim.set_cast` (redonné après chaque `begin`) ; `pools` et `grounds` calculent les cachettes au bord de l'eau et les quatre terrains.
- Au crépuscule, l'événement du lendemain est annoncé au son (`announce` de l'ambiance) s'il a un son.

`godot/shore/shore_omens.gd` : ce que la journée a de particulier, dit et montré.

- `--haste` (parcours) n'abrège le jour qu'après le premier avertissement d'un chasseur, ou au bout de 100 s : forcé à 24 s, le joueur était au gîte avant la fin du répit de 45 s et ne croisait personne. `shore_grass.gd` dit où la créature froisse l'herbe haute (`brush`).

- Une phrase par événement dans le bandeau du guide, 4,5 s après l'ouverture (après la phrase d'accueil), et une au crépuscule pour le lendemain. Elle passe devant les leçons et les conseils, pas devant un danger. Affichée même guide coupé.
- Niveau de l'eau : `water_shift()` s'ajoute à la montée due au temps (`river.rise`, donc profondeur et courant, et le global `wx_river`). Les traces et la neige ne le lisent pas.
- Ciel imposé pour la journée : brume (`fog`), orage sec (`thunder` sans pluie), événements du ciel (`clear`). Ces derniers sont donnés à `night_sky.gd`, qui les montre à la nuit (aurore, étoile filante, pluie d'étoiles, météorite ; halo et arc-en-ciel : phrase seule).
- Son tenu la journée : brume, crue, floraison, carcasse, éboulis. Troupeau : phrase et son quand `herd_passing()` devient vrai, puis à son départ. Aucun corps de troupeau.
- Carcasse : `carrion_places()` choisit une place à découvert. Elle n'atteint la règle que quand `game/trame_passage.gd` prendra un cinquième argument (`apply`), et seulement avec un corps composé par la Trame. Aucun corps de carcasse.

Traces : joueur, Coureuse, Affût et petits sont inscrits au moteur de traces (`land.trail.add_body`), qui donne aussi la matière du son des pas (`matter_at`).

`godot/shore/shore_cast.gd` : les corps des chasseurs.

- Recette par `FaunaSim.hunter_body(genre, graine, pointe_min, pointe_max)`, bornes en **m/s** prises dans `ShoreSim.speed_bounds` selon le sprint du joueur. Repli : le corps fixe du genre.
- La robe est tirée par `FaunaSim.hide(graine)` (`skin_presets.dyed`) : ni l'ambre ni les ocelles du joueur. La marque rouge-orangé fixe n'existe plus que sans `hide`.
- `orphan_drive.gd` : rustine. `locomotion/body_plan.gd` ne lit qu'une chaîne par racine de membre ; la seconde paire de pattes d'une Coureuse tirée restait à l'origine du monde et étirait la peau (graine 23). Les os oubliés copient leur jumeau.
- La Coureuse marche comme avant ; elle vient à l'allure de croisière quand `hunter_eager` est vrai et que son humeur est 0.
- L'Affût et l'Aplomb sont posés là où `beasts` de l'état le dit (`beast_motor.gd` remplace le marcheur), fondus à l'arrivée et au départ. La règle ne les éveille que si leur corps est prêt (`drawn_ambush`, `drawn_sky`).
- Pendant l'annonce, l'Affût se ramasse (`motor.coil`). Plus de petits pas : les ressorts de `locomotion/rig.gd` sont stables.

La sauvegarde de la rive porte `deal` (`version`, `temper`, `welcome`, `fingerprint`). Une nuit commencée sans la Donne se finit avec toutes ses plantes. `version` et `fingerprint` sont écrits mais pas encore relus.

### Lancer une graine donnée

```
<godot> --path godot -- --start=creature --seed=23
```

Le journal donne l'année, les chasseurs, puis `SHORE: deal day N, event E (tomorrow T), K of M plants, print P`. Graine 23 aux Rues Basses : Coureuse, Affût (jour 2), Aplomb (jour 3).

## Régler

Tables en Rust : `rules_of` (exclusions par site), poids de l'année (`Year`), nourriture (`PLANTS`, `SHARES`, `NEAR_SECONDS`, `RATION`) dans `deal.rs` ; heures dans `Watch::covers`, rondes et premier répit dans `ROUNDS` et `FIRST_GRACE` (`cast.rs`) ; effets dans `omens.rs`. Tout changement de tirage impose d'incrémenter `DEAL_VERSION`.

## Vérifier

`cargo test -p core_sim` (tests dans `deal.rs` et `tests/shore.rs`).

## Limites et non vérifié

- Les planchers de nourriture sont testés sur des places fictives, pas sur les vraies places du paysage.
- Les espèces par `eco_sim` ne sont pas branchées.
- Étoile filante, pluie d'étoiles, météorite, halo et arc-en-ciel n'ont aucun effet de règle.
- Les blocs de l'éboulis, le corps de la carcasse et le troupeau manquent à l'image.
- Présence de chaque appel du pont dans la DLL en place : à vérifier dans `pont.md`.
- Jamais joué. Toutes les valeurs sont provisoires.
- « En garde » veut dire éveillé, pas forcément visible ni en chasse : dès le jour 2, le répit du matin (90 à 150 s selon le jour et l'allure) couvre presque toute la première ronde, ou toute. Avec une garde « crépuscule » ou « nuit », aux jours 2 et 3, la Coureuse se montre mais n'attaque pas avant 210 s.
- « Profil vierge » et l'allure ne sont pas transmis par `game/`. Sans lieu (`--start=creature`), la Donne prend les Rues Basses.
- Sur la rive : à la graine 23, 55 à 64 plantes retenues sur 346 aux jours 3 et 2. C'est bien moins qu'avant, à juger en jouant. Pour la faim, c'est assez : sur 200 graines et 5 jours, 42 à 107 plantes en Vive, 34 à 85 en Rude, 51 à 128 en Calme, soit au moins 6,9 journées de faim (5,5 pour le mêle-tout). La part garantie atteignable est de deux journées (dix plantes). Godot déclare toutes les plantes atteignables, même sur l'autre rive.
- Les biais de météo ne valent que pour le matin : les changements suivants suivent les poids du climat seuls.
- Essayé aux Rues Basses seulement. Vus à l'image : crue, étiage, phrase du soir. Orage sec, événements du ciel la nuit, troupeau et carcasse : pas vus.
