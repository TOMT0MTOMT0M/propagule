# Moteur de traces

Une seule carte garde ce que les corps font au sol : pas, passages, sillons dans la neige. Elle suit le joueur et ne sait pas sur quelle matière on marche ; c'est le shader de chaque sol qui interprète. Une piste reste donc continue de la vase au pré.

Affichage seul : aucune règle du jeu ne lit la carte.

## Fichiers

| Fichier | Rôle |
|---|---|
| `godot/landscape/traces.gd` | La carte et sa passe de calcul (GPU) |
| `godot/landscape/trail.gd` | Registre des corps, `matter_at`, ondes de l'eau (calculées à part) |
| `godot/landscape/shaders/traces.gdshaderinc` | Lecture de la carte, une constante `TRACE_*` par matière |
| `godot/landscape/shaders/trail.gdshaderinc` | Lecture de la plante couchée (`trail_at`, pour l'herbe et le feuillage) et de la fenêtre (`trail_mask`) ; déclare aussi `waves`, les ondes, pour l'eau de la rive. `trail.gd` pose `trail`, `waves` et `trail_frame` (centre, côté, actif). L'effet s'efface au bord de la fenêtre |
| `godot/landscape/shaders/terrain.gdshader` | Boue, sable, mousse, galets, terre, cendre |
| `godot/snow/snow.gd`, `snow_surface.gdshader` | Neige : écrit les os et les pattes, creuse sa surface |
| `godot/landscape/tools/traces_shot.gd` et `.tscn` | Scène d'essai |

`snow/snow_map.gd` n'existe plus : son moteur est devenu `traces.gd`.

## Ce que stocke la carte

Fenêtre carrée centrée sur le joueur : 0,65 fois celle des ondes, soit environ 20 m pour la créature de la rive.

- `texture`, 2048², 1 cm par point : creux en mètres (r), bourrelet en mètres (g), tassement de 0 à 1 (b), usure en secondes (a).
- `bend`, 1024² : plante couchée de 0 à 1 (g) et sens du couché (ba). L'herbe et les fougères la lisent sous le nom `trail`.

L'usure avance d'une seconde par seconde par temps calme, jusqu'à 9 fois plus vite sous la pluie, un peu plus vite par grand vent, et s'arrête sous la neige. La neige qui tombe et le redoux comblent le creux.

La carte dort tant que rien n'a tracé, et 900 s d'usure après la dernière trace : ni calcul, ni lecture par les shaders. Éveillée, elle ne recalcule en entier que tous les 30 cm parcourus ou toutes les demi-secondes ; une empreinte ne calcule que son rectangle.

## Ce que chaque matière en fait

| Matière | Aspect | Durée (`TRACE_*.z`) |
|---|---|---|
| Neige | vrai relief : creux profond, bourrelet, fond bleuté | jusqu'au comblement |
| Boue, vase | profonde, sombre, luisante ; eau au fond près de la rive ou quand il y a des flaques | 600 s |
| Terre, litière | tassée, mate, lèvre claire | 260 s |
| Sable (limon sec) | bords éboulés, lèvre de la teinte du sable (monde ouvert) | 150 s |
| Mousse | écrasée, plus sombre, sans lèvre | 110 s |
| Galets | enfoncement léger, dessous sombre | 300 s |
| Herbe, fougères | couchées dans le sens de la marche | 26 s |
| Cendre | creux clair sur fond sombre | 220 s |
| Roche | rien | |

La durée est le temps au bout duquel il reste un tiers de la trace.

## Inscrire un corps

```gdscript
land.trail.add_body(corps)
```

Une fois suffit ; un corps libéré se retire seul (`remove_body` pour le retirer plus tôt). Le corps doit porter `motor`, `plan` et `rig`, comme `locomotion/creature.gd`. Un corps inscrit marque aussi la neige. `snow.gd` inscrit pour l'instant lui-même le joueur et la chasseuse.

Sans squelette : `trail.step(position, cap, longueur)` et `trail.body(position, cap, rayon, force)`. Un `step` tout près d'un corps inscrit est ignoré, pour ne pas doubler ses pas.

## Matière sous un point

`land.trail.matter_at(position: Vector3) -> StringName` rend `herbe`, `eau`, `boue`, `vase`, `pierre`, `neige`, `sable`, `mousse` ou `cendre`. C'est une approximation : mêmes poids que le sol affiché, sans le détail de la texture. Litière et terre nue rendent `herbe`, les galets `pierre`.

## Lancer et capturer

```bash
"$PROPAGULE_GODOT" --path godot --max-fps 60 --fixed-fps 60 res://landscape/tools/traces_shot.tscn -- \
  --site=low_streets --out=T:/propagule/out/traces --grounds=boue,passage,herbe,neige
```

Le joueur et la chasseuse marchent 5 m, puis deux images par sol : `<sol>-vue.png` et `<sol>-pres.png`. Sur `white_lagoon` : `sable,mousse,galets,cendre`. Les points de départ connus sont dans `SPOTS` ; ailleurs, la scène cherche un endroit et écrit `no <sol> here` si elle n'en trouve pas. `--wait=60` attend avant la photo (usure), `--feet` écrit chaque pas au log.

## Réglages

- Aspect d'une matière : sa constante `TRACE_*` (part du creux, part du bourrelet, durée, teinte du fond).
- Taille et enfoncement du pied : `_on_footfall` dans `trail.gd`.
- `trace_relief` (uniform du sol, vrai par défaut) : parallaxe dans les empreintes, jusqu'à 9 m. À couper en qualité basse ; pas encore reliée à une clé de profil.
- `site_ash` (uniform du sol, 0 par défaut) : part de cendre. Pour un lieu, ajouter aussi `ash` à ses valeurs dans `place.gd`, que `matter_at` lit.

## Limites connues

- Hors neige, le relief est simulé dans l'image : pas de silhouette au ras du sol.
- Une trace qui sort de la fenêtre est oubliée ; changer la taille de la créature vide la carte.
- Hors neige, seuls les pieds creusent : ni ventre, ni queue, ni pied qui glisse.
- Toutes les espèces laissent la même forme de patte, agrandie par rapport au pied réel (1 à 2 cm) pour rester lisible.
- Aucun lieu n'a de vraie plage de sable : le limon sec n'est qu'une bande étroite, souvent mêlée de galets et de mousse.
- Mémoire : environ 40 Mo de textures. Temps d'image non mesuré.

Références réelles : `docs/references/traces-au-sol.md`. Neige avant cette fusion : `docs/monde/neige.md`.
