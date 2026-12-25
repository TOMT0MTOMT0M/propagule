---
name: eclaireur
description: Envoyer l'éclaireur, l'aide extérieure d'une direction de PROPAGULE qui ne code pas le jeu - recherche web, lecture, mini-essai, choix entre deux pistes. À utiliser par une direction avant un lot sur une technique inconnue, après deux tentatives ratées, ou quand un agent bute sur une question.
---

# Éclaireur

L'éclaireur est un agent d'aide, en plus des deux agents qui produisent. Il répond à une question ; il ne touche pas au jeu. Sa définition : `.claude/agents/eclaireur.md`.

## Quand l'envoyer

- **Avant** un lot qui repose sur une technique que personne n'a encore pratiquée dans le projet (un type de shader, une fonction de Godot 4.8 ou de gdext, un procédé de génération).
- **Après deux tentatives ratées** du même défaut : on arrête d'essayer et on fait chercher la cause.
- **Pour trancher** entre deux pistes avant d'en coder une.
- **Pour une référence du monde réel** dont dépend un critère visible (à quoi ressemble vraiment une lisière, une gorge, une peau).

## Quand ne pas l'envoyer

- La réponse tient en deux ou trois appels d'outils : fais-le toi-même.
- Pour juger un résultat : c'est le `juge`.
- Pour écrire du code du jeu, même « juste un correctif ».
- En permanence, « au cas où » : un éclaireur sans question coûte des tokens pour rien.

## Comment

1. Écris **une** question, avec ce qui a été essayé, ce qui est exclu, et ce que tu feras de la réponse.
2. Lance l'agent `eclaireur` (Sonnet). S'il n'est pas dans ta liste d'agents, lance un agent généraliste en Sonnet en lui demandant de lire d'abord `.claude/agents/eclaireur.md` et de s'y tenir.
3. Un seul éclaireur à la fois par direction. Il ne compte pas dans la limite de deux agents qui produisent.
4. Sa note arrive dans `out/essaim/<direction>/eclaireur/<sujet>.md`. Lis son degré de certitude : un point « supposé » n'est pas un fait.
5. Si la réponse vaut pour d'autres directions, range-la dans `docs/references/` ou `docs/technique/` au commit du lot, et dis-le en une ligne au producteur.
