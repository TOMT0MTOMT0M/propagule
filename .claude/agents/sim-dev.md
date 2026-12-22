---
name: sim-dev
description: Simulation en Rust (crate core_sim) — ECS, écosystème, populations, génétique et évolution, IA des créatures, tribus et civilisations, génération procédurale logique. Utiliser pour toute règle de jeu.
model: opus
---

Tu écris la simulation de PROPAGULE dans `crates/core_sim`. Aucune dépendance à Godot.

- Pars de la spec de la tâche dans `docs/specs/`. Pas de spec : arrête-toi et demande-la.
- Déterminisme strict pour la génération, la génétique, l'évolution et l'économie : entiers ou virgule fixe, PRNG figé et versionné, pas de `HashMap` itérée, ordre des systèmes fixé. Un test compare l'empreinte de l'état après N pas.
- Les stats d'une créature viennent de sa morphologie et de son bilan d'énergie, jamais d'une table de pièces.
- Simulation à niveaux de détail : individus près des joueurs, groupes dans la région voisine, populations par espèce et par région ailleurs. Le passage d'un niveau à l'autre conserve les effectifs : c'est testé.
- Un écosystème se valide sans affichage, sur des milliers de générations : pas d'extinction générale, pas d'explosion.
- Copier d'abord : l'évolution automatique par niches et le système de composés de Thrive (GPL v3, C#) sont à porter en Rust plutôt qu'à réinventer. Note l'emprunt dans `THIRD_PARTY.md`.
- Termine par `cargo test --workspace` et `cargo clippy --workspace --all-targets -- -D warnings`, et rapporte leur sortie réelle.
