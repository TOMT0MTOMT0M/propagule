# Le format d'une bouchée et la prise (spec 054)

**Annexe de la [spec 054](054-la-carcasse-entamee.md), figée le 1/01/2027** : banc E0 jugé par le producteur, trois relectures de `dir-son`, mesures de `dir-creatures`. Tenue par `dir-jeu` : elle ne change plus que par un commit annoncé à `dir-creatures`, `dir-monde` et `dir-son`. Rien n'est codé. [P] : valeur provisoire, à régler, donc une constante nommée dans la règle.

## 1. La bouchée, en entiers

| Champ | Type | Sens |
|---|---|---|
| `bone` | `u8`, 0 à 79 | rang dans `creature_core::Layout::segments`, le même dans la table et la pose ; l'os qui porte le plus la peau au point touché. Les os de rendu des voiles sont refusés |
| `along_pm` | `i16` | 0 au début de l'os (côté parent), 1000 à son bout ; déborde des deux côtés (croupe, museau, poitrail), entre les deux bornes que la table donne |
| `turn_pm` | `u16`, 0 à 999 | tour autour de l'os, corps au repos. Tronc et cou : 0 vers le dos, 250 le flanc gauche, 500 le ventre, 750 le flanc droit. Os presque vertical (pattes) : 0 vers l'avant, 250 vers la gauche, 500 vers l'arrière, 750 vers la droite. Une seule fonction de `creature_mesh` donne ces directions |
| `at_mm` | `[i16; 3]`, ±20 000 | centre de l'empreinte de la bouche (pas de la lanière) : le point touché sur la peau au repos, dans le repère de `rest`. **Toute distance entre deux places se lit là**, au carré, en entiers. Refusé trop loin du point que la table donne pour `bone`, `along_pm`, `turn_pm` : 100 mm, ou un tiers de l'épaisseur du corps à cet endroit, le plus grand des deux [P, E1 mesure l'écart] |
| `way` | `[i8; 3]` | direction de la gueule, à plat sur la peau au repos, même repère que `at_mm`, longueur 127. La règle et le shader lisent ainsi la même chose : écart le long de `way`, et écart en travers. **`aim` peut le tourner** vers le long de l'os, du plus petit angle qui garde la lanière sur la peau (au bout, la peau n'a pas tourné de plus de 60°), 40° au plus [P] : en travers d'un corps rond, elle passerait dans le vide. Au-delà, la lanière raccourcit, et le volume passe en profondeur puis en largeur. La tête suit ce sens, et l'image ne coupe jamais une lanière d'elle-même |
| `wide_mm`, `long_mm` | `u16` | largeur de la mâchoire ; longueur de gueule engagée, de la lèvre à la commissure |
| `tear_mm` | `u16` | la lanière : longueur arrachée au-delà de l'empreinte, à l'opposé de `way`, donc vers le mangeur qui recule. 0 : l'empreinte seule |
| `mouth` | `u8` | forme de la bouche : 0 croissant (puma, hyène), 1 sillon (loup, varan), 2 coupe d'incisives (brouteurs, rongeurs, trompes), 3 entaille (becs), 4 trou (tamanoir, tatou, bouche sans crâne). Liste et têtes : `out/essaim/dir-creatures/allure/carcasse/BOUCHES.md` |
| `deep_mm` | `u16` | creux ; 0 : marque de dents |
| `layer` | `u8` | 0 peau, 1 chair, 2 os : **plus de chair ici**, même là où la table s'arrête sans os dessous (paroi du ventre). L'image montre de la viande rouge à 1, de l'os, du sombre et de la membrane à 2 : c'est ainsi que le joueur voit ce qu'il reste à manger [P, planche 3 du 1/01, Producteur] |
| `grip_no` | `u32` | la prise qui l'a faite ou agrandie en dernier |

La règle garde en plus, pour elle, les grammes comptés par bouchée, et pour chaque os sa maigreur, `lean_pm` (voir « Ce qui part se voit »).

**L'empreinte est celle de la bouche du mangeur**, tournée comme la tête à la prise, et la règle la borne au corps : en travers d'un os, elle fait au plus 800 pour mille de l'épaisseur du corps à cet endroit, d'une peau à l'autre [P : à 1 000 rien ne se retourne, à 500 on dirait une tache ; 800 vu sur une patte fine, au soleil, bon]. Le long de l'os, rien ne la borne. De côté, la longueur de gueule est à plat et l'ouverture fait le creux ; de face, l'inverse : E0 dit s'il faut les échanger. Dents et déchirure du bord sont de l'image, tirées du numéro de la carcasse et du rang.

### Ce qui part se voit

Une gueule de 320 g ne montre pas 2 500 g partis. Un prédateur n'emporte pas le volume de sa gueule : **il arrache une lanière**. Une seule fonction fait grandir une bouchée, neuve, remordue ou fondue. Elle reçoit les grammes de la prise et les change en volume. **Un gramme vaut `chair de la table / grammes au départ`**, un seul rapport par carcasse, fixé à la mort : les grammes sont la masse entière de la bête, os et viscères compris, la table ne compte que la chair. Le volume d'un creux se calcule par une seule formule, la même dans la règle et dans le shader, avec un facteur par forme de bouche. L'ordre, pour une bouchée **neuve** :

1. **L'empreinte de la bouche**, au creux que donne l'ouverture. Si elle dépasse à elle seule les grammes, elle est moins profonde.
2. **En longueur** : la lanière s'allonge vers le mangeur, à la largeur de la mâchoire, jusqu'à 2 fois la longueur de la bouche au total, empreinte comprise [P, planche des bouches du 1/01 : au-delà elle se coupe en deux et se lit comme une écorchure] ; **et jamais plus de cinq fois `wide_mm`**, la largeur du creux déjà bornée par l'os (sinon une grande gueule sur une patte fine laisse un coup de fouet), le plus petit des deux [P, Producteur : 872 mm de long pour 78 de large est un coup de fouet, pas une morsure]. L'empreinte, elle, ne se raccourcit pas : une gueule plus longue que cinq fois sa largeur (S49, 436 mm pour 78) la laisse seule, sans lanière. 1,5 fois pour l'entaille d'un bec, et pas de lanière pour le trou (`tear_mm` reste à 0) [P, même planche : un nombre par forme de bouche, réglable]. Elle peut passer sur l'os voisin. Elle s'arrête où la peau ne la porte plus : au-delà de 60° de tour, au bout du corps, ou sur un point posé au sol (`FleshTable::strip`, une seule longueur pour la règle et pour l'image).
3. **En profondeur** : jusqu'au bout de la chair de la table (l'os ; au flanc, les côtes).
4. **En largeur** : jusqu'à une fois la mâchoire, et un quart du tour de l'os [P, même planche]. À une fois, cette étape ne fait rien, sauf pour une bouche plus large qui fond ou remord dans le creux d'une plus étroite. Elle reste écrite, avec sa constante. La planche 3 ne l'a pas rouverte : 24 creux larges d'une mâchoire suffisent à une carcasse vidée, avec la maigreur.

**Remordue ou fondue : profondeur, longueur, largeur.** Sinon la deuxième prise n'allongerait que le bout de la lanière, loin des dents.

**Le reste amaigrit l'os** : `lean_pm`, la part de sa chair **hors des creux** qui est partie. Elle se recalcule à chaque bouchée, sans s'accumuler : 1000 × (parti − creusé) / (départ − creusé), entre 0 et 1000, sans jamais redescendre ; 1000 dès que l'os n'a plus de grammes. `creusé` : la somme des creux de la liste dont c'est le `bone`, même si la lanière passe à côté. L'image rabat la peau vers l'os d'autant, hors des creux, mêlée par les poids de peau pour qu'aucune marche ne se voie entre deux os.

**Creux et maigreur font ensemble les grammes partis.** Toute erreur d'arrondi, de fusion ou de recouvrement disparaît quand l'os se vide. Trois précautions : racine cubique en entiers, jamais `f64::cbrt`, pour que les grammes soient les mêmes partout ; `creusé` borné par la chair de l'os, car une fusion entre deux os peut lui en donner plus qu'il n'en avait ; un os entièrement creusé (départ − creusé = 0) ne divise pas par zéro. Une carcasse vide ne peut donc pas paraître pleine. Plus la lanière porte, moins la maigreur sert : c'est elle qu'on veut voir. Une prise peut ne changer que la maigreur : dans un creux déjà à ses trois bornes, ou sur un os creusé partout qui a encore des grammes.

### La liste : 24 cases

- **Le rang est une case, de 0 à 23, pas un âge.** Remplacée ou fondue, une bouchée l'est sur place.
- **Mordre dans un creux l'agrandit, sans prendre de place** : il reçoit le volume de la prise, donc descend, puis se prolonge, puis s'élargit. « Dans un creux » : le centre de la prise est dans l'empreinte ou dans sa lanière, écarts lus le long de `way` et en travers.
- **Un creux garde le `way` de sa première prise, et la borne de sa lanière** : remordu ou fondu, il s'allonge dans ce sens-là et jusque-là, même sous une plus grande gueule, et la plaie ne tourne jamais sous les yeux du joueur. La prise, elle, a son propre `way` : c'est celui que la tête suit [P, avec dir-jeu].
- **Ailleurs, une bouchée neuve s'ajoute.** Liste pleine, elle remplace la plus ancienne marque de dents (plus petit `grip_no`) ; sans marque, les deux vraies bouchées les plus proches entre elles, sur le même os et à moins d'un quart de tour, se fondent (à défaut, les deux plus proches), et la neuve prend la case libérée. Le creux est donc toujours sous la gueule.
- **Fondre** : la plus lourde garde place, direction et forme, dans le plus petit rang, et reçoit le volume de l'autre. À égalité, les plus petits rangs.
- **Une marque de dents** ne prend jamais la place d'une vraie bouchée ; liste pleine, elle n'est pas gardée. Elle a la largeur, la longueur et la direction de la gueule.

### Les grammes et le repas

1. **Bouchée de base** : un vingt-quatrième de la masse du mangeur (2 500 g pour 60 kg), avec le réglage Calme et Rude d'aujourd'hui.
2. **Facteur de bouche** : volume de l'empreinte seule, sans la lanière, bornée par le corps **intact** à cette place, sans compter les creux déjà faits, rapporté à la masse du mangeur, divisé par la médiane des mangeurs de chair (une constante, mesurée une fois sur les 21), puis **racine cubique** : brut, il toucherait ses bornes chez 9 d'entre eux, ainsi chez un seul, et les grandes gueules restent les plus rapides. Borné entre la moitié et le double. Un essai garde la constante (médiane entre 0,8 et 1,25) et imprime combien de mangeurs de chair touchent une borne : au-delà d'un quart, la borne cache la bouche, et elle se règle.
3. **Grammes pris** : base × facteur, et au plus ce qui reste. **La faim rendue suit les grammes** : un repas (39 % de la faim) pèse un huitième du mangeur, en une bouchée et demie pour une gueule énorme, en six pour une minuscule. La dernière bouchée, plus petite, nourrit moins.
4. Cela remplace, pour la chair seule, les bouchées par repas tirées de `bite_pm`. **Seul `gave` nourrit** : `Vitals::chew` ne compte plus la chair, sinon la faim compte deux fois.

## 2. Ce que la règle doit savoir des corps

`core_sim` ne dépend pas de `creature_mesh`. Une table en entiers, calculée une fois par espèce sur le corps au repos par `dir-creatures` (E), entre par `Hunt`, donnée par le pont quand l'espèce prend corps.

**Du mangeur**, bêtes et joueur : `jaw_mm` (écart des deux flancs sur la ligne des lèvres, au tiers avant de la bouche, celui qui mord : S15 180 mm, S47 165, S49 78, S03 66, S21 42 sur la planche), `mouth_mm` (de la lèvre à la commissure), `gape_mm` (ouverture, celle de la mâchoire et non le réglage d'image `GAPE_DRESSED`), `mouth` (forme). `HeadType::gape_pm` n'est pas une longueur : ne jamais le lire comme `mouth_mm`. Elle change quand la tête du joueur change.

**De la carcasse, par os** :
- numéro du parent, `length_mm`, `bone_mm` (rayon de l'os), les deux bornes de `along_pm` ;
- `flesh_cm3` : sa chair, sans double compte entre voisins ;
- `thick` : écailles, ou cuirasse de 3 mm ou plus (`armor_mm`) à cet os ;
- 40 points, 5 places réparties entre les bornes sur 8 secteurs. Pour chacun : la chair entre la peau et l'os en mm (au flanc, jusqu'aux côtes : aucune cavité ne s'ouvre), sa place sur la peau au repos (`[i16; 3]`), la normale de la peau à cet endroit (`[i8; 3]`, longueur 127, nulle sans peau : la lanière en a besoin pour savoir où la peau tourne, la déduire des points voisins ne donne la bonne longueur qu'une fois sur deux sur un gros corps), et pour chaque flanc couché, s'il est contre le sol (sol plat).

**De la carcasse, entière** : l'encombrement du corps couché, **pattes et queue comprises** (`lying_frame` ne compte aujourd'hui que le tronc et la tête) : douze distances autour du centre, une par 30°, par flanc couché ; la règle interpole.

**Les grammes sont répartis à la mort entre les os**, au prorata de `flesh_cm3`. Une bouchée prend sur l'os mordu, puis sur ses voisins, en traversant les os sans chair (attaches d'épaule et de hanche), sinon une patte resterait coupée du tronc. Pas de table, pas de prise. Un os sans point libre donne ses grammes aux bouchées des os voisins. Grammes et chair s'épuisent ensemble.

## 3. La prise

Une seule horloge, celle de la règle. Un à-coup : 900 000 µs, sans hasard, compté depuis le début de la prise ; le reste d'une image passe à l'à-coup suivant.

1. **`aim(mangeur, carcasse, place)`** rend la place corrigée, sans rien commencer. Une place vidée, ou contre le sol, glisse vers le point le plus proche où il reste de la chair, hors du sol ; à égalité, le plus petit os, puis le plus petit point. Un os qui a encore des grammes se mord toujours, même couvert de creux. Une fois la place choisie, sur de la peau neuve, `way` y cède (§ 1) ; `grip` n'y touche plus. La gueule descend vers cette place, et l'état dit « la gueule y va » : l'horloge ne part pas encore. La place est celle de la bouche, le milieu des lèvres, et non le bout du nez.
2. **`grip(mangeur, carcasse, place)`** part **quand les dents touchent**, jamais à l'appui. Elle vérifie distance, cap, régime, chair restante et repos du mangeur, et fixe le nombre d'à-coups, de 1 à 4 (règle 8).
3. **L'état**, à chaque pas : `grip_no` (croît toujours), `eater`, `carcass` et son `day`, place corrigée et `way`, `tug`, `tugs`, `pull_pm` (0 à 1000 dans l'à-coup), et, fixés au départ de la prise, `layer` (ce qu'il y a sous les dents : 0 peau, 1 chair, 2 os) et `thick` (celui de l'os mordu ; il ne compte que si `layer` vaut 0), que le son lit ; et `wide_mm`, `long_mm`, `mouth`, l'empreinte que pose la gueule, déjà bornée par l'os : la peau que l'image étire. Le geste, la peau qui s'étire et le ressort n'ont pas d'autre minuterie.
4. **Deux fins seulement, une fois chacune** : `gave`, avec le rang de la bouchée et la longueur arrachée par cette prise (celle du lambeau tenu dans la gueule), les grammes partent et le mangeur est nourri au même pas ; ou `let_go`, avec le rang de la marque ou -1. Refus, carcasse vidée ou disparue, touche relâchée, coup reçu, mort : ce sont des `let_go`. Un `let_go` ramène la tête, sans mâcher ni avaler. La dernière fin de chaque mangeur reste lisible jusqu'à sa prise suivante.
5. **Entre la fin d'une prise et la suivante du même mangeur : 3 s au moins**, affiché ou non [P]. Sur la chair, le geste mâche et avale dans ce temps, sans regarder autour à chaque fois.

Au même pas, l'ordre est celui de l'instant exact, puis du plus petit numéro de mangeur.

`feeding.gd`, sorte `&"chair"` : plus de durée au hasard ; il reste dans `PULL` jusqu'à `gave` ou `let_go`, et `stop()` doit pouvoir l'en sortir. Sans signal branché (la rive, `film.gd`), la chair cède après un à-coup.

**Une carcasse, c'est un numéro et un jour** : le numéro d'une bête ressert quand elle revient. Pour chaque carcasse : la liste, `left_pm` (chair qui reste, de 1000 à 0), `lean_pm` par os, et un compteur unique pour tout `Hunt`, qui ne repart jamais. La liste part entière quand le compteur a bougé ; un arrivant la lit et ne rejoue aucune rupture. Vingt-trois octets par bouchée sur le réseau, `grip_no` compris, et un par os pour la maigreur : environ 700 pour 24 bouchées et 80 os, avec l'en-tête : sous les 1 100 d'un message de l'hôte.

## 4. Ce que cela donne en temps, pour une bouche ordinaire

Première bouchée : 1,8 s de traction ; les suivantes dans le même creux : 0,9 s ; 3 s entre deux. **Du creux (40 %) au ventre plein : environ 20 s.** Peau épaisse : 2,7 s pour ouvrir. Une bouchée de base sous un deux-centième de la carcasse (500 kg pour 60 kg, de 250 à 1 000 selon la bouche) : 0,9 s de plus chaque fois. Gueule énorme : 12 s au lieu de 20 ; bouche minuscule : 39 s. Si c'est pénible en jeu, remonter le bas de la borne à 0,7 (28 s) [P].

## 5. La conduite des bêtes et la portée

- **Qui appelle** : pour une bête, `Herds::step`, qui tient déjà `Hunt` ; pour le joueur, le pont. Mêmes appels, mêmes règles.
- **La place d'abord** : `mind.rs` décide que la bête mange, la fiche dit « place attendue », l'écran pose la gueule, le pont donne la place. Elle renonce quand son geste signale un raté, ou après 12 s sans place, mâcher et avaler non comptés [P].
- **`any_place(mangeur, carcasse)`** : la place la plus charnue du côté du mangeur, hors du sol, sans tirage. Pour une bête sans corps posé, et pour le joueur si sa gueule renonce à portée, avec les mêmes à-coups.
- **La portée** : du bout du museau (`Shape::front`) au bord du corps couché. Pour prendre : `REACH`, comme la morsure, plus 0,6 hauteur de hanche, car le cou se tend ; cap à moins de `SPREAD`. Pour garder : une fois et demie cette portée, sans regarder le cap.
- **`nearest_flesh(de, à tant de mm au plus)`** : numéro, jour, place, cap, côté, encombrement couché et grammes de la plus proche où il reste de la chair ; à égalité, le plus petit numéro.
- **Plusieurs mangeurs** : une prise chacun. Si un autre prend la dernière chair, les autres prises finissent par `let_go`, sans marque.
- **`let_go(mangeur)`** : à appeler quand il fuit, menace, meurt ou s'éloigne. La règle lâche aussi d'elle-même hors de portée.
- **`Hunt` garde, à côté de `Carcass` et sans changer ce type** : les pas écoulés depuis la mort, les grammes au départ, les bouchées. (Le nom `Bite` est déjà pris par la morsure.)
- **Le pont rend par carcasse** : numéro, jour, espèce, place, cap, côté, graine, `left_pm`, liste, compteur.

## 6. À plusieurs, plus tard (spec 038)

Le client propose la place ; le serveur vérifie portée, régime, cadence, et que le point est sur la peau. L'hôte seul calcule la table : le maillage diffère d'un PC à l'autre. Rien à écrire dans `protocol` maintenant.
