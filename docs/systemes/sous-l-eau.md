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
- Pas de rayons, de bulles ni de taches de lumière au fond : seconde version.
- L'œil n'est jamais à cheval : la caméra saute la surface de 13 cm.
- Les vasques ont leur réglage, choisi quand l'eau douce est hors de l'étendue de tout lac ; elles sont dans le jeu ([sol-du-monde.md](sol-du-monde.md)), mais pas encore vues d'en dessous.
