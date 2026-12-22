# La Trame : règles de composition de la créature

État au 22/12/2026. Commits `1aa32e4`, `5f44470`. Règle : [spec 011](../specs/011-la-trame-editeur-de-creature.md), section « Finitions des règles » pour les prix.

**L'écran (`godot/editor/trame*`) est en cours, pas commité. Le joueur n'y a pas encore accès.**

## Ce que ça fait (règles)

- **Budget d'étoffe** : 100, jusqu'à 130 selon le palier, le surcroît et les réserves de la cellule.
- **Penchants** : la cellule offre un régime (mêle-tout à partir de 25 % de proies dans la matière mangée), une bouche sans faim en plus (Cornue), une vue de nuit + 15 % (Braise), un sens (ouïe, flair ou yeux en avant).
- **Prix** : corps hérité 60 ; bouche agrandie jusqu'à 16, yeux jusqu'à 18 (moitié sur un site sombre), seconde paire 18, régime contraire 16. Placer est gratuit. Un corps trop cher est refusé (`accept`).
- **Entretien** : grossir et ajouter donne faim plus vite.
- **Étoffe non dépensée** : jusqu'à 15 % de réserves au départ (`spare`, `Shore::stock`).
- **Sur la rive** (`set_build`, `look`) : la vue et l'ouïe décident quand un chasseur est signalé ; la bouche, la portée et la vitesse à manger ; le régime, ce qui nourrit (œufs, charogne). Sans `Build`, la rive est inchangée. L'annonce avant une attaque est la même pour tous les corps.

## Où est le code

- `crates/core_sim/src/trame.rs` : budget, penchants, prix, refus.
- `crates/core_sim/src/shore/build.rs` : effets sur la rive.
- Recette et corps (`dir-creatures`) : `creature_mesh::compose`, `creature_core`.
- Pont : `TrameSim` (`crates/godot_bridge/src/trame.rs`), `PropaguleBridge.cell_life()` (à lire avant de fermer la cellule), `ShoreSim.set_build`, `look`, `stock` : demandes P14, P16, P18 de [pont.md](../studio/pont.md).

## Vérifier

`cargo test -p core_sim` (tests dans `trame.rs` et `tests/shore_build.rs`).

## Limites et non vérifié

- `pont.md` note P16 et P18 pas encore dans la DLL (à vérifier).
- Le sens offert n'est lu par aucune règle.
- Charpente (plan, proportions), œil à fleur d'eau, angle mort sous le museau : pas faits.
- Les prix de repli de `godot/editor/trame_rules.gd` (non commité) étaient à remettre au pas.
- Jamais joué. Valeurs provisoires.
