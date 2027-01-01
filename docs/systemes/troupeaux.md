# Les troupeaux : qui broute où, et ce que font les bêtes

État au 25/12/2026 : règles, pont et affichage branchés dans le ruban (`--world=open`). Toutes les espèces y vivent, celles qui attaquent comprises, sous la règle 23 (naissance protégée). Un coup reçu se voit et blesse ([vivre-dans-le-monde.md](vivre-dans-le-monde.md)). **La morsure et la mort** ([spec 026](../specs/026-vivre-dans-le-monde-ouvert.md), T1 et T3) sont écrites en Rust depuis le 27/12/2026 ; le pont ne les appelle pas encore. Règle : [spec 018](../specs/018-especes-du-monde.md), règles 19 et 24 à 27, lot E4r. Qui vit dans quelle province : [especes-du-monde.md](especes-du-monde.md). Pont : `HerdSim` (`crates/godot_bridge/src/herds.rs`) ; affichage : `godot/world/open_herds.gd`, et `herd_stance.gd` pour ce qu'une bête montre quand elle presse le joueur. Règles : `crates/core_sim/src/herds.rs` et `herds/` (`sow.rs` le semis, `mind.rs` la conduite, `way.rs` le regard au sol).

## Ce que ça fait

- **Semis.** Le monde est découpé en carrés de 128 m, un groupe au plus par carré. La graine tire l'espèce parmi celles de la province qui supportent le climat du point (à défaut, la moins mal adaptée), l'effectif, la place, la graine du groupe et un numéro stable par bête. Tout est en entiers ; l'ordre de chargement ne change rien. Jamais sous 1,2 m d'altitude, à moins de 0,3 m au-dessus de l'eau d'un lac, bras compris (`core_sim::planet::lakes`), à moins de 1,5 m du cercle qui contient l'eau d'une vasque, dans une case de lac ou de rivière de la carte, ni sur plus de 27°. Désert et glace : un carré sur deux. Un groupe refusé au milieu de son carré (eau, pente) essaie 12 places tirées, puis des places voisines, en spirale depuis le milieu, 44 au plus : la première qui convient est la plus visible. Chaque bête se pose à 4 m au moins du bord de son carré, donc à 8 m au moins d'une bête d'un autre groupe ; mesuré, 55 m au plus près.
- **Près de la naissance (règle 23).** À moins de 1 km, un groupe du semis porte aussi ses remplaçants, tirés dans un ordre fixé par la graine (`Group::instead`). Les trois premiers jours, `Herds` n'y éveille que des espèces du niveau du joueur ou plus faibles, et quelques groupes de la compagne forte de la province de naissance : aucun à moins de 200 m, un groupe sur six au plus au-delà, un au moins si le semis en porte. Une espèce trop forte cède son carré à son premier remplaçant permis ; le carré ne reste vide que si le sol est trop étroit pour tout autre groupe (moins de 4 % des groupes à chaque naissance, vérifié le 27/12 avec le semis 4, `everywhere_three_quiet_days` ; 3 sur 140 au pire avec le semis 3). Au quatrième jour, elle le reprend.
- **Effectifs.** Brouteuses et petites proies par 3 à 8, omnivores et charognardes par 2 à 4, chasseuses par 1 à 3.
- **Chargement.** Les groupes les plus proches, 24 bêtes et 8 espèces au plus. Un groupe s'éveille à 130 m et s'endort à 170 m, mesurés à sa bête la plus proche. **Rien ne s'éveille à moins de 90 m**, sauf à l'arrivée (création de la partie, voyage) : un groupe manqué attend qu'on s'éloigne. Le semis et les corps se demandent à 300 m. Un groupe se réveille là où il s'était endormi ; quand son carré est oublié (vers 560 m), il retrouve sa place de semis. Un corps large écarte les places du semis à l'éveil. Le rayon de sortie est borné à 500 m (au-delà de 600 m, le recentrage casse les corps).
- **Au calme.** Brouter, quelques petits pas, une tête levée au moins ; toutes les 35 à 80 s, le groupe change de coin (12 à 24 m) ; à plus de 35 m de sa place, il y revient.
- **Renoncer.** Bouger n'est pas avancer. Une bête en marche vers sa place qui ne s'en approche plus de 30 cm (talus trop raide, mur que le sol ne montre pas) renonce au bout du temps de parcourir 15 m à son pas, 12 s au moins ; un petit pas, au bout de 3 s. Elle broute alors où elle est, sans être attirée par cette place. Elle ne la retente qu'à 4 m de l'endroit où elle a renoncé, ou quand le groupe change de coin : au même endroit, l'essai serait le même. Si plus de la moitié du groupe a renoncé au nouveau coin, il reste où il est. Une voisine arrêtée sur la place vaut arrivée : elle s'arrête à côté. Exception : rentrée d'un siège, elle garde ses bornes d'avant (quatre blocages, ou le changement de coin suivant).
- **Face au joueur.** `fauna::react` décide, telle quelle : une craintive fuit dès qu'elle l'entend. Avant ce rayon, une bête paisible lève la tête (3,5 rayons de bruit), puis s'écarte au pas en gardant sa distance (2 rayons). Fuite : un seul cap pour le groupe, choisi parmi seize, là où le sol reste libre le plus longtemps et loin du joueur. Une sociable vient voir à 25 m et s'arrête à 13 m (7 m d'un joueur tapi) : 5 m au-delà du bruit de notre premier pas en Vive (13 m à toute allure : la marge est de 3 m en Rude, 6,6 m en Calme). Dès que nous avançons vers elle, elle attend, puis s'écarte au pas à 14 m. Ensuite le groupe guette, se calme, broute là où il est, puis rentre par étapes, en quelques minutes.
- **Ce qu'une chasseuse voit.** 40 m de jour, 17,5 m de nuit, moitié moins si l'on est tapi ; le bruit garde sa règle à côté (en Vive, 2 m tapi, 4 m debout). Tapi de nuit à 20 m, sans bruit, on n'est pas remarqué ; debout de jour, si. La règle lit la posture dans le bruit (`Player::crouched`). Se tapir pendant l'annonce fait renoncer celle qui est au-delà de sa vue réduite ; une fois lancée, elle court jusqu'au bout. La nuit tombe d'un coup (`NIGHT`) : pas de fondu au crépuscule comme sur la rive. L'herbe haute, un couvert et la brume ne cachent pas encore.
- **Danger.** Menacer, charger, chasser : 1,6 s d'annonce sur place, affichée sans interruption jusqu'au départ ; une menace passée ne compte plus. Celle qui menace déjà depuis 1,6 s part, elle, dès qu'on franchit sa limite. Deux bêtes au plus à la fois, sans limite en Rude (`may_press`). Une charge s'arrête au contact, après 4 s ou à 40 m de son départ ; une chasse après 13 s, puis 30 s de repos. Au contact, `strikes` est vrai un seul pas, même si la bête n'avait pas à courir. À égalité, une territoriale n'a qu'une charge, interrompue ou non. Une chasse partie se paie de son repos, quoi qui l'arrête (distance, eau, abri, autre joueur, mort d'une compagne) ; un coup porté ne demande que celui d'une charge.
- **Allure de la partie** (`Herds::new`, spec 026, règle 10 ; les durées ci-dessus sont celles de Vive). Calme : 0,6 s d'annonce de plus, repos une fois et demie plus longs, charges et chasses d'un tiers plus courtes. Rude : l'inverse (repos aux deux tiers, poursuites de moitié plus longues), et plus de limite de menaces. La distance d'une chasse suit (27, 40, 60 m) ; une charge s'arrête à 40 m à toute allure. L'écart avec Vive se lit dans `shore::Pressure` (`Zeal`). Le bruit que nous faisons aussi : 80 % en Calme, 125 % en Rude (`Wild::prey` ; dans le jeu, `HerdSim.step`). **Elle vient de la vie du joueur** (`temper` dans la partie, depuis le 31/12/2026) : `open_world.gd` la pose sur `open_herds.gd`, qui la dit à `HerdSim.set_temper` avant `open`. Vie sans lignée, partie ancienne ou nombre hors de 0 à 2 : Vive, comme `WildSim`. Ni la faune, ni le semis, ni la fiche d'une espèce n'en dépendent ; la conduite, si, donc les bêtes que l'on croise et l'ordre où leurs fiches se gardent. `Herds::mouthful_g` dit ce qu'une bouchée retire à une carcasse à cette allure. Quand sa chasse est plus courte qu'en Vive au quatrième jour (en Calme toujours, en Vive les trois premiers jours, en Rude le premier), une chasseuse ne part que si nous sommes à portée de sa course (27 m en Calme, moins si elle est lente) ; plus loin, elle nous laisse. Cela se juge une fois, au début de l'annonce ; mordue, elle répond d'où que ce soit.
- **Les trois premiers jours** (`Player::day`, le jour de la vie du joueur visé ; à zéro, celui de `Herds::set_day`). Annonce plus longue, chasses plus courtes, repos plus longs, à toute allure ; à partir du quatrième, les nombres ci-dessus, pour toujours.
- **Mordue** (spec 026, règles 21 à 27). Une plaie dure 60 s et retire un cinquième de toutes ses allures. Craintive ou d'écart -2, elle fuit ; à -1 et 0, elle s'annonce, charge une fois, puis fuit tant que la plaie est ouverte, et rien ne la ramène vers nous ; à +1 et +2, elle répond comme d'habitude. Celles de son groupe à 15 m au plus répondent aussi, si leur écart est 0 ou plus et qu'elles ne sont pas craintives. Une morsure vaut une charge à chacune, à toute allure ; une territoriale plus forte menace ensuite à moins de 15 m, sans recharger d'elle-même au-delà de 6 m. Mordue pendant qu'elle court après un autre joueur, elle se retourne contre celui qui l'a mordue, après une annonce entière. Si deux autres pressent déjà, une blessée d'écart 0 ou moins fuit au lieu d'attendre son tour. La rancune dure 10 s, contre celui qui a mordu. Le reste du groupe peut s'enfuir pendant ce temps, et ne vient plus voir personne jusqu'à l'aube. Toujours 1,6 s d'annonce au moins, et deux menaces au plus hors Rude. La confiance ne change pas encore.
- **Tuée** (seulement si `hunt_mut().set_deadly(true)`). Elle glisse un peu si elle courait, puis reste couchée (`Posture::Down`) : même place et même cap à chaque retour. Les faibles et les craintives fuient ensemble ; si c'est une autre bête qui a tué, toutes la fuient, elle et pas le joueur. Son rang reste vide jusqu'au surlendemain, et elle ne revient qu'au réveil suivant de son groupe. Un groupe tué en entier et sans corps laisse son carré vide.
- **Joueur à l'abri** (au gîte, ou dans l'eau si l'écart est de +1 au plus). Une territoriale l'y menace 12 s au plus, puis tout le groupe rentre au pas chez lui, sans s'occuper de lui, et se repose 30 s comme après une chasse. Il oublie la rencontre : ni charge en cours, ni annonce d'avance. Sortir de l'abri remet aussi l'annonce à zéro : jamais de coup sans 1,6 s d'annonce neuve. Si le gîte est à moins de 15 m de chez elle, elle revient menacer après son repos.
- **Solide que `Terrain` ne montre pas** (arbre, rocher, mur). Une bête qui n'avance plus (1,5 s en fuite, 3 s au pas) évite un moment les caps voisins et contourne ; si un tiers du groupe (deux bêtes au moins) s'y heurte, le groupe entier change de cap.
- **Terrain.** Aucune bête ne va vers une eau plus profonde que 0,35 patte (elle nagerait à 0,75) ni vers une pente de plus de 35° (la barrière est à 40°). Poussée là quand même, elle regagne le sol sûr le plus proche.

- **Une carcasse** ([spec 054](../specs/054-la-carcasse-entamee.md), règles 12 à 12 septies ; décision 339). Écrit en Rust le 01/01/2027, **jamais compilé ni vu en jeu à cette date** ; s'appuie sur la règle de la chair (`hunt/grip.rs`, `dir-jeu`) et attend le pont. Une espèce dont la table de chair n'est pas donnée n'attire personne.
  - *Qui vient.* Le groupe entier, dès qu'une de ses bêtes est à 120 m au plus d'une carcasse couchée depuis 20 s où il reste de la chair : charognardes, chasseuses, omnivores, au calme, et pas un groupe dont un joueur a fait couler le sang ce jour-là. Jamais pour l'une des siennes ni pour une morte de son espèce. Un groupe à la fois par carcasse, le plus proche d'abord ; une sortie par jour et par groupe. Il vient au trot.
  - *Le repas.* Une place par bête, **le long des flancs d'abord** (le geste ne mord que le tronc), du côté le plus proche d'elle ; à la croupe ou à la tête quand les flancs sont pleins, et jamais là où le cou ne l'atteindrait pas (`NECK`, une demi-patte) : devant une longue encolure, personne. Celles qui n'en trouvent pas attendent derrière. Deux repas chacune (un quart de sa masse, en Vive), par les mêmes prises que nous : ce qui tient, cède ou lâche, la portée et les 3 s pour avaler sont dans `hunt/grip.rs`. Dérangée, elle lâche sans rien manger. Un geste raté, ou 12 s sans place pour sa gueule, et elle renonce. Quand toutes ont fini ou que le corps est vide, le groupe rentre d'une traite, au pas.
  - *La trêve.* De l'aller au retour, le groupe ne nous chasse, ne nous menace ni ne nous charge hors des cas qui suivent, même si nous le croisons en chemin.
  - *À qui est la carcasse.* À nous dès que nous sommes à moins de 6 m d'elle ou d'une mangeuse, et jusqu'à 15 m d'elle ensuite ; à l'arrivée du groupe, 15 m suffisent. **Les 6 et les 15 m se comptent depuis le bord du corps couché, pas depuis son milieu** ; entre une bête et nous, tout va de milieu à milieu. Au gîte, en répit, mort, à la nage ou dans plus de 55 cm d'eau (`Player::sheltered`, `Player::in_water`), nous ne la tenons pas : le groupe mange. À plusieurs joueurs, compte le plus proche du bord, puis le plus petit numéro.
  - *Devant nous.* Tant que nous la tenons, il s'arrête à 12 m de nous, ou à sa distance d'écart si elle est plus grande. Arrêtée, une bête ne se rapproche que si nous sommes à plus de 15 m d'elle. Une territoriale ou une chasseuse plus forte, ou égale et à deux au moins, menace, deux bêtes à la fois au plus, sans limite en Rude ; les autres attendent tête levée. **Les craintives, les sociables et les espèces qui nous tolèrent attendent toujours, même plus fortes que nous.**
  - *La charge.* Celle qui menace charge si nous venons à moins de 6 m d'elle. Au quatrième jour de notre vie, un groupe plus fort charge aussi quand nous sommes restés 20 s sous la menace à moins de 6 m de la carcasse ; entre 6 et 15 m, le compte s'arrête. **Cette charge-là a son propre avertissement** : une seule bête, la plus proche, quitte sa menace 0,8 s, tête levée, puis la reprend (la posture et le cri repartent) et charge au bout de l'annonce entière, 1,6 s au moins. Reculer de 2 m de la carcasse pendant ce temps l'annule, une fois par sortie ; ensuite, il faut en être à plus de 6 m. Le compte reprend alors à 10 s.
  - *Après une charge.* Elle finit au plus tard quand nous sommes à plus de 15 m de la carcasse, et n'ouvre aucune poursuite. De même force, une bête qui a chargé ne recharge pas. Le compte repart de zéro.
  - *Le retour.* Arrivé, le groupe rentre d'une traite quand aucune des siennes n'a pris de bouchée depuis 45 s, où que nous soyons. Un groupe qui fuit rentre aussi, sortie finie.
  - *Une morsure de nous* fait tomber la trêve : toutes répondent comme d'habitude (règles 21 à 25 de la spec 026, entraide comprise), puis le groupe entier rentre, même plus fort que nous.
  - *Un sommeil* ne finit rien : les dents lâchent à l'instant, et il reprend ensuite, avec ce que chacune a déjà mangé. Une sortie finie le reste jusqu'au lendemain, même endormi puis réveillé.

## À l'écran

`godot/world/open_herds.gd` bâtit un corps à la fois, mène chaque bête par son `Walker` et rend sa place aux règles. Aucune conduite n'y est décidée.

- **Voir** : `"$PROPAGULE_GODOT" --path godot -- --world=open --seed=2` ; `--no-herds` retire les bêtes (à mettre pour comparer une mesure du ruban) ; `--peaceful` ne pose aucune espèce qui attaque (preuves). Une forte : avancer vers elle ; `--at=x,y` pose le joueur, et l'essai `where_to_watch_the_strong_ones` donne les places, tirées du semis.
- **Apparition.** Un groupe s'éveille à 130 m, dans le champ s'il le faut : une bête de 0,55 m y fait 4 pixels de haut. Plus près de 80 m (à l'arrivée), elle attend d'être hors du champ. Son duvet pousse à part, une à deux secondes : elle n'est dessinée qu'après.
- **Poses espacées.** Poser une bête coûte 20 à 40 ms, 130 à 340 pour la première ailée d'une espèce ; un groupe posé d'affilée gelait l'image (huit images à 160 ms, 26/12/2026). Une image pose donc une bête prête **ou** crée un corps, celles que le joueur a dans son champ d'abord, puis la plus proche. Jamais deux images de suite, puis un repos de quatre fois ce que la pose a coûté, à l'horloge (`REST`) ; il descend à une fois ce coût entre 110 m (`HURRY`) et 80 m, pour qu'un groupe soit debout avant la distance où il ne peut plus se poser à la vue du joueur. Une bête encore attendue à moins de 80 m ne surgit pas pour autant : elle attend d'être hors du champ. Une bête rendue pendant que sa peau se calcule arrête ce calcul à l'étape suivante (`Stop`, [creatures-optimisations.md](creatures-optimisations.md)) au lieu de le faire attendre à l'image, 3,5 à 20 s : rien n'en est gardé, et la peau se refait si l'espèce revient. L'attente qui reste, celle d'une étape, n'est pas mesurée.
- **La première bête du monde** (`herd_warmth.gd`, 01/01/2027). Une part du coût ne se paie qu'une fois par partie : l'image des touffes, peinte en GDScript, et la lecture du shader du poil à la première pose ; onze pipelines de la carte au premier poil vu à moins de 35 m. Elle se paie au chargement. `seek`, avant la pose du sol, ouvre une règle à part, sème les 64 carrés les plus proches et choisit l'espèce la plus proche, plus la plus proche à poil et la plus proche ailée s'il en manque une (à défaut d'ailée alentour, la première de la faune). Leur peau pousse pendant que le sol se pose, puis un corps caché est posé à la naissance. `warm`, juste avant l'ouverture, les montre trois images sous le rideau et les rend. Si une peau n'est pas prête, on attend 0,85 s au plus (`PATIENCE`), on rend ce corps, toujours sous le rideau (il arrête son fil et l'attend), puis le coût revient en jeu. La durée écrite au journal (« bodies warmed ») compte tout cela. La règle de la partie n'en sait rien : mêmes bêtes, mêmes espèces gardées, aucun son, aucune trace. Lancé par `--world=open`, sans rideau, le corps se voit un instant devant la caméra. **Un monde resté fermé, vu une fois au banc, cause du blocage inconnue** : en forêt, avec la chauffe, une autre fenêtre de jeu ouverte à côté, le banc a été coupé du dehors à 170 s (code 124). Son journal s'arrête après « LANDSCAPE » et avant « OPEN LIFE: open » : l'arrêt est donc entre l'attente de la peau du joueur et l'ouverture de la vie, avant `warm`. Dans cette zone, seuls attendent la peau du joueur, deux images de physique et les shaders de l'eau, du dessous de l'eau et de la pluie. On ne sait pas si le fil principal tournait encore ou s'il était figé. Depuis, cent ouvertures de suite dans les mêmes conditions, avec l'`is_grown` d'aujourd'hui (`b3c8bdc9`), sans blocage : cela ne prouve pas qu'il soit corrigé. Un risque voisin est levé : `Creature.is_grown`, demandé de deux endroits, ne répondait « prête » qu'une fois pour une peau revenue vide, et le second attendait sans fin (`locomotion/skin_grown_proof.gd`). S'il revient et que le fil principal tourne, le journal nomme l'étape après 30 s et le menu revient après 90 s ; s'il est figé, ni l'un ni l'autre ([vivre-dans-le-monde.md](vivre-dans-le-monde.md), « Savoir où ça traîne »). Mesuré en « élevé », 960x540, machine partagée, première pose avant puis après : plaine 59 à 67 ms, puis 3 à 5 ; toundra 40 à 68, puis 5 (12 une fois, peau pas prête) ; forêt (ailée) 75 à 87, puis 7 à 11. Reste en jeu le coût propre à chaque autre espèce, 10 à 40 ms à sa première bête. **Une peau pas prête à l'ouverture** (2 fois sur ces cent, machine chargée) : le joueur voit le rideau durer environ une seconde de plus, rien d'autre. En jeu, la première bête de cette seule espèce coûte alors son prix propre, comme toute espèce que la chauffe ne prépare pas : 12 ms au lieu de 5 en toundra (mesuré une fois), de l'ordre de 40 ms pour une ailée (déduit, pas mesuré), soit une image un peu plus longue au pire. Le shader et les touffes sont payés dans tous les cas, et aucune bête ne surgit : elle naît hors du champ ou au loin, comme d'habitude.
- **Une peau ratée** (01/01/2027) : le calcul d'une peau peut revenir vide, ou la recette être refusée. `Creature.has_failed` le dit, à lire une fois `is_grown` vrai et avant `setup`, qui ne pose alors rien. L'espèce est écartée (`_set_aside`) : ses bêtes s'endorment, elle n'a plus de corps tant que le joueur ne s'en éloigne pas, et le journal dit « species N set aside, its skin failed ». Celles de l'espèce déjà posées partent aussi, même en vue. La chauffe laisse simplement ce corps de côté. Pour le corps du joueur, voir [vivre-dans-le-monde.md](vivre-dans-le-monde.md). La rive, les amis et le menu de debug ne lisent pas encore `has_failed`.
- **Sol.** La collision du ruban s'arrête entre 96 et 120 m du joueur. Au-delà, `open_herds.gd` pose ses propres dalles, mêmes hauteurs, sous les bêtes seulement.
- **Danger, sans texte ni icône** (`herd_stance.gd`). Aucun geste neuf dans le squelette : l'armement d'un saut, comme l'Affût de la rive, et la bouche portée vers un point, comme au repas. Chasseuse qui s'annonce : aplatie, tête basse vers nous, bouche close, immobile. Territoriale : tête au ras du sol, bouche ouverte, et le corps qui se soulève et se tasse 1,3 fois par seconde. L'air est pris en 0,3 s, dans les 1,6 s de l'annonce, et quitté en 0,7 s. Lancée : tête tendue, la bouche s'ouvre en grand en approchant.
- **Le coup** (`strikes`) : la bouche part vers le corps du joueur (0,1 s), claque, se retire. Le joueur plie, bascule du côté opposé et ses chairs tremblent. Le coup lui-même ne le déplace pas ; le corps qui arrive, si, selon les masses ([collisions-des-corps.md](collisions-des-corps.md)). `open_herds.gd` émet `struck(species, id)`, une fois par coup : `open_life.gd` en tire la blessure. La bête freine et s'arrête contre lui.
- **Brouter** : `Creature.feed(&"tendre")` sur une touffe devant la bouche, deux bouchées, puis une autre. Une bête tout juste posée attend une image avant de chercher sa touffe : avant sa première pose, la recherche ne passerait pas par le Rust et tiendrait l'image jusqu'à 67 ms (spec 051). Le regard va à hauteur des yeux du joueur.
- **Pas** : un son par vrai contact des bêtes posées et visibles, selon leur masse, leur allure et le sol ([pas-des-troupeaux.md](../son/pas-des-troupeaux.md)).
- **Voix** : contact, alerte, fuite, menace, propres à chaque espèce ([voix-des-troupeaux.md](../son/voix-des-troupeaux.md)). `open_herds.gd` lui donne les ordres et la place des bêtes posées ; le monde lui donnera la nuit (`night`).
- **Bruit du joueur** : le ruban n'a pas de `Shore::noise`. Le pont le tire de sa vitesse par `Gait::at(…).noise(…)`, la même règle que la rive, puis par l'allure de la partie (80, 100 ou 125 %).
- **Fiches.** `HerdSim.step` rend `id`, `group`, `species`, `seed`, `at`, `heading`, `pace`, `posture`, `strikes`, `wary`, `gaze` ; `HerdSim.body` rend les clés de `FaunaSim.species`, `diet` (0 broute, 1 petite proie, 2 chasse, 3 charogne, 4 de tout) et `temperament` (0 craintive, 1 territoriale, 2 chasseuse, 3 sociable). `open_herds.gd` garde la dernière fiche d'une bête dans `Beast.told`.
- **`wary`** : vrai quand la bête regarde le joueur parce qu'elle l'a perçu (elle guette, s'écarte, vient voir, presse) ; faux quand elle lève la tête d'elle-même, broute, ou fuit sans regarder. Après une alerte, il peut rester vrai trois secondes, le temps que la tête se baisse.

## Pour le pont

```rust
let sowing = Sowing::new(&fauna).around_birth(&ground, home);  // une fois par partie, au chargement
let mut herds = Herds::new(&fauna, rung, temper, Load::default());  // temper : l'allure de la vie ; côté Godot, HerdSim.set_temper(0 à 2) avant open
herds.set_day(country.clock().day());                     // à chaque pas : c'est l'horloge du pays

// Après un voyage ou une sauvegarde relue : herds.arrive();

// À chaque image (ou à pas fixe) :
if let Some(&square) = herds.lacking(&players).first() {  // un carré par image suffit
    herds.lay(square, sowing.sow(&ground, square));
}
for species in herds.wanted(&players) {
    // Bâtir le corps, sur un fil ; quand il est prêt :
    // herds.embody(species, Build { leg, sprint, radius, mass_g });
}
let near = herds.in_reach(&players);                      // de temps en temps
// Un corps bâti dont l'espèce n'est plus dans `near` : herds.disembody(species), puis le libérer.
for (id, body) in &bodies {
    herds.moved(*id, body.place_mm(), body.heading, body.speed);
}
herds.see(&bodies_rule);                                  // après Bodies::part : sans elle, aucune morsure ne touche
for beast in herds.step(delta, &players, &mut terrain) {
    // Numéro nouveau : poser un corps à `beast.at`, cap `beast.heading`.
    // Puis Walker::advance_on([sin(heading), cos(heading)], beast.pace * sprint, …).
    // beast.strikes : le coup porte, à ce pas seulement.
    // beast.comes : elle vient nous voir. Posture::Down : la coucher là, sans Walker, côté et chair
    // dans herds.hunt().carcasses().
}
// Manger une carcasse (spec 054) : set_species et set_player donnent à herds.hunt_mut() la table de chair
// et la gueule (Feeder::new : la bouchée suit l'allure de la partie ; `eats_flesh` d'une bête :
// herds::eats_flesh(régime)). Puis, pour herds.eater(id), Hunt::aim corrige la place et Hunt::grip prend.
// Le temps des prises avance dans step, et là seulement (Hunt::pull) ; herds.ends() rend toutes celles qui
// ont fini à ce pas, une seule fois chacune, et Wild::feed_flesh nourrit le joueur d'après elles.
// `is_refusal` : ni geste ni son. Une carcasse touchée autrement ne nourrit personne.
// Mordre : herds.can_bite(PLAYER) d'abord, sinon l'appui ne fait rien ; puis finir le répit et relire
// l'état du joueur (au gîte ou dans l'eau, la morsure manque), puis herds.bite(PLAYER) ; herds.bites() rend ce que chaque gueule a fait.
// Un numéro absent de la liste s'est endormi : retirer son corps.
// beast.posture == Posture::Feed : à table. herds.meal(id) dit sur quelle carcasse (numéro et jour), si
// ses dents tiennent, et si sa gueule attend une place (`asks`). Viser par Hunt::aim, faire descendre la
// gueule, puis, au contact, herds.serve(id, Serve::At(place)), qui rend le numéro de la prise, même refusée.
// Sans corps posé : Serve::Any. Geste raté : Serve::Missed, elle renonce. Sans prise, elle renonce après 12 s.
```

- **`Posture::Feed` vaut 8** et n'est pas un danger : `herd_stance.gd` et l'essai de charge du pont comptent toute posture à partir de la menace (4) comme tel, à corriger avec D1.
- **Les mortes** données à `Bodies` avec `fixed` arrêtent les autres, sauf un corps dont la patte fait plus de deux fois leur hauteur couchée : il les enjambe.

- **Règle 23** : l'appelant pose tous les groupes que rend `sow`, forts compris ; `Herds` choisit qui s'éveille selon le jour de la plus jeune vie présente (`Player::day`). Sans `around_birth`, rien n'est protégé.
- `Terrain` : `height_mm(x, y)` et `depth_mm(x, y)`, en millimètres du monde, `x` ramené dans un tour. Dans le ruban, l'eau est la mer ou un lac de la carte : le plus haut niveau parmi la case de 48 m et ses huit voisines (`Water`, dans le pont), moins la hauteur du sol. La règle ne suppose rien d'autre sur l'eau.
- `Terrain::depth_over(x, y, hauteur)` (facultatif) : la profondeur là où `height_mm` vient de répondre, sans relire le sol. Par défaut, elle appelle `depth_mm`. Qui la redéfinit doit rendre `depth_mm` au millimètre près ; le pont le fait (niveau de l'eau moins cette hauteur).
- **`Terrain` lit une grille déjà posée, jamais `Ground::height_mm` à chaque appel.** Quatre bêtes en fuite lisaient 260 points par pas en moyenne, 1 050 au pire (avant `depth_over` ; un quart de moins depuis), donc jusqu'à plusieurs milliers à 24 bêtes. Il faut 0,2 µs par lecture au plus, soit le morceau de terrain chargé, au pas de 0,75 m environ, jusqu'à 45 m autour de chaque bête (soit `sleep_mm` + 45 m autour du joueur). Là où le morceau fin manque, le morceau grossier suffit ; `Ground::height_mm` ne sert que de repli rare.
- Arrivée : elle est sous-entendue à la création, demandée par `arrive()`, et finit d'elle-même quand tout est semé et bâti à 130 m, ou après 60 s de pas. Tenir l'écran de chargement jusqu'à ce que `lacking` et `wanted` n'aient plus rien de proche.
- `Player::radius_mm` : demi-longueur du corps du joueur. Contact : milieu à milieu, les deux rayons plus 0,3 m.
- `heading` est toujours donné, même à l'arrêt : avec une allure nulle, le corps tourne sur place. Même repère que `Walker::heading`.
- `at` est rendu dans le tour du monde du joueur ; `moved` accepte n'importe quel tour.
- Une espèce sans corps (`embody`) ne s'éveille pas : rien n'apparaît à moitié.
- `Player::noise_mm` vient de `Shore::noise` (2, 4, 8, 14 ou 25 m en Vive) ; `struck` est le numéro de la bête attaquée ce pas-ci.
- Confiance : `set_trust(espèce, valeur)`. Ce que coûte un coup reçu (`strikes`) est à l'appelant.
- Preuves en jeu : `sowing.peaceful(province)` donne une espèce paisible de la graine, `sowing.nearest(&ground, espèce, près de, carrés)` son groupe le plus proche, `Load::only` ne garde qu'elle.

## Où régler

| Quoi | Où |
|---|---|
| Côté du carré, marges, effectifs, part des régimes, pente | `herds/sow.rs`, en tête (augmente `HERDS_VERSION`, refait l'empreinte du test) |
| Distances d'attention, d'écart, de fuite ; durées ; annonce | `herds/mind.rs`, module `tuning` |
| Vue d'une chasseuse, de jour et de nuit | `fauna/react.rs`, `SIGHT_MM`, `NIGHT_SIGHT_MM` |
| Rancune et entraide après une morsure | `herds/mind.rs`, `PROVOKED`, `HELP` |
| Carcasse : qui vient, repas, distances et durées devant le joueur, **protection des premiers jours** (`BOLD_DAY` ; 1 la retire) | `herds/mind/feast.rs`, module `tuning`, tout ensemble |
| Les trois durées liées : repas du joueur 20 s (`dir-jeu`), menace 20 s, attente 45 s | même endroit ; si le repas s'allonge, la menace s'allonge d'autant : le code refuse de compiler si `PATIENCE` passe sous `PLAYER_MEAL` ou atteint `UNFED` |
| À-coups, 3 s entre deux prises, 12 s sans place, portée d'une prise | `hunt/grip.rs`, en tête |
| Qui enjambe une morte | `herds/bodies.rs`, `OVER` |
| Glissade d'une bête tuée, recherche d'une place | `herds/bodies.rs`, `SLIDE`, `RINGS`, `RING`, `CLIMB` |
| Portée, durée et fenêtre d'une morsure | `hunt.rs`, en tête |
| Eau et pente refusées | `herds/way.rs` (`WADE`, `TUNING.perch`) |
| Eau où le joueur est hors d'atteinte [provisoire] : 550 mm | `shore.rs`, `HUNTER_DEPTH`. Même nombre pour la chasseuse de la rive, la morsure du joueur et la sienne (`wild.rs`, `in_water`), et la place d'une carcasse (`herds/bodies.rs`) : le changer les change toutes |
| Jusqu'où une bête à l'eau cherche une rive avant de nager vers sa place | `herds/way.rs`, `ESCAPE` |
| Rayons, plafonds | `Load`, donné par l'appelant |

## Mesures

Machine chargée par d'autres agents (25/12/2026) : les temps sont à confirmer au calme.

**Densité (règle 19).** Lignes droites de 1 500 m au plus depuis les dix lieux de naissance, deux graines, huit caps ; on s'arrête à la mer, même gelée (la banquise n'a pas de bêtes de terre), au bord d'un lac ou devant une pente de 40°. Carte version 8, semis version 4, mesuré le 27/12. Marche à 2,5 m/s (entre le pas et le trot du joueur), groupe vu à 90 m.

| Paysage | Marches | Plus long temps sans groupe en vue, médiane | 90 % des marches sous | Pire | Au-delà de la limite |
|---|---|---|---|---|---|
| Ailleurs (60 s) | 91, 87 km | moins de 1 s | 10 s | 60 s | 1 |
| Désert, glace (120 s) | 32, 29 km | 30 s | 56 s | 124 s | 2 |

La règle dit « au plus » : elle est donc **tenue dans 120 marches sur 123, pas partout** ; les trois autres la dépassent de moins de 4 %. Avant le 27/12, l'essai ne s'arrêtait pas aux lacs et marchait sur leur fond, où rien ne se sème : 6 marches trop longues sur la carte 7, puis 14 sur la carte 8, dont les naissances regardent les lacs. Au bord de l'eau, les deux cartes en donnent 0 et 1. **C'est l'arrêt au bord des lacs qui rend la règle tenue, pas la recherche en spirale** : l'ancien semis donnait déjà 1 marche sur 91 ainsi, et le nouveau, sans cet arrêt, 12 sur 103. La spirale rapproche du milieu les groupes repoussés (17 au bord de leur carré au lieu de 42). Les marches de moins de 300 m dans un paysage ne sont pas comptées, 12 de plus depuis l'arrêt aux lacs : un trou sur une marche aussi courte ne se verrait pas ici. Traverser un lac à la nage reste 60 à 160 s sans bête. Pourquoi 128 m : les groupes se posent dans les 48 m du milieu du carré, sauf ceux qu'une eau ou une pente repousse, donc une ligne droite passe toujours à 88 m au plus d'une rangée ; et un rayon d'éveil de 130 m porte trois ou quatre groupes, une quinzaine de bêtes, sous le plafond de 24.

**Conduite, vrai sol.** Une espèce paisible par lieu de naissance, deux graines, vingt lieux : approche à 1,4 m/s, poursuite à 6 m/s, puis dix minutes de calme. Au plus 9 cm d'eau aux pattes, jamais emporté par une pente, groupe large de 3 à 13 m à la fin, deux minutes-bêtes sans bouger sur un millier, virage de 37 rad/min au pire (`silent_ring`, graine 2, avec ou sans la règle « Renoncer » ; la preuve refuse 40), 19 au plus ailleurs. Mesuré le 27/12 sur `5fefceb` (semis 3 ; pas rejoué avec le semis 4). Deux corps se sont approchés à 0,58 m de centre à centre au pire (`silent_ring`, graine 2), 0,9 à 2 m le plus souvent. Cette mesure joue les troupeaux sans la physique des corps (`Bodies`).

**Coût.** 24 bêtes, sol d'essai peu coûteux à lire, `--release` : 35 à 45 µs par pas en moyenne, 0,1 à 0,2 ms au pire. Semis d'un carré : 0,2 ms quand le sol alentour est déjà lu ; la première fois, chercher les vasques porte la moyenne à 2 ms (0,2 avant la carte 8).

**Dans le ruban** (« élevé », 1080p, RTX 3060 Ti, machine partagée) :

| | Mesure |
|---|---|
| Pas de règle, 5 bêtes (graine 2) | 0,06 ms en médiane, 0,07 au 95e centile, 2,1 au pire |
| Pas de règle, 6 bêtes (graine 1) | 0,12 ms en médiane, 0,18 au 95e centile, 2,4 au pire |
| Une image avec 5 bêtes, puis sans | 13,2 ms, 12,9 ms |
| Naissance d'une bête, duvet compris | 30 à 40 ms, une bête par image au plus |
| Première bête d'une espèce (corps sur un fil) | 2 à 80 ms sur le fil du jeu, une image à 140 ms pendant que son duvet pousse |
| Recentrage | 15 à 36 ms, os et places inchangés à 1 mm près |
| Pied posé qui glisse | 0,15 m/s au pire, au galop |

Une naissance coûte donc encore une à trois images à 60 i/s, à 130 m du joueur : c'est le prochain point à alléger.

**Fuite lue sur `Ground::height_mm` brut** (5 à 11 µs la lecture ici, selon la charge de la machine), quatre bêtes, trois secondes :

| | Lectures par pas, moyenne | Au pire | Temps par pas, moyenne | Au pire |
|---|---|---|---|---|
| Avant | 932 | 4 128 | 10,5 ms | 61 ms |
| Cap du groupe étalé (2 caps sur 16 par pas, un point tous les 2 m), caps sans espoir sautés | 264 | 1 047 | 1,3 à 2,5 ms | 5 à 33 ms |

Le choix du cap commun coûte maintenant 90 lectures au plus par pas (compté dans le code, pas mesuré à part), soit 0,5 à 1 ms sur le sol brut. Le reste vient de chaque bête qui regarde devant elle, et dépasse encore la milliseconde : d'où la grille demandée plus haut.

Depuis le 31/12, la hauteur déjà lue sert aussi à la profondeur (`depth_over`). Même essai, cinq bêtes : 307 lectures par pas avant, 225 après ; au pire 891, puis 653 ; 1,31 ms par pas, puis 0,94. Avec 24 bêtes sur le sol d'essai, rien de mesurable (28 µs en fuite, puis 27).

**Listes réutilisées** (31/12) : la foule, la foule vue du groupe, les voisines de chaque bête (`Crowd`, `herds/mind.rs`) et les formes des corps se vident et se remplissent à chaque pas, sans nouvelle mémoire. L'ordre des voisines ne doit pas changer : les sommes flottantes en dépendent. Mêmes 225 lectures. Avec 24 bêtes, six passages alternés sur une machine partagée : 21 µs par pas au calme (24 sans ces listes) et 27 en fuite (32), pires pas semblables. Quelques microsecondes, donc rien de visible en jeu.

| Preuve | Commande |
|---|---|
| Règles | `cargo test --release -p core_sim --test herds` (une minute avec d'autres agents sur la machine ; en debug, sans la poursuite sur le vrai sol) |
| Carcasse | `cargo test --release -p core_sim --test herds_feast` |
| Densité | `cargo test --release -p core_sim --test herds density -- --ignored --nocapture` (1 min) |
| Vingt lieux, dix minutes | `cargo test --release -p core_sim --test herds everywhere -- --ignored --nocapture` (2 min) |
| Coût | `cargo test --release -p core_sim --test herds cost -- --ignored --nocapture` |
| Où voir trois espèces ensemble, une territoriale, une chasseuse | `cargo test --release -p core_sim --test herds where_to -- --ignored --nocapture` (2 min) |

**Pose par le pont.** Le squelette d'une bête posée est tenu par `BodyRig` (Rust), comme celui du joueur ; preuve et recentrage : [creatures-pose-rust.md](creatures-pose-rust.md), « Monde ouvert ». Deux conditions du producteur :

- Les coups d'œil gardent leur fréquence et leur ampleur. Compté sur 200 000 tirages et trois graines : 30,75 à 30,79 par minute en GDScript, 30,75 à 30,83 en Rust ; cap moyen de 0,159 à 0,160 radian des deux côtés, hauteur moyenne de -0,020. Seuls les instants changent, car le générateur n'est pas le même.
- Aucune règle et aucune sauvegarde ne lit ces instants : `HerdSim.moved` reçoit la place, le cap et la vitesse du moteur ; la sauvegarde garde la place, le cap et la vie. Une nuance : le point où une bête pose la bouche part de sa pose du moment, un coup d'œil peut donc le déplacer un peu, comme avant.

## Ce que les bêtes du monde ouvert ne font pas encore

Lu dans le code le 01/01/2027 (`00657a36`), pas essayé. Lots candidats, sans ordre décidé.

- **Mordre et tuer.** En Rust : tout, avec ses tests (`core_sim/src/hunt.rs`, `Herds::bite`, `can_bite`, `bites`). Manque : le pont (`HerdSim` n'a aucune fonction pour mordre), la touche et le geste de la gueule. Spec 026, T2 et T4.
- **Bête morte.** En Rust : la posture `Down`, la carcasse et sa viande, et la pose du corps couché (`creature_mesh/src/rig/carcass.rs`). Dans Godot, `Creature.die` ne sert qu'à deux preuves. Manque : l'appeler depuis les troupeaux, puis manger la bête et les charognardes. Spec 026, T5 à T7, après T4.
- **Dormir, boire.** En Rust : rien pour les bêtes, ni posture ni conduite (« endormi » y veut dire « groupe non chargé » ; la soif et le gîte sont au joueur seul). À écrire de bout en bout, spec comprise.
- **Nager.** En Rust : les capacités de nage d'un corps et sa pose dans l'eau. Les troupeaux évitent exprès l'eau plus profonde que 0,35 patte. Manque : une conduite qui traverse, et les espèces de l'eau (spec 018, règles 40 à 46, lot E9).
- **Petits.** En Rust : une portée se dérive d'un corps (`creature_mesh/src/brood.rs`), pour la descendance du joueur. Un groupe de bêtes n'a qu'un corps adulte par espèce. Manque : des jeunes dans le semis, leur taille et leur conduite près de la mère.

## Limites

- Deux corps ne se traversent plus ([collisions-des-corps.md](collisions-des-corps.md)) ; pattes, queues et voiles, si.
- Une province peut n'avoir aucune espèce paisible ; celle de la naissance a toujours une sociable (règle 21).
- Règle 23 : si le semis ne pose aucune compagne forte entre 200 m et 1 km (`white_lagoon`, graine 1), on n'en force aucune : on ne la croise pas près de la naissance les trois premiers jours.
- Règle 23 : à plusieurs, la plus jeune vie présente protège la naissance pour tous, même si elle est loin.
- Règle 23 : au quatrième jour, un remplaçant éveillé reste tant qu'il ne s'endort pas (170 m). Le joueur qui ne quitte pas son coin garde donc ses voisins. La même bête garde son numéro, mais un numéro absent puis revenu peut avoir changé d'espèce ce jour-là.
- Règle 23 : elle porte sur la place du semis. Une forte semée juste au-delà de 1 km peut entrer de quelques dizaines de mètres en marchant ou en chassant.
- Pour une preuve avec une espèce forte près de la naissance, autre que la compagne : `Player::day` à 4, ou un pays ouvert au quatrième jour, sans vie. `Sowing::nearest` lit le semis nu, sans la règle 23.
- Les bêtes lisent les lacs dans les cases de la carte, pas dans la nappe dessinée (`planet::lakes`) : le niveau d'un lac vaut aussi pour les huit cases voisines. Un creux au sec juste sous ce niveau leur est donc interdit, et un bras de lac plus loin qu'une case ne compte pas : elles peuvent y entrer. Les vasques (`planet::basins`) comptent dans leur vrai contour : une bête n'entre pas là où elle perdrait pied (plus de 0,35 fois sa patte), une grande peut donc y marcher. Lire l'eau coûte alors plus cher tout près d'elles : au pire 278 µs pour les 1 050 lectures d'un pas de fuite, contre 11 sans vasque et 17 au bord d'un lac (essai `water_cost` du pont), soit 0,26 µs la lecture au lieu des 0,2 demandées. Les rivières, elles, ne comptent pas : la conduite les traverse.
- Une craintive marche devant un joueur qui la suit sans jamais se lasser. Aucune fatigue ici : le souffle est dans `Walker`.
- Une bête contourne ce qu'elle voit devant elle ; elle ne cherche pas de chemin (`slope::path`). Coupée des siennes par un talus, elle fait donc encore des allers et retours avant de renoncer, et recommence à chaque changement de coin : sur cinq minutes, 74 à 104 s à marcher sans rien gagner, seule ou à deux, contre 231 s sans la règle « Renoncer » (essai `beasts_cut_off_by_a_bank`, `5fefceb`). Le va-et-vient est écourté, pas supprimé. Le prix : derrière un mur de 18 m, une bête de taille moyenne rejoint les siennes en 141 s au lieu de 54, car elle renonce une fois en chemin. Quatre blocages dus à la foule valent aussi un renoncement. Au fond d'un relief compliqué, le groupe peut renoncer à rentrer et adopter son nouveau coin.
- **Au ruban, une petite bête est presque invisible au réveil** : 4 pixels à 130 m, 8 pixels à 86 m. Personne ne la voit apparaître, mais personne ne la voit de loin non plus.
- Après un voyage, le groupe d'où l'on part est rendu et celui de l'arrivée se pose en une à deux secondes ; à moins de 80 m il attend d'être hors du champ.
- Les arbres et les solides ne sont pas vus : la bête s'y heurte d'abord, puis contourne. À moins de 20 à 24 m du joueur, l'affichage l'arrête contre eux et la fait longer ([collisions-du-decor.md](collisions-du-decor.md), « Les bêtes des troupeaux ») ; plus loin, elle les traverse. Cet arrêt se décide côté Godot, avec les bois du joueur local : entre amis, celui qui est loin de l'hôte verrait les bêtes traverser. Devant un mur de 28 m, un groupe en fuite perd quelques secondes.
- Le cap commun lit un point tous les 2 m : un ruisseau plus étroit peut lui échapper, chaque bête le voit ensuite de près.
- Un corps bâti trop tard (le joueur est déjà à moins de 90 m) laisse le groupe absent jusqu'à ce qu'on s'éloigne.
- **Une sociable peut rester de l'autre côté d'un tronc.** Curieuse, elle vient voir un joueur à moins de 25 m ; ensuite le groupe refait son coin là où est sa bête du milieu. Séparée des siennes par un long tronc mais à moins de la distance de rappel (`strayed`, `mind.rs` : 3 demi-longueurs + 6 m, 8,7 m pour l'espèce 7), elle est chez elle pour la règle, qui ne la rappelle pas. C'est la règle des troupeaux, qui ne voit pas les bois, et non celle des bois ([collisions-du-decor.md](collisions-du-decor.md)). Vu dans la preuve, pas encore en jeu.
- **Une bête cachée ne frappe pas** (`open_herds.gd`, `_drive`) : tant que le joueur ne la voit pas (duvet, sol absent, place refusée), son coup n'est ni montré ni compté, et elle n'approche pas pour charger ou chasser. La règle, elle, croit le coup porté : la bête prend son temps de repos. Cette décision est côté Godot, qui seul sait ce que voit la caméra.
- Deux groupes voisins s'évitent, mais ne s'alarment pas l'un l'autre.
- Au plafond de 24 bêtes, un groupe qui s'éveille peut en endormir un autre, mais jamais à moins de 115 m du joueur (sauf à l'arrivée).
- Hors périmètre : être chassée par une autre espèce, se reproduire, la nuit et le gîte, les nombres d'`eco_sim`, la tenue de la confiance, la sauvegarde des groupes. Les corps des espèces, eux, se gardent avec la partie (`HerdSim.open`, `adopt`, `kept` ; [especes-du-monde.md](especes-du-monde.md#une-partie-garde-ses-espèces)).
- `HerdSim` lit l'heure du pays et le jour de la vie dans `CountrySim`, donné à `open` : l'écran ne les relaie pas. `WildSim` y dit le jour de sa vie à son ouverture et à chaque pas (`Land` dans `godot_bridge/src/country.rs`). Sans vie ouverte, pour les preuves, c'est le jour du pays.
- **L'eau sous les corps** : `open_herds.gd` lit le plus haut de la mer et de `lakes.level_at` (lacs et vasques), pour la bête. Avant, il ne lisait que la mer, pour elle et pour le joueur : le joueur dans un lac était dit au sec, la règle 11 de la spec 026 n'y jouait pas, et une bête poussée au large y marchait sur le fond. Preuve : `open_herd_water_proof.gd`, `--part=lake` et `--part=sea` (`--cut=lakes` doit échouer au lac, `--cut=depth`, l'ancien seuil de 2 cm, aux deux). Une bête n'apparaît pas non plus dans un lac (`clear_place`, `open_trunks.gd`, qui ne lisait que la mer).
- **Une bête au large** (`leave_bad_ground`, `mind.rs`) : dans l'eau, elle gagne le sol sûr le plus proche, cherché à 12 m (`ESCAPE`, `way.rs`). Plus loin du bord, elle n'en voit aucun : elle nage vers la place de son groupe, qui est à terre, et prend la première rive en vue. Avant, elle gardait un cap au hasard et n'était pas rentrée après 30 s. Une bête seule qui s'ennuie au large n'y prend plus sa place. À terre, rien ne change. Règle provisoire ; essai `a_beast_far_from_any_shore_swims_home`, à 45 et 80 m du bord.
- `HerdSim.set_prey(sheltered, wounded, in_water)` dit aux bêtes l'état du joueur, retenu jusqu'au prochain appel ; `open_life.gd` (`tell_herds`) l'appelle à chaque image avec ce que rend `WildSim.tick`. Sans vie ouverte (parcours du pilote, bancs), rien n'est dit : le joueur compte pour dehors, entier et au sec.
- **Le joueur dans l'eau** [provisoire] : à la nage, ou dans plus de 0,55 m, la même limite que pour la morsure. Un petit corps nage avant : à l'échelle 0,8, il flotte dans 43 cm d'eau et y est donc à l'abri, là où un grand qui a pied ne l'est pas. Un corps ordinaire aussi perd pied avant 0,55 m.
- **Un bond** garde l'eau d'où il part (`water_kept`, `open_life.gd`) : sauter sur place ne fait pas perdre le refuge, ne permet pas de mordre en bondissant, et sauter une mare depuis le sec ne mouille pas. Un vrai vol, lui, compte pour zéro : survoler un lac n'abrite plus.
- **Au bord du seuil**, une chasse arrêtée se paie de son repos, selon l'allure et le jour : en Vive 40 s, 34 s, puis 30 s dès le troisième jour ; moitié plus en Calme, un tiers de moins en Rude. Une territoriale, elle, peut clignoter : pendant son annonce, le joueur qui entre et sort de l'eau la fait cesser et recommencer, entière à chaque fois (1,6 s au moins). Elle n'attaque donc jamais par surprise, mais le va-et-vient se voit.
- **Entre 0,35 patte de la bête et 0,55 m**, une petite chasseuse ne peut pas rejoindre le joueur : elle court le long de la rive en cherchant un passage, jusqu'à la fin de sa chasse, puis le regarde et se repose. Une chasse dure au plus 13 s en Vive (7, 10 puis 12 s les trois premiers jours), environ 9 s en Calme et 20 s en Rude.
- **Preuves** : `open_herd_water_proof.gd`, sans fenêtre ; `open_lake_chase_proof.gd`, en fenêtre, un joueur ordinaire poursuivi qui entre lui-même dans un lac puis dans une vasque, par de vraies touches et les branchements du jeu. Cette seconde preuve n'a pas encore été lancée.
- **Coup** : la bête s'arrête contre le joueur, et le joueur contre elle ; la portée d'un coup reste au-delà du contact.
- Une bête qui a frappé reste contre le joueur, huit secondes au moins, sans reculer.
- Une bête mordue par une autre bête est blessée ou tuée, mais ne lui répond pas encore (règle 68 de la spec 018).
- `summon` (debug) pose un groupe sous les numéros de son carré : une bête tuée là, de la même espèce, y manque aussi.
- Une bête tuée peut glisser contre un tronc qu'elle ne touchait pas encore (1,3 m au plus pour un corps de cette longueur).
- **Le relief ne cache pas** : une bête nous voit à travers une colline. À coder avec le pont (T4) : quelques hauteurs lues entre les deux corps, au seul moment où elle va s'annoncer.
- Le sang versé et la rancune ne sont pas sauvegardés, pas plus que les plaies : recharger les efface.
- Le contact d'une charge compte la hauteur d'après les corps de `see` ; sans eux, elle porte à toute hauteur.
- **Plusieurs joueurs, morsures** : deux menaces au plus pour toute la partie, pas par joueur ; un ami tout près d'une sociable mordue la fait fuir au lieu de répondre ; la fuite s'éloigne du joueur le plus proche, pas du mordeur.
- Quand une bête en tue une autre, le groupe fuit le lieu de la mort, pas la tueuse qui se déplace.
- Une blessée qui nous entend peut faire lâcher la chasse à sa meute : à regarder en jeu.
- À plusieurs joueurs, l'appelant donne à chacun un numéro stable (`Player::id`, `is_player`), le même pour son corps et sa gueule, jamais redonné après un départ : la rancune, la charge due et la gueule en recharge y tiennent. Restent communs : le cran, et `Herds::arrive`, qui vaut pour tous à la fois (spec 038) ; `strikes` ne dit pas lequel est frappé (lot 2).
- Une bête d'écart +2 s'arrête au bord de l'eau (0,35 patte, `way.rs`), alors que la règle 24 de la spec 018 la laisse nous y suivre : à reprendre à part.

- **Carcasse.** Une morte compte toujours parmi les 24 bêtes. Un groupe en sortie garde 50 m d'avance sur un groupe endormi (25 m sinon), mais s'endort comme les autres à 170 m du joueur. Aucun chemin n'est cherché : sans gagner un mètre en 20 s (rivière, falaise), le groupe renonce et rentre. Son retour a trois essais, puis il reste où il est et revient par petits coins. Une bouche minuscule met 39 s à un repas : au quatrième jour, un groupe plus fort la charge avant la fin. Deux groupes ne se disputent pas une carcasse : le second attend que le premier rentre.
- Une partie relue oublie les sorties du jour : un groupe déjà rentré peut ressortir. Si un autre groupe menace déjà à deux, celle des 20 s attend son tour, puis fait son annonce entière. Une bête de même force qui a chargé, endormie puis réveillée pendant la même sortie, peut recharger une fois.

## Pas prouvé

- **La conduite devant une carcasse** : écrite avec ses essais (`herds_feast`), rien n'a tourné le 01/01/2027.
- La réponse aux morsures n'a jamais été vue en jeu : le pont ne l'appelle pas encore. Le bot de la règle 40 joue contre une proie de 75, 100 et 120 % de notre pointe, sur un pré plat ; la vraie pointe des espèces reste à mesurer.
- Vus au ruban, sur deux graines : broute, tête levée, écart au pas (craintive), galop, recentrage, voyage. Graine 2, « élevé », 1080p : annonce, charge et coup d'une territoriale (n° 12, +1, 1 370 kg ; annonce à 15 m, charge à 6 m, un coup) ; annonce, chasse et abandon d'une chasseuse (n° 40, +1, 582 kg ; annonce à 40 m, abandon après 6,6 s de course à 35 m derrière un joueur plus rapide). Graine 1 : une chasseuse (n° 16, +1, 1 131 kg) s'annonce à 40 m, frappe, refait une annonce entière, frappe encore, puis rentre chez elle. Jamais plus de deux bêtes en train de presser, sur dix.
- **Faible à l'écran** : l'annonce de la chasseuse, à 40 m, se devine à peine (tête qui descend sur le corps, 60 pixels de haut) ; celle de la territoriale se lit surtout parce qu'elle fait face. Une chasseuse sans cou frappe sans que sa bouche se voie. Le recul du joueur frappé reste discret.
- **Pas vus** : une sociable qui vient voir et la menace qui se lasse d'un joueur à l'abri (essais Rust seulement), confiance, la nuit. Les distances et les durées restent à régler à la main, manette en main.
- Les corps des tests imitent `Walker` (virage, élan, barrière de pente), presque toujours d'une seule taille : patte 0,6 m, 8 m/s. La très grande (patte 1,6 m, 4 m de long) n'est essayée qu'au calme, la très petite jamais.
- La portée de vue de 90 m, sans arbre, est une hypothèse.
