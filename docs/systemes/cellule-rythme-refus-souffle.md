# Cellule : rythme, refus de manger, essoufflement

État au 22/12/2026. Commits `54162d2` (règles), `26c2206` (affichage). Règle : [spec 009](../specs/009-regles-cellule-complements.md), section « Rééquilibrage du 22/12/2026 ». `RULES_VERSION` = 3.

## Ce que ça fait

**Rythme adouci** (après l'essai de Tom) : allure plus lente, proies repérées de moins loin, plus de grains (3 900, repousse 8 par pas), le corps digère un peu par lui-même, un tiers de la matière digérée rendu en énergie au joueur.

**Refus de manger.** Une cellule en avale une autre seulement si son rayon vaut entre un cinquième et quatre cinquièmes du sien. Au contact, des mots près de la cellule disent pourquoi :

| Code | Message |
|---|---|
| 1 | Trop grosse pour ta bouche (en rouge-orangé si elle menace) |
| 2 | Trop petite : elle file hors de ta bouche |
| 3 | De ta lignée : elle ne se mange pas |
| 4 | Protégée : elle vient de naître |

Un message reste 2,4 s. La même raison ne revient pas avant 5 s, la même cellule pas avant 12 s.

**Essoufflement.** Poursuivre la même proie fait baisser la poussée ; après 4 s elle tombe à 60 % pendant 6 s et une cellule sauvage renonce. Même règle pour le joueur. L'écran dit « Le souffle faiblit » (à partir de la moitié de la poursuite) puis « À bout de souffle ».

## Où est le code

- Règles : `crates/core_sim/src/rules.rs` (`size_refusal`, `MealRefusal`, `breath`, `CHASE_LIMIT`, `WINDED`, `WINDED_VIGOR`, `too_small`), `world.rs` (`pursue`), `world/lineage.rs` (`meal_refusal`), `behavior.rs`, `motion.rs`.
- Pont : `crates/godot_bridge/src/lib.rs` donne `refusal`, `winded`, `chase` (demandes P11 et P12 de [pont.md](../studio/pont.md)).
- Affichage : `godot/game/cell_notes.gd` ; détection du contact dans `godot/game/game_world.gd`.
- Bots : `crates/server/src/bot.rs` (leur propre abandon de poursuite).

## Lancer et vérifier

- Règles : `cargo test -p core_sim` (`tests/rules.rs`, `tests/complements.rs`).
- Affichage : `godot --path godot --windowed --resolution 1920x1080 res://ui/notes_proof.tscn -- --out=<dossier> [--night]`. Essai d'essoufflement sans imitation : `res://ui/breath_proof.tscn` (fichier pas encore commité).

## Limites et non vérifié

- Toutes les valeurs sont provisoires. Non rejoué à la main depuis le rééquilibrage.
- Restent à régler : essoufflement quand le joueur chasse, coût de l'effort répété, énergie sur les sites froids ou pauvres.
- Coût des pastilles (budget de 1 ms) : non mesuré.
- Le `juge` n'a pas été lancé sur ce lot.
- Captures : `out/essaim/dir-jeu-hud-cellule/`.

## Coût de l'affichage (`1c12b8b`, 23/12)

`game/game_world.gd` lit le joueur une seule fois par image, garde les traits de nourriture au lieu de les redemander, et n'envoie les couleurs constantes qu'une fois. Image et règles inchangées. Non fait exprès : regrouper les instances dans `multimesh.buffer`.
