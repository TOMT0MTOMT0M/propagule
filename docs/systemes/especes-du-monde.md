# Les espèces du monde : qui vit où, et comment elles réagissent

État au 23/12/2026 : règles écrites et testées en Rust, **pas branchées dans le jeu** (rien ne les appelle encore). Règle : [spec 018](../specs/018-especes-du-monde.md), section 5. Corps et robes : [creatures-faune.md](creatures-faune.md).

## Ce que ça fait

- `Fauna::draw(graine, 32 provinces, province de naissance)`, une fois par partie : jusqu'à 40 espèces, chacune sur une à quatre provinces voisines. Même graine, même faune ; autre graine, autre faune. Rien n'est écrit à la main pour un lieu.
- Le climat borne les traits (masse, graisse, fourrure, extrémités, rythme, heures) ; la graine tire à l'intérieur.
- `gap_at` : l'écart au joueur, de -2 à +2, à chaque cran de celui-ci.
- `react` : ce qu'une espèce fait selon son tempérament, l'écart, la confiance et la scène (ignore, approche, menace, charge, chasse, fuit). `may_press` limite les menaces simultanées, `trust_after` tient la confiance.
- Au lieu de naissance, à tout cran : une espèce plus faible, une plus forte et dangereuse, une sociable. Lesquelles, la graine le dit.

## Voir le résultat

`cargo run -p core_sim --example fauna -- 1 2` écrit `out/faune.md` : trois provinces, deux graines côte à côte, aux crans 0, 3 et 8. La carte et les masses du joueur aux crans 3 et 8 y sont inventées.

Preuves : `cargo test -p core_sim --test fauna` (10 tests, quelques secondes, 200 graines).

## Où régler

| Quoi | Où |
|---|---|
| Seuils du froid, du chaud, du sec, de l'humide ; ce qu'une espèce supporte | `crates/core_sim/src/fauna.rs`, en tête |
| Fourchettes de masse, dérive des niveaux, danger au loin | idem |
| Part des régimes et des tempéraments | `DIET_WEIGHTS`, `manners` |
| Distances de menace, de charge, de fuite ; paliers de confiance | `fauna/react.rs` |
| Répartition sur la carte | `fauna/spread.rs` |

Tout changement de tirage ou de table augmente `FAUNA_VERSION` et refait l'empreinte figée du test.

## Limites

- Tirage provisoire : `eco_sim` remplacera la source (lot E7d), pas l'interface.
- Essayé sur des cartes inventées seulement ; à refaire sur la vraie carte (spec 017).
- Archipel de plus de dix îles : certaines ont moins de quatre espèces, et `strained` vaut vrai. Une carte toute en terre au climat très heurté peut aussi lever ce drapeau.
- Deux voisines au climat trop différent ne partagent aucune espèce.
- Masse tenue entre 0,6 et 614 kg : au-delà, le niveau ne se lit plus dans la masse.
- La blessure de la charge à +2, la limite « une fois par jour » de la confiance et le gîte partagé sont à l'appelant (E7a, E7b).
- « Coffre large » en altitude n'a pas de trait : laissé de côté avec `dir-creatures`.
- `traits(gap, player_g)` attend l'écart et la masse du joueur figés au dernier changement de corps de l'espèce (règle 22). Leur sauvegarde n'est pas écrite (E4 et E7a).
- Rien ne vérifie encore que deux espèces d'un même biome ont des corps bien distincts : à régler avec `dir-creatures` au lot E4, sur la faune entière.
