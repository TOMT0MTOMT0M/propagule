# Veille : textures et éclairage (second semestre 2026)

Date : 22/12/2026. Complète `passes-de-rendu.md` et `monde-procedural.md` sans les répéter. Aucun code ni asset téléchargé, rien essayé sur notre Godot 4.7.2, **aucune mesure faite par nous**.

## Comment lire

- **Date** : dernier envoi vu sur le dépôt (API ou flux GitHub), ou date affichée sur la page. Une date récente ne garantit ni qualité ni maintenance.
- **Licence** : lue sur la page ou détectée par GitHub. À relire dans le fichier de licence avant tout emprunt. Hors liste admise (MIT, BSD, Apache-2.0, MPL-2.0, CC0, domaine public) : **inutilisable**, sauf comme idée.
- **4.7** : « oui » veut dire annoncé par l'auteur, pas vérifié par nous.
- **Coût** : « (auteur) » = chiffre publié, sur sa machine ; « (est.) » = mon estimation à 1080p sur RTX 3060 Ti.
- Beaucoup de dépôts récents ont zéro à quelques étoiles et semblent écrits vite, parfois avec une IA. La licence MIT permet la reprise, pas la confiance : lire le code avant.

## Trois constats

1. **Godot 4.8 est sorti le 10/12/2026** (plusieurs sources concordantes ; `passes-de-rendu.md` le donnait comme non confirmé). Il apporte en natif les ombres de contact, l'occlusion à rebonds multiples, le flux de mips, la couverture alpha conservée dans les mips et les profils ASTC 6x6 ([annonce de la bêta 1](https://godotengine.org/article/dev-snapshot-godot-4-8-beta-1/), 15/10). Notre version est figée : c'est une décision de Tom, avec ADR.
2. **Il existe bien beaucoup de petits outils récents**, surtout pour le ciel, les nuages et l'éclairage indirect. Presque rien de solide et daté fin 2026 pour les **textures** : pas de nouveau générateur libre majeur, pas de nouvelle méthode d'anti-répétition adoptée, rien sur l'écorce ou la peau de créature.
3. **Nos textures sont chargées sans compression** (`gpu_bake.gd` lit des WebP, appelle `generate_mipmaps()`, et je n'ai vu aucun appel à `compress`). Sans gravité avec 6 matières, gênant avec 30.

## A. Textures

### A.1 Fabriquer des matières

| Outil | Date vue | Licence | 4.7 | Coût en jeu | Ce qu'on en reprend |
|---|---|---|---|---|---|
| [Material Maker 1.7 puis 1.8](https://github.com/RodZill4/material-maker) | 1.7 le 14/07 ([article](https://www.cgchannel.com/2026/07/open-source-material-authoring-software-material-maker-1-7-is-out/)) ; 1.8 en octobre ; dépôt au 05/12 | MIT | outil à part, bâti sur 4.7 | 0 (cartes exportées) | **Le** choix pour les matières introuvables : mousse, lichen, membrane, peau, sédiment |
| [MaterialTextures](https://store.godotengine.org/asset/andicraft/materialtextures/) | 31/08 (v1.0.2) | MIT | 4.7+ | 0 après cuisson | Cuire un shader en texture dans le moteur ; idée pour nos variantes au chargement |
| [MaterialMaker de kizergraphics](https://github.com/kizergraphics/Material-Maker), [matforge-mcp](https://github.com/Poogni/matforge-mcp) | 13/11, 21/12 | MIT | | | Écartés : très jeunes ; le second est un serveur MCP (interdit sans accord) |
| [HyPBR](https://github.com/wrong-nebula/hypbr) | 25/11 | code MIT ; **licence des images produites non énoncée** | | | **Écarté** : voie neuronale optionnelle, sorties à licence floue |
| [godot-ntc](https://github.com/cn2005/godot-ntc) (compression neuronale) | 08/10 | enveloppe MIT, bibliothèque sous **licence NVIDIA** | 4.7 | | **Inutilisable** |

Material Maker 1.8 : la page de détail a refusé la lecture, je n'en connais pas les nœuds ajoutés.

### A.2 Bibliothèques CC0

- [Poly Haven](https://polyhaven.com/license) : CC0 confirmé sur la page. **102 textures publiées depuis le 01/07/2026** d'après son API, dont `dry_river_pebbles`, `forest_ground_05` et `06`, `dense_sand`, `damp_beach_sand` et `_02`, `hacked_concrete`, `fever_tree_bark`. Les conditions de l'API sont distinctes de celles des fichiers et le site interdit la collecte automatique sans accord : récupérer les matières page par page.
- [ambientCG](https://docs.ambientcg.com/license/) : CC0. Chaque fiche indique sa méthode (photogrammétrie, procédural, approximation). Préférer la photogrammétrie pour le naturel. Les ajouts de décembre sont des façades et des panneaux, sans intérêt ici.
- [CC0 Materials](https://cc0materials.com) (lancé vers le 09/12, [article](https://www.blendernation.com/2026/12/09/cc0-materials-free-pbr-textures-with-3d-previews/)) : annonce CC0, environ 30 matières, **mais la méthode de fabrication n'est dite nulle part**. Écarté tant que la provenance n'est pas établie.
- Les « bibliothèques » en ligne de textures générées (proctexture, livepbr et semblables) : non vérifiées, écartées.

### A.3 Anti-répétition, triplanaire, macro-variation

| Source | Date vue | Licence | 4.7 | Coût (est.) | Reprise |
|---|---|---|---|---|---|
| [godot-hex-detiling](https://github.com/gothicpixie/godot-hex-detiling) | 04/11 | MIT (textures d'exemple CC0) | testé en 4.7.2, rendu Compatibility, Mac | +0,3 à 0,6 ms sur le sol proche | Pavage hexagonal avec triplanaire. N'échantillonne **pas** la hauteur : à marier avec notre mélange par hauteur |
| [hextile-demo (Mikkelsen)](https://github.com/mmikk/hextile-demo) | 2022 | MIT | HLSL à porter | idem | La référence : mélange sans précalcul d'histogramme. Plus sûre à porter que le précédent |
| [Gilet et Lutz, synthèse par statistiques locales](https://onlinelibrary.wiley.com/doi/abs/10.1111/cgf.70355) | 13/05/2026 | article : idée | | non évalué | Plus fidèle sur des motifs marqués ; trop lourd à écrire pour nous maintenant |

Chez nous, `terrain.gdshader` mélange déjà deux échelles tournées et pondère cinq couches par la hauteur ; `solid.gdshader` a un triplanaire. Le gain restant est donc modéré et vise surtout les galets, la litière et la roche :

- hexagonal **sur la couche dominante seulement** et à moins de 15 m ; au-delà, le mélange actuel ;
- **macro-variation à trois échelles** (environ 2 m, 12 m, 60 m), agissant sur la teinte **et** la rugosité, avec un même bruit partagé par le sol, l'herbe et la roche ;
- un **détail de près** : une normale fine commune (grain) mélangée par RNM sur sol, roche et écorce, éteinte au-delà de 4 m, au lieu de relire la matière à 5,3 fois l'échelle.

### A.4 Relief, sols mouillés, mousse, neige

| Source | Date vue | Licence | 4.7 | Coût | Reprise |
|---|---|---|---|---|---|
| [GADS, godot-surface-displacement](https://github.com/M-Rocchinotti/godot-surface-displacement) | mesures du 07/12 | MIT | 4.7.2 | (auteur, GTX 1080) +0,84 bas, +1,89 moyen, +2,14 haut, +4,54 ultra ; préréglages au-dessus de leurs cibles | Parallaxe d'occlusion avec auto-ombre, anneau de géométrie déplacée près de la caméra. **Lire et prendre la parallaxe seule**, pour le sol nu aux petites tailles |
| [Overcast](https://github.com/alanfischer/overcast) | 19/12 | MIT | 4.7+ (testé en CI) | pas de chiffre | `wet.gdshaderinc` : assombrissement, lissage, flaques, gel, neige, abris. À comparer avec `godot/weather/shaders/common.gdshaderinc` |
| [Rain Puddles (godotshaders)](https://godotshaders.com/shader/rain-puddles-v1/) | 2026 | en-tête MIT (à relire) | non dit | +0,2 (est.) | Masque de flaques depuis la carte de hauteur de la matière |
| [Flaques avec ronds, shadecore_dev](https://godotshaders.com/shader/rain-puddles-with-ripples-and-reflection/) | 2025 | CC0 | 4.x | +0,4 à 0,8 (est., reflets écran) | Ronds de pluie seulement ; pas ses reflets |

- **Porosité** : je n'ai trouvé aucun shader Godot qui la traite. La règle est simple à écrire : un matériau poreux (terre, béton, écorce) s'assombrit beaucoup et brille peu ; un matériau lisse (feuille, roche polie, métal) s'assombrit peu et devient très brillant ; l'eau remplit d'abord les creux de la carte de hauteur. Une valeur de porosité par couche suffit.
- **Mousse et saleté** : rien de neuf et sous licence claire. Garder notre approche et l'unifier : un seul masque `face au ciel × abri × humidité × bruit × creux (occlusion)`, partagé par sol, roche, tronc et vestiges. La saleté sous les surplombs et les coulures de rouille suivent la même logique, inversée.
- **Neige** : aucun dépôt Godot 4.7 MIT de déformation de neige daté 2026 trouvé. `godot/weather` a déjà une carte de traces.
- **Écorces et roches procédurales** : aucun générateur daté fin 2026 digne de reprise. [ProcThreeTree](https://github.com/MiloAchille/ProcThreeTree) (15/12, MIT, annonce 25 finitions d'écorce) est vieux de huit jours et sans public : à regarder comme idée. [SeedThree](https://github.com/SkyeShark/SeedThree) (02/12, MIT) tire ses écorces de photos : provenance à vérifier avant tout usage.
- **Peau et organique** : rien de neuf en 2026 côté Godot. [digital_human](https://github.com/RoboPoets/digital_human) (MIT, ressources CC0 selon le README, dernier envoi le 31/12/2023) reste utile pour l'œil réfracté et la transmittance. [Beastloom](https://github.com/ostro-bike/Beastloom) (17/12, MIT) génère des textures de créature dans un navigateur : idée seulement.

### A.5 Compression, mips, densité

- **Compression** : passer les tableaux de matières en BC7 (couleur, et normale avec rugosité) divise la mémoire vidéo par environ 4. Trente matières en 1K, deux cartes, avec mips : environ 340 Mo non compressés, 85 Mo en BC7. `Image.compress` au chargement peut être lent : préférer une cuisson préalable avec cache.
- **Couverture alpha** : `generate_mipmaps()` fait maigrir les feuilles au loin. En 4.7, corriger à la cuisson : pour chaque mip, multiplier l'alpha pour que la part de pixels au-dessus du seuil reste celle du mip 0. Coût nul en jeu.
- **Textures virtuelles** : aucun projet Godot 4.7 trouvé. Inutile pour notre terrain calculé.
- **Densité de texels** : se fixer environ 512 texels par mètre pour ce qu'on voit à moins de 3 m, 256 au-delà, et une règle « à la taille du joueur » : un joueur de 6 cm a besoin de la couche de détail, pas d'une texture 4K partout.

## B. Éclairage

### B.1 Ce que Godot apporte vraiment

- **[4.6](https://godotengine.org/releases/4.6/)** : éclat mélangé avant la courbe de tons (Screen par défaut), AgX avec `agx_white` et `agx_contrast`, SSR refait (pleine ou demi-résolution), sondes en cartes octaédriques, débandage des matières.
- **[4.7](https://godotengine.org/releases/4.7/)** : `AreaLight3D`, sortie HDR, vernis amélioré, `DrawableTexture2D`. **Aucun changement de GI, d'ombres, de ciel ni de brouillard** dans les notes lues.
- **HDDAGI n'est pas sorti** : la [PR 119869](https://github.com/godotengine/godot/pull/119869) reste ouverte (activité au 17/12, jalon « 4.x »). Absent aussi de la 4.8. Ne rien prévoir dessus.
- **SDFGI, VoxelGI, LightmapGI, sondes** : inchangés pour nous ; le verdict de `passes-de-rendu.md` tient.

### B.2 Éclairage indirect et occlusion tiers

| Outil | Date vue | Licence | 4.7 | Coût | Avis |
|---|---|---|---|---|---|
| [godot-xegtao](https://github.com/TomWor/godot-xegtao) | 26/10 | MIT | 4.7.1 | non publié ; 0,6 à 1,2 ms (est.) | Occlusion de meilleure qualité que le SSAO natif : **à essayer contre lui**, pas en plus |
| [SSRT_GI_CompositorEffect](https://github.com/jebbyk/SSRT_GI_CompositorEffect) | 10/12 | MIT | 4.7 | non publié ; 1,5 à 3 ms (est.) | Rebond en espace écran ; trop cher à côté de SDFGI |
| [radiance-cascades-lab](https://github.com/dequevedo/radiance-cascades-lab) | 25/10 | MIT | 4.7 | (auteur, RX 9070 XT) image entière 2,9 à 9,6 ms ; 12 ms au recentrage | Trop cher et volume unique. À suivre ; candidat pour une grotte |
| [godot-rcgi](https://github.com/mh-cz/godot-rcgi) | 20/12 | MIT | non vérifié | non vérifié | Non étudié |
| [Godot-Ray-Tracing](https://github.com/starstudio445-max/Godot-Ray-Tracing) | 08/12 | MIT | 4.7+ | non publié | Écarté : lancer de rayons matériel, hors budget probable |

### B.3 Ciel, atmosphère, nuages

| Outil | Date vue | Licence | Version | Coût | Reprise |
|---|---|---|---|---|---|
| [godot-volumetric-clouds (smdexw)](https://github.com/smdexw/godot-volumetric-clouds) | 02/11 | MIT | 4.4+, développé en 4.7.1 | (auteur, **RTX 3060**, 1600×900) 0,23 bas, 0,32 moyen, 0,72 haut, pics à 1,9 | **La trouvaille la plus proche de notre machine.** Nuages volumétriques en effet de compositeur, préréglages météo. Change le « à éviter » de `passes-de-rendu.md` si la mesure le confirme |
| [Sky3D](https://github.com/TokisanGames/Sky3D) | 18/12 | MIT (LICENSE.txt lu) | 4.3+ | non publié | Courbes d'heure du jour, lune, étoiles. Des avis signalent des nuits très noires |
| [Addon Bruneton (NeoCry)](https://github.com/NeoCry/Godot-4.x---BrunetonSkyAtmosphere-Addon) | 01/11 | MIT | 4.7 minimum, binaires Windows | non publié | Atmosphère précalculée, nuages, perspective aérienne ; extension native, donc idée ou tables |
| [godot-simple-sky](https://github.com/rlsl0422/godot-simple-sky) | 10/09 | MIT | 4.7 | (auteur, MX450) 19 à 42 ms par image | Rien pour l'instant : pas de chiffre sur carte comparable |
| [SunshineClouds3](https://github.com/Bonkahe/SunshineClouds3), [démo de Niekvdm](https://github.com/Niekvdm/godot-volumetric-clouds-demo) | 13/11, 18/11 | MIT | **4.8** | non publié | Inutilisables tels quels en 4.7 ; reprojection temporelle et ombres au sol à lire |

Brouillard volumétrique et rayons : rien de neuf côté Godot. L'exposé SIGGRAPH 2026 d'IO Interactive sur les volumes ([Advances 2026](https://advances.realtimerendering.com/s2026/index.html)) vise un moteur maison ; aucun exposé de ce cours n'annonce les matières, le terrain ou la végétation.

### B.4 Courbe de tons, exposition, étalonnage

| Source | Date vue | Licence | Coût (est.) | Reprise |
|---|---|---|---|---|
| [Godot-Color-Grading (Rytelier)](https://github.com/Rytelier/Godot-Color-Grading) | 15/08 | MIT | 0,2 à 0,4 | Ombres, tons moyens, hautes lumières, courbes, contraste local et **vision de nuit** (perception en basse lumière) |
| [Démo officielle de tons et LUT](https://store.godotengine.org/asset/godot-foundation/tonemapping-and-color-correction-demo/) | 08/07 | MIT | 0 | Comparer les courbes et les LUT 1D et 3D sur nos captures |
| [AgXHDR](https://github.com/krojew/AgXHDR) | 19/12 | **aucune : inutilisable** | | Rien |

- **Exposition par heure** : piloter `tonemap_exposure` par une courbe selon l'heure et la météo, côté présentation, plutôt que l'exposition automatique qui « pompe ».
- **LUT** : quatre tables (aube, midi, soir, nuit) interpolées valent mieux que des réglages de contraste empilés. La LUT native ne fonctionne pas en sortie HDR.

### B.5 Feuilles, eau, nuit

- **Lumière à travers les feuilles** : aucun shader 4.7 MIT meilleur que le nôtre. Notre `leaf_light.gdshaderinc` et le canal d'épaisseur sont le bon principe. Défaut connu du moteur : le contre-jour natif ignore l'ambiante du ciel ([ticket 79859](https://github.com/godotengine/godot/issues/79859)) ; ajouter à la main une part d'ambiante transmise.
- **Ombres** ([documentation 4.7](https://docs.godotengine.org/en/4.7/tutorials/3d/lights_and_shadows.html)) : distance maximale aussi courte que la scène le permet, première cascade ajustée au personnage, augmenter le biais de normale avant le biais, PCSS sur peu de lumières et désactivable.
- **Caustiques** : déjà retenues. [Undine](https://github.com/levvs-one/undine) (09/09, MIT) vise les liquides avec optique calculée : idée, coût non vérifié.
- **Reflets** : [Transparent SSR Water Shader](https://store.godotengine.org/asset/collisionshaped/transparent-ssr-water-shader/) (06/07, MIT, version signalée instable) et [GodotSSRWater](https://github.com/marcelb/GodotSSRWater/) (05/07, MIT). Notre eau lance déjà ses rayons. **Aucune extension de reflet plan** trouvée.
- **Nuit et bioluminescence** : rien de Godot tout fait. Recette : lune faible et froide, ambiante bleutée non nulle, désaturation des zones sombres (effet Purkinje, voir Rytelier), émission au-dessus du seuil d'éclat pour le seul vivant, et au plus quelques lumières sans ombre près du joueur, le reste en émission.

## C. Nouveautés plus courtes

- **Eau** : [Tidewater pour Godot](https://github.com/itxtoledo/tidewater-godot) (21/12, MIT, océan FFT, écume, sous-marin, sillages) demande **4.8** ; à garder pour une côte. Les océans FFT vus sur itch.io sont payants ou sans licence nommée.
- **Indirect, ciel, nuages** : voir B.
- **Créatures** : aucun outil 3D procédural daté fin 2026 qui dépasse ce que nous faisons. Seuls vus : Beastloom (ci-dessus) et des générateurs 2D en pixels.
- **Végétation** : [Godot-Grass-Blades](https://github.com/sector-blaster-devs/Godot-Grass-Blades) (29/11, MIT, brins sur GPU) vise Compatibility ; notre herbe suffit. [octahedral-impostor-lod](https://github.com/hdrsniped/octahedral-impostor-lod-godot) (15/12) : toujours sans licence admise.

## Les 10 ajouts les plus rentables

Coûts estimés sauf mention. Le profil haut du paysage est déjà à risque (`passes-de-rendu.md`, §3.2) : **mesurer avant d'ajouter**.

| Rang | Ajout | Dossier | Coût (ms) | Pourquoi ce rang |
|---|---|---|---|---|
| 1 | Matières compressées en BC7 et couverture alpha conservée dans les mips des feuilles | `godot/landscape` | 0 (gain mémoire ; feuillages pleins au loin) | Gratuit, et préalable au kit |
| 2 | Macro-variation à trois échelles, teinte et rugosité, partagée sol, herbe, roche, écorce | `godot/landscape`, `godot/shaders` (include commun) | 0,1 | Fin de l'aplat, le défaut le plus visible |
| 3 | Kit de matières, chargé par biome (commencer par sable humide, litière, deux écorces, béton ruiné, rouille) | `godot/landscape` | 0 à 0,1 | La variété vaut plus que la résolution |
| 4 | Mouillé à porosité et flaques dans les creux, un seul include pour toutes les surfaces, créature comprise | `godot/weather`, `godot/landscape`, `godot/creature` | 0,1 à 0,3 (+0,2 pour les ronds) | La météo change tout l'aspect du monde |
| 5 | Exposition, LUT et couleur du brouillard par heure et météo ; désaturation de nuit | `godot/weather`, `godot/shaders` | 0,1 à 0,3 | L'identité de chaque moment, presque sans coût |
| 6 | Contre-jour des feuilles avec ambiante du ciel transmise et teinte selon l'épaisseur | `godot/landscape` | 0,1 | Sous-bois lumineux au lieu de noir |
| 7 | Peau de créature : normales de détail (plis, écailles) par RNM, rugosité par zones, vernis quand mouillée, transmittance | `godot/creature`, `godot/opening` | 0,3 à 0,8 | La créature est ce qu'on regarde |
| 8 | Pavage hexagonal près de la caméra sur la couche dominante (porté de Mikkelsen) | `godot/landscape` | 0,3 à 0,6 | Sol et galets sans motif, à petite taille surtout |
| 9 | Essai des nuages volumétriques de smdexw, avec ombres de nuages au sol | `godot/weather`, `godot/opening` | 0,3 à 0,8 (auteur : 0,32 en moyen sur 3060) | Ciel d'orage crédible ; retirer si la mesure dépasse |
| 10 | Essai XeGTAO **à la place** du SSAO ; si échec, garder l'existant | `godot/landscape`, `godot/creature` | environ 0 à +0,5 de différence | Creux et contacts plus justes |

Total ajouté, si tout passe : environ 1 à 3,5 ms. À payer avec les leviers déjà listés (GI en demi-résolution, ombres de l'herbe, imposteurs plus tôt). La parallaxe de GADS vient après, pour le seul sol nu des très petites créatures (1 à 2 ms).

## Kit de matériaux cible

Déjà présents, à ne pas reprendre : `forest_leaves_03`, `mossy_rock`, `ganges_river_pebbles`, `brown_mud`, `gravel_embedded_concrete`, `japanese_zelkova_bark`, feuilles `LeafSet014`, `016`, `017`, `024`.

Trente à récupérer, en 1K (2K seulement pour écorce et roche vues de près). Tous CC0 ; les identifiants Poly Haven et ambientCG ont été vérifiés par les API, **l'aspect n'a pas été jugé**.

| # | Famille | Matière (page source) | Usage |
|---|---|---|---|
| 1 | Sol | [forest_leaves_02](https://polyhaven.com/a/forest_leaves_02) | litière, variante |
| 2 | Sol | [forest_floor](https://polyhaven.com/a/forest_floor) | sous-bois |
| 3 | Sol | [forest_ground_06](https://polyhaven.com/a/forest_ground_06) | terre forestière |
| 4 | Sol | [dry_decay_leaves](https://polyhaven.com/a/dry_decay_leaves) | litière sèche, pourriture |
| 5 | Sol | [brown_mud_leaves_01](https://polyhaven.com/a/brown_mud_leaves_01) | berge boueuse |
| 6 | Sol | [aerial_mud_1](https://polyhaven.com/a/aerial_mud_1) | boue mouillée, grande échelle |
| 7 | Sol | [mud_cracked_dry_03](https://polyhaven.com/a/mud_cracked_dry_03) | sécheresse |
| 8 | Sol | [river_small_rocks](https://polyhaven.com/a/river_small_rocks) | lit de rivière |
| 9 | Sol | [dry_river_pebbles](https://polyhaven.com/a/dry_river_pebbles) | grève |
| 10 | Sol | [damp_beach_sand](https://polyhaven.com/a/damp_beach_sand) | rivage et ouverture |
| 11 | Sol | [coast_sand_01](https://polyhaven.com/a/coast_sand_01) | sable sec |
| 12 | Sol | [roots](https://polyhaven.com/a/roots) | pied des arbres |
| 13 | Roche | [rock_face_03](https://polyhaven.com/a/rock_face_03) | falaise |
| 14 | Roche | [rock_boulder_cracked](https://polyhaven.com/a/rock_boulder_cracked) | blocs |
| 15 | Roche | [lichen_rock](https://polyhaven.com/a/lichen_rock) | roche exposée |
| 16 | Roche | [rock_pitted_mossy](https://polyhaven.com/a/rock_pitted_mossy) | roche humide |
| 17 | Écorce | [bark_willow](https://polyhaven.com/a/bark_willow) | arbres de berge |
| 18 | Écorce | [bark_platanus](https://polyhaven.com/a/bark_platanus) | feuillu clair |
| 19 | Écorce | [pine_bark](https://polyhaven.com/a/pine_bark) | pin |
| 20 | Écorce | [bark_brown_02](https://polyhaven.com/a/bark_brown_02) | bois mort, souches |
| 21 | Ruine | [damaged_concrete_floor](https://polyhaven.com/a/damaged_concrete_floor) | dalles |
| 22 | Ruine | [cracked_concrete](https://polyhaven.com/a/cracked_concrete) | murs et poutres |
| 23 | Ruine | [concrete_moss](https://polyhaven.com/a/concrete_moss) | béton repris par le vert |
| 24 | Ruine | [broken_wall](https://polyhaven.com/a/broken_wall) | maçonnerie ouverte |
| 25 | Métal | [rusty_metal_02](https://polyhaven.com/a/rusty_metal_02) | ferraille |
| 26 | Métal | [rust_coarse_01](https://polyhaven.com/a/rust_coarse_01) | rouille épaisse, coulures |
| 27 | Mousse | [Moss001](https://ambientcg.com/a/Moss001) (photogrammétrie) | tapis de mousse |
| 28 | Neige | [Snow006](https://ambientcg.com/a/Snow006) (photogrammétrie) | neige fraîche ; une seconde, [Snow011](https://ambientcg.com/a/Snow011), si l'on veut de la neige tassée |
| 29 | Feuilles | [LeafSet028](https://ambientcg.com/a/LeafSet028) | automne, litière en volume |
| 30 | Feuilles | [LeafSet030](https://ambientcg.com/a/LeafSet030) (2025) | feuilles mortes |

Peau, membranes et organique : **à générer** (Material Maker ou shader), pas à télécharger. Noter chaque matière dans `THIRD_PARTY.md`. Ne pas charger les trente à la fois : un tableau par biome, six à huit couches.

## Les erreurs qui font « jeu amateur »

La table de `passes-de-rendu.md` (§4) reste valable. S'y ajoutent, propres aux textures et à la lumière :

| Erreur | Comment la voir | Remède |
|---|---|---|
| Matières de scans différents non accordées | un sol chaud contre une roche froide, une matière deux fois plus claire | ramener les albédos dans une plage commune (environ 30 à 240 en sRGB) et accorder teinte et saturation à l'empaquetage |
| Lumière peinte dans l'albédo | ombres qui ne tournent pas avec le soleil | scans « délightés » ; ne pas multiplier l'occlusion dans la couleur |
| Échelle incohérente | galets gros comme des têtes à côté d'une écorce minuscule | noter la taille réelle en mètres de chaque scan et l'appliquer |
| Normales inversées ou mal compressées | bosses qui deviennent creux, facettes en blocs | vérifier le sens du vert ; BC5 ou BC7, jamais BC1 |
| Rugosité uniforme | tout réagit pareil au soleil | garder la carte, la faire varier par la macro-variation et l'humidité |
| Mousse et neige en calque plat | frontière nette, même épaisseur partout | mélange par hauteur, creux remplis d'abord |
| Mouillé appliqué partout pareil | monde verni, même sous les abris | porosité, carte d'abri, séchage des bosses avant les creux |
| Métal à demi métallique | gris sale | métal à 0 ou 1 ; la rouille est non métallique |
| Nuit obtenue en baissant l'exposition | noir bouché, couleurs de jour assombries | lumière de lune, ambiante froide, désaturation, sources vivantes |
| Midi et soir avec la même palette | l'heure ne se ressent pas | LUT, couleur du brouillard et exposition pilotées ensemble |
| Plusieurs occlusions cumulées | halos noirs sous l'herbe | une source par échelle : carte pour le grain, écran pour le contact, GI pour le large |

## Ce que je n'ai pas vérifié

- Aucun outil essayé ; les coûts « (auteur) » viennent d'autres machines et scènes.
- Les licences lues par détection automatique peuvent ignorer des fichiers tiers à l'intérieur d'un dépôt (textures d'exemple surtout).
- Je n'ai pas fouillé systématiquement les forums, Reddit ni l'Asset Store au-delà des résultats du moteur de recherche : des outils récents m'ont sûrement échappé.
- La vue « compression absente » vient d'une recherche dans `godot/landscape/*.gd` ; un réglage ailleurs aurait pu m'échapper.
