# Empreintes de pas

Affichage seul : aucune règle de jeu. Un seul moteur de traces (`godot/landscape/traces.gd`), lu par le terrain (`terrain_body.gdshaderinc`, `traces.gdshaderinc`), la neige (`snow/snow_surface.gdshader`, `neve.gdshader`) et les plantes.

## La forme du pied

`godot/landscape/footprints.gd`, une fois par maillage, au premier pas, sur un fil :

1. Du maillage en pose de repos (`creature.gd` `feet_mesh`), on garde les triangles de l'os de la patte à moins de 0,6 rayon de patte (2 mm au moins) du point le plus bas.
2. Ils sont vus de dessus, à l'échelle 1, depuis la tête de l'os (là où la pose met le pied), dans une tuile de 128 x 128 points : distance signée au contour, et hauteur sous la plante (la plante s'enfonce plus que les doigts).
3. La tuile va dans un atlas de 64 places. L'aire et la largeur mesurées servent à la pression.

Les palmures sont des voiles à part : `creature.gd` (`_sole_webs`) les ajoute au maillage lu. Celles que porte l'os d'un pied, à moins de 1,4 rayon au-dessus de la plante, entrent dans la tuile à hauteur nulle : elles marquent à peine (28 % du creux, peu de bourrelet) et ne portent rien dans la pression (aire et largeur sont celles de la plante). Le pied du joueur est palmé ; son empreinte est un éventail où la plante et les trois doigts ressortent.

Au contact, l'empreinte prend le cap du pied (`footfall`). Chaque patte a sa tuile.

### Le tirage et le rangement

Tirer les plantes d'un corps coûtait 117 à 270 ms sur le fil principal, à la première empreinte de chaque bête. Maintenant :

- **Par maillage, pas par corps.** La clé est l'empreinte (`hash`) des sommets, os, poids et triangles, plus la place et le rayon des os des pattes. Deux bêtes d'une espèce la partagent ; une taille, un âge ou une retouche dans l'éditeur en donne une autre. Chaque corps la calcule une fois, et de nouveau quand sa peau est refaite.
- **Sur un fil** (`WorkerThreadPool`) : un passage sur les sommets pour toutes les pattes, un sur les triangles, puis une tuile par patte. Le fil principal ne l'attend jamais, sauf à la fermeture.
- **Un pas pris pendant le tirage n'est pas perdu** (`hold`). Il garde sa place, son cap et son élan (masse, appuis, vitesse d'impact, durée d'appui), et se pose dès que la plante est tirée, 24 par image au plus. `rebase.gd` décale les places en attente avec le reste. Réceptions et glissades attendent de la même façon. `trail.press_of` répond seulement, vide pendant le tirage : la neige (`snow.gd`), qui l'appelle à chaque pas, creuse alors une patte inventée ou un sillon rond.
- **Ce qui part** : au-delà de 32 maillages, celui qui a été demandé il y a le plus longtemps. Une silhouette s'en va quand sa tuile est reprise (64 places). Un corps garde ses plantes tant qu'il vit, en métadonnée.

Pour être prêt avant le premier pas : appeler `trail.footprints.feet_of(body)` après `setup`.

## La profondeur

Force par pied : `F = masse x 9,81 / appuis x (1 + v / (9,81 x t))`. Pression : `p = F / aire`.

| Allure | appuis | vitesse d'impact `v` | durée d'appui `t` (s, x racine de la hauteur de hanche) |
|---|---|---|---|
| marche | 0,65 x pattes | 0,10 x racine(g x hanche) | 0,20 |
| course | 0,4 x pattes | 0,14 x vitesse | 0,11 |
| réception (0,7 s) | la moitié | chute mesurée (`-motor.rise`) | 0,08 |

Creux : `deep x (1 - exp(-excès))`, multiplié par la largeur du pied / 12 cm (entre 0,45 et 1) ; `excès = (p - from) / span`, ou, au-delà de la charge `load`, `0,25 + 0,8 x (F - load) / load`.

### Les petits corps

Deux règles, sans effet sur le corps de 14,7 kg ni sur les grandes bêtes.

- **La croûte porte** (`bear`, neige seulement : 52 kPa). On compare à ce seuil le poids entier du corps sur un seul pied, sans l'allure ; dessous, creux et bourrelet sont multipliés par la puissance 1,8 du rapport (`crust_of`), et la croûte amortit l'allure (`felt_of`) : la pression qui creuse va du poids au repos vers la pression du pas dans cette même proportion. Une petite bête court presque toujours, et sa course suffirait sinon à crever la croûte (rampant de 4 kg, hanche à 85 mm : 44 mm au pas et 94 en course sans cette règle, 21 et 25 avec).
- **Un pied étroit** (moins de `FULL_WIDTH`, 4 cm) réduit en proportion tout ce qui est donné en millimètres : creux, creux le plus faible (3 mm, ou 8 % de la largeur), rayures, matière poussée.

`press` rend `heap`, la part de bourrelet qui en résulte (0 à 1). Il passe dans la partie décimale du numéro de tuile (`traces.print_at`) : le bourrelet perd de la hauteur et s'amincit. À 1, le tampon est au bit près celui d'avant.

Un pied plus étroit qu'un point et demi de carte s'efface (creux multiplié par le carré du rapport) au lieu de s'élargir.

Sous le manteau de la rive (`snow.gd`), un corps n'enfonce jamais de plus de 0,6 fois sa hauteur de hanche.

**Neige peu creusée** (`gentle`, `terrain_body.gdshaderinc`, monde ouvert) : la pente, le fond et l'ombre montent avec le creux du lieu, pleins dès 3 cm ; le cerne clair, plus tard, plein dès 4 cm. Dessous, la marque est une cuvette claire. Boue, terre et les autres sols gardent leur dessin : le cerne y est plein dès 1,2 mm de bourrelet.

**Sable sec** (`dune`, même fichier, monde ouvert) : la lèvre a la teinte du sable, et n'éclaircit que de 13 % en moyenne au plus, de 2 à 8 mm de haut ; sa forme se lit par sa pente et son ombre. Le sable mouillé, à moins de 40 cm au-dessus de l'eau, est dessiné comme la boue et garde un liseré clair.

**Boue et vase** (`trodden`, `loam`, même fichier, monde ouvert) : le fond tassé tombe à 40 % de la teinte de la surface, 55 % sur la vase déjà sombre d'une vasque ou d'un lac, berge et fond ; les doigts, profonds et dans l'ombre, foncent moins. Les mottes y sont aplanies de 70 %, et, au soleil, le reflet (`SPECULAR`) baisse de 55 %. Avant, le fond de l'empreinte paraissait jusqu'à 2,4 fois plus clair que la boue, à cause du soleil et du reflet. L'eau qui remonte au fond garde le sien. Ni le sable (sec ou mouillé), ni la neige, ni la cendre ne changent.
À l'ombre du bord (`gleam`), le fond rend le ciel : `SPECULAR` vers 0,5, rugosité vers 0,30, selon le grain de la vase ; le soleil n'y entre pas.

Preuve : `godot --headless --path godot --script res://landscape/footprints_proof.gd`. Elle compare le pied du maillage, le tampon, le creux demandé et la trace dessinée, de 0,2 à 500 kg, au pas et en course ; verdict `FOOTPRINTS: PASS`. Photos regardées : `docs/references/traces-au-sol.md`.

## Les sols

Table `SOILS` de `footprints.gd`.

| Sol | Seuil (kPa) | span (kPa) | Creux max (mm) | Charge qui marque (N) | Glissade |
|---|---|---|---|---|---|
| neige | 1 | 25 | selon le manteau | – | sillon |
| vase | 2 | 100 | 85 | – | sillon |
| cendre | 3 | 120 | 65 | – | sillon |
| boue (sable mouillé) | 4 | 150 | 75 | – | sillon |
| sable sec | 7 | 220 | 50 | – | sillon |
| mousse | 8 | 200 | 35 | 700 | sillon |
| terre, litière | 12 | 200 | 32 | 700 | rayures |
| terre sèche | 60 | 220 | 14 | 700 | rayures |
| galets, gravier | jamais (la force seule) | 250 | 35 | 700 | rayures |
| roche | jamais | – | 2 | 900 | rayures fines |

Sur la rive, la matière est celle de `trail.matter_at` (monde ouvert : voir plus bas) ; la terre est « sèche » quand le sol est peu mouillé (< 0,15) et le lieu sans pré (`meadow` < 0,5).

La roche ne se creuse pas : le shader montre une usure (voir « Le shader »).

## La réception d'un saut

`trail.gd` : à l'image qui suit le retour au sol, toutes les pattes frappent (profondeur de réception), avec un bourrelet plus large et plus haut et une couronne d'éjectas (`traces.splash`, rien sur la roche).

## La glissade

`trail.gd` : corps au sol qui glisse (`CreatureBody.footing()`, monde ouvert seulement) ou qui freine à plus de 0,3 g. Sur chaque patte : sillon (ou trois rayures) et croissant de matière poussée devant. La neige y passe aussi (profondeur bornée à 85 % du manteau).

## Le shader

`traces.gd`, sortes : `CAPSULE`, `PAW` (tuile ; -1 : patte inventée ; `packed + 2` : réception), `BLAST`, `LAY`, `GROOVE`, `PILE`, `SPLASH`. Bord cassé par deux bruits (2 à 3 mm), paroi inclinée large de 0,3 x le creux (11 mm au plus, pour garder les doigts), bourrelet en mottes.

Le creux se lit par son relief, pas par sa teinte (`terrain_body.gdshaderinc`, bloc des traces) :
- normale déduite de la hauteur de la trace ;
- paroi tournée vers le soleil éclaircie, paroi opposée assombrie ;
- ombre portée du bord et des mottes, marchée dans la carte vers le soleil (`trace_shade`, 10 lectures, 12 cm), car la carte d'ombres du moteur ne voit pas ces creux. `trace_sun` est donné par `trail.gd` : le soleil du directeur météo, sinon la lampe `_sun` du paysage (monde ouvert) ; la nuit il reste la normale ;
- fond un peu plus sombre (tassement), davantage quand il est profond (matière humide découverte), bourrelet clair.

Neige (`snow_surface.gdshader`) : la carte est aussi lue sans flou par pixel, avec la même ombre portée et un fond bleuté : la silhouette et les doigts se lisent, la géométrie restant à 3 cm.

Roche : ni creux ni bourrelet. La couleur en place est abîmée, jamais recouverte : pierre un peu plus claire, lichen sombre et mousse retirés par plaques, bord rongé par un bruit fin, piqûres et rares éclats, poussière autour. Elle reste discrète.

Litière, mousse et herbe : ce qui est sous le pied fonce par endroits (bruit à deux échelles, pour ne pas faire un aplat), le bord est déchiqueté (1,2 cm).

Galets : on ne creuse pas, on déplace. Seule une force de plus de 700 N marque (corps lourd ou réception ; un corps de 15 kg ne laisse rien). Le contour est arrondi (les doigts s'y perdent), le lit du pied est sombre et brun par plaques de quelques centimètres (dessous humide), le relief s'y creuse davantage, un cordon de graviers clairs l'entoure. Les pierres de la texture ne bougent pas : le bloc des traces ne peut pas les redessiner.

Les éjectas sont des mottes rondes posées une par case, au hasard : un bruit seuillé donnait des pavés alignés.

### L'ancienne empreinte des bancs

`godot/locomotion/shaders/print.gdshader` : une tache sombre à trois doigts, posée à plat sur le sol. Appelé par `locomotion_proof.gd` (`_build_prints`, 600 traces au plus) et les films qui en héritent, jamais par le jeu. Aucun réglage. Limite : même forme pour tous les pieds, sans creux ni bourrelet.

## Limites

- La carte fait quelques millimètres à 1,2 cm par point (monde ouvert) : une griffe fine d'un petit corps s'y arrondit.
- La neige : géométrie à 3 cm, la silhouette fine y vient de l'éclairage seul.
- La silhouette vient de la pose de repos : doigts repliés ou écartés au contact non suivis.
- Pas de poussière volante sur la roche.
- Un petit pied (2 à 5 cm de large) marque juste dans la carte mais se voit à peine à l'écran : quelques ombres sur le sable ou la boue, rien sur la mousse et l'herbe.
- La neige du monde ouvert n'a qu'une ligne : tassée ou fraîche, elle répond pareil.
- Sur la mousse et la litière, la créature de base (230 kg) marque, mais la marque est discrète ; sous l'herbe haute, presque rien.
- Galets : la marque se lit comme une plaque sombre à la forme du pied ; pas de pierres écartées, le cordon de graviers se voit peu.
- La différence marche / course / réception se voit en lumière rasante ; à midi elle est faible.
- L'ombre portée et l'éclairage des parois sont une approximation propre aux traces : elles ne suivent pas l'ombre des arbres (un creux à l'ombre garde un léger contraste).
- Non vérifié : une partie jouée à la main, la neige et la cendre dans le monde ouvert, la nuit dans le monde ouvert, le coût en temps d'image (décision 119).

## Monde ouvert

`open_world.gd` confie le joueur à `land.trail.add_body`. `OpenTrail` (`godot/world/open_land.gd`) :

- fixe la fenêtre des traces à 48 m sur une carte de 4096 points (11,7 mm par point) : une piste se suit à plus de 20 m. La carte pèse 128 Mo en mémoire vidéo (32 Mo avant), plus 32 Mo pour les plantes couchées ; coût en temps non mesuré. La rive garde sa carte de 2048 ;
- tire la matière de `ground.soil.kind_at`, et non des sons de pas.

| Numéro de `soil.gd` | Ligne de `SOILS` |
|---|---|
| 0 aucun | eau (rien) |
| 1 sable sec | sable |
| 2 sable mouillé | boue |
| 3 vase | vase |
| 4 galets, 5 gravier | galets |
| 6 roche, 14 glace | pierre |
| 7 mousse, 15 laisse | mousse |
| 8 litière, 10 herbe | herbe |
| 9 terre nue | terre_seche si le temps est sec, sinon herbe |
| 11 terre craquelée | terre_seche |
| 12 cendre | cendre |
| 13 neige | neige |

Côté Rust, il serait utile d'exposer : la vitesse d'impact à la réception, et la part de la masse portée par chaque patte. La patte de chaque pas est exposée : `footfall_legs`, ou `rig.footfall_leg` pendant le signal.
