# Écorce (`bark.gdshader`)

**Ce qu'il fait.** Une texture d'écorce calculée par essence, une seconde écorce fondue selon `COLOR.g` (haut orange du pin, pied noir du bouleau), de la mousse au pied côté nord, le mouillé, la neige et le givre. Le tronc plie avec le vent comme le feuillage. Shader inchangé dans le lot « lointains » : seules les textures et les couleurs de sommet ont changé.

| Paramètre | Rôle |
|---|---|
| `bark_color`, `bark_normal` | tableaux de textures (couleur + hauteur ; normale + rugosité) |
| `layer_main`, `layer_second`, `layer_dead` | couches de l'essence, du haut ou du pied, du bois mort |
| `moss` | quantité de mousse |
| `sway`, `tint` | souplesse, teinte |

**Couleurs de sommet** (`tree_forms.gd`) : r clarté, g seconde écorce, b bois fin, a bois mort. Le bois s'assombrit peu à peu dès la moitié du fût, jusqu'à 0,36 dans la couronne (`wood_shade`, 0,26 pour l'épicéa), les branches à 0,75 de plus : elles vivent à l'ombre de leurs feuilles et ne font plus de barres blanches en lisière.

**Textures** (`tools/tree_textures.py`, tuile de 0,8 m sur 1,6 m). Chêne et bas du pin : la couleur suit la profondeur du sillon (`furrow`), du brun au gris, sans trait dessiné ; largeur et tracé des sillons varient, le fond reste éclairé. Reliefs ramenés de 30 à 20-24 mm. Écailles de l'épicéa plus petites et moins ombrées. Hêtre assombri, lichen à bord fondu et peu contrasté ; bois mort gris moyen au lieu de blanc.

**Images de référence** : `out/essaim/dir-son/couronnes/img/final/temperate-5m-eleve.png` (hêtre, chêne), `taiga-5m-eleve.png` (pin, bouleau, épicéa).

**Coût** : compris dans celui de la forêt (2,3 ms dans le bois, spec 019, mesure polluée) ; jamais isolé.

**Pied** (`tree_forms.gd`, `Wood.tube`) : les racines sont des renflements de la peau du tronc (`roots`, `stout`), plus des tubes ajoutés ; normales recalculées sur la forme, anneaux serrés sous 0,7 m, prolongés de 35 cm sous le sol.

**Défaut connu** : la texture s'étire sur les renflements du pied.
