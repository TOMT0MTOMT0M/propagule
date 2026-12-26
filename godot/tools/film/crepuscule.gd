extends "res://tools/film/monde.gd"
## La caméra libre de `monde.gd`, avec un ciel qui suit le soleil à chaque image : pour tout plan où
## l'heure avance vite. Le jeu ne redessine le soleil du ciel que tous les 0,6° (`SKY_STEP`,
## `shore/day_light.gd`) : invisible en jeu, où l'heure est lente, mais ici il sauterait d'un disque
## entier deux fois par seconde. Même calcul, même lumière.
## Options et lignes `FILM:` de `monde.gd` ; sans `--hour`, l'heure va de 0,95 à 1,1 (coucher).
## À lancer comme le dit `docs/technique/cameras-et-bancs.md` : par le jeton de fenêtre et avec un
## `APPDATA` à part, jamais celui de Tom.
##
##   godot --path godot --windowed --resolution 960x540 --fixed-fps 60 \
##     --script res://tools/film/crepuscule.gd -- --fresh --seed=1 --no-music --no-herds \
##     --at=10640,15030 --hour=0.95 --hour2=1.1 --secondes=4 \
##     --cles="0:-40,-45,2.45,297,2,50;4:-73,-63,7.6,300,1.3,50"


func _fill() -> void:
	if not _options.has("hour"):
		_options.merge({"hour": "0.95", "hour2": "1.1"})


func _stand(t: float, delta: float, hour: float) -> void:
	_world._light._seen = INF
	super(t, delta, hour)
