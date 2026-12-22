# Mesures de performance

Tenu par `dir-technique`, seule direction à mesurer. Machine : le PC de Tom, RTX 3060 Ti, 1080p. Cible : 16,7 ms par image (60 images/s).

Chaque ligne dit dans quelles conditions la mesure a été prise. Une mesure faite avec d'autres fenêtres Godot ouvertes gonfle les durées : seuls les écarts entre lignes d'une même série sont fiables.

## 22/12/2026, 13 h 50 — netteté de la 3D sur la rive

Banc du paysage : `godot --path godot res://scenes/landscape_proof.tscn -- --bench=2` (profil « élevé », trajet de 10 s à la troisième personne, synchronisation verticale coupée). État commité `29a8b68` : textures par hexagones, reflet du ciel dans l'eau, GI en demi-résolution. **Deux autres fenêtres Godot ouvertes pendant la mesure.**

| Échelle 3D | Moyenne | Médiane | 99e centile | GPU | Triangles par image | Appels de dessin | Mémoire vidéo |
|---|---|---|---|---|---|---|---|
| 1,0 | 24,7 ms | 22,9 ms | 63,3 ms | 23,1 ms | 17,5 M | 1 598 | 1 218 Mo |
| 0,77 | 23,6 ms | 20,6 ms | 46,9 ms | 22,4 ms | 17,5 M | 1 590 | 1 135 Mo |
| 0,67 | 20,1 ms | 18,8 ms | 42,3 ms | 18,7 ms | 17,5 M | 1 579 | 1 094 Mo |

Ce que la série montre :

- Aucune échelle ne tient 16,7 ms dans ces conditions, même 0,67 (l'ancien défaut).
- Passer de 0,67 à 1,0 coûte 4,6 ms ; de 0,77 à 1,0, 1,1 ms. L'échelle pèse peu.
- 17,5 millions de triangles par image, passes d'ombre comprises : le rendu est limité par la géométrie, pas par les pixels.

Décision (provisoire, n° 80 de `docs/propositions/decisions.md`) : netteté à 100 % par défaut, puisque Tom trouvait l'image pixelisée et que l'échelle n'est pas le poste lourd. Le gain est à chercher dans les triangles : ombres des petits objets, densité et portée de l'herbe, dalles lointaines, niveaux de détail. Demandé à `dir-monde`, avec un compte par famille. Objectif : sous 8 millions de triangles en « élevé ».

À refaire au calme (aucune autre fenêtre), profils « moyen » et « élevé », à l'intégration de 19 h 30.

## Pas encore mesuré

- GI en demi-résolution, seule (avant et après).
- Optimisations de `dir-creatures` (corps lointains à 30 Hz, duvet coupé à 25 m, détails de peau fondus).
- Optimisations sans changement d'image de `dir-monde` (`2ab8392`).
- Temps de chargement de la rive après le découpage en étapes (`a60e3ae`) ; avant : 11 s caches chauds, voir `chargement-rive.md`.
- La phase cellule, l'ouverture, le globe.

## Autres relevés du 22/12/2026

Tirés du journal de `dir-technique`, fenêtres des autres directions ouvertes.

- Parcours complet du menu à l'aube (`--autoplay --haste`), vers 12 h 50 : 552 s, 21 captures. Ce n'est pas une durée de jeu : le pilote abrège les âges.
- Rive, vers 12 h 55, avant le découpage en étapes : environ 19,5 s de construction avec quatre gels (3,1 ; 2,5 ; 7,9 ; 4,7 s). Le diagnostic qui a suivi n'en a retrouvé que 11 s et trois gels (voir `chargement-rive.md`).
- Aperçu de la Trame, mesuré par `dir-jeu` avec la DLL de 14 h 59 (P19, corps gardé) : choix neuf 3,2 s → 0,4 à 0,5 s ; retour sur un choix déjà vu 40 à 65 ms ; première ouverture encore 2,3 à 2,9 s (une fois 9 s) ; image figée 0,35 à 0,45 s à `Creature.setup` (côté GDScript, `dir-creatures`). Chiffres rapportés, non remesurés par `dir-technique`.
