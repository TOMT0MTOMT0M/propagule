# Tuiles d'herbe : ne dessiner que ce qui peut se voir

État au 23/12/2026. Direction : jeu et interface pour ce chantier (décision 88 : plus d'images par seconde, même image).

## Ce que ça fait

`godot/landscape/cover.gd` pose l'herbe, les roseaux et les fougères par tuiles. Le shader décide touffe par touffe si elle pousse ; les tuiles évitent d'envoyer à la carte ce qu'il jetterait.

| Commit | Ce qui n'est plus envoyé |
|---|---|
| `0b91a07` | les tuiles dont la liste est vide |
| `610fc5c` | les quarts de tuile hors du champ, hors de portée ou sans couverture ; mêmes touffes, mêmes places |
| `5344a5e` | rien de moins : l'ombre des roseaux suit enfin la règle d'eau des roseaux |
| `5f71046` | les touffes que la couverture du terrain ne peut jamais montrer |

## Le tri par un fil (`5f71046`)

- Un fil compare chaque touffe au **majorant** de la couverture à sa place, marge `SIFT_MARGIN` et balancement de l'eau compris. Le shader garde son test final : l'image est la même par construction.
- Les listes prêtes sont posées sur le fil principal, 0,4 ms par image au plus (`SIFT_BUDGET`), 400 tuiles gardées (`SIFT_KEEP`).
- Aucune métadonnée de nœud : c'était le défaut du lot retiré `503acc6`.

## Dans le monde ouvert (25/12/2026)

`godot/world/open_cover.gd` étend `cover.gd` : mêmes touffes, mêmes tuiles, même shader. `cover.gd` a seulement mis ses lits d'herbe à part (`_blades`), dans le même ordre de tirage : la rive ne change pas. Ni fougères ni tapis bas ici.

- **Shader** : `open_shader.gd::build_grass` fabrique la variante de `grass.gdshader` au chargement, avec les fonctions communes d'`open_ground.gdshaderinc` et celles d'`open_grass.gdshaderinc`. Les blocs `#ifdef OPEN_WORLD` de `grass.gdshader` ne servent qu'à elle.
- **Où elle pousse** : `meadow()`, la même fonction pour le sol et pour l'herbe. Elle lit la carte de l'herbe (`soil_maps.gd`, `LAWN` : une ligne par biome, part couverte, taille, sécheresse, bois ou roseaux, fondues sur quelques cases de 48 m), le couvert des arbres et un bruit de plaques. Rien sur la roche, les pentes de plus de 35° environ, sous 30 cm au-dessus de la mer.
- **Vers la plage** : l'herbe jaunit et rapetisse (`open_parched`), puis ses touffes se raréfient avec le bord ondulé du sable.
- **Arbres** : `open_shade.gd` tient, sur 256 m autour du joueur, le couvert (cases de 4 m : dru dans les clairières, clairsemé dessous) et l'emprise des pieds (20 cm : aucune touffe dans un tronc). Un fil remplit les octets des carrés de 32 m qui entrent, treize au plus à la fois ; le fil principal colle le lot et l'envoie une fois (avant : un carré et un envoi de 1,6 Mo par image, sept images de suite). Un carré quitté pendant le calcul est jeté.
- **Recentrage** : les tuiles sont rangées dans le repère du monde et le nœud se décale d'un pas entier. Tuiles de 2, 4, 6, 8, 16 et 32 m selon la famille : toutes divisent 1 536 m, le semis retombe donc juste. Dans l'image du recentrage, le calcul des vecteurs de mouvement pose la touffe 1 536 m plus loin : le shader ramène son pied dans la fenêtre des cartes (`open_fold`), sinon le pré bave cinq images.
- **Sous-bois** : fougères, jeunes pousses, bois mort et champignons reviennent à `landscape/trees/open_understory.gd`, pas à ce nœud.
- **Traces** : l'herbe se couche au passage, par la même carte que sur la rive (`trail.gd`).
- **Moins de grain, aucune trame devant l'objectif** (étape 2a). Deux causes, trouvées en coupant les effets un par un : devant l'objectif, l'effacement tramé (`lens`, `discard`) semait des points ; plus loin, en marche, FSR 2 ne garde qu'un point sur deux ou trois d'un brin plus fin qu'un pixel (sans flou ni netteté, le défaut reste ; à l'arrêt, il disparaît). Ici seulement : l'herbe proche de l'objectif se courbe au ras du sol au lieu de se tramer (`open_bow`) ; un brin garde près de deux pixels à l'écran, même par la tranche (`open_widen`) ; de 5 à 30 m, ses écarts de teinte, d'ombre et de reflet s'effacent dans la moyenne du pré (`open_soft`). Sur la même vue de prairie en marche, l'écart d'un pixel à ses voisins passe de 0,054 à 0,044 et les pixels isolés sombres de 121 à 68 (sur 462 000). Il en reste, surtout sur les crêtes : ils viennent de FSR 2 et de sa netteté (0,2), réglages communs avec la rive, laissés tels quels. La rive garde sa trame et ses brins.
- **Pays secs** : `meadow_dry_zoned` (`open_ground.gdshaderinc`) bouge moins autour d'une forte sécheresse, la savane reste donc paille presque partout.
- **Le pied des brins** prend la terre et le chaume du pays (`open_foot`).
- **Pose sans à-coup** (26/12). Marcher 32 m reposait toutes les familles dans la même image. Trois changements, sans effet sur l'image :
  - `_lawns` ne lit que la carte de l'herbe (`soil_maps.read_one`), pas les cinq ; `_span` ne cherche le morceau de sol qu'une fois par tuile. Mêmes valeurs, au bit près.
  - Les tuiles neuves de `far` et `sweep` (16 et 32 m) attendent dans une file : 1 ms par image depuis le début de `follow` (`BUDGET`), une au moins, les plus proches d'être vues d'abord. Une tuile n'attend que tant qu'elle est au-delà du dernier brin que le shader peut montrer (`_beyond`) ; dès qu'elle peut se voir, elle se pose dans l'image même, budget ou non. Les autres familles n'ont pas cette marge : posées tout de suite. Au chargement, après un voyage (œil déplacé de plus de 32 m d'une image à l'autre) ou un changement de réglage, tout se pose d'un coup.
  - Le double d'ombre des roseaux n'est plus posé ici : il n'a jamais reçu les cartes du sol ouvert, son shader écartait toutes ses touffes. Les roseaux restent donc sans ombre portée, sauf en « ultra ».
- **La place du nœud ne s'écrit que si elle change** (31/12, `follow`). À valeur égale, l'écriture prévenait quand même les 7 224 nœuds d'herbe : 2,1 ms de fil principal par image à la naissance, « élevé », à 1080p (`dir-technique`, avant, après, avant ; `docs/studio/perf.md`, « Lots mesurés dans le monde ouvert »). En « ultra » le gain est réel mais mal chiffré, 1,5 à 4,1 ms ; `dir-jeu` avait relevé 3,0 à 3,3 en petite fenêtre. Même place à la même image, donc même image. En « ultra » la carte limite : l'image ne va pas plus vite (61,1 ms avant et après). Recentrage : pas encore rejoué.
- **Moins de lectures par sommet** (lot M7, 26/12) : une touffe hors de l'anneau de son lit ne lit aucune carte ; les cartes `glades` et `footprint`, que seule la rive pose, ne sont plus lues ici ; les bruits de la plage ne sont tirés que près de la mer ; les valeurs passées au pixel sont mises à zéro en tête de `vertex()`, pour que le compilateur puisse retirer du premier des deux calculs de la passe de mouvement ce qui ne sert qu'à la couleur. Mêmes touffes, mêmes formules. La rive ne change pas (`#ifdef OPEN_WORLD`). Gain à mesurer par `dir-technique`. Vu par le `juge` à la naissance et en prairie, de jour : même image ; rive : `SHORE-CHECK: PASS`. Pas encore filmé au marais ni sur une plage ; gain en temps pas mesuré.
- **Essayé et refusé : l'herbe lointaine hors de la passe de mouvement** (M7, 26/12). Godot 4.8 ne voit pas `TIME` lu dans une fonction annexe : les tuiles `far` et `sweep` au-delà de 45 m × force du vent restaient dans la passe opaque, même pose, vecteur déduit de la caméra par FSR 2. À la naissance `24,23784`, « élevé », vent moyen, caméra fixe, la bande de pré lointaine avait 0,6 % de pixels à plus de 16/255 du témoin, contre 0,02 à 0,04 % entre deux témoins, de jour comme de nuit ; rien de visible à l'œil, ni traînée ni scintillement. Gain attendu : 0,3 à 1 ms, non mesuré. Trop peu pour un écart qui sort du bruit.
- **Tout près de l'œil** : section suivante.
- `--no-grass` la coupe.

Limites : pas de tri touffe par touffe (`_sift_job` lit des cartes figées, celles-ci défilent), donc plus de triangles envoyés que sur la rive ; coût non mesuré. Au-delà de 86 m, le couvert des arbres devient une moyenne. Roseaux dans les marais, hors de l'eau.

## Tout près de l'œil (monde ouvert, 27/12/2026)

Le défaut (`out/studio/tour-4b521d4/17-nuit.jpg`) : l'œil à 25 cm du sol, des tiges en segments droits montaient jusqu'en haut de l'image et barraient le corps. Deux causes. Les roseaux n'ont que 3 segments pour 0,5 à 1,9 m, et l'herbe `near` en a 2 en « bas », « moyen » et « élevé » (maillage allégé) ; le vent plie en t², ce qui creuse encore l'angle (29° en médiane, 39° au plus fort, calculés). Rien ne limitait la hauteur d'un brin face à un œil bas. La hauteur elle-même est crédible (pré de 0,2 à 1 m, roseaux jusqu'à 1,9 m) : elle ne change pas ailleurs.

- **Un brin arrondi, de près seulement.** `Shapes.rounded` tire de chaque touffe la même, brin pour brin, en 10 segments (herbe) ou 12 (roseaux, herbe d'« ultra »), sur une courbe qui passe par les points d'origine, avec une pointe qui retombe. `open_cover.gd` la donne aux quarts de tuile proches (`_round_near`). Angle le plus vif : 9° en médiane. Le brin s'élargit aussi avec sa hauteur (de moitié au plus) : une lame, pas un fil.
- **Aucun saut.** De 2 à 3 m (`ROUND`, × 1,6 pour les roseaux, puis selon la taille du corps comme les relais), le shader ramène chaque point sur le brin ordinaire (`CUSTOM0`, `near_grass`). Le maillage ne change qu'après, à moins d'un demi-pixel près (calculé), en place comme en épaisseur : l'élargissement au pixel (`open_widen`) suit alors le bord et la pointe droite de l'ancien brin (`COLOR.a`, `COLOR.b`), sans quoi le brin perdait 5 à 12 mm vers sa pointe d'une image à l'autre. Au-delà, mêmes maillages qu'avant. Les listes arrondies sont faites au chargement (`_twin`) : aucune relecture de la carte graphique en marche.
- **Rien devant le corps** (`open_spare`, `open_grass.gdshaderinc`). Entre l'œil et le corps, un brin s'arrête sous la ligne qui va de l'œil au bas du tronc : même corps et même largeur que pour les fougères (`clear_rump`, `clear_head`), il raccourcit au lieu de se tramer, car la trame dans l'herbe grouille sous FSR 2 (étape 2a ci-dessus). Contre le corps, l'herbe reste. L'ombre reste entière. Les touffes et les joncs des vasques (`open_banks.gd`) raccourcissent aussi.
- **Rien au-dessus d'un œil bas** : un brin ne monte pas de plus de 19 à 33° au-dessus de l'œil, plus 10 cm, tirage par brin. Sans effet visible d'un œil haut ou à plus de quelques mètres.
- **Les joncs des vasques** (`open_banks.gd`) ont le même brin arrondi (12 segments, pointe 2 à 5 % plus basse de près), le même retour au brin ordinaire, de 6 à 9 m (`ROUND_WIDE`), et le même balancement. Une vasque a deux nœuds aux mêmes touffes, l'un ou l'autre dessiné selon la portée de visibilité : le maillage change d'un bloc, une fois que le pied le plus proche est à plus de 9 m, donc sans saut. En plus, 324 triangles par touffe et par passe qui les dessine, ombres comprises : calculé, environ 23 000 pour une vasque de forêt (29 000 au pire tirage), 39 000 au désert (63 000). Seules les paient les vasques proches : `ROUND_WIDE` et la portée de la vasque, soit une vingtaine de mètres. Au-delà, rien.
- `--near-grass=off` rend l'herbe d'avant. La rive ne change pas.

Triangles ajoutés, calculés et non mesurés, en millions : herbe / roseaux (marais seulement). C'est un plafond : tout autour de l'œil, là où l'herbe est la plus drue ; environ un tiers est dans le champ, et le shader en efface encore.

| Longueur du corps | Fin de l'arrondi (herbe) | bas | moyen | élevé | ultra |
|---|---|---|---|---|---|
| 0,36 m | 2,2 m | 0,32 / 0,06 | 0,53 / 0,10 | 0,69 / 0,13 | 0,91 / 0,15 |
| 0,72 m (référence) | 3,0 m | 0,47 / 0,08 | 0,77 / 0,13 | 1,01 / 0,16 | 1,33 / 0,19 |
| 1,14 m | 3,7 m | 0,64 / 0,10 | 1,03 / 0,15 | 1,35 / 0,20 | 1,79 / 0,24 |
| 2,2 m (le pire) | 5,0 m | 0,98 / 0,13 | 1,60 / 0,22 | 2,09 / 0,28 | 2,76 / 0,34 |
| 3,6 m et plus | 5,7 m | 0,34 / 0,16 | 0,56 / 0,27 | 0,73 / 0,35 | 1,10 / 0,41 |

Au-delà de 2,2 m, `near` s'éclaircit puis laisse la place à `mid`, trois fois moins dense. S'y ajoutent quelques pixels par lame proche et un calcul de plafond par sommet, pour toutes les familles ; aucune passe ni lecture de texture.

Vu en jeu le 27/12 (graine 2882, marais, de jour, de nuit et en course) et accepté par le `juge`, 8,5 sur 10. Joncs d'une vasque (graine 137488, `16404,21536`, caméra à 30 cm) : ils s'écartent devant le corps, l'encoche ne se remarque pas ; leurs brins sont arrondis de près, vus le 27/12, sans angles.

Limites : `micro` (corps de moins de 36 cm) garde ses 4 segments. Les normales suivent le brin d'origine, pas la pointe retombée. Quand la caméra tourne vite, les brins raccourcis suivent le corps sans vecteur de mouvement propre.

Sources, idées seulement, aucun code repris : brins en courbe de Bézier et 15 sommets de près, exposé « Procedural Grass in Ghost of Tsushima » (GDC 2021, https://gdcvault.com/play/1027214), résumé dans https://projet.liris.cnrs.fr/origami/topics/gdl/gdl_talk_49/GDL26.03_2025.pdf. Aucune source trouvée sur l'herbe qui s'écarte entre la caméra et le corps : règle maison.

## Preuves

- Mêmes touffes à toute densité : `out/essaim/dir-jeu/herbe/lists_check.gd`, 96 cas, 0 écart.
- Triangles en « élevé », trois vues : 10,00 / 6,12 / 9,64 M avant les quarts, 7,91 / 4,84 / 7,80 M après.
- Tri par un fil : 6,98 / 3,92 / 6,35 M aux mêmes vues, soit 12 à 19 % de moins (`count-d.txt` contre `count-b.txt` ; le décor a aussi un peu changé entre les deux comptes).
- Temps de carte : à mesurer par `dir-technique` (file de `docs/studio/perf.md`).
- Compter un lieu du monde ouvert, famille par famille, et le sort de chaque touffe (hors anneau, sans couverture, hors champ, cachée par le relief, vue) : `godot/landscape/tools/open_tri_count.gd`. Preuve en mouvement, au même instant du vent d'une passe à l'autre : `godot/landscape/tools/open_grass_film.gd`.
- Monde ouvert, « élevé », graine 1 (26/12, base `c41ea05`) : l'herbe envoie 5,41 / 5,45 / 5,48 M de triangles à la vue et 1,59 / 1,58 / 1,59 M à l'ombre (naissance `24,23784`, prairie `41472,25500`, forêt `44544,21000`) ; le shader en efface 78 / 46 / 81 % à la vue.
- Moins de lectures par sommet, seul, contre deux témoins (26/12, « élevé », graine 1, vent moyen et fort, caméra fixe, qui tourne et qui marche, seize images par scène) : écart au second témoin 0,26 / 0,18 / 0,24 sur 255 à la naissance et 0,77 / 0,34 / 0,54 en prairie, contre 0,28 / 0,18 / 0,23 et 1,47 / 0,55 / 0,54 entre les deux témoins ; aucune tache qui dure.
