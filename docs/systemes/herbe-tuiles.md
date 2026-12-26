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

- **Shader** : `open_shader.gd::build_grass` fabrique la variante de `grass.gdshader` au chargement, avec les fonctions communes d'`open_ground.gdshaderinc` et celles d'`open_grass.gdshaderinc`. Les trois blocs `#ifdef OPEN_WORLD` de `grass.gdshader` ne servent qu'à elle.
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
- **Moins de lectures par sommet** (lot M7, 26/12) : une touffe hors de l'anneau de son lit ne lit aucune carte ; les cartes `glades` et `footprint`, que seule la rive pose, ne sont plus lues ici ; les bruits de la plage ne sont tirés que près de la mer ; les valeurs passées au pixel sont mises à zéro en tête de `vertex()`, pour que le compilateur puisse retirer du premier des deux calculs de la passe de mouvement ce qui ne sert qu'à la couleur. Mêmes touffes, mêmes formules. La rive ne change pas (`#ifdef OPEN_WORLD`). Gain à mesurer par `dir-technique`. Vu par le `juge` en toundra et en prairie, de jour : même image ; rive : `SHORE-CHECK: PASS`. Pas encore filmé au marais ni sur une plage ; gain en temps pas mesuré.
- **Essayé et refusé : l'herbe lointaine hors de la passe de mouvement** (M7, 26/12). Godot 4.8 ne voit pas `TIME` lu dans une fonction annexe : les tuiles `far` et `sweep` au-delà de 45 m × force du vent restaient dans la passe opaque, même pose, vecteur déduit de la caméra par FSR 2. En toundra `24,23784`, « élevé », vent moyen, caméra fixe, la bande de pré lointaine avait 0,6 % de pixels à plus de 16/255 du témoin, contre 0,02 à 0,04 % entre deux témoins, de jour comme de nuit ; rien de visible à l'œil, ni traînée ni scintillement. Gain attendu : 0,3 à 1 ms, non mesuré. Trop peu pour un écart qui sort du bruit.
- `--no-grass` la coupe.

Limites : pas de tri touffe par touffe (`_sift_job` lit des cartes figées, celles-ci défilent), donc plus de triangles envoyés que sur la rive ; coût non mesuré. Au-delà de 86 m, le couvert des arbres devient une moyenne. Roseaux dans les marais, hors de l'eau.

## Preuves

- Mêmes touffes à toute densité : `out/essaim/dir-jeu/herbe/lists_check.gd`, 96 cas, 0 écart.
- Triangles en « élevé », trois vues : 10,00 / 6,12 / 9,64 M avant les quarts, 7,91 / 4,84 / 7,80 M après.
- Tri par un fil : 6,98 / 3,92 / 6,35 M aux mêmes vues, soit 12 à 19 % de moins (`count-d.txt` contre `count-b.txt` ; le décor a aussi un peu changé entre les deux comptes).
- Temps de carte : à mesurer par `dir-technique` (file de `docs/studio/perf.md`).
- Compter un lieu du monde ouvert, famille par famille, et le sort de chaque touffe (hors anneau, sans couverture, hors champ, cachée par le relief, vue) : `godot/landscape/tools/open_tri_count.gd`. Preuve en mouvement, au même instant du vent d'une passe à l'autre : `godot/landscape/tools/open_grass_film.gd`.
- Monde ouvert, « élevé », graine 1 (26/12, base `c41ea05`) : l'herbe envoie 5,41 / 5,45 / 5,48 M de triangles à la vue et 1,59 / 1,58 / 1,59 M à l'ombre (toundra `24,23784`, prairie `41472,25500`, forêt `44544,21000`) ; le shader en efface 78 / 46 / 81 % à la vue.
- Moins de lectures par sommet, seul, contre deux témoins (26/12, « élevé », graine 1, vent moyen et fort, caméra fixe, qui tourne et qui marche, seize images par scène) : écart au second témoin 0,26 / 0,18 / 0,24 sur 255 en toundra et 0,77 / 0,34 / 0,54 en prairie, contre 0,28 / 0,18 / 0,23 et 1,47 / 0,55 / 0,54 entre les deux témoins ; aucune tache qui dure.
