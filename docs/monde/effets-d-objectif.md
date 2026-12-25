# Effets d'objectif

L'image de la rive passe par un objectif : mise au point sur la créature, défauts optiques légers. Spec : `docs/specs/016-effets-d-objectif.md`. Mesures sur photos : `docs/references/objectif.md`. L'interface n'est jamais touchée.

## Profondeur de champ (`landscape/lens.gd`, clé `dof`)

- `landscape_proof.gd` donne à chaque image le milieu du corps et sa taille (`_subject()`) : la créature de la scène qui porte le paysage (`player`), sinon la doublure.
- Le rayon du flou est 80 % (`SHARE`) de celui d'un objectif à f/1,4 (`OPENING`) sur le champ de la caméra, borné à 3 px en 1080p (`WIDEST`) : au-delà, une épave ou une chasseuse sombre se dissout dans le fond.
- Tout est net du sujet à 7,5 longueurs de corps derrière lui (`KEPT`), soit 10 m pour une créature de 1,1 m : ce qu'elle mange, chasse ou fuit se lit. Au-delà le flou monte peu à peu et il est plein six fois plus loin (`FAR_FULL`), dix fois pour un corps de 0,35 m et moins (`FAR_FULL_SMALL`). À flou réel dès le sujet, l'image paraît voilée.
- Devant, tout est net de la créature jusqu'à 35 % du chemin depuis l'objectif (`NEAR_CLEAR`), et le flou est plein à 55 % de cette distance (`NEAR_FULL`) : seuls la terre et les feuilles au ras de l'objectif se floutent. Avant le 25/12, il naissait au bout du corps : sur une pente du ruban, tout le premier plan de roche était flou.
- En course, jusqu'à 45 % de flou en moins (`RUN_LOSS`) ; la nuit, 85 % (`NIGHT_LOSS`), sinon les étoiles deviennent des pastilles. Si la chasseuse est dans le cadre à moins de 45 m (`THREAT_FAR`), la zone nette s'étend peu à peu jusqu'à elle. En danger, elle ou la bête embusquée est nette à toute distance, même entre le joueur et l'objectif. Si la créature sort du cadre (regard vers la chasseuse), le flou s'éteint.
- Le flou est celui du moteur (`CameraAttributesPractical`), calculé après FSR 2.

## Les autres effets (`landscape/grade.gd`, `shaders/grade.gdshader`, `landscape/optics.gd`)

| Clé | Effet | Force |
|---|---|---|
| `glow` | halo du moteur, sur ce qui dépasse nettement le blanc | `GLOW` 0,38, seuil 3,0 |
| `flare` | lueur autour du soleil et taches très pâles sur la droite soleil - centre ; seulement soleil dans le champ, masqué par le décor, nul sous l'eau et la nuit | `FLARE` 0,16 |
| `motion_blur` | flou le long du chemin de chaque pixel, obturateur à 90° (à 180°, le terrain ne se lit plus dans une course en travers), 19 px au plus ; nul à l'arrêt et sur une coupe ; la créature reste nette, l'herbe autour d'elle file | `SHUTTER` 0,25, `LONGEST` 0,018 |
| `fringe` | rouge et bleu écartés de 2 px l'un de l'autre au coin en 1080p, 1,3 px au milieu du bord, rien au centre | `FRINGE` 0,0009 |
| `vignette` | bords assombris de 19 % au coin, avec un contraste rendu (`PUNCH` 1,05) ; sous l'eau, 10 % et contraste neutre | `VIGNETTE` 0,19, `VIGNETTE_SUNK` 0,10 |
| `grain` | bruit neuf à chaque image, tons moyens, moitié la nuit | `GRAIN` 0,05 |

`optics.gd` est un `CompositorEffect` (interface expérimentale du moteur, isolée dans ce fichier) : il écrit le chemin des pixels et la part visible du soleil, il ne touche pas à l'image. Le flou de mouvement se fait après FSR 2, dans la passe d'image.

**En danger** (chasseuse qui avertit ou charge, bête embusquée qui annonce ou frappe : `_menace()` dans `landscape_proof.gd`), le flou de mouvement s'éteint en 0,2 s (`ALARM_RISE`) et revient en 1,5 s une fois le danger passé (`ALARM_FALL`).

La passe d'image ne lit jamais les deux derniers pixels du bord (`RIM`) : l'occlusion ambiante du moteur (SSAO) noircit la dernière colonne, à toute netteté.

Quand la netteté ou la fenêtre change, la carte des chemins change de taille : `grade.gd` prend la neuve, le dit (`taken`), et `optics.gd` rend l'ancienne ensuite. Rendue plus tôt, elle cassait le matériau dès que la passe était cachée (autre caméra).

## Réglages

Actifs en « élevé » et « ultra » ; le halo l'est partout, les bords et le grain dès « moyen ». Chaque effet s'éteint seul par sa clé (menu Image) ou, pour un essai, par `--off=dof` après `--`.

## Capturer

Outil jetable `out/essaim/dir-monde/objectif/lot2/outils/cap.sh <dossier> <cas,…>` : il joue la rive, la fige (pause, carte des chemins gardée) et coupe un effet à la fois sur la même image, dans une seule fenêtre. Cas : rive, soleil, decentre, petite, course, course-dos, nuit, eau. Le nom de chaque image porte le profil, le journal porte les réglages.

## Coût en « élevé »

RTX 3060 Ti, 1080p, rive au soleil, caméra qui balaie, variantes alternées dans une même fenêtre (10 tours). Carte partagée avec d'autres fenêtres : écarts, à confirmer au calme.

| Effet | Passes du moteur | Écart apparié : médiane (quartiles) |
|---|---|---|
| Profondeur de champ | 0,41 ms | 0,71 ms (0,48 à 1,33) |
| Halo | 0,34 ms (halo 0,18, tons 0,16) | 0,52 ms (0,27 à 0,58) |
| Flou de mouvement | 0,29 ms (chemins 0,08, image 0,21) | 0,54 ms (0,41 à 1,42) |
| Reflets, franges, bords, grain | 0,03 ms ensemble | sous le bruit (0,1 à 0,3 ms chacun) |
| **Tous** | **1,07 ms** | **1,39 ms (1,31 à 2,16)** |

Budget : 1,5 ms. Bruit de la mesure (deux fois la même image) : 0,1 à 0,2 ms.

## Limites connues

- Un seul plan de mise au point : au-delà de 10 m, une proie s'adoucit tant que la caméra reste sur le joueur.
- Le flou du moteur prend ses échantillons sur l'écran : l'eau transparente et ses reflets se floutent à la distance de ce qui est derrière la surface.
- Les voiles translucides de la créature (`veil.gdshader`, bout lumineux de l'antenne) n'écrivent pas de profondeur : ils prennent le flou du fond. À corriger dans la matière, pas ici.
- Le flou de mouvement ne connaît la créature que par son mouvement : une plante qui touche le corps en course garde un liseré net.
