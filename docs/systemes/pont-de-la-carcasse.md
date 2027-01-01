# Le pont de la morsure et de la carcasse

Ce que Godot appelle pour mordre, tuer et manger ([spec 054](../specs/054-la-carcasse-entamee.md), [spec 026](../specs/026-vivre-dans-le-monde-ouvert.md)). Le jeu du joueur : [mordre et manger](mordre-et-manger.md). Code : `crates/godot_bridge/src/herds/feast.rs`, `herds.rs`, `wild.rs`, `creature.rs` ; règles : `crates/core_sim/src/hunt.rs`, `hunt/flesh.rs`, `hunt/grip.rs`.

Partout : `at` est un `Vector2i`, en mm du monde, **déjà déplié dans le tour du joueur** ; le joueur est le mangeur `4294967295`, jamais -1 ; -1 veut dire « rien ».
**Une place** : `bone`, `along_pm`, `turn_pm` (0 à 999), `at_mm` (`Vector3i`), `way` (`Vector3i`, longueur 127 ; zéro : la règle suit l'os), du corps au repos (annexe, § 1).

## 1. Une fois, pendant le chargement

| Appel | Quand | Rend |
|---|---|---|
| `CreatureBody.grow_skin({..., "levels": true})` | inchangé. `levels` demande maintenant aussi la table de chair, même pour un corps ailé : 70 ms, dans le fil de la peau, une fois par peau gardée | |
| `HerdSim.set_body(species, body: CreatureBody) -> bool` | juste après `embody(species)`, quand `take_skin` a rendu la peau complète | faux : pas de table, l'espèce ne laissera rien à manger |
| `HerdSim.set_player_body(body: CreatureBody) -> bool` | après **chaque** `take_skin` d'une peau complète du joueur ; avant ou après `open` | faux sur une ébauche : rien ne change |
| `WildSim.follow_herds(herds: HerdSim)` | une fois, après les deux `open` | |

Sans `follow_herds`, tout marche comme avant et aucune carcasse ne se mange. `open` oublie les espèces et garde le joueur ; `show_only_peaceful` garde tout : rien à redonner.

## 2. L'ordre d'une image (celui d'`open_world.gd`, inchangé)

1. `HerdSim.part(...)` : donne aussi les corps à la morsure et à la prise. Un joueur absent de `places` lâche.
2. `WildSim.tick(...)` : nourrit ce qui a cédé à l'image d'avant, propose la carcasse, lâche s'il le faut.
3. `HerdSim.set_prey(...)`, comme aujourd'hui, avec l'état que `tick` vient de rendre.
4. Les gestes du joueur : `provoke` puis `bite`, ou `aim` puis `grip`, ou `let_go`.
5. `HerdSim.step(...)` : avance morsures et prises.
6. Lire `bites()`, `ends()`, `grips()`, `flesh_count()`.

## 3. Mordre

```gdscript
if wild.provoke():      # le répit finit, et HerdSim le sait déjà
    herds.bite()        # même image, avant step
```

- `WildSim.may_bite() -> bool` : d'ici, ce corps peut mordre (ni gîte, ni eau, ni vol, ni couché, ni mort). Pour l'aide à l'écran.
- `HerdSim.can_bite() -> bool` : sa gueule est prête.
- `WildSim.provoke() -> bool` : vérifie les deux. Faux, et **le répit reste** : ne pas appeler `bite`. Vrai : ne pas rappeler `set_prey` avec le `safe` d'avant le `provoke` ; `state()` ne rend pas `safe`.
- `HerdSim.bite() -> bool`. Mordre lâche la carcasse tenue.
- `HerdSim.bites() -> Array`, vidée à la lecture : `by`, `on` (-1), `species` de la mordue (-1), `outcome` (0 manqué, 1 glisse, 2 blesse, 3 tue, 4 se débat).
- `HerdSim.set_deadly(on)` : faux au départ et après `open`. `open_herds.gd` l'allume à l'ouverture du monde.

## 4. Manger

`tick` rend en plus `meal` : 6 une carcasse à portée, sinon la sorte de plante, -1 rien. On mange une carcasse quand **`target == 1` (manger) et `meal == 6`**. Tenir la touche ne nourrit pas : il faut une prise.

1. `HerdSim.nearest_flesh(within: m) -> Dictionary`, vide sinon. Celle à portée d'abord, puis la plus proche. `id`, `day`, `species`, `at`, `heading` (rad), `side` (flanc au sol, -1 gauche, 1 droit), `carcass_g`, `gap` (m jusqu'au bord du corps couché, négatif dessus), `in_reach` (on peut prendre d'ici), `age` (s), `lying_mm` (12 distances, tous les 30° depuis le cap, vers la gauche d'animal debout). Jamais une carcasse trop haut, trop bas, vidée ou sans place.
2. `HerdSim.aim(id, day, place) -> Dictionary` : `why` à -1 et la place corrigée ; sinon `why` seul. Ne commence rien. La gueule descend là, **tournée comme `way`** : sur de la peau neuve, il a cédé vers le long de l'os, de 40° au plus, pour que la lanière tienne sur le corps. Dans un creux ouvert, il ne change pas.
   **Une fois par gueule qui descend, pas à chaque image** (1 à 2 ms) : garder la réponse jusqu'à `grip`. Et toujours depuis la place visée ; redonner à `aim` la place qu'il a rendue la ferait tourner encore. `any_place` coûte autant.
   Raté : `HerdSim.any_place(id, day)`, même réponse.
   `HerdSim.can_grip() -> bool` : il a fini de mordre, de mâcher et d'avaler. À attendre avant de faire descendre la gueule : **juste après la morsure qui tue, elle est encore occupée**, et une prise serait refusée (`why` 7).
3. `HerdSim.grip(id, day, place) -> int`, **quand les dents touchent** : le numéro de la prise (celui de la prise en cours si l'on tient déjà). Lui donner la place d'`aim` telle quelle : il ne la tourne plus. 0 : rien n'est parti, et aucune fin ne viendra.
4. `HerdSim.grips() -> Array`, tous les mangeurs : `eater`, `grip_no`, `id`, `day`, la place, `tug` (à partir de 0) sur `tugs` (1 à 4), `pull_pm` (0 à 1000), `layer` (0 peau, 1 chair, 2 os) et `thick`, `eater_g`, `species`, `at`, `carcass_g`.
   **La peau à étirer** : `wide_mm`, `long_mm` et `mouth` (même code que dans `carcasses().bites`), l'empreinte que pose la gueule, centrée sur `at_mm` et tournée comme `way`. Déjà bornée par l'os, jamais la mâchoire brute ; c'est celle de la bouchée neuve ou de la marque qui restera. Dans un creux ouvert, l'empreinte de cette gueule, pas le creux. Tout cela est fixé au départ, sauf `tug` et `pull_pm`.
5. `HerdSim.ends() -> Array`, vidée à la lecture, chaque prise une seule fois : les clés de `grips` sans `pull_pm`, et
   - **`refused`** : elle n'a jamais commencé (`tugs`, `wide_mm` et `long_mm` à 0). Ne rien jouer, ne rien montrer ;
   - `gave` : vrai cédé, faux lâché ;
   - `rank` : la bouchée dans `carcasses().bites`, ou la marque de dents ; -1 aucune ;
   - `torn_mm` : la lanière, 0 pour une bouche en trou. Le son et le lambeau la lisent ici ;
   - `grams`, `meal_ppm` (1 000 000 : un repas) ;
   - `why` : -1 cédé ; 0 relâché, 1 mordu, 2 trop loin (ou trop haut, trop bas, pour `aim`), 3 vidée, 4 plus de carcasse, 5 corps ou table inconnus, 6 régime, 7 il avale encore, 8 mauvaise place.
   `species`, `at`, `carcass_g` manquent si la carcasse est partie.
6. `HerdSim.let_go() -> bool` : la touche est relâchée.

**Ce que Godot n'a pas à faire** : nourrir (`WildSim` le fait, l'événement est `ATE`, `detail` 6) ; lâcher sur blessure, mort, vol, saut, plongée, nage, sommeil, ou quand l'action n'est plus « manger cette carcasse » (une baie plus proche, la soif, l'heure de se coucher) ; compter les 12 s sans place : tant que la touche reste tenue après ce délai, la carcasse n'est plus proposée. De jour, manger à son gîte est permis.

## 5. Les carcasses à l'écran (D1)

- `HerdSim.flesh_count() -> int` : à lire à chaque image. Bouge si une morte arrive, part, change de chair, **ou si le joueur change de tour du monde**. Ne fait que croître, même après `open` : comparer avec `!=`, rien d'autre.
- `HerdSim.carcasses() -> Array` : `id`, `day`, `species`, `at`, `heading` (rad), `side`, `seed` (64 bits), `carcass_g` (à la mort), `left_pm` (1000 à 0), `lean_pm` (`PackedInt32Array` par os, vide sans table), `count` (bouge avec la chair de celle-ci), `bites` : une place et `wide_mm`, `long_mm`, `tear_mm`, `deep_mm` (0 : marque de dents), `mouth` (code de `MouthShape`), `layer`, `grip_no`. C'est la même liste tant que `flesh_count` n'a pas bougé : **ne pas la modifier**.

## 6. Pour une preuve sans fenêtre

`set_deadly(true)`, `summon`, deux `provoke` + `bite`, puis `nearest_flesh`, `any_place`, `grip`, et attendre `ends()` avec `gave`.

Cette preuve existe : `godot --headless --path godot --script res://world/open_carcass_proof.gd`, verdict `CARCASS: PASS`.

## 7. Régler

| Constante | Fichier | Vaut | Ce qu'elle change |
|---|---|---|---|
| `TUG`, `SWALLOW` | `hunt/grip.rs` | 0,9 s ; 3 s | un à-coup ; de la fin d'une prise à la suivante |
| `BITES` | `hunt/grip.rs` | 3 | bouchées de base d'un repas |
| `STRETCH`, `SLACK` | `hunt/grip.rs` | 0,6 hanche ; 1,5 | portée du cou pour prendre ; portée pour garder |
| `GIVE_UP` | `hunt/grip.rs` | 12 s | sans place trouvée, on renonce |
| `TUGS`, `SLIGHT`, `MOST_TUGS` | `hunt/flesh.rs` | 1, 2, 3 ; 1/200 ; 4 | à-coups : peau ouverte, intacte, épaisse ; petite gueule sur grosse carcasse |
| `FACTOR_PM`, `MEDIAN_MM3` | `hunt/flesh.rs` | 0,5 à 2 ; 3 000 mm³/kg | grammes d'une bouchée selon la bouche |
| `STRIP_PM`, `STRIP_WIDES` | `hunt/flesh.rs` | 1 à 2 bouches ; 5 largeurs | longueur de la lanière, par forme de bouche |
| `MOST_MOUTHFULS` | `hunt/flesh.rs` | 24 | bouchées gardées par carcasse |
| `OPENS`, `SHUTS`, `READY` | `hunt.rs` | 0,1 ; 0,3 ; 0,9 s | la gueule : ouverte, refermée, prête |
| `REACH`, `SPREAD` | `hunt.rs` | 0,3 m ; 50° | portée et ouverture de la morsure |

## 8. Limites

- **Une bête qui charge ne frappe plus un joueur nettement plus haut qu'elle** (0,3 m au-dessus de son dos) : la règle connaît maintenant la hauteur des corps. Voulu (spec 026, règle 23), à essayer par Tom sur un rocher.
- Un seul joueur mange : `Feast` ne garde que le sien (spec 038, parties entre amis).
- Une seconde prise au même endroit tombe presque toujours sur de la peau neuve, à côté : 93 % des creux sont pleins dès la première (mesuré le 1/01/2027 sur 21 mangeurs et 6 carcasses).
- Un saut, une soif plus pressante ou l'heure de se coucher font lâcher la carcasse.
- La lanière d'une bouchée posée en travers peut être plus courte que ce que la peau porte, d'un huitième au plus : la table est lue quatre fois au plus, quand la prise cède, soit quelques millisecondes dans cette image.
- Une bouchée posée de biais sur un os fin peut s'élargir en cédant : sa largeur dépasse alors un peu celle que `grips` a dite.
- Un creux commencé par une petite gueule ne s'allonge plus sous une grande : il descend et s'élargit.
- Pendant la prise, la hauteur entre la gueule et la carcasse n'est plus vérifiée.
- **Pas essayé** : la tête qui cède et l'empreinte de la prise, à l'écran ; le coût d'une image près d'une carcasse ; une vraie corniche du monde.
