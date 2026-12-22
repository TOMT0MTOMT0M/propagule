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

Aucune.

## Notes au producteur

- 22/12 : tableau écrit, lecture faite, briefs A, B, C prêts. Rien lancé, rien vérifié. En attente du feu vert.
