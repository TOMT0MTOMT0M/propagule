# Triangles de la rive

Combien de triangles la rive dessine par image, ce qui les réduit, et comment le mesurer.
Le plan d'origine est dans [reduire-les-triangles](../references/reduire-les-triangles.md).

## Compter et comparer

```
godot --path godot --script res://landscape/tools/tri_count.gd -- --site=low_streets --quality=2
    --count=<fichier.txt>   triangles par famille (vue, ombres) à cinq points de vue
    --grab=<dossier>        captures 1920×1080 aux mêmes points de vue
    --ab                    deux prises par vue : géométrie d'« ultra », puis du profil demandé
    --revert=cle,cle        une prise par clé remise à sa valeur d'« ultra » (pour isoler un défaut)
    --views=depart,milieu,large,rase,eau
```

Une famille est retirée par `layers = 0` (vue et ombres) et l'écart est noté. Le reste non attribué est
nul. Ne jamais passer `--shots=` à cet outil : la scène le lit aussi et lance ses propres captures.
Ce sont des comptes, pas des temps : les images par seconde restent à mesurer avec `bench.gd`.

## Clés de profil

`PROFILES` de `landscape_proof.gd`, listées dans `GEOMETRY_KEYS` ; appliquées par `apply_geometry`.
Elles ne sont pas dans les options du joueur.

| Clé | Ce qu'elle fait | bas | moyen | élevé | ultra |
|---|---|---|---|---|---|
| `lod_px` | seuil des niveaux de détail automatiques (px) | 2,0 | 1,5 | 1,5 | 1,0 |
| `blade_lod` | brins et fougères à moins de segments ; touffes lointaines à brins moins nombreux et plus larges | oui | oui | oui | non |
| `litter_lod` | feuilles, galets, brindilles, mousse allégés | oui | oui | oui | non |
| `plant_shade` | portée (m) du double d'ombre des roseaux et fougères ; 0 : la plante projette elle-même | 10 | 12 | 16 | 0 |
| `grass_shade` | fin de l'ombre de l'herbe (m) | 11 | 12 | 11,5 | 17 |
| `prop_shade` | portée (m) de l'ombre des comestibles | 10 | 12 | 14 | 45 |
| `far_cells` | cases par dalle du terrain lointain | 64 | 64 | 64 | 128 |
| `ground_proxy` | ombre du sol proche portée par une grille grossière, 35 cm plus bas | oui | oui | oui | non |
| `river_lod` | blocs noyés sans ombre, blocs à `lod_bias` 0,5 | oui | oui | oui | non |
| `shadow_proxy` | ombre du béton, des gros rochers et des pièces du lieu par un double à `lod_bias` 0,25 | oui | oui | oui | non |
| `caster_min` | rayon sous lequel une pierre ne projette pas d'ombre (m) | 0,18 | 0,18 | 0,18 | 0,12 |

`bas` et `moyen` n'ont pas d'ombres d'herbe ni de plantes (`blades` à faux) : `plant_shade` et
`grass_shade` n'y comptent pas.

## Sans clé (image identique)

Chaque touffe est écartée par son shader quand son tirage dépasse la couverture du terrain. Les tuiles
d'herbe, de roseaux et de fougères ne reçoivent donc que le préfixe utile (0,25, 0,5, 0,75 ou 1) selon
la couverture maximale de la tuile (`ground.cover_cells`, qui recopie `meadow` de
`ground.gdshaderinc` et les règles de `grass.gdshader` et `foliage.gdshader`). **Toute modification de
ces règles dans un shader doit être reportée dans `cover_cells`**, sinon des trous apparaissent.

La table coûte environ 0,2 s au chargement (`TRI: cover_cells` dans le journal de l'outil).

Fichiers : `landscape/cover.gd` (préfixes, maillages allégés, doubles d'ombre des plantes), `ground.gd`
(table de couverture, dalles lointaines, ombre du sol), `undergrowth.gd` et `litter_forms.gd` (sol de
près, comestibles), `river.gd`, `remains.gd` et `features.gd` (doubles d'ombre du béton, des rochers et
des pièces), `landscape_proof.gd` (clés), `tools/tri_count.gd`.

Images : `out/essaim/dir-monde/triangles/paire-*.png` (à gauche la géométrie d'« ultra », à droite
« élevé », même passe, temps des shaders arrêté). L'élagage par couverture, sans clé, est actif des deux
côtés ; les images d'avant le lot sont dans `avant/` (nuages non figés, à comparer avec prudence).

## Résultats (élevé, 1080p, low_streets)

Total moteur, ombres comprises, en millions (`compte-avant.txt`, `compte-apres.txt`) :

| Point de vue | avant | après |
|---|---|---|
| depart | 18,5 | 10,0 |
| milieu | 17,7 | 9,4 |
| large | 11,2 | 6,1 |
| rase | 17,1 | 9,2 |
| eau | 17,7 | 9,5 |

| Famille (avant > après) | depart | eau | large |
|---|---|---|---|
| herbe (near, mid, far, sweep) | 4,14 > 2,87 | 3,39 > 2,25 | 2,37 > 1,71 |
| ombre d'herbe | 0,74 > 0,44 | 0,74 > 0,38 | 0,15 > 0 |
| fougères (ombres comprises) | 3,70 > 0,99 | 3,62 > 1,05 | 2,70 > 0,71 |
| roseaux (ombres comprises) | 2,13 > 0,84 | 1,94 > 0,97 | 1,49 > 0,76 |
| sol de près (litière, galets, brindilles…) | 3,23 > 2,08 | 2,53 > 1,62 | 0,55 > 0,36 |
| terrain | 1,56 > 0,56 | 1,60 > 0,59 | 1,64 > 0,60 |
| béton et lierre | 1,05 > 0,83 | 0,80 > 0,43 | 0,45 > 0,45 |
| pièces du lieu | 0,81 > 0,58 | 1,27 > 0,87 | 0,86 > 0,69 |
| rochers, cailloux, blocs | 0,24 > 0,06 | 0,48 > 0,15 | 0,10 > 0,03 |
| arbres et buissons | 0,50 > 0,50 | 1,17 > 1,17 | 0,75 > 0,75 |
| comestibles et bois mort | 0,41 > 0,21 | 0,14 > 0,04 | 0,10 > 0,03 |

## Ce qui reste (objectif : moins de 8 M)

Il manque 1,4 à 2 M aux vues rapprochées. Aucune piste restante n'est sans effet visible :

1. arbres et buissons (1,2 M au bord de l'eau, non touchés) : doubles d'ombre allégés des versions
   `rough`, ou niveaux de détail dans `shapes.tree` ;
2. `plant_shade` de 16 à 12 m (environ 0,3 M), sous-bois moins ancré au loin ;
3. options existantes du joueur : densité de l'herbe 0,85 à 0,7, portée des ombres 190 à 130 m
   (0,5 à 1 M chacune), herbe plus claire et relief lointain plus plat.

## Limites

- Comptes pris sur un seul lieu (`low_streets`), par temps sec, à l'échelle 0,47.
- Les images par seconde n'ont pas été mesurées.
- Captures figées : le popping en mouvement (bascule d'ombre à 16 m, niveaux de détail) n'est pas vu.
- Les doubles d'ombre ajoutent des nœuds (béton, pièces du lieu, comestibles, deux familles de tuiles) :
  plus d'appels de dessin dans les ombres.
