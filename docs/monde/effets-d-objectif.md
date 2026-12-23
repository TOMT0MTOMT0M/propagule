# Effets d'objectif

L'image de la rive passe par un objectif : défauts optiques légers. Spec : `docs/specs/016-effets-d-objectif.md`. Mesures sur photos : `docs/references/objectif.md`. L'interface n'est jamais touchée.

## Les effets (`landscape/grade.gd`, `shaders/grade.gdshader`)

| Clé | Effet | Force |
|---|---|---|
| `fringe` | rouge et bleu écartés de 2 px l'un de l'autre au coin en 1080p, 1,3 px au milieu du bord, rien au centre | `FRINGE` 0,0009 |
| `vignette` | bords assombris de 19 % au coin, avec un contraste rendu (`PUNCH` 1,05) ; sous l'eau, 10 % et contraste neutre | `VIGNETTE` 0,19, `VIGNETTE_SUNK` 0,10 |
| `grain` | bruit neuf à chaque image, tons moyens, moitié la nuit | `GRAIN` 0,05 |

La passe d'image ne lit jamais les deux derniers pixels du bord (`RIM`) : l'occlusion ambiante du moteur (SSAO) noircit la dernière colonne, à toute netteté.

## Réglages

Franges actives en « élevé » et « ultra » ; les bords et le grain dès « moyen ». Chaque effet s'éteint seul par sa clé (menu Image) ou, pour un essai, par `--off=fringe` après `--`.

## Capturer

Outil jetable `out/essaim/dir-monde/objectif/lot2/outils/cap.sh <dossier> <cas,…>` : il joue la rive, la fige (pause, carte des chemins gardée) et coupe un effet à la fois sur la même image, dans une seule fenêtre. Cas : rive, soleil, decentre, petite, course, course-dos, nuit, eau. Le nom de chaque image porte le profil, le journal porte les réglages.
