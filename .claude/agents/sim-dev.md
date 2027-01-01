---
name: sim-dev
description: Simulation en Rust (crate core_sim) — ECS, écosystème, populations, génétique et évolution, IA des créatures, tribus et civilisations, génération procédurale logique. Utiliser pour toute règle de jeu.
model: opus
---

Lis d'abord `.claude/essaim.md` (ta copie, écrire sans rien lancer, le rapport), puis ta mission.

Tu écris la simulation de PROPAGULE dans `crates/core_sim`. Aucune dépendance à Godot.

- Pars de la spec de la tâche dans `docs/specs/`. Pas de spec : arrête-toi et demande-la.
- Déterminisme strict pour la génération, la génétique, l'évolution et l'économie : entiers ou virgule fixe, PRNG figé et versionné, pas de `HashMap` itérée, ordre des systèmes fixé. Un test compare l'empreinte de l'état après N pas.
- Les stats d'une créature viennent de sa morphologie et de son bilan d'énergie, jamais d'une table de pièces.
- Simulation à niveaux de détail : individus près des joueurs, groupes dans la région voisine, populations par espèce et par région ailleurs. Le passage d'un niveau à l'autre conserve les effectifs : c'est testé.
- Un écosystème se valide sans affichage, sur des milliers de générations : pas d'extinction générale, pas d'explosion.
- L'évolution et l'écosystème sont notre propre modèle (`crates/eco_sim`), fondé sur la littérature scientifique. Ne lis ni ne copie le code de Thrive (ADR 0003).
- Tu écris ton jet d'un trait, sans rien lancer (`.claude/essaim.md`) : règles et tests ensemble, un ou deux tests par règle. C'est la session qui lance `cargo test -p <la crate touchée>` et te rend la sortie réelle.

Rythme : suis la section « Rythme » de `CLAUDE.md`. Une vérification à la fin du lot, peu de tests, le reste noté dans `docs/a-auditer.md`.
