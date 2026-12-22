# Pose et allures

> **Chantier en cours** : galop, nage (lot C2 ; aussi trot, éventail, chapelet, bipède, atterrissage). `rig.gd`, `gait.gd`, `film.gd` et `flight_film.gd` sont modifiés et non commités. Cette page décrit l'état commité.

Entrée : [creatures.md](creatures.md). Étude : [locomotion.md](../references/locomotion.md).

## Qui décide quoi

- **Rust** décide où est le corps, à quelle vitesse, s'il saute, nage ou vole (`walker.rs`, `aloft.rs`, d'après les capacités).
- **Godot** décide seulement la pose. Elle n'est pas synchronisée : deux clients peuvent différer d'un pas.

## Où est le code (`godot/locomotion/`)

| Fichier | Rôle |
|---|---|
| `motor.gd` | recopie l'état de mouvement rendu par `CreatureBody.advance` |
| `body_plan.gd` | lit le squelette : colonne, cou, tête, queue, pattes, ailes, ceintures (`read`) |
| `rig.gd` | toute la pose (`advance`) |
| `gait.gd` | l'allure : phases, facteur d'appui, fréquence, foulée |
| `joint_drive.gd` | dernière étape, os par os : la pose voulue devient la pose affichée ; tonus des muscles |
| `creature.gd` | assemble le tout (`advance`, `travel`) |

`rig.advance` enchaîne : allure, réception, pieds, appuis du tronc, colonne, pattes, bras, queue, tête, ailes, `drive`.

## Les allures

Une seule loi pour tous les corps : une vague qui remonte de l'arrière vers l'avant, les deux flancs en opposition.

| Paires de pattes | Allures |
|---|---|
| 1 | marche, course (phase de vol) |
| 2 | pas, trot, galop |
| 3 et plus | vague, intermédiaire, tripode |

La vitesse est lue en nombre de Froude : même allure à toutes les tailles. Le galop n'existe que si le corps en est capable (`gallop_from`, des capacités) et avec deux paires.

## Pose

- **Pieds** : posés par lancer de rayon ; cinématique à deux os ; une patte tendue à bout part en avance. L'extension et le repli sont amortis (`TAUT`, `FOLD`).
- **Tronc** : porté par des ressorts au-dessus des appuis ; il descend puis remonte à la réception.
- **Repos** : le poids passe d'un côté à l'autre, la tête fait des saccades, la patte déchargée se détend.
- **Tête** : garde son assiette, regarde la cible (`look_target`), tombe quand le souffle manque.
- **Os portés** (`plan.carried`, `_pose_carried`) : mât, pédoncules, rayons d'étoile, croissant, et tout os que rien d'autre ne pose. Ils suivent leur parent d'un bloc, avec un léger ballant borné (`CARRIED_SWAY`), et leurs yeux avec eux.
- Une chair soudée d'un bout à l'autre n'est ni un bras ni une charge : elle ne raccourcit pas le cou (`_is_carried_limb`).
- Avant la première image calculée (`setup`, `move_to`), `_pose_rest` met tout le corps à sa pose de repos : aucun os à l'origine du monde.
- **Vol** (`_fly_feet`, `_loose_leg`) : pattes traînées le long du ventre, sorties dans la dernière demi-seconde.
- **Nage** : les mêmes fonctions ; qui nage en ramant bat des pattes, qui nage de la queue les traîne.
- **Membres et tronc** : un pied ramené est écarté du tronc (`_out_of_trunk`).

## Voir et mesurer

- `locomotion_proof.tscn` : touches 1 à 7, B pour voir les appuis.
- `--sheet=chemin.png` : six images d'un cycle, caméra fixe.
- `--metrics=secondes` : lignes `LOCO` (pattes dans le tronc, glissement, surextensions, à-coups de genou).
- Films : `film.tscn` (allures et sauts), `flight_film.tscn` (vol et nage).

Détails : [bancs](creatures-bancs-et-planches.md).

## Réglages

| Quoi | Où |
|---|---|
| `TAUT_FROM`, `TAUT`, `FOLD_FROM`, `FOLD`, `LANDING_S`, `AIRBORNE_HIPS`, `HEAD_YAW` | en tête de `rig.gd` |
| Facteur d'appui, retard entre pattes, seuils de Froude, foulée | `gait.gd`, `advance` |
| Souplesse musculaire | `joint_drive.gd` (cinématique ; point de remplacement pour un modèle musculaire) |
| Vitesses, saut, souffle | Rust : `tuning.rs`, `walker.rs` |

## État honnête (lot C2, jugé sur `out/essaim/dir-creatures/lot-c2/planche-film-allures.png` et `planche-film-vol.png`)

Mesures de l'agent sur 420 images par corps et par allure ; « saut » = image où la vitesse du genou change de plus de 500 ou 1000 °/s.

| Point | État |
|---|---|
| Trot du quadrupède | atténué : pire saut 857 → 734 °/s, pattes dans le tronc 58 → 4 |
| Galop du quadrupède | très atténué : sauts > 1000 de 86 à 3 ; suspension peu lisible, non mesurée |
| Éventail, chapelet | atténués ; le chapelet lancé reste le plus nerveux |
| Bipède | pattes dans le tronc 31 → 1 (course) |
| Atterrissage | pied porteur à 1 mm du sol, saut du genou à la pose divisé par deux environ |
| Nage | quadrupède qui rame en alternance (sens corrigé) ; vu une fois |
| Ressorts sur petits corps | solution exacte : aucune valeur non finie de 1/30 à 1/144 s pour des hanches de 0,14 et 0,05 m ; le ramassé du saut descend à 0,55-0,65 de la hauteur |
| Régressions | dalle au trot : sauts > 500 de 56 à 144 ; chapelet au pas 0 → 4 |
| Vol plané d'approche | les ailes font un paquet froissé au-dessus du dos (vu sur la planche du film de vol) : à corriger côté ailes |
| En jeu sur la rive | non vérifié |

Films : `out/essaim/dir-creatures/lot-c2/film-allures.mp4` (12 s), `film-vol.mp4` (21 s). Commandes : `--write-movie <sortie.avi> --fixed-fps 30 res://locomotion/film.tscn -- --cut=gaits` et `res://locomotion/flight_film.tscn -- --cut=flight`.

Réglages ajoutés : dans `gait.gd`, `low` (hauteur de marche), `goal_duty` (part d'appui), `_flank` (décalage gauche-droite), `tight` (onde des corps à plus de trois paires) ; dans `rig.gd`, `TOE_OFF`, `PEAK_AT`, `STEP_LIMIT` (borne des ressorts par pas de temps).

## Reste à faire

- Suspension du galop, chapelet lancé, dalle au trot (régression), genou du quadrupède encore à 3656 °/s en pointe dans `locomotion_proof`.
- Très petits corps (0,05 m) qui décollent du sol sur terrain bosselé.
- `rig.gd` fait 1478 lignes (`gdlint` en admet 1000) : à découper.
- Coût par patte non mesuré.

## Le mât regarde (lot S2, 22/12 au soir)

Quand tous les yeux sont réunis sur un os porté et dressé (Échasses, Coureuse), cet os est le **mât** (`Plan.mast`, trouvé par `Creature._find_mast`) : c'est lui qui prend le regard (`_gaze`, lacet et tangage, même ressort), le bout du tronc ne pivote presque plus, et `eye_point()` rend le haut du mât. `organs.gd` (`_plan_face`) lui pose un visage : renflement, trois yeux grandis et écartés ; les poches et les yeux en plus de la robe ne sont plus dessinés sur le mât. Un os dressé qui porte tous les yeux compte comme mât même si la recette le désigne comme tête. Limites : le renflement est lisse et brillant à côté de la peau, le bout du mât dépasse en bouton, à 40 m les yeux ne font pas un point clair net. Planches : `out/essaim/dir-creatures/lot-s2/planche.png`, `lot-s1/planche.png`.
