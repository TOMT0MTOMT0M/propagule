# 023. Des corps crédibles, et un catalogue de pièces commun

Origine : retour de Tom, 25/12/2026. Les créatures font « très irréel », certaines seulement sont crédibles ; il faut plus de diversité, et bien plus de pattes, poils, cornes, peaux, yeux et formes, dans la faune comme dans l'éditeur.

État : lot C1 lancé le 25/12. Chiffres : [mammifères](../references/anatomie-mammiferes.md), [aquatiques](../references/anatomie-aquatique.md), [pièces de surface](../references/pieces-de-surface.md). Beaucoup y sont des estimations, marquées comme telles : chaque lot regarde de vraies photos avant de s'en servir.

## But

Une créature se lit d'abord comme un animal, puis comme un animal inconnu. Le joueur façonne la sienne avec les mêmes pièces que celles que portent les espèces du monde.

## Constat (25/12, lu dans le code et sur les planches)

| Ce qu'on voit | Cause |
|---|---|
| Troncs et pattes en boules empilées | `anatomy.rs` : une forme ronde par os, trois renflements aux mêmes fractions pour toutes les bêtes, une « rotule » qui gonfle chaque articulation |
| Pattes piquées dans le corps | aucune masse ne relie le membre au tronc : ni omoplate, ni pectoral, ni fessier ; le bassin (`Girdle`) reste un tube nu |
| Avant et arrière identiques | les mêmes règles habillent l'épaule et la cuisse |
| Même pied partout | trois doigts griffus pour tous ; le gène `Foot` (à plat, sur les doigts, sur la pointe) n'est pas lu par le maillage |
| Têtes en dôme | une tête courte (`is_stubby`) n'a ni mâchoire, ni arcade, ni narine, et tous les avants actuels sont courts |
| Peu de choix pour le joueur | bouche, yeux, cinq proportions, trois queues, deux ou quatre appuis, robe. Ni corne, ni oreille, ni poil au-delà du duvet, ni matière de peau, ni pied, ni forme de tête ou de tronc, ni nageoire |

## Comportement attendu

**La chair (vaut pour le joueur et la faune)**

1. Un membre est charnu en haut et sec en bas. Son épaisseur décroît sans chapelet : aucune articulation n'est plus grosse que la chair au-dessus d'elle, sauf genou et jarret d'un membre sec.
2. L'épaule et la cuisse se fondent dans le tronc par des masses à elles (omoplate et pectoral devant, fessier et flanc derrière), différentes devant et derrière.
3. Le tronc a une section qui varie : coffre, ventre, bassin. L'encolure s'attache large et s'affine vers la tête.
4. Le pied suit le gène `Foot` et le poids : plante, coussinets et doigts, sabot, colonne.
5. Une tête a un crâne et une mâchoire selon le régime. Les avants sans tête restent possibles, mais minoritaires.
6. Les proportions suivent des familles réelles et leurs corrélations. Un trait inventé est rare, et porté par une anatomie qui l'explique.

**Le catalogue (une seule source, en Rust)**

7. Familles : cornes et bois, défenses, crêtes et piquants ; oreilles ; nez et vibrisses ; pelage ; peaux ; yeux et pupilles ; pieds et mains ; queues ; nageoires et palmes ; formes de tronc, d'encolure et de tête.
8. Une pièce est une donnée entière de la recette (genre, place, taille, forme), jamais un maillage. Même recette, même corps.
9. L'espèce tire ses pièces dans ce catalogue selon son climat, son milieu et son régime. Le joueur choisit dans le même.
10. Aucun bonus écrit à la main : une corne pèse, un pelage tient chaud, un sabot court, parce que la masse, la surface et les leviers changent. Une pièce sans effet encore calculé le dit.
11. Une combinaison impossible est refusée par la règle Rust, avec sa raison. Le corps hérité et les sauvegardes d'avant se relisent octet pour octet.
12. Le terrestre peut devenir nageur par étapes : palmures, membres raccourcis, corps lissé, nageoires (spec 018, règles 40 à 52).

## Lots, dans l'ordre (chacun se voit et se commite seul)

| Lot | Contenu | Où |
|---|---|---|
| C1 | La chair des membres, l'épaule, la croupe, l'encolure, la section du tronc | `creature_mesh/src/anatomy.rs`, `field.rs` |
| C1b | La faune sur les mêmes bases : plus de tronc en perles, coudes vers l'arrière, bassin oblique, angles avant et arrière distincts | `fauna.rs` |
| C2 | Pieds et mains : quatre formes au moins, avant et arrière ; le gène `Claws` (nombre, longueur, largeur, courbure) compte déjà dans les stats mais n'est pas dessiné | `anatomy.rs`, `shape.rs` (choix D4 de la Trame) |
| C3 | Têtes : crânes et mâchoires par régime, yeux dans leur orbite | `fronts.rs`, `anatomy.rs` |
| C3b | **Diversité (25/12, passe avant C5)** : plans de corps ni mammifère ni oiseau (six et huit pattes, segments, carapace, sans cou, rampant) ; cinq familles de museaux. Sur chaque planche de vingt, six silhouettes uniques au premier coup d'œil et trois plans de corps nouveaux au moins | `fauna/breeds.rs`, `heads.rs` |
| C4 | Format de recette des pièces (**ADR avant**) ; cornes, bois, défenses, oreilles, crêtes | `creature_core/src/part.rs`, `codec.rs`, `creature_mesh` |
| C5 | Pelages et peaux : matières franchement différentes, longueur et sens du poil | `godot/creature/**` |
| C6 | Corps fuselé d'abord, puis nageoires réglables (aujourd'hui toujours dressées, symétriques, d'une seule forme), puis la peau | `fauna.rs`, `veil.rs`, lot E9 de la spec 018 |
| C7 | Le choix dans la Trame, au fil des lots C2 à C6 | `TrameChoices` ici ; écrans et prix chez `dir-jeu` |

C1 passe avant tout : une corne posée sur des boules reste fausse.

## Hors périmètre

Écrans et prix de l'éditeur (`dir-jeu`), sons, optimisation et mesure de coût (décision 119), pièces ou noms d'un jeu existant.

## Preuves de fin

- Règles 1 à 6 : planche avant et après des mêmes graines (2312 et 7841) et des quatre corps de départ, avec la peau, dans Godot, à 3 m et à 15 m ; une marche filmée ; puis le `juge`. Cible de départ : 16 espèces sur 20 jugées crédibles.
- Règles 8, 9 et 11 : `cargo test -p creature_core -p creature_mesh`, avec relecture des anciennes recettes.
- Règle 10 : tests sur `Body` et `Capabilities`.
- Branchement : le corps du joueur change dès la DLL suivante ; les espèces avec le lot E4 de la spec 018 ; les choix avec C7.

## Choix provisoires, à valider par Tom en jeu

- L'anatomie réelle passe avant l'étrangeté : la plupart des espèces ont une vraie tête. Depuis le 22/12 tous les corps tirés étaient sans museau, pour fuir la tête de reptile. On garde ce but autrement : têtes de brouteur, de rongeur, de fouisseur, de nageur, et le museau de reptile reste rare.
- Les quatre corps de départ du joueur gardent leur plan, mais reçoivent la nouvelle chair.
- Peu de pièces très réussies par lot, plutôt que beaucoup d'un coup.
