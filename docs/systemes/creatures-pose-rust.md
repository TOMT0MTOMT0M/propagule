# La pose des créatures en Rust

> **État au 27/12/2026** : le pont pose le joueur et les bêtes partout, monde ouvert compris (« Monde ouvert », en fin de page). `rig.gd` ne calcule plus que pour l'Affût et l'Aplomb de la rive, un corps rapiécé, une trace, `--rig=gdscript`, ou un pont plus ancien.

Entrée : [creatures.md](creatures.md). Pourquoi : [creatures-optimisations.md](creatures-optimisations.md) (la pose pèse 70 % du temps d'un corps). Ce que fait la pose : [creatures-pose-et-allures.md](creatures-pose-et-allures.md).

## Où est le code (`crates/creature_mesh/src/rig/`)

| Fichier | Porte | Rôle |
|---|---|---|
| `mod.rs` | `rig.gd` | `Rig` : création, remise à zéro, image, réception, accès en lecture |
| `world.rs` | `motor.gd` (ce que lit la pose) | `Motion`, `Ability`, sol et coups d'œil injectés |
| `plan.rs` | `body_plan.gd` | colonne, cou, queue, pattes, bras, ailes, ceintures |
| `gait.rs` | `gait.gd` | allure |
| `feet.rs`, `legs.rs` | `rig.gd` | pas et appuis ; genou, sortie du tronc |
| `slide.rs` | rien : Rust seulement | glissade sur un versant trop raide |
| `trunk.rs`, `ends.rs`, `carried.rs` | `rig.gd` | ceintures et colonne ; queue, cou, tête ; bras et os portés |
| `mouth.rs` | `rig.gd`, section « Bouche » | la bouche va à sa cible : cou, tête, tronc |
| `air.rs` | `rig.gd` | saut, vol porté, nage (assiette et cou relevé donnés par `Motion.pitch` et `Motion.crest`) |
| `wings.rs`, `flesh.rs` | `wing_pose.gd`, `flesh.gd` | geste des ailes ; capsules du corps |
| `drive.rs` | `joint_drive.gd` | tonus des muscles |
| `soft.rs` | `soft_flesh.gd` | chairs molles et plis de la peau |
| `math.rs` | Godot | mêmes définitions de `slerp`, `Basis(Quaternion)`, ressorts |

Mêmes constantes et même ordre que le GDScript. **Tant que les deux existent, un réglage se change des deux côtés**, puis on rejoue les traces. Scalaires en `f64`, vecteurs et repères en `f32`, comme Godot. Aucun hasard dans le module.

Foulée, hauteur de marche, cuisse bornée, course du pied et pentes (27/12/2026) : écrites des deux côtés. Traces refaites avec `film.tscn --headless` (film et `--cut=others`, 14 fichiers) : `RIG: PASS`, écart au pire 0,40 mm et 0,08°. Six de ces corps seulement bougent (marche pour les six, galop pour trois, saut pour cinq), les huit autres restent sur place. Cou, nuque du nageur et doigts levés (27/12/2026) : traces refaites, avec un nageur de `flight_film.tscn` au cou relevé (21 fichiers), `RIG: PASS`. La trace porte maintenant le cou relevé (`crest`). **Pas comparé depuis ce changement : la pente et la bouche au sol.** Les traces d'avant ne valent plus pour la marche. L'en-tête des traces donne déjà la masse, que `Ability` porte maintenant.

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
- `rig.reach(Reach { rest, bone, target, weight })` avant `advance`, `rig.mouth()` après : voir « Bouche ».
- `capsules` : `thick` et `taper` mesurés sur la peau par `flesh.gd` ; `Flesh::bare` sans peau.
- `find_mast` avant `Rig::new` : sans lui, le mât des échasses ne regarde rien.

## Ce que le pont devra exposer

Tout ce que le jeu lit dans `rig` en dehors de `rig.gd` :

| Lu en GDScript | Par | En Rust |
|---|---|---|
| `pose`, `shown` (une seule et même liste) | `creature.gd`, `veil_rig.gd`, `soft_flesh.gd`, `snow.gd`, `trame_stage.gd`, `shore_*`, `brood_view.gd`, `air_feel.gd`, bancs | `pose()` |
| `feet[i].planted`, `.spot` | `snow.gd` | `feet()` |
| `feet` (panneau du banc), `steps`, `worst_*`, `clip_*`, `knee_spikes`, `overreach_frames`, `frames` | `locomotion_proof.gd` | pieds oui ; **compteurs de défauts non portés** |
| signal `footfall(at, normal, yaw, radius)`, dont `get_connections()` ; la patte dans `footfall_leg` pendant le signal | `creature.gd`, `trail.gd`, `traces_shot.gd`, `shore_stage.gd` | `footfalls()` après chaque image, à émettre par le script |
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

Par corps : écart au repos enregistré, images, temps, écarts maximal et médian de chaque os (mm, degrés), rayons demandés en trop ou jamais demandés, et ce que la trace montre (marche, galop, saut, vol, eau, bouche). `RIG: PASS` si aucun os ne dépasse 1 mm ni 0,5°. Enregistrer une trace : [creatures-optimisations.md](creatures-optimisations.md).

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

## Bouche (spec 015, lot 3 ; 23/12/2026)

`rig.gd`, section « Bouche », et `mouth.rs`. Calculée après la tête et avant les pattes, sans mémoire ni ressort (sauf les appuis et la couronne, plus bas) : la prise est résolue pour le poids 1, puis chaque os y va d'une part égale au poids. À poids 0 ou sans cible, la pose est celle d'avant, au bit près.

Chaque étape ne prend que ce que la précédente n'a pas pu :

1. le cou et la tête ;
2. les vertèbres libres, devant les pattes avant ;
3. le tangage du tronc autour de la ceinture arrière : la ceinture avant s'abaisse, ses pattes plient ;
4. la descente du tronc entier, si la bouche reste trop haut perchée pour qu'un pas y suffise (échasses). Les métapodes se couchent alors, appuis immobiles.

Le tronc s'arrête quand une patte posée serait trop pliée ou trop tendue, ou quand le ventre toucherait le plan des pieds avant. En vol et dans l'eau, seuls la colonne libre, le cou et la tête servent.

| Réglage | Valeur | Unité |
|---|---|---|
| `REACH_SPINE` | 0,40 | rad par vertèbre libre |
| `REACH_PITCH` | 0,80 | rad |
| `REACH_DROP` | 0,60 | hauteur de hanche |
| `REACH_FOLD` | 0,42 | part de cuisse + jambe, patte la plus pliée |
| `REACH_LAID` | 0,25 | part du métapode, hauteur de cheville gardée |
| `REACH_CLEAR` | 0,02 | hauteur de hanche, vide sous le ventre |
| `HEAD_BEND` | 1,0 | rad par articulation du cou, 2,0 au plus en tout |
| `HEAD_STEEP` | 0,3 | sans unité ; 1 : la tête suit la ligne vers la cible |
| `NECK_BEND` | 0,50 | rad par articulation du cou |
| `NECK_FOLD` | 0,70 | part de la longueur du cou |
| `NECK_SLACK` | 0,04 | part de la longueur du cou |

**Limite principale** : une bouche qui descend revient vers l'épaule. Au sol plat, un point droit sous la bouche au repos est hors de portée des sept corps du banc (6 à 18 cm d'écart) ; la zone atteinte est 5 à 40 cm plus près du corps. L'écart rendu dit ce que le corps doit avancer, ou reculer si la cible est sous lui.

### Pattes écartées, couronne, pas du repas

- `brace` : le corps se prépare. Si la prise coucherait ses métapodes de plus de moitié (échasses), le tronc fléchit, les pattes avant gagnent une à une leur place écartée, puis `braced()` (`ready()` au pont) devient vrai. Les autres corps sont prêts tout de suite et gardent la pose d'avant. `brace` à faux : elles reviennent, un vrai pas chacune. `brace` sans cible : le script mène la bouche (la Dalle sur une carcasse) ; un corps sans cou cesse de passer son poids d'une patte à l'autre, tous les autres l'ignorent.
- Entre des pattes écartées, le tronc se porte au-dessus de sa cible au lieu de se balancer, et le genou monte au-dessus de l'épaule. Un corps étalé (dalle, six pattes) se porte aussi de côté.
- Organes portés par la tête, ou par l'os de la bouche, qui s'écartent de son axe de moins de 80°, sauf les pièces buccales d'une bête à pattes articulées et les joues (`Bone::petal`) : ils s'ouvrent en couronne dès que le poids est positif, en décalé, et se referment ensuite. Le mât (yeux) ne bouge pas. Le sol n'est connu que sous les pieds : une garde le relève devant eux.
- Une bête à pattes articulées (`BodyPlan::shelled`) ne pique pas du nez : le tronc penche de 15° au plus, puis il descend entre ses genoux, abdomen bas ; pinces et faux restent au-dessus du sol. Elle n'atteint donc pas toujours une cible au ras du sol. Sur les sept bêtes de la planche, le bas de la tête reste à 158 mm de la cible (araignée), 145 (scorpion), 91 (`scarab`), 94 (mante), 38 (fourmi), 15 au plus (scolopendre, cloporte). La cible est au bas de la tête, pas au bout des pièces : les mandibules et le dessous du thorax de la fourmi, la tête de la scolopendre et l'avant du cloporte entrent un peu dans le sol.
- `step` : vitesse des petits pas (m/s, x et z du monde), que le script applique à la position. L'allure et les foulées en tiennent compte, le cap ne change pas.
- `foresee(target)` : où irait la bouche à poids 1, sans rien bouger. Exact pour un corps en appui ; à 1 ou 4 cm près avant que les pattes s'écartent, davantage au bord avant de la zone (`would_spread` dit quand s'en méfier).

| Réglage | Valeur | Unité |
|---|---|---|
| `SPREAD_FAR`, `SPREAD_OUT` | 0,55 ; 0,95 | part de cuisse + jambe ; rad depuis l'avant |
| `SPREAD_NEED` | 0,5 | part de métapode couché qui fait écarter |
| `SPREAD_DEEPER` | 0,25 | part de cou + tête, descente de plus |
| `SPREAD_FOLD` | 0,32 | part de cuisse + jambe, patte écartée la plus pliée |
| `SPREAD_ASIDE` | 0,08 | hauteur de hanche, report de côté |
| `SPREAD_ANEW` | 0,15 | hauteur de hanche, écart de cible qui fait reprendre appui |
| `KNEE_RAISE`, `KNEE_DROP` | 2,5 ; 0,8 | sans unité |
| `CROWN_BACK`, `CROWN_ROUND` | 2,25 rad ; 0,60 | angle depuis l'axe ; part de l'azimut gardée |
| `CROWN_LAG` | 0,45 | part du geste, retard du dernier |
| `CROWN_OPEN`, `CROWN_CLOSE` | 0,5 ; 1,3 | s |
| `CROWN_CLEAR`, `CROWN_HILL` | 0,20 ; 0,35 | hauteur de hanche |

Pour projeter la bouche au repos dans le monde : `motor_point(motor, mouth_rest)`. L'origine du repère du corps n'est pas la position du moteur, qui est au centre des appuis.

Trace : après la cible du regard, chaque image porte huit valeurs, place de la bouche xyz, os (-1 : la tête), cible xyz, poids ; puis trois autres, `brace` (0 ou 1) et `step` (x, z). Une trace à huit valeurs se relit comme sans `brace` ni pas.

## Limites

- **Pas comparé au GDScript, faute de trace** : la marche des échasses et du chapelet (dix pattes, mât en mouvement), la rame des pattes dans l'eau (corps 0, 5 et 6), un corps sans cible de regard, le dernier recours après une valeur non finie. Une trace où ces corps bougent suffirait.
- Seuls les os sont comparés. Le tonus, les pas émis et l'ouverture des ailes ne sont pas dans les traces ; les ailes sont vérifiées par leurs os.
- Un pas de temps nul ne fait rien. Un corps sans patte au sol est refusé (`RigError::NoLegs`) ; `rig.gd` planterait.
- Après une valeur non finie, le corps repart de sa pose de repos sans avertissement.

## Rejeu complémentaire (22/12/2026, 20 h 56)

Les 14 premières traces ne montraient ni les échasses ni le chapelet en mouvement. Trace ajoutée avec `film.tscn -- --cut=others --trace=…` (échasses, chapelet, dalle : pas, course, saut) : `out/essaim/dir-creatures/perf-1/trace-autres/`, rejouée par la direction : `RIG: PASS`, écart maximal 0,12 mm et 0,08° (échasses 0,04 mm, chapelet 0,10 mm, dalle 0,12 mm). **Reste jamais comparé** : la rame des pattes dans l'eau (corps 0, 5 ou 6 à la nage), le regard sans cible, la reprise après une valeur non finie.

## Classe `BodyRig`

`crates/godot_bridge/src/body_rig.rs`. `RefCounted`, une par corps, **fil principal seulement**. Écrite et testée sans le moteur ; **jamais encore appelée depuis Godot**, et aucun script ne s'en sert. Mètres, secondes, radians, repère du monde.

```gdscript
var rust := BodyRig.new()
# après body.load(), body.take_skin() et rig.flesh.setup(plan, skin)
if rust.setup(body, rig.flesh.thick, rig.flesh.taper):   # false : garder rig.gd
	body.place_at(at, heading)
	rust.reset(space)
# à chaque image, après body.advance(...)
var shown := rust.advance(delta, look, space)
rust.write(skeleton, position)
```

| Méthode | Rend |
|---|---|
| `setup(body: CreatureBody, thick: PackedFloat32Array, taper: PackedFloat32Array) -> bool` | `false` si le corps est refusé. Capsules : une valeur par os, ou deux tableaux vides (rayons de la recette) |
| `stand_tall(tall: bool) -> void` | marche redressée (décision 325), sur quatre pattes dressées seulement ; faux sans cet appel. Pour une bête, son bâti décide : clé `stands_tall` de sa fiche. Entre `setup` et `reset`, qui la garde |
| `reset(space: PhysicsDirectSpaceState3D) -> void` | repose le corps là où `place_at` l'a mis |
| `advance(delta: float, look: Vector3, space: PhysicsDirectSpaceState3D) -> Array[Transform3D]` | pose monde, un repère par os. `look` à `Vector3.INF` : pas de cible |
| `frame(delta, look, space, rest, bone, target, weight, brace, step, led) -> PackedFloat32Array` | **l'appel de chaque image du jeu** : `lead` (si `led` n'est pas vide), `reach`, `stance` et `advance` d'un coup. Voir « Une image, un appel » |
| `pose() -> Array[Transform3D]` | la pose de la dernière image, à la demande |
| `feet_flat() -> PackedFloat64Array` | les pieds, 8 nombres par patte : posé, `spot` xyz, `load`, `normal` xyz |
| `reach(rest: Vector3, bone: int, target: Vector3, weight: float) -> void` | avant `advance`, vaut jusqu'au prochain appel : place de la bouche au repos (repère du corps), os qui la porte (-1 : la tête), cible du monde (`Vector3.INF` : aucune), poids de 0 à 1 |
| `mouth() -> PackedFloat32Array` | la bouche à la dernière image : point xyz, puis distance à la cible (`INF` sans cible) |
| `stance(brace: bool, step: Vector2) -> void` | après `reach`, vaut jusqu'au prochain appel : voir « Pattes écartées » |
| `take_blow(pitch: float, roll: float) -> void` | une fois par coup reçu : le corps plie et bascule (rad/s), sans changer de place |
| `ready() -> bool` | le corps qui se prépare peut descendre la bouche |
| `foresee(target: Vector3) -> Vector3` | où irait la bouche ; `Vector3.INF` avant `reset` |
| `would_spread(target: Vector3) -> bool` | il écarterait ses pattes avant pour cette cible |
| `write(skeleton: Skeleton3D, at: Vector3) -> void` | écrit les `bone_count()` premiers os ; `at` : origine du squelette dans le monde |
| `tone() -> PackedFloat32Array` | tonus de 0 à 1, par os |
| `footfalls() -> PackedFloat32Array` | 8 valeurs par pas de la dernière image : point xyz, normale xyz, lacet, rayon |
| `footfall_legs() -> PackedInt32Array` | la patte de chacun de ces pas, dans l'ordre du plan |
| `feet() -> Array[Dictionary]` | par patte : `planted` (bool), `spot` (Vector3), `load` (float), `normal` (Vector3) |
| `folds() -> Array[Dictionary]` | par aile, dans l'ordre de `wings.folds` : `open`, `rate`, `fan`, `arm` (float), `spar`, `inner`, `outer` (PackedVector3Array), `frame` (Basis). Se recopie par `fold.set(clé, valeur)` |
| `flesh_from()`, `flesh_axis() -> PackedVector3Array` | capsules par os ; suivies chez un corps ailé seulement, zéro sinon (comme `rig.gd`) |
| `gait() -> Dictionary` | `name` (String), `cycle`, `stride` (m), `frequency` (Hz), `run` (0 à 1) |
| `soaring() -> float` | part de vol porté, de 0 à 1 |
| `bone_count() -> int` | os du plan |

**Mouvement.** Il est lu dans le `CreatureBody` donné à `setup`, qui garde l'état rendu par son dernier `advance` ; `floor_height` est l'argument `floor` de cet appel. Après `place_at`, c'est un corps immobile, comme un `Motor` neuf. `shift_to` et `drift` ne se voient qu'à l'`advance` suivant, comme dans `motor.gd`.

**À savoir avant de brancher :**

- **L'Affût et l'Aplomb restent sur `rig.gd`.** `shore_cast.gd` écrit leur mouvement dans `beast_motor.gd` sans passer par `CreatureBody.advance` : `BodyRig` les verrait immobiles là où `place_at` les a posés. Il faudrait une méthode qui reçoive cet état.
- `setup` après `take_skin` : c'est la peau qui donne l'os des yeux. Avant, le corps n'a pas de mât.
- `advance`, `write` et les lectures ne donnent rien avant `reset`.
- Le signal `footfall` n'existe pas : le script l'émet à partir de `footfalls()`.
- `wing` et `length` ne sont pas dans `folds()` : ils ne changent pas, `wing_pose.gd` les remplit à son `setup`.
- Les coups d'œil suivent les mêmes lois et la même graine que `rig.gd`, mais un autre générateur : la tête au calme ne regarde pas aux mêmes instants.
- Entrée refusée (objet nul, mouvement non fini, squelette trop court) : valeur vide, corps inchangé, un seul avertissement par instance. Un tableau vide rendu par `advance` veut donc dire « image perdue ».

## Bascule côté Godot (22/12/2026, 21 h 10)

`rig.gd` reste l'objet que tout le monde lit (`pose`, `shown`, `feet`, `gait`, `drive.tone`, `wings.folds`, `flesh`, signal `footfall`) ; il confie le calcul à `BodyRig` quand c'est possible et recopie le résultat dans ces mêmes champs. `creature.gd` laisse alors `BodyRig.write` poser les os.

- **Choix** : Rust par défaut dès que la DLL porte la classe (`ClassDB.class_exists("BodyRig")`, sans nom de classe dans le script : il se lit aussi avec une DLL plus ancienne). `--rig=gdscript` garde le calcul GDScript, `--rig=rust` le redemande.
- **Restent en GDScript** : un corps dont le moteur n'est pas `motor.gd` même (`beast_motor.gd` : Affût, Aplomb) ; un corps que la rustine `orphan_drive.gd` de la rive a dû rapiécer (os oubliés trouvés à la première image, toujours calculée en GDScript : le choix se fait à la deuxième) ; un corps enregistré (`--trace`, la trace décrit le calcul GDScript) ; un corps que `BodyRig.setup` refuse ; un corps dont une image revient vide (avertissement, retour définitif).
- **Pas recopié** : les compteurs de banc (`worst_slip`, `knee_spikes`…), qui restent ceux du départ. `steps` compte les pas du pont depuis le 27/12. Les planches de `locomotion_proof` qui les lisent se lancent avec `--rig=gdscript`.
- **État** : écrit, relu par `gdformat` et `gdlint`, jamais exécuté avec la classe tant que la DLL n'est pas refaite.

## Rame dans l'eau comparée (22/12/2026, 21 h 20)

`flight_film.tscn -- --swimmer=N --trace=dossier` (sans fenêtre : `--headless` suffit pour une trace) envoie le corps N à la mare à la place de la Dalle. Corps 0, 5 et 6 (nage « rame ») : environ 650 images dans l'eau chacun, plongée et remontée comprises. Rejeu : `RIG: PASS`, écart au pire 0,19 mm et 0,07°, 9 à 12 µs par image. Il ne reste de jamais comparé que le regard sans cible et la reprise après une valeur non finie.

## `BodyRig.lead` : mouvement donné par le script (22/12/2026, 21 h 30)

`lead(values: PackedFloat64Array) -> bool` : x et z du sol, puis les champs `MOTION` de `rig_trace.gd` (26 valeurs lues, jusqu'à `under`). Après cet appel, `reset` et `advance` lisent ce mouvement au lieu de celui du `CreatureBody`. Prévu pour l'Affût et l'Aplomb (`beast_motor.gd`). **Pas encore branché dans `rig.gd`** : `shore_cast.gd` change aussi `motor.draft`, que la pose Rust tire des capacités de la recette ; à comparer sur une trace de la rive avant de basculer ces deux corps.

## Bascule par défaut (23/12/2026)

La pose se calcule en Rust dès que la DLL porte `BodyRig` ; sans la classe, ou si le pont refuse un corps, `rig.gd` calcule comme avant. `--rig=gdscript` garde le calcul GDScript.

- **Comparaison en direct, `--rig=both`** : les deux calculs à la même image, avec le même mouvement ; l'écart du pire os est imprimé (`RIGDIFF`, au-dessus de 2 mm, cou, tête et mât exclus puisque les coups d'œil ne sont pas tirés par le même générateur) ; `RIGHIRE` dit quel corps passe en Rust, ou pourquoi il reste ici. Marche sans fenêtre sur les bancs (`--headless`).
- **Corrigé à cette occasion** : la pose Rust partait une image en retard (elle n'était prise qu'à la deuxième image), d'où une phase d'allure décalée d'une image pendant tout le trajet : invisible au rejeu des traces, visible sur un film au galop. Elle est prise dès la première image, sauf pour un corps que la rive peut rapiécer (`orphan_drive.gd`), qui attend toujours la deuxième. Le nom d'allure du pont est recopié (`gait.called`).
- **Ce que la comparaison donne** : banc de vol (7 corps, 43 s : marche, trot, galop, envol, vol battu, plané, atterrissage, nage, plongée) : 21 images au-dessus de 2 mm sur environ 9 000, toutes dans les 0,7 première seconde d'un corps déjà en mouvement à sa pose (11 mm au pire, qui s'éteint). Films de marche : seul le quadrupède de 500 kg dépasse, 4 à 24 mm pendant ses premières secondes. Rive (joueur et un petit) : écart de départ des rayons d'aile repliés (jusqu'à 0,2 m pendant une demi-seconde, puis moins de 2 mm pendant des milliers d'images), et un pied posé à 29 mm de l'autre calcul après un seuil franchi d'un côté et pas de l'autre. Deux départs différents du même mouvement, pas une faute.
- **Coût au banc de vol** (`--clock`, 7 corps, tout le calcul des corps par image) : 6,15 ms en GDScript, 2,06 ms en Rust. La pose elle-même : 25 µs par corps, plus 20 µs de relecture (`feet`, `gait`, `tone`, `flesh_*`) et 23 µs de `folds` pour un corps ailé.
- **Restent en GDScript sur la rive** : l'Affût et l'Aplomb (`beast_motor.gd`) et tout corps rapiécé.

## Changement d'origine (25/12/2026)

Le monde ouvert rapproche son origine du joueur au-delà de 1 024 m, d'un pas de 1 536 m. `Rig::shift(by)`, `BodyRig.shift(by)` et `rig.gd` `shift_origin(by)` ajoutent `by` à toutes les places gardées, à aucune vitesse ni direction. `rebase.gd` retire son décalage : `open_world.gd` donne donc `-shift`.

- Une donnée nouvelle ne s'oublie pas : chaque `shift` nomme tous les champs, un champ de plus ne compile pas. `a_shift_moves_every_place_and_nothing_else` compare ensuite l'état, nombre par nombre, à celui d'un corps né là-bas.
- `a_new_origin_never_shows` : moins de 2 mm d'écart à toutes les images qui suivent, en marche, course, saut, vol, glissade et prise au sol.
- Limite : loin de zéro, les flottants sont plus grossiers. De 1 024 à -512 m, deux corps identiques finissent par s'écarter de quelques millimètres au bout de la queue. Ce n'est pas un saut.
- Un pont sans `shift` rend la pose à `rig.gd` au premier décalage.

## Glissade (25/12/2026)

`slide.rs`. Au-delà de 40°, la règle de pente emporte le corps ([pentes.md](pentes.md)). La pose le montre : il dérape, il ne marche plus.

**Entrée.** Deux champs de `Motion` : `slide` (vitesse de glissade, x et z, m/s) et `lean` (pente du terrain en tangente, x et z). Le pont les remplit depuis `Walker.slope`. Nuls par défaut : la pose est alors celle d'avant, au bit près. `BodyRig.lead` les accepte aussi, en quatre valeurs facultatives à la fin de la liste.

**Ce qu'on voit.**

- Le cycle des pas s'arrête. Les pieds restent au sol et glissent avec le corps.
- Le tronc se couche sur le versant, ventre bas. Face à l'aval, la croupe est plus basse que les épaules.
- Les pattes s'étalent, genoux ouverts, griffes plantées. Celles d'aval sont tendues en frein. Celles d'amont tiennent : le pied se tourne vers l'amont par le dehors du corps, griffes vers le haut, et son métapode se couche sur la roche. Dressé d'équerre au versant, il montait la cheville si haut que le tibia était à l'horizontale et que le pied semblait pendre.
- Chaque pied suit la normale de la roche qu'il touche, pas celle du versant moyen.
- Deux pattes : l'une freine devant, l'autre plie dessous ; le corps se rejette vers l'amont, assis bas.
- La queue se relève et fouette ; de flanc, elle se porte vers l'amont. Les bras s'ouvrent.
- La tête vise l'aval. Dos à la pente, le cou se couche et la tête s'aligne sur le versant.
- Le corps tremble et chaque pied ratisse : la griffe tient, le corps lui échappe, elle lâche. De temps en temps une patte décroche et se replace ; ce replacement est un vrai pas (`footfalls`).

Retenu par un autre corps ou un tronc, il reste couché, sans secousse ni pied qui décroche : `Slide::free` compare ce qu'il a vraiment descendu à ce que le versant demandait (au-delà de 60 %, rien ne change). Sans cela, contre une bête quatre fois plus lourde, il faisait 16 pas pour 15 cm.

Tout grandit avec la vitesse. À la fin, le corps se relève et les pattes se rattrapent en deux temps, une diagonale puis l'autre. Aucun hasard : tout vient du temps écoulé.

| Réglage | Valeur | Unité |
|---|---|---|
| `FROM`, `UNTIL` | 0,10 ; 0,05 | m/s, vitesse qui déclenche, puis qui arrête |
| | 0,50 ; 0,30 | les mêmes, en part de la vitesse des pattes : une course reste une course |
| `HOLD` | 0,12 | s sous le seuil avant de se reprendre |
| `ENTER`, `LEAVE` | 0,20 ; 0,40 | s |
| `FULL` | 5 | m/s, tout est au plus fort |
| `BELLY` | 0,34 puis 0,16 | part du vide sous le ventre d'un corps debout |
| `SPLAY`, `BRAKE`, `HOLD_ON` | 0,42 ; 0,88 ; 0,34 | part de ce que la patte permet : dehors, aval, amont |
| `CLAW_TURN`, `SOLE_LAID` | 1,9 ; 0,45 | rad, patte d'amont : doigts tournés au plus depuis l'axe du corps, angle du métapode au versant (estimés à l'image) |
| `SQUAT`, `CLAWS` | 0,16 ; 0,28 | rad |
| `LOOSE`, `LOOSE_S` | 1,2 puis 2,8 ; 0,27 | décrochages par seconde ; durée en s, corps de 1 m |
| `RAKE`, `RAKE_RATE` | 0,11 ; 1,1 | part de la patte ; tours par seconde, corps de 1 m |
| `CATCH_S` | 0,23 | s, pas de rattrapage, corps de 1 m |
| `QUICKEST` | 24 | rad/s, pied le plus vif |

**Limites.**

- **Visible dans le monde ouvert seulement**, le seul lieu où la règle de pente agit ; le pont y pose le joueur et les bêtes depuis le 27/12.
- `rig.gd` n'a pas la glissade. Un corps qu'il pose encore (`--rig=gdscript`, Affût, Aplomb) recule comme avant.
- Un corps sans patte n'a pas de pose du tout (`RigError::NoLegs`) : rien à montrer.
- Le versant est lu comme un plan sous le corps. Le ventre peut toucher une bosse entre les pieds.
- Un corps posé debout de flanc sur 60° part d'une pose déjà tordue : ses genoux d'amont sautent au départ. Arrivé par un bord moins raide, il ne saute pas.
- Pied posé d'amont, corps de flanc sur 55° : l'articulation des doigts quitte la roche de 36 mm au pire (47 mm sur roche bosselée), sur 104 espèces ; la médiane est à 0 mm. Cause non trouvée. Six espèces environ, dont des bipèdes, gardent des griffes d'amont vers l'aval quand elles glissent face à la pente.
- Aucune poussière ni éboulis : ce n'est que la pose.
- Le trébuchement (`Walker.slope.wobble`) n'est pas lu par la pose.

**Banc.** `godot --path godot --fixed-fps 60 res://locomotion/slide_shot.tscn -- --out=<dossier> [--angle=50] [--only=0,1] [--ways=down,up,flank] [--at=0,0.5,1.5]` : un plan incliné, une image par instant. Tests : `a_sliding_paw_lies_on_the_rock` (distance du pied à la roche, griffes d'amont), `a_sliding_body_skids_instead_of_walking`, `a_run_or_a_flight_is_not_a_slide`.

## Ceintures

Chaque paire de pattes forme une ceinture ; le corps est posé par la moyenne des ceintures. Une paire peut tenir à la base de la queue, hors du tronc : sa ceinture suit alors le premier os du tronc au-dessus d'elle (`plan.rs`, `body_plan.gd`). Avant le 23/12, elle lisait un os pas encore placé et le corps partait vers l'origine du monde. Test : `a_body_stands_where_it_is_put`.

## Faune : mouvement par `lead` (26/12/2026)

`herd_stance.gd` remplace le moteur d'une bête par `Crouching`, qui retouche ce que le corps a rendu : armement sur place, arrêt contre le joueur. `rig.gd` le confie quand même au pont, en passant son mouvement par `BodyRig.lead` avant chaque `reset`, `advance`, `foresee` et `would_spread`.

- **Liste** : 31 valeurs. Les 26 premières ne changent pas, puis glissade (x, z), pente (x, z), et `crest`, le cou relevé d'un nageur. `BodyRig.led_size()` rend 31 ; sa présence dit que le pont lit `crest`.
- **Pont sans `frame`** (31/12) : tous les corps restent sur `rig.gd` (`RIGHIRE … pont plus ancien`). Script et DLL vont ensemble.
- **Restent en GDScript** : l'Affût et l'Aplomb (`shore/beast_motor.gd`), dont le corps n'avance pas.
- **Recentrage** : `Rebase.carry(corps, shift)`, pour le joueur et pour chaque bête (« Monde ouvert »).
- **Régime allégé** : avec le pont, un corps lointain ou hors champ est posé à chaque image. Sauter une image sur deux ne vaut plus que pour le calcul GDScript.
- `_find_weather` retient aussi l'échec, jusqu'à ce qu'une météo entre dans l'arbre.

**Comparaison du 26/12 (`--rig=both`).** Écarts au-dessus de 2 mm, cou et tête exclus :

- Banc de vol, sept corps, avec le moteur ordinaire puis celui de la faune : 27 images, toutes au départ d'un seul corps, 6,6 mm au pire. Course, vol, armement (179 images) et nage : aucune autre.
- Nage, cou relevé de 0,48 et 0,96 rad : la bouche est à 14 et 9 mm au plus de celle du calcul GDScript, coups d'œil compris.
- Monde ouvert, sur relief : les bouts de rayons d'une aile repliée s'écartent jusqu'à 26 mm à l'arrêt, une seconde à la fois. L'aile s'appuie sur le cou, que les coups d'œil bougent à d'autres instants : cause probable, pas isolée. Bête ramassée pour menacer : une patte à 20 mm au plus, pendant 22 images. Départ d'un corps : 15 mm au plus.

## Monde ouvert (27/12/2026)

Le pont pose le joueur (`open_world.gd`) et les bêtes (`open_herds.gd`). Avant, les deux forçaient `rig.gd`, faute de savoir changer d'origine.

- **Recentrage en un seul endroit** : `Rebase.carry(corps, shift)` (`godot/world/rebase.gd`) décale ce que gardent les scripts, puis le pont (`rig.shift_origin(-shift)`), puis le corps lui-même. Signe moins : `rebase.gd` retire `shift`, le pont ajoute ce qu'on lui donne. Ne jamais recopier cette suite ailleurs.
- **Ce que le recentrage ne lit pas** (31/12). `rebase.gd` reconnaît une place à sa valeur et lisait donc tout ce que garde un corps. Deux listes nommées, propriété par propriété, lui font sauter le reste ; jamais une règle automatique, qui oublierait un membre 1 536 m derrière :
  - `LOCAL` : le plan au repos, des directions, des vitesses, et la toile des ailes, comptée depuis `origin`. Une propriété absente de la liste est lue, comme avant.
  - `CARRIED` : ce que la piste (`landscape/trail.gd`) garde de chaque corps, son squelette, que `carry` décale déjà ; et ses masques d'empreinte. La lire refaisait tout le chemin de chaque bête une seconde fois. Un corps inscrit à la piste doit donc passer par `carry` : c'est le cas du joueur, des bêtes et des amis.
  - Temps de script d'un recentrage entier, ancien et neuf en alternance dans le même passage, machine chargée : 38,1 ms à 9,6 en toundra (15 à 22 bêtes), 54,7 à 18,5 en prairie (16 à 23) ; en forêt, réglage « bas », 72,9 à 10,8 (11 à 17).
  - Preuve : `res://world/rebase_proof.gd` (sans fenêtre, `REBASE: PASS`), sept corps, portés par le joueur, par une bête et par le calcul de secours, huit actes dont voler, brouter et mourir. **À rejouer après toute variable neuve** dans un script nommé par ces listes.
- **Ce qu'une bête garde hors de son corps** se décale à part, dans `recentre` : sa touffe et le point où elle porte la bouche (`HerdStance._spot`).
- **Nage des bêtes** : `herd_stance.gd` remplace le moteur du corps et doit lui rendre sa flottaison (`draft`, `trim`, `neck`). Sans les deux derniers, la bête nageait à plat, cou baissé, avec l'un ou l'autre calcul.
- **Ce qui change à l'image, et c'est voulu** : la nage des bêtes ; la glissade sur un versant trop raide, que `rig.gd` ne sait pas poser ; les instants des coups d'œil.

**Preuve sans fenêtre, à rejouer après tout changement de la pose** (toujours fait des deux côtés) :

```bash
godot --headless --path godot --script res://world/pose_bridge_proof.gd     # tous ; -- --only=0,3 pour deux corps
```

Sept corps d'essai portés comme le joueur, cinq comme une bête ; arrêt, pas, course en courbe, freinage, saut et vol, repos, menace, nage, flottaison. Les cinq bêtes et trois corps du joueur sont comparés aussi en montée et en descente de 14 %, petit trot compris. Là, chaque corps dit quelle marche il a prise (décision 325) : redressée pour les bêtes 0 et 3, celle d'avant pour tous les autres, sinon l'essai refuse ; et le corps 0 porté comme le joueur doit trotter plus bas que le même porté comme une bête. Aucune pose n'est enregistrée : les deux calculs se comparent dans le même état du code. Un numéro inconnu, un acte ou un essai qui ne va pas au bout (erreur de script comprise) refusent.

| Ce qui est comparé, à chaque image, au pire de chaque acte | Admis | Relevé du 27/12 |
|---|---|---|
| Près de zéro : le pont et `rig.gd`, hors tête et cou | 3 mm, autant de pas | 1,8 mm (bipède, course) ; 1,7 (ailé, menace) ; 0,9 ou moins ailleurs ; mêmes pas |
| À 760 m, neuf recentrages : le pont et le même jamais recentré, tous les os ; `rig.gd` de même | 2 mm | moins de 0,01 mm |
| Le pont décalé à l'envers (témoin) | plus de 0,5 m | 1,9 m |
| Le pont lâche, le sol monté de 25 m depuis la naissance | une demi-hauteur de hanche, soit 0,53 m | 0,38 m ; 1,09 m avant le correctif |

**Loin de zéro, les deux calculs ne se comparent pas : c'est l'arrondi.** À 760 m, un nombre f32 avance par pas de 0,06 mm. La queue garde ses places dans le monde, en tire une vitesse et passe deux butées d'angle ; un pied se lève quand son genou passe un seuil : un arrondi y devient des millimètres, ou un pied parti une image plus tôt. Le pire écart, en mm :

| Corps | Pont contre `rig.gd`, près de zéro | Pont contre `rig.gd`, départ (760, 40) | `rig.gd` contre lui-même, déplacé de 752 m, départ z = 8 puis z = 40 | Le pont contre lui-même, de même |
|---|---|---|---|---|
| 0, quadrupède | 0,3 | 0,8 | 6,7 ; 7,5 | 6,7 ; 7,3 |
| 1, bipède | 1,8 | 10 (queue, nage) | 9,5 ; 11 | 9,5 ; 11 |
| 2, six pattes | 0,3 | 11 (queue, course) | 49 ; 37 | 49 ; 37 |
| 3, ailé | 1,7 | 2,0 | 72 ; 72 | 72 ; 72 |
| 4, dalle | 0,1 | 1,1 | 116 ; 1,3 | 1,3 ; 1,1 |
| 5, échasses | 0,1 | 0,3 | 0,4 ; 0,4 | 0,4 ; 0,4 |
| 6, chapelet | 0,1 | 136 (une patte, au saut) | 0,2 ; 0,2 | 136 ; 136 |

Ces chiffres dépendent du départ : un arrondi passe un seuil ou non. Seul leur ordre de grandeur compte.

L'écart entre les deux calculs disparaît donc près de zéro, et loin de zéro un même calcul s'écarte déjà d'autant de lui-même. Reste non expliqué, et invisible : l'écart du bipède ne baisse que d'environ six fois en revenant près de zéro (10 mm, puis 1,8). Cela concerne aussi le jeu : la même bête, au même geste, ne fait pas exactement les mêmes pas selon l'endroit du monde. Un recentrage n'y change rien : il déplace d'un nombre entier de mètres.

**Hors de la preuve, une fois, le 27/12, sans fenêtre.** Sur un sol bosselé (1,2 m de creux à crête, tous les 15 m environ), cinq corps : 2 mm au pire, mêmes pas. Dans une partie quittée puis rouverte (espèces relues par `HerdSim`, vrai relief, 24 pas de carte loin de zéro), quinze bêtes, dans deux passages, sont posées à la place exacte de leur ordre et passent sur le pont. Recentrage à la huitième seconde : douze bêtes sur le pont, décalées une seule fois, sans qu'aucun os ne bouge dans le monde. Recentrage à l'image même de la première pose : une seule bête mesurée, que le pont n'avait pas encore prise ; les quatorze suivantes sont nées après, à leur place. La partie ne garde que les espèces, pas la place des bêtes.

**Défaut ancien, des deux calculs** : à la deuxième image de sa vie, la tête d'une bête monte d'un coup, de 60 cm pour un corps de 500 kg. Elle naît presque toujours hors de vue.

**Quand le pont lâche en route** (image refusée, moteur changé), `rig.gd` reprend de la pose de repos, à la place du corps (`_recover`) : il n'a rien suivi depuis la première image. Le sol est retrouvé à toute hauteur (voir « Naissance en altitude »). Limites : un corps en vol reprend au-dessus du sol, comme toute remise à zéro de `_recover` ; un pont trop ancien pour connaître `shift` lâche au recentrage sans cette remise.

**Naissance en altitude.** Un corps ne sait pas à quelle hauteur est son sol : `setup` et `move_to` ne la donnent pas. Ses premiers rayons partent de 40 m et portent à 100 m. S'ils manquent le sol, un rayon de 9 000 m de part et d'autre le cherche, et les pieds se posent autour de ce qu'il trouve. Un drapeau (`_landed`, `landed`) dit que c'est fait : un sol à 0 m pile n'est plus pris pour une absence. Tant qu'aucun sol n'est là (terrain pas encore chargé), le drapeau reste faux et chaque image cherche ; quand le sol arrive, le corps repart de la pose de repos. Un déplacement (`move_to`, un voyage) refait le corps, donc le drapeau ; un recentrage n'y touche pas. Avant ce correctif, un corps né à 141 m était enfoui de 102 m et y restait ; à -70 m, il flottait à 109 m.

Preuve : `pose_bridge_proof.gd` (`_heights`), pont et `rig.gd`, joueur et bête, et `a_body_finds_its_ground_at_any_height` en Rust. Limite : le rayon vient du ciel, un corps qui naît sous un surplomb se pose donc dessus. Le relief du monde ouvert est une carte de hauteurs, sans surplomb ni grotte, et la partie n'enregistre que la place au sol (`x_mm`, `y_mm`, cap) : elle ne peut pas reprendre dessous. À revoir le jour où une grotte existe.

Deux cas rares : un corps né au bord du terrain chargé, sans rien sous son centre, tire un grand rayon à chaque image puis se remet d'un coup au repos quand le sol arrive ; et quand le sol arrive en retard au-dessus de 140 m, `_floor_under` (`creature.gd`) rend l'ancienne hauteur pendant une image.

**Corps qui marche dès sa toute première image** : le pont est embauché après cette image et repose les pieds là où le corps est rendu, 2 mm plus loin que `rig.gd`. Les pas peuvent alors se décaler de l'un à l'autre. Parti une image plus tard, l'écart reste sous 1 mm.

**Vu en jeu le 27/12** (graine 1, qualité « ultra », 1080p) : le joueur court plein est et passe la laisse de 1 024 m, le jeu recentre de lui-même, deux prises. Relevé os par os, l'image du recentrage est une image ordinaire : 122 mm au plus pour le joueur à 7,3 m/s (146 aux trois images de part et d'autre, 160 sur les images ordinaires de la course), 117 mm pour trois bêtes à 4,4 m/s (134 et 164), aucun pied posé ne glisse, aucune patte n'est plus tendue. À l'œil, sur les images d'avant et d'après, le joueur ne saute pas ; les bêtes étaient à une vingtaine de mètres, à demi cachées.

Une bête à la nage, mêmes réglages : sans `trim` ni `neck`, seul le dos sort, la bouche est 21 cm sous l'eau, l'œil avec ; avec eux, le dos, le crâne et l'œil sont dehors, la mâchoire du bas trempe, la bouche est 1 cm au-dessus de l'eau. Le bout du museau est hors de l'image.

**Non vu en jeu** : un corps retenu par une bête ou un arbre sur un versant raide (deux prises manquées : la glisse a dévié à côté de la bête, et aucun arbre autour n'était sur plus de 35°). Seul le banc `open_bodies_proof.gd --bodies=bench` le prouve : 1 pas au lieu de 16.

**Avis du `juge` (27/12)** : recentrage et nage acceptés. À reprendre après la marche R6 : en glissade, la patte arrière gauche flotte ; à la nage, la nuque est creusée et la croupe basse.

## Ce qui entoure la pose (campagne du 28/12, fait le 31/12/2026)

Aucune étape de cette section ne change une valeur affichée. Preuve commune : les mêmes ordres joués avant et après par 14 corps (sept recettes, moteur ordinaire puis celui de la faune), 27 s chacun (arrêt, marche, course, saut, vol, menace, repas, nage, versant de 40° et plus), et comparaison **au bit près** de la pose, des os écrits, des pieds, des pas, de la bouche, des ailes, de la toile et des uniformes de peau ; sans caméra, de près, à 45 m et hors champ.

**Relecture.** Le script ne redemande plus ce que Rust sait déjà.

- `lead` accepte une liste courte de 27 valeurs (`led_short_size()`) : les 26 premières, puis `crest`. Glissade et pente sont alors prises dans le mouvement du corps. La liste de 31 reste lue.
- `rig.gait`, `rig.feet` et `rig.soaring()` ne sont demandés au pont que si un script les lit ; la réponse est gardée jusqu'à l'image suivante. Quitter le pont (`rust = null`) relit d'abord ce qui ne l'a pas été.
- `open_bodies.gd` lit la glissade d'un corps une fois par image, et non deux.

**Tonus.** `creature.gd` ne le recopie plus pour un corps caché. De loin, il le faut encore : la matière garde le tableau même du script, un corps visible au-delà de 30 m y lit donc son tonus. Le couper figerait ses muscles.

**Une image, un appel.** `rig.gd` appelle `BodyRig.frame` une fois par image de pose, au lieu de 9 à 11 appels et d'une liste de `Transform3D`. Il rend un seul tableau de nombres :

| Rangs | Contenu |
|---|---|
| 0 à 2, 3, 4 | bouche (monde), écart à sa cible (`INF` sans cible), corps prêt (0 ou 1) |
| 5 à 7 | racine du tronc (`rig.root_at()`) |
| 8 à 10, 11 à 13, 14 | os du regard : place, axe, numéro (`rig.eye_point()`) |
| 15 à 94 | tonus de chaque os, complété de zéros à 80 (`rig.tone()`) |
| 95 et suivants | neuf par pas : les huit de `footfalls`, puis la patte |

- `rig.pose`, `rig.shown`, `rig.feet`, `rig.gait`, `rig.wings`, `rig.flesh` se lisent comme avant ; ils ne sont convertis qu'à la première lecture de l'image. Pour la seule hauteur du corps ou les yeux, lire `root_at()` et `eye_point()`.
- Qui garde un objet `Fold` ou `Flesh` sans repasser par `rig` appelle `rig.catch_wings()` avant de le lire (les voiles).
- Reste à part : `write`, qui pose les os après la toile.

**Chairs molles en Rust.** `soft.rs` porte la formule de `soft_flesh.gd`. La classe `BodySoftFlesh` la donne à Godot : `setup(body)`, `follow(rig, delta)` sur la pose que `BodyRig` tient déjà, `follow_pose(pose, delta)` pour un corps posé ailleurs (`rig.gd`, un mort), `impact`, `skip`, `shift`. Elle est à part de `BodyRig` pour garder son élan quand la pose repart de zéro. `--soft=gdscript` garde l'ancien calcul. Comparé à l'ancien : identique au bit près, sauf 4 images sur 9 396 où un pli diffère de 7·10⁻¹² rad (l'arc tangente des deux compilateurs). Un recentrage du monde ne s'y voit pas.

**Rayons sans dictionnaire : pas fait.** `intersect_ray_into` n'existe que dans l'API 4.8 ; le pont est en `api-4-7`, figé. Le moteur 4.8 l'offre au GDScript.
