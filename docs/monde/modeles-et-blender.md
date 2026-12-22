# Modèles de la rive : rochers, vestiges, gîtes, et Blender

Page écrite le 22/12/2026. Elle décrit l'arbre de travail de ce jour (non commité au moment de l'écriture).

## Ce que fait le système

Tout est calculé au chargement du paysage, rien n'est modélisé à la main. Les objets sont posés sur le relief (`ground.height`), penchés comme le sol, sans se traverser. Décor seulement : aucune règle de jeu.

## Fichiers (sous `godot/landscape/`)

| Fichier | Rôle |
|---|---|
| `glsl_solids.gd` | Champs de distance (calcul GPU) : bloc rocheux, galet, dalle, socle, mur. |
| `shapes.gd` | Maillage des champs (`surface`, qui ne garde que le plus gros morceau), `boulder` (bloc ou éclat), `floe` (plaque, glaçon), `gnarl` (racine, branche, membrure), `tube`, arbres. |
| `remains.gd` | Rochers, galets, débris, vestiges, lierre ; registre des emprises au sol et règles de pose. |
| `features.gd` | Signes d'un lieu : glaces, sel, basalte, tuyaux, mine, ville, lueurs. |
| `shelter.gd` | Les gîtes, un par type de lieu (`Place.get_value("shelter")` : stump, log, roots, ice, salt, adit, columns, wreck, tank, ruin). |
| `matter.gd` | Matières minérales et grappes de sel (hors de ce lot). |

Le gîte est placé par `godot/shore/den.gd`, qui appelle `landscape_proof.build_shelter`.

Les champs de distance sont mis en cache dans `user://landscape_<empreinte>_solids.bin`. L'empreinte couvre la source GLSL et le plan des formes : toute retouche refait le calcul au chargement suivant.

## Règles de pose

- `Remains.seat(point, rayon, suivi)` rend le repère d'un objet posé : penché comme le sol (part `suivi`, 0,8 par défaut) et abaissé au plan le plus bas trouvé en 8 points sous son emprise.
- **Aucun jour sous les pierres** : `Remains.daylight(maillage, repère, marge)` donne de combien descendre un bloc pour que tout le plus grand contour de sa moitié basse (20 secteurs) entre en terre. Utilisé par les rochers, les débris, les glaces, les pierres luisantes et les pierres des gîtes. Le champ `rock` ajoute une jupe qui s'évase vers le bas. Un bloc de plus de 0,45 m qui tomberait sur une paroi (normale.y < 0,80) ou disparaîtrait aux trois quarts est assis après coup, sur place ou au pied de la pente.
- `Remains.settle_piece(nœud, part)` descend une dalle ou un mur jusqu'à ce que la part voulue de son dessous touche terre (0,7 par défaut).
- Rochers : au-dessous de 0,16 m ce sont des galets ; deux pierres ne s'interpénètrent pas ; les gros blocs sont plus enterrés.
- `Remains.claim(point, rayon)` réserve la place d'un gros objet (les petites pierres dessous sont retirées, faux si un autre gros objet y est). `Remains.clear(point, rayon)` vide une place.
- Au moment de bâtir le gîte, `shelter.gd` vide un disque de 3,6 m autour de lui et 2,2 m devant l'entrée (rochers et signes, pas les vestiges).
- Dans un gîte : `Kit.stone` pose une pierre sur le relief et refuse le chevauchement ; `Kit.scree` fait l'éboulis de pied ; `Kit.lay` couche une plaque sur la pente.
- `Kit.limb(b, points, départ, fin, côtés, rugosité, équarri)` : rugosité 1 = racine noueuse, 0,3 = bois équarri ou métal ; équarri 0 = rond, 1 = barre.

## Arbres et front de glace

- Pied des troncs : `Shapes._root_flare` (six départs de racines qui plongent sous terre, teinte assombrie au pied). Tirage à part, la ramure d'une graine ne change pas. Vaut pour les arbres de `cover.gd` et les arbres morts de `features.gd` ; les buissons n'en ont pas.
- Glacier des sites froids : `Features._ice_front`. Une seule langue au bout amont de la vallée (`z` vers -128 à -142), bâtie par `_ice_tongue` : face en piliers de largeurs inégales séparés par des crevasses, séracs et pans écroulés, puis surface qui remonte sur 170 m avec moraines. Deux flancs de roche enneigée (`_valley_side`) la tiennent. Glaçons et blocs de moraine au pied. Tirage par la graine du lieu (`Place` `noise`). Couleurs par sommet, matière standard (grain projeté sur la roche), sans ombre portée (la carte d'ombre rayait la face). Fiche : `docs/references/front-glaciaire.md`.

## Lancer et capturer

```
godot --path godot --script res://landscape/tools/sites_shot.gd -- --site=<id> --out=<dossier> --views=rive,large,gite
```

Script des captures avant/après de ce lot (vues de près, caméras mémorisées par site) : `out/essaim/dir-monde/modeles/tmp/shot.gd` et `run.sh <dossier> <sites...>` (variable `VIEWS`, `OLD=1` pour remonter l'ancien gîte). Ces fichiers sont jetables et non versionnés.

Recherche de jour sous les pierres sur les pentes, et compte des pierres en défaut : `out/essaim/dir-monde/modeles/tmp/pente.sh <sites...>` (jetable). Pieds d'arbres : `arbre.sh`.

Sites : `low_streets`, `meltwater_pool`, `red_pit`, `chimneys`, `brine`, `sunken_marsh`, `white_lagoon`, `iridescent_slick`, `two_water_lake`, `silent_ring`.

## Réglages

Pas de nouvel uniform ni de clé de profil. Densité et taille des pierres : clés `rocks` et `rock_size` de `place.gd`. Détail au loin : niveaux générés par `ImporterMesh.generate_lods`, `lod_bias` et `visibility_range_end` par pierre.

## Blender

Exécutable : `T:\blander\blender.exe` (5.0.1), en ligne de commande, sans module ni serveur. Tout régénérer, depuis la racine du dépôt :

```
"T:/blander/blender.exe" --background --python tools/blender/rocks.py
```

Sortie : `godot/landscape/models/rock_0..4.glb` et `pebbles_0.glb`, deux niveaux par fichier (`_LOD0` sous 3 000 triangles, `_LOD1`), UV, couleur par sommet (R = creux, lu par `solid.gdshader`), rayon proche de 1, origine au niveau du sol.

**Ces GLB ne sont pas utilisés par le jeu.** Ils servent d'essai (voir les limites).

Ajouter un modèle : écrire une fonction dans `tools/blender/` qui crée ses objets `<nom>_LOD0` et `<nom>_LOD1` avec l'attribut de couleur `cavity`, appelle `export(nom)`, en partant de `fresh()` ; graine fixe, aucune source tierce. Côté Godot, lire le maillage `_LOD0` avec `GLTFDocument` ou par import.

## Limites connues

- Bloc posé au bord d'une berge raide : son dessous peut rester visible au-dessus de l'eau, vu de très près et d'en bas.
- Les trous rongés des coques et citernes suivent la grille du maillage (bords en escalier).
- Vestiges en béton : de loin, ils se lisent encore comme des masses rongées plus que comme des murs.
- L'herbe et le sous-bois ne savent rien des gîtes ni des pierres : des brins les traversent (`cover.gd`, `undergrowth.gd`).
- Les galets de rivière (`river.gd`) et le sous-bois ne passent pas par le registre d'emprises.
- Glacier : facettes visibles vu de près ou de haut, pas de texture fine sur la glace ; les flancs de roche restent plus anguleux que le relief du terrain ; rien du côté aval.
- Gros blocs de berge : ceux que la paroi refuse (normale.y < 0,72, ou enfoncés aux trois quarts) descendent la pente jusqu'à trouver une assise (`Remains._seat_block`), posés après les autres pierres, qui ne bougent pas.
- La glace et la neige (`matter.gd`) restent des matières unies.
- Aucune mesure d'images par seconde. À surveiller : le gîte de racines et les galets plus nombreux.

## Rocher de berge de `low_streets` (22/12, second chantier du soir)

Le gros rocher moussu du premier plan avait disparu depuis le lot modèles. Cause probable : il n'était pas refusé par la pose mais redistribué — le lierre (`remains.gd`, `_creepers`) tire un nombre variable de hasards dans le même générateur avant `_scatter_rocks`, et plus aucun gros bloc n'était candidat à cet endroit. Il est maintenant posé à la main, assis, sans tirage : liste `bank_boulders` du lieu dans `place.gd`, lue au début de `_scatter_rocks`. Limites : moins moussu que l'ancien ; creux de terrain marqué autour, vu de près ; tant que le lierre et les pierres partagent un générateur, une retouche du lierre peut encore déplacer d'autres pierres (leur donner des générateurs séparés). Paire : `out/essaim/dir-monde/sol-soir/paires/rocher-berge.png` ; vues `rocher` et `rocher_pres` ajoutées au banc du soir.
