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

Quand rien ne manque à portée, `follow` dort jusqu'à ce que l'œil ait bougé de 0,5 m (`_asleep`) ; un recentrage le réveille.

Un tronc essaie cinq caps, dans la pente d'abord, et garde celui qui suit le mieux le sol. Si aucun ne va, il n'est pas posé : il ne flotte jamais.

## Lancer, éteindre, comparer

- Toujours là dans le monde ouvert. `--no-understory` l'éteint, pour comparer. `--clear-view=off` : sans l'éclaircie devant le corps.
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

## Ce qui part à la carte graphique

Mesuré le 26/12/2026 (lot M4, compteurs du moteur, 1080p, « élevé », graine 1, joueur immobile). Triangles en millions, appels de dessin. « Avant » : un seul lot par bloc de 48 m. « Après » : carrés, plus le tri des ombres essayé avec eux (dernière ligne d'« Essayé, écarté »).

Forêt tempérée, deux lancements :

| Vue, soleil | Vue : triangles | Vue : appels | Ombre : triangles | Ombre : appels |
|---|---|---|---|---|
| soleil dans le dos, 12° | 7,59 → 6,96 | 1168 → 1118 | 9,02 → 5,78 | 1925 → 1892 |
| de côté, 12° | 7,60 → 6,66 | 1151 → 1072 | 3,82 → 2,01 | 1013 → 909 |
| de face, 12° | 7,80 → 6,76 | 1140 → 1070 | 5,38 → 2,22 | 918 → 806 |
| soleil dans le dos, 24° | 7,47 → 6,92 | 1161 → 1129 | 8,54 → 5,49 | 1771 → 1727 |
| de côté, 24° | 7,79 → 6,81 | 1155 → 1079 | 4,02 → 1,92 | 985 → 871 |

Avec tous les carrés envoyés, sans en cacher un seul, l'ombre de ces cinq vues est à 6,57, 2,60, 2,57, 6,23 et 2,43 M : la coupe seule fait déjà l'essentiel.

Taïga, un seul lancement : cacher les carrés hors de portée ôte à l'ombre 0,55 M sur 8,03 (dos, 12°), 0,37 sur 3,42 (côté, 12°), 0,55 sur 7,78 (dos, 24°) et 0,37 sur 3,35 (côté, 24°). Le gain de la coupe elle-même n'y est pas mesuré.

L'image ne change pas : dans un même lancement, l'écart entre carrés cachés et montrés reste celui de deux prises identiques, en vue fixe et en marche (120 images), ombres nettes (tempérée) puis ombres du jeu (taïga). Un témoin saboté, sans les ombres des arbres hors champ, se voit aussitôt, sauf de face.

**Pas prouvé** : le gain en images par seconde ; l'image dans la toundra ; l'avant et l'après exacts de la coupe, qui viennent de deux lancements où le vent n'est pas au même point (leur écart est celui de deux lancements du même code).

**Processeur**, machine partagée : au repos, `follow` passe de 2,6 à 3,9 ms par image à moins de 0,001 ms.

### Essayé, écarté

- Ne relire un arbre proche que lorsque l'œil a atteint son seuil (`tree_pool.gd`) : 136 lignes, aucun gain au repos, gain en marche jamais isolé.
- Chercher le pied une fois pour tous les nœuds d'un arbre : 45 % de recherches en moins, temps non mesuré, et ne marche qu'avec le précédent.
- Fabriquer les 16 essences toutes ensemble au chargement : gain jamais établi, de 2,8 à 20 s selon la charge de la machine.
- Écarter les ombres qui ne peuvent pas tomber dans l'image : le moteur le fait déjà presque partout. En taïga, 0 à 2 appels de moins sur 2 000, et 600 triangles au plus.

## Pour les autres systèmes

`understory.obstacles(at, radius)` rend les troncs, souches et galettes tels qu'un corps les rencontre : chaque morceau (`Sower.Lump` : ovale, sol, dessus) et sa place. `world/open_trunks.gd` les range avec les arbres ([collisions-du-decor.md](../../systemes/collisions-du-decor.md), « Le bois couché du sous-bois »).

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

## Devant le corps du joueur

Une fronde entre la caméra et le corps cachait le joueur (26/12/2026). Elle s'éclaircit maintenant en tramage, là où elle le cache et là seulement (`clear_keep`, `foliage.gdshader`).

- **Large comme le corps à l'écran.** Le corps est une ligne de la croupe à la tête, avec un rayon : la demi-largeur du tronc plus 0,3 hauteur de hanche (le haut des pattes). L'effacement s'amincit vers l'œil : il ne troue pas le sous-bois à côté. Plein jusqu'à 0,6 rayon, nul à 1,4.
- **Devant, jamais contre.** Rien ne s'efface à moins de 0,8 rayon devant le point du corps que la feuille cache, ni derrière ; c'est plein à 1,8 rayon. (Avant, la distance partait du bout le plus proche, la tête : une fronde devant le tronc restait entière.) Le corps reste dans les fougères qu'il touche.
- **Jamais tout.** Il reste 15 % des points de la feuille (`CLEAR_MOST` 0,85).
- **L'ombre reste entière** : le shader reconnaît la passe d'ombre par `IN_SHADOW_PASS`, vrai pendant les cartes d'ombre (documentation de Godot, « Spatial shaders », section « Global built-ins »).

`clear_view(corps, delta)` donne le corps à chaque image, après la caméra, par deux paramètres communs de `project.godot` : `clear_rump` (croupe, rayon) et `clear_head` (tête, force). L'œil n'en est pas un : c'est la caméra qui dessine. Les bouts suivent la pose avec un retard (`CLEAR_EASE`, 5 par seconde), comptés depuis la racine du corps.

| Corps | Œil | Rayon | Effacé à mi-chemin de l'œil | Entier à partir de |
|---|---|---|---|---|
| 380 g | 0,44 m | 3,3 cm | 1 cm autour de l'axe, plus rien à 2,3 cm | 3,3 cm devant le corps |
| 14,7 kg | 2,00 m | 18 cm | 5 cm autour de l'axe, plus rien à 12,5 cm | 18 cm devant le corps |
| 230 kg | 3,76 m | 28 cm | 8,5 cm autour de l'axe, plus rien à 20 cm | 28 cm devant le corps |

Au plus 1,6 % de l'image de dos et 3,8 % de côté, au recul de repos. Calcul sur les os et la hanche des corps d'essai ; 380 g et 230 kg sont le corps de 4,08 kg à l'échelle.

**Qui en profite** : les fougères et les feuilles des jeunes arbres du sous-bois (`clear_view` à 1 sur leur matière ; 0 par défaut). **Qui n'en profite pas** : les arbustes et les arbres (même shader, réglage laissé à 0 : effacer les feuilles laisserait les branches nues), les brindilles et le bois mort, et toutes les plantes de la rive.

L'herbe et les roseaux du monde ouvert lisent les deux mêmes paramètres, mais ils raccourcissent au lieu de se tramer : [herbe-tuiles.md](../../systemes/herbe-tuiles.md), « Tout près de l'œil ».

`--clear-view=off` rend les feuilles et l'herbe entières devant le corps ; pour l'image d'avant, il faut aussi `--near-grass=off` (les brins arrondis, et ceux qu'un œil bas raccourcit) ; `--clear-view=0.6` règle la part effacée. **Pas encore vu en image** : le grain du tramage à 15 % sous FSR 2, et le bord en caméra tournante.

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
