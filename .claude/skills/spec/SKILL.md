---
name: spec
description: Rédige la spec d'une tâche de PROPAGULE dans docs/specs/ avant toute ligne de code. Utiliser quand une tâche n'a pas encore de spec.
argument-hint: <titre de la tâche>
---

Écris `docs/specs/NNN-titre-court.md` (numéro suivant le dernier), en français.

1. Lis le retour de Tom ou la ligne de `docs/CHECKLIST.md` à l'origine du chantier, la page `docs/systemes/` du système, les décisions (`docs/propositions/decisions.md`) et les ADR concernés.
2. Rédige :
   - **But** : ce que le joueur ou le système gagne, en deux phrases.
   - **Jalon** : auquel la tâche appartient. Hors du jalon en cours : arrête-toi et dis-le.
   - **Comportement attendu** : règles numérotées, vérifiables une par une.
   - **Hors périmètre** : ce qu'on ne fait pas.
   - **Crates et dossiers touchés**, et l'agent responsable.
   - **Preuves de fin** : le barreau de l'échelle de preuve pour chaque règle, les points de vue des images, la mesure s'il y en a une, et **où le lot se branche dans le jeu**.
   - **Choix provisoires** faits à la place de Tom, à valider en jeu.
3. Une règle de jeu nouvelle va d'abord dans sa page `docs/systemes/` et dans `docs/propositions/decisions.md` (provisoire, à valider par Tom), puis dans la spec. Pas de questions à Tom : décide, note, continue.
4. Ne code rien. Rends le chemin du fichier et les choix provisoires. Courte : une page.

**Depuis la décision 349** : une spec s'écrit pour un chantier qui pose des **règles de jeu**, des sauvegardes ou un format. Pour un jet d'image, d'interface ou de son, la page d'intention de `/jet` suffit (ce que le joueur voit et fait, l'image voulue décrite, ce qu'on ne fait pas). Dans les deux cas : un seul passage d'écriture, pas de relecture en plusieurs tours ; Tom la lit s'il veut, et corrige en jouant. Les « preuves de fin » sont les trois contrôles de `/verify` et ce que Tom doit essayer, pas une liste de barreaux.
