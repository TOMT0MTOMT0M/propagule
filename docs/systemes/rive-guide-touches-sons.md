# Rive : guide, touches réassignables, sons

État au 22/12/2026. Commit `5342855`. Direction : jeu et interface (sons eux-mêmes : `dir-son`).

## Ce que ça fait

- **Touches réassignables** (options, « Touches », onglets « Dans l'eau » et « Sur la rive ») : clavier et manette. Une touche déjà prise est échangée : celle qui l'avait reprend l'ancienne. « Avancer » et les trois autres sens servent dans l'eau et à terre : l'échange se cherche dans les deux onglets, même quand un seul est montré, et peut passer par plusieurs gestes (« Bondir » sur Z à terre : « Avancer » prend Espace, et « Effort », dans l'eau, prend Z). Une action qui en a plusieurs (effort : A et RT ; avancer : Z et la flèche) ne montre que la première ; si l'on prend une autre, elle la perd sans rien reprendre. « Rétablir par défaut ». Échap ou Start annule l'attente (décision 49). « Crier » n'y est plus proposé jusqu'à la [spec 041](../specs/041-se-montrer.md) ; sa touche (V, Y) et le réglage enregistré marchent encore sur la rive.
- **Ce qui suit les touches réglées** : le guide de la cellule (`game/guide.gd`, `names`), effort, division et choix d'ébauche ; le Kyste (`editor/kyste.gd`), où l'on pousse un organite avec les touches de la nage, sur n'importe quelle manette. Son aide les nomme (« ZQSD », « WASD », « Flèches », « Stick G » ; « Comme nager » quand quatre noms sont trop longs). Les raccourcis du Kyste (Tab, Suppr, R ; LB, RB, X, Y) sont fixes ; la nage passe devant si elle prend l'un d'eux, l'aide ne le montre plus, et son bouton à l'écran reste.
- **Guide de la rive** : les phrases et les pastilles montrent la touche réellement assignée, clavier ou manette selon le dernier périphérique utilisé.
- **Sons** branchés sur l'ambiance : faune selon la graine, neige creusée et projetée, plongeon et première inspiration, atterrissage, s'ébrouer, ailes (claquement, battement, plané), souffle selon l'effort, mâcher, boire, se coucher, pas sur la pierre.
- Aussi dans ce commit : réglages d'image appliqués à la rive, cadrage plus stable en virage, nuits d'aurore plus claires.

## Où est le code

- `godot/ui/bindings.gd` (liste `GROUPS`, enregistrement dans `user://settings.cfg`), `godot/ui/bindings_menu.gd`.
- `godot/shore/controls.gd` : actions de la créature et valeurs par défaut.
- `godot/shore/shore_lines.gd` : phrases, avec `{act}`, `{run}`, `{jump}`, `{crouch}` ; `rank` (1 conseil, 2 événement, 3 danger) et `times`.
- `godot/shore/shore_feeding.gd` : manger et boire, visée de la bouche, petit pas, un son par geste.
- `godot/shore/shore_stage.gd` : `_say`, `_coach`, `_advise`, `KeyHud` (pastilles), appels `_ambience`.

## Ajouter

- Une phrase : une entrée dans `Lines.LINES`, puis `_say("id")`.
- Une action réassignable : une ligne dans `Bindings.GROUPS`, déclarée dans `shore/controls.gd` ou `project.godot`.

## Lancer

`godot --path godot -- --start=creature`.

Preuve des touches, sans fenêtre : `godot --headless --path godot --script res://ui/bindings_proof.gd`, avec un `APPDATA` d'essai dont le dossier porte `touches` dans son nom ; `BINDINGS: PASS`. Elle joue aussi le guide, le Kyste et le plein écran à confirmer. Elle passe par le vrai menu et refuse toute entrée écoutée par deux gestes d'un même onglet. Ce que l'eau et la terre partagent exprès (Espace et A : effort et bond ; RT : effort et course ; E et X : Kyste et manger ; Y : division et cri ; F : division et morsure) est écrit dans sa liste `WANTED`.

## Limites et non vérifié

- Une phrase du guide ou une carte d'ébauche déjà à l'écran garde l'ancien nom si l'on change la touche pendant la pause ; la suivante a le bon.
- Pilote automatique seulement. Sons jamais écoutés. Manette non essayée.
- Branchés depuis : point de pose des pas (une patte qui tressaute sur place ne resonne pas ; la patte se lit dans `rig.footfall_leg` pendant le signal, le son ne s'en sert pas encore), déterrer (`dig`, `unearth`, la bouche va au tubercule une seconde après), fuite des petites bêtes (`scurry`, placée gauche-droite), choc et raclement contre un obstacle (`bump`, `scrape`, à terre seulement ; de face, rien ne racle).
- **Manger et boire** (23/12) : tant que la touche tient, la créature pivote vers sa nourriture, avance ou recule d'un rien (vitesse négative, sans demi-tour), prend, mâche, avale ; `bite`, `chew`, `lap`, `swallow`, `drip_from_mouth` tombent sur ces instants. La règle compte à son rythme, le geste ne la ralentit pas. Gueule ouverte sans toucher plus de 2,5 s : abandon, sons uniques d'avant. Pont sans `BodyRig.reach` : la tête baisse, sons uniques. `--trace-senses` compte chaque instant (`meal_*`, `meal_delay` : appui à première prise).
- **Limites du repas** : première prise à 1,9 s de l'appui (le geste seul prend plus de 1,2 s) ; la règle dit « à l'eau » à 1 m de la berge théorique, même quand la rivière basse est à plus de 3 m : alors pas de geste, son unique. Pas de carcasse ni de coquillages essayés.
- La rive a son propre moteur de guide, distinct de `game/guide.gd`.
- `gdlint` signale `shore_stage.gd` (plus de 1000 lignes).
- Captures : `out/essaim/dir-jeu-rive/`.
