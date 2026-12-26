# L'eau qui réagit

Spec [032](../specs/032-eau-qui-reagit.md), étape 1. État au 26/12/2026 : le cœur est écrit et prouvé hors du jeu, **rien n'est branché dans le jeu**. Rendu seulement, aucune règle ne lit les ondes.

| Fichier | Rôle |
|---|---|
| `godot/landscape/water_stir.gd` | événements, gerbe, signal `touched`, carte des pentes |
| `godot/landscape/shaders/water_stir.gdshaderinc` | `water_stir(place, largeur d'un pixel)` : la pente à ajouter à la normale, une lecture |
| `godot/landscape/water_stir_proof.gd` | preuve sans fenêtre ; `-- --view=<dossier>` : banc d'image |

## Ce qu'il fait

- **Un appui = un événement** : place, âge, rayon, hauteur. Pied à plus de 15 mm sous la surface ; passage de la surface ; nage, toutes les 0,125 s au-dessus de 0,2 m/s, sinon un rond faible toutes les 1,2 s. 64 au plus ; les 12 plus vieux s'effacent d'avance ; une onde vit 9 s, dont 3 à s'éteindre.
- **La carte** : 512 × 512 points sur 16 m, centrée sur le joueur, une passe par image tant qu'un événement vit, zéro sinon. Au pire 262 144 points × 64 événements. Rien n'est gardé d'une image à l'autre : un recentrage déplace la liste.
- **La loi** (Cauchy-Poisson), `r` et `t` depuis l'événement, `a` son rayon : `k = g·t²/4r²`, hauteur `h·a²·g·t²/(4√2·r³) · exp(−k²a²/4) · cos(g·t²/4r)`, amortie par un film en surface (viscosité 10⁻⁶ m²/s). La carte garde la pente exacte de cette hauteur.
- **La gerbe** : `burst_of(vitesse à plat, chute)` donne la force à `splash.gd`. Pour un corps de 15 kg, rien sous 2,1 m/s ; la chute compte entière, la course à 85 %. Un corps plus petit a une gerbe à sa taille, racine cubique de sa masse : hauteur et largeur dans ce rapport, moins de gouttes et plus fines, seuil abaissé d'autant. Réglé depuis `water_stir.gd` sur les émetteurs que `splash.gd` vient de créer. Un corps plus lourd garde la gerbe entière.

## `touched(kind, at, force, body)`

- `at` est à la surface. `force` va de 0 à 1 : vitesse de l'image d'avant le contact divisée par 5 m/s, pour `enter` et `leave`. La masse se lit dans `body.motor.mass` (kg).
- `enter` à 15 % de la hanche (3 à 12 cm), `leave` à zéro : entre les deux, rien ne part.
- Silence à la pose, au voyage, à la reprise, au changement de corps, au recentrage et quand une nappe apparaît sous un corps, puis pendant 0,4 s.
- `stroke` : un rond sur quatre, soit deux par seconde à la nage. Les ronds, eux, restent toutes les 0,125 s.

## Brancher

`level(place)` rend la surface de l'eau la plus haute (mer, lac, vasque), et `-INF` sans eau **et là où le sol la dépasse** : sans cela toute côte basse passerait pour de l'eau. Appeler `follow` après le mouvement des corps, `recentre` avec le décalage, `clear` au voyage et à la reprise, `daylight` avec la clarté du ciel. `awake` et `woke` disent quand une nappe doit prendre la variante avec ondes.

## Preuves au 26/12

- Sans fenêtre : `WATER-STIR: PASS`. Les hauteurs de gerbe y sont un tirage qui imite l'émission du moteur, pas des gouttes mesurées.
- Banc d'image, 1080p, ciel uni, corps en ellipsoïdes : `WATER-STIR: PASS` ; la carte relue suit la formule à 0,00012 près pour des pentes jusqu'à 0,185.
- Images : `out/essaim/dir-monde/ondes/vues/`. **Jamais vu dans le vrai lac, ni avec une vraie créature, ni de nuit.**

## Limites

- **Au pas, l'eau reste lisse contre les pattes** : un rond ne se voit qu'à 0,3 m derrière elles, le temps que ses ondes dépassent 9 cm. Les photos y montrent une eau hachée.
- **L'entrée en courant est maigre** : quelques gouttes en bâtonnets, embruns invisibles sur le banc. Cela tient à `splash.gd` à sa force plancher.

- Aucune onde de moins de 9,4 cm (trois points) : le rond d'un coup de langue en fait une dizaine au lieu de 3 à 5.
- Une onde ne rebondit pas, ne contourne rien, et ignore la profondeur.
- **Angle du sillage** : 19 à 20° de 0,7 à 1,1 m/s, mesuré jusqu'à 3,4 s de nage derrière le corps. **Cette borne a été choisie après un échec** : la première mesure allait à 3,9 s et donnait 20,57° à 0,7 m/s. Raison retenue : plus loin, on lit le bout du sillage, fait de ronds qui s'effacent. Sous 0,7 m/s, l'angle n'est pas fiable : ondes trop courtes pour la carte.
- **À faire plus tard** : courir dans l'eau devrait lever une nappe derrière et sur les côtés, à hauteur du dos (photo de course). Aujourd'hui, seulement des ronds : la gerbe n'est donnée qu'à l'entrée.

## Référence

Photos regardées, Wikimedia Commons, non copiées : [marche](https://commons.wikimedia.org/wiki/File:Greven_-_Westeroder_See_25_ies.jpg) et [arrêt dans une eau lente](https://commons.wikimedia.org/wiki/File:Schwerte_-_Liethstra%C3%9Fe_-_Ruhr_02_ies.jpg) (GFDL), [marche au soir](https://commons.wikimedia.org/wiki/File:Dog_in_the_water_(35946856724).jpg) (CC BY 2.0), [course](https://commons.wikimedia.org/wiki/File:Bussloo_;_een_hondenparadijs.jpg) (CC BY-SA 3.0).

- Au pas, des ovales larges et peu nombreux partent à deux ou trois longueurs de corps ; les longs sont dehors, l'eau est hachée contre les pattes. Presque rien ne gicle.
- L'onde ne se voit que par ce qu'elle reflète : douce, sans crête blanche.
- En courant, l'eau part en nappe derrière et sur les côtés, à hauteur du dos ; devant, elle est lisse.
