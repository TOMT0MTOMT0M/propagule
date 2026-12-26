---
name: fin-de-lot
description: Clore un lot dans le studio PROPAGULE - vérifier qu'il est vraiment fini, commiter, documenter, une ligne au producteur. À utiliser par une direction à chaque fin de lot, et avant d'écrire à une autre session.
---

# Fin de lot

Chaque message reçu par une session lui fait relire tout son contexte. La règle : écrire dans les fichiers, parler peu.

## 1. Le lot est-il fini ?

Les six points de `CLAUDE.md` :

1. **Commité**, avec sa preuve écrite : quel barreau, quel verdict.
2. **Branché dans le jeu.** Un son, un objet, une règle ou un écran que rien n'appelle n'est pas fini. Si le branchement est chez une autre direction : écris-lui le point exact (fichier, fonction) dans son tableau, et marque le lot « non branché » dans le tien.
3. **Vu ou entendu** : image regardée, réglage vidéo noté, `juge` passé ou lancé pour ce qui se voit (le commit ne l'attend pas, ses défauts deviennent le lot suivant), trois `reviewer` lancés de front si le lot touche aux règles, aux sauvegardes ou au générateur ; extrait déposé dans `out/studio/son/` pour ce qui s'entend.
4. **Documenté dans le même commit** : page `docs/systemes/` du système, spec si la règle a changé, décision provisoire si tu as tranché.
5. **Ce qui manque est dit** : pas prouvé, pas essayé en jeu, pas mesuré.
6. **La copie de travail du lot est supprimée**, après le commit : `bash scripts/menage.sh --faire`. Il ne supprime que ce qui est déjà dans le projet et dit pourquoi il garde le reste ; s'il garde la copie de ton lot, lis la raison : c'est qu'un fichier de l'agent n'a pas été commité. Les images, notes et correctifs du lot (`out/essaim/<direction>/<lot>/`) restent. Avant de rendre la main, les images, films et extraits de ce dossier sont compressés : `bash scripts/compresser.sh out/essaim/<direction>/<lot>` (skill `/compresser`, décision 162) ; aucun film brut ne reste.

## 2. Commit

Fichiers nommés, jamais `git add -A`. `git -c user.name="Tom" commit`, message en anglais, `Co-Authored-By` du modèle qui a travaillé. Tu n'attends pas la ronde : elle vérifiera HEAD avant la prochaine version jouable. Lance tout de suite le lot suivant.

## 3. Tableau

`docs/studio/<direction>.md`, section « Reprise à neuf » en tête : fait et prouvé, fait non prouvé, non branché, en cours, reste à faire dans l'ordre, images à regarder.

## 4. Une ligne au producteur

`fait : <quoi>, <commit>, image : <chemin ou aucune>, preuve : <barreau et verdict, ou non>, branché : <oui/non>`

Rien d'autre. Pas d'accusé de réception, pas de « l'agent tourne encore », pas de récit. Blocage : une ligne qui dit ce qui bloque et ce que tu proposes.

## Entre directions

Dans les tableaux. Un message seulement pour une demande qui bloque, en une fois, avec le fichier et la fonction.

## Si la ronde casse sur ton commit

`dir-technique` te nomme le commit. Tu corriges ou tu retires dans l'heure, avant tout autre lot.

## Contexte à 70 %, ou fin de chantier

Plus rien qui tourne, « Reprise à neuf » à jour et commitée, correctifs non commités rangés sous `out/essaim/<direction>/`, puis une ligne « à vider » au producteur. Il vide la conversation et renvoie une consigne de départ : tu repars du tableau, mémoire vide.
