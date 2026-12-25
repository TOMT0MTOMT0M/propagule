# La mare tirée : cellules sauvages et rivales de chaque partie

Règles : [spec 021](../specs/021-mare-tiree.md), décisions 115 et 122. Image des cellules : [cellule-image.md](cellule-image.md).

**État : règle, pont et affichage faits.** La DLL du jeu doit avoir `pond()` ; sinon Godot garde les matières, les teintes et les noms de l'ancienne mare (repli, comme le faux monde).

## Ce que ça fait

À chaque partie, la graine et le lieu donnent quatre ou cinq espèces sauvages (corps, palier, effectif, matière, nuance, caractère) et les rivales (corps, teinte, nom). Même graine, même lieu, même corps de naissance : même mare. À chaque palier du joueur, de 3 à 6, il existe toujours une proie, une menace et une concurrente.

## Ce qu'on voit

- **Sauvages** : la matière vient de `pond()`. `shade` place l'espèce dans les bornes de sa matière (`HUES`, de 0 à 2) ; ses individus varient de ± 0,15 autour (`TONE_SPREAD`).
- **Rivales** : nom et teinte de `pond()`. La teinte vue (`ink`) est `hsv(hue, 0,72 à 0,90, 0,98 à 0,84)` selon `depth` ; le pigment absorbé est son inverse, `-ln(couleur) / 1,9`.
- **Nom d'une rivale** : presque blanc, à peine teinté, contour sombre (`game/marks.gd`, `TAG_PX`).
- **Sœurs du joueur** : beige éteint, pour ne pas le confondre avec elles (`_pigment_of`, `game_world.gd`).
- **Sœur d'une rivale** : la couleur de sa lignée, ternie (`Lineages.faded`, `SISTER_FADE`), et le même anneau réduit à douze points, sans nom (`marks.gd`, `_draw_kin`). `cells()` donne la lignée dans `kin` (numéro du joueur qui l'a laissée en se divisant, 0 sinon). Une couleur garde donc un seul sens : une lignée. Le gris ardoise ne sert plus qu'avec un ancien pont.
- **Reprise et kyste** : `start_game` reçoit `born`, le corps de naissance de la lignée. La partie neuve le donne aussi.

## Où c'est

| Quoi | Où |
|---|---|
| Tirage et bornes | `crates/core_sim/src/pond.rs`, noms dans `pond/names.rs` |
| Aînées : un quart de chaque espèce de palier 2 à 6 est au palier gagné, dès le départ et au plus | `WorldConfig::elders`, `world/chronicle.rs` |
| Pont : `start_game` (clés `pond` et `born`), `pond()` | `crates/godot_bridge/src/lib.rs`, `solo.rs` |
| Image | `godot/game/game_world.gd` (`_read_pond`), `game/lineages.gd`, `scripts/cell_proof.gd` (`_matter_of`, `_tone_of`) |

## Lancer et regarder

- Fiches de plusieurs graines, sans image : `cargo run -p core_sim --example ponds -- <lieu> <graine> <graine>…`
- Équilibre, une minute : `cargo test --release -p godot_bridge -- --ignored --nocapture balance`
- Mare fixe, pour les preuves seulement : argument `--pond=fixed`, ou `start_game({"pond": "fixed"})`. Le banc `start_solo` reste sur elle.
- Planches des graines 1 et 27, notées par le `juge` puis retouchées (lieu 1, palier 4, 1080p, « élevé » ; l’image « rivale » de la graine 27 est prise en menant le joueur vers elle) : `out/essaim/dir-jeu/mare-image/planche-deux-graines.png`, `planche-graine-1.png`, `planche-graine-27.png`.

## Équilibre mesuré (25/12, robots à la place du joueur et des rivales)

Vingt graines, quatre lieux, 80 parties par mare.

| | Mare fixe | Mares tirées |
|---|---|---|
| Durée de la phase : médiane, moyenne, pire (min) | 1,8 / 1,80 / 4,0 | 1,8 / 1,88 / 5,5 |
| Repas par partie | 278 | 292 |
| Morts du joueur, en tout | 10 | 5 |
| Divisions | 3 | 3 |
| Plus longue absence d'une concurrente | 243 s | 22 s |

Graines les plus lentes : 17 (2,8 min en moyenne), 1, 11 et 3.

## Limites

- Une partie commencée avant l'affichage (25/12) reprend avec une autre mare.
- Pas encore vus de près : la géante, les rivales bleues et bleu-vert, les autres lieux.
- Un robot finit en deux minutes et meurt rarement : le danger pour un humain n'est pas mesuré.
- Une partie par graine et par lieu : le classement des graines est approximatif.
- Deux rivales peuvent avoir des contours proches, rien ne l'interdit.
- Changer une borne du tirage change toutes les mares : augmenter `POND_VERSION`.
