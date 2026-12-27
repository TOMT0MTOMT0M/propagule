# Nuages : la voûte calculée au chargement

État au 27/12/2026. Direction : `dir-monde`. Spec : [036](../specs/036-nuages-qui-avancent.md), étape 1 faite et vue en jeu. Les nuages sont encore immobiles.

## Ce que ça fait

Les cumulus sont calculés une fois, en volume, puis rangés dans une image : la voûte. Le ciel et les reflets de l'eau lisent cette image. En jeu, ils ne coûtent qu'une lecture de texture.

- **Où** : `godot/landscape/glsl_clouds.gd` (le calcul), `gpu_bake.gd::clouds` (le lancement et la garde sur disque), `landscape_proof.gd::_stage_clouds` (l'étape du chargement, commune à la rive et au monde ouvert), `shaders/night_sky.gdshaderinc::dome_at` (la lecture).
- **L'image** : 1536 × 1536, en demi-octaèdre (tout le ciel au-dessus de l'horizon), lumière et transmission en demi-flottants, 19 Mo.
- **Le nuage** : une couche de 1,15 à 3,1 km ; base plate, sommets bourgeonnants, tirés de bruits calculés. Chaque point est éclairé par sept sondes vers le soleil et une diffusion multiple approchée.

## Le pas du calcul

Un rayon traverse la couche en deux temps.

1. **Chercher** : 88 pas (`SEEK`) d'un bout à l'autre. Chaque pas est sondé en deux points, sans détail fin, avec une marge (`NEAR`) : le détail peut ajouter un peu de matière au bord.
2. **Découper** : dès que la sonde touche, le pas est coupé en morceaux de 45 m au plus (`CUT`). C'est là que la lumière est calculée.

Avant le 26/12, le pas de recherche servait aussi à la lumière. Il fait 122 m à 10° de hauteur, et un seul suffit à rendre le nuage opaque : le tirage au hasard par point, qui cache les marches, laissait un grain. Le tirage est gardé, il ne porte plus que sur un pas court.

Au-dessus de 30° de hauteur environ, le pas de recherche fait déjà moins de 45 m : le calcul est celui d'avant. Sous 3,7°, le fondu de l'horizon efface tout : rien n'est calculé.

## Les réglages

| Constante | Valeur | Si on y touche |
|---|---|---|
| `SEEK` | 88 | à 44, des traits horizontaux : la recherche manque des bords |
| `CUT` | 0,045 km | plus long, le grain revient ; plus court, presque aucun gain |
| `NEAR` | 0,06 | à 0, le grain remonte un peu (0,031 contre 0,027 sur processeur), pour 2 % de calcul en moins |
| `rows` (`gpu_bake.gd`) | 8 lignes | la longueur d'un envoi à la carte graphique : **ne pas l'allonger**, un envoi trop long fait redémarrer le pilote |

## Le calcul et la garde

- **Par bandes** : 192 envois de 8 lignes, chacun attendu avant le suivant (avant le 26/12 : 96 de 16 lignes).
- **Durée** : 454 et 511 ms avant ce changement, le plus long envoi à 7,5 et 18,8 ms (deux lancements, d'autres fenêtres ouvertes). Après : 661 et 667 ms, le plus long envoi à 6,6 ms (27/12, trois lancements). Une fois, à l'étape de chargement « Le ciel », puis relu sur le disque (`landscape_*_clouds.bin`) tant que ce code ne change pas. Seul sur un banc, le tout a pris 1 254 ms ; les 590 ms hors des envois ne sont pas expliquées. Compté sur processeur, le travail monte de 1,4 fois en tout, et celui du pire envoi baisse d'un tiers environ, puisqu'il a deux fois moins de lignes. Le journal du jeu l'écrit : `LANDSCAPE: cloud dome <ms>, <bandes>, longest <ms>`. Pas de ligne : la voûte a été relue du disque.
- **Sur disque** : `user://landscape_<empreinte>_clouds.bin`. L'empreinte couvre le code du calcul, le soleil et la taille : changer une constante refait la voûte et efface l'ancienne. Il n'y a pas de numéro de version à monter.

## Les limites

- Nuages immobiles, les mêmes à toute heure et pour toute graine (étapes 2 et 3 de la spec).
- Leur lumière est celle d'un soleil figé à 14° : ils restent blancs après le coucher (étape 2).
- Les ombres au sol ne sont pas les leurs (étape 4).
- Un point de la voûte couvre environ deux pixels en 1080p : le bord d'un nuage lointain est un peu mou.

**Mesuré sur la voûte de la carte** (27/12), grain avant puis après, près de l'horizon : 0,070 à 0,027 ; 0,053 à 0,035 ; 0,056 à 0,033 ; 0,091 à 0,067 (la cible de 0,035 n'est pas tenue partout). Haut du ciel inchangé. En jeu, « élevé », jour et couchant, formes et couleurs inchangées. Restent de grands aplats en marches dans les gros nuages. Pas passé au `juge`.
