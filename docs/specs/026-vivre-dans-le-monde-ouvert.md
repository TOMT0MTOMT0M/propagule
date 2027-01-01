# Spec 026 — Vivre dans le monde ouvert : manger, boire, le danger, la mort, le gîte, la chasse

Demande de Tom, 25/12/2026 : passer au monde ouvert. Statut : écrite par `dir-jeu`, provisoire. Troisième pas du chantier, après les bêtes paisibles ([troupeaux.md](../systemes/troupeaux.md)) et la première espèce forte. Monde : [spec 017](017-monde-ouvert.md). Espèces : [spec 018](018-especes-du-monde.md). La rive : [spec 008](008-creature-jouable.md) et [page des sens](../systemes/rive-sens-et-regime.md).

## But

On marche dans le monde ouvert avec les mêmes besoins que sur la rive. On a faim, on trouve à manger ; on a soif, on cherche de l'eau douce ; une bête plus forte peut nous blesser, puis nous tuer ; on se relève au dernier gîte. Aucun écran n'arrête la partie, et le jour suivant commence tout seul.

**Jalon** : phase créature (jalon 5).

## Ce qu'on garde, ce qui change

Les besoins sont déjà réglés et joués sur la rive. Ils sortent de `Shore` dans une pièce commune, `core_sim::vitals`, que la rive et le monde ouvert appellent. **Une seule règle, jamais deux copies.** Ce qui est propre à la rive y reste : sa chasseuse, ses deux bêtes, ses présages, sa nuit qui finit par la couvée.

| | La rive | Le monde ouvert |
|---|---|---|
| Danger | la Coureuse, l'Affût, l'Aplomb | les espèces de la province (`herds`) |
| Nourriture | quinze plantes posées à la main | semée par carré, d'après le biome |
| Eau | rivière et flaques | lacs et vasques des rivières à sec, là où l'eau se voit (décision 155) ; la mer est salée |
| Aube | fin de la nuit, écran de couvée | un nouveau jour, sans écran |
| Mort | reprise à la rive de départ | reprise au dernier gîte où l'on a dormi |

## Règles

**Le corps**
1. Faim, soif, chaleur, blessure, noyade, chute et maladie : les valeurs et les fonctions de la rive, sans un changement. Les épreuves de la rive passent au bit près avant et après l'extraction.
2. L'horloge tourne en rond : jour, crépuscule, nuit, aube, dix minutes en tout, puis le jour d'après. Le numéro du jour compte (règle 23 de la spec 018, allure des bêtes).

**Manger**
3. La nourriture est semée par carré de 32 m, en entiers, d'après la graine, le biome et la saison du lieu : baies, pousses, champignons, racines à creuser. Même graine, mêmes plantes. Elle ne pousse ni dans l'eau, ni sur une paroi, ni dans un tronc.
4. De jour, en marchant droit, on passe à 25 m d'une nourriture toutes les 45 s au plus dans un biome vert, 120 s au désert et sur la glace. Un corps qui ne mange pas de plantes trouve autant de proies à −1 ou −2 : à compter, pas à supposer.
5. Une plante mangée reste vide le jour même et repousse au bout de deux jours. On n'écrit dans la sauvegarde que les plantes vidées depuis moins de deux jours.
6. Ce que le corps sait manger vient de sa morphologie (`Build`), comme sur la rive.

**Boire**
7. On boit à l'eau douce que l'on voit : lac ou vasque ; le tracé d'une rivière que rien ne dessine ne donne rien (décision 155). Eau à 400 m au plus, 1 000 m au désert et en savane (spec 017, règle 12) : mesuré sur dix planètes, et ce qui manque est dit à `dir-monde`. Depuis une naissance, l'eau est à 500 m au plus, à vol d'oiseau ; les exceptions sont listées dans `docs/systemes/vivre-dans-le-monde.md`. À 700 m, l'aller-retour au trot prend 424 s pour un jour de 390. À la surface d'une eau douce, on boit en nageant ; ni en plongée, ni en vol. Désaltéré, on ne se remet pas à boire : « Boire » n'est proposé que sous 95 % d'eau à pied, sous 70 % à la nage, où l'eau est toujours à portée ; la gorgée tenue continue. Un repas et de l'eau à portée : l'action sert le besoin le plus bas, à égalité manger, et l'état dit ce besoin. Pendant la noyade, l'écran peut demander la berge la plus proche où l'on a pied, quelle que soit l'eau, mer comprise.
8. La mer se boit, et elle punit : la soif baisse plus vite pendant une minute. Quand une eau douce est connue, l'action ne la propose plus : le repère mène à l'eau douce. Le joueur l'apprend une fois, par un signe du corps, jamais par une fenêtre.

**Le danger**
9. Un contact (`strikes`) vaut une morsure de la rive : la première blesse, la seconde avant que la plaie se ferme tue. Le dommage dépend de l'écart : à +2, la première blessure laisse aussi boiter 20 s. Après un coup qui blesse, aucun autre ne porte pendant 2 s : deux bêtes ne tuent pas un corps intact d'un seul élan.
10. Tout ce que la rive accorde au joueur vaut ici : 1,5 s d'annonce, deux menaces au plus hors allure Rude (règle 25 de la spec 018, décision 44), 30 s de répit après une reprise, première mort rattrapée une fois. L'allure choisie change les mêmes choses que sur la rive, lues dans la même table (`shore::Pressure`, `shore::plenty`) :

    | | Calme | Vive | Rude |
    |---|---|---|---|
    | annonce | 2,2 s | 1,6 s | 1,6 s, jamais moins |
    | chasse : durée, distance au plus | 8,7 s, 27 m | 13 s, 40 m | 19,5 s, 60 m |
    | charge : durée au plus ; jamais plus de 40 m | 2,7 s | 4 s | 6 s |
    | repos après une chasse, après une charge | 45 s, 12 s | 30 s, 8 s | 20 s, 5,3 s |
    | menaces à la fois | 2 | 2 | sans limite |
    | bruit que nous faisons | 80 % | 100 % | 125 % |
    | répit après une reprise | 60 s | 30 s | 30 s |
    | bouchées d'une plante, d'une carcasse | + 20 % | | − 20 % |

    **Les trois premiers jours sont plus doux.** En Vive, comme sur la rive : annonce de 2,6 s, 2,2 s puis 1,9 s ; une chasse dure 7 s, 10 s puis 12 s au plus ; repos d'une chasse de 40 s, 34 s puis 30 s, et celui d'une charge dans la même proportion. Les autres allures gardent leur rapport à Vive. À partir du quatrième jour, le tableau, pour toujours : ensuite la difficulté vient du monde (espèces, climat, distance), pas des durées. Ni la nourriture ni un répit du matin ne suivent le jour. Le jour est celui de la vie du joueur visé, pas celui du monde (spec 038).

    **Une chasse raccourcie doit pouvoir aboutir** : quand elle dure moins qu'en Vive au quatrième jour (en Calme toujours, et les premiers jours), une chasseuse ne part que si sa proie est à portée de sa course, 27 m au plus en Calme, moins si elle est lente. Plus loin, elle se comporte comme si elle ne l'avait pas vue. La portée se juge une seule fois, au début de l'annonce ; mordue, une chasseuse répond d'où que ce soit.

    **Une chasse partie se paie toujours de son repos**, quoi qui l'arrête : la durée, la distance, l'eau, un abri, un autre joueur. La mort d'une compagne aussi. Seul un coup porté ne demande que le repos d'une charge, et une morsure ne demande rien : elle répond tout de suite.

    Le semis ne change pas : dans une partie entre amis, chacun voit les mêmes plantes.
11. Au gîte, les bêtes s'arrêtent dehors. Dans l'eau, celles d'écart +1 ou moins renoncent (règle 24 de la spec 018). Dans l'eau veut dire à la nage, ou dans plus de 0,55 m (`HUNTER_DEPTH`), à la mer, dans un lac comme dans une vasque : un pied dans une flaque n'arrête rien [provisoire]. Une vasque n'a que 35 à 48 cm d'eau : elle ne met à l'abri que le corps qui y nage. Une bête qui charge ou chasse entre jusque-là ; celle qui perdrait pied avant renonce dès une demi-patte d'eau : pour elle, l'abri commence là [provisoire]. Lancée, elle ne renonce qu'après une demi-seconde d'eau de suite, sans frapper d'ici là [provisoire]. Une territoriale y menace au plus : ni charge ni poursuite, même provoquée ou attaquée.

**La mort et le gîte**
12. Le premier gîte est au lieu de naissance. On en ouvre d'autres en y dormant une nuit ; où ils sont posés viendra des abris de la spec 017 (règle 11). Ce lot n'en a qu'un.
13. Mourir ramène au dernier gîte, même corps, réserves à moitié au moins, l'heure ramenée avant le crépuscule. Le monde ne recule pas : les plantes mangées le restent.
14. Aucune mort sans cause dite : une phrase, celle de la rive, avec le nom de ce qui a tué.
15. Trop loin pour rentrer avant la nuit : on peut survivre dehors, dans l'eau de nulle bête et sous un couvert, au prix du froid. Tapi, au sec et sous un couvert, la rigueur du lieu est plafonnée à 100 % : un corps qui a chaud au crépuscule passe la nuit partout. Rien n'oblige à revenir. Depuis, on peut aussi s'y coucher, et la nuit passe alors vite : [spec 050](050-la-nuit-loin-du-gite.md).

**L'écran**
16. Le souffle seul est permanent ; faim, soif et chaleur se lisent sur le corps, leur jauge ne vient que sous 40 % (décision 45).
17. La sauvegarde du monde ouvert a deux parties, chacune avec son numéro de version : le monde (graine, lieu, espèces, heure, jour, plantes vidées) et la vie (corps, besoins, place, gîte). Une partie d'une autre version n'est pas relue (décision 214) ; une lignée garde alors sa naissance (corps, graine, lieu) et ses espèces, et reprend au premier jour ; aucun fichier n'est supprimé. Règle 81 de la spec 018.

## Tuer et manger une bête (étape E7-3a de la spec 018)

Écrit par l'architecte le 26/12/2026, provisoire. Au 27/12/2026 : T1 et T3 sont écrits (`core_sim/src/hunt.rs`, `herds`), rien n'est branché dans le jeu ; T4 à T7 restent à faire. S'appuie sur les règles 24, 25, 60 et 64 à 68 de la [spec 018](018-especes-du-monde.md) et sur la pose de la [spec 034](034-corps-mort.md). Valeurs marquées [E] : estimées, à régler en jouant.

**But.** S'approcher sans être entendu, bondir, mordre, garder sa proie sous les yeux pendant une minute au plus, mordre encore. Chaque coup se comprend à l'œil et à l'oreille.

**La morsure**

18. **Un geste à part.** « Mordre » : F, clic droit, RB. Ce n'est pas la touche « Manger, boire, dormir » : on ne mord jamais une bête paisible en voulant boire. Un appui vaut une morsure ; tenir la touche n'en donne pas d'autre. 0,9 s au moins entre deux [E].
19. **Le contact décide, jamais un tirage.** La gueule est ouverte de 0,10 à 0,30 s après l'appui [E]. La morsure porte à la première image où une bête est à la fois :
    - à 0,3 m au plus de l'avant du corps, ou à 10 % de sa longueur s'il est plus grand (0,3 m est déjà la portée d'un coup de bête) ;
    - dans les 50° de part et d'autre du cap [E], comptés depuis le museau ; il suffit qu'une partie du corps y soit ;
    - à 0,3 m au plus en hauteur, d'un corps à l'autre. La hauteur se compte au-dessus du sol, comme dans les collisions : sur une pente, une petite proie devant le museau se mord, en montée comme en descente. Une corniche sépare : seul compte ce que le sol monte de plus que 40° entre les deux corps. L'écart d'altitude compte aussi, et le plus petit des deux décide : bondir vers l'amont ne fait pas manquer une bête qui s'y tient. Si aucun des deux ne pose, c'est l'altitude seule. **Limite** : la règle ne lit pas le sol entre les deux corps ; une corniche basse, ou un ressaut entre deux corps à la même altitude, ne sépare pas. À regarder en jeu.
    - **ce que l'on touche se mord toujours** : entre le joueur et une bête, un long museau entre dans l'autre corps ; la gueule se compte alors aussi depuis l'endroit où les collisions l'arrêtent (`Shape::radius`), et tout ce que le cou croise de là au museau est pris.

    S'il y en a plusieurs, la plus proche. Une seule bête par morsure. Même règle pour un corps minuscule ou géant. Le joueur n'est jamais pris ici : il se blesse par `Wild::strike`. Le contact se cherche toutes les 10 ms comptées depuis l'appui, sur le chemin des corps : les mêmes instants à toute cadence d'images. Une gueule ouverte rend toujours une issue, au contact ou à 0,30 s, même si celle qui mord vient de mourir ; un corps qui aurait fait plus de 60 m/s a été déplacé (voyage, réveil), et son chemin ne compte pas.
20. **Là où l'on ne peut pas être mordu, on ne mord pas** : au gîte, en vol, à la nage, dans plus de 0,55 m d'eau, mort ou endormi. Un simple bond ne l'empêche pas. `Herds::step` le tient au moment du contact, pas de l'appui : joueur au gîte (donc en répit, endormi ou mort) ou dans l'eau, ou corps qui vole, la morsure manque. Mordre met fin aux 30 s de répit (règle 10), **avant** la morsure : sinon elle manquerait.
21. **Une bête blessée l'est une minute** (`WOUND`, 1 800 pas), comme nous, et perd 20 % d'allure. Un second coup la tue s'il porte avant la fin. Pendant les 2 s qui suivent le premier, elle se débat : la prise échappe, sans effet, et la suivante peut tenir. Ce n'est pas la morsure qui glisse de la règle 22 : deux issues, deux sons. Passé la minute, tout est à refaire. La plaie appartient à une bête d'une espèce : si le carré en change, la nouvelle venue du même numéro n'a rien.
22. **À +2, la morsure glisse** : ni plaie, ni ralentissement, ni mort. L'écart est celui de la mordue avec celui qui mord, joueur ou bête. La bête attaquée répond.

**Ce que fait la bête**

23. Craintive ou d'écart −2 : elle fuit. Les autres répondent par leur charge ou leur chasse ordinaire, avec son annonce entière (1,6 s, 2,2 s en Calme) : aucun coup sans signe avant. À 0 ou moins, une blessée charge une fois, puis fuit dès qu'elle nous entend ou nous a à 15 m, tant que la plaie est ouverte ; plus loin, elle ne s'occupe pas de nous. **Son tempérament ne la ramène jamais** : ni la nuit, ni un joueur blessé, ni la curiosité, ni une charge qu'elle n'a pas pu faire. Au gîte ou dans l'eau, on ne la chargera pas : elle fuit celui qui l'a mordue, et perd sa charge, même s'il ressort aussitôt. S'éloigner, l'endormir ou rouvrir la plaie ne lui rend pas de charge (la plaie la retient). À +1 et +2, la plaie ne retient rien : une plus forte oublie sa charge dès qu'on s'éloigne, comme sans plaie. Celle qui doit encore sa charge ne change pas de cible si un autre joueur mord sa voisine. Elle répond même quand son groupe s'enfuit. Une bête mordue en veut 10 s à celui qui l'a mordue, et à lui seul. Une charge ne porte pas sur un joueur plus haut que 0,3 m au-dessus d'elle.
24. **Entraide.** Dans le même groupe, à 15 m au plus [E], celles qui ne sont pas craintives et dont l'écart est 0 ou plus répondent aussi. **Une morsure vaut une charge** de la mordue et une de chaque voisine, à toute allure ; une nouvelle morsure n'en rend une que si la première est finie. Une territoriale plus forte qui a répondu ne poursuit pas pour autant : au-delà de six mètres, elle menace, sans plus. Jamais plus de deux menaces à la fois, sauf en Rude, sans limite (règle 10) : une blessée d'écart 0 ou moins qui ne peut pas presser parce que deux autres pressent déjà fuit, et perd sa charge. Quand une bête meurt, les craintives et celles d'écart 0 ou moins fuient ensemble ; les plus fortes la défendent. Un groupe dont un joueur a blessé ou tué une bête ne vient plus voir personne jusqu'à l'aube suivante, même endormi entre-temps. **Ce qu'une autre bête fait n'est jamais reproché au joueur** : tuée par une bête, tout le groupe fuit celle-ci, plus fortes comprises ; mordue par une bête, rien ne répond avant la règle 68 de la spec 018.

    Face à plusieurs joueurs, une bête juge chacun et garde la plus forte des réactions ; à égalité, celui qui vient de la mordre, puis celui qu'elle menace déjà, puis le plus proche. Changer de joueur demande une annonce entière. Mordue pendant qu'elle court après un autre, elle laisse sa course et se retourne contre celui qui l'a mordue : sa charge reste due.
25. Au gîte et dans l'eau, la règle 11 tient, même après une attaque. Le refuge et l'interdiction de mordre ont la **même** limite : 0,55 m, ou une demi-patte de la bête si c'est moins. La vie dit l'eau où l'on est (`wild.rs`, `prey`), par `HerdSim.set_prey` ; une seule question, posée pour chaque bête (`herds.rs`, `is_out_of_reach`), décide des deux : on ne mord donc pas sans risque depuis une flaque.

**Ce que l'on voit et entend**

26. Aucun chiffre, aucune barre, aucun éclair, pas de sang.

    | Ce qui arrive | À l'image | Au son |
    |---|---|---|
    | manqué | la tête part et revient | les mâchoires claquent dans le vide |
    | glisse (trop forte, règle 22) | la bête ne bronche pas | un choc sec et dur, qui ne glisse pas |
    | se débat (elle échappe, règle 21) | elle se secoue, la prise lâche | les dents qui glissent sur la peau |
    | blesse | elle tressaille du côté du coup ; tête basse et pas inégal jusqu'à la fin de la plaie | la morsure, son cri de douleur |
    | la plaie se ferme | elle relève la tête et reprend son allure | rien |
    | tue | elle tombe (spec 034) | la morsure, puis la chute, selon sa masse |

    L'invite « F RB Mordre » paraît quand une bête est à portée, jusqu'à la troisième morsure qui porte, puis plus jamais.

**La carcasse**

27. **Où.** La simulation choisit la place au coup qui tue. Une bête lancée glisse de 0,35 s de sa vitesse [E], d'une longueur de corps au plus, et s'arrête avant un obstacle, une pente de plus de 35° ou plus de 0,55 m d'eau. Sur une pente trop forte, on prend la place tenable la plus proche, à 8 m au plus et jamais plus de 0,55 m plus haut ; l'aval ne l'emporte que s'il est à moins d'une longueur de corps de plus ; sinon elle reste là. « Un obstacle » : un décor qu'elle touche déjà, ou un autre corps ; un tronc à un mètre devant n'est pas connu de la règle, et elle peut glisser contre lui. La carcasse arrête les autres corps et ne bouge plus.
28. **Combien.** La chair est la masse de la bête, en grammes entiers, celle du corps bâti. Une masse qui n'est pas un nombre fini donne 1 g. Une bouchée retire `masse du mangeur / (8 × ses bouchées par repas)`, 1 g au moins. S'il reste moins, c'est la dernière, et elle nourrit autant. Un repas entier rend 39 % de la faim, comme un quart de la charogne de la rive. Donc : 10 % de notre masse, un petit repas ; 40 %, le ventre plein ; notre masse, plus que l'on ne peut avaler.
29. **Jusqu'à l'aube suivante**, même loin et hors de la zone chargée. Une carcasse en vue à l'aube reste jusqu'à ce qu'on s'en éloigne. « En vue » : à 170 m au plus du joueur (`Load::sleep_mm`), mesurés jusqu'à elle, que son carré soit éveillé ou non. Vidée, elle reste couchée jusque-là, sans invite. Seize gardées au plus ; au-delà, la plus ancienne hors de vue disparaît ; si les seize sont en vue, la plus lointaine du joueur.
30. On retrouve la même bête, à la même place, déjà couchée. Elle compte dans les 24 corps affichés.
31. La bête tuée manque à son groupe et revient deux jours plus tard, hors de vue, comme une plante, et jamais tant que son corps est encore là. Le jour compté est celui de sa mort, que son corps ait été couché ou non. Seule son espèce manque : si le carré change d'espèce entre-temps (règle 23 de la spec 018), les nouvelles venues sont toutes là. Un groupe tué en entier laisse son carré vide jusque-là. Oublier le carré (vers 560 m) n'y change rien. E7-3b remplacera cette règle par celle de la décision 178.
32. **Les mangeuses** : charognardes, chasseuses et omnivores éveillées, 20 s après la mort au plus tôt, et jamais pour une morte de leur espèce. Elles mangent dans la même réserve, à leur masse. **La portée, le rythme et ce qu'elles font devant nous sont ceux de la [spec 054](054-la-carcasse-entamee.md), règles 12 à 12 septies** (décision 339), qui remplacent les 60 m, la bouchée toutes les 2 s et les réactions ordinaires d'ici : 120 m de la bête à la carcasse, 3 s au moins entre deux prises, deux repas par bête. On peut les écarter, et une plus forte que nous peut toujours nous chasser de notre proie.

**Manger**

33. « Manger », E ou X, tenue, comme une plante : même rythme, même portée de gueule, mesurée jusqu'au corps couché et non jusqu'à son milieu. Entre une plante et une carcasse, ce que l'on digère d'abord, puis le plus proche.
34. **Qui.** L'omnivore : tout. Le brouteur et le corps sans régime : rien, et une phrase le dit une fois. Ils mordent quand même, pour se défendre : une bête blessée d'écart 0 ou moins finit par fuir. Un corps carnivore n'existe pas chez le joueur (`Diet` : `Grazer`, `Omnivore`) ; on n'en crée pas ici.
35. La chair fraîche ne rend pas malade. C'est une sorte à part (`FLESH`, 6), pas la charogne (4) de la rive.

**Mort, sauvegarde, bots**

36. Mourir en chassant ne change rien au monde : plaies et carcasses gardent leur horloge, et l'on se relève au gîte (règle 13).
37. **Rien n'est sauvegardé avant E7-3b.** Au rechargement, plaies et carcasses sont oubliées et la bête tuée revit ; la faim gagnée reste. Aucun champ nouveau, aucune version montée.
38. **Même commande pour tous.** Godot envoie une intention, « mordre ». Le contact, la plaie, la mort et la chair se décident en Rust. Un bot, ou une bête (règle 68 de la spec 018), passe par la même fonction avec son numéro.
39. **Tant que la pose manque, personne ne meurt** (`deadly` faux) : un second coup rouvre la plaie et la bête se dégage, comme à la règle 64 de la spec 018.
40. **But de jeu, à mesurer** : sur une craintive d'écart −1, avec le corps de départ, un bot tue 6 fois sur 10 au moins en s'approchant tapi, 3 sur 10 au plus en courant de loin [E]. Une chasse réussie dure moins de 90 s. Hors de ces bornes, on règle la portée et la perte d'allure, pas le hasard.

### Les lots

Une demi-journée au plus chacun. « DLL » : posée par `dir-technique`.

| Lot | Contenu | Fichiers | Attend | Preuve la moins chère | Preuve en jeu |
|---|---|---|---|---|---|
| T1 | La règle seule (19 à 22, 28 à 31, 38, 39) ; `FLESH` (35) | `core_sim/src/hunt.rs`, `core_sim/tests/hunt.rs` (neufs) ; une ligne de `lib.rs` ; `vitals.rs` | **rien** | `cargo test -p core_sim`, `shore_prints` inchangé | aucune : il ouvre les suivants |
| T2 | Le geste de la gueule du joueur (26, sans la bête) | `godot/world/open_jaws.gd`, `open_jaws_proof.gd` (neufs) | **rien** | la preuve sans fenêtre : la tête part et revient en 0,35 s | trois images du geste sur trois corps |
| T3 | Les bêtes répondent (21 à 25, 27, 40) | `core_sim/src/herds.rs`, `herds/mind.rs`, `herds/bodies.rs`, `tests/herds.rs` | T1 ; commit des collisions ; pas en même temps qu'E7-1b ni E7-2 | `cargo test -p core_sim`, dont le bot de la règle 40 | aucune : il ouvre T4 |
| T4 | Mordre en jeu, sans tuer (18, 20, 23 à 26, 39) | `godot_bridge/src/herds.rs`, `open_herds.gd`, `herd_stance.gd`, `shore/controls.gd`, `ui/bindings.gd`, `shore/shore_hud.gd` ; `open_world.gd` par correctif à `dir-technique` | T2, T3, DLL | parcours du monde ouvert sans fenêtre : une morsure porte, une manque | mordre une craintive, elle fuit blessée ; mordre une territoriale, elle répond |
| T5 | Manger (28, 33 à 35) ; `RETURNS` (2 jours, `hunt.rs`) et `REGROWTH` des plantes (`wild`) disent la même règle : n'en garder qu'une | `core_sim/src/wild.rs`, `tests/wild.rs`, `godot_bridge/src/wild.rs`, `open_life.gd`, `open_table.gd`, `shore/shore_lines.gd` | T1 ; commit de « boire » ; T4 pour le pont ; DLL | `cargo test -p core_sim` ; `LIFE` sans fenêtre, sur une carcasse posée par la preuve | avec T6 |
| T6 | La mort se montre (26, 27, 29, 30) ; `deadly` vrai | `open_herds.gd`, `open_life_proof.gd` ; `docs/systemes/troupeaux.md`, `vivre-dans-le-monde.md` | T4, T5, **la pose (spec 034)** | `LIFE` sans fenêtre : deux morsures, une chute, un ventre rempli | **mordre deux fois une craintive, elle tombe, on la mange ; s'éloigner de 200 m, revenir, elle est là** |
| T7 | Les charognardes (32) | `herds.rs`, `herds/mind.rs`, `tests/herds.rs` | T6 | `cargo test -p core_sim` | rester près d'une carcasse jusqu'à ce qu'une charognarde vienne |

**Si la pose tarde.** T1 à T5 tiennent sans elle ; T6 et T7 l'attendent. T4 se joue déjà : mordre sert à se défendre. T5 se prouve, mais ne se voit pas. E7-2 passe alors devant T6. Elle vient **après** T3, parce que les deux touchent `herds/mind.rs` et qu'une chasseuse mord par la même fonction. La pose arrivée, T6 ouvre la mort pour le joueur et pour les bêtes d'un coup.

### L'interface

Noms à garder ; les types privés sont libres.

```rust
// core_sim::hunt (neuf). Aucun lien avec Godot ni avec `herds::bodies` : T1 part avant les collisions.

/// Un corps vu par la règle. Mètres, radians ; `at` en millimètres du monde. `lift` : pieds au-dessus
/// du sol, 0 si le corps pose.
pub struct Shape { pub id: u32, pub at: Vec2, pub heading: f32,
    pub front: f32, pub back: f32, pub girth: f32, pub radius: f32, pub feet: f32, pub lift: f32, pub tall: f32 }
pub struct Quarry { pub shape: Shape, pub gap: i32, pub species: u32 }
/// `Slipped` : trop forte, pour toujours. `Struggled` : elle se débat encore.
pub enum Outcome { Missed = 0, Slipped = 1, Wounded = 2, Killed = 3, Struggled = 4 }
pub struct Bite { pub by: u32, pub on: Option<u32>, pub outcome: Outcome }
/// En vue : à `reach_mm` au plus d'un joueur (`Load::sleep_mm`).
pub struct Sight<'a> { pub players: &'a [Vec2], pub reach_mm: i32 }
/// Entiers seulement. `side` : -1 couchée sur sa gauche, 1 sur sa droite.
pub struct Carcass { pub id: u32, pub species: u32, pub seed: u64, pub at: Vec2,
    pub heading_mrad: i32, pub side: i8, pub grams: u64, pub day: u32, pub by: u32 }

impl Hunt {
    pub fn new() -> Self;
    pub fn set_deadly(&mut self, on: bool);
    /// L'intention. Faux si la gueule n'est pas prête.
    pub fn open_jaws(&mut self, by: u32) -> bool;
    /// `open_jaws` l'ouvrirait. Se lit sans rien changer.
    pub fn is_ready(&self, by: u32) -> bool;
    /// À chaque image : fait passer les gueules ouvertes, rend celles qui se ferment. `day` : celui
    /// d'une bête tuée.
    pub fn snap(&mut self, delta: f32, day: u32, jaws: &[Shape], near: &[Quarry]) -> Vec<Bite>;
    /// Les plaies, en pas de `TICK_HZ` ; l'appelant garde le reste du temps d'une image à l'autre.
    pub fn advance(&mut self, ticks: u32);
    pub fn is_wounded(&self, id: u32, species: u32) -> bool;
    /// Sous cette plaie, elle a déjà chargé.
    pub fn has_charged(&self, id: u32, species: u32) -> bool;
    pub fn note_charge(&mut self, id: u32, species: u32);
    /// Allure permise, en pour cent : 80 tant que la plaie est ouverte.
    pub fn pace(&self, id: u32, species: u32) -> i32;
    pub fn is_missing(&self, id: u32, species: u32) -> bool;
    pub fn lay_down(&mut self, carcass: Carcass, sight: Sight);
    pub fn carcasses(&self) -> impl Iterator<Item = &Carcass>;
    // On ne mange que par une prise : `Hunt::grip`, `pull`, `take_ends` (spec 054).
    /// À l'aube, puis autant qu'on veut dans la journée.
    pub fn dawn(&mut self, day: u32, sight: Sight);
}

// core_sim::vitals
pub const FLESH: u8 = 6;                      // `digests` et `swallow` : comme les œufs, à 100 %

// core_sim::herds
// Posture::Down = 7
// Beast gagne `wounded` (plaie ouverte, allure déjà réduite) et `comes` (curieuse, elle vient vers nous).
impl Herds {
    pub fn see(&mut self, bodies: &Bodies);   // à chaque image, entre `Bodies::part` et `step`
    /// Sa gueule est prête. À lire avant `Wild::provoke`.
    pub fn can_bite(&self, by: u32) -> bool;
    /// Chair d'une bouchée à l'allure de la partie, le `base_g` d'un `Feeder` (spec 054).
    pub fn mouthful_g(&self, eater_g: u64, bites_per_meal: u8) -> u64;
    pub fn bite(&mut self, by: u32) -> bool;  // `Player::id` : `PLAYER`, ou le numéro stable d'un autre joueur
    pub fn bites(&mut self) -> Vec<Bite>;     // depuis le dernier appel, les 64 dernières au plus
    pub fn species_of(&self, id: u32) -> Option<u32>;
    pub fn hunt(&self) -> &Hunt;
    pub fn hunt_mut(&mut self) -> &mut Hunt;
}

// core_sim::wild
impl Wild {
    pub fn provoke(&mut self);                // fin du répit
    pub fn may_bite(&self, s: &Senses) -> bool;
    pub fn took(&self) -> Option<Meal>;       // la bouchée prise au dernier pas
}
```

```text
HerdSim (pont)
  bite() -> bool
  bites() -> Array    # by (4294967295 : le joueur), on (-1 : rien), species, outcome 0 à 4 ; le reste, dont flesh_count() : docs/systemes/pont-de-la-carcasse.md
  set_deadly(on: bool)
  step(...) : la fiche gagne `wounded`, `comes` et, à la posture 7, `side`, `grams` ; `at` et `heading` sont alors ceux de la carcasse

WildSim (pont)
  follow_herds(herds: HerdSim)    # une fois, après open : la chair se compte de Rust à Rust
  may_bite() -> bool
  provoke()
```

```gdscript
# open_jaws.gd (neuf)
func open(hero: Creature) -> void
func snap(at: Vector3) -> void          # lance le geste ; `at` : vers où va la tête
func follow(delta: float) -> void
# open_herds.gd
signal bitten(outcome: int, species: int, id: int)
func bite() -> void                     # WildSim.may_bite et HerdSim.can_bite, puis provoke, puis HerdSim.bite
func nearest_ahead(within: float) -> int
func carcass(id: int) -> Creature       # pour feeding_point ; null si aucun corps
# open_life.gd
func _on_bitten(outcome: int, species: int, id: int) -> void
```

Ordre dans une image : à l'appui, `WildSim.may_bite` **et** `HerdSim.can_bite` (sinon rien : un appui trop tôt ne coûte pas le répit), `WildSim.provoke` (fin du répit), `HerdSim.set_prey` relu, puis `HerdSim.bite` ; ensuite le joueur avance, `part` (collisions), `see`, `step` (qui appelle `snap`), `bites()`, puis les corps. Les corps de `snap` sont ceux que `part` vient de recevoir : aucun second calcul des places.

### Vérifié, supposé

- **Lu dans le code** : `Player::struck` est lu par `Herd::sense` et rempli par personne ; aucune touche de morsure n'existe ; F ne sert qu'à la cellule (« Se diviser ») ; le clic droit et RB sont libres dans le monde ouvert ; `Meal` accepte un repas compté par l'appelant (`plant: None`) ; la numérotation des bêtes suppose huit places par groupe (`id % MOST`) : une morte se marque, elle ne se retire pas de la liste. Une bête refuse déjà une eau trop profonde pour sa patte (`herds/way.rs`) : la limite du refuge peut monter à 0,55 m sans la faire nager. `WET` sert aussi à dessiner l'eau autour des bêtes : il faut une constante à part, pas changer celle-là.
- **Supposé, à vérifier dans le premier lot qui y touche** : aucune bête du monde ouvert ne vole ; la masse du joueur connue du pont est celle du corps affiché (`HerdSim` reçoit la recette de naissance) ; les corps de la dernière image se relisent dans `Bodies` (lu dans l'arbre des collisions, pas encore commité) ; les chiffres [E].

## Hors périmètre

Couvée et éditeur (avec le départ du globe), compagnons, corps carnivore du joueur, carcasse entamée, traînée ou flottante, chasse entre espèces, `eco_sim`, météo par région, abris du monde, vol, multijoueur, optimisation (décision 119).

## Lots

| Lot | Contenu | Fini quand | Fichiers |
|---|---|---|---|
| V1 | `vitals` sort de `Shore` | toutes les épreuves de la rive et du serveur inchangées, une rive rejouée donne la même sauvegarde au bit près | `core_sim/src/vitals.rs`, `shore.rs`, `shore/harm.rs` |
| V2 | `core_sim::wild` : horloge en rond, danger, mort, gîte, sauvegarde | tests des règles 2 et 9 à 15, sans carte | `core_sim/src/wild.rs` |
| V3 | nourriture semée, eau douce | règles 3 à 8 mesurées sur dix planètes, chiffres dans la page | `core_sim/src/wild/forage.rs` |
| V4 | pont `WildSim`, scène : manger, boire, gîte, jauges, mort | une partie jouée par le pilote : naître, manger, boire, être blessé, mourir, se relever au gîte ; images regardées | `godot_bridge/src/wild.rs`, `godot/world/open_life.gd` ; `open_world.gd` par correctif à `dir-technique` |

V1 et V2 ne demandent rien à personne. V3 lit les lacs de la carte ; V4 attend que `dir-technique` les dessine. Page à écrire au premier commit : `docs/systemes/vivre-dans-le-monde.md`.

## Ce qui reste ouvert

- Dix minutes par jour, c'est court pour un monde de 64 km : à revoir quand on y jouera (rien d'autre n'en dépend que l'horloge).
- Les plantes à manger ont besoin d'une forme qui se voie de loin dans chaque biome : on part des objets de la rive.
- Le joueur n'a pas de corps carnivore : seul l'omnivore gagne à chasser (règle 34). À reprendre avec les régimes de l'éditeur.
