# Preuve de paysage (phase créature)

Scène : `godot/scenes/landscape_proof.tscn`, code dans `godot/landscape/`. Tout est calculé, aucun asset.

**Performance à auditer** : aucune mesure d'images par seconde (d'autres fenêtres Godot tournaient).

## Lancer

- Jouer : `"$GODOT4_BIN" --path godot res://scenes/landscape_proof.tscn` (ajouter `-- --quality=0..3`).
- Captures : `... -- --shots=<dossier absolu>` écrit trois PNG puis quitte.
- ZQSD ou flèches, souris (clic pour la capturer, Échap pour la rendre), Maj pour courir, molette pour le recul ; manette : deux sticks, gâchette droite. Touches 1 à 4 : qualité.

## Fabrication (au chargement, sur GPU)

| Étape | Méthode |
|---|---|
| Relief lointain, 6 km, 1024² | Bruit, puis 1400 pas d'incision fluviale (loi de puissance implicite), pente limite et fluage |
| Relief proche, 384 m, 1024² (37 cm) | Lointain rééchantillonné, lit et rives du méandre, 420 pas d'incision |
| Matières, 9 en 1024² et 6 découpes végétales en 512² | Compute ; gardées dans `user://landscape_*.bin` (117 Mo), refaites si le code change |
| Rochers, dalle, poutre, mur | Champs de distance sur GPU, surface nets en tâches de fond, LOD automatiques |

Chargement observé, machine partagée : 10 à 14 s la première fois, 4 à 5 s ensuite.

## Rendu

- Herbe, roseaux, fougères, trèfle : un MultiMesh par type, partagé par toutes les dalles. Le shader lit la hauteur et la densité dans les cartes du terrain : rien à stocker par plante.
- Ombre de l'herbe : une version allégée, en « ombres seules ».
- Rochers : un nœud par pierre. En MultiMesh, le LOD est choisi pour tout le lot et tout restait au maximum.
- Eau : réfraction, absorption, reflets lancés dans l'image puis ciel calculé. Ciel : diffusion simple de Rayleigh, Mie et ozone.

## Profils (1080p, point de départ de la scène)

| Profil | Échelle FSR 2.2 | SDFGI | SSIL | Brouillard volumétrique | Ombres | Ombre de l'herbe | Triangles par image, ombres comprises | VRAM vue par Godot |
|---|---|---|---|---|---|---|---|---|
| Bas | 0,50 | non | non | non | 2048 | non | 6,7 M | 458 Mo |
| Moyen | 0,59 | non | non | oui | 2048 | non | 8,7 M | 489 Mo |
| Élevé (défaut) | 0,67 | oui | non | oui | 4096 | oui | 17,2 M | 929 Mo |
| Ultra | 1,0 | oui | oui | oui | 8192 | oui | 24,1 M | 1213 Mo |

VRAM relevée en passant d'un profil au suivant dans la même session.

## À auditer

1. Temps par image, effet par effet, sur scène seule. Suspects : arbres (cartes sans LOD, quatre cascades d'ombre), SDFGI, recouvrement de l'herbe.
2. Traînées de FSR 2.2 sur l'herbe en mouvement.
3. Imposteurs pour les arbres au-delà de 60 m environ.
4. `river_x`, `river_half` et `water_y` existent en GLSL et en GDScript : à garder identiques.
