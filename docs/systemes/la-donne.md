# La Donne : chaque partie est tirée de sa graine

État au 22/12/2026. Commits `18fe128`, `89cc3fc`, `5f44470`. Règle : [spec 012](../specs/012-la-donne-tirage-par-partie.md). `DEAL_VERSION` = 1.

**Le branchement sur la rive (`godot/shore/shore_deal.gd`, `shore_cast.gd`, `shore_stage.gd`) est en cours, pas commité.** Cette page décrit les règles et le pont.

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

## Régler

Tables en Rust : `rules_of` (exclusions par site), poids de l'année (`Year`), nourriture (`PLANTS`, `SHARES`, `NEAR_SECONDS`) dans `deal.rs` ; heures dans `Watch::covers` (`cast.rs`) ; effets dans `omens.rs`. Tout changement de tirage impose d'incrémenter `DEAL_VERSION`.

## Vérifier

`cargo test -p core_sim` (tests dans `deal.rs` et `tests/shore.rs`).

## Limites et non vérifié

- Les planchers de nourriture sont testés sur des places fictives, pas sur les vraies places du paysage.
- Les espèces par `eco_sim` et les corps tirés ne sont pas branchés.
- Étoile filante, pluie d'étoiles, météorite, halo et arc-en-ciel n'ont aucun effet de règle.
- L'eau déplacée, les blocs, la carcasse, le troupeau et les annonces à l'écran manquent (hors règles).
- Présence de chaque appel du pont dans la DLL en place : à vérifier dans `pont.md`.
- Jamais joué. Toutes les valeurs sont provisoires.
