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
- **Limites** : le feuillage n'arrête pas la caméra ; au-delà de 20 à 24 m du joueur, une bête entre encore dans un tronc (voir « Les bêtes des troupeaux »).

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
- Une poussée ne mène pas une bête dans un bois, même assez bas pour qu'elle l'enjambe : `_wall_by` (`open_bodies.gd`) ne regarde pas la hauteur.
- Le poitrail du joueur entre dans un tronc plus bas que sa tête : `chest` (`_measure`, `obstacle_walk.gd`) s'arrête une demi-largeur de corps trop tôt. Mesuré sur une bête de 420 kg qui suivait le même calcul : 9,1 cm dans un tronc de 0,77 m, au pas ; 2,5 cm une fois corrigé pour les bêtes (`breast`, `_sort_for_beast`). Pas mesuré sur le joueur, ni corrigé pour lui (lot 048).
- Les surfaces à fouler ne portent que le joueur : `open_world.gd` et `open_night.gd` les retirent (`rest()`) dès qu'il a avancé, sinon une petite bête qui traverse un tronc près de lui est levée d'un coup sur le dessus (0,33 m mesuré). La preuve recopie cet ordre à la main : elle ne verrait pas ces deux appels disparaître. L'outil de film (`tools/film/faune_outils.gd`) ne les fait pas.
- Le gîte n'est connu qu'une fois la vie ouverte : à la toute première naissance, `free_place` sort encore le corps d'un bois couché. Le bois ignoré reste dessiné dans le gîte ; 11 gîtes sur 392 avaient une entrée barrée en hêtraie serrée, et 9 un corps sorti au réveil (les deux petits corps, essai à semis serré).
- Le dessus lu d'un tronc est celui de son axe au plus près du corps : un grand corps en biais dans la pente lit la hauteur de son milieu, pas celle de chaque patte.
- Les moignons de branches qui dépassent d'un tronc se traversent.
- Aucune galette n'est semée aujourd'hui (`PER_HA`) : la leur est prête, et prouvée sur une galette couchée par la preuve.

### Les bêtes des troupeaux (spec 048)

Près du joueur, une bête posée lit la même table que lui, à son propre gabarit (`walk_of` la mesure sur son corps) : arbres, troncs couchés, souches. La table tient les bois à 24 m de sa dernière lecture, que le joueur refait tous les 4 m : la portée autour de lui va donc de 20 à 24 m. `open_herds.gd` appelle `trunks.lead(body, delta)` juste avant `body.advance`.

- **Ce qui l'arrête** (`_sort_for_beast`) : tout bois plus haut que 0,6 fois sa hanche, griffes ou non. En dessous, elle l'enjambe, pattes dedans. Elle ne monte sur rien : les surfaces à fouler ne sont que pour le joueur, et monter sans elles serait passer au travers. Un bois qu'elle enjambe déjà le reste jusqu'à ce qu'elle en sorte, même si le sol baisse sous elle (le joueur, lui, garde un plafond de 1,25 fois la limite, `HOLD`).
- **Elle contourne** : `guide` est appelé avec `seeks`. De front, elle tourne, longe ce qui l'arrête, toujours du même côté pendant 2 s, puis reprend son cap. Ce côté est oublié quand elle choisit un bout de tronc : gardé, il l'aurait renvoyée vers le bout qu'elle quitte. Ce dernier point est lu dans le code : aucune preuve n'échoue sans lui, `shut` et `long` passent avec comme sans.
- **Un long tronc, lancée** (`_go_round`, `_plan`) : en fuite, en charge ou en chasse, elle cherche quatre fois par seconde un tronc de plus de 2 m en travers, à 1,3 s de course devant elle. Seul compte un bois qui l'arrêterait là où elle le toucherait ; un bout assez bas pour être enjambé ne se contourne pas. Elle vise le bout qui allonge le moins sa course, puis le coin derrière lui, et garde ce choix tant que son ordre ne fait pas demi-tour. Elle entame chaque coin 0,35 s de course d'avance (`SWING`) : à 0,15 s, la plus lourde (1 302 kg) dépassait le bout, freinait de 5 à 1,4 m/s et perdait 1,72 s. Elle ne regarde pas d'avance si ce bout est libre.
- **Seulement un tronc qui la sépare de sa proie** (`_bars`) : en charge et en chasse, `lead` reçoit la place de celui qu'elle regarde. Un tronc derrière lui ou sous lui ne se contourne pas, et elle abandonne son détour dès que la droite qui mène à lui est libre. En fuite, il n'y a pas de proie : tout long tronc compte. 
- **À l'arrêt, elle garde son cap** : il dit qui elle regarde, pas où elle va. Le contact la tient hors du bois, mais `lead` lui rend le cap de son ordre (`body.wish`) après `guide`. Avant `7fdcb3dc`, une territoriale arrêtée contre un tronc prenait le fil du bois au lieu de faire face au joueur.
- **Un bout bouché** (`GIVE_UP`, `AFRESH`) : retenue 0,7 s en tout contre un bois sans se rapprocher du coin visé, elle laisse ce bout pour le reste de sa course et vise aussitôt l'autre bout du même tronc (`_take_end`). Avant, elle attendait 2 s d'abord : son ordre, droit dans le tronc, et le glissement le long du bois se disputaient son cap, et la plus lourde restait 3,2 s dans l'angle d'un L alors que l'autre bout était libre. Les deux bouts laissés, elle ne prévoit plus rien pendant 2 s : son cap redevient celui de la règle des troupeaux, qui écarte une bête coincée (`shun`, `mind.rs`). Marge mince : dans le L, en tournant vers le bon bout, la plus légère (29 kg) est retenue 0,55 s pour 0,7 s permises ; la plus lourde, 0,17 s.
- **Toute la longueur du corps** (`_worst`, `_deepest`) : contre un fût rond, elle se mesure là où elle passe au plus près ; contre un bois long, en six places, puis au point de contact lui-même quand elle en est à moins de 20 cm. Devant un bois plus bas que sa tête, son poitrail compte en entier. Le balancement de la marche sort la peau du gabarit : on lui garde 6 % de sa demi-largeur en plus (`SWAY`, 2 cm pour la plus lourde), sans quoi elle entrait de 4 à 16 mm en longeant un tronc au pas. Avec les trois disques du joueur, un fût entrait de 13 cm entre deux d'entre eux. Le joueur les garde : rien ne change pour lui.
- **Serrée entre deux bois** (`_slide`, `WEDGED`) : chacun la repoussait dans l'autre, des secondes durant. Encore enfoncée de 2 cm après son pas, elle glisse à 2,5 m/s vers la place libre la plus proche, sans traverser l'un d'eux.
- **Ses petits pas** (bouchée, poussée) repartent de la place du moteur et non de celle du pont : `lead` les accorde, sinon ils annulaient la correction.
- **Apparaître** : `clear_place` cherche, à 6 m au plus, la place la plus proche où tout le corps est hors des arbres et des bois couchés, même bas. Il lit les bois eux-mêmes, pas la table du joueur, car une bête apparaît souvent loin de lui. Sans place, elle attend. Il sert à la pose et au retour d'une bête qui marchait sans être dessinée.
- **Une table qui se lit vite** : `_plan` ne lit que le disque de sa course, et le reste du tronc seulement s'il y en a un. `near` (`obstacles.gd`) rend chaque solide par la première de ses cases au lieu de chercher les doublons dans sa réponse : mêmes solides, même ordre, pour le joueur aussi (`same` compare 600 lectures à l'ancienne recherche).
- **Attendre** : sans place libre, elle n'en recherche pas avant 0,5 s (`CROWDED`) ; une recherche vaine essaie des centaines de places. Une seule recherche par image, toutes bêtes confondues (`_sought_at`, `open_herds.gd`) : avant, huit bêtes attendues ensemble cherchaient à la même image.
- **Cachée** : la bête que le joueur ne voit pas encore (duvet qui pousse, sol absent, place refusée) ne porte aucun coup, pas même à l'image où elle paraît. Refusée par le regard du joueur ou par un corps, elle reste où elle est. Refusée par un bois, elle avance pour se montrer plus loin, sauf si elle charge ou chasse : alors elle attend sur place. Avant `7fdcb3dc`, elle rejoignait le joueur et le frappait sans être vue.
- **Ne rien faire quand rien n'est près** (`_is_free`) : aucun solide à portée du pas, la règle entière est sautée ; elle n'aurait rien changé. Et une bête ne relit ses solides que près du bord de ce qu'elle a lu, ou quand un bois arrive ou part près d'elle (`_look_around`, `_change`). La partie `same` compare, image par image, à la règle entière sur des solides relus.
- **Lectures économisées** : sauter aussi la règle pour une bête à l'arrêt près d'un bois ne sert à rien, et a été retiré : son cap ne se fige jamais tout à fait (mesuré le 1/01 : 0 pas sur 20 607). Le reste des économies ne change que le nombre de lectures : les bois à portée triés une fois par image (`_beside`), la dernière mesure d'un glissement gardée (`_worst`), les tables d'un pas reprises au suivant.
- **Partir** : `forget` quand la bête s'en va.

Contrôle : `godot --headless --path godot --script res://world/open_herd_wood_proof.gd -- --unseen=all --part=line` (puis `long`, `apart`, `charge`, `shut`, `down`, `wake`, `herd`, `same`, `hidden`, `face`) rend `HERD WOOD: … PASS` ; `--cut=beasts` coupe la correction : `line`, `apart` et `charge` échouent ; `--cut=return` retient la bête séparée, `apart` échoue ; `--time` mesure le coût. Vraie faune, vraie règle des troupeaux ; bois d'essai.

| Partie | Ce qu'elle prouve | Sans la règle | Avec |
|---|---|---|---|
| `line` | la plus légère des espèces face à un petit joueur, puis la plus légère, la moyenne et la plus lourde face au joueur ordinaire, droit sur un tronc, une souche et un arbre qui les arrêtent et sur un tronc qu'elles enjambent, au pas et en fuite (32 passages) ; puis posées entre deux fûts plus serrés qu'elles | la peau du tronc entre de 0,38 à 0,65 m dans ce qui devait l'arrêter | 2,1 cm au plus ; de l'autre côté en moins de 8 s, jamais plus de 1,9 s sur place ; dégagées en 0,1 s |
| `wake` | 104 réveils en forêt, puis leurs 104 retours d'une marche sans être vue (88 avant : la preuve n'attendait pas la demi-seconde entre deux recherches d'une place) | 11 dans un solide ; 87 | 0 ; 0. Déplacées de 1,4 m au plus |
| `herd` | huit bêtes qui fuient, puis huit territoriales, menées par la règle, le joueur courant vers elles | jusqu'à 0,42 m dans un arbre | 0 m, 1,2 s au plus sur place |
| `long` | un tronc de 10 m entre une bête lancée et son but, de face et de biais, en fuite et en chasse, la plus légère et la plus lourde | sans la prévoyance : jusqu'à 5,3 s perdues en plus du détour, aucun changement de côté | 0 m dans le tronc ; 27 kg : 0,83 s au plus ; 1 302 kg : 1,35 s au plus, pour une limite de 1,5 s ; aucun changement de côté |
| `apart` | la plus légère et la plus lourde des craintives (une sociable irait voir le joueur, et le groupe se referait là), mises derrière ce tronc à 1,5 fois la distance où la règle rappelle une bête (3 demi-longueurs + 6 m, `mind.rs`) ; rentrée quand elle est sous cette distance et du bon côté du tronc | la plus légère entre de 0,22 m, la plus lourde de 0,75 m (`--cut=beasts`) | 29 et 1 302 kg, 0 m dans le tronc ; rentrées en 15,3 et 13,1 s, contre 9,5 et 7,4 s sans tronc : 5,7 s de plus (`f906c0ce`) |
| `charge` | des charges décidées par la règle, un arbre ou un tronc mis en travers : six de la plus lourde des espèces qui attaquent, quatre de la plus légère | toutes traversent : 0,77 à 0,78 m pour 1 156 kg, 0,46 à 0,54 m pour 111 kg | toutes touchent le bois : 0 m dedans et 0,7 s au plus sur place pour la plus lourde, 4 mm et 0,5 s pour la plus légère |
| `shut` | de vraies fuites, le joueur derrière ; un tronc de 10 m se couche devant elle, son bout le plus proche fermé par un arbre ou par un second tronc en L ; temps passé dans un rayon de 1,5 m, 3 s au plus | sans le détour d'avance : arbre 1,3 et 2,4 s, L 4,9 et 5,4 s (29 kg, 1 302 kg) | arbre 1,9 et 0,6 s, L 1,9 et 3,2 s quand elle attendait 2 s après l'abandon, au-dessus de la limite ; en visant aussitôt l'autre bout : arbre 1,9 et 0,6 s, L 1,8 et 1,7 s |
| `long`, la proie | proie à 3 m devant le tronc, adossée, dessus, ou revenue devant en cours de détour : elle vient droit dessus, aucun détour | avant cette règle : 0,4 à 6,8 m de côté ; la lourde n'atteint jamais une proie debout sur le tronc | 3 cm de côté au plus, atteinte en 1,5 à 1,6 s |
| `down` | la plus légère, la moyenne et la plus lourde descendent une pente, au pas et en fuite ; un tronc est en travers, de face puis à 40°, à une demi-hanche de leurs pieds au contact et au-delà de 1,25 fois la limite à mi-passage (de biais : au-delà de la limite). Aucun contact, aucun recul. Si elle contourne le tronc au lieu de le passer, la même course est refaite sans le détour d'avance | repoussée de 0,12 à 0,65 m, peau entrée jusqu'à 0,71 m (9 scènes sur 12 ; une dixième échouait sans rien prouver : la bête contournait le tronc) | 12 scènes sur 12, 0 m de recul, 0 m dans le tronc ; le ventre passe jusqu'à 0,72 m sous le dessus d'un tronc entamé |
| `same` | 24 bêtes, 23 765 pas sautés et 21 450 autres faits près d'un bois, comparés à la règle entière : ce qu'elle saute n'aurait rien fait | sans objet | rien à redire |
| `hidden` | la plus lourde des espèces qui attaquent, cachée, à qui l'ordre dit de charger et de frapper à chaque image : sous le regard du joueur, contre lui, duvet qui pousse, dans un bois sans place ; puis au pas dans ce bois ; puis huit bêtes sans place, à naître et cachées. Le temps d'être vue n'est pas suspendu (`at_once`) | 58 à 222 coups, 10 à 14 m parcourus ; 8 recherches au même tour | 0 coup, 0 m, et elle se montre dès que rien ne la retient ; au pas, elle sort du bois ; 1 recherche par tour au plus, et chaque bête a eu son tour |
| `face` | la plus légère et la plus lourde de celles qui attaquent, menées contre un tronc puis un arbre, arrêtées en posture d'annonce, le joueur de l'autre côté, droit devant ou à 4 m de côté | tronc pris de front : 22° et 14° d'écart au joueur. Les six autres scènes passaient déjà et ne prouvent rien | 0° partout |
| cas vu en jeu (en fenêtre) | le groupe 81996, espèce 31, 809 kg, au pas puis en fuite, à `44586,20803` | milieu du corps 4 cm puis 14 cm dans un tronc debout ; rejoué le 1/01 : 27 relevés dans un tronc à moins de 24 m du joueur, dont un à 9 m | **échoue encore au bord de la portée** : 0, 5, 0 et 3 relevés en quatre passages, le premier sans tronc croisé à portée, donc sans valeur de preuve. Le plus profond des 5 est à 23 m du joueur, cause non mesurée ; les 3 derniers sont à 20,6 m : la règle y était muette, la bête étant à 24,3 m de la dernière lecture des bois. Lot 2 |

**Le branchement** : toutes ces parties donnent elles-mêmes les bois aux bêtes, et passeraient encore si le jeu ne le faisait plus. `open_herd_wired_proof.gd`, en petite fenêtre, ouvre le vrai monde, y éveille une bête et vérifie que la règle la mène (`HERD WIRED: PASS`). Joué le 1/01 : passe. Sans la ligne qui branche les bois, il doit échouer : pas joué.

**Le cas vu en jeu** se refait avec `tools/film/troupeaux_bois.gd` (commande en tête du fichier), tiré du script d'essai qui a donné les chiffres ci-dessus. `--scene=heurte` joué le 1/01 : avec la règle, le milieu du corps reste à 39 cm de l'écorce et la bête contourne l'arbre ; sans elle, il passe 30 cm dedans. `--scene=marche` n'a pas encore tourné sous cette forme. Il compte à part les traversées hors de portée : c'est la mesure d'avant du lot 2.

Ce qui n'est pas prouvé : dans la suite `charge,herd`, la preuve fait naître une faune neuve avant chaque partie, pour que les bêtes d'avant ne prennent pas la place des suivantes. Sans cette précaution (`--cut=fresh`), elle passe aussi : rien ne montre donc qu'elle soit utile. La suite `line,charge,wake,herd` d'un seul tenant n'a passé que sur une version de travail (`6edf655c`), pas sur celle qui est entrée ; ses quatre parties y passent une à une. Dans `down`, le temps contre le bois reste nul même quand la bête est repoussée : seul le recul juge.

La colonne « avec » est celle de la faune de 52 espèces (`00657a36`), à `ad405279`, sauf les durées de `line`, qui restent de l'ancienne. La colonne « sans » est de l'ancienne faune (3, 23 et 420 kg).

`apart` mesure aussi les sociables, sans verdict (lignes `told`) : où elles finissent, et de quel côté du tronc. Aucune n'entre dans le tronc. Rejouées (`f906c0ce`) : l'espèce 20 (rappel à 7,4 m) finit à 5,9 m de sa place et de l'autre côté sans tronc, à 3,0 m et du bon côté avec ; l'espèce 7 (489 kg, rappel à 8,7 m) finit de l'autre côté dans les deux cas, à 4,9 m sans tronc et 5,3 m avec. Le tronc n'y est donc pour rien : la raison est dans [troupeaux.md](troupeaux.md), « Limites ».

**Coût officiel**, mesuré au calme par `dir-technique` sur `c0d44881` (01/01/2027, 17 h) : +0,99 ms par image au milieu de douze blocs, de +0,78 à +1,38 ; la règle seule, 0,71 à 0,79 ms au milieu ; 2,35 ms au pire sur trois passages. Cette mesure date d'avant la reprise `7fdcb3dc`. Depuis, environ 1 ms au milieu (+1,03 et +1,17 ms, machine occupée) : non tranché, et pas remesuré avant la fin du projet (décisions 119 et 349). S'il faut rendre du temps un jour, un allègement est écrit, pas posé : `out/essaim/dir-monde/troupeaux-bois/048b/allege/1-longueur.patch`.

Prises d'avant, sur une machine partagée, gardées pour mémoire (`--time`), 24 bêtes qui courent toutes en bois serré, avant les économies ci-dessus (`3965bc5e`) : image entière des bêtes, +1,2 à +1,4 ms au milieu ; la règle seule, 0,95 ms au milieu, 2,1 ms à 95 %, 26 ms au pire. Deux prises sans la règle diffèrent déjà de 0,75 ms. Après elles (`f906c0ce`) : +2,26, +1,11, +0,88 et +1,27 ms selon le groupe de prises, le premier inexploitable (ses deux prises « sans » diffèrent de 2,06 ms) ; la règle seule, 0,88 ms au milieu, 2,05 ms à 95 %, 6,7 ms au pire. C'est au-dessus de la limite de 1 ms : d'où la table plus rapide ci-dessus, la machine étant chargée (les images sans la règle prenaient de 6,3 à 10,2 ms au lieu de 3,7 à 4,0), la mesure suivante ne se compare pas : +1,6 à +6,3 ms, la règle seule 1,35 ms au milieu. Les pires images disent aussi combien de bêtes cherchaient un long tronc.

**Qui décide** : ce lot s'écarte de « les règles vivent en Rust ». Ce qui arrête une bête, le bout de tronc qu'elle choisit, la place où elle paraît, et depuis `7fdcb3dc` le fait qu'une bête cachée ne frappe ni n'approche, se décident côté Godot : les bois, leurs formes et ce que voit la caméra n'existent que là. La règle des troupeaux reçoit la place obtenue (`moved`) et rien d'autre. Un coup refusé n'est pas rendu à Rust, qui le croit porté : la bête prend son temps de repos.

**Entre amis** : tout le lot lit la table des bois du joueur local. Un ami à plus de 20 à 24 m de celui qui héberge verrait les bêtes autour de lui traverser les troncs, s'y montrer, et deux écrans pourraient choisir deux bouts d'un même tronc. À reprendre pour la spec 038.

Limites :

- Au-delà de 20 à 24 m du joueur, une bête traverse encore ; si le joueur la rejoint alors qu'elle est dans un arbre, elle en ressort en glissant.
- Le crâne n'est pas tenu : tourné de côté, il entre de 5,5 cm au plus.
- **Un bois bas pris d'un sol plus haut s'enjambe, même s'il dépasse ensuite sa limite** (les bêtes seulement : chez le joueur, `wood_bearer.gd` lève le ventre). Il se juge là où elle le touche. Vu dans `shut` : bois de 24 cm, hanche de 27 cm, sol qui tombe de 16 cm ; il dépasse ses pieds de 7,6 cm au contact (limite 16,3) et de 22 cm à mi-passage. Elle passe, et cela se voit : la peau de son tronc entre de 19,2 cm dans le bois, son ventre est 6,8 cm sous son dessus. La partie `down` en joue de plus hauts, sur une pente plus forte.
- **Le bout du museau non plus** : `_measure` (`obstacle_walk.gd`) finit la tête au bout de son os, pas de sa chair (`plan.muzzle`, spec 047). Devant un bois pris de front, un long museau y entre donc, de 23 cm au plus selon l'écart relevé pour la faune (27 espèces sur 52, [collisions-des-corps.md](collisions-des-corps.md)). Vrai pour le joueur aussi, et la preuve ne le voit pas : elle mesure l'os. Lu dans le code, pas vu en jeu.
- **Les pattes non plus** : elles passent encore dans un bois qui arrête le corps. Vu sur le film du 1/01 (espèce 31, 809 kg, au pas, droit sur un arbre) : le milieu du corps reste à 0,39 m du bois, mais une patte avant levée y entre de 15 à 30 cm, estimés à l'image, pendant une demi-seconde environ (images 63 à 78, à 30 par seconde) ; l'autre pendant 0,2 s environ (89 à 95) ; sans doute aussi un pied arrière. Aucune preuve ne mesure les pattes : `line` et `HEURTE` (la scène de ce film) ne jugent que le tronc du corps.
- **Au pas, devant un arbre, elle ne prévoit rien** : elle s'arrête en une image, reste figée une demi-seconde environ, puis tourne. Le détour d'avance ne sert qu'aux longs troncs et aux bêtes lancées (fuite, charge, chasse).
- La queue n'est pas tenue : elle passe à travers un bois qu'un corps longe.
- Une bête qui sort d'un bois, serrée ou enfoncée, ne regarde ni l'eau, ni la pente, ni les autres bêtes. Enfoncée de plus d'une demi-largeur pendant 0,8 s, elle en ressort d'un saut, jusqu'à 6 m (`_nearest_free`, `obstacle_walk.gd`) : vu seulement quand le joueur rejoint une bête déjà dans un bois.
- Contre un bois pris de face en pleine course, elle perd d'un coup la part de sa vitesse qui allait dans le bois (`hold_back`), puis repart. Son souffle, sa place et son cap ne changent pas.
- Une place libre pour apparaître ne tient pas compte des autres bêtes ; la règle des corps les écarte ensuite.
- **L'origine qui se recentre pendant qu'une bête passe un bois** : la table redonne un numéro à chaque bois, et elle oublie qu'elle l'avait entamé. S'il dépasse alors sa limite, il la repousse dehors, à 2,5 m/s. Lu dans le code, pas essayé.
- Un bois semé après qu'une bête est apparue (le sous-bois n'existe qu'à 98 m de la caméra) peut se poser sur elle.

- **Le gîte** : sa paroi arrête aussi les bêtes, et une longue peut y rester prise. `clear_place` ne la compte pas : une bête peut paraître dans la paroi.
- Ni le détour ni `clear_place` ne regardent la pente ; l'eau lue est celle de la mer seule, pas celle des lacs.
- **Serrée entre deux bois** : `_unwedge` essaie 156 directions par image, et peut franchir un fût mince.
- **Au bord de la portée**, un long tronc est coupé là où la table s'arrête : elle peut viser ce faux bout.
- Le temps perdu contre un bois (`held`) compte aussi celui où une voisine la bloque.
- **Nuit dormie** : `lead` est rejoué jusqu'à 7 fois par image. La demi-seconde entre deux recherches d'une place (`barred`) est à l'horloge : elle passe aussi pendant la pause.
- **Cachée et figée sous le regard du joueur**, elle attend aussi longtemps qu'il regarde, sans que rien ne le dise.
- Non essayés : des bêtes menées après un recentrage de l'origine, et la bête qui a laissé les deux bouts d'un tronc (`AFRESH`).
- **Carcasses, à venir** : `lead` et `clear_place` ne connaissent pas la posture 7 (`Down`). Un corps mort glisserait contre un bois, ou se poserait jusqu'à 6 m de sa place. À exclure avant que les troupeaux laissent des carcasses.

## Murs fantômes du gîte (`aa60b76`, 23/12)

Le paysage rangeait ses pierres comme obstacles **avant** que le gîte ne dégage sa place : les pierres retirées de l'image arrêtaient encore le joueur. Un solide part désormais avec son objet, et le déplacement ne lit plus aucune copie : ni case ni cercle à part. Les cercles que chaque gîte pose encore par `add_block` faisaient double emploi avec sa paroi mesurée, et arrêtaient à côté d'elle : ils ne servent plus qu'à `clear_of` (caméra, places), sauf si la paroi n'a pas pu être mesurée ; `drop_cleared()` en fait alors des solides.

Même commit : une chute comptée alors que le corps est passé sous le relief ne blesse plus (décision 94, provisoire). C'est un garde-fou ; la cause, un rayon du sol qui part trop bas, est demandée à `dir-creatures`.

## Ce qu'on ne fait pas

- Pas de maillage de collision par objet (trop cher, et inutile à cette échelle) ; pas de moteur physique pour le décor.
- Pas de collision pour la végétation souple.
