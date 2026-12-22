# Textures du terrain et des pierres

Page lue le 22/12/2026 vers 14 h sur l'**état commité** (commit `3a9b9f9` compris). Au même moment, `glsl_textures.gd` et `shaders/terrain.gdshader` étaient en cours de modification par d'autres agents (matières calculées, moteur de traces) : ces changements ne sont pas décrits ici.

## Ce que fait le système

Au chargement, le jeu fabrique deux piles de textures 1024² : les matières (`mat`) et les feuillages (`leaf`). Une couche est soit un scan libre, soit une matière calculée par la carte graphique. Le sol mélange cinq matières selon la pente, l'humidité et la hauteur au-dessus de l'eau. Pour casser la répétition, il mélange par hauteur (le plus haut gagne, au lieu d'une moyenne) et pave le sol proche par hexagones tournés au hasard. Les roches, ruines et écorces sont plaquées sur trois axes, eux aussi départagés par la hauteur.

## Les couches

Chaque pile a deux tableaux : couleur + hauteur (ou découpe), puis normale + rugosité + occlusion (ou finesse).

| Couche `mat` | Matière | Origine |
|---|---|---|
| 0 | litière | scan |
| 1 | mousse | calculée |
| 2 | roche | scan |
| 3 | galets | scan |
| 4 | limon | scan |
| 5 | béton | scan |
| 6 | rouille | calculée |
| 7 | écorce | scan |
| 8 | rides d'eau | calculée |

Les six couches `leaf` (0 à 5) sont toutes des scans recomposés. Les couches 1, 3 et 4 sont redécoupées au chargement en bouquets de petits rameaux (`_sprigs`).

Le sel, la glace et la neige posés par le lieu et les gîtes sont à part : ce sont des `StandardMaterial3D` faits de bruit 512² (`matter.gd`), projetés en repère du monde, sans hauteur ni occlusion, à rugosité constante.

## Fichiers (sous `godot/landscape/`)

| Fichier | Rôle |
|---|---|
| `textures/mat_*.webp`, `textures/leaf_*.webp` | scans préparés |
| `tools/pack_textures.py` | prépare ces `.webp` à partir des scans téléchargés |
| `glsl_textures.gd` | calcul des matières (shader de calcul) |
| `gpu_bake.gd` | assemble les deux piles (`texture_arrays`) et les met en cache |
| `matter.gd` | sel, glace, neige ; blocs et croûtes irréguliers |
| `shaders/tiling.gdshaderinc` | mélange par hauteur et pavage par hexagones |
| `shaders/terrain.gdshader` | sol |
| `shaders/solid.gdshader` | roche, béton, acier, écorce |

## Cache

Les piles calculées sont écrites dans le dossier `user://` de Godot : `landscape_<empreinte>_<première couche>_<nombre>_<taille>.bin`. L'empreinte dépend du code de `glsl_textures.gd` et du contenu des scans. Un changement refait le calcul et efface l'ancien fichier. Pour forcer : supprimer ces fichiers. Le bouton « Vider » du menu Image ne les touche pas (il vide `user://cache/`).

## Le shader du sol

- **Cinq matières** : litière, mousse, roche, galets, limon. Une matière dont le poids est sous 0,02 n'est pas lue.
- **Deux échelles** au loin : une tuile d'environ 1,6 m et une autre tournée de 34°, d'environ 4,4 m, départagées par un bruit et par la hauteur.
- **Hexagones** près de la caméra : pleins jusqu'à 34 m, fondus jusqu'à 48 m. Trois prises tournées et décalées. Les matières discrètes (poids faible face à la dominante) s'en passent.
- **Roche en pente** : vue de dessus fondue avec deux vues de côté, sans bascule.
- **Grain** sous 3 m pour les petites créatures (`fine_grain`).
- Par-dessus : croûte de sel, bande mouillée, empreintes, pluie et flaques, neige et givre.
- Le sol lointain (`far_ground`) n'utilise que des teintes et quelques lectures de bruit.

`solid.gdshader` utilise le mélange par hauteur entre ses trois axes. Il n'utilise **pas** le pavage par hexagones.

## Lancer et capturer

Depuis la scène d'essai du paysage (PowerShell) :

```powershell
& "T:\tools\godot\4.8\Godot_v4.8-stable_win64_console.exe" --path T:\propagule\godot res://scenes/landscape_proof.tscn -- --quality=2 --shots=T:\propagule\out\textures --only=troisieme-personne,riviere,sous-bois
```

La scène prend ses captures dans le dossier donné puis quitte. Le log affiche `LANDSCAPE: textures N ms`. Une fenêtre est obligatoire : sans carte de calcul (`--headless`), rien n'est dessiné. `--site=<id>` change de lieu.

Planche avant/après de la direction : `out/essaim/dir-monde/textures/planche-avant-apres.png`.

## Régler

| Réglage | Où | Effet |
|---|---|---|
| `hex_tiling` | clé de `PROFILES` / `OPTIONS` ([réglages vidéo](reglages-video-du-paysage.md)), uniform du sol | pavage par hexagones ; coupé en « bas » |
| `fine_grain` | uniform du sol, posé selon la taille de la créature | grain au ras du sol |
| `print_depth` | uniform du sol, posé selon la taille | profondeur des empreintes |
| `HEX_GRID` (1,8) | constante de `tiling.gdshaderinc` | taille des hexagones |
| `layer`, `tiles`, `moss`, `stains`, `relief`, `bury`, `facets`, `tint` | uniforms de `solid.gdshader` | matière, échelle, mousse, coulures, relief, terre au pied |

## Limites connues

- Selon la direction, le sol nu d'herbe rase reste un tapis vert mou, et la mousse garde un grain de tissu.
- Pas encore fait (étapes 4 à 6 du lot) : variation large de rugosité, normales de détail pour toutes les tailles, matières complètes pour sel, glace, neige, parallaxe.
- Non vérifié : que les scans raccordent bien sur leurs bords (supposé dans l'étude).
- **Coût non mesuré.** Les chiffres de l'étude sont des estimations.
- Vérification : `VERIFY: PASS` sur l'état commité `f72e8d6`, d'après le tableau de la direction (`verify-commit.sh`) ; il ne juge ni l'image ni le coût.

## Sources et licences

| Source | Licence | Usage |
|---|---|---|
| Poly Haven (matières et atlas de plantes) | CC0 | scans `mat_*`, `leaf_0`, `leaf_3`, `leaf_5` |
| ambientCG (LeafSet014, 016, 017, 024) | CC0 | `leaf_1`, `leaf_2`, `leaf_4` |
| [mmikk/hextile-demo](https://github.com/mmikk/hextile-demo) (Mikkelsen, JCGT 2022) | MIT | pavage par hexagones, réécrit d'après l'article |

Détail dans [THIRD_PARTY.md](../../THIRD_PARTY.md). Étude d'origine : [references/textures.md](../references/textures.md) (ses numéros de ligne datent d'avant le lot).
