# Collisions du décor : enjamber, monter, être arrêté

Origine : essai de Tom du 22/12 au soir (« collisions sur tous les objets du décor : une règle procédurale selon l'espèce et sa taille »). Décision 91 (provisoire). Le monde (`dir-monde`) fournit les formes et les hauteurs ; le déplacement (`dir-jeu`, spec 014) s'en sert. Statut : les données du monde sont faites (`godot/landscape/obstacles.gd`, 23/12) et le déplacement de la rive applique la règle (`godot/shore/obstacle_rule.gd` et `obstacle_walk.gd`, 23/12). Les cercles (`blockers`) ne servent plus qu'à choisir des places et à loger la caméra (`clear_of`).

## Principe

Aucune liste « tel objet bloque, tel autre non ». Chaque objet solide du décor (pierre, bloc, souche, tronc, pan de ruine, gîte, relief) est décrit par une forme simple et une hauteur ; ce qu'il fait à une créature découle du rapport entre cette hauteur et la taille de la créature. La même pierre est un caillou pour un grand quadrupède et une falaise pour une bête de dix centimètres.

## Ce que le monde fournit

Pour chaque solide, une entrée :

- `at` : centre au sol (x, z) ;
- `half` : demi-axes de l'emprise au sol (ovale, tourné de `turn`) — un cercle pour une pierre, un ovale long pour un tronc couché ou un pan de mur ;
- `base` et `top` : altitude du pied et du sommet ;
- `flat` : part du dessus sur laquelle on peut se tenir (0 : pointe ou arête, 1 : dalle) ;
- `kind` : `&"pierre"`, `&"bois"`, `&"ruine"`, `&"gite"`, `&"relief"` (pour le son du pas et la trace, pas pour la règle).

Les entrées sont rangées par cases de 4 m ; `near(at, reach)` rend celles qui touchent un disque. Les brins, fougères, litière, galets de moins de 3 cm et tout ce qui plie ne sont pas des solides.

### L'appel

```gdscript
var solids: RefCounted = land._remains.obstacles
for solid in solids.near(at, reach):                      # Array[Solid], chacun une fois
	var h: float = solid.top - ground.height(at.x, at.y)  # hauteur à franchir
	var away: Vector2 = at - solids.closest(solid, at)    # écart au bord ; nul : on est dessus
```

| Membre | Rend |
|---|---|
| `near(at, reach)` | les solides dont l'emprise touche le disque (ovale tourné exact ; pour un gîte, la paroi seule) |
| `closest(solid, at)` | le point de l'emprise le plus proche ; `at` s'il est dedans. `at - closest` donne l'écart et la direction du glissement |
| `height_over(solid, at)` | altitude du dessus au-dessus de `at` : `top` sur la part plate, puis un dôme jusqu'à `base` au bord. Sert à poser un corps monté dessus ; au bord elle vaut `base`, donc la hauteur à franchir se lit sur `solid.top` |
| `Solid` | `id, at, half, turn, axis, base, top, flat, kind`, `reach` (plus grand demi-axe), `source` (identifiant du nœud) ; gîte : `hollow` (part vide au milieu), `open_at`, `open_half` |
| `revision` | compteur, monte à chaque ajout ou retrait |
| `add(at, half, turn, base, top, flat, kind, node, stops)` | un identifiant ; `node` lie le solide à son objet, `stops` ajoute aussi les cercles |
| `remove(id)`, `drop(node)`, `clear(at, reach)` | un solide, tous ceux d'un objet, tous ceux d'un disque |
| `find(id)`, `all()` | un solide ou `null`, tous |

`turn` est un cap dans le plan (x, z) : `half.x` suit `Vector2.from_angle(turn)` (l'opposé d'une rotation Godot autour de y). Un solide part avec son objet : `remains.clear`, `remains.claim` et `features.clear` appellent `drop(node)`. `clear(at, reach)` ne regarde que les solides, pas les objets : à réserver à qui retire lui-même le décor.

`blockers` (x, z, rayon) est le même tableau que `obstacles.circles` : un cercle de même aire pour un ovale presque rond, une file de cercles pour un ovale long. Il ne contient que ce qui arrêtait déjà (gros blocs, ruines, orgues, troncs noyés, souches, pieds de chevalement) ; seuls `clear_of` et la caméra le lisent encore.

### Comment chaque famille est mesurée

Les demandes s'empilent pendant la construction ; `flush()` les mesure ensemble sur tous les cœurs.

| Famille | Mesure |
|---|---|
| Pierres, glace, sel, roche vitrifiée | la boule aplatie de mêmes moments que le maillage, coupée par le sol en pente ; au-dessus de 0,35 m hors de terre, et pour les cristaux, les vrais sommets hors de terre |
| Dalles, pans de mur, socles | colonnes de 0,36 m sur le maillage posé ; seules comptent celles dont le dessous est à moins de 0,5 m du sol ; un ovale par mètre environ, qui recouvre son voisin |
| Orgues | un solide par colonne, à sa hauteur |
| Arbres, troncs noyés | le fût à 0,2 m du sol, d'après son rayon de construction ; jamais le houppier |
| Troncs et branches couchés, tuyaux, rails, traverses | une file d'ovales d'un mètre environ le long du tracé |
| Souches, genoux, mâts, chevalements | un pied rond ; un chevalement a quatre pieds et rien entre eux |
| Gîtes | un ovale creux ajusté sur la paroi à moins de 0,5 m du sol, ouvert là où il n'y a presque rien devant l'entrée ; pierres, fûts du dehors et éboulis à part |

### Contrôle

- `godot --headless --path godot --script res://landscape/obstacles_proof.gd` : la classe seule (recherche contre balayage exhaustif, retraits, gîte).
- `godot --path godot --resolution 480x270 --script res://landscape/obstacles_proof.gd -- --site=brine` : un lieu construit (chaque solide a son objet, hauteurs, écart aux vrais sommets, temps). `--shots=<dossier>` dessine les ovales sur les objets.

### Limites

- Pas dans la liste : pierres du lit (`river.gd`), radeaux de glace, liserés de sel, buissons, grosses racines hors de la paroi du gîte.
- Un dessous à plus de 0,5 m du sol laisse passer quelle que soit la taille de la bête : une très grande créature traverse une dalle en surplomb ou le haut d'un chevalement.
- Un gîte est un ovale : les coins d'une citerne ou d'un tronc couché dépassent de quelques décimètres, et le pied du remblai de la galerie aussi.
- Une pierre presque enfouie (moins de 10 cm dehors) peut avoir une emprise trop petite d'un cinquième ou plus.
- `den.gd` cherche la place du gîte avec les cercles : les resserrer l'a déplacé dans un lieu sur dix (`chimneys`, de z = -66 à z = -50), où 3 cm de pierre départageaient deux places. Le banc de neige sous le vent des obstacles (`snow.gd`) suit aussi les nouveaux cercles.

## La règle

Soit `h = top - sol au point d'approche` la hauteur à franchir, `H` la hauteur de hanche de la créature (`plan.hip_height`), `L` sa longueur de corps.

| Cas | Condition | Effet |
|---|---|---|
| **Ignoré** | `h < 0,15 H` | le pied se pose dessus, rien d'autre (la pose des pattes suit déjà le relief) |
| **Enjambé** | `0,15 H ≤ h < 0,6 H` et emprise dans le sens de la marche `< L` | on passe par-dessus sans ralentir ; le corps se soulève de `h/2` au passage |
| **Monté** | `0,6 H ≤ h < 1,5 H`, ou enjambable mais trop long, et `flat ≥ 0,3` | on grimpe dessus : vitesse × 0,5 pendant la montée, puis on marche sur le dessus (le sol devient `top`) |
| **Arrêté** | `h ≥ 1,5 H`, ou `flat < 0,3` au-delà de l'enjambable | on glisse le long de l'emprise (pas de mur sec : la vitesse perpendiculaire s'annule, la tangentielle reste) |

Compléments :

- **Saut** : un saut ajoute sa hauteur à `H` pour le test (on saute sur un bloc qu'on ne peut pas monter en marchant).
- **Capacités** : un grimpeur (griffes, ventouses : spec 005) monte jusqu'à `3 H` ; un volant en vol ignore tout ce qui est sous lui ; un nageur ignore ce qui est sous la surface et sous son tirant d'eau.
- **Faune** : même règle, mêmes entrées ; un chasseur ne traverse pas plus un bloc que le joueur.
- **Jamais sous le sol** : le sol d'une créature est le plus haut du terrain et des dessus « montés » ; il ne descend jamais sous le terrain.
- **Gîtes** : l'entrée est une ouverture dans l'emprise (un secteur d'angle), le reste arrête.

Les seuils (0,15 ; 0,6 ; 1,5 ; 3) sont des réglages de plaisir de jeu (décision 86), à ajuster à l'essai.

## Où vit la règle

La règle est une règle de jeu : sa version qui fait foi sera en Rust (`core_sim`, déplacement tranché par le serveur), avec les entrées envoyées une fois à la génération du lieu. Tant que le déplacement de la rive est côté Godot (`shore/`), `dir-jeu` l'applique là, avec la même table, pour l'essai de Tom.

## Le déplacement de la rive

- `obstacle_rule.gd` : fonctions pures. `case_of(high, across, flat, hip, length, leap, reach)` rend `IGNORED`, `STEPPED`, `CLIMBED` ou `STOPPED` ; `edge` rend la direction et la distance signée au bord d'un solide, gîte creux compris ; `matter` dit ce qu'on entend.
- `obstacle_walk.gd` (nœud `solids` de `shore_stage.gd`) : `guide(body, delta, seeks)` juste avant `body.advance`. Le pas est prévu, corrigé, puis le départ du corps est décalé pour que l'arrivée soit libre : la pose ne se voit jamais dans la pierre.

Le corps se mesure sur son plan (`body_plan.gd`) : hanche, longueur du museau à la croupe, demi-largeur. Trois disques l'arrêtent : le milieu, la croupe, et le museau si le solide monte jusqu'à lui, sinon le poitrail. Au gîte, les deux bouts se resserrent pour qu'un corps long puisse s'y tourner.

| Point | Ce qui se passe |
|---|---|
| Arrêté | petits pas d'une demi-largeur (rien ne se traverse au sprint), repoussés du contact le plus profond ; la vitesse retombe à ce qui longe la paroi ; de front ou au fond d'un coin, le corps s'arrête |
| Pris dedans | il ressort à 2,5 m/s ; au bout de 0,8 s, il est posé à la place libre la plus proche |
| Monté | allure × 0,5 tant que le poitrail touche et que le milieu n'est pas dessus |
| Dessus | les solides qu'un corps proche peut fouler reçoivent un corps statique (40 au plus, 1 neuf par image), que le rayon du sol et ceux des pattes touchent ; forme : les points de mesure du maillage (`obstacles._shapes`), sinon le dôme de `height_over` |
| Enjambé | mêmes surfaces : les pattes se posent sur le tronc et le corps se soulève avec elles |
| Cas acquis | un solide entamé garde son cas jusqu'à 1,25 fois sa limite : pas d'hésitation au bord |
| Chasseurs | ils longent ce qui les arrête, toujours du même côté pendant 2 s ; l'Affût, placé par la règle, est montré à côté de la pierre qu'elle traverse |
| Petites bêtes | même table à leur taille : promenade choisie libre, fuite déviée le long de l'obstacle |
| Caméra | `sight_floor` : ce que le corps domine n'arrête plus l'œil, la vue reste derrière un corps monté sur un bloc |
| Petits | posés à une place dégagée ; ils ne marchent pas |

La hauteur d'un saut est comptée au-dessus du sol connu ; en vol porté, à la nage et sous l'eau, tout solide dont le dessus est sous les pieds est ignoré.

Contrôle : `godot --headless --path godot --script res://shore/obstacle_walk_proof.gd` (la table et les bords) ; avec une petite fenêtre et `-- --shore [--site=] [--each=]`, le joueur est lancé contre les solides de la vraie rive ; `--shots=<dossier>` prend les images.

## Les troncs du monde ouvert

`godot/world/open_trunks.gd` hérite d'`obstacle_walk.gd` : même table, même glissement. Les bois tiennent des milliers d'arbres ; seuls les troncs à moins de 24 m du corps (`OpenWoods.obstacles`) sont rangés dans les solides du paysage, relus tous les 4 m ou chaque seconde, et vidés à chaque recentrage. La caméra lit la même liste (`clear_of`).

- **Emprise** : 1,35 fois le rayon à 1 m du sol, pour le pied évasé. Hauteur : 50 rayons, une estimation, car `obstacles` ne donne pas la vraie. Les arbustes n'arrêtent rien.
- **Freinage** : `CreatureBody.hold_back(allure)` retient l'élan et ne touche ni au souffle, ni à la place, ni au cap. Le freinage de la rive passe par `place_at`, qui remet le corps à neuf sous la règle de pente.
- **Naissance et voyage** : `free_place` cherche la place libre la plus proche, jusqu'à 10 m.
- **Pilotes** : les troncs n'arrêtent le corps que si le pilote le demande (`solid`) ; `run`, `walk` et `lake` mesurent le terrain seul.
- **Limites** : le feuillage n'arrête pas la caméra ; une bête peut encore entrer d'elle-même dans un tronc, mais une poussée ne l'y mène pas ([collisions-des-corps.md](collisions-des-corps.md)).

Contrôle (c'est lui qui prouve un lot, décision 291 ; celui de la rive, plus haut, ne sert plus qu'à la table) : `--world=open --seed=1 --ribbon=trunk [--at=<x>,<y>] [--ribbon-out=<dossier>]`, au lac des deux eaux : naissance libre, choc de front au sprint, choc de biais, œil jamais dans un tronc.

### Le bois couché du sous-bois

Les troncs couchés, les souches et les galettes de racines à moins de 24 m entrent dans la même table, à la même relecture que les arbres (31/12). Rien n'est décidé pour eux : la règle lit leur hauteur.

- **Mesure** : au chargement, `_outline` (`open_understory.gd`) lit une fois le maillage de chaque forme. Un tronc couché donne une file d'ovales, un tous les 0,7 m, chacun couvrant aussi ses deux voisins : avec moins, un corps qui longe le tronc se coince dans le creux entre deux ovales ; une souche, un ovale à la cheville (0,15 à 0,5 m) ; une galette, un ovale en travers du tronc qu'elle tient. Le bois fin (moignons de branches, racines) et les champignons n'arrêtent rien.
- **Pose** : le semis note pour chaque bois ce que cette mesure devient à sa place, sa taille et sa pente, avec le sol dessous (`Block.lumps`, `understory_sow.gd`). Ce qui est semé et dessiné ne change pas ; `big` ne sert plus qu'aux empreintes.
- **Dessus** : un tronc couché se monte comme sur la rive (`flat` 0,35). Une souche cassée en échardes et une galette ne portent personne (0) : on les enjambe, ou on les contourne. Le dessus d'une souche est la hauteur moyenne de sa cassure.
- **Dans la pente** : un tronc couché suit le sol, alors que le dessus d'un solide est de niveau. Lu ainsi, un tronc se lisait jusqu'à 0,36 m trop haut (mesuré sur une pente de 0,39), et arrêtait qui devait y monter. Son solide (`wood_solid.gd`) garde donc ce qu'il monte par mètre (`rise`) : la règle reçoit la hauteur de l'axe au plus près du corps (`_sort`, `_choose` dans `open_trunks.gd`), et les surfaces à fouler comme la levée du ventre suivent la pente. Les ovales gardent leur longueur et leur recouvrement ; ni la table ni la règle de la rive ne changent.
- **Gîte** : le semis ne le connaît pas. Un morceau de bois couché à moins de 2,8 m de son milieu, ou de 1,3 m de la ligne de 5 m devant son entrée, n'entre pas dans la table (`_is_home`) ; il reste dessiné, et se traverse.
- **Sous les pieds** : `follow` pose aussi les surfaces à fouler (`lay`), que rien n'appelait dans le monde ouvert : une patte qui tombe sur le tronc s'y pose, et le corps arrêté dessus est levé de sa hauteur. Ces surfaces ne sont que pour le joueur : `rest()`, à appeler juste après `player.advance`, les retire jusqu'à son pas suivant. Sinon, une petite bête qui traverse le tronc près de lui serait reposée d'un coup sur le dessus (`_surface` de `creature.gd`). Aucune couche de collision ne le permet : les rayons des corps les lisent toutes.
- **Le ventre** (`wood_bearer.gd`) : la pose tire la hauteur du bassin des pieds, et un corps qui enjambe un tronc a les siens au sol, de part et d'autre ; sans plus, son ventre passe dans le bois. Le dessous du tronc est donc comparé, du poitrail à la croupe, au bois franchi le long de la marche, et le bassin ne descend pas sous la hauteur qui l'en garde. Un corps enjambant monte aussi de la moitié du bois, tant que ses pattes tiennent le sol. La hauteur se compte du sol sous le bassin, qui n'est pas celui du milieu du corps dans une pente. La montée et la descente s'étalent sur 0,6 s de course, à `0,95 × √(g × hanche)` au plus : un petit corps monte plus vite pour sa taille. Moyen : une planchette de collision sous le bassin, entre les pattes, que lit la garde au sol de la pose (`clear_ground`, 0,1 hanche) ; elle n'existe qu'au passage d'un bois, le temps de la pose. Les pattes trop courtes quittent le sol d'elles-mêmes. Loin d'un bois, à la nage et en vol, elle est rangée : rien ne change. Retombé d'un saut, d'un vol ou sorti de l'eau sur un bois, le corps y est levé au même rythme, sans à-coup.
- **Morceaux** : un bois reste le même objet tant que son morceau de 48 m est là ; parti, il quitte la table à la relecture suivante (4 m ou 1 s). Au recentrage, tout est relu et reposé dans la même image.
- **Abri** : `shelters` ne lit que les arbres debout. Un bois couché n'abrite pas.
- **Caméra** : `clear_of` ne tient compte d'un solide sans cercle qu'au-dessus de 2 m (`POST`). Le bois couché reste dessous : l'œil passe au-dessus comme avant, sans sursaut. Seule une grosse souche y arrive (2,04 m mesurés au plus haut) : elle écarte alors l'œil comme un fût.

Contrôle : `godot --headless --path godot --script res://world/open_fallen_wood_proof.gd -- --part=table` rend `FALLEN WOOD: table PASS` ; puis `cross`, `slope` et `other` (plusieurs parties se séparent par une virgule ; chacune tient en moins de 170 s). Vrai relief, vrai semis, vrais corps ; les arbres et le type de sol sont d'essai.

| Partie | Ce qu'elle prouve | Mesuré |
|---|---|---|
| `table` | le dessus lu suit le dessus dessiné, tous les 0,35 m, à plat comme penché de 0,84 (la plus forte pente semée) ; 392 gîtes | 0,09 m d'écart au pire ; aucun gîte barré |
| `cross` | trois corps (hanche de 0,10, 0,26 et 0,95 m) de face et en biais, au pas, en croisière et au sprint, sur sol peu penché | le ventre entre de moins d'un dixième de hanche ; moins de 5 cm d'une image à l'autre |
| `slope` | les mêmes, à flanc, sur des troncs qui montent de 0,25 à 0,49 par mètre | jamais levés de plus que le bois et 0,15 hanche |
| `other` | l'arrêt à cheval, le saut, la sortie de l'eau et la fin d'un vol sur un tronc, la bête près du joueur, le chemin loin d'un bois, l'origine | 0,032 m par image au sortir de l'eau, autant que sans la levée |

Au-delà de 5 cm par image, la preuve refait le passage sans aucun bois : au sprint et dans la pente, la foulée seule y arrive (0,046 m), et le lot ne doit pas y ajouter 1 cm. `--cut=wood` ôte le bois et `--cut=lift` la seule levée : la preuve échoue. `--time` mesure le coût, `--prints` rend l'empreinte de chaque morceau semé.

Coût (machine partagée avec d'autres essais, `--time`) : une relecture en bois serré, 0,30 ms au milieu ; une image de course, 0,05 ms au milieu, 1,2 ms au pire (le meilleur de trois passages), quand tout se relit après un recentrage.

Limites :

- La moitié du bois que la règle donne à monter est bornée par ce que les pattes peuvent encore s'étendre. Pas encore vu à l'image.
- Arrêté à cheval sur un bois, le corps monte et descend encore lentement (jusqu'à 0,3 m pour une hanche de 0,95 m) quand ses pattes se replacent ; sans la levée aussi.
- Un corps qui finit son vol à 4 m/s a dépassé le tronc avant que son ventre se mesure : seule l'absence d'à-coup est prouvée là, le ventre l'est au saut et à la sortie de l'eau.
- L'œil d'un très petit corps (0,44 m du sol pour 380 g) peut entrer dans un gros tronc couché : la caméra ne le lit pas.
- Les bêtes des troupeaux traversent encore ces bois d'elles-mêmes. Une poussée, elle, ne les y mène pas, même s'ils sont assez bas pour être enjambés : `_wall_by` (`open_bodies.gd`) ne regarde pas la hauteur.
- Les surfaces à fouler ne portent que le joueur : `open_world.gd` et `open_night.gd` les retirent (`rest()`) dès qu'il a avancé, sinon une petite bête qui traverse un tronc près de lui est levée d'un coup sur le dessus (0,33 m mesuré). La preuve recopie cet ordre à la main : elle ne verrait pas ces deux appels disparaître. L'outil de film (`tools/film/faune_outils.gd`) ne les fait pas.
- Le gîte n'est connu qu'une fois la vie ouverte : à la toute première naissance, `free_place` sort encore le corps d'un bois couché. Le bois ignoré reste dessiné dans le gîte ; 11 gîtes sur 392 avaient une entrée barrée en hêtraie serrée, et 9 un corps sorti au réveil (les deux petits corps, essai à semis serré).
- Le dessus lu d'un tronc est celui de son axe au plus près du corps : un grand corps en biais dans la pente lit la hauteur de son milieu, pas celle de chaque patte.
- Les moignons de branches qui dépassent d'un tronc se traversent.
- Aucune galette n'est semée aujourd'hui (`PER_HA`) : la leur est prête, et prouvée sur une galette couchée par la preuve.

## Murs fantômes du gîte (`aa60b76`, 23/12)

Le paysage rangeait ses pierres comme obstacles **avant** que le gîte ne dégage sa place : les pierres retirées de l'image arrêtaient encore le joueur. Un solide part désormais avec son objet, et le déplacement ne lit plus aucune copie : ni case ni cercle à part. Les cercles que chaque gîte pose encore par `add_block` faisaient double emploi avec sa paroi mesurée, et arrêtaient à côté d'elle : ils ne servent plus qu'à `clear_of` (caméra, places), sauf si la paroi n'a pas pu être mesurée ; `drop_cleared()` en fait alors des solides.

Même commit : une chute comptée alors que le corps est passé sous le relief ne blesse plus (décision 94, provisoire). C'est un garde-fou ; la cause, un rayon du sol qui part trop bas, est demandée à `dir-creatures`.

## Ce qu'on ne fait pas

- Pas de maillage de collision par objet (trop cher, et inutile à cette échelle) ; pas de moteur physique pour le décor.
- Pas de collision pour la végétation souple.
