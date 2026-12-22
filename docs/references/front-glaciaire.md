# Front de glacier lointain (fond de décor, derrière un lac)

Recherche en ligne, 22/12/2026. Aucun code modifié. Les descriptions viennent de textes et légendes, pas d'une analyse directe des photos : à confirmer à l'œil sur des images avant de figer les paramètres.

## Sources

- Perito Moreno, front de 4 km sur le lac Argentino, falaise de 50 à 70 m : https://swisseduc.ch/glaciers/south-america/perito_moreno/index-en.html
- Perito Moreno, surface faite de crevasses et de séracs (cisaillement) : https://earthobservatory.nasa.gov/images/149111/an-ice-tongue-reaching-for-land?size=small
- Perito Moreno, bleu dû à la compression de la glace, vêlage récent : https://imaggeo.egu.eu/view/19794/
- Perito Moreno, fonte sous-marine et « encoche » à la base : https://www.outlookbusiness.com/amp/story/news/unusual-ice-calving-perito-moreno-glacier-argentina
- Jökulsárlón, langue de Breiðamerkurjökull, icebergs, sable noir et glace à cendres : https://www.wikipedia.org/wiki/J%C3%B6kuls%C3%A1rl%C3%B3n
- Glacier kit procédural (idées de formes) : https://www.cs.purdue.edu/homes/bbenes/papers/Cordonnier23ToG.pdf
- Shader de glace, techniques (NatureManufacture, interview) : https://80.lv/articles/building-intricate-ice-shaders/
- Ice Covering (Godot, MIT, 2D écran, idée seulement) : https://godotshaders.com/shader/ice-covering/

## Ce qu'on voit sur les photos

- Hauteur : falaise de 50 à 70 m au front, la langue plonge dans l'eau ; le front est un bord, pas un mur plat.
- Crête irrégulière : blocs, séracs (colonnes), dents, décrochements ; jamais une ligne droite.
- Crevasses verticales et obliques, qui découpent le front en pans d'inégale largeur.
- Strates horizontales ou inclinées, bandes de débris sombres (roche, cendres).
- Bleu : dans les fractures fraîches, les creux, les cavités, sous la surface de l'eau. La face exposée au ciel est blanche à gris sale (neige, poussière, bulles).
- Débris sombres au pied et sur le dessus, moraine en bordure, sable noir au pied de la langue (Jökulsárlón).
- Raccord : la langue remonte une vallée ; les flancs de la vallée et la moraine prolongent le glacier vers la montagne. Le front n'est jamais isolé.

## Techniques

- Crête : bruit de hauteur en bandes (fbm faible fréquence) écrasé en haut, plus des pics de bruit ridés pour les séracs.
- Crevasses : bruit de Worley ou ligne de bruit étiré verticalement, qui coupe la hauteur de la crête.
- Couleur par courbure ou occlusion : bleu là où la géométrie se creuse (cavité, fissure), blanc sur les arêtes et le dessus.
- Couleur par épaisseur : bleu profond quand la paroi est épaisse (vue rasante), gris-blanc quand elle est mince.
- Subsurface simulée : terme de lumière transmise, teinte bleue, intensité selon l'angle de vue et la courbure ; pas de vrai SSS.
- Neige sur le dessus : masque de normale verticale (dot avec up) + bruit ; blanc sur les replats seulement.
- Débris : masque bruité en pied (hauteur basse) et en bandes horizontales.
- Lointain : à plusieurs centaines de mètres, la crête se résume en silhouette ; le bleu et la neige se lisent par aplats, pas par détail.

## Recette (front lointain procédural)

1. Forme : une bande de maillage (ligne de crête + hauteur), largeur ~ 4 km en échelle réelle, hauteur 50 à 70 m, base dans l'eau.
2. Crête : décaler chaque sommet par un bruit basse fréquence, puis ajouter des séracs (pics) par un bruit plus haut, amplitude décroissante vers les bords.
3. Crevasses : dans le shader ou le maillage, un masque vertical étiré (Worley) qui creuse la face ; les pans séparés ont des largeurs inégales.
4. Couleur : dans le fragment, bleu = f(courbure ou cavité), blanc-gris = défaut, sombre = débris (bandes et pied) ; neige sur les normales vers le haut.
5. Lumière : terme de transmission bleu, faible, pour donner l'éclat intérieur ; pas de réfraction coûteuse à cette distance.
6. Lointain : LOD simple, moins de sommets et fréquences coupées au-delà de la distance ; en 1080p, 60 i/s à vérifier sur la RTX 3060 Ti.
7. Raccord vallée : la langue se prolonge en bande de moraine et en pentes de roche vers le fond, avec la même teinte de débris ; la montagne reste la référence de couleur.
8. Validation : une capture à l'œil contre une photo de référence (Perito Moreno), pas contre une image mentale.

## Licences

- Ice Covering (Godot) : MIT, mais 2D écran : idée seulement, sauf réécriture avec en-tête MIT.
- Unity frost shader (GitHub) : pas de licence lue : idée seulement.
- Spatial Ice Shader (godotshaders.com) : licence non lue : idée seulement.
- Shader NatureManufacture : pas de code publié : idée seulement.
