---
name: test-reseau
description: Lance les tests réseau de PROPAGULE (serveur autoritaire, clients à latence simulée, charge à 12 joueurs) et interprète leurs mesures. Utiliser après un changement de protocol, server ou transport (chantier des parties entre amis, spec 038).
---

1. `bash scripts/net-test.sh`. Seule la ligne `NET: PASS` avec un code de sortie 0 vaut réussite.
2. Ce que le script couvre : solo par canal mémoire, deux clients en UDP local à 150 ms dans chaque sens avec gigue et 2 % de perte, déterminisme sur 10 000 pas, entrées hostiles, et une mesure de charge à 12 clients robots contre des budgets.
3. Compare les mesures à `docs/perf/net.md`. Si le débit par client ou le temps de pas du serveur change de plus de 20 %, explique pourquoi et mets le fichier à jour.
4. Une empreinte d'état (`state_hash`) figée dans un test qui change signifie que les règles ont changé : c'est attendu seulement si la spec le demande. Dis-le dans le rapport, ne mets pas la valeur à jour en silence.

## Limites à rappeler dans tout rapport

- Serveur et clients tournent sur une seule machine, en `127.0.0.1` : aucun essai entre deux ordinateurs.
- UDP sans chiffrement : tests et réseau de confiance seulement.
- Ni prédiction du joueur local ni interpolation pour l'instant.
- Les budgets du script sont provisoires.

## Règles du réseau

Le client envoie des `Command`, reçoit des `Snapshot` et des `Event`, et n'envoie jamais un résultat. Le serveur valide portée, coût, cadence et tailles. Cible : 12 joueurs par session.
