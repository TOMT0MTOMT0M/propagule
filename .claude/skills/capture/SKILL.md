---
name: capture
description: Prend une image d'un lot de PROPAGULE, la regarde, la compare et l'envoie à Tom. Utiliser pour tout changement qui se voit, avant de dire qu'il est fini, et chaque fois que Tom doit valider une image.
argument-hint: <vue ou scène> [lieu] [heure] [réglage]
---

1. **Choisir l'outil le moins cher qui montre la chose.**
   - Dans le jeu : `bash scripts/vue-monde.sh <toundra, prairie ou foret>[-sol ou -haut] <sortie.png> [--hour= --weather= --quality= --cap=]`. Une image pleine qualité par appel, place de capture prise toute seule ; plusieurs vues : une planche en un seul passage. Monde ouvert : `WINDOW_PHOTO_NEED=4000` devant la commande.
   - Un geste ou un moment du jeu : `bash scripts/tour.sh <dossier> --start=<étape> --seconds=<120 au plus> --shots-full`.
   - Seul, hors du jeu : le banc du métier (`godot/props/_preview.gd`, banc des créatures, scène d'interface).
2. **Noter d'où vient l'image** : point de vue, lieu, heure, **réglage vidéo**. Dans le nom du fichier ou à côté. Une paire avant/après se prend aux mêmes réglages : une paire en « ultra » ne prouve rien pour « élevé ».
3. **Lire le verdict du script.** `SCRIPT ERROR`, `SHADER ERROR`, `ERROR:`, PNG manquant ou image unie : ce n'est pas une capture.
4. **Regarder l'image toi-même** avec Read. Dis ce que tu vois vraiment, pas ce que le code devrait produire. On ne juge pas en petit format ni en basse qualité.
5. **Comparer** à l'image précédente du même point de vue. Nomme les différences.
6. **Compresser avant de ranger** : `bash scripts/compresser.sh <dossier du lot>` (skill `/compresser`). Le PNG devient un JPG quatre à cinq fois plus petit ; une mesure au pixel près se fait avant, sur l'original (fichier `GARDER-PNG` dans le dossier). Une paire avant/après se compresse ensemble.
7. **Donner le chemin au producteur** dans la ligne de ton jet : c'est lui qui envoie à Tom (SendUserFile), avec un avis franc. Le producteur n'envoie pas une image qui n'a pas changé.
8. **Pour un tour de correction** (`/boucle-qualite`) : une capture ou une courte série aux mêmes instants qu'au tour d'avant suffit. L'auteur du jet lit tes images ; il n'en prend pas lui-même.

Images rangées sous `out/essaim/<chantier>/<jet>/`, jamais dans un dossier temporaire.

Dis toujours ce que l'image ne montre pas : c'est une vue fixe, elle ne prouve ni le mouvement ni la fluidité.
