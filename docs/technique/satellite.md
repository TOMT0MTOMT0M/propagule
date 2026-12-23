# Le satellite : voir le monde ouvert de partout

**Statut : conçu le 23/12/2026, rien n'est codé.** Demande de Tom : une caméra libre en orbite autour du monde vu comme une planète, qui zoome jusqu'au sol. Outil de studio : rien dans `core_sim`, aucune partie lue ni écrite (sauvegarde à part, comme les captures).

## Ce qu'il fera

| Vue | Altitude | Ce qu'on voit | Il faut |
|---|---|---|---|
| Lointaine | au-dessus de 2 km | la planète habillée de la carte du monde : relief adouci, biomes, eau, lieux de naissance | la carte du lot 1 de la [spec 017](../specs/017-monde-ouvert.md) (`dir-monde`) |
| Proche | de 2 km à 2 m du sol | le vrai terrain, puis ses arbres, à mesure des lots | le ruban de l'[ADR 0005](../adr/0005-monde-continu.md) (`dir-technique`) |

- **À la main** : `SATELLITE.cmd` à la racine, séparé de `JOUER.cmd` pour ne rien risquer dans le lanceur du jeu. Glisser : tourner autour du monde ou avancer au-dessus du sol. Bouton droit : cap et inclinaison. Molette : zoom, plus lent près du sol. Flèches et Page haut / Page bas : la même chose au clavier. L'écran affiche latitude, longitude, altitude, cap et la commande de capture à recopier.
- **En script** : `bash scripts/satellite.sh --lat=<°> --lon=<°> --alt=<m au-dessus du sol> --cap=<°> --inclinaison=<°> --heure=<h> --out=<image.png>`, plus `--weather=`, `--quality=`, `--size=1280x720`. Une place dans la file des captures (`window-token.sh`), une ligne de verdict `SATELLITE: PASS` ou `FAIL`. L'image n'est prise qu'une fois tous les morceaux de la vue chargés.
- **Preuves du monde ouvert** : chaque lot de la spec 017 donne ses coordonnées ; elles remplacent les vues fixes de `planche-textures.sh`, qui reste pour l'ancien décor.
- L'Anneau Muet n'est montré que sur demande (`--caches`), pour ne pas gâcher la découverte.

## La sphère et la carte

Le monde du jeu est une carte plane de 64 512 × 32 256 m, qui boucle d'est en ouest. Elle est deux fois plus large que haute : c'est une projection équirectangulaire, où un degré fait 179,2 m dans les deux sens.

- `longitude = x × 360 / 64 512 − 180` ; `latitude = 90 − y × 180 / 32 256` (x vers l'est, y vers le sud). À confirmer par la fonction unique en Rust demandée par la règle 2 de la spec : le satellite l'appellera, il n'aura pas sa propre formule.
- Rayon de la planète montrée : 64 512 / 2π = 10 267 m. À l'équateur, les distances vues d'en haut sont celles du sol.

**Ce qui se déforme.** Du nord au sud, rien. D'est en ouest, la sphère resserre ce que la carte garde large, d'un facteur cos(latitude) :

| Latitude | 1 km de marche vers l'est paraît, sur la sphère |
|---|---|
| 0° | 1 km |
| 45° | 707 m |
| 60° | 500 m |
| 75° | 259 m |
| 85° | 87 m |
| pôle | un point : tout le bord nord de la carte, 64 km |

Un lac rond au sol paraît donc étroit vu d'orbite dans le Grand Nord, et on fait le tour du pôle sur la sphère alors que dans le jeu la banquise ferme le monde. C'est la forme du monde, pas un défaut de l'outil.

**Descente sans saut.** Entre 6 km et 2 km d'altitude, la planète se **déroule** autour du point visé : la même grille de sommets passe de sa position sur la sphère à sa position sur la carte. L'horizon s'aplatit et la déformation s'efface avant l'arrivée du vrai terrain. Sans cela, le sol changerait de largeur du simple au double à 60° de latitude. À 2 km, une vue de 1 km de rayon n'a plus que 49 m de courbure à rattraper.

## Étapes

1. **Vue lointaine**, au commit de la carte par `dir-monde` : la grille, l'habillage, l'orbite, `SATELLITE.cmd`, `scripts/satellite.sh`. On part de `godot/globe/` (nuages, air, lumière de `planet.gdshader`) sans modifier l'écran de choix du jeu. Fini quand : les lieux de naissance tombent à leur place sur la carte à un pixel de carte près (48 m), une image regardée.
2. **Vue proche**, avec le ruban : les anneaux de terrain suivent le point visé au lieu du joueur. Fini quand : une descente de l'orbite à 5 m du sol, filmée, sans saut ni trou.
3. **Arbres, eau, biomes** : rien à écrire ici, ils arrivent avec les lots de la spec.

## Limites déjà connues

- Les seuils de 6 km et 2 km sont choisis, pas essayés.
- À la main, un déplacement rapide près du sol montrera d'abord l'anneau grossier, puis le détail.
- Un outil de vue ne prouve ni la marche, ni les collisions, ni les images par seconde.
