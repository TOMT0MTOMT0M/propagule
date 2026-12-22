---
name: fin-de-lot
description: Clore un lot dans le studio PROPAGULE en dépensant le moins de tokens possible - commit, tableau, une seule note courte au producteur. À utiliser par une direction à chaque fin de lot, et avant d'écrire à une autre session.
---

# Fin de lot, sans gaspiller

Chaque message reçu par une session lui fait relire tout son contexte (200 000 à 300 000 tokens en fin de journée). Un « bien reçu » coûte donc autant qu'un vrai travail. La règle : écrire dans les fichiers, parler peu.

## À la fin d'un lot

1. Regarder l'image ou le résultat (une paire avant/après suffit), puis commiter les fichiers nommés.
2. Mettre à jour la page du système et `docs/studio/<direction>.md` (état, restes, demandes aux autres). Ne pas relancer `verify-commit.sh` si HEAD est déjà couvert par un `out/verif/pass-*.txt`.
3. Envoyer **une seule note** au producteur, huit lignes au plus :
   - `FAIT` : le lot, son commit.
   - `PREUVE` : ce qui a été vérifié, et comment (vu, mesuré, rapporté par l'agent).
   - `IMAGE` : un ou deux chemins à montrer à Tom.
   - `RESTE` : ce qui est faible ou pas fait.
   - `ENSUITE` : le lot suivant et son heure de retour.

## Ce qu'on n'envoie plus

- Pas d'accusé de réception (« noté », « bien reçu », « rien à faire »).
- Pas de note pour redire une note déjà envoyée.
- Pas de message d'une direction à une autre pour informer : l'écrire dans son tableau, et dans `docs/studio/pont.md` pour le pont. On n'écrit à une autre direction que pour une demande qui bloque, en une fois, avec le fichier et la fonction.
- Pas de note intermédiaire « l'agent tourne encore ».

## Agents

- Sonnet par défaut, Haiku pour chercher, Opus seulement pour un débogage sur plusieurs fichiers ou du Rust délicat.
- Pas d'agent « juge » séparé : la direction regarde elle-même l'image.
- Consigne à chaque agent : lire avec Grep et des extraits, pas de fichier entier ; rapport final de dix lignes au plus, sans journal collé.

## Quand le contexte de la direction dépasse 70 %

Écrire l'état complet dans `docs/studio/<direction>.md` (ce qui est commité, en cours, à faire, pièges), commiter, et le dire au producteur : il videra la conversation de la session et lui renverra une consigne de départ : elle repartira de ce tableau, mémoire vide. Même chose à chaque fin de chantier.
