# La mare tirée : cellules sauvages et rivales de chaque partie

Règles : [spec 021](../specs/021-mare-tiree.md), décisions 115 et 122. Image des cellules : [cellule-image.md](cellule-image.md).

**État : règle et pont faits, affichage à faire.** Le jeu nage déjà avec les espèces et les rivales tirées, mais Godot leur donne encore les matières, les teintes et les noms de l'ancienne mare.

## Ce que ça fait

À chaque partie, la graine et le lieu donnent quatre ou cinq espèces sauvages (corps, palier, effectif, matière, nuance, caractère) et les rivales (corps, teinte, nom). Même graine, même lieu, même corps de naissance : même mare. À chaque palier du joueur, de 3 à 6, il existe toujours une proie, une menace et une concurrente.

## Où c'est

| Quoi | Où |
|---|---|
| Tirage et bornes | `crates/core_sim/src/pond.rs`, noms dans `pond/names.rs` |
| Aînées : un quart de chaque espèce de palier 2 à 6 est au palier gagné, dès le départ et au plus | `WorldConfig::elders`, `world/chronicle.rs` |
| Pont : `start_game` (clés `pond` et `born`), `pond()` | `crates/godot_bridge/src/lib.rs`, `solo.rs` |

## Lancer et regarder

- Fiches de plusieurs graines, sans image : `cargo run -p core_sim --example ponds -- <lieu> <graine> <graine>…`
- Équilibre, une minute : `cargo test --release -p godot_bridge -- --ignored --nocapture balance`
- Mare fixe, pour les preuves seulement : `start_game({"pond": "fixed"})`. Le banc `start_solo` reste sur elle.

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

- Un robot finit en deux minutes et meurt rarement : le danger pour un humain n'est pas mesuré.
- Une partie par graine et par lieu : le classement des graines est approximatif.
- Deux rivales peuvent avoir des contours proches, rien ne l'interdit.
- Changer une borne du tirage change toutes les mares : augmenter `POND_VERSION`.
