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
| Recettes d'essai | `creature_mesh::samples`, puis `families` | touches 1 à 7 |
| Squelette | `CreatureBody.bones()` ; mêmes indices d'os partout | `body_plan.gd`, puis `rig.gd` pose les os |
| Peau | `creature_mesh::dress` : maillage fusionné, 4 poids par sommet, motif, creux, dos ; calculée dans un fil (`grow_skin`, `skin_ready`, `take_skin`) | `living_skin.gd`, `skin.gdshader`, `down.gdshader` |
| Vitesse, élan, saut, souffle | `walker.rs`, tiré de `Capabilities` | `motor.gd` ne fait que recopier l'état |
| Cri | `mass` | `godot/audio/voice`, touche V |

- Accélération : puissance des muscles, plafonnée par l'adhérence (0,7 g, à régler).
- Souffle : il se vide au-dessus de la croisière. À zéro, retour à la croisière jusqu'à 20 % (à régler).
- Un premier segment de membre à articulation soudée est un bassin ou une omoplate : il écarte la hanche de la colonne et porte les muscles de la cuisse.
- `ground_lift()` pose les pieds à y = 0.

## Vol, nage, silhouettes

Une aile est un membre à voile qui se divise en rayons. Rien n'est réglé par créature : surface, muscles et masse décident.

**Fait**

| Quoi | Où |
|---|---|
| Vol d'après le corps : surface, envergure, traînée du corps, finesse corps compris, fréquence de battement, masse portée et masse soutenue, durée de vol battu sur le souffle | `Capabilities::wings` |
| Voiles, nageoires, palmures : une nappe à part, pondérée sur les os, qui se ferme en éventail | `creature_mesh::veil`, `CreatureBody.veils()`, `veil_sheet.gd`, `veil.gdshader` |
| Vol : décollage par course et saut, battu, plané, virage incliné, piqué, décrochage, cabré automatique avant le sol, trébuchement si l'on tombe trop vite, envol depuis l'eau | `aloft.rs`, `walker.rs` |
| Nage : flottaison à hauteur du dos, plongée, remontée, apnée (remontée forcée à zéro), bond hors de l'eau, ondulation de la colonne chez qui nage de la queue, pattes qui rament chez les autres | `walker.rs`, `rig.gd` |
| Quatre plans de corps : éventail (vole), dalle (nage), échasses, chapelet (dix pattes) | `creature_mesh::families` |
| Sur la rive : l'héritière reçoit un plan selon le trait le plus marqué de la cellule (réserves : dalle ; métabolisme : échasses ; allongement : chapelet ; sinon éventail). La chasseuse est montée sur échasses | `families::heir`, `families::hunter`, `shore_stage.gd` |
| État pour la caméra et le son : mode, vitesse, altitude, inclinaison, assiette, battement, air | `Creature.travel()` |

Coups de pouce de jeu, à régler : poussée des battements × 1,5 (`THRUST_AID`), vitesse sous l'eau × 1,25 (`WATER_GAME`).

**Essayer**

- `godot/scenes/locomotion_proof.tscn` : touche 4 l'éventail, 5 la dalle, 6 les échasses, 7 le chapelet. Courir (Maj), sauter et **tenir Espace** : voler et monter ; relâcher : planer ; Ctrl : piquer ; X : se cabrer, jusqu'au décrochage. Dans l'eau, Ctrl plonge, Espace remonte. La mare est en x = 40, z = -46.
- Sur la rive : mêmes gestes avec « bondir » et « se baisser ».
- Film : `godot/locomotion/flight_film.tscn` avec `--write-movie` et `--fixed-fps 30`.
- Chiffres : `cargo run --release -p creature_mesh --example families`.

**Reste**

- Caméra de la rive : elle reste au-dessus de l'eau quand le corps plonge, et ne prend pas de recul en vol. `Creature.travel()` donne de quoi la régler.
- Conseils à l'écran pour voler et plonger ; jauge d'air.
- Équilibre : une héritière qui vole échappe à la chasseuse tant qu'elle a du souffle. La dalle et l'éventail courent moins vite que l'ancienne héritière.
- Vent et thermiques : `set_updraft` existe, rien ne l'appelle encore.
- Collisions en vol : au-dessus de 8 m, les arbres sont traversés.
- Les voiles sans rayons (planeur à patagium) se dessinent, mais ne se déploient pas encore.

**Creuser** : `Capabilities::dig` donne déjà la pression des griffes et la vitesse par sol. Il manque la nature du sol sous le corps, un terrain qui se déforme (la hauteur de la rive est une grille fixe, la collision aussi), un état « creuse » dans `walker.rs` et le geste des pattes avant dans `rig.gd`.

## Pas encore fait

Dents de fouisseur, queue et mains préhensiles, effet des organes autres que sac à gaz, pelotes, branchies et poche à réaction (les autres ne font que peser), fatigue par la chaleur, maîtrise, chiffre « il manque tant d'aile ».

## Vérifier

`cargo test -p creature_core` ; tableau : `cargo run -p creature_core --example capabilities`.
