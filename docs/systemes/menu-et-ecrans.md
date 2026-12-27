# Menu et écrans

État au 22/12/2026, non commité. Décision 49, lot 2 de [dir-jeu.md](../studio/dir-jeu.md). Style : [ecran-style-membrane.md](ecran-style-membrane.md).

## Ce que ça fait

- **Menu** (`game/main_menu.gd`) : Continuer (s'il y a une partie), Nouvelle lignée, le monde ouvert sans lignée, Strate, Options, Crédits, Quitter, Ancienne rive (si une lignée est sortie de l'eau).
- **Crédits** (`ui/credits_menu.gd`) : licence GPL v3 en tête, emprunts, texte de la licence de Godot (`Engine.get_license_text()`). Molette, flèches, Page haut et bas, stick gauche ou droit, croix. « Retour », Échap, B ou Start ramènent au menu.
- La liste est une **copie** de `THIRD_PARTY.md`, qui est hors de `res://` et manquerait à un jeu exporté. Toute ligne ajoutée là-bas s'ajoute à `SECTIONS`.
- **Première ouverture** (`game/first_run.gd`) : ni fichier de partie, ni lignée dans `memory.cfg`. L'ouverture démarre sans menu, avec la première lignée (La Filante), l'allure Vive et le premier lieu (Basses rues). Ensuite, le menu. Décision 84.
- **Allure** (`game/lineage_pick.gd`) : après « Choisir » ou « Recommencer » : Calme, Vive, Rude. Elle est gardée dans la partie (`temper` : 0, 1, 2) et passée à la rive (`ShoreSim` et `DealSim`). « Reprendre » garde l'allure de la partie ; une partie ancienne est Vive. Elle ne change rien à la phase cellule.
- **Pour cent** : mesures des lignées (part de la meilleure des trois ; « Autonomie » est la réserve rapportée à l'entretien), ébauches, Kyste, choix du petit (les valeurs brutes en m/s et en secondes sont retirées).

## Lisibilité (22/12, après jugement)

- **Bilan** : le classement montre chaque lignée en part de la meilleure, avec une barre. Les décomptes d'actes restent des nombres (décision 83).
- **Onglets** (Image, Commandes, Touches) : l'onglet ouvert se remplit d'ambre (`Colony.mark_tab`), les autres restent pleins.
- **Strate** : plus d'onglets, la carotte est le seul sélecteur (clic sur une couche, LB et RB, Page haut et bas). Elle ne montre les dépôts que de la couche ouverte ; seule la ligne sous le focus dit comment l'obtenir. La cellule de la lignée est dessinée vivante avec ses parures (`show_cell`, appelée par `game/progress/progress.gd`) ; sans monde de cellule (la rive), le médaillon reste.
- **Aides de commandes** : `ui/key_hints.gd` (Kyste, Strate).
- **Options** : chaque curseur dit sa valeur en pour cent.
- **Texte** : `Detail` à 22, `Small` à 21 (20 et 18 avant).

## Essayer

- Parcours des écrans, une capture chacun et la liste des boutons sans effet : `godot --path godot --windowed --resolution 1920x1080 res://ui/screens_tour.tscn -- --out=<dossier>`.
- Détourner `APPDATA` vers un dossier d'essai avant de lancer : la sauvegarde réelle n'est pas touchée, et un dossier neuf rejoue la première ouverture.
- `--autoplay` et `--save=` gardent le menu. `--temper=0|1|2` règle l'allure du pilote.

## Limites

- Manette et molette non essayées à la main ; le défilement est vérifié par action simulée.
- Une partie commencée puis quittée pendant l'ouverture n'a pas de sauvegarde : le menu s'affiche, sans « Continuer ».
- `snapshot()` de la rive ne garde pas `temper` : c'est `game.gd` qui l'ajoute à l'écriture.
- Les textes de licence sont dans `godot/THIRD_PARTY_NOTICES.txt`, livré avec le jeu, pas affiché par l'écran ; Godot n'emporte pas les `.txt` à l'export sans un filtre (`docs/a-auditer.md`).
- Après la sortie de l'eau, dans la même séance, `_store` (`game.gd`) écrit encore la cellule : `_world` n'est pas libéré. La nuit sur la rive n'est donc pas sauvegardée avant une reprise. Antérieur à ce lot, à corriger.
- Jugement du 22/12 (second passage) : **non satisfait** ; ses deux points graves (Strate en double, petit texte) sont corrigés, sans nouveau passage du juge.
- Restent : la phrase des lignées à aligner à l'œil après tout changement de texte ; rappel LB et RB absent près des onglets d'Image, Commandes et Touches ; « Symétrie » et « Rétablir » sans touche dans l'aide du Kyste ; interrupteurs sans « Oui / Non » ; « Reposer » désactivé très pâle ; le Kyste n'a été capturé qu'à +0 % ; « 100 % = la meilleure des trois » n'est pas dit sur les lignées ; fiche du globe en verre presque nu (`globe/`).
- Le texte agrandi n'a pas été revu hors de ces écrans (HUD, rive, Trame).

## Où naître : la graine et le globe

- La graine d'une partie neuve est tirée **avant** le globe (`_choose_site`, `game/game.gd`), puis sert à la planète que l'on fait tourner, à la mare et à toute la suite. `--seed=` l'impose.
- Le jeu pose `world_seed` sur la scène du globe et garde le voile jusqu'à `planet_ready`. Sans ces noms, l'ancien globe s'ouvre comme avant.
- Le globe montre la planète générée (`9fdb0f5`, `dir-technique`), avec les textes de la décision 126. **Reste** : l'ouverture qui suit vise encore les coordonnées de la vraie Terre (`lon`, `lat` de `sites.gd`), et son texte dit « La Terre ».
- Preuve : la graine jouée est celle tirée avant le globe, avec et sans `--seed=`. Du menu à la naissance avec affichage (25/12, `tour.sh --start=menu`, PARTIAL sans erreur) : planète prête en 10,4 s derrière le voile. Pas essayé : l'échec du calcul ou plus de 90 s.

## Entrer dans le monde ouvert

- « Monde ouvert » : le globe, un des dix lieux, puis le monde continu à cet endroit (`game/open_door.gd`). Le jeu entier laisse sa place au monde ; un rideau couvre l'attente, environ 40 à 55 s sur la machine de Tom.
- « Reprendre le monde ouvert » : visible s'il y a une vie en cours. Une vie neuve copie l'ancienne à côté (`partie-monde.sav.ancienne`, puis `-2`, `-3`…) à sa première écriture.
- Dans le monde : la souris est prise à l'ouverture ; Échap rend la souris, Échap encore revient au menu. La partie se garde en sortant.
- `MONDE-OUVERT.cmd`, à la racine, y va droit, sans menu ni choix du lieu ; Échap n'y ramène pas au menu.
- « Monde ouvert » et « Reprendre le monde ouvert » sont une vie à part, sans lignée, avec le corps d'essai.
- **Les lignées y vont aussi** : « Nouvelle lignée » passe par le globe, la cellule, l'Étiage et La Trame, puis le monde ouvert ; « Continuer » y ramène. Une vie par lignée : [vivre-dans-le-monde.md](vivre-dans-le-monde.md), « Une vie par lignée ».
- « Ancienne rive : La Filante » : petite entrée en bas, visible si une lignée est sortie de l'eau (décision 150) ; elle nomme la sienne, qui peut ne pas être celle de « Continuer ». Elle partira quand le monde ouvert aura repris ce que la rive a de plus.
- Le menu dit où en est la lignée : « Cellule, palier IV », « Sur la rive, jour 2 », « Monde ouvert, jour 3 ».
- Limites : le choix de l'allure parle encore de la rive (`lineage_pick.gd`), deux conseils du rideau aussi (`loading_veil.gd`).
