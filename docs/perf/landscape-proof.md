# Preuve de paysage (phase créature)

**Périmé depuis le 22 décembre 2026** (relief par site, neige, abris ajoutés depuis) : voir [optimisation/paysage.md](../optimisation/paysage.md) ; mesure à refaire.

Scène : `godot/scenes/landscape_proof.tscn`, code dans `godot/landscape/`. Relief et objets calculés ; textures scannées CC0 (voir `THIRD_PARTY.md`).

## Temps par image

`-- --bench=1,2` : synchro verticale coupée, 1920×1080, 3 s de chauffe puis 10 s sur le même parcours. RTX 3060 Ti, objectif 16,7 ms à l'époque de ces mesures. Depuis la décision 85 de Tom (22/12/2026, 18 h 30) : photoréalisme d'abord, plancher à 30 images/s, soit 33,3 ms par image, en 1080p sur RTX 3060 Ti ; 60 images/s (16,7 ms) reste un objectif d'optimisation, plus un critère de refus. Mesures récentes : `docs/optimisation/mesures.md`.

| Version | Moyen : moyenne / p99 | Élevé : moyenne / p99 | Triangles, élevé | VRAM, élevé |
|---|---|---|---|---|
| 1re passe | 7,39 / 8,62 ms | 12,02 / 14,28 ms | 11,9 M | 930 Mo |
| 2e passe, premier essai | 8,28 / 9,22 ms | 14,12 / 19,55 ms | 15,8 M | 1070 Mo |
| 2e passe, relais des arbres rapproché | 8,17 / 9,08 ms | 13,17 / 15,62 ms | 15,4 M | 1070 Mo |
| Version finale (tramage, teintes, brume) | non mesuré | non mesuré : carte jamais libre | | |

**Aucune ligne n'est propre** : d'autres fenêtres Godot se sont ouvertes pendant chaque série (jusqu'à 6 processus pour la 1re passe, 4 pour les suivantes, dont 2 à nous). La 2e passe n'est donc **pas plus rapide** que la 1re d'après ces chiffres ; le gain des LOD a été dépensé en feuillage. Refaire les deux mesures machine libre avant de conclure.

## Échelle de la créature

`detail_layers.gd` : 0 = 6 cm, 0,47 = 72 cm, 1 = 12 m. Touches `+` et `-` (ou Page haut et bas) ; la caméra suit la taille. Hors de sa plage, une couche est coupée.

| Couche | Plage | Gain attendu hors plage (estimation, non mesurée couche par couche) |
|---|---|---|
| Brins fins (`micro`) | 0 à 0,36 | fort au ras du sol : 150 touffes par m² |
| Grain du sol | 0 à 0,54 | faible, deux lectures de texture |
| Herbe proche, tapis, ombre d'herbe | 0 à 0,72 ou 0,76 | fort : triangles et cascades d'ombre |
| Herbe moyenne | 0 à 0,96 | moyen |
| Traces | 0 à 0,98 | faible, deux passes de calcul |
| Herbe lointaine (`sweep`) | dès 0,18 | moyen |
| Relief lointain | dès 0,22 | faible |
| Forêt dense (`canopy`) | dès 0,35 | moyen |

Profil élevé à l'échelle 0,12 : 8,97 ms en moyenne (13,17 à 0,47), avec d'autres fenêtres ouvertes. À 0,92, la seule mesure (66,9 ms) est **inutilisable** : 4 autres processus Godot au départ, 8 au plus. Mais elle compte 23,2 M de triangles, le plus gros total relevé : la grande échelle est à surveiller.

## Lancer

- Jouer : `"$GODOT4_BIN" --path godot --max-fps 60 res://scenes/landscape_proof.tscn` (ajouter `-- --quality=0..3`, `--scale=0..1`).
- Captures : `... -- --shots=<dossier absolu>` écrit six PNG puis quitte ; `--only=<nom>` pour une seule.
- ZQSD ou flèches, souris (clic pour la capturer, Échap pour la rendre), Maj pour courir, molette pour le recul ; manette : deux sticks, gâchette droite. Touches 1 à 4 : qualité.

## Ajouts de la 2e passe

- Arbres : rameaux scannés, deux niveaux de géométrie, puis imposteurs à 8 vues ; ombre prise sur la version allégée.
- Tramage des relais décalé à chaque image, identique pour l'arbre et son imposteur (`tone.gdshaderinc`).
- Teintes par touffes, plaques et grandes zones, partagées par le sol, l'herbe et les arbres.
- Brume en nappes sur l'eau et dans les creux (`mist.gdshader`), voile général réduit.
- Traces et herbe couchée (`trail.gd`), ombres de contact (`contact_shadows.gd`), nuages volumétriques précalculés (`glsl_clouds.gd`).
- Vestiges : plus d'acier, seulement son vide rouillé dans le béton ; lierre feuille par feuille.
- `textures/` porte un `.gdignore` et se lit directement : à inclure à la main dans l'export.
- Filtre d'érosion de runevision non repris (source inaccessible, erreur 403) : l'incision fluviale existante reste.

## Ajouts de la 3e passe

- Audit, lot A : niveaux (exposition 0,95, halo en `SCREEN`, brume 0,025), herbe (pied enfoncé à 4 cm, brins morts et couchés, trois longueurs, au moins un pixel de large), rameaux recomposés en bouquets dans l'atlas (`gpu_bake._sprigs`), bosquets et jeunes pousses, mousse sur trois axes, rive irrégulière, empreintes, occlusion `MEDIUM`.
- `undergrowth.gd` : baies, pousses, champignons (362 touffes, emplacements dans `edibles`), troncs, souches, branches, clairières dans l'herbe, litière, brindilles, cailloux, laisses de crue, insectes, pollen, moucherons (couches `litter`, `twigs`, `pebbles`, `drift`, `fauna`).
- `river.gd` : radiers, blocs, carte d'écoulement 32 × 768, `flow_at(position) -> Vector3` (aussi sur la scène, et groupe `river_flow`). Rien n'emporte encore la créature.
- Météo : `shaders/weather.gdshaderinc` lit `wx_*` ; `weather_hook.gd` pose les valeurs par défaut. Touches 7 sec, 8 pluie, 9 neige, 0 vent et crue ; `-- --weather=pluie|neige|crue`. La pluie et la neige qui tombent restent au module météo.
- Captures : `out/essaim/paysage-3/`.

## Reste à faire

1. **Aucune mesure de temps d'image** depuis la 3e passe (six agents en parallèle). À mesurer : profil élevé complet, puis clairières et herbe (une lecture de texture de plus par sommet), tuiles de litière, brindilles, cailloux et laisses, environ 600 nœuds de comestibles et de bois mort, occlusion `MEDIUM`, shader d'eau, pluie et neige, temps de chargement (recomposition de l'atlas au premier lancement).
2. Écume et rapides peu lisibles à l'image ; ronds de pluie et flaques peu visibles sous l'herbe.
3. Rectangles pâles flottant au loin : ils disparaissent quand on coupe les cartes d'imposteurs proches ; cause non trouvée.
4. Cassure des troncs en aplat, baies et pousses un peu lisses, rosée en points blancs au ras du sol.
5. Pas d'éclaboussures, pas de troupeaux. Niveaux : 1,3 % de pixels au-dessus de 248 à contre-jour (cible 0,5 %).
6. Dispositions jamais vérifiées en jouant : les captures sont automatiques.

## Fabrication (au chargement, sur GPU)

| Étape | Méthode |
|---|---|
| Relief lointain, 6 km, 1024² | Bruit, puis 1400 pas d'incision fluviale (loi de puissance implicite), pente limite et fluage |
| Relief proche, 384 m, 1024² (37 cm) | Lointain rééchantillonné, lit et rives du méandre, 420 pas d'incision |
| Matières, 9 en 1024² et 6 feuillages en 1024², scannés pour la plupart | Compute ; gardées dans `user://landscape_*.bin` (117 Mo), refaites si le code change |
| Rochers, dalle, semelle, mur | Champs de distance sur GPU, surface nets en tâches de fond, LOD automatiques |

Chargement observé, machine partagée : 10 à 14 s la première fois, 4 à 5 s ensuite.

## Rendu

- Herbe, roseaux, fougères, trèfle : un MultiMesh par type, partagé par toutes les dalles. Le shader lit la hauteur et la densité dans les cartes du terrain : rien à stocker par plante.
- Ombre de l'herbe : une version allégée, en « ombres seules ».
- Rochers : un nœud par pierre. En MultiMesh, le LOD est choisi pour tout le lot et tout restait au maximum.
- Eau : réfraction, absorption, reflets lancés dans l'image puis ciel calculé. Ciel : diffusion simple de Rayleigh, Mie et ozone.

## Profils (1080p, point de départ de la scène)

Triangles et VRAM de ce tableau : relevés de la 1re passe.

| Profil | Échelle FSR 2.2 | SDFGI | SSIL | Brouillard volumétrique | Ombres | Ombre de l'herbe | Triangles par image, ombres comprises | VRAM vue par Godot |
|---|---|---|---|---|---|---|---|---|
| Bas | 0,50 | non | non | non | 2048 | non | 6,7 M | 458 Mo |
| Moyen | 0,59 | non | non | oui | 2048 | non | 8,7 M | 489 Mo |
| Élevé (défaut) | 0,67 | oui | non | oui | 4096 | oui | 17,2 M | 929 Mo |
| Ultra | 1,0 | oui | oui | oui | 8192 | oui | 24,1 M | 1213 Mo |

VRAM relevée en passant d'un profil au suivant dans la même session.

## À auditer

1. Temps par image, effet par effet, sur scène seule. Suspects : arbres, cascades d'ombre, SDFGI, recouvrement de l'herbe.
2. Traînées de FSR 2.2 sur l'herbe en mouvement.
3. `river_x`, `river_half` et `water_y` existent en GLSL (dont `water.gdshader`) et en GDScript : à garder identiques.
