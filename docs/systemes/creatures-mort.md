# Créatures : le corps mort

Un corps tiré meurt, tombe et gît. Règles : [spec 034](../specs/034-corps-mort.md). Ce qu'on a pris du réel : [animal-mort](../references/animal-mort.md).

## Ce qu'il fait

- **Pose couchée** (`crates/creature_mesh/src/rig/fallen.rs`, `lay`) : du tronc vers les bouts. Le tronc descend sur deux appuis, puis chaque os tombe autour de son articulation jusqu'au sol, à un os déjà posé ou à sa butée. Ni moteur physique, ni hasard : les mêmes entrées donnent la même pose. La grille de sol a un pas d'un nombre entier de 1 024es de mètre : loin de l'origine, le même corps se pose de même (avant, un corps sur 160 se posait à 2 ou 3 cm près).
- **Trois lits** : sur le flanc (pattes sous le tronc), sur le ventre (corps large et bas), refermé (arthropode, **provisoire** jusqu'au lot R11).
- **Sur le ventre**, l'arc du dos d'une échine de plus de trois os se perd (`SAG`), et une cuisse trop raide pour que son tibia touche le sol se garde plus haute.
- **Mât d'yeux** (`BodyPlan::mast`) : il pend comme un cou au lieu de rester dressé sur le dos.
- **Ailes** : la toile suit ses rayons couchés (`DEAD_FAN`) et reste derrière le dos d'un corps sur le flanc ; le repère de l'aile (`Fold::frame`) tourne pour cela pendant la chute.
- **Chute** (`fall.rs`, sur la carcasse de `carcass.rs`) : 0,8 à 2 s selon la hauteur des hanches. Les angles vont de la pose vivante à la pose couchée, chaque partie dans son temps : les pattes du dessous cèdent, le tronc verse, le cou, la tête et la queue suivent. La fin est exactement la pose de `lie_dead`.
- **Pont** (`crates/godot_bridge/src/carcass.rs`, classe `BodyCarcass`) et **Godot** (`godot/locomotion/carcass.gd`).

## Le lancer sans le jeu

Le banc dessine sans fenêtre, par le processeur :

```
cargo run --release -p creature_mesh --example fallen -- planche <dossier> [pentes] [plans]
cargo run --release -p creature_mesh --example fallen -- chute <dossier> [pente] [plans]
cargo run --release -p creature_mesh --example fallen -- table [corps]
cargo test --release -p creature_mesh --lib rig::fallen_tests -- --nocapture
```

`player` est le corps du joueur, `corps0` à `corps6` ceux de `CreatureBody.sample`. La toile des ailes est celle du jeu (`VeilCloth`, `examples/cloth/mod.rs`), sans vent.

## Le régler

| Constante | Où | Effet |
|---|---|---|
| `HIP`, `KNEE`, `NECK`, `HEAD`, `TAIL`… | `fallen.rs` | butée de chaque articulation depuis le repos [estimé] + 15° |
| `GIVE`, `MOST_GIVE` | `fallen.rs` | ce que la chair s'écrase au sol |
| `SAG` | `fallen.rs` | part de l'arc du dos que perd une échine morte |
| `DEAD_FAN` | `carcass.rs` | repli de l'éventail ; au-delà de 0,2, l'étoffe range l'aile en lame dressée |
| `SHORTEST`, `LONGEST`, `spans` | `fall.rs` | durée de la chute, moment de chaque partie |
| `EYES_SHUT`, `JAW_OPEN`, `DRAPE` | `carcass.gd` | paupières, gueule, temps laissé aux voiles |

## Dans le jeu

`godot/locomotion/creature.gd` porte les appels ; personne ne tue encore une bête (`dir-jeu`, spec 026) :

| Appel | Sortie |
|---|---|
| `die(side: int, rest: Vector3, seed: int)` | rien ; `side` : flanc au sol, −1 le gauche, 1 le droit ; `rest` : place finale, au sol ; sans effet sur un mort |
| `lie_dead(side: int, seed: int)` | rien ; la même pose tout de suite, pour une carcasse retrouvée |
| `is_settled()` | vrai quand plus rien ne bouge ; faux sur un vivant |
| `feeding_point(from: Vector3)` | où poser la gueule ; `Vector3.INF` sur un vivant |
| `lying_frame()` | `front`, `back`, `girth`, `tall` en mètres, depuis `rest` ; vide sur un vivant |

- Le pont ne lit que la peau (`feet_mesh` avant `web_from`) : la toile des ailes, cousue au dos, porterait le corps.
- La graine est un entier de 64 bits ; au-dessus de 2^63 elle arrive négative de GDScript, le pont la reprend bit à bit.
- Un mort ne saute, ne crie et ne mange plus. Une fois posé, il ne coûte plus que le choix de son niveau de détail.
- Si le pont refuse le corps, il reste en vie.
- Pose couchée (`rig/fallen_tests.rs`, 01/01/2027) : 21 bêtes du jeu sur 800 ont au moins un défaut sur l'une des douze poses essayées ; l'essai en admet 40.
- `move_to` réemploie le corps : il revit, les yeux ouverts.
- Un recentrage du monde (`world/rebase.gd`) prévient la carcasse par `shift_carcass`.

Preuve : `godot --headless --path godot --script res://locomotion/carcass_proof.gd`, verdict `CARCASS: PASS` ; avec `-- --shots=<dossier>` et une fenêtre, elle prend chaque corps sous trois angles ; `--only=0,3` choisit les corps. Les sept prennent deux minutes.

## Limites

- Un corps à hanches larges (bipède) garde la croupe haute et le ventre en l'air : l'affaissement de l'échine a été essayé et retiré, il enfonçait le tronc d'autres corps.
- Les butées sont estimées : la plage des corps vivants n'a pas été mesurée.
- Le lit refermé des arthropodes laisse des bouts de patte en l'air. Ces corps ne sont plus tirés dans le jeu.
- **Corps à longues pattes (`sample(5)`)** : son mât d'yeux pend maintenant vers le sol, mais le tronc reste versé à 64° seulement, porté par les cuisses. À 87°, il descend de 6 cm et le mât touche le sol, mais une cuisse entre de 2 cm dans le sol et `lay_on` écarte cette pose.
- Une tortue morte peut passer pour une bête affalée : seules la gueule et les paupières la distinguent.
- Le banc et les tests ne prouvent ni l'étoffe des ailes au vent ou l'une sur l'autre, ni le duvet, ni les paupières, ni le jeu lui-même.
