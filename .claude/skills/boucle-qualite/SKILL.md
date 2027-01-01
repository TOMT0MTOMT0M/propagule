---
name: boucle-qualite
description: Tours de correction sur captures - la session prend des images, écrit ce qui ne va pas, l'auteur du jet corrige sans rien lancer. Utiliser après l'essai d'un jet pour tout ce qui se voit, et pour porter un retour de Tom à l'auteur.
argument-hint: <jet>
---

# Les tours sur captures

Le code se devine, l'image non : chaque défaut visuel demande une capture. Mais une capture par tour suffit, et l'auteur n'a pas besoin de lancer le jeu (décisions 345 et 348 : sept défauts d'image ramenés à zéro en quatre tours d'une à trois minutes).

## Un tour

1. **Prendre** une capture ou une courte série aux instants qui comptent (`/capture`). Même lieu, même heure, même réglage d'un tour à l'autre.
2. **Regarder** toi-même, en pleine taille. Écris ce que tu vois, pas ce que le code devrait produire.
3. **Écrire les défauts**, trois au plus, du plus gênant au moins gênant. Pour chacun : l'image et l'endroit (« `sortie-4.jpg`, tiers bas : bande brune sous la ligne d'eau »), ce qu'on devrait voir à la place, et jamais la cause supposée. Ajoute ce qui est bon et ne doit pas bouger.
4. **Reprendre le même auteur** (SendMessage à l'agent du jet : il garde son contexte) avec les chemins des images et la liste. Il lit les images, corrige, commite, **sans rien lancer**.
5. **Réessayer** : Godot lit tout, une capture aux mêmes instants.

## Un retour de Tom

Il passe tel quel, dans ses mots, entre guillemets, avant ta propre lecture. Tom corrige l'intention (« ça fait dessin animé, la caméra c'est nos yeux ») : c'est ce qu'aucune capture ne t'aurait dit. Si son retour change l'intention, récris d'abord la page d'intention, puis donne-la à l'auteur.

## S'arrêter

- Plus de défaut sur les instants regardés : le jet entre (`/fin-de-lot`).
- **Quatre tours** faits : le jet entre avec ses restes écrits dans sa page, ou Tom tranche.
- Deux tours sans progrès sur le même défaut : l'approche est à revoir. Un éclaireur sur la cause (`/eclaireur`), pas un cinquième essai.

## Ce qui a changé

Plus de `juge` dans la boucle : la session regarde, Tom juge. Le `juge` ne sert que si Tom le demande, ou pour trier des images quand Tom est absent plus de deux heures. Pas de critères rédigés en plusieurs tours : l'intention d'une page suffit.

Dis toujours ce que les captures ne montrent pas : mouvement, nuit, autres lieux, coût.
