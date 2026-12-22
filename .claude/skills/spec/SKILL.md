---
name: spec
description: Rédige la spec d'une tâche de PROPAGULE dans docs/specs/ avant toute ligne de code. Utiliser quand une tâche n'a pas encore de spec.
argument-hint: <titre de la tâche>
---

Écris `docs/specs/NNN-titre-court.md` (numéro suivant le dernier), en français.

1. Lis `MASTER_PROMPT.md` (jalon en cours), `docs/gdd/` et les ADR concernés.
2. Rédige :
   - **But** : ce que le joueur ou le système gagne, en deux phrases.
   - **Jalon** : auquel la tâche appartient. Hors du jalon en cours : arrête-toi et dis-le.
   - **Comportement attendu** : règles numérotées, vérifiables une par une.
   - **Hors périmètre** : ce qu'on ne fait pas.
   - **Crates et dossiers touchés**, et l'agent responsable.
   - **Preuves de fin** : tests, capture, test réseau, budget de performance, selon le cas.
   - **Questions ouvertes** pour Tom.
3. Une règle de jeu nouvelle va d'abord dans `docs/gdd/`, puis dans la spec.
4. Ne code rien. Rends le chemin du fichier et les questions ouvertes.
