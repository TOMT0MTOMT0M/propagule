---
name: verify
description: Lance la boucle de vérification de PROPAGULE et rend PASS, FAIL ou UNVERIFIED avec preuves. Utiliser avant de dire qu'une tâche est finie.
---

Lance les étapes dans l'ordre, du moins cher au plus cher, et arrête-toi au premier échec.

1. `cargo fmt --all --check`, `cargo clippy --workspace --all-targets -- -D warnings`, `cargo test --workspace`.
2. `gdformat --check godot/` et `gdlint godot/`.
3. `"$GODOT4_BIN" --headless --path godot --import`.
4. `bash scripts/smoke.sh` : scène de fumée avec délai maximal externe. Échec si le log contient `SCRIPT ERROR`, `SHADER ERROR` ou `ERROR:`, ou si `SMOKE: PASS` manque.
5. Tests Godot (gdUnit4) : le nombre de tests trouvés doit être supérieur à 0.
6. Si le réseau est touché : `bash scripts/net-test.sh`.
7. Si l'image est touchée : `bash scripts/shot.sh <scène>` avec fenêtre, puis lis le PNG et compare-le à `tests/visual/`. Une image unie est un échec.
8. Si le rendu est touché : mesure la scène de référence et compare au budget de `docs/perf/`.

Verdict :
- **PASS** : toutes les étapes applicables ont tourné et réussi.
- **FAIL** : la commande, la sortie utile, le fichier et la ligne.
- **UNVERIFIED** : une étape applicable n'a pas pu tourner. Dis laquelle et pourquoi. Ce n'est pas un PASS.

Un code de sortie 0 de Godot ne prouve rien. Au plus 5 tentatives de correction, puis explique le blocage.
