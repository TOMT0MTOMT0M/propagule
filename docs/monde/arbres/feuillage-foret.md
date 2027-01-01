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

**Textures** (`tools/tree_textures.py`). Couches 6 à 13 : épicéa, bouleau, feuille ovale, pins, hêtre, chêne, chêne vert, genévrier.

- Les couches 9 à 13 ont **quatre cases de 512** (`CELLS` dans `species.gd`) : deux rameaux de près en haut, deux branches entières en bas pour le maillage simple (20 à 94 m). Les feuilles y sont à leur taille réelle dans les deux cas (hêtre 7 cm, chêne 10 cm, chêne vert 5 cm, aiguille de pin 5 cm). Avant, le maillage simple agrandissait la carte et ses feuilles avec elle.
- **Bords** : réduction pondérée par la découpe, couleur des feuilles voisines étalée dessous. L'ancienne division par la découpe éclaircissait le bord de 1,5 fois et cernait chaque touffe d'un liseré vif.

**Un arbuste qu'on voit seul** (genévrier) : la forme `shrub` à tiges (`_shrub` sans `form`) pose ses cartes le long de quelques tiges écartées ; avec de grandes cartes et un sol ras, on lit un cactus : tiges nues, palettes à bord net. La forme `ball` des buissons du maquis, avec une texture à silhouette déchiquetée (pousses en tous sens, sans tige visible), donne une masse. Ne pas prêter à un arbuste la feuille d'un arbre (le genévrier portait la branche plate de l'épicéa).

**Une touffe est une masse** (`tree_forms.gd`, `Plant.heap`) : normales et ombre partent du centre de la touffe, claires dessus et dehors, sombres dessous et vers la branche. Teinte tirée par touffe, à 0,05 près par carte.

**Uniformes de `foliage.gdshader`**, réglés par `species.gd` pour les arbres ; leurs valeurs par défaut laissent le reste du décor inchangé.

| Uniforme | Défaut | Arbres | Rôle |
|---|---|---|---|
| `tone_span` | 0,82 à 1,18 | 0,92 à 1,08 | écart de clarté entre rameaux |
| `mip_gain` | 0,16 | 0,08 | élargissement de la découpe au loin |
| `edge_fade` | 0,06 à 0,24 | 0,10 à 0,36 (cases) | effacement des cartes vues par la tranche |

**Relais** 70-94 m, tempéré, « élevé » : écart de clarté -2,1 % (seuil 5 %), surface -5,0 %.

**Trames de points, deux sortes.** Contre le ciel, autour des épicéas : c'est le relais entre maillage détaillé et maillage simple (18-23 m), la silhouette du second dépassant celle du premier. Relais repoussé à 45-53 m, le halo disparaît de ces arbres et passe sur ceux de 50 m. Sur les feuilles au soleil : la trame se voit aussi sur le banc d'aperçu, sans relais ni FSR. Le bruit du filtre d'ombre est soupçonné, pas prouvé : lire l'ombre 25 cm plus loin n'a rien changé, l'essai est retiré.

**Images de référence** : `out/essaim/dir-son/couronnes/img/final/{taiga,temperate,maquis}-{5m,50m}-eleve.png` ; cause du blanchiment : `img/diag.jpg` (en haut à droite, sans reflet).

L'ombre de ces arbres a sa propre matière : [ombre-des-arbres](ombre-des-arbres.md).

**Coût.** Quelques opérations par pixel, non mesurées (décision 119). Triangles : 14 000 et 1 400 au plus par arbre, 2 200 et 300 par arbuste, tenus (`tools/check_budgets.gd`). Trois couches de texture de plus : environ 32 Mo de mémoire vidéo (calculé, non mesuré).

**À faire ailleurs.** `foliage.gdshader` sert aussi aux arbres de la rive, qui ont sans doute le même défaut : y mettre un uniforme « part de ciel vu » (1 par défaut) rendrait le bloc `LEAF` inutile.
