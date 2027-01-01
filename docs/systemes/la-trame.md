# La Trame : règles de composition de la créature

État au 22/12/2026. Commits `1aa32e4`, `5f44470`. Règle : [spec 011](../specs/011-la-trame-editeur-de-creature.md), section « Finitions des règles » pour les prix.

**L'écran (`godot/editor/trame*`) est branché dans le jeu** : il s'ouvre à la sortie de l'eau. Voir « Dans le jeu » et « L'écran ».

## Ce que ça fait (règles)

- **Budget d'étoffe** : 100, jusqu'à 130 selon le palier, le surcroît et les réserves de la cellule.
- **Penchants** : la cellule offre un régime (mêle-tout à partir de 25 % de proies dans la matière mangée), une bouche sans faim en plus (Cornue), une vue de nuit + 15 % (Braise), un sens (ouïe, flair ou yeux en avant).
- **Prix** : corps hérité 60 ; bouche agrandie jusqu'à 16, yeux jusqu'à 18 pour 130 % (moitié sur un site sombre), seconde paire 18, régime contraire 16. Placer est gratuit. Un corps trop cher est refusé (`accept`).
- **Entretien** : grossir et ajouter donne faim plus vite.
- **Squelette et chair** (23/12, valeurs provisoires ; appelée par le pont dès que la DLL la porte, voir « Replis sans pont »), tableau ci-dessous.
- **Étoffe non dépensée** : jusqu'à 15 % de réserves au départ (`spare`, `Shore::stock`).
- **Sur la rive** (`set_build`, `look`) : la vue et l'ouïe décident quand un chasseur est signalé ; la bouche, la portée et la vitesse à manger ; le régime, ce qui nourrit (œufs, charogne). Sans `Build`, la rive est inchangée. L'annonce avant une attaque est la même pour tous les corps.

### Prix et faim du squelette et de la chair

Étoffe / faim en plus (%), par cran. Hérité et cran du milieu : 0 / 0. Mesures : une cellule par famille, un choix à la fois.

| Choix | Modeste | Fort | Ce que le corps mesuré compte déjà (cran fort, quatre familles) |
|---|---|---|---|
| Corps | petit 0 / − 4 | grand **18** / + 8 | pointe + 15 %, hauteur d'œil et portée + 35 % ; masse x 2,45 |
| Pattes | courtes 0 / − 1 | longues **16** / + 2 | pointe + 16 à 23 %, saut + 23 à 44 %, creuse + 48 à 63 % ; bouchée − 10 à − 34 % |
| Muscles | fins 0 / − 1 | forts **16** / + 3 | pointe + 6 à 16 %, saut + 26 à 95 %, creuse + 66 à 103 % ; bouchée − 21 à − 34 % |
| Corpulence | sèche 0 / + 3 | ronde **6** / − 3 | nage − 5 à + 17 % ; creuse − 33 à − 64 %, bouchée − 29 à − 42 % |
| Cuir | nu 0 / 0 | épais et plaques 0 / 0 | pointe − 3 à − 12 %, saut − 7 à − 19 % ; aucun avantage |

- **Rien n'est compté deux fois.** Course, saut, souffle, nage, creusement, chute et bouchée viennent de la morphologie (`Capabilities`). La faim de la rive (`Shore::appetite`) ne lit que le régime et l'entretien, jamais la masse : c'est la seule chose ajoutée ici, environ 1 % pour 12 % de dépense au repos mesurée.
- **La corpulence va à l'inverse** : la graisse mange peu et fait des réserves ; un corps sec creuse, saute et mange mieux, mais n'a pas de réserves.
- **La faim en plus ne descend pas sous 0** : un corps modeste allège les autres choix, jamais le corps hérité (le pont et la rive refusent une valeur négative).
- **Un seul réglage pour les sept choix forts** (bouche, yeux, seconde paire, régime contraire, grand corps, pattes longues, muscles forts) : 100 d'étoffe en paie deux, 120 trois, 130 quatre. Les yeux à moitié prix d'un site sombre en laissent passer un de plus à 120. Le corps hérité reste à 60 partout.
- **Le cuir ne protège de rien sur la rive** : prix nul, choix toujours perdant. À cacher ou à attendre une règle de protection.
- La Coureuse est tirée entre 85 et 108 % de la pointe du joueur (`speed_bounds`) : courir plus vite aide contre la distance, peu contre elle.

## Où est le code

- `crates/core_sim/src/trame.rs` : budget, penchants, prix, refus ; `Frame`, `framed_price`, `framed_upkeep` pour le squelette et la chair (table `FRAME`).
- `crates/core_sim/src/shore/build.rs` : effets sur la rive.
- Recette et corps (`dir-creatures`) : `creature_mesh::compose`, `creature_core`.
- Pont : `TrameSim` (`crates/godot_bridge/src/trame.rs`), `PropaguleBridge.cell_life()` (à lire avant de fermer la cellule), `ShoreSim.set_build`, `look`, `stock` : demandes P14, P16, P18 de [pont.md](../studio/pont.md).

## Vérifier

`cargo test -p core_sim` (tests dans `trame.rs` et `tests/shore_build.rs`).

## Limites et non vérifié

- DLL du 22/12 à 15 h 01 : P16 et P18 répondent (`budget`, `leanings`, `price`, `upkeep`, `accept`, `sharpen`, `cell_life`, `spare`), prix 16 / 18 / 18 / 16.
- Le sens offert n'est lu par aucune règle.
- Charpente (plan, proportions), œil à fleur d'eau, angle mort sous le museau : pas faits.
- Jamais joué. Valeurs provisoires.

## Dans le jeu

Code : `godot/game/trame_passage.gd`, appelé par `game.gd`.

- **Quand** : à la fin de la nage de l'Étiage, derrière le rideau. La Trame remplace le mini-jeu d'inspiration de l'Étiage (spec 011 : la première inspiration est le maintien de la Trame). Le monde de la cellule est fermé à ce moment, après lecture de `cell_life()`.
- **Sortie** : « Inspirer » ou « Garder le corps hérité » ; Échap ou B garde aussi le corps hérité (régime offert). Si l'écran ne peut pas s'ouvrir, le passage continue avec le corps hérité.
- **Sauvegarde de la rive** : `body` (recette en base64) et `trame` : `bytes` (32 octets, base64), `budget`, `price`, `upkeep`, `leanings`, `life` (sans la recette de la cellule). Une reprise ne rouvre pas la Trame.
- **Rive** : après chaque `ShoreSim.begin`, `set_build` (sens aiguisés, entretien ; `nests` et `carrion` vides) ; `stock` au premier matin seulement, si la DLL a `spare` et `stock`.
- **Essayer** : `godot --path godot -- --start=trame --save=user://essai-trame.sav` (droit à la Trame). `--trame=devant|grand|petit|garder|annuler` fait jouer l'écran tout seul (`grand` : grand, pattes longues, rond ; `petit` : petit, pattes courtes, fin et sec) et, avec `--shots=<dossier>`, photographie la Trame puis le corps dans le monde ouvert (`13-monde-<essai>.png`). Chemin complet : `--start=play --haste --autoplay`. Reprise : `--start=menu --autoplay --resume` avec le même `--save`.
- **Coût par image** (`editor/trame_stage.gd`, 31/12/2026) : l'os le plus proche d'un point de ligne est gardé d'une image à l'autre (il ne dépend que du corps au repos, oublié dans `_measure`), la pose des os n'est lue qu'une fois par image (`_read_pose`), et `_fit` rend sa dernière réponse quand la demande n'a pas changé. Qui change la pose hors de `_process` doit remettre `_pose_read` à faux.
- **Limites** : jamais joué à la main dans le parcours (essais pilotés) ; la rive ne donne ni nids ni charogne à `set_build` ; le mini-jeu d'inspiration (et sa toux) n'est plus joué ; `SHORE: heir` affiche les sens avant `sharpen`.

## L'écran

Quatre temps : squelette, chair et peau, yeux et bouche, robe ([ordre et raisons](trame-squelette-dabord.md)). Le corps est recomposé à chaque choix.

### Choisir son squelette et sa chair (23/12)

- **Temps 1** : Corps (petit, moyen, grand), Pattes (courtes, moyennes, longues). **Temps 2** : Musculature (fine, moyenne, forte), Corpulence (sèche, moyenne, ronde). Chaque ligne commence sur « Hérité ». Clés de `TrameSim` : `size`, `legs`, `brawn`, `flesh` (0 hérité, 1 à 3).
- **Le cran du milieu donne le même corps que l'hérité** (règle de `compose`) : le bouton existe et ne change rien.
- **Le cuir n'est pas montré.** La clé `leather` existe et reste à 0 : sur la rive il ralentit sans protéger de rien, le choix serait un piège. À montrer quand une règle de protection existera.
- **Avant le clic** : la pastille porte son prix d'étoffe ; la pastille visée écrit dessous le corps qu'elle donnerait, « hérité → choisi », tous les autres choix compris : mêmes nombres que le panneau de droite après le clic. La barre d'étoffe montre en ambre la part qu'il prendrait. Trop cher : le mot reste sombre, « manque N » en orange, et la phrase du haut dit quoi faire si on insiste.
- **Un seul calcul** : à droite, à gauche et dans la phrase du temps de la chair, tout écart se compte face au corps hérité et s'écrit par `trame_words.gd` (`amount`, `change`, `measure`) ; ce qui se lit pareil n'a pas changé. « Creuse » s'écrit oui ou non, sans barre.
- **Étoffe en points** : « 46 sur 106 », la barre pleine est ce qui reste et se vide quand on dépense. Les réserves au départ restent en %.
- **Os tout de suite** (`trame_bones.gd`) : au temps 1 les os viennent du plan du corps, sans peau, et glissent de l'ancienne forme à la nouvelle en 0,22 s. La peau pousse derrière, dans son fil ; elle ne se monte qu'en passant au temps 2.
- **Chair préparée d'avance** : au temps de la chair, après 0,6 s sans choix, les peaux des corps à un clic se calculent une à une dans un fil (`trame_stage.gd` `foreseen`, 8 gardées). Peau prête : l'ancien corps reste vivant jusqu'à l'échange, sans ébauche. Sinon, comme avant : une ébauche du nouveau, puis le corps vivant.
- **Temps mesurés** (23/12, 1080p, machine partagée) : os en place 0,12 à 0,2 s après le geste, glissement compris, sans image figée ensuite ; chair : ébauche 0,3 à 0,6 s, corps vivant 1,9 à 2,1 s, avec une image figée de 0,3 à 0,5 s à sa pose (`Creature.setup`). Une machine très chargée a donné jusqu'à 4,3 s et 7 s : la peau est un calcul.
- **Comparer d'un coup d'œil** : la prise de vue est réglée une fois par temps, sur le plus grand corps qu'il puisse donner et sur l'hérité, tous les os comptés (`trame_frame.gd`), et ne bouge plus d'un choix à l'autre.
- **Ailes repliées** dans tout l'écran : os seuls, construction et ombre prennent la pose du corps vivant au sol (`trame_bones.gd` `folded`, avec `wing_pose.gd`).
- **Ombre du corps hérité** (`trame_shadow.gd`) : un contour pâle, sans trou, dessiné seulement là où la scène ne montre rien au-dessus du sol : elle reste derrière l'animal.
- **Commandes** : ZQSD, flèches, croix ou stick gauche : lignes et valeurs ; Entrée, A ou clic : choisir ; R ou X bref : l'hérité du temps en cours seulement (la robe au temps 4). Retour garde les choix des temps suivants. Une place d'œil ou de bouche qui n'existe plus sur le nouveau corps revient à « héritée » (la seconde paire d'un crâne : à sa place d'office), et la phrase du haut le dit.

### Choisir sa tête (temps 3, 01/01/2027)

[Spec 052](../specs/052-la-tete-dans-la-trame.md), décision provisoire 328. Vu en fenêtre le 1/01 (planche des 19 vues, `juge` : entre avec réserves, corrigées).

- **Onglet « Tête »**, entre « Régime » et « Bouche ». Il n'existe que si `compose` rend un `head` non nul pour le corps hérité ; sans crâne, trois onglets comme avant, et Tab ou Y passe du régime à la bouche.
- **« Héritée », puis les têtes du régime** : neuf pour un brouteur, sept pour un mêle-tout : la roussette (`HEIR`, 16) est déjà la tête de la lignée, la proposer ferait un pas qui ne change rien. « ‹ » et « › », la croix, les flèches ou la molette font un pas, et la liste fait le tour. Les codes sont dans `trame_rules.gd` (`HEADS`, copie de `creature_core/src/head.rs` : **à recopier si la table Rust change**), les noms dans `trame_words.gd` (`HEADS`, rangés par code). Ils disent la forme du crâne, pas l'espèce.
- **Changer de régime rend la tête héritée, dans le même choix.** Une seule porte : `_merged` (`trame.gd`), puis `Rules.settled`, qui remet `head` à 0 dès qu'elle ne va pas avec le régime ou que le corps n'a pas de crâne. Bouton, « R », corps gardé et corps rouvert y passent ou partent de choix déjà justes. Si une tête avait été choisie, la phrase du haut le dit. Revenir au régime d'avant rend aussi sa tête, même si une autre a été choisie entre-temps sous le second.
- **Cadrage à lui** : la tête seule, de profil (`PORTRAIT`, `trame_stage.gd`) ; les autres onglets gardent le corps dans l'image. Sous le nom, la plus grande bouche que cette tête porte, seul effet qu'elle ait presque toujours. À droite, la comparaison se fait avec la tête héritée **du même régime** (`_compared`) : sinon l'effet du régime semblerait venir de la tête.
- **La phrase du haut se plie** à 44 lettres (`Words.folded`) : elle tient entre les deux cartes dès 1600 de large. Les cartes de côté restent entre les temps et l'étoffe tant qu'elles y tiennent (`_beside`).
- **Gratuit, sans faim en plus** : ni `price` ni `upkeep` ne lisent `head`.
- **La bouche s'arrête à ce que la tête porte** : `mouth_most`, en %, dans ce que rend `compose`, lu par la seule fonction `Rules.mouth_most`. Une bouche trop grande pour la nouvelle tête est réduite avant le calcul du prix, et la phrase du haut le dit. Jamais réduite sous 100 % : en dessous, rien n'est payé.
- **Une place de bouche ou de seconde paire d'yeux que la nouvelle tête n'a plus** revient à l'héritée ; si plusieurs choses changent, chacune a sa ligne.
- **Feuilleter les têtes ne fait rien perdre** : chaque pas de tête ou de régime repart de ce que le joueur a réglé (`_own`, `trame.gd`). Une tête étroite réduit, la suivante, plus large, rend la bouche et les places, et le prix suit ce qui est montré. Dès que le joueur change lui-même autre chose, l'état montré est accepté : rien ne revient, sauf une bouche que l'étoffe seule réduisait. La même perte n'est dite qu'une fois de suite. Chaque régime retient sa tête (`_heads`) : y revenir la rend. Un corps entier, rouvert ou rendu par « R », efface ces têtes.
- **Changer de tête ne se refuse jamais pour un prix** : la bouche rendue s'arrête à ce que l'étoffe permet (`_ease`, `trame.gd`), jamais sous celle qui est portée, et la phrase du haut le dit une fois. `_own` garde la grande (`_short`), même si le joueur règle entre-temps ses yeux ou ses os ; elle revient au pas de tête ou de régime suivant, quand il y a de la place, pas toute seule. Régler la bouche soi-même remplace la grande. Un changement de régime suit la même règle, mais peut encore être refusé pour son propre prix.
- **Un bouton de régime dit le prix que l'appui fait payer**, tête retenue et bouche rendue comprises (`_diet_note`). Texte, préparation au survol et clic passent par la seule fonction `_resolved`.
- **Un prix n'est demandé qu'une fois par choix** (`_once`, `trame_rules.gd`, 512 réponses gardées) : le pont relit la cellule à chaque appel, et un pas en demande une quarantaine.
- **Preuve** : `godot --headless --path godot res://editor/trame_proof.tscn -- --case=head --nointro`, ligne `HEAD: PASS`. Les règles de la bouche et des places s'y essaient sur un corps de théâtre (`Narrow`) ; le prix des boutons de régime et le tour des têtes, sur un vrai corps à l'étoffe serrée (`_tight_cloth`, 100). Le temps du pas le plus lent est écrit (`slowest call`), sans être jugé.
- **À voir** : `godot --path godot res://editor/trame_proof.tscn -- --case=crowns --nointro --out=<dossier>` écrit une image de l'onglet par tête et par régime.
- **Réglages** : `HEADS` et `HEIR` (`trame_rules.gd`), les noms et les phrases (`trame_words.gd`, `HEADS`, `LOST`), le recul du gros plan (`_follow`, 5,5 longueurs de tête, et `_fit`, `trame_stage.gd`), la largeur des phrases (`ACROSS`).
- **Limites** : des crânes proches se distinguent mal (spec 052) ; les oreilles et les cornes ne se choisissent pas ; seul l'Éventail a l'onglet.
- **Pas essayé** : la réunion avec les plaies et la dernière passe (têtes et régimes qui gardent ce que le joueur a réglé, prix demandés une fois) n'ont été que relues, ni compilées ni lancées. Le cas `head` n'a donc jamais rendu son verdict sur cet état. Jamais joué à la main : manette, et deux phrases de perte à la fois sous la légende.

### La robe (temps 4)

- `trame_robe.gd` porte les teintes, motifs, duvets et iris ; l'écran et la rive passent par la même fonction `apply`. Aucun effet sur les règles, aucun prix.
- **Teintes franches** (23/12) : Sable, Roux, Brun, Ardoise, Olive, Givre (remplace Charbon, illisible à l'ombre). Le Brun est plus sombre et plus froid que le Roux. Mouchetures : une écaille sur cinq environ prend la couleur des marques (`mosaic`, écailles un peu agrandies) : des points fins et serrés. Sur les ailes, leur shader ne dessine que des bandes : « Uni » les efface, les autres motifs les gardent. La teinte prend tout le corps, tête et pattes comprises : reflets verts, poussière et face nue de la lignée sont ramenés à elle. Les lichens, crêtes et ocelles hérités restent.
- **Pourquoi si claires** : `skin.gdshader` divise par cinq la clarté d'une peau trempée ; une teinte « juste » au sec devient noire sous la pluie.
- **Marques et fond toujours loin l'un de l'autre.** Motifs : uni, gros ronds, bandes en travers, filet à mailles claires, petits points ; tous recalculés, sauf l'uni.
- Planches : `trame_proof.tscn -- --case=coats --out=<dossier>` (une image par teinte puis par motif, même corps, même lumière). Dans le monde ouvert : `--start=trame --trame=devant --robe=<teinte>.<motif>[.<iris>]`.

### La construction du corps dans l'écran

Code : `trame_breath.gd` (quand), `trame_stage.gd` (le nœud [`BodyBuild`](creatures-construction.md)).

- **À l'ouverture** le corps hérité se monte en 2,6 s, depuis `t` = 0,14 (les os se voient déjà), sur une peau d'ébauche (`pattern["draft"]`, ignoré par une DLL qui ne le connaît pas). Tout appui franc (touche, bouton, clic, stick) finit la construction et agit quand même.
- **Pendant « Inspirer » tenu** le corps composé se monte dans le temps qui reste des 3 s (à partir de 0,35 s, l'appui bref garde son autre sens). Relâché, le corps vivant revient ; une reprise repart de là où la construction s'était arrêtée. La peau se calcule d'avance quand un corps reste 0,8 s à l'écran.
- « Garder le corps hérité » sort sans animation. Recette refusée ou peau jamais prête : l'écran continue sans construction.
- **Son** : les cinq signaux de `BodyBuild` vont à `trame_sound.gd` ; changer d'onglet fait un geste gratuit ; `open()` attend que les sons soient synthétisés (avant, il se perdait). `breath_wanted` n'est pas relié : la rive joue elle-même `first_breath()`.
- **Ébauche vivante** : sans construction à l'ouverture, un premier corps grossier précède le corps complet (utile seulement avec la DLL qui a `draft`).

### Fichiers (`godot/editor/`)

- `trame.gd` : l'écran (commandes, cartes, signaux).
- `trame_frame_panel.gd` (lignes des temps 1 et 2), `trame_bones.gd`, `trame_frame.gd`, `trame_shadow.gd` / `.gdshader`.
- `trame_face_panel.gd` (panneau du visage : régime, tête, bouche, yeux) ; `trame_robe_panel.gd` (robe).
- `trame_breath.gd` (construction), `trame_hints.gd` (aides du périphérique), `trame_words.gd` (phrase du haut, textes), `trame_chip.gd` (pastille des boutons).
- `trame_rules.gd` : seule porte vers les règles ; `trame_stage.gd` (créature, caméra, champ de vue au sol), `trame_water.gdshader` ; `trame_card.gd`, `trame_readout.gd` (sens), `trame_cloth.gd` (étoffe), `trame_marks.gd` (lignes et point).
- `trame_proof.tscn` / `.gd` : scène d'essai.

### Lancer la scène d'essai

`godot --path godot res://editor/trame_proof.tscn` se joue. Après `--` : `--case=open|side|front|one|mouth|refuse|wait|input|perf|time|lines|setup|build|hold|frame|choices|stranger|head|crowns|gape` (`head` : choisir sa tête, `gape` : une bouche ne se paie que jusqu'où la tête la montre, tous deux PASS ou FAIL ; `crowns` : une image par tête ; `frame` : chronos et images des os et de la chair ; `choices` : toutes les touches des quatre temps ; `build` et `hold` écrivent des images dans `--out=<dossier>` ; `--nointro` saute la construction : au temps du squelette, l'écran garde alors les os seuls), `--budget=70` (étoffe forcée), `--site=<clé>`, `--pad`. `refuse` demande `--budget=85` pour que le refus ait lieu. Captures : `bash scripts/shot.sh editor/trame_proof.tscn <png> 7 2500`, avec `SHOT_ARGS="--case=..."`. La peau pousse dans un fil : il faut plus de 1 000 images. Une attente de plus d'une seconde s'écrit (`TRAME: waited … s for …`) ; au-delà de cinq minutes elle échoue : ligne `TRAME: FAIL`, ce qu'elle attendait, code 1.

### Attente, mémoire des corps et cadrage

- `trame_stage.gd` garde les 8 derniers corps posés (cachés, `PROCESS_MODE_DISABLED`) : revenir sur un choix vu est immédiat. `prepare(recipe)` fait pousser d'avance le corps visé (survol ou focus d'un bouton, cran sous la souris, cran suivant après un déplacement au stick), un calcul spéculatif à la fois, 4 gardés au plus.
- Pendant la pousse, l'ancien corps reste vivant et une goutte « La peau se referme ··· » paraît sous la phrase du haut.
- La pose d'un corps neuf (`Creature.setup`, hors du périmètre de l'écran) fige encore environ 0,3 à 0,4 s.
- Le cadrage recule et décale la caméra pour que le corps, voiles telles qu'elles tombent, tienne entre les deux cartes, la phrase et l'étoffe. En vue rapprochée (bouche, yeux) la caméra vise les pièces et les lignes du geste (les têtes héritées n'ont pas toutes leurs yeux sur l'os de la tête), à deux longueurs de corps au moins : la pièce, la tête et le milieu du corps restent entre les cartes, les pattes ou la queue peuvent passer dessous. Pendant la construction, les rayons d'aile déployés comptent : le corps paraît plus petit.
- La trame dessinée suit l'os le plus proche, rentrée pour la bouche afin de rester sur la mâchoire.

### Ce que disent les sens

- Les sens qui changent viennent en tête (barre, repère hérité, pastille) ; les autres en gris sur une ligne. Faim en hausse : pastille ambre (un coût) ; nuit en forte baisse : rouge-orangé.
- Sur la ligne du dos, l'œil est unique et médian : rien n'est « vu des deux yeux » (règle de `creature_core::senses`), le cadran montre un œil et la phrase le dit.
- Le cadran dessine autant d'yeux que le corps en porte.
- **Les yeux d'un crâne** (spec 047) : la première paire est dans ses orbites, sa taille va de 80 à 130 % de l'œil hérité de ce corps, et elle ne se place pas. La seconde paire ne se pose ni dans l'orbite ni contre elle, et s'en tient plus loin vers le museau : les lignes s'y interrompent. Une créature déjà enregistrée garde la sienne où elle est : le jeu relit son corps, pas ses choix. Le point, les lignes et « Reprendre la place d'office » n'existent qu'avec une seconde paire, la seule que l'écran envoie (`trame_rules.gd`, `settled`). Un corps encore sans crâne (dalle, échasses, chapelet) place toujours sa paire comme avant : si le corps hérité n'en a pas deux, le bouton dit « Yeux hérités : N » et prévient que les placer les remplace tous. Un cran d'œil (10 %) coûte donc 6 d'étoffe, contre 1,8 quand la taille montait à 200 % (décision provisoire 322).
- **Un choix que le pont ne connaît pas** ne bloque rien : l'erreur va au journal, la phrase du haut dit « Ce choix ne marche pas. Ta créature reste comme elle était. », et le choix d'après passe. Preuve : `trame_proof.tscn -- --case=stranger`, ligne `STRANGER: PASS`.
- **La bouche s'arrête à ce que la tête montre** (décision 330, `mouth_most`) : « + » s'y arrête et le dit, la taille écrite est celle qui se voit, et prix comme faim ne comptent qu'elle. « − » et « + » passent par les dizaines rondes, dont 100, même sous un plafond de 113 ou 145 %. Le pont compte sur le corps composé (clé `cell`, toujours due : sans cellule lisible, prix et faim valent -1) : poser la bouche sur le cou lève le plafond, la ramener sur la tête le remet, et la phrase du haut le dit. Sous une tête à petite gueule (gerbille, 95 %), la bouche héritée elle-même n'est pas montrée entière ; « + » au bout y rend la taille héritée, qui revient entière sous une autre tête. Les bornes des tailles viennent du pont (`TrameSim.sizes`).
- Un choix trop cher : le bouton visé se cercle de rouge-orangé, avec la barre d'étoffe.

### Ce que le jeu appelle

```gdscript
var life: Dictionary = bridge.cell_life()  # avant de fermer la partie de la cellule
life["cell"] = bridge.lineage()["recipe"]
var trame := preload("res://editor/trame.gd").new()
add_child(trame)  # dans un CanvasLayer, plein écran
trame.composed.connect(_on_composed)
trame.cancelled.connect(_on_cancelled)
trame.open(life, site_key)  # "" : aucun lieu
```

- `composed(choices)` : `diet`, `head`, `mouth`, `mouth_size`, `eyes`, `eyes_size`, `eye_pairs` (forme de `TrameSim.choices()`), `bytes` (32 octets) et `recipe` (le corps). « Garder le corps hérité » l'émet aussi, avec le régime offert.
- `cancelled` : Échap ou B. L'appelant libère l'écran dans les deux cas.
- Pour la rive (fait par `trame_passage.gd`) : passer `recipe` comme corps (`state["body"]`, en base64) ; après chaque `ShoreSim.begin`, `set_build` avec les sens aiguisés (`TrameSim.sharpen`), `upkeep`, les nids et la charogne ; `stock(TrameSim.spare(budget, price))` sur une partie neuve.

### Replis sans pont

`trame_rules.gd` appelle `TrameSim` si la méthode existe, sinon applique une copie provisoire des règles (prix 16 / 18 / 18 / 16, `spare` 0 à 15). La DLL de 15 h 01 donne les prix 16 / 18 / 18 / 16 et a `spare`. La clé `budget` de `life` force l'étoffe (essais). Retirer les replis quand la DLL est à jour.

**Prix du squelette et de la chair** : une DLL d'avant le 23/12 compose ces corps mais les compte pour rien. `_counts_frame` demande une fois au pont le prix et la faim d'un grand corps et de l'hérité ; s'ils sont égaux, l'écran ajoute la table `FRAME` (copie de `core_sim/src/trame.rs`), sinon il n'ajoute rien. Jamais compté deux fois. **À recopier si la table Rust change**, à retirer avec la DLL neuve.

### Commandes

A / E : geste ; glisser ou ZQSD : point ; molette ou flèches : taille ou tête ; clic droit : tourner ; R : l'hérité du temps en cours ; « agir » ou le bouton « Inspirer » tenu 3 s : sortir. Manette : LB / RB, stick gauche, croix, stick droit, X bref (hérité) ou tenu (inspirer), B (retour).

La carte de gauche montre en capuchons les commandes du dernier périphérique touché (clavier et souris, ou manette).

### Limites et non vérifié

- Vérifié par événements simulés (manette : gestes, stick pour placer, croix pour la taille, X bref et tenu, aides ; clavier ; un clic), pas avec une vraie manette, ni le glisser continu, ni la molette, ni le clic droit, ni des touches réassignées.
- Trois lignées héritées ouvertes (3, 5 et 3 yeux ; `--family=0|1|2`) ; la quatrième (`--family=3`) pas essayée.
- Temps du 22/12 à 18 h 35 (1080p, DLL de 15 h 31, d'autres fenêtres Godot ouvertes) : première image du corps 0,7 à 0,9 s (ébauche, `setup` ne bronche pas), écran réglable après 3,6 s avec la construction (un appui l'abrège), 1,9 à 2,5 s sans ; premier choix 0,3 à 0,5 s ; retour sur un choix vu 25 à 100 ms (une fois 370) ; choix survolé 0,27 à 0,49 s.
- L'image figée de la pose (`Creature.setup`) : poids des voiles (`veil_rig.add_bones`, boucle GDScript sur les sommets) 175 à 195 ms, organes et duvet 90 à 110 ms, peau et yeux 50 à 65 ms, le reste 20 à 60 ms (`--case=setup`).
- Pas de charpente. La sauvegarde est faite par le jeu (« Dans le jeu »).
- Le son de la Trame est branché (`open`, `gesture`, `refuse`, `close`), pas écouté.
- Coût GPU de l'interface mesuré une fois : environ 0,35 ms (machine partagée avec d'autres fenêtres Godot, à refaire).
- `verify.sh` et `smoke.sh` pas lancés. Pas essayé hors 1920x1080.

## Entrée et sortie de l'eau (23/12)

- **Entrée par morceaux** (`6c249ba`) : `TramePassage.open` est une coroutine ; l'écran se monte pièce par pièce sous le rideau noir et les corps sont chauffés avant qu'il se lève. Un corps déjà posé compte comme prêt (`_baked`) ; `is_grown` le dit aussi depuis le 01/01/2027, car il reste vrai une fois la peau prise. À surveiller : la durée du noir.
- **Sortie de l'eau en sillage** (`669eec4`, `game/ebb.gd`, `ebb.gdshader`) : la créature ne se montre plus. Une petite ombre floue sous la surface, un V d'environ 19 degrés, des cercles qui s'élargissent, un sillon dans la vase à la berge. Aucune règle changée. `ebb_film.gdshader` ne sert plus. Image : `out/essaim/dir-jeu/captures-sillage/06a-etiage.jpg`.
- **Matières de l'Étiage** (23/12, `ebb.gdshader`) : hauts-fonds verts et turquoise, bleu profond où le fond se devine (rides, débris, cailloux noyés), caustiques à mailles inégales, vase en plaques aux fentes fines, berge à galets et touffes. La règle et le sillage n'ont pas bougé. Reste : la lueur de la berge est une bande floue presque droite, qui devrait suivre le contour de l'eau.
- **Sol de l'éditeur** (23/12, `trame_water.gdshader`, ciel d'eau dans `trame_stage.gd`) : limon ridé, plaques de vase à deux échelles, gravier, coquilles, brins, feutrage d'algues, caustiques à deux tailles. Chaque détail s'éteint quand un pixel le couvre (`keep`). Le ciel et le lointain partagent la même fonction `water`, écrite deux fois : les garder identiques. Autour du corps, le fond se tait. Coût : + 0,52 ms (1,32 → 1,84 ms, image de l'éditeur seule, 1080p), au-dessus du seuil de 0,3 ms ; l'écran entier reste très léger. Reste : galets et coquilles trop semblables entre eux, ils se lisent posés dessus plutôt qu'enfouis.
- **Le sillage se voit au premier regard** (23/12, `game/ebb.gd`, `ebb.gdshader`, `wake()`) : le relief de l'eau est la somme de trois choses. Les bras du V près de la tête ; le train d'ondes lancé par chaque point du trajet (les ondes longues vont plus vite, d'où les crêtes en échelon et les ondelettes entre les bras, justes aussi en virage, au ralenti et à l'arrêt) ; le bombement au-dessus du corps. Sa pente éclaire un flanc, assombrit l'autre, dévie le fond et les caustiques. Derrière, un nuage de vase ; en tête, une ombre floue d'environ 110 px. Réglages : `PULL` et `SHORTEST` (longueur des vagues), `WAVELETS` (finesse, coût), `TRAIL_STEP` (longueur du sillage). Le calcul reste borné par `wake_box`. Références : sillages vus d'en haut, lac Wakatipu (CC BY 3.0) et gorge de l'Avon (domaine public), sur Wikimedia Commons ; aucune photo d'animal trouvée.
- **Son du sillage branché** (`audio/ambience/wake_sound.gd`) : départ quand elle prend de la vitesse, `landfall()` au contact, coupure si l'eau la reprend. Calculé d'avance par `Ebb.prepare()`. La Trame met l'Étiage en pause 0,6 s après l'arrivée : le nœud reste actif (`PROCESS_MODE_ALWAYS`) pour que le clapot finisse ; le cœur et l'eau se taisent sous lui. Pas écouté.
- Limite : dans un virage serré le V se croise avec les vagues d'avant et se lit moins bien qu'en ligne droite. Coût sur la carte graphique pas mesuré.
- L'ordre des quatre temps : [trame-squelette-dabord.md](trame-squelette-dabord.md).
