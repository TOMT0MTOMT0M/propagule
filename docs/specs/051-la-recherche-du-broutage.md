# 051 — La recherche du broutage ne tient plus l'image

Direction : `dir-technique`. Écrite puis corrigée le 01/01/2027, avant le code du jeu. Ordre du producteur : le code attend l'entrée des bêtes (`dir-creatures`), puis la spec 048 (`dir-monde`), qui touchent les mêmes fichiers.

## But

Une bête qui apparaît en train de brouter ne fige plus l'image. Le joueur ne voit aucune différence dans le geste.

## Constat (sonde, `56c3551e`, « élevé », `docs/studio/perf.md`)

- `OpenHerds._drive` appelle `_graze` **avant** `body.advance`. Or le calcul de la pose en Rust (`BodyRig`) n'est branché sur un corps qu'à son premier `advance` après `reset` (`Rig._hire`). La première recherche d'une bête (`Creature.feed_spot`) passe donc par l'ancien calcul en GDScript.
- Un essai coûte 0,02 ms en Rust, souvent 0,3 à 1,2 ms en GDScript. Jusqu'à 67 essais par recherche : 44 ms (toundra), 67 ms (plaine).
- Une fois le corps branché, la même recherche tient en moins d'une demi-milliseconde le plus souvent. Il n'y a donc rien à étaler ni à récrire.

## Règles vérifiables

1. Une bête ne cherche pas sa touffe tant que le choix entre le pont et le calcul d'ici reste à faire (`Rig._hiring`). Elle attend **une image**, puis broute. Elle vit pendant ce temps : `body.advance` est appelé comme d'habitude.
2. Un corps que le pont refuse, ou un vieux pont, broute quand même, par le calcul d'ici : l'attente dépend du choix fait, pas de son résultat.
3. Plus aucune recherche des troupeaux en GDScript tant que le pont est là ; pire recherche sous 8 ms.
4. Aucun fichier Rust touché : l'empreinte des troupeaux est identique au bit près par construction. L'image d'attente peut décaler d'autant la place qu'un corps rend à la règle (`moved`), comme le fait déjà la vitesse de l'image.

La touffe choisie peut différer de quelques millimètres de celle d'avant, puisque les deux calculs arrondissent autrement ; elle est tirée au hasard (`randf_range`) dans tous les cas.

## Essai déjà fait, dans une copie de mesure

Toundra et plaine, 110 m en marche, un passage avant et un après. Patch : `out/essaim/dir-technique/herbe-0101/broutage-essai.patch`.

| | Recherches en GDScript | Pire recherche | Somme des recherches |
|---|---|---|---|
| Toundra | 20 sur 42 → **0 sur 39** | 43,0 → **2,8 ms** | 172 → 13 ms |
| Plaine | 18 sur 26 → **0 sur 29** | 57,0 → **0,9 ms** | 109 → 6 ms |

## Hors périmètre

La pose d'une bête neuve (`perf/chauffe`), le repas du joueur, la spec 048, le choix de l'endroit où l'on broute.

## Fichiers

`godot/world/open_herds.gd` (`_graze`), `godot/locomotion/rig.gd` (une lecture publique de `_hiring`).

## Preuves de fin

- **Règles 1 et 3** : la sonde avant et après, toundra et plaine, pire cas compris ; aucune bête en attente plus d'une image.
- **Règle 2** : un essai sans fenêtre avec le pont refusé, la bête broute.
- **À l'œil** : un film court d'un troupeau qui broute, avant et après, regardé par le `juge`. Puis la ronde.
- **Branché** : par nature, `_graze` sert à chaque troupeau du monde ouvert.
