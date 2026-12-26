# Écorce (`bark.gdshader`)

**Ce qu'il fait.** Une texture d'écorce calculée par essence, une seconde écorce fondue selon `COLOR.g` (haut orange du pin, pied noir du bouleau), de la mousse au pied côté nord, le mouillé, la neige et le givre. Le tronc plie avec le vent comme le feuillage. Le pied est sali par la terre et l'humus.

| Paramètre | Rôle |
|---|---|
| `bark_color`, `bark_normal` | tableaux de textures (couleur + hauteur ; normale + rugosité) |
| `layer_main`, `layer_second`, `layer_dead` | couches de l'essence, du haut ou du pied, du bois mort |
| `moss` | quantité de mousse |
| `soil_reach` | hauteur la plus grande des langues de terre au pied (m), 0,25 par défaut ; 0 : rien |
| `foot_sink` | enfoncement du tronc par unité de pente (m), posé par `open_woods.gd` (`_tables`) ; négatif, le défaut : sol plat, pied tel quel (banc, photographies, jeunes arbres du sous-bois) |
| `foot_dive` | côté amont, hauteur dont le pied peut monter avec la pente (m), posé par `open_woods.gd` (`DIVE`) : 0,25 pour le hêtre et l'épicéa ; 0, le défaut : la racine suit la pente jusqu'au bout (chêne, pins, bouleau) |
| `soil_scales` | 0, le défaut : la terre couvre l'écorce ; 1 (épicéa) : elle reste dans les creux, les écailles en sortent |
| `sway`, `tint` | souplesse, teinte |

**Couleurs de sommet** (`tree_forms.gd`) : r clarté, g seconde écorce, b bois fin, a bois mort. Le bois s'assombrit peu à peu dès la moitié du fût, jusqu'à 0,36 dans la couronne (`wood_shade`, 0,26 pour l'épicéa), les branches à 0,75 de plus : elles vivent à l'ombre de leurs feuilles et ne font plus de barres blanches en lisière.

**Textures** (`tools/tree_textures.py`, tuile de 0,8 m sur 1,6 m). Chêne et bas du pin : la couleur suit la profondeur du sillon (`furrow`), du brun au gris, sans trait dessiné ; largeur et tracé des sillons varient, le fond reste éclairé. Reliefs ramenés de 30 à 20-24 mm. Écailles de l'épicéa plus petites et moins ombrées. Hêtre assombri, lichen à bord fondu et peu contrasté ; bois mort gris moyen au lieu de blanc.

**Images de référence** : `out/essaim/dir-son/couronnes/img/final/temperate-5m-eleve.*` (hêtre, chêne), `taiga-5m-eleve.*` (pin, bouleau, épicéa).

**Coût** : compris dans celui de la forêt (2,3 ms dans le bois, spec 019, mesure polluée) ; jamais isolé.

## Le pied

**Forme** (`tree_forms.gd`, `Wood.tube`). Les racines sont des renflements de la peau du tronc (`roots`, `stout`), aucun tube ajouté. Jusqu'au 26/12, la longueur d'une racine était élevée à la puissance 14 avec son angle : la plupart disparaissaient (hêtre de futaie : 0,47 m au plus au ras du sol, un poteau) et quelques-unes étaient énormes. Chaque racine compte maintenant selon sa taille : 0,66 m pour ce hêtre, 1,01 m pour le chêne de futaie. Elles s'écartent en descendant (`near`), la peau se creuse entre elles (`hollow`), et sur la dernière main au-dessus du sol elle se couche (`skirt`) : les racines filent le long de la terre, puis leur bout plonge : sous 6 cm la peau ne s'élargit plus, elle descend droit. De petits nœuds de 2 à 3 cm cassent la ligne de contact. 32 côtés et quatre anneaux de plus (`FOOT_RINGS`) au tronc de près, payés hors du budget : la couronne garde les mêmes rameaux et les mêmes feuilles. Normales recalculées sur la forme ; l'écorce court le long de la racine (`_round`). Le tronc simple, au-delà de 18 à 23 m, a un anneau de plus, au ras du sol.

**Hêtre et épicéa** (`ROOT_FORMS`, `_ridge`). Leurs racines sont tracées une à une au lieu d'être des lobes ronds ; la clé est le nom de l'écorce, chêne et pins gardent la forme ci-dessus. Le hêtre a des contreforts : une arête monte sur le fût (`high`), un creux franc sépare deux arêtes (`hollow`), force, largeur et direction changent d'une racine à l'autre (`small`, `big`, `twist`) et le bout s'affine (`tip`). L'épicéa a un pied plus bas, des racines qui filent au ras du sol (`run`). Aucun tirage de plus : ces écarts sortent de la direction de la racine, la couronne ne change pas. Les côtés du tronc se resserrent sur les arêtes (`_turns`, `gather`), sans triangle de plus. Un hêtre de plus de 20 cm de rayon passe de 32 à 40 côtés de près, de 8 à 12 au tronc simple.

**Photos regardées pour le hêtre** (26/12, rien n'est repris) : [trois hêtres sur un talus](https://commons.wikimedia.org/wiki/File:Beech_tree_roots_-_geograph.org.uk_-_1846713.jpg) (CC BY-SA 2.0), [hêtre pourpre à Hanovre](https://commons.wikimedia.org/wiki/File:Fagus_sylvatica_purpurea_tree_roots_Maschpark_Mitte_Hannover_Germany.jpg) (CC BY-SA 4.0), [pied moussu en forêt](https://commons.wikimedia.org/wiki/File:Fagus_sylvatica_roots_bark.JPG) (CC0). On y voit : le fût reste rond jusqu'à un demi-diamètre du sol environ, puis se partage en côtes ; les creux sont étroits et sombres ; deux racines voisines n'ont ni la même largeur ni la même longueur ; elles s'affinent, se tordent, parfois se fendent en deux ; sur le talus, les racines sont surtout visibles en aval, l'amont entre vite dans la terre. Pas repris : les racines fendues et celles qui courent à plusieurs mètres.

**Couché sur la pente** (`bark.gdshader`, `lay_foot`). Le tronc est enterré selon la pente pour que son côté aval ne flotte pas ; son évasement disparaissait avec lui. Le shader remonte le pied d'autant et l'incline comme le sol : ce qui touche l'origine du maillage touche la terre, en amont comme en aval. L'effet s'éteint en montant, sur 1 à 3 m selon la pente. En amont, une racine qui suit la pente a le dos plat puis tombe à pic : elle finissait en boule, même sur un sol parfaitement plan (vérifié hors moteur sur la même géométrie). Pour le hêtre et l'épicéa, la montée s'essouffle (`foot_dive`) : le bout passe sous la terre, et les hauteurs qui règlent la salissure et la mousse en tiennent compte. Il ne touche ni les branches ni les feuilles.

**Marge de visibilité.** Le shader descend le côté aval sous la boîte du maillage (0,35 m sous l'origine), que le moteur croit exacte : `Rooted.take` (`open_woods.gd`) donne donc à chaque nœud, neuf ou repris de la réserve, un `extra_cull_margin` calculé sur sa pente et sur la portée de ses racines (0,45 m à plat, 0,9 à 1,0 m à 42° pour un hêtre ou un chêne de futaie) ; il agrandit la boîte sans déplacer son centre. Un pied étroit en forte pente (jeune arbre) s'enfonce plus que ses racines ne portent : la marge vaut alors 0, jamais moins. Vérifié sans affichage sur sept essences.

**D'où vient la pente.** Lue une fois, quand l'arbre est posé (`open_woods.gd`, `_stand`, quatre hauteurs à 0,7 m), et rangée dans la longueur des axes y et z de l'arbre, 0,4 % par unité de pente (`Rooted`, `LEAN_CODE` des deux côtés). Rien à lire par image, aucune donnée de plus ; l'écart de taille, 0,8 % au plus, ne se voit pas. La carrure tirée par `forest_skins.gd` (`PLACE`) est répétée dans `lay_foot` : **changer l'une oblige à changer l'autre.**

**Terre.** Une salissure brun sombre, franche sur les 4 à 9 premiers centimètres, puis en dégradé jusqu'à 10 à 25 cm, un peu plus haute dans les creux de l'écorce ; au-dessus, l'écorce est un peu assombrie. Les 2 à 6 tout derniers centimètres sont noircis (`contact`), à hauteur inégale, comme le creux entre deux feuilles : l'arête du tronc sur la litière se lit moins. **Limite :** les feuilles mortes ne remontent pas contre le tronc, la ligne de contact reste visible de près ; et sur une bosse de roche en forte pente, un bout de racine peut dépasser du sol. Sur l'épicéa (`soil_scales`), la terre reste entre les écailles, et ses langues montent de 4 à 25 cm au lieu de 10 à 25. Hauteurs comptées depuis le sol, pente comprise. Elle prend la clarté de `site_soil` et un quart de sa teinte : ce réglage corrige la photographie de la litière, ce n'est pas une couleur de terre. L'effet baisse avec le bois fin (`COLOR.b`).

**Creux à l'ombre.** Entre deux contreforts, la lumière rebondie (SDFGI) et l'occlusion (SSAO) s'additionnaient : le fond tombait à 0 (mesuré en coupant l'une puis l'autre). Éclaircir la terre n'y changeait rien. Au pied d'un arbre posé dans le monde ouvert, la normale se penche donc vers le ciel (0,8, éteint à 55 cm), là d'où la lumière arrive encore ; la terre ne prend plus l'ombre peinte du pied (`COLOR.r`), le contact est un peu moins noir (0,5 au lieu de 0,4).

**Points noirs au soleil bas.** Ce n'est ni l'écorce ni le maillage : c'est le tramage au pixel des ombres douces du moteur, dans la pénombre des feuillages. À même vue et même heure, couper les ombres de contact ou l'ombre de l'arbre sur lui-même n'y change rien (bruit 0,13) ; couper toutes les ombres du soleil l'efface (0,04). Cela se règle avec le soleil, pas ici.

**L'ombre du pied.** Elle est portée par le maillage simple, à 8 côtés, qui dépasse par endroits la peau creuse du vrai pied. Dans la passe d'ombre seule, le bas du tronc rentre de 7 cm. Avec les creux du hêtre, cela ne suffisait plus (16 % du ras du sol couvert, contre 8 % avant, calcul sur 40 tirages) : son tronc simple a 12 côtés et se rétrécit là où il enjamberait un creux (environ 2 %). Contrepartie : au-delà de 18 à 23 m, le pied est plus étroit que de près, de 6 à 10 cm en moyenne pour le hêtre, 5 cm pour l'épicéa.

**Essayé et retiré.** Trouer les derniers centimètres du tronc pour laisser voir la litière : dès que le sol n'est pas un plan, une racine dépasse et devient une dentelle devant un creux noir. Des miettes de feuilles peintes par bruit : un camouflage orange.

**Limites du pied.** Le sol est pris pour un plan de 1,4 m : sur une bosse ou une marche, un bout de racine peut s'enterrer ou dépasser de quelques centimètres. Pas de bourrelet de litière en volume. Si le sol fin n'est pas encore là quand l'arbre est posé, le pied reste enterré comme avant. Coût non mesuré : trois bruits de plus, sur le bois à moins de 0,55 m du sol.

**Défaut connu** : la texture s'étire sur les renflements du pied.
