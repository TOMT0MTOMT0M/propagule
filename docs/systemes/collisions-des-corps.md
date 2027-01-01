# Collisions des corps : deux créatures ne se traversent pas

Origine : essai de Tom du 26/12 (« il n'y a pas les collisions entre les créatures »), lot K. Monde ouvert seulement (`--world=open`). Le décor a sa page : [collisions-du-decor.md](collisions-du-decor.md) ; la conduite des bêtes, la sienne : [troupeaux.md](troupeaux.md), que ce lot ne change pas.

Règle : `crates/core_sim/src/herds/bodies.rs` (`Bodies::part`). Pont : `HerdSim.part`. Mesure des corps et application : `godot/world/open_bodies.gd`, appelé par `open_herds.gd`.

## La forme d'un corps

Une capsule posée au sol, dans l'axe du cap, mesurée sur les os (`body_plan.gd`). Rien n'est réglé par espèce.

| Mesure | D'où elle vient |
|---|---|
| Demi-largeur | le plus gros os du tronc, ou ce qui y est soudé et dépasse (carapace, flancs, épaules) ; 0,15 hauteur de hanche et 5 cm au moins (une recette sans pattes est valide). Ni pattes, ni voiles |
| Avant | le poitrail ; la tête aussi, si son dessous est plus bas que le dos (un cou dressé n'arrête personne au sol). Elle s'arrête au bout du museau (`plan.muzzle`, lu sur la chair : [chair](creatures-chair.md), « Le bout du museau »), pas au bout de l'os. C'est la tête **au repos** : celle qui charge ou qui mord va plus loin (voir les limites) |
| Arrière | la croupe, sans la queue |
| Hauteur | des pieds au dos : on ne passe pas entre les pattes d'une géante |
| Masse | celle du corps |

**Un coup porte toujours.** Pour la conduite, un coup porte quand les milieux sont à moins des deux demi-longueurs (`Build::radius`, `Player::radius_mm`, queue comprise) plus 0,3 m. Entre le joueur et une bête, la capsule du plus long est donc raccourcie si le contact se faisait au-delà de ces demi-longueurs plus 0,25 m. Entre deux bêtes, rien n'est raccourci.

Mesuré (graine 1, les 52 espèces, arthropodes compris ; `--all`) : la peau dépasse la demi-largeur de 3,8 cm au plus, et reste en deçà de 6,5 cm au plus. C'est la peau du corps entier, carapace et flancs compris, sans pattes, tête, cou, queue ni voiles ; le centième des points le plus au large est écarté. Aucune bête n'est arrêtée hors de portée de son coup.

**Le museau contre un flanc**, mesuré sur les peaux posées : le joueur (corps de naissance) pousse de front, au milieu du corps, chacune des 52 espèces.

| Au-delà du flanc, vu de dessus | Médiane | Au plus |
|---|---|---|
| Crâne et museau | 0,1 cm | 6,5 cm (une bête de 769 kg au flanc bombé) |
| Ce que la tête porte : barbillons, cornes | 7,9 cm | 16,3 cm |

La peau du museau finit au bout de la capsule (0,686 m). Dans la peau du tronc, le crâne entre de 1,9 cm au plus, chez deux espèces ; les barbillons et les cornes entrent chez 37 espèces sur 52, de plus de 5 cm chez 15, de 12,3 cm au plus : c'est la limite qui se verra le plus, surtout de côté (piste : les coucher au contact). Le raccourci d'« un coup porte toujours » ne joue chez aucune des 52 (relevé du 27/12 : faune d'alors, avant compté à l'os ; voir les limites). Hors du tronc (pattes, ailes, tête de la bête : pas distingué), le crâne entre de plus de 5 cm chez 14 espèces, de 21 cm au plus : voir les limites.

## La règle

Une fois par image, avant que les corps n'avancent. Chaque corps annonce son pas, course et glissade ; la règle rend celui qu'il fera. Si deux voisins se rapprochent de plus d'une demi-largeur en une image, le pas est coupé, en quatre au plus : un corps mince et rapide n'en saute pas un autre.

1. **On n'entre pas.** Ce qui, dans les deux pas, enfoncerait un corps dans l'autre est retiré, réparti selon les masses. Le reste du pas demeure : on glisse le long d'un flanc.
2. **Partage.** Part de l'écart que prend un corps : sa part légère `m autre / (m + m autre)`, ramenée de 0,2–0,8 à 0–1. À masses égales, moitié chacun ; au double, 22 % pour le lourd ; **à partir de quatre fois plus lourd, il ne bouge pas** et l'autre fait tout.
3. **On pousse, on n'éjecte pas.** Un corps n'est déplacé par un autre qu'à 1,5 m/s au plus, multiplié par le rapport des masses, jusqu'à 6 m/s à quatre fois, et jamais plus vite que ne vient celui qui pousse, plus 1,5 m/s. Au-delà, c'est celui qui pousse qui ralentit. Poussé contre un troisième qui ne lui cède rien, un corps ne cède plus : celui qui le pousse s'arrête.
4. **Déjà l'un dans l'autre** (naissance, retour de voyage, demi-tour d'un corps long) : on s'écarte à 1,5 m/s, jamais d'un coup.
5. **Pas de tremblement.** On laisse un recouvrement d'un dixième de la plus petite demi-largeur, 5 cm au plus ; moins de 1 mm à corriger : rien.
6. **Le décor l'emporte.** Un corps contre un tronc, une paroi ou le gîte n'est pas poussé dedans : l'autre cède, même plus lourd. Un écart qui mènerait dans une eau de plus de 0,35 patte ou sur une pente de plus de 35° est refusé, et depuis un sol déjà mauvais, tout écart vers un sol pire : ce côté compte 0,3 s comme une paroi, et le corps garde sa propre course. Qui longe un lac, serré par un plus lourd, court encore : c'est le lourd qui s'écarte.
7. **Jamais coincé.** Un corps qui veut avancer, fait moins du quart de son pas (compté à 1,5 m/s au plus : pousser qui cède, même lentement, c'est avancer), et ne peut pas contourner ce qui est devant lui : au bout de 0,7 s il traverse les corps qui l'arrêtaient au début de ce délai, ceux-là seulement, tant qu'il pousse et les touche. Arrêté par un autre avant d'en être sorti, il garde les premiers et y ajoute celui-là. S'il cesse de pousser, il glisse dehors à 1,5 m/s. Ce qui ferme le passage : un décor qu'il touche (sur son chemin, ou dans son dos : c'est voulu), un second corps devant, une eau ou une pente de la règle 6. Un corps dans le dos ne ferme rien, ni un décor qui n'est que tout près. Pour le joueur, deux lourdes côte à côte ferment : on passe après 0,7 s, c'est voulu. Aux essais, à 2 m/s : deux ou quatre bêtes de une fois et demie notre poids cèdent et on ne les traverse pas ; au double, on finit par passer à travers. Pour une bête, d'autres bêtes ne ferment rien, sinon un troupeau qui se presse finirait l'un dans l'autre. Au gîte, il suffit d'être arrêté par une bête.
8. **Hauteur.** Un corps qui vole ne touche rien. Sinon, il faut que les hauteurs (pieds, dos) se recouvrent de plus d'un cinquième du plus petit. Elles se comptent au-dessus du sol de chacun : deux corps posés se touchent, quelle que soit la pente entre eux. On saute par-dessus une petite bête. Si aucun des deux ne pose (plus de 0,3 patte au-dessus du sol), c'est l'altitude qui compte : à la nage, on passe dessous.
9. **Couché.** Le joueur endormi ou mort arrête les autres et ne bouge pas. Une bête figée par le menu de debug aussi.
10. **Aucun dégât**, aucun effet sur la conduite, les coups ni les repas.
11. **Une tête d'un bloc avance sur la morte qu'elle mange** (1/01/2027, `Bodies::lean`, pont `HerdSim.lean_over`). Un corps à cou se penche par-dessus ; sans cou, le museau restait au ras de la peau et la prise manquait de 0,20 à 0,24 hanche. Tant que le repas dure, pour cette morte seulement, la capsule du mangeur s'arrête au poitrail : ce que la tête en dépasse (`Frame.snout`, mesuré par `open_bodies.gd`, nul avec un cou) n'est plus retenu. Le corps n'avance que de ce que la prise demande. Le repas fini, ce droit se referme à 0,3 m/s (`DRAWS_BACK`) : le corps se retire à petits pas, il n'est pas éjecté ; couché sur son repas, il ne se retire qu'en se levant. La croupe, elle, reste entière. `Body::front`, où se lisent la morsure et la prise, ne change pas. Une vivante, une autre morte, un corps à cou : comme avant.

Ordre fixe : paires par numéro croissant, le joueur en dernier, 32 passes au plus : on s'arrête après une passe entière où aucune paire ne dépasse son enfoncement permis de plus de 1 mm. Une paire que personne ne peut écarter les fait donc toutes. L'ordre où l'on donne les corps ne change rien. Deux corps au même point : le plus petit numéro part à gauche de son cap, l'autre à l'opposé.

Flottants : c'est du mouvement ; rien ne se sauvegarde. Places en millimètres du monde, écarts pris au plus court (l'est rejoint l'ouest).

## Dans Godot

`open_world.gd` appelle `_herds.part(step, …)` juste avant les troncs (`open_trunks.gd`), qui gardent le dernier mot.

- **Le joueur** : son départ est décalé, comme contre un tronc ; son élan retombe à ce qu'il avance vraiment (`hold_back`). Juste après les troncs, `step_aside` rend ce décalage à ses pieds, qui font les pas de la poussée. Devant un corps qui ne cède guère (plus de 60 %, ou qui s'écrase lui-même contre plus lourd que nous), sa poussée suit le flanc ; de front, il s'arrête.
- **Une bête** : l'écart devient une vitesse que ses pieds suivent (`Creature._feed_flow`, les petits pas du repas), avant sa pose. Poussée de plus de 0,3 hanche, elle change de touffe ; ne compte que ce qu'elle a bougé.
- Sous 0,15 m/s, les pieds ne suivent pas : le joueur glisse, la bête attend que l'écart grandisse.
- **La glissade sur une pente** est annoncée à la règle, pour tous, et n'est pas comptée deux fois. Ce qu'un corps en retient est rendu à la place, jamais aux pieds : on ne court pas sur place.
- Une bête pas encore dessinée n'arrête rien, et ne naît pas sur le joueur : elle attend que la place soit libre.
- Les pilotes qui mesurent le terrain seul (`run`, `walk`, `lake`) n'ont pas de corps solides, comme pour les troncs.

## Où régler

En tête de `bodies.rs` : `SPLIT` (partage), `GLIDE` (1,5 m/s), `HEAVIEST` (4), `SLACK` (marge), `PINNED` (0,7 s), `DRAWS_BACK` (0,3 m/s). En tête d'`open_bodies.gd` : `FIRM` et `HEAD_ON` (quand la poussée du joueur tourne ou s'arrête), `SHOVED` (changer de touffe) ; les bornes de la demi-largeur sont dans `measure`.

## Contrôler

- Règle : `cargo test -p core_sim bodies` (vingt-trois essais, dont dix bêtes en tas et dix qui se pressent ; pentes de 20 à 35°, versants de 45° qui ferment comme une paroi, 25 à 120 images/s).
- De vrais corps sur un sol plat, sans fenêtre : `--script res://world/open_bodies_proof.gd -- --bodies=bench`. Une scène à la fois : `--only=heavy|light|heap|throng|cornered|rest|nudge|slide`. `--all` (4 min de plus) pose la peau de toutes les espèces d'une faune et la compare à leur capsule. Verdict `BODIES: PASS`.
- Dans le monde, avec de vraies touches et une image par scène (fenêtre) : même script, `-- --bodies=world --out=<dossier> --only=charge|cross|slope|heavy|light` ; `--hill=1..3` choisit une autre pente. Une scène sans contact est un échec. `open_herds.gd` a pour lui un témoin (`witness`) qui récrit les ordres des bêtes ; vide dans le jeu.

## Prouvé, pas prouvé (27/12, 0 h 15)

Prouvé : la règle et les suites, le banc sur 52 espèces, le jeu sans affichage. Dans le monde : une bête quatre fois plus lourde (1080p, « élevé », de profil), une pente de 26°, une vraie charge (elle s'arrête à notre peau, un coup porte corps contre corps), un troupeau croisé (22 images de contact, personne n'en traverse un autre), une bête de 23 kg qui cède, la vie, le vol et la nage (`LIFE`, `MOVES`). Mesuré avant que les arthropodes ne sortent du tirage (décision 202).

Pas prouvé : le coût par image ; le museau d'un corps que le joueur a fait grandir ; un flanc abordé ailleurs qu'en son milieu ; dans le monde, passer à travers après 0,7 s (personne n'y a été coincé, seuls les essais de la règle le montrent).

## Limites

- **Une bête sauvage sans cou sera arrêtée au ras de la morte**, comme l'était la Dalle, et même plus tôt : entre deux bêtes, rien ne raccourcit la capsule. `Bodies::lean` prend n'importe quel mangeur ; il reste à le lui dire (jet des mangeuses).
- La règle 11 n'a été ni essayée en jeu ni lancée : ses cinq essais sont écrits (de `a_head_without_a_neck_leans_over_the_one_it_eats` à `only_a_dead_one_is_leant_over`).
- **Un museau entre encore dans le joueur pendant une charge ou une morsure.** La capsule est celle de la tête au repos ; la bête qui frappe tend le cou et vise notre milieu. Vu en jeu le 01/01 (espèce 15, 337 kg, avant compté à l'os) : bout du nez à 7,2 cm sous notre peau au contact, 18,6 cm en comptant le long de son museau, capsules à 0,6 cm près ; son nez était environ 11 cm devant son museau au repos. Compter l'avant au museau la recule de 8,7 cm : cela ne suffit pas à sortir le nez. Calculé, pas encore rejoué.
- Le raccourci d'« un coup porte toujours » peut rogner un long museau. Mesuré le 01/01, avant compté au museau, contre le joueur de naissance (demi-longueur 1,065 m) : aucune des 52 espèces du monde de la graine 1 ; la plus proche garde 8 cm. Contre un joueur à queue courte (demi-longueur 0,60 m), calculé sur 112 autres tirages : trois, de 18 cm au plus.
- Compter au museau change l'avant de 27 espèces sur 52, de +23 cm au plus (S49). Une tête portée juste à hauteur du dos compte ou ne compte pas, sans milieu : dans une ancienne faune, un corps gagnait ainsi 93 cm d'un coup. Aucune des 52 ne change de plus de 30 cm.
- La glissade d'un corps retenu ne s'éteint pas plus vite que s'il glissait : l'obstacle parti, il repart d'un coup, et le bruit de glissade continue pendant qu'il est retenu (`open_world.gd` lit `footing`). La pose, elle, cesse de déraper (`slide.rs`, part `free`).
- Quelques seuils de la règle vivent encore dans `open_bodies.gd` (`FIRM`, `HEAD_ON`, `SHOVED`, bornes de largeur). Suite prévue : la règle rendra la poussée du joueur déjà tournée.
- Une bête ne connaît les troncs qu'à 24 m du joueur ; plus loin, une poussée peut l'y mener.
- Un tronc à côté d'un corps, qu'il ne touche pas, ne ferme pas le passage ; et un corps ne connaît qu'un tronc à la fois. Une géante en travers entre deux troncs nous arrête donc de face, sans issue par là.
- Mesurer les corps coûte un peu en GDScript à chaque image, même loin de tout contact ; pas mesuré.
- Une seule capsule : pattes, queues, voiles et longs cous se croisent encore ; les barbillons et les cornes du joueur passent sous un ventre ou dans un flanc ; son museau, dans une patte étalée. Un corps courbé (tête tournée) garde sa capsule droite.
- Vitesse de debug (×2 à ×10) : au-delà de quatre demi-largeurs par image, un corps mince peut en sauter un autre.
- Une bête pas encore dessinée n'a pas de corps ici : si elle attaque, elle peut le faire de l'intérieur du nôtre.
- Qui retombe d'un saut sur une bête est dedans, puis glisse dehors à 1,5 m/s.
- Une bête marche encore d'elle-même dans un tronc à plus de 20 à 24 m du joueur ; plus près, elle le contourne ([collisions-du-decor.md](collisions-du-decor.md), « Les bêtes des troupeaux »).
- La portée des coups vient de la recette de naissance du joueur : s'il a beaucoup grandi depuis, son museau peut dépasser sa capsule devant une bête.
- Pattes étalées : les pieds d'une bête basse passent encore sous un voisin.
