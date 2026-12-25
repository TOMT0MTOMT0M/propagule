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

## Autres commandes

| Touche | Effet |
|---|---|
| F3 | Vol libre sans collision : ZQSD/WASD, Espace monte, Ctrl descend, Maj accélère. F3 de nouveau : la créature se pose sous l'œil (le sol se charge). |
| F9 | Heure ×10, puis retour à la vitesse précédente. |
| F12 | Capture dans `out/captures/capture-AAAAMMJJ-HHMMSS.png` (dossier donné par `--captures=`, sinon à côté du projet). |

## Onglet Monde

- Heure du jour 0 à 24 h et vitesse (arrêtée, ×1, ×10, ×60 ; ×1 = une minute de jeu par seconde). **Éclairage seulement** : le monde ouvert n'a pas d'horloge, rien d'autre ne change (faune, survie). La formule du soleil est une approximation du debug, pas une règle du jeu. « Garder la lumière de départ » revient à l'éclairage normal.
- Graine : charger une graine saisie ou au hasard (la scène se recharge, environ 30 s).
- Lieux : revenir au lieu de naissance, retenir une place et y revenir, copier `--seed=… --at=x,y` pour signaler un défaut.

## Onglet Joueur

- **Grisé « à brancher »** : invulnérable/sans besoins, et remise des besoins à plein. La survie n'est pas branchée dans le monde ouvert (les coups des bêtes ne coûtent rien).
- Vitesse ×1 à ×10 : du chemin ajouté après le pas du corps ; elle ne change pas les règles de déplacement (animation inchangée, les obstacles peuvent être traversés à forte vitesse).
- Vol libre (case ou F3).

## Onglet Faune

- Faire apparaître 1 à 8 bêtes d'une espèce de la faune devant la caméra (`HerdSim.summon`, ajouté au cœur Rust). La peau peut prendre quelques secondes. Pendant 40 s, les bêtes peuvent apparaître à la vue du joueur, contrairement au jeu normal. Les corps du jeu (Dalle, Éventail, etc.) ne sont pas des espèces : ils ne sont pas dans cette liste.
- Retirer toutes les bêtes (décocher : elles reviennent), figer les bêtes.

## Onglet Affichage

Herbe, arbres, sous-bois, eau, empreintes, qualité 1 à 3 (3 = ultra), capture. Masquer n'est que de l'affichage : les troncs arrêtent toujours le corps et l'eau se nage toujours.

## Onglet Aide

La liste des raccourcis.

## Mise en route

La DLL n'est pas suivie par git : après fusion, refaire `cargo build --release -p godot_bridge` et copier la DLL dans `godot/addons/propagule/bin/` (ou faire la ronde qui fige la version jouable).

Preuve automatique : `-- --world=open --debug --debug-shots=<dossier>` (ajouter `--debug-flight` pour l'essai de vol, `--debug-seed` pour le changement de graine).
