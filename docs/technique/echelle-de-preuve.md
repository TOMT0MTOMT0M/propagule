# L'échelle de preuve : la preuve la moins chère qui suffit

Demande de Tom (23/12, 1 h 45) : aller plus vite, utiliser moins la carte graphique, mener plus de tâches de front, « comme au début avec notre espace test ». Constat de la nuit : on prouvait tout avec l'outil le plus cher (le jeu entier, en pleine qualité, du menu à l'aube), à plusieurs en même temps.

Règle : **pour chaque lot, on monte l'échelle seulement jusqu'au barreau qui répond à la question posée.** Un barreau plus haut ne remplace pas un barreau plus bas : il coûte plus cher et dit autre chose.

## Les barreaux

| N° | Question posée | Outil | Fenêtre | Durée visée | Combien à la fois |
|---|---|---|---|---|---|
| 0 | Les règles sont-elles justes ? | `cargo test` sur la crate touchée | aucune | secondes | sans limite |
| 1 | Le script se charge-t-il, sans erreur d'analyse ? | Godot sans affichage, vérification seule | aucune | secondes | sans limite |
| 2 | Le jeu tourne-t-il sans erreur sur le chemin touché ? | Parcours **sans affichage**, temps accéléré, départ direct à l'étape touchée | aucune | moins d'une minute | sans limite |
| 3 | Les shaders et matériaux se compilent-ils, rien ne casse à l'affichage ? | Profil « preuve » : tous les systèmes actifs, quantités minimales, fenêtre de 480 x 270 | minuscule | une à deux minutes | trois ou quatre |
| 4 | Ce que j'ai fait est-il beau, seul ? | **Banc d'essai du métier** : une scène isolée, pas le jeu | petite ou moyenne | secondes | sans limite raisonnable |
| 5 | Est-ce beau dans le jeu ? | **Point de vue nommé** : le jeu se place à un endroit, une heure et une météo fixés, prend une image en pleine qualité, ferme | 1080p, « élevé » | vingt à trente secondes | deux au plus (jeton) |
| 6 | Tout tient-il ensemble, du menu à l'aube ? | Parcours complet | minuscule pour le verdict ; 1080p seulement aux points d'étape, pour les images montrées à Tom | dix minutes | un seul, `dir-technique`, à sa ronde |
| 7 | Combien d'images par seconde ? | Banc de mesure | 1080p, seul sur la machine | dix minutes | un seul, aux points d'étape |

## Quel barreau pour quel lot

| Lot | Barreaux |
|---|---|
| Règle de jeu en Rust | 0, puis 2 |
| Script de jeu, sauvegarde, logique de l'éditeur | 1, 2 |
| Shader, matériau, semis, paysage | 1, 3, 4 (banc du paysage), 5 pour la paire avant/après |
| Corps, squelette, allure, animation | 0 ou 1, 4 (banc des créatures : plateau tournant, film court), 5 si le geste dépend du terrain |
| Interface | 1, 4 (scène d'interface seule) |
| Son | 1, rendu hors ligne chiffré (aucune fenêtre) |
| Petit objet du monde | 4 (`godot/props/_preview.gd`) |
| Optimisation à image identique | 3, 5 (paire aux mêmes points de vue), 7 seulement au point d'étape |

## Ce que le profil « preuve » doit garder

Il ne coupe **aucun système** : l'herbe, les ombres, la faune, l'eau, la météo tournent tous, pour que leurs chemins de code soient exécutés (le lot d'herbe fautif du 22 décembre aurait dû être arrêté ici). Il réduit seulement les quantités : résolution, portée d'affichage, densité, taille des cartes d'ombre, anticrénelage. Ce profil n'existe que pour les preuves : il n'apparaît pas dans les options du jeu et ne sert jamais à juger une image ni à mesurer.

## Ce qui fausse, et ce qui ne fausse pas

- Sans affichage ou en petit, les règles, les étapes et les erreurs de script sont les mêmes : la preuve fonctionnelle reste valable. À confirmer une fois par un essai comparé (mêmes étapes, même verdict).
- Sans affichage, **aucune erreur de shader n'apparaît** : le barreau 2 ne dispense pas du barreau 3 pour un lot de rendu.
- En petit ou en basse qualité, **on ne juge pas une image** : les défauts qu'on cherche disparaissent. Le jugement se fait aux barreaux 4 et 5.
- Une mesure prise pendant que d'autres fenêtres tournent ne vaut rien : barreau 7 seul.

## Les accélérateurs communs

- Départ direct à l'étape touchée (`--start=`), sans menu ni introduction.
- Temps accéléré quand on ne regarde pas l'image (`--haste`, pas fixe).
- Dossier de sauvegarde et de réglages propre à chaque lancement.
- Points de vue nommés, partagés par toutes les directions : la même liste sert aux paires avant/après et aux images montrées à Tom.
- Jeton pour les fenêtres lourdes (barreaux 5 à 7) ; les fenêtres légères n'attendent personne.

## À construire (`dir-technique`, par ordre de gain)

1. Barreau 2 : vérifier que le jeu tourne sans affichage avec le pilote automatique ; l'intégrer à `verify-commit.sh` à la place du passage affiché par la rive quand le lot ne touche pas au rendu.
2. Barreau 3 : le profil « preuve » et la fenêtre de 480 x 270, par défaut dans `verify-commit.sh` pour les lots de rendu et dans `tour.sh` pour le verdict.
3. Barreau 5 : la commande des points de vue nommés (lieu, heure, météo, graine), une image par appel.
4. Le jeton des fenêtres lourdes.
5. Une ligne par barreau dans `docs/technique/verifier-et-lancer.md`, avec la durée mesurée une fois.

Les bancs du barreau 4 existent en partie (`landscape_proof.tscn`, banc des créatures, `_preview.gd`, rendus sonores hors ligne) : chaque direction complète le sien si un de ses lots n'a pas de banc.
