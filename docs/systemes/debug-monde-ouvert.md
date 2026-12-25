# Debug du monde ouvert

Outil pour essayer le monde ouvert à la main. Sans `--debug`, rien n'est chargé ni branché.

## Lancer

`MONDE-OUVERT-DEBUG.cmd` à la racine (ou `--world=open --debug`). Il prend la version jouable si elle porte déjà le debug, sinon l'arbre de travail ; `MONDE-OUVERT-DEBUG.cmd travail` force l'arbre de travail. Le pont Rust doit être à jour (`cargo build --release -p godot_bridge`, puis la DLL dans `godot/addons/propagule/bin`).

La sauvegarde du debug est à part (`user://partie-monde-debug.sav`).

## Raccourcis

| Touche | Effet |
|---|---|
| F1 | ouvrir ou fermer le menu (la souris est libérée ; le jeu continue) |
| Échap | fermer le menu |
| F2 | surimpression (position, biome, sol, pente, altitude, images par seconde, corps, masse) |
| F5 | la carte |
| F6 / Maj+F6 | espèce suivante / précédente, dans le filtre choisi |
| Espace (maintenu) | en l'air : battre des ailes ; dans l'eau : monter |
| Ctrl | se tapir ; en l'air : piquer ; dans l'eau : plonger |

## Carte

La planète à plat, aux teintes du satellite (`satellite/tints.gd`). Ma position (flèche rouge) et les dix lieux de naissance. Clic : y aller (à la surface si c'est de l'eau). Molette : zoom ; clic droit glissé : déplacer. Au survol : coordonnées, biome, altitude ; le type de sol n'est connu qu'à moins de 400 m, sur le sol chargé.

- « Aller au sol… » : cherche à moins de 500 m, puis à cinq lieux probables de la carte au plus ; un message le dit si rien n'est trouvé. Gravier, terre craquelée, cendre, neige et glace sont grisés : le monde ne les dessine pas encore.
- « Aller au biome… » : la case à terre la plus proche, loin des lisières si possible.

## Créature

Les espèces de la faune de la partie et les corps du jeu, avec masse, milieu et façons de se déplacer. Filtre terrestres / aquatiques / volantes. Taille de ×0,25 à ×4 : la recette est refaite en Rust (`CreatureBody.resized`), la masse et les allures en découlent. Une recette hors bornes à cette taille est refusée avec un message.

« Pilotage partiel : vol » : le vol se pilote avec Espace et Ctrl seulement, sans réglage fin. La liste n'a pas de nageur pur : les « aquatiques » sont les espèces du bord de l'eau ou plus rapides dans l'eau qu'à pied.
