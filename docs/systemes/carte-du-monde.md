# Carte du monde

`crates/core_sim/src/planet/` (spec [017](../specs/017-monde-ouvert.md), lot 1). La Terre de l'an 6200, condensée en 64 512 × 32 256 m, praticable à pied. Tout est en entiers : même graine, même carte, au bit près.

## Ce qu'elle fait

- **Fixe** : continents, côtes, massifs, dix lieux, grandes lignes du climat (relief réel ETOPO1 réduit à 1 344 × 672 cases de 48 m, `data/globe_relief.bin`, fabriqué par `godot/globe/tools/export_relief.gd`).
- **Tiré par la graine** : vallées, rivières, lacs, crêtes, éboulis, forme des passages entre les terres, limites fines des biomes.
- Elle rend l'altitude et le climat en un point, 32 provinces, et la carte entière en tableaux. Noms et unités : spec 017, « Interface de la carte ».
- `height.rs` ajoute le détail fin par-dessus.
- **Relief** (`relief.rs`) : une poussée vers la hauteur visée, l'érosion des cours d'eau et un angle de talus par type de pays (plaine, colline, montagne) et par dureté de roche. Le calcul se fait sur une grille tordue puis redressée, et l'eau tire sa direction au hasard selon la pente : pas de sillon le long de la grille. Sommet vers 700 m, quatre cinquièmes des terres environ sous 20°.
- **Chemins garantis** (`trails.rs`) : `WorldMap::trails()` rend les neuf liaisons entre les dix lieux, en cases. Le sol y est abaissé en vallon ou en col, et `height.rs` y éteint les ravines. Les lacs s'en écartent.
- **Pour les parois à venir** : `fields().hardness` (0 à 1 024), `fields().gorge` (cours d'eau raide en roche dure, loin des chemins), `fields().trail_distance`. Rien ne les lit encore, sauf les chemins.
- **Côte** (`shore.rs`) : ligne zéro d'un champ lisse tiré de la vraie côte et d'un bruit fixe, la même pour toutes les graines hors des passages et des chemins. De part et d'autre, une plage de 2 à 5°, plus raide aux caps (10° environ), jusqu'à −3 m. Aucune falaise encore.
- Près du niveau 0, `height.rs` découpe la côte par petites avancées et éteint le détail : ni flaque ni îlot parasite.
- Marche : `walk_from(départ, pente)` donne les distances à pied là où la pente du terrain foulé reste sous 20° (`EASY_CLIMB`) ou 30° (`HARD_CLIMB`), nage de 200 m au plus. Sur dix graines : lieux voisins joints sous 20° (décision 116), et chemins garantis relus sur le sol fini avec la règle de marche du jeu.

## La lancer

- Tests : `cargo test -p core_sim planet`. Dix graines : `cargo test --release -p core_sim --test planet -- --ignored`.
- Images et relevé : `cargo run --release -p core_sim --example planet_image -- <graine> <dossier>` (fichiers PPM, à convertir).

## La régler

Tout changement de la carte monte `PLANET_VERSION` et change l'empreinte figée des tests. Climat : 21 corrections régionales écrites à la main dans `climate.rs` (moussons, courants froids), et deux lieux réchauffés (`meltwater_pool`, `chimneys`).

Relief, dans `relief.rs` : `STREAM_POWER` (plus haut : vallées plus creusées, sommets plus bas), `SPRING` (débit où naît un ravin) et les trois `blend` de `wanted_height` (hauteur des crêtes, pente des versants). Chemins : `TRAIL_PM` et `SIDES_PM` dans `trails.rs`, `TRAIL_CALM` dans `height.rs`.

Côte : `BAYS` (baies et caps), `BEACHES` (pente selon l'avancée en mer), `BACKSHORE` (reprise du relief) dans `shore.rs` ; `INLETS` et `SHORE_CALM` dans `height.rs`.

## Limites

- Dans le jeu, seul le ruban (spec 020, `--world=open`) la lit.
- Antarctique noyé au sud de 80° S ; Caspienne traitée en mer ; la banquise est `Water::Sea` avec une altitude positive.
- Près d'un chemin garanti, la découpe fine de la côte s'efface : la côte y diffère un peu d'une graine à l'autre.
- Aucun relief au-delà de 40° n'est placé exprès. Seuils non tenus : relevé de la spec 017.
