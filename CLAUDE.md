# PROPAGULE

Jeu d'évolution « de la cellule aux étoiles » : le joueur façonne une espèce (éditeur de créatures), la fait survivre dans un écosystème simulé, puis la mène à la tribu, à la civilisation et à l'espace. Rendu réaliste, solo et multijoueur jusqu'à 12 joueurs (coop ou espèces rivales sur la même planète), open source sous GPL v3, sortie Steam.

**Jeu original.** Aucun nom, créature, pièce d'éditeur, écran, texte, niveau, musique ni asset repris d'un jeu existant (Spore, Thrive ou autre). On étudie des mécaniques de genre, on ne recopie pas un jeu.

Le plan complet, les jalons et les décisions de départ sont dans `MASTER_PROMPT.md`. Les repos à réutiliser sont en annexe du master prompt.

## Carte du dépôt

- `crates/creature_core` : génome, format de recette, migrations, validation, statistiques. Rust pur, partagé avec le serveur.
- `crates/creature_mesh` : champ implicite, maillage, poids, UV, LOD. Rust pur, en tâches de fond.
- `crates/core_sim` : règles, ECS (`bevy_ecs` seul), écosystème, évolution, génération. Aucune dépendance à Godot.
- `crates/protocol` : `Command`, `Snapshot`, `Event`, versionnés.
- `crates/server` : boucle autoritaire, zones d'intérêt, sauvegardes.
- `crates/transport` : canal mémoire (solo), Steam (multijoueur), UDP (tests et serveur dédié).
- `crates/eco_sim` : populations par zone, prédation, mutations, spéciation (niveau L2). Rust pur.
- `crates/godot_bridge` : pont gdext. Seule crate qui dépend de Godot.
- `godot/` : rendu, interface, sons, éditeurs, contrôles. Aucune règle de jeu.
- `docs/propositions/` : design de la phase en cours et décisions prises (`decisions.md`). `docs/gdd/` : vision et recherche sur l'ouverture. `docs/specs/` : une spec par tâche. `docs/adr/` : décisions techniques. `docs/perf/` : budgets et mesures.
- `scripts/` : `verify.sh`, `smoke.sh`, `shot.sh`, `net-test.sh`.
- `tests/visual/` : images de référence.

## Invariants

- Les règles vivent en Rust. Godot lit l'état et l'affiche.
- Serveur autoritaire partout. Le solo est le même serveur, en local, par le canal mémoire : jamais d'accès direct à l'état depuis le client.
- Le client n'envoie que des `Command` et ne reçoit que des `Snapshot` et des `Event`.
- Déterminisme strict (entiers ou virgule fixe, PRNG Rust figé et versionné) pour la génération, la génétique, l'évolution et l'économie. Flottants admis pour le mouvement et l'animation : le serveur tranche.
- On transporte la recette d'une création (génome, 2 à 8 Ko, données pures), jamais son maillage, ni scène, ni script.
- Les stats d'une créature découlent de sa morphologie (masse, leviers, surface, coût métabolique), pas d'une liste de pièces.
- Tous les joueurs d'une session sont dans la même phase.
- Rendu photoréaliste mais jouable. Machine de référence : le PC de Tom, RTX 3060 Ti. Toute scène tient 60 images/s en 1080p sur cette carte, mesure à l'appui ; un effet qui fait passer sous ce seuil est réglé, allégé ou retiré.
- Version de Godot et de chaque crate figées (ADR 0001). Ne jamais les monter sans l'accord de Tom.

## Code tiers

Le jeu est open source sous GPL v3. Règle : **copier d'abord, écrire ensuite.** Avant d'écrire un système, cherche-le dans les repos de l'annexe du master prompt et reprends le code existant.

- Code réutilisable tel quel : MIT, BSD, Apache-2.0, MPL-2.0. Le code GPL d'un tiers, dont Thrive, ne se reprend pas tant que la question Steam n'est pas réglée (ADR 0003) : on peut s'inspirer de l'idée, pas du code. Garde les en-têtes de licence et note chaque emprunt dans `THIRD_PARTY.md` (nom, URL, licence, commit, fichiers repris).
- Assets : CC0 de préférence ; CC-BY avec crédit. Les assets de Thrive et Megascans ne se reprennent pas tant que leur licence n'a pas été lue et notée.
- Interdit : dépôt sans licence, licence « recherche » ou non commerciale, et tout ce qui vient d'un jeu propriétaire.
- Copier du code n'est pas copier un jeu : le nom, les créatures, les pièces, l'interface, les textes, les niveaux et la musique de PROPAGULE restent originaux, y compris vis-à-vis de Thrive.
- Aucun serveur MCP ni plugin sans l'accord de Tom.

## Commandes

- Vérification complète : `bash scripts/verify.sh` (rend PASS, FAIL ou UNVERIFIED).
- Tests Rust : `cargo test --workspace`
- Lint : `cargo clippy --workspace --all-targets -- -D warnings`
- Formatage : `cargo fmt --all` ; GDScript : `gdformat godot/` et `gdlint godot/`
- Scène de fumée : `bash scripts/smoke.sh` (Godot 4.8, voir ADR 0004 ; variable `PROPAGULE_GODOT`)
- Rendu de contrôle d'un maillage : `python scripts/render_obj.py <obj> <png> <titre>`
- Capture de rendu : `bash scripts/shot.sh <scène>` (avec fenêtre : `--headless` ne dessine rien)
- Test réseau : `bash scripts/net-test.sh` (un serveur, deux clients, empreintes d'état comparées)

Un code de sortie 0 de Godot ne prouve rien : un script ou un shader cassé sort quand même en 0. Seuls comptent les logs sans `SCRIPT ERROR`, `SHADER ERROR` ni `ERROR:`, et la ligne `SMOKE: PASS`.

## Définition de « fini »

- `scripts/verify.sh` rend PASS.
- Si la tâche se voit : une capture lue et comparée à la référence.
- Si elle touche au réseau : `net-test.sh` passe.
- Si elle touche au rendu : le budget de `docs/perf/` est tenu, mesure à l'appui.
- Le `reviewer` l'a relue contre sa spec.

## Façon de travailler

- Toute tâche part d'une spec dans `docs/specs/` (`/spec`). Toute décision durable : un ADR (`/adr`).
- Une branche et une PR par tâche. Jamais de commit direct sur `main`.
- On ne commence un jalon que si le précédent est fini et amusant seul.
- Skills du projet : `/spec`, `/adr`, `/verify`, `/boucle-qualite`, `/capture`, `/emprunt`, `/pont-gdext`, `/shader-godot`, `/test-reseau`, `/budget-perf`.
- Tout ce qui se voit est envoyé en image à Tom (`/capture`), à chaque étape visible.
- Délégation : simulation → `sim-dev`, créatures et planètes → `procgen-dev`, réseau → `net-dev`, rendu → `render-dev`, scènes et interface → `godot-dev`, décisions → `architecte`, exécutions → `test-runner`, relecture → `reviewer`, qualité du résultat → `juge`.
- Tout ce qui se voit ou se ressent (rendu, maillage, sensation de jeu) passe par `/boucle-qualite` : produire, vérifier, faire juger par le `juge`, corriger, jusqu'à ce qu'il soit satisfait (5 itérations au plus).

## Langue

Code, identifiants et messages de commit en anglais. Specs, ADR, docs et commentaires de haut niveau en français.

## Priorité : le solo d'abord (décision de Tom, 22/12/2026)

- Le multijoueur est mis de côté. Aucune tâche réseau, aucun test à plusieurs, aucun budget de débit à tenir pour l'instant.
- Une partie solo se joue contre des bots ; plus tard, de vrais joueurs prendront leur place sans changer le gameplay.
- On garde ce qui rend cet ajout simple : règles dans le serveur local, déterminisme, les bots passent par les mêmes commandes qu'un joueur.

## Polices

- Pour les polices seulement, la licence SIL OFL 1.1 est admise, vérifiée sur la page source et notée dans `THIRD_PARTY.md`. Jamais de police « gratuite pour usage personnel ».

## Rythme (décision de Tom, 22/12/2026)

Ne pas poser de questions à Tom : choisir ce qui est le plus logique, le noter dans `docs/propositions/decisions.md`, et continuer. Il corrige après coup en voyant le résultat.

Aller vite et économiser les tokens : moins de tests, quitte à corriger plus tard ou à lancer un audit.
- Une vérification par lot de travail (`bash scripts/verify.sh` une fois à la fin), pas après chaque changement.
- Boucle de qualité : 2 itérations au plus, une série de captures, le juge une seule fois par livraison visible.
- Pas de tests de sabotage, de mesures par variante ni de relecture systématique : les noter dans `docs/a-auditer.md` et les grouper dans un audit quand Tom le demande.
- On garde : les tests de déterminisme, `SMOKE: PASS`, et regarder soi-même chaque capture avant de l'envoyer.

## Références et modèles 3D

- Détail selon la taille du joueur : chaque couche de détail (pollen, micro-faune, grains, brins, traces fines) n'existe que dans la plage de taille où on peut la voir ; hors plage, elle est désactivée, pas seulement cachée.
- Avant tout travail visuel nouveau : `/reference` (photos réelles cherchées sur le web, fiche dans `docs/references/`).
- Tout est procédural par défaut. Si un modèle 3D fait main devient nécessaire : rester léger (peu de polygones, export GLB). L'outil « bob » voulu par Tom n'est pas installé : il ne publie qu'un exécutable Linux, à réévaluer (voir `docs/a-auditer.md`). Ne pas installer Blender ni un serveur MCP sans l'accord de Tom.

## Modèles des agents (décision de Tom, 22/12/2026)

Sonnet par défaut pour économiser les tokens : documents, recherches, relectures, interface, shaders courants, réglages. Opus seulement pour l'architecture, la simulation déterministe, le réseau et un rendu vraiment difficile. Haiku pour lancer des tests ou une recherche simple.
