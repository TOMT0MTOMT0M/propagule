# 053. Un ciel habité : de petits volants

État : **proposée** par `dir-creatures` (1/01/2027), règles 6 à 14 corrigées et acceptées par `dir-monde` le même jour. Rien d'écrit en code. Trois relecteurs à suivre. Place dans l'ordre (Producteur) : après l'Éventail, la marche, le poitrail et les oreilles ; avant les trois autres têtes du joueur.

## But

Lever la tête et voir de la vie : une volée qui s'envole à l'approche, des planeurs qui tournent. Et le voir avec les quatre corps de départ, pas seulement avec le plus léger.

Jalon : lot commun des bêtes ([spec 045](045-allure-des-betes.md)).

## Ce qui est aujourd'hui

- La faune suit la masse du joueur et une ailée ne dépasse pas 20 kg (décision 315). Sur 24 mondes : aucune espèce ailée avec la Dalle, les Échasses ou le Chapelet ; 0 à 3 par monde avec l'Éventail.
- **Aucune bête sauvage ne vole.** Dans `core_sim/src/herds/`, `Flight` veut dire fuir. Le moteur de vol des corps existe (envol, vol battu, plané, atterrissage), prouvé au banc seulement.
- Une ailée coûte environ 0,6 ms de processeur par image pour ses voiles, et la pose d'un corps environ 0,18 ms sans elles (`docs/studio/perf.md`).
- **Aucune bête ne se prend encore dans le monde ouvert** : mordre et tuer existent en Rust, pas dans le pont ni à l'écran ([troupeaux](../systemes/troupeaux.md), « Ce que les bêtes du monde ouvert ne font pas encore »).
- **La règle Rust ne connaît pas les arbres** : elle lit le sol, les lacs et le climat. Les bois ne sont lus que dans Godot.

## Règles : les corps et le tirage (`dir-creatures`)

1. **Une liste à part.** Chaque monde tire de trois à six espèces volantes [P], **en plus** de sa faune. Aucune bête terrestre existante ne change de numéro, de corps ni de place.
2. **Une masse à elles** : de 0,3 à 20 kg [P], sans lien avec celle du joueur. Rien ne vole au-dessus de 20 kg.
3. **Trois plans d'aile réels**, jamais mélangés sur une bête : plumes, membrane à doigts, membrane à un seul grand doigt. L'aile est la patte avant : quatre membres, jamais six (décision 301). Envergure et charge dans les bornes de [grands-voiliers-et-dragons](../references/grands-voiliers-et-dragons.md), § 3, et de [ailes-et-masses](../references/ailes-et-masses.md).
4. **Au sol, l'aile est repliée comme dans la nature** ([ailes-repliees](../references/ailes-repliees.md)) : plus de baguettes plantées dans le dos.
5. Mêmes exigences d'allure que les autres bêtes : presque connues, un seul détail troublant.

## Règles : la conduite (`dir-monde`, dans le serveur local)

6. **Un module à côté des troupeaux**, `core_sim/src/flyers` : sa liste d'espèces, son semis et ses numéros à lui, jamais ceux des bêtes terrestres. Il partage avec `herds` la lecture du sol, des lacs et de l'heure. **Cinq états** : posé, aux aguets, envol, vol, atterrissage. Un bond des pattes puis des battements ; jamais un corps qui glisse vers le haut sans battre.
7. **Aucune attaque venue du ciel.** Un volant ne blesse personne et ne bouscule personne en vol.
8. **Il s'envole à l'approche**, en volée, chacun avec un léger retard. De 12 à 25 m selon l'espèce [P], plus tôt devant une course que devant une marche lente.
9. **Il se prend au sol seulement**, une fois que mordre et tuer existent dans le monde ouvert (spec 026, T2 et T4) ; d'ici là, il s'envole et c'est tout. Il est pris par qui l'a surpris : petite proie pour un corps léger, bouchée pour un lourd. En l'air, il est hors de portée, comme un joueur qui vole.
10. **Petits : vol battu, trajets courts. Plus de 5 kg : plané, en cercles, au-dessus d'une pente ou d'un sol chaud** [P].
11. **Il se repose** : posé au moins la moitié du jour, toute la nuit. Jamais posé sur l'eau ni dans un tronc. Comme la règle ne connaît pas les arbres, les volées se posent d'abord en milieu ouvert (plaine, prairie, toundra, désert, rivage) ; en forêt, on ne voit que des planeurs, au-dessus des cimes [P]. Près d'un arbre isolé, l'écran choisit la place libre la plus proche.
12. Déterminisme : quelle espèce vit où, et combien, vient de la graine, par un tirage séparé qui ne lit ni ne décale aucun tirage des troupeaux ; le mouvement est en flottants, le serveur tranche.

## Règles : l'image et le coût (les deux)

13. **En vol, l'aile bat par une courbe simple, et au loin dans le shader.** La voile n'est calculée que pour un seul volant à la fois, le plus proche, à moins de 10 m [P] ; posée, l'aile est repliée et ne se calcule pas. Une volée s'envole entre 12 et 25 m : avec des voiles calculées jusqu'à 30 m, huit bêtes coûteraient environ 6 ms. Hors de la plage où on peut la voir, une couche est désactivée, pas cachée.
14. **Plafond : 1 ms de processeur par image** pour tous les volants éveillés, à mesurer par `dir-technique`. Le nombre ne se coupe pas en cours de route, puisqu'il vient de la graine : le semis le borne, au plus 8 volants éveillés à la fois [P], et la mesure fixe ce nombre. À 0,18 ms par pose complète, 1 ms n'en paie que cinq : au-delà de 10 m, la pose est donc allégée elle aussi.

## Hors périmètre

Le dragon (spec 045, règle 15), les volants dangereux, la chasse en vol, les nids et les petits, les sons (à demander à `dir-son` une fois la conduite en place), le vol du joueur.

## Fichiers et agents

- Corps : `crates/creature_mesh/src/fauna/` (bâtis, anatomie, niche), pose de l'aile dans `rig/`. Un `procgen-dev`.
- Tirage et conduite : `crates/core_sim/src/flyers/` (semis, états). Un `sim-dev` de `dir-monde`. Affichage : `godot/world/`.
- Personne ne touche aux fichiers de l'autre. Le contrat entre les deux : la liste des espèces volantes, la bête, son état, sa place, sa vitesse et son battement.

## Preuves de fin

| Règles | Preuve |
|---|---|
| 1, 2, 3 | essais sur 24 mondes et les quatre corps : trois espèces au moins partout, masses et ailes dans les bornes, **faune terrestre identique au bit près** |
| 4, 5 | planches hors jeu, face à des photos d'oiseaux et de chauves-souris, puis `juge` |
| 6 à 12 | essais de `flyers` ; **semis des troupeaux identique au bit près, avec et sans volants** ; un film d'envol et un d'atterrissage en monde ouvert |
| 13, 14 | mesure de `dir-technique`, avant et après, machine seule |
| Entrée | trois relecteurs (règles du tirage et de l'équilibre), puis la ronde |

**Branchement dans le jeu** : les volants naissent dans le monde ouvert de chaque partie neuve. Un corps que rien ne fait voler n'est pas fini : les deux parts entrent ensemble.

## Choix provisoires, à valider par Tom en jeu

Trois à six espèces par monde ; 0,3 à 20 kg ; aucun volant dangereux ; envol entre 12 et 25 m ; prise au sol seulement ; pas de volée posée en forêt ; 8 volants éveillés au plus. Les valeurs marquées [P] sont des jugements, pas des mesures.
