# Cellule : l'image (matières, teintes, fond)

État au 23/12/2026, session « Polish textures ». Référence réelle : [microscopie-couleurs.md](../references/microscopie-couleurs.md). Dessin seulement : aucune règle de jeu ici.

## Qui a quelle matière

La couleur d'une cellule vient de ce qu'elle contient, pas d'une teinte à plat. Une espèce garde sa matière pendant toute la partie : le joueur apprend à la reconnaître. D'une partie à l'autre, la [mare tirée](mare-tiree.md) redistribue les matières (jamais deux fois la même dans une mare) ; la colonne « Portée par » est celle de la mare fixe.

| Numéro | Matière | Portée par |
|---|---|---|
| 0 | corps plein, grain fin, gouttelettes, noyau violet | le joueur (ambre), ses sœurs (beige éteint), les lignées rivales (chacune sa couleur), leurs sœurs (la couleur de leur lignée, ternie) |
| 1 | billes vertes contre la paroi, cœur incolore | espèce sauvage 2 (la grande) |
| 2 | bandes fines bleu-vert, d'un pôle à l'autre | espèce 3 |
| 3 | granules rose magenta à mauve sous la membrane | espèce 1 (la petite, la plus nombreuse) |
| 4 | petits plastes brun olive en couronne, liseré de verre | espèce 4 |
| 5 | presque incolore, cristaux et vacuoles | libre : aucune espèce sauvage pour l'instant |

Chaque individu a sa nuance, près de celle de son espèce, un contour à lui (6 % au plus, car `contacts.gd` lit le contour de l'atlas) et ses organites à une autre place.

**Couleurs à sens, réservées** : ambre et jaune (joueur, repas, objectif), rouge-orangé (liseré d'une menace, coup). Le rose s'arrête au magenta, jamais au cramoisi. Le vert de la nourriture n'est pas celui de l'espèce la plus nombreuse.

## Le fond

- **Cinq eaux** (lavande, outremer, vert d'eau, mauve, perle) : une seule fonction, `water_phase`, dit laquelle on traverse. Elle est écrite deux fois, dans `backdrop.gdshader` et `particles.gdshader` : les garder identiques. Une eau couvre environ 2 400 µm.
- **Débris** (`particles.gdshader`) : chaque eau a son mélange. Six sortes de restes en plus des flocons, fibres et éclats : roue, chaîne, filament, colonie, cristaux, spicule. Tout est retiré à chaque tour de grille, hors du cadre : on ne recroise pas le même amas. Un grand débris pâlit et se floute, pour ne pas passer pour un objet du jeu.
- **Zones sombres** (`dusk.gdshader`) : sans période, bleu nuit, violet ou vert profond, avec des nappes dans l'ombre. Elles comptent pour le jeu : la même formule est dans `cell_dusk.gd` (`dark_at`). Toute retouche se fait dans les deux ; écart relevé le 23/12 sur 4 096 points : 0,0022 au plus, part d'ombre moyenne 0,232 (0,24 visée).
- **Objectif** (`lens.gdshader`) : saturation 1,20, hautes lumières neutres.

## Où est le code

- `godot/shaders/cell.gdshader` : matières dans `field()`, numéro lu dans `v_rank.w` (dernier texel de `deform_tex`). Une seule matière est calculée par cellule.
- `godot/shaders/food.gdshader` : la nourriture (goutte d'huile, miette, fibre, perle) et les petits effets (grain de lumière, anneau de prise, matière perdue, lambeau et nuage d'une cellule morte, sillage), un rectangle par élément. Posé par `cell_proof.gd` et `cell_remains.gd`, et par `kyste/basin.gd` pour les grains du bassin. `INSTANCE_CUSTOM` porte le hasard, l'avancement (digestion ou vie), le genre (0 à 9) et l'attrait ; `clock` l'anime. Ni jaune ni orangé dans les quatre nourritures : ces couleurs ont un sens.
- `godot/shaders/glow.gdshader` : la lumière du vivant dans les zones sombres, un halo et quelques points qui clignotent. Posé par `cell_dusk.gd`, au plus 320 lueurs (`MAX_GLOWS`) ; `GLOWING_CELLS` (0,4) et `GLOWING_FOOD` (0,3) disent quelle part luit, `GLOWS` les teintes, froides.
- `godot/scripts/cell_proof.gd` : `_matter_of` et `_tone_of` (mare tirée), `WILD_MATTER` (repli), `HUES` (bornes de teinte), `PLAYER_PIGMENT`.
- `godot/game/lineages.gd` : teinte des lignées rivales.
- `godot/scripts/cell_giants.gd` : silhouettes géantes au loin, sous le plan de jeu.

## Voir et régler

- En jeu : `bash scripts/shot.sh scenes/game_world.tscn <sortie.png> 7 600 <palier 3 à 6>` ; faim par `SHOT_ARGS="--vigor=-1"`, nuit par `--dusk=0.8`.
- Une matière de plus : une branche dans `field()`, une ligne dans `PIGMENTS` et `HUES`.

## Limites

- Coût des matières de cellule : + 0,39 ms (mesure appariée de `dir-technique`, `cell_proof --demo --tier=3`, « élevé » 1080p), au-dessus du seuil de 0,3 ms ; l'image entière y prend 5,56 ms. Piste, pas essayée : lire le bruit dans une petite texture au lieu de le calculer.
- Dans les zones sombres, les teintes s'éteignent : on reconnaît la forme plus que la couleur.
- Billes vertes, plastes et lignées rivales : vus sur planche, pas encore croisés en partie.
- Fond : + 0,13 ms pour les quatre shaders (même mesure appariée) ; scripts `cell_dusk.gd` et `cell_proof.gd` pas mesurés ; le mouvement n'a été jugé que sur six images fixes d'une nage. De près, l'eau reste pauvre par endroits.

## Les shaders du milieu sans soleil (scène d'essai)

Rien de ceci n'est dans le jeu : seule la scène `godot/scenes/abyss_proof.tscn` (`godot/abyss/abyss_proof.gd`) s'en sert. Principe, passes et coût attendu : [perf/abyss-proof.md](../perf/abyss-proof.md). Tous sont dans `godot/abyss/`.

| Shader | Ce qu'il dessine | Ce qui compte |
|---|---|---|
| `abyss_common.gdshaderinc` | rien : bruits, lecture de l'eau remuée (`agitation_at`), colonies du fond, couleurs d'émission | `FIELD_SPAN` et `AGITATION_TAU` sont recopiés dans `abyss_proof.gd` : changer les deux |
| `cells.gdshader` | les quatre sortes de cellules, un rectangle chacune | dessiné deux fois : image nette, puis émission seule (`light_pass`) dans la carte de lumière |
| `microbes.gdshader` | les minuscules, qui s'allument quand l'eau est remuée | même double passage (`light_pass`) |
| `motes.gdshader` | la neige organique | ne luit jamais seule : son éclat est la lumière diffusée là où elle flotte |
| `ground_bake.gdshader` | le fond, cuit une fois en 2048×2048 : hauteur, tapis pourpre, tapis vert, film rouge | coûteux exprès, il ne tourne que sur une image ; se répète tous les 200 µm (`GROUND_SPAN`) |
| `ground.gdshader` | le fond à l'écran, éclairé par la pente de la lumière diffusée | lit la carte cuite (`ground_tex`) |
| `field_stamp.gdshader` | la marque d'une nageuse dans le champ d'agitation | force par instance, tirée de la vitesse |
| `field_fade.gdshader` | l'oubli de ce champ, tiré vers zéro à chaque image | `forget`, calculé avec `AGITATION_TAU` (1,1 s) |
| `field_glow.gdshader` | la lueur de l'eau remuée et des colonies, versée dans la carte de lumière | lit le champ (`field_tex`) |
| `blur.gdshader` | le flou de la carte de lumière, une direction par passe | `step_uv` : direction et pas |
| `develop.gdshader` | l'image finale : halo de l'eau, bruit de capteur, courbe | `exposure` (3,2) |
