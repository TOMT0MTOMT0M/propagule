# Carte du monde

`crates/core_sim/src/planet/` (spec [017](../specs/017-monde-ouvert.md), lot 1). La Terre de l'an 6200, condensée en 64 512 × 32 256 m, praticable à pied. Tout est en entiers : même graine, même carte, au bit près.

## Ce qu'elle fait

- **Fixe** : continents, côtes, massifs, dix lieux, grandes lignes du climat (relief réel ETOPO1 réduit à 1 344 × 672 cases de 48 m, `data/globe_relief.bin`, fabriqué par `godot/globe/tools/export_relief.gd`).
- **Tiré par la graine** : vallées, rivières, lacs, crêtes, éboulis, forme des passages entre les terres, limites fines des biomes.
- Elle rend l'altitude et le climat en un point, 32 provinces, et la carte entière en tableaux. Noms et unités : spec 017, « Interface de la carte ».
- `height.rs` ajoute le détail fin par-dessus.
- **Relief** (`relief.rs`) : une poussée vers la hauteur visée, l'érosion des cours d'eau et un angle de talus par type de pays (plaine, colline, montagne) et par dureté de roche. Le calcul se fait sur une grille tordue puis redressée, et l'eau tire sa direction au hasard selon la pente : pas de sillon le long de la grille. Sommet vers 700 m, quatre cinquièmes des terres environ sous 20°.
- **Chemins garantis** (`trails.rs`) : `WorldMap::trails()` rend les neuf liaisons entre les dix lieux, en cases. Le sol y est abaissé en vallon ou en col, et `height.rs` y éteint les ravines. Les lacs s'en écartent.
- **Parois** (`walls.rs`, règle 13 bis) : `WorldMap::walls()` rend le tracé, la hauteur et le type de chaque paroi ; `height/wall.rs` la dresse au mètre, point par point. `altitude_mm` ne les porte pas, le sol fini si.
  - Une paroi n'ajoute pas de hauteur : elle rassemble en un mur la descente que le versant fait sur 120 m de chaque côté. Sa hauteur vient donc du relief.
  - Profil : lèvre nette, roche à 71° en plus du versant, coupée d'un ou deux bancs, talus à 34° au pied. Le tracé ondule sur 100, 34 et 13 m.
  - **Escarpement** : au bord d'un banc de roche dure (`fields().hardness`) qui domine la roche tendre, sur un versant de moins de 26°. 8 à 30 m de haut, 240 à 800 m de long.
  - **Gorge** : sur les tronçons `fields().gorge` de quatre cases au moins, hors calotte. Rives relevées de 7 à 44 m, fond de 8 à 25 m de large, lit qui descend toujours.
  - Une brèche tous les 200 à 400 m, là où le versant est le plus doux, et partout où un cours d'eau coupe un escarpement.
  - Aucune paroi à moins de 100 m d'un chemin garanti, 400 m d'un lieu de naissance, 240 m de l'eau (escarpements).
  - Relevé sur dix graines : 186 à 221 escarpements, 61 à 84 gorges, 53 à 60 km de parois par monde.
- **Côte** (`shore.rs`) : ligne zéro d'un champ lisse tiré de la vraie côte et d'un bruit fixe, la même pour toutes les graines hors des passages et des chemins. De part et d'autre, une plage de 2 à 5°, plus raide aux caps (10° environ), jusqu'à −3 m. Aucune falaise encore.
- Près du niveau 0, `height.rs` découpe la côte par petites avancées et éteint le détail : ni flaque ni îlot parasite.
- Marche : `walk_from(départ, pente)` donne les distances à pied là où la pente du terrain foulé reste sous 20° (`EASY_CLIMB`) ou 30° (`HARD_CLIMB`), nage de 200 m au plus. Sur dix graines : lieux voisins joints sous 20° (décision 116), et chemins garantis relus sur le sol fini avec la règle de marche du jeu.

## La lancer

- Tests : `cargo test -p core_sim planet`. Dix graines : `cargo test --release -p core_sim --test planet -- --ignored`.
- Images et relevé : `cargo run --release -p core_sim --example planet_image -- <graine> <dossier>` (fichiers PPM, à convertir).

## La régler

Tout changement de la carte monte `PLANET_VERSION` et change l'empreinte figée des tests. Climat : 21 corrections régionales écrites à la main dans `climate.rs` (moussons, courants froids), et deux lieux réchauffés (`meltwater_pool`, `chimneys`).

Relief, dans `relief.rs` : `STREAM_POWER` (plus haut : vallées plus creusées, sommets plus bas), `SPRING` (débit où naît un ravin) et les trois `blend` de `wanted_height` (hauteur des crêtes, pente des versants). Chemins : `TRAIL_PM` et `SIDES_PM` dans `trails.rs`, `TRAIL_CALM` dans `height.rs`.

Parois : `LEDGES`, `SCARP_MM`, `SCARP_LONG`, `SCARP_LEAN`, `GORGE_MM`, `BREACHES` et les distances `FROM_…` dans `walls.rs` (combien, où, quelle taille) ; `WANDER`, `TALUS_PM`, `ROCK_PM`, `BENCH_MM` et `CALM` dans `height/wall.rs` (leur dessin). Si `WANDER` grandit, `WANDER_MM` doit rester au-dessus de la somme de ses portées.

Côte : `BAYS` (baies et caps), `BEACHES` (pente selon l'avancée en mer), `BACKSHORE` (reprise du relief) dans `shore.rs` ; `INLETS` et `SHORE_CALM` dans `height.rs`.

## Limites

- Dans le jeu, seul le ruban (spec 020, `--world=open`) la lit.
- Antarctique noyé au sud de 80° S ; Caspienne traitée en mer ; la banquise est `Water::Sea` avec une altitude positive.
- Près d'un chemin garanti, la découpe fine de la côte s'efface : la côte y diffère un peu d'une graine à l'autre.
- Sur le sol fini, au pas de 3 m, 5,6 à 5,9 % des terres dépassent 40° et 4,6 à 4,7 % sont entre 38 et 45°. Presque tout vient des ravines des versants raides, déjà là avant les parois : sans elles, 5,7 % sur la graine 1. La bande de 38 à 45° n'est évidée que sur les parois.
- Détour d'une paroi, cherché dans un carré de 480 m : trouvé 85 fois sur 100 ; dans 3 cas sur 100, la paroi seule le ferme dans ce carré. Le reste manque aussi sans paroi, à cause des ravines.
- Falaises littorales, mesas, cirques et auges : pas encore. Une paroi n'a ni surplomb ni blocs posés.
- Seuils non tenus : relevé de la spec 017.
