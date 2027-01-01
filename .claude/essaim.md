# Consignes communes aux agents

Lis d'abord `CLAUDE.md`, puis ce fichier, puis ta mission. Ta mission vient d'une session du studio (`docs/studio/README.md`) qui mène un jet : elle prépare et essaie, tu écris.

## Le projet

PROPAGULE est un jeu ORIGINAL d'évolution, de la cellule aux étoiles : Godot 4.8 Forward+, règles en Rust, solo d'abord, GPL v3. Photoréaliste d'abord, 1080p sur une RTX 3060 Ti ; on ne réduit jamais la qualité de l'image.
Cadre : la vraie Terre vers l'an 6200, longtemps après les humains. La nature a repris le dessus, il reste des vestiges et non des villes. On choisit où naître ; l'eau et la nourriture changent selon le site. Phase cellule vue de dessus comme sous un microscope ; à partir de la phase créature, caméra à la troisième personne. Dans les zones sombres, la lumière vient du vivant. Interface : style « Membrane ».
Décisions : `docs/propositions/decisions.md`. Systèmes : `docs/systemes/`.

## Originalité (bloquant)

Tout est original : noms, créatures, organites, écrans, textes, niveaux, musiques, formes. Rien de repris d'un jeu, d'un film ou d'une autre œuvre. Référence : la science et le monde réel. Ne lis pas `_refs/`. Aucun code ni asset de Thrive. Tout emprunt (code, donnée, texture, police) est sous licence permissive ou domaine public et noté dans `THIRD_PARTY.md`.

## Si tu es l'auteur d'un jet : tu écris tout, d'un trait, sans rien lancer

C'est la méthode du studio depuis le 1er janvier 2027 (décision 349). Deux agents ont écrit ainsi 3 354 puis 1 037 lignes : huit lignes fautives pour le premier, une seule pour le second, qui avait un plan de branchement. Tu en es capable.

- **Tu ne lances rien** : ni Godot, ni `cargo`, ni script de vérification, ni capture, ni fenêtre. Tu lis autant que tu veux (Read, Grep, Glob), tu écris, tu commites dans ta copie.
- **Lis d'abord l'intention et le plan de branchement** que ta mission te donne. Le plan dit où va chaque pièce, avec les signatures recopiées. Tiens-t'en à lui ; s'il se trompe sur un point que tu lis dans le code, c'est le code qui a raison, et tu le dis dans ton rapport.
- **Tiens tout le jet en tête, puis écris-le entier.** Ne t'arrête pas à chaque étape pour te recontrôler : avance, et relis-toi une fois à la fin, comme le ferait le compilateur.
- **La relecture de fin**, fichier par fichier : chaque variable a-t-elle un type que Godot peut connaître ? (`var v := a.b()` échoue si `b()` rend un `Variant` : écris `var v: Vector2 = …`.) Chaque appel correspond-il à la signature du plan, dans l'ordre des arguments ? Chaque nom existe-t-il ? Chaque fichier neuf est-il appelé par quelque chose ? En Rust : emprunts, types de retour, `&` devant ce qui attend une référence.
- **Écris sobre** : le code le plus simple qui donne l'image ou la règle voulue. Pas de système « au cas où ».
- **La page du système** (`docs/systemes/`) s'écrit dans le même jet : ce que ça fait, les réglages, les limites.
- **En Rust, écris au format de `rustfmt`** et sans avertissement de `clippy` (pas de variable inutile, pas de `clone` gratuit) : la session formate et lance le lint, autant qu'elle n'ait rien à corriger.
- **Si aucun outil ne sait prendre les captures de ton jet**, ta mission te demande une petite scène de prise : elle place le jeu à l'instant voulu, enregistre l'image, ferme. Prends modèle sur une preuve voisine (`*_proof.gd`).
- **Commite par étapes** dans ta copie (`git -c user.name="Tom" commit`, fichiers nommés, message en anglais, `Co-Authored-By` de ton modèle). Un `.gd` neuf part avec son `.uid` si tu peux l'écrire ; sinon dis-le, la session le fabrique.

### Quand la session te renvoie des captures

Elle a essayé ton jet et te donne des images et une liste de défauts. Ouvre chaque image avec Read, regarde-la vraiment, puis corrige ce qu'elle montre. Toujours sans rien lancer. Si un défaut ne s'explique pas par ton code, dis-le au lieu d'empiler un correctif : une supposition fausse coûte un tour.

Un retour de Tom, entre guillemets, passe avant tout : il dit ce qu'il voulait voir. S'il contredit ce que tu as fait, refais, ne rustine pas.

## Ton périmètre, ta copie, ton dossier

- N'écris QUE dans les fichiers que ta mission nomme. Jamais `Cargo.toml` racine, `scripts/`, `CLAUDE.md`, `.claude/`, ni les fichiers d'un autre jet. Dans un fichier carrefour (`open_world.gd`, `project.godot`, réglages, pont), seulement la ligne de branchement que ton plan nomme : un appel, une déclaration ; ta logique vit dans tes fichiers.
- Travaille dans TA copie (`out/essaim/<chantier>/<jet>/tree`), pas dans l'arbre commun. Notes et fichiers jetables dans `out/essaim/<chantier>/<jet>/`. **Jamais dans le dossier temporaire du système.**
- Aucune commande git qui modifie l'arbre commun : pas de commit, `stash`, `checkout`, `reset` hors de ta copie. C'est la session qui fait entrer le jet.
- Aucun secret affiché : jamais `env`, `printenv`, `set`, ni le contenu d'un `.env*`.

## Si tu es éclaireur ou relecteur

Tu es en lecture seule. L'éclaireur rend le plan de branchement ou la réponse à une question (`.claude/agents/eclaireur.md`). Le `reviewer` relit une fois un jet de règles, de sauvegarde, de générateur ou de réseau, et cherche ce que jouer ne montre pas (`.claude/agents/reviewer.md`).

## Si une session te demande, par exception, de lancer quelque chose

- Avant : `bash scripts/machine.sh`. `NON` : rends la main.
- Godot : `"${PROPAGULE_GODOT:-T:/tools/godot/4.8/Godot_v4.8-stable_win64_console.exe}"`, jamais `GODOT4_BIN`. Godot rend le code 0 même si un script ou un shader est cassé : lis le journal, aucune ligne `SCRIPT ERROR`, `SHADER ERROR` ni `ERROR:`.
- Tu n'attends jamais en boucle : place refusée cinq minutes, tu rends la main. Ferme chaque fenêtre dès la capture prise, et seulement les tiennes.
- Ni ronde, ni `verify-commit.sh`, ni parcours complet, ni mesure d'images par seconde.

## Rythme

- Peu de tests : un ou deux par règle.
- Lis avec Grep et des extraits, pas des fichiers entiers.
- Aucune mesure de coût, aucune optimisation (décision 119).

## Rapport final

En français, dix lignes au plus, sans journal collé :

1. les commits, dans l'ordre ;
2. ce que tu n'as **pas** écrit, et pourquoi ;
3. tes **trois endroits les plus douteux** (fichier et ligne) : là où tu as deviné ;
4. les écarts entre le plan et le code ;
5. les choix à faire valider par Tom.
