# Le sous-bois du monde ouvert

Écrit le 25/12/2026 par `dir-son`. Spec : [027](../../specs/027-sous-bois.md). Arbres au-dessus : [sur-le-ruban.md](sur-le-ruban.md).

## Ce que c'est

L'étage bas des forêts, à hauteur d'animal : fougères, jeunes arbres, troncs couchés, souches, branches et brindilles. Il ne pousse que sous des arbres semés : il lit les plantes que tient `open_woods.gd`, jamais le biome.

| Forêt (essences à moins de 15 m) | Ce qui pousse et ce qui gît |
|---|---|
| Feuillue (hêtre, chêne, noisetier, houx) | nappes de fougères hautes, jeunes hêtres et chênes dans les trouées, bois mort moussu, champignons en consoles |
| Froide (épicéa, pin sylvestre, bouleau) | petites colonies de fougères basses, brindilles sèches par plaques, jeunes épicéas et bouleaux dans les trouées, plus de bois mort |
| Sèche (chêne vert, pin d'Alep) | presque rien : de jeunes chênes verts bas, de rares branches grises, sans mousse |

Rien sur le sable, la vase, les galets, la roche, la neige, la laisse de mer, au-delà de 40° de pente, ni dans un tronc.

## Les fichiers (`godot/landscape/trees/`)

| Fichier | Rôle |
|---|---|
| `open_understory.gd` | les blocs autour de l'œil, les matières, les nœuds |
| `understory_sow.gd` | ce qui pousse dans un bloc : quantités, nappes, passages, pose du bois |
| `understory_forms.gd` | les formes, calculées au chargement |
| `deadwood.gdshader` | le bois mort : écorce qui part, bois gris, mousse sur le dessus et au nord, terre, champignons |
| `textures/leaf_fern_*.webp` | quatre frondes, calculées par `tools/fern_texture.py` (aucun emprunt) |
| `_understory_preview.gd` | toutes les formes sur un sol nu, hors du jeu |

`open_woods.gd` ne fait que l'appeler : `setup`, `grow`, `follow`, `recentre`, `is_settled`.

## Comment ça marche

1. Le monde est coupé en blocs de 48 m calés sur le repère du monde (32 blocs par période de 1 536 m).
2. Un bloc attend que ses arbres, ceux d'à côté et son sol fin soient tous là. L'ordre d'arrivée des morceaux ne change donc rien au semis.
3. Le fil principal lit les sols (81 points, 0,5 ms par image au plus) : `soil.gd` n'est pas sûr ailleurs. L'herbe et la mousse sont ôtées du compte : la part d'herbe suit l'œil du joueur, elle changerait le semis.
4. Un fil de travail sème : tirages attachés à une case du monde (1,5 m, 3 m, 12 m), nappes par bruit à deux échelles, passages laissés libres.
5. Le même fil range les plantes par carrés (`_cut`), selon la portée de ce qu'elles montrent : 16 m pour les formes pleines (vues à 17 m), 24 m pour les fougères simples et les brindilles (46 m), le bloc entier pour le reste. Mêmes plantes, mêmes places.
6. Le fil principal pose un bloc par image au plus, et rend ce qui est hors de portée. Juste avant chaque image, un carré dont le shader replierait toutes les plantes est caché (`_sift`).

Un tronc essaie cinq caps, dans la pente d'abord, et garde celui qui suit le mieux le sol. Si aucun ne va, il n'est pas posé : il ne flotte jamais.

## Lancer, éteindre, comparer

- Toujours là dans le monde ouvert. `--no-understory` l'éteint, pour comparer.
- `--understory-prints` imprime à la fermeture une empreinte par bloc : deux parties de même graine donnent la même.
- À la fermeture, la ligne `UNDERSTORY:` donne les blocs semés, les plus longues durées et les quantités à l'hectare.
- Les formes seules : `godot --path godot --script res://landscape/trees/_understory_preview.gd -- <dossier> [graine]`.

## Réglages

Dans `understory_sow.gd` :

| Nom | Valeur | Effet |
|---|---|---|
| `PER_HA` | feuillue 13 / 7 / 0 / 66 | troncs, souches, galettes, branches à l'hectare de bois fermé |
| `LOST` | 1,3 | relève les tirages de ce que troncs, pentes et sols refusent |
| `FERN_PATCH` | feuillue 0,425 à 0,50 | seuil des nappes de fougères : plus bas, plus de fougères |
| `YOUNG_PATCH` | par famille | seuil des bouquets de jeunes arbres |
| `PATH` | 0,035 à 0,065 | demi-largeur des passages libres |
| `AROUND` | 15 m | distance à laquelle un arbre décide de ce qui pousse |
| `STEEP`, `BARREN` | 0,84 et 0,62 | pente et part de sol stérile (hors herbe et mousse) au-delà desquelles rien ne pousse |

Dans `open_understory.gd` :

| Nom | Valeur | Effet |
|---|---|---|
| `REACH` | 98-120, 58-74, 34-46 m | fondu du gros bois, des jeunes arbres et branches, des fougères et brindilles |
| `CLOSE` | 13 à 17 m | relais entre forme pleine et forme simple |
| `SHADE` | 52 m | au-delà, le bois ne porte plus d'ombre ; les feuillages n'en portent qu'en forme pleine |
| `CUT_FULL`, `CUT_PLANTS` | 16, 24 m | côté des carrés envoyés à la carte graphique ; 48 pour les deux : un seul lot par bloc, comme avant |
| `SLACK` | 0,5 m | marge avant de cacher un carré, et pas de l'œil entre deux examens |
| `BUDGET` | 500 µs | lecture des sols par image |

## Pour les autres systèmes

`understory.obstacles(at, radius)` rend les troncs, souches et galettes en cercles (x, z, rayon), comme les troncs de `open_woods.gd`. Rien ne l'appelle encore : **on traverse le bois mort**.

## L'âge et le vert des fougères

Sous les feuillus, `_fern` (`understory_sow.gd`) tire un âge et une sorte pour chaque pied :

| Forme | Où | Aspect |
|---|---|---|
| `fern_young` | au bord des nappes surtout | 6 frondes courtes, jaune-vert, trois crosses |
| `fern_c` | une nappe sur deux environ | fougère femelle, vert clair, une crosse |
| `fern_b`, `fern_a` | cœur des nappes | vert moyen, deux frondes rousses |
| `fern_deep` | de plus en plus sous un couvert dense | vert profond |
| `fern_old` | cœur et ombre | grande, étalée, cinq frondes rousses |

`FERN_GREEN` (`open_understory.gd`) donne la teinte de chaque forme : une matière de `foliage.gdshader` par teinte, sans changement du shader. La taille varie de 0,62 à 1,28 fois autour de celle de la nappe. Les crosses n'existent qu'à moins de 17 m.

## Avec l'herbe

L'herbe du monde ouvert (`godot/world/`) s'éclaircit sous un couvert dense. Le sous-bois ne la lit pas et ne la règle pas : les fougères dépendent des arbres seuls, l'herbe pousse entre elles.

## Matières

Écorces et feuillages sont ceux des arbres. La fougère est la couche 14 de `foliage.gdshader`. Le bois mort a un seul matériau ; chaque pièce porte son écorce, sa mousse et son usure (`INSTANCE_CUSTOM`). Les vieux modèles `props/souche` et `props/branche_morte` ne servent pas : leur couleur par sommet ne tient pas de près.

## Limites

- **Retirées du semis, codées** : les galettes de racines (forme de rocher en carton, taux à 0 dans `PER_HA`).
- Vu en taïga et en forêt tempérée ; le même semis dans deux ordres de chargement n'est pas prouvé.
- Aucune collision avec le gros bois.
- Le coût en images par seconde n'est pas mesuré (décision 119). Les durées de pose et de semis sont dans la ligne `UNDERSTORY:`.
- Huit formes de fougères et de litière, sept de gros bois : la répétition se voit si l'on compare deux souches voisines.
- Les fougères ne plient pas au passage d'un animal.
- Pas de saison : les frondes rousses sont celles de l'an passé, toute l'année ; pas d'automne, ni jeunes arbres nus.
- Le gros bois disparaît entre 98 et 120 m, sans relais lointain.
