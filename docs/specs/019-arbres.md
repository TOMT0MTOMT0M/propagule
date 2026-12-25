# 019 — Les arbres, de près et de loin, sur un banc

Écrite le 23/12/2026 par `dir-son`, à la demande du producteur. Prépare le lot 4 de la [spec 017](017-monde-ouvert.md) sans attendre le monde. Suit l'[ADR 0005](../adr/0005-monde-continu.md) : vrais arbres sous 82 m, silhouettes par morceau au-delà. Photos : [arbres.md](../references/arbres.md).

## But

Une forêt dense et vraie, dont on connaît le prix, prête à être branchée dans le monde ouvert.

## Règles

1. **Trois biomes, sept essences** : taïga (épicéa, pin sylvestre, bouleau), forêt tempérée (hêtre, chêne), maquis (chêne vert, pin d'Alep). Plus un ou deux arbustes par biome.
2. **Densité** : le plancher de la spec 017, jamais moins. Taïga et forêt tempérée : 200 arbres et 150 arbustes à l'hectare. Maquis : 40 arbres et 1 200 arbustes à l'hectare, en fourrés troués de couloirs (décision 121 ; 8 et 60 avant).
3. **Port de forêt et port isolé** : au cœur du bois, tronc nu et couronne haute ; en lisière et seul, branches basses. Trois âges, un arbre sur quinze mort debout.
4. Trois variantes au moins par essence ; hauteur, inclinaison et teinte changent d'un arbre à l'autre.
5. Une écorce par essence, reconnaissable à 5 m : orange du pin, blanc du bouleau, gris lisse du hêtre, crevasses du chêne.
6. **Passage à 82 m** : en avançant à 6,6 m/s, on ne voit pas quel arbre change. Même hauteur, même teinte moyenne (écart de luminance moyenne sous 5 %), même silhouette.
7. À 500 m sur une pente, la forêt cache le sol et sa cime est dentelée.
8. Tout est calculé (formes, écorces, feuillages) ou CC0. La graine de la partie tire la place et la forme de chaque arbre (spec 017) : même graine, même forêt ; autre graine, autre forêt.
9. Rien de cela n'est une règle de jeu. L'obstacle du tronc est fourni comme donnée (position, rayon), pas branché.

## Fichiers

Tout est neuf, dans `godot/landscape/trees/` ; `cover.gd`, `shapes.gd` et `impostors.gd` ne changent pas dans ce lot.

| Fichier | Rôle |
|---|---|
| `species.gd` | table des essences et des biomes, maillages, matières (contrat ci-dessous) |
| `tree_forms.gd` | croissance des arbres |
| `bark.gdshader`, `textures/`, `tools/` | écorces et rameaux calculés |
| `forest.gd` | semis par morceau, réserve sous 82 m, silhouettes au-delà |
| `tree_shots.gd`, `tree_far.gdshader` | prises de vue et silhouettes |
| `forest_bench.gd` | banc : images et mesures |

```gdscript
# species.gd
static func of_biome(biome: String) -> Array[Dictionary]
#   {id, share (somme 1), shrub: bool, tall: Vector2 (m), gap (m), trunk (m, rayon à 1 m de haut)}
static func variants(id: String) -> int
# rang 0 : moins de 20 m ; rang 1 : 20 à 82 m, et ombres. Surface 0 bois, surface 1 feuillage.
# Couleurs de sommet comme Shapes.tree : r profondeur dans la couronne, g souplesse, b tirage par rameau, a phase.
# `rng_seed` : graine de la partie ; elle change la forme, jamais l'essence, le port ni le nombre de variantes.
static func mesh(id: String, variant: int, rank: int, rng_seed := 0) -> ArrayMesh
static func skins(id: String) -> Array[ShaderMaterial]   # [bois, feuillage]
```

**Morceaux** : 192 m, ceux de l'anneau fin du sol. Au-delà de 384 m, les silhouettes se regroupent par 4 × 4 (768 m, l'anneau moyen).

## Hors périmètre

Le branchement dans le jeu (lot 4 de la spec 017), le sol des biomes, la collision, l'abattage, les saisons, les autres biomes.

## Preuves de fin

- Une planche : trois biomes × 5 m, 50 m et 500 m, « élevé », 15 h, 1080p.
- Un passage de 82 m filmé en images, et l'écart de luminance chiffré.
- Le coût, mesuré avec et sans la forêt dans le même processus, en « élevé » et en « ultra » : forêt entière autour de la caméra, un hectare proche seul, silhouettes seules ; triangles, appels, mémoire vidéo. Sur 1 km² (20 000 arbres), à refaire avec `dir-technique` machine au calme.
- Deux graines côte à côte : deux forêts différentes, même densité.
- Avis du `juge`, deux itérations au plus.

## Premières mesures (23/12, à refaire au calme)

Banc seul, taïga à 207 arbres et 151 arbustes à l'hectare, « élevé », 1080p, temps de carte, 144 images par état, avec et sans la forêt dans le même processus. D'autres fenêtres tournaient. Le banc n'a ni herbe, ni rivière, ni faune : ce n'est pas le coût du jeu complet.

| Cas | Coût ajouté | Fiabilité |
|---|---|---|
| Forêt entière, caméra dans le bois | 2,3 ms | polluée (interquartile de 15 %) ; écart stable d'un cycle à l'autre, 2,27 à 2,35 |
| Forêt entière, face au versant | 0,5 ms | à confirmer |
| Un hectare proche, seul | 1,9 ms | serrée |
| Silhouettes seules | 0,55 à 0,8 ms | à confirmer |
| Ombres des arbres | 0,7 ms | serrée |

Mémoire vidéo : + 350 Mo. Dans le bois : 1,17 M de triangles et 781 appels, contre 0,32 M et 183 sans la forêt. **Jamais mesurés** : « ultra », 1 km², forêt tempérée et maquis.

## Risques

- **Le coût** : 420 arbres sous 82 m contre 65 aujourd'hui. Si la cible de 30 images par seconde casse, on optimise dans cet ordre : géométrie du rang 1, ombres, tri par morceau, relais plus proche en forêt fermée. Jamais la densité.
- Les feuilles en cartes à découpe coûtent en surdessin plus qu'en triangles : à mesurer séparément.
