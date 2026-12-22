# 005 — Corps et capacités

**Statut :** calcul fait dans `creature_core`, 22/12/2026. Marche, course, saut, souffle, peau et cri branchés dans `godot/scenes/locomotion_proof.tscn` (voir « Branchement »). Vol, nage, fouille et grimpe : calculés, pas joués.
**Source :** `docs/propositions/corps-et-competences.md` §2 et §3, `docs/references/biomecanique.md`.

## Principe

La recette décrit un corps ; `Capabilities::of(&recipe)` en déduit ce qu'il sait faire. Fonction pure, en entiers, à calculer à la naissance ou après une mutation, puis à garder en cache. Toutes les constantes sont dans `tuning.rs`, avec leur source ou « à régler ».

## Recette, format 2 (`tissue.rs`, `codec.rs`)

37 octets par segment, 2,4 Ko au plus. Le format 1 se lit toujours (chair par défaut) ; on n'écrit que le 2. Gènes ajoutés à chaque segment :

| Gène | Unité |
|---|---|
| `bone` | 255es du rayon |
| `joint` (rotule, charnière, pivot, soudée), `flexion`, `extension` | degrés |
| `foot` (plante, doigts, sabot) | — |
| `push`, `pull` : `bulk`, `lever`, `fast`, `tendon` | 0 à 255 ; levier 5 à 30 % de l'os |
| `veil` : genre (membrane, plumage, palmure, nageoire), `width_start`, `width_end` | mm |
| `claws` : `count`, `length_mm`, `width_mm`, `curve` | mm, degrés |
| `armor_mm` | mm |
| `organ` : genre, `size` | 255es du volume du segment |

Un muscle est logé dans le segment **parent** de son articulation. S'ils sont trop nombreux pour la place, ils sont tous réduits en proportion : ailes et pattes se disputent le même torse.

## Ce que le pont devra lire

Unités dans les noms : `mm_s`, `mm`, `mw` (milliwatts), `mj` (millijoules), `ms`, `pm` (millièmes). Le pont convertira en mètres et en secondes pour Godot.

| Groupe | Champs |
|---|---|
| — | `mass_g` (fait foi ; `Stats::mass_g` est l'ancienne estimation) |
| `ground` | `legs`, `leg_length_mm`, `walk_mm_s`, `run_from_mm_s`, `gallop_from_mm_s` (ou rien), `sprint_mm_s`, `cruise_mm_s`, `sprint_ms` (ou rien = sans limite), `fragile` |
| `endurance` | `rest_mw`, `aerobic_mw`, `breath_mj` (jauge de souffle, commune à toutes les actions) |
| `jump` | `speed_mm_s`, `height_mm`, `standing_length_mm`, `running_length_mm` |
| `flight` | `mode` (None, Glide, Burst, Flap, Hover), `limit` (Nothing, NoWings, WingLoading, Power : la phrase « pourquoi »), `vertical_takeoff`, `wing_loading_mn_m2`, `aspect_pm`, `min_mm_s`, `cruise_mm_s`, `glide_ratio_pm`, `sink_mm_s`, `cruise_power_mw`, `hover_power_mw`, `sustained_power_mw`, `peak_power_mw` |
| `swim` | `mode`, `surface_mm_s`, `dive_mm_s`, `buoyancy`, `breath_hold_ms` (rien = branchies) |
| `dig` | `pressure_kpa`, `speed_mm_s[4]` (meuble, terre, argile, roche ; 0 = refusé ; temps de jeu) |
| `climb` | `mode` (None, Claws, Pads), `speed_mm_s`, `grip_pm` (il faut 2000) |
| `costs` | `run_mj_per_m`, `jump_mj`, `fly_mj_per_m`, `swim_mj_per_m`, `dig_mj_per_m`, `climb_mj_per_m` : énergie de nourriture, en plus du repos |

- `gait(vitesse)` : Crawl, Walk, Run, Trot, Gallop, Wave, Alternating. `run_ms(vitesse)` : durée tenable.
- `Body` donne en plus de quoi animer : `center_of_mass_mm`, `upright_pm`, `leg_flexion`, `density_pm`, masses de muscles par usage.

## Règles de lecture du corps

- Aile : membrane ou plumage sur un membre **symétrique**. Elle bat seulement si le membre ne porte pas le corps ; sinon c'est une membrane de planeur. La plus longue paire, dépliée, donne l'envergure.
- Patte : bout de membre qui descend au niveau du sol dans la pose de repos.

## Branchement

Une recette suffit : `CreatureBody` (pont, `crates/godot_bridge/src/creature.rs`) la lit et rend tout le reste.

| Quoi | Rust | Godot |
|---|---|---|
| Recettes d'essai (quadrupède, bipède, six pattes) | `creature_mesh::samples` | touches 1 à 3 |
| Squelette | `CreatureBody.bones()` ; mêmes indices d'os partout | `body_plan.gd`, puis `rig.gd` pose les os |
| Peau | `creature_mesh::dress` : maillage fusionné, 4 poids par sommet, motif, creux, dos ; calculée dans un fil (`grow_skin`, `skin_ready`, `take_skin`) | `living_skin.gd`, `skin.gdshader`, `down.gdshader` |
| Vitesse, élan, saut, souffle | `walker.rs`, tiré de `Capabilities` | `motor.gd` ne fait que recopier l'état |
| Cri | `mass` | `godot/audio/voice`, touche V |

- Accélération : puissance des muscles, plafonnée par l'adhérence (0,7 g, à régler).
- Souffle : il se vide au-dessus de la croisière. À zéro, retour à la croisière jusqu'à 20 % (à régler).
- Un premier segment de membre à articulation soudée est un bassin ou une omoplate : il écarte la hanche de la colonne et porte les muscles de la cuisse.
- `ground_lift()` pose les pieds à y = 0.

Pour brancher le reste :

- **Voler** : un état de vol dans `walker.rs` (`flight.mode`, vitesses, puissances, même jauge de souffle), un maillage pour `veil` (absent de la peau actuelle), une pose d'aile dans `rig.gd`.
- **Nager** : savoir où est l'eau et à quelle profondeur, un état de nage (`swim`), une ondulation de la colonne et des pattes repliées.
- **Creuser** : la nature du sol (`speed_mm_s[4]`), un terrain qui se creuse, un geste des pattes avant.

## Pas encore fait

Dents de fouisseur, queue et mains préhensiles, effet des organes autres que sac à gaz, pelotes, branchies et poche à réaction (les autres ne font que peser), fatigue par la chaleur, maîtrise, chiffre « il manque tant d'aile ».

## Vérifier

`cargo test -p creature_core` ; tableau : `cargo run -p creature_core --example capabilities`.
