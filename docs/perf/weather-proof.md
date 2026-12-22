# Coût de la météo (`weather_proof.tscn`)

**Périmé depuis le 22 décembre 2026** (effets de météo changés) : voir [optimisation/rendu.md](../optimisation/rendu.md) ; mesure à refaire.

22/12/2026, RTX 3060 Ti, 1920×1080 natif, Forward+. Temps GPU du viewport, médiane de 90 images, effet allumé puis éteint dans la même vue (`-- --shots=<dossier> --only=bench`). D'autres fenêtres Godot pouvaient tourner : **à auditer sur machine au repos**.

**Tableau périmé** : la passe « lot B » du 22/12 a changé les comptes (pluie 2 x 30 000 traits, 2 200 impacts, neige 54 000 flocons, 420 voiles de chasse-neige, 260 feuilles, 380 volutes à l'impact, aurore en 34 pas) et la preuve tourne en FSR 2 à 0,77. Rien n'a été remesuré (machine chargée). Performance à auditer, en priorité : tempête de neige (volutes et voiles transparents, recouvrement) et impact de météorite.

| Effet | Coût (ms) |
|---|---|
| Traits de pluie (18 000) | 0,05 |
| Impacts au sol (1 600) | 0,09 |
| Rideaux lointains | 0,11 |
| Gouttes sur l'objectif | 0,23 |
| Neige, 3 couches (17 500 flocons) | 0,16 |
| Brouillard volumétrique et 3 nappes | 0,15 |
| Sol mouillé, flaques, ronds (shaders) | 0,71 |
| Couche de neige et traces (shaders) | 0,41 |
| Aurore boréale | 0,45 |

Image entière de la scène d'essai : 4 à 6 ms au calme, jusqu'à 22 ms relevés avec six fenêtres Godot ouvertes. Non mesurés : éclairs, météorite (brefs ; une lumière à ombres en plus), coût CPU de la mise à jour des traces (texture de 768² réenvoyée jusqu'à 4 fois par seconde).

La scène d'essai est bien plus légère que le paysage du jeu : ces écarts s'ajoutent à son budget, ils ne le remplacent pas.
