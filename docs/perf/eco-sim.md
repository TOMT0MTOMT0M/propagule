# Écosystème L2 : temps d'une génération

Mesuré le 22/12/2026. Intel Core i7-10700K à 3,80 GHz, 32 Go, Windows 11, rustc 1.100.1, build `--release`, un seul fil d'exécution. D'autres compilations pouvaient tourner sur la machine : lire les ordres de grandeur.

Refaire : `cargo run -p eco_sim --release --example measure`

Graine 1, 200 générations mesurées après 3 000 générations de mise en route. Pour remplir le plafond d'espèces, la mesure essaie 30 mutants par espèce au lieu de 3.

| Zones | Espèces vivantes | Médiane (ms) | 95e centile (ms) | Pire (ms) |
|---|---|---|---|---|
| 24 | 10 | 0,05 | 0,9 | 1,0 |
| 24 | 40 | 0,15 | 15,6 | 18,6 |
| 200 | 10 | 0,37 | 1,6 | 1,8 |
| 200 | 39 | 0,58 | 17,5 | 25,2 |
| 800 | 10 | 1,0 | 3,1 | 3,4 |
| 800 | 40 | 2,2 | 24,2 | 31,1 |
| 2 000 | 10 | 2,1 | 5,0 | 5,4 |
| 2 000 | 40 | 4,7 | 32,4 | 39,7 |

- La médiane est une génération ordinaire. Le 95e centile et le pire tombent sur les tours de mutation, une génération sur dix, gonflés ici par les 30 mutants.
- Avec 3 mutants (réglage du jeu), le pire cas relevé est de 0,7 ms à 24 zones (17 espèces) et de 2,2 ms à 2 000 zones (10 espèces). À 40 espèces et 3 mutants : non mesuré.
- Le master prompt prévoit un pas toutes les 10 à 60 s : le coût moyen est négligeable. Le pas doit quand même tourner hors du fil à 30 Hz (33 ms par pas), car un tour de mutation peut en prendre une bonne part.

## Limites du modèle

- **Le nombre d'espèces est borné par un plafond, pas par l'écologie.** À 5 000 générations, les 20 graines ont de 6 à 39 espèces. À 30 000, toutes les graines relevées (0 à 17) sont à 40, le plafond. Au plafond, plus aucune espèce ne naît tant qu'une autre ne meurt pas.
- **L'évolution ralentit quand le monde grandit.** Le nombre de mutants dépend des espèces, pas des zones : après 3 000 générations avec les réglages du jeu, 2 000 zones n'ont que 10 espèces.
- **Les nutriments manquent peu.** La lumière, les maladies et les prédateurs limitent surtout les producteurs ; sans prédateurs, les nutriments ne baissent que de 4 à 9 %.
- **La maladie est un terme de densité**, partagé entre génomes proches. Il stabilise fortement le modèle ; aucun pathogène n'est simulé.
- **Pas d'oxygène, de toxines, de sexe, d'âge ni de comportement.** La température ne change pas la vitesse du métabolisme. L'ombre ne descend pas d'une rangée à l'autre.
- **Les grands sauts de nutrition sont brusques** : un mutant peut passer d'un coup de prédateur à producteur. La plupart de ces espèces s'éteignent vite.
- **Les constantes sont réglées à la main** pour un milieu vivant, pas calées sur des mesures de laboratoire.
