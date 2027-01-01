# Sous l'eau, dans le monde ouvert

Spec [032](../specs/032-eau-qui-reagit.md), étape 2 bis, première version. Rendu seulement. La rive garde le sien (`shore/underwater.gd`).

| Fichier | Rôle |
|---|---|
| `godot/landscape/under_water.gd` | décide, écrit la brume, le soleil et la lentille, change les nappes de face, rend tout |
| `godot/landscape/water_motes.gd` | les grains en suspension |
| `godot/world/shaders/under_surface.gdshaderinc` | l'envers d'une nappe : fenêtre ronde sur le ciel, miroir sombre autour |
| `open_lake.gdshader`, `open_sea.gdshader` | un bloc `#ifdef UNDER` chacun ; sans ce mot, le shader est celui d'avant |
| `godot/world/open_world.gd` | l'appelle après la lumière et la caméra (`_look_under`), le vide au voyage |
| `godot/landscape/under_water_proof.gd` | preuve sans fenêtre, et prises de vue dans le jeu |
| `godot/world/open_dive.gd` | la vue de plongée : le temps, la place de l'œil, le corps caché, la ligne d'eau |
| `godot/landscape/dive_veil.gd` | passe de calcul : le voile sur les seuls pixels mouillés, pendant le passage |
| `godot/world/shaders/dive_glass.gdshader` | sur l’écran : le bord de l’eau, le côté mouillé plus gros, puis ce que voit un œil mouillé (flou, eau qui coule, éblouissement) |
| `godot/world/shaders/glass_line.gdshaderinc` | la ligne d’eau, pour les nappes, la lentille et le ménisque |

## Ce qu'il fait

- **L'œil décide**, pas le corps : sous le niveau de l'eau (`_water_over`, le plus haut de la mer et des lacs, rien là où le sol le dépasse), tout bascule dans l'image même.
- **Le voile** est la brume du moteur : il touche le sol, les corps et la nappe d'un même geste. Couleur, densité et clarté selon l'eau (`VEIL`, `DENSITY`, `GLOW` ; les couleurs de départ de la spec donnaient un mur vert sombre, elles sont réglées sur la photo d'un lac trouble), plus sombre en descendant (`SINK`, plancher `DEEPEST`), et le soleil baisse avec lui.
- **La nuit, jouable avant réaliste** : le voile prend la teinte du clair de lune (`MOONLIT`), garde 22 % de sa clarté (`NIGHT_VEIL` ; la spec disait 10 %, on n'y voyait ni le fond ni le haut) et ne baisse presque plus en descendant (`NIGHT_DEEPEST`, `MOON_DEEPEST`). La fenêtre ronde est bornée en clarté (`NIGHT_CEILING`) : l'anneau y faisait des trous blancs.
- **On sait où est le haut** : en regard droit, le haut de l'image est au moins 1,25 fois plus clair que le bas (`LIFT_DAY`, `LIFT_NIGHT`). La preuve le contrôle sur l'air calculé, le banc sur l'image. En mer, le soleil laissait sur le sable une traînée de sable mouillé qui éclairait le bas : son brillant est éteint sous l'eau (`GLOSS`).
- **On garde son corps en vue** : la densité ne dépasse jamais `0,6 / distance de l'œil au corps`.
- **L'envers de la nappe** : la réfraction exacte. Dans un cône de 97°, le ciel seul, bord déchiré par les rides ; autour, la couleur de l'eau, plus sombre vers le bas. Pas de pas à pas, et du corps seul un reflet.
- **Le corps à la surface** (`under_face`) : ce qui dépasse de l'eau est caché, comme en vrai ; sans rien d'autre, le corps avait l'air scié sur une ligne droite. Deux gestes, près du corps suivi seulement :
  - son **double**, tête en bas dans le miroir (réflexion totale) : le rayon renvoyé vers le fond est lu dans l'image sur un panneau debout, celui du reflet des lacs (`open_lakes.gd`, `_stand_panel`), en cinq lectures, plus flou loin de la ligne d'eau ;
  - la **ligne d'eau** monte et descend de quelques centimètres le long du corps (`UNDER_LIP`), et sa lèvre prend la lumière.
- **La lentille** : image qui ondule, teinte de l'eau, bords fondus, haut plus clair que le bas selon la hauteur du regard.
- **Les grains en suspension** (`water_motes.gd`) : ils disent qu'on avance, et à quelle vitesse. Deux boîtes, de 8 et 4 m, se replient autour de l'œil dans le shader ; elles divisent le pas de recentrage du monde, les grains restent donc à leur place. De 1,6 à 5 mm de rayon, moitié plus gros à moins de 1,5 m, un sur six sombre. Contour, allongement et angle propres à chacun ; à moins de 2 m, bord d'autant plus mou qu'ils sont proches, et plus pâles à mesure qu'ils couvrent de pixels. Teinte prise à 70 % dans l'eau. Un peu étirés quand l'œil file ; rien à moins de 35 cm, ni de proche devant le corps, ni au-dessus de l'eau. Un lac en a 1 500 (limon jaunâtre), la mer 700 (flocons blancs), 28 % de moins la nuit, moitié moins en « bas ». Un seul dessin, trois réglages écrits par image. Force choisie sur image entre trois, en nageant : une vingtaine de grains visibles au lac, une dizaine en mer et la nuit. Tailles jugées à l'œil sur des photos de lac et de neige marine ; aucun chiffre trouvé pour un lac.
- **Au sec, rien** : aucun réglage écrit, lentille cachée, nappes sur leur shader d'en haut. Reste une lecture du niveau de l'eau sous l'œil.

## La vue de plongée

**Écrite à l’aveugle le 01/01/2027, essayée trois fois par le producteur (lac `10900,14500`, « élevé », 1080p : ni erreur de script ni de shader). Au troisième essai, l’entrée, la ligne, le flou et l’eau sur l’œil sont bons ; le reflet dans le ménisque se hachait devant les arbres. Il est maintenant lu flou (`EDGE_BLUR`, `dive_glass.gdshader`) : correction écrite à l’aveugle, pas lancée.** Décision 340, note `docs/idees/plongee-camera-a-dome.md`.

Quand le corps plonge (`player.motor.under`), la vue quitte son dos, passe la surface et reste aux yeux de la créature tant qu'il est sous l'eau. Boire ou nager tête dehors ne change rien. La main garde le regard et la direction d'un bout à l'autre ; l'horizon reste droit.

| Étape | Durée | Ce qui se passe |
|---|---|---|
| A | 0,45 s | l'œil passe au-dessus du dos jusqu'aux yeux, le corps se cache, le champ se resserre |
| B | 0,70 s | la ligne d'eau monte à l'écran, lente au milieu ; les deux mondes se voient ensemble |
| C | 0,45 s | l'œil rejoint la tête ; champ à 50° |
| D | 0,50 s (0,25 s d'un bond) | la ligne redescend |
| E | 0,30 s | l’œil reste ; une couche d’eau coule sur la cornée et dévie l’image, encore floue |
| F | 0,70 s | l’œil recule derrière le corps, champ rendu, la netteté achève de revenir ; le bord de l’image sèche le dernier, 1,4 s après avoir percé |

- **Une avancée, pas une scène** : `_near`, `_cross`, `_sit`, de 0 à 1, remontent ou redescendent d'où elles sont. On peut ressortir ou replonger à tout moment. Une chute ou un piqué accélère A et B (`HASTE`). Si l’image d’avant était déjà sous l’eau, pas de surface à passer : la vue rejoint les yeux en 0,12 s (`JOIN`), corps caché dès le départ.
- **La ligne d'eau est vraie** : l'œil est au centre d'une vitre ronde de 20 à 60 cm de rayon, à sa vraie hauteur sur l'eau ; un pixel est mouillé si son regard perce la vitre sous l'eau. La nappe s’arrête exactement sur cette ligne : vue du côté sec quand l’œil est dessus, du côté mouillé quand il est dessous. Houle de 4 mm, clapot de 22 mm en entrant et 8 mm en sortant, éteint en 0,4 s. La formule est dans `glass_line.gdshaderinc`, et recopiée dans `dive_veil.gd` : **les changer ensemble**.
- **Qui voile** : tant que la ligne est à l'écran, `_under.split` est vrai, l'air et le soleil restent ceux du dehors et `dive_veil.gd` voile les pixels mouillés. Dès que tout est mouillé, la brume du moteur reprend dans la même image. Jamais les deux, jamais aucune. Si la passe n'a pas pu se préparer, la brume bascule d'un coup, comme avant. Cette passe lit la profondeur de chaque pixel : pendant le passage, les grains écrivent la leur (`water_motes.gd`, `sow`), sinon ils prendraient le voile du fond et disparaîtraient.
- **La caméra est un œil nu, pas une vitre** (demande de Tom) : aucun motif n’est posé sur l’image, on la lit seulement ailleurs et plus ou moins nette.
  - *Dans l’eau* : la cornée fait près des deux tiers de la mise au point, et l’eau, d’indice presque égal (1,33 contre 1,376), la lui ôte ([Ackerman et Knox](https://profhorn.aos.wisc.edu/wxwise/AckermanKnox/chap5/See_underwater.html)). D’où un flou au passage ; il se dissipe en une seconde, parce qu’on doit voir pour jouer. Le vrai ne se dissiperait pas chez un animal terrestre.
  - *Dans l’air* : une couche d’eau coule ; sa pente dévie le regard, plus mince en haut qu’en bas, en racine de la distance au haut ([Jeffreys, 1930](https://www.sciencegate.app/document/10.1017/s0305004100015437)). La pente est une somme de sinus tordus, sans case ni arête ; elle dévie de douze pixels au plus en 1080p, et de rien à la ligne d’eau ni au bord de l’écran. Le flou tombe à un pixel en 0,55 s, la déviation s’éteint en une seconde, le bord, côté cils, en 1,4 s.
  - *L’iris* : les clairs débordent, 0,2 s avant qu’il bouge ([latence de 180 à 230 ms](https://www.wikipedia.org/wiki/Pupillary_light_reflex)), puis il se ferme. Rien la nuit.
- **Aux yeux** : milieu de la première paire d'yeux (`creature.gd`, `sight_point`), suivi en douceur par rapport au corps ; sans yeux, le bout du museau. Le regard monte à 74° au lieu de 23°, et rien ne le ramène derrière le corps. Le corps est caché mais garde son ombre, sauf ce qui n'en avait pas et les globes des yeux. Flou de mise au point et flou de bougé coupés.
- **Trop peu d'eau** pour la vitre, moins d'un demi-mètre environ : la vue reste derrière le corps.
- **Avec la morsure et le repas** ([mordre-et-manger.md](mordre-et-manger.md)) : dès que la plongée tient une part de la vue (`open_camera.gd`, `dive_share`), leurs caméras ne la prennent plus, celle qui était en cours s'efface dessous, et le coup de dents s'éteint à mesure ; elles reviennent quand l'œil a fini de reculer. Écrit en réunissant les deux jets, pas essayé.
- **Coupes franches** : voyage, mort, changement de corps, vol libre et réglage éteint rendent tout d'un coup (`reset`).
- **Réglages**, dans « Confort et lisibilité » : « Vue sous l’eau : aux yeux » (`dive_eyes`) ; éteint, l'image d'avant, bascule comprise. « Réduire les secousses de l’écran » (`calm_shake`) ôte la houle et le clapot de la ligne, et adoucit le suivi de la tête, et atténue le flou, l’eau qui coule et l’éblouissement (`CALM`).
- **Pour le son** : `open_world.gd`, `_dive.wet`, part mouillée de l'écran de 0 à 1. Rien ne la lit encore.

## Pour les autres systèmes

`open_world.gd`, `_under.under` : vrai dans l'image même où l'œil passe sous l'eau, faux dès qu'il en sort, au voyage et à la mort. À lire après `_look_under`. Il parle de l'œil ; pour le corps, c'est `player.motor.under`.

## Rendre ce qui est aux autres

La météo, l'heure et les réglages écrivent dans la même brume, à tout moment. Avant d'écrire, `_heard` compare la valeur présente à la nôtre : si elle a changé, un autre est passé, et c'est la sienne qu'on rendra. La brume volumétrique, vraie ou fausse, ne se devine pas ainsi : elle est rendue d'après le profil de qualité.
`grade.gd` réécrit le halo du soleil et les défauts d'objectif à chaque image : `_process` passe après lui (`process_priority` 1), seulement sous l'eau.

En sortant, la brume volumétrique renaît vide et se remplissait en une demi-seconde : l'air était noir. Pendant trois images (`REFILL`), elle ne se mêle pas à celle d'avant et se remplit d'un coup.

**Si on ajoute un réglage** : passer par `_put`, jamais par une écriture directe, sinon il reste collé en sortant.

## Lancer

- `--under-water=off` : l'image d'avant.
- Preuve : `godot --headless --path godot --script res://landscape/under_water_proof.gd` rend `UNDER-WATER: PASS`.
- Images : même script, avec `-- --dive=<dossier> --quality=2` ; les options sont en tête du fichier.

## Limites

- **Vu en image** (1080p) : le lac `34224,14496` (il n'existe plus depuis la carte à vasques ; plonger à `10900,14500`), jour et nuit claire, en « élevé » et en « bas » ; la mer et la plage à `37425,6402`, jour et nuit, en « élevé » ; puis, avec le ciel de nuit (spec 037) et le reflet du corps, le lac de jour et de nuit à 1 m, sa sortie de nuit, et la mer de jour à `35523,15249`.
- **Haut sur bas en regard droit**, mesuré le 26/12 en « élevé » : mer face au soleil 1,36 à 1 m et 1,57 à 4 m (1,14 et 0,90 avec le brillant du soleil) ; plage 1,48 ; lac 1,41 de jour et 1,54 de nuit, à 1 m.
- **Le double et la ligne d'eau** ne valent que pour le corps que l'œil suit, pas pour une autre bête dans l'eau ; ni le fond ni les plantes ne se reflètent. Le double montre le côté que voit l'œil, pas le ventre. De près, quelques points sombres au bord de la ligne d'eau.
- **À 4 m en mer, le corps est sombre** : gris-bleu sur fond sombre, on le suit surtout à ses nageoires.
- **Jamais vu en image** : le double en « bas », la mer en « bas », la pluie et l'orage, une mort ou un voyage sous l'eau, les vasques.
- **Coût non mesuré** : ni la lentille (une copie de l'écran), ni la nappe vue d'en dessous, ni le double du corps (six lectures de profondeur et cinq de couleur au plus, par pixel de nappe près du corps ; la mer vue d'en dessous demande maintenant la copie de l'écran).
- Une seule densité pour les trois couleurs : le rouge qui s'éteint le premier n'est qu'une teinte de la lentille.
- Dans la fenêtre, le ciel seul : ni arbres de la rive, ni bord sombre du rivage.
- **Au fond des lacs, vase et gravier sombres**, comme dans les vasques, sans plante d'eau ni objet : [sol-du-monde.md](sol-du-monde.md), « Le fond et la rive ». Pas encore vu à l'image.
- **Grains** : jugés en « élevé », 1080p, lac et mer à 3 m ; jamais vus en « bas », en vasque, au recentrage du monde. Un très gros flocon tout près peut faire penser à un bout de feuille. Coût non mesuré.
- Pas de rayons ni de taches de lumière au fond : seconde version. Aucune bulle, aucune goutte : retirées, Tom les trouvait « presque cartoon ».
- L'œil n'est à cheval que pendant le passage de la vue de plongée. Réglage éteint, la caméra saute la surface de 13 cm.
- **Vue de plongée, pas vérifié** : le reflet flou du ménisque, la mer, la netteté de la ligne après l’agrandissement de l’image, le coût (une passe de calcul, une copie de l’écran et seize lectures par pixel flou), un très grand ou un très petit corps.
- **Vu en image, pas corrigé** : en sortant, les grains sous la ligne montrent leur semis de points (`water_motes.gd`, `SOWN_EDGE`).
- **Dosage de l’œil, à rejuger sur image** : flou (`HAZE_WET`, `HAZE_DRY`), eau (`FILM`, `FILM_EDGE`), éblouissement (`GLARE`), en tête d’`open_dive.gd`.
- **Sous l'eau, du côté mouillé, le passage garde le soleil du dehors** : sa baisse vient d'un coup, à peine, quand le moteur reprend le voile.
- **Les prises d’images de la preuve** (`--dive=`, `cross`) gardent trois images avant et après le passage de l’œil, puis trois espacées ; l’approche et la fin du séchage n’y sont pas.
- **Le corps ne bascule pas avant de descendre** : cette règle vit dans le pont (`walker.rs`) et n'est pas écrite.
- Les vasques ont leur réglage, choisi quand l'eau douce est hors de l'étendue de tout lac ; elles sont dans le jeu ([sol-du-monde.md](sol-du-monde.md)), mais pas encore vues d'en dessous.
