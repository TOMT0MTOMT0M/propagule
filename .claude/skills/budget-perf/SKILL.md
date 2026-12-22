---
name: budget-perf
description: Mesure une scène ou un calcul de PROPAGULE contre son budget et signale les régressions. Utiliser après tout changement de rendu, de maillage ou de simulation, et avant d'ajouter un effet coûteux.
---

## Mesurer

- **Scène Godot** : en fenêtre 1920×1080, vsync coupée, 10 secondes au moins, graine fixe. Relève la moyenne et le pire 1 % des images par seconde, et la carte graphique lue dans le log.
- **Calcul Rust** : build release, plusieurs répétitions, médiane et pire cas.
- **Réseau** : `bash scripts/net-test.sh` (débit par client, temps de pas du serveur).

Mesure avant et après le changement, dans les mêmes conditions. Dis si autre chose tournait sur la machine.

## Comparer

Budgets de départ, à remplacer par des mesures dès qu'elles existent dans `docs/perf/` :

- Image : 60 images/s, soit 16,6 ms.
- Maillage de créature : aperçu sous 30 ms, cuisson sous 2 s.
- Serveur : pas à 30 Hz, donc bien moins de 33 ms par pas à 12 joueurs.

Pour un effet de rendu, mesure-le activé puis désactivé : son coût est la différence.

## Rapporter

Écris la mesure dans `docs/perf/<sujet>.md` : machine, date, conditions, chiffres, et ce qui n'est pas mesuré. Une régression non justifiée par la spec est un échec de la tâche. N'annonce jamais un chiffre que tu n'as pas mesuré.
