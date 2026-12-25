# Matières de la forêt (`forest_skins.gd`)

**Ce qu'il fait.** Prend une matière d'arbre existante (`foliage.gdshader`, `bark.gdshader`) et en tire, sans toucher au fichier d'origine :

- `faded` : la même, dessinée seulement entre deux distances (relais entre niveaux de détail) ;
- `photo(source, passe)` : à plat, pour `tree_shots.gd`. Passe 0 couleur, 1 normale, 2 ciel vu et lumière à travers.

**Ce que la forêt change aux feuilles** (bloc `LEAF`, dans les deux versions) :

- **Reflet du ciel presque supprimé.** Les arbres ne sont ni dans la lumière globale ni dans la sonde du ciel : sous le couvert, une feuille reflétait tout le ciel clair et virait au gris-bleu. C'était la cause du feuillage blanchi, prouvée en coupant `SPECULAR` seul. Une feuille du dedans voit d'autres feuilles : reflet × 0,06 ; au bord de la couronne × 0,16.
- **Lustre moins vif** (rugosité 0,72 au moins, sauf mouillé) : une carte entière n'a qu'une normale, elle s'allumait en blanc d'un coup face au soleil.
- **Dedans plus sombre** : occlusion × 0,75 au cœur. La profondeur vient de `COLOR.r`, écrite par `tree_forms.gd` : distance au bord **et** hauteur dans la couronne (bas à 0,3 en forêt, 0,62 en lisière).
- Vert désaturé de 20 %, faute du voile gris du reflet.

**La carrure** (bloc `PLACE`) : étirement par arbre, même formule que [tree_far](tree_far.md).

**Textures** : `leaf_spruce` et `leaf_pine` (`tools/tree_textures.py`) sont des rameaux à aiguilles fines, environ 2 cm pour l'épicéa et 5 cm pour les pins à la taille des cartes. La carte de détail déborde maintenant sous la découpe : son fond neutre laissait passer plus de lumière que la feuille et cernait chaque carte d'un trait clair.

**Images de référence** : `out/essaim/dir-son/lointains/img/final/{taiga,temperate,maquis}-5m-eleve.png` ; cause du blanchiment : `img/diag.jpg` (en haut à droite, sans reflet).

**Coût.** Quelques opérations par pixel, non mesurées (décision 119). Triangles : 9 000 et 900 au plus, tenus.

**À faire ailleurs.** `foliage.gdshader` sert aussi aux arbres de la rive, qui ont sans doute le même défaut : y mettre un uniforme « part de ciel vu » (1 par défaut) rendrait le bloc `LEAF` inutile.
