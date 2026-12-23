# Le sol de près : semis du sous-bois

Ce que le joueur voit entre les touffes d'herbe : galets, brindilles, feuilles mortes, coussins de mousse, bois mort, plantes comestibles, insectes. Décor seulement : rien n'est un état du serveur. Références réelles : `docs/references/sol-de-pres.md`.

## Fichiers (`godot/landscape/`)

| Fichier | Rôle |
|---|---|
| `undergrowth.gd` | Le semis : familles, densités, portées, carte des feuillages, bois mort, mousse au pied des souches, plantes comestibles |
| `litter_forms.gd` | Les maillages : galets, brindilles, feuilles, coussins de mousse |
| `shaders/prop_body.gdshaderinc` | Leur matériau, et la règle qui décide où chaque exemplaire paraît ; trois variantes : `prop` (immobile), `prop_leaf` (feuilles trouées), `prop_live` (insectes, plantes qui balancent). Pourquoi : [passes-et-ordre-de-dessin.md](passes-et-ordre-de-dessin.md) |
| `glsl_textures.gd` | La texture calculée de mousse (couche 1 de `mat`, lue aussi par le sol et les roches) |

## Familles

Distances à la qualité « élevé », créature de 72 cm. « Près » a la forme fine, « loin » la forme allégée qui prend le relais.

| Couche (`detail_layers.gd`) | Ce que c'est | Densité près / loin (paquets par m²) | Portée près / loin (m) | Plage de taille |
|---|---|---|---|---|
| `litter` | feuilles mortes (11 / 9 par paquet), entières, dentées ou lobées | 7 / 6 | 4,5-6 / 11-15 | échelle < 0,70 |
| `litter` | coussins de mousse (3 par paquet) | 1,6 / 1,6 | 5-6,5 / 12-16 | échelle < 0,70 |
| `twigs` | branchettes à écorce, fourchues, bouts cassés | 2,2 / 1,6 | 7-9 / 12-17 | échelle < 0,74 |
| `pebbles` | galets et éclats à demi enterrés, plus du gravier près | 3,5 / 2,2 | 3,8-5 / 9-13 | échelle < 0,82 |
| `drift` | laisses grises au fil de l'eau | 5 | 12-17 | échelle < 0,72 |
| `fauna` | scarabées (inchangés) | 0,35 | 6-9 | échelle < 0,56 |

Aucune de ces couches ne projette d'ombre. Les troncs, souches et branches tombées sont posés un à un par `_fallen_wood` ; les souches et troncs ont huit coussins au pied (cachés hors de la plage `litter`, portée 22 m).

## Où les choses poussent

Le test est dans `vertex()` de `prop.gdshader` (`niche` : 0 litière, 1 brindilles, 2 cailloux, 3 laisses, 4 insectes, 5 mousse).
- Litière : sous les feuillages (carte `canopy`) et dans les creux, par tas.
- Mousse : lieux ombrés, creux, humides ou rocheux, en plaques.
- Cailloux : au bord de l'eau, sur la roche, et en quelques plaques ailleurs.
- Brindilles : davantage sous les arbres.

Sous les grands arbres, `_shade_map` éclaircit aussi l'herbe (masque `glades`), pour qu'on voie le tapis de feuilles.

## Matières (`kind` du shader)

0 couleur de sommet (plantes, champignons, cassures), 1 roche (couches 2 et 5 de `mat`, triplanaire), 2 écorce (couche 7), 3 feuille (nervures, taches, trous calculés), 4 mousse (couche 1). Au bord de l'eau, les kinds 1 à 4 sont assombris et luisants.

## Plantes à manger

Les places, les quantités et la règle restent dans `undergrowth.gd` (`_food`, `_mushrooms`) ; les formes sont dans `godot/props/`, d'après la fiche [plantes-et-lichens.md](../references/plantes-et-lichens.md).

- **Arbrisseau à baies** : `plant_berry.gd` et `plant.gdshader`. Trois ports (étalé, dressé, penché), environ 400 feuilles et 42 baies, 5 000 à 5 200 triangles. Pruine, couronne sombre et contre-jour dans le shader.
- **Champignons** : `toadstools.gd` et `toadstool.gdshader`. Sept par touffe, trois âges, chapeaux ondulés, lamelles. La teinte vient de `cap` dans `place.gd`.
- **Lichen** : `lichen_buisson.gd`, le même modèle que celui du semis des petits objets.

## Réglages

- Aucune clé de profil nouvelle. `density` règle le nombre d'exemplaires et `spread` les portées (elles passent par `cover.gd`).
- Uniforms : `kind`, `niche`, `variation`, `enter` (début du relais d'une forme « loin », en parts de sa portée), `canopy`, `layers`, `layer_detail`.
- Densités et portées : `_litter()` dans `undergrowth.gd`. Formes, teintes, tailles : `litter_forms.gd`.
- Changer `glsl_textures.gd` recalcule les textures au lancement suivant.

## Capturer

Scène seule : `godot --path godot res://scenes/landscape_proof.tscn -- --shots=<dossier>`. Les gros plans de ce lot viennent d'un outil jetable non versionné : `out/essaim/dir-monde/sol/tmp/sol_run.sh <dossier> [vues]` (vues `arbre`, `pres`, `berge`, `rase`, `sol`, `souche`, `creature`). Toujours avec fenêtre ; lire le log.

## Limites

- Aucune mesure de temps d'image. Les maillages de près (galets, feuilles) envoient beaucoup de sommets, y compris pour les exemplaires écartés par le shader : à mesurer en premier.
- Feuilles encore un peu anguleuses à moins de 1 m, et plates vues de loin.
- Les objets suivent la hauteur et la pente lues dans les cartes, pas le maillage du terrain : un gros galet peut flotter de quelques centimètres sur une bosse.
- Le dessus des souches reste lisse ; leur écorce et leurs racines moussues viennent de `solid.gdshader`, hors de ce lot.
- Arbrisseaux à baies et champignons (refaits le 23/12, voir ci-dessous) : baies à facettes de tout près, tiges trop parallèles au pied, chapeaux qui se coupent parfois dans une touffe. Le coût en images par seconde n'est pas mesuré.
- Vu sur le seul lieu `low_streets`, de jour, qualité « élevé ».
