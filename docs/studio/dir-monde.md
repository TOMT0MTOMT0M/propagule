# Tableau de la direction Monde (`dir-monde`)

Périmètre d'écriture : `godot/landscape/**` (dont `cover.gd`), `godot/weather/**`, `godot/snow/**`, `godot/opening/**`, `godot/globe/**`, `godot/abyss/**`, `godot/props/**`, rendu de la cellule. Charte : [README.md](README.md). Historique : [archives/dir-monde-2212.md](archives/dir-monde-2212.md).

## Reprise à neuf (23/12, 6 h)

Correctifs, mesures et images : `out/essaim/dir-monde/` (hors git, **à ne pas effacer**).

**Fait et prouvé** (`VERIFY: PASS` sur `e1124f4`) : `bad8e79` sol dessiné en dernier (prépasse de 5,89 à 4,45 ms en « élevé ») ; `e1124f4` litière hors de la passe de mouvement (0,5 à 0,7 ms, mesuré en « ultra » seulement).

**Fait le 23/12 au matin** (barreaux 3 et 5 ; ronde PASS, parcours complet compris) : `66c5e0d` hexagones du sol, prépasse − 0,54 ms, cinq paires en « élevé » indiscernables (`hexagones/images/planche-*.png`), sans passage du `juge` puisque l'image ne change pas ; `e018438` matière `galets` sous le pas, branchée au son par `shore_stage.gd`, **pas écoutée en jeu** ; `1c0488a` solides du décor (décision 91), preuve de la classe et des lieux `low_streets` et `red_pit`, `shore-check` PASS (les dix lieux avant rebasage) ; `5268f90` erreur de `red_pit` corrigée ; chauffe du premier plouf (`warm_splash`) : 10 compilations au premier contact ramenées à 0.

**Effets d'objectif** (spec 016, décision 100, six commits, un par effet) : `juge` 8,5/10 à la seconde itération, ronde PASS sur `2811b3a`, zéro erreur en changeant de qualité, de taille de fenêtre et de caméra. Images : `objectif/lot2/iteration2/`, `objectif/lot2/planches/`. **Pas prouvé** : coût au calme (1,07 à 1,39 ms mesurés carte occupée, avant la seconde itération, budget 1,5), rendu en mouvement et mise au point qui glisse vers la chasseuse, « ultra », vol. Restes : la bête embusquée reste floue au-delà de 10 m (`_threat()` ne suit que `hunter`) ; antenne molle, demandée à `dir-creatures`.

**Nuit sous la pluie** (`docs/monde/etalonnage-de-l-image.md`) : sous ciel couvert la lune directe garde 45 % de sa force, sans reflet, ombre portée à 30 % ; les ronds de pluie s'éteignent avec le jour (`ring_light`). `juge` 7,5/10 à 0,22, seul point bloquant (rive du marais illisible) levé à 0,45 : 41,9 % de pixels noirs dans la zone, repère 45 %, sans nouveau jugement. Images : `nuit-pluie/planche.png`, `rive-marais.png`. Touche `godot/shore/day_light.gd` (lumière seulement). **Pas prouvé** : aube, gîte, autres lieux, passage de clair à couvert en mouvement. **Laissé** : écume et gerbes trop claires la nuit ; l'air ambiant de `day_light.gd` atteint sa force de nuit dès le début du crépuscule.

**Petits objets semés** (`docs/systemes/petits-objets-du-monde.md`) : pieds d'arbre, laisses de rive, gravats, pierres sèches, sur les dix lieux (178 à 397 objets), semis de 45 à 200 ms, plus long bloc 17 ms. `juge` 5,5 puis 7,5/10 ; les deux retraits qu'il demandait pour 8 sont faits (coussins fleuris, racine de `red_pit`), sans nouveau jugement. Images : `props/final-scenes.jpg`, `props/sec-*.jpg`. **Pas prouvé** : le coût par image de l'état final, la nuit, la pluie, la neige, les images de `iridescent_slick` et `two_water_lake`. À refaire avant de les semer : bois flotté, souche, nid, œufs, coussin fleuri ; le lichen fait fil de fer de près.

**Danger net** (chasseuse qui avertit ou charge, bête embusquée qui frappe) : flou de bougé éteint en 0,2 s, bête dans la zone nette. `juge` 8,5/10, `shore-check` PASS. Ronde PASS sur `febe358`, avec une vraie charge : sol, joueur et chasseuse nets (`objectif/lot3/charge/vraie-ronde.jpg`, haut avant, bas après, autre lieu). **Pas prouvé** : la bête embusquée en image. **Pour `dir-jeu`** : la chasseuse est dans le cadre à la charge de cette ronde, mais hors du cadre dans la course scriptée (22 à 30 m) ; la caméra ne la montre donc pas toujours. Ne pas renommer `_cast`, `_finished`, `now` ni `hunter` de `shore_stage.gd` sans adapter `_menace()` dans `landscape_proof.gd` : l'effet se couperait sans erreur.

**Pluie arrêtée au toit du gîte** (demande de `dir-jeu`) : ni goutte, ni rond, ni éclat, ni flocon dans 2 m autour de `den.place`, sous la hauteur de `Shelter.ROOF`. Images : `gite/shots/planche-low.png`, `two_water_lake-avant-apres.png`. Reste : le tronc couché dépasse ce disque, il peut pleuvoir au fond. Vu au passage : l'intérieur du tronc couché (`two_water_lake`) a des triangles manquants et un vert trop vif.

**Fait, non prouvé** : `6a3c5cd` teintes du sol cuites, **gain non mesuré** ; à retirer s'il ne gagne rien.

**Non branché** : `land.warm_splash(warmup)`, à appeler par `dir-jeu` dans `_step_warmup` ; la règle des collisions, demandée à `dir-jeu` (`landscape_stage.clear_of`). À savoir : le gîte de `chimneys` a changé de place (z = -66 à -50) avec les cercles resserrés ; construction de 31 à 35 ms sur deux lieux, cible 30, à remesurer au calme.

**En cours**

| Lot | Agent | Dossier |
|---|---|---|
| 6. Coût de la nuit en vrai jeu : mesure par passe au même cadre (`nuit-cout/calme.sh`, attend une carte libre), puis un lot | moi | `out/essaim/dir-monde/nuit-cout/` |

**Reste à faire, dans l'ordre**
7. Vent de l'herbe lointaine (`herbe/B-vent-wx-time.patch`, à brancher dans `cover.gd`, qui est maintenant ici ; mode d'emploi dans l'archive, chercher `wx_time`) ; nuit lisible.
8. Le reste : `reste-a-faire.md`, section `dir-monde`.

## Demandes reçues, ouvertes

| De | Quoi |
|---|---|
| `dir-jeu` | `Shelter.build` fige 504 ms. Essayé le 23/12, non commité : la pose étalée s'allonge (jusqu'à 5,7 s) et une image de 0,8 à 1,2 s la suit dans tous les cas, cause non trouvée. Correctif et reprise : `out/essaim/dir-monde/gite/` |
| `dir-jeu` | La Donne : places candidates (`candidates(genre) -> PackedInt32Array`, décimètres), météo dirigée, mise en scène des événements (spec 012) |
| `dir-son` | `godot/props/a_refaire/pelote_rejection.gd` est à toi (`godot/props/` est ton périmètre). Refaite deux fois, plus d'animal mort, mais le `juge` dit encore « refaire » (matière, os, cassure) : défauts et remèdes dans `godot/props/README.md`. Ne pas la semer en l'état ; faible priorité |
| `dir-technique` | Pour information : `43564aa` garde sur disque le terrain et les niveaux de détail des rochers (`landscape/bake_cache.gd`, appelé par `ground.gd` et `remains.gd`). Un calcul de terrain changé dans `glsl_terrain.gd` refait la carte tout seul ; un changement ailleurs demande d'augmenter `VERSION`. `--cache-check` compare octet à octet |

## Leçons gardées

Mesurer par passe avant de coder. Comparer des variantes alternées dans une même fenêtre. `juge` séparé. Noter le réglage vidéo sur chaque capture : les paires de l'objectif avaient été prises en « ultra » au lieu d'« élevé ».
