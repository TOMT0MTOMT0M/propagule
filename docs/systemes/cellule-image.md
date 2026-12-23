# Cellule : l'image (matières, teintes, fond)

État au 23/12/2026, session « Polish textures ». Référence réelle : [microscopie-couleurs.md](../references/microscopie-couleurs.md). Dessin seulement : aucune règle de jeu ici.

## Qui a quelle matière

La couleur d'une cellule vient de ce qu'elle contient, pas d'une teinte à plat. Une espèce garde toujours la même matière : le joueur apprend à la reconnaître.

| Numéro | Matière | Portée par |
|---|---|---|
| 0 | corps plein, grain fin, gouttelettes, noyau violet | le joueur (ambre), ses sœurs (ambre pâle), les lignées rivales (chacune sa couleur) |
| 1 | billes vertes contre la paroi, cœur incolore | espèce sauvage 2 (la grande) |
| 2 | bandes fines bleu-vert, d'un pôle à l'autre | espèce 3 |
| 3 | granules rose magenta à mauve sous la membrane | espèce 1 (la petite, la plus nombreuse) |
| 4 | petits plastes brun olive en couronne, liseré de verre | espèce 4 |
| 5 | presque incolore, cristaux et vacuoles | libre : aucune espèce sauvage pour l'instant |

Chaque individu a sa nuance dans les bornes de sa matière, un contour à lui (6 % au plus, car `contacts.gd` lit le contour de l'atlas) et ses organites à une autre place.

**Couleurs à sens, réservées** : ambre et jaune (joueur, repas, objectif), rouge-orangé (liseré d'une menace, coup). Le rose s'arrête au magenta, jamais au cramoisi. Le vert de la nourriture n'est pas celui de l'espèce la plus nombreuse.

## Le fond

- **Cinq eaux** (lavande, outremer, vert d'eau, mauve, perle) : une seule fonction, `water_phase`, dit laquelle on traverse. Elle est écrite deux fois, dans `backdrop.gdshader` et `particles.gdshader` : les garder identiques. Une eau couvre environ 2 400 µm.
- **Débris** (`particles.gdshader`) : chaque eau a son mélange. Six sortes de restes en plus des flocons, fibres et éclats : roue, chaîne, filament, colonie, cristaux, spicule. Tout est retiré à chaque tour de grille, hors du cadre : on ne recroise pas le même amas. Un grand débris pâlit et se floute, pour ne pas passer pour un objet du jeu.
- **Zones sombres** (`dusk.gdshader`) : sans période, bleu nuit, violet ou vert profond, avec des nappes dans l'ombre. Elles comptent pour le jeu : la même formule est dans `cell_dusk.gd` (`dark_at`). Toute retouche se fait dans les deux ; écart relevé le 23/12 sur 4 096 points : 0,0022 au plus, part d'ombre moyenne 0,232 (0,24 visée).
- **Objectif** (`lens.gdshader`) : saturation 1,20, hautes lumières neutres.

## Où est le code

- `godot/shaders/cell.gdshader` : matières dans `field()`, numéro lu dans `v_rank.w` (dernier texel de `deform_tex`). Une seule matière est calculée par cellule.
- `godot/scripts/cell_proof.gd` : `_matter_of`, `WILD_MATTER` (espèce → matière), `HUES` (bornes de teinte), `PLAYER_PIGMENT`.
- `godot/game/lineages.gd` : teinte des lignées rivales.

## Voir et régler

- En jeu : `bash scripts/shot.sh scenes/game_world.tscn <sortie.png> 7 600 <palier 3 à 6>` ; faim par `SHOT_ARGS="--vigor=-1"`, nuit par `--dusk=0.8`.
- Une matière de plus : une branche dans `field()`, une ligne dans `PIGMENTS` et `HUES`.

## Limites

- Coût du lot : +0,26 à +0,30 ms en 1080p, mesuré avec d'autres fenêtres ouvertes ; à confirmer au calme.
- Dans les zones sombres, les teintes s'éteignent : on reconnaît la forme plus que la couleur.
- Billes vertes, plastes et lignées rivales : vus sur planche, pas encore croisés en partie.
- Fond : coût sur la carte non mesuré au calme ; le mouvement n'a été jugé que sur six images fixes d'une nage. De près, l'eau reste pauvre par endroits.
