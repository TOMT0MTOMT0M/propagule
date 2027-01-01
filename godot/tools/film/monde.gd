extends SceneTree
## Une caméra libre dans le monde ouvert : elle passe par des clés, sans à-coup, à une heure fixée.
## Sans option : vue fixe de 6 s vers l'est, au lieu de naissance.
## À lancer comme le dit `docs/technique/cameras-et-bancs.md` : par le jeton de fenêtre et avec un
## `APPDATA` à part, jamais celui de Tom.
##
##   godot --path godot --windowed --resolution 960x540 --fixed-fps 60 \
##     --script res://tools/film/monde.gd -- --fresh --seed=1 --no-music --no-herds \
##     --at=7823,13243 --hour=0.6 --secondes=4 \
##     --cles="0:-8.5,-14.7,0.6,331,12,50;2.2:-13.5,-23.4,3,333,9,50;4:-17,-29.4,6.5,335,7,50"
##
##   --at=<x>,<y>     le point du monde (m) d'où se comptent les clés ; défaut : lieu de naissance
##   --cles=<clé>;…   « instant (s):est,sud,haut,cap,angle,champ » : est et sud en m depuis `--at`,
##                    haut en m au-dessus du sol, cap 0 au nord et 90 à l'est, angle vers le haut et
##                    champ vertical en degrés. Le chemin passe par chaque clé.
##   --cible=<est>,<sud>,<haut>   la caméra regarde ce point (m depuis `--at`, haut au-dessus du
##                    sol) ; le cap et l'angle des clés sont ignorés
##   --secondes=<s>   durée ; défaut : l'instant de la dernière clé, ou 6 s s'il n'y en a qu'une
##   --hour=0.4       0 à 1 jour, 1 à 2 crépuscule, 2 nuit, 2,3 à 3 aube ; --hour2 : à la fin
##   --joueur         le corps du joueur reste visible, posé en `--at`
##   --attente=2      secondes laissées à l'image pour se poser avant `DEBUT`
##   --image=<png>    une seule image, à la première clé, au lieu d'un film : `FILM: IMAGE <png>`, puis quitte.
##                    L'heure des shaders y est toujours la même (`CLOCK`) : le vent est au même point d'un
##                    lancement à l'autre, deux images se comparent. C'est `scripts/vue-monde.sh`.
##   --essai=<nom>,…  drapeaux d'un lot en cours, admis tels quels : `--essai=leaf-shade --leaf-shade=off`
##   --weather=sec    sec, pluie, neige ou crue : un temps figé ; sans elle, celui du lieu et de l'heure
## Lus par le monde : --seed, --site, --fresh, --no-music, --no-herds, --no-woods…
## (liste entière : `SCENERY` et `PLACE`, `prise.gd`). Toute autre option est refusée. Le monde est
## toujours neuf : la partie gardée n'est ni lue ni écrite.
## Écrit `FILM: DEBUT <image>` et `FILM: FIN <image>`, ou `FILM: FAIL <raison>`, puis quitte.

## Durée d'une vue fixe (s), sans `--secondes`.
const STILL := 6.0
const Take := preload("res://tools/film/prise.gd")
const Clock := preload("res://landscape/tools/open_grass_film.gd")
## L'heure des shaders (s) d'une image seule, puis les images laissées au lissage temporel.
const CLOCK := 400.0
const LEAD := 120

var _take: Take
var _options := {}
var _world: Node3D
var _keys: Array[PackedFloat32Array] = []
var _at := Vector2.ZERO


func _init() -> void:
	_run.call_deferred()


## Les options admises et leur forme (`prise.gd`).
func _rules() -> Dictionary:
	var out := {
		"cles": ["cles"],
		"cible": ["suite", 3, -1.0e5, 1.0e5],
		"secondes": ["nombre", 0.1, 600],
		"hour": Take.HOUR,
		"hour2": Take.HOUR,
		"joueur": ["drapeau"],
		"attente": ["nombre", 0, 60],
		"image": ["texte"],
		"weather": ["choix", "sec", "pluie", "neige", "crue"],
	}
	# Les drapeaux d'un lot, nommés exprès, passent tels quels au jeu : `--essai=leaf-shade --leaf-shade=off`.
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--essai="):
			out["essai"] = ["texte"]
			for title in argument.trim_prefix("--essai=").split(","):
				out[title] = ["texte"]
	return out.merged(Take.SCENERY).merged(Take.PLACE)


## Valeurs d'une caméra fille, posées quand rien n'est dit.
func _fill() -> void:
	pass


func _run() -> void:
	_take = Take.new(self, _rules())
	if _take.failed:
		return
	_options = _take.options
	_fill()
	if _options.has("image"):
		# Sans barre de titre : avec elle, l'image perd vingt lignes.
		root.borderless = true
		root.size = Vector2i(1920, 1080)
	_world = _take.open_world()
	while not _world.is_open:
		await process_frame
	# Tenu fermé : le monde n'avance plus seul et ne s'enregistre plus.
	_world.is_open = false
	_at = Vector2(_world.place_mm()) / 1000.0
	if _options.has("at"):
		var place := _take.numbers("at", [])
		_at = Vector2(place[0], place[1])
	for key in Take.keys(str(_options.get("cles", "0:0,0,1.6,90,-2,55"))):
		# La hauteur devient absolue : la caméra ne suit pas les bosses entre deux clés.
		key[3] += _ground(_at + Vector2(key[1], key[2]))
		_keys.append(key)
	if not _options.has("joueur"):
		_world.player.visible = false
	var usual := _keys[-1][0] if _keys[-1][0] > 0.0 else STILL
	var length := float(_options.get("secondes", usual))
	var hour := float(_options.get("hour", "0.4"))
	var hour2 := float(_options.get("hour2", str(hour)))
	_world._life._layer.visible = false
	# La musique se pose au montage.
	for bus: StringName in [&"Score", &"Music"]:
		if AudioServer.get_bus_index(bus) >= 0:
			AudioServer.set_bus_mute(AudioServer.get_bus_index(bus), true)
	# À la première place, tout le sol et tous les arbres, puis le temps que l'image se pose.
	var tries := 0
	var woods: Variant = _world.land.woods
	while (
		tries < 2 or not _world.land.ground.is_whole() or (woods != null and not woods.is_settled())
	):
		_stand(0.0, 0.0, hour)
		tries += 1
		await process_frame
		if tries > 6000:
			_take.fail("le sol ou les arbres ne se posent pas")
			return
	for i in int(float(_options.get("attente", "2")) * 60.0):
		_stand(0.0, 1.0 / 60.0, hour)
		await process_frame
	print(
		(
			"FILM: %d bêtes debout, place %s, %s images par seconde"
			% [_world._herds._beasts.size(), _at, Engine.get_frames_per_second()]
		)
	)
	if _options.has("image"):
		await _still(hour)
		return
	var frames := roundi(length * 60.0)
	_take.expect(frames)
	print("FILM: DEBUT %d" % Engine.get_process_frames())
	for i in frames:
		_stand(i / 60.0, 1.0 / 60.0, lerpf(hour, hour2, float(i) / frames))
		await process_frame
	print("FILM: FIN %d" % Engine.get_process_frames())
	quit()


## Une image, l'heure des shaders amenée à `CLOCK` en une seule longue image, puis le temps du lissage.
func _still(hour: float) -> void:
	Engine.time_scale = 0.0
	await process_frame
	await process_frame
	var now: float = await Clock.shader_time(root)
	if now >= CLOCK:
		_take.fail("l'heure des shaders a passé %d s (%.1f)" % [CLOCK, now])
		return
	await process_frame
	# Ce saut d'horloge n'est pas de l'attente : sans cela, le monde renonce (open_world.gd, `_lose_patience`).
	_world._shut_for = -INF
	Engine.time_scale = (CLOCK - now) * 60.0
	await process_frame
	Engine.time_scale = 0.0
	# Le décalage du lissage temporel suit le numéro de l'image : même rang d'un lancement à l'autre.
	while Engine.get_frames_drawn() % 64 != 0:
		await process_frame
	Engine.time_scale = 1.0
	for i in LEAD:
		_stand(0.0, 1.0 / 60.0, hour)
		await process_frame
	await RenderingServer.frame_post_draw
	var seen := root.get_texture().get_image()
	print("FILM: horloge %.3f" % await Clock.shader_time(root))
	if seen.save_png(str(_options.image)) != OK:
		_take.fail("image non écrite")
		return
	print("FILM: IMAGE %s" % _options.image)
	quit()


## Hauteur du sol à cette place du monde (m).
func _ground(at: Vector2) -> float:
	var ground: Node3D = _world.land.ground
	var local: Vector2 = at - Vector2(ground.anchor) * _world.STEP
	return ground.height(local.x, local.y)


func _stand(t: float, delta: float, hour: float) -> void:
	var here := _along(t)
	var next := _along(t + 0.1)
	var ground: Node3D = _world.land.ground
	var local: Vector2 = _at + Vector2(here[1], here[2]) - Vector2(ground.anchor) * _world.STEP
	var eye := Vector3(local.x, maxf(here[3], ground.height(local.x, local.y) + 0.25), local.y)
	var motor: Object = _world.player.motor
	if not _options.has("joueur"):
		motor.position = local
		_world.player.body.shift_to(local)
	_world.land.walker.global_position = Vector3(local.x, ground.height(local.x, local.y), local.y)
	var camera: Camera3D = _world.land.walker.camera
	var view := Basis.from_euler(Vector3(deg_to_rad(here[5]), -deg_to_rad(here[4]), 0.0))
	camera.global_transform = Transform3D(view, eye)
	if _options.has("cible"):
		var aim := _take.numbers("cible", [])
		var spot := _at + Vector2(aim[0], aim[1])
		var seen: Vector2 = spot - Vector2(ground.anchor) * _world.STEP
		camera.look_at(Vector3(seen.x, _ground(spot) + aim[2], seen.y))
	camera.fov = here[6]
	_world._light.apply(hour)
	_world._herds.night = _world._light.night
	_world._sea.follow(local)
	if _world.land.woods != null:
		_world.land.woods.follow(eye)
	_world._herds.follow(delta)
	ground.follow(local, Vector2(next[1] - here[1], next[2] - here[2]) * 10.0, delta)
	_world._listen(delta)
	_world._lakes.follow(local)


## Le chemin à cet instant : une courbe qui passe par chaque clé, sans à-coup, arrêtée aux deux
## bouts.
func _along(t: float) -> PackedFloat32Array:
	var last := _keys.size() - 1
	if last == 0 or t <= _keys[0][0]:
		return _keys[0]
	if t >= _keys[last][0]:
		return _keys[last]
	var i := 0
	while _keys[i + 1][0] < t:
		i += 1
	var a := _keys[i]
	var b := _keys[i + 1]
	var span := b[0] - a[0]
	var u := (t - a[0]) / span
	var out := PackedFloat32Array([t])
	for k in range(1, 7):
		var from := (b[k] - _keys[maxi(i - 1, 0)][k]) / (b[0] - _keys[maxi(i - 1, 0)][0]) * span
		var to: float = (
			(_keys[mini(i + 2, last)][k] - a[k]) / (_keys[mini(i + 2, last)][0] - a[0]) * span
		)
		out.append(
			(
				(2 * u ** 3 - 3 * u * u + 1) * a[k]
				+ (u ** 3 - 2 * u * u + u) * from
				+ (3 * u * u - 2 * u ** 3) * b[k]
				+ (u ** 3 - u * u) * to
			)
		)
	return out
