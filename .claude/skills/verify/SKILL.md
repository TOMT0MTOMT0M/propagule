---
name: verify
description: L'essai d'un jet de PROPAGULE en cinq minutes - Godot lit tout, le monde s'ouvre, une capture est regardée (ou les tests de la crate touchée) - et rend PASS, FAIL ou UNVERIFIED. Utiliser après l'écriture d'un jet et après chaque tour de correction.
---

Trois contrôles bon marché ont trouvé toutes les fautes de code des deux essais du 1er janvier (décisions 345 et 348). On ne lance rien d'autre pour un jet. Avant de lancer : `bash scripts/machine.sh`.

| Contrôle | Commande, depuis la copie du jet | Durée |
|---|---|---|
| **Godot lit-il tout ?** | `"${PROPAGULE_GODOT:-T:/tools/godot/4.8/Godot_v4.8-stable_win64_console.exe}" --headless --path godot --import > <journal> 2>&1`, puis chercher `SCRIPT ERROR`, `Parse Error`, `SHADER ERROR` dans le journal. Prendre la place par `. scripts/leger-token.sh; leger_token_take <qui>` | 30 s |
| **Le monde s'ouvre-t-il ?** | `bash scripts/world-check.sh 20` → `WORLD-CHECK: PASS` | 1 min |
| **Est-ce ce qu'on voulait ?** | une capture ou une courte série, regardée (`/capture`) | 3 min |

Selon le jet :

| Jet | À la place ou en plus |
|---|---|
| Règle Rust | `bash scripts/rust.sh build -p <crate>`, puis `bash scripts/rust.sh test -p <crate>` : **la seule crate touchée**. Si le pont change, sa compilation dans la copie, puis les trois contrôles |
| Menu, globe, cellule, éditeur | `bash scripts/headless-check.sh [--start=…]` au lieu de l'ouverture du monde |
| Son | lecture par Godot, puis `bash scripts/verif-fils.sh` (`FILS: PASS`) et un extrait déposé dans `out/studio/son/` |
| Un objet ou un corps seul | le banc du métier (`godot/props/_preview.gd`, banc des créatures) pour la capture |

Le premier import d'une copie neuve écrit quatre `ERROR:` de police : ce n'est pas une faute.

## Ce que tu ne lances pas

`verify-commit.sh`, `rust-tests.sh`, un parcours complet, la ronde, une mesure d'images par seconde. La ronde tourne une fois par jour, la nuit, par la session d'essai ; son verdict est dans `out/studio/rondes.log`. Aucune mesure de coût sans demande de Tom (décision 119).

## Verdict

- **PASS** : les contrôles du jet ont tourné et réussi. Dis lesquels.
- **FAIL** : la commande, la ligne utile du journal, le fichier et la ligne.
- **UNVERIFIED** : un contrôle n'a pas pu tourner (place refusée cinq minutes, fenêtre impossible). Dis lequel. Ce n'est pas un PASS.

Dis aussi ce que l'essai ne couvre pas : la nuit, l'aube, la portée, boire, manger, la chasse n'ont aucun parcours automatique. C'est Tom qui les essaie ; écris-le dans la page du système, « pas essayé ».

Un code de sortie 0 de Godot ne prouve rien : seul le journal compte. Sans affichage, aucune erreur de shader n'apparaît à l'exécution : c'est l'ouverture du monde qui les montre. Au plus cinq tentatives sur une même faute, puis explique le blocage.
