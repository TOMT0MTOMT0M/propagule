---
name: adr
description: Consigne une décision technique durable de PROPAGULE dans docs/adr/. Utiliser dès qu'on choisit une bibliothèque, une version, un format, un protocole ou une règle d'architecture.
argument-hint: <décision>
---

Écris `docs/adr/NNNN-titre-court.md` (numéro suivant le dernier), en français.

- **Statut** : proposé, accepté ou remplacé par NNNN.
- **Contexte** : le problème et les contraintes, avec ce qui a été mesuré.
- **Options** : chacune avec ses avantages, ses limites, sa licence et son activité (vérifiées sur le web le jour même).
- **Décision** : l'option retenue et pourquoi.
- **Conséquences** : ce que ça impose, ce que ça interdit.
- **Révision** : le fait précis qui ferait rouvrir la décision.

Une bibliothèque sans licence, sous licence non commerciale ou incompatible avec la GPL v3 ne peut pas être retenue. Un ADR qui change un invariant de `CLAUDE.md` reste « proposé » jusqu'à l'accord de Tom.
