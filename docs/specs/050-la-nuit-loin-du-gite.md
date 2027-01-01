# 050. La nuit loin du gîte

État : **acceptée** par `dir-jeu` (1/01/2027), règle écrite (N1), écran à faire (N2). Décisions 319 (point 2) et 321. Précise la règle 15 de la [spec 026](026-vivre-dans-le-monde-ouvert.md). Jalon : phase créature (5). **[P]** : chiffre provisoire, à régler en jouant.

## But

Le soir, le jeu ne demande plus l'impossible (« Gîte, 5429 m. Rentre dormir à ton gîte »). Trop loin pour rentrer, on se couche où l'on est : la nuit passe vite, elle coûte sa chaleur et reste risquée. On peut explorer plus d'un jour ; le gîte garde sa valeur.

## Ce qui est aujourd'hui

- On se relève et on dort dans un seul gîte, celui de la naissance. Le jour dure 390 s, le crépuscule 60, la nuit 150.
- Dehors, on survit tapi, au sec et sous un couvert, en tenant la touche deux minutes et demie sans rien faire. En prairie, au désert et sur la glace, il n'y a pas de couvert : au-delà d'une rigueur de 110 %, on meurt de froid avant l'aube.

## Les trois façons de passer la nuit

| | Au gîte | **À la halte** (neuf) | Debout |
|---|---|---|---|
| Où | la souche | partout au sec | partout |
| Durée vécue | 26 s | la même | 150 s |
| Froid | aucun | réduit : 47 % de chaleur à l'aube en pays tempéré, 20 % en pays froid | entier |
| Bêtes | s'arrêtent dehors | viennent ; on se réveille à leur menace | viennent |
| On s'y relève, on y fait ses petits | oui | non | non |

## Règles

**Se coucher dehors** (Rust, `Wild`)

1. Dès le crépuscule, hors du gîte, l'action propose « Te coucher ici ». Un repas ou de l'eau à portée ne passe avant que si ce besoin est sous 50 % [P] : rassasié, on ne mange pas une charogne en voulant dormir. Il faut être à l'arrêt, au sol, au sec (pas plus d'eau que `WETTING`), vivant, et qu'aucune bête ne menace. Comme au gîte, on tient l'action, et se lever se peut à chaque instant. **Couché, on le reste** tant que l'action est tenue et que le corps est au sol et au sec, même poussé par une bête, même si un repas arrive à portée ; vouloir marcher lève.
   **Un appui ne fait qu'une chose.** Il reçoit son usage quand il sert pour la première fois : pris en marchant, devant une bête ou avant l'heure, il attend, puis couche dès que c'est permis. Un appui qui a servi à manger ou à boire ne couche plus : qui finit son repas ou sa gorgée la touche tenue ne s'endort pas. Réveillé la touche tenue, on ne se met ni à manger ni à boire : on se recouche quand c'est permis. Une bouchée ou une gorgée commencée se finit. **Ce qu'on longe ne vole pas l'appui** : pris en courant, en freinant ou devant une bête, il reste libre devant un repas ou une eau douce dont on a au moins 50 %, et toujours devant la mer ; une fois arrêté et la bête partie, on se couche. Le manche lâché, l'action ne les propose déjà plus. Rien de cela ne vaut au gîte : à l'aube, la touche tenue peut s'y mettre à manger, comme avant.
2. Couché, la nuit va à l'allure du gîte (un pas du corps sur huit, tous les dormeurs du pays d'accord). Faim, soif et maux suivent ce ralenti. **Le froid et le séchage, non** : ils avancent à chaque pas de l'heure, sinon dormir dehors vaudrait le gîte, et 30 s de mouillé en dureraient 240. Une maladie n'y guérit pas plus vite qu'éveillé : c'est le gîte qui soigne.
3. **Le froid de la halte.** Roulé en boule, le corps perd sa chaleur comme tapi, et la rigueur du lieu (70 à 150 %, selon l'air) ne compte que pour 60 % [P]. Sous un couvert, elle est d'abord ramenée à 100 %. La pluie ne trempe pas un corps déjà couché ; à découvert, elle ajoute 25 points [P]. Le tout ne dépasse jamais 100 % : **couché au crépuscule, au chaud et au sec, on voit l'aube partout.** Déjà trempé, le froid double le temps de sécher. Se coucher tard se paie : debout, c'est le froid entier du lieu. Le poids du corps n'y change rien, comme au reste du froid aujourd'hui.
   Le froid ne tue jamais sans prévenir : la chaleur passe sous 15 % [P], on est réveillé, une fois par nuit.
4. **Ce n'est pas un abri** : les coups portent, les bêtes sentent et approchent selon leurs règles, sans une de plus. Le dormeur fait le bruit d'un corps tapi.
5. **On est réveillé par la menace, jamais par le coup.** Dès qu'une bête menace, charge ou chasse, le sommeil cesse, la nuit reprend son allure normale, et l'annonce entière (1,6 s au moins) se vit éveillé. On ne se recouche pas avant 10 s sans menace [P]. Pendant 20 s après ce réveil [P], la réduction de la règle 3 tient encore, qu'on fuie ou non : une alerte qui passe coûte de la chaleur, pas la nuit. Une bête qui insiste, si : il faut s'éloigner, et la phrase du réveil le dit. Sous une pluie de toute la nuit, une nuit déjà dite rude, une alerte de plus peut tuer.
6. La halte n'est pas un gîte : mourir ramène où la règle du jeu le dit (gîte, ou lieu de naissance quand la décision 296 sera codée), une portée prête attend (spec 040, règle 3), « Le premier gîte » (spec 049) ne s'y gagne pas. « Un jour et une nuit sans être mordue » s'y gagne.
7. **Le danger se dit avant de se coucher.** Tant que l'invite est là, Rust calcule la chaleur qu'on aurait à l'aube en se couchant maintenant, si le temps ne change pas, et la rend en trois crans : tranquille (25 % ou plus [P]), rude (moins), mortelle (rien ne reste) ; avec sa cause, la première qui vaut : trempé, transi (chaleur sous 60 %), pluie, pays froid, heure tardive (plus de 10 s après le crépuscule) ; à l'heure et sans autre cause, c'est « transi ». `state` dit aussi dès la fin d'après-midi si le lieu est froid et à découvert, pour la phrase de la règle 12.
8. Rien de neuf dans la sauvegarde : on reprend debout, comme au gîte.

## La chaleur au réveil

Calculé avec les formules entières du jeu (`frost`, `chill`), corps à 100 % de chaleur au crépuscule sauf mention ; pas encore joué. Un corps léger et un corps lourd ont les mêmes chiffres. La nuit entière, crépuscule compris, dure 210 s.

| Cas | doux, 24 °C | tempéré, 12 °C | froid, −8 °C |
|---|---|---|---|
| couché au crépuscule, au sec | 63 % | 47 % | 20 % |
| … sous un couvert | 63 % | 47 % | 47 % |
| averse de 60 s en pleine nuit, à découvert | 55 % | 39 % | 17 % |
| pluie toute la nuit, à découvert | 40 % | 24 % | 10 % |
| couché 30 s en retard | 59 % | 41 % | 12 % |
| couché 60 s en retard | 48 % | 26 % | mort à 184 s |
| couché 60 s en retard, sous un couvert | 48 % | 26 % | 11 % |
| 60 s de retard et averse de 60 s | 41 % | 18 % | mort à 177 s |
| trempé au coucher | 61 % | 44 % | 16 % |
| transi au coucher (chaleur 50 %) | 13 % | mort à 198 s | mort à 142 s |
| une alerte de bête | 60 % | 43 % | 14 % |
| trois alertes | 55 % | 36 % | 4 % |
| debout toute la nuit | mort à 173 s | mort à 130 s | mort à 97 s |
| réveillé près de l'eau par une alerte qui passe, touche tenue sans relâcher | comme « une alerte de bête » | comme « une alerte de bête » | comme « une alerte de bête » |

Ce qui reste dangereux : un pays froid où l'on tarde, et un corps déjà transi. Les deux se voient, et la règle 7 les dit. Le jour où la pluie comptera pour la vie (elle ne compte pas encore), ces lignes vaudront telles quelles.

## Peut-on rentrer, et ce qu'on lit

**Peut-on rentrer ?** (Rust ; Godot ne compare aucune distance)

9. Le temps du retour : distance à vol d'oiseau au gîte connu le plus proche, plus 30 % de détour [P], au trot de ce corps. L'appelant donne cette allure à l'ouverture, avec le corps.
10. De la fin de l'après-midi (une seule constante, en Rust ; `LATE` d'`open_life.gd` disparaît) à l'aube, `state` rend `home` : 0 rien à dire, 1 on peut rentrer avant la nuit noire, 2 trop loin. La nuit noire venue, 1 ne vaut plus qu'à 60 s de trot au plus [P], et cette borne vaut déjà dans la dernière minute avant elle. À moins de 250 m [P], toujours 1 tant que « trop loin » n'a pas été dit : la consigne ne danse pas au bord. Une fois dit « trop loin », cela tient jusqu'à l'aube, sauf si l'on arrive à moins de 200 m [P] ou si l'on se relève d'une mort : la consigne ne danse pas.

**Ce qu'on lit**

11. `home` à 1 : comme aujourd'hui, repère « Gîte » et « Rentre à ton gîte ».
12. `home` à 2 : **aucun repère « Gîte »**, et une phrase au lieu de l'appel à rentrer.
    - Fin d'après-midi, une fois par soir : « Ton gîte est trop loin pour ce soir. Mange et bois, tu dormiras dehors. » En pays froid : « … Couche-toi dès que le soir tombe. »
    - Crépuscule : « Le soir tombe. Couche-toi au sec : tiens [touche]. »
    - Nuit rude ou mortelle, à la place de la phrase du crépuscule ou de la nuit, une par cause : « Il pleut : couche-toi sous un couvert. » ; « La nuit sera froide ici : cherche un couvert. » ; « Tu es trempée : sèche-toi d'abord. » ; « Tu as déjà froid : cherche un couvert. » ; « Il est tard : couche-toi sans attendre. » Mortelle, elle finit par « Tu risques d'y rester. » Quand on peut encore rentrer, une nuit rude ne se dit pas, une nuit mortelle si : « Tu risques d'y rester cette nuit. Rentre à ton gîte. »
    - Nuit : « La nuit est là. Couche-toi au sec : tiens [touche]. »
    - Réveil par une bête : « Quelque chose approche. Éloigne-toi, tu te recoucheras plus loin. » (mesuré le 1/01 sur cent nuits d'un robot : cinq seulement sont alarmées. Qui reste planté devant la bête meurt les cinq fois, quatre de froid et une de morsure ; qui s'éloigne, avec l'allure et le souffle d'un vrai corps, jamais, et une fois sur cinq si les bêtes l'entendent comme un corps debout. Ni pente, ni obstacle, ni pluie ; le robot réagit au pas même, et une blessure ne le ralentit pas ; et cinq nuits seulement : une indication, pas une preuve) Par le froid : « Le froid te gagne. Cherche un couvert. »
    - Froid, éveillé : la phrase d'aujourd'hui (« Rentre te réchauffer à ton gîte ») devient « Tu as froid. Couche-toi au sec, à couvert si tu peux. »
    - Couché : l'invite dit « Tu dors. Relâche pour te lever » (`juge`, 1/01 : « Te coucher ici » faisait croire que l'appui n'avait pas pris).
    - Aube : « Jour N. La nuit t'a refroidie. », si la chaleur est sous 40 %.
13. La phrase de reprise d'une partie suit les mêmes règles : jamais « rentre » à qui est trop loin. Trois endroits d'`open_life.gd` le disent encore : `_pressing` (froid, fin d'après-midi) et le repère de `_sight`.
14. Le corps se couche avec la pose basse qui existe, et la caméra reste celle du dehors, tout le corps dans l'image. Jamais le cadrage serré du gîte.

## Hors périmètre

Ouvrir un second gîte (026, règle 12 ; 042, règle 14) ; le coût de la mort (décision 296) ; feu, nid, réserves ; une pose couchée neuve (au lot des bêtes) ; une règle de bête de plus ; le changement d'allure de la nuit ; la rive.

## Fichiers et agents

| Lot | Fichiers | Agent |
|---|---|---|
| N1, règle et pont | `core_sim/src/wild.rs`, `wild/night.rs` (neuf), `tests/wild.rs` ; `godot_bridge/src/wild.rs` | `sim-dev`, après S1 de la 049 (mêmes fichiers) |
| N2, écran | `world/open_life.gd`, `open_mark.gd`, `open_camera.gd`, leurs preuves | `godot-dev`, après N1 et S2 |

`herds.rs` n'est pas touché. Dans `open_herds.gd`, deux lignes, posées après la 048 : un corps couché dehors se dit tapi aux bêtes (sinon il fait le bruit d'un corps debout, 4 m au lieu de 2) et reste fixe pendant la secousse du froid. Godot dit `threatened` dans les sens, lu comme `chased` (049) dans la posture déjà rendue. N1 n'entre pas sans N2.

## Preuves de fin

- **Barreau 0** : une nuit entière à la halte sous des rigueurs de 25, 100, 110 et 300 % : **chaque case du tableau, à un point près** ; un corps de 3 kg et un de 400 : les mêmes ; la chaleur annoncée par la règle 7 est celle de l'aube, à un point près, si le temps ne change pas ; réveil par le froid, puis mort dite si l'on ne fait rien ; rassasié à côté d'une carcasse ou d'une plante : on se couche ; affamé : on mange ; poussé : on reste couché ; les trois nuits du tableau comparées ; refusée au gîte, dans l'eau, en marche, le jour, devant une menace ; réveil au pas même de la menace, jamais de coup reçu endormi si elle a été dite ; 10 s avant de se recoucher ; `home` aux bornes de 9 et 10, et sans va-et-vient autour d'elles ; une vie qui rejoue les mêmes sens rend les mêmes faits. Un robot, cent nuits dehors avec un vrai `Herds` : morts, nuits alarmées et réveils comptés et écrits ; l'essai exige qu'au moins une nuit soit alarmée, et qu'aucune ne tue qui s'éloigne sans bruit ; au-delà de 10 sur 100 [P], on règle, on ne cache pas.
- **Sans fenêtre** : `NIGHT OUT: PASS`. À 5 400 m du gîte, du soir à l'aube : aucun repère « Gîte », aucune phrase qui dise de rentrer, l'invite, l'aube du jour suivant. À 150 m : comme aujourd'hui.
- **Images** dans le monde ouvert, en « élevé » : l'invite au crépuscule en prairie, le corps couché la nuit, l'aube. Au `juge`.
- Trois relectures (règle), dont `dir-son`. La nuit n'est prouvée que par la ronde.
- Pages : `vivre-dans-le-monde.md`, et un renvoi à la règle 15 de la 026.

## Choix provisoires, à valider par Tom

Dormir partout, sans rien chercher ni construire ; une nuit dehors coûte la chaleur, jamais la vie à qui se couche au crépuscule, au sec et au chaud, sauf si des bêtes l'en chassent ; on ne fait pas ses petits dehors.
