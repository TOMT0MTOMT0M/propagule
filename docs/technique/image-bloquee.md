# L'image bloquée 4 à 6 s dans le monde ouvert

État au 27/12/2026, 0 h : **cause pas prouvée ; on ne sait pas encore si le réglage posé (décision 206, provisoire) sert à quelque chose**. Il est retiré s'il ne montre rien à la fin de l'étude.

## Ce qu'on a vu
Pendant une course dans le monde ouvert, l'image s'arrête parfois 2 à 6 s, puis repart. Le gel n'arrive pas à chaque course : une sur sept ce soir sans le réglage, plus souvent l'après-midi.

Relevé le plus net : course `sans2`, le 26/12 vers 22 h 02, deux gels de 5,97 s et 1,85 s, en 640 × 360, réglage « élevé » (`--quality=2`), sans le lot 2 des bêtes. Fichiers gardés : `out/essaim/dir-technique/gel-course/courses/sans2.*`, journal d'étude `gel-course/ETAT.md`.

**Deuxième relevé, sans le réglage** (l'arbre était sur `f189c0a`, qui ne l'a pas), le 26/12, prise « ondes en jeu jeu2 » de `dir-monde` (1080p, « élevé », code des ondes en cours d'écriture) : 26 s d'arrêt à 23:52:03, puis 44 s à 23:53:01, les images sortant normalement entre les deux. Une suite de tests Rust tournait pendant les deux. Aucune erreur du pilote, 7,5 Go de mémoire vidéo libres. On ne sait pas encore si c'est le même arrêt. Journal : `out/essaim/dir-monde/ondes/jeu2.log`.

## Ce qui est prouvé (course `sans2`)
- Le temps passe dans le tri des objets à dessiner de Godot (`RendererSceneCull`, tâche « RenderCullInstances », répartie sur 16 fils). Le fil principal attend ces fils.
- Côté carte, l'image a été dessinée en 20 ms : elle n'est pas en retard.
- Le lot 2 des bêtes n'est pas nécessaire au gel.

## Ce qui ne l'est pas
- Pourquoi ce tri dure 6 s. Des fils ont été vus autour d'un verrou à attente active, mais un modèle sans fenêtre ne reproduit pas le gel (pire tri : 144 ms). Un processeur chargé par des compilations est une condition probable.
- Que les gels de l'après-midi viennent du même endroit.
- Réserve : pendant `sans2`, le sondeur suspendait le fil principal 20 fois par seconde.

## Le réglage posé
`rendering/limits/spatial_indexer/threaded_cull_minimum_instances=65536` dans `godot/project.godot` (1000 par défaut). Sous ce nombre d'objets, le tri se fait sur le seul fil principal. Cela écarte l'étape où `sans2` s'est arrêtée, pas forcément les autres. Lu une fois, au démarrage. Il ne change pas ce qui est dessiné. Coût relevé : de l'ordre de 0,5 ms de processeur par image, machine pas au calme. À remesurer au retour de Tom.

Deux courses sans gel avec ce réglage ne prouvent rien. **Si un gel revient**, noter l'heure et le réglage vidéo, et lancer `gel-course/guet.py` à côté d'une course : il relève l'état de chaque fil pendant le gel. S'il ne sert à rien, retirer la ligne.

## Piège de mesure
Un battement de 0,7 à 1,6 s toutes les 18,3 s venait du banc, pas du jeu : la lecture, chaque seconde, des compteurs de la carte (NVML et compteurs de Windows). Ne plus la lancer à côté du jeu.
