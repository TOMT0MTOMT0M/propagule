# Caméra de la rive

État au 22/12/2026. Commits `c36b280`, `5342855`. Direction : jeu et interface.

## Ce que ça fait

Une seule caméra cadre tout l'âge de la créature : marche, course, nage, plongée, vol, sommeil au gîte, portée du matin.

- Elle suit une ancre lissée du corps, pas les secousses de l'animation.
- L'horizon reste toujours droit, y compris en virage en vol (décision 74).
- En vol : elle recule selon l'envergure et la vitesse (borné), le champ s'ouvre de 3 à 14° selon la vitesse, le regard devance un peu le corps quand la vue est alignée avec lui.
- En vol et en plongée, elle revient derrière le corps après 1,5 s sans toucher au regard, sur 1,2 s, à 2,4 rad/s au plus. Elle ne poursuit pas un demi-tour fait en poussant vers soi.
- Elle se rapproche et monte devant un talus ou un houppier, ne passe pas sous le sol, et ne coupe pas la surface de l'eau.
- Pour la portée du matin : cadrage fixe.

## Ce qu'elle ne traverse pas (`113ae8b`, 23/12)

- **Le sol** : dernier calcul de chaque image, l'œil reste à 0,25 m au moins au-dessus du relief ou de la neige (0,15 m sous l'eau).
- **Les obstacles** : huit points contrôlés le long du bras ; pierres, ruines et troncs comptent pour 1,5 m de haut avec un œil de 0,2 m. Elle se rapproche et monte vite, puis revient doucement.
- **Le gîte** (`05d6c0a`) : immobile 0,6 s sans toucher au regard, elle prend le cadrage du sommeil, de face, gîte entier ; un pas ou un regard rend la main, du côté que l'image montre. En marche, l'œil reste à une demi-longueur de corps plus 0,3 m, monte sous le toit, puis contourne. Mesuré sur deux lieux, 1 105 images chacun : corps hors champ 0 fois.
- Images : `out/essaim/dir-jeu/preuve-images/camera-rocher.png`, `out/essaim/dir-jeu/gite-images/`.
- Limite : sous la souche des Rues basses, corps adossé au fond, une masse sombre du décor couvre encore plus de la moitié de l'image ; huit lieux non regardés.
- Limite : les obstacles sont des cylindres sans hauteur connue, donc une pierre basse repousse autant qu'une haute.

## Où est le code

`godot/shore/shore_camera.gd`, appelé par `godot/shore/shore_stage.gd`. Sticks et lecture des réglages : `godot/shore/controls.gd`.

## Régler

- Joueur : panneau Commandes (vitesses, inversions, zone morte), voir [options](options-commandes-image.md). Molette : recul au sol, de 1,6 à 9 m.
- Développeur : constantes en tête du fichier (`REACH`, `PITCH_REST`, `PITCH_FLIGHT`, `LOOK_HOLD`, `LOOK_EASE`, `TURN_MOST`, `LEAP`).

## Lancer

`godot --path godot -- --start=creature` (ajouter `--autoplay` pour le pilote).

## Limites et non vérifié

- Vérifiée au pilote automatique seulement, pas à la main. Captures : `out/essaim/dir-jeu-camera/vol2/`.
- Un arbuste peut masquer la vue à l'atterrissage.
- Piqué raide non essayé.
