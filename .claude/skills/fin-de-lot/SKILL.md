---
name: fin-de-lot
description: Faire entrer un jet dans le jeu - contrôles passés, page du système, commit sur la branche de travail, version jouable, tableau du chantier, une ligne au producteur. À utiliser par une session à la fin de chaque jet.
---

# L'entrée d'un jet

Un jet entre dès qu'il tient debout. Il n'attend ni Tom, ni relecture, ni ronde : Tom essaie dans la version jouable, et ses retours font un tour de plus.

## 1. Peut-il entrer ?

1. **Les trois contrôles passent**, dans la copie du jet : Godot lit tout, le monde s'ouvre, les captures ont été regardées (`/verify`). Pour du Rust : les tests de la crate touchée.
2. **Branché dans le jeu** : rien que le joueur ne puisse atteindre. Une pièce que rien n'appelle n'existe pas.
3. **La page `docs/systemes/`** dit ce que le jet fait, ses réglages, ses limites, et en clair **ce qui n'a pas été essayé** (nuit, mouvement, autre lieu, coût).
4. Une décision prise à la place de Tom est dans `docs/propositions/decisions.md` (provisoire). Prends le numéro au moment du commit, après `git pull --ff-only` : deux sessions ont pris le même le 1er janvier.

## 2. Entrer

Dans l'arbre principal `T:\propagule`, sur la branche de travail :

- si d'autres entrées sont passées depuis la coupe de ta copie : d'abord, dans la copie, `git merge <branche de travail>` puis la lecture par Godot ; c'est là que deux jets se marchent dessus ;
- `git pull --ff-only`, puis `git merge --no-ff jet/<chantier>-<jet>`. Pas de `cherry-pick` : le ménage ne reconnaîtrait plus la copie comme entrée ;
- **annonce ton entrée à la session d'essai AVANT de fusionner**, et attends sa réponse « la place est libre » : une entrée, une pose, puis la suivante. Le 1er janvier, deux entrées passées à huit minutes d'écart ont dû être posées ensemble, sans savoir laquelle serait fautive ;
- un fichier carrefour (`open_world.gd`, `open_herds.gd`, `project.godot`, réglages, pont) : dans l'ordre du tableau ;
- rien ne traîne sans commit dans l'arbre principal (git refuse la fusion sinon) ;
- conflit : **`git merge --abort` d'abord**, l'arbre commun ne reste jamais en fusion ; tu règles le conflit dans ta copie (en y ramenant la branche de travail), et s'il touche le fichier d'un autre jet, une ligne à sa session ;
- commits : fichiers nommés, `git -c user.name="Tom" commit`, message en anglais, `Co-Authored-By` du modèle qui a travaillé.

Puis une ligne à la session d'essai : « entré : `<commit>`, Rust changé : oui/non ». Elle pose la version jouable (dix minutes). **Si la pose échoue sur ton entrée**, tu corriges dans le quart d'heure ou tu la retires (`git revert -m 1 <commit de fusion>`) : aucune autre entrée ne passe entre-temps.

## 3. Ranger

- `bash scripts/menage.sh --faire <copie du jet>`, **toujours avec le chemin** : la copie part, la branche `jet/…` reste, les images et journaux restent sous `out/essaim/<chantier>/<jet>/`.
- Images compressées (`/compresser`).

## Reprendre un jet entré

- **Retour de Tom, ou défaut trouvé par la relecture** : `git worktree add out/essaim/<chantier>/<jet>/tree jet/<chantier>-<jet>` (sans `-b` : la branche existe), `git merge <branche de travail>` dans la copie, un tour avec le même auteur, nouvelle entrée.
- **Auteur perdu** (conversation vidée, programme arrêté) : un auteur neuf, avec l'intention, le plan et le diff du jet (`git diff <base>...jet/<chantier>-<jet>`).
- **Jet retiré par `git revert`** : pour le faire rentrer, annule d'abord l'annulation (`git revert <commit du revert>`), puis fusionne la correction. Sinon git tient les anciens commits pour déjà entrés et ne ramène que la correction.

## 4. Le tableau du chantier

`docs/studio/chantier.md` : la ligne de ton jet (étape « entré », commit), et **une ligne dans « À essayer par Tom »** : ce qui est neuf, comment y aller (lieu, touche, réglage, commande de départ), ce qui n'a pas été regardé.

## 5. Une ligne au producteur

`jet : <nom>, étape : entré, commit : <numéro>, image : <chemin ou aucune>, reste : <ce qui n'est pas fait ou pas essayé>`

Rien d'autre. Le producteur envoie l'image à Tom.

## 6. Ce qui ne se voit pas

Le jet touche aux règles du jeu, aux sauvegardes, au générateur ou au réseau : **un** `reviewer`, une fois. Il part **dès que le jet est écrit**, à côté de l'essai, pas après l'entrée : le 1er janvier, une règle entrée à 17 h 03 a montré à la relecture de 17 h 21 une bête cachée qui mordait sans être vue. L'entrée ne l'attend pas ; seul un défaut **bloquant déjà rendu** la retient (le jeu ment, triche, perd une partie ou casse une autre règle). Le reste va au tour suivant ou dans `docs/studio/reste-a-faire.md`.

## Si la ronde de nuit casse sur ton commit

La session d'essai te nomme le commit au matin. C'est ton premier travail du jour.

## Contexte à 70 %, ou fin de chantier

Plus rien qui tourne, ta ligne du tableau à jour et commitée, puis une ligne « à vider » au producteur. Il vide la conversation et renvoie une consigne de départ : tu repars du tableau, mémoire vide, avec un nom neuf.
