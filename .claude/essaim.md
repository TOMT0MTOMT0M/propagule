# Consignes communes aux agents de l'essaim

Lis d'abord `CLAUDE.md` (surtout « Rythme »), puis ce fichier, puis ta mission.

## Le projet
PROPAGULE est un jeu ORIGINAL d'évolution, de la cellule aux étoiles : Godot 4.8 Forward+, règles en Rust, 1 à 12 joueurs, GPL v3. Rendu photoréaliste mais jouable : 60 images/s en 1080p sur une RTX 3060 Ti.
Cadre : la vraie Terre, longtemps après une catastrophe nucléaire survenue en 2200. La nature a repris le dessus, il reste des vestiges et non des villes. On choisit où naître ; l'eau et la nourriture changent selon le site. Phase cellule vue de dessus comme sous un microscope ; à partir de la phase créature, caméra à la troisième personne. Dans les zones sombres, la lumière vient du vivant (bioluminescence). Interface : style « Membrane » (voir `.claude/agents/hud-dev.md`).
Décisions : `docs/propositions/decisions.md`. Design de la phase cellule : `docs/propositions/phase-cellule.md`.

## Originalité (bloquant)
Tout est original : noms, créatures, organites, écrans, textes, niveaux, musiques, formes. Rien de repris d'un jeu, d'un film ou d'une autre œuvre. Référence : la science et le monde réel. Ne lis pas `_refs/`. Aucun code ni asset de Thrive. Tout emprunt (code, donnée, texture, police) doit être sous licence permissive ou domaine public et noté dans `THIRD_PARTY.md` (une ligne : nom, source, licence, usage).

## Références
Avant tout travail visuel nouveau, suis `.claude/skills/reference/SKILL.md` : cherche des photos réelles sur le web, note tes observations dans `docs/references/<sujet>.md`, puis fabrique. On s'inspire, on ne copie pas.

## Travailler à plusieurs
- Une douzaine d'agents travaillent en même temps. N'écris QUE dans ton périmètre. Ne touche jamais à `project.godot`, `Cargo.toml` racine, `scripts/`, `CLAUDE.md`, `.claude/`, ni au périmètre d'un autre.
- Aucune commande git qui modifie le dépôt. Pas de `git stash`, `checkout`, `reset`.
- Ne lance pas `scripts/smoke.sh` ni `scripts/verify.sh` (l'orchestrateur le fait une fois à la fin). Ne recompile pas le pont `godot_bridge`.
- Godot : `"${PROPAGULE_GODOT:-T:/tools/godot/4.8/Godot_v4.8-stable_win64_console.exe}"` (Godot 4.8 ; ne lis PAS `GODOT4_BIN`, qui pointe sur la 4.7.2 d'un autre projet), projet dans `godot/`. Lance TA scène directement (`--path godot res://...`), fenêtre brève, puis ferme-la. Godot rend le code 0 même si un script ou un shader est cassé : lis le log, aucune ligne `SCRIPT ERROR`, `SHADER ERROR` ou `ERROR:` ne doit venir de tes fichiers. Sans affichage (`--headless`) rien n'est dessiné : les captures demandent une fenêtre. Pour capturer, lis `scripts/shot.sh` et `godot/scripts/shot.gd` et réutilise le principe dans ton périmètre.
- D'autres fenêtres Godot tournent en même temps : ne mesure pas les images par seconde (résultat faussé). Vise un coût raisonnable par conception et écris « performance à auditer ».

## Rythme
- Peu de tests : l'essentiel seulement. Une vérification à la fin. Deux itérations visuelles au plus.
- Regarde toi-même chaque capture (outil de lecture d'image) avant de rendre, et juge-la franchement.
- Captures sous `out/essaim/<ton-nom>/` en 1920×1080.
- Au plus 5 tentatives sur un même problème, puis explique le blocage.

## Rapport final
En français, court : ce qui est fait, les chemins des 1 à 4 meilleures captures, ce qui est faible, ce qui est à auditer plus tard, les choix à faire valider par Tom.

## Charge de la machine (demande de Tom, 22/12/2026)

La carte graphique de Tom chauffe quand plusieurs fenêtres Godot tournent ensemble. Une seule fenêtre Godot à la fois par agent, fermée dès la capture prise ; `--max-fps 60` sauf pour une mesure de temps d'image ; runs courts. Ne ferme que les fenêtres que tu as lancées.

## Optimisation : plus tard (décision de Tom, 22/12/2026)

Pas de mesure de temps d'image ni d'optimisation pour l'instant. La grande optimisation se fera une fois tout intégré dans le jeu (chargement progressif, rien de chargé hors du champ de la caméra, etc.). Ne perds pas de temps à chronométrer : note seulement ce qui te paraît lourd.

## Fichiers temporaires (deux incidents le 22/12/2026)

Le dossier temporaire du système est partagé entre agents : deux fois, un agent a exécuté par erreur le script d'un autre. Écris tes scripts jetables dans `out/essaim/<ton-lot>/tmp/` avec un nom qui porte ton lot (pas `e.py`, `t.py`, `edit.py`), jamais dans `/tmp` ni `$TEMP`, et relis un script avant de le lancer.
