# L'échelle de preuve : la preuve la moins chère qui suffit

> **Depuis le 1er janvier 2027 (décision 349), un jet ne monte plus cette échelle.** Son essai tient en trois contrôles : Godot lit tout (barreau 1), le monde s'ouvre (barreau 3), une capture est regardée (barreaux 4 ou 5). Pour du Rust : les tests de la seule crate touchée (barreau 0). Mode d'emploi : `/verify`. Le barreau 6 (la ronde) tourne une fois par jour, la nuit ; le barreau 7 (mesure) seulement si Tom le demande. Cette page reste la référence des outils : ce que chacun montre, ce qu'il ne montre pas, ses durées.

Demande de Tom (23/12, 1 h 45) : aller plus vite, utiliser moins la carte graphique, mener plus de tâches de front, « comme au début avec notre espace test ». Constat de la nuit : on prouvait tout avec l'outil le plus cher (le jeu entier, en pleine qualité, du menu à l'aube), à plusieurs en même temps.

Règle : **pour chaque lot, on monte l'échelle seulement jusqu'au barreau qui répond à la question posée.** Un barreau plus haut ne remplace pas un barreau plus bas : il coûte plus cher et dit autre chose.

## Les barreaux

| N° | Question posée | Outil | Fenêtre | Durée visée | Combien à la fois |
|---|---|---|---|---|---|
| 0 | Les règles sont-elles justes ? | `bash scripts/rust.sh test -p <crate>` | aucune | secondes, plus la compilation | deux sur la machine (charte, « La machine ») |
| 1 | Le script se charge-t-il, sans erreur d'analyse ? | Godot sans affichage, vérification seule | aucune | secondes | compte comme un passage Rust |
| 2 | Le jeu tourne-t-il sans erreur sur le chemin touché ? | Parcours **sans affichage**, temps accéléré, départ direct à l'étape touchée | aucune | moins d'une minute | compte comme un passage Rust |
| 3 | Les shaders et matériaux se compilent-ils, rien ne casse à l'affichage ? | Profil « preuve » : tous les systèmes actifs, quantités minimales, fenêtre de 480 x 270 | minuscule | une à deux minutes | trois |
| 4 | Ce que j'ai fait est-il beau, seul ? | **Banc d'essai du métier** : une scène isolée, pas le jeu | petite ou moyenne | secondes | sans limite raisonnable |
| 5 | Est-ce beau dans le jeu ? | **Point de vue nommé** : le jeu se place à un endroit, une heure et une météo fixés, prend une image en pleine qualité, ferme | 1080p, « élevé » | vingt à trente secondes | une seule fenêtre lourde à la fois (décision 156), si 3 Go de mémoire vidéo sont libres ; deux dans le monde ouvert |
| 6 | Tout tient-il ensemble, du menu à l'aube ? | Parcours complet | minuscule pour le verdict ; 1080p seulement aux points d'étape, pour les images montrées à Tom | dix minutes | un seul, `dir-technique`, à sa ronde |
| 7 | Combien d'images par seconde ? | Banc de mesure | 1080p, seul sur la machine | dix minutes | un seul, aux points d'étape |

## Où se prend une preuve : le monde ouvert (décision 291, 31/12/2026)

Toute mesure, toute preuve et toute image d'un lot se prend dans le monde ouvert. La rive n'est plus qu'une réserve de pièces à y intégrer : ses outils (`shore-check.sh`, `vue.sh`, `planche-textures.sh`, `perf-bench.sh` sans `PERF_SCENE`, `tour.sh --start=creature`) restent, mais ne prouvent plus un lot.

| Barreau | Dans le monde ouvert | Rend |
|---|---|---|
| 3 | `bash scripts/world-check.sh [secondes]` | `WORLD-CHECK: PASS` ou `FAIL` |
| 5 | `bash scripts/vue-monde.sh <plaine, toundra, prairie ou foret>[-sol ou -haut] <sortie.png> [--hour= --weather= --quality= --cap=]` ; le vent est au même instant d'un lancement à l'autre, donc avant et après se comparent | `VUE-MONDE: PASS <image>` ou `FAIL` |
| 6 | la ronde (`dir-technique`) | une ligne dans `out/studio/rondes.log` |
| 7 | `bash scripts/perf-open.sh` (`dir-technique`), protocole dans [perf.md](../studio/perf.md) | `PERF-OPEN: CLEAN` ou `DIRTY` |

**Non couvert par un parcours automatique** : boire, manger, creuser, la chasse et la charge de la chasseuse, le gîte, l'aube et la portée. Seul le parcours de l'ancienne rive les jouait. La ronde passe désormais avec `RONDE_RIVE=0` : elle ne dit rien de ces gestes. Un lot qui les touche le dit en clair à son tableau, « non prouvé en jeu ». Un parcours du monde ouvert qui les jouerait serait un outil neuf, à décider par Tom.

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

## Échecs dus à la seule charge de la machine : liste fermée

Quand plusieurs suites tournent ensemble, deux tests qui attendent en temps réel (quinze secondes au plus) risquent d'échouer sans que le code soit en cause. Déduit de leur code le 26/12, aucun échec de ce genre n'a encore été relevé : `udp_two_clients_converge_with_150ms_and_2_percent_loss` (« clients did not converge ») et `udp_twelve_bots_stay_in_sync_within_budget` (`play_then_settle` rend `None`), tous deux dans `crates/server/tests/net.rs`.

Tolérance, pour ces deux tests et ces deux erreurs exactes seulement : on rejoue le test **seul, trois fois**. Trois réussites : PASS, et le compte rendu le dit (test, erreur, trois rejeux). Un seul échec : FAIL. Tout autre test, ou une autre erreur, est un vrai échec. On n'ajoute un test ici qu'avec la preuve d'un tel échec, et l'accord du producteur. On ne retire ni n'assouplit jamais un test pour passer.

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

## État de la construction (`dir-technique`, 23/12, vers 2 h 10)

| Barreau | État | Commande | Durée mesurée |
|---|---|---|---|
| 2, sans affichage | **Fait, avec une limite.** Le jeu tourne sans affichage du menu jusqu'à la porte du monde ouvert (menu, globe, ouverture, cellule, Trame) ; avec `--start=creature`, jusqu'à celle de la rive. **La rive ne tourne pas sans affichage** : son terrain est cuit sur la carte graphique (`LANDSCAPE: no compute device`), le chargement s'arrête là. Seule erreur propre à ce mode, ignorée : « Not supported by this display server » (nom des touches du clavier). | `bash scripts/headless-check.sh` ; intégré à `verify-commit.sh`, toujours | **100 à 110 s** en tout dans quatre passages (`77e2deb` 102 s, `c2e8c28` 110 s, `e1124f4` 100 s ; premier essai à la main : 84 s de jeu). L'objectif « moins d'une minute » n'est pas tenu |
| 3, petite fenêtre et profil « preuve » | **Fait.** Fenêtre de 480×270 (`shore-check.sh`, `tour.sh`), sauvegarde à part. Profil « preuve » dans `shore-check.sh` : tous les systèmes actifs (ombres, herbe et ses ombres, lumière rebondie, brume, reflets, flou, relief du sol), quantités au plus bas que les réglages admettent (3D à 59 %, ombres 2048 sur 80 m, herbe à 25 % de densité et 50 % de portée), par un fichier de réglages à part (`out/studio/preuve-appdata`) : aucun fichier du jeu modifié. Non vérifié : que chaque clé est bien relue par le paysage (le journal dit seulement « quality eleve »). Dans `verify-commit.sh`, la rive n'est jouée que si les commits depuis le dernier PASS touchent ce que la rive exécute ou dessine (tout `godot/` sauf `audio`, `ui`, `editor`, `props` ; tout `crates/`). | `bash scripts/shore-check.sh` (`SHORE_CHECK_PROFILE=jeu`, `SHORE_CHECK_SIZE=1920x1080` pour l'ancien comportement) | **38, 39 et 45 s** en tout pour 20 s de rive, au profil « preuve » (`77e2deb`, `c2e8c28`, `e1124f4`). Avant ce profil : 38 s (`061a96c`) et 124 s (`e030d06`) : la charge de la machine compte plus que le profil, le gain du profil lui-même n'est pas mesuré |
| 5, points de vue nommés | **Fait.** Une image 1080p de la rive par appel, lieu, heure, météo et qualité fixés ; vues `depart`, `pre`, `rive`, `bord`, `versant`, `travers`, `rocher` (`godot/tools/viewpoint.gd`, d'après le script de `dir-monde`). Prend le jeton. Une vue de plus : une ligne dans le dictionnaire `views`. | `bash scripts/vue.sh <vue> <sortie.png> [--site=…] [--hour=15] [--weather=clear] [--quality=2]` | durée seule non mesurée ; 2 min 20 à l'unique essai, attente du jeton comprise |
| 5, planche des textures (avant/après) | **Fait.** Toujours les mêmes vues : `low_streets`, `red_pit`, `meltwater_pool` à 2 m, 20 m et 200 m (15 h, temps clair, « élevé »), plus la cellule et l'éditeur, en 1280×720, assemblées dans `planche.png`. `--avant=<dossier>` écrit une paire côte à côte par vue. `--seul=` pour un lieu, `--vues=` pour d'autres vues (`ruine`, `gite`, `voute` ajoutées). Référence commune du 23/12 (`e6645ee`) : `out/studio/planche/avant`. L'éditeur ne montre que le squelette (premier temps). Depuis le 23/12, 13 h 30, les vues de la rive ont la lumière du vrai jeu (`day_light.gd` : exposition, balance des blancs ; `--light=0` jour, 1 crépuscule, 2 nuit, 3 aube, `off` paysage nu). | `bash scripts/planche-textures.sh <dossier> --avant=out/studio/planche/avant [--seul=low_streets]` | 1 min 05 s en entier, un voisin occupant une place ; deux lieux de front au plus |
| Jeton des fenêtres lourdes | **Fait** : `scripts/window-token.sh`, **deux places** pour toute la machine, prises par `tour.sh`, `perf-bench.sh`, `paire-shader.sh`. Garde bornée à 180 s, sauf la ronde et les bancs de `dir-technique` ; au-delà, le suivant reprend la place. L'attente affiche chaque minute qui tient chaque place et depuis quand. La mesure au calme (`PERF_CALM=1`, `paire-shader.sh`) prend les deux, passe devant et attend la fin des captures. Un script maison qui ouvre une fenêtre 1080p l'inclut : `. scripts/window-token.sh; window_token_take <qui>` (un simple `mkdir` ne voit que la première place). | | |
| Réserve des captures | **Fait (23/12).** Trois places à part pour `planche-textures.sh`, `vue.sh`, `shot.sh` et les bancs par métier : `. scripts/window-token.sh; window_photo_take <qui>`. Une capture part s'il reste 3 Go de mémoire vidéo (une rive en prend environ 2,1 sur 8) : contrôle et prise d'un seul tenant, fenêtres lourdes comprises. Pendant le parcours d'une ronde, aucune capture ni autre fenêtre lourde ne démarre. La lenteur ne fausse pas une image (nombre de trames fixe), le manque de mémoire si. Une copie de `window-token.sh` dans un arbre renvoie à celle de l'arbre principal ; un arbre d'avant ba20cf2 doit recopier `scripts/window-token.sh`, `vue.sh`, `shot.sh`, `planche-textures.sh`. | | planche complète : 40 s (65 s avant) ; pic relevé à 7,8 Go à quatre fenêtres. Version sans verrou (ba20cf2) : trois captures parties ensemble pendant la ronde, « device lost » sur le parcours de `9790fbe` à 13 h 20 (cause probable, pas rejouée) |
| Coût d'un shader | **Fait (23/12).** `scripts/paire-shader.sh <neuf>:<ancien>` alterne deux shaders dans la même image et compare les temps de carte ; valable si l'interquartile est serré. `dir-technique` seule. | `bash scripts/paire-shader.sh ruin.gdshader:solid.gdshader --view=ruine --site=low_streets` | 1 min |
| 6, parcours complet | Réservé à la ronde : `tour.sh` refuse tout autre appel sans `--start=<étape>` et `--seconds=<120 au plus>`, et rend alors `TOUR: PARTIAL`, jamais `PASS`. `bash scripts/ronde.sh` (`dir-technique` seule) : vérification, parcours dans `out/ronde/tree`, pose de la DLL, gel de `out/jouable`. | | **5 min 02** (`e030d06`) et **5 min 17** (`77e2deb`) en petite fenêtre, un seul parcours à la fois ; 9 min 12 le 22/12 avant la file ; plus de 15 min (délai dépassé, `061a96c`) avec trois parcours en même temps |

Correction de la page : le barreau 2 s'arrête à la porte du monde ouvert. Pour un lot de script qui ne vit que dans le monde ouvert (`godot/world/`, déplacement, faune), le premier barreau valable est le 3 (`world-check.sh`).

**Ce que la vérification courte ne voit pas** (23/12, trouvé par `dir-jeu`) : `verify-commit.sh` joue quelques secondes de jour (20 s de rive alors, 12 s de monde ouvert depuis la décision 291). Le lot « portée la nuit » (`1dd54a9`) passait cette vérification et bloquait le jeu à l'aube ; corrigé par `7dcb300`. **Une nuit jouée jusqu'à l'aube n'est plus prouvée par rien d'automatique** : c'était le second parcours de la ronde, celui de l'ancienne rive ; le premier montre une image de nuit dans le monde ouvert et s'arrête là. Un lot qui touche la nuit, l'aube, la portée ou un changement d'âge n'est donc pas prouvé par un `VERIFY: PASS` : le dire dans son tableau. `figer-jouable.sh` refuse les plages de commits listées dans `scripts/plages-interdites.txt`.

## Durées relevées dans la nuit du 22 au 23/12

Lues dans les journaux (`out/verif/log-*.txt`, `out/studio/tour-*/run.log`), machine partagée avec les quatre autres directions : ce sont des durées de nuit de travail, pas des durées au calme.

| Étape | Durées relevées | Remarque |
|---|---|---|
| Vérification d'un commit (`verify-commit.sh`), sans l'attente | 7 min 00, 8 min 12, 10 min 02, 8 min 30, 9 min 26 | sans le barreau 2 pour les deux premières |
| dont barreau 2 | 100 à 110 s | |
| dont barreau 3 | 38 à 45 s ; 124 s une fois | |
| dont le reste (`verify.sh`) | environ 6 à 8 min, par différence | les tests de `core_sim`, `protocol`, `transport` et `server` y passent **deux fois** : `cargo test --workspace`, puis `net-test.sh` |
| `verify.sh` allégé, seul, le 23/12 (machine partagée avec une ronde) | 4 min 35 s, dont 2 min de première compilation | tests : 149 s au lieu de 509 s bout à bout (somme des 22 programmes) ; `net-test.sh` n'y est plus |
| Parcours complet seul | 5 min 02, 5 min 17 | |
| Une ronde entière, attente comprise | 32 min (`77e2deb`, 2 h 10 à 2 h 42) | 10 min de vérification, 5 min de parcours, **le reste en attente** |

Non mesuré : durée d'une image `vue.sh` sans attente, durée de chaque barreau machine au calme.
