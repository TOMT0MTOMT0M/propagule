# Direction Créatures : tableau

Session `dir-creatures`. Périmètre : `godot/locomotion/**`, `godot/creature/**`, `godot/flight/**`, `crates/creature_core/**`, `crates/creature_mesh/**`. Tenu à jour à chaque lot ; une session coupée repart d'ici.

## État au 22/12/2026 (ouverture du tableau)

- **En attente du « feu vert » du producteur** : aucun agent de code lancé. Un agent de l'ancienne organisation (ailes et peau) écrit encore dans `godot/locomotion` et `godot/creature` (`veil_film.gd` non commité à la lecture).
- Images lues : `out/essaim/vague-10/ailes/tour-6/zoom.png`, `out/essaim/vague-10/ailes/rive-3/planche.png`, `out/essaim/vol-2/planche-corps.png`.

Ce que j'y vois, franchement :

| Sujet | Constat |
|---|---|
| Aile pliée (tour 6) | Ne traverse plus le tronc sur ces vues (le journal mesure encore 2,6 cm de faute à 5,8 s). Mais le repli ne se lit pas : un fagot de lanières étirées le long du dos, rayons striés, bord en dents de scie, un lobe de toile qui pend sous l'aile. On ne comprend pas « aile fermée ». |
| Peau (tour 6) | Écailles et bandes correctes de près. Touffes de poils noirs qui flottent détachées devant le poitrail ; crinière en piquants raides, trop « hérisson ». Genou arrière anguleux, cuisse qui rentre dans le ventre. |
| Sous l'eau (rive 3) | La voile n'est plus surexposée ; c'est le corps qui devient trop sombre, presque illisible à 3 m. Bulles correctes. |
| Quatre plans (vol 2) | Silhouettes bien distinctes et étranges (éventail, dalle, échasses, chapelet). L'éventail lit encore « petit dragon » de profil : à pousser vers l'étrange. Échasses : tronc en sac sans tête lisible. |
| Atterrissage | Pas d'image d'une forme écrasée : à produire. |

## Maintenant (après feu vert ; trois agents, périmètres disjoints)

### Lot A : ailes en tissu, fin de chantier (`render-dev`, Sonnet)
Fichiers : `godot/locomotion/veil_cloth.gd`, `veil_rig.gd`, `wing_pose.gd`, `veil_film.gd`, `godot/creature/scripts/veil_sheet.gd`, `godot/creature/shaders/veil.gdshader`, `wing.gdshader`.
Fini quand, sur une planche de mouvement (`veil_film.tscn`, 12 vignettes : repos, dépliage, battement, plané, piqué, atterrissage, repli, sous l'eau) :
1. `VEIL_FAULTS` vide sur tout le film (corps et sol), rayons compris.
2. Aile fermée lisible : rayons serrés en éventail rangé contre le flanc, toile en plis réguliers entre les rayons, aucun lobe pendant, bord net.
3. Atterrissage : les ailes s'ouvrent en frein, la toile se bombe, puis repli en moins d'une seconde.
4. Sous l'eau : voile ni brûlée ni noire ; elle ondule dans le courant.
Reprend ensuite l'optimisation n° 8 (ailes pliées et immobiles résolues une image sur deux) si aucune faute ne revient.

### Lot B : peau souple et corps qui s'écrase (`godot-dev`, Sonnet)
Fichiers : `godot/locomotion/soft_flesh.gd`, `flesh.gd`, `creature.gd`, `godot/creature/scripts/living_skin.gd`, `skin_mesh.gd`, `godot/creature/shaders/skin.gdshader`, `down.gdshader`.
1. Atterrissage et réception de saut : passage par une forme écrasée (tronc qui descend, pattes fléchies, chair qui tasse puis rebondit), une à deux images lisibles au ralenti.
2. Duvet : plus aucune touffe détachée du corps ; piquants assouplis et couchés par la vitesse.
3. Peau mouillée : `soak` calculé dans `creature.gd` pour tout corps (pluie, nage, séchage) et écrit dans `skin.gdshader` (réutilisation n° 5). L'entrée « pluie » vient de `dir-monde`.
4. Corps lisible sous l'eau (relever l'ombre de la peau immergée).
5. Optimisations faciles : duvet coupé au loin (`visibility_range_end`, n° 4), `span()` gardé (n° 9), météo cherchée une fois (n° 13).

### Lot C : squelette et pose (`procgen-dev`, Opus : biomécanique)
Fichiers : `godot/locomotion/rig.gd`, `gait.gd`, `joint_drive.gd`, `body_plan.gd`, `motor.gd`, `film.gd` ; Rust seulement si la cause est dans la recette (`crates/creature_mesh/src/families.rs`, `samples.rs`), alors noté dans `docs/studio/pont.md`.
1. À-coups de genou du quadrupède : trouver la cause (cible de pied qui saute, solution d'IK qui change de branche, butée d'articulation) sur un film latéral au ralenti, et la supprimer.
2. Membres qui entrent dans le tronc : hanches et épaules écartées par les capsules de `flesh`, butées lues dans la recette.
3. Planche de marche des sept corps (touches 1 à 7), profil et trois quarts, pas, trot, galop.

## Plans demandés par Tom le 22/12 (préparés sans code)

### Remarques du producteur sur les images, ajoutées aux lots

| Remarque | Va dans |
|---|---|
| Œil blanc et rond qui fait jouet | Lot B : œil enfoncé dans son orbite, sclère sombre ou absente, iris large, pupille propre à l'espèce (fente, barre, trou), paupière qui couvre le haut, reflet humide petit. Fiche `/reference` (yeux réels : seiche, gecko, chèvre, crapaud) avant. |
| En vol, pattes repliées sous le corps comme assis | Lot C : pose de vol des pattes dans `rig.gd` (`_fly_feet`) : traînées vers l'arrière le long du ventre, serrées, sorties vers l'avant à l'atterrissage seulement. |
| Touffes d'herbe plantées dans le dos en vol | Lot B : ce sont les brins de duvet ou de crête qui restent droits ; les coucher par la vitesse. Si ce sont de vrais brins d'herbe du paysage, je le signale à `dir-monde`. À trancher sur la première planche. |

### Plan 1 : éditeur de créature (spec portée par `dir-jeu`)

**Ce qui existe déjà**
- La recette est un arbre de segments (`recipe.rs`) : axe (tronc, cou, queue) ou membre, attache de 0 à 255 le long du parent, direction libre (0,5° de pas), longueur, rayons, symétrie. Poser ou déplacer un **membre** librement est donc déjà possible ; la validation refuse ce qui est hors bornes.
- `Capabilities::of(recette)` recalcule tout (marche, vol, nage, saut, creuser, grimper) : fonction pure, donc relançable à chaque geste de l'éditeur.
- `anatomy.rs` déduit muscles, articulations, ventre, crête, tête et doigts de façon continue : allonger une patte change le corps sans saut.
- `plan.rs` : quelques mesures lisibles dépliées en recette ; `brood.rs` : une différence de corps à la fois, avec gain et prix lus sur le corps.

**Ce qui manque**
1. **Pièces de surface** : la bouche et les yeux ne sont pas dans la recette. `coat.rs` les place seul sur la tête (`eyes(mesh, head)`, `mouth(mesh, head)`). Un organe n'a qu'un genre et une taille par segment, sans place. À ajouter (format 3, les formats 1 et 2 toujours lus) : une liste de pièces `{genre, segment, attache le long du segment, angle autour, taille}`, en entiers. Genres : bouche, œil, narine, oreille, plus les organes étranges. Quelques octets par pièce ; la recette reste sous 8 Ko.
2. **Régime** : un gène de bouche (broyeuse, tranchante, filtreuse, suceuse) qui règle la mâchoire, les dents et le tube digestif (masse et place dans le tronc).
3. **Sens dans `Capabilities`** : un groupe `senses` et un groupe `bite` (voir ci-dessous).
4. **Poser sur la surface** : un lancer de rayon sur la peau qui rend (segment, attache, angle). `organs.gd` sait déjà trouver le sommet le plus proche et son os.
5. **Maillage par étapes** pour l'animation : os seuls, pièces de muscle, peau.

**Ce que la place d'une pièce change vraiment** (tout calculé, rien d'écrit à la main)

| Pièce | Ce qui se calcule | Effet en jeu |
|---|---|---|
| Yeux | Cône de chaque œil depuis sa place et sa normale ; le corps lui-même masque. Champ total, champ commun aux deux yeux, angle mort, hauteur du regard | Yeux de côté : on voit venir de presque partout, mais on juge mal les distances. Yeux de face : saut, piqué et morsure précis, grand angle mort derrière. Yeux hauts : voir par-dessus l'herbe ou hors de l'eau, corps immergé. Taille : vision de nuit, contre masse et fragilité |
| Bouche | Portée = distance de la bouche au point d'appui, cou compris ; hauteur atteinte ; force = muscle de mâchoire × levier (bouche près de la charnière : forte et lente ; au bout d'un museau long : rapide et faible) | Ce qu'on peut brouter, cueillir, saisir ou briser ; boire sans se coucher ; bouche sous le corps : filtrer le fond |
| Narines, oreilles | Hauteur et écartement | Respirer corps immergé ; direction d'un bruit |
| Toute pièce | Masse ajoutée à sa place | Centre de masse déplacé : tête lourde au bout d'un long cou = queue ou pattes avant à renforcer, sinon `fragile`. Traînée en vol et en nage |
| Membres | Déjà calculé | Longueur, levier, muscles disputés dans le tronc |

**Animation de construction** (calculée, 6 à 8 secondes, rejouée en 2 secondes à chaque retouche)
1. **Os** : la colonne pousse de la racine vers les bouts, vertèbre après vertèbre ; les membres bourgeonnent à leur attache et s'allongent dans l'ordre de l'arbre ; chaque articulation prend sa forme (rotule, charnière) avec un petit rebond.
2. **Muscles** : les pièces d'`anatomy.rs` grossissent de l'origine vers l'insertion, les plus gros d'abord ; le corps essaie un pas ou un battement et chaque muscle sollicité se gonfle, ce qui montre à quoi il sert.
3. **Organes et pièces** : la bouche s'ouvre, les yeux se forment et se tournent vers la caméra.
4. **Peau** : elle se referme du ventre vers le dos comme une membrane qui gagne ; le motif (réaction-diffusion, déjà itératif) s'étale à partir de quelques foyers ; duvet et voiles en dernier.
5. **Premier souffle** : la cage se soulève, les paupières clignent, le corps se pose sur ses pattes. Les jauges de capacités montent en même temps (pourcentages).
Technique : front de croissance par sommet (distance à la racine le long de l'arbre, cuite en couleur de sommet) lu par les shaders ; aucun maillage recalculé pendant l'animation. Trois mailles : os (capsules et rotules), muscles, peau.

**Ordre de travail** : (a) format 3 et pièces de surface en Rust, (b) sens et morsure dans `Capabilities`, (c) pose sur la peau et animation côté Godot. (a) et (b) : `procgen-dev` Opus ; (c) : `godot-dev` Sonnet. L'écran lui-même (`godot/editor/**`) est à `dir-jeu`.

### Plan 2 : chaque partie différente (générateur d'espèces par graine)

**Ce qui existe** : `plan::random_creature(graine)` et `random::random_recipe` (pour tests, pas pour le jeu), quatre plans fixes dans `families.rs`, trois chasseurs fixes (`hunter`, `ambusher`, `plunger`), `Capabilities` comme juge, PRNG figé.

**Principe** : la graine de la partie + le site donnent une **faune** : une fonction pure `fauna(graine, site) -> [Espèce]`, espèce = recette + peau + voix + tempérament. Même graine, même faune (sauvegarde = la graine seule).

1. **Grammaire de corps** au lieu de quatre plans fixes. Tirages indépendants : forme du tronc (goutte, dalle, perles, colonne dressée, anneau), nombre de paires de membres (0 à 5), rôle de chaque paire (appui, voile, rame, pince, antenne), port (écarté, dressé, suspendu), cou et queue (absent, court, long, en lame), place de la tête (devant, dessous, au bout d'un mât), nombre et place des yeux, organes étranges (0 à 3). Les quatre plans actuels deviennent quatre points de cet espace.
2. **Viabilité** : chaque tirage passe par `Recipe::new` puis `Capabilities` ; on rejette (et on retire, 32 essais au plus, puis repli sur un plan sûr) ce qui ne tient pas debout, ne peut ni marcher ni nager, est `fragile`, ou ne remplit pas son **rôle**.
3. **Rôles** par site : brouteur, fouisseur, planeur, nageur, et les trois chasseurs. Un rôle est un test sur les capacités, pas un corps : la chasseuse de poursuite doit courir plus vite que la croisière du joueur mais moins que son sprint ; l'Affût doit être bas, lourd et rapide sur 5 m ; l'Aplomb doit voler ou grimper. Le corps qui remplit le rôle change à chaque partie.
4. **Lisible et étrange** : un trait dominant par espèce, exagéré (un seul : pattes, cou, voile, tête, nombre), silhouettes de la même faune tenues à distance les unes des autres (rapport hauteur/longueur, nombre d'appuis, contour), symétrie gardée. Rejet des proportions trop familières (quadrupède à long cou et longue queue).
5. **Peau** : motif (paramètres de réaction-diffusion), deux teintes tirées dans la palette du site (camouflage) ou à l'opposé (avertissement, pour les venimeux), relief, duvet. Les chasseurs d'une même partie ont une signature commune visible de nuit (lueurs, yeux).
6. **Voix** : déjà tirée du corps (`godot/audio/voice`, masse) ; ajouter la graine pour le timbre et le rythme (avec `dir-son`).
7. **Comportement** : tempérament tiré parmi ceux de `core_sim` (`Temperament`), borné par le corps : un corps lent ne poursuit pas (avec `dir-jeu`).
8. **Héritière du joueur** : sans éditeur, tirée de la cellule **et** de la graine ; avec l'éditeur, l'éditeur part de ce tirage.

Où : nouveau module `crates/creature_mesh/src/fauna.rs` (grammaire, rôles, rejet), tests de déterminisme (même graine, mêmes octets) et de viabilité sur 1 000 graines. Agent : `procgen-dev` Opus. Contrôle visuel : planche de 24 espèces de 6 graines, jugée sur « étrange, lisible, pas deux pareilles, pas de dinosaure ».
Demandes : `dir-jeu` (graine de partie, rôles par site, `shore_stage.gd` qui appelle la faune au lieu de `families::hunter`), `dir-technique` (pont : `CreatureBody` depuis une espèce), `dir-son` (voix par graine).

## Petits détails qui font « jeu fini » (demande de Tom, 22/12)

L'image est portée par `dir-monde` ; ceci est la part des créatures. Chaque détail est petit, calculé, et coupé hors de la distance où il se voit.

| Détail | Comment | Lot |
|---|---|---|
| Yeux qui brillent la nuit | Reflet du fond de l'œil : éclat coloré quand l'œil regarde vers la caméra ou une lumière, teinte propre à l'espèce ; trahit la chasseuse dans le noir | B (œil) |
| Regard qui suit | Yeux puis tête puis cou se tournent vers ce qui bouge ou fait du bruit, avec retard et petites saccades ; pupille qui s'ouvre la nuit et se serre à la peur | B, C |
| Clignements et paupières | Clignement irrégulier, plus rapide à l'alerte, demi-clos au repos, fermés sous la pluie battante | B |
| Peau mouillée qui luit | Reflet net et sombre après la nage ou sous la pluie, gouttes qui perlent sur le dos, séchage du dos vers le ventre | B (avec `dir-monde`) |
| Souffle visible au froid | Petite buée à la narine, au rythme du souffle, plus forte après la course ; flancs qui se soulèvent | B, H |
| Petits gestes au repos | Poids qui passe d'une patte à l'autre, queue qui bat, frisson de peau, étirement, secouement après l'eau (gouttes projetées), toilette d'une aile | C |
| Chair vivante | Muscles qui se gonflent sous la peau à l'effort, ventre qui tasse à l'atterrissage, tremblement au froid | B |
| Pieds qui s'adaptent | Doigts qui s'écartent à l'appui, cheville qui épouse la pente, pied qui ne glisse jamais | C |
| Ailes vivantes | Toile qui frémit au vent même fermée, bout d'aile qui vibre en plané, lumière à travers la membrane à contre-jour | A |
| Réactions | Sursaut au bruit, tête rentrée sous la pluie, oreilles ou antennes orientées, poils hérissés à la peur | C, H |
| Traces du vécu | Boue séchée sur les pattes annulée (L12) ; à la place : cicatrices et usure de la robe avec l'âge | plus tard |

## Ensuite

| # | Lot | Agent | Dépend de |
|---|---|---|---|
| D | **Creuser et grimper** : état « creuse » et « grimpe » dans le marcheur, geste des pattes avant, prise des griffes sur tronc et paroi. `Capabilities::dig` et `climb` existent. | `procgen-dev` (Opus) pour le geste ; état du marcheur dans le pont | `dir-technique` (`walker.rs` est dans le pont), `dir-monde` (nature du sol, troncs grimpables, terrain qui se creuse), `dir-jeu` (spec de la règle) |
| E | **Organes de l'an 6200**, d'abord visibles, puis effet dans `Capabilities` : peau noire des radiations, estomac à plastique, venin (glandes, crocs ou aiguillon), flancs électriques, gorge à échos, grande mue. Genres d'organes ajoutés à la recette (`tissue.rs`, format 3 si besoin, format 2 toujours lu). Fiche `/reference` avant. | `procgen-dev` (Opus, Rust) puis `render-dev` (Sonnet, `organs.gd`) | `dir-jeu` (spec des effets), `dir-technique` (pont), `dir-son` (gorge à échos, décharge) |
| F | **Chasseurs différents par le corps** : Affût (bas, large, immobile), Aplomb (tombe d'en haut), en plus de la chasseuse sur échasses ; trois silhouettes qu'on ne confond pas de nuit. Recettes dans `families.rs`. | `procgen-dev` (Opus) | `dir-jeu` (règle `beasts.rs` et pose sur la rive, réutilisation n° 14) |
| G | **Capsules du corps partagées** : une fonction `capsules()` sur `creature.gd` (tirée de `flesh.gd`) pour la neige, l'herbe couchée, les éclaboussures et l'ombre de contact (réutilisation n° 20 et 21). | `godot-dev` (Sonnet) | `dir-monde` (consommateur) |
| H | **Tissu réemployé pour les organes mous** : fanons, barbillons, outres, crête ; retard propre à l'os porteur (réutilisation n° 34), pas l'étoffe complète. | `godot-dev` (Sonnet) | après A et B |
| I | **Cache de peau par recette** et **naissance étalée** (optimisations n° 5, 3, 14) : la grille de sommets d'`organs.gd` est à moi ; le cache est dans le pont. | Sonnet | `dir-technique` (cache dans `creature.rs`), `dir-jeu` (`_brood` dans `shore_stage.gd`) |
| J | **Éventail moins « dragon »** : silhouette à pousser vers l'étrange (proportions, tête, port des ailes), après fiche de référence. | `procgen-dev` | après A |

## Plus tard

- Voiles sans rayons qui se déploient (planeur à patagium), ascendances lues par le vol (avec `dir-monde`).
- Animation à cadence réduite au loin (optimisation n° 7), motif de peau sur plusieurs fils (n° 6, résultat identique au bit près).
- Dents de fouisseur, queue et mains préhensiles, fatigue par la chaleur, chiffre « il manque tant d'aile » pour l'éditeur.
- Archiver `godot/flight/**` (prototype remplacé par `aloft.rs`), après reprise des ascendances.
- Traduire un génome d'`eco_sim` en recette de corps (faune de chaque site).

## Demandes aux autres directions

| À | Demande | État |
|---|---|---|
| `dir-technique` | Reconstruire le pont après tout changement Rust de mon périmètre (noté dans `docs/studio/pont.md`) ; cache de peau par recette dans `crates/godot_bridge/src/creature.rs` ; états « creuse » et « grimpe » dans `walker.rs` | à envoyer au feu vert |
| `dir-monde` | Pluie et immersion pour la peau mouillée (signal ou valeur lue par `creature.gd`) ; nature du sol et surfaces grimpables ; dire sous quelle forme elle veut les capsules du corps | à envoyer au feu vert |
| `dir-jeu` | Spec des effets des organes étranges et de creuser/grimper ; `await` entre les trois petits dans `_brood` ; pose des chasseurs Affût et Aplomb sur la rive | à envoyer au feu vert |
| `dir-son` | Sons liés aux nouveaux organes (gorge à échos, décharge des flancs) quand ils existent | plus tard |

## Demandes reçues

| De | Demande | Réponse |
|---|---|---|
| `dir-jeu` (22/12) | Spec 011 « La Trame » : `TrameChoices`, `compose(cellule, site, choix)`, groupe `senses` mesuré, bouche et yeux sur le maillage, lignes de trame, aperçu en direct, animation de construction. Tranche 1 : régime, bouche, yeux sur la charpente héritée. | Accepté. Mes réserves : `compose` vit dans `creature_mesh` (à côté de `heir`), pas dans `creature_core` ; bouche, yeux et régime entrent dans la recette (format 3), `TrameChoices` n'est qu'une entrée ; `senses` se mesure sur les capsules entières de `Layout`, pas sur le maillage flottant, pour rester déterministe. |
| `dir-jeu` (22/12) | Spec 012 « La Donne » : `corps(genre de chasseur, graine)` et `corps(génome eco_sim, graine)`, bornés. | Accepté. Je demande que la « silhouette de genre » soit un trait (bas et large, haut sur pattes, vient d'en haut) et non un corps fixe, et que les bornes de vitesse soient passées en argument. |
| `dir-jeu` pour `dir-monde` (22/12) | Corps couché pour l'événement « carcasse échouée ». | Accepté, rangé en « Ensuite » : pas une recette à part mais une **pose** (corps sur le flanc, membres relâchés, ventre affaissé, peau terne) appliquée à n'importe quelle recette tirée par la Donne ; sans animation, sans duvet au vent. Specs 011 et 012 : mes cinq corrections sont portées, partage arrêté. |
| `dir-technique` (22/12) | Sept optimisations dans mon périmètre (`docs/optimisation/creature-et-rive.md`, `rendu.md` n° 10) ; ordre voulu pour P2 à P6 du pont. | Accepté. **Lot O** (un agent Sonnet, après le retour de A, B, C) : chasseuse lointaine à cadence réduite, ailes fermées une image sur deux, `lid`/`tone` écrits seulement s'ils changent, pas de rayon au sol en plein ciel, grille de sommets d'`organs.gd`, détails de peau coupés sous le pixel, duvet lu par `VideoSettings.value("down_range", 25.0)`. Motif de peau sur 4 fils (Opus, identique au bit près) : avec le premier lot Rust. La prévenir à chaque commit (elle mesure). Ordre du pont donné : P9, P3, P2, P4, P5, P6 en dernier. `dir-jeu` : caméra de vol dans `godot/shore/shore_camera.gd`, lit `travel()` ; ne rien retirer de `travel()`, la prévenir si le pilotage change. |
| `dir-son` (22/12) | Voix déduite du corps à brancher dans `creature.gd` ; signaux de l'animation de construction (spec 011). | Voix : confiée au lot B (`setup_from_body` avec masse, cou, tête, préréglage seulement ; `species_seed`, `individual_seed` ; `set_voice_state(d)`), la prévenir au commit. **Contrat arrêté pour la construction** : signaux `stage_started(nom)`, `stage(nom, progression)` (peut reculer), `stage_finished(nom)`, étapes `bones`, `muscles`, `parts`, `skin`, `breath` ; `bone_set(length_m: float, position: Vector3)` à chaque os posé ; `part_set(kind)` avec `&"mouth"` ou `&"eye"`. Elle écrit `godot/audio/trame/trame_sound.gd` avec des méthodes du même nom. |
| producteur (22/12) | Skills et boucles du dépôt rappelés dans chaque brief ; aucun lot « fait » sur la seule parole d'un agent. | Transmis aux agents A, B, C ; je juge moi-même chaque planche. |

## Notes au producteur

- 22/12, 18 h 14 : **point de raccord de 18 h (envoyé en retard : session coupée de 15 h 30 à 18 h 10 par la limite d'usage ; le raccord de 16 h n'a pas été fait).**
  - **Livré (commité, jugé sur planches)** : ailes A2 `8409b11` et A3 `a34a884` ; allures et ressorts des petits corps C2 `8056bee` ; faune tirée R3 `b19b090` ; têtes sans museau des corps de départ R4 `3ef32cb` ; animation de construction T `aa0a85f` ; robe tirée des chasseurs `Looks.dyed` `e7cd7f2` ; solveur de toile en Rust A4 `f3e50e3` (compile, clippy et tests existants verts, comparé au GDScript par l'agent : 51,5 ms → 0,53 ms pour toutes les ailes ; sans test Rust propre ni banc, pas branché).
  - **Livré mais pas encore branché par une autre direction** : solveur de toile (classe à exposer par `dir-technique`, signature pas encore écrite par moi) ; animation de construction dans l'écran de la Trame (`dir-jeu`, en cours à 15 h 30, état inconnu) ; ébauche de peau P20 dans l'écran (`dir-jeu`) ; `species_body` (espèces de la faune) appelé nulle part en jeu.
  - **Attendu d'une autre direction** : capture des chasseurs teints par `Looks.dyed` (`dir-jeu`) ; retour chiffré de `dir-son` sur le rythme de la construction ; mesure de la première ouverture de la Trame avec l'ébauche.
  - **Peut-être oublié (relu `docs/ESSAIS.md`)** : « caméra bizarre, surtout en vol » (Jeu, avec Créatures) : rien fait de mon côté, jamais demandé par `dir-jeu` ; « manque de réalisme » : le coût de la toile (18,8 ms) et le plané de profil restent ouverts ; rien de mes lots n'a été vu en jeu sur la rive par moi ; nouvelles têtes jamais vues dans Godot (contrôle en cours) ; `docs/systemes/creatures-sens.md` pas mis à jour après R4 ; `rig.gd` à 1 478 lignes ; figé de 0,4 s dans `Creature.setup`.
  - **En cours (trois agents courts, fin 19 h au plus tard)** : fin de B3 (ailes mouillées trop pâles, planche, doc), fin de A5 (plané : jamais vu tourner), contrôle visuel des nouvelles têtes (lecture seule). Vérification de l'état commité lancée.

- 22/12, 15 h 25 : **LIMITE D'USAGE ATTEINTE, session arrêtée.** Commité et jugé aujourd'hui : A2, A3 (ailes), C2 (allures, ressorts des petits corps), R3 (faune), R4 (têtes des corps de départ, `3ef32cb`), T (animation de construction, `aa0a85f`), `Looks.dyed`. Dernière vérification verte : `eec4624` (couvre A2, R3) ; **pas couverts** : C2, T, A3, R4. **Arrêt demandé aux trois agents en cours, travail NON commité et NON jugé dans l'arbre** : B3 (shaders de peau, `living_skin.gd`, `soft_flesh.gd`, `creature.gd`), A4 (solveur de toile en Rust, nouveau module `creature_mesh`), A5 (`wing_pose.gd`, `flight_film.gd`, `veil_film.gd`). À la reprise : vérifier qu'aucune fenêtre Godot ni `godot.lock` ne reste, juger leurs sorties sous `out/essaim/dir-creatures/lot-b3|lot-a5/`, commiter ou annuler fichier par fichier, relancer `bash scripts/verify-commit.sh`. Restent : contrôle visuel des corps de départ dans Godot après la DLL (R4), figé de 0,4 s dans `Creature.setup`, coût de la toile (18,8 ms), quatre listes du raccord de 16 h non envoyées.

- 22/12, 15 h 19 : **lot R4 commité (têtes des corps de départ)**, jugé par moi sur `out/essaim/dir-creatures/lot-r4/planche.png` (avant/après) ; tests, clippy et `cargo check --workspace` relancés par moi : verts. Plus de museau de reptile sur les 4 familles du joueur ni sur les 3 chasseurs fixes : yeux sur pédoncules (Éventail, Aplomb), étoile de rayons (Dalle, Affût), mât au milieu du dos (Échasses, Coureuse), bouclier (Chapelet, qui garde un air de fourmi). Tronc, membres et voiles intacts (masse et locomotion à moins de 3,3 %). **Risques, rien vu dans Godot** : fente de bouche et narines du shader, gestes de tête, yeux hors de l'os de tête, nouveaux os en marche et en vol, sens changés donc équilibre (`core_sim`). Le « Quadrupède » des films vient de `samples.rs`, non touché : il garde sa tête. Ligne dans `pont.md`, messages à `dir-technique` et `dir-jeu`. À faire après la DLL : **lot V** (voir les corps de départ dans Godot, corriger shader et gestes). En cours : B3, A4 (solveur de toile en Rust).

- 22/12, 15 h 17 : **lot A3 commité (ailes)**, jugé par moi sur `out/essaim/dir-creatures/lot-a3/final/planche.png` et `vol-apres/planche.png`. Tenu : dépliage lisible (lame puis éventail), ailes symétriques au toucher vues de face, sol et échine jamais traversés, croisements à 2 relevés, repos résolu une image sur deux. Pas tenu : traversée du corps 1,4 cm (cible 0,5), étirement local 1,69 sur une rangée de 4 cm au poignet, et surtout **le vol plané vu de profil reste un paquet plat et froissé** (vignettes d'approche du film de vol) : il faut un dièdre. **Alerte coût** : `solve` de la toile mesuré à 18,8 ms en moyenne (25,2 avant), machine chargée ; même divisé par deux au calme, c'est hors budget pour 60 images/s. Suite : **lot A4** (solveur de toile en Rust, P6 de `pont.md`) et **lot A5** (dièdre en plané, `wing_pose.gd` seul). Films : `lot-a3/vol-apres/film-vol.mp4`, `lot-a3/final/film-depliage.webp` (pas ouverts par moi). En cours : R4, B3, A4, A5.

- 22/12, 15 h 10 : **lot T commité (animation de construction)**, jugé par moi sur `out/essaim/dir-creatures/lot-t/tour-final/planche_heiress.png` et `planche_fauna_species.png` (film muet `construction_heiress.mp4`, 8 s, pas ouvert par moi). Les cinq étapes se lisent sur le vrai corps : squelette os par os, chair écorchée, bouche et yeux, peau du ventre vers le dos, souffle. Nœud `BodyBuild` (`godot/creature/build/body_build.gd`), signaux au contrat de `dir-son`, avance, arrêt et recul. Faible : phase de peau rose pâle, bouche et yeux petits à l'échelle, grande voilure qui sort du cadre, squelette de la chasseuse qui flotte avant ses pattes, premières images presque vides. Pas mesuré : coût ; le `discard` ajouté dans `skin.gdshader` touche tous les corps (à auditer). Son branché dans le banc mais **pas écouté**. **Pas encore branché dans l'écran de la Trame** : appel envoyé à `dir-jeu` et `dir-son`. Page `docs/systemes/creatures-construction.md`, indexée. **Lot B3 lancé.** En cours : A3, R4, B3.

- 22/12, 14 h 52 : **lot C2 commité**, jugé par moi sur `out/essaim/dir-creatures/lot-c2/planche-film-allures.png` et `planche-film-vol.png` (films `film-allures.mp4` 12 s et `film-vol.mp4` 21 s, pas ouverts par moi ; les chiffres sont ceux de l'agent). Galop et trot nettement moins saccadés, pattes hors du tronc, pied posé au sol à l'atterrissage, nage en alternance, **ressorts stables sur les petits corps** (demande de `dir-jeu` : plus besoin du pas de 1/90 s). Faible : suspension du galop peu lisible, chapelet nerveux, régression de la dalle au trot, **ailes froissées en vol plané d'approche** (transmis au lot A3), `rig.gd` à 1478 lignes. P19 fait par `dir-technique` (`ca577fc`, cache de corps sans visage) ; DLL attendue vers 15 h. En cours : T, A3.

- 22/12, 14 h 42 : **lot R3 commité (`b19b090`)**, jugé par moi sur `out/essaim/dir-creatures/lot-r3/planche.png` ; tests des deux crates, clippy et `cargo check --workspace` relancés par moi : verts. Tenu : sept avants étranges sans museau (dôme, pédoncules, trompe, bouclier, sans tête, mât, étoile), chasseurs volants à 1, 2 ou 3 paires de voiles distincts du joueur, bornes de pointe ramenées dans la plage, `axis` jamais sous 1,0, teintes hors rouge-orangé testées, motif sur 4 fils identique au bit près. Faible : `Sky-0` et `Sky-2` se ressemblent encore (libellule), la trompe se lit comme un nez, pattes et pieds identiques d'un corps à l'autre ; écart dans une faune garanti seulement si les graines se suivent ; les corps de départ du joueur gardent leur tête de reptile (`families.rs` non touché). **Aperçu de la Trame** : cause trouvée (maillage, poids et motif refaits à l'identique à chaque choix, environ 1,8 s en Rust) ; `creature_mesh::grow` puis `Grown::wear` rendent un nouveau visage en 4 à 6 ms (mesure Rust bruitée, pas vue en jeu). Demande écrite dans `pont.md` (cache dans `skin_of`), message à `dir-technique`. Rien de tout cela vu dans Godot. Page `creatures-faune.md` à jour. En cours : C2, T.

- 22/12, 14 h 28 : **chasseurs confondus avec le joueur** (retour du producteur sur `out/essaim/dir-jeu-donne/beast2-23-1-p4.png`). Cause : la rive habille les chasseurs tirés avec le préréglage fixe `Looks.walker`. Livré : `Looks.dyed(look, FaunaSim.hide(seed))` dans `skin_presets.gd` (`e7cd7f2`) : robe tirée (jamais rouge-orangé), voiles sans ocelles ; **pas vue dans Godot**, à brancher par `dir-jeu` dans `shore_stage.gd` (appel envoyé). Silhouette des volants distincte du corps volant du joueur : précisé au lot R3.

- 22/12, 14 h 27 : deux demandes de `dir-jeu`. (1) **Aperçu de la Trame trop lent** (environ 3 s par choix) : mesure par étape et entrée « ébauche » (cible moins de 300 ms) ajoutées en priorité au lot R3 ; côté écran, `dir-jeu` fait un cache par recette et un pré-calcul du choix survolé. Suite : ligne dans `pont.md` + DLL quand R3 rend. (2) **Ressorts de `rig.gd` qui divergent sur les petits corps** (Affût tiré, hanche 0,14 m, valeurs non finies au pas d'une image ; `Air.COIL` aussi) : ajouté en priorité au lot C2. Les trois chasseurs de la rive sont maintenant tirés par `FaunaSim.hunter_body` (`dir-jeu`, `1db7a23`) : la Donne est en jeu pour les chasseurs. Rappel : le pont prend les bornes de pointe en m/s.

- 22/12, 14 h 20 : **lot A2 commité (`8409b11`)**, jugé par moi sur `out/essaim/dir-creatures/lot-a2/atterrissage/planche-atterrissage.png` et `lot-a2/tour-3/planche.png`. Tenu : plus de ruban à l'atterrissage (ailes à plat 0,18 s puis repli), piqué en V lisible, cabré lisible, croisements presque disparus (4 relevés, sous l'eau). Pas tenu : traversée du corps 2 à 3 cm, dépliage en petit amas, ailes dissemblables au toucher, un pic d'étirement à 1,62 non expliqué, optimisation non faite. Film : `lot-a2/atterrissage/film-atterrissage.webp` (2 s). Fiche `tissu-stable.md` pas encore appliquée : **lot A3** en file. **`bash scripts/verify-commit.sh` sur l'état commité `a571d49` : `VERIFY: PASS`** (les lots B, C, O, R1, A, R2, B2 y sont ; A2 ne l'est pas encore). Page `docs/systemes/creatures-ailes.md` à jour. **Lot R3 lancé** (Rust). En cours : C2, T, R3.

- 22/12, 14 h 20 : **règles 9 et 10 de la charte** (commit `15faf1b`). Recherche en ligne sur chaque tâche : deux agents Haiku lancés, fiches `docs/references/tissu-stable.md` (pour A2 : étirement borné, attaches qui bougent vite, collisions, plis) et `docs/references/tetes-etranges.md` (pour R3 et l'éditeur : têtes non reptiliennes tirées du vivant réel). **Points de raccord à 16 h 00 et 18 h 00** (intégration 19 h 30) : pour l'heure dite, lot en cours terminé et commité ; rien de nouveau lancé avant d'avoir écrit ici et envoyé au producteur quatre listes : livré ; livré mais pas branché par une autre direction ; attendu d'une autre ; peut-être oublié (relire `docs/ESSAIS.md`). Points les plus attendus : animation de construction reliée à l'écran de `dir-jeu` et aux sons de `dir-son` ; atterrissage des ailes.

- 22/12, 14 h 15 : **règle 8 de la charte (documenter chaque lot)** appliquée. Rattrapage écrit par un agent Sonnet, d'après le code commité, sans rien lancer : `docs/systemes/creatures.md` (entrée) et `creatures-recette.md`, `-sens.md`, `-faune.md`, `-peau.md`, `-ailes.md`, `-pose-et-allures.md`, `-optimisations.md`, `-voix.md`, `-bancs-et-planches.md` ; `docs/README.md`, lignes créatures de `docs/ETAT.md` et `docs/CHECKLIST.md` ; `docs/references/vol-et-nage.md` marquée obsolète. **À chaque lot suivant** : mettre à jour la page du système dans le même commit ou le suivant (ailes après A2, pose après C2, peau après B3, faune après R3 ; page neuve `docs/systemes/creatures-construction.md` pour le lot T). **Constat important** : ni `TrameSim` ni `FaunaSim` ne sont encore appelés par Godot, la chasseuse reste le corps fixe, et rien n'appelle `ShoreSim.set_build` : rien de la Trame ni de la Donne n'est donc encore en jeu (branchement à `dir-jeu`).

- 22/12, 14 h : critique du producteur sur `planche-b2.png`, **lot B3 à lancer après T** (T tient un crochet dans `skin.gdshader`) : (1) sec, à moitié sec et mouillé presque identiques à 6 m : assombrissement plus franc, reflet plus large, lisible à distance de jeu ; (2) chair à l'atterrissage invisible sur les six images : l'amplifier et la montrer en film ; (3) buée à peine visible sur la chasseuse ; plus : ailes qui se mouillent avec le corps. **Fond, pour R3 et l'éditeur** : les deux corps de départ gardent une tête « reptile » de près (museau, œil de côté, fente de bouche) ; Tom veut de l'étrange : têtes à varier dans la grammaire (`fauna.rs`, `anatomy.rs`) et dans les plans de `families.rs`.

- 22/12, 13 h 55 : DLL copiée à 13 h 49 (format 3, `TrameSim`, sens, `bone` par œil, `FaunaSim`). **Lot B2 commité (`e8f7826`)**, jugé sur `out/essaim/dir-creatures/lot-b2/planche-b2.png` : paupière couleur de peau avec fente (bon sur la chasseuse, contour seul sur l'éventail), éclat de nuit adouci, mouillé net de près et visible à 6 m, crête en crins fins, buée au froid (`Creature.set_cold`), une orbite par œil, `organs.gd` découpé (`organs_heritage.gd`). Faible : stade « à moitié sec » subtil, ailes qui restent sèches, chair à l'impact discrète, buée qui ne traîne pas en course. `bash scripts/verify-commit.sh` lancé sur cet état (résultat à noter). **Lot T lancé** (Sonnet : animation de construction, fichiers neufs sous `godot/creature/build/`, sorties sous `out/essaim/dir-creatures/lot-t/`). En cours : A2, C2, T. En file : R3 (Rust).

- 22/12, 13 h 45 : pont de la faune écrit par `dir-technique` (`7e77535`, classe `FaunaSim` : `hunter_body(kind, seed, sprint_min, sprint_max)` en m/s, `species_body(traits, seed)`, `hide(seed)` avec `pattern` pour `grow_skin`). **Lot C2 lancé** (Opus : galop, trot, éventail, chapelet, bipède, nage, atterrissage, deux films sous `out/essaim/dir-creatures/lot-c2/`). **Lot R3 à lancer dès qu'un agent rend la main** (Rust, petit) : `hide` ne tire plus `axis` sous 1,0 ; `hunter_body` hors de 6 à 16 m/s ramène les bornes dans la plage atteignable au lieu de rendre le chasseur fixe ; varier les Aplombs ; écarter les silhouettes d'une même faune ; motif de peau sur 4 fils identique au bit près. Puis **lot T** (animation de construction, Godot).

- 22/12, 13 h 40 : **lot R2 commité (`dbb2725`)**, tests, clippy et `cargo check --workspace` relancés par moi : verts. Planche jugée : `out/essaim/dir-creatures/lot-r2/planche.png` (28 corps de 4 graines, sans peau) : corps vraiment étranges et variés, aucun dinosaure franc. Faible : les trois Aplombs sont le même papillon (la voile domine), une espèce en « canard » (3-espece2), rien n'écarte les silhouettes d'une même faune, robes jamais vues dans Godot, marque rouge-orangé des chasseurs à poser côté peau. Demande P15 dans `docs/studio/pont.md`, `dir-technique` prévenue. **Suite R3 (plus tard)** : varier les Aplombs, écarter les silhouettes d'une faune, motif de peau sur 4 fils.

- 22/12, 13 h 26 : seconde copie de la DLL annoncée pour 13 h 50 (Trame, Donne, chasseurs tirés, `bone` par œil), construite sur l'état commité à 13 h 40 : **le lot R2 n'y sera pas**, il faudra demander la reconstruction suivante à `dir-technique` après son commit. Verrou Godot de pause pris par moi à 13 h 47, à retirer au message « DLL copiée ». (Les heures des notes ci-dessous ont été corrigées : elles avaient été écrites sans regarder l'horloge.)

- 22/12, 13 h 25 : **lot A, première passe commitée (`9d467f0`), pas finie.** Jugé sur `out/essaim/dir-creatures/lot-a/tour-final/planche.png`. Bon : aile fermée (lame plissée contre le flanc, vignettes 01, 02, 11), veines et contre-jour, yeux de paon en vol. Mauvais : au contact de l'atterrissage une aile s'étire en long ruban vers le ciel (vignette 10), piqué en éventail cassé, cabré et dépliage illisibles, 1,5 cm de traversée sous l'eau, rayons qui se croisent, capture sous l'eau mal cadrée. **Lot A2 lancé** (Sonnet) sur ces points, avec contrôle d'étirement au journal, planche d'atterrissage serrée et film ; sorties sous `out/essaim/dir-creatures/lot-a2/`. En cours aussi : B2 (peau), R2 (faune). **File d'attente** : C2 (Opus : galop, trot, nage, film de vol), T (animation de construction, après B2 qui tient `skin.gdshader`).

- 22/12, 13 h 20 : **pont de la Trame écrit par `dir-technique` (`e87e919`), pas encore dans la DLL** (groupée avec la Donne et mon lot R2 ; la prévenir au commit de R2). API côté Godot, classe `TrameSim` (`crates/godot_bridge/src/trame.rs`) : `compose(cell, choices) -> {recipe, capabilities, diet, parts}`, `lines(recipe)`, `choices(bytes)`, `choice_bytes(dict)` ; `CreatureBody.capabilities()["senses"]` ; `take_skin()["eyes"][i]["bone"]`. Décisions prises : `dir-jeu` veut 170° de champ et 100° de recouvrement pour des yeux en avant (réglage confié à R2) ; `compose` doit refuser une pièce hors de ses lignes (confié à R2) ; chaque œil attaché à son os et tous les yeux lus par le shader (confié à B2). **Animation de construction (lot T, à lancer dès qu'un agent rend la main)** : côté Godot seulement, avec `bones()` et `take_skin()` ; muscles = peau rendue « écorchée » ; signaux convenus avec `dir-son` (`godot/audio/trame/trame_sound.gd`).

- 22/12, 13 h 15 : **lot R1 commité (`099b909`)** : recette format 3 (pièces de surface, régime), groupe `senses`, `TrameChoices`, `compose`, `trame_lines`. Tests et clippy des deux crates relancés par moi : verts. Demande de pont écrite (dernière ligne de `docs/studio/pont.md`), `dir-technique` et `dir-jeu` prévenues. **Reste de la spec 011 côté créatures** : champ des yeux en avant trop large (189 à 225° contre 140° dans la spec, attente de la réponse de `dir-jeu`), forme de bouche selon le régime, `skin.gdshader` qui dessine la fente jusqu'au museau et ne lit que `eyes[0]` (bouche basse et seconde paire à reprendre), lignes de trame sur les capsules et non sur la peau, animation de construction (signaux convenus avec `dir-son`), aperçu en direct. Tout cela attend la reconstruction du pont.
- 22/12, 13 h 15 : **lot R2 lancé** (Opus, Rust seul : `fauna.rs`, chasseurs par genre et graine avec bornes de vitesse, espèces du site, robe, quadrupède d'essai aux épaules écartées ; planche sous `out/essaim/dir-creatures/lot-r2/`). En cours aussi : A (ailes), B2 (peau).

- 22/12, 13 h 10 : **lot O commité (`d72084e`)**, image de près identique (`out/essaim/dir-creatures/lot-o/planche-pres.png`), `dir-technique` prévenue pour mesurer. Non vérifié : reconnaissance du joueur sur la rive (`get_parent().player`), atterrissage après un vrai vol avec les rayons coupés, retour de la chasseuse dans le champ : à contrôler au film de vol du lot C2. Pas fait : ailes fermées une image sur deux (fichier tenu par A), motif de peau sur 4 fils (lot Rust).
- 22/12, 13 h 10 : **lot B2 lancé** (Sonnet : paupière fermée, mouillé à distance de jeu, crête, éclat de nuit adouci, séquence d'impact, buée au froid `set_cold`, découpe d'`organs.gd`). Captures sous `out/essaim/dir-creatures/lot-b2/`. En cours aussi : A (ailes), R1 (Rust spec 011). **À lancer quand A rend la main** : C2 (Opus : galop, trot, éventail et chapelet nerveux, nage, film de vol avec atterrissage).

- 22/12, 13 h : **lot C commité (`431a2bc`)**, jugé sur `out/essaim/dir-creatures/lot-c/tour-3/corps-vol.png` et `marche-trot.png` ; verify non lancé. Pattes traînées en vol : tenu. Genoux : bon au pas, atténué au trot, galop encore saccadé. **Reste (lot C2)** : galop, trot (poitrail bas), éventail et chapelet nerveux, nage à regarder (`_fly_feet` la pilote aussi), film pour juger la fluidité. **Rust souhaité** (à joindre au lot Rust suivant) : quadrupède de `samples.rs`/`families.rs` : épaules à x ≈ 0,18, antérieurs 10 % plus longs ; `walker.rs` (pont, `dir-technique`) : exposer la vitesse du choc `impact`. `travel()` : liste des clés présentes et manquantes envoyée à `dir-jeu`.
- 22/12, 13 h : **lot O lancé** (Sonnet : optimisations de `dir-technique` dans `creature.gd`, `rig.gd`, `organs.gd`, `living_skin.gd`, `skin.gdshader` ; pas `veil_rig.gd`, tenu par A). La prévenir au commit.

- 22/12, 13 h : **lot B, première passe commitée (`3040082`), pas finie** (verify non lancé). Jugé sur `out/essaim/dir-creatures/lot-b/planche-yeux.png` et `planche-finale.png`. Bon : œil de jour, éclat de nuit seulement de face, duvet enraciné, vibrisses, `creature.set_rain(0..1)`, voix tirée du corps (`species_seed`, `individual_seed`, `set_voice_state`), duvet coupé à 25 m. **Reprise B2 à lancer** quand `creature.gd` est libre : paupière fermée (dôme gris bombé), mouillé invisible à distance de jeu, crête de la chasseuse encore en piquants, chair à l'impact à juger en film, sous l'eau à vérifier sur la rive, `organs.gd` (plus de 1 000 lignes) à découper, duvet lu par `VideoSettings.value("down_range", 25.0)`.
- 22/12, 13 h : **lot R1 lancé** (Opus, Rust seul : recette format 3 avec pièces de surface et régime, groupe `senses`, `TrameChoices`, `compose`, lignes de trame). À son retour : ligne dans `docs/studio/pont.md` (P9) et message à `dir-technique`. En cours aussi : A (ailes) et C (pose). Verrou Godot `out/essaim/dir-creatures/godot.lock` tenu par moi pendant la copie de la DLL (fichier `PAUSE-DLL.txt`), à retirer au message « DLL copiée ».

- Consigne du producteur (22/12) : enchaîner les lots jusqu'à 20 h sans attendre de réponse ; pour 19 h 45, tout commité, fenêtres Godot fermées, aucun agent en cours, note finale. Ordre après A, B, C : part créatures de la spec 011 (pièces de surface, `compose`, sens), puis spec 012 (faune par graine) ; ces deux lots touchent au Rust, donc ligne dans `docs/studio/pont.md` et message à `dir-technique`.

- 22/12, après le feu vert : lots A (ailes, Sonnet), B (peau, œil, duvet, Sonnet) et C (pose : pattes en vol, genoux, membres dans le tronc, Opus) lancés ensemble, périmètres disjoints, sans Rust, une fenêtre Godot à la fois par verrou `out/essaim/dir-creatures/godot.lock`. Captures attendues sous `out/essaim/dir-creatures/lot-{a,b,c}/`.

- 22/12 : deux fiches de référence écrites par des agents Haiku, non relues en détail : `docs/references/yeux.md` (lot B : pas de blanc, pupille selon le mode de vie, éclat nocturne selon l'angle, œil enfoncé) et `docs/references/ailes-repliees.md` (lots A et C : repli en éventail puis plis, pattes traînées en arrière ou collées au bord de la voile, atterrissage en 0,5 s ailes en frein). Lacunes notées dans les fiches (durées précises, translucidité, iris).

- 22/12 : plans « éditeur de créature » et « chaque partie différente » écrits ci-dessus, sans code ; remarques sur l'œil, les pattes en vol et les touffes dans le dos rangées dans les lots B et C.
- 22/12 : tableau écrit, lecture faite, briefs A, B, C prêts. Rien lancé, rien vérifié. En attente du feu vert.
