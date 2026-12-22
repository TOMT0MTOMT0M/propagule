---
name: capture
description: Prend une capture d'une scène Godot de PROPAGULE, la regarde, la compare à la référence et l'envoie à Tom. Utiliser pour tout changement qui se voit, avant de dire qu'il est fini, et chaque fois que Tom doit valider une image.
argument-hint: <scène> [graine] [palier]
---

1. **Capturer** : `bash scripts/shot.sh <scène> out/captures/<nom>.png [graine] [images_à_attendre] [palier]`. La capture se fait avec une fenêtre : `--headless` ne dessine rien. Résolution, graine et instant fixes, pour que deux captures soient comparables.
2. **Lire le verdict du script.** Il échoue si le log contient `SCRIPT ERROR`, `SHADER ERROR` ou `ERROR:`, si le PNG manque ou si l'image est unie. Un échec n'est pas une capture.
3. **Regarder l'image toi-même** avec Read. Dis ce que tu vois vraiment, pas ce que le code devrait produire.
4. **Comparer** à la référence de `tests/visual/` si elle existe, et à la capture précédente de la même scène. Nomme les différences.
5. **Envoyer à Tom** avec SendUserFile : l'image, une légende d'une ligne qui dit quoi regarder, et l'image précédente quand la comparaison aide. Envoie à chaque étape visible, sans attendre la fin de la tâche ; ne renvoie pas une image qui n'a pas changé.
6. **Référence** : une image ne devient la référence de `tests/visual/` qu'après validation par Tom.

Pour un maillage sans scène : `python scripts/render_obj.py <obj> <png> <titre>` donne une planche de trois vues.

Dis toujours ce que l'image ne montre pas : c'est une vue fixe, elle ne prouve ni le mouvement ni la fluidité.
