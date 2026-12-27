# 030 : les niveaux sonores d'une scène à l'autre

Écrite le 26/12/2026 par `dir-son`. Suit le bilan du film (`docs/studio/bilan-film-2026-12-26.md`, rang 5). Table des niveaux : [mixage-et-bus.md](../son/mixage-et-bus.md).

## But

Un joueur règle son volume une fois. Aujourd'hui, 20 dB séparent l'eau de la cellule d'une forêt, et une division fait travailler le limiteur : on baisse le son dans la cellule, puis on n'entend plus rien dehors.

## Constat (prises du film, musique coupée, 26/12)

LUFS sur 400 ms : médiane, puis instant le plus fort.

| Scène | Médiane | Plus fort | Avis |
|---|---|---|---|
| Entrée dans la goutte | -19 | -11 | trop fort, crête -1,3 dBFS |
| Cellule : nager, manger, diviser, lignée | -21 à -23 | -15 / -9 / -10 / -14 | trop fort, crête -0,9 dBFS |
| Sortie de l'eau | -31 | -22 | bon |
| Construction : os / muscles / peau | - | -22 / -29 / -30 | muscles et peau trop bas |
| Premiers pas dans l'herbe | -26 | -23 | bon |
| Forêt, prairie, lac, soir, taïga | -32 à -40 | -24 à -28 | calme voulu |
| Désert | -52 | -29 | silences voulus, validé de confiance (décision 167) |
| Troupeau, espèces, fuite | -37 | -35 à -19 | voulu, validé de confiance (décision 167) |

## Règles

1. **Eau de la cellule au calme**, sans événement : -32 à -28 LUFS intégrés. *Amendée le 26/12 au soir : la première version demandait -28 à -25. Les -21 à -23 du film venaient des repas, pas de l'eau, déjà entre -25,6 et -27,7 avant ce lot. Baisser les événements (règle 2) sans baisser l'eau les aurait noyés (règle 7) : l'eau descend donc avec eux.*
2. **Événements de la cellule** : l'instant le plus fort à -16 LUFS au plus ; division, palier et mort à -14 au plus. Leur ordre entre eux ne change pas. Chacun dépasse encore l'eau d'autant qu'avant, à 2 dB près : on baisse l'ensemble, on n'aplatit pas.
3. **Entrée dans la goutte** : -14 au plus. Le passage de l'ouverture à la cellule ne fait pas de marche de plus de 3 dB.
4. **Le limiteur ne travaille pas** dans ces scènes : crête à -4 dBFS au plus.
5. **Muscles et peau** : 2 à 5 dB sous les os en LUFS intégrés (8 à 9 aujourd'hui), jamais au-dessus. Les os, les gestes et le premier souffle ne bougent pas.
6. **On règle, on ne refait pas** : seuls des gains changent, aucune recette, aucun timbre, aucun cache de sons à recalculer. Les réglages vont dans une table lisible, pas dispersés.
7. **Le danger s'entend toujours** : sous une poursuite, `hit` et `graze` dépassent le fond d'autant qu'avant, à 1 dB près.
8. **La musique de la cellule ne passe pas devant** : une fois la cellule baissée, elle garde avec l'eau l'écart d'avant, à 2 dB près.

## Résultat (26/12/2026, 23 h 30)

Chiffres : [mixage-et-bus.md](../son/mixage-et-bus.md#la-cellule-la-goutte-et-la-construction). Tenues : règles 3, 4, 5 (au pas normal), 6 et 7 ; règle 1 par calcul. Règle 2 en partie : le frôlement au calme reste à -15, et les trois sons baissés à part (frôlement, renaissance, palier) perdent 2,6 à 3,4 dB au-dessus de l'eau. Règle 8 tenue (27/12) : -0,5 dB sous une poursuite, -1 dB à la mort et aux signatures, 0 au calme.

## Hors périmètre

Le monde ouvert entier (bus `World`, désert, voix et pas des troupeaux) : validé de confiance par Tom (décision 167), il corrigera en jouant. Les vues de la planète et du satellite, muettes sans musique : un autre lot. La rive.

## Preuves

Mêmes scènes, mêmes graines, avant et après, mesurées hors ligne ou sans affichage : un tableau par règle. `headless-check.sh` PASS. Extraits pour Tom dans `out/studio/son/niveaux/`, au niveau du jeu : cellule et construction après (les « avant » ont été supprimés le 27/12), et un parcours cellule, sortie, construction, forêt, à la suite. **Personne n'écoute avant Tom.**
