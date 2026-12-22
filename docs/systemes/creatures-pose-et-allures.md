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

## État honnête (lot C, `431a2bc`)

| Point | État |
|---|---|
| Pattes traînées en vol | vu sur planche |
| Genoux au pas | bon |
| Genoux au trot | atténué |
| Galop | encore saccadé |
| Éventail et chapelet | nerveux |
| Nage | à regarder |
| Fluidité sur film | non jugée |

## Reste à faire

- Galop, trot (poitrail bas), nage, atterrissage.
- Corps sans pattes : la reptation est calculée en Rust, aucune pose dédiée trouvée dans `rig.gd` (non vérifié en détail).
- Creuser et grimper : ni état ni geste.
- Épaules du quadrupède d'essai et vitesse du choc à exposer par le pont.
