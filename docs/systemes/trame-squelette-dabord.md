# La Trame « squelette d'abord » : plan d'exécution

Écrit le 23/12/2026 (direction Jeu), d'après le [retour de Tom du 22 au soir](../propositions/retours-tom-2212-soir.md). Décision 90, **provisoire, à valider par Tom**. Remplace, pour l'ordre et la forme de l'écran, la [spec 011](../specs/011-la-trame-editeur-de-creature.md) (« quatre gestes dans l'ordre qu'on veut ») ; ses règles de sens, de prix et de rive restent. Page de l'existant : [la-trame.md](la-trame.md).

Tout ce qui suit vient d'une lecture du code, sans lancement ni capture. « Supposé » marque ce qui n'est pas vérifié. Les prix sont des valeurs de départ, à régler en jouant.

## 1. Constat

| Étape aujourd'hui | Où | Pourquoi cela ne répond pas au retour |
|---|---|---|
| Ouverture : le corps hérité se monte en 2,6 s, puis vit | `trame.gd` `open`, `trame_breath.gd` `open` | La construction est un spectacle sur un corps déjà décidé ; rien à choisir sur les os |
| Trois onglets libres : Régime, Bouche, Yeux | `trame.gd` `GESTURES`, `select_gesture` | Aucun choix de squelette : `TrameChoices` (`creature_mesh/src/trame.rs`) ne porte que régime, bouche, yeux ; `compose` repart de `families::heir(cell)` |
| Bouche et yeux : un point glisse de cran en cran | `nudge`, `_neighbor`, `_drag`, `_spots` | Quatre lignes seulement, sur la tête et la gorge (`creature_core::trame_lines`), 16 crans : on ne vise pas l'endroit voulu |
| Lignes et points dessinés par-dessus l'image | `_show_marks`, `trame_marks.gd` | Aucune occultation : le côté caché se dessine à travers le corps |
| Points rentrés vers l'os pour la bouche | `_screen` (`tuck` 0,3), `trame_stage.gd` `on_body` | Le repère est volontairement **dans** la chair |
| Lignes tracées sur les capsules, pas sur la peau | `creature_core/src/trame.rs` | Repère qui flotte ou s'enfonce là où la peau s'écarte des capsules (supposé) |
| Sortie : « Inspirer » tenu 3 s, le corps se reconstruit | `_begin`, `_finish`, `trame_breath.gd` | Os puis chair puis peau arrivent **après** les choix, pas entre eux |
| Échap ou B : quitte avec le corps hérité | `_key`, `_button`, `_cancel` | Un « retour » attendu fait perdre toute la composition |
| Couleur : pelage imposé par la famille | `trame_stage.gd` `_coat`, `COAT` | Aucune personnalisation |

« Buggé » : Tom ne détaille pas. Suspects (supposés) : les marques à travers le corps, le figé de 0,3 à 0,4 s à chaque pose (`Creature.setup`), E à la fois « geste suivant » et « agir ». À confirmer sur capture au lot 1.

## 2. Parcours voulu : un écran, quatre temps

```
Squelette  ->  Chair et peau  ->  Visage  ->  Robe  ->  Inspirer
```

Même scène, même créature au centre, même caméra libre. En haut, une frise des quatre temps. À gauche, les choix du temps : une ligne par choix, deux à quatre boutons lisibles, **pas de curseur**. À droite, les conséquences (`trame_readout.gd`). En bas, l'étoffe, « Retour », « Continuer », « Garder le corps hérité ».

**Commandes communes**

| Geste | Clavier et souris | Manette |
|---|---|---|
| Temps suivant / précédent | E / A (touches physiques actuelles), clic sur « Continuer », « Retour » ou la frise | RB / LB |
| Changer de ligne / de valeur | Z S / Q D ou flèches, ou clic | croix ou stick gauche |
| Tourner la créature | clic droit tenu | stick droit |
| Revenir à l'hérité (temps en cours seulement) | R | X bref |
| Retour | Échap | B |
| Inspirer (temps 4, tenu 3 s) | agir | X tenu |

- Au temps 1, Échap et B ne font rien : la seule sortie anticipée est le bouton « Garder le corps hérité ».
- Revenir en arrière garde les choix des temps suivants. Une place d'œil qui n'existe plus sur le nouveau squelette revient à « héritée », avec une phrase qui le dit.
- La frise permet de sauter à un temps déjà vu, pas en avant.
- Chaque valeur par défaut est celle du corps hérité de la cellule (`families::heir`), marquée « hérité ».

### Temps 1 : Squelette

Le joueur voit les os seuls (`bone_view.gd`), posés sur le sol, qui marchent sur place s'il est possible de le faire à peu de frais (supposé ; sinon immobiles). Chaque choix change les os en moins de 0,3 s (cible).

| Choix | Valeurs | Défaut | Prix d'étoffe (départ) |
|---|---|---|---|
| Appuis | Bipède, Quadrupède, Hérités (si la famille n'est ni l'un ni l'autre : le Chapelet a dix pattes) | hérité | 12 si changé |
| Queue | Aucune, Courte, Longue | hérité | Longue : 4 |
| Port de queue (si queue) | Basse, Droite, Dressée | hérité | 0 |
| Pattes | Courtes, Moyennes, Longues | hérité | Longues : 16 (réglé, voir [la-trame](la-trame.md)) |
| Jambes | À plat (plantigrade), Sur les doigts, Sur la pointe | hérité | 0 |
| Corps | Petit, Moyen, Grand | hérité | Grand : 18 (réglé) |

« Queue ou non et **où** » est lu comme : au bout du bassin, avec un choix de port. Une queue ailleurs n'est pas prévue.

Aide : « D'abord les os : tout le reste se construit dessus. » À droite : course, saut, nage, masse, faim, en écart avec l'hérité (`capabilities`).

### Temps 2 : Chair et peau

En entrant, les muscles s'enroulent puis la peau se referme sur le squelette choisi (`BodyBuild`, de `t` = 0,30 à 0,91). Un appui abrège. « Retour » rembobine (`rate` négatif, existe).

| Choix | Valeurs | Défaut |
|---|---|---|
| Musculature | Fine, Moyenne, Forte | hérité |
| Corpulence | Sèche, Moyenne, Ronde | hérité |
| Cuir | Nu, Épais, Plaques | hérité |

Plus un bouton « Revoir la construction ». Effets : course et saut (muscle), masse, faim, nage (corpulence), masse et protection (cuir). Prix réglés : muscles forts 16, corpulence ronde 6, le reste 0 ([la-trame](la-trame.md)). **Le cuir ne protège de rien sur la rive** (vérifié le 23/12 : `Shore::bite` blesse à la première morsure et tue à la seconde, sans lire le corps ; la chute lit la masse, pas la cuirasse). Il ralentit seulement : le choix attend une règle.

Aide : la phrase dit les effets du corps choisi face à l'hérité (« Plus lourde, saute plus haut, plus affamée. »), jamais une règle générale.

### Temps 3 : Visage (régime, tête, bouche, yeux)

Corps fini, caméra rapprochée. Deux sous-outils (Bouche, Yeux) et le régime.

| Choix | Valeurs | Défaut |
|---|---|---|
| Régime | Brouteur, Mêle-tout | penchant de la cellule |
| Place de la bouche | point visé sur la peau (section 4) | héritée |
| Taille de la bouche | Petite (80), Moyenne (100), Grande (130) | 100 |
| Place des yeux | point visé sur la peau | héritée |
| Taille des yeux | Petits (80), Moyens (100), Grands (150) | 100 |
| Nombre | Hérités (N), Une paire, Deux paires | hérité |

Aides : « Vise la peau, puis clique » ; manette : « Stick gauche : viser. A : poser. » Les sens, le champ au sol et la portée se lisent en direct (`show_field`, `show_reach`, existants).

### Temps 4 : Robe

Corps fini, lumière franche, rotation lente tant que le joueur ne touche à rien (coupée avec « animations réduites »). Aucun effet sur les règles, aucun coût.

| Choix | Valeurs | Défaut |
|---|---|---|
| Teinte | Héritée + 6 pastilles | héritée |
| Motif | Hérité + 5 | hérité |
| Duvet | Aucun, Ras, Long | hérité |
| Regard (iris) | 4 | hérité |

Sortie : « Inspirer » tenu 3 s. La construction ne rejoue pas : le corps prend son premier souffle.

## 3. Ce qui porte chaque choix

| Choix | Aujourd'hui | Manque, et à qui |
|---|---|---|
| Régime | `TrameChoices.diet`, `Recipe::diet`, `core_sim::trame::price` | rien |
| Taille bouche et yeux, nombre | `mouth_size`, `eyes_size`, `eye_pairs` | rien |
| Place de la bouche et de la seconde paire d'yeux | `Place { segment, attach, angle }`, `creature_core::trame::seat` | zones libres (section 4) : `dir-creatures`, pont |
| Teinte, motif | `FaunaSim.hide(seed)` (pont) et `Looks.dyed` : **faisable côté écran** | gène de robe dans la recette, plus tard : `dir-creatures` |
| Duvet, iris | clés `down_*` et `eye` de l'apparence (`skin_presets.gd`) : côté écran | idem |
| Corps (taille) | `samples::Build.trunk` / `girth`, `rebuilt` | pas dans `TrameChoices` : `dir-creatures` |
| Pattes (longueur) | `Build.legs` | idem |
| Musculature, corpulence | `Build.drive`, `Build.girth` | idem |
| Cuir | `tissue.armor_mm` | idem |
| Jambes (forme) | `Foot::{Plantigrade, Digitigrade, Unguligrade}` | transformation (pied **et** angles des os) : `dir-creatures` |
| Queue, port | chaîne d'os `Draft::tail` (longueur, nombre, `rise`) | transformation d'un corps existant : `dir-creatures` |
| Appuis | `samples::biped` existe, mais comme plan à part ; `heir` n'en a aucun | transformation et équilibre : `dir-creatures` |
| Os seuls, vite | `BodyBuild` attend la peau entière (`setup` appelle `grow_skin`) | mode « os seuls » sans peau : `dir-creatures` |
| Prix des choix neufs | `core_sim::trame::{Frame, framed_price, framed_upkeep}` | rien (appelés par le pont) |

### Demandes à `dir-creatures`

1. **D1** `compose` : corps (taille), pattes (longueur), musculature, corpulence, cuir, par-dessus `heir` avec `samples::rebuilt`. Encodage dans les octets réservés 11 et suivants de `TrameChoices`, **0 = hérité** : les 32 octets déjà sauvegardés restent valides.
2. **D2** queue : aucune, courte, longue ; port bas, droit, dressé. Indices des pièces (`Part.place.segment`) recalés quand des os partent.
3. **D3** appuis : bipède ou quadrupède à partir des quatre familles, voiles gardées ; le bipède tient debout (pieds sous le centre de masse, pas `fragile`), avec ou sans queue.
4. **D4** forme des jambes : trois formes visiblement différentes de profil.
5. **D5** mode « os seuls » de `BodyBuild` : aucun `grow_skin`, mise à jour sous 0,3 s.
6. **D6** zones de pose libre et correction des sens hors de la tête (section 4).
7. **D7** plus tard : gène de robe dans la recette (format 4, un ADR avant).

Critère commun : test Rust « mêmes cellule et choix, mêmes octets » sur les quatre familles, et toutes les combinaisons de D1 à D4 jouables (`Recipe::new` accepte, le corps marche, pas `fragile`). Une combinaison impossible est refusée par la règle, jamais devinée par l'écran.

### Demandes à `dir-technique`

Clés neuves dans `TrameSim.choices` / `choice_bytes` / `price` / `upkeep`, `TrameSim.spots` (section 4), puis DLL.

## 4. Pose libre des yeux et de la bouche

**Ce qui existe.** La recette accepte une pièce sur tout segment d'**axe**, à toute attache et tout angle (`part.rs` `is_valid`) ; la bouche est seulement unique et médiane (angle 0 ou 128). La peau pose l'œil sur sa surface, le long de sa direction, avec sa normale (`coat.rs` `placed_eyes`). La restriction vient de `trame::seat` : hors des quatre lignes, `compose` rend `OffTrame`.

**Ce que la place change déjà** (`creature_core/src/senses.rs`) :

- Angle et attache : champ (`field_deg`), vu des deux yeux (`overlap_deg`), angle mort arrière (`blind_rear`) ; le cône se resserre et le regard se tourne vers l'avant quand l'attache monte.
- Position : hauteur d'œil ; les capsules du corps masquent la vue.
- Bouche : portée (`mouth_reach_mm`) et `head_down`. La bouchée dépend de la taille.

**Piège à corriger (D6).** `half_angle_deg(attach)` et `gaze` prennent l'attache comme « avancée sur la tête ». Sur un segment de cou ou de tronc, attache 255 passerait pour le bout du museau. L'avancée doit se mesurer depuis la tête avant d'ouvrir d'autres segments.

**Zones admises, données par la règle** (provisoire) :

- Yeux : tout angle sauf le ventre, sur tête, cou et avant du tronc.
- Bouche : ligne médiane du dessous (tête, gorge, avant du tronc) et bout du museau.

**Viser.** `TrameSim.spots(recipe, kind)` rend une grille dense des points admis : position, normale, `segment`, `attach`, `angle`. L'écran ne décide rien, il choisit dans la grille :

- souris : le point de la grille le plus proche du curseur à l'écran, parmi ceux dont la normale fait face à la caméra ;
- manette : le stick déplace un curseur d'écran, accroché au point admis le plus proche ; la caméra tourne quand on pousse contre le bord du corps ;
- le curseur est un petit anneau couché selon la normale ; hors zone, il n'apparaît pas ;
- **symétrie** : un œil hors de la ligne médiane montre son jumeau en anneau fantôme ; sur la médiane, un œil unique (décision 82), dit à l'écran ;
- le corps n'est recalculé qu'au **clic** ou au bouton A, jamais pendant la visée (pose d'un corps : 0,3 à 0,5 s mesurées).

**Jamais à travers le corps.** Aucun repère dont la normale tourne le dos à la caméra ; aucun `tuck` ; plus de lignes en surimpression. Limite (supposée) : la grille suit les capsules ; si la peau s'en écarte trop (lobes de la Dalle, rayons), demander à `dir-creatures` des positions projetées sur la peau.

### État (23/12, 3 h)

Lots 1 à 3 commités et vérifiés (`c2e8c28`) : frise des quatre temps, os seuls puis chair et peau, choix des yeux et de la bouche au temps 3, retour en arrière sans rien perdre. Captures 1080p : `out/essaim/dir-jeu/captures-2312/06e-trame-*.png`. Dans le jeu, le temps 4 montre le corps fini, sans choix.

Lot 4 (robe) codé sur la branche locale `dir-jeu/robe-temps-4` : `editor/trame_robe.gd` (teintes, motifs, duvet, iris) et `trame_robe_panel.gd` (panneau). Vu dans l'éditeur, 0 erreur : `out/essaim/dir-jeu/robe-images2/06e-trame-4-robe.jpg`. Vu le 23/12 sur la rive (parcours `--start=trame`, puis `--resume`, 1080p « élevé ») : la robe est sur le corps et revient après reprise ; l'iris et la voilure se voient d'un coup d'œil, la teinte et le motif de la peau très peu sous la pluie (images `out/essaim/dir-jeu/branche/`). Corrigé ensuite : teintes et motifs plus francs, reflets verts éteints ([la-trame.md](la-trame.md), « La robe »).

**Lots 5 à 7** (23/12) : corps, pattes, musculature et corpulence se choisissent aux temps 1 et 2 ; os seuls sans attendre la peau (D5 faite côté écran). Le cuir n'est pas montré. Détail, mesures et prix de repli : [la-trame.md](la-trame.md), « Choisir son squelette et sa chair ». Il manque la DLL qui compte ces prix elle-même. Queue, appuis et forme des jambes (lots 8 à 10) : pas commencés.

Touches (décision provisoire) : A et E (LB et RB) passent d'un temps à l'autre, Tab (Y) passe de régime à bouche puis yeux, Échap (B) revient, E tenu inspire au temps 4 seulement. Avant, E servait à la fois de « suivant » et d'« agir ».

## 5. Lots, dans l'ordre (un commit chacun)

**Le pilote automatique, à ne pas casser** (`trame_passage.gd` `_drive` et `_eyes_forward`, lancé par `--autoplay` ou `--trame=`) : `select_gesture(Trame.EYES)`, `try_choices`, `_compose`, `_with`, `_lines` (`eyes`, `segment`, `attach`, `angle`, `positions`), `choices`, `_fresh`, `_finish`, `_cancel`, `_stage.is_settled()`, signaux `composed` et `cancelled`. Règles : `select_gesture(EYES)` ouvre le temps 3 outil Yeux ; `_finish` et `_cancel` marchent depuis tout temps ; `_cancel` garde son sens même si Échap ne l'appelle plus. `trame_proof.gd` appelle les mêmes : le mettre à jour dans le même commit.

Chaque lot : parcours `--start=play --haste --autoplay` sans `SCRIPT ERROR`, `SHADER ERROR` ni `ERROR:`, console dans un fichier.

| # | Lot | Propriétaire et fichiers | Fini quand |
|---|---|---|---|
| **Tranche 1 : sans Rust ni DLL** ||||
| 1 | Quatre temps sur un écran : frise, Retour et Continuer, Échap = retour, aides. Temps 3 = les trois gestes actuels | `dir-jeu` : `editor/trame.gd`, `trame_hints.gd`, `trame_words.gd` ; sortir les temps dans `trame_steps.gd` | Quatre captures ; aller et retour au clavier et à la manette sans perdre un choix |
| 2 | Plus rien à travers le corps : côté caché non dessiné, `tuck` retiré, repères sur la face visible seulement | `dir-jeu` : `editor/trame.gd`, `trame_marks.gd` | Captures de face, profil, trois quarts : aucun repère derrière la chair |
| 3 | Os, puis chair et peau : temps 1 montre les os (`seek(0.30)`), temps 2 construit, Retour rembobine ; « Inspirer » ne reconstruit plus | `dir-jeu` : `trame_breath.gd`, `trame_stage.gd`, `trame.gd` | Film : os au temps 1, peau qui se referme au temps 2 |
| 4 | Robe : teinte, motif, duvet, iris. Gardée dans `state["trame"]["robe"]`, rendue sur la rive. Remettre `heritage` après `dyed`, qui l'efface ; le cache de corps de la scène doit dépendre de la robe et plus seulement de la recette | `dir-jeu` : `trame.gd`, `trame_stage.gd`, `game/trame_passage.gd`, `shore/shore_stage.gd` `_coat` | Même robe dans l'écran, sur la rive et après reprise ; organes hérités toujours là |
| **Tranche 2 : squelette (Rust, DLL)** ||||
| 5 | D1 : taille, pattes, musculature, corpulence, cuir | `dir-creatures` : `creature_mesh/src/trame.rs` | Tests de déterminisme et de viabilité ; planche petit/grand, courtes/longues |
| 6 | Prix et pont de ces choix | `dir-jeu` : `core_sim/src/trame.rs` ; `dir-technique` : `godot_bridge/src/trame.rs`, DLL | Test : corps trop cher refusé ; les clés passent le pont |
| 7 | D5 puis temps 1 et 2 branchés sur ces choix | `dir-creatures` : `creature/build/` ; `dir-jeu` : `editor/` | Chaque bouton change les os ou la chair à l'écran ; sens et capacités à jour |
| 8 | D2 queue, avec prix, pont et boutons | les trois | Trois queues et trois ports distincts, en jeu sur la rive |
| 9 | D3 bipède ou quadrupède, idem | les trois | Les deux marchent sur la rive avec le pilote, sur les quatre familles |
| 10 | D4 forme des jambes, idem | les trois | Trois profils distincts, marche propre |
| **Tranche 3 : pose libre** ||||
| 11 | D6 : sens justes hors de la tête, zones, `seat` élargi | `dir-creatures` : `creature_core/src/trame.rs`, `senses.rs` | Tests : attache 255 sur le tronc ne vaut pas le museau ; lignes actuelles inchangées |
| 12 | `TrameSim.spots` et DLL | `dir-technique` | La grille d'un corps sort, chaque place est acceptée par `compose` |
| 13 | Visée à la souris et au stick, curseur, jumeau fantôme | `dir-jeu` : `editor/` ; adapter `_eyes_forward` | On pose un œil là où on vise, à la souris et à la manette ; jamais à travers |
| 14 | Plus tard : D7, robe dans la recette | `dir-creatures`, `dir-technique` | ADR accepté, formats 1 à 3 toujours lus |

Les lots 5 et 11 sont du Rust pur et peuvent avancer en même temps que la tranche 1. `verify.sh` une fois par lot de travail ; captures jugées une fois par livraison visible ; le reste dans `docs/a-auditer.md`.

## 6. Risques et points à valider par Tom

- La tranche 1 remet l'ordre et corrige la traversée, mais ne donne pas de choix de squelette ; taille, pattes et chair sont venus avec les lots 5 à 7, le reste attend les lots 8 à 10.
- Bipède à partir de familles à quatre ou dix pattes : équilibre et marche jamais essayés ; c'est le lot le plus risqué.
- « Queue où » est lu comme un port (basse, droite, dressée) ; les ailes héritées de l'Éventail restent, sans choix.
- Pattes longues et musculature forte accélèrent le corps, alors que Tom trouve déjà le quadrupède trop rapide : régler la vitesse d'abord, ou plafonner.
- La robe vit dans la sauvegarde et pas dans la recette jusqu'au lot 14 : elle ne se transmettrait ni aux petits par la recette ni au réseau.
