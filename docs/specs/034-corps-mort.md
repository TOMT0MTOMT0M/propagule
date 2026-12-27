# 034 : le corps d'une bête morte

**Statut (27/12/2026) :** pose, chute, pont et côté Godot écrits ([creatures-mort](../systemes/creatures-mort.md)), branchés dans `creature.gd` ; rien ne tue encore une bête en jeu (`dir-jeu`). Restent les arthropodes (lot R11) et les ailes, qui se dressent pendant la chute. Demandée par `dir-jeu` pour l'étape E7-3a de la [spec 018](018-especes-du-monde.md), section 5 bis (règles 65 et 66). Les valeurs marquées [E] sont estimées et se règlent sur image.

## But

Une bête tuée tombe, puis reste au sol comme un vrai animal mort, sur n'importe quelle pente et avec n'importe quel corps tiré. Elle ne doit jamais se lire comme une bête qui dort.

## Règles

1. **Tout corps tiré a une pose de mort**, sans cas fait à la main : quadrupède, bipède, ailé, longue échine, six pattes et plus.
2. **Couché sur le flanc** pour un corps à pattes sous le tronc : l'axe du dos au ventre est à 60° au moins de la normale du sol. Un corps large et bas (tortue, dalle) reste sur le ventre, affaissé. Un arthropode a les pattes repliées sous lui. **Provisoire** : les arthropodes ne sont plus dans le jeu (décision 202) ; leur pose sera reprise avec leur forme (lot R11), une araignée morte finissant le plus souvent sur le dos, pattes refermées au-dessus du ventre.
3. **Le poids se voit** : le tronc touche le sol en deux points au moins, le cou et la tête reposent, la queue suit le terrain, les pattes du dessous sont à terre et celles du dessus retombent sur elles ou sur le sol.
4. **Rien ne traverse, rien ne flotte** : aucune capsule d'os n'entre dans le sol de plus de 2 cm ou de 10 % de son rayon ; aucun bout de membre ne reste en l'air sans appui.
5. **Les os gardent leur longueur**, et chaque articulation reste dans la plage que le corps vivant emploie, plus 15° [E].
6. **La chute part de la pose vivante**, à l'image du coup, sans saut : 0,8 à 2 s selon la taille [E], du côté opposé au coup. Un corps qui courait garde son élan et finit sa chute à la place que donne la simulation (`rest`, à une longueur de corps au plus). Le cap ne change pas.
7. **Ensuite, plus rien ne bouge** : ni souffle, ni regard, ni clignement, ni oreille, ni voix. Les yeux restent entrouverts et la gueule se relâche. La pose se fige et ne se calcule plus.
8. **Pente et eau** : la pose suit le sol jusqu'à 35°. Au-delà, la simulation choisit où le corps s'arrête, pas la pose. Jusqu'à 0,55 m d'eau, le corps se pose sur le fond comme sur un sol.
9. **Revenir plus tard** : même bête, même place, même cap, même côté, même graine : même pose couchée, juste dès la première image, sans rejouer la chute. La pose finale ne dépend donc jamais de la pose vivante d'où la chute est partie.
10. **Manger** : la pose donne un point à la surface du ventre ou du flanc, à portée de la gueule de celui qui mange, qu'il soit minuscule ou huit fois plus lourd.
10 bis. **Le monde se recentre** (`shift_origin`) pendant la chute ou après : la carcasse reste à sa place.
11. Ni recette, ni masse, ni statistique ne change. La pose ne décide de rien : la mort, la place de la carcasse, ses bouchées et sa fin sont des règles de la simulation (`dir-jeu`).

## Ce que `dir-jeu` peut déjà brancher

Noms provisoires ; ils ne changeront pas sans que `dir-creatures` prévienne.

| Appel | Quand | Ce qu'il fait |
|---|---|---|
| `die(side: int, rest: Vector3, seed: int)` | au coup qui tue | lance la chute depuis la pose du moment et la finit en `rest`, au sol, milieu du corps |
| `lie_dead(side: int, seed: int)` | une carcasse revient à portée | pose finale tout de suite, à la place du corps |
| `is_settled() -> bool` | à lire après `die` | vrai quand plus rien ne bouge : on peut manger |
| `feeding_point(from: Vector3) -> Vector3` | quand un mangeur approche ; `from` : place de sa gueule | où poser la gueule |
| `lying_frame() -> Dictionary` | dès `die` et dès `lie_dead` | `front`, `back`, `girth`, `tall` du corps couché, en mètres, mesurés comme ceux du corps debout (`open_bodies.gd`, `measure`) |

`side` est le flanc posé au sol : −1 le gauche, 1 le droit. La simulation le calcule du coup et le garde. Un corps qui se pose sur le ventre l'ignore. Un second `die` ou `lie_dead` sur un corps déjà mort est sans effet.

Côté simulation, `dir-jeu` garde : place, cap, graine, côté de la chute, masse restante, heure de la mort.

## Technique

- La pose se calcule en Rust, dans un module neuf de `crates/creature_mesh/src/rig/`, et passe par le pont. `rig.gd` s'efface et l'applique : la carcasse ne dépend donc pas du lot K3.
- La pose finale se calcule seule, à partir du plan, de la place, du cap, du côté, de la graine et du sol ; la chute mène de la pose vivante à celle-là (règle 9).
- Piste retenue pour l'essai : points d'os tenus par leurs longueurs et leurs plages d'angle, posés sur le sol par les rayons déjà employés pour les pieds, puis figés. Pas de moteur physique : un corps tiré au hasard y tremble, et la règle 9 demande la même pose à chaque fois.
- À vérifier avant de coder (`/reference`, `/emprunt`) : photos d'animaux morts de plusieurs plans de corps, position réelle des pattes, du cou et de la tête, différence avec un animal endormi. Les images choquantes ne vont ni au dépôt, ni à Tom : on note les angles.

## Hors périmètre

Carcasse entamée, os découverts, sang, pourriture, carcasse qui flotte ou qu'on traîne, sommeil des vivants, mort du joueur.

## Preuves de fin

- Tests : règles 2 à 5, 9 et 10 bis sur 100 corps tirés, à plat et sur 15° et 35°, dans les deux sens de la pente ; le nombre de corps refusés est écrit.
- Planche : douze plans de corps, de profil et de trois quarts, à plat et sur 25°, plus un film de chute pour trois corps ; `juge` avec la question « mort ou endormi ? ».
- En jeu, avec `dir-jeu` : mordre deux fois une craintive, elle tombe, on la mange.
