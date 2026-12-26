# Écorce (`bark.gdshader`)

**Ce qu'il fait.** Une texture d'écorce calculée par essence, une seconde écorce fondue selon `COLOR.g` (haut orange du pin, pied noir du bouleau), de la mousse au pied côté nord, le mouillé, la neige et le givre. Le tronc plie avec le vent comme le feuillage. Le pied est sali par la terre et l'humus.

| Paramètre | Rôle |
|---|---|
| `bark_color`, `bark_normal` | tableaux de textures (couleur + hauteur ; normale + rugosité) |
| `layer_main`, `layer_second`, `layer_dead` | couches de l'essence, du haut ou du pied, du bois mort |
| `moss` | quantité de mousse |
| `soil_reach` | hauteur la plus grande des langues de terre au pied (m), 0,25 par défaut ; 0 : rien |
| `foot_sink` | enfoncement du tronc par unité de pente (m), posé par `open_woods.gd` (`_tables`) ; négatif, le défaut : sol plat, pied tel quel (banc, photographies, jeunes arbres du sous-bois) |
| `sway`, `tint` | souplesse, teinte |

**Couleurs de sommet** (`tree_forms.gd`) : r clarté, g seconde écorce, b bois fin, a bois mort. Le bois s'assombrit peu à peu dès la moitié du fût, jusqu'à 0,36 dans la couronne (`wood_shade`, 0,26 pour l'épicéa), les branches à 0,75 de plus : elles vivent à l'ombre de leurs feuilles et ne font plus de barres blanches en lisière.

**Textures** (`tools/tree_textures.py`, tuile de 0,8 m sur 1,6 m). Chêne et bas du pin : la couleur suit la profondeur du sillon (`furrow`), du brun au gris, sans trait dessiné ; largeur et tracé des sillons varient, le fond reste éclairé. Reliefs ramenés de 30 à 20-24 mm. Écailles de l'épicéa plus petites et moins ombrées. Hêtre assombri, lichen à bord fondu et peu contrasté ; bois mort gris moyen au lieu de blanc.

**Images de référence** : `out/essaim/dir-son/couronnes/img/final/temperate-5m-eleve.png` (hêtre, chêne), `taiga-5m-eleve.png` (pin, bouleau, épicéa).

**Coût** : compris dans celui de la forêt (2,3 ms dans le bois, spec 019, mesure polluée) ; jamais isolé.

## Le pied

**Forme** (`tree_forms.gd`, `Wood.tube`). Les racines sont des renflements de la peau du tronc (`roots`, `stout`), aucun tube ajouté. Jusqu'au 26/12, la longueur d'une racine était élevée à la puissance 14 avec son angle : la plupart disparaissaient (hêtre de futaie : 0,47 m au plus au ras du sol, un poteau) et quelques-unes étaient énormes. Chaque racine compte maintenant selon sa taille : 0,66 m pour ce hêtre, 1,01 m pour le chêne de futaie. Elles s'écartent en descendant (`near`), la peau se creuse entre elles (`hollow`), et sur la dernière main au-dessus du sol elle se couche (`skirt`) : les racines filent le long de la terre, puis leur bout plonge : sous 6 cm la peau ne s'élargit plus, elle descend droit. De petits nœuds de 2 à 3 cm cassent la ligne de contact. 32 côtés et quatre anneaux de plus (`FOOT_RINGS`) au tronc de près, payés hors du budget : la couronne garde les mêmes rameaux et les mêmes feuilles. Normales recalculées sur la forme ; l'écorce court le long de la racine (`_round`). Le tronc simple, au-delà de 18 à 23 m, a un anneau de plus, au ras du sol.

**Couché sur la pente** (`bark.gdshader`, `lay_foot`). Le tronc est enterré selon la pente pour que son côté aval ne flotte pas ; son évasement disparaissait avec lui. Le shader remonte le pied d'autant et l'incline comme le sol : ce qui touche l'origine du maillage touche la terre, en amont comme en aval. L'effet s'éteint en montant, sur 1 à 3 m selon la pente. Il ne touche ni les branches ni les feuilles.

**D'où vient la pente.** Lue une fois, quand l'arbre est posé (`open_woods.gd`, `_stand`, quatre hauteurs à 0,7 m), et rangée dans la longueur des axes y et z de l'arbre, 0,4 % par unité de pente (`Rooted`, `LEAN_CODE` des deux côtés). Rien à lire par image, aucune donnée de plus ; l'écart de taille, 0,8 % au plus, ne se voit pas. La carrure tirée par `forest_skins.gd` (`PLACE`) est répétée dans `lay_foot` : **changer l'une oblige à changer l'autre.**

**Terre.** Une salissure brun sombre, franche sur les 4 à 9 premiers centimètres, puis en dégradé jusqu'à 10 à 25 cm, un peu plus haute dans les creux de l'écorce ; au-dessus, l'écorce est un peu assombrie. Les 2 à 6 tout derniers centimètres sont noircis (`contact`), à hauteur inégale, comme le creux entre deux feuilles : l'arête du tronc sur la litière se lit moins. **Limite :** les feuilles mortes ne remontent pas contre le tronc, la ligne de contact reste visible de près ; et sur une bosse de roche en forte pente, un bout de racine peut dépasser du sol. Hauteurs comptées depuis le sol, pente comprise. Elle prend la clarté de `site_soil` et un quart de sa teinte : ce réglage corrige la photographie de la litière, ce n'est pas une couleur de terre. L'effet baisse avec le bois fin (`COLOR.b`).

**L'ombre du pied.** Elle est portée par le maillage simple, à 8 côtés, qui dépasse par endroits la peau creuse du vrai pied. Dans la passe d'ombre seule, le bas du tronc rentre de 7 cm.

**Essayé et retiré.** Trouer les derniers centimètres du tronc pour laisser voir la litière : dès que le sol n'est pas un plan, une racine dépasse et devient une dentelle devant un creux noir. Des miettes de feuilles peintes par bruit : un camouflage orange.

**Limites du pied.** Le sol est pris pour un plan de 1,4 m : sur une bosse ou une marche, un bout de racine peut s'enterrer ou dépasser de quelques centimètres. Pas de bourrelet de litière en volume. Si le sol fin n'est pas encore là quand l'arbre est posé, le pied reste enterré comme avant. Coût non mesuré : trois bruits de plus, sur le bois à moins de 0,55 m du sol.

**Défaut connu** : la texture s'étire sur les renflements du pied.
