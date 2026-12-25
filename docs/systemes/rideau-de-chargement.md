# Rideau de chargement

État au 22/12/2026. Commits `550146e`, `26c2206`. Direction : jeu et interface.

## Ce que ça fait

Entre deux scènes, un rideau sombre « Membrane » : une goutte qui respire, le nom de l'étape, une barre et un conseil (changé toutes les 7 s). Décision 72.

Utilisé pour l'eau, le menu, le globe, l'ouverture et la rive. Il reste au moins 0,8 s pour ne pas clignoter.

## Où est le code

- `godot/ui/loading_veil.gd` : le dessin et la liste `TIPS` des conseils ; fond `godot/ui/loading_water.gdshader`. Il étend `godot/bake/curtain.gd`.
- `godot/game/loading.gd` : `prefetch(path)` (lecture en fil) et `behind(paths, id, mots, build)`.
- `godot/game/game.gd` : les appels. Le voile du globe attend `planet_ready`, la fin du calcul de la planète.

## S'en servir

```gdscript
var veil := await _loading.behind([SCENE], &"nom", "Ce qui se passe…", func() -> void: construire())
veil.lift()
```

`build` peut attendre (`await`). Le rideau est rendu encore baissé : à l'appelant de le lever.

## Essai

`godot --path godot res://ui/loading_proof.tscn` : rideau figé à 40 %.

## Limites et non vérifié

- Relevé au commit `550146e` : la rive mettait environ 19,5 s à se construire, avec des gels de 3 à 8 s pendant lesquels le rideau ne bouge pas. Un découpage en étapes est en cours, pas commité.
- « La goutte bouge » seulement quand le moteur dessine des images.
- Vérifié par un parcours automatique, pas à la main. Durées non remesurées depuis.
