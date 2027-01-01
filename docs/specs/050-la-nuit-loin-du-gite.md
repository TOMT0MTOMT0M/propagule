# 050. La nuit loin du gîte

État : **acceptée** par `dir-jeu` (1/01/2027), rien d'écrit. Décisions 319 (point 2) et 321. Précise la règle 15 de la [spec 026](026-vivre-dans-le-monde-ouvert.md). Jalon : phase créature (5). **[P]** : chiffre provisoire, à régler en jouant.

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
| Froid | aucun | celui du lieu, plafonné à 80 % : on finit avec 28 % de chaleur, 10 % sous la pluie | entier |
| Bêtes | s'arrêtent dehors | viennent ; on se réveille à leur menace | viennent |
| On s'y relève, on y fait ses petits | oui | non | non |

## Règles

**Se coucher dehors** (Rust, `Wild`)

1. Dès le crépuscule, hors du gîte, l'action propose « Te coucher ici ». Un repas ou de l'eau à portée ne passe avant que si ce besoin est sous 50 % [P] : rassasié, on ne mange pas une charogne en voulant dormir. Il faut être à l'arrêt, au sol, au sec (pas plus d'eau que `WETTING`), vivant, et qu'aucune bête ne menace. Comme au gîte, on tient l'action, et se lever se peut à chaque instant. **Couché, on le reste** tant que l'action est tenue et que le corps est au sol et au sec, même poussé, même si un repas arrive à portée.
2. Couché, la nuit va à l'allure du gîte (un pas du corps sur huit, tous les dormeurs du pays d'accord). Faim, soif et maux suivent ce ralenti. **Le froid et le séchage, non** : ils avancent à chaque pas de l'heure, sinon dormir dehors vaudrait le gîte, et 30 s de mouillé en dureraient 240. Une maladie n'y guérit pas plus vite qu'éveillé : c'est le gîte qui soigne.
3. **Le froid de la halte.** Roulé en boule, le corps perd sa chaleur comme tapi, et la rigueur du lieu est plafonnée à 80 % [P], sous un couvert ou non. La pluie ne trempe pas un corps déjà couché ; à découvert, elle monte ce plafond à 100 %. Couché au crépuscule, au chaud et au sec, on voit donc l'aube partout. Déjà trempé, le froid double le temps de sécher. Se coucher tard se paie : debout, c'est le froid entier du lieu.
   Le froid ne tue jamais sans prévenir : la chaleur passe sous 15 % [P], on est réveillé, une fois par nuit.
4. **Ce n'est pas un abri** : les coups portent, les bêtes sentent et approchent selon leurs règles, sans une de plus. Le dormeur fait le bruit d'un corps tapi.
5. **On est réveillé par la menace, jamais par le coup.** Dès qu'une bête menace, charge ou chasse, le sommeil cesse, la nuit reprend son allure normale, et l'annonce entière (1,6 s au moins) se vit éveillé. On ne se recouche pas avant 10 s sans menace [P]. Pendant 20 s après ce réveil [P], le plafond de la règle 3 tient encore, qu'on fuie ou non : une alerte coûte de la chaleur, pas la nuit.
6. La halte n'est pas un gîte : mourir ramène où la règle du jeu le dit (gîte, ou lieu de naissance quand la décision 296 sera codée), une portée prête attend (spec 040, règle 3), « Le premier gîte » (spec 049) ne s'y gagne pas. « Un jour et une nuit sans être mordue » s'y gagne.
7. Rien de neuf dans la sauvegarde : on reprend debout, comme au gîte.

**Peut-on rentrer ?** (Rust ; Godot ne compare aucune distance)

8. Le temps du retour : distance à vol d'oiseau au gîte connu le plus proche, plus 30 % de détour [P], au trot de ce corps. L'appelant donne cette allure à l'ouverture, avec le corps.
9. De la fin de l'après-midi (une seule constante, en Rust ; `LATE` d'`open_life.gd` disparaît) à l'aube, `state` rend `home` : 0 rien à dire, 1 on peut rentrer avant la nuit noire, 2 trop loin. La nuit noire venue, 1 ne vaut plus qu'à 60 s de trot au plus [P]. Une fois dit « trop loin », cela tient jusqu'à l'aube, sauf si l'on arrive à moins de 200 m [P] ou si l'on se relève d'une mort : la consigne ne danse pas.

**Ce qu'on lit**

10. `home` à 1 : comme aujourd'hui, repère « Gîte » et « Rentre à ton gîte ».
11. `home` à 2 : **aucun repère « Gîte »**, et une phrase au lieu de l'appel à rentrer.
    - Fin d'après-midi, une fois par soir : « Ton gîte est trop loin pour ce soir. Mange et bois, tu dormiras dehors. »
    - Crépuscule : « Le soir tombe. Couche-toi au sec : tiens [touche]. » Trempé : « Sèche-toi avant de te coucher. »
    - Nuit : « La nuit est là. Couche-toi au sec : tiens [touche]. »
    - Réveil par une bête : « Quelque chose approche. » Par le froid : « Le froid te gagne. Cherche un couvert. »
    - Froid, éveillé : la phrase d'aujourd'hui (« Rentre te réchauffer à ton gîte ») devient « Tu as froid. Couche-toi au sec, à couvert si tu peux. »
    - Aube : « Jour N. La nuit t'a refroidie. », si la chaleur est sous 40 %.
12. La phrase de reprise d'une partie suit les mêmes règles : jamais « rentre » à qui est trop loin. Trois endroits d'`open_life.gd` le disent encore : `_pressing` (froid, fin d'après-midi) et le repère de `_sight`.
13. Le corps se couche avec la pose basse qui existe, et la caméra reste celle du dehors, tout le corps dans l'image. Jamais le cadrage serré du gîte.

## Hors périmètre

Ouvrir un second gîte (026, règle 12 ; 042, règle 14) ; le coût de la mort (décision 296) ; feu, nid, réserves ; une pose couchée neuve (au lot des bêtes) ; une règle de bête de plus ; le changement d'allure de la nuit ; la rive.

## Fichiers et agents

| Lot | Fichiers | Agent |
|---|---|---|
| N1, règle et pont | `core_sim/src/wild.rs`, `wild/night.rs` (neuf), `tests/wild.rs` ; `godot_bridge/src/wild.rs` | `sim-dev`, après S1 de la 049 (mêmes fichiers) |
| N2, écran | `world/open_life.gd`, `open_mark.gd`, `open_camera.gd`, leurs preuves | `godot-dev`, après N1 et S2 |

Ni `herds.rs` ni `open_herds.gd` : Godot dit `threatened` dans les sens, lu comme `chased` (049) dans la posture déjà rendue.

## Preuves de fin

- **Barreau 0** : une nuit entière à la halte sous des rigueurs de 25, 100, 110 et 300 % : vivant, entre 26 et 30 % de chaleur à 100 % et plus ; averse en pleine nuit, sous un couvert et sans ; trempé au coucher ; couché 30 et 60 s après le crépuscule ; un puis deux réveils par une bête, à 100 et à 300 % ; réveil par le froid, puis mort dite si l'on ne fait rien ; rassasié à côté d'une carcasse ou d'une plante : on se couche ; affamé : on mange ; poussé : on reste couché ; les trois nuits du tableau comparées ; refusée au gîte, dans l'eau, en marche, le jour, devant une menace ; réveil au pas même de la menace, jamais de coup reçu endormi si elle a été dite ; 10 s avant de se recoucher ; `home` aux bornes de 8 et 9, et sans va-et-vient autour d'elles ; une vie qui rejoue les mêmes sens rend les mêmes faits. Un robot, cent nuits dehors avec un vrai `Herds` : morts comptées et écrites ; au-delà de 10 sur 100 [P], on règle, on ne cache pas.
- **Sans fenêtre** : `NIGHT OUT: PASS`. À 5 400 m du gîte, du soir à l'aube : aucun repère « Gîte », aucune phrase qui dise de rentrer, l'invite, l'aube du jour suivant. À 150 m : comme aujourd'hui.
- **Images** dans le monde ouvert, en « élevé » : l'invite au crépuscule en prairie, le corps couché la nuit, l'aube. Au `juge`.
- Trois relectures (règle), dont `dir-son`. La nuit n'est prouvée que par la ronde.
- Pages : `vivre-dans-le-monde.md`, et un renvoi à la règle 15 de la 026.

## Choix provisoires, à valider par Tom

Dormir partout, sans rien chercher ni construire ; une nuit dehors coûte la chaleur, jamais la vie à qui se couche au sec et au chaud, sauf si des bêtes l'en chassent ; on ne fait pas ses petits dehors.
