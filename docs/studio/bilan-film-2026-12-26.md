# Bilan du film de présentation (26/12/2026)

Demande de Tom à 17 h 10, film envoyé à 19 h 55 : 2 min 53, 32 plans tournés en 1080p « ultra » à 60 images/s sur la version `b23fbdf` (plus le shader des muscles `7af5f89`), musique composée pour le film avec les instruments du jeu, textes tous vérifiés dans le code. Fichiers : `out/studio/film/propagule-presentation-2026-12-26-effets*.mp4`. Plan et corrections : `out/studio/film/BRIEF.md`. Bilans détaillés des directions : `out/studio/film/bilan-dir-*.md`.

Tom a demandé ensuite de regarder « ce qui pourrait nous être utile dans le jeu plus tard, que ce soit les outils créés, des mesures, des avis ». Cette page y répond. Ce qui suit est provisoire (producteur) tant que Tom ne l'a pas corrigé.

## 1. Ce que le film a appris sur le jeu

Tourner oblige à regarder chaque chose de près, en mouvement, et à n'écrire que ce qui est vrai. Classé par ce qui gêne le plus un joueur.

| Rang | Manque | Vu où | À qui |
|---|---|---|---|
| 1 | **Les bêtes font encore « jouet »** : cuisses qui gonflent en boule en marche, têtes sans crâne ni joue lisibles, peaux lisses à la robe peinte, robe rayée du joueur en gros blocs | espèces 32, 45, 48, corps du joueur | `dir-creatures` (R6 pour les cuisses, R4 et D2 pour les têtes, R2 pour la peau) |
| 2 | **La créature se perd dans le décor** : à moitié cachée par l'herbe haute, minuscule dès que la caméra recule ; les petites espèces risquent d'être invisibles en jeu | premiers pas, lieux de troupeaux écartés | `dir-jeu` (caméra du joueur), `dir-monde` (hauteur de l'herbe) |
| 3 | **L'eau ne réagit pas** : aucune éclaboussure ni onde à l'entrée dans l'eau, reflet du corps déchiré en bandes, éclats blancs au pied des rives | plongée retirée du film, lac | `dir-monde`, `dir-jeu` |
| 4 | **Le ciel** : nuages immobiles, nuit sans lune ni étoiles, nuages blancs sur ciel sombre après le coucher, aucune météo dans le monde ouvert (ni pluie, ni neige, ni aurore) | tous les paysages | `dir-monde` |
| 5 | **Le son** : troupeaux sans bruit de pas (lot en cours, `d8cc3da`), niveaux très inégaux d'une scène à l'autre (25 dB d'écart), planète et vue satellite muettes, muscles et peau presque inaudibles à la construction | bande-son | `dir-son` |
| 6 | **L'écosystème simulé n'est pas branché** : `eco_sim` (populations, prédation, mutations, espèces nouvelles) existe, le jeu ne l'appelle pas ; les bêtes paisibles n'ont pas de vue | textes refusés | décision de Tom : c'est le cœur de la promesse « évolution » |
| 7 | **Règles du vol à trancher** : le souffle à zéro n'empêche pas de monter ; un même corps vole ou non selon ce que la cellule a mangé, sans que le joueur puisse le deviner | répétitions du plané | `dir-jeu` |
| 8 | **Détails d'image** : arbres lointains qui se changent en arbres proches entre 70 et 94 m, bords d'arbres striés devant le ciel, voile orange face au soleil à l'aube, plaques noires derrière les pieds, os du museau qui dépasse de la chair, verre des panneaux qui bascule du sombre au clair | paysages, banc des corps, choix du lieu | chaque direction |
| 9 | **Écran de chargement** à l'entrée du monde ouvert, durée jamais mesurée au calme ; rivières de la carte non dessinées | — | `dir-technique`, `dir-monde` |

Vu aussi, à `dir-technique` : le fil de fer du moteur (`debug_draw`) a fait planter le jeu dans le monde ouvert, avec trois vues à la fois (code 139, un seul essai, cause non cherchée).

Déjà gagné pour le jeu pendant le film : le shader des muscles (`7af5f89`), les niveaux de détail des bêtes (`b23fbdf`), la spec des pas des troupeaux.

## 2. Outils à garder

Un seul lot de rangement, mené par `dir-technique`, chaque direction fournissant ses fichiers. Rien n'entre dans le dépôt sans avoir été relu.

| Outil | Sert à | Où |
|---|---|---|
| File de fenêtre tenue par un programme (`deposer.sh`, `file.sh`, `tourner.sh`) : dépôt vérifié sans fenêtre, rangs, une prise par lancement, journal | toute campagne d'images ou de films ; remplace la coordination à la main du jeton | `scripts/film/` |
| Version figée à part, avec aiguillage | filmer ou mesurer sans bloquer le dépôt | avec la file |
| Caméra libre du monde ouvert (`monde.gd`) et caméra de suivi par clés (`jeu_pas.gd`, `jeu_vol.gd`), répétition à blanc sans fenêtre | bandes-annonces, et juger la caméra du joueur | `godot/tools/film/` |
| Sonde du relief, des lacs et des arbres sans ouvrir le jeu (`sonde.sh`), vérification d'un trajet de caméra | trouver un lieu en vingt secondes | `scripts/sonde/` |
| Planche de six ou douze images d'une prise (`planche.sh`) | a montré les défauts de cadrage que trois images cachaient | `scripts/` |
| Banc des corps : os, chair, peau, coupe en marche (`corps_construction.gd`, `corps_transparence.gd`), allures d'une espèce (`faune_allures.gd`) | la meilleure planche de contrôle d'un corps | banc de `dir-creatures` |
| Les 52 recettes réelles de la graine 1, avec leur fiche | jeu d'essai des lots de corps : une bête de planche ne se rencontre pas telle quelle en jeu | `dir-creatures` |
| Corps de référence « La Filante » (`corps_film.gd`) | essayer le monde ouvert sans refaire une partie | `godot/tools/` |
| Contrôle du son d'un film, rendu de musique hors jeu, partition du film | niveaux, crête, silences, décalage ; un thème possible pour le monde ouvert si Tom l'aime | `scripts/son/`, `docs/son/partitions/` |
| Montage (`monter.py`, `montage.json`) | un prochain film | `scripts/film/` |
| Lieux repérés de la graine 1 (forêt, prairie, désert, lac, couchant, taïga, envol) | points de vue nommés de `scripts/vue.sh` | `scripts/vue.sh` |

## 3. Chiffres vérifiés, réutilisables

- La forme d'un corps tient dans 947 octets (espèce 32 : 37 os, 39 448 triangles) ou 1 139 octets (La Filante : 51 os, 82 002 triangles), sans la robe. 41 à 52 espèces par monde.
- Aucun fichier audio dans le jeu : chaque son et chaque note est synthétisé ; la partition est écrite, le jeu choisit quoi jouer.
- Relief calculé depuis la graine ; arbres sans aucun modèle ; matières du sol, des écorces et des feuilles depuis des photos CC0. Même graine, même monde.
- Les troupeaux repèrent le joueur au bruit ; seules les chasseuses voient, à 40 m.
- Corps du film : 14,7 kg, marche 2,4 m/s, pointe 8,2 m/s, plané 13,7 à 15,9 m/s.
- Tournage : 50 s à 2 min 45 par prise ; ronde complète en 18 min ; film sonore : -15 LUFS, crête -1,8 dB.

## 4. Façons de travailler à retenir

- **Le film ne montre que le jeu**, à dire dès le premier message à un agent : un écorché posé à la main, un galop fabriqué, la pluie de l'ancienne rive ont été refusés. Chaque texte est vérifié dans le code par la direction qui en répond.
- **Une fenêtre, un programme** : la file a tenu 32 plans et leurs essais sans gel ni attente, là où la coordination à la main laissait la fenêtre vide.
- **Un essai en petite taille, un avis, puis la prise** : presque tous les défauts de cadrage ont été vus à l'essai.
- **Deux pièges de `--write-movie`** : il ignore `--resolution` (la taille se règle par `override.cfg`, fenêtre sans bordure, sinon 1061 pixels de haut), et une erreur de script ne ferme pas Godot : la file doit l'arrêter elle-même.
- **Juger en mouvement**, sur six à douze images, pas sur trois.

## 5. Ce qui reste dû

- Personne n'a écouté le film ; aucun plan n'est passé devant le `juge` ; aucune mesure d'images par seconde (le film se rend image par image et ne prouve pas la fluidité).
- Muscles : passage du `juge`, coût à mesurer, entrée dans la version jouable à la prochaine ronde.
- Extraits que Tom n'a pas écoutés : désert et bord de l'eau, musique du monde ouvert, pas des troupeaux.

## 6. Ordre proposé à la reprise

1. `dir-jeu` : collisions, puis boire avec les vasques ; images et `juge` du vol et des premiers pas ; caméra du joueur dans l'herbe haute.
2. `dir-creatures` : D1, puis R6 pour la cuisse en marche, R4 et D2 pour les têtes (espèces 32, 45, 48 comme cas d'essai), R7.
3. `dir-monde` : vasques, puis l'eau qui réagit (éclaboussure, reflet), puis le ciel (nuit, nuages).
4. `dir-son` : pas des troupeaux, niveaux d'une scène à l'autre, `--no-music` partout.
5. `dir-technique` : rangement des outils du film, ronde, puis les mesures et le lot 3 des bêtes.
