# Sortie de l'eau : le sillage

Mis à jour le 23/12/2026. Retour à [la vue d'ensemble](README.md).

`godot/audio/ambience/wake_sound.gd` habille la séquence où l'on ne voit qu'un mouvement flou sous la surface et son sillage qui file vers la berge. Nœud autonome : il ne dépend pas de la rive.

```gdscript
var wake := preload("res://audio/ambience/wake_sound.gd").new(); add_child(wake)  # tôt
wake.start()
wake.set_progress(t)    # à chaque image : 0 au large, 1 à la berge ; set_speed(0..1) facultatif
wake.landfall()         # le contact avec la terre
wake.stop()             # seulement si la séquence est coupée
```

## Ce qu'on entend

- Une boucle d'eau fendue (froissement fin, petites bulles) et des remous isolés.
- En approchant : de −30 à −24 dB, filtre de 1,3 à 4,2 kHz, remous de toutes les 1,3 s à toutes les 0,45 s.
- `landfall()` : la boucle s'éteint en une fraction de seconde, un clapot sur la vase (−20 dB), quelques gouttes, puis le silence. Ne rien jouer par-dessus pendant une à deux secondes.

`is_ready()` dit si les sons sont calculés (au premier lancement, cela prend un moment) ; avant, `start()` est accepté et la boucle entre dès qu'elle est prête, mais un `landfall()` resterait muet.

## Limites

- Pas écouté, mesuré seulement. Pas encore branché dans le jeu.
- Aucun panoramique ni position : le sillage sonne au centre.
- Passe par le bus `World` (−3,5 dB), donc très discret : sur le maître, la crête est d'environ −26 dBFS. Si l'ambiance de la rive joue en même temps, elle peut le couvrir ; baisser son vent ou remonter `LOOP_DB`.

Preuve : `godot --headless --path godot -s res://audio/ambience/wake_proof.gd -- --out=<dossier>`.
