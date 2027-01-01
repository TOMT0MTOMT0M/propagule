# 055. La vue de l'esprit : une carte qui est un autre sens

État : **proposée** (1/01/2027), sur la décision 341 de Tom. Rien d'écrit en code, **rien à coder avant la fin de la clôture** (décision 337). Recherche, sources et références visuelles : [vue-de-l-esprit.md](../idees/vue-de-l-esprit.md). **[P]** : chiffre provisoire, à régler en jouant ou sur image. Trois relecteurs pour les règles et la sauvegarde (charte, règle 9).

## But

Savoir où l'on est, où sont les siens, où l'on est déjà passé, sans poser d'interface sur l'image. Sur une touche, l'esprit sort du corps et monte. Le monde perd ses couleurs et sa matière ; il reste ses formes, et quelques lumières pour ce qui compte. On redescend avec une direction en tête, et une traînée à suivre.

Jalon : phase créature, dans le monde ouvert. S'appuie sur la carte de la planète ([carte-du-monde.md](../systemes/carte-du-monde.md)), sur la planète du satellite ([satellite.md](../technique/satellite.md)) et sur les parties entre amis ([spec 038](038-parties-entre-amis.md)).

## Ce qui est aujourd'hui

- **La vue de haut existe** : `godot/satellite/planet_view.gd` va de 90 km à 3 m sans coupure et déroule la sphère entre 6 et 2 km. Le globe et l'ouverture s'en servent. Ses couleurs sont réalistes, et elle montre toute la planète.
- **Rien ne retient où le joueur est passé.** Seule sa dernière place est gardée.
- **Aucun continent n'est numéroté dans la carte finie.** `passages.rs` groupe les terres de plus de 10 km², pendant le calcul seulement.
- **Les sens mesurés sur un corps** (`creature_core/src/senses.rs`) : champ de vue, recouvrement, hauteur de l'œil, portée de nuit. **Ni flair ni ouïe** : la cellule peut offrir `Gift::Smell` ou `Gift::Hearing` (`core_sim/src/trame.rs`), mais aucune règle ne les lit.
- **Les bêtes** n'existent que près du joueur (elles s'endorment à 170 m). Seize carcasses au plus, et celles d'hier s'effacent à l'aube si l'on en est loin (`hunt.rs`, `dawn`).

## Règles : le corps pendant la sortie

1. **Le monde ne s'arrête pas et le corps reste vulnérable.** D'accord avec le producteur : c'est le prix de la carte, et à plusieurs on ne peut pas faire autrement. Une condition pour que ce soit juste : **on est prévenu avant d'être touché** (règle 4).
2. **Sortir est un verbe envoyé à la règle**, comme manger. La règle accepte ou refuse, et tient l'état « esprit dehors » dans `Wild`. Refusé si le corps est en l'air, en vol, à la nage, sous l'eau, mort, sonné par un coup, ou si une bête le charge ou le chasse. Un refus se voit : la peau s'éclaire un instant, puis rien.
3. **Dehors, le corps est immobile** : aucun déplacement, aucune action ; il fait le bruit d'un corps à l'arrêt. Faim, soif, froid et heure continuent à l'allure normale.
4. **Une menace prévient, un coup ramène.**
   - Dès qu'une bête menace (`threatened`, déjà dit à la règle) : cœur qui bat, bords de l'image qui se teintent, le fil qui relie l'esprit au corps qui vibre. Ni flèche ni place de la bête. On peut rentrer aussitôt.
   - Un coup, une chute, la mort : la règle ferme la sortie d'elle-même et le dit (`Called { why }`). L'écran rentre d'un coup.
   - Les 2 s où aucun second coup ne porte (`STAGGER`, déjà là) laissent le temps de se reprendre.
5. **Au gîte, c'est sans danger** : les règles du gîte protègent déjà le corps. Lire sa carte chez soi est le bon réflexe, et donne une valeur de plus au gîte.
6. **Rien ne se sauve de la sortie.** Une partie relue reprend dans le corps. Une sauvegarde peut se faire dehors.

Ce que cela demande au serveur : un verbe, un état, un événement, aucune règle neuve pour les bêtes. À plusieurs, un signe de plus dans le message de place (règle 14 de la 038), pour que les amis voient un corps absent, tête basse. Ce signe change `PROTOCOL_VERSION` : c'est au producteur.

## Règles : ce qu'on retient du pays

7. **Le monde existe déjà ; il n'est pas révélé.** La planète naît entière de sa graine. « Ça se génère en se baladant » devient : une case se révèle quand le corps passe près d'elle.
8. **Une case = 48 m**, la grille du monde (1 344 × 672). Se révèlent les cases dont le centre est à 240 m [P] au plus du corps, soit environ 80. La relève se fait quand le corps change de case, en entiers, dans `core_sim`. Voler révèle de la même façon. Un voyage du menu de debug ne révèle que l'arrivée, jamais le trajet.
9. **Poids** [calcul]. Un bit par case, par **carreaux** de 32 × 32 cases (1 536 m), 128 octets chacun, écrits seulement s'ils sont touchés : 113 Ko en mémoire pour la planète entière, 10 à 25 Ko dans la sauvegarde d'une vie ordinaire, 155 Ko au pire une fois écrits en base64.
10. **La mémoire est à la vie, pas au monde** : une clé neuve dans `lives`, donc une par joueur. Elle s'efface avec la place quand la planète change. Une sauvegarde d'avant n'en a pas : elle commence vide, sans monter la version.
11. **Les lieux connus** se retiennent à part : gîtes où l'on a dormi, lieu de naissance, repère. Trente-deux au plus.

## Règles : ce que l'esprit voit

**L'esprit ne sait que ce que le corps sait.** C'est la règle qui évite la vision qui sait tout.

12. **Le terrain** : seulement les cases révélées. **Ailleurs, rien n'est dit** : ni côte, ni montagne, ni climat. La vue montre une brume pâle et calme, sans relief, comme une page pas encore écrite. Sur la planète entière, une boule lisse de brume où flotte ce qu'on a parcouru. Le bord est doux, sur une à deux cases.
    Limite assumée : le film d'ouverture et le globe « Où naître ? » montrent la planète entière avant la partie. L'espèce, elle, n'a rien vu.
13. **Trois façons de savoir**, et l'image les distingue :

| Ce qu'on sait | Quoi | Comment ça se voit |
|---|---|---|
| **Perçu**, là, maintenant | bêtes, carcasses, plantes mûres proches | gris froid, lumière vive |
| **Retenu** | terrain, eau, gîtes, carcasses déjà trouvées | sépia, lumière calme |
| **Inconnu** | tout le reste | brume |

    Le gris et le sépia de Tom prennent ainsi un sens : le gris est le présent, le sépia le souvenir.
14. **Une bête ne se voit que perçue**, et disparaît dès qu'on la perd. Une carcasse trouvée reste marquée tant qu'elle existe dans la règle : ni plus longtemps, ni devinée.
15. **Les sens de l'espèce décident de la portée.** La piste du producteur tient, et c'est la meilleure idée du lot : la carte d'un fouineur n'est pas celle d'un guetteur. Mais **la moitié seulement est lisible aujourd'hui** :
    - **La vue : tout est là.** Portée de base 50 m de jour [P, le chiffre de la rive], réduite la nuit par `night_pm`, seulement dans `field_deg` autour du cap du corps, et pas derrière un relief. Le premier lot s'en tient à cela.
    - **Le flair : à créer, second lot.** Une mesure entière dans `creature_core/src/senses.rs` : volume du museau devant l'œil (longueur × largeur), car c'est là que tiennent les muqueuses ; `Gift::Smell` l'augmente. Il ne sert d'abord qu'aux **carcasses** : 120 m pour un nez ordinaire, la distance à laquelle les bêtes y viennent déjà (spec 054, règle 12), 60 à 360 m selon le museau [P]. Le vent de la carte du ciel pourrait ensuite l'étirer.
    - **L'ouïe : plus tard**, sur le même modèle, pour les bêtes qui courent.
    - Une carcasse flairée mais pas vue est une lueur large et floue, pas un point : on sait que c'est par là.
    - **Le flair doit exister hors de l'esprit aussi**, sinon il faudrait ouvrir la carte pour sentir. À prévoir dans sa spec.
16. **La règle donne la liste ; l'écran ne trie rien.** Une seule fonction de `core_sim` rend ce qui est perçu et retenu. Godot n'a jamais la place d'une bête que l'espèce ignore.

## Règles : à plusieurs

17. **Recommandation : une carte à chacun, qui s'échange quand on est ensemble.** À moins de 12 m [P] pendant 3 s, deux amis voient leurs cartes se fondre, et un filet de lumière passe entre eux. Se retrouver vaut quelque chose, et aucun écran de partage n'est nécessaire. Tout partager d'office serait plus simple, mais on n'aurait plus de raison d'explorer chacun de son côté, puis de revenir.
18. **On voit toujours ses amis**, où qu'ils soient, même dans la brume : c'est la demande première de Tom. Chacun est une lumière à sa couleur ; dans l'inconnu, elle flotte sans montrer la terre dessous. Leur place est déjà transmise (038, règle 14).
19. Les places suffisent ; seuls les carreaux de l'échange passent par le réseau, une fois, en morceaux (038, règle 11).
20. **Point à régler avec le producteur** : « une visite n'écrit rien » (038, règle 22). La carte d'un invité serait donc perdue en partant. Le fichier de l'hôte sait déjà garder une vie par joueur : c'est là qu'elle doit aller, le jour où les vies des invités y seront écrites.

Le solo d'abord : rien de cette partie n'est dans le premier lot, sauf la forme des données.

## L'image visée

**L'idée** : l'esprit est un autre sens, pas un autre style. Le photoréalisme montre ce que l'œil voit ; cette vue montre ce que le corps **sait**. Elle a le droit d'être dessinée parce que le joueur a quitté ses yeux. Elle n'existe jamais pendant qu'on joue.

**Ce que le joueur voit, du bas vers le haut :**

- **L'esprit.** Un double de sa propre créature se détache et monte. Il est translucide : bord cyan presque blanc, cœur si transparent qu'on voit le pays à travers. Dans son volume dérivent des centaines de points clairs, serrés vers les bords, quelques-uns plus gros et un peu dorés. De près, ce sont des **cellules**, rondes, avec un noyau : celles de ses ancêtres. La forme bouge peu ; l'intérieur coule. Un fil de la même matière le relie au corps resté en bas.
- **Le passage.** L'œil du joueur traverse ce bord clair. C'est là que le monde change : une onde part du corps et vide l'image de ses couleurs, du centre vers les bords.
- **Le pays.** Pas une photo en noir et blanc : des valeurs refaites. Les crêtes se suivent en plans de gris de plus en plus clairs, une brume pâle dort dans les vallées, les ombres sont bleues ou brunes, jamais noires. Par-dessus, des traits fins et souples : rives, courbes de niveau, lisières. Peu de traits, bien choisis. Un léger grain de papier, à peine.
- **Les lumières.** Ce qui compte est petit, rond, presque immobile, comme des lampes posées dans un pays endormi. De loin une poussière claire ; de près, des formes. Aucune ne clignote.
- **La planète.** Une boule de brume au bord lumineux, comme une cellule, où flottent les pays parcourus. L'esprit n'est plus qu'un point au bout de son fil.

**Le code de couleurs** : la teinte **et** la forme, pour les daltoniens. Moins de 3 % de l'image en couleur vive.

| Chose | Teinte | Forme |
|---|---|---|
| Son corps | blanc | point au pied du fil |
| Amis | une teinte vive chacun | deux points accolés, et leur nom quand l'œil s'y pose |
| Gîtes, puis huttes | ambre | petit dôme |
| Carcasses | rouille sombre | forme couchée |
| Eau douce | bleu pâle | l'eau elle-même |
| Bêtes perçues | ocre pâle ; orange si elle menace | leur silhouette |
| Repère et traînée | cyan de l'esprit | filet de points |

**D'où viennent ces choix** : la couleur unique sur du gris, des visions « focus » ; le bord clair, le cœur transparent et les points qui coulent, du géant de *Princesse Mononoké* ; les lumières petites et nombreuses, les crêtes en plans clairs, l'ombre colorée, des décors du studio. **Ce qu'on ne fera pas** : bois, visage ou spirales de l'esprit du film, géant qui marche, petits êtres blancs, signes écrits à l'écran, silhouettes au néon à travers les murs.

21. **Pourquoi cela rend la montée fluide.** De haut, le détail d'une photo manquerait : herbe, arbres, matières ne se dessinent pas à 2 km, et l'œil verrait les remplacements. Une forme et un trait n'ont pas de détail qui manque. Un terrain au pas de 24 m suffit, et les arbres peuvent devenir une simple masse grise.
22. **Ce qu'elle coûte.** Les courbes de niveau et les rives se calculent dans le shader du sol, pour presque rien. Les silhouettes demandent une passe plein écran : je m'attends à moins d'une demi-milliseconde en 1080p [avis, aucune mesure]. En haut, le monde du joueur n'est plus dessiné : la vue haute doit coûter **moins** que le jeu. Le risque est entre les deux, quand les deux mondes sont là ensemble.
23. **Le raccord se fait entre 150 et 400 m de haut** [P], en deux temps :
    - Dessous, c'est le vrai monde, déjà vidé de ses couleurs et déjà dessiné en traits par la passe plein écran.
    - Dessus, c'est la planète du satellite, avec sa peau neuve.
    - Entre les deux, un fondu de 0,4 s environ. Il passe parce que les hauteurs sont les mêmes et que **le même calcul de gris et de traits** sert aux deux. Un filet de brume passe devant l'œil à ce moment-là et cache les arbres qui changent.
    - Au-dessus, le monde ouvert arrête de se dessiner, sans cesser de vivre ; le sol chargé reste celui du corps.
24. **La planète est prête avant qu'on la demande.** Elle se prépare pendant le chargement du monde ouvert, avec ses shaders : la première sortie ne fige pas l'image. Si elle n'est pas prête, l'esprit s'arrête au premier palier.
25. La planète garde `planet_view.gd` : on lui ajoute une peau, on n'en écrit pas une seconde. Sa peau réaliste (globe, ouverture, satellite) ne change pas d'un pixel.
26. L'heure du monde compte : de nuit la vue est plus sombre et plus bleue, avec un plancher de clarté. Nuages et météo ne s'y montrent pas.

## Les temps

Tout est [P], **à caler sur image**. On anime le logarithme de l'altitude, avec départ et arrivée doux.

| Temps | Durée | Altitude | Ce qui se passe |
|---|---|---|---|
| A. Détachement | 0,5 s | caméra du jeu | le corps se fige, l'esprit se décolle ; un souffle retenu ; la couleur commence à partir |
| B. Cime | 1,4 s | jusqu'à 60 m | l'œil traverse l'esprit et monte tout droit, le regard encore penché ; les traits apparaissent |
| C. Pays | 2,2 s | jusqu'à 1 500 m | raccord ; le regard bascule vers la verticale **dans la seconde moitié** ; les lumières s'allument une à une, des plus proches aux plus lointaines |
| Arrêt | | 1,5 km | on regarde, on glisse, on pose son repère |
| D. Planète | 2,4 s | jusqu'à 30 km | seulement si le joueur continue ; la terre s'arrondit ; on fait tourner |
| Retour voulu | 1,6 s du pays, 2,4 s de la planète | | le fil ramène l'œil ; la couleur revient **du corps vers les bords**, dans la dernière demi-seconde |
| **Retour forcé** | **0,45 s** | | pas de trajet : l'image se referme sur le fil en 0,12 s, coupe, et se rouvre dans le corps en 0,33 s |

27. **Le joueur a toujours la main.** Une nouvelle pression, à tout instant, fait redescendre de là où l'on est, sans à-coup. Tenir la touche mène d'une traite à la planète. Une fois la montée vue dix fois [P], elle prend un tiers de temps en moins.
28. **Entre les paliers, on zoome à la main**, de 60 m à 30 km, sans arrêt imposé.
29. **Confort.** Jamais de roulis. Une seule chose bouge à la fois. Le corps reste au centre pendant la montée. Bords assombris pendant les trajets. Le champ passe de 58 à 45° en douceur. Réglage « Sortie de l'esprit : voyage / fondu » : en fondu, 0,4 s sans aucun trajet, même image à l'arrivée.
30. **Le son suit l'image** : le monde s'étouffe et s'éloigne, le cœur et le souffle du corps restent ; en haut, presque rien, un air et de rares notes. Au retour forcé, tout revient d'un coup.
31. **Tout est rendu en sortant**, comme pour la plongée : lumière, brume, champ, flou, son, même après une mort ou une partie quittée dehors.

## Le repère et la traînée

32. **Un seul repère à la fois**, posé d'une pression au centre de la vue, sur une case révélée ou non. Le poser ailleurs le déplace ; viser le sien l'efface. Il se garde avec la vie.
33. **Dans le monde, c'est une traînée, pas une flèche.** Un filet de ces mêmes points clairs, à hauteur d'épaule, qui part du corps, suit le sol, s'écarte des troncs et se perd après 30 m [P]. Elle dérive vers le but, lentement, comme du pollen dans un rai de lumière. Ni nombre, ni distance, ni icône, rien au bord de l'écran.
34. **Elle se demande.** Une pression brève de la touche la réveille pour 8 s [P], puis elle s'éteint. Elle se montre aussi seule pendant 8 s après un retour. Elle s'efface devant un danger.
35. **Première version : tout droit vers le but, posée au sol, qui contourne l'eau profonde et les parois proches.** Elle ne promet pas un chemin. Un vrai tracé existe déjà pour la carte (`walk_from`, `trails`) : second lot, et seulement à travers les cases révélées.
36. Elle reste une matière du monde : éclairée la nuit, presque invisible en plein soleil. C'est voulu ; on lit alors son mouvement.
37. **À 25 m du but** [P], les points se rassemblent, montent et se dispersent. Le repère est effacé.
38. Les repères d'aujourd'hui (« Eau », « Gîte », « À manger ») **ne changent pas** dans ce lot. Si la traînée plaît, elle pourra les remplacer : ce serait la fin des flèches au bord de l'écran.

## Les continents et l'exploration

39. **Un continent** = un seul morceau de terre de la carte finie, d'au moins 10 km² (4 341 cases, le seuil de `passages.rs`), lacs et rivières compris, mer et banquise exclues. Les îlots de passage n'en font pas partie. Les continents sont numérotés par taille, puis par leur première case. C'est une fonction pure de la carte : rien à sauvegarder, `PLANET_VERSION` ne bouge pas.
40. **Une contrée** = un morceau d'un continent d'un seul tenant et d'un même biome, comme une forêt ou une savane. Plus petite que 6 carreaux (14 km²) [P], elle rejoint la voisine avec qui elle partage la plus longue limite. Un continent a toujours au moins une contrée.
41. **Ce qui compte comme exploré** [P] :
    - un **carreau** (1 536 m) est parcouru quand 128 de ses cases de terre sont révélées, ou la moitié s'il en a moins de 256 : c'est à peu près le traverser ;
    - une **contrée** est explorée quand **six carreaux sur dix** sont parcourus ;
    - un **continent** est exploré quand **toutes ses contrées** le sont.

    On prend à Dofus le principe de petites zones reconnaissables qui comptent chacune, pas l'obligation de tout visiter : sur nos distances, cela demanderait des dizaines d'heures et des cases perdues sur une falaise. Calcul pour un continent de 200 km² : une soixantaine de carreaux, 90 km, quatre heures de course au moins. À compter sur vingt graines avant de figer.
42. **Ce que le joueur en voit** : la terre elle-même. Le sépia d'une contrée explorée devient plus chaud, et sa limite se ferme d'un trait. Un continent exploré garde un liseré clair qui se voit depuis la planète. Aucun pourcentage, aucune liste.
43. **Ce qu'il gagne** : une goutte de la Strate (spec 049), comme les autres exploits : une par première contrée, une par continent. Ce que la goutte contient suit la décision 221 (des pièces, jamais de la puissance) : `dir-jeu` le choisira. Les succès Steam liront les mêmes compteurs le jour venu.

## Manette et clavier

Prises dans le monde ouvert : déplacement et flèches, Maj, Espace, Ctrl, E et clic gauche, V (cri, en réserve), molette (recul de la caméra), Échap ; A, X, Y, B, les deux gâchettes, les deux sticks, Start. Réservées à la morsure : F, clic droit, RB.

44. **Recommandation : Tab au clavier, Select à la manette.** Tab est libre en jeu, grande, sous l'auriculaire, et la même en AZERTY et en QWERTY ; M change de place d'un clavier à l'autre. Select est libre en jeu. Réassignable comme les autres ; Tab sert aussi à passer d'un bouton à l'autre dans les menus : la sortie ne s'écoute que dans le monde.

| Dehors | Clavier, souris | Manette |
|---|---|---|
| Monter, descendre | molette | gâchettes droite et gauche |
| Glisser, tourner la planète | clic gauche tenu, ou touches de déplacement | stick gauche |
| Poser ou effacer le repère | E | X |
| Revenir au-dessus du corps | Espace | A |
| Rentrer | Tab ou Échap | Select ou B |

Pression longue en bas : d'une traite jusqu'à la planète. Pression brève : sortir. **La traînée (règle 34) prend alors un double appui.** À essayer : si c'est confus, la traînée va sur L3 et la touche C.

## Les âges du jeu

Hors du premier lot, une ligne chacun :
- **Cellule** : pas de planète ; l'esprit s'élève au-dessus de la goutte et voit les courants et les odeurs déjà goûtés.
- **Tribu** : les huttes, les sentiers usés par les siens et les terres de chasse s'allument ; la carte devient celle du groupe.
- **Espace** : le même geste ne s'arrête plus à la planète, et monte jusqu'au système, puis aux étoiles visitées.

## Hors périmètre

Ouvrir la carte sans sortir du corps, mini-carte, boussole. Voyage rapide. Notes, dessins ou plusieurs repères. Agir depuis l'esprit, attirer ou effrayer une bête. Montrer la météo. Flair et ouïe (leur spec). Chemin calculé. Noms des contrées et des continents. Partage à plusieurs, sauf la forme des données. Les âges ci-dessus. Remplacer les repères d'aujourd'hui.

## Fichiers et découpage

Aucun fichier n'est écrit par deux agents.

| Morceau | Direction, agent | Fichiers |
|---|---|---|
| **E0. Banc d'image** | `dir-monde`, `render-dev` | banc isolé, hors du jeu (voir « Le premier pas ») |
| A. Mémoire du pays : cases, carreaux, sauvegarde | `dir-jeu`, `sim-dev` | `core_sim/src/trodden.rs` (neuf), ses tests |
| B. Continents et contrées | `dir-jeu`, `sim-dev` | `core_sim/src/planet/lands.rs` (neuf), un exemple qui compte sur vingt graines |
| C. Sortie, retour, ce qui est perçu et retenu | `dir-jeu`, `sim-dev`, après A | `core_sim/src/wild.rs`, `wild/spirit.rs` (neuf), tests |
| D. Pont | `dir-technique`, après A, B et C | `godot_bridge/src/wild.rs`, `planet_map.rs` ; préparation de la planète au chargement |
| E. Peau « formes et traits » de la planète, brume de l'inconnu, lumières | `dir-monde`, `render-dev`, après E0 ; `dir-technique` relit | un shader neuf et une option de peau dans `godot/satellite/planet_view.gd` |
| F. Passe qui vide le vrai monde, et raccord | `dir-monde`, `render-dev` | `godot/landscape/spirit_pass.gd` (neuf) |
| G. Déroulement : touche, caméra, paliers, repère, traînée, confort | `dir-jeu`, `godot-dev`, après C, D, E et F | `godot/world/open_spirit.gd`, `open_wisp.gd` (neufs), `open_camera.gd`, `open_save.gd`, `shore/controls.gd`, `ui/bindings.gd`, `ui/comfort_menu.gd` |
| H. L'esprit : double du corps, cellules qui coulent, fil ; corps absent, tête basse | `dir-creatures`, `render-dev` | `godot/creature/` (shader et script neufs) |
| I. Sons | `dir-son` | `godot/audio/` : détachement, montée, silence d'en haut, cœur, retour forcé |
| J. Récompenses | `dir-jeu`, après B et G | `world/open_strate.gd`, `game/progress/catalog.gd`, `finds.gd` |
| K. Mesure et ronde | `dir-technique` | bancs |

`godot/satellite/` n'est nommé dans aucun périmètre de la charte : le producteur dit à qui il revient avant le morceau E. `open_world.gd` ne se touche que par un correctif remis à `dir-technique`. `wild.rs`, `controls.gd` et `bindings.gd` sont aussi dans la spec 054 : **après elle**.

**Ordre** : E0, et rien d'autre tant que Tom n'a pas vu l'image. Puis A et B de front. Puis C, E, F, H. Puis D. Puis G, I. Puis J, K.

**Premier lot jouable** : A, C (vue seulement), D, E, F, G, H et I, en solo, avec terrain, corps, gîtes, carcasses et bêtes perçues, repère et traînée simple. **Second lot** : continents et récompenses (B, J), flair, tracé, amis.

## Preuves de fin

- **Règles, sans fenêtre** (`cargo test -p core_sim`) : mêmes pas, mêmes cases, au bit près ; couture est-ouest et pôles ; 240 m pile et un millimètre de plus ; sauvée puis relue à l'identique ; fichier abîmé, tronqué ou trop gros refusé sans planter ; planète changée, mémoire vide ; sauvegarde d'avant, mémoire vide et vie entière.
- **Sortie** : chaque refus de la règle 2 ; un coup pendant la sortie la ferme au même pas ; faim identique dedans et dehors ; deux vies dans le même pays, l'une dehors, l'autre non.
- **Savoir** : aucune bête hors du champ, derrière un relief ou trop loin dans la liste rendue ; carcasse effacée par la règle, marque effacée.
- **Continents** : vingt graines ; toute terre de 10 km² a un numéro ; chaque contrée peut atteindre son seuil **à pied**, par des cases que `walk_from` rejoint ; durée estimée écrite dans cette spec.
- **Écran, sans fenêtre** : chaque palier, renoncement au milieu de chacun, retour forcé à chaque palier, mort, partie quittée et pause dehors ; tout est rendu en sortant ; touches et manette ; `SPIRIT: PASS`.
- **Images**, en « élevé », dans le monde ouvert : bas du raccord et haut du raccord au même endroit ; pays de jour et de nuit ; planète peu et bien explorée ; traînée en forêt, en plaine à midi, la nuit. Au `juge`, contre « L'image visée » et les trois images de référence. Un film de la montée et du retour pour Tom : **les temps ne se jugent qu'en mouvement**.
- **Sans couleur** : les marques se distinguent encore sur une image en noir et blanc.
- **Coût**, à la fin et machine seule : 60 images par seconde tenues au pays et sur la planète ; aucune image plus longue de 8 ms que d'habitude au départ, au raccord et au retour ; mémoire vidéo avec les deux mondes.
- `vivre-dans-le-monde.md`, `satellite.md` et une page `docs/systemes/vue-de-l-esprit.md` à jour.

## Risques

1. **Le raccord.** Deux mondes différents : arbres vrais en bas, simple teinte en haut. C'est là que la magie peut casser. E0 le montre en premier.
2. **Mal de mer et lassitude.** Quatre secondes de montée, c'est long la centième fois. D'où le renoncement, la montée raccourcie et le réglage « fondu ».
3. **Deux planètes en mémoire vidéo.** Jamais essayé ni mesuré. Repli : décharger les matières réalistes de la planète, inutiles ici.
4. **La vue trop utile.** Si l'on y passe son temps, elle mange le jeu. À surveiller en regardant Tom jouer : part du temps passé dehors.
5. **La traînée qui ment.** Droite vers le but, elle peut mener à une paroi.

## Questions pour Tom

Le projet avance avec la réponse par défaut.

1. **Sekiro : à quel moment penses-tu ?** Je n'ai trouvé aucune source sur ses passages grisés. *Par défaut : du gris refait en contraste, une seule famille de lumières vives, bords sombres.*
2. **Dans l'inconnu, voit-on la forme de la planète ?** *Par défaut : non, une brume lisse, même sur la planète entière.*
3. **L'esprit a-t-il la forme de ta créature ?** *Par défaut : oui, translucide, pleine des cellules de ses ancêtres.*
4. **Un continent « exploré » : tout, ou l'essentiel ?** *Par défaut : six carreaux sur dix dans chaque contrée.*
5. **À plusieurs, chacun sa carte, échangée quand on se retrouve ?** *Par défaut : oui ; et on voit toujours ses amis.*
6. **Tab et Select ?** *Par défaut : oui.*

## Le premier pas, le jour où le code sera permis

**Trois images fixes, au même endroit, et rien d'autre.** Une côte avec des collines et de la forêt, en fin de journée, dans un pays où 2 km seulement ont été « parcourus » (une tache dessinée à la main) :

1. à 60 m, le vrai monde vidé de ses couleurs, avec ses traits ;
2. à 1 500 m, le pays : plans de gris, brume dans les vallées, rives et courbes de niveau, bord de l'inconnu, cinq lumières ;
3. à 30 km, la boule de brume et son bord clair.

Ni touche, ni règle, ni caméra qui bouge, ni esprit. L'outil satellite sait déjà prendre les images 2 et 3 à un endroit donné : il ne manque que la peau. L'image 1 est une passe sur une prise du monde ouvert.

**Qui** : un `render-dev` de `dir-monde`. Deux itérations au plus. Tom et le `juge` les regardent à côté de [mononoke025](https://www.ghibli.jp/gallery/mononoke025.jpg), [024](https://www.ghibli.jp/gallery/mononoke024.jpg) et [046](https://www.ghibli.jp/gallery/mononoke046.jpg), pour l'ambiance et non pour la ressemblance. **Si l'image 2 n'est pas belle seule, on s'arrête là** : aucune transition ne la sauvera. Si elle l'est, l'essai suivant est un film de la montée entre les trois, pour caler les temps.

## Ce qui ferait réviser cette spec

Le raccord reste visible après E0 ; les deux mondes ne tiennent pas ensemble en mémoire vidéo ; Tom se sent malade ou s'ennuie pendant la montée ; les continents comptés sur vingt graines sont trop grands ou trop petits pour les seuils de la règle 41.
