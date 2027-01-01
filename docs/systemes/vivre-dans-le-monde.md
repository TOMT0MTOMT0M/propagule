# Vivre dans le monde ouvert : besoins, danger, mort, gîte

État au 25/12/2026 : règles écrites et testées en Rust. Jouable dans le monde ouvert (« En jeu », plus bas). Règle : [spec 026](../specs/026-vivre-dans-le-monde-ouvert.md), lots V1 et V2 ; décisions 133 et 136. Code : `crates/core_sim/src/vitals.rs` (le corps), `wild.rs` et `wild/save.rs` (la vie dans le monde).

## Ce que ça fait

- **Le pays et les vies** (`clock`, `country`, règle 81 de la spec 018). L'heure, le jour et les plantes mangées sont au pays ; une vie les lit et y mord. Le pays avance d'un pas, puis chaque vie joue le sien (`wild::tick`). Plusieurs vies partagent la même heure et les mêmes plantes : deux bouches vident une plante ensemble, chacune à sa taille.
- **La nuit.** Quand tous ceux qui sont dans le pays dorment, une image affichée joue huit images de règles au lieu d'une : corps, vie et bêtes ensemble, jusqu'à l'aube (26 s). Aucun pas n'est sauté, l'aube est celle d'une nuit jouée à vitesse normale. Le premier qui se lève arrête tout, au milieu même d'une image ; une bête qui rôde près du gîte n'arrête rien. Phrases, souffle du dormeur et sons gardent leur temps : les images de rattrapage n'ont ni son ni bête nouvelle (`open_herds.gd`, `hushed`), et la phrase d'une première mort rattrapée rend la vitesse normale. Un seul veille : la nuit garde sa vitesse. Le corps endormi vit huit fois moins vite (plaie, maladie, soin, froid) : une nuit l'use de 26 s, à toute vitesse d'affichage ; les bêtes, elles, vivent la nuit entière. Réglages, dans `godot/world/open_night.gd`, sans effet sur l'état : `PACE`, huit images au plus, et `budget`, 20 ms de rattrapage par image ; machine chargée, la nuit dure un peu plus et reste fluide. Règle : `wild::leaps`, par `WildSim.leaps()`. Provisoire. **Coût, relevé machine chargée, petite fenêtre, réglage bas, avant le budget : 58 ms par image pour 5,5 fois plus vite.**
- **Une vie compte ses jours** depuis le sien : au dixième jour du pays, une vie neuve vit son premier, sans soleil qui accable ni eau croupie qui rend malade.
- **Le corps, une seule fois** (`vitals`). Faim, soif, chaleur, jeûne, noyade, mouillé, blessure, chute, coup de chaleur, maladie, bouchée, gorgée, coût et bruit des allures, mort et première mort rattrapée. La rive et le monde ouvert appellent les mêmes fonctions avec les mêmes valeurs. La rive garde ses chasseurs, ses plantes et ses mottes, ses présages, son horloge qui finit à l'aube et le format de sa sauvegarde.
- **Le jour tourne en rond.** Crépuscule à 6 min 30, nuit à 7 min 30, aube à 10 min, puis le jour d'après, sans écran. Dormir au gîte dès le crépuscule fait passer la nuit en vingt-cinq secondes environ.
- **Une bête touche.** Le premier coup blesse (60 s), un second avant que la plaie se ferme tue. Après un coup qui blesse, aucun autre ne porte pendant 2 s. À +2, la première blessure fait aussi boiter 20 s (30 points d'allure en moins). Aucun coup ne porte au gîte, dans le répit, en l'air, ni dans l'eau (nage, ou plus de 0,55 m) si la bête est à +1 ou moins. Là, les bêtes elles-mêmes renoncent : une territoriale menace, sans charger ni poursuivre, même attaquée (`fauna::react`).
- **Manger et boire.** L'appelant dit le repas et l'eau à portée ; le corps décide s'il digère, à quel rythme, et ce qu'il en tire. L'eau douce désaltère ; croupie, elle rend malade dès le deuxième jour. La mer ne désaltère pas et double la soif pendant une minute après la dernière gorgée ; l'événement `Salted` ne vient qu'une fois par partie.
- **Ce qui pousse** (`forage`). Le monde est découpé en carrés de 32 m. Chacun porte une plante, parfois deux ; au désert et sur la glace, un carré sur deux, en damier. Baies, pousses, champignons, racines : le biome dit les parts, l'humidité la quantité. Jamais dans l'eau, à moins d'un mètre d'une vasque, sur plus de 35° ni dans un tronc. Sur la banquise, seulement les algues et mousses des trous de fonte (sorte « pousses »). La carte n'a pas de saison : le semis non plus.
- **Vider une plante.** Trois bouchées pour une bouche ordinaire, comme sur la rive. En Calme, une plante en rend trois ou quatre, en Rude deux ou trois (un cinquième de plus ou de moins en moyenne, `shore::plenty`) : le numéro de la plante décide, le semis ne change pas. Vidée, elle le reste ce jour et le suivant, et repousse à l'aube d'après. Une plante seulement entamée se refait à l'aube, ou au rechargement.
- **L'eau** (`water`, décision 155). On ne boit que là où l'on voit de l'eau : le sol, sous la bouche, est à plus de 2 cm sous la nappe dessinée (`planet::fresh_level_mm`, lacs et vasques). Jusqu'à 2 cm, ce n'est qu'un film (`FILM_MM`), pour la règle comme pour le geste, qui le demande au pont (`WildSim.film`). Le tracé d'une rivière de la carte ne donne rien : ce sont les **vasques** de son lit à sec qui donnent à boire. Lacs et vasques sont doux, la mer salée. Un lac d'où ne sort aucune rivière est croupi : de zéro à quatre petits lacs par planète. Une vasque peut être allongée et faire des anses : la bouche la cherche tous les 30 cm, vers son milieu puis sur tout le tour de sa portée (`mouths`), dans son vrai contour. L'eau d'un lac ou de la mer se cherche sous le corps, puis à seize caps au bout de la portée, et à huit caps à mi-chemin au-delà de 3 m. Un petit corps peut y entrer tout entier. **On boit aussi en nageant**, à la surface d'une eau douce : dans un lac, et un petit corps au milieu des vasques les plus profondes. Une vasque a de 35 à 48 cm d'eau ; le plus petit corps d'essai flotte à partir de 38, il a donc pied dans la plupart et y boit debout. Ni en plongée, ni en vol. La mer n'est plus proposée quand une eau douce est connue (`Senses::spring`) : c'est la dernière réponse de la recherche, gardée pendant la suivante et quand le corps est reposé ailleurs. Avant la toute première réponse, on suppose qu'il y en a : la mer attend.
- **Manger ou boire.** Un repas et de l'eau douce à portée : le besoin le plus bas, à égalité manger. Touche tenue, on finit d'abord ce qu'on a commencé, jusqu'à 95 % (`SATED`). `Wild::needs_water`, `need` dans l'état du pont : le besoin le plus bas (0 manger, 1 boire).
- **Assez bu.** « Boire » n'est proposé que sous 95 % d'eau à pied (`SATED`) et sous 70 % à la nage (`AFLOAT`), où l'eau est toujours à portée. Touche tenue, la gorgée continue au-delà ; lâchée, il faut redescendre sous le seuil. La mer suit la même règle.
- **Au gîte.** Le jour, manger et boire ce qui est à portée passent d'abord ; dès le crépuscule, dormir. On est à l'abri dans les deux cas.
- **Voir son corps au gîte.** La caméra est celle de la rive (`shore_camera.gd`), à quelques écarts près. L'œil posé compte les racines fines, qui n'arrêtent rien mais cachent le corps, et peut se mettre dehors, face à l'entrée, si le corps remplit l'abri (`open_den_room.gd`). Autour du corps, il se rapproche avant qu'une racine ne passe entre eux, et reprend son recul doucement ; un corps qui part vers l'œil posé dehors le mène devant lui au lieu de le dépasser (`open_camera.gd`). Au réveil, s'il n'y a pas de place derrière le corps, la vue et les commandes partent du côté où l'œil est : sortir, c'est alors venir vers soi. S'endormir juge les places de l'œil sur une dizaine d'images. Se retourner au fond prend sept à dix secondes à un corps de 730 kg à 1,7 t : mesuré au banc sans affichage (sol plat, pattes de 0,3 à 2 m), pas en jeu. Preuve : `godot/world/den_camera_proof.gd` (`--into=<dossier>` obligatoire), `DEN CAMERA: PASS`. En fenêtre le 27/12 : le petit corps (5,8 kg) passe.
- **Limite : le gîte est trop petit pour un grand corps.** Au banc, la vue reste nette jusqu'à 186 kg (patte de 0,95 m). Au-delà, l'œil n'a plus la place de se tenir entre le corps et les parois : à 217 kg, en fenêtre, il entre dans la paroi une à six images à chaque passage de l'entrée, et ne se pose pas devant le corps au réveil. C'est l'abri qu'il faudra agrandir, pas la caméra (lot à part). `--body=grand` rend `DEN CAMERA: LIMIT` avec le poids, et non un échec, si rien d'autre que la vue ne manque.
- **Mourir.** La cause est toujours dite, avec le nom de l'espèce si une bête a tué ([la règle](especes-du-monde.md#le-nom-dune-espèce)). La mort s'écrit aussitôt : on peut quitter devant son voile. On se relève au dernier gîte où l'on dormait quand l'aube est venue ; y passer ne suffit pas. Réserves à moitié au moins, l'heure ramenée une minute et demie avant le crépuscule si elle était plus tardive et si l'on est seul dans le pays, le jour gardé, 30 s de répit (60 s en Calme). La première mort est rattrapée sur place, une fois.
- **Dehors la nuit.** Tapi, au sec et sous un couvert, le froid du lieu est plafonné à 100 % : qui a chaud au crépuscule finit la nuit avec 10 % de chaleur, partout. Debout ou mouillé, on meurt de froid avant l'aube, même au froid ordinaire ; tapi au sec mais à découvert, on ne survit qu'à moins de 110 %.

## En jeu

Lancer : `godot --path godot -- --world=open --seed=1`. Code : `godot/world/open_life.gd` (tout ce qui suit), `open_table.gd` (la bouche), `open_den.gd` (le gîte), `open_light.gd` (le jour qui recommence) ; `open_world.gd` n'a que les appels. Pont : `crates/godot_bridge/src/wild.rs`, classe `WildSim`. Sans `WildSim`, un avertissement, et le monde ouvert reste celui d'avant.

- **Écran** : l'affichage de la rive (`shore_hud.gd`). Souffle toujours ; faim, soif et chaleur sous 40 % ; cadran du jour ; repère « Eau » quand la soif passe sous 45 % (l'eau la plus proche se cherche à l'ouverture, puis sous 50 %, une recherche à la fois), « Gîte » dès la fin de l'après-midi. Le repère se pose juste au-dessus de ce qu'il montre, d'après sa taille (`open_mark.gd`), ses mots au-dessus de lui ; hors champ, il va au bord de l'écran avec une flèche tournée vers le but ; un but derrière nous la tient à gauche ou à droite, du côté où tourner. Il se tait pendant la noyade. Tant que le panneau de noyade est là, même quand le souffle revient, aucune touche ni leçon ne s'affiche. Limite : à 9 m, les mots d'un repère posé près du gîte passent sur son entrée. « Eau » ne s'efface que là où « Boire » est proposé, dans de l'eau douce : il reste au bord de la mer, d'une eau croupie, et en vol au-dessus d'un lac. Une phrase reste 7 s, ou 0,14 s par lettre si c'est plus ; celle qui nomme la touche s'en va dès que l'invite propose autre chose. À la nage, « Boire » ne se propose que sous 70 % d'eau ou touche tenue (la règle, `target`).
- **Action** (E, ou X à la manette), maintenue : manger, boire, dormir, avec les gestes de la rive.
- **Plantes** : semées à 90 m autour du joueur ; une plante vidée disparaît, et revient quand la règle la fait repousser. Le semis se fait sur un fil du pont : `open_life.gd` lui dit la liste des carrés voulus (`WildSim.sow`), du plus proche au plus lointain, et en dessine un par image quand il est prêt (`WildSim.plants`, `null` en attendant). Un carré ne se mange qu'une fois rendu par `plants` : on ne mange que ce qui est dessiné. Une liste neuve, un corps reposé ailleurs, un recentrage ou une autre vie jettent ce que le fil préparait. `plants` sème encore sur place un carré que `sow` n'a pas demandé (changement de corps du menu de debug, ou fil mort). Un carré qui tarde ne retient pas les suivants ; à l'ouverture, si rien n'arrive pendant 5 s, on entre sans les plantes qui manquent, avec une erreur au journal. Le fil est attendu à la libération de `WildSim` : un carré, ou un palier de la recherche d'eau.
- **Eau** : lacs et vasques, ceux que l'on voit. La bouche cherche l'eau dessinée devant elle, puis tout autour du corps, aussi loin que la règle le fait boire (`open_table.gd`) ; sans eau dessinée, aucun geste. Un nageur boit juste sous sa bouche, sans bouger ni s'enfoncer ; un corps trop haut perché pour toucher l'eau en flottant (les échasses) boit au son seul. À distance égale, la bouche va du côté du repère. `tick` dit l'eau que la bouche atteint (`water` : 0 rien, 1 douce, 2 croupie, 3 salée). Le repère « Eau » vise un point où l'on boit : le bord de la vasque, côté berge douce (`Basin::bank`), ou le bord du lac à 6 m près, sous 5 à 15 cm d'eau, où tout corps a pied. Du milieu d'un lac, en vol ou en plongée, il vise la rive la plus proche, jamais le large ; à la nage, « Boire » est proposé et il s'efface. Il ne change d'eau que pour une autre bien plus proche, comme de plante. La recherche (`seek_water`, puis `spring`) se fait sur le fil du semis, jamais sur celui du jeu, à 250, 500 et 1 000 m, puis de 500 en 500 jusqu'à 4 000 m, bornée par le lac déjà trouvé ; le repère garde son but en attendant. Elle va par petits bouts, entre deux carrés à semer : huit cercles autour d'un nageur, les vasques d'un carreau de 128 m ; ce découpage ne change pas la réponse. **La berge** (`seek_shore`, puis `shore`) se cherche de même, avant l'eau : la plus proche où l'on a pied, quelle que soit l'eau, pour la noyade. L'écran ne s'en sert pas encore. Si le fil meurt, `spring` rend `false`, et l'écran relance la recherche à la seconde suivante, sur un fil neuf.
- **Jour et nuit** : le soleil va d'est en ouest, la nuit a son ciel et sa lune ([nuit-du-monde-ouvert.md](nuit-du-monde-ouvert.md)).
- **Couvert** : un arbre à moins de 2,4 m (`SHADE`). La réponse se lit dans les troncs déjà rangés autour du corps (`open_trunks.gd`, `shelters`) et reste celle des bois ; liste vieillie ou tronc à 5 cm de la limite : les bois sont interrogés.
- **Gîte de naissance** : posé sur le sol sec le plus plat, de 7 à 25 m du lieu de naissance (`WildSim.den_site`). Racines, ou glace sur la banquise.
- **Mort** : voile, cause, puis l'action pour se relever au gîte. Une bête est dite par son nom si `HerdSim.body` le donne (`name`), « bête » sinon, puis par ses pattes et son poids.
- **Coups** : signal `struck` de `open_herds.gd`, s'il existe.
- **Sauvegarde** : `partie-monde.sav` a l'en-tête, la somme et la copie `.bak` d'une partie de lignée : un seul caractère changé, et la copie prend le relais. Dedans, deux parties : `world` (planète, graine, lieu, espèces, corps de départ, `day`, et `country` : heure, jour, plantes, en base64) et `lives`, une par joueur (corps, place, et `life` : jours vécus, besoins et gîte, en base64). Ce jeu joue la première et récrit les autres telles quelles. Un pays que la règle refuse recommence à l'aube de `day`, la vie intacte ; une vie refusée renaît à l'aube dans le même pays. Dans les deux cas le fichier et sa `.bak` sont d'abord copiés sous `.abimee` ; si une copie échoue, rien ne s'écrit tant qu'elle n'a pas réussi. Clé `species` : les espèces déjà bâties de la partie ([especes-du-monde.md](especes-du-monde.md#une-partie-garde-ses-espèces)). La sauvegarde du debug n'est pas une partie de joueur : rien ne la protège.
- **Reposé ailleurs** (retour au gîte, carte du debug) : pendant 1,5 s, le contact avec le sol n'est pas une chute.
- **Debug** : [debug-monde-ouvert.md](debug-monde-ouvert.md), par `WildSim.refill`, `set_untouchable`, `hasten` et `force_hour`.
- **Preuve** : `--life=<dossier>` joue seul manger, boire, la nuit, la sauvegarde, la mort et la reprise, dépose des images et écrit `LIFE: PASS`. À la fin, un petit corps nage et boit au milieu de la première vasque assez profonde pour lui, à 1 200 m au plus. L'eau côté écran (repère, recherche, geste, nage) se prouve aussi sans affichage : `godot --headless --path godot --script res://world/open_drink_proof.gd`, `DRINK: PASS`. Avec `--race=<secondes>` (40 au moins) et `--site=two_water_lake`, il court sous les arbres à la place, recentrages et voyages compris, et compare à chaque image le couvert dit à la règle à celui des bois, puis les plantes dessinées à un semis direct : zéro écart, sinon `LIFE: FAIL`.

### Premiers pas et reprise

Une phrase, un repère, jamais plus, et jamais deux gestes différents à la fois : phrase, invite et repère disent la même chose. « À manger » nomme un geste, il s'efface donc devant une autre action et devant une leçon ; « Eau », « Gîte » et « Rive » sont des lieux, ils restent. Aucune règle : `open_life.gd` lit l'état et choisit (`_say_opening`, `_pressing`, `_aim`, `_sight`).

- **Naissance** : « Ton gîte est tout près. Va manger et boire, puis reviens-y avant la nuit. » Le repère « À manger » montre la plante la plus proche ; « Eau » à sa place si l'eau douce est plus près. Le corps et l'œil naissent tournés vers ce repère (sauf avec `--at=`). Il ne change de but que pour un autre bien plus proche.
- **Il passe au besoin suivant** à la première bouchée ou à la première gorgée d'eau douce, une seule fois : « Eau » après avoir mangé si la soif est devenue le besoin le plus bas, « À manger » après avoir bu dans l'autre cas, rien si les deux sont au-dessus de 70 %. Puis il s'efface. Aussi le soir, à la mort, ou si la soif passe sous 40 % avant la première plante : « Eau » prend alors sa place. À portée, il se tait et la touche « Manger » ou « Boire » le remplace.
- **Reprise** : la phrase dit ce qui presse, une seule, dans cet ordre : dormir si l'on est au gîte dès le crépuscule ; faim ou soif sous 15 % ; froid du soir ; nuit ; crépuscule ; fin d'après-midi ; blessure ; chaleur ; maladie ; faim ou soif sous 45 % ; froid du jour ; sinon « Rien ne presse », avec ce qui baisse le plus. Faim et soif ont leur repère jusqu'à ce que ce soit fait, même le soir sous 15 %.
- **Hors champ** : une flèche au bord de l'écran, et ses mots ; pas d'anneau, il se lirait posé sur ce qui se trouve dessous. Au-delà de 45° du regard, elle se tient au bord gauche ou droit, du côté le plus court à tourner, presque à l'horizontale. Pile derrière, à 30° près, elle garde le côté où elle était. Vers le bas ou le haut seulement si le but est devant, ou presque à l'aplomb. Un nouveau but repart du côté le plus court.
- **Anneau de l'eau** : il se montre, même sans soif, tant que le repère dit « Eau », puis pendant toute la gorgée et 2,5 s après. Au-dessus de 43 % il est couleur d'eau, ambre ensuite, rouge-orangé sous 15 %.
- **Noyade, en deux temps** (`open_mark.gd`). Tant qu'elle monte, le panneau est seul à parler : ni touche, ni leçon, ni repère, ni phrase ; montrer la rive ferait nager, donc couler. La phrase affichée s'en va, une nouvelle attend son tour. Dès qu'elle redescend, et jusqu'à avoir pied, « Rive » mène à la berge la plus proche où l'on tient debout, mer comprise, à 1 000 m au plus (`WildSim.seek_shore`, puis `shore`). Elle est redemandée chaque seconde et ne change que pour une autre bien plus proche. Si le pont n'en rend aucune, le repère se tait jusqu'au souffle revenu, puis reprend ses autres buts. « Plonger » ne s'apprend pas tant que « Rive » est affiché.
- **Avec les autres phrases** : une vie d'une autre planète dit d'abord que le monde a changé, et garde le repère de ce qui presse. Ce que la règle annonce à la même image passe devant. Les leçons de vol et de plongée attendent la fin de la phrase ; la pause l'arrête avec le reste.
- **Preuve, en fenêtre** (le sol du monde se cuit sur la carte graphique) : `godot/world/open_words_proof.gd`, `--words=all`, `bare`, `drink`, `drown`, `wings` ou `shift`, `WORDS: PASS`. Il relit à chaque image la phrase, l'invite et le repère, au clavier et à la manette, et échoue si deux d'entre eux nomment deux gestes différents. Il contrôle aussi la place du repère sur la plante, la flèche hors champ, l'envol en deux touches, la phrase qui suit l'appareil en main, les touches et le verbe centrés, l'eau après la première bouchée, l'anneau de l'eau pendant la gorgée, puis le silence pendant la noyade et la rive ensuite. `shift` recentre le monde autour d'un corps immobile : le repère ne bouge pas de plus de 8 px d'une image à l'autre (il se pose après la caméra, `open_mark.gd`). Le même contrôle se fait sans fenêtre, sur un monde d'essai : `godot/world/open_mark_proof.gd`, `MARK: PASS` ; il fait aussi le tour de l'œil par petits pas (côté de la flèche, aucun saut, pas d'anneau), et contrôle la noyade en deux temps, l'anneau de l'eau, l'appareil qui change et le bas de l'écran centré.
- **Preuve** : `godot/world/open_first_steps_proof.gd`, vraies touches, `--steps=all`, `small`, `big` ou `back`, `STEPS: PASS`. Le 26/12 : `back` passe entière (soif, faim, soir et toutes les phrases) ; naissance d'un petit et d'un grand corps bonnes, dans une même fenêtre `all` coupée au cas « soir » par un gel de la machine. Pas encore vu en pleine qualité.
- **Manque** : le pont ne dit pas quelles plantes un corps digère (`Body::digests`) ; tous les corps d'aujourd'hui les mangent toutes. Il ne dit pas non plus si l'eau à portée est douce : l'écran le déduit de l'eau douce la plus proche, à 60 m.

### Voler et plonger

Les touches de la rive, sans menu de debug. Code : `godot/world/open_moves.gd` ; `open_world.gd` n'a que les appels.

| Geste | Clavier | Manette |
|---|---|---|
| Ouvrir les voiles en l'air, battre, monter ; dans l'eau, remonter | Espace, maintenu | A |
| Piquer en vol ; plonger | Ctrl | LT |
| Planer | tout relâcher | tout relâcher |

- **Qui vole** : un corps dont `CreatureBody.capabilities().flight` n'est pas `None`. Un autre ne vole pas et ne voit aucune leçon de vol. **Qui plonge** : tout corps qui nage, avec 70 % d'air et du souffle ; s'il a encore pied, il ne plonge pas. La pastille « Plonger » ne paraît que quand la plongée est possible.
- **Leçons** : la pastille de touche de la rive et sa phrase (`shore_lines.gd`), au moment où le geste sert, deux ou trois fois au plus. Une leçon s'en va, phrase comprise, dès que son geste est fait. « Plonger » attend que la phrase en cours soit finie ; « Remonter », où l'air est compté, passe tout de suite et retire les mots de l'arrivée. Aucune leçon tant qu'une action est à portée : la phrase se retire et se redit après. Au sol, l'envol ne s'apprend pas tant que le repère montre une plante. L'envol se montre en entier, « Maj puis Espace, S'envoler » (« Planer » sans muscles de vol), avec les seules touches de l'appareil en main. Si l'on passe du clavier à la manette, ou l'inverse, pendant une leçon, sa phrase change de touches aussitôt, avec la pastille. Les touches et le verbe se centrent ensemble. Une leçon attend la fin de la précédente ; elle ne compte que si sa pastille ou sa phrase a été affichée. La phrase attend si une autre nouvelle est affichée, la pastille non. À bout de souffle en vol, la pastille est « Relâcher pour planer ». Le réglage « en vol, pousser en avant fait piquer » vaut ici.
- **Souffle** : battre le vide, planer le rend ; à bout, on descend. L'air de plongée se lit en bulles ; presque vide, le corps remonte seul. Nager à bout de souffle noie en quinze secondes, comme avant ce lot ; l'écran dit alors « Tu te noies. Lâche tout, tu flottes. », puis « Tu reprends souffle. Puis gagne la rive. », et la barre « Temps avant de couler ».
- **Se poser** : laissé à lui-même, un corps se pose sans mal. Un piqué jusqu'au sol compte comme une chute de la même vitesse, et peut tuer. L'eau amortit. En vol, un versant arrête le corps (`CreatureBody.bump`) : la moitié de son élan au choc, puis encore la moitié par dixième de seconde contre lui, quel que soit le nombre d'images. Ce choc ne blesse pas.
- **Quitter en l'air ou sous l'eau** : seule la place est écrite, pas la hauteur. On reprend au sol, ou à la surface, avec tout son souffle. Au-dessus d'un versant de plus de 37°, la reprise cherche à 75 m à la ronde un appui de moins de 28°, ou de l'eau : le corps glisserait sinon jusqu'en bas. Sans appui trouvé, il reprend à la verticale.
- **À passer en Rust** : l'élan perdu contre un versant (`Walker::soar`) et la recherche d'appui (`core_sim::slope`) sont des règles, écrites pour l'instant dans `open_moves.gd`.
- **Mort en vol ou dans l'eau** : les commandes se taisent, le corps plane, retombe ou flotte.
- **Sons** : battements, toile, plané, surface passée, retombée, étouffement sous l'eau ; ceux de la rive, préparés par `open_world_sound.gd` (`TRAVELS`). En vol, la musique continue ; sous l'eau, elle se tait (`conductor.gd`).
- **Survoler un lac** ne mouille pas : la règle reçoit alors une profondeur nulle (`open_life.gd`).
- **Caméra** : sous l'eau d'un lac, l'œil reste entre le fond et la surface de ce lac (`open_camera.gd`).
- **Preuve** : `godot/world/open_moves_proof.gd`, vraies touches, `--moves=wings`, `bare` ou `far`, `MOVES: PASS`. Un contrôle qui n'a pas pu se faire est un échec, avec sa raison. Lancés le 26/12 : les trois passent, `LIFE` et `DEBUG KEYS` aussi. Le 27/12, `wings` et `bare` passent ; `far` cherche maintenant lui-même 200 m secs et unis en travers d'une limite de recentrage (`open_tour.gd`, `crossing`), et passe. Pas vu en pleine qualité, ni joué par Tom.

Manque :

- **Les bêtes ne savent pas qu'on vole.** `herds::Player` n'a ni hauteur ni vol : elles poursuivent par-dessous, et leurs coups ne portent pas. Au-dessus d'un lac, le corps passe encore pour un nageur devant elles (`open_herds.gd`) : les bêtes d'écart 1 au plus renoncent, les plus grandes non. Règle à écrire en Rust (`Wild::prey`).
- Houppiers en vol, rafales et vent de pente, pluie sur les voiles, image sous l'eau (teinte, bulles), gerbes à la surface.

### Une vie par lignée

« Nouvelle lignée » mène au globe, à la cellule, à l'Étiage, à La Trame, puis au monde ouvert, avec le corps composé (décisions 147, 149, 150). `game/open_door.gd` écrit la vie, `open_world.gd` la joue.

- **Deux fichiers par lignée.** `partie-<lignée>.sav` garde la cellule, puis l'ancienne rive si l'on y va ; `partie-<lignée>.sav.monde` garde la vie du monde ouvert. Aucun n'écrit dans l'autre. « Continuer » regarde d'abord le second.
- **Le second fichier** a l'en-tête, la somme et la copie `.bak` d'une partie (`save_file.gd`), à l'âge `world`. À la naissance : `seed`, `site`, `lineage`, `temper`, `cell`, `trame` (choix, robe, penchants), `body` (la recette d'aujourd'hui) et `born` (celle du départ, pour toujours : elle règle la taille des espèces). Rangé en `world` et `lives` comme `partie-monde.sav` (`godot/world/open_save.gd`, `parted` et `joined`). Ensuite, au monde : `country`, `day`, `species` (les espèces déjà bâties, et le joueur à qui elles se mesurent) ; à la vie : place, cap, `life`. Il est écrit et relu avant l'attente : une coupure pendant le chargement ne perd pas le corps. S'il ne peut pas l'être, la porte reste fermée, un écran le dit et propose de réessayer ou de revenir au menu.
- **Écriture sûre** (`save_file.gd`), la même pour les parties, ces vies et `partie-monde.sav` : fichier temporaire, écrit jusqu'au disque lui-même (`SaveDisk` du pont, `save_disk.rs`), relu ; la partie d'avant devient `.bak` par renommage, la neuve prend sa place. Une seconde copie, `.bak2`, est plus vieille : quand elle a plus de dix minutes, ou une date dans le futur, la `.bak` qui s'en va la remplace. On relit dans l'ordre partie, `.bak`, `.bak2` ; à chaque instant, l'une des trois se lit. Un échec se dit au joueur, et le premier départ (menu, quitter, croix de la fenêtre) est retenu une fois. Un fichier tenu par un autre programme n'est pas un fichier abîmé : on le redemande 0,2 s, puis le menu dit « Ouverte ailleurs » ; rien n'est lu à sa place ni écrit par-dessus. Un fichier qui s'ouvre et ne se lit pas en entier cinq fois de suite (secteur mort) est abîmé : sa copie d'avant prend le relais, et il va de côté ; s'il ne peut pas bouger, l'écriture échoue et le dit. Un pont d'avant n'a pas `SaveDisk` : Godot écrit alors sans vider le cache du système, et le journal le dit une fois. Le vidage jusqu'au disque (règle 1 de la spec 046) n'est pas prouvé et ne peut pas l'être ici : il faudrait couper le courant. La preuve coupe les gestes, pas la machine. Une partie abîmée laisse le relais à la première copie qui se lit ; le menu le dit (« Ta dernière sauvegarde est abîmée : tu reprends celle d'avant. »). Une copie abîmée n'est pas recouverte par l'écriture suivante : elle est mise de côté sous `.illisible`, comme la partie (`bury`). Les copies d'une autre vie (autre graine, autre nom ou autre corps de départ), une fois mises de côté, partent à la première écriture de la vie qui la remplace ; tenues à ce moment-là, elles partent à la suivante. Preuve : `godot --headless --path godot --script res://game/save_safety_proof.gd`, avec un dossier `APPDATA` d'essai, `SAVE SAFETY: PASS` ; `-- --part=files`, `lineages` ou `lives` en joue une partie, `-- --old-bridge` le pont d'avant.
- **Une vie qui ne se lit plus, ni ses copies** (`spoiled` dans `save_file.gd`, `is_spoiled` dans `open_door.gd`) : ses fichiers restent à leur place, à l'octet, tant que le joueur n'a rien choisi. Le menu et la carte de la lignée disent « Sauvegarde abîmée » ; « Continuer » ouvre une carte au lieu de la cellule (`game/life_cards.gd`), avec « Menu principal », qui a la main, puis « Reprendre la cellule » ou « Repartir de la rive » si elle se lit. La carte dit que cette vie ne se reprendra pas et que rien n'est effacé. Reprendre, recommencer ou renaître met alors ses fichiers de côté (`.illisible` ; `.ancienne` s'il n'y manquait que de quoi naître). Pour la vie sans lignée, « Reprendre le monde ouvert » reste au menu et ouvre la même carte. Une vie d'une autre version du jeu n'est pas abîmée : elle suit la règle ci-dessous.
- **Autre version du monde** (`SAVE_VERSION`) : la naissance et les espèces sont gardées, la place et les besoins sont oubliés. La lignée reprend au premier jour, à son lieu ; l'ancien fichier est copié `.ancienne`.
- **Autre planète** (`PLANET_VERSION`, clé `planet`, vie de lignée comme vie sans lignée) : une place gardée pourrait être au fond d'un lac ou dans une paroi. Le corps, le jour, l'heure, la faim, la soif, les plaies et les maladies restent. Ce qui tient au lieu repart à neuf : on reprend au lieu de naissance, dehors, réveillé et sec, ni transi ni accablé, avec trente secondes de répit et un gîte neuf ; toutes les plantes ont repoussé. Une vie morte à ce moment-là le reste, et se relève au gîte de naissance ; la bête qui l'a tuée n'est plus nommée. Une phrase le dit à la reprise, ou sous le voile. Si la règle ne s'ouvre pas, l'ancienne planète reste écrite, sans place. L'ancien fichier et son `.bak` sont copiés `.ancienne` avant la première écriture. Une vie sans la clé vient de la planète 7. Une montée de `HEIGHT_VERSION` seule garde les places, c'est voulu : elle ne change que le détail du sol. Code : `_on_this_planet` (`open_world.gd`), `moved` (`open_save.gd`), `moved` de `WildSim.open`, `Wild::resettle`. Preuve : `godot/world/planet_change_proof.gd` (vraie ouverture, `PLANET CHANGE: PASS`) : il demande une fenêtre et **n'a toujours pas été lancé jusqu'au bout**.
- **Une place qui n'est nulle part** (31/12) : `x_mm`, `y_mm` et `heading` sont contrôlés au réveil (`_check_place` d'`open_world.gd`, `is_somewhere` d'`open_save.gd`) : trois nombres finis ; x sur 32 bits, car il croît à chaque tour du monde ; y d'un pôle à l'autre, avec 1 536 m de plus, car rien n'arrête le corps au pôle ; un cap d'un tour au plus. Refusée, la place se dit au journal avec sa valeur, et la vie reprend par le même chemin qu'une autre planète, à une phrase près : « On ne sait plus où tu étais : tu repars de ton lieu de naissance. » Les plantes ont donc repoussé, et le fichier est copié `.ancienne` avant la première écriture. Preuve : `--only=_astray` d'`open_pause_bare_proof.gd`. **Un gîte qui n'est nulle part** (01/01), dans le bloc `life` : mêmes bornes en x et en y, et pas sous plus de 4 m d'eau, mer ou lac. Seul le gîte change, et redevient celui de la naissance ; la place, la faim, le jour et les maux restent. Le journal dit le gîte refusé, et le joueur, à la reprise ou sous le voile s'il est mort : « Ton gîte était introuvable : tu retrouves celui de ta naissance. » Le fichier est copié `.ancienne` avant la première écriture. Un gîte faux mais plausible passe : à terre n'importe où, ou sous moins de 4 m d'eau. Code : `Wild::leave_lost_den`, `Springs::drowns`, `WildSim.den_lost`. Preuve : `cargo test -p core_sim lost_den`, et `--only=_lost_den` du même banc (au-delà du pôle, en pleine mer, vie morte).
- **`save_file.gd` ne gagne aucun âge.** Une version d'avant met de côté comme illisible un âge inconnu. Elle ignore le fichier `.monde` et rouvre la dernière cellule ou la rive.
- **Même graine, même lieu** dans la cellule et dans le monde ouvert. Une partie sans lieu prend les Basses rues, comme sur la rive.
- **Sens, faim, allure** : `open_world.gd` expose `build` (`senses`, `upkeep`, `temper`, clés de `WildSim.open`), recalculé à chaque ouverture depuis `trame`, comme sur la rive. `open_life.gd` le lit (`_body_told`). Les troupeaux reçoivent la même allure à leur ouverture (`_open_herds`, puis `HerdSim.set_temper` ; [troupeaux.md](troupeaux.md)).
- **Une lignée laissée sur la rive par une version d'avant** entre dans le monde ouvert à « Continuer » : son corps, sa graine, son lieu, premier jour. Sa partie de rive n'est pas touchée, une copie est gardée (`.sav.rive`), et « Ancienne rive » la reprend.
- **« Ancienne rive : La Filante »** (menu, en bas) : la dernière lignée jouée qui est sortie de l'eau. Sa partie de rive si elle en a une ; sinon une rive neuve avec le corps composé, qui prend alors la place de la cellule dans `partie-<lignée>.sav`.
- **Recommencer** (« Laisser vivre sans toi », [page de lignée](menu-et-ecrans.md)) copie les deux fichiers sous `.ancienne`, puis `.ancienne-2`…, à la première écriture de la vie neuve. Rien n'est recouvert ; une copie identique ne se répète pas. Un fichier ne s'efface que si sa copie est la même à l'octet près. Si la copie échoue, la vie neuve ne s'écrit pas et l'ancienne reste en place. Ses `.bak` et `.bak2` partent aussi, copiées de la même façon : si la vie neuve s'abîme, l'ancienne ne revient pas. Une vie sans lignée qui en remplace une autre suit la même règle (`_crowded`, posé par `_know`).
- **Graine différente** : si une version d'avant a recommencé la lignée entre-temps, le `.monde` d'une autre graine n'est pas repris ; il est copié `.ancienne` à la naissance suivante.
- **Départ par argument** (`--start=` autre que `menu`) : la partie d'essai (`partie-essai…`), jamais celle du joueur.
- **Souris** : prise à l'ouverture, comme sur la rive. Échap ouvre la pause, où tout s'arrête : [menu-et-ecrans.md](menu-et-ecrans.md), « La pause du monde ouvert ».
- **`--debug`** : la vie d'une lignée est lue, jamais écrite.
- **Le monde ne s'ouvre pas** (vie abîmée ou occupée depuis le menu, machine sans calcul graphique) : retour au menu, qui dit pourquoi une fois, par une carte (`refusal` dans `open_world.gd`, mots dans `game/life_cards.gd`). Rien n'est écrit. Sans carte graphique, en `--autoplay` sans écran, la ligne « GAME: end of the tour ».
- **Le monde ne répond plus** (31/12) : une seule limite, `PATIENCE` dans `open_world.gd`, 300 s fermé, pour l'ouverture entière et pour un voyage ; l'ouverture prend 40 à 55 s chez Tom, le sol seul 32 s au pire relevé. `_process` compte (`_lose_patience`), pas les attentes : aucune ne lui échappe, même celle d'une fonction arrêtée par une erreur. Une image très longue compte peu et une fenêtre réduite pas du tout, donc une machine lente a plus que 300 s. Passé la limite, `_give_up` rend la place au menu, avec la carte `late`. Fermé, le monde n'écrit rien. Avant, le rideau se levait à 240 s sur un monde sans menu.
  - **Pendant le relèvement** : le menu aussi, et non un retour à l'ancienne place, dont le sol a déjà été rendu. Le fichier en est à la mort, écrite avant de partir : « Continuer » la retrouve et l'on se relève encore, sur des fils neufs.
  - **Par `MONDE-OUVERT.cmd`**, il n'y a pas de menu, et le jeu rouvrirait ce monde sans fin : la carte vient seule, avec « Quitter ».
  - **Pas réglé** : un fil bloqué, et non mort. Quitter le monde attend ses fils (`Crew` du pont, `wait_for_task_completion` des arbres, du sous-bois, de l'herbe et de `BakeLoader`) : le jeu se fige alors au départ, comme à la croix. Mesuré sans fenêtre, sur deux cœurs : 19,5 s pour quitter pendant le calcul de la carte.
- **Preuves** : `godot/game/save_safety_proof.gd` (pannes, sans affichage), `SAVE SAFETY: PASS` ; `godot/game/world_passage_proof.gd` (vraies touches, menu compris), `PASSAGE: PASS`.
- **Limites** : les réserves au départ que promet La Trame (étoffe non dépensée) ne valent que sur la rive ; les dépôts de la Strate gagnés au passage ne sont pas annoncés.

Manque en jeu : creuser une racine n'a pas de geste, boiterie sans animation propre. La pluie se voit ([pluie-du-monde-ouvert.md](pluie-du-monde-ouvert.md)), mais la vie n'en sait rien : pour elle, il fait toujours sec (`open_life.gd`, `_senses`).

## Pour le pont

```rust
// Le pays d'abord. Des octets abîmés, d'une autre version ou d'une autre graine rendent `None` : garder
// le fichier à part et le dire, ne jamais l'écraser ; le pays repart à l'aube du jour connu.
let mut country = Country::load(seed, &land).unwrap_or_else(|| Country::from_day(seed, day));
let config = WildConfig { home, temper, mercy, body: Body { walk, cruise, safe_fall, hardy, senses, upkeep } };
// Une vie neuve naît à l'aube si elle est seule (`present` à 1) ; à plusieurs, à l'heure des autres.
let mut wild = match Wild::load(config.clone(), &bytes) {
    Some(wild) => wild,
    None => { country.dawn_for_newborn(present); Wild::new(config) }
};

// À chaque image, un appel par coup reçu, même s'il n'y a pas de pas de règle à cette image :
herds.set_day(country.clock().day());
for beast in herds.step(delta, &[wild.prey(&senses, &country, radius_mm)], &mut terrain) {
    if beast.strikes {
        wild.strike(Blow { species: beast.species, gap: gap_of(beast.species) });
    }
}
// Au chargement. `lakes` : `Lakes::shared(ground.map())`, à garder.
let springs = Springs::read(ground.map());
// Quand le corps change de carré ; peut se faire sur un autre fil. À garder par carré.
let plants: Vec<Plant> = forage::squares_around(at, 60_000).into_iter()
    .flat_map(|square| forage::sow(&ground, &lakes, square)).collect();
// À dessiner : `kind`, `at` (mm du monde), et `wild.bites_left(&country, plant.id)` (0 : vide).

// Trente fois par seconde (TICK_HZ) :
senses.meal = forage::at_hand(&plants, &wild, &country, at);
senses.water = springs.at_hand(&ground, at, wild.vitals().body().mouth_reach());
// Un pas du pays, puis de tous ceux qui y sont, toujours dans le même ordre :
wild::tick(&mut country, &mut [(&mut wild, &senses)]);
for event in wild.drain_events() {
    // Emptied { plant } : la montrer vide. Dawn { day } : relire `bites_left`, des plantes ont repoussé.
    // Died { cause, by } : la phrase, avec le nom de l'espèce `by`.
}
// Après la mort, au choix du joueur. `present` : les joueurs du pays, lui compris ; un en solo.
if let Some(den) = wild.retry() { country.turn_back(present); /* poser le corps à `den` */ herds.arrive(); }
```

- **Le corps bâti dans la phase cellule** (`build`). Si `open_world.gd` porte un dictionnaire `build`, `open_life.gd` recopie trois clés dans ce qu'il dit à `WildSim.open`. Il est lu une fois, à l'ouverture de la vie (`open_life.open`) : le poser avant. Une clé absente ne change rien. Un corps incarné par le menu de debug (`wear`) ne le reçoit pas : il garde ses propres sens et sa faim, et l'allure choisie.
  - `senses` : dictionnaire complet, aux clés de `capabilities().senses` ; il remplace celui du corps. `diet` est un entier et `head_down` un booléen ; les autres sont des nombres. Une clé qui manque ou un `diet` à virgule, et tous les sens sont ignorés.
  - `upkeep` : entier, de 0 à 100, % de faim en plus.
  - `temper` : entier, 0 calme, 1 vive, 2 rude.
  - Le JSON rend des nombres à virgule : repasser les entiers par `int()` à la lecture de la sauvegarde, sinon le pont prend sa valeur par défaut sans rien dire.
- **Le répit et le gîte, côté bêtes.** Rien à faire : `prey` dit `sheltered` au gîte comme pendant le répit, et aucune bête ne charge ni ne chasse. Une territoriale continue de menacer ; si l'on reste à ses pieds, elle part dès que le répit finit. Le montrer (`respite()`).
- `senses.fall` ne vaut qu'un pas : le garder jusqu'au prochain, comme `ShoreSim`.
- « À portée » : `wild.vitals().body().mouth_reach()` pour la bouche, 2,6 m pour un gîte. Le gîte de naissance et le dernier où l'on a dormi sont connus de la règle ; `senses.den` ne sert que pour les autres.
- Un repas refusé par le régime : `body().digests(kind)` est faux. Le geste passe alors à l'eau, s'il y en a.
- `Meal::plant` porte le numéro de la plante semée : le pays compte ce qu'on y prend (`Country`). `None` pour ce que l'appelant gère lui-même (une charogne).
- Une racine (sorte 5) se mange comme le reste ; le geste de creuser est à montrer par l'appelant.
- `springs.nearest(&ground, at, limite)` : l'eau douce visible la plus proche à vol d'oiseau, et un point où l'on boit. **Jamais sur le fil principal** : chaque tronçon de rivière neuf coûte 1,1 à 1,5 ms, et une nappe neuve se calcule. En jeu, `springs.seek(&ground, &mut Seek::new(at, limite))` fait un petit bout par appel ; `springs.shore` et `Seek::ashore` donnent la berge la plus proche de n'importe quelle eau.
- À lire : `vitals()` (réserves, plaie, maladie, noyade, chaleur), `pace()`, `day()` (les jours de cette vie), `den()`, `limping()`, `salted()`, `death()`, `target(&senses, &country)` ; au pays : `clock().time()`, `clock().day()`.
- **Sauvegarde.** Deux blocs, `Country::save` et `Wild::save`, écrits de la même façon : un en-tête, une version, des paires (numéro de champ, valeur), une somme. Un champ absent garde sa valeur de départ, un numéro inconnu est ignoré ; une autre version, une autre graine ou des octets abîmés sont refusés (`None`). La mort est sauvegardée : relancer le jeu ne la rattrape pas. Les plantes entamées se refont à la relecture, les bêtes se reposent, et l'on reprend debout : le sommeil ne se garde pas.

## Où régler

| Quoi | Où |
|---|---|
| Faim, soif, froid, noyade, plaie, chute, chaleur, maladie, heures du jour, répit | `vitals.rs`, en tête (change aussi la rive : refaire les empreintes de `shore_prints.rs`) |
| Écart entre deux coups, boiterie, eau de mer, froid quand on est tapi, eau qui arrête une bête | `wild.rs`, en tête |
| Ce qui pousse par biome, chance d'une seconde plante, marges à l'eau et aux vasques | `wild/forage.rs`, `fare` et en tête (monter `FORAGE_VERSION`, refaire l'empreinte) |
| Durée avant repousse | `wild/forage.rs`, `REGROWTH` |
| Dangers par jour (chaleur au troisième, maladie au deuxième), bruit selon l'allure de jeu | `shore/curve.rs` |

## Preuves

| Preuve | Commande |
|---|---|
| La rive n'a pas bougé : 130 vies tirées au hasard, sauvegarde, état et événements relevés chaque seconde sur le code d'avant l'extraction ; l'épreuve exige que chaque cause de mort et chaque événement y passe | `cargo test --release -p core_sim --test shore_prints` |
| Règles 1, 2, 8 à 15 et 17 (la 16 est de l'écran) ; un vrai `Herds` (une territoriale, une chasseuse) contre `Wild` sur sol plat : blessure, mort, reprise, répit, danger qui revient, gîte | `cargo test -p core_sim --test wild` |
| Réactions au gîte et dans l'eau | `cargo test -p core_sim --test fauna reactions` |
| Le pays : aubes dites une fois, nuit à deux dormeurs, heure et plantes partagées, octets abîmés ; dix minutes jouées deux fois et à travers une sauvegarde, même empreinte | `cargo test -p core_sim --test country` |
| Semis : empreinte, sol, troncs, couture, repousse, sauvegarde ; eau : sorte, distance, film, bord des lacs, tour des vasques, nage, lac croupi ; rester immobile tue de faim | `cargo test --release -p core_sim --test forage` |
| Semis du fil égal au semis direct, sur 200 carrés ; une liste neuve jette l'ancienne ; fil mort, semis sur place et recherche d'eau relancée ; aucun gîte dans une vasque ; ne relire que le repas entre deux pas donne les mêmes bouchées | `cargo test -p godot_bridge wild` |
| Les mesures ci-dessous (5 min) | la même, avec `-- --ignored --nocapture` |

## Mesures (graines 1 à 10)

**Nourriture, règle 4.** Marches droites d'un kilomètre au pas (1,13 m/s), arrêtées à l'eau et aux pentes de 40° : 8 par naissance, 240 points tirés par planète. Plus long temps sans plante à 25 m, sur les traversées d'un biome longues d'au moins 300 m :

| Biome | Limite | Médiane | 90 % | Pire | Au-delà |
|---|---|---|---|---|---|
| Forêt humide | 45 s | 0 / 0 s | 5 / 9 s | 22 / 26 s | 0 sur 101 / 0 sur 186 |
| Forêt tempérée | 45 s | 1 / 0 s | 7 / 7 s | 20 / 18 s | 0 sur 81 / 0 sur 151 |
| Taïga | 45 s | 0 / 1 s | 7 / 8 s | 15 / 21 s | 0 sur 16 / 0 sur 99 |
| Marais | 45 s | 3 / 3 s | 13 / 18 s | 68 / 87 s | 1 sur 100 / 2 sur 227 |
| Maquis | 45 s | 1 / 3 s | 9 / 12 s | 47 / 31 s | 2 sur 59 / 0 sur 93 |
| Prairie | 45 s | 4 / 2 s | 12 / 10 s | 18 / 60 s | 0 sur 76 / 1 sur 108 |
| Savane | 45 s | 4 / 4 s | 12 / 14 s | 20 / 63 s | 0 sur 34 / 1 sur 234 |
| Côte | 45 s | 8 / 6 s | 21 / 56 s | 62 / 102 s | 1 sur 5 / 3 sur 17 |
| Toundra | 45 s | 4 / 4 s | 12 / 16 s | 30 / 43 s | 0 sur 56 / 0 sur 161 |
| Volcanique | 45 s | 3 / 4 s | 6 / 12 s | 12 / 24 s | 0 sur 33 / 0 sur 20 |
| Désert | 120 s | 26 / 29 s | 46 / 55 s | 135 / 102 s | 1 sur 100 / 0 sur 335 |
| Glace | 120 s | 27 / 30 s | 50 / 59 s | 60 / 304 s | 0 sur 57 / 3 sur 151 |

Dans chaque case : depuis les naissances / depuis les points tirés.

**La règle dit « au plus » : 15 traversées sur 2 500 y échappent** : côte 4, marais 3, glace 3, maquis 2, prairie, savane et désert 1 chacun, causes non relevées. L'épreuve en admet une sur cent, seuil choisi après la mesure. Avec le damier partout, il y en avait 257.

**Proies à −1 ou −2, règle 4.** Tous les corps d'aujourd'hui mangent des plantes. Pour un corps qui n'en mangerait pas, la règle n'est pas tenue : à 25 m, 2 497 traversées sur 2 500 dépassent la limite (médiane de 5 à 10 min) ; à 90 m, 2 163 sur 2 500 (médiane de 1 min 30 à 5 min). Rien n'a été semé pour lui.

**Eau douce, règle 7**, à vol d'oiseau, recherche bornée à 8 km. **Ces chiffres datent de la planète 7, sans vasque** ; ceux des vasques sont à relever avec `fresh_water_around` sur la planète 8 :

| | Limite | Médiane | 90 % | Pire | Au-delà |
|---|---|---|---|---|---|
| Lacs seuls, naissances | 700 m | 2 040 m | 6 377 m | 8 km ou plus | 81 sur 100 |
| Lacs seuls, points tirés | 400 m | 2 272 m | 6 346 m | 8 km ou plus | 6 617 sur 7 342 |
| Lacs seuls, désert et savane | 1 000 m | 2 305 m | 4 773 m | 8 km ou plus | 2 219 sur 2 658 |

**Sans les vasques, l'eau manque presque partout** : le tracé des rivières passe à 118 m d'une naissance en médiane, mais rien ne s'y voit. L'eau que donnait ce tracé sec a été retirée de la règle (décision 155).
Les points tirés qui manquent d'eau ne sont pas listés un par un.

**Trois jours d'un robot simple** (carte version 8, eau des vasques et des lacs ; 27/12 sur `532c3cb`), graine 3, douze gîtes en forêt tempérée, taïga, savane et désert, à 136 à 594 m de l'eau : aucun mort, 31 à 39 bouchées, 3 à 19 fois à l'eau. Au désert à 594 m de l'eau, plus loin qu'une naissance, la marge est mince : la soif descend à 10 % et la faim à 34 %. Le robot a été corrigé, pas les règles : il part boire tant que l'aller-retour tient avant le crépuscule, ne fait plus demi-tour en route, et mange ce qui est à 15 m de détour au plus. Avant, il renonçait à l'eau pour quelques secondes de marge et mourait à 399 m d'elle. Le désert nourrit : 538 plantes à moins de 600 m de ce gîte, 15 le long du trajet vers l'eau, pour cinq plantes par jour. Immobile contre une plante, l'eau à la bouche, on meurt de faim au quatrième jour au plus tard.

**Toute eau annoncée se boit** : deux cents départs tirés dans douze milieux, 25 par milieu au plus. À la place où mène le repère, on a pied, un corps de 2,7, 40 ou 230 kg y boit (portées calculées à l'échelle du corps de 40 kg), et l'on en ressort à pied. `cargo test --release -p core_sim --test forage every_water -- --ignored --nocapture` (1 min).

**Coût** : semer un carré prend 35 µs en médiane, 82 µs à 90 % ; pire relevé 51 ms, machine chargée ; en jeu, sur un fil. Eau à portée, au bord : 17 à 21 µs, 104 au pire. Chercher l'eau, sur le fil, planète 2 neuve, machine chargée (`cost_of_the_search`) : 43 à 61 ms en médiane, 0,2 s à 90 %, 0,4 s au pire, en tout ; un bout, 5 ms au plus neuf fois sur dix, 0,18 s au pire (sans doute la nappe d'un lac neuf, d'un seul tenant ; pas mesuré à part). Depuis une case de lac : 1,4 ms en médiane, 0,1 s au pire. Ce temps retarde un peu le semis. L'image n'attend que si elle lit au même instant la même nappe ou la même vasque neuve.

## Limites

- Les rivières ne coulent pas encore : seules leurs vasques donnent à boire. Les lacs ne gèlent pas.
- Un petit corps qui plonge ne boit pas : il remonte d'abord. Un bras de lac de moins de 6 m de large, le pas de la nappe, peut échapper au repère ; on y boit quand même.
- Une berge à pic compte si son bord a 5 à 15 cm d'eau : on y a pied, on n'en sort pas toujours. Une banquise n'est pas une berge.
- Les joncs « visibles de cent mètres » qui signalent une vasque n'ont été montrés qu'au désert ; ailleurs, rien ne le prouve.
- Vue de haut, l'eau d'une vasque reste presque noire.
- Le semis évite toute place où un tronc pourrait pousser (`woods::is_open`), même s'il n'y pousse pas.

- Le plafond du froid suppose un corps qui a chaud et sec au crépuscule : mouillé ou déjà transi, on peut mourir quand même.
- Il faut tenir l'action jusqu'à l'aube pour qu'un gîte devienne le sien.
- Une territoriale attirée jusqu'au gîte y menace sans se lasser, puis charge à la sortie : `herds/mind.rs` doit la faire rentrer (lot des espèces fortes, en cours).
- Une version du jeu d'avant la clé `planet` ne la connaît pas : elle rouvre une vie de la planète neuve à sa place, qui peut y être sous l'eau, et une vie sans lignée qu'elle récrit repasse ensuite pour une vie de la planète 7.
- Un couvert arrête la pluie ici ; sur la rive, elle mouille même dessous.
- La chaleur n'accable qu'à partir du troisième jour et l'eau croupie qu'au deuxième, même pour qui naît au désert : ce sont les jours de la rive.
- Hors de ces lots : pont et scène (V4), forme des plantes, flaques (celles de la pluie sont dans l'image seulement), étoffe non dépensée de la Trame (`Shore::stock`), abris du monde, effet de la météo sur la vie.

## Pas prouvé

- Rien n'a été joué : densité des plantes, durées, boiterie et prix de la mer sont à régler en jeu.
- `Wild` et `Herds` n'ont tourné ensemble que sur sol plat, avec des corps d'essai qui tournent sur place.
