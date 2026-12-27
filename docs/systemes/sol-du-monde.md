# Le sol du monde ouvert

Le « ruban » : un sol nu et continu sur lequel on court sans arrêt ([spec 020](../specs/020-ruban.md), [ADR 0005](../adr/0005-monde-continu.md)). Lancé par `--world=open`. Sans l'argument, le jeu actuel ne change pas.

## Ce qu'il fait

- `core_sim::planet::height` donne la hauteur du sol en un point, en millimètres, à partir de la graine et de la position. Tout est en entiers, point par point : deux morceaux voisins ont le même bord, et l'est rejoint l'ouest, au bit près.
- La hauteur additionne un relief large (`Relief::altitude_mm`), un bruit amorti par la pente, des ravines qui suivent la pente, et la roche.
- Le relief large est la carte du monde de la [spec 017](../specs/017-monde-ouvert.md) (`WorldMap`, 1,6 s, calculée sur un des fils). `DraftRelief` ne sert plus qu'aux tests du détail.
- **Son** : `open_world._listen` demande la place deux fois par seconde (`WorldGround.heard`), suit le corps à chaque image et sonne chaque patte selon le sol ([monde-ouvert.md](../son/monde-ouvert.md)).
- La mer (`open_sea`) est un simple plan au niveau 0 qui suit le joueur ; le corps y patauge et y nage comme sur la rive. Pas encore de rivières : seules leurs vasques se voient (plus bas).
- On naît à La Mare de Fonte, là où la carte de la graine la place, sur la terre ferme et presque plate la plus proche (`home_mm`). Sauvegarde version 3, écrite toutes les 45 s et à la sortie : une place d'une carte plus ancienne est oubliée.
- `WorldGround` (`crates/godot_bridge/src/world_ground.rs`) sert les morceaux à Godot : une file à rangs, quatre fils au plus, arrêtés et attendus quand l'objet est libéré. Le contrat est dans la spec 020.
  - **Cartes des morceaux** : les tableaux de l'anneau moyen sont resservis d'un morceau à l'autre ; ceux de l'anneau fin sont neufs à chaque fois, car Godot les garde : les resservir ne rapportait rien et ralentissait ceux de l'anneau moyen.

- `godot/world/` l'affiche : `open_ground` (anneaux fin et moyen, trois finesses de maillage, collision en dalles de 48 m), `open_land` (le décor de la rive sans eau), `rebase` (origine décalée de 1 536 m), `ribbon_pilot` et `ribbon_walk` (preuves).
- **Arbres.** `open_woods` ([sur-le-ruban.md](../monde/arbres/sur-le-ruban.md)) montre le semis de chaque morceau moyen ([arbres-du-monde.md](arbres-du-monde.md)). `open_ground` les demande avec les hauteurs (`plant`, travail `plants`, posé juste avant `show`), les confie par `lay` et les retire par `drop` dès que le morceau est quitté. Le recentrage les décale dans la même image. `--no-woods` les coupe.
- **Sols.** `soil_maps` calcule au chargement les cartes des côtes (sable, galets, vase, sable noir), de l'herbe et du sol de chaque biome (terre, mousse, litière, chaume, pierres), à partir d'une seconde copie de la carte du monde (`PlanetMap`, rendue aussitôt) ; `is_whole` attend qu'elles soient là. Le pont est lu sur le fil principal, une couche par image ; le calcul, sa relecture et l'envoi des images se font dans un fil, attendu si le sol est détruit avant. `open_ground` les donne au shader avec la place de l'origine dans la carte (`world_at`, `open_home`), redite à chaque recentrage. `ground.soil.kind_at(point)` rend le type de sol. Détail et réglages : [textures-du-terrain.md](../monde/textures-du-terrain.md), « Sols du monde ouvert ».
- **Herbe.** `open_cover` pose l'herbe de la rive sur le sol qui défile ([herbe-tuiles.md](herbe-tuiles.md), « Dans le monde ouvert »). `open_ground.share(matière)` donne à toute matière qui lit les cartes du sol ce qui les situe ; `moved` annonce un recentrage dans l'image même.
- **Lacs.** Une nappe par lac de la carte (`open_lakes`, `open_lake.gdshader`), à une place fixe du monde.
  - Le pont la bâtit une seule fois, sur un fil à part, au pas de 6 m, sur les hauteurs vraies. Où est l'eau se décide en entiers dans `core_sim::planet::lakes`, la seule règle : les bois et les bêtes la lisent par `Lakes::level_mm(sol, x, y)` (niveau en mm, ou rien ; de l'eau là où le sol est plus bas). `crates/godot_bridge/src/lakes.rs` n'en fait que des triangles : `WorldGround.lakes` (liste), `request_lake`, `poll_lake`. Il lit la carte que `WorldGround` a déjà calculée. Une nappe est demandée à 3 km ; le chargement attend celles qui se voient.
  - Ordre des nappes (`pond.rs`) : celles que Godot demande d'abord, dans l'ordre reçu ; puis toutes les autres de la planète, préparées d'avance de la plus proche à la plus lointaine du joueur, ou de sa naissance avant lui, pour que ni les bois ni les bêtes n'attendent. Deux fils : l'un ne sert que les demandes, l'autre les sert aussi et prépare entre-temps. Une demande n'attend donc pas la préparation d'avance, mais elle attend si les deux fils bâtissent déjà. `poll_lake` rend la plus proche de celles qui sont prêtes. Le pont sait où est le joueur par `plant` (naissance), par la demande du morceau fin sous ses pieds (rang 0 ou 1), puis par `heard`.
  - Les sommets se préparent sur le fil : `poll_lake` ne fait que copier. Seuls ceux d'un triangle sont envoyés, plus deux aux coins de la grille : le moteur trie l'eau transparente par le milieu de la boîte des sommets, qui ne doit pas bouger.
  - Dans les cases du lac, elle est plate, au niveau exact de la carte. Le vrai sol passe souvent sous ce niveau bien au-delà (ravines, seuils : 33 des 36 lacs de la graine 1, jusqu'à 200 m) : l'eau n'y va que si elle peut y couler depuis le lac, et ce bras descend peu à peu jusqu'à passer sous le sol, en 192 m au plus.
  - Tout sommet du bord de la nappe est sous le sol : la rive est la rencontre des deux surfaces, sans marche ni bord suspendu. Deux lacs voisins se partagent le terrain à mi-chemin.
  - Le corps et la caméra lisent le même triangle que l'image (`open_lakes.level_at`), au niveau du lac ou de la mer, le plus haut des deux.
  - Reflets : ciel complet, et rives lues dans l'image (rien de ce qui sort du cadre), à pas de deux pixels, sans tirage : un tirage laissait une trame que l'accumulation de FSR 2 ne fond pas. Un rayon caché loin derrière un feuillage proche rend le ciel. Sous plus de 0,3 m d'eau, le shader ternit le fond en vase : le sol dessiné y reste une prairie. La nappe s'arrête où s'arrête le sol dessiné.
  - **Reflet des rives boisées** (26/12, spec 032, étape 2). Un rayon rasant entrait sous les cimes, y restait caché jusqu'au bout et finissait en ciel : des éclats clairs au pied des arbres. Le shader compte les mètres faits derrière le décor (`buried`), sous la hauteur d'un bois (12 à 28 m au-dessus de l'eau) et pas trop loin derrière ce qui le cache (0,3 à 0,6 fois la distance de l'œil à cet obstacle) ; le ciel cède d'autant à la teinte de l'entrée, assombrie. `SHADE_RUN` (8 m) règle la vitesse. **Piège** : sans cette seconde limite, un feuillage proche étale un voile vert sur l'eau. Restent faux : des trous blancs dans le reflet des bois proches, plus durs la nuit, et les bords en escalier des reflets, surtout la nuit (déjà là avant).
  - **Reflet d'un corps** (même lot). L'œil voit le dos, le reflet montre le ventre, que l'image n'a pas : le pas à pas étirait le bord bas en colonnes. Chaque corps se lit donc sur un panneau debout (`body_mirror`), et le pas à pas l'ignore. `open_lakes._mirror_bodies` prend ceux de `land.trail` (joueur et bêtes), quatre au plus, à moins de 60 m de l'œil et devant une nappe ; le panneau suit au mieux les os vus d'ici (`_stand_panel`). Il se calcule après la caméra, dans la même image : lu pour un autre œil, il penche à l'envers. Derrière le corps, un amorti (0,3) garde sa rotation à 2° par degré de caméra au plus. Il compte les deux bouts de chaque os, sinon une longue queue en sort et coule en colonnes. Limites : c'est l'image du dos, plus courte que le vrai reflet quand on suit le corps de près ; ce qui sort du cadre ou se cache derrière une rive n'y est pas ; vu de haut, il est presque noir, l'eau ne renvoyant alors que 3 à 8 % de la lumière. `--water-stir=off` rend le reflet d'avant (uniforme `drawn_whole`). À la nage, vu de juste derrière, deux petits traits noirs passent parfois sous le corps (sans doute les piquants de la tête, relus par le panneau). Une bête à longue queue au-dessus de l'eau n'a pas été refilmée depuis la prise en compte du bout des os.
  - Le corps y laisse une onde et un liseré (`drawn_body`, écrit par `open_lakes._tell_body`) : des ronds émis en chemin, qui se resserrent en sillage à la nage.
- **Marche.** Au sol, la règle de pente et d'élan ([pentes.md](pentes.md)) mène le corps : `open_world` appelle `CreatureBody.walk_on(WorldGround, origine)` à la naissance et après chaque recentrage. Sans cet appel (la rive, la chasseuse, le pilote `run`), rien ne change ; un test compare au bit près avec le code d'avant. À chaque pas, au plus 1/30 s, `Walker::advance_on` lit 25 hauteurs dans les morceaux fins que Godot affiche, à travers leurs bords, sur le même triangle que l'image et la collision ; là où un morceau manque, `height_mm`. `WorldGround.leave` rend un morceau quitté.
- `CreatureBody.advance` rend alors la vitesse vraie des pattes ; `CreatureBody.footing()` donne le reste (`sliding`, `wobble`, élan, pente). Commande lâchée, le corps court sur son élan ; Ctrl ou la gâchette gauche le freine.
- Le shader est celui du jeu : `open_shader` le réécrit au chargement pour que chaque motif se répète tous les 1 536 m. Une forme qu'il ne sait pas réécrire est signalée par `OPEN SHADER: …` : **à vérifier après chaque changement de `terrain_body.gdshaderinc`**.
- **Ce qui ne sert jamais ici sort du shader** (26/12, `open_shader.gd`). `SETTLED` change en constantes, dans le texte réécrit seulement, les réglages qu'aucun lieu du monde ouvert ne touche : sol lointain de la rive, teintes cuites, cendre, givre, bancs, autre litière ; le compilateur retire ce qui en dépend. Un lieu qui en voudrait un est signalé par `OPEN SHADER:` (`PLAIN`). Les réglages du joueur (`hex_tiling`, `ground_relief`, `rich_ground`, `trace_relief`) restent des uniformes. Pour défaire : retirer le nom de la liste. Aucun fichier de la rive n'est touché.
- **Deux variantes du sol, sèche et entière.** La sèche fige aussi `OPEN_DRY` (sol mouillé, pluie, flaques, neige) à zéro : c'est celle du jeu tant que le monde ouvert n'a pas de météo, et elle ne réagit à **aucun** temps. L'entière suit les `wx_*` comme la rive ; `--weather=pluie` (ou `neige`, `crue`) la prend d'office. **Pour brancher la météo** : fabriquer les deux dans `open_ground.gd` (`OpenShader.new().build(TERRAIN, PATCH, true)`, puis `false`), les faire dessiner toutes les deux **au chargement**, sinon la première pluie attend une compilation, et passer de l'une à l'autre par `near_material.shader` : les réglages posés sur la matière restent. Entière avant la première goutte ; sèche quand les cinq `wx_*` d'`OPEN_DRY` sont revenus à zéro. L'herbe, les arbres et les objets n'ont qu'une variante, qui suit toujours la météo.
- **Vasques.** L'eau douce qui reste dans le lit d'une rivière à sec. Où elle est, à quel niveau, et le creux dans le sol se décident dans `core_sim::planet::basins` ; ici, on la montre. Référence : [vasques.md](../references/vasques.md).
  - **Le chemin** (`crates/godot_bridge/src/pools.rs`) : le fil qui finit un morceau de sol en relit les vasques, déjà cherchées pour le creuser, sauf quelques-unes hors du morceau (un cercle autour du carré ; 1,1 à 1,5 ms par tronçon jamais lu). `poll` les donne avec un morceau moyen (`pools`, `pool_vertices`, `pool_indices`). `open_ground` les range dans la fiche du morceau, `open_lakes` les pose quand il est montré et les retire avec lui : un seul maillage par morceau moyen, neuf au plus, 24 sommets par vasque.
  - **La nappe** est un disque plat au niveau de l'eau, un demi-mètre plus large que l'eau la plus lointaine : c'est le sol creusé qui dessine le bord. Même matière que les lacs, donc mêmes reflets, même onde autour du corps, même fin de nappe au bord du sol dessiné.
  - **`open_lakes.level_at`** rend le plus haut du lac et de la vasque, sur toute la nappe, donc un demi-mètre au-delà de l'eau la plus lointaine : patauger, caméra, bêtes, manger et boire passent par là. Une vasque se cherche par cases de 16 m du monde, qu'un recentrage ne change pas.
  - **La terre mouillée** n'ajoute aucune lecture de carte. Le pont écrit dans la carte A un nombre négatif à la place de l'humidité (0 à 1 partout ailleurs) : de 0 à -1 la berge, jusqu'à 0,55 m au-dessus de l'eau, soit un mètre et demi du côté raide et trois du côté doux, de moins en moins mouillée, et jamais à plus de trois mètres du bord ; de -1 à -2 le fond. Le shader en tire la vase (`open_pool`, `open_drench`), le fond sombre (`open_bed`) et l'herbe s'efface (`open_dry_land`, dans `open_meadow`). `soil.gd` fait le même calcul : on y marche dans la boue. Qui lit `ground.sample(...).y` doit s'attendre à un nombre négatif.
    - L'herbe lit ce nombre comme de l'eau : `open_moist` pour sa teinte (plus verte vers l'eau), zéro pour sa taille (`grass.gdshader`, `vigor`), sinon elle cacherait la nappe en prairie. Un nombre positif donne le même résultat qu'avant.
    - La vase (`open_mud` dans `terrain_body.gdshaderinc`, `open_clods`, `open_mire`) est d'un brun terne, presque noir au ras de l'eau et plus clair vers l'herbe, en petites mottes franches, avec un reflet du ciel faible : elle ne se confond plus avec l'eau. Elle garde le grain clair et sombre du sol dessous ; ses rides ne s'effacent que de loin (2,5 à 8 m), où elles passaient pour des vaguelettes. La terre du pays ne la teinte que d'un quart : plus, l'image la rend rouille. Rien de cela dans le sable (part de sable du pays, `CLOAK`).
  - **Réglages** : `SOAK`, `SOAK_REACH`, `UNDER`, `DEEP` dans `pools.rs` ; le bord ondulant dans `open_pool` ; nombre, arc et espèces dans `banks.rs`, portée, verts et paquets (`PACKS`) dans `open_banks.gd` ; teinte et mottes de la vase dans `open_mire` et `open_clods`.
  - **Ce qui pousse au bord** (`crates/godot_bridge/src/banks.rs`, `open_banks.gd`), pour que le vert se voie de cent mètres avant l'eau. Le fil relit le contour sur le sol creusé, dans 48 directions, et plante en face de la berge douce que donne la règle (`Basin::bank`) : trois ou quatre paquets inégaux sur un tiers à la moitié du tour ; le côté doux reste ouvert pour boire. Joncs au ras de l'eau (16 cm d'eau au plus), touffes plus basses jusqu'à 3 m, un ou deux arbustes derrière. Selon le biome (`growth`) : 130 touffes au plus et deux arbustes en désert, savane, littoral et pays volcanique, 100 en maquis, 70 sans arbuste en toundra, 30 sans arbuste en prairie, marais et forêt, rien sur la glace. Tirage : la place de la vasque et la graine.
    - Les touffes ont la matière de l'herbe (`open_cover._grass`) et une `MultiMesh` par vasque, enfant de la nappe ; plus rien au-delà de 170 m. Leur premier nombre de tirage est zéro : l'herbe pousse là quoi que dise la carte. `--no-grass` les coupe.
    - En pays vert (sécheresse de l'herbe sous `GREEN` : forêts, prairie, marais), `open_banks._rushes` ajoute deux ou trois paquets serrés de joncs hauts, 24, 13 et 7 au plus, autour des plus hautes touffes du pont, d'un vert plus sombre. Le pied est jugé sur `height_mm`, le tirage vient de la place : les mêmes à chaque passage.
    - Les arbustes s'ajoutent au semis du morceau (`plants`) : `open_woods` les dessine de près et de loin comme les siens. Aucun tronc, donc aucun obstacle. `--no-woods` les coupe.
  - **Limites** : pas de trace d'un ancien niveau. Au-delà du sol fin, la bande mouillée est au pas de 1,5 m.
  - **Pour défaire** : pour la végétation seule, ne plus appeler `banks::grow` ; pour tout, ni `pools::soak` ni `Sheets::new` dans `world_ground.rs` ; sans la clé `pools`, Godot ne pose rien et les shaders ne voient plus de nombre négatif.
- **Nuages à l'ombre** (26/12, `surface_light.gdshaderinc`, `leaf_light.gdshaderinc`) : là où une ombre portée est pleine, l'ombre du nuage (trois bruits) n'est plus calculée ; la lumière y est nulle dans les deux cas. Sol et herbe du monde ouvert seulement (`OPEN_WORLD`) : ni la rive, ni les arbres, dont le shader (`forest_skins.gd`) ne pose pas ce mot. Pour défaire : retirer la condition sur `ATTENUATION`.
- **Ce que la prépasse calcule** (26/12, lu dans le code, pas mesuré). Elle rend profondeur, normale et rugosité avec le même `fragment()`. N'y servent à rien, et un compilateur peut les retirer seul : les teintes (`tone_zones`, plaques roussies, `open_dye` et ses moyennes, touffes de mousse, pré au loin), l'occlusion, l'ombre portée dans une empreinte (`trace_shade`), la patine des roches. **Restent, parce que la normale ou la rugosité en dépendent** : toutes les lectures des matières (la hauteur, dans l'alpha de la couleur, départage les prises), la recherche du relief, l'herbe et le couvert (ils pèsent sur la mousse), les poids du pays et de la rive, le choix des couches, les taches de `dice` et les coulures (rugosité), le bloc des empreintes. Rien d'inutile n'y a été trouvé qu'un shader puisse sauter : il ne sait pas dans quelle passe il est. Donc `open_burnt`, `open_dye` et les nuages à l'ombre n'allègent que la passe opaque ; le couvert lu une fois et les blocs éteints, les deux.

## Lancer et vérifier

| Besoin | Commande |
|---|---|
| Se promener | `godot --path godot -- --world=open` (`--no-woods` : sans arbres) |
| Hauteurs : carte, collision et Rust en 10 000 points | ajouter `--ribbon=check` |
| Images en marche et autour d'un recentrage | `--ribbon=shots --ribbon-out=<dossier>` |
| Course droite, durée de chaque image, trous | `--ribbon=run --ribbon-length=<mètres> --ribbon-out=<dossier>` |
| Règle de pente : plat, descente, versant, glissade, ressaut (une minute et demie, recherche des lieux comprise) | `--ribbon=walk [--ribbon-trials=wall,…] [--ribbon-pictures] --ribbon-out=<dossier>` |
| Lacs : de la rive au large, à la nage, puis vues à ras de l'eau, d'une hauteur et autour d'un recentrage | `--ribbon=lake [--lake=<numéro>] [--ribbon-heading=<°>] --ribbon-out=<dossier>` |
| Lacs : des vues choisies | la même, avec `--lake-eye=<x>,<y>,<haut>,<cap>,<plongée>[/…]` ; `--lake-turn` : dix images de suite par vue, l'œil qui tourne. Avec `--fixed-fps 60` avant `--`, deux lancements rendent les mêmes instants |
| Lacs : les 36 nappes de la graine 1, plates et sans bord suspendu | `cargo test --release -p godot_bridge lakes -- --include-ignored` (3 min) |
| Type de sol : le shader et `soil.gd` donnent les mêmes poids | `godot --path godot --resolution 200x120 --script res://world/soil_proof.gd` |
| Tests | `cargo test -p core_sim planet` |
| Images ombrées du relief, sans Godot | `cargo run --release -p core_sim --example ground_view` |

Géométrie (trous, raccords, écart image/collision/calcul, recentrage, couture) : en accéléré, `--ribbon-speed=<m/s>`, quelques secondes, à chaque essai ; le verdict dit `geometry` et ne juge rien d'autre.
Fluidité et retards : à vitesse réelle seulement (6,6 puis 20 m/s), une course de 4 000 m sur la version finale, seule sur la machine.

De quoi est faite chaque image : ajouter `--ribbon-passes` (fichier `<csv>.passes.jsonl`, une ligne par image). Le détail par passe du moteur exige un débogueur branché : `python scripts/debug-sink.py 6017` puis `--remote-debug tcp://127.0.0.1:6017` avant le `--`. `--ribbon-cut=sdfgi|shadow|body|relief|hex|rich` éteint un suspect. `--ribbon=still` : la même vue à temps figé, sol dans la passe des objets immobiles puis dans celle des objets qui bougent.

Aucun lieu d'essai n'est écrit : le pont les cherche sur la carte de la graine, autour des dix naissances. `WorldGround.dry_line(mètres)` rend la plus longue droite à sec (plus de 2 m au-dessus de la mer, 4 000 m au plus) ; `slope_places` rend le versant, la descente, le plat et le ressaut des épreuves de marche (une dizaine de secondes). `--at=<x,y>` et `--ribbon-heading=<°>` imposent un lieu. Les mesures ci-dessous d'avant le 25/12 ont été prises sur l'ancienne carte.

Lignes droites des tests du détail (`DraftRelief`), graine 1, `y` = 16 128 000 mm, toujours à plus de 3 m au-dessus de la mer :
- A : `x` de 28 000 000 à 36 000 000, massif au nord vers `y` = 12 500 000 ;
- B : `x` de 60 512 000 à 68 512 000, par-dessus la couture est-ouest (64 512 000).

## Régler

Dans `planet/height.rs` : `SWELLS` (collines), `GRAINS` (grain fin), `CRAGS` (roche), `GULLIES`, `GULLY_WIDTH_PM` et `GULLY_DEPTH_PM` (ravines). Un test fige l'empreinte des hauteurs : la refaire après tout changement voulu.

Ce que le détail change à la côte de la région pilote, au pas de 12 m : 1,6 % des terres noyées, 0,4 % sorties de l'eau, 52 îles au lieu de 43. Rien n'est retouché.

## Mesuré

Machine chargée, en release, un fil, à confirmer au calme :
- morceau fin : 0,15 s en médiane, 0,48 s au pire en montagne (seuil 1 s) ; morceau moyen : 0,27 s ;
- `poll(1)` : 0,05 ms au pire, il ne recopie plus rien ; une copie de carte : 1,1 ms au pire ;
- nappes au lac boisé (`10443,14613`, graine 1), de la demande à la plus proche, sans affichage, la plus proche demandée d'abord, médiane de trois passages, ancien pont puis nouveau : 241 puis 12 ms quand on les demande une fois le sol fini, 407 puis 160 ms quand on les demande avec le sol (toutes celles en vue : 1 296 puis 328 ms) ;
- recopie d'une carte de l'anneau moyen (`map`, médiane, trois graines) : 1,0 à 1,4 ms avec l'ancienne étagère, 0,4 à 0,6 ms depuis qu'elle ne sert que lui ; anneau fin inchangé ;
- 10 000 points : 0,50 mm d'écart au plus entre la carte et `height_mm`, 0,51 mm avec le rayon physique.
- Course de 2 000 m à 6,6 puis 20 m/s (15 h 05, carte graphique à 98 %, d'autres jeux tournaient), un recentrage et le passage est-ouest : aucun trou, aucune dalle de collision manquante, aucun morceau proche en retard ; 91 images avec un morceau de l'anneau moyen en retard. Verdict du pilote : **FAIL** sur les images longues, 378 au-dessus de 33,3 ms sur 7 033, 116,6 au pire. À refaire au calme.
- Pose au pire : `poll` 4,2 ms, dalle 3,9 ms, affichage 3,8 ms, recentrage 6,7 ms. Le budget de 2 ms par image n'est pas tenu dans ces conditions.
- **Course de 4 000 m au calme (23/12, 15 h 45, seule sur la machine, 1080p, « ultra ») : PASS.** 14 034 images, médiane 15,96 ms, 99 % sous 23,24 ms, pire 28,26 ms, aucune au-dessus de 33,3 ms. Trois recentrages, couture est-ouest passée, aucun trou, aucune dalle manquante, aucun morceau proche en retard. Pose au pire : `poll` 3,2 ms, carte 1,0, dalle 1,7, affichage 1,4, recentrage 4,0 (avant l'allègement ci-dessous).
- **Pose allégée (23/12, au calme, « ultra »)** : le pont tient le morceau fini et rend un tableau à la fois (`heights`, `map`), chacun posé à son image ; la mémoire des morceaux quittés part tableau par tableau. Course de 1 600 m : aucune image au-dessus de 2 ms de pose, 1,70 au pire (avant : 110 sur 14 034, 5,51 au pire) ; recentrage 1,9 ms, seul dans son image. Course de 4 000 m juste avant le dernier correctif (mémoire des morceaux quittés) : PASS, une image de pose à 5,33 ms, cause corrigée depuis.
- **Vraie carte, course de 4 000 m le long de la côte (23/12, 16 h 30, seule sur la machine, 1080p)** : « élevé » PASS, médiane 15,42 ms, pire 31,95, pose 1,74 ms au pire ; « ultra » FAIL de peu, 7 images sur 12 849 entre 33,4 et 34,5 ms, sans lien avec la pose. Aucun trou, aucun morceau proche en retard, 0,50 mm d'écart au calcul. Un morceau fin attend 0,5 s en médiane, 1 s au pire (0,2 sur l'ancien relief).
- Marge de vitesse, « élevé », un passage de 15 à 25 s par vitesse : à 30, 45, 60, 90 et 130 m/s, aucun morceau proche en retard. À 200 m/s (« ultra »), 388 images sur 786 avec un retard, toujours aucun trou là où le sol est arrivé.
- Images juste avant et juste après un recentrage : écart au sol 1,92 (sur 255), contre 1,96 entre deux images sans recentrage.
- **À-coups trouvés et corrigés (23/12, 17 h, 1080p)** : `_choose` réécrivait `cast_shadow` sur les dalles de près tous les mètres, à valeur égale. Pour le moteur, une propriété réécrite vaut un déplacement : une image sur deux environ, tout le sol passait dans la passe des objets qui bougent, et 2 à 3 % des images le dessinaient **dans les deux passes** (+7 ms en moyenne, jusqu'à 10). Règle : n'écrire une propriété de rendu que si elle change. Ce n'était pas SDFGI.
- Portion de 600 m à 20 m/s dès 1 000 m : images au-delà de 25 ms de carte, « ultra » 33 → 6, « élevé » 18 → 0 ; 99e centile 27,95 → 24,06 ms et 26,07 → 21,85 ; médiane inchangée (18,9 → 19,1 et 17,3 → 17,2). Même vue figée, « ultra » : écart 0,72, 1,27 et 0,99 sur 255 entre les deux passes, contre 0,73, 0,90 et 1,04 entre deux témoins.
- **Course de 4 000 m après correction, « ultra » : PASS**, moyenne 17,44 ms, médiane 17,05, 99 % 22,82, pire 32,27 ; 5 images au-dessus de 25 ms (195 avant). **« élevé » : PASS**, moyenne 15,70, médiane 15,29, 99 % 21,08, pire 31,86. Une compilation Rust d'une autre session tournait pendant une partie de ces courses.
- **Même course sur la nouvelle côte et avec la règle de pente dans le pont (`cecc19f`, 23/12, 18 h), « ultra » : PASS**, médiane 17,65 ms, 99 % 22,90, pire 32,85 ; 3 images au-dessus de 25 ms, toutes juste après un recentrage. Pose au-dessus de 2 ms sur 13 images, 2,76 au pire (dalle de collision 2,2). Un `cargo` d'une autre session était ouvert.
- La pire image des deux courses suit un recentrage : le décor saute de 1 536 m et SDFGI refait tous ses volumes, environ +12 ms, une fois par recentrage.

**Règle de pente en jeu (23/12, carte du commit `0cd84c6`, graine 1, `--ribbon=walk` : PASS).** Corps de 7,1 m/s de pointe ; les lieux sont cherchés à chaque lancement (`slope_places.rs`), alors autour des deux naissances de la région pilote.

| Épreuve | Seuil | Mesuré |
|---|---|---|
| Plat, commande lâchée puis freinée | arrêt lâché en 25 m au plus, freiné en 0,7 fois moins | 7,8 m en 2,0 s ; 4,5 m en 1,3 s |
| Descente de 11° sur 63 m | 1,08 fois le plat | 8,35 m/s, 1,18 fois |
| Droit vers un versant de 44°, haut de 11,7 m | arrivée à 3 m/s, puis montée sous 0,3 m/s et un tiers du versant au plus | arrivée à 5,9 m/s, arrêt un peu avant le pied (sol de 37° au pire), puis 0,01 m/s |
| Posé au plus raide (51°), sans commande | 1,5 m de descente, 0,15 m de remontée | 2,0 m en 2,9 s, 1,1 m/s au plus ; s'arrête sur 39° |

- Coût : la règle et ses 25 lectures dans les morceaux ajoutent 1 à 4 µs par pas. Les mêmes hauteurs recalculées par `height_mm` : 41 µs au calme, 219 machine chargée.
- Pieds : aucun pied qui porte ne bouge ni ne quitte le sol, dans les quatre épreuves (0,00 m/s, moins d'un millimètre).
- Sol de la région à plus de 40° : 3,2 % ; le plus raide, 65°.

De quoi est faite une image (portion de 600 m, après correction, temps de carte en ms : médiane / 99e centile / moyenne du 1 % d'images le plus long) :

| Part | « élevé » | « ultra » |
|---|---|---|
| Sol, passe de couleur | 8,03 / 10,10 / 9,25 | 8,45 / 10,39 / 9,33 |
| Sol, prépasse (lecture de SDFGI comprise) | 3,50 / 4,32 / 3,77 | 3,62 / 4,44 / 3,78 |
| SDFGI, mise à jour | 0,15 / 3,95 / 3,67 | 0,18 / 4,38 / 3,54 |
| Ombres du soleil et de contact | 0,55 / 0,66 / 0,59 | 1,09 / 1,56 / 1,39 |
| Corps | 0,51 / 1,63 / 0,59 | 0,53 / 1,70 / 0,57 |
| Ciel et nuages | 0,20 / 0,24 / 0,19 | 0,20 / 0,24 / 0,19 |
| Mer (peu visible ici) | 0,02 / 0,08 / 0,02 | 0,02 / 0,09 / 0,02 |
| Post-traitement et reste | 2,88 / 4,38 / 3,89 | 3,47 / 6,75 / 6,21 |
| **Carte, total** | 16,71 / 21,30 / 21,95 | 18,59 / 23,57 / 25,02 |
| Processeur, hors attente de la carte | 2,04 / 3,31 / 2,22 | 2,00 / 3,40 / 2,27 |

Contre-épreuves en « ultra », un passage chacune, médiane de la carte (18,6 ms sans coupe) : sans SDFGI 16,6 (99e centile 24,1 → 20,1 ms) ; sans relief du sol 15,5 ; sans tuiles hexagonales 14,3. Ce sont des réglages visibles : à ne pas éteindre, mais c'est là que le shader du sol coûte.

Ce qu'il reste sous 33,3 ms pour les arbres, l'herbe et la faune (courses de 4 000 m, en ms) :

| | « élevé » médiane | 99e centile | pire | « ultra » médiane | 99e centile | pire |
|---|---|---|---|---|---|---|
| Carte graphique | 18,5 | 12,7 | 1,9 | 16,7 | 11,0 | 1,5 |
| Processeur, hors attente | 31,4 | 29,1 | 26,7 | 31,1 | 29,1 | 27,9 |
| Image entière | 18,0 | 12,2 | 1,4 | 16,3 | 10,5 | 1,0 |

## Limites

- En glissade, le corps descend à petits pas, une patte en l'air à la fois : le squelette ne connaît pas la glissade, rien ne dérape à l'image. `footing()` donne `sliding` et `slide` à qui l'animera.
- Un versant de 44° bosselé retient un corps posé sur un ressaut (vu une fois à 43,7° sous lui, immobile) : l'appui compte la pente la plus douce des deux côtés. Versants lisses de plus de 45° pas essayés en jeu.
- Rien n'est essayé manette en main ; ni saut contre une paroi, ni chute en descente raide, ni marche dans l'eau avec la règle.
- Recentrage : SDFGI repart de zéro dans une seule image (+12 ms). Le moteur ne permet ni de le décaler ni de l'étaler ; avec un décor plus lourd, cette image passera au-dessus de 33,3 ms.
- Par salves d'une demi-seconde, FSR 2 et la profondeur de champ coûtent jusqu'à quatre fois plus (+4 ms), à des endroits différents d'une course à l'autre. Cause non trouvée.

- Aspect vu par le `juge` sur la vraie carte : 4,5/10, relief jugé moins bon que l'actuel (détail dans `docs/studio/dir-technique.md`). Faibles : plaine trop uniforme, vert du sol trop vif, horizon vide (pas d'anneau lointain) ; au massif, vu en images ombrées seulement, ravines « en plume » et plateaux trop lisses.
- Le squelette du corps se calcule en GDScript : `BodyRig` ne sait pas changer d'origine, il faudrait un `BodyRig.shift`.
- Lieu fixé à `low_streets` ; ronds de pluie et croûte de sel ne sont pas périodiques.
- Beaucoup de fuites à la fermeture (1 560 objets), pas cherchées.
- Sols : seules les côtes ont le leur ; l'intérieur attend l'étape 2. La carte du monde, elle, ne se calcule qu'une fois par graine : `WorldGround` et `PlanetMap` tiennent la même (`one_world.rs`). La dernière demandée reste en mémoire même quand plus personne ne la tient (65 Mo) : le globe la rend avant la cellule, et le monde ouvert la refaisait en entier, 8 à 17 s selon la charge de la machine. Une autre graine la remplace. Elle ne survit pas au jeu : « Continuer » après une fermeture la recalcule.
- Lacs : la rive n'a pas de matière à elle (les sols de côte ne connaissent que la mer), ni bande mouillée ; pas de végétation d'eau ni de gel. Un nuage reflété peut avoir un bord vertical net : c'est celui du nuage, que l'on retrouve dans le ciel en levant l'œil d'autant (`--lake-eye=27976,8300,80,90,-15/27976,8300,80,90,25`, lac 0), pas un défaut de l'eau. Un rayon caché longtemps par un feuillage proche rend sa teinte, même là où il irait au ciel. Un bras qui sort d'un lac descend sans courant ni écume.
- Mer sans vagues, limitée au sol dessiné (1 536 m) ; elle ne reflète ni nuages ni rives.
- Humidité, roche, occlusion et taches reprennent les formules de `glsl_terrain.gd` ; leurs valeurs n'ont pas été comparées à celles du jeu actuel.
- Arbres : rien au-delà de l'anneau moyen ; pas de collision ; sol sans racines ni herbe sous le couvert. Détail : [sur-le-ruban.md](../monde/arbres/sur-le-ruban.md). Les tableaux de coût ci-dessus datent d'avant les arbres.
- Pas prouvé : absence d'éclair sur un film.

Empreintes, sols marquables et glissades : [empreintes.md](empreintes.md).
