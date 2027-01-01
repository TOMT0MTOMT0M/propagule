---
name: verify
description: L'essai d'un jet de PROPAGULE en cinq minutes - le projet se lit (import, fils), le monde s'ouvre, une capture est regardée ; pour du Rust, format, lint et tests de la crate touchée - et rend PASS, FAIL ou UNVERIFIED. Utiliser après l'écriture d'un jet et après chaque tour de correction.
---

Trois contrôles bon marché ont trouvé toutes les fautes de code des deux essais du 1er janvier (décisions 345 et 348). On ne lance rien d'autre pour un jet. Avant de lancer : `bash scripts/machine.sh`.

| Contrôle | Commande, depuis la copie du jet | Durée |
|---|---|---|
| **Le projet se lit-il ?** | 1. `"${PROPAGULE_GODOT:-T:/tools/godot/4.8/Godot_v4.8-stable_win64_console.exe}" --headless --path godot --import > <journal> 2>&1`, puis chercher `SCRIPT ERROR`, `Parse Error`, `SHADER ERROR`. **Relance après chaque correction, jusqu'à un journal propre** : l'import ne dit pas tout en une fois (essai de la carte : quatre lignes fautives d'un script préchargé ne sont sorties qu'au passage suivant). 2. `bash scripts/verif-fils.sh` → `FILS: PASS` : il voit le calcul sans type qui ferme le jeu net, sans une ligne au journal, et que l'import ne voit pas. Place : `. scripts/leger-token.sh; leger_token_take "<chantier>-<jet>"` | 1 à 2 min |
| **Le monde s'ouvre-t-il ?** | `bash scripts/world-check.sh 20` → `WORLD-CHECK: PASS` | 1 min |
| **Est-ce ce qu'on voulait ?** | une capture ou une courte série, regardée (`/capture`) | 3 min |

**Une preuve existe déjà pour le système touché ?** Lance-la, elle seule. Elle voit ce que l'ouverture du monde ne joue pas (boire, manger, la nuit, la sauvegarde). Pour la trouver : `grep -rl "<nom du système>" godot --include=*_proof.gd`. **Lis son en-tête avant** : certaines se lancent par `--script` sans fenêtre (`UNDER-WATER`, `DRINK`), d'autres sont un nœud du jeu ouvert par une option (`LIFE` : `--life=<dossier>`), et plusieurs écrivent dans le dossier du joueur : pose toujours `APPDATA=<dossier du jet>/essai` devant la commande, pour ne jamais toucher la partie de Tom. Tu n'es pas tenu d'en écrire une neuve.

Selon le jet :

| Jet | À la place ou en plus |
|---|---|
| Règle Rust | `cargo fmt --all` (l'auteur n'a pas pu formater, et la ronde de nuit s'arrête au premier fichier mal formaté), puis `bash scripts/rust.sh clippy -p <crate> --all-targets -- -D warnings`, puis `bash scripts/rust.sh test -p <crate>` : **la seule crate touchée**. Les crates qui en dépendent, pont compris, sont compilées par la pose de la version jouable |
| Pont changé dans le jet | `bash scripts/rust.sh build --release --locked -p godot_bridge`, copie de `target/release/godot_bridge.dll` dans `godot/addons/propagule/bin/` de la copie, puis les trois contrôles |
| Sauvegarde, format de partie | en plus : `bash scripts/headless-check.sh` (2 min, il joue les preuves de panne des sauvegardes). La partie de Tom est commune à toutes les versions : dis « sauvegarde touchée » à la session d'essai, qui copie son dossier avant la pose |
| Menu, globe, cellule, éditeur | `bash scripts/headless-check.sh [--start=…]` au lieu de l'ouverture du monde |
| Son | lecture par Godot, puis `bash scripts/verif-fils.sh` (`FILS: PASS`) et un extrait déposé dans `out/studio/son/` |
| Un objet ou un corps seul | le banc du métier (`godot/props/_preview.gd`, banc des créatures) pour la capture |

Le premier import d'une copie neuve écrit quatre `ERROR:` de police : ce n'est pas une faute.

**Ce que la lecture ne voit pas** : un script que rien ne précharge (atteint par un `load()` en cours de jeu, par une scène ou par une preuve) peut rester cassé sans un mot, et une faute d'exécution ne sort qu'en jeu. Pour un fichier neuf de ce genre : `godot --headless --path godot --check-only --script res://<fichier>.gd`. C'est pour cela que la capture se prend **en jouant le chemin du jet**, pas ailleurs.

**Avant la fusion** : `git status` dans la copie ; les `.uid` neufs se commitent avec leur script (`bash scripts/uid.sh <fichier>` s'il manque). Un lancement de fil neuf (`WorkerThreadPool`, `Thread`) demande une ligne dans `scripts/fils.txt` : c'est la session qui l'ajoute, pas l'auteur.

## Ce que tu ne lances pas

`verify-commit.sh`, `rust-tests.sh`, un parcours complet, la ronde, une mesure d'images par seconde. La ronde tourne une fois par jour, la nuit, par la session d'essai ; son verdict est dans `out/studio/rondes.log`. Aucune mesure de coût sans demande de Tom (décision 119).

## Verdict

- **PASS** : les contrôles du jet ont tourné et réussi. Dis lesquels.
- **FAIL** : la commande, la ligne utile du journal, le fichier et la ligne.
- **UNVERIFIED** : un contrôle n'a pas pu tourner (place refusée cinq minutes, fenêtre impossible). Dis lequel. Ce n'est pas un PASS.

Dis aussi ce que l'essai ne couvre pas : la nuit, l'aube, la portée, boire, manger, la chasse n'ont aucun parcours automatique. C'est Tom qui les essaie ; écris-le dans la page du système, « pas essayé ».

Un code de sortie 0 de Godot ne prouve rien : seul le journal compte. Sans affichage, aucune erreur de shader n'apparaît à l'exécution : c'est l'ouverture du monde qui les montre. Au plus cinq tentatives sur une même faute, puis explique le blocage.
