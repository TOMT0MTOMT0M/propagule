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
- **Le gîte, vu du dedans** (23/12) : `godot/shore/den_room.gd` lit les vraies parois de l'abri (triangles du gîte triés dans un fil au chargement, puis de simples rayons). En marche, l'œil recule tant que rien ne le sépare du corps, racines comprises, et reste sous le vrai plafond. Immobile 0,6 s sans toucher au regard, ou endormi : l'œil tourne autour du corps et se pose au fond, champ élargi de 20°, avec le corps, les parois et l'entrée dans l'image. La place est choisie parmi 102 essais (vue dégagée vers le corps, rien contre l'objectif, entrée visible), six par image. Si le corps remplit l'abri : sous l'arche, vers l'intérieur. Un pas ou un regard rend la main du côté que l'image montre.
- **La lumière du gîte** (`den.gd`) : deux appoints sans ombre et presque sans atténuation, le jour qui entre par la bouche et ce que le sol renvoie ; ils baissent et bleuissent la nuit.
- La masse noire d'avant était le dessous de la souche, qui pend à 1,4 m du sol au milieu de l'abri : l'œil se plaçait à 1,2 m, collé dessous, du côté que rien n'éclairait. Ce n'était ni une face arrière ni un œil dans la coque.
- Images : `out/essaim/dir-jeu/preuve-images/camera-rocher.png`, `out/essaim/dir-jeu/gite-images/`.
- Limite : dos à la paroi du fond, l'entrée sort souvent du cadre. Au franchissement d'une racine, le rapprochement est vif (0,2 m et 6° en une image au plus). La souche et quelques trous de la voûte restent visibles, et la pluie tombe dans l'abri : c'est le décor. Lieux regardés : Rues basses, flaque de fonte, marais noyé ; six autres non.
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
