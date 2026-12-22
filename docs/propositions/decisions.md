# Décisions de design

Tom a délégué ces choix le 22/12/2026 : « les agents choisissent ce qui est le plus logique et le mieux ». Chaque décision ci-dessous suit la recommandation de l'agent qui a étudié la question. Toutes restent révisables par Tom.

| # | Question | Décision | Source |
|---|---|---|---|
| 1 | Par quelle phase commencer ? | La phase cellule (décision de Tom lui-même). | Tom |
| 2 | À plusieurs, quel mode par défaut ? | Une même lignée, un corps par joueur. Les lignées rivales sont une option de session. | `phase-cellule.md` §9 |
| 3 | Que perd-on à la mort ? | Ce qui n'a pas été transmis par division. On reprend une cellule sœur. | `phase-cellule.md` §7 |
| 4 | Où s'arrête le jalon 1 ? | Au quatrième palier. La grappe pluricellulaire et le final commun se prototypent à part. | `phase-cellule.md` §6 |
| 5 | Comment obtient-on un organite ? | Par le vécu : une épreuve ouvre des ébauches, on en garde une à chaque division. Ni achat ni pièce ramassée. | `phase-cellule.md` §4 |
| 6 | Qui peut manger qui ? | La fenêtre des bouches : ni trop gros ni trop petit. Elle protège les arrivants et laisse une place aux petits. | `phase-cellule.md` §4 et §9 |
| 7 | Comment pilote-t-on la cellule ? | Par direction voulue : la cellule active ses propulseurs pour s'orienter. Une cellule mal équilibrée dérive. | spec 001 |
| 8 | Version de Godot | 4.7.2, gdext 0.5.6. | ADR 0001 |
| 9 | Code de Thrive | Aucun portage ni copie tant que la question Steam n'est pas réglée. | ADR 0003 |
| 10 | Steam et GPL | Aucune crate du jeu ne dépend de Steamworks ; un petit programme séparé parlera à Steam. | ADR 0003 |
| 11 | Cible de rendu | Photoréaliste et jouable : 60 images/s en 1080p sur une RTX 3060 Ti (décision de Tom lui-même). | Tom |
| 12 | Où vivent les documents de design ? | Dans `docs/propositions/`. | orchestrateur |

## Reste à Tom, parce que personne d'autre ne peut le faire

- Écrire lui-même à l'équipe de Thrive s'il veut un jour reprendre leur code : leur projet refuse les messages rédigés par une IA.
- Faire relire la question GPL et Steam par un juriste avant toute sortie commerciale.
- Vérifier que les noms d'organites ne sont pas déjà pris par un autre jeu avant de les figer.
