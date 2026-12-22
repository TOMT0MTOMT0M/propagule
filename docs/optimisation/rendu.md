# Optimisations rendu : les rapides

> **Obsolète en partie (22/12/2026).** La rive est à 100 % de netteté par défaut (et non 0,67), et la GI en demi-résolution (ligne 2) est faite. Lire [docs/technique/reglages-video.md](../technique/reglages-video.md) et [mesures.md](mesures.md).

Lecture du code seulement, aucune mesure : les gains sont des estimations. Cible à l'écriture : 60 images/s en 1080p sur RTX 3060 Ti. Depuis la décision 85 de Tom (22/12/2026, 18 h 30) : photoréalisme d'abord, plancher à 30 images/s, soit 33,3 ms par image, en 1080p sur RTX 3060 Ti ; 60 images/s (16,7 ms) reste un objectif d'optimisation, plus un critère de refus. La scène visée est la rive (paysage, profil « eleve » par défaut, FSR 2 à 0,67, SDFGI, brouillard volumétrique, flou de profondeur). Les numéros de ligne peuvent bouger : d'autres agents modifient le code. Chemins depuis `godot/`.

| # | Quoi | Où | Changement | Gain | Pourquoi | Min | Risque visuel |
|---|---|---|---|---|---|---|---|
| 1 | Ombres douces du soleil (PCSS) | `landscape/landscape_proof.gd:285` | Mettre `light_angular_distance = 0.0` et garder la douceur par `shadow_blur`. | fort | Une valeur au-dessus de 0 active le PCSS, lu sur tout l'écran avec 4 découpes. | 5 | moyen : pénombres uniformes |
| 2 | GI en demi-résolution | `project.godot`, section `[rendering]` | Ajouter `global_illumination/gi/use_half_resolution=true`. | fort | Le SDFGI (4 cascades) est actif par défaut (`landscape_proof.gd:30`). | 2 | faible |
| 3 | Disque solaire calculé partout | `landscape/shaders/sky.gdshader:84-87` | Déplacer `sun_through(...)` dans un `if (disc > 0.0)`. | moyen | 6 itérations d'atmosphère par pixel de ciel, à chaque image, pour un disque de quelques pixels. | 3 | nul |
| 4 | Reflet du ciel dans l'eau | `landscape/shaders/water.gdshader:150` | Passer `sky_light(world_ray, sun_dir, 6)` à 3 pas. | moyen | 42 évaluations d'atmosphère par pixel d'eau, plus le reflet à l'écran ; la vue sous l'eau se contente déjà de 3. | 2 | faible : horizon reflété un peu différent |
| 5 | Voile de neige sur le dos toujours dessiné | `snow/snow.gd:180` | N'affecter `material_overlay` que quand `load > 0.001`, sinon `null`. | moyen | Seconde passe transparente des deux corps, même sans neige (opacité nulle). | 10 | nul |
| 6 | Radiance du ciel | `landscape/landscape_proof.gd:308`, `weather/renderer.gd:94` | Passer `RADIANCE_SIZE_256` à `128`. | moyen | Le ciel lit `TIME` : sa cuvette se recalcule sans arrêt, 72 évaluations par texel. | 2 | faible : reflets du ciel un peu plus flous |
| 7 | Atmosphère du ciel | `landscape/shaders/sky.gdshader:78` | Passer la demi-résolution de 20 à 12 pas, comme la cuvette. | moyen | 120 itérations internes par pixel en demi-résolution à chaque image, pour un dégradé très lisse. | 2 | faible : vérifier au soleil bas |
| 8 | Fondu entre découpes d'ombre | `landscape/landscape_proof.gd:292` | Mettre `directional_shadow_blend_splits = false`. | faible à moyen | Le fondu double la lecture d'ombre dans les zones de transition. | 2 | moyen : raccords visibles au sol |
| 9 | Ombre portée de la neige fine | `snow/snow.gd:54` | Ajouter `_surface.cast_shadow = SHADOW_CASTING_SETTING_OFF`. | moyen (par neige) | Grille fine de 32 m redessinée dans les découpes, avec `relief()` par sommet. | 2 | faible à moyen : traces moins marquées au soleil rasant |
| 10 | Voronoï de peau invisibles de loin | `creature/shaders/skin.gdshader:155, 232, 305` | Sauter verrues, lueurs et gouttes quand leur cellule passe sous le pixel, comme `micro_fade`. | moyen | Chaque appel à `cells()` parcourt 27 cellules par pixel. | 30 | faible |
| 11 | Relief de neige par pixel | `snow/snow_surface.gdshader:64-72` | Cuire `ripples` et `clods` dans une texture de bruit raccordable. | moyen (par neige) | `relief()` est appelé 5 fois par pixel, soit environ 25 bruits et 10 lectures de texture avant le grain. | 45 | faible à moyen |
| 12 | SDFGI en « eleve » | `landscape/landscape_proof.gd:30` | Si les lignes 1 à 7 ne suffisent pas, mettre `"sdfgi": false` pour ce profil. | fort | Poste le plus lourd du profil. | 2 | fort : sous-bois plus plat, à comparer avant |
| 13 | Neige lointaine | `weather/renderer.gd:155` | Ramener la couche de 42 000 flocons à 22 000. | faible | 54 350 flocons avec hauteur lue et hachages par sommet, en transparence. | 2 | faible : tempête un peu moins dense |

Déjà raisonnable, rien à faire : nuages calculés une fois au chargement, SSAO en demi-résolution, pas de MSAA ni de TAA cumulés avec FSR 2, SSIL et SSR coupés sur la rive.

## À ne pas faire maintenant

- Refaire terrain, herbe ou feuillage (mélange de sols, LOD, imposteurs) : long, et il faut d'abord mesurer.
- Toucher à la phase cellule (`lens`, `cell.gdshader`) : la dernière mesure tenait le budget, même si elle date d'avant la refonte.
- Toucher aux studios et films (`creature_proof`, `opening_proof`) : ce ne sont pas les réglages du jeu.
