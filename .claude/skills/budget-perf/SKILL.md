---
name: budget-perf
description: Mesure une scène ou un calcul de PROPAGULE contre son budget, et dit où est le coût avant qu'on optimise. Utiliser avant tout lot d'optimisation, avant d'ajouter un effet coûteux, et après tout changement de rendu, de maillage ou de simulation.
---

**Seulement si Tom le demande.** Ordre de Tom (décision 119, rappelé par la décision 349) : aucune mesure de coût ni lot d'optimisation avant la fin du projet. Un jet n'est ni mesuré ni retenu pour son coût. Cette page sert le jour où Tom sent un ralentissement en jouant et demande une mesure ; elle est alors faite par la session d'essai, machine au calme.

## Avant d'écrire : où est le coût ?

**Mesurer par passe d'abord, coder ensuite.** Deux lots d'herbe ont été écrits le 22 décembre avant de savoir quelle passe coûtait : l'un a fait perdre 0,25 ms, l'autre n'a rien gagné. Lis `docs/studio/perf.md` (« socle ouvert » : temps par passe) et `docs/monde/passes-et-ordre-de-dessin.md`. Si la passe visée n'y est pas, demande la mesure à `dir-technique` avant de lancer un agent.

Une revue en lecture seule du code de rendu, avant toute écriture, a donné les meilleures pistes de la nuit : commence par là.

## Mesurer

- **Qui** : `dir-technique` seule annonce un chiffre (`bash scripts/perf-bench.sh`, machine au calme, les deux places du jeton). Un agent peut comparer deux variantes en alternance dans UNE même fenêtre pour choisir ; il écrit alors « à confirmer au calme », jamais un chiffre définitif.
- **Comment** : 1920×1080, vsync coupée, graine, lieu et heure fixes, 10 secondes au moins. Moyenne, pire 1 %, temps par passe. Même réglage vidéo avant et après, noté.
- **Rust** : build release, plusieurs répétitions, médiane et pire cas.

## Comparer

- Image : plancher 30 images/s (33,3 ms), cible 60 (16,7 ms) en « élevé ». On optimise sans jamais réduire la qualité de l'image (décision 88) : la paire avant/après, aux mêmes points de vue, doit être identique à l'œil.
- Effet nouveau : mesuré activé puis désactivé ; son coût est la différence, et il arrive avec son réglage.
- Maillage de créature : aperçu sous 30 ms, cuisson sous 2 s.

## Décider

Un lot d'optimisation sans gain mesuré est retiré, pas gardé « au cas où ». Écris la mesure dans `docs/studio/perf.md` ou `docs/optimisation/` : date, conditions, réglage, chiffres, et ce qui n'est pas mesuré. N'annonce jamais un chiffre que tu n'as pas mesuré, et n'additionne pas des mesures prises à des moments différents.
