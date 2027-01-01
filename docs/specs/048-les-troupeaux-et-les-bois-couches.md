# 048. Les troupeaux et les bois couchés

État : **acceptée** par `dir-creatures` (1/01/2027), **écrite** le même jour (`open_trunks.gd` : `lead`, `clear_place` ; `open_herds.gd`), puis reprise après relecture : règle 1 (rien ne se monte), preuve 1 (un bois à la taille de chaque bête), preuves 7 à 12, coût. Les preuves 1 à 3, 7 à 9, 11 et 12 passent ; la preuve 10 (le cas vu en jeu) échoue encore au bord de la portée, à plus de 20 m du joueur : limite acceptée, elle attend le lot 2. Deux choses restent non prouvées : `--cut=fresh` passe, donc l'utilité d'une faune neuve entre les parties n'est pas montrée ; et la suite `line,charge,wake,herd` d'un seul tenant n'a tourné que sur `6edf655c`, une version de travail. Les résultats sont dans `docs/systemes/collisions-du-decor.md`, « Les bêtes des troupeaux » ; le coût officiel (5), mesuré au calme par `dir-technique` sur `c0d44881` (01/01/2027, 17 h) : +0,99 ms par image au milieu de douze blocs, de +0,78 à +1,38, pour 1 ms permise : tenu, sans marge. `open_herds.gd` est à ce lot ; `perf/chauffe` y change l'ouverture et `_grow_kind`, pas `_drive`. Décision 319, point 3.

**Reprise du 1/01 au soir** (`7fdcb3dc`), après la relecture de `dir-son` : règles 4, 8 et 9, preuves 13 à 15. Le coût officiel ci-dessus ne compte pas cette reprise. Son coût n'est pas tranché : environ 1 ms par image au milieu, mesuré sur une machine occupée (+1,03 et +1,17 ms) ; pas d'autre mesure avant la fin du projet (décisions 119 et 349).

## Le défaut

Une bête de troupeau marche à travers les troncs couchés, les souches et les galettes de racines du sous-bois ; elle peut aussi entrer dans un arbre debout. Le joueur, lui, bute dessus, monte ou contourne (`docs/systemes/collisions-du-decor.md`).

## Où cela se décide (lu dans le code, le 1/01/2027)

- `godot/world/open_herds.gd::_drive` fait avancer la bête par `body.advance` sans passer par `guide` (`shore/obstacle_walk.gd`), la règle qui arrête le joueur et qui s'appelle juste avant. Elle sait déjà traiter un corps qui contourne de lui-même (`seeks`).
- `godot/world/open_trunks.gd::look` ne range les bois que dans 24 m autour **du joueur**. Une bête plus loin n'aurait rien à lire.
- La règle des troupeaux (Rust, `Herds`) ne voit ni arbre ni bois. Elle sait en revanche déjà contourner quand une bête n'avance plus (1,5 s en fuite, 3 s au pas), puisque l'affichage lui rend la vraie place (`moved`). Rien à changer en Rust.

## Règles

1. Une bête posée et visible près du joueur est tenue par les bois. Tout bois plus haut que 0,6 fois sa hanche l'arrête, griffes comprises, et elle le longe ; en dessous, elle l'enjambe, et un bois entamé reste franchi jusqu'à ce qu'elle en sorte. Elle ne monte sur aucun bois, contrairement au joueur : sans surface sous ses pattes, monter serait passer au travers. Aucune liste d'espèces : son propre gabarit décide (`walk_of` le mesure sur son corps), de la plus légère à la plus lourde espèce de la faune (1 302 kg aujourd'hui), jamais celui du joueur. Portée : 20 à 24 m du joueur, car la table compte 24 m depuis l'endroit où il l'a relue, tous les 4 m au plus.
2. Les arbres debout suivent la même règle.
3. Une bête ne reste pas coincée, au calme, en charge ou en fuite : elle contourne, elle ne court jamais sur place contre un tronc. Devant un long tronc, en fuite ou en chasse, elle perd au plus 1,5 s en plus du détour et ne change pas de côté [provisoire]. Ce détour d'avance ne vaut que pour un tronc qui la sépare de sa proie : proie devant le tronc, adossée ou dessus, elle vient droit sur elle. Retenue 0,7 s en tout sans se rapprocher du bout visé, elle laisse ce bout pour cette course et vise aussitôt l'autre ; les deux laissés, elle rend son cap à la règle des troupeaux pendant 2 s au moins [provisoire].
4. Une bête n'apparaît jamais dans un tronc ni dans un arbre : `_may_appear` vérifie la place. Pas encore visible, elle avance sans règle (`motor.advance` seul) ; sa place est donc corrigée avant qu'elle se montre. Refusée par le regard du joueur ou par un corps, elle ne bouge pas ; refusée par un bois, elle avance, sauf en charge ou en chasse. Une seule recherche de place par image, toutes bêtes confondues.
5. Le joueur ne voit aucun changement pour son propre corps.
6. Une bête lancée entame chaque coin d'un long tronc 0,35 s de course d'avance (`SWING`, `open_trunks.gd`) [provisoire]. Raison : un corps lourd tourne large. À 0,15 s, l'espèce de 1 302 kg dépassait le bout, freinait de 5 à 1,4 m/s et perdait 1,72 s en chasse de biais, au-delà de la règle 3 ; à 0,35 s, 1,35 s sans toucher ; à 0,5 s, elle commence à frôler le tronc.
7. Contre un bois, une bête garde 6 % de sa demi-largeur en plus de son gabarit (`SWAY`) [provisoire] : 2 cm pour la plus lourde, 6 mm pour une petite. Raison : son tronc se balance quand elle marche, et la peau entrait de 4 à 16 mm dans un tronc longé au pas.
8. Une bête que le joueur ne voit pas encore ne porte aucun coup et ne s'approche pas de lui pour attaquer, quelle que soit la raison qui la cache (duvet, sol absent, regard, corps, bois).
9. Arrêtée contre un bois, une bête garde le cap de son ordre : celle qui annonce sa charge fait face au joueur. Quand elle change de bout de tronc, elle oublie le côté qu'elle longeait.

## Hors périmètre

- Au-delà de 20 à 24 m du joueur : la bête traverse encore les bois. Cela se voit : en course, les images de l'espèce 31 (809 kg) la montrent entre 11 et 44 m du joueur. C'est le lot 2, plus bas.
- Chercher un chemin à l'avance. Une exception : une bête qui fuit, charge ou chasse voit un long tronc qui l'arrêterait là où elle passe, à un peu plus d'une seconde de course, choisit le bout qui allonge le moins sa course et s'y tient jusqu'à l'avoir passé (preuve 7).
- Poser les pattes d'une bête sur le dessus d'un tronc : ces surfaces ne portent que le joueur (`rest`). Un bois bas se franchit donc pattes dans le bois, comme aujourd'hui.

## L'écart à « les règles vivent en Rust », à reprendre pour la spec 038

Tout ce lot décide côté Godot, avec les bois du joueur local : ce qui arrête une bête, où elle paraît, et si son coup part quand elle est cachée (règle 8). Les bois et le regard du joueur n'existent que là. En solo, rien n'en dépend. Entre amis, un joueur à plus de 20 à 24 m de celui qui héberge verrait les bêtes autour de lui traverser les bois ; et la règle 8 ne connaît que la caméra locale.

Le détour d'avance (règles 3 et 6) va plus loin : il change le cap d'une bête, et choisit un chemin au lieu de tenir un corps hors d'un bois. Deux affichages pourraient choisir deux bouts différents : celui qui héberge devra décider, ou la règle passer en Rust avec les bois autour d'elle.

## Lot 2, à écrire après celui-ci

Ce que le premier lot laisse voir : une bête qui s'éloigne à plus de 20 à 24 m entre dans les troncs ; si le joueur la rejoint à ce moment, elle en ressort en glissant, à 2,5 m/s. Agrandir la table du joueur coûterait trop d'un coup : une relecture passerait de 0,30 ms (mesuré) à 0,7 ms pour 45 m et 1,1 ms pour 60 m (estimé).

- **Les bois autour de la bête.** Plus loin que la table du joueur, chaque bête posée, visible et en marche lit les bois dans 8 m environ autour d'elle et garde sa propre liste. Elle relit après 5 à 6 m de marche, jamais selon l'horloge ; une ou deux bêtes relisent par image, pas plus [provisoire]. Mêmes troncs, mêmes rayons et mêmes numéros que dans la table : passer d'une liste à l'autre ne change pas la réponse. Aucun tri par taille : la règle 1 ignore déjà ce qu'elle enjambe.
- **Le détour d'avance** (preuve 7) lit cette liste lui aussi, assez loin devant ; sans cela, une bête lointaine glisserait le long d'un long tronc.
- **L'eau des lacs.** `open_herds.gd` ne lit que la mer (`OpenLand.depth_at`, `water_level`), à deux endroits : dans `follow`, le joueur est dit mouillé ou non à la règle des troupeaux ; dans `_drive`, la bête reçoit la hauteur de l'eau. Un joueur dans un lac est donc dit au sec, et une bête y marche sur le fond. Le joueur, lui, prend le plus haut des deux niveaux (`open_world.gd`, `_lakes.level_at`) : même lecture pour les bêtes.
- **Preuves.** Le script de la preuve 10 (`godot/tools/film/troupeaux_bois.gd`, écrit, pas encore entré) compte déjà à part les traversées au-delà de 24 m : c'est l'avant ; l'après doit en compter zéro. Le même trajet à 15, 30 et 45 m du joueur, qu'aucune option du script ne joue encore ; une bête qui passe la limite dans les deux sens, sans saut ; une bête et un joueur dans un lac ; coût total sous 1 ms par image à 24 bêtes.

### Pistes, sans lot ouvert

Vues sur le film du 1/01, où le corps s'arrête mais pas les pattes (`docs/systemes/collisions-du-decor.md`, « Limites » des bêtes des troupeaux) :

- tenir hors du bois la cible du pied levé ;
- devant un arbre debout, ralentir et tourner un pas avant, au lieu de buter, de se figer puis de tourner ;
- mesurer les pattes dans les preuves, qui ne jugent aujourd'hui que le tronc du corps.

## Preuves de fin

Dans le monde ouvert, en forêt (`44544,21000`), graine 1 :

1. Sans fenêtre : la plus légère, une moyenne et la plus lourde des espèces du jeu, lues dans la faune et non écrites dans la preuve, plus la plus légère face à un petit joueur, menées droit sur un tronc couché, une souche et un arbre qui les arrêtent, puis sur un tronc qu'elles enjambent, au pas et en fuite. Si le sous-bois n'a pas de bois à la taille d'une bête, la preuve en pose un ; sinon elle échoue. Aucun point du tronc du corps n'entre de plus de 5 cm dans un bois qui doit l'arrêter ; ce qui passe sous le dessus d'un bois enjambé est mesuré et dit ; chacune est de l'autre côté ou a renoncé en moins de 20 s. **Le même essai sans la correction doit échouer.**
2. Les preuves existantes passent toujours : `open_fallen_wood_proof.gd` (quatre parties). `open_bodies_proof.gd` rend les mêmes lignes qu'avant la 048 : elle échouait déjà, sur trois points étrangers à ce lot.
3. Apparition : sur cent bêtes réveillées en forêt, aucune ne se montre dans un solide.
4. Un film en jeu, en « ultra », d'un troupeau entier qui fuit puis charge dans un bois : aucune bête collée à un tronc ni qui court sur place.
5. Coût avec 24 bêtes éveillées en forêt, mesuré par `dir-technique` avant l'entrée : au plus 1 ms par image au milieu [provisoire], image entière et non la règle seule. Mesuré : +0,99 ms. Rien ne s'ajoute à cette règle sans une nouvelle mesure.
6. Une image en jeu : une bête qui longe un tronc.
7. Un long tronc (10 m) entre une bête lancée et son but, de face près du milieu, de face près d'un bout, de biais, en fuite et en chasse : le temps perdu en plus du détour, par rapport au même trajet à nu, et le nombre de changements de côté (règle 3). Puis une proie à 3 m devant le tronc, adossée, dessus, ou revenue devant en cours de route : aucun détour.
8. Une bête séparée des siennes par ce tronc les rejoint : partie de 1,5 fois la distance où la règle des troupeaux rappelle une bête, elle revient en deçà et du bon côté, sans entrer dans le tronc. Des craintives, le joueur immobile à 18 m. Les sociables sont mesurées aussi, sans verdict : où elles finissent, et de quel côté. Les troupeaux n'ont pas de petits : un groupe est d'une seule espèce, à un seul gabarit ; il n'y a donc pas de corps plus petit à éprouver dans une harde.
9. De vraies charges, décidées par la règle des troupeaux, avec un arbre ou un tronc mis en travers : la bête le touche, ou contourne d'avance le tronc, et n'y entre pas. Deux espèces qui attaquent, la plus lourde et la plus légère. Règle coupée, la preuve doit tomber parce qu'une charge de chacune traverse le bois.
10. Un cas vu en jeu : avant la règle, des bêtes de l'espèce 31 (809 kg) ont traversé un tronc debout à `44582,20808` (au pas, 4 cm) et à `44582,20801` (en fuite, 14 cm), groupe 81996, graine 1. Au même endroit, mené de la même façon, en fenêtre et deux fois : aucune image où le milieu d'une bête à portée de la règle est dans un tronc, et le groupe est bien passé à moins de 3 m d'un de ces lieux.
11. De vraies fuites vers un long tronc dont le bout le plus proche est fermé par un arbre, puis par un second tronc en L, la plus légère et la plus lourde des craintives : elle passe, ou part ailleurs, sans aller et venir plus de 3 s dans 1,5 m, et n'entre pas dans le bois. Le même essai sans le détour d'avance est mesuré à côté.
12. Un tronc bas pris en descente, de face puis à 40°, au pas et en fuite, par la plus légère, la moyenne et la plus lourde : à une demi-hanche de leurs pieds là où elles le touchent, au-dessus de leur limite à mi-passage. Elles le passent sans que lui ni un de ses morceaux voisins ne les arrête, et sans reculer.
13. Une bête cachée à qui l'ordre dit de charger et de frapper, sous le regard du joueur, contre lui, duvet qui pousse, dans un bois sans place : aucun coup, elle ne s'approche pas, et elle se montre quand plus rien ne la retient. Au pas dans ce bois, elle avance. Huit bêtes sans place : une recherche par image au plus, et chacune a son tour. Rouge sans la correction.
14. Arrêtée contre un tronc puis un arbre, en posture d'annonce, le joueur de l'autre côté : elle lui fait face à 10° près. Rouge sans la correction sur les deux scènes de tronc pris de front, seules. **L'oubli du côté longé (règle 9) n'a pas de preuve rouge à lui** : `shut` et `long` passent avec comme sans.
15. Dans le vrai monde, en petite fenêtre : les troupeaux reçoivent les bois, et la règle mène une bête éveillée près du joueur (`open_herd_wired_proof.gd`). Échoue si l'on retire la ligne qui les branche dans `open_world.gd`. Écrite, pas encore jouée, donc pas encore entrée.
