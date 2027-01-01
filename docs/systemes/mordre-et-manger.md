# Mordre et manger, dans le monde ouvert

Jet « geste du joueur » du chantier de la morsure (1/01/2027). Règles : [spec 054](../specs/054-la-carcasse-entamee.md) et [spec 026](../specs/026-vivre-dans-le-monde-ouvert.md). **État : essayé dans le monde ouvert, avec un seul corps, de jour, en prairie (invite, vue des deux corps, trois morsures, mort, repas et sa caméra, lâcher)** ; le reste est dans « Ce qui n'a pas été essayé ».

## L'intention

Mots de Tom : « si le joueur ou une créature sauvage mange un corps mort on voit les morceaux qui s'enlèvent, tout procédural, **au même endroit que la bouche touche**, avec résistance des tissus » ; « pour la taille de la morsure il faut que ce soit en corrélation avec la taille de la bouche, la forme ».

### Temps par temps

1. **J'approche une bête.** Quand mes dents peuvent l'atteindre, l'invite dit « Mordre », avec ma touche. Elle se tait après trois morsures qui ont porté : j'ai compris.
2. **Je mords** (F, clic droit, RB ; un appui, une morsure). Le corps recule d'un rien puis se jette, la gueule s'ouvre en grand et claque. La caméra, derrière moi, avance un peu et plonge avec le coup : je sens la morsure même sans voir ma gueule. Le tout dure une demi-seconde, et je reste maître de mes pas.
3. **Je comprends l'issue sans lire un mot.** Les dents prennent : arrêt net de la caméra, bruit mat, la bête sursaute du côté du coup et crie. Elles glissent sur plus fort que moi : choc sec, la bête ne bronche pas. Elles ratent : claquement dans le vide, la caméra revient mollement.
4. **Je tue.** À la morsure de trop, la bête s'abat sur le flanc, là où elle est, avec son poids. Elle ne bouge plus. Ma gueule finit son geste, puis l'invite devient « Manger ».
5. **Je mange** (la touche de manger, tenue). Ma tête descend **là où je suis** : je me tiens à la cuisse, je mords la cuisse ; au cou, le cou. Les dents touchent la peau : là seulement la prise commence. La peau résiste et s'étire, je tire en reculant la tête par à-coups, le corps mort suit un peu ; puis ça cède d'un coup, et il manque un morceau à cet endroit, de la largeur de ma gueule. Le morceau pend de ma gueule ; je mâche, j'avale, et si je tiens toujours la touche la tête redescend à côté.
6. **Ma faim remonte quand la chair cède**, d'une marche à chaque morceau, jamais pendant que je tire pour rien. D'un creux au ventre plein : une vingtaine de secondes.
7. **Je lâche la touche, ou l'on me frappe** : la gueule lâche tout de suite, la tête remonte sans finir son geste, il ne reste que la marque des dents. Je peux fuir dans l'instant.
8. **La carcasse est vide** : l'invite disparaît, la tête se relève. Rien ne dit « vide » à l'écran : on le voit sur le corps.

### Les cas qui décident de la qualité

- **La gueule ne mord jamais le vide ni l'air au-dessus du corps** : si la tête n'arrive pas à la place visée, elle en prend une autre à sa portée ; si aucune ne convient, le corps se décale par petits pas ou l'invite se tait. Jamais un repas mimé à côté.
- **Un refus de la règle ne se voit pas et ne s'entend pas** : ni son, ni secousse, ni message.
- **Un corps qui ne mange pas de chair** peut mordre et tuer ; l'invite « Manger » ne lui est jamais montrée sur une carcasse.
- **Juste après la morsure qui tue**, tenir la touche de manger suffit : la tête descend dès que la gueule est libre, sans réappuyer.
- **Mordre en mangeant** lâche la carcasse et mord.
- **Au gîte, en vol, en nageant, couché, mort** : la touche ne fait rien.
- **Dans l'eau, on ne mord pas sans risque** : là où une bête ne peut pas venir me frapper, je ne peux pas la mordre non plus. La règle le tient, bête par bête ([troupeaux.md](troupeaux.md), « Le joueur dans l'eau ») : une courte sur pattes ne me suit que jusqu'à une demi-patte d'eau, et de plus profond ma morsure sur elle manque. Le geste suit `may_bite`, et l'invite demande aussi `HerdSim.can_reach(espèce)` ; aucun seuil à lui.

### Ce qu'on ne fait pas

Ni jet de sang, ni flaque, ni chiffre, ni barre de vie, ni viseur, ni ralenti. Pas de carcasse traînée ou emportée. Pas de son de repas en double : les anciens bruits de bouchée se taisent pour la chair. Pas de bête qui en tue une autre. Pas de règle dans Godot : il montre ce que la règle répond.

### Les réglages du joueur

La touche « Mordre » se change dans « Touches » (le clic droit reste en plus). « Mouvement réduit » : la caméra ne part plus avec le coup, et vient plus lentement montrer la gueule.

## Ce que c'est

Tout est branché dans `open_life.gd`, qui n'a que des appels. Godot ne décide de rien : il demande, puis montre la réponse.

| Fichier | Ce qu'il fait |
|---|---|
| `godot/world/open_bite.gd` | la touche « Mordre », les sons de l'issue, le coup de caméra, l'invite des premières fois |
| `godot/world/open_jaws.gd` | le geste : recul, élan, gueule ouverte, claquement, retour ; la gueule s'arrête sur la bête visée |
| `godot/world/open_bite_view.gd` | la caméra qui montre la gueule : trois quarts avant au repas ; les deux corps, de trois quarts arrière, devant une proie ou auprès d'une morte |
| `godot/world/trodden_grass.gd` | l'herbe couchée sous une carcasse, autour de celui qui la mange, et entre deux corps face à face |
| `godot/world/open_flesh.gd` | la touche « Manger » sur une carcasse : viser, se taire, lâcher ; les sons du repas ; les plaies montrées sur toutes les carcasses |
| `godot/locomotion/mouthful.gd` | une bouchée, de la place choisie à la déglutition ([creatures-manger-et-boire.md](creatures-manger-et-boire.md)) |
| `godot/world/open_table.gd` | la bouche pour les plantes et l'eau ; elle se retire quand la gueule mord ou tient de la chair |

- **Qui décide** : `WildSim.provoke` (a-t-on le droit de mordre ?), `HerdSim.bite` (la gueule s'ouvre), `bitten` d'`open_herds.gd` (l'issue), `now.target` et `now.meal` (6 : une carcasse à manger), `HerdSim.can_grip`, `grips` et `ends` (la prise). La faim remonte par le pont seul, à chaque morceau cédé.
- **L'ordre d'une image** (`open_world.gd`) : `drive`, puis `lunge`, l'avance du corps, `unlunge` ; `follow` ; `danger` pour le son ; `jolt` après la caméra ; `dine` après les bêtes. `lunge` et `unlunge` déplacent le corps le temps de sa pose : rien ne doit se glisser entre eux et l'avance.
- **Dans `dine`** : les plaies d'abord, puis la prise, puis sa fin, puis la peau qui suit les dents. La fin lit la bouchée sur le corps : avant les plaies, le morceau ne se détacherait pas.
- **La gueule s'arrête sur la bête** : le but de la tête est le point du tronc, du cou ou de la tête de la proie le plus proche du museau, à sa vraie hauteur, relu à chaque image jusqu'au claquement. L'élan du corps baisse avec la distance. Plus loin que `REACH`, ou sans proie, le geste est celui d'avant. Un corps à couronne sans cou ne vise pas : seul son élan se règle sur la distance. L'écart de côté se compte de la base du cou : au repos la tête regarde de côté, et une tête sans cou emmène la bouche loin de l'axe. Les dents fermées, la tête se retire tout droit avant de reprendre sa pose.
- **La caméra du repas** : dès que la tête descend, l'œil tourne autour du joueur vers un trois quarts avant, plus bas et plus proche, et y reste d'une bouchée à l'autre. Le côté se choisit une fois, parmi huit : sans tronc, sans talus, sans la morte devant la plaie. Le recul suit les deux corps. Touche relâchée ou manche poussé : elle revient. **Tourner la caméra la rend au joueur**, du côté que l'image montre, jusqu'au prochain repas. L'œil n'entre jamais dans le tronc ni la tête des deux corps.
- **La caméra devant une proie** : tant qu'une bête est devant la gueule (la condition de l'invite, qu'elle soit encore montrée ou non), l'œil monte et se recentre : les deux corps entiers, le regard entre eux. Sa pente reste douce (30° au plus). Un corps bas laisse voir la bête par-dessus son dos : l'œil reste presque derrière. Un corps haut la cacherait : l'œil passe de trois quarts, jusqu'à 43°. Elle suit la bête abattue pendant sa chute, puis la tient tant que le joueur reste auprès d'elle (`BESIDE`), qu'il marche ou non et que « Manger » soit offert ou pas ; une vivante devant la gueule passe avant. Le repas part de cette vue et y revient. Le cap, la visée et la vitesse de la caméra restent ceux du joueur : seule l'image penche, et sa main la penche en plus. S'il a pris la caméra pendant le repas, elle ne revient pas devant cette morte. Le coup de caméra de la morsure s'y ajoute.
- **Un corps sans cou** (la Dalle) ne se penche pas : tant qu'il mange, touche tenue, son museau avance sur cette morte, et le poitrail reste dehors ([collisions-des-corps.md](collisions-des-corps.md), règle 11). `open_flesh.gd` le dit à chaque image par `HerdSim.lean_over`.
- **Là où la bête ne peut pas venir chercher le joueur** (dans l'eau), ni « Mordre » ni cette vue : `HerdSim.can_reach(species)`, si le pont l'a. La touche, elle, mord toujours.
- **« Manger » s'efface pendant le repas**, touche tenue : elle couvrait la plaie. L'action reste offerte pour le reste du jeu (`offered`), seule l'image change.
- **La plongée passe devant** : tant qu'elle tient la vue, ni repas, ni proie, ni coup de caméra ([sous-l-eau.md](sous-l-eau.md), « La vue de plongée »). Pas essayé.
- **Hors de ces moments**, la vue ordinaire (`shore_camera.gd`) n'est pas touchée : `open_bite_view.gd` rend la main avant de l'écrire.
- **L'herbe couchée** passe par la carte des traces (`landscape/trail.gd`, `body`, [empreintes.md](empreintes.md)), comme le passage d'un corps : des taches rondes tout le long de la morte (`Creature.lying_frame`), dès qu'elle s'abat, et autour du mangeur. La carte relève l'herbe d'elle-même et s'efface en se recentrant : on recouche donc à chaque image à moins de 10 m du joueur, chaque seconde au-delà. Tant que la caméra montre une proie ou une morte à manger, l'herbe se couche aussi sous les deux corps et entre eux, de leur largeur.
- **Lâcher** : touche relâchée, manche poussé (0,3), coup reçu, morsure, mort, voyage, origine du monde déplacée. Tout passe par `OpenFlesh.drop`, qui ne fait rien hors d'un repas de chair : sans cette garde, elle couperait une plante ou une gorgée à chaque image.
- **Se taire** : après trois essais vains de suite (aucune place, ou refus de la règle), ou deux descentes ratées, « Manger » s'efface jusqu'à ce que la touche soit relâchée. Entre deux essais, le corps avance d'un petit pas vers la carcasse.
- **Le raté claque une fois** : quand l'issue « manqué » et la fermeture des dents sont toutes deux là, dans un ordre ou dans l'autre.
- **Seul lecteur** : `open_flesh.gd` lit `HerdSim.ends()`, qui se vide à la lecture. Il garde les lignes du joueur et rend les autres à `herd_table.gd`, qui mène le geste des bêtes ([troupeaux.md](troupeaux.md)).

## Les réglages

Valeurs de départ, à régler sur captures.

| Constante | Valeur | Effet |
|---|---|---|
| `open_bite.gd` `AHEAD`, `STILL_AHEAD` | 0,5 m, 0,8 m | distance du museau où « Mordre » paraît, puis s'efface. Pour l'écran seulement |
| `BESIDE` | 1,5 longueur du joueur | en plus de ce que la morte tient au sol : jusqu'où la vue la garde |
| `LEARNT` | 3 | morsures qui portent avant que l'invite se taise |
| `FORTH`, `DIVE` | 8 % du bras, 1,5° | avance et plongée de la caméra |
| `STRIKE`, `STRUCK`, `SEARCH` | 0,10 s, 0,8, 0,20 s | le coup part vite, puis glisse encore tant que les dents cherchent |
| `HELD`, `BACK_HELD` | 0,05 s, 0,20 s | les dents prennent : arrêt net, puis retour |
| `REBOUND`, `BACK_SLIPPED`, `SETTLED` | 0,2, 0,07 s, 0,12 s | elles glissent : renvoi sec, un peu trop loin |
| `BACK_MISSED`, `SILENT` | 0,35 s, 0,45 s | elles ratent, ou l'issue ne vient pas : retour mou |
| `open_flesh.gd` `TRIES` | 3 | essais vains avant de se taire |
| `open_jaws.gd` `BESIDE`, `DEEP`, `WITHDRAWS` | 0,15, 1,25 hanche, 0,7 | écart de côté et descente permis vers une bête toute proche ; part du retour où la tête se retire tout droit |
| `open_bite_view.gd` `COME`, `BACK`, `AWAY` | 1,2 s, 0,9 s, 0,45 s | la caméra du repas vient, revient, revient quand on part ; × 1,8 (`CALMER`) avec « Réduire les secousses » |
| `TURNS`, `SLOPE` | 55 à 120°, 0,38 rad | côtés essayés depuis le cap du mangeur ; hauteur de l'œil |
| `SUBJECT`, `SHARE` | 0,75 et 0,6, 0,5 | ce qui règle le recul : hanche du mangeur et épaisseur de la morte, sur la moitié de la hauteur d'image |
| `LOW` | 0,3 | la plaie sous le milieu, en part de la demi-hauteur |
| `GRASPED` | 0,04 rad | ce qu'il faut tourner pour reprendre la caméra |
| `SIDE`, `OVER`, `HIDES` | 0,2 à 0,75 rad, 0,45 à 0,52 rad, 1 rad | devant une proie : l'œil de côté, et sa pente ; il est tout à fait de trois quarts quand, de derrière, il faudrait plonger de `HIDES` pour voir la bête |
| `ROOM`, `FARTHEST` | 0,6 et 0,68, 1,6 bras | part de la demi-image que remplissent les deux corps ; recul au plus |
| `BIGGEST`, `KEEPS` | 2 longueurs du joueur, 4 par seconde | ce qui compte d'une bête immense ; vitesse à laquelle le cadre suit |
| `SHOWS`, `LEAVES`, `GONE` | 0,6 s, 0,9 s, 0,9 s | il vient, il revient, et l'attente avant de croire la bête partie |
| `trodden_grass.gd` `GIRTHS`, `BLADE` | 2, 0,25 m | largeur d'herbe couchée autour de la morte |
| `STANDS`, `EATS` | 0,75 et 1,2 hanche | la même autour du mangeur et devant sa gueule |
| `shore_feeding.gd` `CALM`, `STEP_PACE` | 0,3, 35 % de la marche | manche qui reprend le corps ; allure des petits pas |

**« Mouvement réduit »** est le réglage « Réduire les secousses de l'écran » (`calm_shake`, page Confort) : la caméra ne part plus avec le coup ; celles du repas et de la proie, qui ne sont pas des secousses, viennent plus lentement. Il se voit maintenant aussi dans la pause du monde ouvert.

## Les limites

- L'invite « Mordre » repart de zéro à chaque lancement du jeu : le compte n'est pas sauvegardé.
- Lâcher une prise coûte trois secondes avant la suivante, comme un morceau avalé : c'est la règle.
- Un recentrage du monde pendant une bouchée la fait lâcher.
- Le sursaut de la bête mordue et le bruit de sa chute sont au jet « les bêtes » ; rien ici ne les joue.
- Une bête debout qui n'est pas devant la gueule du joueur ne couche l'herbe qu'en marchant.
- L'œil juge la place libre sur le tronc et la tête, pas sur les pattes, les ailes ni la queue : elles peuvent passer devant lui.
- Les prises des bêtes ne s'entendent pas.
- L'herbe couchée sous une morte ne tient qu'à moins de 21 m du joueur, là où s'arrête la carte des traces ; plus loin elle se relève, et se recouche en une seconde quand il revient.
- Un corps à couronne sans cou (la Dalle) tourne la tête de 0,5 radian au plus : une place plus haute ou plus basse lui est refusée, et l'invite peut se taire.

## Ce qui n'a pas été essayé

Essayés dans le vrai monde, avec un corps à tête de varan de 14,5 kg sur une bête de 7,8 kg : les morsures, la mort, le repas et sa caméra, les plaies, l'herbe couchée sous la morte. La vue des deux corps devant une proie et pendant sa chute aussi : ils étaient entiers, mais elle plongeait sur le dos de l'Éventail et cachait la proie ; repris au tour 3, **pas encore essayé**.

Défauts vus, à reprendre :

- **la nuit, le ventre à plus de 50 %, « Te coucher ici » prend la touche** devant une morte. C'est la règle 1 de la [spec 050](../specs/050-la-nuit-loin-du-gite.md), pas une panne ; devant une bête qu'on vient de tuer elle surprend : à reprendre ;
- un repas resté bloqué une fois pendant un essai (1/01/2027) : la fenêtre d'un autre essai s'est ouverte deux secondes avant, et Godot relâche les touches d'une fenêtre qui perd le focus. En jeu, perdre le focus met en pause. L'essai retient désormais la touche ;
- « Manger » qui ne venait qu'après quelques pas : lu dans le code, c'était l'essai. Il regardait avant que le jeu ait fait une seule image depuis que la bête gisait, puis tournait la caméra par `face`, qui remet la vue derrière. La portée pour manger dépasse celle pour mordre de 0,6 hanche. L'essai attend maintenant une demi-seconde, et dit si « Manger » est offert sur place ;
- `JAWS` reste rouge d'un cheveu : tout contre une bête basse, la gueule de l'Éventail la dépasse de 0,110 à 0,114 hanche, pour 0,100 admis (un demi-centimètre).

**Jamais essayé** :

- le retrait du museau d'un corps sans cou quand il fuit ou se couche en plein repas, et entre deux mortes côte à côte (la Dalle, elle, mange : trois bouchées en monde ouvert, touche relâchée, un pas de côté) ;
- diriger le joueur quand l'œil est de trois quarts : le cap des commandes reste derrière lui, l'image non ;
- cette vue sous bois, en côte, ou devant une bête bien plus grande que soi ;
- la caméra du repas en pente ou sous bois, et sa reprise à la souris et au manche ;
- l'herbe couchée entre deux corps debout, sous une carcasse de plusieurs mètres, et au bout d'un long repas ;
- `can_reach`, à l'écran.

Restent aussi à voir :

- si la tête descend bien là où l'on est, sur de vraies espèces, et si `seek` trouve vite sur un grand corps ;
- si l'arrêt de la caméra se lit, et si ses valeurs ne gênent pas à la longue ;
- le son sous la main : claquement du raté, glissement, avaler ;
- la manette (RB, X), et la touche reprise à un autre geste ;
- le changement de corps du menu de debug et le voyage en pleine bouchée ;
- la faim d'un creux au ventre plein, en secondes.

**Preuve sans fenêtre** : `godot --headless --path godot --script res://world/open_flesh_proof.gd`, `FLESH: PASS`. Elle joue la touche, la prise, le refus, le lâcher, la morsure, les deux caméras (sur la vraie, au-dessus d'un sol plat) et l'herbe sur une règle d'essai, et vérifie qu'une plante et une gorgée vont à leur bout. **Images** : `res://world/open_bite_shots.gd`, en fenêtre, `BITE SHOTS: PASS`.
