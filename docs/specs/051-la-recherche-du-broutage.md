# 051 — La recherche du broutage ne tient plus l'image

Direction : `dir-technique`. Écrite le 01/01/2027, avant le code. Ordre du producteur : le code attend l'entrée des bêtes (`dir-creatures`), puis la spec 048 (`dir-monde`), qui touchent les mêmes fichiers.

## But

Une bête qui se met à brouter ne fige plus l'image. Le joueur ne voit aucune différence dans le geste.

## Constat (sonde, `56c3551e`, « élevé », `docs/studio/perf.md`)

- `OpenHerds._graze` appelle `Creature.feed_spot`, qui essaie une à une les places que la bouche pourrait atteindre, toutes dans la même image. Souvent 3 à 20 essais, 1 à 14 ms. Pires cas : 67 essais, 44 ms (toundra) ; 55 essais, 67 ms (plaine).
- Un essai coûte donc de 0,3 à 1,2 ms. Le calcul de la pose est déjà en Rust, mais `Rig.foresee` renvoie avant chaque essai tous les ordres du corps (`_lead`, `_order_rust`). Pendant une recherche ils ne changent pas.
- La même recherche (`_feed_shift`) sert aussi dans `_feed_seek`, une fois par prise, pour les bêtes comme pour le joueur.

## Règles vérifiables

1. Une recherche envoie les ordres du corps une seule fois, puis fait ses essais.
2. **Le résultat est le même au bit près** : pour un même corps, une même place et une même cible, `_feed_shift` rend exactement la valeur d'avant. Le geste, le nombre de petits pas et l'image de départ ne changent donc pas.
3. Au plus **8 ms** pour une recherche, pire cas de la sonde compris, et au plus une recherche neuve par image pour l'ensemble des troupeaux. Une bête qui attend son tour garde sa posture et continue de vivre (souffle, regard) ; elle attend au plus 10 images. Jamais une bête figée tête haute.
4. Si la règle 1 ne suffit pas à tenir les 8 ms, et seulement alors : la boucle entière passe en Rust, même ordre d'essais, même résultat. L'étaler sur plusieurs images est le dernier recours, et la spec serait alors reprise.
5. Aucune règle Rust des troupeaux ne change : leur empreinte (`cargo test -p core_sim`) reste identique au bit près. L'attente de la règle 3 peut décaler de quelques images la place qu'un corps rend à la règle (`moved`) ; c'est déjà vrai aujourd'hui selon la vitesse de l'image, et cela ne touche pas l'empreinte.

## Hors périmètre

La pose d'une bête neuve (`perf/chauffe`), le repas du joueur sauf par ricochet (règle 2), la spec 048, le choix de l'endroit où l'on broute.

## Fichiers

`godot/locomotion/creature.gd` (`_feed_shift`, `_feed_reaches`), `godot/locomotion/rig.gd` (`foresee`, `would_spread`), `godot/world/open_herds.gd` (`_graze`). Le pont seulement si la règle 4 sert.

## Preuves de fin

- **Règle 2** : un essai sans fenêtre compare l'ancienne et la nouvelle recherche sur toutes les espèces du bestiaire, 200 cibles chacune, atteintes et hors d'atteinte ; zéro écart.
- **Règles 1 et 3** : la sonde `out/essaim/dir-technique/herbe-0101/sonde.sh`, avant et après, toundra et plaine, avec nombre d'essais, pire recherche et nombre d'images d'attente.
- **Règle 5** : `cargo test -p core_sim` si le pont change, sinon aucun fichier Rust touché.
- **À l'œil** : un film court d'un troupeau qui broute, avant et après, regardé par le `juge`. Puis la ronde.
- **Branché** : par nature, `_graze` est appelé par chaque troupeau du monde ouvert.

## Choix provisoires

8 ms par recherche, une recherche par image, 10 images d'attente au plus (un tiers de seconde à 30 images/s). À valider en jeu.
