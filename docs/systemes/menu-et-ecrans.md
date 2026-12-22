# Menu et écrans

État au 22/12/2026, non commité. Décision 49, lot 2 de [dir-jeu.md](../studio/dir-jeu.md). Style : [ecran-style-membrane.md](ecran-style-membrane.md).

## Ce que ça fait

- **Menu** (`game/main_menu.gd`) : Continuer (s'il y a une partie), Nouvelle lignée, Strate, Options, Crédits, Quitter.
- **Crédits** (`ui/credits_menu.gd`) : licence GPL v3 en tête, emprunts, texte de la licence de Godot (`Engine.get_license_text()`). Molette, flèches, Page haut et bas, stick gauche ou droit, croix. « Retour », Échap, B ou Start ramènent au menu.
- La liste est une **copie** de `THIRD_PARTY.md`, qui est hors de `res://` et manquerait à un jeu exporté. Toute ligne ajoutée là-bas s'ajoute à `SECTIONS`.
- **Première ouverture** (`game/first_run.gd`) : ni fichier de partie, ni lignée dans `memory.cfg`. L'ouverture démarre sans menu, avec la première lignée (La Filante), l'allure Vive et le premier lieu (Basses rues). Ensuite, le menu. Choix provisoire, à reporter dans `decisions.md`.
- **Allure** (`game/lineage_pick.gd`) : après « Choisir » ou « Recommencer » : Calme, Vive, Rude. Elle est gardée dans la partie (`temper` : 0, 1, 2) et passée à la rive (`ShoreSim` et `DealSim`). « Reprendre » garde l'allure de la partie ; une partie ancienne est Vive. Elle ne change rien à la phase cellule.
- **Pour cent** : mesures des lignées (part de la meilleure des trois ; « Autonomie » est la réserve rapportée à l'entretien), ébauches, Kyste, choix du petit (les valeurs brutes en m/s et en secondes sont retirées).

## Essayer

- Parcours des écrans, une capture chacun et la liste des boutons sans effet : `godot --path godot --windowed --resolution 1920x1080 res://ui/screens_tour.tscn -- --out=<dossier>`.
- Détourner `APPDATA` vers un dossier d'essai avant de lancer : la sauvegarde réelle n'est pas touchée, et un dossier neuf rejoue la première ouverture.
- `--autoplay` et `--save=` gardent le menu. `--temper=0|1|2` règle l'allure du pilote.

## Limites

- Manette et molette non essayées à la main ; le défilement est vérifié par action simulée.
- Une partie commencée puis quittée pendant l'ouverture n'a pas de sauvegarde : le menu s'affiche, sans « Continuer ».
- `snapshot()` de la rive ne garde pas `temper` : c'est `game.gd` qui l'ajoute à l'écriture.
- `THIRD_PARTY.md` ne liste ni Godot ni godot-rust (les crédits les citent).
- Après la sortie de l'eau, dans la même séance, `_store` (`game.gd`) écrit encore la cellule : `_world` n'est pas libéré. La nuit sur la rive n'est donc pas sauvegardée avant une reprise. Antérieur à ce lot, à corriger.
- Restent du jugement des écrans (22/12) : onglets inactifs pâles, aide du Kyste en texte, curseurs d'Options sans pourcentage, Strate encore chargée (disque à la place de la cellule), fiche du globe en verre presque nu (`globe/`).
