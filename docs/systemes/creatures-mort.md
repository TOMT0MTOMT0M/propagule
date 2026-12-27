# Créatures : le corps mort

Un corps tiré meurt, tombe et gît. Règles : [spec 034](../specs/034-corps-mort.md). Ce qu'on a pris du réel : [animal-mort](../references/animal-mort.md).

## Ce qu'il fait

- **Pose couchée** (`crates/creature_mesh/src/rig/fallen.rs`, `lay`) : du tronc vers les bouts. Le tronc descend sur deux appuis, puis chaque os tombe autour de son articulation jusqu'au sol, à un os déjà posé ou à sa butée. Ni moteur physique, ni hasard : les mêmes entrées donnent la même pose.
- **Trois lits** : sur le flanc (pattes sous le tronc), sur le ventre (corps large et bas), refermé (arthropode, **provisoire** jusqu'au lot R11).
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

`player` est le corps du joueur. Dans le banc, la toile des ailes retombe d'un bloc sur ce qui est dessous ; dans le jeu, c'est `VeilCloth` qui la calcule.

## Le régler

| Constante | Où | Effet |
|---|---|---|
| `HIP`, `KNEE`, `NECK`, `HEAD`, `TAIL`… | `fallen.rs` | butée de chaque articulation depuis le repos [estimé] + 15° |
| `GIVE`, `MOST_GIVE` | `fallen.rs` | ce que la chair s'écrase au sol |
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

- La graine est un entier de 64 bits ; au-dessus de 2^63 elle arrive négative de GDScript, le pont la reprend bit à bit.
- Un mort ne saute, ne crie et ne mange plus. Une fois posé, il ne coûte plus que le choix de son niveau de détail.
- Si le pont refuse le corps, il reste en vie.
- `move_to` réemploie le corps : il revit, les yeux ouverts.
- Un recentrage du monde (`world/rebase.gd`) prévient la carcasse par `shift_carcass`.

Preuve : `godot --headless --path godot --script res://locomotion/carcass_proof.gd`, verdict `CARCASS: PASS` ; avec `-- --shots=<dossier>` et une fenêtre, elle prend chaque corps sous trois angles ; `--only=0,3` choisit les corps. Les sept prennent deux minutes.

## Limites

- Un corps à hanches larges (bipède) garde la croupe haute et le ventre en l'air : l'affaissement de l'échine a été essayé et retiré, il enfonçait le tronc d'autres corps.
- Les butées sont estimées : la plage des corps vivants n'a pas été mesurée.
- Le lit refermé des arthropodes laisse des bouts de patte en l'air. Ces corps ne sont plus tirés dans le jeu.
- **Corps ailé : raté.** Dans Godot, les voiles restent dressées en l'air une fois le corps couché (vu le 27/12), et le corps repose sur ses pattes. À reprendre avec le lot de l'aile ; d'ici là, ne pas tuer un corps ailé en gros plan.
- Longue bête à dix pattes : deux pieds passent sous le sol, de 19 cm au plus sur un sol plat (`carcass_proof.gd` le dit à chaque passage, `KNOWN DEFECT`).
- **Corps à longues pattes (`sample(5)`) : raté.** Le ventre reste en l'air sur les cuisses, la tête perchée, l'œil ouvert (vu dans Godot le 27/12). En reprise.
- Une tortue morte peut passer pour une bête affalée : seules la gueule et les paupières la distinguent.
- Le banc et les tests ne prouvent ni l'étoffe des ailes, ni le duvet, ni les paupières, ni le jeu lui-même.
