---
name: jet
description: Mener un jet de PROPAGULE du plan à l'entrée - intention, plan de branchement par un éclaireur, écriture d'un trait par un seul auteur qui ne lance rien, essai en cinq minutes, tours sur captures. À utiliser par une session pour toute nouveauté, à la place de l'ancienne suite spec, agents de front, juge, relectures.
argument-hint: <nom du jet>
---

# Un jet

Méthode de la charte (`docs/studio/README.md`, décision 349). Elle vient de deux essais du 1er janvier 2027 : 1 037 lignes écrites sans rien lancer, une seule ligne fautive. Ce qui a compté : toute la réflexion avant l'écriture, un seul auteur, des contrôles bon marché après.

Tu es la session qui mène le jet. Tu n'écris pas le code : tu prépares, tu essaies, tu regardes.

## 1. L'intention (10 min)

Une page, dans `docs/systemes/<système>.md` ou dans la spec du chantier :

- ce que le joueur **voit et fait**, temps par temps (« il tient Ctrl, le corps bascule, l'œil passe la ligne d'eau, l'image se trouble une demi-seconde… ») ;
- **l'image voulue, décrite**, avec les mots de Tom quand il en a donné : c'est là que les deux essais ont failli (« la caméra, c'est nos yeux qui sortent de l'eau », pas « un effet de sortie d'eau ») ;
- ce qu'on ne fait pas ;
- les réglages laissés au joueur.

Si l'intention est floue, c'est le moment de chercher (`/reference`) ou de trancher et noter (`docs/propositions/decisions.md`, provisoire). Pas après.

## 2. Le plan de branchement (10 min, un éclaireur)

Lance un agent `eclaireur` ou `architecte` (Opus), **en lecture seule**, avec l'intention. Il rend `out/essaim/<chantier>/<jet>/branchement.md` :

- chaque fichier à toucher ou à créer, et pourquoi ;
- pour chaque point de branchement : fichier, ligne, **signature recopiée telle quelle**, qui l'appelle et quand ;
- l'ordre d'une image ou d'un pas de règle, là où le jet s'insère ;
- les conventions du code voisin (typage, noms, réglages, sauvegarde, `.uid`) ;
- les pièges connus (une douzaine au plus), tirés des pages de systèmes et des commentaires ;
- ce qu'il n'a pas pu vérifier.

**Contrôle dix lignes au hasard** (fichier, numéro, texte) avant de passer la suite. Un plan faux coûte plus qu'aucun plan.

## 3. Le jet (20 à 40 min, un seul auteur)

Crée la copie : `git worktree add -b jet/<chantier>-<jet> out/essaim/<chantier>/<jet>/tree HEAD`. Si le jet est en GDScript seul, copie-y la DLL du pont de la dernière version jouable : aucune compilation.

Lance **un** auteur (agent du métier, Opus). Sa consigne contient :

- l'intention, entière ;
- le chemin du plan de branchement, à lire en premier ;
- sa copie de travail, les fichiers permis ;
- **« Tu ne lances rien : ni Godot, ni cargo, ni script, ni capture. Tu lis autant que tu veux. Écris tout le jet d'un trait, relis-toi comme le ferait le compilateur (types, noms, signatures contre le plan), commite par étapes dans ta copie. »** ;
- la page du système à écrire dans le même jet ;
- ce qu'il rend : la liste des commits, ce qu'il n'a pas écrit, ses trois endroits les plus douteux.

Jamais deux auteurs sur le même fichier. Un jet de plus de 3 000 lignes se coupe en deux.

## 4. L'essai (5 min, toi)

`/verify` : Godot lit tout (30 s), le monde s'ouvre (1 min), une capture regardée (`/capture`). Pour du Rust : `cargo build`, puis `cargo test -p <crate>`.

Une faute de code : corrige-la toi-même si elle tient en quelques lignes, dans un commit à part, et note-la (c'est la mesure de la méthode). Sinon, rends-la à l'auteur.

## 5. Les tours sur captures

`/boucle-qualite` : tu écris ce qui ne va pas sur les images, tu **reprends le même auteur** (SendMessage, il garde son contexte), il corrige sans rien lancer, tu reprends une capture. Un tour : une à trois minutes d'écriture. Quatre tours au plus.

## 6. L'entrée, puis Tom

`/fin-de-lot`. Le jet n'attend ni Tom, ni relecture, ni ronde. Tom joue ; ses retours, dans ses mots, font un tour de plus.

Un jet qui touche aux règles, aux sauvegardes, au générateur ou au réseau : lance **un** `reviewer`, une fois, pendant que Tom joue.

## Ce que tu ne fais pas

Pas de `juge` d'office, pas de seconde relecture, pas de mesure de coût, pas de ronde, pas de suite Rust complète, pas de spec en plusieurs tours, pas trois agents sur le même jet.
