# Rideau de chargement

État au 22/12/2026. Commits `550146e`, `26c2206`. Direction : jeu et interface.

## Ce que ça fait

Entre deux scènes, un rideau sombre « Membrane » : une goutte qui respire, le nom de l'étape, une barre et un conseil (changé toutes les 7 s). Décision 72.

Utilisé pour l'eau, le menu, le globe, l'ouverture, la rive et le monde ouvert (`godot/game/open_door.gd`). Il reste au moins 0,8 s pour ne pas clignoter.

## Où est le code

- `godot/ui/loading_veil.gd` : le dessin et la liste `TIPS` des conseils ; fond `godot/ui/loading_water.gdshader`. Il étend `godot/bake/curtain.gd`.
- `godot/game/loading.gd` : `prefetch(path)` (lecture en fil) et `behind(paths, id, mots, build)`.
- `godot/game/game.gd` : les appels. Le voile du globe attend `planet_ready`, la fin du calcul de la planète.
- `godot/game/passage.gdshader` : l'image du passage vers la rive ou le monde ouvert quand l'Étiage ne le montre pas : on monte du fond vers la surface, puis l'air s'ouvre en rond. Posé par `godot/game/passage.gd`. `rise` (0 au fond, 1 sous la surface) suit `climb` ; `opening` (0 fermé, 1 ouvert) suit `surface`, appelé pour la rive seulement.

## S'en servir

```gdscript
var veil := await _loading.behind([SCENE], &"nom", "Ce qui se passe…", func() -> void: construire())
veil.lift()
```

`build` peut attendre (`await`). Le rideau est rendu encore baissé : à l'appelant de le lever.

## Essai

`godot --path godot res://ui/loading_proof.tscn` : rideau figé à 40 %.

## Limites et non vérifié

- Relevé au commit `550146e` : la rive mettait environ 19,5 s à se construire, avec des gels de 3 à 8 s pendant lesquels le rideau ne bouge pas. Le découpage en étapes est fait depuis (`STAGES`, `landscape_proof.gd`) ; le monde ouvert s'en sert aussi (`build_steps`, `open_world.gd`). Gels non remesurés.
- « La goutte bouge » seulement quand le moteur dessine des images.
- Deux conseils parlent encore de la rive et de « la chasseuse » (`TIPS`).
- Vérifié par un parcours automatique, pas à la main. Durées non remesurées depuis.
