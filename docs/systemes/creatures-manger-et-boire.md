# Manger et boire : le geste et la peau

Spec 015, lot 3. Références : `docs/references/manger-et-boire.md`. La pose (bouche amenée à la cible) est dans `rig.gd` et `creature_mesh::rig`.

## Appeler

- `creature.feed(kind, at)` à chaque image tant que l'action dure ; `kind` : `&"tendre"`, `&"dur"`, `&"chair"`, `&"eau"` ; `at` : point visé dans le monde.
- `creature.stop_feeding()` : finit la mastication, relève la tête.
- Le corps fait lui-même ses petits pas : avant, côté, recul, cap gardé, à 45 % de la marche. Il se tourne d'abord si la cible est à plus de 60° et hors de sous son ventre. L'appelant laisse `wish` nul ; un ordre de marche arrête ces pas.
- `creature.feed_step()` : direction (x, z) où l'appelant doit mener le corps ; nulle quand le corps s'en charge. Non nulle seulement si la place est à plus d'une longueur de corps du début de la prise, derrière une marche (30 % de la hanche) ou dans l'eau profonde (35 %).
- `creature.feed_spot(near)` : le point le plus proche de `near`, même hauteur, que la bouche atteint sans bouger les pieds de plus d'un quart de hauteur de hanche. `near` si cette hauteur est hors d'atteinte.
- `creature.fed(step, at)` : `bite`, `chew`, `lap`, `swallow`, `lift`, `miss`. `bite` et `lap` seulement au contact. `miss` : il a renoncé ; il surveille, puis réessaie.
- Avec un pont sans `BodyRig.reach`, seule la tête baisse par le regard, sans signal. Avec un pont sans `foresee`, il n'y a pas de petits pas.

## Manger une carcasse (`godot/locomotion/mouthful.gd`, spec 054)

**Au banc seulement, au 01/01/2027** : quatre tours sur trois mangeurs ; rien dans le jeu tant que le geste du joueur (spec 054, pièce C) et celui des bêtes ne l'appellent pas. Les numéros 15 et 46 passent leurs huit cas et ont été regardés. La Dalle mange d'une traite, et c'est bon à l'image ; elle tire peu la peau, dit dans les limites. Pas essayé : dans le monde ouvert, en pente, deux mangeurs sur un corps. La règle (`HerdSim`) décide de tout ; ce fichier la montre. Un `Mouthful` par mangeur, gardé par l'appelant : `setup(corps, numéro)`, 4294967295 pour le joueur.

Une image du joueur, touche tenue, dans cet ordre (`meal` : le `Mouthful` ; `dead` : le corps de la carcasse `id`, `day`) :

```gdscript
if herds.can_grip() and meal.wants_place():
	meal.seek(dead, herds, id, day)      # une place d'ici ; la tête descend, ou ne bouge pas
if meal.touches():
	meal.grip(herds)                     # les dents touchent : la prise commence
player.wish = player.feed_step()         # nul, sauf si le corps demande à être mené
herds.step(...)
# `flesh_count` a bougé : d'abord dead.show_bites(ligne de carcasses())
for row: Dictionary in herds.grips():    # chaque ligne au Mouthful de son mangeur, avec sa carcasse
	meal.pull(dead, row)
for row: Dictionary in herds.ends():     # un seul lecteur par image, pour tous les mangeurs
	meal.end(row)
# les corps avancent : player.advance(delta), dead.advance(delta)
meal.show(delta)                         # toujours, même touche relâchée
```

- **Touche relâchée, coup reçu, stick poussé** : `meal.drop()` puis `herds.let_go()`. La gueule lâche dans l'image, la tête remonte d'où elle est, le morceau tombe.
- **Mordre en mangeant** : `meal.drop()`, `player.hush_feeding()`, puis la morsure ; `HerdSim.bite` lâche la carcasse dans la règle. `hush_feeding` rend la bouche aussitôt, sans remontée.
- **Refus** : la tête se relève, sans signal, et cherche à côté. Rien ne s'en entend.
- **Place** : la peau la plus proche du museau, puis une et deux largeurs de gueule de chaque côté, enfin `any_place`. Une place à moins de 0,6 largeur d'une bouchée déjà prise ne sert que s'il n'y en a pas d'autre. Retenue seulement si la gueule l'atteint à moins d'une longueur de corps. `seek` faux pendant une demi-seconde : rien n'est à portée, à l'appelant de faire avancer le corps ou de taire l'invite. La bouchée suivante part un cran plus loin.
- **Deux ratés de suite** : `seek` reste faux et `meal.is_out_of_reach()` devient vrai ; l'invite se tait jusqu'à `drop()` ou une autre carcasse.
- **Une bête** : la règle prend sans attendre la gueule. `meal.lead(dead, place)` dès que la place est connue ; sinon la tête descend quand `pull` arrive, et la peau ne bouge qu'au contact.
- `creature.fed` dit `touch` au contact, à la place de `bite` ; puis `lift`, `chew`, `swallow`. Le son de la déchirure vient de la règle, pas d'ici.
- `move_to` rend faux sur un corps entamé, et ne le déplace pas : il en faut un neuf. Pincé sans rien céder, il ressert.
- `feed(&"chair", …)`, sans règle, garde son seul à-coup de 0,9 s.

| Réglage | Valeur |
|---|---|
| De la chair qui cède à la gorgée | 2,7 s (`MEAL`), sous les 3 s de la règle ; 1 à 8 mastications selon la masse |
| Lâcher | 0,25 × M^0,17 s (`DROP`) |
| Règle muette | la tête se relève après 0,5 s (`LOST`) |
| Recul du corps quand il tire | 14 % de la hanche au plus (`FEED_LEAN`) |
| Course de la peau | 1,8 fois celle du ressort (`DRAG`), sans dépasser ce que `wounds.tug` montre ; lâchée, elle quitte les dents en 0,12 s (`SNAP`), le corps revient à son rythme |
| Bouche qui ne suit plus la peau (un tiers du contact) | le corps se penche moins, puis la traction raccourcit, jusqu'à la fin de la prise (`FEED_SLIP`, `FEED_YIELD`) |
| Tête levée pour mâcher | 0,45 radian (`LIFT`), si la prise est à moins de 0,4 hanche sous la bouche debout (`FEED_HIGH`) |
| Gueule sur la peau ou le morceau | entrouverte à 0,22 (`BITTEN`) |
| Lanière | 1,7 fois la demi-largeur de la bouchée (`STRIP`) ; pend d'au moins 1,3 largeur (`HANGS`) ; 30 % rentrent au premier coup de mâchoire, 45 % du reste à chaque mastication |
| Empreinte | `wide_mm`, `long_mm` de la ligne ; absentes du pont : 0,7 et 0,8 de la fente |

Limites :

- Un corps sans cou à organes en couronne (la Dalle) tourne la tête d'un bloc, couronne comprise, de 0,5 radian au plus (`FEED_TURN`), et son corps s'avance de 14 % de hanche au plus. Une place plus haute ou plus basse lui est refusée. Sa place se compte corps d'aplomb (à 3 % de hanche près, `FEED_OFF`) : dès qu'il regarde sa prise et jusqu'à ce qu'il ait fini, il ne passe plus son poids d'une patte à l'autre (`shift_weight`, `trunk.rs`), ce qui promenait sa tête de 15 à 18 cm ; la tête tournée et le buste rattrapent ce qui en reste. Il lui faut environ une seconde et demie pour s'arrêter. Il ne tire la peau que jusqu'où sa bouche arrive : moins loin qu'une bête à cou, presque pas s'il a mordu au bord de son atteinte. Ses rayons entrent dans la chair qu'il mord : rien ne les écarte. **Au banc, le 01/01/2027** : plus aucune prise ratée dans ses quatre cas, dents à 21 à 28 mm de la peau, sous la couronne. `MOUTHFUL: FAIL` reste pour deux raisons connues : la peau ne vient que de 14 à 46 mm, et sa tête tourne de 0,78 radian dans un cas. Quand il boit, il se balance toujours.
- La lanière se couche sur un plan, celui de la peau à l'endroit mordu : loin de la plaie, sur un corps bombé, elle peut flotter ou entrer un peu. Dans un museau bien plus étroit que sa bouchée, elle peut dépasser des joues.
- La peau d'une carcasse ne montre qu'une prise à la fois ; le corps, lui, est tiré par quatre au plus.
- Si le mangeur disparaît sans `drop`, la carcasse reste tirée.
- Une bouche en trou, ou des dents qui marquent sans rien prendre : aucun morceau ne pend.
- Pas essayé : le joueur et les bêtes du jeu (rien n'y est encore branché), le temps que `seek` coûte, le recentrage du monde pendant une prise, deux mangeurs sur un corps.

Preuves : `mouthful_proof.gd` (une règle jouée : repas, refus, lâcher en tirant et la bouche pleine) et `carcass_proof.gd`.

## États (`godot/locomotion/feeding.gd`)

- Avant de descendre : regard, mise en place (pas ou demi-tour), appuis (un corps haut perché écarte ses pattes avant, 4 s au plus).
- Renoncement : si l'écart (ou le chemin restant) ne diminue plus pendant 1,2 s, bouche fermée, tête relevée, `miss`. La bouche ne s'ouvre qu'à moins de 25 % de hanche de sa cible.
- Manger : regard, descente en cloche, contact (0,16 s), prise, traction, tête relevée, mastications, déglutition, surveillance, puis reprise.
- Boire : regard, descente, contact, lapement (3 à 12 coups), déglutition, tête relevée, surveillance, puis reprise. Avec un siphon : 2 à 4 gorgées aspirées à la place du lapement.
- Le temps avance à pas fixe de 1/120 s ; l'irrégularité (±10 %) vient d'un tirage à graine fixe par corps.

## Réglages

| Réglage | Valeur |
|---|---|
| Contact | 3 cm, ou 2 % de la hauteur de hanche |
| Lapement | 4,6 × M^-0,18 Hz, borné 1,5 à 5 (M en kg) |
| Mastication | 1,2 × (M/500)^-0,2 Hz, borné 0,7 à 5 |
| Hochement en buvant | 5 % de la hanche à chaque coup de langue, bouche visée 1 cm sous la surface, gorgée à chaque coup |
| Remontée | 1,05 × √trajet de la descente, au moins 0,31 × M^0,17 s |
| Descente | 1,0 × √distance (m) en s, borné 0,45 à 1,8 |
| Traction | 0,32 s, 7 % de la hanche ; chair : 0,9 s, 14 %, secousse amortie |
| Mastications par bouchée | tendre 2 à 4, dur 5 à 8, chair 2 à 3 |
| Déglutition | longueur du cou / 0,4 m/s, borné 0,4 à 1,2 s |
| Place cherchée | tous les 4 % de hanche le long du cap ; au bord de ce qui est atteint en avançant, 16 % plus loin en reculant, au milieu si la zone est étroite ou si les pattes s'écartent |
| Renoncement | 1,2 s sans gagner 0,4 % de hanche |

## Peau (`skin.gdshader`, `living_skin.gd`)

- Mâchoire sans os : les sommets sous la fente, devant la charnière et portés par l'os de la bouche tournent (24° au plus, 13° si des organes pendent près de la bouche) et glissent de côté (10 % de la longueur de bouche). L'intérieur s'assombrit.
- Gorgée : renflement sous la gorge, de la tête au poitrail, 45 % du rayon mesuré de l'os.
- Un siphon n'a pas de mâchoire.

## Limites

- La peau n'est pas fendue : la gueule ouverte est une surface étirée et sombre, sans dents ni langue.
- Barbillons et poche à la gorge ne suivent ni la mâchoire ni le renflement.
- Échasses : pattes avant écartées, genoux au-dessus des épaules, la silhouette tient plus de l'araignée que de la girafe (cou trop court). En chemin la cuisse passe par l'horizontale ; pour une prise à mi-hauteur (chair) elle y reste. La cheville est à 21 % de la hanche : c'est la longueur de son métapode.
- Dalle : tête basse avant la descente, un rayon au repos peut frôler ou piquer une pente (4 cm) ; ouvert, jamais.
- Les petits pas ne connaissent que le sol et l'eau : ni obstacle ni autre corps. Bloqué, le joueur renonce ; une bête mange d'où elle est, ou cherche plus près ([troupeaux.md](troupeaux.md), `herd_meal.gd`).
- Le dernier petit pas s'arrête exactement à la place, sans la dépasser. Preuve écrite, pas encore jouée : `feed_steps_proof.gd` (60, 20 et 10 images/s).
- Le siphon n'a été vu sur aucun corps.

## Sur la rive (`godot/shore/shore_feeding.gd`)

- La rive choisit le point visé et fait les sons ; l'approche, les pas et le renoncement sont ceux de la créature. Elle ne mène le corps que si `feed_step()` le demande.
- Plante : parmi 96 sommets du maillage sous 50 cm, celui que la bouche approche le plus sans bouger les pieds (`rig.foresee`), sinon celui que désigne `feed_spot`.
- `miss` : « Trop loin : approche ta bouche », le point est écarté et la créature réessaie ; après deux ratés la tête se relève jusqu'à ce qu'on relâche. La règle compte à son rythme, geste abouti ou non : ce qu'elle a compté s'entend toujours.
- Tubercule : à la prise il reste en travers de la gueule (`shore_mounds.gd`), raccourcit à chaque mastication, disparaît à la déglutition (14 s au plus).
- Motte creusée : un maillage par trou, posé sommet par sommet sur le sol ; cuvette, bourrelet, déblais d'un côté, mottes de 6 à 34 mm de rayon.
- Première prise, hip 36 cm, plante à portée de bouche (temps de jeu, 480×270) : médiane 1,27 s, pire 2,23 s sur 9 prises, un dixième repas raté. Avant : 8 prises sur 10, médiane 1,86 s, pire 2,31 s. Quand il faut des pas (corps 0 à 40 cm plus loin) : 2,37 s de médiane, 2,87 s au pire (avant 2,33 et 3,02).
- Sous 1,2 s il faudrait raccourcir le regard de la première prise (`feeding.gd`, `State.LOOK`, 0,38 s).
- Boire : sur quatre approches du banc, la gueule n'a lapé aucune fois, avant comme après ce changement. Cause non cherchée.

## Film

`--cut=meal` de `locomotion/film.tscn` : quadrupède, échasses et dalle mangent puis boivent ; puis le quadrupède recule vers une cible sous lui et renonce à une cible trop haute. Lignes `MESURE` du journal : genou, cheville, segments, glissement, pas, organes de la tête.
- Pousser le stick interrompt le repas. Interrompu à la descente : la bouche bouge de 3 cm par image au plus (5 cm en marchant sans repas). Pas mesuré pendant la mastication.
- Le tubercule pend sous le menton plus qu'il n'est serré entre les mâchoires.
