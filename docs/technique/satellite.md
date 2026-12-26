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

Réglages communs : `--cap= --inclinaison= --heure=11 --seed=1 --nuages=0 --couvert=1 --size=1920x1080`. L'altitude se compte au-dessus du sol visé. Une image part quand tous les carrés sont arrivés et tous les fondus finis. Contrôle : `--controle=1` (pentes), `2` (hauteurs), `3` (couleur sans lumière) ; `--finesse=4` lit, dans une petite fenêtre, le détail d'une image quatre fois plus grande ; `--bandeau=1` garde le bandeau sur une image.

À la main : glisser pour avancer, bouton droit pour le cap et l'inclinaison, molette pour l'altitude, flèches et Page haut / Page bas au clavier, O et P pour l'heure, N pour les nuages, Début pour le nord à la verticale, C pour copier la commande, H pour cacher le bandeau, Échap pour quitter.

## Fichiers

| Fichier | Rôle |
|---|---|
| `satellite.gd`, `.tscn` | déroulement, commandes, captures, film |
| `planet_view.gd` | la planète réutilisable : données, maillage, ciel, caméra, œil. Le satellite et l'écran « Où naître ? » s'en servent |
| `orbit.gd` | point visé, altitude, soleil, déroulé de la planète, hauteur d'échelle de l'air |
| `planet_data.gd` | carte, sol à 24 m du monde entier (gardé sur disque), six étages de 12 m à 0,375 m, tracé des rivières |
| `planet_mesh.gd` | onze grilles emboîtées, pas de 0,375 m à 384 m |
| `tints.gd` | **teintes des douze biomes**, couvert, arbres, fondus entre cases au chargement |
| `banner.gd` | bandeau |
| `shaders/planet_shape.gdshaderinc` | sphère qui se déroule, hauteurs à toutes les échelles, niveau des lacs |
| `shaders/planet_color.gdshaderinc` | couleur du sol : végétation, roche, éboulis, neige, plages, rivières, grain, houppiers |
| `shaders/planet_air.gdshaderinc` | air, étoiles, reflet, nuages, pellicule |
| `shaders/ground.gdshader`, `sky.gdshader` | lumière, ombres portées, eau ; ciel et espace |

## Réutiliser la planète

Régler les propriétés de `PlanetView` (`fov`, `clouds`, `floor_pace`, `aside`, `cloud_*`, `film_gain`, `star_gain`, `sun_from_eye`, `moon`, `glow_*`), `add_child`, `open(graine)`, puis à chaque image `read()` ; dès qu'il rend `true`, poser `orbit` et appeler `show_planet(delta)`. Les valeurs par défaut sont celles du satellite. `ground_spot()` et `facing()` placent un repère. Sans carte graphique (`--headless`), la carte se lit et rien ne se dessine.

## Où régler

- Couleur d'un biome : `SOIL`, `LEAF`, `GROWTH` dans `tints.gd`.
- Roche, neige, plage, largeur du fondu des limites : `land_at` dans `planet_color.gdshaderinc`. La neige a un bord fondu de loin et franc de près (sous 2,4 m par pixel) ; une rivière gèle par le froid seul, la neige ne la coupe pas. 
- Rivières : largeur selon le débit, `_stream_width` dans `planet_data.gd` ; méandres (`meander`), bancs de galets (`bend`), végétation des berges (`beside`) et profondeur (`stream_depth`) dans `land_at` ; arrondi des confluents (`round_off`) dans `stream_at`.
- Bord de l'eau : `sandy` dans `land_at` décide où il y a une plage (bruit large, pente, forêt, dureté), `beach` donne sa teinte (galets au froid, sable au chaud, noir près d'un volcan).
- Gorges : `cliff` (roche des parois) dans `land_at`, `bounce` (lumière renvoyée par la paroi d'en face) dans `ground.gdshader`.
- Pôles : `around_pole` dans `planet_air.gdshaderinc` (74 à 79 degrés), `tint_cap` dans `tints.gd`.
- Bleu et voile de l'air : `RAYLEIGH`, `MIE`. Exposition et contraste : `film_gain` et `developed`. Tous dans `planet_air.gdshaderinc`.
- Rondeur de la planète vue de loin : `height_keep` dans `orbit.gd`. Hauteurs vraies jusqu'à 4 km (`TRUE_RELIEF`), puis fondu jusqu'au quart à 40 km (`FAR_RELIEF`, `ROUNDED`). Seule la pose des sommets est écrasée, et l'œil suit le sol posé ; pentes, ombres et creux gardent les hauteurs vraies.
- Épaisseur de l'air, altitudes du déroulé : `air_scale`, `FLAT`, `ROUND` dans `orbit.gd`.
- Clarté de l'eau : `fade` dans `ground.gdshader`.

## Quatre règles à garder

- **Un détail est un écart autour d'une moyenne.** Il s'éteint par ses mips quand le pixel grossit ; jamais de seuil sur l'altitude. C'est ce qui évite les ruptures.
- **L'épaisseur optique de l'air à la verticale ne change jamais.** Seule sa hauteur d'échelle change : fine lisière en orbite, brume au sol, même teinte vue d'en haut.
- **La carte se lit une étape par image** (`read_map`), et le tracé des rivières se calcule dans un fil : l'écran d'attente du globe ne se fige pas.
- **La fenêtre d'un étage est calée sur ses carrés, pas sur le point visé.** Au-delà, l'étage boucle et montrerait les hauteurs du bord opposé.

## L'attente de la planète (essayé le 26/12)

But : retirer l'à-coup de 0,1 à 0,4 s où la planète apparaît. L'image ne change pas : vue du satellite identique à l'octet, écran du globe pareil aux nuages près, qui bougent. **L'à-coup n'est pas supprimé** : il reste deux ou trois images de 0,09 à 0,11 s à l'arrivée, avant comme après, sur une machine chargée. Reste à mesurer au calme (phase 3) ; premier suspect, pas prouvé : les appels `overview`, qui restent sur le fil principal.

- **Dès `open`**, un fil prépare le bruit et les neuf matières, qui ne doivent rien à la planète.
- **Une fois la carte lue**, un fil fait ses cinq images, les rivières et les teintes ; un autre calcule l'empreinte de la DLL et relit le sol à 24 m. Le fil principal ne garde que les appels au pont, qui ne répond qu'à lui.
- **Le shader du sol se prépare pendant l'attente** : la planète est dessinée deux images avec toutes ses mailles réduites à un point. Rien ne se voit.
- **Les matières du monde ouvert** (13 couches et les feuilles) se cuisent sur disque pendant ce temps, dans un fil à priorité basse (`WorldMatters`, `planet_view.gd`). Leur nombre passe en argument : `GpuBake.least_mats`, commun à tous les fils, n'est pas touché. Déjà sur disque, elles ne sont pas relues. Quitter l'écran n'attend pas ce fil ; fermer le jeu l'attend (5 s à l'essai), une seule fois. Ce n'est pas lui qui retient la fermeture : le calcul de la planète, attendu par le pont, la retenait déjà une dizaine de secondes. Si `open_land.gd` ou `landscape_proof.gd` change ses demandes, changer `WANTED`.

## Écarts au contrat

- Le pas de 24 m couvre le monde entier, et non un carré autour du point visé : les ravines se voient dès l'orbite. Premier calcul d'une graine : une dizaine de secondes, puis relu sur disque. Le cache se refait seul si la carte ou la DLL du pont change.
- Les rivières suivent une courbe tracée de case en case d'après le débit et l'altitude ; le pont ne donne pas l'aval.

## Limites

- **Les houppiers dessinés sous 2 km sont une teinte de forêt, pas les vrais arbres du jeu.** Aucun ne correspond à un arbre semé. `--couvert=0` les retire.
- Le tracé d'une rivière est exact à la case (48 m). Méandres, bancs, berges, profondeur et variations de largeur sont dessinés. L'amplitude d'un méandre reste sous la moitié de sa longueur d'onde : au-delà, le tracé se replie et sème des flaques.
- Une limite de biome est fondue sur plusieurs cases (`wide` dans `tints.gd` : 2,1 cases, 3,2 pour un volcan) et lue un peu à côté pour casser le damier : elle montre une zone de passage de quelques centaines de mètres, pas la case exacte.
- Les plages, la houle et les nuages sont dessinés, sans règle de jeu derrière.
- Après 79 degrés, le bord de la banquise est retracé sur la sphère : la part de glace est celle de la carte, sa forme ne l'est plus. Le relief des terres polaires garde des rayons, qui viennent de la carte plane.
- Sous 60 m environ, les houppiers se fondent dans leur teinte moyenne.
- Un déplacement rapide près du sol montre d'abord l'étage grossier, puis le détail.
- L'image par seconde n'a pas été mesurée au calme (décision 119).

## Images de référence

Dans `out/essaim/dir-technique/satellite/rendu/` : `planche-graine1.png`, `planche-graine2.png` (séries), `montagne-60.png`, `cote-60.png`, `sol-30m.png` (vues inclinées), `pole.png`, `bandeau-1600.png`, `planche-film-graine1.png` et `planche-film-graine2.png` (une image du film sur huit ; celle de la graine 2 date d'avant la seconde passe). Réglages : 1920x1080, 11 h, sans nuages, rendu interne au double de la taille ; film en 960x540.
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

**Descente sans saut.** Entre 6 km et 2 km d'altitude, la planète se **déroule** autour du point visé : la même grille de sommets passe de sa position sur la sphère à sa position sur la carte. L'horizon s'aplatit et la déformation s'efface avant la vue de près. Sans cela, le sol changerait de largeur du simple au double à 60° de latitude. À 2 km, une vue de 1 km de rayon n'a plus que 49 m de courbure à rattraper. Déroulée, la carte s'arrête aux pôles : au-delà, `sky.gdshader` prolonge la mer jusqu'au vrai horizon (`sea_beyond`), et la carte se répète d'est en ouest. Au bord même, le fond plonge sous la mer (`drowned`, 3,5 km au plus, moins près d'un pôle) : sa côte dessinait une ligne penchée. Rien de cela au-dessus de 6 km.

## Jugé

`juge`, deux passages (25/12) : 6/10, puis **7/10, à garder**. Continuité 8, réalisme 6,5, relief 7, échelle 7,5. Levés : liseré beige des côtes, gorges noires. À 30 m du sol : 3,5, ce n'est pas le but de l'outil (prendre le ruban).

À reprendre sur la planète générée :
- pôle : anneau de glace troué au centre, bords en confettis (l'étoile, elle, a disparu) ;
- petites rivières de forêt : filets gris clair de largeur constante, qui se lisent comme des pistes ;
- embouchures : le cours s'arrête net au bord de l'eau ; taches des fonds marins à bord dur.

Pas essayé : la fluidité et l'inertie à la main en 1080p.
