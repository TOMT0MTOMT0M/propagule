# Les arbres du monde ouvert : le semis

La règle qui décide où pousse chaque arbre et chaque arbuste du monde ouvert ([spec 022](../specs/022-arbres-sur-le-ruban.md)). En Rust, dans `core_sim::woods` ; Godot affiche. Semis du banc et du maquis : [semis.md](../monde/arbres/semis.md).

**État (25/12/2026).** Règle et pont écrits et testés. Rien n'est encore affiché dans le jeu : `open_woods.gd` et le branchement restent à faire. Tant que Godot n'appelle pas `plant`, rien n'est semé.

## Ce que fait le semis

`Woods::new(graine).sow(&carte, cx, cy, &hauteurs, au_dela, lac)` rend les plantes d'un morceau moyen (768 m) : place, tour, taille, essence, port, tirage. Même graine et même carte, mêmes plantes.

1. **Deux strates**, arbres et arbustes, chacune sur une grille mondiale (3 m et 1,5 m) : une graine par case, posée au hasard dedans. Les pas divisent le tour du monde : la couture est-ouest tombe juste.
2. **La carte donne la densité** à la place de la graine : biome, limite froide, eau, humidité du relief, clairières, bosquets. Un tirage décide si elle prend.
3. **Les trop proches s'écartent**, en trois tours, par un rang tiré au sort : c'est ce qui évite les alignements d'une grille. L'écart est celui de l'essence (`gap` de `species.gd`), 75 % de cela dans les fourrés du maquis.
4. **Le sol retire** ensuite : pente, plage, lit de gorge, paroi. Lui seul lit les hauteurs.

Les étapes 1 à 3 ne lisent que la carte, avec une marge : deux morceaux voisins tranchent pareil au bord.

- **Limite entre biomes** : lue à côté, à une place décalée par un bruit de 150 m, un bord effiloché, puis un tirage par graine (± 14 m) qui mêle les deux côtés.
- **Limite froide** : sur la dernière bande avant la toundra (de +0,5 à −1,5 °C, et à moins de deux cases d'elle), les bosquets se réduisent, les arbres rapetissent jusqu'à la moitié.
- **Clairières** : 11 % des bois ; leur ourlet, 6 % de plus, porte de jeunes arbres et deux fois plus d'arbustes.
- **Maquis** : pièces de fourré de 36 m, passages de 1,5 à 5 m (un sur six est bouché), ourlets de ciste et de lavande.
- **Parois** : ni sur une face, ni sur un banc. Au pied, l'éboulis garde un tiers des arbres, surtout jeunes, et les trois quarts des arbustes. Une paroi se cherche jusqu'à 15 m du pied : là où elle porte, et là seulement, les hauteurs hors du morceau sont lues par la fonction `au_dela` (`Ground::height_mm`), pour que le bord d'un morceau ne cache ni banc ni éboulis.
- **Eau** : aucun pied à moins de 0,5 m au-dessus de l'eau d'un lac, bras compris (`core_sim::planet::lakes`, la règle que lisent aussi la nappe dessinée et les bêtes) ; rien dans une case de lac ou de rivière ; autour, une berge nue de 0 à 18 m. Le pied d'un arbre, compté à deux fois le rayon de son tronc, ne passe pas sur l'eau (`Site::floods`) : cela vaut pour les vasques, dont le niveau ne se lit que jusqu'à 0,4 m du bord, et pour les lacs. `WOODS_VERSION` ne monte pas pour cela : tirages et bruits sont les mêmes, seuls manquent quelques arbres au bord de l'eau. Dans une gorge, rien à moins de 2,3 m au-dessus du lit.
- **Chemin garanti** : 5 à 7 m ouverts. **Naissance** : cercle de 25 m, donné par l'appelant.

## Le sous-bois devant la caméra

Les fougères et les feuilles des jeunes arbres s'éclaircissent entre l'œil et le corps du joueur ; arbres et arbustes, non. Règle, réglages et `--clear-view=off` : [sous-bois.md](../monde/arbres/sous-bois.md), « Devant le corps du joueur ».

## Densités mesurées

Graine 1, huit morceaux par biome, hors pentes de plus de 35°, eau et clairières. Entre parenthèses, le plancher de la spec.

| Biome | Arbres à l'hectare | Arbustes à l'hectare |
|---|---|---|
| Taïga, hors bande froide | 263 (200) | 175 (150) |
| Forêt tempérée | 211 (200) | 190 (150) |
| Forêt humide | 218 (200) | 177 (150) |
| Marais | 82 (50) | 247 (200) |
| Maquis | 44 (40) | 1 511 (1 200) |
| Savane | 14 (8) | 92 (60) |
| Prairie | 4,2 (1,5) | 55 (30) |
| Littoral | 9,3 (0,5) | 33 (20) |
| Toundra | 0,28 (0,2) | 31 (20) |
| Terre volcanique | 3,9 (0,2) | 47 (20) |
| Désert | 0,27 (0,2) | 4 (3) |

Bande froide comprise, la taïga tombe à 178 arbres à l'hectare : la bande y tient la moitié du terrain mesuré. Prairie, littoral et terre volcanique dépassent leur plancher parce que les bois voisins débordent sur eux.

## Réglages

| Nom | Où | Effet |
|---|---|---|
| `FLORAS` (`per_ha`, `mix`, `groves`, `climb`, `pack`) | `woods/kinds.rs` | densité, essences, bosquets, arbustes des pentes, serrage, par biome |
| `girth_mm` | `woods/kinds.rs` | écart et rayon du tronc : à garder égaux à `species.gd` |
| `GLADE`, `HEM` | `woods.rs` | part des clairières et de leur ourlet |
| `LEAN` | `woods.rs` | pentes : 30, 38, 42 et 48° |
| `CHILL`, `WARM` | `woods.rs` | bande froide ; seuil des côtes chaudes |
| `ROOM_MM` | `woods.rs` | pièces du maquis |

Changer un bruit ou un tirage change tous les bois : monter `WOODS_VERSION` et l'empreinte du test `draws_are_frozen`. Une nouvelle densité au-dessus de `Flora::most` est écrêtée.

## Depuis Godot

```gdscript
ground.configure(seed)
ground.plant(true, home)              # avant request ; Vector2i.ZERO : aucun cercle libre
ground.request(1, cx, cy, rank)       # puis poll
var plants := ground.plants(cx, cy)   # six nombres : x, y, z, yaw, scale, kind
```

`kind` = essence × 16 + port × 4 + tirage. Le semis se fait sur le fil du morceau. Un morceau semé reste tenu jusqu'à ce que `plants` soit pris avec les trois autres parts, ou jusqu'à `release`. Sans `plant`, tout se passe comme avant.

## Lancer et vérifier

| Besoin | Commande |
|---|---|
| Tests (une demi-minute) | `cargo test --release -p core_sim --lib woods -- --nocapture` |
| Tous les bords de morceau qu'une paroi approche (une à trois minutes) | la même, avec `--ignored` |
| Images vues de dessus : gorge, limite des arbres, maquis | `cargo run --release -p core_sim --example woods_view -- <graine> <dossier>` |

L'exemple imprime les coordonnées de chaque vue, en mètres dans le monde. Graine 1, centres : gorge (20136, 15306), limite (12096, 5616), maquis (58464, 21168).

## Limites

- **Durée** d'un semis sur un fil, machine partagée, médiane de quinze : maquis 0,45 s, forêt 0,2 à 0,4 s, limite froide 0,12 s ; des pointes à 2 s quand d'autres agents compilent. À confirmer au calme. Non optimisé (décision 119).
- **Bords de biome** : là où la carte trace une limite droite, elle se devine encore sur 200 à 300 m, avec des avancées d'une cinquantaine de mètres.
- **Rivières** : la carte ne les connaît que par cases de 48 m. La trouée fait donc 50 à 80 m de large, en marches d'escalier, plus large que l'eau qu'on y mettra.
- **Clairières** : quelques-unes se touchent et dépassent 80 m.
- Les essences provisoires de la spec le restent : houx en steppe froide, genévrier pour le rare arbre du désert.
- Le bruit de `woods/draw.rs` double celui de `planet/height/noise.rs`, fermé hors de `planet`. À réunir quand `dir-monde` aura fini d'y écrire.
- `Plant::trunk` donne le rayon du tronc ; aucune collision ne s'en sert.
