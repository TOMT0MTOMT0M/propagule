# Écosystème L2 : temps d'une génération

Mesuré le 22/12/2026. Intel Core i7-10700K à 3,80 GHz, 32 Go, Windows 11, rustc 1.100.1, build `--release`, un seul fil d'exécution. D'autres compilations pouvaient tourner sur la machine : lire les ordres de grandeur.

Refaire : `cargo run -p eco_sim --release --example measure`

Graine 1, 200 générations mesurées après 3 000 générations de mise en route. Pour remplir le plafond d'espèces, la mesure essaie 30 mutants par espèce au lieu de 3.

Modèle 2 (sites, six modes de nutrition), mesuré pendant que d'autres agents travaillaient sur la machine :

| Zones | Espèces vivantes | Médiane (ms) | 95e centile (ms) | Pire (ms) |
|---|---|---|---|---|
| 24 | 10 | 0,08 | 1,3 | 2,0 |
| 24 | 33 | 0,14 | 8,2 | 15,3 |
| 200 | 10 | 0,38 | 1,6 | 1,7 |
| 200 | 40 | 0,94 | 18,8 | 22,6 |
| 800 | 10 | 1,2 | 3,0 | 4,2 |
| 800 | 40 | 2,3 | 30,7 | 42,4 |
| 2 000 | 10 | 2,6 | 5,5 | 5,9 |
| 2 000 | 40 | 7,0 | 38,9 | 57,2 |

- La médiane est une génération ordinaire. Le 95e centile et le pire tombent sur les tours de mutation, une génération sur dix, gonflés ici par les 30 mutants.
- Modèle 1, non remesuré : avec 3 mutants (réglage du jeu), le pire cas relevé est de 0,7 ms à 24 zones (17 espèces) et de 2,2 ms à 2 000 zones (10 espèces). À 40 espèces et 3 mutants : non mesuré. Sous fort rayonnement, le nombre de mutants monte jusqu'au triple : non mesuré.
- Le master prompt prévoit un pas toutes les 10 à 60 s : le coût moyen est négligeable. Le pas doit quand même tourner hors du fil à 30 Hz (33 ms par pas), car un tour de mutation peut la dépasser (57 ms au pire, avec 30 mutants).

## Limites du modèle

Les chiffres de cette section datent du modèle 1, sauf mention contraire. Limites propres aux sites : spec 002, « Lieux de départ ».

- **Le nombre d'espèces est borné par un plafond, pas par l'écologie.** À 5 000 générations, les 20 graines ont de 6 à 39 espèces (modèle 2 : 6 à 33). À 30 000, toutes les graines relevées (0 à 17) sont à 40, le plafond. Au plafond, plus aucune espèce ne naît tant qu'une autre ne meurt pas.
- **L'évolution ralentit quand le monde grandit.** Le nombre de mutants dépend des espèces, pas des zones : après 3 000 générations avec les réglages du jeu, 2 000 zones n'ont que 10 espèces.
- **Les nutriments manquent peu.** La lumière, les maladies et les prédateurs limitent surtout les producteurs ; sans prédateurs, les nutriments ne baissent que de 4 à 9 %.
- **La maladie est un terme de densité**, partagé entre génomes proches. Il stabilise fortement le modèle ; aucun pathogène n'est simulé.
- **Pas de sexe, d'âge ni de comportement.** Oxygène et polluants existent depuis le modèle 2, mais les vivants ne les modifient pas. L'ombre ne descend pas d'une rangée à l'autre.
- **Les grands sauts de nutrition sont brusques** : un mutant peut passer d'un coup de prédateur à producteur. La plupart de ces espèces s'éteignent vite.
- **Les constantes sont réglées à la main** pour un milieu vivant, pas calées sur des mesures de laboratoire.
