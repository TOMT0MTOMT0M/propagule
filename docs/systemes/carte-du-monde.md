# Carte du monde

`crates/core_sim/src/planet/` (spec [017](../specs/017-monde-ouvert.md), lot 1). Une planète de type terrestre, condensée en 64 512 × 32 256 m, praticable à pied. **Chaque graine donne une autre planète** (décision 120) : aucune donnée de la vraie Terre n'y entre. Tout est en entiers : même graine, même planète, au bit près.

## Ce qu'elle fait

- **Continents** (`tectonics.rs`) : des noyaux soudés en un, deux ou trois blocs, plus des terres polaires et des éclats ; 10 à 15 plaques de tailles inégales les découpent, puis chacune glisse et tourne, d'un coup. En chaque case, on lit ce qui en résulte :
  - rien n'y est plus : une mer neuve, dorsale au milieu, dont les deux rives se répondent ;
  - un continent y passe sur un fond de mer : cordillère, fosse et volcans ; deux fonds de mer : arc d'îles ; deux continents : hautes crêtes au bord, plateau derrière ;
  - une vieille soudure : chaîne usée, coupée par les mers neuves. S'ajoutent un ou deux fossés à lacs allongés et 4 à 7 points chauds.
  - Le niveau de la mer donne la part de terre voulue, d'où les mers peu profondes sur les plateaux. Si plus d'un huitième des terres dépasse 1 000 m (altitude naturelle), les massifs sont rabotés, sauf leurs sommets.
- **Climat** (`climate.rs`), par des causes : latitude (ceintures ondulées), altitude, quatre vents qui portent l'humidité, façade ouest sèche et fraîche sous les tropiques, façade est à mousson, cœur sec et froid, forêt équatoriale qui garde sa pluie, pôle plus froid s'il est entouré de terres.
- **Tirage** (`map.rs`, `Planet::draw`) : une planète qui ne tient pas ses bornes (26 à 34 % de terres, une place pour chaque climat, liaisons courtes) est retirée avec une sous-graine, seize fois au plus, puis vient la carte de secours. `WorldMap::draws()` dit combien de tirages il a fallu, `generate_told` pourquoi les autres ont été refusés. Avant de refuser, on essaie une planète un peu plus chaude, froide, humide ou sèche (`WARMER`, `WETTER`).
- **Liaisons** (`passages.rs`) : les terres de plus de 10 km² se rejoignent là où la mer est la plus étroite et la moins profonde. De chaque rive, un cap bruité qui s'amincit couvre 30 à 43 % du trajet ; le milieu est un haut-fond semé d'îles, puis un îlot partout où la nage dépasserait 190 m. Un détroit reste ouvert là où deux grandes terres se toucheraient (`keep_straits`).
- **Lieux** (`births.rs`) : `WorldMap::birthplaces()`. Une table, `RULES`, un lieu par ligne : température, eau, distance à la côte, biomes admis, exigences (glacier à 300 m, embouchure, delta, baie, pays bas, fond marin, collines, roche dure, creux, fossé…), puis le climat préféré.
  - On relève les cases qui tiennent **toutes** les exigences, on garde 40 places espacées par lieu, et on cherche dix places qui vont ensemble : 3 km au moins entre deux lieux, 5 km autour de `silent_ring`, trois lieux au plus dans un rayon de 6 km, deux terres séparées par la mer au moins.
  - La carte finie est relue avec les mêmes exigences. Un lieu trahi par le relief fini change de place, six fois au plus ; ensuite, ou s'il n'a aucune place, la planète est refusée. Elle l'est aussi si un biome manque à sa part des terres (3 à 25 %, 1 % au moins pour le volcan). Rien n'est ajouté au climat.
  - **Ce qui manque est posé** (`mend.rs`), sur une planète dont les terres, les liaisons et le climat tiennent déjà, là où la géologie l'admet. Aux Cheminées sans volcan : trois volcans d'arc au plus, à 8 à 40 cases d'une fosse, sur une côte froide au bord d'une eau de 40 m. Au lac nommé sans place : un fossé et ses volcans, au cœur calme d'un continent chaud et humide ; le climat est refait ensuite, car ses épaules sont plus fraîches. Moins de 1 % de pays volcanique : des volcans derrière les fosses, jusqu'à 1,4 %.
  - Le fond de la mer ne dépend pas du relief : il est connu avant (`Continents::bed`), et une planète sans eau profonde ou sans haut-fond au bon endroit est refusée tout de suite.
  - Le lac de `two_water_lake` est creusé dans un fossé, en arc, à côté du lieu ; il doit tenir l'eau sur neuf dixièmes de sa longueur, avec 8 m de fond au moins ; le pays autour est relevé à 17 m (`LAKE_SHOULDER`) pour cela. Le premier fossé d'une planète s'ouvre de préférence à moins de 15° de l'équateur.
  - **Carte de secours** (`WorldMap::rescue`), si les seize tirages sont refusés : la planète où il manque le moins de lieux. Seul le lieu sans place perd une exigence, la première dont l'abandon lui donne une place (`Lands::loosen`) ; les autres gardent leur règle. Les bornes de terre, de liaisons, de climat et de biomes n'y sont pas exigées ; `draws()` vaut alors 16.
  - **On naît devant son sujet** (`view.rs`). Chaque règle nomme le sien : mer (`low_streets`, `white_lagoon`, `iridescent_slick`), glacier (`meltwater_pool`, `brine`), versant (`red_pit`), volcan (`chimneys`), embouchure (`sunken_marsh`), lac (`two_water_lake`, `silent_ring`). Il est à quatre cases au plus. Le sol entre les deux est abaissé sous la ligne de vue (yeux à 1,5 m), sans ravine ni paroi, et la ligne est relue sur la carte finie : un lieu qui ne voit pas son sujet est trahi, comme pour une autre exigence. `WorldMap::outlooks()` rend, dans l'ordre de `birthplaces()`, le sujet, sa place et le **cap de départ** en degrés, de l'est vers le sud.
  - Autour des lieux qui demandent un pays bas (`low_streets`, `iridescent_slick`), le relief est abaissé en plaine sur huit cases (`sink`).
  - Le lac nommé avance un bras vers son lieu. L'Anneau Muet a son lac rond, creusé à 290 m de son centre, qui n'appartient à aucun fossé.
- **Cônes** (`cones.rs`) : chaque volcan porte un socle en pente douce, un cône de scories à 28° et un cratère de 9 m, posés sur le relief érodé, effacés à la rive. Le pays volcanique est leur empreinte : cendres au bord irrégulier et cinq coulées qui suivent la pente, pas un disque. Contre la mer ou de rayon inférieur à cinq cases, un cône ne se voit pas : les Cheminées n'y naissent pas.
- **Volcans et deltas** : volcans derrière les fosses, le long des fossés et sur les points chauds ; deltas aux embouchures des plus grands cours d'eau, en pays bas.
- Elle rend l'altitude et le climat en un point, 32 provinces, et la carte entière en tableaux. `Province::by_land` dit si l'on passe à pied chez la voisine de l'est, puis du sud : 30° au plus, nages de 200 m au plus, sans sortir des deux provinces, entre leurs plus grands morceaux de terre (l'est de la dernière colonne est la première ; au sud de la dernière rangée, faux). Noms et unités : spec 017, « Interface de la carte ».
- `height.rs` ajoute le détail fin par-dessus.
- **Relief** (`relief.rs`) : une poussée vers la hauteur visée, l'érosion des cours d'eau et un angle de talus par type de pays (plaine, colline, montagne) et par dureté de roche. Le calcul se fait sur une grille tordue puis redressée, et l'eau tire sa direction au hasard selon la pente : pas de sillon le long de la grille. Sommets de 460 à 750 m selon la graine, 73 à 87 % des terres sous 20°.
- **Chemins garantis** (`trails.rs`) : `WorldMap::trails()` rend les neuf liaisons entre les dix lieux, en cases. Le sol y est abaissé en vallon ou en col, et `height.rs` y éteint les ravines. Les lacs s'en écartent.
- **Parois** (`walls.rs`, règle 13 bis) : `WorldMap::walls()` rend le tracé, la hauteur et le type de chaque paroi ; `height/wall.rs` la dresse au mètre, point par point. `altitude_mm` ne les porte pas, le sol fini si.
  - Une paroi n'ajoute pas de hauteur : elle rassemble en un mur la descente que le versant fait sur 120 m de chaque côté. Sa hauteur vient donc du relief.
  - Profil : lèvre nette, roche à 71° en plus du versant, coupée d'un ou deux bancs, talus à 34° au pied. Le tracé ondule sur 100, 34 et 13 m.
  - **Escarpement** : au bord d'un banc de roche dure (`fields().hardness`) qui domine la roche tendre, sur un versant de moins de 26°. 8 à 30 m de haut, 240 à 800 m de long.
  - **Gorge** : sur les tronçons `fields().gorge` de quatre cases au moins, hors calotte. Rives relevées de 7 à 44 m, fond de 8 à 25 m de large, lit qui descend toujours ; aux deux bouts, les rives restent basses et le tracé ne s'arrête que là où le sol a rejoint le lit sur ses quatre derniers points (`sill`), pour ne laisser aucun seuil.
  - Une brèche tous les 160 à 340 m, là où le versant est le plus doux, et partout où un cours d'eau coupe un escarpement.
  - Aucune paroi à moins de 100 m d'un chemin garanti, 400 m d'un lieu de naissance, 240 m de l'eau (escarpements).
  - Relevé sur dix graines : 202 à 249 escarpements, 47 à 89 gorges, 48 à 66 km de parois par monde.
- **Côte** (`shore.rs`) : ligne zéro d'un champ lisse tiré des continents et d'un bruit propre à la graine, fort ici, faible là. De part et d'autre, une plage de 2 à 5°, plus raide aux caps (10° environ), jusqu'à −3 m. Aucune falaise encore.
- Près du niveau 0, `height.rs` découpe la côte par petites avancées et éteint le détail : ni flaque ni îlot parasite.
- Marche : `walk_from(départ, pente)` donne les distances à pied là où la pente du terrain foulé reste sous 20° (`EASY_CLIMB`) ou 30° (`HARD_CLIMB`), nage de 200 m au plus. Sur dix graines : lieux voisins joints sous 20° (décision 116), et chemins garantis relus sur le sol fini avec la règle de marche du jeu.

## La lancer

- Tests : `cargo test -p core_sim planet`. Dix graines : `cargo test --release -p core_sim --test planet -- --ignored`.
- Images et relevé : `cargo run --release -p core_sim --example planet_image -- <graine> <dossier>` (fichiers PPM, à convertir).
- Plaques et croûte dont une planète est née : `cargo run --release -p core_sim --example crust_view -- <dossier> <graine>…` (altitudes naturelles, plaques, marges).
- Ce qu'on voit en naissant : `cargo run --release -p core_sim --example outlooks -- <graine> <dossier>` (cap, sujet, sol fini autour de chaque lieu).
- Parts des biomes et longueur de leurs traversées : `cargo run --release -p core_sim --example biome_walks -- <graine>…`.
- Ce qui a fait refuser des planètes, tirage par tirage : `cargo run --release -p core_sim --example planet_draws -- <graine>…`.

## La régler

Tout changement de la carte monte `PLANET_VERSION` et change l'empreinte figée des tests.

Continents, dans `tectonics.rs` : `Nature::draw` (blocs, plaques, dérive, part de croûte et de terre), `PLATFORM` (plateau continental, plaines), `ARC` (cordillères et arcs), `HIGH_M` (part des massifs), `roughen` (détail des côtes). Climat, dans `climate.rs` : `WARMTH`, `RAIN_BELT`, `WEST_SHORE`, `EAST_SHORE`, `HEARTLAND`, `BELT_SWAY`. Bornes d'un tirage : `SHARES`, `LAND`, `CROSSING`, `CROSSINGS` dans `map.rs`. Lieux : `RULES`, `APART`, `ALONE` et `CLUSTER` dans `births.rs`. `CROSSING` compte les cases à passer d'île en île, caps non compris.

Vue de départ : `NEAR` (portée du sujet), `RISE_MM` et `CONE_MM` dans `births.rs` ; `SPARE_MM` et `SHORE_SPARE_MM` (profondeur du vallon dégagé) dans `view.rs`. Volcans : `CINDER_PM`, `APRON_PM`, `CRATER_MM` et `FLOWS` dans `cones.rs`. Biomes : seuils de `from_climate`, `SOIL_SWAY` (sols secs ou humides à l'échelle d'une vallée) et le marais (`soaked`) dans `biome.rs`.

Relief, dans `relief.rs` : `STREAM_POWER` (plus haut : vallées plus creusées, sommets plus bas), `SPRING` (débit où naît un ravin) et les trois `blend` de `wanted_height` (hauteur des crêtes, pente des versants). Chemins : `TRAIL_PM` et `SIDES_PM` dans `trails.rs`, `TRAIL_CALM` dans `height.rs`.

Parois : `LEDGES`, `SCARP_MM`, `SCARP_LONG`, `SCARP_LEAN`, `GORGE_MM`, `BREACHES` et les distances `FROM_…` dans `walls.rs` (combien, où, quelle taille) ; `WANDER`, `TALUS_PM`, `ROCK_PM`, `BENCH_MM` et `CALM` dans `height/wall.rs` (leur dessin). Si `WANDER` grandit, `WANDER_MM` doit rester au-dessus de la somme de ses portées.

Côte : `BAYS` (baies et caps), `BEACHES` (pente selon l'avancée en mer), `BACKSHORE` (reprise du relief) dans `shore.rs` ; `INLETS` et `SHORE_CALM` dans `height.rs`.

## Limites

- La Mare de Fonte est vers −6 °C, pas à 0 °C : le biome glace s'arrête à −10,7 °C, et le lieu doit être à 300 m d'un glacier.
- Aucune côte volcanique froide n'a de fond de 25 m à moins de 580 m : aux Cheminées, l'eau profonde (40 m) est à 1,2 km au plus.
- Dans le jeu, seul le ruban (spec 020, `--world=open`) la lit.
- Une mer fermée est `Water::Sea`, au niveau 0 ; la banquise est `Water::Sea` avec une altitude positive.
- Près d'un chemin garanti, la découpe fine de la côte s'efface.
- La dérive se fait en un pas : pas d'érosion ni de sédiments au fil du temps, et une plaque qui tourne garde sa forme.
- La glace de mer est surtout au sud : au nord, des plaques éparses.
- Les biomes se touchent en taches à bord net, sans mélange de l'un à l'autre ; la ceinture équatoriale se lit encore comme une bande.
- Les déserts prennent 10 à 21 % des terres selon la graine, 17 à 19 % souvent.
- `generate` : 11 à 71 s, machine partagée, contre 5 s environ avant (décision 119) : une planète refusée après son relief coûte plusieurs secondes.
- Tirages, graines 1 à 40 : un à six ; aucune carte de secours. En moyenne 1,3 refus par planète (0,9 sur les graines 1 à 10), contre 1,15 (0,6) avant que chaque lieu doive montrer son sujet. Avant que les volcans et les fossés manquants soient posés : un à quinze, six graines au-dessus de sept. Près d'un tirage sur deux est accepté ; ce qui refuse encore tient surtout aux liaisons trop longues et au climat, pas aux lieux.
- Un lieu voit son sujet au-dessus du sol nu : les arbres ne sont pas ouverts le long de la ligne. Seuls les 25 m autour de la naissance sont libres.
- Aucun cratère ne tient l'eau, et les coulées ne changent que le biome, pas le relief.
- Le globe du menu (`godot/globe`) montre encore la vraie Terre : il ne lit pas cette carte.
- Sur le sol fini, au pas de 3 m, 3,0 à 7,5 % des terres dépassent 40° et 2,5 à 5,9 % sont entre 38 et 45° (le plus sur la graine 2, la plus montagneuse). Presque tout vient des ravines des versants raides, déjà là avant les parois. La bande de 38 à 45° n'est évidée que sur les parois.
- Détour d'une paroi, cherché dans un carré de 480 m : trouvé 87 fois sur 100 ; dans 1 cas sur 100, la paroi seule le ferme dans ce carré. Le reste manque aussi sans paroi, à cause des ravines.
- Falaises littorales, mesas, cirques et auges : pas encore. Une paroi n'a ni surplomb ni blocs posés.
- Seuils non tenus : relevé de la spec 017.
