# Les bois du monde ouvert : l'affichage

Écrit le 25/12/2026 par `dir-son` (lot « ruban », [spec 022](../../specs/022-arbres-sur-le-ruban.md)). Où poussent les arbres : `docs/systemes/arbres-du-monde.md` (règle en Rust). Ici : comment Godot les montre. Lancer : `godot --path godot -- --world=open` ; `--no-woods` pour comparer sans arbres.

## Fichiers (`godot/landscape/trees/`)

| Fichier | Rôle |
|---|---|
| `open_woods.gd` | les bois du monde ouvert : reçoit les plantes d'un morceau moyen (768 m), pose, retire, recentre |
| `tree_stock.gd` | commun au banc et au monde : maillages, matières des trois rôles, photos, bandes du relais |
| `tree_pool.gd` | commun : les vrais arbres autour de l'œil, pris dans une réserve de nœuds et rendus |
| `forest.gd` | le banc : son semis à lui, le reste par les deux précédents |
| `forest_skins.gd` | récrit les shaders pour qu'un recentrage ne change aucun motif |

## Ce que fait l'affichage

1. **Au chargement** (étape « Les arbres »), les 16 essences sont fabriquées sur les fils, puis photographiées sur deux planches : arbres à 256 px par vue (35 lignes), arbustes et bouquets à 128 px (37 lignes). Aucune planche ne dépasse 8 960 px de côté.
2. **`lay`** : un morceau moyen arrive avec ses plantes. Un fil calcule tout : essence et maillage de chacune, pied enfoncé, ombre du couvert (carte de 4 m par morceau), cartes des silhouettes, bouquets de buissons. Le fil principal pose ensuite un seul bloc par image.
3. **`follow`** : vrais arbres jusqu'à 94 m, relais tramé avec les silhouettes de 70 à 94 m, comme sur le banc.
4. **`recentre`** : la réserve et les blocs se décalent d'un coup. Dans le repère de la réserve, qui est celui du monde, aucun arbre ne bouge.
5. **`drop`** : nœuds, cartes et plantes du morceau quitté sont rendus.

| Quoi | Où | Taille du bloc |
|---|---|---|
| Silhouettes d'arbres | partout, jusqu'au bord de l'anneau moyen | 192 m à moins de 220 m, 768 m au-delà de 330 m ; l'échange se fait en une image |
| Arbustes | blocs créés à 345 m, retirés à 420 m | 192 m |
| Bouquets de buissons du maquis, arbustes seuls de plus de 1,2 m | au-delà de 225 à 300 m | 768 m |

**Pied des arbres.** Près de l'œil, `ground.height` ; au loin, le `y` du semis. Dans les deux cas le pied descend de 4 cm, plus la pente multipliée par 1,6 rayon de tronc (0,4 fois l'emprise pour un arbuste). Pour un vrai arbre, l'écorce reçoit la pente et recouche l'évasement et les racines sur le sol : [bark.md](bark.md), « Le pied ». Les silhouettes restent enfoncées toutes droites.

**Rien ne saute au recentrage.** (`Skins.drifting`, posé par `open_woods` ; sur le banc, dont l'origine ne bouge pas, les bruits restent ceux de son sol.) Teinte et carrure sont tirées de la place par des nombres qui tombent juste tous les 1 536 m ; les bruits se répètent au même pas, avec le bruit du sol (`open_noise`), donc les ombres de nuages des arbres et du sol coïncident ; la houle du vent lit `forest_home`, la place de l'origine dans le monde. `forest_eye` et `forest_home` sont des paramètres globaux, écrits une fois par image. Une forme de shader que `forest_skins.gd` ne sait pas récrire est signalée par `OPEN SHADER: …`.

**Pas de tampon pour les arbres proches** (essai du 28/12/2026, rien changé). En jeu, `tree_pool.gd` pose des nœuds de la réserve, un par arbre et par rôle ; la variante `MultiMesh` (`use_multimesh`) ne sert qu'au banc (`forest_bench.gd`, `--near=multi`). Y remplir un tampon en GDScript coûte plus que les appels évités : 30 arbres, 4 µs un par un et 10 en tampon ; 150 arbres, 17 et 49 µs.

## Régler

| Nom | Où | Valeur | Effet |
|---|---|---|---|
| `relay`, `near_switch`, `brush_switch`, `clump_band` | `tree_stock.gd` | 70-94, 18-23, 28-36, 225-300 m | relais ; passage au maillage simple en forêt et en maquis ; bouquets |
| `SPLIT`, `BUSH` | `open_woods.gd` | 220-330, 345-420 m | blocs fins, arbustes |
| `SHRUB_LIMIT`, `LONE` | `open_woods.gd` | 220 m, 1,2 m | où s'arrêtent les arbustes sous le couvert ; ceux qui restent visibles |
| `SINK`, `_sink` | `open_woods.gd` | 1,6 et 0,4 | enfoncement du pied ; l'écorce lit `SINK` par `foot_sink` |
| `Rooted.LEAN_CODE` | `open_woods.gd` et `bark.gdshader` | 0,004 | pente rangée dans la taille des axes ; même valeur des deux côtés |
| `CELL`, `LOW_CELL` | `open_woods.gd` | 256, 128 px | finesse des photos |

## Vu et mesuré le 25/12/2026

Réglage « élevé », 1920x1080, 15 h, graine 1, planète générée et nouvelles couronnes (`8799dd7`), RTX 3060 Ti. Cap en degrés depuis l'est vers le sud. Images dans `out/essaim/dir-son/ruban/final/` (jetables).

| Image | Lieu, cap | Ce qu'on voit |
|---|---|---|
| `gorge.png` | (11370, 14410), 144° | l'entrée d'une gorge, parois nues, futaie sur les deux bords |
| `lisiere.png` | (27748, 26926), 208° | la lisière froide depuis la toundra : genévriers, bosquets détachés, puis la forêt |
| `maquis.png` | (1515, 23187), 250° | un versant de maquis à 100 à 300 m, fourrés, roche à nu, chênes en crête |

- **Recentrage** (`--ribbon=shots --ribbon-views=6`, 11370, 14410, 144°) : l'image d'après diffère de celle d'avant de 1,09 niveau sur 255, contre 1,00 entre deux images sans recentrage ; rien ne saute à l'œil. Le moteur calcule les vecteurs de mouvement avec l'œil de l'image d'avant : sans `LEAP` (`forest_skins.gd`), tous les arbres étaient flous une image.
- **Feuilles blanches à contre-jour** : une carte vaut un rameau entier et n'a qu'une normale ; au ras du soleil, son reflet montait à celui d'une feuille vue par la tranche. `forest_skins.gd` borne ce reflet (0,06) pour les arbres seulement, `leaf_light.gdshaderinc` est inchangé. Atténué, pas supprimé : à contre-jour, des touffes pâles restent sur les chênes verts du maquis, plus nombreuses avec les couronnes de `8799dd7` (`final/maquis.png`, au centre).
- **Banc** : taïga, tempéré et maquis `FOREST: PASS` ; sol visible du maquis 21 % ; écart de lumière au relais en taïga -3,5 % (nouvelles couronnes).
- **Chargement** : environ 8 s d'essences et de photographies, puis les arbres autour du joueur avant qu'il ne voie.
- **Pied** : sur 7 705 vrais arbres posés pendant une course de 600 m, 110 sont à plus de 25 cm de la hauteur du semis, donc de leur silhouette (1,4 %, ancienne carte ; 0,1 %, 14 sur 10 824, depuis la gorge de la nouvelle).

## Limites

- Le sol sous les bois est la mousse de la plaine : vert trop vif, sans racines, ni herbe, ni litière propre à l'essence. Cela jure surtout en maquis, où le sol devrait être sec et clair.
- Au-delà de l'anneau moyen (768 m par morceau, 3 x 3) il n'y a plus d'arbres.
- Les arbustes sous le couvert disparaissent entre 187 et 277 m, chacun à sa distance et en fondu sur 24 m ; aucun bouquet ne les remplace.
- Les bouquets du maquis sont dix photographies tirées de la graine : leur épaisseur, donc le sol visible au loin, varie avec le tirage. Sur le banc (graine 6200), un autre tirage du même semis faisait passer le sol visible de 22 à 26 %.
- L'ombre du couvert est une carte par morceau : elle ne passe pas d'un morceau à l'autre, un bord peut se voir.
- Pas de collision : le joueur et la caméra traversent troncs et feuillages.
- Un arbre revu après un tour du monde n'a pas forcément la même teinte.
- Pas prouvé : la nuit, la pluie, un long trajet, la mémoire occupée, la limite des arbres vue de loin, le jeu en main. Les images du monde n'ont pas été vues par le `juge`.
