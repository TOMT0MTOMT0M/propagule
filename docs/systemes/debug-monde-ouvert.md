# Debug du monde ouvert

Outil pour essayer le monde ouvert à la main. Sans `--debug`, rien n'est chargé ni branché.

## Lancer

`MONDE-OUVERT-DEBUG.cmd` à la racine (ou `--world=open --debug`). Il prend la version jouable si elle porte déjà le debug, sinon l'arbre de travail ; `MONDE-OUVERT-DEBUG.cmd travail` force l'arbre de travail. Le pont Rust doit être à jour (`cargo build --release -p godot_bridge`, puis la DLL dans `godot/addons/propagule/bin`).

La sauvegarde du debug est à part (`user://partie-monde-debug.sav`). Ce n'est pas une partie de joueur : elle n'est ni reprise d'une version à l'autre, ni gardée à côté quand elle ne se lit plus.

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
- Le dessin : `godot/world/debug/debug_map.gdshader` (teintes des biomes, ombrage du relief, mer, lacs, rivières), posé par `debug_map.gd`. `view_from` et `view_size` : la part de la carte montrée. La taille de la carte (1344 × 672) est écrite dans les deux fichiers : changer les deux.

## Créature

Les espèces de la faune de la partie, par leur nom ([la règle](especes-du-monde.md#le-nom-dune-espèce) ; leur numéro est dans le détail), et les corps du jeu, avec masse, milieu et façons de se déplacer. Filtre terrestres / aquatiques / volantes. Taille de ×0,25 à ×4 : la recette est refaite en Rust (`CreatureBody.resized`), la masse et les allures en découlent. Une recette hors bornes à cette taille est refusée avec un message.

Vol et plongée se pilotent comme en jeu ([vivre-dans-le-monde.md](vivre-dans-le-monde.md), « Voler et plonger »). La liste n'a pas de nageur pur : les « aquatiques » sont les espèces du bord de l'eau ou plus rapides dans l'eau qu'à pied.

## Autres commandes

| Touche | Effet |
|---|---|
| F3 | Vol libre sans collision : ZQSD/WASD, Espace monte, Ctrl descend, Maj accélère. F3 de nouveau : la créature se pose sous l'œil (le sol se charge). |
| F9 | Heure ×10, puis retour à la vitesse précédente. |
| F12 | Capture dans `out/captures/capture-AAAAMMJJ-HHMMSS.png` (dossier donné par `--captures=`, sinon à côté du projet). |

## Onglet Monde

- Heure du jour, de 0 (le matin) à 3 (l'aube suivante) : 1 est le crépuscule, 2 la nuit. Le curseur règle la vraie horloge de la vie (`WildSim.force_hour`) : lumière, froid, sommeil et bêtes suivent.
- Vitesse : arrêtée, ×1 (un jour en dix minutes, comme en jeu), ×10, ×60. Accélérer n'avance que l'heure : la faim et la soif gardent leur rythme.
- Graine : charger une graine saisie ou au hasard (la scène se recharge, environ 30 s).
- Lieux : revenir au lieu de naissance, retenir une place et y revenir, copier `--seed=… --at=x,y` pour signaler un défaut.

## Onglet Joueur

- « Invulnérable et sans besoins » : faim, soif et chaleur restent pleines ; ni coup, ni chute, ni maladie. Se perd au rechargement.
- « Remettre les besoins à plein » : soigne tout, une fois. Sans effet sur un mort : E pour se relever.
- Changer de corps garde la même vie ; allures, chute supportée et bouche sont celles du nouveau corps.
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

Preuve automatique : `-- --world=open --debug --debug-shots=<dossier>` (ajouter `--debug-keys` pour les vraies touches et la souris, `DEBUG KEYS: PASS` ; `--debug-flight` pour l'essai de vol, `--debug-seed` pour le changement de graine).

## Limites

- Gravier, terre craquelée, cendre, neige et glace ne sont pas dessinés : « Aller au sol… » n'y mène pas (`NOT_DRAWN`, `debug_map.gd`).
- Pas de nageur pur dans la liste des créatures ; les corps du jeu ne se font pas apparaître dans l'onglet Faune.
- Régler ou accélérer l'heure n'avance que l'heure : la faim et la soif gardent leur rythme.
- « Invulnérable » se perd au rechargement ; à grande vitesse, les obstacles peuvent être traversés.
- Masquer un élément ne change que l'image, jamais la règle.
