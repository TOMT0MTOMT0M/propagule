# Le sol du monde ouvert

Moitié Rust du « ruban » ([spec 020](../specs/020-ruban.md), [ADR 0005](../adr/0005-monde-continu.md)). **Rien ne l'appelle encore dans le jeu** : la scène Godot est en cours.

## Ce qu'il fait

- `core_sim::planet::height` donne la hauteur du sol en un point, en millimètres, à partir de la graine et de la position. Tout est en entiers, point par point : deux morceaux voisins ont le même bord, et l'est rejoint l'ouest, au bit près.
- La hauteur additionne un relief large (`Relief::altitude_mm`), un bruit amorti par la pente, des ravines qui suivent la pente, et la roche.
- Le relief large est provisoire (`DraftRelief`) : il change avec la graine et sera remplacé par la carte de la [spec 017](../specs/017-monde-ouvert.md).
- `WorldGround` (`crates/godot_bridge/src/world_ground.rs`) sert les morceaux à Godot : une file à rangs, quatre fils au plus, arrêtés et attendus quand l'objet est libéré. Le contrat est dans la spec 020.

## Lancer et vérifier

| Besoin | Commande |
|---|---|
| Tests | `cargo test -p core_sim planet` |
| Images ombrées du relief, sans Godot | `cargo run --release -p core_sim --example ground_view` |

Lignes droites d'essai, graine 1, `y` = 16 128 000 mm, toujours à plus de 3 m au-dessus de la mer :
- A : `x` de 28 000 000 à 36 000 000, massif au nord vers `y` = 12 500 000 ;
- B : `x` de 60 512 000 à 68 512 000, par-dessus la couture est-ouest (64 512 000).

## Régler

Dans `planet/height.rs` : `SWELLS` (collines), `GRAINS` (grain fin), `CRAGS` (roche), `GULLIES`, `GULLY_WIDTH_PM` et `GULLY_DEPTH_PM` (ravines). Un test fige l'empreinte des hauteurs : la refaire après tout changement voulu.

Brancher la vraie carte : `Ground::draft`, et le type `Ground<DraftRelief>` dans `world_ground.rs`.

## Mesuré

Machine chargée, en release, un fil, à confirmer au calme :
- morceau fin : 0,15 s en médiane, 0,48 s au pire en montagne (seuil 1 s) ; morceau moyen : 0,27 s ;
- `poll(1)` : 0,9 ms si Godot relâche `map_a` et `map_b` dès la pose, 1,9 ms sinon ; pointes de 3 à 70 ms vues sous forte charge ;
- 10 000 points, carte contre `height_mm` : 0,5 mm d'écart au plus.

## Limites

- Aspect jugé sur images ombrées seulement, jamais avec le vrai shader ni par le `juge`. Faibles : plaine trop sage, ravines « en plume », plateaux du massif trop lisses.
- Pas d'eau : sous 0, le fond de la mer est à sec.
- Humidité, roche, occlusion et taches reprennent les formules de `glsl_terrain.gd` ; leurs valeurs n'ont pas été comparées à celles du jeu actuel.
- Pas prouvé : rayon physique, recentrage, pilote de 4 km.
