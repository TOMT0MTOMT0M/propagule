# L'eau qui réagit

Spec [032](../specs/032-eau-qui-reagit.md), étape 1. État au 27/12/2026 : **branché dans les lacs du monde ouvert**, joueur et bêtes. Le lot 2 (nappe des chutes, sillage de dos, ondes et nuit de la mer) a été filmé en jeu ; la gerbe des chutes, refaite ensuite en eau claire puis reprise (jet, fin de la nappe, écume, tirage), est prouvée (`WATER-STIR: PASS`, `OPEN WATER: PASS`) et vue au soleil, au lac et en mer, en petite fenêtre : couronne très belle, jet et écume brûlés. **Seule la lumière du blanc, corrigée depuis, reste à voir en jeu.** Rendu seulement, aucune règle ne lit les ondes. `--water-stir=off` retire les ondes, les gerbes, l'écume, leur son et le reflet des corps, **mais ne rend pas l'eau d'avant** : voir « Revenir en arrière ».

| Fichier | Rôle |
|---|---|
| `godot/landscape/water_stir.gd` | événements, gerbe, signal `touched`, carte des pentes |
| `godot/landscape/shaders/water_stir.gdshaderinc` | `water_stir(place, largeur d'un pixel)` : la pente à ajouter à la normale, une lecture |
| `godot/landscape/water_stir_burst.gd` | les vraies chutes : loi de la force, nappe, colonne, gouttes, écume ; `--water-burst=off` : la gerbe d'avant et la force arrêtée à 1 |
| `godot/landscape/shaders/water_stir_sheet`, `_drops`, `_foam.gdshader` | leurs trois matières ; `water_stir_burst.gdshaderinc` : le départ et le vol, communs à la nappe et aux gouttes |
| `godot/world/open_sea.gd`, `shaders/open_sea.gdshader` | la mer : ondes, écume, et le ciel qu'elle reflète ; `--sea-sky=off` : le ciel d'avant ; `--far-sea=off` : la mer en carré |
| `godot/landscape/water_stir_proof.gd` | preuve sans fenêtre ; `-- --view=<dossier>` : banc d'image |
| `godot/world/open_water_proof.gd` | la même eau dans le vrai jeu, par de vraies touches : marcher, nager, plonger, bondir, courir, tomber du ciel dans un lac et dans la mer, de jour et de nuit ; `--sound` enregistre le son |

## Ce qu'il fait

- **Un appui = un événement** : place, âge, rayon, hauteur. Pied à plus de 15 mm sous la surface ; passage de la surface ; nage, toutes les 0,125 s au-dessus de 0,2 m/s, sinon un rond faible toutes les 1,2 s. Un corps qui flottait ne rattrape rien en partant : un seul rond. 64 au plus ; les 12 plus vieux s'effacent d'avance ; une onde vit 9 s, dont 3 à s'éteindre.
- **La carte** : 512 × 512 points sur 16 m, centrée sur le joueur, une passe par image tant qu'un événement vit, zéro sinon. Au pire 262 144 points × 64 événements. Rien n'est gardé d'une image à l'autre : un recentrage déplace la liste.
- **La loi** (Cauchy-Poisson), `r` et `t` depuis l'événement, `a` son rayon : `k = g·t²/4r²`, hauteur `h·a²·g·t²/(4√2·r³) · exp(−k²a²/4) · cos(g·t²/4r)`, amortie par un film en surface (viscosité 10⁻⁶ m²/s). La carte garde la pente exacte de cette hauteur.
- **La gerbe** : `burst_of(vitesse à plat, chute)` donne la force à `splash.gd`. Pour un corps de 15 kg, rien sous 2,1 m/s ; la chute compte entière, la course à 85 %. Un corps plus petit a une gerbe à sa taille, racine cubique de sa masse : hauteur et largeur dans ce rapport, moins de gouttes et plus fines, seuil abaissé d'autant. Réglé par `water_stir.gd` sur chaque émetteur **avant qu'il parte** (`burst(at, force, tune)`) : changer ensuite le nombre de gouttes refait le tampon sans le remplir. Un corps plus lourd garde la même hauteur, mais une gerbe plus large (2,2 fois au plus). Les gouttes gardent 55 % de la vitesse du corps : elles partent avec lui. En sortant de l'eau, il en lève une aussi, réglée sur 60 % de sa vitesse. La nuit, leur lueur et leur matière baissent avec le ciel.

## Les grandes chutes

**La loi** : `force = min(v / 5, 1) + plus`, avec `plus = log10(E / 1 kJ) / 1,5`, tenu entre 0 et 1. `E` est l'énergie du corps au contact, `½·m·(chute² + (0,85·course)²)`. Le logarithme suit l'oreille ; 1 est à 1 kJ, 2 à 32 kJ. Seul `enter` passe 1 ; `leave` garde l'ancienne loi.

| Masse | 1 m (4,4 m/s) | 5 m (9,9 m/s) | 15 m (17,2 m/s) |
|---|---|---|---|
| 4 kg | 0,89 | 1,00 | 1,00 |
| 15 kg | 0,89 | 1,00 | 1,23 |
| 80 kg | 0,89 | 1,40 | 1,71 |
| 230 kg | 1,12 | 1,70 | 2,00 |

Une course à 8,5 m/s d'un corps de 230 kg donne 1,52 ; une marche à 3,2 m/s ne change pas.

- **La nappe** : de l'eau claire. Chaque rangée du maillage est de l'eau partie à son instant, en vol libre. Hauteur : 68 % de v²/2g, au plus 3,2 fois la taille du corps (racine cubique de son volume), soit 0,5 m à 4 kg, 0,8 m à 15, 1,4 m à 80, 2,0 m à 230 ; **seul le plus haut doigt l'atteint**, le gros de l'eau monte entre le tiers et les deux tiers. Plus haute sur les côtés quand le corps est lancé, un peu plus devant quand il avance. Rien sous 120 J ou 3,2 m/s, entière à 900 J et 5 m/s : les petites entrées gardent la gerbe d'avant, seule.
  - Le film laisse voir derrière lui ; il ne renvoie que ce que l'angle lui fait renvoyer du ciel. Il se troue là où il s'étire, puis avec l'âge. Les ourlets des trous et les filets sont dessinés comme des cylindres d'eau, 3 cm au plus, brillants. Le blanc ne vient que là où l'eau est hachée, surtout au pied.
  - Le pied s'efface sur 10 cm environ, à une hauteur qui change le long du bord : pas d'anneau.
  - Entre 24 et 42 % du vol du plus haut doigt (0,30 à 0,53 s pour 230 kg), elle se défait : les plis s'éteignent, les trous se multiplient, il reste des brins dans le sens du vol, coupés en tronçons, puis des gouttes.
- **Le jet** : quand la force passe 1, il remonte du trou d'eau qui se referme, au point d'entrée, même si le corps avance. Du tiers aux deux tiers de la nappe : 1,2 m pour 230 kg de 15 m (3,1 avant). Le pied s'évase et se perd dans l'écume ; l'eau est claire, on voit la rive au travers ; le blanc se tient aux bords, vus de biais, et par paquets de bulles ; le haut se pince et se défait en perles, puis en gouttes.
- **Les gouttes** : 60 à 3 400 selon le corps (2 660 pour 230 kg), de 1 à 10 mm de rayon, étirées sur 4 ms de vol : rondes quand elles ralentissent, une tête et une queue quand elles filent, le bord en fondu. Même départ et même vol que la nappe : chacune paraît quand la nappe se défait. Une goutte est une lentille : ciel en bas, sombre en haut, et un éclat de soleil mat, plus ou moins fort d'une goutte à l'autre. Contre l'œil elle s'efface : à moins de 1,5 m, ou dès que son rayon dépasse environ 6 points en 1080p (disparue à 12). Les dix plus grosses font chacune leur rond, là et quand elles retombent : `_rings`, dans le script, refait le vol du shader. **Changer l'un, c'est changer l'autre.**
- **Les grains de l'ancienne gerbe se taisent** (27/12) : `splash.gd` jouait en même temps que la nappe, 3 400 grains et embruns pour 230 kg, les grains étant des sphères toutes étirées au même rapport. Leur nombre baisse avec la part de la nappe, jusqu'à zéro aux neuf dixièmes (`VEILED`). Sans nappe (petite entrée, sortie de l'eau, chute à plus de 60 m), rien ne change.
  - **Des gouttes que l'on lit, et une poussière** (27/12). Avec 2 660 gouttes toutes tirées de la même loi, on n'en voyait qu'une poignée. La cause, par le calcul, est le contraste : elles rendaient le même ciel que l'eau derrière elles, à 40 % d'opacité. L'éclat seul en fait lire dix fois plus à 0,4 s. Neuf sur dix étaient en outre plus fines qu'un point de rendu, donc très pâles ; mais grossir seul n'y change rien. Le fondu près de l'œil et la traînée de 4 ms non plus. Une sur sept est maintenant grosse (5 à 10 mm de rayon pour 230 kg), garde un point de rayon au moins et porte l'éclat.
    - Compte par le calcul, à 4 m, 1080p, « élevé », flou de mouvement compris ; se lit une goutte à 30 points de clarté sur 255 au moins de l'eau. Devant l'eau sombre : 14 à 0,25 s, 27 à 0,4 s, 235 à 0,6 s avant ; 116, 237 et 326 après. Devant une eau claire : aucune avant ; 5, 9 et 151 après.
    - **Réglages** : `READ` (`water_stir_burst.gd`) : une goutte sur tant se lit ; plus bas, il y en a plus. `SPARK` (`water_stir_drops.gdshader`) : clarté de l'éclat ; plus bas, elles se fondent dans l'eau.
  - **Les carrés rayés venaient de là, et du flou de mouvement** (`grade.gdshader`). Une goutte n'écrit pas de vecteur de mouvement : le flou l'étire comme l'eau derrière elle, de 13 points environ quand la caméra suit le corps. Une goutte longue, prise en travers de ce trajet, devient un losange ; les neuf lectures du flou, décalées par un motif fixe, y laissent une grille. Refait par le calcul, forme et rayures comprises. D'où les gouttes courtes au bord doux : `TRAIL` vaut l'obturateur du jeu.
- **L'écume** : deux couches dans une seule matière. La dentelle du choc s'écarte et se troue. Puis, quand le trou s'est refermé (0,35 s pour 230 kg), les bulles qui remontent font une tache blanche qui s'étale, se troue et s'efface. Durée : 3 s quand la force ne passe pas 1, 6 s pour la plus grande chute. Le rond d'entrée est jusqu'à 1,7 fois plus large.
- **Le tirage** dépend du lieu, au mètre, et de l'instant : deux parties n'ont pas la même première gerbe. Deux captures d'une même chute ne se superposent donc plus.
- **La lumière du blanc** : au soleil de midi (énergie 4,4, exposition 1,22), une surface blanche et pleine monte à 240 sur 255 et perd tout relief. Le blanc de la nappe, du jet et de l'écume est donc peu opaque et d'un gris moyen (`ALBEDO` 0,44 à 0,54). Valeurs par calcul, sur un carré de 12 cm, le plus clair de l'image : 232 avant, 187 pour le jet et l'écume, 201 pour la nappe ; les éclats passent au-dessus. Dès qu'il y a du blanc, la matière devient mate : sinon l'éclat du soleil s'étale.
- **Rien de plus fin qu'un pixel** : un filet ou une goutte trop fins gardent un pixel de large et pâlissent d'autant ; le grain le plus fin se fond.

| Chute | Nappe | Jet | Dernière goutte | Écume |
|---|---|---|---|---|
| 230 kg de 15 m | 0 à 0,5 s (0,65 avant) | 0,43 à 1,2 s (1,5 avant), 1,2 m | 1,6 s (2,3 avant) | 6 s (5 avant) |
| 80 kg de 5 m | 0 à 0,4 s (0,55 avant) | 0,36 à 0,9 s (1,1 avant), 0,6 m | 1,35 s (1,6 avant) | 4,2 s |
| 15 kg de 5 m | 0 à 0,3 s (0,4 avant) | aucun | 1,0 s | 3 s |

Fin de la nappe et du jet : quand il en reste moins du dixième à l'image (calcul). Les dernières gouttes sont une borne haute. Les instants de départ et la loi de force n'ont pas changé.
- Cinq chutes dessinées à la fois, à moins de 60 m ; au-delà, la gerbe d'avant.
- **Coût** par chute : quatre dessins au plus, un seul après 1 à 2 s. 4 100 triangles par nappe ou jet, 2 par goutte (80 avant). Aucune lecture de texture ni d'écran, aucune boucle, sans ombre. Par pixel de nappe : quatre bruits avec leur pente, cinq quand elle se défait ; seuls les pixels sous la nappe paient. Les tirages des gouttes sont faits une fois au chargement, une chute ne remplit plus de tampon. **Mesuré : rien.**

## Le sillage vu de dos

**Pourquoi il disparaissait** (calcul, corps de 90 cm à la hanche, 2,4 m/s) : l'œil est au-dessus de la traînée et la regarde de 30 à 60°. L'eau n'y renvoie que 2 à 5 % du ciel : une pente n'y change presque rien. De flanc, la même traînée est vue de plus loin et de plus bas. Contraste dans l'image : 6 à 14 % de dos, 16 à 32 % de flanc.

**Ce qui s'ajoute** se voit d'en haut et s'écrase en vue rasante : les brasses blanchissent l'eau derrière le corps (rien sous 1 m/s, entier à 2,4, éteint en 2,4 s) et chaque crête serre la lumière sur le fond (rien la nuit, moins sous les nuages). Dos : 24 à 28 %. Flanc : 19 à 34 %, soit 0 à 2,5 points de plus. `--water-wake=off` : comme avant. La carte porte quatre valeurs au lieu de deux ; toujours une lecture.

## La mer

- **Jusqu'à l'horizon** (27/12) : la nappe faisait 3 072 m de côté et, d'une hauteur, finissait en coin de table. Six anneaux la prolongent ; leurs sommets sont ramenés à 5 000 m de l'œil sans bouger à l'écran, car la caméra ne porte qu'à 6 000 m, et le shader retrouve le vrai point de mer par le regard. Là où le sol n'est pas dessiné (hors de 2 304 m, ou morceau de 768 m pas encore posé), la carte des côtes déjà calculée pour les sols (`soil_maps.gd`, `coast`, cases de 48 m) dit où est la terre. **La terre lointaine** y est peinte à plat : teinte du pays (`earth` et `lawn`, les cartes du sol), plage plus claire au bord, mêmes lampe et air d'ambiance que le sol dessiné, ni ondes ni reflet. La nuit, où la brume du moteur est cinq fois plus sombre que le ciel, elle est voilée de la couleur de l'horizon : pas de tache noire. Au lever et au coucher, pas de voile (il monte de 0,35 à 0,65 de part de nuit) : la terre reste plus sombre que la mer. Dès que le soleil est à moins de 2 degrés, matin et soir, et toute la nuit, les sols pâles sont ramenés vers les autres (`LAND_DULL` : un sable à 0,3 passe à 0,12, un bois perd un sixième), car une plaine sans relief brillait plus que le sol proche. Par le calcul, sur les images du 27/12 : la nuit, une plaine de sable passe de 148 à 106 sur 255 (sol proche 125 à 145, ciel 65) ; à l'aube, la terre passe de 121 à 97, contre 112 pour la mer à côté. Vu en jeu le 27/12 (nuit, aube, coucher) ; reste un mince liseré pâle entre plaine et ciel au crépuscule. De 5 à 9 km, mer et terre s'effacent devant le ciel, qui garde sous l'horizon la couleur qu'il a juste au-dessus (`sky_rim`, `sky.gdshader`) : une seule ligne. La brume est celle du moteur, comptée jusqu'à 5 000 m ; la nuit, elle est compensée comme de près. `--far-sea=off` : le carré d'avant ; en marche, `sea_reach` à 0 sur la matière.
  - **Limites** : la carte adoucit la côte sur 80 m environ, le trait peut se décaler d'autant là où le sol dessiné s'arrête ; un îlot ou un bras de mer de moins de 150 m disparaît au loin ; la terre lointaine n'a ni relief, ni arbres, ni neige tombée, et ne cache donc pas la mer derrière elle ; la banquise n'est pas dessinée.
  - **Coût, non mesuré** : une lecture de texture par pixel de mer, trois par pixel de terre lointaine, et la mer remplit la bande qu'elle laissait au ciel (jusqu'à 140 pixels de haut dans la vue du défaut).
- **Loin des côtes, ni l'image ni la profondeur ne sont copiées pour elle** (27/12, variante `BARE`). Le moteur les copie dès qu'une matière qui les lit est dans le champ, même derrière une colline, et la nappe y est toujours. Quand aucun des neuf morceaux de sol autour du joueur ne descend sous 0,5 m (un morceau pas encore là : quand la carte des côtes n'y voit pas de mer), elle prend une variante qui ne les lit pas ; la mer lointaine reste dessinée, donc rien n'apparaît d'un coup. Au retour, le fond revient en fondu (1,5 s), à 768 m au moins. Un bois à moins de 768 à 1 536 m de la mer paie encore la copie, comme tout lieu avec un lac affiché (moins de 1 600 m).
- **Les gouttes passent après l'eau** (27/12, `splash.gd`, `over_water`) : le moteur trie par la distance au milieu de la nappe, qui avance par pas de 48 m ; selon la place du joueur, l'eau se dessinait après les gouttes et les effaçait. Monde ouvert seulement.
- **Les ondes y passent** : la houle dessinée a une pente de 0,03, celle du sillage 0,09, celle d'un rond d'entrée 0,04 après 1,2 s. La houle ne les masque donc pas. Même paire de variantes que les lacs.
- **La nuit** : la mer ne lisait que l'air éclairé par le soleil, même couché. D'où une bande rouge du côté du couchant et une ligne noire ailleurs. Elle lit maintenant le ciel qu'on voit, nuages et nuit compris. À l'horizon, elle rend entre 0,86 et 1,03 fois la clarté du ciel juste au-dessus (calcul, œil de 3 à 30 m, mer à 1 500 m) ; la brume de distance, qui n'agit pas sur le ciel, y est compensée. Ni étoiles (la houle les ferait papilloter) ni disque de lune : son éclat vient de la lumière elle-même.
- **Sous la surface** (27/12) : le corps et le fond étaient mêlés par `ALPHA` à une couleur gris-vert, d'où un fantôme pâle. L'eau absorbe maintenant ce qu'elle laisse voir, sur la descente et sur la remontée, le rouge d'abord (`SEA_ABSORB`), et ajoute sa couleur à mesure. Le bord garde son fondu, l'eau profonde et l'horizon leur couleur, et la vue d'en dessous n'a pas bougé. `--sea-absorb=off` : comme avant. Coût : une lecture de l'image, sans relire la profondeur. Le moteur copie l'image, avec ses niveaux réduits, une fois par image dès qu'une matière qui la lit est dans le champ, même cachée derrière une colline : la mer près des côtes, un lac à moins de 1 600 m, ou la surface vue d'en dessous. Les yeux des corps ne la lisent pas.
- **Coût** : par pixel de mer, une lecture de la voûte de nuages le jour, deux à sept la nuit. Les lacs le font déjà.

## `touched(kind, at, force, body)`

- `at` est à la surface. `force` : vitesse de l'image d'avant le contact divisée par 5 m/s, de 0 à 1, pour `enter` et `leave` ; `enter` va jusqu'à 2 pour une grande chute. `audio/ambience/water_touch.gd` coupe encore à 1. La masse se lit dans `body.motor.mass` (kg).
- `enter` à 15 % de la hanche (3 à 12 cm), `leave` à zéro : entre les deux, rien ne part.
- Silence à la pose, au voyage, à la reprise, au changement de corps, au recentrage et quand une nappe apparaît sous un corps, puis pendant 0,4 s.
- `stroke` : un rond sur quatre, soit deux par seconde à la nage. Les ronds, eux, restent toutes les 0,125 s.

## Le branchement

- **`world/open_world.gd`** crée le nœud au chargement, lui donne `_water_over` (mer ou lac, le plus haut ; `-INF` sans eau et là où le sol la dépasse), inscrit le joueur, et chaque image : `daylight` d'après la nuit, puis `follow` après les bêtes. `recentre` avec l'origine, `clear` au voyage. La mort et la reprise refont le moteur du corps : `water_stir.gd` le voit seul.
- **`world/open_herds.gd`** inscrit chaque bête à sa pose et la retire à son départ.
- **`world/open_lakes.gd`** porte deux variantes d'`open_lake.gdshader`. `STIR` lit la carte à la place de l'ancien motif, et ne sert que si `awake` : un corps dans l'eau, ou à moins de 15 m au-dessus. Sinon, la nappe d'avant, sans une lecture de plus. Tous les lacs partagent une matière, donc une variante ; loin du joueur, `STIR` s'arrête à un test, sans lecture.
- Les deux variantes et la gerbe sont compilées pendant le chargement. `under_water.gd` tire la sienne de `STIR` : les ondes se voient aussi d'en dessous.
- **Son** : `touched` va à `audio/ambience/water_touch.gd` (`docs/son/eau-touchee.md`).

## Revenir en arrière

`--water-stir=off` ne défait que ce que les corps font à l'eau : ondes, gerbes, écume, sillage, leur son, et le reflet des corps et des bois (`drawn_whole`). Le reste a changé à part et reste en place ; chacun a son option.

| Ce qui reste | Pour l'eau d'avant |
|---|---|
| Mer : absorption sous la surface | `--sea-absorb=off` |
| Mer : ciel complet, nuages et nuit | `--sea-sky=off` |
| Mer : jusqu'à l'horizon | `--far-sea=off` |
| Lacs : chemin de soleil | `--sun-path=off` |
| Lacs : reflet des feuilles minces | `--thin-mirror=off` |
| Lacs, la nuit : eau proche éclairée ; ni disque de lune ni étoiles dans l'eau | `--night-body=off` ; `--lake-moon=on` ; `--lake-stars=on` |
| Lacs : fond et rive de vase | `--lake-bed=off` |
| Vue d'en dessous | `--under-water=off` ([sous-l-eau.md](sous-l-eau.md)) |

`--bank-mirror=off` et `--bank-fade=off` (la berge derrière un corps) ne servent qu'avec le reflet des corps : `--water-stir=off` les rend sans effet. Les options des lacs sont décrites dans [sol-du-monde.md](sol-du-monde.md), « Lacs » ; celles des vasques aussi, plus bas dans la même page.

## Preuves au 27/12

- La mer pendant que le sol arrive : `godot --headless --path godot --script res://world/open_sea_proof.gd` rend `OPEN SEA: PASS`. Un morceau demandé mais pas posé reste à la carte, donc en terre ; il ne passe au vrai sol qu'une fois habillé en entier. Le sol y est un faux : la preuve lit ce que la mer dit au shader, pas l'image. Passée le 27/12.
- Sans fenêtre, avec les réglages d'aujourd'hui : `WATER-STIR`, `UNDER-WATER` et `WATER-TOUCH` `PASS`. Les deux corrections de la gerbe réglée avant son départ et du départ de nage y sont comprises. Les hauteurs de gerbe y sont un tirage qui imite l'émission du moteur, pas des gouttes mesurées.
- Banc d'image : la carte relue suit la formule à 0,00012 près pour des pentes jusqu'à 0,185.
- En jeu, lac `6543,13299` et mer `35523,15248`, 1080p, « élevé », corps de 230 kg : `OPEN WATER: PASS` pour la marche, la nage, le bond, la course, la nuit et deux chutes de 15 m. Au sec, aucun envoi et la nappe d'avant. Marche, course et chutes, en mer comme au lac : une entrée, un son. Au bond, la sortie du corps donne un signal, sans son à elle : `water_touch.gd` la confond avec celle de la tête.
- Quatre bonds filmés image par image : la seule image toute blanche, vue la veille quand le nombre de gouttes changeait après le départ, n'est pas revenue. Le lien est probable, pas démontré.
- En temps réel, son enregistré : 47 brasses, jamais deux à moins de 0,46 s, départs de nage compris.

## Limites

- **La lumière corrigée du blanc** (gouttes comprises), compilée et vue en jeu le 27/12, est réglée par un calcul qui refait la lumière de midi et la courbe d'image du jeu ; il redonne les captures d'avant à 10 points près. À juger aussi par temps gris et la nuit, où la gerbe est plus discrète qu'avant.
- L'écume est un plan posé à 12 mm sur l'eau : elle ne suit ni les ondes ni un corps qui passe dedans.
- Le corps s'arrête à sa ligne de flottaison en deux images : il ne s'enfonce pas et ne remonte pas. La gerbe est celle d'un corps qui plonge.
- La nappe ne déforme pas ce qu'on voit au travers. L'image que Godot donne aux matières transparentes est prise avant l'eau : elle montrerait le fond du lac à la place du lac. Les bords épais renvoient le ciel, comme une lentille, sans le vrai paysage.
- Les gouttes à éclat ont été compilées et vues en jeu le 27/12 ; à regarder encore la nuit et par temps gris, où l'éclat pâlit. Les petites entrées et les sorties de l'eau gardent la gerbe de points de `splash.gd` : ses grains peuvent encore y devenir des losanges quand la caméra va vite.
- La nappe ne se reflète pas dans l'eau, ne porte pas d'ombre, et ne voit pas la rive : elle peut traverser une berge toute proche.
- Un corps lourd lève la gerbe de points dès le pas, car il marche à plus de 3 m/s ; la nappe, elle, ne vient qu'en courant.
- La nuit, par temps de pluie ou de neige, la brume est plus dense que celle que la mer compense : l'horizon peut redevenir plus sombre que le ciel.
- Un recentrage (tous les 1 536 m) retire une chute en cours.
- **La berge derrière un corps qui bondit** : la tache blanche du reflet est corrigée par `beside_body` (`open_lake.gdshader`) ; ses limites sont dans [sol-du-monde.md](sol-du-monde.md), « La berge derrière un corps ».
- **Les bêtes** remuent l'eau par le même chemin, mais aucune n'est entrée dans l'eau pendant les prises : jamais vu.
- `--water-stir=off` : vérifié par lecture (ni `STIR`, ni nœud, ni son neuf), pas par une paire d'images. Il ne rend pas l'eau d'avant la spec 032 : voir « Revenir en arrière ».
- Contre les pattes, à l'arrêt ou au pas, l'eau reste lisse le temps que les ondes dépassent 9 cm.

- Aucune onde de moins de 9,4 cm (trois points) : le rond d'un coup de langue en fait une dizaine au lieu de 3 à 5.
- Une onde ne rebondit pas, ne contourne rien, et ignore la profondeur.
- **Angle du sillage** : 19 à 20° de 0,7 à 1,1 m/s, mesuré jusqu'à 3,4 s de nage derrière le corps. **Cette borne a été choisie après un échec** : la première mesure allait à 3,9 s et donnait 20,57° à 0,7 m/s. Raison retenue : plus loin, on lit le bout du sillage, fait de ronds qui s'effacent. Sous 0,7 m/s, l'angle n'est pas fiable : ondes trop courtes pour la carte.
- **À faire plus tard** : courir dans l'eau devrait lever une nappe derrière et sur les côtés, à hauteur du dos (photo de course). Aujourd'hui, seulement des ronds : la gerbe n'est donnée qu'à l'entrée et à la sortie.

## Référence

Pour le jet d'un gros corps (27/12) : [« Mastering the Manu », Rohilla et coll. 2025](https://pmc.ncbi.nlm.nih.gov/articles/PMC12082844/). Des plaques en V de 5 cm : à 2 m/s, la plaque plate donne un jet de 6 cm, 1,2 fois sa largeur ; celle ouverte à 45°, 10 cm, avec un pied plus large ; à 120°, un jet bas entouré de gouttes. Nos 1,2 m font une fois et demie la largeur du corps. **Ce n'est pas une loi mesurée à cette taille** : chez les plongeurs qui cherchent la plus haute gerbe, la même étude donne bien plus (7 × (hauteur du saut / largeur)^0,4 largeurs). Nous tenons une bête pour un corps large qui ne cherche rien. Aspect : [le jet d'un caillou](https://commons.wikimedia.org/wiki/File:Splashing_water_3.jpg) (pied évasé dans une couronne basse, eau grumeleuse et blanchie, haut en gouttes), [une bombe](https://commons.wikimedia.org/wiki/File:Arschbombe2.jpg) (CC BY-SA 3.0 ; blanc au ras du corps). Regardées, rien n'en est repris.

Pour l'eau claire (27/12), Wikimedia Commons, regardées et non copiées : [la couronne](https://commons.wikimedia.org/wiki/File:Splashing_water_1.jpg) puis [le jet](https://commons.wikimedia.org/wiki/File:Splashing_water_3.jpg) d'une même chute (CC BY-SA 4.0 ; on voit l'étang à travers, le bord est un chapelet de perles brillantes, le blanc est rare), [un filet d'eau figé](https://commons.wikimedia.org/wiki/File:Agua_velocidad_disparo_elevada.jpg) (CC BY 3.0 ; bords épais, milieu transparent), [un pélican](https://commons.wikimedia.org/wiki/File:Brown_pelican_splash.JPG) (CC BY 3.0 ; l'écume est une dentelle de plaques). Technique : [analyse des éclaboussures d'un jeu](https://simonschreibt.de/gat/jedi-fallen-order-splishy-splashy/), lue pour l'idée générale (un maillage déformé et une matière claire plutôt que des images blanches), rien n'en est repris.

Chutes, Wikimedia Commons, regardées et non copiées : [un chien saute d'un ponton](https://commons.wikimedia.org/wiki/File:Dock_jumping_splash.jpg) (nappe blanche et striée en éventail, plus haute que lui), [un plongeon en mer](https://commons.wikimedia.org/wiki/File:Splash_made_by_a_girl_jumping_into_the_sea_in_R%C3%B6e_Sandvik,_Lysekil,_Sweden_1.jpg) (masse blanche au pied, filaments arqués), [une chute au fierljeppen](https://commons.wikimedia.org/wiki/File:Fierljepper_plonst_in_het_water.jpg) (l'écume qui reste). Ordre des phases, couronne puis colonne quand le trou se ferme : [« Mastering the Manu »](https://www.biorxiv.org/content/10.1101/2024.12.03.626658.full). Licences des trois photos non relevées : rien n'en est repris.

Photos regardées, Wikimedia Commons, non copiées : [marche](https://commons.wikimedia.org/wiki/File:Greven_-_Westeroder_See_25_ies.jpg) et [arrêt dans une eau lente](https://commons.wikimedia.org/wiki/File:Schwerte_-_Liethstra%C3%9Fe_-_Ruhr_02_ies.jpg) (GFDL), [marche au soir](https://commons.wikimedia.org/wiki/File:Dog_in_the_water_(35946856724).jpg) (CC BY 2.0), [course](https://commons.wikimedia.org/wiki/File:Bussloo_;_een_hondenparadijs.jpg) (CC BY-SA 3.0).

- Au pas, des ovales larges et peu nombreux partent à deux ou trois longueurs de corps ; les longs sont dehors, l'eau est hachée contre les pattes. Presque rien ne gicle.
- L'onde ne se voit que par ce qu'elle reflète : douce, sans crête blanche.
- En courant, l'eau part en nappe derrière et sur les côtés, à hauteur du dos ; devant, elle est lisse.
