# Optimisations rapides : cellule, interface, son, chargements

Lecture du code seule, aucune mesure : les gains sont estimés, et les numéros de ligne peuvent bouger (code modifié en parallèle). Chemins relatifs à `godot/`.

Déjà en place : sons et musique calculés dans des fils et mis en cache dans `user://`, cellules et grains en `MultiMesh`, une seule copie d'écran par `CanvasLayer` pour le verre, cellule libérée avant la rive (`game/game.gd`, `_clear_age`).

| # | Quoi | Où | Changement | Gain et raison | Effort | Risque |
|---|------|----|-----------|----------------|--------|--------|
| 1 | Sortie de l'eau : la cuvette de l'Étiage est calculée d'un bloc en GDScript | `game/ebb.gd:80`, `:132` | Calculer l'image et `_ground` une seule fois (graines fixes) dans un `WorkerThreadPool.add_task` lancé quand la phase est finie, puis gardés en `static`. | Fort : 480 x 270 = 129 600 tours avec bruit et rochers sur le fil principal, au clic du joueur. | 20 min | Faible |
| 2 | Ouverture chargée d'un bloc | `game/game.gd:401`, `opening/opening_proof.gd:100`, `:183` | Demander `ResourceLoader.load_threaded_request` pour la scène d'ouverture, les quatre `opening/data/*.res`, `game_world.tscn` et `world.gdshader` dès l'affichage du globe, puis les prendre avec `load_threaded_get`. | Fort : environ 5,5 Mo de données, la scène cellule et les shaders sont chargés après le choix du site, image figée sur le noir. | 30 min | Faible ; l'instanciation reste sur le fil principal |
| 3 | Globe chargé d'un bloc | `globe/globe_proof.gd:140-142` | Lancer le chargement en fil des quatre cartes à l'ouverture du choix de lignée (`game/game.gd:230`). | Fort : `height.res` pèse 12 Mo, les autres cartes 2 Mo, tout est lu au clic. | 15 min | Faible |
| 4 | Mipmaps du relief recalculés à chaque visite du globe | `globe/globe_proof.gd:142`, `globe/tools/pack_globe.gd` | Les calculer dans `pack_globe.gd` et les enregistrer dans `height.res` (ou le faire dans un fil avec le n° 3). | Moyen : image 5400 x 2700 traitée sur le fil principal. | 10 min | Fichier du dépôt plus lourd d'un tiers environ avant compression |
| 5 | Banques de sons relues à chaque retour au jeu ou au menu | `audio/sound_director.gd:66`, `:115` | Rendre `_bank` `static` et ne la démarrer qu'une fois. | Moyen : `_clear_age` détruit le directeur, qui relit ensuite environ 19 Mo de WAV ; au premier lancement, sa sortie attend aussi les rendus en cours. | 15 min | Faible ; `cancel` à réserver à la fermeture |
| 6 | Cellule encore dessinée sous l'Étiage | `game/game.gd:697-712` | Après le fondu d'entrée (0,9 s), cacher `_world` et le `CanvasLayer` de la loupe (`hide()` sur le monde ne le cache pas). | Moyen : cellules, grains, loupe et copie d'écran restent rendus sous un écran plein. | 15 min | Vérifier que `make_preview` reste affiché |
| 7 | Scripts et décor de la rive chargés à la fin de l'Étiage | `game/game.gd:736` | Appeler `load_threaded_request` sur `shore_stage.gd` au début de `_leave_water` (ou dès le bilan). | Moyen : le joueur passe là plusieurs secondes pendant lesquelles rien n'est préparé. | 15 min | Faible |
| 8 | Premier passage sur un site : extraction des rochers bloquante | `landscape/remains.gd:115` | Attendre avec `while not is_group_task_completed(task): await ...process_frame` avant `wait_for_group_task_completion`. | Moyen (premier lancement) : l'image se fige pendant le calcul. | 20 min | Moyen : toute la chaîne `build` doit accepter l'`await` |
| 9 | Premier lancement : sons de l'ouverture demandés au dernier moment | `audio/ambience/opening_soundtrack.gd`, `audio/ambience/ambience_bank.gd` | Calculer ces couches en cache dès le menu, pendant que la musique se prépare. | Moyen (premier lancement) : sinon les couches arrivent en retard, en concurrence avec la musique pour les fils. | 20 min | Faible |
| 10 | Contour d'une nouvelle cellule lissé en GDScript en pleine partie | `scripts/recipe_atlas.gd:63` | Calculer d'avance les 11 poids `exp` et écrire la ligne en une fois (tableau d'octets) au lieu de 256 `set_pixel`. | Faible à moyen : à-coup à chaque recette inconnue (2 816 `exp`). | 15 min | Faible |
| 11 | Texture de déformation envoyée en entier à chaque image | `scripts/cell_proof.gd:63`, `:822` | Ramener `DEFORM_ROWS` de 256 à 96. | Faible : environ 45 Ko remplis, convertis et envoyés par image, pour quelques dizaines de cellules. | 5 min | Au-delà de 96 cellules, plus de déformation |
| 12 | État du joueur construit deux fois par image | `scripts/cell_proof.gd:410`, `game/game_world.gd:80` | Lire `player()` une fois après `tick` et le passer à `_update_view`. | Faible : un dictionnaire de 18 clés en double. | 10 min | Faible |
| 13 | Nourriture : graine et taille calculées deux fois par image | `scripts/cell_proof.gd:559` | Dans `_draw_dusk`, sortir tout de suite pour la nourriture hors zone sombre avant de calculer sa taille. | Faible : boucle sur tous les grains visibles. | 10 min | Faible |

## À ne pas faire maintenant

- Réécrire la synthèse sonore ou le verre : les caches, les fils et la copie d'écran unique sont déjà là.
- Toucher au pas de la simulation Rust ou au format du pont : 60 pas/s bornés à 10 par appel, rien à la lecture ne le justifie sans mesure.
- Écran de chargement animé ou préchauffage général des shaders : d'abord les n° 1 à 3, puis mesurer ce qui reste figé.
