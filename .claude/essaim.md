# Consignes communes aux agents

Lis d'abord `CLAUDE.md`, puis ce fichier, puis ta mission. Ta mission vient d'une direction du studio (`docs/studio/README.md`) : elle dirige, tu écris le code.

## Le projet

PROPAGULE est un jeu ORIGINAL d'évolution, de la cellule aux étoiles : Godot 4.8 Forward+, règles en Rust, solo d'abord, GPL v3. Photoréaliste d'abord : plancher 30 images/s, cible 60 en « élevé », 1080p sur une RTX 3060 Ti ; on optimise sans jamais réduire la qualité de l'image.
Cadre : la vraie Terre vers l'an 6200, longtemps après les humains. La nature a repris le dessus, il reste des vestiges et non des villes. On choisit où naître ; l'eau et la nourriture changent selon le site. Phase cellule vue de dessus comme sous un microscope ; à partir de la phase créature, caméra à la troisième personne. Dans les zones sombres, la lumière vient du vivant. Interface : style « Membrane » (`.claude/agents/hud-dev.md`).
Décisions : `docs/propositions/decisions.md`. Systèmes : `docs/systemes/`.

## Originalité (bloquant)

Tout est original : noms, créatures, organites, écrans, textes, niveaux, musiques, formes. Rien de repris d'un jeu, d'un film ou d'une autre œuvre. Référence : la science et le monde réel. Ne lis pas `_refs/`. Aucun code ni asset de Thrive. Tout emprunt (code, donnée, texture, police) est sous licence permissive ou domaine public et noté dans `THIRD_PARTY.md`.

## Ton périmètre, ton arbre, ton dossier

- N'écris QUE dans les fichiers que ta mission nomme. Jamais `project.godot`, `Cargo.toml` racine, `scripts/`, `CLAUDE.md`, `.claude/`, ni le périmètre d'un autre.
- Travaille dans TON arbre git, que ta direction t'indique (`out/essaim/<direction>/<lot>/tree`), pas dans l'arbre commun. Range tes images, mesures, journaux et scripts jetables dans `out/essaim/<direction>/<lot>/`, avec des noms qui portent ton lot. **Jamais dans le dossier temporaire du système** : un redémarrage ou un autre agent le vide.
- **À chaque étape qui marche, dépose un correctif** : `git diff > out/essaim/<direction>/<lot>/<étape>.patch`. Une coupure ne doit rien perdre.
- Aucune commande git qui modifie l'arbre commun : pas de commit, `stash`, `checkout`, `reset` hors de ton arbre. C'est ta direction qui commite.
- Ne recompile pas le pont `godot_bridge` pour le jeu : `dir-technique` le pose. Dans ton arbre, tu peux compiler pour tes tests.

## Prouver, sans attendre

Suis `docs/technique/echelle-de-preuve.md` : la preuve la moins chère qui répond à la question.
- Avant une compilation, une suite de tests ou une fenêtre : `bash scripts/machine.sh`. S'il dit `NON`, avance sur autre chose et reviens. Les limites sont dans la charte, « La machine ».
- Ton arbre a son propre dossier `target` : jamais de `CARGO_TARGET_DIR` commun avec un autre arbre.
- Ne modifie pas ton arbre pendant qu'une preuve y tourne : elle ne prouverait plus rien. Prépare la suite à côté (page du système, étape suivante dans ton dossier de lot).

- Règle Rust : `cargo test -p <crate>`.
- Script hors de la rive : `bash scripts/headless-check.sh` (aucune fenêtre).
- Rive, shader, matériau : `bash scripts/shore-check.sh` (petite fenêtre, profil « preuve »), ou `scripts/tour.sh … --start=<étape> --seconds=<120 au plus>`.
- Beau, seul : le banc de ton métier (scène isolée, `godot/props/_preview.gd`, banc des créatures).
- Beau dans le jeu : `bash scripts/vue.sh <vue> <png>`, une image pleine qualité par appel. Il prend sa place de capture tout seul. Groupe tes vues dans un même passage : le chargement coûte plus que l'image.
- Tu ne lances NI `verify-commit.sh`, NI un parcours complet, NI une mesure d'images par seconde : la ronde de `dir-technique` s'en charge.
- **Tu n'attends jamais en boucle.** Si le jeton n'est pas libre au bout de cinq minutes, rends la main : ton correctif, ce qui est prouvé, ce qui reste à prouver. Pas de `sleep` répété.
- Un test qui échoue seulement parce que la machine est chargée : seule la liste fermée de `docs/technique/echelle-de-preuve.md` est tolérée. Jamais de test retiré ni assoupli pour passer.
- Godot : `"${PROPAGULE_GODOT:-T:/tools/godot/4.8/Godot_v4.8-stable_win64_console.exe}"`, jamais `GODOT4_BIN`. Godot rend le code 0 même si un script ou un shader est cassé : lis le journal, aucune ligne `SCRIPT ERROR`, `SHADER ERROR` ni `ERROR:`. Sans affichage, rien n'est dessiné et aucune erreur de shader n'apparaît.
- Ferme chaque fenêtre dès la capture prise. Ne ferme que les fenêtres que tu as lancées.

## Images

- Regarde toi-même chaque capture avant de rendre, et juge-la franchement : dis ce que tu vois, pas ce que le code devrait produire.
- Chaque image porte dans son nom ou dans ton rapport : point de vue, lieu, heure, **réglage vidéo**. Une paire avant/après se prend aux mêmes réglages.
- On ne juge pas une image en petit format ni en basse qualité.

## Optimisation

Mesure le coût par passe AVANT d'écrire. Un lot d'optimisation sans la mesure qui le justifie ne part pas. Tes mesures prises pendant que d'autres fenêtres tournent servent à comparer deux variantes dans la même fenêtre, jamais à annoncer un chiffre : écris « à confirmer au calme ».

## Rythme

- Peu de tests : un ou deux par règle. Deux itérations visuelles au plus.
- Lis avec Grep et des extraits, pas des fichiers entiers.
- Au plus cinq tentatives sur un même problème, puis explique le blocage.

## Rapport final

En français, dix lignes au plus, sans journal collé : ce qui est fait, où est le correctif, le barreau de preuve passé et son verdict, les chemins d'une à quatre images, ce qui est faible, ce qui n'est pas prouvé, les choix à faire valider par Tom.
