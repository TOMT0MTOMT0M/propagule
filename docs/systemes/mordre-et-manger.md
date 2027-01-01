# Mordre et manger, dans le monde ouvert

Jet « geste du joueur » du chantier de la morsure (1/01/2027). Règles : [spec 054](../specs/054-la-carcasse-entamee.md) et [spec 026](../specs/026-vivre-dans-le-monde-ouvert.md). **État : code écrit et branché dans le monde ouvert, rien n'a encore tourné** (voir « Ce qui n'a pas été essayé »).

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
- **Dans l'eau, on ne mord pas sans risque** : là où une bête ne peut pas venir me frapper, je ne peux pas la mordre non plus. Aujourd'hui, entre 45 et 55 cm d'eau, on le peut encore : la règle le corrige (« Morsure · les bêtes »), le geste suit `may_bite` et n'ajoute aucun seuil à lui.

### Ce qu'on ne fait pas

Ni jet de sang, ni flaque, ni chiffre, ni barre de vie, ni viseur, ni ralenti. Pas de carcasse traînée ou emportée. Pas de son de repas en double : les anciens bruits de bouchée se taisent pour la chair. Pas de bête qui en tue une autre. Pas de règle dans Godot : il montre ce que la règle répond.

### Les réglages du joueur

La touche « Mordre » se change dans « Touches » (le clic droit reste en plus). « Mouvement réduit » : la caméra ne bouge plus du tout avec la morsure.

## Ce que c'est

Tout est branché dans `open_life.gd`, qui n'a que des appels. Godot ne décide de rien : il demande, puis montre la réponse.

| Fichier | Ce qu'il fait |
|---|---|
| `godot/world/open_bite.gd` | la touche « Mordre », les sons de l'issue, le coup de caméra, l'invite des premières fois |
| `godot/world/open_jaws.gd` | le geste : recul, élan, gueule ouverte, claquement, retour |
| `godot/world/open_flesh.gd` | la touche « Manger » sur une carcasse : viser, se taire, lâcher ; les sons du repas ; les plaies montrées sur toutes les carcasses |
| `godot/locomotion/mouthful.gd` | une bouchée, de la place choisie à la déglutition ([creatures-manger-et-boire.md](creatures-manger-et-boire.md)) |
| `godot/world/open_table.gd` | la bouche pour les plantes et l'eau ; elle se retire quand la gueule mord ou tient de la chair |

- **Qui décide** : `WildSim.provoke` (a-t-on le droit de mordre ?), `HerdSim.bite` (la gueule s'ouvre), `bitten` d'`open_herds.gd` (l'issue), `now.target` et `now.meal` (6 : une carcasse à manger), `HerdSim.can_grip`, `grips` et `ends` (la prise). La faim remonte par le pont seul, à chaque morceau cédé.
- **L'ordre d'une image** (`open_world.gd`) : `drive`, puis `lunge`, l'avance du corps, `unlunge` ; `follow` ; `danger` pour le son ; `jolt` après la caméra ; `dine` après les bêtes. `lunge` et `unlunge` déplacent le corps le temps de sa pose : rien ne doit se glisser entre eux et l'avance.
- **Dans `dine`** : les plaies d'abord, puis la prise, puis sa fin, puis la peau qui suit les dents. La fin lit la bouchée sur le corps : avant les plaies, le morceau ne se détacherait pas.
- **Lâcher** : touche relâchée, manche poussé (0,3), coup reçu, morsure, mort, voyage, origine du monde déplacée. Tout passe par `OpenFlesh.drop`, qui ne fait rien hors d'un repas de chair : sans cette garde, elle couperait une plante ou une gorgée à chaque image.
- **Se taire** : après trois essais vains de suite (aucune place, ou refus de la règle), ou deux descentes ratées, « Manger » s'efface jusqu'à ce que la touche soit relâchée. Entre deux essais, le corps avance d'un petit pas vers la carcasse.
- **Le raté claque une fois** : quand l'issue « manqué » et la fermeture des dents sont toutes deux là, dans un ordre ou dans l'autre.
- **Seul lecteur** : `open_flesh.gd` lit `HerdSim.ends()`, qui se vide à la lecture. Le jour où une bête mange, c'est lui qui devra passer les lignes des autres mangeurs.

## Les réglages

Valeurs de départ, à régler sur captures.

| Constante | Valeur | Effet |
|---|---|---|
| `open_bite.gd` `AHEAD`, `STILL_AHEAD` | 0,5 m, 0,8 m | distance du museau où « Mordre » paraît, puis s'efface. Pour l'écran seulement |
| `LEARNT` | 3 | morsures qui portent avant que l'invite se taise |
| `FORTH`, `DIVE` | 8 % du bras, 1,5° | avance et plongée de la caméra |
| `STRIKE`, `STRUCK`, `SEARCH` | 0,10 s, 0,8, 0,20 s | le coup part vite, puis glisse encore tant que les dents cherchent |
| `HELD`, `BACK_HELD` | 0,05 s, 0,20 s | les dents prennent : arrêt net, puis retour |
| `REBOUND`, `BACK_SLIPPED`, `SETTLED` | 0,2, 0,07 s, 0,12 s | elles glissent : renvoi sec, un peu trop loin |
| `BACK_MISSED`, `SILENT` | 0,35 s, 0,45 s | elles ratent, ou l'issue ne vient pas : retour mou |
| `open_flesh.gd` `TRIES` | 3 | essais vains avant de se taire |
| `shore_feeding.gd` `CALM`, `STEP_PACE` | 0,3, 35 % de la marche | manche qui reprend le corps ; allure des petits pas |

**« Mouvement réduit »** est le réglage « Réduire les secousses de l'écran » (`calm_shake`, page Confort) : la caméra ne bouge plus avec la morsure. Il se voit maintenant aussi dans la pause du monde ouvert.

## Les limites

- L'invite « Mordre » repart de zéro à chaque lancement du jeu : le compte n'est pas sauvegardé.
- Lâcher une prise coûte trois secondes avant la suivante, comme un morceau avalé : c'est la règle.
- Un recentrage du monde pendant une bouchée la fait lâcher.
- La bête mordue crie et fuit, mais ne sursaute pas du côté du coup, et sa chute est muette : deux demandes à la session des bêtes.
- Les bêtes ne mangent pas encore de carcasse.
- Un corps à couronne sans cou (la Dalle) tourne la tête de 0,5 radian au plus : une place plus haute ou plus basse lui est refusée, et l'invite peut se taire.

## Ce qui n'a pas été essayé

**Rien n'a tourné : ni Godot, ni la preuve, ni les prises d'images.** Restent à voir en particulier :

- si la tête descend bien là où l'on est, sur de vraies espèces, et si `seek` trouve vite sur un grand corps ;
- si l'arrêt de la caméra se lit, et si ses valeurs ne gênent pas à la longue ;
- le son sous la main : claquement du raté, glissement, avaler ;
- la manette (RB, X), et la touche reprise à un autre geste ;
- le changement de corps du menu de debug et le voyage en pleine bouchée ;
- la faim d'un creux au ventre plein, en secondes.

**Preuve sans fenêtre** : `godot --headless --path godot --script res://world/open_flesh_proof.gd`, `FLESH: PASS`. Elle joue la touche, la prise, le refus, le lâcher, la morsure et la caméra sur une règle d'essai, et vérifie qu'une plante et une gorgée vont à leur bout. **Images** : `res://world/open_bite_shots.gd`, en fenêtre, `BITE SHOTS: PASS`.
