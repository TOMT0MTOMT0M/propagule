# 025 : le film d'ouverture sur la planète de la partie

Écrite le 25/12/2026 par `dir-technique`, qui code le lot ; l'ouverture est à `dir-monde`, qui valide la phrase. Origine : décision 120 (planète générée) et accord du producteur du 25/12. Page : [globe-et-ouverture.md](../monde/globe-et-ouverture.md).

## But

Après « Naître ici », le joueur descend sur la planète qu'il vient de faire tourner, jusqu'au lieu qu'il a choisi, sans jamais voir une autre planète. Le film garde sa durée et sa fin : l'eau, la goutte, la cellule.

**Jalon** : phase cellule, du menu à la naissance.

## Comportement attendu

1. Du début jusqu'au passage dans les nuages, l'image vient de `satellite/planet_view.gd`, avec la graine de la partie (`World.launch`, sinon `--seed=`, sinon 1).
2. La descente vise le lieu choisi, à la place que donne `PlanetMap.birthplaces()`. Le lieu caché compris.
3. Le film commence près du dernier cadrage du globe et de nuit ; le jour se lève pendant la descente, comme aujourd'hui.
4. Le passage de la planète au bord de l'eau se fait dans un banc de nuages ou de brume, entre 600 et 100 m du sol : ni coupure, ni saut de lumière, de cap ou d'horizon.
5. Au bord de l'eau, le décor garde les teintes et les formes du lieu (`place.gd`), sans carte de la Terre.
6. Le minutage ne change pas : 60 s, mêmes instants pour la goutte, l'éveil et le passage de la main. La bande son suit `time` et n'est pas touchée.
7. La planète calculée pour le globe sert au film : pas de second calcul de 8 à 17 s. Lancé seul (`--start=opening`), le film la calcule et l'attend. Même si elle ne vient jamais, le film va au bout et rend la main.
8. Le film court (déjà vu, à partir de 46 s) ne calcule ni ne garde de planète.
9. Première ligne : celle que `dir-monde` note au registre, sans date ni nom de la Terre. Les deux autres ne changent pas.
10. Après l'éveil, plus rien de la planète ne reste en mémoire.
11. Plus aucune image ni coordonnée de la vraie Terre dans `godot/opening`, `godot/globe` et `place.gd`.

## Hors périmètre

La goutte et la cellule ; la bande son ; le voyage entre lieux ; faire correspondre le rivage du film au relief exact du lieu (il en garde le type, pas la forme) ; les nuages du satellite ; toute optimisation (décision 119).

## Fichiers et agent

`render-dev`, dans `out/essaim/dir-technique/film/tree` : `godot/opening/**`, `godot/satellite/planet_view.gd`, `godot/globe/globe_proof.gd` (rendre la planète), `godot/landscape/place.gd` (coordonnées seulement, avec l'accord de `dir-monde`). Si `game.gd` doit changer, `dir-jeu` reçoit les lignes.

## Preuves de fin

| Règles | Preuve |
|---|---|
| 1 à 5 | **planche du film sur deux graines, du globe au sol du lieu choisi**, « élevé », 1080p, lieux différents ; une planche serrée du passage dans les nuages, une image toutes les 0,2 s |
| 6 à 10 | journal : instants inchangés, une seule ligne de calcul de la planète du globe à la cellule ; `headless-check.sh --start=globe` PASS |
| 11 | recherche dans tout le dépôt, puis une ronde qui passe après le retrait |
| toutes | la ronde joue le film entier, du globe à la cellule ; le `juge` voit les planches |

**Branchement** : la scène est déjà celle que lance `game.gd` après « Naître ici ».

## Choix provisoires

- Passage caché dans les nuages plutôt qu'une descente continue jusqu'à l'eau : le satellite est beau jusqu'à 200 m environ, pas au ras de l'eau.
- Le film garde la nuit au départ, même si le joueur a quitté le globe de jour : la deuxième ligne parle des lumières éteintes.
- Une fois plus rien ne les lit : `globe/planet.gdshader`, `globe/data`, `globe/tools` et `opening/data/earth.res` partent, avec les crédits ETOPO1 et Blue Marble.
