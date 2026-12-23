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

## Du plus petit au plus grand corps

Le recul de repos vaut 3,7 longueurs de patte (0,9 m pour le petit corps de l'éditeur, 1,9 m pour l'hérité, 3,6 m pour le grand) : la créature garde la même part de l'image, un cinquième de la hauteur au garrot. Dans l'herbe, l'œil d'un petit corps monte de 10 cm au-dessus des pointes (borné à 0,3 fois le recul), et les brins collés à l'objectif s'effacent (`cover.gd`, `_lens_fade`). La molette règle le recul de 0,75 à 3,5 fois ce repos ; avant, son minimum était plus loin que le repos du petit corps.

## Ce qu'elle ne traverse pas (`113ae8b`, 23/12)

- **Le sol** : dernier calcul de chaque image, l'œil reste à 0,25 m au moins au-dessus du relief ou de la neige (0,15 m sous l'eau).
- **Les obstacles** : huit points contrôlés le long du bras, avec le vrai dessus de chaque solide (`land.solids_by`). Si plus de 60 % du bras est libre, elle se rapproche ; sinon elle passe à côté (20 à 85°, au plus court) ; sinon un peu par-dessus. Jamais plus raide que 37° au-dessus du corps (`STEEPEST`) : plus de vue plongeante où la créature et l'horizon se perdent.
- **Les mottes et les plantes basses** : elles n'arrêtent pas un corps mais cachent un petit. Pour un corps de moins de 30 cm à la hanche, la caméra les compte comme des obstacles à leur hauteur (mottes de `shore_mounds.gd`, touffes du sous-bois de plus de 22 cm).
- **Un corps pris sous le relief** : la cible de la vue reste au-dessus du sol à sec, au lieu d'envoyer l'œil des mètres plus haut.
- **Le gîte, vu du dedans** (23/12) : `godot/shore/den_room.gd` lit les vraies parois de l'abri (triangles du gîte triés dans un fil au chargement, puis de simples rayons). En marche, l'œil recule tant que rien ne le sépare du corps, racines comprises, et reste sous le vrai plafond. Immobile 0,6 s sans toucher au regard, ou endormi : l'œil tourne autour du corps et se pose au fond, champ élargi de 20°, avec le corps, les parois et l'entrée dans l'image. La place est choisie parmi 153 essais, six par image : corps dégagé (les racines comptent), entrée visible, rien contre l'objectif, pas de dessous de souche en haut de l'image, œil à moins de 40 cm au-dessus du corps. Le regard vise entre le corps et l'entrée ; dos au fond, il tourne vers elle autant que le champ le permet. Si le corps remplit l'abri : sous l'arche, vers l'intérieur. Un pas ou un regard rend la main du côté que l'image montre. L'œil met 3 s à se poser et tourne autour du corps à 2,4 rad/s au plus : moins de 4° en une image à 60 images/s pour le grand corps, 1,4° pour l'hérité au marais.
- **La lumière du gîte** (`den.gd`) : des appoints sans ombre et presque sans atténuation : le jour qui entre par la bouche, ce que le sol renvoie, un froid à peine visible sur la paroi du fond. Deux autres n'éclairent que les corps (calque `BODIES`) : le visage et les pattes vus du fond, et un liseré venu de l'entrée. Tous baissent et bleuissent la nuit.
- La masse noire d'avant était le dessous de la souche, qui pend à 1,4 m du sol au milieu de l'abri : l'œil se plaçait à 1,2 m, collé dessous, du côté que rien n'éclairait. Ce n'était ni une face arrière ni un œil dans la coque.
- Images : `out/essaim/dir-jeu/preuve-images/camera-rocher.png`, `out/essaim/dir-jeu/gite-images/`.
- Limites : dos au fond des Rues basses, l'entrée n'est qu'en partie dans le cadre. Un grand corps qui marche contre la paroi du fond des Rues basses a un instant le dessous de la souche en plein écran. Quelques trous de la voûte restent visibles et la pluie tombe dans l'abri : c'est le décor. Lieux regardés : Rues basses (trois corps), flaque de fonte, marais noyé ; six autres non.

## Une chasseuse avertit ou charge

La vue seule se tourne vers elle ; les commandes gardent `yaw`. Elle reste à l'image de l'avertissement à la fin de la charge : `shore_stage.gd` dit à chaque image, par `peek_at`, si elle chasse encore. Avant, le regard durait 2,2 s et la perdait ensuite.

- **Champ resserré, œil reculé d'autant** : elle fait 70 à 120 pixels de haut en 1080p, et le corps du joueur garde sa part de l'image.
- **Une crête ou un bloc devant elle** : l'œil monte juste assez pour voir par-dessus, sans dépasser 35° au-dessus du corps (`PEEK_STEEP`, plus bas que `STEEPEST`).
- **En courant** : elle passe vers le bord et le champ se rouvre à moitié. Le regard se règle en hauteur pour garder sa tête et les pattes du joueur. Si les deux ne tiennent pas (petit corps vu de haut), le champ s'ouvre.
- **La main** : souris ou stick reprend la vue après 1 s (`PEEK_HOLD`), et ce regard ne revient pas avant l'alerte suivante. Avant, le stick ne l'annulait pas.
- Confort : ce regard n'est ni une secousse ni un éclair, `comfort.gd` ne le change pas. Au plus 4,3° par image à 60 images/s, comme avant.

| Part du temps où elle se voit | Avant | Après |
|---|---|---|
| Rues basses, fuite au pas : alerte / charge | 0 % / 49 % | 78 % / 100 % |
| Flaque de fonte, fuite au pas : alerte / charge | 77 % / 87 % | 78 % / 100 % |
| Rues basses, pilote qui dévale la berge : alerte / charge | 87 % / 57 % | 88 % / 90 % |
| Flaque de fonte, pilote : alerte / charge | 93 % / 96 % | 94 % / 100 % |
| Rues basses, petit corps au pas : alerte / charge | non mesuré | 79 % / 94 % |

Le reste de l'alerte est le demi-tour de la vue (0,6 s). Limite : quand le joueur fuit droit à l'opposé, le sol à 3 m devant lui n'est presque jamais à l'image ; aucune vue ne montre les deux côtés. Petit corps au pied d'une berge raide : il est au bas de l'image, en partie coupé, et seul le haut d'elle dépasse de la crête.

## Où est le code

`godot/shore/shore_camera.gd`, appelé par `godot/shore/shore_stage.gd`. Sticks et lecture des réglages : `godot/shore/controls.gd`.

## Régler

- Joueur : panneau Commandes (vitesses, inversions, zone morte), voir [options](options-commandes-image.md). Molette : recul au sol, de 0,75 à 3,5 fois le recul de repos du corps.
- Développeur : constantes en tête du fichier (`REACH`, `PITCH_REST`, `PITCH_FLIGHT`, `LOOK_HOLD`, `LOOK_EASE`, `TURN_MOST`, `LEAP`).

## Lancer

`godot --path godot -- --start=creature` (ajouter `--autoplay` pour le pilote).

## Limites et non vérifié

- Petit corps qui marche dans la plante d'une motte : les feuilles passent encore devant lui (rien ne les efface).
- Vérifiée au pilote automatique seulement, pas à la main. Captures : `out/essaim/dir-jeu-camera/vol2/`.
- Un arbuste peut masquer la vue à l'atterrissage.
- Piqué raide non essayé.
