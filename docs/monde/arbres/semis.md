# Le semis des bois et du maquis

Écrit le 25/12/2026 par `dir-son` (lot « maquis »). Code : `godot/landscape/trees/forest.gd`. Spec : [019](../../specs/019-arbres.md). Photos : [arbres.md](../../references/arbres.md). Banc seulement : rien n'est encore branché dans le jeu.

## Ce que fait le semis

Tout sort de la graine de la partie : même graine, même semis ; autre graine, autre semis. Le banc imprime une empreinte (`sowing print`) pour le vérifier.

### Taïga et forêt tempérée

- Une grille tirée au sort (`_grid`), 200 arbres et 150 arbustes à l'hectare au moins, essences par taches.
- **Lisière déchirée** (`_clear`) : le bord donné par l'hôte est décalé par un bruit ; il avance et recule de 5 à 20 m environ.
- **Devant le bois** (`_fringe`) : arbres isolés jusqu'à 22 m, surtout jeunes ou bas branchus, et un ourlet d'arbustes à moins de 7 m du bord.

### Maquis

- **Pièces de fourré** (`room`) : de grandes cellules déformées d'environ 36 m. Leurs bords sont des couloirs de 1,5 à 5 m qui se rejoignent ; quelques-uns sont bouchés. Un second bruit ouvre des clairières. La fonction rend la distance au bord, en mètres : positive dans le fourré, négative sur un passage.
- **Cœur** : lentisque, arbousier et bruyère, un pied par case de 2,35 m, par taches d'une même essence.
- **Ourlet** : ciste et lavande, gris et bas, au bord des passages et dans les clairières.
- **Arbres** : groupes de 0 à 7 tous les 23 m, chêne vert trois fois sur quatre.
- **Terrain ouvert du banc** : garrigue basse (coussins gris, îlots de grands arbustes), jamais nue.
- **Au loin** : au-delà de 225 à 300 m, une carte montre un bouquet de cinq ou six arbustes photographiés ensemble. Mêmes pièces, mêmes taches d'essences. Chaque arbuste s'efface à sa propre distance pendant que les bouquets apparaissent.

## Réglages

| Nom | Valeur | Effet |
|---|---|---|
| `DENSITY` | maquis 40 arbres, 1 200 arbustes à l'hectare | plancher : le banc échoue 4 % en dessous |
| `ROOM` | 36 m | taille d'une pièce de fourré |
| `THICKET` | 470 m | rayon des arbustes semés un à un |
| `CLUMP_CELL` | 4,6 m | pas des bouquets lointains |
| `clump_band` | 225 à 300 m | relais entre arbustes et bouquets |
| `near_switch` | 28 à 36 m dans le maquis, 18 à 23 m ailleurs | passage au maillage simple |

## Mesures (graine 6200, « élevé », 25/12/2026)

| | Mesure | Cible |
|---|---|---|
| Arbres, arbustes à l'hectare | 47 et 1 806 | 40 et 1 200 |
| Sol couvert au cœur des fourrés | 84 % | plus de 70 % |
| Sol couvert sur tout le maquis | 63 % | |
| Passages et clairières | 24 % | |
| Sol visible sur le versant à 500 m | 19 % | 25 % au plus |
| Durée du semis | 4,5 à 6,6 s | 15 s |

La couverture vient de l'emprise moyenne des feuillages, calculée sur les maillages, pas d'une photo aérienne. Le sol visible est compté sur l'image : le banc peint le sol en rose et compte les pixels.

## Lancer

`forest_bench.tscn -- --biome=maquis --quality=2 --shots=<dossier>`, avec `--clumps` pour comparer arbustes seuls et bouquets, `--seeds=a,b` pour deux graines.

Le sol du banc est `godot/landscape/trees/bench_ground.gdshader` : litière et mousse sous le bois, pré ailleurs. Banc d'essai seulement, posé par `forest_bench.gd`. `dry` (1 dans le maquis) donne la terre ocre, les cailloux et la paille ; `mark` peint le sol en rose pour le compter ; `far_shade` assombrit le sol sous le couvert au-delà du relais.

Images de référence : `out/essaim/dir-son/maquis/final/` (5, 50 et 500 m) et `out/essaim/dir-son/maquis/avant-apres.jpg`.

## Limites

- L'œil doit rester à moins de 170 m du centre du semis : au-delà, un anneau sans arbustes apparaît entre les pieds semés un à un et les bouquets. Le branchement dans le monde devra semer par morceaux autour du joueur.
- **Coût jamais mesuré** : plusieurs milliers d'arbustes proches, chacun son nœud.
- **`--walk` échoue dans le maquis** (écart de luminance de -12,9 % pour 5 % permis). Le contrôle compte aussi des pixels de sol clair, qui scintillent d'une image à l'autre. Sur les seuls pixels verts, l'écart mesuré à part est de +1,3 %. Le masque du contrôle est à refaire.
- Bouquets contre arbustes seuls, à 275-320 m : écart de luminance de -2,5 %. Le relais n'a pas été filmé en marchant.
- Ni herbe ni paille en volume : la paille n'est qu'une couleur du sol.
- Les arbustes sont dans `obstacles()` comme les arbres : à trier avant de brancher la collision.
