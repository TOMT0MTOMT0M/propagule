# Pose et allures

> **Chantier en cours** : galop, nage (lot C2 ; aussi trot, éventail, chapelet, bipède, atterrissage). `rig.gd`, `gait.gd`, `film.gd` et `flight_film.gd` sont modifiés et non commités. Cette page décrit l'état commité.

Entrée : [creatures.md](creatures.md). Étude : [locomotion.md](../references/locomotion.md).

## Qui décide quoi

- **Rust** décide où est le corps, à quelle vitesse, s'il saute, nage ou vole (`walker.rs`, `aloft.rs`, d'après les capacités).
- **Godot** décide seulement la pose. Elle n'est pas synchronisée : deux clients peuvent différer d'un pas.

## Où est le code (`godot/locomotion/`)

| Fichier | Rôle |
|---|---|
| `motor.gd` | recopie l'état de mouvement rendu par `CreatureBody.advance` |
| `body_plan.gd` | lit le squelette : colonne, cou, tête, queue, pattes, ailes, ceintures (`read`) |
| `rig.gd` | toute la pose (`advance`) |
| `gait.gd` | l'allure : phases, facteur d'appui, fréquence, foulée |
| `joint_drive.gd` | dernière étape, os par os : la pose voulue devient la pose affichée ; tonus des muscles |
| `creature.gd` | assemble le tout (`advance`, `travel`) |

`rig.advance` enchaîne : allure, réception, pieds, appuis du tronc, colonne, pattes, bras, queue, tête, ailes, `drive`.

## Les allures

Une seule loi pour tous les corps : une vague qui remonte de l'arrière vers l'avant, les deux flancs en opposition.

| Paires de pattes | Allures |
|---|---|
| 1 | marche, course (phase de vol) |
| 2 | pas, trot, galop |
| 3 et plus | vague, intermédiaire, tripode |

La vitesse est lue en nombre de Froude : même allure à toutes les tailles. Le galop n'existe que si le corps en est capable (`gallop_from`, des capacités) et avec deux paires, jamais sur des pattes articulées (la mante).

### Foulée, cadence et hauteur de marche

Pour un corps à une ou deux paires de pattes dressées sous lui (`Gait.fit`). Les pattes étalées, articulées et les trois paires et plus gardent leur loi d'avant.

1. **Foulée voulue** : la plus longue de deux lois, `2,3·h·Fr^0,3` et `vitesse ÷ 4,19·M^-0,15`. La seconde donne la cadence d'un animal de cette masse au passage du trot au galop ; au-delà la cadence ne monte presque plus, c'est la foulée qui s'allonge.
2. **Chemin que la patte balaie** pendant l'appui (`Span`) : patte presque tendue, canon redressé, plus le glissement de l'omoplate, pour la hanche la plus basse admise : le plancher de la règle 4. La paire la plus courte décide.
3. **Appui** : si la foulée voulue dépasse ce chemin, l'appui se raccourcit et le corps vole, jamais sous `BRIEFEST` ; au grand trot, une part seulement (`BRISK`). La foulée est rognée seulement après.
4. **Hauteur** : la plus haute qui laisse faire ce chemin, entre `LOWEST` et `HIGHEST`. Un corps **redressé** (`stands_tall`, décision 325 : sept bâtis de la faune, quatre pattes dressées) a sa loi : au pas et au trot (Froude sous 1), il ne descend pas sous `WALKING` : c'est la foulée qui raccourcit. Il cède, jusqu'à `LOWEST`, seulement pour que sa cadence reste sous `UNHURRIED` fois celle du passage au galop. De Froude 1 à 2 le plancher rejoint `LOWEST`, celui du galop. À l'arrêt il n'y a pas de foulée à faire : la hanche ne descend pas pour elle, même en pente. Ses pattes avant se lèvent moins au trot. À deux pattes, ou à six, rien ne change, même si on le demande, même à l'arrêt. Pour tous, une patte en colonne (très gros animal, tatou) reste tendue au pas, mais descend s'il le faut pour garder `COLUMN_PATH` du chemin de la loi : sinon elle trottine. En marche, l'appui se centre sous la hanche, qui a donc moins à descendre.
5. **Pente** : `Gait.grade`, lue sur les pieds, sans signe. Une moitié de l'appui est en contrebas : la portée se calcule sur le sol incliné (`farthest`), et la hanche descend d'autant. Le tronc se tient au-dessus du sol **sous la hanche**, pas sous le pied posé loin devant (`floor_under`), et il avance avec la pente au lieu de traîner derrière. Un pied en l'air suit la pente, et ce qui le déplace le remonte d'autant.

### Cuisse prise dans le flanc

Le haut de la cuisse d'un mammifère est dans la peau du tronc : au-delà d'un certain angle, le genou sort du flanc en boule. `_tucked` (`rig.gd`) et `tucked` (`legs.rs`) bornent en douceur l'angle du fémur vers l'avant, dans le plan du tronc : 55° ou 20° de plus qu'au repos, le plus grand des deux, et 15° de plus au galop. Pied posé, l'appui ne bouge pas et c'est le canon qui se couche ; pied levé, il suit. Au poser, une patte tendue au bout de ses os ne laisse pas la cuisse descendre plus : le pied glisserait. Elle peut alors dépasser sa borne. La règle vaut pour toute patte dressée, genou devant ; pas pour une patte étalée, articulée ou un coude.

### Genou et jarret arrière liés

Chez une bête (`links_hocks` de `creature.gd`, décision 351), le jarret ne se choisit pas : il plie toujours de la même part que le genou, celle du corps debout (`reciprocal` dans `legs.rs`, `_reciprocal` dans `rig.gd`). Pour un écart donné de la hanche au pied, il n'y a donc qu'une forme de patte, la même en l'air et au sol. Avant, la borne de la cuisse couchait le canon en l'air pour garder le pied en place, le jarret passait à l'envers, et la patte se remettait à l'endroit d'un coup à la pose. La règle vaut à l'arrêt, à toutes les allures et bouche au sol, pour les pattes arrière dressées qui ont un métapode ; pas en glissade, à la nage ni en plané, ni pour une patte articulée ou étalée. **Le joueur ne l'a pas encore** : ses corps à pattes arrière dressées ont le même défaut.

### Un pied qui part trop tôt, une image trop longue

Rien dans la marche ne doit compter en images.

- Une patte presque tendue quitte le sol un peu avant l'heure. Chez une bête redressée, on le prévoit `TAUT_AHEAD` secondes à l'avance (1/120), et non deux images : à 30 images par seconde le pied partait deux fois plus tôt qu'à 60.
- Parti avant l'heure, il se pose à l'heure de l'appui suivant (`stretch` de `Foot`). Au bout d'un pas ordinaire, il retombait dans le temps du lever, qui le relevait : l'appui était sauté.
- Au-delà de `LONGEST` (1/55 s), une bête joue l'image en deux demi-pas, le corps à mi-chemin dans le premier.

### Pied en l'air, lancé

Un pied part de l'arrêt et y revient. Avec une foulée longue, il dépassait beaucoup la hanche devant et derrière, et la jambe se tordait. Lancé, ses rampes sont plus brèves (`RAMP`) et il ne s'écarte guère plus que son appui (`ASTRIDE`), dans `feet.rs` et `rig.gd`.

| Valeur | Réglage | D'où |
|---|---|---|
| Cadence au passage trot-galop | 4,19·M^-0,15 Hz | [science du vivant](../references/science-du-vivant.md), « Fréquence de foulée à ce passage », l. 107 |
| Foulée selon Froude | 2,3·h·Fr^0,3 | [biomécanique](../references/biomecanique.md), l. 45, citée [C] : coefficient non vérifié à la source |
| `HIGHEST` | 0,97 | estimé : les angles de repos de la fiche [anatomie des mammifères](../references/anatomie-mammiferes.md), § 2, l. 56, sont pris à mi-appui en marche lente |
| `LOWEST` | 0,86 | estimé |
| `WALKING` | 0,927 | estimé, sur les images de S03 (décision 325) |
| `UNHURRIED` | 0,85 | estimé (décision 325) |
| Levée d'un pied, devant comme derrière | 0,11 hanche, et 0,07 de plus à Froude 1 ; 0,15 au petit trot | choisi par Tom pour les pattes avant, sur le film de S03 (01/01/2027) ; aucune mesure trouvée |
| `BRIEFEST` | 0,17 et 0,24 (bipède) | estimé |
| `BRISK`, `COLUMN_PATH` | 0,4 et 0,92 | estimés |
| `THIGH_MOST` | 55° | estimé, d'après 52 à 54° chez un chat au pas (extrait, à confirmer) |
| `THIGH_OVER_REST`, `THIGH_GALLOP`, `HOCK_LAID` | 20°, 15°, 0,95 rad | estimés |
| `RAMP`, `ASTRIDE` | 0,16 du pas, 1,25 demi-appui | estimés |

### Avant et après (26/12/2026)

Banc hors écran, sol plat. Hanche : part de la hauteur debout. Cadence en foulées par seconde ; « comptée » sur les poses de pied. `4,19·M^-0,15` vaut au passage du trot au galop : au pas et au trot, une cadence plus basse est normale. Vitesses inchangées.

| Corps | Allure | Vitesse (m/s) | Hanche moyenne | Foulée (m) | Cadence réglée | Cadence comptée | 4,19·M^-0,15 | Appui | Fémur au plus haut |
|---|---|---|---|---|---|---|---|---|---|
| 32, 250 kg | pas | 0,95 | 0,87 → 0,93 | 0,93 → 0,93 | 1,02 → 1,02 | 1,02 → 1,02 | 1,83 | 0,68 → 0,68 | 105° → 70° |
| 32, 250 kg | trot | 2,03 | 0,87 → 0,87 | 1,29 → 1,47 | 1,58 → 1,38 | 1,77 → 1,50 | 1,83 | 0,54 → 0,54 | 105° → 75° |
| 32, 250 kg | passage | 5,33 | 0,91 → 0,96 | 2,62 → 2,91 | 2,03 → 1,83 | 2,23 → 2,02 | 1,83 | 0,22 → 0,22 | 110° → 78° |
| 32, 250 kg | fuite | 7,01 | 0,92 → 0,93 | 3,09 → 3,83 | 2,27 → 1,83 | 2,50 → 1,98 | 1,83 | 0,21 → 0,21 | 114° → 89° |
| 45, 169 kg | pas | 0,72 | 0,84 → 0,91 | 0,50 → 0,54 | 1,46 → 1,34 | 1,45 → 1,35 | 1,94 | 0,68 → 0,68 | 88° → 57° |
| 45, 169 kg | trot | 1,55 | 0,83 → 0,84 | 0,63 → 0,85 | 2,47 → 1,81 | 2,45 → 2,00 | 1,94 | 0,54 → 0,54 | 76° → 61° |
| 45, 169 kg | passage | 4,40 | 0,87 → 0,90 | 1,51 → 2,27 | 2,92 → 1,94 | 3,12 → 2,10 | 1,94 | 0,22 → 0,20 | 87° → 67° |
| 45, 169 kg | fuite | 6,70 | 0,87 → 0,91 | 1,60 → 2,71 | 4,17 → 2,47 | 4,55 → 2,62 | 1,94 | 0,21 → 0,17 | 91° → 70° |
| 7, 520 kg | pas | 0,97 | 0,83 → 0,90 | 0,88 → 0,96 | 1,10 → 1,00 | 1,07 → 1,07 | 1,64 | 0,68 → 0,68 | 90° → 60° |
| 7, 520 kg | trot | 2,07 | 0,82 → 0,83 | 1,11 → 1,52 | 1,86 → 1,36 | 1,85 → 1,50 | 1,64 | 0,54 → 0,53 | 88° → 67° |
| 7, 520 kg | passage | 5,48 | 0,86 → 0,90 | 2,67 → 3,34 | 2,05 → 1,64 | 2,20 → 1,82 | 1,64 | 0,22 → 0,22 | 98° → 69° |
| 7, 520 kg | fuite | 6,64 | 0,87 → 0,88 | 2,85 → 4,05 | 2,33 → 1,64 | 2,55 → 1,75 | 1,64 | 0,21 → 0,20 | 96° → 71° |
| 37, 485 kg | pas | 1,05 | 0,82 → 0,90 | 1,13 → 1,14 | 0,93 → 0,92 | 0,93 → 0,97 | 1,66 | 0,68 → 0,68 | 89° → 57° |
| 37, 485 kg | trot | 2,24 | 0,82 → 0,84 | 1,43 → 1,79 | 1,57 → 1,25 | 1,55 → 1,38 | 1,66 | 0,54 → 0,54 | 89° → 66° |
| 37, 485 kg | passage | 5,83 | 0,86 → 0,93 | 3,18 → 3,52 | 1,83 → 1,66 | 2,00 → 1,82 | 1,66 | 0,22 → 0,22 | 98° → 68° |
| 37, 485 kg | fuite | 8,09 | 0,87 → 0,89 | 3,67 → 4,88 | 2,21 → 1,66 | 2,42 → 1,80 | 1,66 | 0,21 → 0,20 | 105° → 73° |
| 48 (graine 2), bipède, 37 kg | pas | 0,65 | 0,95 → 0,96 | 0,43 → 0,43 | 1,49 → 1,49 | 1,45 → 1,45 | 2,44 | 0,69 → 0,69 | 100° → 81° |
| 48 (graine 2), bipède, 37 kg | trot | 1,39 | 0,94 → 0,95 | 0,69 → 0,69 | 2,02 → 2,02 | 2,00 → 2,00 | 2,44 | 0,57 → 0,57 | 96° → 65° |
| 48 (graine 2), bipède, 37 kg | fuite | 6,72 | 0,94 → 0,89 | 1,50 → 2,62 | 4,48 → 2,56 | 5,05 → 2,95 | 2,44 | 0,32 → 0,24 | 87° → 79° |
| runner, 51 kg | pas | 0,85 | 0,84 → 0,93 | 0,75 → 0,75 | 1,13 → 1,13 | 1,12 → 1,12 | 2,32 | 0,68 → 0,68 | 108° → 70° |
| runner, 51 kg | trot | 1,83 | 0,83 → 0,87 | 1,04 → 1,19 | 1,75 → 1,54 | 1,75 → 1,62 | 2,32 | 0,54 → 0,54 | 108° → 74° |
| runner, 51 kg | passage | 4,76 | 0,87 → 0,97 | 2,11 → 2,11 | 2,26 → 2,26 | 2,38 → 2,50 | 2,32 | 0,22 → 0,22 | 117° → 83° |
| runner, 51 kg | fuite | 9,85 | 0,88 → 0,90 | 2,67 → 4,03 | 3,69 → 2,44 | 4,05 → 2,60 | 2,32 | 0,21 → 0,17 | 120° → 103° |
| stalker, 17 kg | pas | 0,69 | 0,83 → 0,90 | 0,46 → 0,49 | 1,48 → 1,41 | 1,48 → 1,55 | 2,74 | 0,68 → 0,68 | 89° → 60° |
| stalker, 17 kg | trot | 1,47 | 0,82 → 0,83 | 0,59 → 0,77 | 2,51 → 1,91 | 2,50 → 2,10 | 2,74 | 0,54 → 0,54 | 91° → 66° |
| stalker, 17 kg | passage | 3,71 | 0,86 → 0,95 | 1,34 → 1,36 | 2,77 → 2,73 | 2,98 → 2,98 | 2,74 | 0,22 → 0,22 | 101° → 67° |
| stalker, 17 kg | fuite | 7,62 | 0,84 → 0,89 | 1,50 → 2,46 | 5,08 → 3,10 | 5,45 → 3,33 | 2,74 | 0,21 → 0,17 | 107° → 83° |
| heavy (colonne), 1057 kg | pas | 0,99 | 0,96 → 0,93 | 0,71 → 0,94 | 1,39 → 1,06 | 2,05 → 1,07 | 1,47 | 0,68 → 0,68 | 51° → 48° |
| heavy (colonne), 1057 kg | trot | 2,13 | 0,89 → 0,87 | 0,90 → 1,55 | 2,36 → 1,37 | 2,75 → 1,55 | 1,47 | 0,54 → 0,52 | 48° → 53° |
| heavy (colonne), 1057 kg | passage | 5,66 | 0,87 → 0,89 | 2,17 → 3,84 | 2,60 → 1,47 | 2,73 → 1,57 | 1,47 | 0,22 → 0,22 | 66° → 62° |
| heavy (colonne), 1057 kg | fuite | 7,14 | 0,88 → 0,90 | 2,31 → 4,84 | 3,09 → 1,47 | 3,27 → 1,57 | 1,47 | 0,21 → 0,17 | 77° → 64° |

**À la plus vive allure, de 2 à 10 pattes** (95 % de la pointe, à plat, 27/12/2026). Seuls les corps à quatre pattes galopent ; les autres courent. Huit pattes : pas mesuré, aucun corps du banc n'en a. À six et dix pattes, l'ancienne loi reste : la cadence dépasse celle de leur masse, faute de foulée assez longue.

| Pattes | Corps | Vitesse (m/s) | Foulée (m) | Cadence réglée | Cadence comptée | 4,19·M^-0,15 | Appui |
|---|---|---|---|---|---|---|---|
| 2 | bipède du film, 449 kg | 9,42 | 5,62 | 1,68 | 1,85 | 1,68 | 0,28 |
| 4 | quadrupède du film, 494 kg | 8,95 | 5,41 | 1,65 | 1,88 | 1,65 | 0,21 |
| 4 | runner, 51 kg | 9,85 | 4,03 | 2,44 | 2,60 | 2,33 | 0,17 |
| 4 | heavy (colonne), 1057 kg | 7,14 | 4,84 | 1,47 | 1,57 | 1,47 | 0,17 |
| 4 | échasses, 270 kg | 11,82 | 6,81 | 1,74 | 1,90 | 1,81 | 0,21 |
| 6 | six pattes du film, 483 kg | 7,07 | 2,60 | 2,72 | 2,73 | 1,66 | 0,38 |
| 10 | chapelet, 89 kg | 9,38 | 2,05 | 4,58 | 4,63 | 2,14 | 0,38 |

Contrôle large : les 104 espèces des graines 1 et 2, quatre allures, à plat, en montée et en descente de 20 %. À 1 mm près, aucun pied posé ne glisse plus qu'avant, aucune articulation des doigts n'est plus enfoncée, aucun os n'est plus étiré. Médianes : cuisse au plus haut 103° → 69° au pas, 106° → 84° en fuite ; cadence en fuite 1,64 → 1,00 fois la loi. Au pas, aucune cadence ne monte.

**Qui marche redressé** : `stands_tall` de `creature.gd`, faux par défaut, à poser avant `setup` ; `Rig::stand_tall` en Rust, que le pont reçoit de lui.

| Corps | Loi |
|---|---|
| Bêtes du monde ouvert (`open_herds.gd`), bête vivante du bestiaire (`show_species` de `sheet_stage.gd`) | celle de leur bâti : la clé `stands_tall` de leur fiche |
| Joueur, autres joueurs (`open_friends.gd`), corps de l'éditeur et du passage, joueur vu au bestiaire, bêtes de la rive | celle d'avant, au bit près (voir « Ce qui garde la marche du joueur ») |
| Espèce de la faune incarnée par le menu de débogage | celle d'avant : elle est alors le joueur |
| Mort | aucune : il ne marche plus |

Pour l'ouvrir au joueur, aux autres joueurs et à l'éditeur : mettre `stands_tall` à vrai dans `creature.gd`. Le bestiaire pose le sien (`_tall` de `sheet_stage.gd`) : l'y changer aussi.

**Quel bâti** : une seule liste, `UPRIGHT` (`fauna/breeds.rs`), lue par `fauna::stands_tall`. Un bâti neuf garde la loi d'avant, et un essai oblige à le ranger. C'est un choix d'allure, à juger sur image, pas une loi de la nature : un tatou, lui, marche plutôt droit.

**Ce qui garde la marche du joueur au bit près** : `gait/before.rs` recopie la loi d'allure d'avant, et elle seule. Il ne couvre ni la levée du pied (`feet.rs`), ni `gait.gd`. La pose entière du joueur se compare à part, avant et après, et `pose_bridge_proof.gd` compare le pont à `rig.gd`.

**Si la clé se perdait**, la bête garderait la loi d'avant sans rien dire. L'essai du pont compare donc sa valeur à `fauna::stands_tall`, et la ligne `HERDS: species …` du monde ouvert l'affiche : `stands_tall true`, `false`, ou `absent`. `species.json`, que lit la planche (`species_shot.gd`), la porte aussi.

| Bâtis | Loi | Pourquoi |
|---|---|---|
| `courser`, `camelid`, `browser`, `sloper`, `grazer`, `duiker`, `bruin` | redressée | |
| `stalker` | d'avant | le félin marche pattes pliées |
| `otter`, `weasel` | d'avant | nos fiches les donnent plus pliés que le chat ; la fouine redressée prendrait 2,5 à 3,0 foulées par seconde sur 14 % (calculé) |
| `badger`, `burrower`, `delver`, `tatou` | d'avant | choix pour les fouisseurs, pas une règle : le tatou marche plutôt droit |
| `bulwark`, `wallower`, `tortoise` | d'avant | pattes en colonne, qui ont leur loi |
| `hulk`, `prowler`, `hound` | d'avant | ils presseraient le pas de plus de 10 % à plat, au petit trot, sur leur pire corps : 11,6, 10,3 et 15,1 % (mesuré). Dix pour cent est une règle, pas une moyenne |
| `springer` | d'avant | 10,2 % au trot du jeu sur son pire corps (mesuré) |
| `rooter` | d'avant | par choix : sa mesure, 6,8 %, ne l'impose pas |
| `hellbender`, `monitor`, `newt`, deux pattes, arthropodes | sans objet | la loi redressée ne les atteint pas |

**Cadence à plat**, en foulées par seconde, loi d'avant puis redressée. Mesuré le 1/01/2027 : moyenne des corps tirés, le plus léger compris ; « pire corps » aux trois allures de trot, 0,48, 0,50 (celle du jeu) et 0,53 de Froude. `an_upright_breed_does_not_hurry_on_the_flat` y refuse plus de 10 %. En broutant (Froude 0,095), rien ne change.

| Bâti redressé | Corps | Pas (Froude 0,2) | Petit trot (Froude 0,50) | Pire corps au petit trot |
|---|---|---|---|---|
| `courser` | 13 | 1,34 puis 1,34 | 1,61 puis 1,69 | +9,0 % |
| `camelid` | 16 | 1,31 puis 1,31 | 1,58 puis 1,64 | +6,1 % |
| `browser` | 16 | 1,34 puis 1,34 | 1,61 puis 1,68 | +8,1 % |
| `sloper` | 16 | 1,30 puis 1,30 | 1,56 puis 1,67 | +8,9 % |
| `grazer` | 16 | 1,33 puis 1,33 | 1,60 puis 1,62 | +5,6 % |
| `duiker` | 16 | 1,51 puis 1,51 | 1,82 puis 1,93 | +7,5 % |
| `bruin` | 16 | 1,67 puis 1,67 | 2,00 puis 2,00 | +0,4 % | 

Et ceux qu'on a laissés à la loi d'avant, s'ils se redressaient :

| Bâti | Corps | Pas | Petit trot | Pire corps au petit trot |
|---|---|---|---|---|
| `hulk` | 13 | 1,32 puis 1,34 | 1,59 puis 1,68 | +13,8 % |
| `prowler` | 19 | 1,52 puis 1,52 | 1,83 puis 1,95 | +9,6 % |
| `hound` | 16 | 1,52 puis 1,53 | 1,83 puis 2,03 | +14,5 % |
| `springer` | 16 | 1,78 puis 1,80 | 2,14 puis 2,21 | +10,2 % |
| `rooter` | 16 | 1,60 puis 1,62 | 1,92 puis 1,94 | +6,8 % | 

**La borne de 10 % ne vaut qu'à plat.** En pente, la foulée raccourcit et la cadence monte bien plus : sur 14 %, 18 à 22 % au pas et 2 à 15 % au petit trot chez `camelid`, `courser`, `sloper` et `grazer` (mesuré) ; 22 % pour S31, 808 kg, à 2,7 m/s en monde ouvert (1,06 puis 1,29 foulée par seconde, filmé). Le repère en pente est un autre : la cadence du passage au galop, `4,19·M^-0,15`, soit 1,53 pour S31. `a_walking_beast_does_not_crouch` demande de rester dessous, et rien de plus serré.

**Limite** : la pente se lit dans le sens de la marche. Une bête qui broute et tourne sur un versant voit donc sa hanche monter et descendre, de 4 % de sa hauteur, contre 8 avec la loi d'avant (mesuré sur un `courser` et un `sloper`, moins de 2 cm contre 3,4). `a_grazing_beast_does_not_bob_on_a_slope` imprime ce mouvement avant et après (`GRAZE:`).

**Au pas et au trot en pente, corps redressé** (décision 325, 01/01/2027). Calculé avec les formules du code, pas essayé : hanche en part de la hauteur debout ; puis foulées par seconde.

| Corps | Vitesse | À plat | Pente de 7 % | Pente de 14 % |
|---|---|---|---|---|
| S03, 86 kg | 0,80 m/s | 0,97 → 0,97 ; 1,02 → 1,02 | 0,95 → 0,95 ; 1,02 → 1,02 | 0,92 → 0,93 ; 1,02 → 1,07 |
| S03, 86 kg | 1,90 m/s | 0,91 → 0,93 ; 1,45 → 1,49 | 0,88 → 0,93 ; 1,45 → 1,70 | 0,86 → 0,91 ; 1,47 → 1,76 |

**Bassin au plus bas sur 14 %, au petit trot (Froude 0,53)**, en part de la hauteur debout. Mesuré sur le plus léger des corps tirés de chaque bâti, le pire des deux sens :

| Bâti | Loi d'avant | Redressé |
|---|---|---|
| `camelid` | 0,838 | 0,864 |
| `courser` | 0,838 | 0,886 |
| `sloper` | 0,832 | 0,865 |
| `grazer` | 0,833 | 0,857 |
| `browser` | 0,834 | 0,876 |
| `duiker` | 0,839 | 0,870 |
| `bruin` | 0,836 | 0,836 |

`a_walking_beast_does_not_crouch` juge `camelid`, `courser`, `sloper` et `grazer` : au moins 0,91 en broutant et au pas, 0,855 au petit trot. La loi d'avant y tombe au pas et au petit trot, dans les deux sens de la pente ; en broutant, elle peut passer : là, rien ne garde le gain. Les trois autres bâtis sont imprimés (`ALSO:`), pas jugés.

- **Le gain est petit au petit trot en pente**, 2 à 5 points : le bassin cède pour que la cadence reste tranquille. Chez `sloper`, le genou neuf (décision 326) en mange 3 : avec l'ancien, il serait à 0,891 (mesuré sur un corps voisin).
- **`bruin` n'y gagne rien** : sa cadence d'avant est déjà au plafond de la loi.
- **Vu en jeu** : S31 au petit trot en montée, avant et après, filmée par `dir-monde` (`out/essaim/dir-monde/betes-milieu/avant-apres/`) : genou à mi-appui de 79 à 105°, bassin de 0,890 à 0,933, pieds sans glissement.

**Vitesses et sauts des bêtes à sabots** : ce que le genou de la décision 326 leur coûte y est chiffré. Lus sur les corps, pas encore joués.

Limites connues :

- **Cadence en fuite au-dessus de la loi de plus de 15 %** : 30 espèces sur 104 (102 avant). Leurs pattes sont trop courtes pour leur vitesse de pointe : corps 45 (+27 %, accepté), tatous, tortues (+74 %), belettes, blaireau, loutres. Monitors et tritons ont les pattes étalées et gardent leur loi (plus de deux fois la cadence).
- Au poser, patte presque tendue, la cuisse dépasse encore sa borne : l'abaisser plus ferait manquer l'appui (au pire 12° au pas, 17° au trot, 29° en fuite sur les corps du test, genou sous la hanche).
- **Genou à l'appui** chez les pattes à sabot : le gabarit `HOOF_HIND` est passé de 101 à 115° (décision 326). Genou le plus fermé, pied posé, à plat, sur `camelid`, `courser`, `sloper` et `grazer` : 101 à 104° en broutant, 92 à 99° au pas, 85 à 91° au petit trot. `a_walking_beast_does_not_crouch` lit chaque patte arrière et demande au moins 97, 90 et 84° : l'ancien genou y tombe partout. Au plus, 109, 103 et 100° : au-delà, la patte marcherait raide. Le bison (`HEAVY_HOOF_HIND`) n'a pas été revu.
- **Le genou à l'appui ne dépend plus du nombre d'images** : pied posé, au moins 86° au petit trot de 30 à 120 images par seconde, sur le plat (`a_slow_game_does_not_crush_the_knee`) ; 84° en jeu pour S03, à 30 comme à 60 images, sur un sol de 0 à 15 %. En l'air il se plie bien plus, jusqu'à 63°, et c'est voulu. Coût des deux demi-pas : non chronométré ; d'un seul pas à 30 images, il tombait à 70° chez `browser` et 77° chez `sloper`.
- **Vitesse du genou et du jarret arrière** (`a_beast_never_snaps_its_hind_legs`) : 35° en 1/30 s au plus, du pas au petit trot. Les petits corps vont plus vite, jusqu'à 57° chez `tatou` : ils y sont nommés, avec leur valeur. C'est de la vitesse, pas un saut : à 240 images par seconde, aucun mouvement ne tient pour plus de la moitié dans une seule image. Une bosse en ajoute : S19, 21° au jarret sur un seul pas, la pente passant de +5 à -5 % en une demi-seconde, et 16° au plus sur les autres (filmé). À la course, rien ne borne cette vitesse (jusqu'à 83° sur la faune du monde 1).
- **Bouche au sol en marchant**, le tronc peut encore tomber de 30 cm en une image (`mouth.rs`), et les pattes avec lui : trois espèces sur 52, hors de cette règle.
- **À la prise de charge, le genou se ferme encore à 75°** (71 avant ; S31 au petit trot en montée, filmé). Laissé tel quel. Si Tom le voit : d'abord la hauteur (`WALKING`, puis `UNHURRIED`), qui ouvre le genou partout mais presse le pas ; sinon l'inclinaison du canon à la pose (`ankle` de `legs.rs` et son double dans `rig.gd`), car le jarret y est presque sous la hanche quand le sabot est devant. Cause probable, pas mesurée.
- **Patte avant levée de S31** : au petit trot, le bras monte presque à l'horizontale, comme un cheval de parade. C'était déjà là avant la marche redressée (vu sur le même film, avant et après). Pas corrigé.
- **Jugé pour l'entrée (01/01/2027, soir)** : S03 au petit trot filmée dans le monde ouvert sur `09abb229`, pied avant à 12 cm, aucun jarret à l'envers (une quarantaine d'images sur 105 avant). S31 en montée bonne aussi, mais sa prise est moins sûre : un commit a changé dans la copie pendant le film. Pas refilmé depuis l'entrée des têtes et du lac : les vieux trajets ne se rejouent plus (les troupeaux tirés ont changé, et l'outil de film suit encore l'ancienne règle).
- **Trois paires de pattes et plus : inchangées**, donc non corrigées. Un petit corps tiré à six pattes (3 kg) marche hanche à 60 % de sa hauteur, genou au-dessus de la hanche.
- Un renflement reste au genou du corps 45, au pas.
- Dalle et chapelet : mêmes mesures qu'avant, à plat et en pente. Leurs poses avaient été comparées au bit près sur la première version, pas sur celle-ci.

## Pose

- **Pieds** : posés par lancer de rayon ; cinématique à deux os ; une patte tendue à bout part en avance. L'extension et le repli sont amortis (`TAUT`, `FOLD`).
- **Tronc** : porté par des ressorts au-dessus des appuis ; il descend puis remonte à la réception.
- **Repos** : le poids passe d'un côté à l'autre, la tête fait des saccades, la patte déchargée se détend.
- **Doigts d'un pied levé** (`toes_up`, `_toes_up`) : ils se redressent juste assez pour que leur bout ne passe pas sous le sol visé.
- **Cou** : la chaîne vise d'abord sa cible d'un bloc, puis FABRIK ajuste. Sans cela, les derniers os, courts, se repliaient seuls (jusqu'à 165° entre deux voisins). Son **roulis** ne vient d'aucun repère fixe (`roll_neck`, `_roll_neck`) : il passe d'un os au suivant, et ce qui manque pour rejoindre l'assiette de la tête se partage entre toutes les articulations. Avant, il était réglé sur la verticale, et un os qui la franchissait se retournait de 180° : c'était le cou pincé des corps 45 et 48. La prise à la bouche passe par la même fonction.
- **Tête** : garde son assiette, regarde la cible (`look_target`), tombe quand le souffle manque.
- **Os portés** (`plan.carried`, `_pose_carried`) : mât, pédoncules, rayons d'étoile, croissant, et tout os que rien d'autre ne pose. Ils suivent leur parent d'un bloc, avec un léger ballant borné (`CARRIED_SWAY`), et leurs yeux avec eux.
- Une chair soudée d'un bout à l'autre n'est ni un bras ni une charge : elle ne raccourcit pas le cou (`_is_carried_limb`).
- Avant la première image calculée (`setup`, `move_to`), `_pose_rest` met tout le corps à sa pose de repos : aucun os à l'origine du monde.
- **Vol** (`_fly_feet`, `_loose_leg`) : pattes traînées le long du ventre, sorties dans la dernière demi-seconde.
- **Nage** : les mêmes fonctions ; qui nage en ramant bat des pattes, qui nage de la queue les traîne. Voir « Flotter ».
- **Membres et tronc** : un pied ramené est écarté du tronc (`_out_of_trunk`).

## Flotter

Un quadrupède qui nage (cerf, chien, tapir) est presque tout entier dans l'eau : dos à fleur, croupe plus basse que le garrot, cou relevé, tête dehors, pattes dessous. `locomotion/buoyancy.gd` le tire de la forme du corps, sans aucun nombre par espèce ; `Motor.float_with(plan, flesh)` est le seul endroit qui l'appelle, et le seul à appeler quand un corps change de `motor`.

- **Tirant d'eau** (`draft`) : des pieds d'un corps debout à la surface. 16 % de l'épaisseur du tronc dépasse, au plus haut du dos (`BACK_OUT`). L'épaisseur est celle de la peau (`flesh.gd`), sinon le rayon des os.
- **Assiette** : si la tête serait noyée, le nez se lève (`TRIM_LOW` à `TRIM_MOST`, 5 à 20°) et le cou se redresse (`NECK_MOST`, 55°), juste ce qu'il faut. Le nez est le vrai bout du museau (`plan.muzzle`), pas celui de l'os. Si cela ne suffit pas, le corps flotte plus haut, jamais noyé à moins de 55 % (`LEAST_SUNK`). Un corps à mât regarde et respire par son mât.
- **Où l'on perd pied** (`Walker::sunk`) : à 79 % du tirant d'eau, donc d'après la forme, et non plus à 75 % de la longueur des os de patte. Le courant prend dans la même mesure. De là jusqu'au tirant d'eau entier, les pieds suivent encore le fond : aucun saut de hauteur.
- **Cou relevé réparti** : un cou raide cassait au garrot et à la nuque. Le haut du dos prend 35 % du relèvement (`CREST_BACK`), la tête rend 20 % en levant un peu le nez (`CREST_SKULL`), et le cou fait un S : bas au départ, relevé au milieu, il revient vers la tête (`CREST_CURVE`, 0,60). La tête monte de quelques centimètres au plus : elle est un peu plus au sec que ne le calcule `buoyancy.gd`.
- **Pattes** : celles qui rament s'étendent sous le corps (`PADDLE_REACH`) sans entrer dans le fond, sinon le genou d'une patte étalée sort de l'eau ; celles qu'on traîne sont presque tendues, plus bas que la hanche.
- **À flot, le sol est le fond donné par le décor** (`_floor_under` rend `bed_level`) : sur la rive, un rayon s'arrêtait sur le plan posé sous la surface et le corps se tenait dessus.
- Banc : `swim_proof.tscn`, sans affichage (`--headless`) : hauteur de la peau par rapport à l'eau, partie par partie, et sauts au bord. Options en tête de `swim_proof.gd`.

Limites : un corps court dont la tête est portée au ras du ventre, sans cou, garde le garrot dehors (dalle, bêtes lourdes à tête basse). Pas de roulis ni de tangage dus aux vagues. Une DLL sans `set_trim` nage à plat, plus haut.

## Trouver le sol

Tous les rayons vers le sol partent de 100 m au-dessus du corps (`CAST_REACH` : `_cast` de `rig.gd`, `cast` de `feet.rs`, `_floor_under` de `creature.gd`, `_feel_ground` de `veil_rig.gd`), jamais du corps : parti d'une hanche, le rayon commençait sous une pente raide, la manquait et touchait le plan d'eau qui passe sous toute la rive. Exception : un corps qui plonge cherche le fond depuis lui-même, le plan qui porte les nageurs étant au-dessus de lui. Un corps trouvé sous le relief y est reposé dans l'image (`_surface`), sans chute ni arrêt. Lancé dans une pente raide ou en plein saut, le bassin est en plus tenu au-dessus du relief (`clear_ground` de `trunk.rs`, `_clear_ground` de `rig.gd`). **Conséquence** : un toit ou un surplomb solide doit sortir du masque de ces rayons, sinon les corps montent dessus ; il n'y en a aucun à ce jour. Un saut qui rencontre la pente est porté par elle (`Walker::fly`), bassin tenu lui aussi ; la nage et le vol ailé ne le sont pas.

## Pattes au repos (spec 015, lot 1)

Même règle dans `rig.gd` et dans `creature_mesh::rig` (`feet.rs`, `trunk.rs`).

- **Arrêt** : le corps ne marche plus (moins de 0,12 m/s aux pieds). `_watch_rest` compte le temps d'arrêt ; il repart de zéro si le corps marche, quitte le sol ou s'écarte de plus de `REST_TO`.
- **Replacement** : la patte la plus mal posée d'abord, une seule en l'air, une fois par patte, et seulement si elle y gagne plus de `REST_TO`. La fenêtre (`_rest_window`) laisse à chacune le temps de son pas, l'une après l'autre : 1,3 s pour un quadrupède de 0,4 m de hanche, 3 à 5 s pour les grands corps à beaucoup de pattes. Ensuite tout est verrouillé.
- **Patte trop tendue à l'arrêt** : le tronc descend vers elle (`REST_SINK`) au lieu de la lever, et ne se balance que de ce que les pattes permettent (`_sway_room`) : presque rien pour une dalle.
- **`footfall`** : à chaque pas de marche, de pivot sur place et de réception. Pour un replacement à l'arrêt, seulement si le pied a parcouru `STEP_WAY` de la foulée, à plus de `STEP_IMPACT`. L'impact est la vitesse moyenne du pas : le pied arrive toujours à vitesse nulle.

| Réglage | Valeur | Unité |
|---|---|---|
| `REST_FROM` (départ) | 0,10 | longueur de patte, écart à la place de repos |
| `REST_TO` (retour, et corps qui a bougé) | 0,05 | longueur de patte |
| `_rest_window` | nombre de pattes + 1 | durée d'un replacement (0,42 × racine de la hauteur) |
| `REST_SINK` | 0,25 | hauteur du tronc |
| `STEP_WAY` | 0,20 | foulée |
| `STEP_IMPACT` | 0,07 | racine(g × hauteur) |

Limites : le sol qui monte ou descend sous un corps immobile n'est pas suivi par ses pieds avant qu'il bouge. En pente de 28°, après une course finie en pente (15°) ou un demi-tour rapide arrêté net, un pied tendu à bout peut suivre le tronc de 1 à 11 cm, sans bruit. Les traces de `out/essaim/dir-creatures/perf-1/` datent d'avant cette règle et ne valent plus.

## Voir et mesurer

- `locomotion_proof.tscn` : touches 1 à 7, B pour voir les appuis.
- `--sheet=chemin.png` : six images d'un cycle, caméra fixe.
- `--metrics=secondes` : lignes `LOCO` (pattes dans le tronc, glissement, surextensions, à-coups de genou).
- Films : `film.tscn` (allures et sauts), `flight_film.tscn` (vol et nage).

Détails : [bancs](creatures-bancs-et-planches.md).

## Réglages

| Quoi | Où |
|---|---|
| `TAUT_FROM`, `TAUT`, `FOLD_FROM`, `FOLD`, `LANDING_S`, `AIRBORNE_HIPS`, `HEAD_YAW` | en tête de `rig.gd` |
| Facteur d'appui, retard entre pattes, seuils de Froude, foulée | `gait.gd`, `advance` |
| Hauteur de marche, appui le plus bref | `HIGHEST`, `WALKING`, `UNHURRIED`, `LOWEST`, `BRIEFEST` de `gait.gd` et `gait.rs` |
| Angle de la cuisse, canon couché | `THIGH_*`, `HOCK_LAID` de `rig.gd` et `legs.rs` |
| Souplesse musculaire | `joint_drive.gd` (cinématique ; point de remplacement pour un modèle musculaire) |
| Vitesses, saut, souffle | Rust : `tuning.rs`, `walker.rs` |

## État honnête (lot C2, jugé sur `out/essaim/dir-creatures/lot-c2/planche-film-allures.png` et `planche-film-vol.png`)

Mesures de l'agent sur 420 images par corps et par allure ; « saut » = image où la vitesse du genou change de plus de 500 ou 1000 °/s.

| Point | État |
|---|---|
| Trot du quadrupède | atténué : pire saut 857 → 734 °/s, pattes dans le tronc 58 → 4 |
| Galop du quadrupède | très atténué : sauts > 1000 de 86 à 3 ; suspension peu lisible, non mesurée |
| Éventail, chapelet | atténués ; le chapelet lancé reste le plus nerveux |
| Bipède | pattes dans le tronc 31 → 1 (course) |
| Atterrissage | pied porteur à 1 mm du sol, saut du genou à la pose divisé par deux environ |
| Nage | quadrupède qui rame en alternance (sens corrigé) ; vu une fois |
| Ressorts sur petits corps | solution exacte : aucune valeur non finie de 1/30 à 1/144 s pour des hanches de 0,14 et 0,05 m ; le ramassé du saut descend à 0,55-0,65 de la hauteur |
| Régressions | dalle au trot : sauts > 500 de 56 à 144 ; chapelet au pas 0 → 4 |
| Vol plané d'approche | les ailes font un paquet froissé au-dessus du dos (vu sur la planche du film de vol) : à corriger côté ailes |
| En jeu sur la rive | non vérifié |

Films : `out/essaim/dir-creatures/lot-c2/film-allures.mp4` (12 s), `film-vol.mp4` (21 s). Commandes : `--write-movie <sortie.avi> --fixed-fps 30 res://locomotion/film.tscn -- --cut=gaits` et `res://locomotion/flight_film.tscn -- --cut=flight`.

Réglages ajoutés : dans `gait.gd`, `low` (hauteur de marche), `goal_duty` (part d'appui), `_flank` (décalage gauche-droite), `tight` (onde des corps à plus de trois paires) ; dans `rig.gd`, `TOE_OFF`, `PEAK_AT`, `STEP_LIMIT` (borne des ressorts par pas de temps).

## Reste à faire

- Suspension du galop, chapelet lancé, dalle au trot (régression), genou du quadrupède encore à 3656 °/s en pointe dans `locomotion_proof`.
- Très petits corps (0,05 m) qui décollent du sol sur terrain bosselé.
- `rig.gd` fait 1478 lignes (`gdlint` en admet 1000) : à découper.
- Coût par patte non mesuré.

## Le mât regarde (lot S2, 22/12 au soir)

Quand tous les yeux sont réunis sur un os porté et dressé (Échasses, Coureuse), cet os est le **mât** (`Plan.mast`, trouvé par `Creature._find_mast`) : c'est lui qui prend le regard (`_gaze`, lacet et tangage, même ressort), le bout du tronc ne pivote presque plus, et `eye_point()` rend le haut du mât. `organs.gd` (`_plan_face`) lui pose un visage : renflement, trois yeux grandis et écartés ; les poches et les yeux en plus de la robe ne sont plus dessinés sur le mât. Un os dressé qui porte tous les yeux compte comme mât même si la recette le désigne comme tête. Limites : le renflement est lisse et brillant à côté de la peau, le bout du mât dépasse en bouton, à 40 m les yeux ne font pas un point clair net. Planches : `out/essaim/dir-creatures/lot-s2/planche.png`, `lot-s1/planche.png`.

## Vitesse de pointe (spec 015, lot 2, 23/12)

Code : `creature_core`, `ground()` dans `capabilities.rs`, constantes dans `tuning.rs`. Tout en entiers. Décision 95, provisoire.

### La règle

1. `brut = courbe(masse) × muscle d'appui × levier × posture × (1 − cuirasse)`. La courbe `SPRINT_FROUDE` ne change pas : 40 à 1 kg, 50 à 30 kg, 45 à 100 kg, 15 à 600 kg, 3 à 5 t.
2. **Nouveau** : `Fr = brut × 18 / (brut + 18)` (`SPRINT_FROUDE_CEILING_PM`). Avant : `Fr = brut`.
3. `sprint = √(Fr × g × longueur de patte)`.

Chaque gain de muscle ou de levier compte de moins en moins, et aucun corps à pattes ne dépasse un Froude de 18. À masse et muscles égaux, la longueur de patte garde tout son effet (√L). À pattes égales, un corps plus rapide avant l'est encore. Marche, passage à la course, passage au galop, croisière et bond sur place ne changent pas ; les corps sans patte non plus.

### Repères réels

| Animal | Masse (kg) | Pointe | Source |
|---|---|---|---|
| Raton laveur | 12 | 24 km/h, 6,7 m/s | Garland 1983 |
| Blaireau | 11 | 30 km/h, 8,3 m/s | Garland 1983 |
| Humain | 70 | 40 km/h, 11,1 m/s | Garland 1983 |
| Chacal doré | 10 | 56 km/h, 15,6 m/s | Garland 1983 |
| Renard roux | 5 à 6 | 72 km/h, 20 m/s (d'autres relevés : 48) | Garland 1983 ; Hirt 2017 |
| Lièvre d'Europe | 4 | 70 km/h, 19,4 m/s | Hirt 2017 |
| Coyote | 16 | 65 km/h, 18,1 m/s | Garland 1983 |
| Chien, race rapide | 25 | 67 km/h, 18,6 m/s | Garland 1983 |
| Autruche | environ 100 | 70 km/h, 19,4 m/s | Hirt 2017 |
| Cheval | environ 500 | 65 à 70 km/h, 18 à 19 m/s | `docs/references/biomecanique.md` |

- Sources : [Garland 1983](https://biologyfiles.ucr.edu/people/faculty/Garland/Garl1983_JZL.pdf), tableau I ; [Hirt et al. 2017, annexe](https://media.springernature.com/original/springer-static/esm/art%3A10.1038%2Fs41559-017-0241-4/MediaObjects/41559_2017_241_MOESM1_ESM.pdf). Les colonnes des tableaux ont été réalignées à la main depuis le texte du PDF : ordres de grandeur, à revérifier avant de les citer ailleurs. Masses de l'autruche, du lièvre et de l'humain : valeurs courantes.
- **Plafond par la masse** : Hirt ajuste `v = 25,5 × M^0,26 × (1 − e^(−22 × M^−0,6))` km/h pour la course. À 18,4 kg cela donne 53 km/h, 14,8 m/s. La courbe en cloche de `SPRINT_FROUDE` joue ce rôle ici.
- **Froude** : un cheval à 18 m/s sur des pattes de 1,4 m est vers 24. Notre plafond de 18 est donc sous les vrais bons coureurs.

### Pourquoi 9 à 9,5 m/s et pas 13,8

**La valeur d'avant n'était pas fausse** : 13,8 m/s est à peu près la pointe moyenne d'un animal de 18 kg. On la baisse parce qu'elle se joue mal (retour de Tom, décision 86), pas parce que la biologie le demande. Le corps de 18 kg devient un animal vif mais non spécialiste, entre le blaireau et l'humain ; il est plus lent qu'un coyote de même masse, et c'est voulu. Son sprint reste 2,8 fois sa croisière (3,3 m/s).

Une baisse uniforme de toutes les vitesses aurait mis la dalle héritée à 4,6 m/s, trop près de sa croisière (3,6) : d'où une règle qui serre surtout les plus rapides.

### Avant et après

Vitesses en m/s. Refaire le tableau : `cargo run -p creature_mesh --example speeds`.

| Corps | kg | patte (m) | marche | galop dès | croisière | sprint avant | sprint après | Froude avant → après | sprint tenu (s) | bond (m) | saut avec élan (m) |
|---|---|---|---|---|---|---|---|---|---|---|---|
| quadrupède | 494.0 | 1.53 | 1.9 | 6.1 | 4.3 | 11.5 | **9.4** | 8.8 → 5.9 | 41 → 51 | 0.86 | 5.1 → 4.5 |
| bipède | 448.7 | 1.86 | 2.1 | - | 4.1 | 11.8 | **9.9** | 7.7 → 5.4 | 37 → 44 | 0.71 | 4.6 → 4.1 |
| hexapode | 482.5 | 1.47 | 1.9 | - | 4.6 | 8.4 | **7.4** | 4.9 → 3.9 | 55 → 62 | 0.83 | 4.1 → 3.8 |
| éventail | 15.1 | 0.53 | 1.1 | 3.6 | 3.7 | 8.9 | **6.5** | 15.5 → 8.3 | 35 → 48 | 0.37 | 2.5 → 2.0 |
| dalle | 230.3 | 1.02 | 1.6 | 5.0 | 4.3 | 8.3 | **7.1** | 6.9 → 5.0 | 66 → 78 | 0.76 | 3.8 → 3.5 |
| échasses | 269.7 | 2.11 | 2.3 | 7.2 | 4.0 | 16.3 | **12.4** | 12.8 → 7.5 | 27 → 35 | 0.77 | 6.1 → 5.0 |
| chapelet | 89.0 | 0.99 | 1.6 | - | 4.0 | 14.9 | **9.9** | 22.7 → 10.0 | 35 → 52 | 1.54 | 9.0 → 7.0 |
| Coureuse fixe | 40.7 | 1.10 | 1.6 | 5.2 | 4.4 | 13.4 | **9.7** | 16.8 → 8.7 | 14 → 20 | 0.37 | 3.3 → 2.6 |
| Affût fixe | 48.7 | 0.58 | 1.2 | 3.8 | 3.8 | 7.8 | **6.2** | 10.9 → 6.8 | 69 → 87 | 0.76 | 3.7 → 3.3 |
| Aplomb fixe | 38.7 | 0.71 | 1.3 | 4.2 | 3.9 | 10.5 | **7.6** | 15.7 → 8.4 | 33 → 46 | 0.36 | 2.7 → 2.2 |
| héritière samples | 19.4 | 0.52 | 1.1 | 3.6 | 3.4 | 11.1 | **7.2** | 24.1 → 10.3 | 26 → 40 | 0.86 | 5.0 → 3.9 |
| héritière éventail | 15.1 | 0.53 | 1.1 | 3.6 | 3.7 | 8.9 | **6.5** | 15.5 → 8.3 | 35 → 48 | 0.37 | 2.5 → 2.0 |
| héritière dalle | 20.1 | 0.45 | 1.1 | 3.3 | 3.6 | 7.0 | **5.5** | 10.9 → 6.8 | 55 → 70 | 0.65 | 3.1 → 2.7 |
| héritière échasses | 19.3 | 0.90 | 1.5 | 4.7 | 3.3 | 14.4 | **9.5** | 23.4 → 10.2 | 21 → 32 | 0.80 | 5.7 → 4.3 |

La colonne « bond » est inchangée. Le corps joué par Tom (18,4 kg, 13,8 m/s) correspond aux échasses héritées, dont la patte mesure 0,9 m et non 0,5.

### Conséquences

- Le sprint dure plus longtemps (échasses héritées : 21 → 32 s) : même souffle, moins de dépense par seconde. La distance couverte ne change presque pas. À régler si c'est trop.
- L'ordre `marche < course < croisière < sprint` tient pour tous ces corps. Le seuil de galop, lui, est **au-dessus** de la croisière pour les grandes pattes, avant comme après : ces corps trottent en croisière et ne galopent qu'au-delà.
- Chasseurs tirés, plages atteignables : voir « Effet sur les chasseurs » ci-dessous.

### Effet sur les chasseurs

| Genre | Atteignable avant (m/s) | Après (`HunterKind::pace`) |
|---|---|---|
| Coureuse | 6 à 17 | 5 à 13 |
| Affût | 4,5 à 11 | 4,5 à 8,5 |
| Aplomb | 4,5 à 15,5 | 4,5 à 10 |

La Coureuse descend jusqu'à 5 m/s, avec une fenêtre plus serrée (`RUNNER_WINDOW`, 0,9 m/s) : face à une dalle héritée (5,5 m/s) la Donne demande 4,7 à 5,9 m/s, et la Coureuse tirée reste sous 108 % de la pointe du joueur. Test `the_runner_never_outruns_its_leash` (joueurs à 5,5, 6,5 et 9,5 m/s, 100 graines chacun) ; un joueur plus lent n'est pas couvert : à 5,1 m/s, une Coureuse à 5,7 m/s le dépasse. L'Affût, lui, sort de ses bornes face aux corps lents : pour 5,5 m/s la Donne demande 1,7 à 4,4 m/s, le corps tiré fait 4,5 à 6. Effet faible : il ne poursuit pas, sa détente est réglée par `beasts.rs`.
