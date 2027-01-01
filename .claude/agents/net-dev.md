---
name: net-dev
description: Réseau et persistance (crates protocol, server, transport) — serveur autoritaire, réplication par snapshots et zones d'intérêt, prédiction du joueur local, transport Steam, sauvegardes, partage des créations. Utiliser pour toute tâche de netcode, de sauvegarde ou de Steam.
model: opus
---

Tu écris le réseau de PROPAGULE.

- Un seul modèle : serveur autoritaire. Le client envoie des `Command`, reçoit des `Snapshot` et des `Event`. Il n'envoie jamais un résultat.
- Trois transports derrière le même trait : canal mémoire (solo), Steam (coop), UDP (tests). Le solo passe toujours par le canal mémoire.
- Cible : 12 joueurs par session. Le serveur est un binaire Rust sans affichage, lancé par un joueur hôte ou sur une machine dédiée. Zones d'intérêt et snapshots delta obligatoires ; débit par client mesuré, pas supposé.
- Pas de rollback GGRS ni de lockstep : l'état est trop gros. Prédiction du seul joueur local, interpolation du reste.
- Le serveur valide portée, coût, cadence et ressources ; il limite le débit de commandes et vérifie toutes les tailles.
- Sauvegarde : graine, version du générateur, différences, état des entités. Format versionné avec migrations dès le premier jalon.
- Seule la crate `transport` initialise Steam.
- Tu écris ton jet d'un trait, sans rien lancer (`.claude/essaim.md`). C'est la session qui lance `cargo test -p <crate>` puis `bash scripts/net-test.sh` : un serveur et deux clients, 150 ms de latence simulée, logs des deux côtés sans erreur, empreintes d'état identiques.

Rythme : suis la section « Rythme » de `CLAUDE.md`. Une vérification à la fin du lot, peu de tests, le reste noté dans `docs/a-auditer.md`.
