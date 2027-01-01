# Vérifier, lancer, reconstruire

État au 22/12/2026. Écrit d'après les scripts de `scripts/`, lus sans les lancer. Toutes les commandes se lancent en Git Bash, depuis la racine du dépôt (`T:\propagule`).

> **Depuis le 1er janvier 2027 (décision 349)** : pour un jet, on ne lance que les trois contrôles de `/verify` (lecture par Godot, ouverture du monde, capture). `verify-commit.sh`, `rust-tests.sh` et la ronde ne tournent qu'une fois par jour, la nuit, par la session d'essai. Les places et les files de la machine : [la-machine.md](la-machine.md).

## La règle avant tout

**Un code de sortie 0 de Godot ne prouve rien.** Un script ou un shader cassé sort quand même en 0. Seuls comptent :

- un log sans `SCRIPT ERROR`, `SHADER ERROR`, `ERROR:` ni `Parse Error` ;
- la ligne attendue (`SMOKE: PASS`, `TOUR: PASS`, etc.).

Sans fenêtre (`--headless`), Godot ne dessine rien : ni captures, ni shaders compilés.

## Quel script pour quoi

| Script | Ce qu'il contrôle | Fenêtre | Compile le pont | Résultat |
|---|---|---|---|---|
| `verify-commit.sh` | **la référence** : l'état commité | non | oui, à part | `VERIFY: PASS`, `FAIL` ou `UNVERIFIED` |
| `verify.sh` | l'arbre de travail en cours | non | oui, **et remplace la DLL du jeu** | idem |
| `smoke.sh` | compilation du pont et scène de fumée | non | oui | `SMOKE: PASS` ou `FAIL` |
| `tour.sh` | tout le jeu, du menu au monde ouvert ; avec `--start=creature`, l'ancienne rive jusqu'à l'aube | oui | non | `TOUR: PASS` ou `FAIL` |
| `pose-jouable.sh` | la version jouable de Tom après une entrée : lecture par Godot, monde ouvert 20 s, gel | petite, 1 min | seulement si du Rust a changé | `POSE: PASS`, `FAIL` ou `ATTEND` |
| `lire-tout.sh` | le projet se lit-il : import, puis les 550 scripts chargés un par un | non | non | `LECTURE: PASS`, ou `FAIL` et chaque faute avec son fichier et sa ligne |
| `world-check.sh` | le monde ouvert, 12 s sans erreur, en petite fenêtre | oui | non | `WORLD-CHECK: PASS` ou `FAIL` |
| `vue-monde.sh` | une image du monde ouvert, lieu, heure et temps fixés, comparable d'un lancement à l'autre | oui | non | `VUE-MONDE: PASS <image>` ou `FAIL` |
| `rust-tests.sh` | tous les tests Rust, une fois chacun, de front | non | non | `RUST-TESTS: PASS` ou `FAIL` |
| `tests-longs.sh` | les tests `#[ignore]`, par morceaux de 5 min : [Tests longs](#tests-longs--tests-longssh-27122026) | non | non | `TESTS-LONGS: PASS`, `FAIL` ou `PARTIAL` |
| `net-test.sh` | réseau, **à la main** (hors de `verify.sh` depuis le 23/12) | non | non | `NET: PASS` ou `FAIL` |
| `net-amis-godot.sh` | les amis dans le jeu (spec 038) : Godot sans fenêtre en hôte puis en invité, contre des robots ; une visite n'écrit rien. D'une copie de travail seulement | non | oui, dans la copie ; `--no-build` sinon | `NET-AMIS-GODOT: PASS`, `FAIL` ou `REFUSED` |
| `net-amis.sh` | partie entre amis (spec 038) : un hôte et deux invités en vrais processus ; l'hôte est tué, les invités l'annoncent | non | non, il lui faut `cargo build -p server --examples` | `NET-AMIS: PASS` ou `FAIL` |
| `shot.sh` | une capture d'une scène | oui | non | `SHOT: PASS` ou `FAIL` |
| `install-bridge.sh` | pose dans le jeu la DLL du dernier état vérifié | non | non | `BRIDGE: INSTALLED`, `SAME` ou `FAIL` |
| `film/deposer.sh`, `film/file.sh` | un bout du jeu filmé en pleine qualité, pour le juger en mouvement : [tourner-un-film.md](tourner-un-film.md) | oui, par le jeton | non | `FILM: PASS` ou `FAIL`, une ligne par prise |
| `sonde/sonde.sh lieux.gd`, `verif-plans.gd`, `faune.gd` | hauteur du sol, lacs, arbres et espèces demandés au pont sans ouvrir le jeu ; caméras et bancs : [cameras-et-bancs.md](cameras-et-bancs.md) | non | non | `SONDE: PASS` ou `FAIL`, 30 s |

## Variables

| Variable | Pour | Défaut |
|---|---|---|
| `PROPAGULE_GODOT` | le Godot utilisé par les scripts | `T:/tools/godot/4.8/Godot_v4.8-stable_win64_console.exe` |
| `PROPAGULE_BRIDGE_PROFILE` | `smoke.sh` : `debug` pour compiler le pont en debug | `release` |
| `TOUR_TIMEOUT` | `tour.sh` : délai en secondes | 900 |
| `RUST_TESTS_JOBS`, `RUST_TEST_THREADS` | `rust-tests.sh` : programmes de test de front, fils par programme | 4, 4 |
| `NET_SECONDS` | `net-test.sh` : durée de chaque mesure de charge | 3 |
| `NET_STRICT` | `net-test.sh` : `1` rend la charge à 12 clients bloquante | 0 |
| `SHOT_ARGS`, `SHOT_TIMEOUT` | `shot.sh` : arguments en plus, délai en secondes | vide, 90 |

**Ne jamais utiliser `GODOT4_BIN`** pour choisir le Godot : la variable globale de la machine pointe sur la 4.7.2 d'un autre projet. Les scripts l'écrasent avec `PROPAGULE_GODOT`.

## `verify-commit.sh` : la vérification de référence

```bash
bash scripts/verify-commit.sh            # HEAD
bash scripts/verify-commit.sh 29a8b68    # une autre révision
```

Il vérifie **ce qui est commité**. Un fichier à moitié écrit par quelqu'un d'autre ne le fait pas échouer. Un changement non commité n'est pas vérifié.

- Il travaille dans `out/verif/tree`, un second dossier de travail git, remis sur la révision à chaque passage. Ce dossier a sa compilation (`target/`) et sa copie du pont. La DLL du jeu n'est ni lue ni touchée : on peut garder des fenêtres Godot ouvertes.
- Il y lance `scripts/verify.sh` (la version commitée).
- Une seule vérification à la fois : le verrou est le dossier `out/verif/lock`. Les suivantes attendent, 40 minutes au plus. Si le script a été tué brutalement, le suivant voit que le porteur est mort (`out/verif/lock/pid`) et reprend le verrou : rien à supprimer à la main.
- Pas de file inutile : un commit déjà passé, ou ancêtre d'un commit passé, rend `VERIFY: PASS` tout de suite (« couvert par le PASS du commit X »). Un commit déjà en échec rend son échec sans rejouer (`VERIFY_FORCE=1` pour rejouer). Pendant l'attente du verrou, le script sort dès qu'un autre passage a couvert le commit. Sans révision donnée, il vérifie le HEAD du moment où il obtient le verrou.
- Journaux : `out/verif/log-<commit>.txt` pour chaque passage, `out/verif/pass-<commit>.txt` pour chaque réussite, `out/verif/last-pass` pour le dernier commit passé.
- Après un `FAIL`, il affiche les premières erreurs et les commits entrés depuis le dernier `PASS` : prévenir la direction du commit fautif et `dir-technique`, ne pas relancer avant la correction. Cause la plus fréquente : un fichier dont dépend un fichier commité est resté non commité.
- Premier passage : import complet du projet Godot (délai de 15 minutes), et tout se compile. Durée d'un passage, sans l'attente : **7 à 10 min** (cinq relevés dans la nuit du 22 au 23/12, machine partagée ; détail dans [echelle-de-preuve.md](echelle-de-preuve.md)).

Il rend le commit vérifié, la ligne de `verify.sh`, puis `verify-commit: commit <sha>, code <n>`.

`verify-commit.sh` ajoute après `verify.sh` un **contrôle court du monde ouvert** (`scripts/world-check.sh`, avec fenêtre) : le vrai jeu, arrêté à la première ligne `ERROR:`, `SCRIPT ERROR` ou `SHADER ERROR`, réussi après 12 s sans erreur. Son échec rend `VERIFY: FAIL` et aucun `pass-<commit>.txt`. Raison : le lot d'herbe `503acc6` passait la fumée et écrivait une erreur par image. `VERIFY_WORLD=0` pour s'en passer. Seul : `bash scripts/world-check.sh [secondes]`, depuis la racine de l'arbre à éprouver. Le contrôle de la rive (`shore-check.sh`), joué là depuis le 22/12, en est retiré (décision 291).

## `pose-jouable.sh` : la version jouable après chaque entrée

`bash scripts/pose-jouable.sh [commit, HEAD par défaut]`, session d'essai seule (décision 349). Dans l'ordre, arrêt au premier échec :

1. le pont : une DLL déjà construite sur le même Rust, sinon une compilation dans `out/verif/tree` ;
2. `lire-tout.sh` dans `out/ronde/tree` : import, puis chaque script chargé ;
3. de front, dans ce même arbre : `world-check.sh 20` et `verif-fils.sh` ;
4. la copie des sauvegardes de Tom dans `out/studio/sauvegardes-tom/<date>-avant-<commit>/` (vingt gardées, sans les caches) ;
5. le gel de `out/jouable` par la voie légère de `figer-jouable.sh`, puis le pont de l'arbre principal.

Rien n'atteint la version de Tom avant l'étape 5, et elle change d'un seul coup (voir `figer-jouable.sh`). `POSE: ATTEND` (code 3) n'est pas un échec : Tom joue, une ronde tourne, une place est refusée ou la version jouable est ouverte ; on relance la même commande. Elle tient `out/verif/lock`, donc une ronde lancée pendant la pose l'attend. Journaux : `out/pose/`, une ligne par pose dans `out/studio/poses.log`. Relevé le 01/01/2027 : 3 min 24 à 4 min 15 sans Rust, 6 min 24 avec le pont à reconstruire, files comprises. **Ne prouve pas** les règles Rust, les sauvegardes, le parcours ni la nuit : c'est la ronde de nuit.

**Revenir à une version d'avant** : `bash scripts/pose-jouable.sh <commit>`, version jouable fermée ; puis `bash scripts/pose-jouable.sh` pour remettre celle du jour. Le pont n'est recompilé que si sa DLL n'est plus parmi les cinq gardées (`out/ronde/`, `out/verif/`). Le pont de l'arbre principal, lui, reste le plus récent. Les sauvegardes sont communes à toutes les versions : si une version d'avant ne relit pas la partie du jour, recopier à la main celles de `out/studio/sauvegardes-tom/`, avec l'accord de Tom.

**Nom dans les files** : `<chantier>-<jet>`, lu dans le nom donné ou dans le chemin `out/essaim/<chantier>/<jet>/tree`. Chaque jet a son tour, comme une direction avant lui.

## `lire-tout.sh` : le projet se lit-il ?

`bash scripts/lire-tout.sh`, depuis la copie du jet (`bash /t/propagule/scripts/lire-tout.sh` si elle est plus ancienne) : 90 s environ, sans fenêtre, place prise toute seule. **`godot --import` ne suffit pas** : le 01/01/2027, sur 24 scripts où la même faute de nom était plantée, il n'en a montré qu'un ; il ne compile que ce qui est relié au démarrage. `lire-tout.sh` a montré les 24. Pour un seul fichier, deux secondes : `godot --headless --path godot --check-only --script res://<fichier>` (six fautes vues sur six). Ni l'un ni l'autre ne voit ce qui ne sort qu'en jouant, ni les shaders, ni le calcul sans type sur un fil (`verif-fils.sh`).

## `figer-jouable.sh` : la version jouable à part

Le gel est d'un seul tenant depuis le 01/01/2027 : la version neuve se prépare dans `out/jouable-neuve`, puis prend la place de `out/jouable` par deux changements de nom. L'ancienne reste dans `out/jouable-avant`, que `JOUER.cmd` prend si l'arrêt tombe entre les deux. Essayé sur un dépôt factice : coupé pendant la préparation, coupé entre les deux noms, jeu ouvert, retour en arrière.

`bash scripts/figer-jouable.sh [révision, HEAD par défaut]` pose **le commit demandé** dans `out/jouable` avec la DLL de `out/verif/tree`. Il refuse les plages de `scripts/plages-interdites.txt`. Il refuse aussi (`JOUABLE: FAIL`) si ce commit n'est couvert par aucun `pass-*.txt`, ou si la DLL de `out/verif/tree` vient d'un commit dont le Rust diffère. Il ne fige jamais un autre commit que celui demandé (défaut corrigé le 22/12 : il prenait celui de `out/verif/tree`). `out/jouable/JOUABLE.txt` donne le commit, l'heure et le commit de la DLL.

**Gel léger** (25/12/2026) : `FIGER_LIGHT="<raison>" FIGER_DLL=<dll de ce commit> FIGER_IMPORTED=<dossier .godot>` fige un petit lot sans la vérification de 13 minutes, quand le producteur le demande. Un ancêtre vérifié reste exigé, et `JOUABLE.txt` dit « non vérifié en entier ». Essayer les lanceurs à la main juste après.

| Code | Sens |
|---|---|
| 0 | `VERIFY: PASS` |
| 1 | `VERIFY: FAIL (...)` : la dernière étape nommée a échoué |
| 2 | `VERIFY: UNVERIFIED` : un contrôle n'a pas été lancé, ou verrou tenu trop longtemps |

## `verify.sh` : l'arbre en cours

```bash
bash scripts/verify.sh
```

Étapes, arrêt au premier échec : `cargo fmt --check`, `cargo clippy` (sans avertissement), puis de front `rust-tests.sh` et `smoke.sh` (dossiers de compilation distincts), `gdformat` et `gdlint` sur `godot/scripts` seulement. Chaque étape affiche sa durée. Avec `VERIFY_HEADLESS=1` (posé par `verify-commit.sh`), `headless-check.sh` suit la fumée dans la même file, pendant les tests Rust.

`rust-tests.sh` compile une fois, lance quatre programmes de test de front (quatre fils chacun), puis ceux du réseau seuls, et exige que cinq tests nommés aient tourné (déterminisme, solo par canal mémoire, UDP). `net-test.sh` n'est plus dans la boucle : il rejouait les tests de quatre crates déjà passés, puis une charge à 12 clients non bloquante. À lancer à la main après un changement de `protocol`, `server` ou `transport`. Sans gdtoolkit installé, le résultat est `UNVERIFIED`.

Il peut échouer sans que votre travail soit en cause :

- un autre a un fichier à moitié écrit dans l'arbre partagé ;
- une fenêtre Godot ouverte verrouille la DLL (`SMOKE: FAIL (copie du pont impossible…)`).

**Attention** : par `smoke.sh`, il copie dans `godot/addons/propagule/bin/` un pont construit depuis l'arbre en cours. Pour la DLL du jeu, voir plus bas.

## `smoke.sh` : la scène de fumée

```bash
bash scripts/smoke.sh                                   # res://scenes/smoke.tscn
bash scripts/smoke.sh res://scenes/smoke.tscn           # une autre scène
PROPAGULE_BRIDGE_PROFILE=debug bash scripts/smoke.sh    # pont en debug
```

Il compile `godot_bridge` (release par défaut : en debug, la peau et le motif sont bien plus lents), copie la bibliothèque, importe le projet, lance la scène. Logs : `out/import.log` et `out/smoke.log`. Il exige `SMOKE: PASS` et aucune ligne d'erreur.

Il s'arrête à la porte du monde ouvert : pour y entrer, `world-check.sh`.

## `tour.sh` : le parcours complet

```bash
bash scripts/tour.sh                                   # sortie dans out/tour
bash scripts/tour.sh out/studio/integration
bash scripts/tour.sh out/tour-rive --start=creature
TOUR_TIMEOUT=1200 bash scripts/tour.sh
```

Il lance le jeu avec fenêtre, `--max-fps 60`, `--autoplay --haste`, et écrit les captures et `run.log` dans le dossier de sortie. Il utilise la DLL déjà en place (il ne compile rien).

**Images compressées toutes seules** (27/12, décision 162) : `vue.sh` et `tour.sh` passent leurs captures par `compresser.sh` à la fin. Le `.png` devient un `.jpg` du même nom, et `VUE: PASS` donne le nom du fichier qui reste. Restent en `.png` : les images de moins de 300 Ko ou avec de la transparence, tout ce qui est hors de `out/`, et les dossiers qui contiennent un fichier `GARDER-PNG` (à poser **avant** une mesure au pixel près). Une compression ratée garde les `.png` et ne change pas le verdict. Le code est dans `scripts/compresser-prises.sh`.

`TOUR: PASS` demande : la ligne `GAME: end of the tour`, aucune ligne d'erreur, pas de dépassement de délai. Le verdict nomme les étapes sans capture (`TOUR: PASS, étapes non vues : 09-chasseuse 09-charge`), et la ligne de la ronde aussi : la partie est tirée au hasard, une rencontre peut manquer une fois ; la même étape absente plusieurs parcours de suite est une régression. Liste attendue : `STEPS` dans `tour.sh`, à compléter quand une étape s'ajoute. Les fuites signalées à la fermeture sont notées, pas bloquantes (voir [a-auditer](../a-auditer.md)). Un parcours complet a pris 552 s le 22/12, puis 302 et 317 s dans la nuit du 23/12 (petite fenêtre, un seul à la fois).

**La suite dans le monde ouvert** (`godot/world/open_tour.gd`, seulement sous `--autoplay --shots=`, sans `--trame=`). Après `13-monde-garder`, même fenêtre et même vie :

| Image | Ce qui se joue | Écrite seulement si |
|---|---|---|
| `14-surface` | la rive la plus proche où l'on entre à pied, puis la nage, à midi (heure 0,5) | le corps est parti du sec et nage à la surface |
| `15-sous-l-eau` | la touche de plongée tenue | le corps est à plus de 1 m sous la surface, et l'œil dessous aussi |
| `16-recentrage` | une course droite, au sec, à travers la limite où l'origine se rapproche du corps | le compteur du jeu (`moves`) a avancé, le corps n'a fait aucun bond de plus de 3 m et court toujours au ras du sol |
| `17-nuit` | au même endroit, le soir tombe, puis l'heure avance à 2,3 ; l'œil bas, vers le ciel | la règle a annoncé la nuit, l'heure est entre 2,05 et 2,8 et la lumière est celle de la nuit |

Sinon l'image manque, le verdict la nomme dans « étapes non vues » et le journal dit pourquoi : `OPEN TOUR: <image> MISSED at <s> s: <raison>`. Le pilote ne force que la place du corps (posé au sec), l'heure (vers l'avant) et les besoins, qui ne baissent plus ; tout le reste passe par les touches. Le recentrage est mis à portée de course en comptant l'origine un pas plus loin ; c'est ensuite le jeu qui recentre. Limites : une nuit claire à son milieu seulement, ni l'aube ni la pluie, une seule plongée, dans un lac. Ajoute environ 45 s au parcours (petite fenêtre, qualité élevée, 27/12).

## `net-test.sh` : le réseau

```bash
bash scripts/net-test.sh
NET_STRICT=1 NET_SECONDS=10 bash scripts/net-test.sh
```

Tests de `core_sim`, `protocol`, `transport`, `server` (cinq tests nommés doivent avoir tourné), puis mesure de charge en release.

Limite connue : la charge à 12 clients ne converge pas au dernier palier. L'échec est affiché mais ne bloque pas (multijoueur mis de côté). `NET_STRICT=1` la rend bloquante. Ces tests sont en temps réel : sensibles à la charge de la machine.

## `shot.sh` : une capture

```bash
bash scripts/shot.sh res://scenes/landscape_proof.tscn out/captures/rive.png
bash scripts/shot.sh <scène> <sortie.png> [graine] [images_à_attendre] [palier]
```

Fenêtre 1920×1080, pas de temps fixe, `--demo` ajouté. Défauts : graine 7, 150 images. Il refuse une image unie, et efface le PNG en cas d'échec. Il lui faut Python avec Pillow. Log : `out/shot.log`.

## Reconstruire le pont du jeu

Dans le studio, **seule la session d'essai** le fait (voir la [charte](../studio/README.md)). **Depuis la décision 349**, la voie ordinaire est `bash scripts/pose-jouable.sh [commit]` après chaque entrée : pont si du Rust a changé, lecture par Godot, ouverture du monde, gel, sans attendre un `VERIFY: PASS`. La suite ci-dessous reste celle de la ronde de nuit.

**La DLL du jeu vient toujours de `out/verif/tree/target/release/`, après un `VERIFY: PASS`. Jamais de l'arbre en cours.**

1. Commiter le Rust voulu.
2. `bash scripts/verify-commit.sh`. Attendre `VERIFY: PASS`.
3. `bash scripts/install-bridge.sh`. Il rend `BRIDGE: INSTALLED`, `BRIDGE: SAME` (déjà à jour) ou `BRIDGE: FAIL`.
4. Envoyer le message « DLL posée » (dire le commit), et noter ce qu'elle contient dans [pont.md](../studio/pont.md). Chacun relance ses fenêtres Godot pour charger la neuve.

Depuis le 23/12/2026, `verify-commit.sh` met de côté la DLL de chaque commit au moment de son PASS (`out/verif/dll-<commit>.dll`, cinq gardées) : `install-bridge.sh` pose celle du dernier PASS, même si une autre vérification tourne, et ne remplace jamais une DLL plus récente (`BRIDGE: KEPT`). Sans DLL mise de côté, l'ancienne règle vaut : `install-bridge.sh` ne prend la DLL de `out/verif/tree` que si un `pass-<commit>.txt` existe pour le commit de ce dossier et qu'aucune vérification ne tourne. Il n'est plus nécessaire de faire fermer les fenêtres : sous Windows une DLL chargée ne peut pas être écrasée mais peut être renommée ; le script écarte alors l'ancienne sous `godot_bridge.old-<heure>.dll` (effacée à la pose suivante) et copie la neuve. Les fenêtres déjà ouvertes gardent l'ancienne jusqu'à leur fermeture. **Limite : le renommage sous verrou réel n'a pas encore été éprouvé** (aux deux poses du 22/12, aucune fenêtre ne tenait la DLL) ; s'il échoue, revenir à la pause Godot annoncée dix minutes avant. Sources : [pont-dll-verrou-windows.md](../references/pont-dll-verrou-windows.md).

Hors studio (ou seul sur la machine), `bash scripts/smoke.sh` compile et copie le pont depuis l'arbre en cours.

## Lancer le jeu

```powershell
& "T:\tools\godot\4.8\Godot_v4.8-stable_win64_console.exe" --path T:\propagule\godot
```

Les arguments du jeu se placent après `--` :

```powershell
... --path T:\propagule\godot -- --start=creature --site=low_streets --seed=7
... --path T:\propagule\godot -- --autoplay --haste --shots=T:\propagule\out\essai
```

| Argument | Effet |
|---|---|
| `--start=play` | saute à l'âge de la cellule |
| `--start=creature` | saute à la rive |
| `--start=menu`, `globe`, `opening` | autres points d'entrée (`menu` par défaut) |
| `--site=<id>`, `--seed=N` | lieu et graine |
| `--autoplay` | le pilote joue seul, dans une partie d'essai à part |
| `--haste` | abrège les âges |
| `--shots=<dossier absolu>` | captures aux moments attendus |

La liste complète est en tête de `godot/game/game.gd` et dans la [spec 010](../specs/010-assemblage.md).

## Ronde de nuit et relevé (23/12/2026)

- `bash scripts/ronde.sh` : vérifie HEAD (`verify-commit.sh`, contrôle du monde ouvert compris), joue dans `out/ronde/tree` le parcours complet, du menu au monde ouvert, puis celui de l'ancienne rive jusqu'à l'aube (`RONDE_RIVE=0` saute le second ; c'est ainsi qu'elle se lance depuis la décision 291) (graine 2882, toujours la même partie ; `RONDE_SEED=<n>` pour une autre), puis seulement si tout passe pose la DLL (`install-bridge.sh`) et fige ce commit dans `out/jouable` (`figer-jouable.sh <commit>`). Une ligne par ronde dans `out/studio/rondes.log` ; captures du parcours dans `out/studio/tour-<commit>/`. Depuis le 01/01/2027, un fichier Rust mal formaté ou un avertissement de clippy ne l'arrête plus : la ligne porte « À CORRIGER : format Rust » ou « lint Rust », et le reste est prouvé quand même. Pas encore vu dans une vraie ronde.
- `bash scripts/releve-commits.sh <révision>` : commits de code arrivés depuis cette révision sans documentation dans le même commit ou sans preuve `out/verif/pass-<commit>.txt` (décision 89). `dir-technique` reporte chaque ligne dans le tableau de la direction concernée.
- `bash scripts/perf-bench.sh <nom> [--bench=1,2] [--cuts] [--passes]` : le verrou `out/studio/perf.lock` n'existe plus (consigne de Tom, 0 h 20). `PERF_CALM=1` attend une carte libre et rejette un passage pollué (mesure finale) ; sans lui, le passage part tout de suite. `--passes` donne le temps de carte de chaque passe du moteur (lignes `PASS`) : les repères du moteur n'existent qu'avec un débogueur branché, `scripts/debug-sink.py` en tient lieu.
- `JOUER.cmd` (racine du dépôt) : lance `out/jouable` et écrit la console du jeu dans `out/console/jeu-<date>.log` ; `JOUER.cmd travail` lance l'arbre de travail.
- `scripts/tour.sh` : le parcours complet est réservé à la ronde. Tout autre appel est court (`--start=<étape> --seconds=<120 au plus>`, sinon `TOUR: REFUSED`) et rend `TOUR: PARTIAL` ou `TOUR: FAIL`. Il prend la place de fenêtre longue (`scripts/window-token.sh`) et joue avec **une sauvegarde et des réglages à part** (`out/studio/tour-appdata`, `-2` pour la seconde place) : la partie et les réglages de Tom ne sont ni lus ni touchés ; `TOUR_OWN_SAVE=0` pour l'ancien comportement.
- **Vérifications fusionnées** : si une vérification d'un commit plus récent qui contient le tien tourne ou attend déjà, `verify-commit.sh` sort tout de suite avec `VERIFY: PENDING (couvert par <commit>)`, code 3. **Ce n'est pas un PASS** : relancer la même commande plus tard, elle répond aussitôt dès qu'un PASS couvre le commit. L'attente du verrou affiche chaque minute le commit en cours et depuis quand ; un verrou dont le porteur est mort est repris.
- **Un lot se prouve dans un arbre à part, pas dans l'arbre commun** plein de travail non commité des autres directions : `git worktree add --detach out/essaim/<direction>/arbre <commit>`, copie de `godot/addons/propagule/bin/godot_bridge.dll` et de `godot/.godot` depuis l'arbre principal (recette de `scripts/perf-ab.sh`, fonction `put`), puis `bash scripts/world-check.sh` depuis cet arbre. Ou, plus simple : commiter, puis `bash scripts/verify-commit.sh` (contrôle du monde ouvert compris).

## Tom joue : rien ne part (26/12/2026)

Sans fenêtre non plus : `machine.sh` rend `RUST: NON`, et `headless-check.sh`, `rust-tests.sh`, `verify-commit.sh` rendent leur verdict avec « Tom joue », code 75, sans rien lancer. Ce qui suit vaut pour les fenêtres.

Le producteur pose le fichier `out/studio/TOM-JOUE` dans l'arbre principal, et le retire ensuite. Tant qu'il existe :

- `scripts/window-token.sh` ne donne aucune place : ni lourde, ni capture, ni petite fenêtre, ni mesure au calme. Les fenêtres déjà ouvertes ne sont pas fermées.
- L'attente le dit une fois par minute. Au bout de cinq minutes (`WINDOW_PLAY_WAIT`, en secondes), le script qui demandait **s'arrête**, code 75, avec sa ligne de verdict : `VUE: REFUSED (Tom joue…)`, `TOUR: REFUSED`, `SHOT:`, `SATELLITE:`, `PERF:`, `PAIR:`, `SHORE-CHECK:`, `WORLD-CHECK:`. `REFUSED` n'est ni un PASS ni un FAIL : rien n'a été joué, relancer plus tard. `planche-textures.sh` compte ses images manquantes et rend FAIL.
- Le jeton arrête le script au lieu de lui rendre un code, parce qu'un script maison qui oublierait de le lire ouvrirait sa fenêtre quand même. Un script maison pose `WINDOW_VERDICT=<nom>` avant l'appel pour signer sa ligne.
- `verify-commit.sh` rend alors `VERIFY: FAIL (…, pas joué : Tom joue)`, code 75, sans mettre un commit en cause ; `ronde.sh` écrit la raison dans `rondes.log`.
- `smoke.sh` et `headless-check.sh` n'ouvrent aucune fenêtre : le jeton ne les concerne pas. `machine.sh` dit la limite des passages sans affichage.
- `bancs-monde.sh` (sans fenêtre, 45 s environ) rejoue deux règles du monde ouvert, l'une après l'autre : la gorgée du nageur (`open_drink_proof.gd`) et la Strate (`open_strate_proof.gd`, dossier du joueur vide). `verify.sh` le lance après `headless-check.sh`, donc à chaque ronde. Il veut le pont de l'arbre où il tourne. « screen only » compte comme un échec : la règle n'a pas été essayée.

**Deux fenêtres pleines au plus, et deux petites à côté si la mémoire vidéo le permet, surveillées** (décision 171). Demander une place : `. scripts/window-token.sh`, puis
  - `window_token_take <qui> [garde en s]` : pleine et longue (ronde, parcours, film, banc). Une seule à la fois ;
  - `window_photo_take <qui>` : pleine, pour des images (`vue.sh`, planche). Elle complète jusqu'à deux pleines ;
  - `window_small_take <qui>` : petite, 480 × 270, profil « preuve » (`shore-check.sh`, `world-check.sh`, `_preview.gd`). Deux au plus ; à côté de deux pleines, la mémoire vidéo n'en laisse en pratique partir aucune.

  Les scripts du dépôt le font déjà. **Ce qui attend** : tout départ sous 8 Go de mémoire libre, sous 3 Go de mémoire vidéo libre, ou sous 4,3 Go à côté d'une autre fenêtre ; une fenêtre pleine tant que les passages Rust dépassent trois moins le nombre de pleines, elle comprise ; tout pendant le parcours d'une ronde ; une mesure au calme (`window_token_take_all`) est seule. **Ce qui est surveillé**, avant chaque prise puis toutes les 30 s tant qu'une fenêtre est ouverte : un nouveau rapport dans `C:\Windows\LiveKernelReports`, une erreur du pilote de la carte ou un arrêt brutal au journal de Windows, une carte qui ne répond plus, la mémoire vidéo sous 1,5 Go à plusieurs fenêtres (0,5 Go à une seule). Au premier signe, le jeton écrit la raison dans `out/studio/UNE-FENETRE` et n'accorde plus qu'une fenêtre en tout ; `machine.sh` l'affiche (`ALERTE`). Prévenir `dir-technique`, seule à lever l'alerte (`window_alarm_clear <ce qui a été vu>`). Celui qui lance une fenêtre lit quand même son journal : une fenêtre figée sans autre signe n'est vue par aucun script. **Qui attend** : `cat out/studio/window.queue*/*`. **Qui a tourné** : `out/studio/window.log`, une ligne par prise et par place rendue, avec la mémoire et la mémoire vidéo ; à lire en premier si la machine se fige. **Garde de 180 s par prise, 300 au plus, une vue ou une paire à la fois**, puis retour dans la file. Une place dont le script vit n'est jamais reprise, même au-delà de sa garde ; sans battement depuis 5 min, elle l'est. Deux petits contrôles de front ont chacun leur dossier de joueur (`preuve-appdata`, `preuve-appdata-small2`).
- **Passages Rust, le même principe** (26/12) : `scripts/rust-token.sh`, quatre places d'office et jusqu'à deux de plus si rien ne compile (décision 338), moins une par fenêtre pleine ouverte ou en attente (une au moins ; une demande urgente passe devant avec `RUST_FIRST=1`, sur accord de `dir-technique`), reprises dès que leur script est mort. Prises par `rust.sh`, `rust-tests.sh`, `verify.sh` (lint), `smoke.sh` (le temps de compiler) et `net-test.sh`. Qui attend : `cat out/studio/rust.queue/*` ; qui a tourné : `out/studio/rust.log`. Un `cargo` lancé sans jeton est compté, pas retenu.
- **Passages légers, une place à part** (27/12) : `scripts/leger-token.sh`, `leger_token_take <qui>`. Pour un moteur Godot sans affichage qui ne compile rien : rendu de son, preuve courte sans fenêtre. Quatre places à côté des places Rust (décision 338), 5 min au plus, par ordre d'arrivée ; une direction n'en prend une seconde que si aucune autre n'attend ; dès la deuxième place, 12 Go de mémoire libre ; aucun départ pendant une mesure au calme. Le premier mot de `<qui>` dit la direction (`dir-son atelier`). Avant, ces rendus attendaient jusqu'à 42 minutes derrière `cargo`. Ni `cargo`, ni fenêtre, ni calcul sur plus de deux cœurs par cette voie. Le moteur se lance par `python scripts/leger-lance.py <secondes> <journal> <programme> [args…]`, qui le tient sur les deux cœurs de sa place et l'arrête au délai (code 124). Journal : `out/studio/leger.log`.

**Ce que coûte l'antivirus de Windows aux compilations (26/12, 23 h 36, rien n'a été changé).** 120 fichiers compilés neufs, 1,4 Go, sur le SSD : la première ouverture prend 11 à 32 s selon la charge, la seconde 0,03 s. Soit 0,8 à 2,3 s par 100 Mo de fichiers neufs. Petite compilation neuve (`creature_mesh`, 45 Mo, 24 s) : moins d'une seconde attendue. Copie de travail neuve (environ 2 Go) : de l'ordre de 15 à 45 s, étalées. Il occupe aussi 1,4 cœur sur 16 en continu ce soir. Exclure `target/` et `out/` rendrait ce temps, au prix d'une zone non surveillée : décision de Tom, personne n'y touche.

**Alerte du 26/12 à 22 h 04 min 17 s, à lire par Tom.** Le pilote de la carte a écrit une erreur au journal de Windows : `nvlddmkm` 13, « Graphics FECS Exception: Logging error 0x2 ». Le PC a tenu, aucun nouveau rapport dans `LiveKernelReports`. Deux fenêtres pleines étaient ouvertes :
  - une course d'essai du monde ouvert, réglage « élevé » (`--quality=2`), fenêtre de 640 × 360, de 22:01:25 à 22:04:28 (« T1 gel-course sans2 ») ;
  - une vue sous l'eau d'un lac, réglage « élevé », 1920 × 1080, de 22:02:40 à 22:04:50 (« sous l'eau a1-lac-jour », `dir-monde`), avec un shader neuf ; images saines, journal sans erreur, une pause d'environ 6 s entre 22:04:19 et 22:04:27.

  Mémoire vidéo libre au relevé suivant, 22:04:28 : 5,2 Go ; ce n'est donc pas un manque de mémoire vidéo. La course n'a pas eu de pause de 22:04:19 à 22:04:27 : la carte entière n'a pas attendu. Le même message est au journal le 25/12 à 2:37:52 et cinq fois de 10:20:41 à 10:21:05, mais pas aux deux gels du 26/12 (6 h 40, 16 h 10) : on ne sait pas si la cause est la même, ni laquelle des deux fenêtres l'a déclenchée. La course lisait aussi les compteurs de la carte une fois par seconde (NVML et Windows), ce qui l'arrêtait environ 1 s toutes les 18 s ; l'erreur est tombée 80 ms avant l'un de ces arrêts. Cette lecture a pu y contribuer, sans preuve ; elle est coupée depuis ([image-bloquee.md](image-bloquee.md)). **Une seule fenêtre depuis, jusqu'au retour de Tom** (`dir-technique` et le producteur) : personne ne lève l'alerte avant. Alerte posée, la surveillance continue : chaque nouveau signe s'ajoute à `out/studio/UNE-FENETRE`.

**Calques de capture** (constaté le 26/12 sur un projet vide). Twitch Studio et OBS chargent leur calque Vulkan dans toute fenêtre de cette machine, preuves comprises ; aucun ne se charge sans affichage. `window-token.sh` pose `DISABLE_TWITCH_VULKAN_OVERLAY=1` pour ce que nos scripts lancent, et le calque de Twitch ne se charge plus. Celui d'OBS reste : ni sa variable (`DISABLE_VULKAN_OBS_CAPTURE`) ni celle du chargeur (`VK_LOADER_LAYERS_DISABLE`) ne l'écartent ici, sans doute parce que nos programmes tournent en administrateur. `JOUER.cmd`, `MONDE-OUVERT.cmd`, `MONDE-OUVERT-DEBUG.cmd` et `SATELLITE.cmd` écartent eux aussi Twitch, chacun pour son seul lancement (Tom ne s'en sert pas quand il joue, 26/12). Un Godot lancé sans le jeton garde les deux calques.

**Petites fenêtres** (480×270, `shore-check.sh`, `world-check.sh`) : deux au plus, `window_small_take <qui> [garde en s]`. Elles suivent les mêmes règles que les captures : mêmes seuils de mémoire, rien pendant le parcours d'une ronde ni une mesure au calme. Agrandie par `SHORE_CHECK_SIZE`, la fenêtre prend une place de capture. `tour.sh`, même en petit, garde sa place longue.

**Pas de fenêtre légère à côté d'une pleine tant que l'alerte tient** (demande de Tom, 27/12 à 3 h 02 : « si c'est pas possible laisse comme d'hab »). L'erreur du pilote de 22 h 04 est tombée avec une petite fenêtre du monde ouvert (640 × 360) à côté d'une vue en 1080p : la petite taille ne protège pas, elle charge le même monde. Un gel arrêterait tout jusqu'au retour de Tom. Et le gain serait mince : les petites ont pris 17 % du temps de fenêtre de 22 h à 3 h. **À la place, une légère passe devant** (`window_small_take`) : elle double une pleine qui attend depuis moins de cinq minutes, jamais la ronde.

Modifier `window-token.sh` : écrire le nouveau à côté, puis `mv -f`. Bash lit un script au fil de son exécution ; réécrit sur place, il casse ceux qui le lisent. Toutes les copies se renvoient à celle de l'arbre principal : pour en essayer une, la poser dans un dépôt git vide.

## Tests longs : `tests-longs.sh` (27/12/2026)

Les tests Rust marqués `#[ignore]` ne passent ni dans la ronde ni dans `cargo test`. `bash scripts/tests-longs.sh` les joue tous, **une fois par demi-journée** (décision 139), en tâche de fond : l'essentiel de sa durée est de l'attente dans la file.

- **Où** : dans `out/verif/tree`, au commit de la dernière ronde, en release. La première fois sur un commit, il compile les programmes de test ; ensuite il les reprend tels quels. Il s'arrête de lui-même si Tom joue ou si une vérification veut l'arbre.
- **Quoi** : la liste vient des programmes, rien n'est écrit à la main. Un test dont la raison d'`#[ignore = "…"]` contient « mesure », « measure » ou « capture » est listé, pas joué (`--mesures` pour le jouer). Un test qui peut échouer ne porte donc pas ces mots. Les tests ignorés en debug seulement (`cfg_attr(debug_assertions, ignore…)`) sont joués aussi : la ronde compile en debug.
- **Ordre** : `real_maps_ten_seeds` (la faune sur dix planètes), puis du plus court au plus long.
- **Morceaux** : un passage dans la file, 5 min au plus, puis la place est rendue. Un test coupé à cette limite est rejoué seul et annoncé, coupé à 15 min ; ceux de plus de 5 min sont nommés dans le verdict.
- **Reprise** : relancer la même commande. Ce qui a réussi sur le même Rust n'est pas rejoué (`--rejouer` pour le faire quand même) ; un échec l'est.
- **Autres options** : `--liste` (l'état de chaque test, sans rien jouer), `--morceaux=<n>` (s'arrêter après n passages), un motif (les tests dont le nom le contient).

Verdict, en dernière ligne et dans `out/studio/tests-longs.log` : `TESTS-LONGS: PASS`, `FAIL` (code 1, avec les tests en échec ; message entier dans `out/studio/tests-longs/<commit>-<test>.txt`) ou `PARTIAL` (code 3, avec ce qui reste et la raison de l'arrêt). `REFUSED`, code 75 : la file a refusé (Tom joue, ou disque trop plein).

## Plusieurs agents dans une même copie de travail (décision 208, 27/12/2026)

Mesuré le 27/12 à 1 h : une copie neuve pèse 66 Mo, un dossier de compilation de 1 à 5 Go. Une cinquantaine de copies étaient ouvertes, 116 Go restaient sur le SSD, qui est aussi le disque de Windows. **Ce sont les dossiers de compilation qui coûtent** : cinquante, à 3 Go, rempliraient le disque.

**Une copie par lot assemblé, et une seule compilation, celle de la direction.**

1. La direction crée la copie du lot, `out/essaim/<direction>/<lot>/tree`, et écrit à côté `LOT.md` : un morceau par agent, avec la liste exacte de ses fichiers. Deux morceaux ne nomment jamais le même fichier.
2. Un fichier que plusieurs morceaux doivent toucher (`lib.rs`, `Cargo.toml`, `project.godot`, `open_world.gd`, une page de `docs/`) n'est à personne : chaque agent écrit les lignes à y mettre dans `<morceau>.md`, à côté de `LOT.md`, et la direction les pose à l'assemblage.
3. L'agent n'écrit que ses fichiers. Dans cette copie il ne lance **ni `cargo`, ni `cargo fmt --all`, ni Godot, ni aucune commande git qui écrit** (`add`, `commit`, `stash`, `checkout`, `reset`, `clean`) : chacune touche les fichiers des autres. Pour lire : `git diff -- <ses fichiers>`.
4. Il rend la main avec ses fichiers, ses lignes à poser et ce qui n'est pas prouvé.
5. La direction assemble : lignes communes, `bash scripts/uid.sh`, formatage, une compilation, les tests, puis une séance d'images. Un morceau qui casse : le mettre de côté (`git diff -- <ses fichiers> > <morceau>.patch`, puis rendre ces fichiers à la branche ; ses fichiers neufs se déplacent à la main), le rendre à son agent, commiter le reste.

Une copie de plus seulement si deux lots touchent les mêmes fichiers, ou pour un essai avant et après. Un dossier de compilation reste propre à sa copie : jamais partagé entre deux arbres.

**Seuils**, dits par `bash scripts/machine.sh` :

| Libre | Ce qui s'arrête |
|---|---|
| moins de 90 Go sur le SSD, ou de 12 Go de mémoire | `COPIE: NON` : ni copie ni agent de plus ; finir et ranger d'abord |
| moins de 80 Go sur le SSD | plus aucune compilation : la file refuse (`RUST: REFUSED`, code 75), la ronde comprise |
| moins de 8 Go de mémoire | ni compilation ni fenêtre ne part |

Cinq copies au plus par direction : le script donne le compte, il ne bloque pas.

**La file, avec des lots entiers** : une seule demande de lot en attente par direction, plus un passage court (moins de 2 min) s'il le faut. Un lot jamais compilé s'annonce avec `RUST_MINUTES=10`, sinon le journal écrit « DÉPASSE » à dix minutes ; ce mot n'arrête rien. **La séance d'images d'un lot** tient dans une prise de 10 min au plus, garde annoncée à sa vraie durée ; au-delà, rendre la fenêtre et revenir dans la file. Six nouveautés au plus par séance (décision 210) y tiennent : 244 prises relevées dans la nuit du 26 au 27/12, 70 s au milieu, 154 s pour les plus longues (une sur dix). Une nouveauté qui demande plus de 90 s, course ou nage, compte pour deux. Le monde ouvert met 30 à 40 s à se charger : grouper les vues dans une même partie. La ronde passe devant, mais ne coupe pas une séance commencée.

## Taille des fenêtres selon l'usage (idée de Tom, 23/12/2026)

| Usage | Taille | Comment |
|---|---|---|
| Preuve fonctionnelle : contrôle du monde ouvert de `verify-commit.sh` (`world-check.sh`), `tour.sh` quand on ne lit que le verdict | **480×270, par défaut** | rien à faire ; `WORLD_CHECK_SIZE=1920x1080` ou `TOUR_SIZE=…` pour changer |
| Captures à regarder ou à montrer à Tom | 1080p | `bash scripts/tour.sh <dossier> --shots-full` |
| Mesure de performance | 1080p, seule, jamais en petit | `perf-bench.sh` (inchangé) ; `tour.sh … --perf=<fichier>` repasse tout seul en 1080p |

- Les deux scripts jouent avec les réglages par défaut et une sauvegarde à part (`out/studio/tour-appdata`) : avec les réglages de Tom (« ultra », plein écran) le jeu repasse en plein écran en route, constaté sur un parcours lancé en 480×270 avec le `user://` commun.
- Essai du 23/12 à 1 h 40 : fenêtre vérifiée à 480×270 (zone cliente lue sur le processus), mêmes étapes, même verdict, 0 ligne d'erreur. **Gain en durée non mesuré** : neuf fenêtres Godot ouvertes, carte à 100 % et mémoire vidéo à 7,5 Go sur 8 ; les deux formats ont mis près de 4 min pour 12 s de rive. Relevés suivants : 38 à 45 s pour 20 s de rive ; pas de comparaison des deux tailles au calme. Le petit format ne réduit que le travail par pixel et la mémoire vidéo de la fenêtre ; sommets de l'herbe et scripts coûtent pareil.
- `shore-check.sh` ne confond plus lenteur et erreur : délai porté à 420 s, et si la rive a été jouée au moins 3 s sans ligne d'erreur quand le délai tombe, le contrôle est réussi avec la mention « machine chargée ».
