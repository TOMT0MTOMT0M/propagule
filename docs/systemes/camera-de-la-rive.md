# Caméra de la rive

État au 22/12/2026. Commits `c36b280`, `5342855`. Direction : jeu et interface.

## Ce que ça fait

Une seule caméra cadre tout l'âge de la créature : marche, course, nage, plongée, vol, sommeil au gîte, portée du matin.

- Elle suit une ancre lissée du corps, pas les secousses de l'animation.
- L'horizon reste toujours droit, y compris en virage en vol (décision 74).
- En vol : elle recule selon l'envergure et la vitesse (borné), le champ s'ouvre de 3 à 14° selon la vitesse, le regard devance un peu le corps quand la vue est alignée avec lui.
- En vol et en plongée, elle revient derrière le corps après 1,5 s sans toucher au regard, sur 1,2 s, à 2,4 rad/s au plus. Elle ne poursuit pas un demi-tour fait en poussant vers soi.
- Elle se rapproche et monte devant un talus ou un houppier, ne passe pas sous le sol, et ne coupe pas la surface de l'eau.
- Au gîte et pour la portée : cadrage fixe.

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
