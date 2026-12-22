# Passes et techniques de rendu : inventaire, choix, budget

Date : 22/12/2026. Recherche documentaire et lecture du code, **aucune mesure faite pour ce document**. Cible : au moins 60 images/s (16,7 ms) en 1080p sur une RTX 3060 Ti (8 Go), Godot 4.7.2 Forward+.

## Comment lire

- **Coût** : temps GPU en millisecondes à 1080p sur la cible. « (m) » = mesuré dans `docs/perf/cell-proof.md` (mesures antérieures à la dernière refonte, donc indicatives). **Tout le reste est une estimation de ma part**, à remplacer par des mesures.
- **Godot** : `natif` (nœud ou fonction), `réglage` (propriété ou paramètre de projet), `shader` (à écrire), `non` (absent ou impraticable).

**Version.** La 4.8 ajoute les ombres de contact natives, l'occlusion à rebonds multiples, le flux de mips et la conservation de l'alpha dans les mips ([4.8 bêta 1](https://godotengine.org/article/dev-snapshot-godot-4-8-beta-1/)). Une source non officielle la dit stable depuis le 10/12/2026 (non confirmé). La version étant figée (ADR 0001), rien ici ne suppose d'en changer.

## 1. Inventaire

### 1.1 Matières

| Technique : ce que c'est | Apport à l'œil | Coût (ms) | Godot |
|---|---|---|---|
| **PBR** (albédo, rugosité, métal) | matières cohérentes sous toute lumière | base du rendu | natif ([StandardMaterial3D](https://docs.godotengine.org/en/stable/tutorials/3d/standard_material_3d.html)) |
| **Carte de normales** : relief simulé par la lumière | grain, rides, écorce | 0,1 à 0,3 | natif |
| **Cartes de détail** : seconde couche fine répétée | tient le gros plan | 0,1 à 0,4 | natif, ou shader |
| **Mélange de normales réorienté** (RNM) | le détail ne s'aplatit pas sur les pentes | ~0 | shader ([Barré-Brisebois et Hill](https://blog.selfshadow.com/publications/blending-in-detail/)) |
| **Parallaxe d'occlusion** : lancer de rayon dans une carte de hauteur | cailloux et fissures qui se masquent | 0,3 à 1,5 | natif (Height), ou shader |
| **Déplacement, tessellation** | vraie silhouette en relief | élevé | non : pas de tessellation au [langage spatial](https://docs.godotengine.org/en/4.7/tutorials/shaders/shader_reference/spatial_shader.html) ; déplacement de sommets sur maillage déjà dense seulement |
| **Anti-répétition** (mélange aléatoire conservant le contraste) | plus de motif en damier sur le sol | 0,2 à 0,5 | shader ([Heitz et Neyret](https://hal.archives-ouvertes.fr/LJK/hal-01824773v1)) |
| **Anti-crénelage spéculaire** : la rugosité monte quand la normale varie sous le pixel | moins de scintillement | ~0 | réglage (limiteur de rugosité, actif par défaut, [anticrénelage](https://docs.godotengine.org/en/4.7/tutorials/3d/3d_antialiasing.html)) ; à la cuisson pour les mips |
| **Anisotropie de matière** : reflet étiré | poils, fibres, soie | ~0,1 | natif |
| **Vernis** (clearcoat) | carapace, peau mouillée | ~0,1 à 0,3 | natif, amélioré en [4.7](https://godotengine.org/releases/4.7/) |
| **Mouillé** : albédo assombri, rugosité abaissée | berge, pluie, sortie de l'eau | ~0 | shader |

### 1.2 Occlusion, lumière indirecte, reflets

| Technique | Apport | Coût (ms) | Godot |
|---|---|---|---|
| **SSAO** : ombrage des creux calculé dans l'image | contacts et plis | 0,5 à 1,2 | réglage ; n'agit que sur la lumière ambiante sauf `light_affect` ([post-traitement](https://docs.godotengine.org/en/stable/tutorials/3d/environment_and_post_processing.html)) |
| **Cartes d'occlusion** et occlusion par sommet | creux stables, même hors écran | ~0 | natif (`AO`) |
| **Occlusion analytique** (sphères, capsules) : ombre douce calculée sous un corps | la créature pèse sur le sol | 0,05 à 0,2 | shader |
| **SSIL** : un rebond calculé dans l'image | teintes qui se renvoient de près | 1 à 2 | réglage |
| **SDFGI** : lumière indirecte par champs de distance en cascades | ombres éclairées par le sol et le ciel, grand monde | 2 à 4 | réglage ([SDFGI](https://docs.godotengine.org/en/4.7/tutorials/3d/global_illumination/using_sdfgi.html)) ; les objets mobiles la reçoivent sans y contribuer |
| **VoxelGI** | bon indirect en volume fermé | 1,5 à 3 | natif ; précalcul de plusieurs secondes |
| **LightmapGI** : lumière précalculée | la meilleure qualité statique | ~0 | natif, mais précalcul **dans l'éditeur** : exclu pour un monde généré ([introduction à l'éclairage global](https://docs.godotengine.org/en/stable/tutorials/3d/global_illumination/introduction_to_global_illumination.html)) |
| **HDDAGI** : successeur proposé de SDFGI | moins de fuites | sans objet | non : absent de la [4.7](https://godotengine.org/releases/4.7/) ; état de la fusion non vérifié |
| **SSR** : reflets repris dans l'image | sol mouillé, eau | 0,8 à 2 | réglage, refait en [4.6](https://godotengine.org/releases/4.6/) ; opaques à l'écran seulement |
| **Sondes de reflet** : environnement capturé localement | plus de ciel reflété sous un abri | ~0 en « une fois » | natif ([sondes](https://docs.godotengine.org/en/4.7/tutorials/3d/reflection_probes.html)) |
| **Reflet plan** : scène redessinée en miroir | eau parfaite | 3 à 6 | non natif (seconde caméra dans un SubViewport, à écrire) |
| **Occlusion de l'horizon sur les reflets** | plus de ciel brillant là où il y a la berge | ~0 | shader |

### 1.3 Ombres

| Technique | Apport | Coût (ms) | Godot |
|---|---|---|---|
| **Cascades** (2 ou 4) | ombres nettes près, présentes loin | 1,5 à 4 avec végétation | réglage ([lumières et ombres](https://docs.godotengine.org/en/4.7/tutorials/3d/lights_and_shadows.html)) ; un grand objet peut être dessiné cinq fois |
| **PCSS** : pénombre qui s'élargit avec la distance (`light_angular_distance`) | ombres de soleil crédibles | 0,5 à 1,5 | réglage ; signalé coûteux |
| **Ombres de contact** dans la profondeur | brins, pattes, cailloux ancrés | 0,3 à 0,7 | shader via [CompositorEffect](https://docs.godotengine.org/en/stable/tutorials/rendering/compositor.html) en 4.7 ; natif en 4.8 |
| **Ombres de nuages** | grandes plages mouvantes | ~0,05 | shader |
| **Textures de projecteur** | taches de lumière | ~0,1 | natif, omni et spot seulement, pas le soleil |
| **Lumières rectangulaires** | studio, lueurs larges | 0,3 à 1 par lampe | natif, nouveau en 4.7 ([AreaLight3D](https://godotengine.org/releases/4.7/)) |

### 1.4 Lumière dans la matière

| Technique | Apport | Coût (ms) | Godot |
|---|---|---|---|
| **Diffusion sous la surface** (peau, cire) | chair au lieu de plastique | 0,3 à 1 selon la surface à l'écran | natif, Forward+ ([rendus](https://docs.godotengine.org/en/stable/tutorials/rendering/renderers.html)) |
| **Transmittance** : lumière traversant les parties minces | oreilles, voiles, nageoires | 0,1 à 0,3 | natif (`SSS_TRANSMITTANCE_*`) |
| **Contre-jour** (backlight) | feuilles et herbe qui s'allument | ~0,1 | natif (`BACKLIGHT`) |
| **Réfraction** : le fond est dévié à travers l'objet | eau, cornée, cytoplasme | 0,2 à 0,8 | natif ou shader |
| **Bioluminescence** (émission et champ de lumière) | le vivant éclaire le noir | 0,3 à 1 | natif (émission), shader (champ 2D) |

### 1.5 Atmosphère et ciel

| Technique | Apport | Coût (ms) | Godot |
|---|---|---|---|
| **Ciel physique** (Rayleigh, Mie, ozone) | couleurs justes selon le soleil | 0,1 à 0,4 | natif (PhysicalSkyMaterial) ou shader |
| **Perspective aérienne** : le lointain se délave et bleuit | profondeur | ~0 | réglage (`fog_aerial_perspective`) |
| **Brouillard de hauteur teinté par le soleil** | brume des creux, chaleur à contre-jour | ~0,05 | réglage ou shader ([Quilez](https://iquilezles.org/articles/fog/)) |
| **Brouillard volumétrique et rayons** | faisceaux sous les arbres | 0,7 à 2 | réglage et `FogVolume` ([volumétrique](https://docs.godotengine.org/en/stable/tutorials/3d/volumetric_fog.html)) ; portée limitée, traînées possibles |
| **Nuages précalculés** | ciel vivant à bas coût | ~0,05 | shader |
| **Nuages volumétriques en temps réel** | nuages traversables | 1,5 à 4 | shader |
| **Particules d'ambiance** (pollen, poussière, insectes) | l'air a une épaisseur | 0,2 à 0,6 | natif ([particules](https://docs.godotengine.org/en/4.7/tutorials/3d/particles/index.html)) |

### 1.6 Eau

| Technique | Apport | Coût (ms) | Godot |
|---|---|---|---|
| **Réfraction** dans l'image | on voit le fond | 0,2 à 0,4 | shader |
| **Absorption selon la profondeur** (Beer-Lambert) | clair au bord, sombre au large | ~0 | shader |
| **Caustiques** : réseaux de lumière au fond | signature de l'eau peu profonde | 0,1 à 0,4 | shader (version procédurale ; la version physique est bien plus chère) |
| **Écume** selon la profondeur et les obstacles | rivage lisible | ~0,1 | shader |
| **Bord mouillé** | liaison eau et terre | ~0 | shader |
| **Ondes d'interaction** | le corps trouble l'eau | 0,1 à 0,3 | shader et texture de simulation |

### 1.7 Végétation, poils, yeux, raccords

| Technique | Apport | Coût (ms) | Godot |
|---|---|---|---|
| **Vent** par sommet (rafales, frémissement) | monde vivant | ~0,1 | shader |
| **Variation de teinte par touffes et par zones** | fin de la prairie d'une seule couleur ; principe des touffes décrit pour [Ghost of Tsushima](https://gdcvault.com/play/1027214/contactUs) (résumés de seconde main) | ~0,1 | shader |
| **Couchage au passage** | la créature laisse une trace | ~0,1 | shader |
| **Poils en coquilles** ([Lengyel et al.](https://www.hhoppe.com/fur.pdf)) | pelage dense et ras | 0,5 à 2 | shader (surcoût de recouvrement) |
| **Brins ou cartes de poils** | duvet, silhouette floue | 0,3 à 1,5 | shader et MultiMesh |
| **Cornée** (réfraction, iris en creux, reflet net) et **liseré humide** | le regard existe | ~0,05 | shader |
| **Décalques** (traces, boue, mousse) | usure et histoire du lieu | 0,1 à 0,5 | natif ([décalques](https://docs.godotengine.org/en/stable/tutorials/3d/using_decals.html)), sans shader maison |
| **Mélange terrain et objets** (mousse, terre remontée, teinte du sol au pied) | plus de ligne de découpe | ~0,1 | shader |

### 1.8 Image finale

| Technique | Apport | Coût (ms) | Godot |
|---|---|---|---|
| **Courbe de tons AgX** | hautes lumières douces, teintes tenues | ~0,1 | réglage, contraste et blanc réglables depuis 4.6 (la courbe la plus chère) |
| **Exposition automatique** | l'œil s'adapte | 0,1 à 0,3 | réglage ([CameraAttributes](https://docs.godotengine.org/en/4.7/classes/class_cameraattributes.html)) |
| **Étalonnage** (LUT 3D) | identité de chaque lieu et heure | ~0,05 | réglage (Adjustments) |
| **Éclat** (glow) | les sources vives débordent | 0,3 à 0,8 | réglage ; mélange avant la courbe de tons depuis 4.6 |
| **Profondeur de champ** | échelle, regard guidé | 0,5 à 1,5 | réglage |
| **Flou de mouvement** | fluidité filmique | 0,5 à 1 | non natif ; CompositorEffect avec vecteurs de mouvement |
| **Vignettage, grain, aberration** | objectif et capteur | 0,1 à 0,6 ; en cellule, aberration 0,3 (m), lentille entière 0,6 (m) | shader |
| **Débandage** | pas de marches dans les ciels | ~0 | réglage |
| **Sortie HDR** | vraie dynamique sur écran HDR | ~0,1 | natif, nouveau en 4.7 ([page](https://godotengine.org/releases/4.7/)) |

### 1.9 Anticrénelage et mise à l'échelle

Sources : [anticrénelage](https://docs.godotengine.org/en/4.7/tutorials/3d/3d_antialiasing.html), [mise à l'échelle](https://docs.godotengine.org/en/stable/tutorials/3d/resolution_scaling.html).

| Technique | Apport et limite | Coût (ms) | Godot |
|---|---|---|---|
| **TAA** | calme le scintillement ; flou et fantômes | 0,4 à 0,8 | natif |
| **MSAA 2x, 4x** | bords nets ; presque rien sur les découpes et le spéculaire | 1 à 4 | natif |
| **Alpha vers couverture, alpha haché** ([Wyman et McGuire](https://research.nvidia.com/labs/rtr/publication/wyman2017hashed)) | découpes plus stables au loin | 0,1 à 0,5 | natif (réglage matière ou sortie de shader) |
| **FXAA, SMAA** | pas chers ; faibles sur le scintillement | 0,2 à 0,5 | natif |
| **FSR 1** | agrandissement spatial | 0,5 | natif |
| **FSR 2.2** | agrandissement temporel avec son propre anticrénelage (ignore TAA) | 1 à 1,8 | natif |
| **Netteté** (`fsr_sharpness`, 0 = maximale) | rattrape le flou | inclus | réglage |
| **FSR 3, DLSS, génération d'images** | plus d'images | sans objet | non (rien de natif vu dans la documentation) |

### 1.10 Géométrie et textures

| Technique | Apport (surtout des millisecondes rendues) | Godot |
|---|---|---|
| **LOD automatiques** | moins de triangles sans différence visible | natif ([LOD](https://docs.godotengine.org/en/stable/tutorials/3d/mesh_lod.html)) ; tout un MultiMesh partage un seul niveau |
| **Plages de visibilité, HLOD** | relais entre modèles | natif (`visibility_range_*`) |
| **Imposteurs** : arbre lointain remplacé par ses photos | forêt au loin | shader |
| **Instanciation** (MultiMesh) | herbe en masse | natif |
| **Élimination par occlusion** | ne dessine pas le caché | réglage et `OccluderInstance3D` ; [peu rentable en plein air](https://docs.godotengine.org/en/stable/tutorials/3d/occlusion_culling.html) |
| **Filtrage anisotrope** (8x, 16x) | sol net en vue rasante, ~0,1 ms | réglage |
| **Biais de mip** | netteté sous FSR | réglage, déjà appliqué en partie tout seul |
| **Flux de mips** | mémoire vidéo | non en 4.7 ; 4.8 |
| **Couverture alpha dans les mips** | feuillages qui ne maigrissent pas | à la cuisson en 4.7 ; option en 4.8 |

### 1.11 Propres au microscope (2D)

Références optiques : [contrastes au microscope](https://zeiss-campus.magnet.fsu.edu/articles/basics/contrast.html), [éclairage de Köhler](https://evidentscientific.com/en/insights/making-the-most-of-kohler-illumination).

| Technique | Apport | Coût (ms) | Godot |
|---|---|---|---|
| **Halo de contraste de phase** | bord de membrane crédible | dans le shader de cellule | shader |
| **Relief en contraste interférentiel** (DIC) : éclairage oblique simulé | volume sans 3D | idem | shader |
| **Flou de mise au point par plan** | épaisseur de la goutte | 0,1 (m, flou des bords) à 2,5 (m, silhouettes géantes) | shader |
| **Absorption cumulée** : deux corps superposés s'assombrissent | transparence vraie, pas un calque | ~0,1 | shader |
| **Réfraction du fond par la cellule** | le corps a un indice optique | 0,2 à 0,6 | shader (`hint_screen_texture`) |
| **Fond noir** (bords lumineux sur noir) | ambiance abyssale | ~0 | shader |

## 2. Notre sélection

### 2.1 Déjà en place (lu dans le code)

**Paysage** (`godot/landscape/`) : AgX, exposition 1,15, contraste et saturation 1,08 ; soleil à 14° avec 4 cascades fondues et PCSS (0,53°) ; ombres de contact maison (`contact_shadows.gd`) ; SDFGI, SSAO, SSIL selon le profil ; ciel physique à nuages précalculés ; brouillard à perspective aérienne, brouillard volumétrique et brume `FogVolume` ; éclat en mode lumière douce ; profondeur de champ ; FSR 2.2 (échelle 0,5 à 1) ; eau à réfraction, absorption, reflets lancés dans l'image avec repli sur le ciel, Fresnel, écume, ondes ; berge et rochers mouillés, mousse, terre au pied ; herbe instanciée avec vent, couchage, rosée, contre-jour, ombre allégée ; feuillage à contre-jour ; imposteurs d'arbres, plages de visibilité, couches de détail selon la taille ; filtrage anisotrope.

**Créature** (`godot/creature/`, studio) : peau procédurale avec diffusion sous la surface et contre-jour, œil à iris réfracté, duvet, SSAO, SSIL, lumières rectangulaires, profondeur de champ, TAA et MSAA 4x. **La scène de paysage n'utilise pas ces matières** : on y voit une gélule d'attente avec `creature.gdshader`, simple.

**Cellule** (`godot/shaders/`) : membranes avec relief, liseré et halo, organites, flou de mise au point, géants hors foyer, débris et particules, lentille (flou des bords, aberration, halo, contraste, teinte, vignettage, grain).

**Ouverture** (`godot/opening/`) : nuages en épaisseur, mer à Fresnel et écume, sable mouillé, réfraction dans la goutte.

**Deux défauts, et leur cause probable** (hypothèses tirées du code et des captures `out/essaim/paysage-2/`, non testées) :

- *Tramage visible au loin* : `foliage.gdshader` et `impostor.gdshader` utilisent un motif fixe en coordonnées d'écran, qui ne change pas d'une image à l'autre. FSR 2.2 ne peut donc pas le moyenner : il reste des points, surtout là où un arbre est en fondu entre géométrie et imposteur.
- *Herbe d'une seule teinte* : `grass.gdshader` varie brin par brin (paille, sommet clair), ce qui se moyenne en un jaune uniforme à quelques mètres. Il manque une variation à l'échelle de la touffe et de la zone.

### 2.2 À ajouter maintenant (dans l'ordre)

| N° | Technique | Coût estimé (ms) | Phase |
|---|---|---|---|
| 1 | Tramage qui change à chaque image | ~0 | paysage |
| 2 | Teintes par touffes et par zones (herbe, sol, arbres) | 0,1 | paysage |
| 3 | Ancrage de la créature : occlusion analytique sous le corps et les pieds | 0,1 | paysage |
| 4 | Vraies matières de créature en jeu (peau, œil, duvet) avec LOD | 0,8 à 1,5 | paysage |
| 5 | Brume plus structurée : moins de voile, plus de couches, halo vers le soleil seulement | 0 | paysage |
| 6 | Caustiques sur le fond et reflets occultés par la berge | 0,2 | paysage |
| 7 | Transmittance des parties minces et pelage ou peau mouillés après l'eau | 0,2 | créature |
| 8 | Absorption cumulée entre corps superposés | 0,1 | cellule |
| 9 | Réfraction légère du fond par les cellules | 0,3 | cellule |
| 10 | Débandage, anisotrope 8x | 0,1 | toutes |
| 11 | Discipline de l'éclat et de la lentille | 0 (gain) | toutes |
| 12 | Silhouettes géantes en demi-résolution | gain d'environ 1,5 à 2 | cellule |
| 13 | Indirect en demi-résolution au profil haut, et mesure passe par passe | gain de 1 à 2 | paysage |

Les n° 12 et 13 n'ajoutent rien à l'image : ils paient le reste.

### 2.3 À éviter ou plus tard

| Technique | Verdict | Pourquoi |
|---|---|---|
| LightmapGI | éviter | précalcul en éditeur, monde généré |
| VoxelGI | plus tard | volume borné, précalcul ; éventuellement pour une grotte |
| SSIL hors profil ultra | éviter | gain faible une fois SDFGI et SSAO actifs |
| SSR global | plus tard | l'eau a déjà son lancer ; à réserver à la pluie |
| Reflets plans | éviter | scène redessinée deux fois |
| MSAA 4x en jeu avec FSR 2.2 | éviter | cher, redondant, inopérant sur les découpes |
| Flou de mouvement | éviter | à écrire, brouille la lecture, souvent désactivé par les joueurs |
| Profondeur de champ forte en jeu | limiter au lointain | effet maquette, on perd les proies et les menaces |
| Aberration et grain en 3D | éviter | air de filtre ; le grain trahit la faible lumière |
| Parallaxe d'occlusion partout | plus tard, sol proche seulement | chère en vue rasante et cachée sous l'herbe |
| Poils en coquilles sur grande créature | plus tard | recouvrement énorme en gros plan |
| Nuages volumétriques en jeu | éviter | les nuages précalculés suffisent ; les garder pour l'ouverture |
| Exposition automatique | plus tard | utile avec cycle jour et nuit ; sinon l'image « pompe » |
| Élimination par occlusion | plus tard | gain faible en plein air |
| Sondes de reflet | plus tard | utiles quand on entrera dans des vestiges couverts |
| Passage à la 4.8 | décision de Tom | contacts natifs, rebonds multiples, mips ; risque de régressions |
| HDR, lumières rectangulaires en monde ouvert | plus tard | écran à tester ; coût par lampe |

## 3. Budget d'image

Objectif de travail : **rester sous 14,5 ms** de GPU au profil haut, soit environ 2 ms de marge. Tous les chiffres sont des estimations, sauf l'ancrage cellule : 6,1 ms en partie ordinaire, 9,8 ms avec 200 cellules (m).

### 3.1 Cellule (2D, vue microscope)

Cas visé : scène chargée, 200 cellules.

| Passe | Bas | Moyen | Haut |
|---|---|---|---|
| Fond éclairé et voiles | 0,5 | 0,8 | 1,0 |
| Silhouettes géantes hors foyer | 0 | 0,8 (demi-rés.) | 1,0 (demi-rés.) |
| Cellules (membrane, organites, cils) | 3,5 | 5,0 | 5,5 |
| Absorption et réfraction (ajouts) | 0 | 0,1 | 0,4 |
| Nourriture, débris, particules, éclats | 0,5 | 0,8 | 1,0 |
| Lentille (flou de bord, halo, aberration, grain) | 0,1 | 0,6 | 0,7 |
| Interface | 0,4 | 0,5 | 0,5 |
| **Total GPU** | **5,0** | **8,6** | **10,1** |
| Marge sur 16,7 | 11,7 | 8,1 | 6,6 |

Le processeur compte aussi : contacts, texture de déformation, pont (environ 1,5 à 2 ms dans les mesures).

### 3.2 Créature dans le paysage (3D)

Profils calés sur ceux de `landscape_proof.gd` ; « ultra » reste un mode photo hors budget.

| Passe | Bas (FSR 0,50) | Moyen (FSR 0,59) | Haut (FSR 0,67) |
|---|---|---|---|
| Préparation, profondeur, animation, particules | 0,5 | 0,7 | 0,8 |
| Ombres du soleil | 1,0 | 1,6 | 2,6 |
| Terrain, rochers, vestiges | 1,2 | 1,6 | 1,9 |
| Herbe, plantes, arbres | 1,8 | 2,5 | 3,0 |
| Créatures (peau, yeux, duvet) | 0,6 | 0,9 | 1,2 |
| Ciel et nuages | 0,2 | 0,2 | 0,3 |
| SSAO | 0 | 0,5 | 0,6 |
| SDFGI | 0 | 0 | 1,8 |
| Ombres de contact | 0 | 0,3 | 0,4 |
| Brouillard volumétrique | 0 | 0,7 | 0,8 |
| Eau et transparents | 0,4 | 0,7 | 0,9 |
| Profondeur de champ | 0 | 0 | 0,6 |
| Éclat et courbe de tons | 0,3 | 0,4 | 0,5 |
| FSR 2.2 | 1,0 | 1,1 | 1,2 |
| Interface | 0,3 | 0,4 | 0,4 |
| **Total GPU** | **7,3** | **11,6** | **17,0, puis 14,5 visés** |

**Le profil haut actuel est à risque** : environ 17 millions de triangles par image, ombres comprises, et mon estimation dépasse 16,7 ms. Leviers, dans l'ordre : GI en demi-résolution (environ -0,8), ombre de l'herbe limitée à la première cascade ou retirée (-0,8), imposteurs plus tôt (-0,5), échelle FSR à 0,59 (-0,5 à -1). Mesurer avant d'agir.

## 4. Les erreurs qui font « jeu amateur »

| Erreur | Comment la reconnaître | Comment l'éviter |
|---|---|---|
| Trop d'éclat | tout bave, les blancs mangent les formes | seuil HDR à 1 ou plus, `bloom` à 0, intensité faible ; seules les vraies sources débordent |
| Aberration et grain partout | franges colorées au centre, neige sur les aplats | aberration aux bords seulement, moins d'un pixel à 1080p ; grain nul en 3D ; réglage pour les couper |
| Reflets d'écran coupés au bord | le reflet disparaît quand on tourne | fondu au bord (fait pour l'eau) et repli plausible : berge sombre, pas ciel clair |
| Occlusion trop noire | contour sale autour de chaque objet, herbe en trous noirs | rayon petit, intensité modérée, `light_affect` proche de 0 ; attention au cumul SSAO, carte d'occlusion et contacts |
| Ombres sans lumière de retour | noirs bouchés à midi | SDFGI ou ambiante du ciel ; vérifier que l'ombre reste lisible et froide |
| Brouillard uniforme | voile gris laiteux, même à 5 m | densité selon la hauteur, début à distance, volumétrique localisé, couleur selon la direction du soleil ; on le voit un peu sur le côté contre-jour de nos captures |
| Herbe d'une seule teinte | tapis synthétique (défaut actuel) | plaques de 2 à 8 m, touffes, sec et vert selon l'humidité, quelques fleurs et vides |
| Tramage visible au loin | points réguliers sur les arbres (défaut actuel) | motif qui change à chaque image, fondus courts, couverture alpha conservée dans les mips |
| Surcorrection | saturation et contraste poussés deux fois | un seul étage d'étalonnage (contraste AgX **ou** Adjustments) |
| Netteté excessive | liserés clairs, scintillement | `fsr_sharpness` entre 0,3 et 0,6, à juger en mouvement |
| Tout est brillant ou tout est mat | plastique, ou carton | rugosité variée dans une même surface, mouillé par plaques |
| Objets posés | ligne nette entre objet et sol, créature qui flotte | terre au pied, occlusion sous le corps, ombres de contact |
| Répétition | même rocher, même motif au sol | rotation, échelle, teinte, anti-répétition |

## 5. Les ajouts : qui, où, et comment vérifier à l'œil

Toutes les captures en 1920×1080, avant et après, même caméra, même graine. Pour ce qui bouge, regarder en mouvement : une image fixe ne montre ni traînées ni scintillement.

1. **Tramage temporel.** `godot/landscape/shaders/` (`foliage`, `impostor`). Ajouter au motif un décalage qui avance à chaque image, **le même** pour la géométrie et l'imposteur, sinon des trous apparaissent. Réussi : à 100 m et plus, aucun point régulier ; en avançant, le relais arbre et imposteur ne se remarque pas ; pas de fourmillement nouveau.
2. **Teintes.** `godot/landscape` (`grass`, `terrain`, `foliage`, `ground.gdshaderinc`). Un même bruit large pour le sol et l'herbe. Réussi : sur la vue large, on distingue des plaques vertes, paille et brunes sans damier ; en niveaux de gris, la valeur varie aussi.
3. **Ancrage.** `godot/landscape` (`walker.gd` donne les positions ; `terrain` et `grass` assombrissent l'ambiante). Réussi : soleil masqué, la créature reste posée ; en saut, la tache s'élargit et pâlit.
4. **Matières de créature.** `godot/creature` avec branchement dans `godot/landscape`. Réussi : au soleil rasant, les parties minces rosissent, l'œil a un reflet net visible à la distance de jeu, la silhouette n'est pas lisse comme une gélule ; pas de scintillement des écailles à 10 m.
5. **Brume.** `godot/landscape` (`landscape_proof.gd`). Réussi : le premier plan garde ses noirs, trois profondeurs se séparent au loin, la nappe reste sur l'eau.
6. **Eau.** `godot/landscape/shaders/water.gdshader`. Réussi : réseaux mouvants dans moins d'environ 50 cm d'eau, absents à l'ombre et au large ; le long de la berge haute, le reflet est sombre même quand la caméra tourne.
7. **Transmittance et mouillé.** `godot/creature`. Réussi : à contre-jour, voiles et oreilles s'éclairent mais pas le tronc ; après l'eau, la peau est plus sombre et brillante, puis sèche en quelques dizaines de secondes. L'état « mouillé » vient du jeu, pas d'une règle inventée dans Godot.
8. **Absorption cumulée.** `godot/shaders/cell.gdshader` (aujourd'hui en alpha prémultiplié). Réussi : la zone de chevauchement est plus dense que chaque cellule, sans virer au noir à trois ou quatre corps ; l'appartenance de chaque contour reste lisible.
9. **Réfraction.** `godot/shaders`. Réussi : une poussière qui passe sous une cellule se décale légèrement au bord ; aucune loupe visible au centre. Surveiller le coût : la lecture de l'écran peut imposer une copie du tampon.
10. **Débandage et anisotrope.** Réglages de `project.godot` (réservé à l'orchestrateur). Réussi : dégradés du ciel et du fond microscopique sans marches ; sol net en vue rasante.
11. **Éclat et lentille.** `godot/scripts`, `godot/shaders/lens.gdshader`, `godot/landscape`, `godot/opening`. Réussi : en coupant tout le post-traitement, l'image change peu en géométrie et en lisibilité ; seuls soleil, reflets sur l'eau et bioluminescence débordent.
12. **Géants en demi-résolution.** `godot/shaders`, `godot/scripts`. Réussi : image indiscernable (ils sont flous), gain mesuré avec `--off=giants` comme repère.
13. **Demi-résolution et mesure.** `godot/landscape` (`bench.gd`), réglage projet pour la GI (`gi/use_half_resolution`, voir [SDFGI](https://docs.godotengine.org/en/4.7/tutorials/3d/global_illumination/using_sdfgi.html)). Réussi : pas de crénelage gênant autour des brins ; tableau passe par passe dans `docs/perf/landscape-proof.md`, scène seule, vsync coupée.

`godot/opening` n'a pas d'ajout propre : seuls les n° 10 et 11 le concernent.

## Ce dont je ne suis pas sûr

- Tous les coûts non marqués « (m) », donc tout le budget 3D. La documentation de Godot ne donne pas de millisecondes, et je n'ai trouvé aucune mesure publiée sur cette carte.
- Les causes du tramage et de la teinte unique : lues dans le code, pas vérifiées par un essai.
- La date de sortie stable de la 4.8 (source non officielle unique).
- Les pages « stable » de la documentation peuvent désormais décrire la 4.8 ; quand une page 4.7 a été lue, le lien la désigne.
- L'état de HDDAGI au-delà de son absence des notes de la 4.7.

## Sources

Les liens sont placés à côté de chaque affirmation. En complément : [occlusion indirecte, Jimenez et al.](https://research.activision.com/publications/archives/practical-real-time-strategies-for-accurate-indirect-occlusion), [traitements d'image de Call of Duty AW](https://iryoku.com/?p=1707), [alpha haché, article](https://research.nvidia.com/sites/default/files/pubs/2017-02_Hashed-Alpha-Testing/Wyman2017Hashed.pdf).
