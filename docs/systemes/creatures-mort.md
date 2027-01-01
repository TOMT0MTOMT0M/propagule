# Créatures : le corps mort

Un corps tiré meurt, tombe et gît. Règles : [spec 034](../specs/034-corps-mort.md). Ce qu'on a pris du réel : [animal-mort](../references/animal-mort.md).

## Ce qu'il fait

- **Pose couchée** (`crates/creature_mesh/src/rig/fallen.rs`, `lay`) : du tronc vers les bouts. Le tronc descend sur deux appuis, puis chaque os tombe autour de son articulation jusqu'au sol, à un os déjà posé ou à sa butée. Ni moteur physique, ni hasard : les mêmes entrées donnent la même pose. La grille de sol a un pas d'un nombre entier de 1 024es de mètre : loin de l'origine, le même corps se pose de même (avant, un corps sur 160 se posait à 2 ou 3 cm près).
- **Trois lits** : sur le flanc (pattes sous le tronc), sur le ventre (corps large et bas), refermé (arthropode, **provisoire** jusqu'au lot R11).
- **Corps ramassé** (`squat` : ce que la patte doit contourner, rayon du tronc et écart de la hanche, dépasse 0,75 de sa longueur ; tatou, petit cochon ; jamais une bête ailée) : à un quart de tour il tiendrait sur sa tranche, pattes du dessus pendues contre le ventre, et paraîtrait accroupi. Il verse à 115, 123 ou 135°, et garde la bascule où il reste le moins en l'air (milieu du tronc, nuque, pied du dessous). Son dos perd son arc et son poitrail tombe (`Slack`) : un dos rond le porterait en son milieu comme une coque, l'épaule et la nuque en l'air, la patte du dessous pendue dans le vide. Le poitrail reste tenu quand sa chute l'enfoncerait dans le sol. Chaque patte essaie plusieurs écarts de la cuisse et plis du genou, et garde ceux où elle s'appuie, le pied hors du ventre : sinon le bras pose sur le renflement du poitrail et l'avant-bras pend au bout. Si aucune bascule n'est sûre, il garde la moins mauvaise des six essais : jamais le quart de tour, même si une patte du dessus pend sans appui. Regardé dans le monde ouvert sur un tatou de 25 kg, corps posé d'avance, à plat (01/01/2027). Pas regardé : la chute elle-même, en pente, un petit cochon.
- **Pattes et tête d'un corps ramassé** (`lay_squat_leg`, `flop_leg`, `free_foot`, `drop_neck` ; 01/01/2027, **vu en jeu**, tatou de 25 kg, sol qui ondule : ventre en l'air, pattes entières et molles) :
  - Celles du dessus étaient des bosses sans pied : la cuisse ignorait l'os du tronc qui la porte et y entrait jusqu'à sa butée, tibia et pied avec elle. Maintenant son genou s'arrête à la peau du ventre (`carrier`), le tibia retombe, le pied pend ou se pose. Le tronc y est mesuré sur sa peau, par tranches et secteurs autour de chaque os (`Touch`, `girths`), et non sur la seule chair de la recette. Un pied qui y reste pris en sort : la patte revient vers sa pose debout, juste assez (`free_foot`).
  - Premier essai en jeu (tatou de 25 kg, sol qui ondule) : il revenait au quart de tour, comme debout. Cause déduite du code, pas mesurée : une seule patte sans appui rendait toutes les bascules « pas sûres ». Ce quart de tour n'est plus essayé pour un corps ramassé. Ni les pattes ni la tête ne redressent le tronc : il est posé avant elles, et rien ne le reprend.
  - L'essai `the_feet_of_a_squat_body_stay_out_of_its_trunk` demande si un pied est dans la peau du tronc, déformée comme à l'image et refermée aux pattes, au cou et à la queue (angle solide). Il lisait avant la normale du sommet le plus proche, omoplates et bassin retirés : un pied dehors, au bord de ce trou, passait pour enfoncé. Lancée le 01/01/2027 : aucune faute sur 168 poses, 244 sur la pose d'avant. **Pas regardés** : la chute elle-même, le ventre sur la bête vivante, le petit cochon.
  - Celles du dessous tenaient comme des poteaux : la hanche butait à 61° avant le sol. Elle s'ouvre jusqu'à 95°, comme sur le ventre.
  - L'écart et le pli changent d'une patte à l'autre, tirés de la graine.
  - La tête revient joue au sol et tourne de côté, vers le dos, tant qu'elle repose ; sinon elle garde l'ancienne pose.
- **Sur le ventre**, l'arc du dos d'une échine de plus de trois os se perd (`SAG`), et une cuisse trop raide pour que son tibia touche le sol se garde plus haute.
- **Mât d'yeux** (`BodyPlan::mast`) : il pend comme un cou au lieu de rester dressé sur le dos.
- **Ailes** : la toile suit ses rayons couchés (`DEAD_FAN`) et reste derrière le dos d'un corps sur le flanc ; le repère de l'aile (`Fold::frame`) tourne pour cela pendant la chute.
- **Chute** (`fall.rs`, sur la carcasse de `carcass.rs`) : 0,8 à 2 s selon la hauteur des hanches. Les angles vont de la pose vivante à la pose couchée, chaque partie dans son temps : les pattes du dessous cèdent, le tronc verse, le cou, la tête et la queue suivent. La fin est exactement la pose de `lie_dead`.
- **Pont** (`crates/godot_bridge/src/carcass.rs`, classe `BodyCarcass`) et **Godot** (`godot/locomotion/carcass.gd`).

## Le lancer sans le jeu

Le banc dessine sans fenêtre, par le processeur :

```
cargo run --release -p creature_mesh --example fallen -- planche <dossier> [pentes] [plans]
cargo run --release -p creature_mesh --example fallen -- chute <dossier> [pente] [plans]
cargo run --release -p creature_mesh --example fallen -- table [corps]
cargo test --release -p creature_mesh --lib rig::fallen_tests -- --nocapture
```

`player` est le corps du joueur, `corps0` à `corps6` ceux de `CreatureBody.sample`. La toile des ailes est celle du jeu (`VeilCloth`, `examples/cloth/mod.rs`), sans vent.

## Le régler

| Constante | Où | Effet |
|---|---|---|
| `HIP`, `KNEE`, `NECK`, `HEAD`, `TAIL`… | `fallen.rs` | butée de chaque articulation depuis le repos [estimé] + 15° |
| `GIVE`, `MOST_GIVE` | `fallen.rs` | ce que la chair s'écrase au sol |
| `SQUAT`, `SQUAT_ROLLS`, `SQUAT_SWINGS` | `fallen.rs` | à partir de quand un corps est ramassé, ses bascules et les écarts que ses pattes essaient (rad) |
| `SQUAT_BENDS`, `SQUAT_UNLIKE` | `fallen.rs` | plis du genou essayés, et ce qui sépare deux pattes (rad) |
| `LOLL`, `LOLLS` | `fallen.rs` | ce que la tête d'un corps ramassé tourne de côté (rad), et les parts essayées |
| `SAG` | `fallen.rs` | part de l'arc du dos que perd une échine morte |
| `DEAD_FAN` | `carcass.rs` | repli de l'éventail ; au-delà de 0,2, l'étoffe range l'aile en lame dressée |
| `SHORTEST`, `LONGEST`, `spans` | `fall.rs` | durée de la chute, moment de chaque partie |
| `EYES_SHUT`, `JAW_OPEN`, `DRAPE` | `carcass.gd` | paupières, gueule, temps laissé aux voiles |

## Dans le jeu

`godot/locomotion/creature.gd` porte les appels ; personne ne tue encore une bête (`dir-jeu`, spec 026) :

| Appel | Sortie |
|---|---|
| `die(side: int, rest: Vector3, seed: int)` | rien ; `side` : flanc au sol, −1 le gauche, 1 le droit ; `rest` : place finale, au sol ; sans effet sur un mort |
| `lie_dead(side: int, seed: int)` | rien ; la même pose tout de suite, pour une carcasse retrouvée |
| `is_settled()` | vrai quand plus rien ne bouge ; faux sur un vivant |
| `feeding_point(from: Vector3)` | où poser la gueule ; `Vector3.INF` sur un vivant |
| `lying_frame()` | `front`, `back`, `girth`, `tall` en mètres, depuis `rest` ; vide sur un vivant |

- Le pont ne lit que la peau (`feet_mesh` avant `web_from`) : la toile des ailes, cousue au dos, porterait le corps.
| `carcass()` | le mort, pour qui le mord et le tire (« Mordre et tirer ») ; nul sur un vivant |
- La graine est un entier de 64 bits ; au-dessus de 2^63 elle arrive négative de GDScript, le pont la reprend bit à bit.
- Un mort ne saute, ne crie et ne mange plus. Une fois posé, il ne coûte plus que le choix de son niveau de détail.
- Si le pont refuse le corps, il reste en vie.
- Pose couchée (`rig/fallen_tests.rs`, 01/01/2027) : 21 bêtes du jeu sur 800 ont au moins un défaut sur l'une des douze poses essayées ; l'essai en admet 40.
- `move_to` réemploie le corps : il revit, les yeux ouverts.
- Un recentrage du monde (`world/rebase.gd`) prévient la carcasse par `shift_carcass`.

Preuve : `godot --headless --path godot --script res://locomotion/carcass_proof.gd`, verdict `CARCASS: PASS` ; avec `-- --shots=<dossier>` et une fenêtre, elle prend chaque corps sous trois angles ; `--only=0,3` choisit les corps. Les sept prennent deux minutes.

## Limites

### Mordre et tirer

Une carcasse couchée se mord et se tire (spec 054, morceau E3). Le pont est `BodyCarcass` ; `body.carcass()` rend l'objet de `carcass.gd`, nul sur un vivant. **Le jeu ne l'appelle pas encore** : ce sera le geste (E5). La règle est chez `HerdSim` ; rien ici ne compte la chair. Une place a les mêmes clés des deux côtés (`bone`, `along_pm`, `turn_pm`, `at_mm`, `way`).

| Appel de `carcass.gd` | Quand, et ce qu'il rend |
|---|---|
| `place_under(at, ahead, up, space)` | au geste : la place de peau sous la gueule, à donner à `HerdSim.aim`, et `point`, `normal`. Jamais contre le sol. Balaie toute la peau : pas à chaque image |
| `place_shown(place)` | après `aim` : `point`, `normal`, `ahead`. La gueule descend là, la tête suit `ahead` |
| `grip(eater, place, toward, mass, wide)` | à la prise acceptée et à chaque reprise ; `toward` : vers où l'on tire, dans le monde |
| `pull(eater, pull_pm)` | à chaque image de la prise |
| `strain(eater, skeleton)` | à chaque image tant que `is_tugged()` : `at`, `on`, `by`, `across`, `turn` de `wounds.tug` ; vide quand la peau est revenue |
| `let_go(eater)` | la chair cède, la gueule lâche, le mangeur meurt ou s'enfuit |
| `hollows(bites)` puis `turns(skeleton)` | quand le compteur de la carcasse bouge : la liste pour `wounds.mark` et ses rotations pour `wounds.carry`. `turns` seul quand le corps bouge |

- `advance` avance le ressort tant que `is_tugged()`, puis rend la pose couchée au bit près ; les voiles se reposent ensuite.
- La peau n'est donnée au pont qu'à la première gueule : la plupart des morts ne sont jamais mordus.
- Le ventre et les côtes : `BodyCarcass.ribbed(body)`, statique, rend les os du tronc qui portent des côtes, tels que la table de chair les compte. `wounds.gd` le demande à l'ouverture de la plaie et le donne à `bone_view.gd` (clé `ribbed` de `hide`) : aucune copie du calcul dans Godot.
- Quatre gueules tirent ensemble, au plus ; la cinquième mange sans que le corps bouge.
- Preuve : `carcass_proof.gd` mord, tire et lâche chacun des sept corps.

- Un corps à hanches larges (bipède) garde la croupe haute et le ventre en l'air : l'affaissement de l'échine a été essayé et retiré, il enfonçait le tronc d'autres corps.
- Les butées sont estimées : la plage des corps vivants n'a pas été mesurée.
- Le lit refermé des arthropodes laisse des bouts de patte en l'air. Ces corps ne sont plus tirés dans le jeu.
- **Corps à longues pattes (`sample(5)`)** : son mât d'yeux pend maintenant vers le sol, mais le tronc reste versé à 64° seulement, porté par les cuisses. À 87°, il descend de 6 cm et le mât touche le sol, mais une cuisse entre de 2 cm dans le sol et `lay_on` écarte cette pose.
- Une tortue morte peut passer pour une bête affalée : seules la gueule et les paupières la distinguent.
- Le banc et les tests ne prouvent ni l'étoffe des ailes au vent ou l'une sur l'autre, ni le duvet, ni les paupières, ni le jeu lui-même.

## La plaie

Une carcasse mordue le montre ([spec 054](../specs/054-la-carcasse-entamee.md), morceau F ; 01/01/2027). Le jeu l'appelle depuis le geste du joueur (`bc3eec1e`).

- **La peau s'enfonce, elle n'est pas trouée** : les sommets descendent dans le shader, la chair se peint au pixel. Ni `discard`, ni maillage refait, puisque le maillage est partagé par toute l'espèce.
- **Une bête vivante ne paie rien** : les variantes `skin_bitten.gdshader` et `down_bitten.gdshader` (le corps commun sous `#define SKIN_BITTEN`) ne se posent qu'à la première prise.
- **État (01/01/2027, soir)** : tours T2 et T3 vus au banc et en jeu, de jour, sur une petite bête rayée mangée par le joueur (`out/essaim/morsure/images/plaies-t3-jeu.jpg`, avant à gauche). **Se voit encore** : un fond sombre à la bouchée de la fesse ; des côtes coupées net là où deux bouchées se touchent (banc). **Pas essayé** : la nuit, la pluie, une grande bête en jeu, un pelage clair en jeu, le coût d'une image.
- **Un creux** : l'empreinte de la bouche, puis la lanière derrière elle, qui ne remonte jamais le fond de l'empreinte. Même formule dans `bite_shape` (`bite.gdshaderinc`) et dans `Hole.hollow` (`wounds.gd`) : les changer ensemble, ainsi que les facteurs de volume de la règle.
- **Une seule plaie** : les creux voisins se fondent, bord et fond (`bite_edge`) ; à moins d'une demi-gueule, aucun îlot de peau ne reste entre eux. Le volume compté par la règle, lui, reste creux par creux. **L'image montre 30 à 40 % de chair partie en plus ; seule la règle compte la nourriture**, et rien ne se déduit de l'image.

  | À 8 bouchées (calcul hors du jeu, à quelques points près) | Règle | Réunion des creux | Avec le fond abaissé sous les os |
  |---|---|---|---|
  | S31 | 9,2 l | +8 % | +32 % |
  | S15 | 4,1 l | +20 % | +42 % |

  Réglage : `PROUD` (0,40 du creux, 34 mm au plus), qui fait ressortir les côtes. Le baisser réduit l'écart, et les côtes se lisent moins.
- **Rien hors du corps** : aucun sommet ne dépasse la peau saine ; près de l'échine, `thick` (de la peau à l'axe) borne le fond, et la peau qui regarde ailleurs n'est pas mordue.
- **Lanière** : de la longueur que dit la règle ; son sens tourne vers le long de l'os, de 40° au plus [P], pour que la peau la porte. Au-delà elle est plus courte. La règle la compte sur une table grossière : `carried` (`wounds.gd`) arrête l'image à la dernière peau qui la porte, et `trimmed` dit combien l'ont été. Au banc, 120 mm de trop ont été ramenés à la peau dans 82 prises sur 120, et la peau portait le reste.
- **Couleurs (T2)** : plus sombres et plus bleues que la viande mesurée, exprès. Le soleil du jeu est chaud et la courbe d'image pousse un rouge clair vers le saumon ; visé à l'écran, au soleil, autour de 145, 62, 55. T3 : un tiers d'excès de bleu en moins, voiles, cloisons et derme plus sombres. Trois copies à garder d'accord : `skin_bitten.gdshader`, `flap.gdshader`, le fragment de `wound_spill.gd`.
- **Bord (T2)**, en deux étages : `bite_edge` ne garde que ce que la maille peut suivre ; `bite_fringe`, au pixel seulement, ajoute les franges et les langues de peau, qui se rabattent sur la paroi. Ne pas remettre de détail fin dans `bite_edge` : un sommet sur deux pris dans un lambeau plissait la paroi. La peau se retire de 2 à 22 mm (`bared`) et découvre un liseré de chair ; le derme tranché fait 1 à 8 mm, décollé par places. T3 : cette lèvre ne se montre que par endroits (`lip_b`), et la frange est presque calme ailleurs.
- **Fibres (T2)** : deux nappes de muscle, chacune en biais de l'os à son angle, une cloison pâle entre elles. La paroi a sa propre normale (`bite_wall`).
- **Fond (T2)** : tout ce qui le fonce est borné ensemble (`gloom`, 0,64 au moins) ; T3 : jamais plus noir que la viande sombre, et là où la maille n'a pas suivi le creux (`missed`), la pente peinte s'adoucit et la lumière se lit plus haut.
- **Poil souillé** : jusqu'à 1,3 fois la demi-gueule (`STAIN`), 100 mm au plus, moitié plus loin vers le sol, en fondu. T2 : bordeaux et collé contre la plaie, brun plus loin, le bord avance en mèches dans le sens du poil (`bite_soak`) ; la teinte est remplacée et non assombrie, pour se lire sur une raie claire. Le duvet ne pousse plus sur les 2 à 14 premiers millimètres (`BITE_DOWN`) : la peau y peint les mèches. T3 : plus sombre et plus brun (`hair_wet`, `hair_brown`, dans `bite.gdshaderinc`, communs à la peau et au duvet) ; les touffes prennent la même teinte, poil par poil et en fondu, et celles contre la plaie se rejoignent en pointes. Tout cela est sous `SKIN_BITTEN` dans `down_body.gdshaderinc` : le duvet d'une bête vivante n'en lit rien.
- **Creux nul** : une marque de dents, au pixel seulement.
- **Rouge veut dire « il reste à manger »** : un creux arrivé au bout de la chair (couche 2) n'est plus rouge, sauf au bord. Membrane sèche, brun sombre, os blanc cassé ; il descend un peu plus à l'image (`PROUD`) pour que l'os en sorte. Les autres gardent la viande fraîche. T2 : sur le tronc, ses côtes sont peintes (ligne « Os »).
- **Maigreur** : la peau se rabat vers l'os, par os, mêlée par les poids ; jamais sous une côte, presque pas aux articulations, pas du tout à la tête. **Borne actuelle** : `LEAN_SHOWN` 0, l'image n'en montre rien ; une carcasse très mangée garde l'aspect « entamée, os visibles » tant que le lot F2 n'est pas accepté.
- **Vidée (lot F2, éteint)** : au banc seulement (`lean_shown` à 1). La peau part d'un seul tenant selon la maigreur de chaque os (`OPEN_*` : où elle commence, où elle est finie, rayon qui reste) : le ventre d'abord, jusqu'au bout des côtes, puis la cage en montant, les cuisses, la hanche. Une bande reste sur l'échine, des manchons aux articulations, et la peau posée au sol. Dans cette région, les creux des bouchées s'effacent.
  - `open_at` (`bite.gdshaderinc`) rend la distance à ce bord ; `open_pixel.gdshaderinc` peint la cage, le creux du ventre et la viande sèche. Les côtes sont des cylindres que le regard rencontre, comptés d'un bout à l'autre du tronc : plus de maillage de côte dès que la cage est ouverte (`LAID_BARE`). Cuisses, épaules et hanches montrent leur os entier.
  - **Décision du 01/01/2027** : deux passes au banc, puis arrêt. La cage et les os longs sont réussis et restent tels quels ; le ventre ne se lit pas comme un creux. En jeu, une carcasse très mangée garde donc l'aspect entamé.
  - **Ce qui manque, pour qui reprendra** : un intérieur au ventre (la paroi de l'autre flanc, vue de dedans) : la peau du jeu est une seule surface qu'on creuse, d'où une masse noire (S31) ; la peau posée au sol, qui doit s'affaisser au lieu de garder sa rondeur (S15) ; la viande de l'épaule et de la hanche, en tirets trop réguliers ; les pans noirs repliés à l'aisselle et à l'aine ; la part mangée de chaque os, à lire dans la règle (le banc l'invente, `_leanness`).
  - **Coût éteint** : aucune variante de shader, aucune texture en plus, rien sur une bête vivante. Une bête entamée paie un test d'uniforme par sommet et par pixel et 12 nombres de plus passés du sommet au pixel ; son shader est plus long à compiler, au préchauffage. Temps non mesuré. La peau entamée est au plafond de 32 `varying` : pour en ajouter une, en réunir d'autres.
- **Os** : ceux de `bone_view.gd`, côtes ouvertes à `RIB_UNDER` (0,84 de l'axe à la peau, `RIB_ROOT` 0,62 près de l'échine), comme `rig/flesh_table.rs` ; deux paires par vertèbre dessinée, aucune aux lombes. Calculés dans un fil ; seuls ceux qu'un creux arrivé à l'os découvre vraiment sont posés, et réduits à ce qui passe dessous : aucun éclat ne perce la viande. T2 : **plus aucun maillage de côte.** Un creux du tronc arrivé à l'os les peint, comme la cage vidée : des lames que le regard rencontre, parallèles, au même écart que `cage_span`, à demi prises dans une membrane. `_lay_ribs` (`wounds.gd`) les pose, et n'en pose aucune si le creux n'a pas la place d'en montrer deux ou trois. T3 : presque rondes, plus larges, ternes et salies, chacune sa courbe et sa hauteur ; `bite_rib_run` mesure ce que le creux en découvre, et une côte trop courte ne se montre pas du tout. L'ombre entre elles est peinte : aucune ne porte d'ombre vraie.
- **Brins, crêtes, poches** : ce dont la racine est partie se replie ou se cache ; une pièce dont l'attache est saine reste entière. Le moteur ne refait pas la maille d'un corps immobile : `prune` la repose exprès. Sans retour : un corps entamé se jette, il ne ressert pas.
- **Marque de dents** (creux nul) : des trous le long de l'arcade, le poil autour mouillé et sombre. Rien n'est ouvert.
- **La peau qu'on tire** (`bite_pull`, `tug_folds`) : la gueule pince une ligne (`PINCH`, 0,7 de sa demi-largeur de chaque côté), la peau d'alentour vient vers elle, des plis inégaux s'en écartent, plus serrés du côté où l'on tire. Haut de la moyenne des deux demi-mesures de l'empreinte, au plus.
- **Le morceau** (`flap.gd` pour la forme, `flap.gdshader` pour la matière) : une lanière au moins 2,7 fois plus longue que large, aux bords inégaux, vrillée de plus d'un quart de tour, le bout en langues et en fils. D'un côté le cuir, avec le motif lu sur la peau sous la bouchée (`pigment.gdshaderinc`, partagé avec le duvet) et son poil qui dépasse des bords ; de l'autre, la chair du fond des plaies, qui prend la lumière des deux faces.
- **Au sol** (`wound_spill.gd`) : sept fragments lâchés vers le mangeur, une tache de 70 cm au plus. Aucun jet. La tache (`stain.gdshader`) **multiplie** le sol déjà dessiné : elle le fonce au soleil comme à l'ombre, sur tout sol (T3 : plus sombre et moins rouge, la paille jaune la rendait orange), et descend un peu la pente. Elle se pose au pied de la carcasse : sous la plaie, le corps la cacherait. Elle teinte aussi ce qui se dresse dans ses 12 premiers centimètres. Vue dans l'herbe du monde ouvert, de jour.

| Appel de `wounds.gd` | Quand |
|---|---|
| `setup(skin, plan, skeleton, feet_mesh, numéro, body)` | à la première prise ; s'accroche seul sous la peau |
| `tug(at, on, by, wide, long, across, turn)` | à chaque image d'une prise ; `by` nul quand la peau est revenue ; `across` : `away` x `ahead`, au repos ; `turn` : du repos à la pose. Sans ces deux-là, elle pince un point |
| `mark(list, lean_pm, left_pm, at_once)` | quand le compteur de la règle bouge ; `at_once` pour une carcasse retrouvée |
| `carry(turns)` | quand le corps bouge, et une fois après `mark` |
| `morsel(bite)` | le morceau entier, forme et matière, à accrocher à la gueule (il pend de son origine vers -Y, cuir vers +Z) ; à la prise, pas à la rupture : il se calcule |
| `foot(on, toward)` | le point, au pied du corps, du côté du mangeur ; le monde le pose sur son sol |
| `spill(at, ground, wide, up)` de `wound_spill.gd` | une fois, quand la bouchée cède ; `ground` : le point de `foot`, posé sur le sol ; `up` : la normale du sol |
| `close()` | une prise qui n'a rien laissé |

**Encore visible au banc, à revoir en jeu** : l'aisselle à moitié noire (à corriger si elle le reste sous la lumière du jeu) ; une voile coupée droit ; des points de dents trop réguliers ; une tache sans coulure depuis la plaie, et trop ronde quand elle est petite ; à la rupture, le creux paraît entier d'une image à l'autre, ce que la gueule doit cacher.

Réglages : `KEEP_*` (chair qui reste par partie), `LEAN_SHOWN`, `PROUD`, `STAIN`, `GLIDE`, `SHRINK`, `STRETCH`, `RIB_TOP` (plus haut : côtes plus noyées), `RIBS_LEAST` dans `wounds.gd` ; couleurs de la chair, de la côte dans `skin_bitten.gdshader` ; du poil souillé, `bared` et `bite_fringe` dans `bite.gdshaderinc`.

Coût, **non mesuré**, lu dans le code : rien pour une bête vivante, aucune texture en plus. Sur une carcasse mordue, au pixel : quatre bruits par creux proche (24 creux au plus, écartés d'abord par une boule), sept pour le bord, une quinzaine dans la chair, sept dans le poil souillé, quatre côtes au plus par pixel de fond. Lu : les uniformes des creux, `cage_span`, le sens du poil (`onward`). Passes : celles de la peau opaque, rien de plus ; aucun `varying` ajouté. Et un maillage à part par os découvert.

Limites : sous l'aisselle d'un corps couché, la peau suit l'épaule et la côte reste avec le tronc, si bien que le fond n'y montre pas d'os ; une bouche plus petite que la maille n'a pas de relief ; l'ombre portée est celle de la maille ; les voiles ne s'entament pas ; les fragments ne se voient qu'un quart de seconde ; à l'ombre, le cuir du morceau est presque noir.

Banc : `locomotion/carcass_bites_bench.gd`, verdict `BITES: PASS`, refusé à la moindre erreur du moteur ou de script (`-- --bodies=<recettes> --plan=<json> --shots=<dossier>`).
