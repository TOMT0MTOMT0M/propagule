# 022 — Les arbres sur le ruban

Écrite le 25/12/2026 par `dir-son` (végétation). Lot 4 de la [spec 017](017-monde-ouvert.md), premier morceau : les arbres et les arbustes de la [spec 019](019-arbres.md) quittent leur banc et se posent sur le sol du monde ouvert (`--world=open`, [spec 020](020-ruban.md)).

## But

Vu du sol, une gorge et un versant boisés : la forêt tient aux pentes, s'arrête aux parois, à l'eau et à la limite d'altitude, et s'ouvre en clairières.

## Règles

1. **Le semis est une règle, donc en Rust** (`core_sim::woods`), déterministe : même graine et même carte, mêmes plantes ; autre graine, autre forêt. Godot affiche.
2. **Densité tirée de la carte**, jamais d'un nombre fixe : biome, température, eau, pente, humidité du relief. Planchers en moyenne sur un biome, hors pentes de plus de 35°, hors eau, hors clairières voulues :

| Biome | Arbres à l'hectare | Arbustes à l'hectare | Essences (provisoire si entre parenthèses) |
|---|---|---|---|
| Taïga | 200 | 150 | épicéa, pin sylvestre, bouleau |
| Forêt tempérée | 200 | 150 | hêtre, chêne |
| Forêt humide | 200 | 150 | (hêtre, chêne) |
| Marais | 50 | 200 | (bouleau, noisetier) |
| Maquis | 40 | 1 200 | chêne vert, pin d'Alep et les arbustes du maquis |
| Savane | 8 | 60 | (pin d'Alep, chêne vert) |
| Prairie | 1,5, en bosquets | 30 | chêne, (houx) |
| Littoral | 0,5 | 20 | pin d'Alep ou genévrier selon la température |
| Toundra | 0,2 | 20 | genévrier, myrtille, bouleau rabougri |
| Terre volcanique | 0,2 | 20 | (genévrier, ciste) |
| Désert | 0,2 | 3 | (ciste) |
| Banquise, glacier | 0 | 0 | rien |

3. **Pente** : plein jusqu'à 30°, il reste 30 % des arbres à 38°, rien au-delà de 42°. Les arbustes montent quand l'arbre recule, et s'arrêtent à 48°. Rien sur une paroi (`walls`), même si sa pente locale est douce ; l'éboulis de son pied porte des arbustes et de jeunes arbres clairsemés.
4. **Eau** : rien sous 1,2 m au-dessus de la mer, rien dans un lac ni dans le lit d'une rivière (cases `Water::Lake` et `Water::River`, bord adouci). Près de l'eau, le bois est plus dense.
5. **Limite d'altitude** : elle suit la température, pas l'altitude. Sur la dernière bande avant la toundra (2 °C), les arbres deviennent rares, jeunes et petits (moitié de la taille), par bosquets. Jamais une ligne. Cette bande échappe au plancher de la règle 2.
6. **Clairières** : taches de 20 à 80 m couvrant 8 à 15 % de la forêt, bord déchiré ; ourlet d'arbustes et de jeunes arbres. Le chemin garanti (`trail_distance_at`) reste ouvert sur 5 m de large. Un cercle de 25 m reste libre autour de la naissance.
7. **Passage entre deux biomes** : la limite est lue à une place décalée par un bruit de 150 m ; les essences se mêlent par plaques (règle 9 de la spec 017).
8. Port selon la place, comme sur le banc : « forest » au cœur, « edge » en lisière et seul, « young », un arbre sur quinze « dead ».
9. **Aucun trou, aucun saut** : au recentrage (1 536 m), aucune plante ne bouge à l'image. Le relais vrai arbre / silhouette reste celui de la spec 019.
10. L'obstacle du tronc existe comme donnée (place, rayon) ; il n'est pas branché sur la collision dans ce lot.

## Contrat

**Semis**, un morceau de l'anneau moyen (768 m) à la fois, après le calcul de ses hauteurs (au pas de 1,5 m), sans les recalculer :

```rust
// crates/core_sim/src/woods.rs, sans dépendance à Godot
pub struct Plant { pub x: f32, pub y: f32, pub z: f32,   // mètres ; x et z depuis le coin du morceau, y absolu
                   pub yaw: f32, pub scale: f32, pub kind: u16 } // kind = essence × 16 + port × 4 + tirage (0 à 3)
impl Woods {
    pub fn new(seed: u64) -> Self;
    /// `heights` : 513 × 513, pas de 1,5 m, ligne par ligne vers le sud.
    /// `beyond` : hauteur en mm d'un point du monde hors du morceau (`Ground::height_mm`), lue
    /// seulement près d'une paroi : un banc se reconnaît à la face, même de l'autre côté du bord.
    pub fn sow(&self, map: &WorldMap, cx: i64, cy: i64, heights: &[f32],
               beyond: impl Fn(i64, i64) -> i32) -> Vec<Plant>;
}
```

Essences, ordre figé : 0 épicéa, 1 pin sylvestre, 2 bouleau, 3 hêtre, 4 chêne, 5 chêne vert, 6 pin d'Alep, 7 genévrier, 8 myrtille, 9 noisetier, 10 houx, 11 lentisque, 12 ciste, 13 arbousier, 14 bruyère arborescente, 15 lavande. Ports : 0 forest, 1 edge, 2 young, 3 dead. Une plante appartient au morceau qui contient son pied ; une grille mondiale tirée au sort évite les doublons au bord.

**Pont** (`WorldGround`, chez `dir-technique`) : `plants(cx, cy) -> PackedFloat32Array`, six nombres par plante dans l'ordre ci-dessus (`kind` en flottant exact), calculé sur le fil du morceau moyen, tenu jusqu'à ce qu'on le prenne ou jusqu'à `release`.

**Affichage** (`godot/landscape/trees/open_woods.gd`, chez `dir-son`) :

```gdscript
func setup(ground: Node3D, world_seed: int) -> void
func lay(cx: int, cy: int, plants: PackedFloat32Array) -> void   # un morceau moyen arrive
func drop(cx: int, cy: int) -> void                              # il est quitté
func follow(eye: Vector3) -> void                                # chaque image
func recentre(by: Vector2i) -> void                              # avec le sol, même image
```

Au pied d'un vrai arbre, la hauteur vient de `ground.height` (morceau fin) ; au loin, de `y`.

**Branchement** (`godot/world/open_land.gd` ou `open_world.gd`, chez `dir-technique`) : une étape de chargement, puis les quatre appels ci-dessus.

## Hors périmètre

Herbe, sous-bois, sol sous le couvert, collision des troncs, essences propres aux biomes entre parenthèses, anneau au-delà de 1 150 m, coût (décision 119).

## Preuves de fin

- Tests Rust : déterminisme ; deux morceaux voisins sans doublon ni bande vide ; aucune plante dans l'eau, sur une paroi, au-delà de la pente permise ; planchers tenus sur trois biomes ; est rejoint l'ouest.
- `--world=open` : une gorge et un versant boisés, vus du sol, « élevé », 15 h ; avant et après un recentrage ; journal sans erreur.
- Avis du `juge` sur trois biomes, deux itérations au plus.
