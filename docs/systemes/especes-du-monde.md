# Les espèces du monde : qui vit où, et comment elles réagissent

État au 25/12/2026 : règles écrites et testées en Rust, sur la planète générée ; **pas branchées dans le jeu** (rien ne les appelle encore). Règle : [spec 018](../specs/018-especes-du-monde.md), section 5. Corps et robes : [creatures-faune.md](creatures-faune.md).

## Ce que ça fait

- `Fauna::draw(graine, 32 provinces, province de naissance)`, une fois par partie : jusqu'à 40 espèces, chacune sur une à quatre provinces voisines. Même graine, même faune ; autre graine, autre faune. Rien n'est écrit à la main pour un lieu.
- `fauna::provinces(&carte)` et `fauna::births(&carte)` : la seule porte entre la carte du monde et la faune (`fauna/atlas.rs`). La première rend les 32 provinces, la seconde la province de chacun des dix lieux de naissance.
- Le climat borne les traits (masse, graisse, fourrure, extrémités, rythme, heures) ; la graine tire à l'intérieur.
- `gap_at` : l'écart au joueur, de -2 à +2, à chaque cran de celui-ci.
- `react` : ce qu'une espèce fait selon son tempérament, l'écart, la confiance et la scène (ignore, approche, menace, charge, chasse, fuit). `may_press` limite les menaces simultanées, `trust_after` tient la confiance.
- Au lieu de naissance, à tout cran : une espèce plus faible, une plus forte et dangereuse, une sociable. Lesquelles, la graine le dit.

## Voir le résultat

`cargo run --release -p core_sim --example fauna -- low_streets 1 2` écrit `out/qui-vit-ou.md` : deux parties au même lieu, qui vit là où l'on naît, chez deux voisines, puis une bête par paysage. Dans l'ordre : le lieu (`SITE_KEYS`), deux graines, et si l'on veut un autre fichier. Une carte se fait en 10 à 20 secondes.

Preuves :

- `cargo test -p core_sim --test fauna --lib` : les règles, sur 200 graines et des cartes d'essai.
- `cargo test --release -p core_sim --test fauna -- --ignored --nocapture` : le compte ci-dessous, une minute environ. Sans `--ignored`, en `--release`, deux graines seulement. Machine chargée : jusqu'à deux minutes.

## Les garanties, comptées sur la vraie carte

Dix graines, dix lieux de naissance, soit 100 tirages (25/12/2026, carte version 5, tirage version 3).

| Garantie | Manquements |
|---|---|
| Tirage impossible, ou carte signalée `strained` | 0 |
| Plus de 40 espèces ; plus de 36, ce qui prendrait la place de notre espèce ou d'une rivale | 0 (36 partout) |
| Aire de plus de quatre provinces, en morceaux, ou hors de ce que l'espèce supporte | 0 |
| Province sous son plancher, ou sans ses niveaux (deux dessous, une ou deux égales, une dessus) | 0 sur 2 870 |
| Voisines sans espèce commune, sans excuse | 0 sur 4 670 paires |
| Voisines à moins de deux espèces d'écart | 0 |
| Trois compagnes du lieu de naissance, du cran 0 au cran 30 | 0 |

Permis : 650 paires (14 %) ont des climats trop différents pour partager une espèce. Ce compte suppose encore qu'on passe à pied entre toutes les voisines : voir « La mer ».

Caractères : 35 % de craintives, 24 % de territoriales, 23 % de chasseuses, 19 % de sociables. Une province sur deux (56 %) en montre au moins trois ; 7 % n'en montrent qu'un.

## Les seuils de climat

Calés sur les 287 provinces de terre des dix planètes (0 à 100 ; °C = 0,8 × valeur − 20). Le but : chaque adaptation existe dans presque chaque partie, sans être partout.

| Paysage | Provinces | Température | Eau | Altitude |
|---|---|---|---|---|
| Glace | 54 | 0 / 12 / 23 | 29 / 62 / 97 | 0 / 4 / 19 |
| Toundra | 33 | 12 / 21 / 29 | 31 / 65 / 93 | 0 / 3 / 16 |
| Taïga | 10 | 23 / 27 / 31 | 47 / 83 / 99 | 0 / 2 / 4 |
| Forêt tempérée | 34 | 30 / 42 / 50 | 37 / 61 / 99 | 0 / 5 / 20 |
| Forêt humide | 17 | 48 / 54 / 59 | 46 / 71 / 99 | 1 / 3 / 6 |
| Prairie | 12 | 22 / 40 / 48 | 28 / 43 / 49 | 3 / 10 / 23 |
| Maquis | 1 | 43 | 45 | 7 |
| Savane | 16 | 43 / 51 / 57 | 40 / 47 / 54 | 1 / 3 / 9 |
| Désert | 51 | 35 / 48 / 54 | 12 / 33 / 59 | 2 / 4 / 24 |
| Marais | 36 | 28 / 51 / 59 | 47 / 64 / 97 | 0 / 2 / 7 |
| Bord de mer | 19 | 13 / 31 / 50 | 9 / 94 / 100 | 0 / 0 / 2 |
| Terre volcanique | 4 | 32 / 39 / 56 | 61 / 88 / 99 | 0 / 0 / 2 |

Chaque case : minimum / médiane / maximum.

| Seuil | Avant | Choisi | Provinces | Espèces | Parties où il sert |
|---|---|---|---|---|---|
| Froid (`COLD_BELOW`) | 35 | 35 | 126 (44 %) | 41 % | 100 sur 100 |
| Chaud (`HOT_ABOVE`) | 55 | 50 | 57 (20 %) | 13 % | 99 |
| Sec (`DRY_BELOW`) | 30 | 37 | 48 (17 %) | 10 % | 99 |
| Humide (`WET_ABOVE`) | 70 | 70 | 81 (28 %) | 24 % | 100 |
| Altitude (`HIGH_ABOVE`) | 60 | 7 | 50 (17 %) | 12 % | 100 |
| Glace (`ICE_BELOW`) | 15 | 19 | 63 (22 %) | deux espèces suffisent | |
| Presque pas de terre (`LEAST_LAND`) | 1 | 5 | 40 (14 %) | deux espèces suffisent | |

Le froid prend près de la moitié des provinces : c'est la carte (deux rangées sur quatre sont polaires), pas le seuil. `BEARS_HEIGHT` (50) ne sert toujours jamais : l'écart le plus grand possible est de 24. Le baisser séparerait plus de voisines, donc demanderait plus d'espèces.

## La mer

`fauna::Province::by_land` dit si l'on passe à pied chez la voisine de l'est, puis du sud. Une aire ne traverse pas une frontière de mer, et deux provinces séparées par la mer n'ont plus rien à partager. Le champ vaut vrai partout tant que `planet::Province` ne le donne pas ; l'ajout du champ à la carte arrête la compilation dans `fauna/atlas.rs`, là où il faut le brancher.

**Le plafond de 40 espèces ne tiendra plus.** Essai avec des frontières estimées sur les dix planètes (outil jetable, à refaire avec le vrai champ) :

| Frontière franchissable | Plafond 40 | Plafond 48 | Plafond 56 |
|---|---|---|---|
| Sans nager du tout | 90 tirages sur 100 signalés | 42 | 2 |
| Avec une nage de 200 m au plus, comme le joueur | 60 | 3 | 0 |

Au plafond de 40, 6 à 13 provinces par planète, en moyenne, auraient moins de quatre espèces (une seule est une île à qui moins suffit). Décidé, provisoire (décision 127) : une nage de 200 m au plus compte comme un passage à pied (la règle 4 de la spec 017), et le plafond monte à 48. Les deux arrivent ensemble, avec le vrai champ ; d'ici là, le plafond reste à 40.

## Où régler

| Quoi | Où |
|---|---|
| Seuils du froid, du chaud, du sec, de l'humide ; ce qu'une espèce supporte | `crates/core_sim/src/fauna.rs`, en tête |
| Fourchettes de masse, dérive des niveaux, danger au loin | idem |
| Part des régimes et des tempéraments | `DIET_WEIGHTS`, `manners` |
| Distances de menace, de charge, de fuite ; paliers de confiance | `fauna/react.rs` |
| Répartition sur la carte | `fauna/spread.rs` |

La porte vers la carte est dans `fauna/atlas.rs`. Tout changement de tirage ou de table augmente `FAUNA_VERSION` et refait l'empreinte figée du test.

## Limites

- Tirage provisoire : `eco_sim` remplacera la source (lot E7d), pas l'interface.
- `by_land` n'est pas encore donné par la carte : aujourd'hui, une aire peut traverser la mer.
- Les dix lieux de naissance vont encore changer de place : relancer alors le compte et la page.
- Deux lieux de naissance dans la même province ont la même faune à graine égale.
- La glace, le désert et le marais font la moitié des provinces ; le maquis n'en a qu'une sur 287. La page le montre : c'est la carte, pas la faune.
- Quatre caractères et cinq régimes seulement : d'une bête à l'autre, les mêmes phrases reviennent.
- Deux voisines au climat trop différent ne partagent aucune espèce.
- Masse tenue entre 0,6 et 2 457 kg : au-delà, le niveau ne se lit plus dans la masse. Les fourchettes suivent la règle 7 (décision 125) : 0,2 à 0,6 fois la nôtre un cran au-dessous, 2,5 à 8 fois un cran au-dessus. Aux deux bouts, valeurs provisoires : 0,05 à 0,2 et 8 à 16 (lot E5).
- La blessure de la charge à +2, la limite « une fois par jour » de la confiance et le gîte partagé sont à l'appelant (E7a, E7b).
- « Coffre large » en altitude n'a pas de trait : laissé de côté avec `dir-creatures`.
- `traits(gap, player_g)` attend l'écart et la masse du joueur figés au dernier changement de corps de l'espèce (règle 22). Leur sauvegarde n'est pas écrite (E4 et E7a).
- Rien ne vérifie encore que deux espèces d'un même biome ont des corps bien distincts : à régler avec `dir-creatures` au lot E4, sur la faune entière.
