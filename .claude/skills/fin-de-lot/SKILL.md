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

- `git pull --ff-only`, puis `git merge --no-ff jet/<chantier>-<jet>` (ou `git cherry-pick` des commits du jet si la branche a divergé) ;
- conflit sur un fichier d'un autre jet : tu ne tranches pas seul, une ligne au tableau et à sa session ;
- commits : fichiers nommés, `git -c user.name="Tom" commit`, message en anglais, `Co-Authored-By` du modèle qui a travaillé.

Puis une ligne à la session d'essai : « entré : `<commit>`, Rust changé : oui/non ». Elle pose la version jouable (dix minutes).

## 3. Ranger

- `bash scripts/menage.sh --faire <copie du jet>` : la copie part, les images et journaux restent sous `out/essaim/<chantier>/<jet>/`.
- Images compressées (`/compresser`).

## 4. Le tableau du chantier

`docs/studio/chantier.md`, la ligne de ton jet : étape « entré », commit, **ce que Tom doit essayer et comment** (touche, lieu, réglage), ce qui n'a pas été essayé.

## 5. Une ligne au producteur

`jet : <nom>, étape : entré, commit : <numéro>, image : <chemin ou aucune>, reste : <ce qui n'est pas fait ou pas essayé>`

Rien d'autre. Le producteur envoie l'image à Tom.

## 6. Ce qui ne se voit pas

Le jet touche aux règles du jeu, aux sauvegardes, au générateur ou au réseau : lance **un** `reviewer`, une fois, maintenant. Il ne retient pas l'entrée. Un défaut bloquant (le jeu ment, triche, perd une partie ou casse une autre règle) se corrige avant la version jouable suivante ; le reste va au tour suivant ou dans `docs/studio/reste-a-faire.md`.

## Si la ronde de nuit casse sur ton commit

La session d'essai te nomme le commit au matin. C'est ton premier travail du jour.

## Contexte à 70 %, ou fin de chantier

Plus rien qui tourne, ta ligne du tableau à jour et commitée, puis une ligne « à vider » au producteur. Il vide la conversation et renvoie une consigne de départ : tu repars du tableau, mémoire vide, avec un nom neuf.
