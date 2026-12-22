# La pose des créatures en Rust

> **État au 22/12/2026** : porté et rejoué hors ligne. **Pas branché dans le jeu** : Godot affiche toujours la pose de `rig.gd`.

Entrée : [creatures.md](creatures.md). Pourquoi : [creatures-optimisations.md](creatures-optimisations.md) (la pose pèse 70 % du temps d'un corps). Ce que fait la pose : [creatures-pose-et-allures.md](creatures-pose-et-allures.md).

## Où est le code (`crates/creature_mesh/src/rig/`)

| Fichier | Porte | Rôle |
|---|---|---|
| `mod.rs` | `rig.gd` | `Rig` : création, remise à zéro, image, réception, accès en lecture |
| `world.rs` | `motor.gd` (ce que lit la pose) | `Motion`, `Ability`, sol et coups d'œil injectés |
| `plan.rs` | `body_plan.gd` | colonne, cou, queue, pattes, bras, ailes, ceintures |
| `gait.rs` | `gait.gd` | allure |
| `feet.rs`, `legs.rs` | `rig.gd` | pas et appuis ; genou, sortie du tronc |
| `trunk.rs`, `ends.rs`, `carried.rs` | `rig.gd` | ceintures et colonne ; queue, cou, tête ; bras et os portés |
| `air.rs` | `rig.gd` | saut, vol porté, nage |
| `wings.rs`, `flesh.rs` | `wing_pose.gd`, `flesh.gd` | geste des ailes ; capsules du corps |
| `drive.rs` | `joint_drive.gd` | tonus des muscles |
| `math.rs` | Godot | mêmes définitions de `slerp`, `Basis(Quaternion)`, ressorts |

Mêmes constantes et même ordre que le GDScript. **Tant que les deux existent, un réglage se change des deux côtés**, puis on rejoue les traces. Scalaires en `f64`, vecteurs et repères en `f32`, comme Godot. Aucun hasard dans le module.

## API

```rust
let mut plan = BodyPlan::read(&recipe, &skeleton)?;      // refuse un corps sans colonne ou sans patte
plan.find_mast(&eye_bones);                              // os de chaque œil (`Dressed::eyes[i].bone`)
let mut rig = Rig::new(Arc::new(plan), Ability::of(&capabilities), capsules)?;
rig.reset(&motion, &mut ground);                         // `setup` et `move_to`
let pose = rig.advance(&motion, delta, look, &mut ground, &mut whim);
```

- `ground(départ, arrivée) -> Option<(point, normale)>` : le rayon au sol. Appelé dans l'ordre du GDScript.
- `whim.glance()` : pause, puis coup d'œil x, y. `rig.gd` les tire d'un `RandomNumberGenerator` de graine `nombre d'os × 7919 + nombre de pattes`, dans l'ordre pause, écart, x, y.
- `capsules` : `thick` et `taper` mesurés sur la peau par `flesh.gd` ; `Flesh::bare` sans peau.
- `find_mast` avant `Rig::new` : sans lui, le mât des échasses ne regarde rien.

## Ce que le pont devra exposer

Tout ce que le jeu lit dans `rig` en dehors de `rig.gd` :

| Lu en GDScript | Par | En Rust |
|---|---|---|
| `pose`, `shown` (une seule et même liste) | `creature.gd`, `veil_rig.gd`, `soft_flesh.gd`, `snow.gd`, `trame_stage.gd`, `shore_*`, `brood_view.gd`, `air_feel.gd`, bancs | `pose()` |
| `feet[i].planted`, `.spot` | `snow.gd` | `feet()` |
| `feet` (panneau du banc), `steps`, `worst_*`, `clip_*`, `knee_spikes`, `overreach_frames`, `frames` | `locomotion_proof.gd` | pieds oui ; **compteurs de défauts non portés** |
| signal `footfall(at, normal, yaw, radius)`, dont `get_connections()` | `creature.gd`, `trail.gd`, `traces_shot.gd`, `shore_stage.gd` | `footfalls()` après chaque image, à émettre par le script |
| `look_target` (écrit et lu) | `creature.gd`, `shore_stage.gd`, `shore_cast.gd`, `trame_stage.gd`, bancs | argument `look` de `advance` |
| `drive.tone` | `creature.gd` | `tone()` |
| `drive` remplacé | `orphan_drive.gd` | rien : voir plus bas |
| `gait.name()`, `cycle`, `stride`, `frequency`, `speed_at()` | bancs, `trailer/locomotion_film.gd` | `gait()` |
| `wings.folds` : `open`, `rate`, `fan`, `spar`, `inner`, `outer`, `length`, `frame`, `wing` (`side`, `pair`, `rays`, `spar`) | `veil_rig.gd`, `veil_cloth.gd` | `wings().folds` ; `Fold::wing` est un rang dans `plan().wings` |
| `wings.opened()` | `veil_film.gd` | `wings().opened()` |
| `flesh` : `from`, `axis`, `square`, `thick`, `taper`, `rear`, `front`, `legs`, `count` | `veil_cloth.gd`, `creature.gd`, `trame_proof.gd` | `flesh()` |
| `soaring()` | `locomotion_proof.gd` | `soaring()` |
| `motor_point()` | `rig.gd` seulement | `motor_point()` |

`veil_cloth.rs` peut lire `wings()` et `flesh()` sans repasser par Godot.

`shore/orphan_drive.gd` n'a plus d'effet, d'après la lecture du code : il cherche les os restés à l'origine à la première pose, et `_pose_rest` puis `carried` n'en laissent plus aucun. À confirmer en jeu avant de le retirer.

## Rejouer une trace

```bash
cargo run -p creature_mesh --release --example rig_replay -- dossier-ou-fichier.rig
```

Par corps : écart au repos enregistré, images, temps, écarts maximal et médian de chaque os (mm, degrés), rayons demandés en trop ou jamais demandés, et ce que la trace montre (marche, galop, saut, vol, eau). `RIG: PASS` si aucun os ne dépasse 1 mm ni 0,5°. Enregistrer une trace : [creatures-optimisations.md](creatures-optimisations.md).

## Mesures du 22/12/2026

Traces `out/essaim/dir-creatures/perf-1/`. Écart maximal, tous os et toutes images ; médian sous 0,00001 mm partout. Les 14 passent.

| Corps | `trace-film` | `trace-vol` | Ce que les traces montrent en mouvement |
|---|---|---|---|
| 0 quadrupède | 0,129 mm, 0,045° | 0,145 mm, 0,043° | marche, galop, saut |
| 1 bipède | 0,396 mm, 0,060° | 0,215 mm, 0,056° | marche, saut |
| 2 six pattes | 0,115 mm, 0,038° | 0,139 mm, 0,043° | marche, saut |
| 3 éventail | 0,087 mm, 0,048° | 0,098 mm, 0,046° | marche, galop, vol |
| 4 dalle | 0,143 mm, 0,047° | 0,093 mm, 0,047° | marche (93 images), saut, nage et plongée |
| 5 échasses | 0,102 mm, 0,046° | 0,090 mm, 0,049° | **rien : toujours immobile** |
| 6 chapelet | 0,103 mm, 0,083° | 0,103 mm, 0,065° | **rien : toujours immobile** |

Temps de la pose dans le rejeu, version optimisée : 6 à 12 µs par image, 21 à 22 µs pour le corps ailé. C'est le calcul seul : ni rayons de la physique, ni passage par le pont.

## Limites

- **Pas comparé au GDScript, faute de trace** : la marche des échasses et du chapelet (dix pattes, mât en mouvement), la rame des pattes dans l'eau (corps 0, 5 et 6), un corps sans cible de regard, le dernier recours après une valeur non finie. Une trace où ces corps bougent suffirait.
- Seuls les os sont comparés. Le tonus, les pas émis et l'ouverture des ailes ne sont pas dans les traces ; les ailes sont vérifiées par leurs os.
- Un pas de temps nul ne fait rien. Un corps sans patte au sol est refusé (`RigError::NoLegs`) ; `rig.gd` planterait.
- Après une valeur non finie, le corps repart de sa pose de repos sans avertissement.

## Rejeu complémentaire (22/12/2026, 20 h 56)

Les 14 premières traces ne montraient ni les échasses ni le chapelet en mouvement. Trace ajoutée avec `film.tscn -- --cut=others --trace=…` (échasses, chapelet, dalle : pas, course, saut) : `out/essaim/dir-creatures/perf-1/trace-autres/`, rejouée par la direction : `RIG: PASS`, écart maximal 0,12 mm et 0,08° (échasses 0,04 mm, chapelet 0,10 mm, dalle 0,12 mm). **Reste jamais comparé** : la rame des pattes dans l'eau (corps 0, 5 ou 6 à la nage), le regard sans cible, la reprise après une valeur non finie.
