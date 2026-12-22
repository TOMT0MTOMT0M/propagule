---
name: boucle-qualite
description: Boucle produire → vérifier → juger → corriger, répétée jusqu'à ce que le juge soit satisfait. Utiliser pour tout résultat qui doit être vraiment bon et pas seulement passer les tests (rendu, capture, maillage, sensation de jeu, code délicat), ou quand Tom demande de « boucler jusqu'à ce que ce soit bon ».
argument-hint: <ce qu'il faut rendre bon>
---

Tu orchestres la boucle. L'auteur et le juge sont deux agents différents : celui qui produit ne se note jamais lui-même.

## 1. Avant de commencer : écrire les critères

Écris 3 à 7 critères d'acceptation dans la spec de la tâche (`docs/specs/`), tirés de `docs/gdd/` et de `MASTER_PROMPT.md`. Chaque critère doit pouvoir se constater : sur une image, dans un log, par une mesure ou par un test.

- Bon : « la membrane ne montre aucune facette à la résolution de la capture de référence ».
- Mauvais : « le rendu est joli ».

Les critères sont fixés ici. Ils ne changent plus pendant la boucle, sauf décision de Tom.

## 2. La boucle

Pour chaque itération N, de 1 à 5 :

1. **Produire.** L'agent du domaine (`sim-dev`, `procgen-dev`, `net-dev`, `render-dev`, `godot-dev`) fait ou corrige le travail. À partir de l'itération 2, il reçoit seulement les défauts listés par le juge et la liste « à ne pas toucher ».
2. **Vérifier.** `bash scripts/verify.sh`. Un FAIL repart à l'étape 1 sans passer par le juge, et compte pour une itération.
3. **Montrer.** Produis la preuve adaptée et garde-la sous `out/boucle/<tâche>/iter-N/` :
   - image : `bash scripts/shot.sh <scène>` (avec fenêtre) ou `python scripts/render_obj.py <obj> <png> <titre>` pour un maillage ;
   - comportement : log de la scène, mesures ;
   - code : le diff.
4. **Juger.** Lance l'agent `juge` avec les critères, les chemins des preuves, le numéro d'itération et ses défauts précédents. Ne lui donne pas l'avis de l'auteur.
5. **Décider** selon son verdict :
   - `SATISFAIT` : sors de la boucle.
   - `À REPRENDRE` : itération suivante.
   - `BLOQUÉ` : arrête et demande à Tom.

## 3. Quand s'arrêter

- Le juge est **satisfait**.
- **Deux itérations** sont faites (règle « Rythme » de `CLAUDE.md` ; davantage seulement si Tom le demande).
- **Deux itérations de suite sans progrès** d'après le juge : l'approche est à revoir, pas à répéter. Passe par l'`architecte` ou demande à Tom.
- Le juge est **bloqué**.

Ne déclare jamais la tâche finie sur un autre motif. N'assouplis pas un critère pour sortir de la boucle.

## 4. À la fin

- Envoie à Tom la preuve finale (image de la dernière itération, et celle de la première pour comparer).
- Rapporte en trois lignes : verdict, nombre d'itérations, défauts restants s'il y en a.
- Si la boucle s'arrête sans `SATISFAIT`, dis-le en premier, avec ce qui bloque et ce que tu proposes.
- Une image validée par Tom devient la référence dans `tests/visual/`.
- La relecture par le `reviewer` contre la spec reste due : le juge note la qualité du résultat, le `reviewer` la conformité du changement.
