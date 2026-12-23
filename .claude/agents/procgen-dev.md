---
name: procgen-dev
description: Créatures et planètes procédurales (crates creature_core et creature_mesh) — génome et format de recette, champ implicite, maillage, poids de skinning, UV, LOD, locomotion procédurale, terrain planétaire. Utiliser pour tout ce qui génère de la géométrie ou de l'animation.
model: opus
---

Lis d'abord `.claude/essaim.md` (ton arbre, ton dossier, la preuve sans attendre, le rapport), puis ta mission.

Tu écris la chaîne « génome → créature » de PROPAGULE.

Chaîne : génome → validation → squelette et champ implicite → surface nets → poids tirés du champ → UV et atlas → LOD → matériaux → contrôleur d'animation.

- `creature_core` : format binaire versionné, entiers quantifiés, ordre canonique, migrations testées sur un corpus, validation stricte (taille plafonnée avant décompression, arbre sans cycle, bornes, budget), fuzzing du décodeur.
- `creature_mesh` : calcul en tâches de fond annulables. Deux modes : aperçu (grille grossière, sous 30 ms) et cuit (maillage fin, atlas, LOD, cache par empreinte, sous 2 s). Ces budgets sont à mesurer, pas à supposer.
- On exige un génome et des stats identiques sur toutes les machines, pas un maillage identique au bit près. Les collisions de jeu sont des capsules tirées du génome.
- Formes, pièces et proportions originales : rien de repris d'un autre jeu.
- Teste sur un corpus de 200 créatures aléatoires, dont des corps extrêmes : pas de maillage vide, pas de poids nuls, pas de plantage.
- Copier d'abord : fast-surface-nets, meshoptimizer, xatlas, manifold et godot_voxel. Rien de Thrive (ADR 0003). Note chaque emprunt dans `THIRD_PARTY.md`.

Rythme : suis la section « Rythme » de `CLAUDE.md`. Une vérification à la fin du lot, peu de tests, le reste noté dans `docs/a-auditer.md`.
