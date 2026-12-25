# Le satellite : voir le monde de partout

**Statut (25/12/2026) : marche, de 40 km au sol.** Demande de Tom : une caméra libre en orbite autour du monde vu comme une planète, qui zoome jusqu'au sol. Outil de studio : aucune partie lue ni écrite, rien dans `core_sim`. Il lit la carte de la graine donnée et ne suppose rien de la vraie Terre : la planète générée (décision 120) s'y affichera telle quelle.

Un seul maillage, une seule couleur et une seule lumière, de la planète entière au sol : rien ne bascule d'une vue à une autre. Les hauteurs sont celles du jeu, calculées par `PlanetMap` (`crates/godot_bridge/src/planet_map.rs`) ; les matières et la lumière sont propres à l'outil. Pour voir le sol tel que le joueur le voit, prendre le ruban (`--world=open`).

## Lancer

| Besoin | Commande |
|---|---|
| À la main | `SATELLITE.cmd` (arguments facultatifs : `--seed=2 --lat=12 --lon=20 --alt=5000`) |
| Une image | `bash scripts/satellite.sh --lat= --lon= --alt= --out=<png>` ; `--x= --y=` (m du monde) à la place de lat/lon |
| Une série | `--serie=<dossier>` : 40, 15, 6, 4, 2, 1 km, 500 m, 200 m |
| Une descente | `--film=<dossier>` : 120 images de 40 km à 200 m, et `ecarts.csv` |

Réglages communs : `--cap= --inclinaison= --heure=11 --seed=1 --nuages=0 --couvert=1 --size=1920x1080`. L'altitude se compte au-dessus du sol visé. Une image part quand tous les carrés sont arrivés et tous les fondus finis. Contrôle : `--controle=1` (pentes), `2` (hauteurs), `3` (couleur sans lumière) ; `--finesse=4` lit, dans une petite fenêtre, le détail d'une image quatre fois plus grande.

À la main : glisser pour avancer, bouton droit pour le cap et l'inclinaison, molette pour l'altitude, flèches et Page haut / Page bas au clavier, O et P pour l'heure, N pour les nuages, Début pour le nord à la verticale, C pour copier la commande, H pour cacher le bandeau, Échap pour quitter.

## Fichiers

| Fichier | Rôle |
|---|---|
| `satellite.gd`, `.tscn` | déroulement, commandes, captures, film |
| `orbit.gd` | point visé, altitude, soleil, déroulé de la planète, hauteur d'échelle de l'air |
| `planet_data.gd` | carte, sol à 24 m du monde entier (gardé sur disque), six étages de 12 m à 0,375 m, tracé des rivières |
| `planet_mesh.gd` | onze grilles emboîtées, pas de 0,375 m à 384 m |
| `tints.gd` | **teintes des douze biomes**, couvert, arbres, fondus entre cases au chargement |
| `banner.gd` | bandeau |
| `shaders/planet_shape.gdshaderinc` | sphère qui se déroule, hauteurs à toutes les échelles, niveau des lacs |
| `shaders/planet_color.gdshaderinc` | couleur du sol : végétation, roche, éboulis, neige, plages, rivières, grain, houppiers |
| `shaders/planet_air.gdshaderinc` | air, étoiles, reflet, nuages, pellicule |
| `shaders/ground.gdshader`, `sky.gdshader` | lumière, ombres portées, eau ; ciel et espace |

## Où régler

- Couleur d'un biome : `SOIL`, `LEAF`, `GROWTH` dans `tints.gd`.
- Roche, neige, plage, largeur du fondu des limites : `land_at` dans `planet_color.gdshaderinc`. Largeur des rivières : `_trace_streams` dans `planet_data.gd`.
- Bleu et voile de l'air : `RAYLEIGH`, `MIE`. Exposition et contraste : `FILM_GAIN` et `developed`. Tous dans `planet_air.gdshaderinc`.
- Épaisseur de l'air, altitudes du déroulé : `air_scale`, `FLAT`, `ROUND` dans `orbit.gd`.
- Clarté de l'eau : `fade` dans `ground.gdshader`.

## Trois règles à garder

- **Un détail est un écart autour d'une moyenne.** Il s'éteint par ses mips quand le pixel grossit ; jamais de seuil sur l'altitude. C'est ce qui évite les ruptures.
- **L'épaisseur optique de l'air à la verticale ne change jamais.** Seule sa hauteur d'échelle change : fine lisière en orbite, brume au sol, même teinte vue d'en haut.
- **La fenêtre d'un étage est calée sur ses carrés, pas sur le point visé.** Au-delà, l'étage boucle et montrerait les hauteurs du bord opposé.

## Écarts au contrat

- Le pas de 24 m couvre le monde entier, et non un carré autour du point visé : les ravines se voient dès l'orbite. Premier calcul d'une graine : une dizaine de secondes, puis relu sur disque. Le cache se refait seul si la carte ou la DLL du pont change.
- Les rivières suivent une courbe tracée de case en case d'après le débit et l'altitude ; le pont ne donne pas l'aval.

## Limites

- **Les houppiers dessinés sous 2 km sont une teinte de forêt, pas les vrais arbres du jeu.** Aucun ne correspond à un arbre semé. `--couvert=0` les retire.
- Le tracé d'une rivière est exact à la case (48 m) ; ses méandres plus fins sont dessinés.
- Une limite de biome est fondue sur plusieurs cases (`wide` dans `tints.gd` : 2,1 cases, 3,2 pour un volcan) et lue un peu à côté pour casser le damier : elle montre une zone de passage de quelques centaines de mètres, pas la case exacte.
- Les plages, la houle et les nuages sont dessinés, sans règle de jeu derrière.
- Au pôle, la carte plane se referme en un point : la banquise y dessine une étoile.
- Sous 60 m environ, les houppiers se fondent dans leur teinte moyenne.
- Un déplacement rapide près du sol montre d'abord l'étage grossier, puis le détail.
- L'image par seconde n'a pas été mesurée au calme (décision 119).

## Images de référence

Dans `out/essaim/dir-technique/satellite/rendu/` : `planche-graine1.png`, `planche-graine2.png` (séries), `montagne-60.png`, `cote-60.png` (vues inclinées), `planche-film-graine1.png` (une image du film sur huit). Réglages : 1920x1080, 11 h, sans nuages, rendu interne au double de la taille ; film en 960x540.
Teintes comparées à des vues Sentinel-2 en couleurs vraies et à des vues « Blue Marble » (Wikimedia Commons), regardées seulement : rien n'en est repris.

## La sphère et la carte

Le monde du jeu est une carte plane de 64 512 × 32 256 m, qui boucle d'est en ouest. Elle est deux fois plus large que haute : c'est une projection équirectangulaire, où un degré fait 179,2 m dans les deux sens.

- `longitude = x × 360 / 64 512 − 180` ; `latitude = 90 − y × 180 / 32 256` (x vers l'est, y vers le sud). Le passage se fait par la fonction unique du Rust (`PlanetMap.lonlat`, `place_mm`).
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

Un lac rond au sol paraît donc étroit vu d'orbite près des pôles, et on fait le tour du pôle sur la sphère alors que dans le jeu la banquise ferme le monde. C'est la forme du monde, pas un défaut de l'outil.

**Descente sans saut.** Entre 6 km et 2 km d'altitude, la planète se **déroule** autour du point visé : la même grille de sommets passe de sa position sur la sphère à sa position sur la carte. L'horizon s'aplatit et la déformation s'efface avant la vue de près. Sans cela, le sol changerait de largeur du simple au double à 60° de latitude. À 2 km, une vue de 1 km de rayon n'a plus que 49 m de courbure à rattraper.

## Jugé

`juge`, premier passage (25/12) : 6/10, à reprendre. Continuité 6, réalisme 6, relief 6, échelle 7. Défauts : lignes droites dans le relief (elles viennent de la carte), rivières lues comme des routes, gorges trop noires. Seconde passe en cours sur ce qui dépend du rendu.
