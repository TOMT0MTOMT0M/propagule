# 055. La vue de l'esprit : une carte qui est un autre sens

État : **proposée** (1/01/2027), sur la décision 341 de Tom ; corrigée le même jour après relecture et réponses de Tom. Rien d'écrit en code, **rien à coder avant la fin de la clôture** (décision 337). Recherche, sources et références visuelles : [vue-de-l-esprit.md](../idees/vue-de-l-esprit.md). **[P]** : chiffre provisoire, à régler en jouant ou sur image. Trois relecteurs pour les règles et la sauvegarde (charte, règle 9).

## But

Savoir où l'on est, où sont les siens, où l'on est déjà passé, sans poser d'interface sur l'image. Sur une touche, l'esprit sort du corps et monte. Le monde perd ses couleurs et sa matière ; il reste ses formes, et quelques lumières pour ce qui compte. On redescend avec une direction en tête, et une traînée à suivre.

Jalon : phase créature, dans le monde ouvert. S'appuie sur la carte de la planète ([carte-du-monde.md](../systemes/carte-du-monde.md)), sur la planète du satellite ([satellite.md](../technique/satellite.md)) et sur les parties entre amis ([spec 038](038-parties-entre-amis.md)).

## Réponses de Tom, 01/01/2027

1. **Sekiro** : il ne sait pas dire quel moment. Recherche refaite. Le plus probable est **l'infiltration** : des joueurs décrivent une teinte « blanc-gris » quand on se cache, et des bords d'image noirs, rouges quand la vie est basse. Ce sont des témoignages, aucune source officielle. On garde : gris refait en contraste, une seule famille de lumières vives, bords sombres.
2. **Dans l'inconnu, on ne voit pas la forme de la planète** : brume lisse.
3. **L'esprit a la forme de sa créature.**
4. **Continent exploré** : il laisse choisir. Retenu : six carreaux sur dix dans chaque contrée (règle 41).
5. **Chacun sa carte**, échangée quand on se retrouve.
6. **Touches** : d'accord sur le principe. Select reste à la manette. Au clavier, **R** remplace Tab : Maj fait courir, et Maj+Tab ouvre par défaut l'overlay de Steam (règle 44).
7. **Le retour forcé est un rembobinage** de la montée, très rapide : « comme si on avait été coupé dans notre connexion avec les esprits » (règle 27 bis).

## Ce qui est aujourd'hui

- **La vue de haut existe** : `godot/satellite/planet_view.gd` va de 90 km à 3 m sans coupure et déroule la sphère entre 6 et 2 km. Le globe et l'ouverture s'en servent. Ses couleurs sont réalistes, et elle montre toute la planète.
- **Rien ne retient où le joueur est passé.** Seule sa dernière place est gardée.
- **Aucun continent n'est numéroté dans la carte finie.** `passages.rs` groupe les terres de plus de 10 km², pendant le calcul seulement.
- **Les sens mesurés sur un corps** (`creature_core/src/senses.rs`) : champ de vue, recouvrement, hauteur de l'œil, portée de nuit. **Ni flair ni ouïe** : la cellule peut offrir `Gift::Smell` ou `Gift::Hearing` (`core_sim/src/trame.rs`), mais aucune règle ne les lit. Et `Senses` (`wild.rs`), ce que la règle reçoit à chaque pas, **ne dit pas le cap du corps**.
- **Les bêtes** n'existent que près du joueur (elles s'endorment à 170 m). Godot reçoit la place de **toutes** les bêtes éveillées (`open_herds.gd`, `_obey`) et les dessine, vues par l'espèce ou non.
- **Une attaque s'annonce 1,6 s au moins** (`WARNING`, `herds/mind.rs`).
- **Seize carcasses au plus**, et celles d'hier s'effacent à l'aube si l'on en est loin (`hunt.rs`, `dawn`). Elles ne se sauvent pas (spec 026).

## Règles : le corps pendant la sortie

1. **Le monde ne s'arrête pas et le corps reste vulnérable.** C'est le prix de la carte, et à plusieurs on ne peut pas faire autrement. Une condition pour que ce soit juste : **on est prévenu à temps pour rentrer** (règle 4).
2. **Sortir est un verbe envoyé à la règle**, comme manger. La règle accepte ou refuse, et tient l'état « esprit dehors » dans `Wild`. Refusé si le corps :
   - est en l'air, en vol, à la nage ou sous l'eau ;
   - **mange, boit ou dort** : on finit ou on lâche d'abord. Endormi, le temps file, et la carte ne doit pas filer avec lui ;
   - est mort, ou sonné par un coup ;
   - est menacé, chargé ou chassé (`threatened`).

   Un refus se voit : la peau s'éclaire un instant, puis rien.
3. **Dehors, le corps est immobile** : aucun déplacement, aucune action ; il fait le bruit d'un corps à l'arrêt. Faim, soif, froid et heure continuent à l'allure normale.
4. **Une menace prévient, un coup ramène.**
   - Dès qu'une bête menace : au même pas, le cœur bat, les bords de l'image se teintent de rouge-orangé, le fil qui relie l'esprit au corps vibre. **Aucune flèche, et aucune place que le corps n'ait vue** : si la bête est déjà perçue, sa silhouette passe au rouge-orangé ; si elle vient de derrière, on sait seulement qu'il y a danger.
   - **Sous menace, la touche donne le rembobinage** (règle 27 bis), pas le retour calme. Depuis la planète, le cas le plus long (0,50 s), qui réagit en une seconde est chez lui 0,1 s avant la fin de l'annonce.
   - **Faim, soif et froid préviennent aussi** : ils continuent dehors et peuvent blesser ou tuer sans qu'aucune bête ne s'annonce. Dès qu'il reste moins de 10 s [P] avant leur première blessure, la règle le dit : même cœur, même fil qui vibre, bords qui s'assombrissent sans rouge-orangé, même touche, même réveil du vrai monde (règle 23). On peut quand même sortir dans cet état : c'est là qu'on cherche l'eau.
   - Un coup ou la mort : la règle ferme la sortie d'elle-même, au même pas, et le dit (`Called { why }`). L'écran rembobine.
   - Les 2 s où aucun second coup ne porte (`STAGGER`, déjà là) laissent le temps de se reprendre.
5. **Au gîte, c'est sans danger** : les règles du gîte protègent déjà le corps. Lire sa carte chez soi est le bon réflexe, et donne une valeur de plus au gîte.
6. **Rien ne se sauve de la sortie.** Une partie relue reprend dans le corps. Une sauvegarde peut se faire dehors.

Ce que cela demande au serveur : sortir, rentrer, poser et effacer le repère ; un état ; trois événements (rappelé, réserve basse, arrivé). Aucune règle neuve pour les bêtes. À plusieurs, un signe de plus dans le message de place (règle 14 de la 038), pour que les amis voient un corps absent, tête basse. Ce signe change `PROTOCOL_VERSION` : c'est au producteur.

## Règles : ce qu'on retient du pays

7. **Le monde existe déjà ; il n'est pas révélé.** La planète naît entière de sa graine. « Ça se génère en se baladant » devient : une case se révèle quand le corps passe près d'elle.
8. **Une case = 48 m**, la grille du monde (1 344 × 672). Se révèlent les cases dont le centre est à 240 m [P] au plus du corps, soit environ 80. La relève se fait quand le corps change de case, en entiers, dans `core_sim`. Voler révèle de la même façon. Un voyage du menu de debug ne révèle que l'arrivée, jamais le trajet.
   **Exception assumée à « l'esprit ne sait que ce que le corps sait »** : ces 240 m se révèlent aussi la nuit, et derrière une crête. C'est le pays qu'on connaît pour l'avoir traversé, pas celui qu'on voit à l'instant. Sinon la carte serait mitée de trous incompréhensibles. L'exception vaut pour le **terrain seul** : jamais pour une bête, une carcasse ou une plante.
9. **Poids** [calcul]. Un bit par case, par **carreaux** de 32 × 32 cases (1 536 m), 128 octets chacun, écrits seulement s'ils sont touchés : 113 Ko en mémoire pour la planète entière, 10 à 25 Ko dans la sauvegarde d'une vie ordinaire, 155 Ko au pire une fois écrits en base64.
10. **La mémoire est à la vie, pas au monde** : une clé neuve dans `lives`, donc une par joueur. Elle s'efface avec la place quand la planète change. Une sauvegarde d'avant n'en a pas : elle commence vide, sans monter la version.
11. **Les lieux connus** se retiennent à part : gîtes où l'on a dormi, lieu de naissance, repère. Trente-deux au plus.
    **Les carcasses, elles, sont au pays** (038, règles 1 et 5 du solo). La vie ne garde que « je l'ai trouvée » : une courte liste de numéros, seize au plus, nettoyée dès que le pays perd la carcasse. Cette liste ne se sauve pas. **Après relecture d'une partie, il n'en reste rien** : le pays oublie ses carcasses aujourd'hui, leurs marques partent avec elles. Le jour où le pays les sauvera, la liste se sauvera avec la vie.

## Règles : ce que l'esprit voit

**L'esprit ne sait que ce que le corps sait** (une exception, règle 8). C'est ce qui évite la vision qui sait tout.

12. **Le terrain** : seulement les cases révélées. **Ailleurs, rien n'est dit** : ni côte, ni montagne, ni climat. La vue montre une brume pâle et calme, sans relief, comme une page pas encore écrite. Sur la planète entière, une boule lisse de brume où flotte ce qu'on a parcouru. Le bord est doux, sur une à deux cases.
    **Cela vaut à toutes les hauteurs, donc aussi dans la montée basse**, où l'on voit encore le vrai monde : la même brume y couvre tout point dont la case n'est pas révélée, montagnes à l'horizon comprises. Elle arrive de loin vers le corps, avec l'onde qui vide les couleurs. Les deux images lisent la même carte des cases.
    Limite assumée : le film d'ouverture et le globe « Où naître ? » montrent la planète entière avant la partie. L'espèce, elle, n'a rien vu.
13. **Trois façons de savoir**, et l'image les distingue :

| Ce qu'on sait | Quoi | Comment ça se voit |
|---|---|---|
| **Perçu**, là, maintenant | bêtes, carcasses, plantes mûres proches | gris froid, lumière vive |
| **Retenu** | terrain, eau, gîtes, carcasses déjà trouvées | sépia, lumière calme |
| **Inconnu** | tout le reste | brume |

Le gris et le sépia de Tom prennent ainsi un sens : le gris est le présent, le sépia le souvenir.
14. **Une bête ne se voit que perçue**, et disparaît dès qu'on la perd. Une carcasse trouvée reste marquée tant qu'elle existe dans la règle : ni plus longtemps, ni devinée.
15. **Les sens de l'espèce décident de la portée.** La carte d'un fouineur n'est pas celle d'un guetteur : c'est la meilleure idée du lot. Mais **la moitié seulement est lisible aujourd'hui** :
    - **La vue : presque tout est là.** Portée de base 50 m de jour [P, le chiffre de la rive], réduite la nuit par `night_pm`, seulement dans `field_deg` autour du cap du corps, et pas derrière un relief. Il manque **le cap** : un champ de plus dans `Senses`, en entiers, donné par le pont. Le premier lot s'en tient à cela.
    - **Le flair : à créer, second lot.** Une mesure entière dans `creature_core/src/senses.rs` : volume du museau devant l'œil (longueur × largeur), car c'est là que tiennent les muqueuses ; `Gift::Smell` l'augmente. Il ne sert d'abord qu'aux **carcasses** : 120 m pour un nez ordinaire, la distance à laquelle les bêtes y viennent déjà (spec 054, règle 12), 60 à 360 m selon le museau [P]. Le vent de la carte du ciel pourrait ensuite l'étirer.
    - **L'ouïe : plus tard**, sur le même modèle, pour les bêtes qui courent.
    - Une carcasse flairée mais pas vue est une lueur large et floue, pas un point : on sait que c'est par là.
    - **Le flair doit exister hors de l'esprit aussi**, sinon il faudrait ouvrir la carte pour sentir. À prévoir dans sa spec.
16. **La vue ne montre que la liste de la règle.** Une seule fonction de `core_sim` rend ce qui est perçu et retenu. Godot connaît la place de toutes les bêtes éveillées : il en a besoin pour les faire marcher. Mais **dès que les couleurs partent, toute bête et toute carcasse absentes de la liste se cachent**, avec leur ombre. **Au rendu seulement** : la bête garde son corps, sa place et ses drapeaux `placed` et `unseen`. `open_life.gd` ignore les bêtes `unseen` quand il calcule la menace : y toucher couperait l'alerte. Elles reparaissent quand les couleurs reviennent.

## Règles : à plusieurs

17. **Une carte à chacun, qui s'échange quand on est ensemble** (accord de Tom). À moins de 12 m [P] pendant 3 s, deux amis voient leurs cartes se fondre, et un filet de lumière passe entre eux. Se retrouver vaut quelque chose, et aucun écran de partage n'est nécessaire.
18. **On voit toujours ses amis**, où qu'ils soient, même dans la brume : c'est la demande première de Tom. Chacun est une lumière à sa couleur ; dans l'inconnu, elle flotte sans montrer la terre dessous. Leur place est déjà transmise (038, règle 14).
19. Les places suffisent ; seuls les carreaux de l'échange passent par le réseau, une fois, en morceaux (038, règle 11).
20. **Point à régler avec le producteur** : « une visite n'écrit rien » (038, règle 22). La carte d'un invité serait donc perdue en partant. Le fichier de l'hôte sait déjà garder une vie par joueur : c'est là qu'elle doit aller, le jour où les vies des invités y seront écrites.

Le solo d'abord : rien de cette partie n'est dans le premier lot, sauf la forme des données.

## L'image visée

**L'idée** : l'esprit est un autre sens, pas un autre style. Le photoréalisme montre ce que l'œil voit ; cette vue montre ce que le corps **sait**. Elle a le droit d'être dessinée parce que le joueur a quitté ses yeux. Elle n'existe jamais pendant qu'on joue.

**Ce que le joueur voit, du bas vers le haut :**

- **L'esprit.** Un double de sa propre créature se détache et monte. **Il est fait de cellules, et de rien d'autre** : un tissu vivant vu au microscope, quelques dizaines à deux cents cellules inégales, serrées les unes contre les autres, avec leurs membranes fines et un noyau violet sombre. Ce sont celles de ses ancêtres.
  Sa teinte est **l'ambre de la cellule du joueur**, celle qu'il a pilotée au premier âge ([cellule-image.md](../systemes/cellule-image.md)). La lumière vient du dedans, comme une goutte de résine à contre-jour : le milieu du corps est le plus clair et le plus chaud, et **le bord se défait**, sans contour lumineux. Des cellules s'en détachent et restent en arrière. De temps en temps, l'une se divise. Un cordon de cellules en file le relie au corps resté en bas.
- **Le passage.** L'œil traverse une de ces cellules : une membrane passe devant lui, comme la vitre de la plongée. C'est là que le monde change. Une onde part du corps et vide l'image de ses couleurs, du centre vers les bords, pendant que la brume de l'inconnu vient à sa rencontre.
- **Le pays.** Pas une photo en noir et blanc : des valeurs refaites. Les crêtes se suivent en plans de gris de plus en plus clairs, une brume pâle dort dans les vallées, les ombres sont bleues ou brunes, jamais noires. Par-dessus, des traits fins et souples : rives, courbes de niveau, lisières. Peu de traits, bien choisis. Un léger grain de papier, à peine.
- **Les lumières.** Ce qui compte est petit, rond, presque immobile, comme des lampes posées dans un pays endormi. De loin des points ; de près, des formes. Aucune ne clignote.
- **La planète.** Une boule de brume dans une fine membrane pâle : une cellule de plus, où flottent les pays parcourus. L'esprit n'est plus qu'un grain d'ambre au bout de son cordon.

**Le code de couleurs** : la teinte **et** la forme, pour les daltoniens. Moins de 3 % de l'image en couleur vive. Il suit celui de la cellule : l'ambre est au joueur, le rouge-orangé au danger.

| Chose | Teinte | Forme |
|---|---|---|
| Son corps, l'esprit, le repère et la traînée | ambre | cellules, en file pour la traînée |
| Amis | une teinte vive chacun, ni ambre ni rouge-orangé | deux points accolés, et leur nom quand l'œil s'y pose |
| Gîtes, puis huttes | vert tilleul | petit dôme |
| Carcasses | brun-rouge éteint | forme couchée |
| Eau douce | bleu pâle | l'eau elle-même |
| Bêtes perçues | blanc cassé ; rouge-orangé si elle menace | leur silhouette |

**D'où viennent ces choix** : la couleur unique sur du gris et les bords sombres, des visions « focus » ; les lumières petites et nombreuses, les crêtes en plans clairs, l'ombre colorée, des décors de Ghibli ; l'esprit, **de notre phase cellule**. Du géant de *Princesse Mononoké*, on ne garde que l'idée : un corps translucide qu'une vie intérieure traverse. **Pas sa recette** : ni bord cyan, ni cœur transparent, ni poussière de points clairs, ni gros points dorés. Ni bois, ni visage, ni spirales, ni géant qui marche, ni petits êtres blancs, ni signes écrits à l'écran, ni silhouettes au néon à travers les murs.

21. **Pourquoi cela rend la montée fluide.** De haut, le détail d'une photo manquerait : herbe, arbres, matières ne se dessinent pas à 2 km, et l'œil verrait les remplacements. Une forme et un trait n'ont pas de détail qui manque. Un terrain au pas de 24 m suffit, et les arbres peuvent devenir une simple masse grise.
22. **Ce qu'elle coûte.** Les courbes de niveau et les rives se calculent dans le shader du sol, pour presque rien. Les silhouettes demandent une passe plein écran : je m'attends à moins d'une demi-milliseconde en 1080p [avis, aucune mesure]. En haut, le monde du joueur n'est plus dessiné : la vue haute doit coûter **moins** que le jeu. Le risque est entre les deux, quand les deux mondes se dessinent ensemble.
23. **Le raccord se fait entre 150 et 400 m de haut** [P] :
    - Dessous, c'est le vrai monde, déjà vidé de ses couleurs, couvert de la brume de l'inconnu et dessiné en traits par la passe plein écran.
    - Dessus, c'est la planète du satellite, avec sa peau neuve.
    - Entre les deux, un fondu de 0,4 s environ. Il passe parce que les hauteurs et le champ sont les mêmes, et que **le même calcul de gris, de traits et de brume** sert aux deux. Un filet de brume passe devant l'œil à ce moment-là et cache les arbres qui changent.
    - Au-dessus, le monde ouvert arrête de se dessiner, sans cesser de vivre. **Dès qu'une alerte est donnée (bête, faim, soif ou froid, règle 4), il se dessine de nouveau**, caché : le rembobinage le trouve prêt.
    - **Le sol chargé reste celui du corps.** On ne passe donc sous 400 m **qu'au-dessus du corps**. Ailleurs, la vue a un plancher à 400 m, qui se sent comme un coussin. Descendre à moins de 300 m de lui [P] recentre en douceur sur lui, avant le raccord.
24. **La planète est prête avant qu'on la demande.** Elle se prépare pendant le chargement du monde ouvert, avec ses shaders. Si elle n'est pas prête, l'esprit s'arrête au premier palier.
25. **Le montage.** `planet_view.gd` crée son propre `WorldEnvironment` et prend la caméra dès `open()` : posée telle quelle dans le monde ouvert, elle volerait la vue du joueur.
    - Elle vit donc dans **un `SubViewport` à monde séparé** (`own_world_3d`). C'est ce que fait déjà le film d'ouverture (`godot/opening/planet_stage.gd`) : caméra, ciel et lumière y restent enfermés. On reprend ce montage dans un fichier neuf.
    - Son image se pose en plein écran par-dessus celle du jeu, sous les menus ; le fondu est une simple transparence. Il ne se dessine pas tant que l'esprit est bas.
    - **Coût attendu** [calcul, rien de mesuré] : 25 Mo d'images en 1080p, une centaine avec l'anticrénelage 4× du film ; plus les hauteurs et les matières de la planète, non mesurées. Deux rendus pendant le fondu, et pendant une menace.
    - Dans `planet_view.gd`, **un seul agent** (morceau E) ajoute deux options : la peau de l'esprit, et ne pas lancer `WorldMatters`, déjà fait par le monde ouvert. La peau réaliste (globe, ouverture, satellite) ne change pas d'un pixel.
26. L'heure du monde compte : de nuit la vue est plus sombre et plus bleue, avec un plancher de clarté. Nuages et météo ne s'y montrent pas.

## Les temps

Tout est [P], **à caler sur image**. On anime le logarithme de l'altitude, avec départ et arrivée doux. Borne des trajets calmes : **deux e par seconde au plus** (l'altitude fait × 7,4 en une seconde), même au zoom à la main. La montée tient sur **une seule ligne de temps** : altitude, regard, couleurs, traits, brume, lumières, esprit et son en sont tous des fonctions. C'est ce qui permet de la rejouer à l'envers.

| Temps | Durée | Altitude | Ce qui se passe |
|---|---|---|---|
| A. Détachement | 0,5 s | caméra du jeu | le corps se fige, l'esprit se décolle ; un souffle retenu |
| B. Cime | 1,7 s | jusqu'à 60 m | l'œil traverse la membrane et monte tout droit, le regard encore penché ; l'onde vide les couleurs, les traits et la brume apparaissent |
| C. Pays | 2,2 s | jusqu'à 1 500 m | raccord ; les lumières s'allument une à une, des plus proches aux plus lointaines |
| C bis. Bascule | 0,8 s | 1 500 m | **l'altitude ne bouge plus** ; le regard passe à la verticale |
| Arrêt | | 1,5 km | on regarde, on glisse, on pose son repère |
| D. Planète | 2,4 s | jusqu'à 30 km | seulement si le joueur continue ; la terre s'arrondit ; on fait tourner |
| **Retour calme** | **1,6 s**, d'où que l'on soit | | 0,6 s de descente douce ; la brume passe devant l'œil et cache **une coupe** (0,2 s) ; 0,8 s pour finir de 12 m jusqu'au corps, où la couleur revient |
| **Rembobinage** | **0,30 à 0,50 s** | | règle 27 bis |

27. **Le joueur a toujours la main.** Une nouvelle pression, à tout instant, fait redescendre de là où l'on est. Sous 20 m, on revient par le même chemin, sans coupe. Tenir la touche mène d'une traite à la planète. Après cinq montées [P], la montée ordinaire prend le raccourci du retour : détachement, membrane, brume, pays, en 1,6 s. La montée longue reste un réglage.

27 bis. **Le retour forcé est un rembobinage** (Tom) : la liaison avec les esprits est coupée net. Il sert quand le corps est touché, et quand le joueur rentre sous menace.
   - **Les mêmes étapes, en ordre inverse.** La ligne de temps de la montée repart de sa place actuelle vers zéro. Rien n'est fabriqué à part, rien n'est sauté : la planète se referme, le regard se relève, les lumières s'éteignent des plus lointaines aux plus proches, le pays redevient le vrai monde, la brume recule, l'onde rend les couleurs **des bords vers le corps**, la membrane repasse, le double rentre dans le corps.
   - **Si l'on a glissé ou zoomé à la main**, ce trajet ne se rejoue pas : la première image recentre sur le corps, puis on rembobine.
   - **Durée, selon d'où l'on revient :**

| On revient de | Planète | Pays et raccord | Cime, onde, membrane | Double qui rentre | Total |
|---|---|---|---|---|---|
| la planète | 0,10 s | 0,12 s | 0,16 s | 0,12 s | **0,50 s** |
| le pays | | 0,15 s | 0,18 s | 0,12 s | **0,45 s** |
| la cime | | | 0,18 s | 0,12 s | **0,30 s** |

À peine plus long depuis la planète : il y a une étape de plus à lire, mais l'annonce ne laisse pas davantage. **Entre deux paliers**, et aussi pendant le raccourci de 1,6 s ou le retour calme : la place se lit sur la ligne de temps longue, à l'altitude où l'on est, et la durée est celle du palier supérieur le plus proche.
   - **Courbe** : pleine vitesse dès la première image, sans élan. Vitesse tenue. Seul le retour du double s'amortit, sur ses 0,08 dernières secondes, puis arrêt net.
   - **Le raccord** n'a pas le temps d'un fondu : une image de brume, et le vrai monde est là.
   - **À l'arrivée** : un seul battement de cœur, et l'image se serre d'un rien une fois, sans secousse. Son pour `dir-son` : le son de la montée à l'envers, aspiré (« fioup »), coupé par un claquement sec au moment où le double rentre ; puis tout le bruit du monde d'un coup.
   - **La main** : la règle libère le corps au pas même du coup ; l'écran rend les commandes **à l'image où le double est rentré**, soit 0,30 à 0,50 s après le coup. Il reste au moins 1,5 s des 2 s où aucun second coup ne porte. Une direction déjà tenue part aussitôt ; un bouton d'action enfoncé avant l'arrivée ne compte pas.
   - **Mal de mer** : à cette vitesse, **c'est une coupe habillée, pas un mouvement de caméra**. Il dépasse de loin la borne de deux e par seconde, et c'est voulu : l'œil lit un effet, il n'a pas le temps de se sentir tomber [avis, à vérifier avec Tom]. Bords très sombres, aucun flou ajouté. En réglage « fondu », il n'y a pas de rembobinage : les bords se ferment en 0,12 s, coupe, même son, même instant pour la main.

28. **Entre les paliers, on zoome à la main**, de 60 m à 30 km au-dessus du corps, de 400 m à 30 km ailleurs, sans arrêt imposé. **Sous 400 m, on ne glisse pas** : la vue reste sur le corps, on peut seulement tourner autour. Pour partir voir ailleurs, on remonte d'abord.
29. **Confort.** Jamais de roulis. Pendant un trajet, une seule chose bouge : on monte, **puis** on bascule. Le champ reste celui du jeu (58°) : `planet_view.fov` se règle. Le corps reste au centre. Bords assombris pendant les trajets. Réglage « Sortie de l'esprit : voyage / fondu » : en fondu, 0,4 s sans aucun trajet, même image à l'arrivée.
30. **Le son suit l'image** : le monde s'étouffe et s'éloigne, le cœur et le souffle du corps restent ; en haut, presque rien, un air et de rares notes. **L'oreille reste au corps** : aujourd'hui, les voix, les pas et les morsures s'entendent depuis la caméra active (`open_herds.gd`, `open_world_sound.gd`), et l'apparition des bêtes se décide sur ce qu'elle voit. Pendant la sortie, tous lisent la dernière place de la caméra du corps.
31. **Tout est rendu en sortant**, comme pour la plongée : lumière, brume, champ, bêtes cachées, son, même après une mort ou une partie quittée dehors.

## Le repère et la traînée

32. **Un seul repère à la fois**, posé d'une pression au centre de la vue, sur une case révélée ou non. Le poser ailleurs le déplace ; viser le sien l'efface. Il se garde avec la vie. **C'est une règle, dans `core_sim`** : poser et effacer sont des verbes, la place est en millimètres du monde. Poser n'est permis que dehors.
33. **Dans le monde, c'est une traînée, pas une flèche.** Une file de petites cellules d'ambre, à hauteur d'épaule, qui part du corps, suit le sol, s'écarte des troncs et se perd après 30 m [P]. Elles dérivent vers le but, lentement ; en chemin, certaines se divisent et la file se regarnit. Ni nombre, ni distance, ni icône, rien au bord de l'écran.
34. **Elle se demande**, d'une touche à elle (règle 44), et dure 8 s [P]. Elle se montre aussi seule pendant 8 s après un retour calme. Elle s'efface devant un danger.
35. **Première version : tout droit vers le but, posée au sol, qui contourne l'eau profonde et les parois proches.** Elle ne promet pas un chemin. Un vrai tracé existe déjà pour la carte (`walk_from`, `trails`) : second lot, et seulement à travers les cases révélées.
36. Elle reste une matière du monde : éclairée la nuit, presque invisible en plein soleil. C'est voulu ; on lit alors son mouvement.
37. **À 25 m du but** [P], la règle efface le repère et dit « arrivé ». À l'écran, les cellules se rassemblent, montent et se dispersent.
38. Les repères d'aujourd'hui (« Eau », « Gîte », « À manger ») **ne changent pas** dans ce lot ; ils se cachent pendant la sortie. Si la traînée plaît, elle pourra les remplacer : ce serait la fin des flèches au bord de l'écran.

## Les continents et l'exploration

39. **Un continent** = un seul morceau de terre de la carte finie, d'au moins 10 km² (4 341 cases, le seuil de `passages.rs`), lacs et rivières compris, mer et banquise exclues. Les îlots de passage n'en font pas partie. Les continents sont numérotés par taille, puis par leur première case. C'est une fonction pure de la carte : rien à sauvegarder, `PLANET_VERSION` ne bouge pas.
40. **Une contrée** = un morceau d'un continent d'un seul tenant et d'un même biome, comme une forêt ou une savane. Plus petite que 6 carreaux (14 km²) [P], elle rejoint la voisine avec qui elle partage la plus longue limite. Un continent a toujours au moins une contrée.
    **Un carreau n'appartient qu'à une contrée** : celle qui y a le plus de cases de terre ; à égalité, le plus petit numéro. Une contrée à qui il ne revient aucun carreau rejoint sa voisine. Un carreau de moins de 64 cases de terre [P] ne compte pour personne.
41. **Ce qui compte comme exploré** [P] :
    - un **carreau** (1 536 m, 1 024 cases) est parcouru quand **256 de ses cases de terre** sont révélées, ou la moitié s'il en a moins de 512 ;
    - une **contrée** est explorée quand **six de ses carreaux sur dix** sont parcourus, arrondi au-dessus ;
    - un **continent** est exploré quand **toutes ses contrées** le sont.

    Pourquoi 256 [calcul] : on révèle une bande d'environ dix cases de large. Traverser un carreau de part en part en révèle 320 : il compte. Le traverser aux trois quarts suffit, soit 1,2 km. Longer une limite n'en donne que 160 de chaque côté : aucun des deux ne compte.

    On prend à Dofus le principe de petites zones reconnaissables qui comptent chacune, pas l'obligation de tout visiter : sur nos distances, cela demanderait des dizaines d'heures et des cases perdues sur une falaise. Pour un continent de 200 km² : 50 à 60 carreaux, 60 à 90 km, deux heures et demie à quatre heures de course. À compter sur vingt graines avant de figer.
42. **Ce que le joueur en voit** : la terre elle-même. Le sépia d'une contrée explorée devient plus chaud, et sa limite se ferme d'un trait. Un continent exploré garde un liseré clair qui se voit depuis la planète. Aucun pourcentage, aucune liste.
43. **Ce qu'il gagne** : une goutte de la Strate (spec 049), comme les autres exploits : une par première contrée, une par continent. Ce que la goutte contient suit la décision 221 (des pièces, jamais de la puissance) : `dir-jeu` le choisira. Les succès Steam liront les mêmes compteurs le jour venu.

## Manette et clavier

Prises dans le monde ouvert : déplacement et flèches, Maj, Espace, Ctrl, E et clic gauche, V (cri, en réserve), molette (recul de la caméra), Échap ; A, X, Y, B, les deux gâchettes, les deux sticks, Start. Réservées : F, clic droit et RB à la morsure (054) ; **C et croix vers le bas au bestiaire** (035, règle 40, pas encore branché en jeu ; voir plus bas).

44. **Deux gestes, deux touches, aucun double appui :**

| En jeu | Clavier | Manette |
|---|---|---|
| **Sortir** (tenir : d'une traite jusqu'à la planète) | **R** | **Select** |
| **Réveiller la traînée** | **T** | croix vers le haut |

R et T sont libres en jeu (`controls.gd`, `bindings.gd`, `project.godot` et `godot/world` relus), sous l'index, et à la même place en AZERTY et en QWERTY. Elles servent à d'autres gestes dans la Trame et dans le futur bestiaire, qui sont des écrans : aucune gêne. Réassignables comme les autres. Croix vers le haut choisit la deuxième ébauche dans la phase cellule (`choose_2`, `project.godot`) : c'est un autre groupe de `bindings.gd`, donc sans conflit.

**Le bestiaire passe de Select à croix vers le bas** (tranché par le producteur) ; C ne bouge pas. La spec 035 dit encore Select (règle 5, règle 40 et son tableau des touches) : `dir-jeu` la corrige au moment du morceau G.

| Dehors | Clavier, souris | Manette |
|---|---|---|
| Monter, descendre | molette | gâchettes droite et gauche |
| Glisser, tourner la planète | clic gauche tenu, ou touches de déplacement | stick gauche |
| Poser ou effacer le repère | E | X |
| Revenir au-dessus du corps | Espace | A |
| Rentrer | R | Select ou B |
| **Pause** | **Échap** | **Start** |

**La pause dehors** : Échap ouvre la pause, comme partout ailleurs ; il ne fait pas rentrer. Tout s'arrête, la vue haute reste derrière le menu, et l'on reprend où l'on était. Quitter la fenêtre fait pareil.

## Les âges du jeu

Hors du premier lot, une ligne chacun :
- **Cellule** : pas de planète ; l'esprit s'élève au-dessus de la goutte et voit les courants et les odeurs déjà goûtés.
- **Tribu** : les huttes, les sentiers usés par les siens et les terres de chasse s'allument ; la carte devient celle du groupe.
- **Espace** : le même geste ne s'arrête plus à la planète, et monte jusqu'au système, puis aux étoiles visitées.

## Hors périmètre

Ouvrir la carte sans sortir du corps, mini-carte, boussole. Voyage rapide. Notes, dessins ou plusieurs repères. Agir depuis l'esprit, attirer ou effrayer une bête. Montrer la météo. Flair et ouïe (leur spec). Chemin calculé. Noms des contrées et des continents. Partage à plusieurs, sauf la forme des données. Sauver les carcasses. Les âges ci-dessus. Remplacer les repères d'aujourd'hui.

## Fichiers et découpage

Aucun fichier n'est écrit par deux agents **en même temps**.

| Morceau | Direction, agent | Fichiers |
|---|---|---|
| **E0. Banc du pays** | `dir-monde`, `render-dev` | banc isolé, hors du jeu (voir « Le premier pas ») |
| **H0. Banc de l'esprit** | `dir-creatures`, `render-dev` | banc isolé, hors du jeu |
| A. Mémoire du pays : cases, carreaux | `dir-jeu`, `sim-dev` | `core_sim/src/trodden.rs` (neuf), ses tests |
| C. Sortie, retour, perçu et retenu, carcasses trouvées, **repère** (poser, effacer, arriver), cap | `dir-jeu`, `sim-dev`, après A | `core_sim/src/wild.rs`, `wild/spirit.rs` (neuf), `wild/save.rs`, tests |
| D. Pont | `dir-technique`, après A et C | `godot_bridge/src/wild.rs`, `planet_map.rs` |
| E. Peau « formes et traits », brume de l'inconnu, lumières ; **montage** de la planète (règle 25) | `dir-monde`, `render-dev`, après E0 ; `dir-technique` relit | un shader neuf, `godot/world/spirit_planet.gd` (neuf), deux options dans `godot/satellite/planet_view.gd` |
| F. Passe qui vide le vrai monde, **avec la même brume, lue sur les cases révélées** | `dir-monde`, `render-dev`, après E | `godot/landscape/spirit_pass.gd` (neuf) |
| L. Bêtes et carcasses hors liste cachées, au rendu seulement (ni `unseen` ni `placed`) ; oreille et apparition rattachées au corps | `dir-monde`, `godot-dev`, après C et **après D1 de la 054** | `godot/world/open_herds.gd` |
| G. Déroulement : touches, caméra, ligne de temps, rembobinage, traînée, confort | `dir-jeu`, `godot-dev`, après D, E, F, H et L | `godot/world/open_spirit.gd`, `open_wisp.gd` (neufs), `open_camera.gd`, `open_save.gd`, `open_mark.gd`, `shore/controls.gd`, `ui/bindings.gd`, `ui/comfort_menu.gd` |
| H. L'esprit : double en cellules, cordon ; corps absent, tête basse | `dir-creatures`, `render-dev`, après H0 | `godot/creature/` (shader et script neufs) |
| I. Sons ; oreille au corps | `dir-son` | `godot/audio/` : détachement, montée, silence d'en haut, cœur, rembobinage et son claquement ; `open_world_sound.gd` |
| B. Continents et contrées (second lot) | `dir-jeu`, `sim-dev` | `core_sim/src/planet/lands.rs` (neuf), un exemple qui compte sur vingt graines ; pont par `dir-technique` |
| J. Récompenses (second lot) | `dir-jeu`, après B et G | `world/open_strate.gd`, `game/progress/catalog.gd`, `finds.gd` |
| K. Mesure et ronde | `dir-technique` | bancs |

`godot/satellite/` n'est nommé dans aucun périmètre de la charte : le producteur dit à qui il revient avant le morceau E. `open_world.gd` ne se touche que par un correctif remis à `dir-technique`. `wild.rs`, `controls.gd`, `bindings.gd` et `open_herds.gd` sont aussi dans la spec 054 : **après elle**.

**Ordre, premier lot** : E0 et H0, et rien d'autre tant que Tom n'a pas vu les images. Puis A, E et H de front. Puis C et F. Puis D et L. Puis G et I. Puis K.
**Second lot** : B, puis J ; flair, tracé, amis.

**Premier lot jouable** : en solo, avec terrain, corps, gîtes, bêtes perçues, repère et traînée simple. Les **carcasses** y sont si le morceau D1 de la 054 est entré ; sinon elles attendent, sans retenir le lot.

## Preuves de fin

- **Règles, sans fenêtre** (`cargo test -p core_sim`) : mêmes pas, mêmes cases, au bit près ; couture est-ouest et pôles ; 240 m pile et un millimètre de plus ; sauvée puis relue à l'identique ; fichier abîmé, tronqué ou trop gros refusé sans planter ; planète changée, mémoire vide ; sauvegarde d'avant, mémoire vide et vie entière.
- **Sortie** : chaque refus de la règle 2, **dont manger, boire et dormir** ; un coup pendant la sortie la ferme au même pas ; faim identique dedans et dehors ; deux vies dans le même pays, l'une dehors, l'autre non.
- **Repère** : posé, déplacé, effacé, gardé puis relu ; refusé depuis le corps ; 25 m pile et un millimètre de plus ; « arrivé » dit une seule fois ; à travers la couture est-ouest.
- **Savoir** : aucune bête hors du champ, derrière un relief ou trop loin dans la liste rendue ; le champ tourne avec le cap ; carcasse effacée par la règle, marque effacée ; partie relue, aucune marque de carcasse.
- **Prévenu à temps** : à chaque palier, une bête annonce son attaque ; la touche pressée une seconde plus tard ramène dans le corps, commandes rendues, **au moins 0,1 s avant la fin de l'annonce de 1,6 s**. Même essai d'alerte avec la faim, la soif et le froid, sans aucune bête, depuis la planète : alerte avant la première blessure, vrai monde prêt quand on rentre ou quand elle tombe.
- **Rembobinage** : les étapes passées, notées une à une, sont celles de la montée en ordre inverse, aucune ne manque ; durée de chaque palier tenue à une image près ; après avoir glissé à 5 km ; coup au milieu de la montée, du raccourci et du retour calme ; le vrai monde se dessine dès l'image du raccord ; commandes muettes avant l'arrivée, rendues à l'image dite.
- **Bête dans le dos** : présente dans le monde, absente de la liste, **absente de l'image à 60 m** ; elle menace alors, cachée, et **l'alerte arrive au même pas** ; elle est de nouveau visible au retour.
- **Écran, sans fenêtre** : chaque palier, renoncement au milieu de chacun, mort et partie quittée dehors ; **pause dehors par Échap et par Start, puis reprise au même endroit** ; loin du corps, plancher à 400 m ; sous 400 m, glisser ne bouge pas la vue ; tout est rendu en sortant ; R, T, Select et croix ne se confondent jamais ; `SPIRIT: PASS`.
- **Continents** (second lot) : vingt graines ; toute terre de 10 km² a un numéro ; tout carreau compté a une contrée et une seule ; chaque contrée peut atteindre son seuil **à pied**, par des cases que `walk_from` rejoint ; longer une limite ne valide rien ; durée estimée écrite dans cette spec.
- **Images**, en « élevé », dans le monde ouvert : bas et haut du raccord au même endroit, **avec le bord de l'inconnu dans les deux** ; pays de jour et de nuit ; planète peu et bien explorée ; traînée en forêt, en plaine à midi, la nuit. Au `juge`, contre « L'image visée ». **L'esprit est jugé à part**, avec une question de plus : reconnaît-on le film ? Si oui, on refait. Un film de la montée, du retour calme et du rembobinage pour Tom : **les temps ne se jugent qu'en mouvement**.
- **Sans couleur** : les marques se distinguent encore sur une image en noir et blanc.
- **Coût**, à la fin et machine seule : 60 images par seconde tenues au pays et sur la planète ; aucune image plus longue de 8 ms que d'habitude au départ, au raccord et au retour ; mémoire vidéo avec les deux mondes.
- **Temps passé dehors** : compté à l'écran et écrit au journal. Alerte [P] si la part dépasse 10 % du temps de jeu, ou si la sortie médiane dépasse 45 s.
- `vivre-dans-le-monde.md`, `satellite.md` et une page `docs/systemes/vue-de-l-esprit.md` à jour.

## Risques

1. **Le raccord.** Deux mondes différents : arbres vrais en bas, simple teinte en haut. C'est là que la magie peut casser. E0 le montre en premier.
2. **Un à-coup déjà connu.** `satellite.md` note deux ou trois images de 90 à 110 ms à l'arrivée de la planète, non résolues, sur une machine chargée. L'essai en veut 8. Premier suspect, pas prouvé : des lectures sur le fil principal. Les faire pendant le chargement du monde ouvert peut suffire ; sinon c'est un chantier avant G.
3. **Mal de mer et lassitude.** Cinq secondes de montée, c'est long la centième fois. D'où le renoncement, le raccourci après cinq montées et le réglage « fondu ».
4. **Deux mondes en mémoire vidéo.** Jamais essayé ni mesuré. Repli : décharger les matières réalistes de la planète, inutiles ici.
5. **La vue trop utile.** Au gîte elle est sans danger ni limite : on peut y passer sa partie. Le compteur ci-dessus le dira. Repli : l'esprit s'épuise et rentre seul.
6. **Le rembobinage illisible.** En 0,45 s, on peut ne voir qu'un éclair. À juger en mouvement ; on allonge d'abord l'étape du double qui rentre, jamais au-delà de ce que permet l'annonce.
7. **La traînée qui ment.** Droite vers le but, elle peut mener à une paroi.

## Le premier pas, le jour où le code sera permis

**E0 : trois images fixes, au même endroit, et rien d'autre.** Une côte avec des collines et de la forêt, en fin de journée, dans un pays où 2 km seulement ont été « parcourus » (une tache dessinée à la main). **Le corps est au bord de cette tache** : d'un côté le pays connu, de l'autre l'inconnu dès 240 m :

1. à 60 m, le vrai monde vidé de ses couleurs, avec ses traits **et le bord de l'inconnu : du côté inconnu, la brume commence à 240 m et couvre l'horizon** ;
2. à 1 500 m, le pays : plans de gris, brume dans les vallées, rives et courbes de niveau, bord de l'inconnu, cinq lumières ;
3. à 30 km, la boule de brume et sa membrane pâle.

Ni touche, ni règle, ni caméra qui bouge, ni esprit. L'outil satellite sait déjà prendre les images 2 et 3 à un endroit donné : il ne manque que la peau. L'image 1 est une passe sur une prise du monde ouvert.

**Qui** : un `render-dev` de `dir-monde`. Deux itérations au plus. Tom et le `juge` les regardent à côté de [mononoke024](https://www.ghibli.jp/gallery/mononoke024.jpg) et [046](https://www.ghibli.jp/gallery/mononoke046.jpg), pour l'ambiance et non pour la ressemblance. **Si l'image 2 n'est pas belle seule, on s'arrête là** : aucune transition ne la sauvera. Si elle l'est, l'essai suivant est un film de la montée et du rembobinage entre les trois, pour caler les temps.

**H0 : l'esprit, à part**, puisque E0 ne le montre pas. Deux créatures de formes très différentes, leur double en cellules à 3 m de l'œil, de jour et de nuit. Un `render-dev` de `dir-creatures`, deux itérations au plus. Trois questions au `juge` : reconnaît-on la créature ? voit-on des cellules vivantes ? **reconnaît-on [le film](https://www.ghibli.jp/gallery/mononoke025.jpg) ?** La troisième doit recevoir un non. **À surveiller** : les cellules qui se détachent du bord ne doivent pas redevenir une poussière de points clairs, même vues de loin. Peu nombreuses, grosses, avec leur membrane ; trop petites pour qu'on la voie, elles s'effacent.

## Ce qui ferait réviser cette spec

Le raccord reste visible après E0 ; l'esprit rappelle encore le film après H0 ; les deux mondes ne tiennent pas ensemble en mémoire vidéo ; Tom se sent malade ou s'ennuie pendant la montée, ou ne lit pas le rembobinage ; les continents comptés sur vingt graines sont trop grands ou trop petits pour les seuils de la règle 41.
