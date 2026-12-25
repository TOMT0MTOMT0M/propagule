# Carte du monde

`crates/core_sim/src/planet/` (spec [017](../specs/017-monde-ouvert.md), lot 1). Une planète de type terrestre, condensée en 64 512 × 32 256 m, praticable à pied. **Chaque graine donne une autre planète** (décision 120) : aucune donnée de la vraie Terre n'y entre. Tout est en entiers : même graine, même planète, au bit près.

## Ce qu'elle fait

- **Continents** (`tectonics.rs`) : des noyaux soudés en un, deux ou trois blocs, plus des terres polaires et des éclats ; 10 à 15 plaques de tailles inégales les découpent, puis chacune glisse et tourne, d'un coup. En chaque case, on lit ce qui en résulte :
  - rien n'y est plus : une mer neuve, dorsale au milieu, dont les deux rives se répondent ;
  - un continent y passe sur un fond de mer : cordillère, fosse et volcans ; deux fonds de mer : arc d'îles ; deux continents : hautes crêtes au bord, plateau derrière ;
  - une vieille soudure : chaîne usée, coupée par les mers neuves. S'ajoutent un ou deux fossés à lacs allongés et 4 à 7 points chauds.
  - Le niveau de la mer donne la part de terre voulue, d'où les mers peu profondes sur les plateaux. Si plus d'un huitième des terres dépasse 1 000 m (altitude naturelle), les massifs sont rabotés, sauf leurs sommets.
- **Climat** (`climate.rs`), par des causes : latitude (ceintures ondulées), altitude, quatre vents qui portent l'humidité, façade ouest sèche et fraîche sous les tropiques, façade est à mousson, cœur sec et froid, forêt équatoriale qui garde sa pluie, pôle plus froid s'il est entouré de terres.
- **Tirage** (`map.rs`, `Planet::draw`) : une planète qui ne tient pas ses bornes (26 à 34 % de terres, une place pour chaque climat, liaisons courtes) est retirée avec une sous-graine, seize fois au plus, puis la moins mauvaise est gardée. `WorldMap::draws()` dit combien de tirages il a fallu. Avant de refuser, on essaie une planète un peu plus chaude, froide, humide ou sèche (`WARMER`, `WETTER`).
- **Liaisons** (`passages.rs`) : les terres de plus de 10 km² se rejoignent là où la mer est la plus étroite et la moins profonde, par un haut-fond semé d'îles, puis un îlot partout où la nage dépasserait 190 m.
- **Lieux** (`places.rs`) : `WorldMap::birthplaces()`. Une table, un lieu par ligne : température, eau, distance à la côte, volcan. Chacun prend la case qui s'en écarte le moins, à 3 km des autres au moins. Placement simple : l'étape 2 l'affine.
- **Volcans et deltas** : volcans derrière les fosses, le long des fossés et sur les points chauds ; deltas aux embouchures des plus grands cours d'eau, en pays bas.
- Elle rend l'altitude et le climat en un point, 32 provinces, et la carte entière en tableaux. Noms et unités : spec 017, « Interface de la carte ».
- `height.rs` ajoute le détail fin par-dessus.
- **Relief** (`relief.rs`) : une poussée vers la hauteur visée, l'érosion des cours d'eau et un angle de talus par type de pays (plaine, colline, montagne) et par dureté de roche. Le calcul se fait sur une grille tordue puis redressée, et l'eau tire sa direction au hasard selon la pente : pas de sillon le long de la grille. Sommets de 470 à 715 m selon la graine, 73 à 87 % des terres sous 20°.
- **Chemins garantis** (`trails.rs`) : `WorldMap::trails()` rend les neuf liaisons entre les dix lieux, en cases. Le sol y est abaissé en vallon ou en col, et `height.rs` y éteint les ravines. Les lacs s'en écartent.
- **Parois** (`walls.rs`, règle 13 bis) : `WorldMap::walls()` rend le tracé, la hauteur et le type de chaque paroi ; `height/wall.rs` la dresse au mètre, point par point. `altitude_mm` ne les porte pas, le sol fini si.
  - Une paroi n'ajoute pas de hauteur : elle rassemble en un mur la descente que le versant fait sur 120 m de chaque côté. Sa hauteur vient donc du relief.
  - Profil : lèvre nette, roche à 71° en plus du versant, coupée d'un ou deux bancs, talus à 34° au pied. Le tracé ondule sur 100, 34 et 13 m.
  - **Escarpement** : au bord d'un banc de roche dure (`fields().hardness`) qui domine la roche tendre, sur un versant de moins de 26°. 8 à 30 m de haut, 240 à 800 m de long.
  - **Gorge** : sur les tronçons `fields().gorge` de quatre cases au moins, hors calotte. Rives relevées de 7 à 44 m, fond de 8 à 25 m de large, lit qui descend toujours ; aux deux bouts, les rives restent basses pour ne laisser aucun seuil.
  - Une brèche tous les 160 à 340 m, là où le versant est le plus doux, et partout où un cours d'eau coupe un escarpement.
  - Aucune paroi à moins de 100 m d'un chemin garanti, 400 m d'un lieu de naissance, 240 m de l'eau (escarpements).
  - Relevé sur dix graines : 203 à 282 escarpements, 60 à 100 gorges, 49 à 70 km de parois par monde.
- **Côte** (`shore.rs`) : ligne zéro d'un champ lisse tiré des continents et d'un bruit propre à la graine, fort ici, faible là. De part et d'autre, une plage de 2 à 5°, plus raide aux caps (10° environ), jusqu'à −3 m. Aucune falaise encore.
- Près du niveau 0, `height.rs` découpe la côte par petites avancées et éteint le détail : ni flaque ni îlot parasite.
- Marche : `walk_from(départ, pente)` donne les distances à pied là où la pente du terrain foulé reste sous 20° (`EASY_CLIMB`) ou 30° (`HARD_CLIMB`), nage de 200 m au plus. Sur dix graines : lieux voisins joints sous 20° (décision 116), et chemins garantis relus sur le sol fini avec la règle de marche du jeu.

## La lancer

- Tests : `cargo test -p core_sim planet`. Dix graines : `cargo test --release -p core_sim --test planet -- --ignored`.
- Images et relevé : `cargo run --release -p core_sim --example planet_image -- <graine> <dossier>` (fichiers PPM, à convertir).
- Plaques et croûte dont une planète est née : `cargo run --release -p core_sim --example crust_view -- <dossier> <graine>…` (altitudes naturelles, plaques, marges).

## La régler

Tout changement de la carte monte `PLANET_VERSION` et change l'empreinte figée des tests.

Continents, dans `tectonics.rs` : `Nature::draw` (blocs, plaques, dérive, part de croûte et de terre), `PLATFORM` (plateau continental, plaines), `ARC` (cordillères et arcs), `HIGH_M` (part des massifs), `roughen` (détail des côtes). Climat, dans `climate.rs` : `WARMTH`, `RAIN_BELT`, `WEST_SHORE`, `EAST_SHORE`, `HEARTLAND`, `BELT_SWAY`. Bornes d'un tirage : `SHARES`, `LAND`, `CROSSING`, `CROSSINGS` dans `map.rs`. Lieux : `WISHES` dans `places.rs`.

Relief, dans `relief.rs` : `STREAM_POWER` (plus haut : vallées plus creusées, sommets plus bas), `SPRING` (débit où naît un ravin) et les trois `blend` de `wanted_height` (hauteur des crêtes, pente des versants). Chemins : `TRAIL_PM` et `SIDES_PM` dans `trails.rs`, `TRAIL_CALM` dans `height.rs`.

Parois : `LEDGES`, `SCARP_MM`, `SCARP_LONG`, `SCARP_LEAN`, `GORGE_MM`, `BREACHES` et les distances `FROM_…` dans `walls.rs` (combien, où, quelle taille) ; `WANDER`, `TALUS_PM`, `ROCK_PM`, `BENCH_MM` et `CALM` dans `height/wall.rs` (leur dessin). Si `WANDER` grandit, `WANDER_MM` doit rester au-dessus de la somme de ses portées.

Côte : `BAYS` (baies et caps), `BEACHES` (pente selon l'avancée en mer), `BACKSHORE` (reprise du relief) dans `shore.rs` ; `INLETS` et `SHORE_CALM` dans `height.rs`.

## Limites

- Dans le jeu, seul le ruban (spec 020, `--world=open`) la lit.
- Une mer fermée est `Water::Sea`, au niveau 0 ; la banquise est `Water::Sea` avec une altitude positive.
- Près d'un chemin garanti, la découpe fine de la côte s'efface.
- La dérive se fait en un pas : pas d'érosion ni de sédiments au fil du temps, et une plaque qui tourne garde sa forme.
- La glace de mer est surtout au sud : au nord, des plaques éparses.
- Les biomes se touchent en taches à bord net, sans mélange de l'un à l'autre ; la ceinture équatoriale se lit encore comme une bande.
- Les déserts prennent 10 à 21 % des terres selon la graine, 17 à 19 % souvent.
- `generate` : 8 à 17 s, machine partagée, 35 à 73 s très chargée, contre 5 s environ avant (décision 119). Un tirage refusé coûte 2 à 4 s ; les graines 1 à 10 en demandent un à cinq.
- Le globe du menu (`godot/globe`) montre encore la vraie Terre : il ne lit pas cette carte.
- Sur le sol fini, au pas de 3 m, 3,0 à 7,5 % des terres dépassent 40° et 2,5 à 5,9 % sont entre 38 et 45° (le plus sur la graine 2, la plus montagneuse). Presque tout vient des ravines des versants raides, déjà là avant les parois. La bande de 38 à 45° n'est évidée que sur les parois.
- Détour d'une paroi, cherché dans un carré de 480 m : trouvé 87 fois sur 100 ; dans 1 cas sur 100, la paroi seule le ferme dans ce carré. Le reste manque aussi sans paroi, à cause des ravines.
- Falaises littorales, mesas, cirques et auges : pas encore. Une paroi n'a ni surplomb ni blocs posés.
- Seuils non tenus : relevé de la spec 017.
