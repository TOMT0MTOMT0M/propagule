# L'image bloquée 1 à 6 s dans le monde ouvert

État au 27/12/2026, 1 h 10 : **cause trouvée, parade en place et utile** (décision 206). Restent sans explication deux arrêts plus longs (« Pas expliqué »).

## Ce qu'on voyait
Pendant une course dans le monde ouvert, l'image s'arrêtait 1 à 6 s, puis repartait, surtout quand le studio compilait à côté.

## La cause
Avant chaque image, Godot trie les objets à dessiner (`RendererSceneCull`). Au-delà de 1000 objets, il répartit ce tri sur 16 fils, qui se partagent un verrou à attente active (`SpinLock` de la réserve de pages). Quand le processeur est chargé, Windows peut interrompre un fil **au moment où il tient ce verrou**. Les autres tournent alors à vide en l'attendant, l'un d'eux en priorité haute (26, celle du fil principal), et le fil interrompu n'obtient plus de temps de cœur. L'image attend.

Preuve : au dernier gel de la prise `r5`, la pile du fil interrompu s'arrête sur l'instruction qui rend le verrou, pas encore exécutée. Le même tableau se retrouve dans les gels de `r1` et de `r5`.

## La parade
`rendering/limits/spatial_indexer/threaded_cull_minimum_instances=65536` dans `godot/project.godot` (1000 par défaut). Sous ce nombre d'objets, le tri se fait sur le seul fil principal : plus de verrou partagé à cet endroit. Lu une fois, au démarrage. L'image ne change pas, à l'œil, sur une paire.

La même course (`jeu2` de `dir-monde`, 1080p, « élevé ») rejouée six fois, dans la nuit du 26 au 27/12 :

| Prise | Réglage | À côté | Gels du tri |
|---|---|---|---|
| r1 | sans | tests Rust, 16 cœurs | 1 en 144 s (5,7 s) |
| r5 | sans | charge sur 12 cœurs, 4 laissés libres | **6** en 158 s (0,7 à 5,5 s) |
| r3 | sans | rien | 0 en 124 s |
| r2 et r4 | avec | tests Rust | 0 en 286 s |
| r6 | avec | la charge de r5, plus un passage | **0** en 152 s |

Sous charge : 7 gels en 302 s sans le réglage, aucun en 438 s avec. En jeu, le pire temps processeur de la vue passe de 5 544 ms (r5) à 22 ms (r6).

- **Laisser des cœurs libres ne protège pas** : r5 en laissait quatre.
- **Coût** : de l'ordre de 0,5 à 1 ms de processeur par image, machine jamais au calme. À remesurer au retour de Tom.
- **Processeur libre** : aucun gel, mais sur une seule prise. Entre « libre » et « 12 cœurs pris », rien n'est mesuré.

## Pas expliqué
- **Deux arrêts de 26 et 44 s**, prise `jeu2` du 26/12 à 23 h 52, sans le réglage, non reproduits. Peut-être plusieurs gels à la suite : supposition. Aucune erreur du pilote ce soir-là à cette heure.
- Pourquoi un gel finit vers 5,5 s.
- Une pause de 1,4 à 2,4 s, vingt secondes après le début de chaque prise, avec ou sans le réglage, hors du dessin. Sans doute un chargement de lieu ; pas examinée.
- Deux autres verrous du même type restent partagés entre fils : le registre des objets (`ObjectDB`) et celui des maillages (`MeshStorage`). Aucun gel relevé là.

**Si un gel revient avec le réglage** : noter l'heure et la qualité vidéo, puis lancer `out/essaim/dir-technique/gel-course/guet2.py` à côté d'une course ; il relève l'état et la pile de chaque fil pendant l'arrêt. Relevés bruts : `gel-course/rejeu/`, journal : `gel-course/ETAT.md`.

## Piège de mesure
Un battement de 0,7 à 1,6 s toutes les 18,3 s venait du banc, pas du jeu : la lecture, chaque seconde, des compteurs de la carte (NVML et compteurs de Windows). Ne plus la lancer à côté du jeu.
