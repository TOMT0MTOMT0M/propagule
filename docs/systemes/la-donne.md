# La Donne : chaque partie est tirée de sa graine

État au 22/12/2026. Commits `18fe128`, `89cc3fc`, `5f44470`. Règle : [spec 012](../specs/012-la-donne-tirage-par-partie.md). `DEAL_VERSION` = 1.

La rive est branchée (voir « Sur la rive »), pas encore commitée.

## Ce que ça fait

Même graine et même site : même partie. Tout est en entiers, une suite de nombres par domaine.

- Une fois par partie (`Deal::draw`) : l'année (sèche, humide, froide, douce), les chasseurs (corps, heures, patience, terrain, jour d'entrée), le paquet d'événements.
- Chaque jour (`Deal::day`) : événement du jour et du lendemain, biais de météo, indices des places de nourriture et de gîtes parmi les candidats fournis.
- La rive obéit aux chasseurs tirés si on lui donne un `Cast` (`Shore::set_cast`). Sans `Cast`, elle se comporte comme avant.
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

`godot/shore/shore_cast.gd` : les corps des chasseurs.

- Recette par `FaunaSim.hunter_body(genre, graine, pointe_min, pointe_max)`, bornes en **m/s** prises dans `ShoreSim.speed_bounds` selon le sprint du joueur. Repli : le corps fixe du genre.
- La robe varie avec la graine du corps ; la marque reste rouge-orangé (Affût, Aplomb).
- La Coureuse marche comme avant ; elle vient à l'allure de croisière quand `hunter_eager` est vrai et que son humeur est 0.
- L'Affût et l'Aplomb sont posés là où `beasts` de l'état le dit (`beast_motor.gd` remplace le marcheur), fondus à l'arrivée et au départ. La règle ne les éveille que si leur corps est prêt (`drawn_ambush`, `drawn_sky`).
- Ils sont avancés par pas de 1/90 s : sous un corps bas (hanche de 0,14 m), les ressorts de `locomotion/rig.gd` divergent sur une image longue (valeurs non finies).

La sauvegarde de la rive porte `deal` (`version`, `temper`, `welcome`, `fingerprint`). Une nuit commencée sans la Donne se finit avec toutes ses plantes. `version` et `fingerprint` sont écrits mais pas encore relus.

### Lancer une graine donnée

```
<godot> --path godot -- --start=creature --seed=23
```

Le journal donne l'année, les chasseurs, puis `SHORE: deal day N, event E (tomorrow T), K of M plants, print P`. Graine 23 aux Rues Basses : Coureuse, Affût (jour 2), Aplomb (jour 3).

## Régler

Tables en Rust : `rules_of` (exclusions par site), poids de l'année (`Year`), nourriture (`PLANTS`, `SHARES`, `NEAR_SECONDS`) dans `deal.rs` ; heures dans `Watch::covers` (`cast.rs`) ; effets dans `omens.rs`. Tout changement de tirage impose d'incrémenter `DEAL_VERSION`.

## Vérifier

`cargo test -p core_sim` (tests dans `deal.rs` et `tests/shore.rs`).

## Limites et non vérifié

- Les planchers de nourriture sont testés sur des places fictives, pas sur les vraies places du paysage.
- Les espèces par `eco_sim` ne sont pas branchées.
- Étoile filante, pluie d'étoiles, météorite, halo et arc-en-ciel n'ont aucun effet de règle.
- L'eau déplacée, les blocs, la carcasse, le troupeau et les annonces à l'écran manquent (hors règles).
- Présence de chaque appel du pont dans la DLL en place : à vérifier dans `pont.md`.
- Jamais joué. Toutes les valeurs sont provisoires.
- Les heures tirées valent pour la Coureuse aussi : si sa garde est « crépuscule » ou « nuit » (graine 11 : crépuscule), aucun chasseur n'est actif avant 210 ou 300 s au jour 1. Le retour « chasseurs absents » peut donc revenir pour ces graines.
- « Profil vierge » et l'allure ne sont pas transmis par `game/`. Sans lieu (`--start=creature`), la Donne prend les Rues Basses.
- Sur la rive : à la graine 23, 55 à 64 plantes retenues sur 346 aux jours 3 et 2. C'est bien moins qu'avant, à juger en jouant.
- Les biais de météo ne valent que pour le matin : les changements suivants suivent les poids du climat seuls.
- L'Affût ne se ramasse pas avant de bondir (l'armement de saut du squelette diverge sur lui).
- Essayé aux Rues Basses seulement. Les effets des événements côté image ne sont pas branchés.
