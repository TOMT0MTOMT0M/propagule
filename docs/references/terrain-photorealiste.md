# Terrain photoréaliste : ce qui manque encore

22/12/2026. Complément de [textures.md](textures.md) et [textures-du-terrain.md](../monde/textures-du-terrain.md) (hexagones, mélange par hauteur, triplanaire déjà faits ; non repris ici). Recherche web et lecture du code : rien lancé, mesuré ni téléchargé (hors consultation de pages). Les gains et coûts sont des **estimations**.

## Constats nouveaux

- **Godot n'a pas de tessellation intégrée** : [proposition 14105](https://github.com/godotengine/godot-proposals/issues/14105), [14103](https://github.com/godotengine/godot-proposals/issues/14103). Le relief proche passe par une grille dense déplacée ou par la parallaxe. Pas de texturation virtuelle intégrée constatée ([proposition 1834](https://github.com/godotengine/godot-proposals/issues/1834)).
- [Terrain3D](https://terrain3d.readthedocs.io/en/latest/docs/displacement.html) (MIT) sait déplacer : grille clipmap subdivisée autour de la caméra, hauteurs calculées dans un atlas refait seulement quand le maillage bouge. Sa doc prévient d'un coût possiblement important et d'un décalage avec la collision.
- [godot-surface-displacement](https://github.com/M-Rocchinotti/godot-surface-displacement) (Godot 4.7+, MIT annoncée, **fichier LICENSE non lu**) : parallaxe + grille déplacée près de la caméra + cailloux dispersés par particules GPU. Mesures de l'auteur sur GTX 1080 en 1080p : +0,84 ms (bas), +1,89 ms (moyen), +2,14 ms (haut), +4,54 ms (ultra).
- Ghost Recon Wildlands ([80.lv](https://80.lv/articles/landscape-and-material-pipeline-of-ghost-recon-wildlands/)) : cailloux et décalques dispersés selon pente et courbure ; flaques = normale aplatie et couleur remplacée sous un masque.
- Surfaces mouillées ([Lagarde](https://seblagarde.wordpress.com/2013/04/14/water-drop-3b-physically-based-wet-surfaces/)) : assombrissement selon la **porosité** (déduite de la rugosité), normale aplatie à mesure que l'eau monte, trois états (mouillé, trempé, flaque), les flaques sèchent en dernier. Chez nous : un assombrissement uniforme (`terrain.gdshader:344-346`).
- Code : textures en RGBA8 non compressé (`gpu_bake.gd`) ; mipmaps par simple moyenne (`generate_mipmaps`), donc le grain des normales disparaît au loin et la rugosité reste trop lisse ([Toksvig et suites, NVIDIA](https://research.nvidia.com/sites/default/files/pubs/2016-06_Filtering-Distributions-of/NDFFiltering.pdf)).
- `project.godot` ne règle ni l'anisotropie ni le biais de mipmap : valeurs par défaut (4× à vérifier). Le [limiteur de rugosité d'écran](https://docs.godotengine.org/en/latest/tutorials/3d/3d_antialiasing.html) est actif par défaut mais agit peu sur les cartes de rugosité.

## Techniques, par gain visuel sur coût

| Rang | Technique | Gain | Coût par image | Difficulté | Code réutilisable |
|---|---|---|---|---|---|
| 1 | Rugosité des mipmaps tirée de la variance des normales, au chargement | moyen (fin du « plastique » et du scintillement au loin) | 0 | faible | formule publiée, à écrire |
| 2 | Anisotropie 8× ou 16× (versants vus en biais) | moyen | filtrage seul | nulle (réglage) | Godot |
| 3 | Micro-ombres du soleil d'après l'occlusion : `saturate(abs(NdotL) + 2*ao*ao - 1)` (Chan, [CoD WWII](https://research.activision.com/publications/archives/material-advances-in-call-of-dutywwii) ; formule citée de mémoire, à vérifier) ; en premier, essayer `AO_LIGHT_AFFECT` au-dessus de 0,4 | moyen à fort en lumière rasante | ~0 | faible à moyenne (`light()` à réécrire) | idée |
| 4 | Humidité dans les creux (hauteur de texture + pente), porosité, flaques plates et sèches en dernier | fort près de l'eau et sous la pluie | +0 lecture | moyenne | idée (Lagarde) |
| 5 | Cailloux, brindilles, feuilles en vrais petits maillages près de la caméra, selon matière et pente, teints comme le sol | **fort** (silhouettes et ombres) | géométrie ; 0,5 à 1,5 ms | moyenne | `GPUParticles3D` ; addon ci-dessus si LICENSE confirmée |
| 6 | Scans 2K pour les 3 ou 4 matières de premier plan + compression BC7 | fort de près (1,6 m en 1024² = 6 px/cm, 2K = 13) | 0 lecture ; 9 couches en 2048² non compressé ≈ 384 Mio contre 96 | faible ; compression à l'exécution à vérifier | scans CC0 |
| 7 | Parallaxe d'occlusion sous 6 m, avec auto-ombre | fort (galets, roche, litière) | +8 à 32 lectures sur les pixels proches | moyenne à forte avec hexagones et 5 matières (matière dominante seule) | Godot `material.cpp` (MIT) |
| 8 | Grille dense déplacée autour de la caméra (rayon 8 à 15 m) | très fort (vrai contour) | sommets + atlas ; 1 à 3 ms | forte : collision, pieds, herbe, empreintes | Terrain3D (MIT) |
| - | Texturation virtuelle | faible ici | - | très forte | écartée |

Biplanaire (Quilez, idée seulement) : deux projections au lieu de trois ; économie utile sur les pierres avant d'ajouter la parallaxe, pas un gain d'image.

## Scans CC0 candidats (non téléchargés)

Poly Haven, [licence](https://polyhaven.com/license). « page » = CC0, carte Displacement et 2K/4K lus sur la page ; « liste » = vu dans l'[API](https://api.polyhaven.com/assets?type=textures&categories=terrain) seulement, page à relire. ambientCG : [CC0 1.0](https://docs.ambientcg.com/license/).

| Sol | Nom | Page | Vérifié | Largeur |
|---|---|---|---|---|
| terre forestière | Forest Ground 05 | https://polyhaven.com/a/forest_ground_05 | page | 2 m |
| aiguilles de pin | Forest Ground 03 (`forrest_ground_03`) | https://polyhaven.com/a/forrest_ground_03 | liste | 2 m |
| litière | Forest Leaves 02 | https://polyhaven.com/a/forest_leaves_02 | page | 3 m |
| boue | Brown Mud 03 | https://polyhaven.com/a/brown_mud_03 | page | 1,3 m |
| galets de rivière | Ganges River Pebbles (déjà utilisé en 1K) | https://polyhaven.com/a/ganges_river_pebbles | page | 2,2 m |
| roche moussue | Mossy Rock (déjà utilisé en 1K) | https://polyhaven.com/a/mossy_rock | page | 3 m |
| sable à gravier | Coast Sand 03 | https://polyhaven.com/a/coast_sand_03 | page | 3 m |
| neige | Snow 02 | https://polyhaven.com/a/snow_02 | page | 2 m |
| herbe sèche rase | Grass Ground | https://polyhaven.com/a/grass_ground | page | 2,5 m |
| mousse en sol | Ground 037 (photogrammétrie) | https://ambientcg.com/a/Ground037 | page (CC0) + API (hauteur, 1K à 8K) | non donnée |
| mousse seule | Moss 001 | https://ambientcg.com/a/Moss001 | API (hauteur, 1K à 8K) | non donnée |
| berge, terre et feuilles | Ground 106 | https://ambientcg.com/a/Ground106 | API (hauteur, 1K à 8K) | non donnée |

Remplaceraient d'abord les calculés (mousse, sel/glace/neige) : Ground 037 ou Moss 001, Snow 02. La litière actuelle (Forest Leaves 03) et la boue existent aussi en plus haute définition sous le même nom.

## Plan pour demain

1. Mesurer le temps GPU du sol (3 vues fixes, profils haut et bas) et garder les captures de référence : le coût actuel n'a jamais été mesuré.
2. Anisotropie 8×, puis 16× si gratuit ; comparer sur un versant en biais.
3. Rugosité par variance des normales dans la chaîne de mipmaps (`gpu_bake.gd`).
4. Occlusion : creux des matières et `AO_LIGHT_AFFECT`, puis micro-ombres si le gain se voit.
5. Humidité et flaques par creux, porosité, normale aplatie.
6. Cailloux et débris dispersés près de la caméra (désactivés hors de la plage de taille du joueur) ; budget 1,5 ms.
7. Scans 2K sur litière, roche, galets, boue, et mousse scannée ; vérifier mémoire et compression ; noter dans `THIRD_PARTY.md`.
8. Parallaxe sous 6 m sur la seule matière dominante (galets, roche), coupée en « bas » ; mesurer.
9. Seulement si le sol reste plat au jugement : prototype de grille déplacée (lire Terrain3D), avec collision et empreintes.
10. Planche avant/après, juge une fois, `verify.sh`.
