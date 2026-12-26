# 0008 — `core_sim` dépend d'`eco_sim` ; l'état du pays se garde en instantané

**Statut :** accepté, provisoire (`dir-jeu`, 26/12/2026, décision 168). Écrit d'après la lecture du code ; rien n'est encore mesuré.

## Contexte

`eco_sim` (populations, prédation, mutation) n'est la dépendance d'aucune crate. Les troupeaux du monde ouvert viennent du tirage de `core_sim::fauna`, avec des nombres fixes. Les brancher demande de dire qui possède l'état des populations, d'où viennent les espèces, et ce que la partie garde.

## Décision

1. `core_sim` dépend d'`eco_sim`, jamais l'inverse. `eco_sim` reste pur : l'appelant lui donne provinces, voisines, climat et espèces.
2. Le pays vit dans `core_sim`, tenu par le serveur local. Godot n'en lit que des résultats.
3. Le tirage actuel (`Fauna::draw`) fonde les espèces ; `eco_sim` les fait vivre ensuite.
4. La sauvegarde garde l'état du pays à la dernière aube, chaque lignée en quelques entiers, et la recette en octets des espèces déjà rencontrées.

## Écarté

| Option | Raison |
|---|---|
| Rejouer l'histoire au chargement (ancienne règle 36 de la spec 018) | attache chaque vieille partie à toutes les versions du modèle, et s'allonge à chaque jour joué |
| Laisser `eco_sim` produire la faune de départ | il n'a aucune des garanties du tirage, comptées sur 300 parties |
| Garder la recette de toutes les espèces | une espèce jamais bâtie n'a été vue de personne : elle se refait de sa graine |

## Conséquences

- Le mode terre d'`eco_sim` a sa version et son empreinte ; celles de l'eau ne bougent pas.
- Une bête connue ne change plus quand le générateur de corps change.

## Ferait réviser

Un pays gardé de plus de 200 Ko, ou un mode terre qui ne tient pas : le repli (un modèle proie et chasseuse par régime) garde alors la même interface. Règles : [spec 018](../specs/018-especes-du-monde.md), section 5 bis.
