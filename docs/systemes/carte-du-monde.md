# Carte du monde

`crates/core_sim/src/planet/` (spec [017](../specs/017-monde-ouvert.md), lot 1). La Terre de l'an 6200, condensée en 64 512 × 32 256 m, praticable à pied. Tout est en entiers : même graine, même carte, au bit près.

## Ce qu'elle fait

- **Fixe** : continents, côtes, massifs, dix lieux, grandes lignes du climat (relief réel ETOPO1 réduit à 1 344 × 672 cases de 48 m, `data/globe_relief.bin`, fabriqué par `godot/globe/tools/export_relief.gd`).
- **Tiré par la graine** : vallées, rivières, lacs, crêtes, éboulis, forme des passages entre les terres, limites fines des biomes.
- Elle rend l'altitude et le climat en un point, 32 provinces, et la carte entière en tableaux. Noms et unités : spec 017, « Interface de la carte ».
- `height.rs` ajoute le détail fin par-dessus.
- **Côte** (`shore.rs`) : ligne zéro d'un champ lisse tiré de la vraie côte et d'un bruit fixe, la même pour toutes les graines hors des passages. De part et d'autre, une plage de 2 à 5°, plus raide aux caps (10° environ), jusqu'à −3 m. Aucune falaise encore.
- Près du niveau 0, `height.rs` découpe la côte par petites avancées et éteint le détail : ni flaque ni îlot parasite.
- Marche : `walk_from(départ, pente)` donne les distances à pied sous 20° (`EASY_CLIMB`) ou 30° (`HARD_CLIMB`). Les dix graines vérifient un chemin sous 20° entre lieux voisins (décision 116), pente mesurée le long du trajet.

## La lancer

- Tests : `cargo test -p core_sim planet`. Dix graines : `cargo test --release -p core_sim --test planet -- --ignored`.
- Images et relevé : `cargo run --release -p core_sim --example planet_image -- <graine> <dossier>` (fichiers PPM, à convertir).

## La régler

Tout changement de la carte monte `PLANET_VERSION` et change l'empreinte figée des tests. Climat : 21 corrections régionales écrites à la main dans `climate.rs` (moussons, courants froids), et deux lieux réchauffés (`meltwater_pool`, `chimneys`).

Côte : `BAYS` (baies et caps), `BEACHES` (pente selon l'avancée en mer), `BACKSHORE` (reprise du relief) dans `shore.rs` ; `INLETS` et `SHORE_CALM` dans `height.rs`.

## Limites

- Dans le jeu, seul le ruban (spec 020, `--world=open`) la lit.
- Antarctique noyé au sud de 80° S ; Caspienne traitée en mer ; la banquise est `Water::Sea` avec une altitude positive.
- Quelques sillons du relief suivent la grille de 48 m. Seuils non tenus : relevé de la spec 017.
