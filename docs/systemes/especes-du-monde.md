# Les espèces du monde : qui vit où, et comment elles réagissent

État au 25/12/2026 : règles écrites et testées en Rust, sur la vraie carte du monde ; **pas branchées dans le jeu** (rien ne les appelle encore). Règle : [spec 018](../specs/018-especes-du-monde.md), section 5. Corps et robes : [creatures-faune.md](creatures-faune.md).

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
- `cargo test --release -p core_sim --test fauna -- --ignored --nocapture` : le compte ci-dessous, une minute environ. Sans `--ignored`, en `--release`, deux graines seulement.

## Les garanties, comptées sur la vraie carte

Dix graines, dix lieux de naissance, soit 100 tirages (25/12/2026, carte version 4, tirage version 2).

| Garantie | Manquements |
|---|---|
| Tirage impossible, ou carte signalée `strained` | 0 |
| Plus de 40 espèces ; plus de 36, ce qui prendrait la place de notre espèce ou d'une rivale | 0 (36 partout) |
| Aire de plus de quatre provinces, en morceaux, ou hors de ce que l'espèce supporte | 0 |
| Province sous son plancher, ou sans ses niveaux (deux dessous, une ou deux égales, une dessus) | 0 sur 3 200 |
| Voisines sans espèce commune, sans excuse | 0 sur 5 600 paires |
| Voisines à moins de deux espèces d'écart | 0 |
| Trois compagnes du lieu de naissance, du cran 0 au cran 30 | 0 |

Permis, mais à savoir : 1 300 paires (23 %) ont des climats trop différents pour partager une espèce, surtout le long de l'Antarctique. Aucune province n'est une île : les 32 ont de la terre, donc toutes ont des voisines.

Le compte a révélé une faute, corrigée : quatre parties nées à La Saumure, sur dix, avaient 37 ou 38 espèces et prenaient une place gardée. Le tirage réessaie maintenant dans ce cas aussi.

## Seuils à revoir avec la planète générée

Non réglés exprès : les valeurs de la carte vont changer. Sur celle d'aujourd'hui :

- **Altitude** (`HIGH_ABOVE` = 60) : la province la plus haute est à 19. Aucune espèce sur 3 600 n'est « d'altitude », et `BEARS_HEIGHT` ne sert jamais. La moyenne sur 8 km écrase les montagnes.
- **Chaud** (`HOT_ABOVE` = 55, 24 °C) : les déserts sont à 52, la savane à 49. Seules trois provinces presque sans terre passent ; 7 % des espèces.
- **Sec** (`DRY_BELOW` = 30) : la plupart des déserts ont une eau de 31 à 38. 2 % des espèces.
- **Glace** (`ICE_BELOW` = 15) : une province de biome « glace » est à 17 et reçoit donc quatre espèces au lieu de deux.
- **Province de terre** (`land` > 0) : cinq provinces sur 32 ont 1 à 3 % de terre et demandent quand même quatre espèces.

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
- Compté sur la carte d'avant la planète générée (décision 120). Ce jour-là, une ligne change : dans `fauna::births`, `planet::birthplaces()` devient `map.birthplaces()`. Relancer ensuite le compte et la page.
- Deux provinces se touchent sur la grille, pas toujours par la terre : 21 des 56 frontières passent par la mer (graine 1), et 14 à 17 espèces sur 36 ont une aire coupée par l'eau. Le tirage n'en sait rien : `planet::Province` ne le dit pas.
- Deux lieux de naissance dans la même province ont la même faune à graine égale (Le Lagon Blanc et La Nappe Irisée aujourd'hui).
- Archipel de plus de dix îles : certaines ont moins de quatre espèces, et `strained` vaut vrai. Une carte toute en terre au climat très heurté peut aussi lever ce drapeau.
- Deux voisines au climat trop différent ne partagent aucune espèce.
- Masse tenue entre 0,6 et 614 kg : au-delà, le niveau ne se lit plus dans la masse.
- La blessure de la charge à +2, la limite « une fois par jour » de la confiance et le gîte partagé sont à l'appelant (E7a, E7b).
- « Coffre large » en altitude n'a pas de trait : laissé de côté avec `dir-creatures`.
- `traits(gap, player_g)` attend l'écart et la masse du joueur figés au dernier changement de corps de l'espèce (règle 22). Leur sauvegarde n'est pas écrite (E4 et E7a).
- Rien ne vérifie encore que deux espèces d'un même biome ont des corps bien distincts : à régler avec `dir-creatures` au lot E4, sur la faune entière.
