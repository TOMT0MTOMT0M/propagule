# Audit d'image : la phase cellule face à une vraie micrographie

22/12/2026. Critique sur captures fixes et lecture des shaders. Godot n'a pas été lancé : le mouvement (brownien, cyclose, courant, mise au point qui respire) n'est pas jugé. Les causes sont déduites du code, les corrections ne sont pas essayées.

## Références (Wikimedia Commons)

Regardées dans le navigateur, rien de téléchargé dans le dépôt. Licences non vérifiées : à lire sur chaque page avant tout réemploi.

| # | Image | Technique | Ce qu'elle montre |
|---|---|---|---|
| R1 | [Paramecium bursaria](https://commons.wikimedia.org/wiki/File:Paramecium_bursaria.jpg) | DIC | Des centaines d'inclusions qui se chevauchent, cils continus tout autour, liseré clair d'un côté et sombre de l'autre, débris flou en coin |
| R2 | [Actinophrys et paramécie](https://commons.wikimedia.org/wiki/File:A_sol_mit_Paramecium.jpg) | DIC | Relief très franc, fond gris uni, axopodes fins, vacuoles emboîtées |
| R3 | [Diatomées, contraste de phase et DIC](https://commons.wikimedia.org/wiki/File:Diatoms_PhC_DIC.jpg) | PhC / DIC | Halos, franges bleues et ambre, objets hors foyer qui traversent le champ |
| R4 | [Amibe Mayorella](https://commons.wikimedia.org/wiki/File:%D0%A1%D1%82%D1%80%D0%BE%D0%B5%D0%BD%D0%B8%D0%B5_%D0%B0%D0%BC%D0%B5%D0%B1%D1%8B_Mayorella_sp.jpg) | phase | Ectoplasme lisse et endoplasme bourré de grains, pseudopodes, halo, vacuoles à proies vertes |
| R5 | [Amibe Cochliopodium](https://commons.wikimedia.org/wiki/File:%D0%90%D0%BC%D0%B5%D0%B1%D0%B0_%D1%80%D0%BE%D0%B4%D0%B0_Cochliopodium.jpg) | phase | Grains très contrastés (clairs, bleus, noirs), proies cerclées d'un anneau clair, voile marginal translucide |
| R6 | [Amibe Korotnevella](https://commons.wikimedia.org/wiki/File:Korotnevella_limbata.jpg) | phase | Halo blanc large et intense, silhouette très irrégulière, bactéries floues partout |

## Les cinq écarts de fond

1. **Le grain.** R4 et R5 sont saturées de grains nets et contrastés. Nos cytoplasmes sont un bruit doux de faible contraste, avec de grands aplats.
2. **La silhouette.** Nos cellules sont des galets convexes au contour d'épaisseur presque régulière. Les amibes réelles ont des pseudopodes, un front lisse et clair, un arrière fripé.
3. **Les organites.** Disque central à contour net, haricots à crêtes, grappe de billes : un schéma de manuel. En vrai, le noyau est pâle et souvent masqué, les mitochondries sont de minuscules bâtonnets.
4. **Le halo et le relief.** Notre halo de phase est presque absent (`halo * 0.13`), le relief DIC est mou et sans couleur.
5. **La profondeur de champ.** Toutes les cellules du plan de jeu sont nettes au même degré, et le fond n'est fait que de taches très floues et d'anneaux. Il manque les plans intermédiaires.

## Capture par capture

### `cellule-polish/apres/`

- **1-debut.** Trahit : l'énorme anneau sombre flou en haut au centre (géant du fond), qui se lit comme un pneu ; l'anneau de naissance blanc, épais, vectoriel ; les petites rivales identiques (même noyau, même haricot) ; les cils en peignes détachés. Lisibilité : joueur excellent ; miettes et fibres minuscules ; rien ne dit si la verte du bas est dangereuse.
- **2-manger.** Les superpositions (petite bleue sur l'ambre et la verte) sont des calques alpha plats, sans halo ni écrasement visible. Les bâtonnets sont des capsules toutes pareilles, au contour net, qu'on prend pour des icônes. La bouchée dans la vacuole est le plus réussi.
- **guide-danger.** Meilleure matière (la violette a un vrai grain). Mais : haricots rouges et grappes orange très « dessinés » ; cercle tireté cyan et chevrons rouges plaqués comme une interface de stratégie ; éclat de verre triangulaire en polygone plat ; fond très sombre à droite, loin du « fond clair ».
- **4-mort.** Voile gris-vert uniforme sur tout le champ : écran de fin classique, l'optique disparaît. Le texte est lisible. Il se pose sur la prédatrice.
- **palier.** Le halo doré brûle en blanc et efface la membrane du joueur. Les perles de lumière en arc font effet de particules de jeu mobile. Quatre rivales presque clonées à droite.

### `cellule-polish/nourritures.png`

En grand, la goutte et la perle sont des icônes 3D brillantes (reflet rond, étoile, anneau) : c'est l'image de synthèse la plus évidente du lot. La miette est un trèfle répété avec une trame quadrillée. La fibre est un tube néon. En petit (deuxième rangée), on ne reconnaît plus les formes.

### `cellule-polish/affamee-repue.png`

La différence d'état se lit très bien. La version affamée devient presque invisible sur le fond clair : on peut perdre son propre corps. La version repue est la plus proche d'une micrographie (grain dense, contour vivant) : en faire la référence de matière pour toutes les cellules.

### `guide/`

- **1-debut, 2-manger.** Mêmes défauts que ci-dessus. La phrase d'aide dit d'éviter « les grandes », et rien à l'image ne marque ce qui est plus grand que soi.
- **guide-danger.** Trois taches bleu pétrole presque carrées (nuages de dépouille) : elles ressemblent à un artefact de compression. La nourriture à côté des chevrons est quasi invisible. La bannière du bas couvre la prédatrice.
- **3-ebauches.** Les deux cartes « Grenier » et « Braise » montrent la même vignette : le choix ne se voit pas. Cartes laiteuses et plates, réfraction à peine perceptible, triangles « ◄ ▲ » datés. La bannière du haut couvre la rivale Garance.
- **4-mort.** Voile sombre, bulles toutes rondes à reflet identique, halo brun sans structure.
- **palier.** Image très chargée : halo doré, perles, bâtonnets, huit cellules et quatre blocs de verre. On ne sait plus quoi manger. Les bâtonnets ressortent plus que la nourriture.

### `polices/apres/`

La police est nette et cohérente (petit texte des cartes un peu léger sur verre laiteux).

- **1-debut.** Bulles bleutées à gros reflet au-dessus du joueur, lues comme des bonus.
- **2-manger.** Éclats de matière perdue dessinés en petits contours blancs (trèfles creux) : des gribouillis, rien de tel en optique.
- **guide-danger.** Deux grands arcs sombres flous traversent l'écran : c'est le cas le plus net de l'anneau du fond. Les taches claires rondes empilées font « bokeh de photo », pas préparation sous lamelle.
- **3-ebauches.** Même vignette sur les deux cartes. L'éclat de repas est une grappe d'étincelles additives.
- **4-mort.** Grosses billes sombres identiques : sphères 3D plaquées.
- **palier.** « Lagune » s'écrit sur le noyau du joueur. Le grand triangle vert (vestige) passe pour une flèche.

### `polices/options.png`

**Défaut franc :** le monde n'est en couleur que dans un rectangle d'environ 1152 × 648 en haut à gauche, le reste est gris. Probablement un calque (objectif ou copie d'écran du verre) resté à la taille de fenêtre par défaut, ou un artefact du script de capture : à vérifier en premier. Les trois lignes ont des bords ondulés et pincés qui semblent cassés.

### `polices/editor.png`

Le panneau le plus abouti, lisible et cohérent. Mais les lignes reprennent des images de cellules déformées derrière « Cornue » et « Frange », les bords sont bombés de façon inégale, et la ligne sélectionnée devient un aplat blanc qui perd son épaisseur. La nourriture (perles cerclées) domine trop l'image.

### `ouverture/iter-2` (partie microscope, `4-microscope.png`)

Les silhouettes de diatomées et les tortillons de t47 à t50 sont des contours simples, comme dessinés au feutre. L'ouverture en disque flou puis la mise au point sont convaincantes. À l'arrivée, les anneaux géants occupent toute l'image et écrasent la première impression ; les rivales bleues sont des copies.

## Les 12 corrections, classées par gain visuel rapporté au coût

Effort : S = quelques lignes ou constantes ; M = une fonction de shader ou un passage de script ; L = plusieurs fichiers. Coût GPU estimé à vue, non mesuré (les chiffres de `docs/perf/cell-proof.md` datent d'avant la refonte).

| # | Correction | Capture | Cause probable | Correction précise | Coût |
|---|---|---|---|---|---|
| 1 | Supprimer l'effet « pneu » du fond | apres/1-debut, polices guide-danger, 4-microscope | `cell.gdshader` en mode `distant` : `w` s'élargit avec `blur * 0.6`, `leaflet` reste fort et l'intérieur est vide | En `distant`, multiplier `leaflet` par 0,2, ajouter une marbrure basse fréquence dans le corps, et dans `_draw_giants` passer l'opacité de `fade * 0.8` à `fade * 0.5` | S, GPU nul |
| 2 | Réparer le rectangle gris des options | options.png | Taille de calque ou de capture figée (hypothèse) | Reproduire ; faire suivre `size_changed` à l'objectif, au fond et à la copie d'écran | S |
| 3 | Grossir la nourriture et l'isoler du décor | guide-danger, apres/2-manger | `cell_proof.gd` `_food_size` : plancher de 5 px de rayon ; `particles.gdshader` : grains aussi contrastés qu'elle | Plancher à 9 px ; `FAR_GRAINS` 2700 à 1600 et grains à -30 % d'opacité ; bâtonnets à -40 % (`v_look.y`, 0,7 à 0,45) | S, GPU en baisse |
| 4 | Vrai halo de phase et franges | toutes | `cell.gdshader` : `halo * 0.13`, relief gris | Halo en deux termes (anneau clair fort à 0,03 rayon, traîne à 0,12), ×2,5, teinte chaude ; côté clair du `relief` légèrement ambre, côté sombre bleuté | S, GPU nul |
| 5 | Fond plus clair et plus égal | guide-danger, 4-microscope | `backdrop.gdshader` (bord 0,19/0,30/0,35) et vignettage 0,42 de `lens.gdshader`, cumulés | Bord à environ 0,40/0,49/0,50, vignettage à 0,25 ; garder un léger décentrage de lampe. Mettre à jour `BACKDROP` dans `cell` et `food` si la moyenne change | S |
| 6 | Cytoplasme réfringent et hétérogène | apres/*, affamee-repue | `field()` : `granules` à faible poids, bord doux | Ajouter une couche de grains nets à paire clair/sombre (1 à 3 px), en amas, sur l'endoplasme seulement ; laisser un ectoplasme lisse de largeur variable (R4, R5) ; monter le contraste de `dust` et `beads` | M, environ 0,5 à 1 ms : à mesurer |
| 7 | Organites moins « schéma » | apres/guide-danger | `organelle()` formes 1, 2, 3 : parois et pigments francs | Pigments ×0,6, parois élargies, `off_focus` 0,028 à 0,06 et appliqué au noyau ; crêtes (`folds`) presque supprimées ; grains du cytoplasme dessinés par-dessus | S à M, GPU nul |
| 8 | Des rivales différentes | apres/palier, 4-microscope | Une recette par espèce, seul `v_self.x` varie | Par individu (graine) : noyau décentré de 0 à 0,3, rotation et échelle des organites, 0 à 4 inclusions de proies, teinte ±15 %, étirement 0,85 à 1,25 | M, GPU nul |
| 9 | Dire qui est dangereux | guide/1-debut, guide/palier | Seuls la taille et des chevrons le disent | Passer au shader un rapport de taille au joueur : plus large, membrane plus épaisse, halo plus dur et liseré rougeâtre discret ; mangeable, contour fin et pâle. Retirer alors les chevrons ou les réserver à l'attaque imminente | M, GPU nul |
| 10 | Calmer les effets « jeu mobile » | nourritures, palier, 4-mort, apres/2-manger | `food.gdshader` : étoiles `wink`, anneau et éclats de la perle, billes `kind 6`, nuage à `sin(x)*sin(y)` ; `cell.gdshader` éclat doré | Retirer étoiles et orbites, remplacer par un bord sombre et un point focal (R5) ; aura divisée par deux ; billes de tailles et déformations variées ; nuage en bruit ; éclat doré plafonné sous le blanc | M, GPU en baisse |
| 11 | Des silhouettes d'amibes | toutes | Contour quasi convexe de l'atlas, ondulations de 1 à 2 % | 1 à 3 pseudopodes lents dirigés vers le cap (somme de gaussiennes angulaires dans `membrane()`), arrière fripé ; cils attachés au rayon réel. Dessin seulement : la collision reste | L, GPU faible |
| 12 | Interface : épaisseur et choix lisibles | 3-ebauches, editor, options, 4-mort | Vignettes identiques ; `glass.gdshader` : voile `lift` fort, `bulge` et onde sur les grands panneaux | Vignettes montrant l'organe qui change ; sur grands panneaux, onde et renflement réduits, `bevel` plus large, `bend` sur les seuls 26 px du bord ; touches dans des vésicules-boutons ; à la mort, défocalisation et lampe baissée au lieu du voile plat ; bannière décalée si une cellule est dessous | M à L |

Ensuite, si le budget le permet : un flou de profondeur propre à chaque rivale éloignée de la mise au point (jamais le joueur ni une menace proche), et deux ou trois objets hors foyer au premier plan.

## Déjà au niveau, à ne pas casser

- Le joueur ambre : on le trouve en une demi-seconde sur toutes les captures.
- Le relief DIC analytique, net à tous les zooms, et la membrane d'épaisseur inégale.
- L'ingestion (lèvres, vacuole scellée, proie visible) et l'écrasement aux contacts.
- Les états affamée et repue.
- Le grain dense de la version repue et de la grande violette.
- Le champ rempli à plusieurs profondeurs : débris, grains cerclés, fibres passées, vignettage doux, aberration très légère.
- La famille de verre : liseré éclairé, fusion entre vésicules, encre sombre lisible, police, panneau de l'éditeur.
- Les silhouettes floues de l'échelle suivante, comme idée : seul leur rendu en anneau est à corriger.

## À ne pas ajouter

- Plus de bloom, d'étincelles, de rayons ou de lueurs colorées.
- Une aberration chromatique forte, un grain de capteur épais, des rayures ou un masque d'oculaire rond.
- Plus de particules ou de bâtonnets : le champ est déjà saturé.
- Des textures photo plaquées, des cellules en 3D éclairées, des ombres portées dans l'eau.
- Des contours lumineux autour de la nourriture, d'autres cercles tiretés ou étiquettes sur le monde.
- Un flou sur le joueur ou sur une menace.
