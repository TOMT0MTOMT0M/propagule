# L'eau qui réagit

Spec [032](../specs/032-eau-qui-reagit.md), étape 1. État au 27/12/2026 : **branché dans les lacs du monde ouvert**, joueur et bêtes. La mer a la gerbe et les signaux, pas encore les ondes. Rendu seulement, aucune règle ne lit les ondes. `--water-stir=off` : l'eau, l'image et le son d'avant la spec 032, reflet des corps compris.

| Fichier | Rôle |
|---|---|
| `godot/landscape/water_stir.gd` | événements, gerbe, signal `touched`, carte des pentes |
| `godot/landscape/shaders/water_stir.gdshaderinc` | `water_stir(place, largeur d'un pixel)` : la pente à ajouter à la normale, une lecture |
| `godot/landscape/water_stir_proof.gd` | preuve sans fenêtre ; `-- --view=<dossier>` : banc d'image |
| `godot/world/open_water_proof.gd` | la même eau dans le vrai jeu, par de vraies touches : marcher, nager, plonger, bondir, courir, tomber du ciel dans un lac et dans la mer, de jour et de nuit ; `--sound` enregistre le son |

## Ce qu'il fait

- **Un appui = un événement** : place, âge, rayon, hauteur. Pied à plus de 15 mm sous la surface ; passage de la surface ; nage, toutes les 0,125 s au-dessus de 0,2 m/s, sinon un rond faible toutes les 1,2 s. Un corps qui flottait ne rattrape rien en partant : un seul rond. 64 au plus ; les 12 plus vieux s'effacent d'avance ; une onde vit 9 s, dont 3 à s'éteindre.
- **La carte** : 512 × 512 points sur 16 m, centrée sur le joueur, une passe par image tant qu'un événement vit, zéro sinon. Au pire 262 144 points × 64 événements. Rien n'est gardé d'une image à l'autre : un recentrage déplace la liste.
- **La loi** (Cauchy-Poisson), `r` et `t` depuis l'événement, `a` son rayon : `k = g·t²/4r²`, hauteur `h·a²·g·t²/(4√2·r³) · exp(−k²a²/4) · cos(g·t²/4r)`, amortie par un film en surface (viscosité 10⁻⁶ m²/s). La carte garde la pente exacte de cette hauteur.
- **La gerbe** : `burst_of(vitesse à plat, chute)` donne la force à `splash.gd`. Pour un corps de 15 kg, rien sous 2,1 m/s ; la chute compte entière, la course à 85 %. Un corps plus petit a une gerbe à sa taille, racine cubique de sa masse : hauteur et largeur dans ce rapport, moins de gouttes et plus fines, seuil abaissé d'autant. Réglé par `water_stir.gd` sur chaque émetteur **avant qu'il parte** (`burst(at, force, tune)`) : changer ensuite le nombre de gouttes refait le tampon sans le remplir. Un corps plus lourd garde la même hauteur, mais une gerbe plus large (2,2 fois au plus). Les gouttes gardent 55 % de la vitesse du corps : elles partent avec lui. En sortant de l'eau, il en lève une aussi, réglée sur 60 % de sa vitesse. La nuit, leur lueur et leur matière baissent avec le ciel.

## `touched(kind, at, force, body)`

- `at` est à la surface. `force` va de 0 à 1 : vitesse de l'image d'avant le contact divisée par 5 m/s, pour `enter` et `leave`. La masse se lit dans `body.motor.mass` (kg).
- `enter` à 15 % de la hanche (3 à 12 cm), `leave` à zéro : entre les deux, rien ne part.
- Silence à la pose, au voyage, à la reprise, au changement de corps, au recentrage et quand une nappe apparaît sous un corps, puis pendant 0,4 s.
- `stroke` : un rond sur quatre, soit deux par seconde à la nage. Les ronds, eux, restent toutes les 0,125 s.

## Le branchement

- **`world/open_world.gd`** crée le nœud au chargement, lui donne `_water_over` (mer ou lac, le plus haut ; `-INF` sans eau et là où le sol la dépasse), inscrit le joueur, et chaque image : `daylight` d'après la nuit, puis `follow` après les bêtes. `recentre` avec l'origine, `clear` au voyage. La mort et la reprise refont le moteur du corps : `water_stir.gd` le voit seul.
- **`world/open_herds.gd`** inscrit chaque bête à sa pose et la retire à son départ.
- **`world/open_lakes.gd`** porte deux variantes d'`open_lake.gdshader`. `STIR` lit la carte à la place de l'ancien motif, et ne sert que si `awake` : un corps dans l'eau, ou à moins de 15 m au-dessus. Sinon, la nappe d'avant, sans une lecture de plus. Tous les lacs partagent une matière, donc une variante ; loin du joueur, `STIR` s'arrête à un test, sans lecture.
- Les deux variantes et la gerbe sont compilées pendant le chargement. `under_water.gd` tire la sienne de `STIR` : les ondes se voient aussi d'en dessous.
- **Son** : `touched` va à `audio/ambience/water_touch.gd` (`docs/son/eau-touchee.md`).

## Preuves au 27/12

- Sans fenêtre, avec les réglages d'aujourd'hui : `WATER-STIR`, `UNDER-WATER` et `WATER-TOUCH` `PASS`. **Les deux dernières corrections (gerbe réglée avant son départ, départ de nage) sont à rejouer** par `water_stir_proof.gd`. Les hauteurs de gerbe y sont un tirage qui imite l'émission du moteur, pas des gouttes mesurées.
- Banc d'image : la carte relue suit la formule à 0,00012 près pour des pentes jusqu'à 0,185.
- En jeu, lac `6543,13299` et mer `35523,15248`, 1080p, « élevé », corps de 230 kg : `OPEN WATER: PASS` pour la marche, la nage, le bond, la course, la nuit et deux chutes de 15 m. Au sec, aucun envoi et la nappe d'avant. Marche, course et chutes, en mer comme au lac : une entrée, un son. Au bond, la sortie du corps donne un signal, sans son à elle : `water_touch.gd` la confond avec celle de la tête.
- Quatre bonds filmés image par image : la seule image toute blanche, vue la veille quand le nombre de gouttes changeait après le départ, n'est pas revenue. Le lien est probable, pas démontré.
- En temps réel, son enregistré : 47 brasses, jamais deux à moins de 0,46 s, départs de nage compris.
## Limites

- **La mer n'a pas les ondes** : `open_sea.gdshader` ne lit pas encore la carte. Gerbe, signaux et sons y sont. Reste : la même paire de variantes que le lac.
- **La gerbe reste faite de points blancs** : une couronne de gouttes, pas une nappe d'eau. Un corps lourd en lève une dès le pas, car il marche à plus de 3 m/s. **Une chute de 15 m d'un corps de 230 kg n'éclabousse pas plus** : la force plafonne à la gerbe d'un corps de 15 kg.
- **Tache blanche sous un corps qui bondit** : le reflet du lac garde le ciel là où le corps cache la berge (`open_lake.gdshader`, d'avant ce chantier). À corriger avec les reflets.
- **Les bêtes** remuent l'eau par le même chemin, mais aucune n'est entrée dans l'eau pendant les prises : jamais vu.
- `--water-stir=off` : prouvé par lecture (le shader sans `STIR` est celui d'avant, aucun nœud, aucun son neuf), pas par une paire d'images.
- Contre les pattes, à l'arrêt ou au pas, l'eau reste lisse le temps que les ondes dépassent 9 cm.

- Aucune onde de moins de 9,4 cm (trois points) : le rond d'un coup de langue en fait une dizaine au lieu de 3 à 5.
- Une onde ne rebondit pas, ne contourne rien, et ignore la profondeur.
- **Angle du sillage** : 19 à 20° de 0,7 à 1,1 m/s, mesuré jusqu'à 3,4 s de nage derrière le corps. **Cette borne a été choisie après un échec** : la première mesure allait à 3,9 s et donnait 20,57° à 0,7 m/s. Raison retenue : plus loin, on lit le bout du sillage, fait de ronds qui s'effacent. Sous 0,7 m/s, l'angle n'est pas fiable : ondes trop courtes pour la carte.
- **À faire plus tard** : courir dans l'eau devrait lever une nappe derrière et sur les côtés, à hauteur du dos (photo de course). Aujourd'hui, seulement des ronds : la gerbe n'est donnée qu'à l'entrée et à la sortie.

## Référence

Photos regardées, Wikimedia Commons, non copiées : [marche](https://commons.wikimedia.org/wiki/File:Greven_-_Westeroder_See_25_ies.jpg) et [arrêt dans une eau lente](https://commons.wikimedia.org/wiki/File:Schwerte_-_Liethstra%C3%9Fe_-_Ruhr_02_ies.jpg) (GFDL), [marche au soir](https://commons.wikimedia.org/wiki/File:Dog_in_the_water_(35946856724).jpg) (CC BY 2.0), [course](https://commons.wikimedia.org/wiki/File:Bussloo_;_een_hondenparadijs.jpg) (CC BY-SA 3.0).

- Au pas, des ovales larges et peu nombreux partent à deux ou trois longueurs de corps ; les longs sont dehors, l'eau est hachée contre les pattes. Presque rien ne gicle.
- L'onde ne se voit que par ce qu'elle reflète : douce, sans crête blanche.
- En courant, l'eau part en nappe derrière et sur les côtés, à hauteur du dos ; devant, elle est lisse.
