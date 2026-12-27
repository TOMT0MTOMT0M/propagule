# Textures du paysage : moins de répétition, plus de relief

22/12/2026, direction Monde. Demande de Tom : les textures se répètent, on voit le motif, les raccords se voient, trop peu de relief. Recherche web et lecture du code seules : rien n'a été lancé, mesuré ni téléchargé. Les coûts sont des estimations en lectures de texture par pixel.

## 1. Où nous en sommes (lecture du code)

Chemins sous `godot/landscape/`.

- **Matières** : 9 couches 1024² en deux tableaux (`_c` = couleur + hauteur, `_d` = normale, rugosité, occlusion). Litière, roche, galets, limon, béton, écorce sont des scans Poly Haven (CC0) ; mousse, rouille, rides d'eau sont calculées (`glsl_textures.gd`). Sel, glace, neige, chair : bruit 512² (`matter.gd`), rugosité constante.
- **Sol** (`shaders/terrain.gdshader`) : 5 matières, **mélange par hauteur déjà présent** entre matières. Tuile de 1,6 m, second échantillon tourné de 34° à 4,4 m, variation de teinte à 48 m. Ni hexagones, ni décalage par bruit, ni parallaxe ; normales de détail pour les petites créatures seulement.
- **Roches, ruines, écorce** (`shaders/solid.gdshader`) : placage selon trois axes, sans mélange par hauteur entre axes, sans parallaxe.
- Herbe et petits objets : aucune texture, couleur et bruit.

Causes probables de ce que Tom voit :

| Défaut | Cause dans le code |
|---|---|
| Motif visible de près | `terrain.gdshader:49` : près de la caméra, la tuile de 1,6 m compte pour 70 % |
| Relief plat | `:50-51` : les normales du second échantillon ne sont pas tournées de 34° avec lui, elles contredisent les premières ; `:127` : relief multiplié par 0,5 ; le mélange linéaire des deux échelles moyenne hauteur et normales |
| Raccord sur les pentes | `:101-103` : l'UV de la roche saute d'une projection à l'autre (dérivées aberrantes, liseré) |
| Raccord proche/lointain | `:67` : la méthode de couleur change à la limite |
| Sel, glace, neige pauvres | `matter.gd` : ni hauteur, ni occlusion, rugosité constante |

Non vérifié : que les scans raccordent bien sur leurs bords (supposé).

## 2. Ce que font les jeux réalistes

- **Matières posées par règles** (pente, altitude, écoulement, courbure), quatre textures de premier plan à pavage aléatoire, déplacement de près, rochers et débris dispersés : Ghost Recon Wildlands ([80.lv](https://80.lv/articles/landscape-and-material-pipeline-of-ghost-recon-wildlands/)).
- **Relief et falaises fabriqués sur le GPU** : Far Cry 5 ([GDC Vault](https://gdcvault.com/play/1025480/Terrain-Rendering-in-Far-Cry)).
- **Usage courant** (Unreal, Terrain3D) : couches mélangées par la hauteur, variation à grande échelle, deux échelles selon la distance.
- À retenir : une bonne part du réalisme vient des **cailloux, débris et décalques dispersés**, pas de la texture seule.

## 3. Les techniques, par gain sur effort

| Rang | Technique | Principe | Coût | Chez nous |
|---|---|---|---|---|
| 1 | Tourner les normales du second échantillon ; relief à 1,0 | Correctif | 0 | Deux lignes (`terrain.gdshader:50-51`, `:127`) |
| 2 | Mélange par hauteur entre les deux échelles et entre les trois axes | Le plus haut gagne, au lieu d'une moyenne qui aplatit | 0 | La hauteur est déjà dans l'alpha ; `terrain.gdshader:49-50`, `solid.gdshader:40-42` |
| 3 | Variation à grande échelle étendue | Teinte, clarté **et rugosité** par un bruit de 20 à 80 m | +0 à 1 | Existe pour la teinte (`:130-133`) ; ajouter la rugosité, et la poser sur les roches (`solid.gdshader:64-65`) |
| 4 | Occlusion et rugosité tirées de la hauteur | Creux plus sombres et plus mats, cuits au lancement | 0 | Dans `glsl_textures.gd` et `matter.gd` (matières calculées) |
| 5 | Second échantillon choisi par un bruit (façon HTerrain ou Quilez n° 3) | Deux prises décalées et tournées, départagées par un bruit bas et la hauteur | ×2 (déjà payé) | Remplace le mélange fixe 30/70 de `sample_flat` |
| 6 | Pavage par hexagones (Mikkelsen) | Trois prises sur une grille d'hexagones, tournées et décalées au hasard, contraste rehaussé | ×1,5 (6 lectures au lieu de 4) | Corps de `sample_flat` (`:44-52`) : les 5 matières en profitent. Rotation à 0 pour les motifs orientés (rides, strates) |
| 7 | Normales de détail de près, pour toutes les tailles | Grain fin ajouté sous 3 à 6 m | +1 près | `:139-147`, aujourd'hui réservé aux petites créatures |
| 8 | Raccord de la roche sur les pentes | Deux projections fondues au lieu d'une bascule | +2 sur les pentes | `:101-103` |
| 9 | Parallaxe d'occlusion, roche et galets, sous 6 m | Décalage de l'UV le long du regard d'après la hauteur | +8 à 16 lectures de hauteur, près seulement | Avant `sample_flat` ; code de Godot à reprendre |
| 10 | Vraies bosses près de la caméra | Grille dense qui suit la caméra, déplacée par la hauteur (Godot n'a pas de tessellation) | sommets | La nappe de neige fait déjà cela : même grille pour galets et boue. Plus tard |
| 11 | Stochastique à histogramme préservé (Heitz) | Idem hexagones avec table par texture | fort | Écarté : les hexagones suffisent |

Règles à respecter dans tous les cas : calculer les dérivées avant de transformer les UV et lire avec `textureGrad` (sinon des raccords apparaissent) ; tourner les normales avec l'échantillon ; ne garder que deux matières dominantes par pixel ; couper les effets coûteux avec la distance. Les coûts se multiplient (hexagones × trois axes × quatre couches dépasse 70 lectures).

Formule du mélange par hauteur :

```
m  = max(h1 + w1, h2 + w2) - d;   // d entre 0,1 et 0,2
b1 = max(h1 + w1 - m, 0); b2 = max(h2 + w2 - m, 0);
c  = (c1*b1 + c2*b2) / (b1 + b2); // mêmes poids pour normales et rugosité
```

## 4. Par quoi commencer

1. **Correctifs** (rang 1 et 8) : gain immédiat, risque nul.
2. **Mélange par hauteur partout et second échantillon choisi par un bruit** (rangs 2 et 5).
3. **Hexagones** sur les matières qui se répètent encore (rang 6), puis variation large et normales de détail (rangs 3 et 7).
4. **Matières complètes** pour sel, glace, neige, mousse, rouille (rang 4) ; nouvelles matières CC0 si besoin (sable, vase, cendre, boue).
5. **Parallaxe** sur roche et galets (rang 9), à juger sur image et sur mesure de `dir-technique`.

## 5. Sources et licences

Emprunts de code possibles (licence admise) :

| Source | Licence | Usage |
|---|---|---|
| [mmikk/hextile-demo](https://github.com/mmikk/hextile-demo), article [JCGT 2022](https://jcgt.org/published/0011/03/05/paper.pdf) | MIT (fichier LICENSE lu) | Pavage par hexagones |
| [Portage Godot 4 du pavage par hexagones](https://godotshaders.com/shader/stochastic-hex-tiling-mikkelsens-adaptation/) | MIT annoncée sur la page, à relire avant emprunt | Point de départ |
| [Terrain3D](https://github.com/TokisanGames/Terrain3D) | MIT (vérifiée) | Rotation et décalage par cellule, double échelle, variation large, netteté du mélange par hauteur. On lit, on n'installe pas le greffon |
| [HTerrain](https://github.com/Zylann/godot_heightmap_plugin) | MIT selon l'Asset Library, LICENSE non lu | `u_tile_reduction` : second échantillon tourné, choisi par damier déformé |
| Godot, `scene/resources/material.cpp` | MIT | Code de la parallaxe d'occlusion (branche 4.8 à vérifier) |
| [Material Maker](https://github.com/RodZill4/material-maker) | MIT (vérifiée) | Idées de nœuds ; rien à installer sans l'accord de Tom |
| [ambientCG](https://docs.ambientcg.com/license/) | CC0 1.0 (vérifiée) | Matières complètes |
| [Poly Haven](https://polyhaven.com/license) | CC0 pour les assets (vérifiée) | Déjà utilisé |

Inigo Quilez, [répétition](https://iquilezles.org/articles/texturerepetition/) et [biplanaire](https://iquilezles.org/articles/biplanar/) : les extraits techniques de ses articles sont sous MIT, dit [l'introduction de leur liste](https://iquilezles.org/articles/) (lue le 27/12/2026), pas chaque page. Ses Shadertoy se vérifient un par un : [« Elevated »](https://www.shadertoy.com/view/MdX3Rr) interdit tout réemploi.

Idée seulement, pas de code (aucune licence affichée) : Ben Golus, [normales en triplanaire](https://bgolus.medium.com/normal-mapping-for-a-triplanar-shader-10bf39dca05a) (page non relue directement) ; [mélange de normales de détail](https://blog.selfshadow.com/publications/blending-in-detail) ; [mélange par hauteur](https://gamedeveloper.com/programming/advanced-terrain-texture-splatting) ; Heitz et Neyret ([HAL](https://hal.archives-ouvertes.fr/LJK/hal-01824773v1)) ; prototype Unity sans licence trouvée.

**Interdits** : Megascans/Fab, textures.com (interdit la publication en open source), tout CC-BY-NC.

Tout emprunt effectif sera noté dans `THIRD_PARTY.md`.
