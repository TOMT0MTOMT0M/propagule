# Plonger comme une caméra à dôme

**Statut** : idée notée le 01/01/2027, à ne pas lancer. Matière pour une spec. Rien n'a été essayé en jeu.

**L'idée de Tom** : « quand le joueur va dans l'eau et décide d'aller SOUS l'eau, on fait une transition troisième personne vers FPS ; au moment où la tête commence à plonger dans l'eau on rapproche la caméra des yeux, baisse du FOV ; pour l'effet de transition je veux qu'on fasse comme les caméras professionnelles aquatiques : elles sont dans une bulle de plastique, donc on voit la séparation entre l'eau et l'air ; il faudra rendre ça réaliste, procédural et avec de bons timings. »

**En une phrase** : on simule le dôme lui-même, une sphère autour de l'œil. Chaque pixel sort de la sphère au-dessus ou au-dessous de l'eau : ce seul test donne la ligne, les deux moitiés et le trou dans la nappe, sans objet devant la caméra.

D'où vient chaque point :
- **[lu]** : page ouverte et résumée par l'outil de lecture ; **[résultat]** : seulement l'extrait d'un moteur de recherche.
- **[code]** : lu dans le dépôt au 01/01/2027 (les numéros de ligne bougeront).
- **[calcul]** : chiffre calculé pour cette note, pas mesuré.
- **[avis]** : mon jugement, non essayé.

## 1. Le réel

**Pourquoi un dôme.**
- Un hublot plat grossit tout sous l'eau : 33 % selon [Ikelite](https://www.ikelite.com/blogs/buying-guides/when-to-use-a-dc-series-dome-port), 25 % de focale en plus selon [Hydroflex](https://www.hydroflex.com/flat-and-dome-lens-ports), avec distorsion et franges de couleur vers les bords [lu].
- Le dôme ne grossit pas et garde l'angle de l'objectif : la lumière le traverse droit [lu, Hydroflex]. Cela suppose l'objectif au centre de la sphère.
- Trop avancé dans le dôme, l'objectif se remet à grossir sous l'eau : ×1,07 au quart du rayon, ×1,14 à la moitié, ×1,33 contre la vitre, comme un hublot plat [calcul].
- Sous l'eau, le dôme forme une image virtuelle proche. L'infini tombe à trois rayons devant la vitre [calcul] ; le photographe A. Rikardsen parle de [30 à 40 cm](https://www.canon.co.uk/pro/stories/audun-rikardsen-split-level/) [résultat].

**Ce qu'on voit à la ligne d'eau.**
- **Le ménisque** : l'eau remonte sur la vitre en bourrelet, 3,9 mm au plus contre une paroi mouillée [calcul]. Il est plus fin sur un grand dôme et par eau calme ([DAN](https://dan.org/alert-diver/article/ten-tips-for-stunning-splits/), [DAN, interface](https://dan.org/?p=28287)) [lu]. Bande sombre à liseré clair : [avis], à vérifier sur photos.
- **Les vaguelettes** : vues de si près, elles paraissent exagérées ; un grand dôme lisse la ligne ([Backscatter](https://www.backscatter.com/reviews/post/Underwater-Split-Photography-Tips-A-View-Of-Two-Worlds)) [lu]. Une ligne courbe dit le mouvement, une ligne droite le calme [lu, Ikelite].
- **La netteté** : haut et bas n'ont pas la même mise au point ; on ferme à f/16 ou plus pour tenir les deux [lu, DAN, Backscatter]. Une moitié légèrement molle est donc vraie.
- **La lumière** : le ciel est souvent plusieurs crans plus clair que l'eau ; les photographes posent un filtre dégradé de 4 crans ([DivePhotoGuide](https://www.divephotoguide.com/underwater-photography-special-features/article/big-dome-split-shots-over-unders)) [lu].
- **La fenêtre de Snell** : tout le ciel tient dans un cône de 97° [calcul ; 96° chez DAN]. Autour, la surface est un miroir du fond.
- **Les couleurs** : à 5 m, l'eau pure garde 96 % du bleu (450 nm), 75 % du vert (550 nm), 18 % du rouge (650 nm) [calcul sur [Pope et Fry 1997](https://omlc.org/spectra/water/data/pope97.txt), lu]. Un lac trouble mange aussi le bleu.

**À la sortie** : les gouttes sont le premier défaut de ces images. On mouille le dôme juste avant la prise, pour filmer à travers un film d'eau qui ruisselle avant de se rompre en perles [lu, Backscatter, DAN]. À l'entrée, des bulles collées à la vitre qui filent vers le haut : [avis], aucune source trouvée.

**Plans à regarder** (pour l'œil, sans rien recopier) :
1. *Planet Earth III*, le léopard de mer et les manchots papous : corps qui ondule sous l'eau, tête à la surface, dôme de 10 pouces ([Definition](https://definitionmagazine.com/features/on-location)) [lu].
2. *Blue Planet II*, les morses sur la glace : « Megadome » de 24 pouces, fait pour voir et garder nets les deux mondes ([IBC](https://ibc.org/production/going-deep-the-making-of-blue-planet-2/2423.article)) [résultat ; la page ne répondait plus].
3. David Doubilet, les raies de North Sound, Grand Caïman : raies dessous, nuages dessus ([NPR/KQED](https://kqed.org/science/1977273/a-photographer-marries-the-worlds-above-and-below-the-water-in-a-single-frame)) [résultat]. La référence d'une ligne calme.

**Aucune source ne donne la durée d'un passage de surface.** Les durées plus bas sont des choix ; les comparer image par image au plan 1 avant d'écrire la spec.

## 2. Comment les autres le font

| Technique | Source | Ce qu'on en garde | Licence |
|---|---|---|---|
| **La sphère du caisson** : trou dans la nappe selon la distance à la caméra, lamelle d'eau courbée au bord | [M. Upītis, 2021](https://threadreaderapp.com/thread/1436224325149995008) [lu] | l'idée centrale de cette note ; il conseille lui aussi les photos réelles, pas les jeux | aucune : idée seulement |
| **Bande posée sur le plan proche**, qui suit la fonction des vagues, rendue au quart de résolution | [Staggart Creations, 2021](https://threadreaderapp.com/scrolly/1411339746828226561) [lu] | le masque lissé que les autres effets relisent | aucune : idée seulement |
| **Masque par pixel, brouillard plein écran** entre la transparence et le post-traitement ; ménisque : trois lectures du masque, ×0,9 chacune | [Crest](https://crest.readthedocs.io/en/4.23.0/user/underwater.html) [résultat], [code](https://raw.githubusercontent.com/wave-harmonic/crest/master/crest/Assets/Crest/Crest/Shaders/Underwater/UnderwaterEffectShared.hlsl) [lu] | l'ordre des passes ; code Unity, à relire, pas à porter | [MIT](https://raw.githubusercontent.com/wave-harmonic/crest/master/LICENSE) [lu], pour ce dépôt |
| **Ligne d'eau pour Godot 4** : quad plein écran, hauteur du point vu comparée au niveau | [McSpider](https://mcspider.codeberg.page/godot-waterline-shader.html) [lu] | teste le décor et non l'objectif : ce n'est pas notre ligne | 0BSD selon l'article, sauf `calcY` (CC BY-SA : à écarter) ; rien d'affiché sur le dépôt |
| **Houle par FFT pour Godot 4** | [GodotOceanWaves](https://github.com/2Retr0/GodotOceanWaves) [lu] | rien pour la ligne d'eau ; utile si la mer prend un jour du relief | [MIT](https://raw.githubusercontent.com/2Retr0/GodotOceanWaves/main/LICENSE) [lu] |
| **Gouttes sur l'objectif** | [godotshaders](https://godotshaders.com/shader/rain-drops-on-screen-notexture/) [lu] | le principe : grille, hasard par case, normale, image décalée | CC BY 3.0 : **hors de notre liste**, à réécrire |

Aucun projet Godot 4 trouvé qui réunisse ligne, ménisque et deux moitiés. Aucune conférence GDC ou SIGGRAPH trouvée sur ce point précis. Le code sera à nous ; il est court.

Côté moteur : un [`CompositorEffect`](https://docs.godotengine.org/en/stable/classes/class_compositoreffect.html) peut passer après la transparence et avant le post-traitement [lu]. L'interface est marquée expérimentale, mais le jeu s'en sert déjà.

## 3. Ce qui existe chez nous [code]

**La caméra.** `godot/world/open_camera.gd` étend `godot/shore/shore_camera.gd` ; tout se joue dans `follow` (284 à 405).
- Champ vertical 58°, soit 89° à l'horizontale en 16/9 ; plan proche 0,05 m, de 0,012 à 0,2 selon la taille (`godot/landscape/walker.gd:52-54`, `:70`).
- Recul : longueur de patte × 3,7 (`REACH`, `fit`, 192) ; sous l'eau ×1,15, ou 0,6 fois l'envergure (329).
- **Trois gestes interdisent aujourd'hui l'œil à cheval** : `_cross_surface` le repousse à 13 cm de la surface (`open_camera.gd:166`, `shore_camera.gd:994`), `_sunk_eye` le tient 20 cm dessous (`open_camera.gd:154`), `_above_ground` 20 cm dessus (`:145`). Il faudra un mode « dôme » qui les lève.
- Regard borné de −1,1 à +0,4 rad (`_tilt`, 426) : +23° ne suffit pas pour lever les yeux vers la fenêtre de Snell.

**L'eau.** La mer et les lacs sont des **nappes plates** : `open_sea.gdshader:2` et `:115` ; les rides ne sont que des normales. La hauteur autour de la caméra est donc un seul nombre, `_water_over` (`godot/world/open_world.gd:937`). Les nappes écrivent la profondeur (`depth_draw_always`).

**Sous l'eau, l'essentiel est fait** : `godot/landscape/under_water.gd` et `docs/systemes/sous-l-eau.md`.
- Voile par la brume du moteur (trois eaux, jour et nuit), envers de la nappe avec fenêtre de 97° (`shaders/under_surface.gdshaderinc`), lentille ondulante, grains en suspension.
- Tout bascule d'un coup pour **tout l'écran** quand l'œil passe la surface (règle B1, spec 032). C'est ce qu'il faut rendre par pixel, le temps du passage.
- Manquent : bulles, rayons, taches de lumière au fond, film d'eau à la sortie. La spec 032 avait rangé l'œil à cheval : « demande une passe plein écran et un changement de caméra : à décider plus tard ».
- `godot/landscape/optics.gd` est déjà un `CompositorEffect` après transparence, avec lecture de la profondeur : modèle à suivre. L'image passe ensuite par FSR 2 (`godot/bake/video.gd:119`).

**La plongée.** Touche Ctrl ou gâchette gauche (`docs/systemes/vivre-dans-le-monde.md`, « Voler et plonger » ; `godot/world/open_moves.gd:82`).
- Règle : `dives` et `sink` dans `crates/godot_bridge/src/walker.rs:603` et `:638`. Il faut plus de 70 % d'air, du souffle et pas pied. Le corps remonte seul sous 20 % d'air. Il peut jaillir hors de l'eau d'un bond.
- L'état lu par l'affichage est `player.motor.under`. Le son bascule avec lui, pas avec l'œil (`open_moves.gd:372`).
- La spec 049 (Strate) ne contient **pas** de touche « plonger », seulement la traversée à la nage. La spec 018 ne dit rien de la caméra.
- Aucune mention d'une vue subjective dans `docs/`.

**Les yeux.**
- Le pont donne la liste `eyes` : os, centre, direction, haut, avant, rayon (`crates/godot_bridge/src/creature.rs:910-919`, type `Eye` dans `crates/creature_mesh/src/coat.rs:53`). Places **au repos**, à porter par la pose de l'os.
- `Creature.eye_point()` (`godot/locomotion/creature.gd:977`, `rig.gd:667`) donne un point vivant, mais c'est l'**origine de l'os** de la tête, ou le haut du mât : la nuque plutôt que l'œil. Bon pour viser, pas pour y poser la caméra.
- Le museau : `Skeleton::muzzle` (`crates/creature_mesh/src/skeleton.rs:155`), lu par `body_plan.gd:86`.
- En surface, la pose de nage garde l'œil et la narine dehors (`buoyancy.gd:20-23`) : « la tête touche l'eau » arrive donc bien après l'ordre de plonger.
- Corps de départ : éventail, dalle, échasses, chapelet (`families.rs:387`). Certains portent leurs yeux sur un mât ou des pédoncules, souvent en plusieurs paires. **La tête n'est pas un morceau séparé** : aucun moyen trouvé de la cacher seule.

## 4. Proposition

### La géométrie du dôme

Sphère de rayon `R` centrée sur l'œil, l'œil à la hauteur `h` au-dessus de l'eau. Pour le regard `d` d'un pixel :

- pixel **mouillé** si `h + R·d.y < w(azimut, temps)`, où `w` est la petite vague sur la vitre ;
- la nappe est **effacée à moins de `R` de l'œil** (un rejet dans les deux shaders). Le fond se voit alors par la moitié mouillée même quand l'œil est encore au-dessus. C'est exact, pas une ruse : entre l'œil et la vitre, il y a de l'air.

Deux suites utiles [calcul, avis] :
- le passage de la nappe d'en haut à celle d'en dessous reste à `h = 0`, comme aujourd'hui. Une nappe plate ne se voit jamais des deux faces à la fois ;
- à 50° de champ, la ligne traverse tout l'écran quand l'œil descend de 0,85 `R`. Avec un vrai dôme de 15 cm à 0,5 m/s, cela dure **0,25 s** : trop bref. C'est donc une courbe qui mène `h`, pas la chute du corps.

`R` = 0,20 m pour commencer, jamais moins de trois fois le plan proche. À cette taille, 1 mm d'eau fait 6 pixels en 1080p et le ménisque au plus 22 : lisible sans être un trait de dessin.

**Un shader et une donnée suffisent, sans objet « dôme »** : `h`, `R`, l'amplitude et la phase de la vaguelette. Un objet poserait des soucis de tri, de plan proche et d'ombre. En détail :
1. **Nappes** : rejet à moins de `R`, deux lignes dans chaque shader.
2. **Passe HDR** (`CompositorEffect` après transparence) : pendant le passage, la brume du moteur reste celle de l'air, et la passe pose le voile d'eau sur les seuls pixels mouillés, avec la formule et les réglages d'`under_water.gd`. La ligne sortie de l'écran, le moteur reprend la main. Les deux voiles doivent être identiques à cet instant.
3. **Passe d'écran** (à la place de la lentille d'aujourd'hui, après FSR 2 pour rester nette) : ménisque, léger grossissement, mollesse de la moitié mouillée, bulles, film et gouttes.

**Le rendu de la ligne** : bande sombre bombée, image retournée et serrée dedans, liseré clair côté ciel, épaisseur qui varie de moitié. Vaguelette : somme de trois ou quatre sinus, 3 à 5 mm au calme ; à l'entrée un clapot de 20 à 30 mm qui s'éteint en 0,4 s ; un peu plus par vent fort. Grossissement ×1,07 côté eau : c'est le décrochement des objets à la ligne qui fait croire au dôme.

### L'entrée : 1,6 s

Départ : `motor.under` devient vrai, c'est-à-dire Ctrl **et** plongée acceptée par la règle. Ni la nage en surface ni une vague ne déclenchent rien.

| Temps | Durée | Ce qu'on voit | Pourquoi cette durée [avis] |
|---|---|---|---|
| A. Approche | **0,45 s** | l'œil passe au-dessus du dos et de la tête, puis se pose aux yeux, sans traverser le corps ; champ de 58 à 54° | d'après la règle, la tête atteint l'eau vers 0,4 à 0,7 s [calcul] |
| B. Ligne d'eau | **0,70 s** | la ligne monte du bas au haut de l'écran, lente au milieu : 0,3 s environ dans le tiers central ; champ de 54 à 50° ; clapot, bulles | assez pour lire les deux mondes, comme le plan 1 ; à caler dessus |
| C. Installation | **0,45 s** | dernières bulles, l'œil rejoint la tête, le voile prend toute sa place | la vue ne doit plus bouger toute seule |

- **Le joueur garde toujours la main** : direction et regard répondent pendant les trois temps. Aucune cinématique.
- **Baisse du champ** : 58 à 50°, soit 89 à 79° à l'horizontale. En dessous, on perd les dangers de côté. Les vrais plans mi-eau sont faits au **très grand angle** : la baisse est un choix de Tom pour l'effet d'entrée dans la tête, pas une vérité d'optique. À juger sur deux essais, 50° et 58°.
- **Le décalage avec le corps** est le vrai nœud. Pendant que l'œil reste à la surface, le corps descend : 0,3 à 1,9 m en 1 s pour une vitesse sous l'eau de 1 à 3 m/s [calcul]. Première version : l'œil rattrape en C. Si cela se sent, demander une **bascule** dans la règle, environ 0,6 s où le corps pique du nez avant de descendre, comme un vrai plongeur. C'est une règle de jeu : `walker.rs`, `sim-dev`, décision à noter.

### Sous l'eau

- **Place de l'œil** : milieu de la première paire d'yeux, portée par la pose, avancée jusqu'au front. Position lissée ; **orientation donnée par le joueur, jamais par l'os de la tête**, horizon droit.
- **Le corps** : caché à l'image et gardé en ombre, dès que l'œil est à moins d'un rayon de tête. Le museau visible en bas de l'image est plus beau mais demande de découper le maillage : seconde marche.
- **Regard** : ouvrir la borne haute vers +1,3 rad.
- **Visibilité** : le voile était allégé pour garder le corps lisible (`BODY_KEPT`). L'œil dans la tête, cette borne ne joue plus et l'eau redevient plus trouble, à revoir au lac et en vasque.

### La sortie : 1,5 s, puis les gouttes

| Temps | Durée | Ce qu'on voit |
|---|---|---|
| D. Ligne d'eau | **0,50 s** | elle redescend, plus vive qu'à l'entrée |
| E. Film | **0,30 s** | l'eau ruisselle en nappe du haut vers le bas, l'image coule et s'éclaircit ; on reste aux yeux |
| F. Recul | **0,70 s** | retour derrière le corps, champ de 50 à 58° |
| Gouttes | jusqu'à **2,5 s** après D | cinq à douze perles qui glissent et s'effacent, jamais au centre, pendant le recul |

Pas d'aller-retour nerveux : si l'on replonge avant F, on repart de l'état courant. Bond hors de l'eau : D en 0,25 s, puis E et F en même temps. Mort, voyage, sauvegarde, pause photo : coupe franche, tout est rendu (règle B9).

### Ce qu'il faut mesurer

Coût attendu : deux passes plein écran pendant 1,6 s, puis celle de l'écran seule. Sur la 3060 Ti en 1080p, je m'attends à bien moins d'une milliseconde pour les deux [avis, aucune mesure]. À la toute fin (décision 119) : temps carte des deux passes, première image du passage (compilation : tout préparer dans `warm()`), pire cas lac de nuit en « élevé ».

## 5. Pièges

- **Mal de mer.** La [règle 117 d'Xbox](https://learn.microsoft.com/en-us/gaming/accessibility/xbox-accessibility-guidelines/117) demande de pouvoir couper les mouvements de caméra automatiques, de régler le champ et de choisir la vue [lu]. Donc : aucun roulis, houle de la tête bornée à 1 ou 2 cm, et un réglage « Vue sous l'eau : aux yeux / derrière le corps ». « Réduire les secousses » (`calm_shake`) coupe clapot et houle.
- **Corps difficiles.** Long cou : l'œil part loin du corps, le trajet A s'allonge. Yeux de côté, sur mât ou en trois paires : vue toujours vers l'avant du corps. Sans yeux : le museau. Ailes ou pattes devant l'œil : à voir sur les quatre corps. Très petit corps : `R` et vaguelette à réduire.
- **Jouer aux yeux.** On perd de vue son corps, ses bulles d'air et qui le suit. Une attaque de dos devient injuste : à voir avec `dir-jeu`.
- **Eau peu profonde.** Il faut assez de fond pour `R` et le plan proche, sinon rester en troisième personne.
- **Lac, mer, vasque.** Trois voiles déjà réglés. La vasque est si trouble que la moitié basse sera un mur brun.
- **La nuit.** Deux moitiés sombres : la ligne se perd. Liseré éclairé par la lune, avec un plancher de clarté.
- **Vagues fortes.** Sans relief sur la nappe, seule la vitre bouge. Si la mer prend du relief, la même fonction devra servir à la nappe et au dôme.
- **FSR 2** n'a pas de vecteur de mouvement pour la ligne : risque de traînée sur le bord du voile. Le ménisque, dessiné après, doit la couvrir.
- **Ce qui suit le corps** : flou de mise au point (`lens.gd`), flou de mouvement (`optics.gd`), herbes qui s'écartent et double sous la nappe (`show_body`) supposent un sujet **devant** l'œil. À couper aux yeux.
- **Son.** L'étouffement doit suivre la ligne, pas l'ordre de plonger (`dir-son`).
- **Multijoueur.** Rien à transporter : affichage seul. Les amis voient le corps plonger comme aujourd'hui.

## 6. Par où commencer

1. **Essai sans plongée** : l'œil posé à `h = 0` sur un lac calme, en image fixe. Nappe trouée, deux moitiés, ménisque. Si cette image n'est pas belle contre les plans 2 et 3, on s'arrête là.
2. **Première version** : A, B, C, D, E et F, corps caché, lac et mer, jour et nuit, réglage de confort. Sans : gouttes, museau visible, bascule dans la règle, vasques réglées, mer formée.
3. **Seconde marche** : gouttes, bulles soignées, bascule du corps, museau, mollesse entre les moitiés, taches de lumière au fond.

La preuve d'aujourd'hui (`under_water_proof.gd`) contrôle la bascule d'un coup : la règle B1 et cette preuve devront changer avec la spec.

## 7. Questions pour Tom

1. Sous l'eau, reste-t-on aux yeux **tout le temps** (compris ainsi ici), ou seulement pendant le passage ? Une touche pour reprendre la vue de derrière ?
2. Le champ baisse-t-il pour toute la plongée, ou seulement pendant l'entrée ?
3. Voit-on un bout de son museau ?
4. Accepte-t-on que le corps mette une demi-seconde de plus à descendre, pour que l'œil et la tête passent l'eau ensemble ?
5. Boire ou nager la tête au ras de l'eau : toujours en troisième personne (proposé ici) ?

## 8. Réponses de Tom (01/01/2027, vers 14 h 10)

1. **Aux yeux tout le temps, sous l'eau.** « Ça gardera un côté un peu effrayant, vu qu'on aura des créatures marines. » Pas de touche pour reprendre la vue de derrière.
2. **Le champ reste baissé pendant toute la plongée.**
3. **On ne voit pas son museau.**
4. **Le corps peut mettre une demi-seconde de plus à descendre, si c'est logique** : à justifier par le geste (la tête bascule, puis le corps suit), pas par un simple délai.
5. **Boire ou nager la tête au ras de l'eau reste en troisième personne.**

Conséquence pour la spec à venir : la vue aux yeux sous l'eau est un choix d'ambiance (la peur de ce qui vient de derrière et d'en dessous), pas seulement une transition. Le confort (mal de mer, longs cous, yeux sur mât) est donc une règle de la première version, pas une retouche.
