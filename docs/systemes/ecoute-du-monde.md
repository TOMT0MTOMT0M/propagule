# L'écoute du monde

Ce que la carte dit d'entendre en un point du monde ouvert ([spec 024](../specs/024-son-du-monde-ouvert.md), règles 1 et 2). En Rust, dans `core_sim::planet::heard` ; Godot en tire les sons.

**État (25/12/2026).** Règle et pont écrits et testés. Branchée depuis : `open_world.gd` (`_listen`) la demande deux fois par seconde et la donne à `godot/audio/ambience/open_world_sound.gd` ([monde-ouvert.md](../son/monde-ouvert.md)). Les rivières restent muettes tant qu'on ne les dessine pas (`RIVERS_SHOWN`).

## Ce qu'elle fait

`heard::around(&carte, point)` rend un `Heard`. Fonction pure, en entiers : même graine, mêmes nombres. Le bord est-ouest se passe sans couture.

- **Biomes** : douze parts en millièmes, somme exacte 1 000. Cloche de 240 m de rayon, dont les neuf dixièmes du poids tiennent dans 180 m. En mer, la carte note l'eau libre « littoral » et la banquise « glace » : elles comptent ainsi. Une côte boisée donne donc du littoral pour sa moitié d'eau.
- **Mer** : distance au trait de côte de la mer **libre** et sens vers lui, à terre comme à la nage ; rien au-delà de 900 m. La banquise est muette : contre la terre elle ne fait pas de rivage, mais son bord sur l'eau libre en est un. Un lac n'est jamais la mer.
- **Rivière** : le cours d'eau le plus fort à l'oreille (`river_force`), à moins de 300 m : distance au tracé (d'une case à la suivante), sens, débit. Un lac est muet, et la rivière se tait au bord de sa case.
- **Altitude** : grandes formes et rivage découpé, sans le détail du sol (quelques mètres d'écart).
- **Exposition au vent** (`ridge`) : hauteur du point au-dessus de la moyenne des 240 m à la ronde. 500 en plaine et au large. Graine 1, valeur médiane : 834 sur une crête, 465 sur l'ensemble des terres, 244 sur une rivière. `Fields::ridge_distance` n'est pas lue : elle compte la moindre bosse de 1,5 m pour une crête et ignore les fonds de vallée.

## Ce qui est continu, ce qui saute

Parts, altitude, exposition et distance à la mer ne font aucune marche. Peuvent sauter :

- le **sens**, quand un autre rivage ou une autre rivière l'emporte ; `sea_way` se retourne aussi au passage du trait de côte. Près de l'eau (moins de 15 m), mieux vaut un son large qu'un son placé ;
- `river_mm` et `river_flow`, ensemble, à **force égale**. Un volume tiré de la même formule ne fait pas de marche ; toute autre formule peut en faire une : `√débit × (1 − d / 300)² / (d + 12)`, `d` en mètres.

## Justesse de la distance à la mer

La côte de la carte est tracée en segments dans la grille de 48 m, à l'altitude 0. Le sol fini, lui, lit la carte jusqu'à 55 m à côté (`height/inlets.rs`) : on écoute donc du point décalé de même, en entier à moins de 100 m, puis de moins en moins jusqu'à 300 m.

Écart avec `Ground::height_mm` (graine 1, 306 points, cherché à 1,5 m près) :

| Distance vraie | Écart médian | Neuf fois sur dix sous | Pire |
|---|---|---|---|
| 0 à 10 m | 1,9 m | 4,1 m | 9,9 m |
| 10 à 40 m | 4,2 m | 11 m | 28 m |
| 40 à 100 m | 7,3 m | 19 m | 40 m |
| 100 à 300 m | 8,0 m | 24 m | 41 m |

## Depuis Godot

`WorldGround.heard(x_mm, y_mm) -> Dictionary`, vide tant que `is_ready()` est faux. `x_mm` peut dépasser un tour.

| Clé | Type | Sens |
|---|---|---|
| `biomes` | `PackedFloat32Array` de 12 | parts, somme 1, ordre de `Biome::ALL` : glace, toundra, taïga, forêt tempérée, forêt humide, prairie, maquis, savane, désert, marais, littoral, terre volcanique |
| `sea`, `river` | m | `INF` si rien à portée |
| `sea_way`, `river_way` | `Vector2` | est et sud, longueur 1 ; nul si rien, ou les pieds dessus |
| `river_flow` | nombre | débit de la carte : 220 au moins, 677 au milieu, 4 066 pour une sur dix, 22 805 au plus (graine 1) |
| `altitude` | m | négative sous la mer |
| `ridge` | 0 à 1 | 0,5 en plaine |

## Lancer

- Tests : `cargo test --release -p core_sim heard`.
- Une bonne place par milieu, avec tous les champs : `cargo run --release -p core_sim --example heard_places -- 1`. La durée d'un appel s'écrit aussi : 19 µs en médiane, 34 µs 99 fois sur 100, machine chargée (visé : 50 µs).

## Régler

Dans `heard.rs` : `AROUND_MM` (portée des biomes), `SEA_REACH_MM`, `RIVER_REACH_MM`, `LIFT_MM` (plus bas : crêtes et creux plus marqués), `BANK_MM` et `river_force` (quelle rivière l'emporte), `INLETS_HEARD`. Tout changement change l'empreinte `HEARD` de `tests/planet.rs`.

## Limites

- Le ruban ne dessine pas les rivières : leur place suit la carte, rien d'autre ne la confirme.
- Une gorge ou un escarpement (`walls()`) ne change ni l'exposition ni l'altitude : on n'y entend pas l'abri.
- Rien n'arrête le son : une crête entre l'oreille et la mer ne l'étouffe pas.
- Écart à la côte mesuré sur la graine 1 seulement, carte en version 5 (`8853f29`) ; pas remesuré depuis.
- Quand les rivières auront une ligne lissée, `river()` devra la lire : sinon l'eau s'entendra à côté de son lit.
