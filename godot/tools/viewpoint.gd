extends SceneTree
## Point de vue nommé (barreau 5 de l'échelle de preuve) : la rive seule, à un lieu, une heure
## et une météo fixés, UNE image en pleine qualité, puis fermeture. Les mêmes points de vue
## servent aux paires avant/après et aux images montrées à Tom.
## Lancé par `scripts/vue.sh`. Arguments après `--` :
##   `--view=depart|pre|rive|bord|versant|travers|rocher|m2|m20|m200|ruine|gite|voute`
##   (défaut `depart`), `--out=<png>` ; plusieurs vues séparées par des virgules : `--dir=<dossier>`
##   à la place de `--out`, une image par vue, même lieu chargé une seule fois ; `--size=1280x720`,
##   `--site=<lieu>` (lu par le paysage), `--hour=15`, `--weather=clear`, `--quality=2`
##   (1 moyen, 2 élevé, 3 ultra), `--light=0` (moment de la journée de jeu : 0 jour, 1 crépuscule,
##   2 nuit, 3 aube ; `off` : paysage nu, comme avant le 23/12), `--frames=90` (images attendues avant la prise).
## D'après le script de prises de vue de `dir-monde` (sol étiré, 22/12/2026).

var _land: Node3D
var _options := {}
var _light: RefCounted


func _init() -> void:
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=")
		_options[parts[0]] = parts[1] if parts.size() > 1 else ""
	_run.call_deferred()


func _run() -> void:
	Engine.max_fps = 60
	root.borderless = true
	var size: PackedStringArray = str(_options.get("size", "1920x1080")).split("x")
	root.size = Vector2i(int(size[0]), int(size[1]))
	var site: String = _options.get("site", "brine")
	_land = load("res://shore/landscape_stage.gd").new()
	root.add_child(_land)
	while not _land.is_built():
		await process_frame
	if _land.has_method("set_quality"):
		_land.set_quality(int(_options.get("quality", "2")))
	_land.settle(0.35, 0.74)
	var sky: Node3D = _land.weather.sky
	sky.director.day = 195.0
	var climates: Dictionary = load("res://shore/shore_stage.gd").CLIMATES
	sky.set_site(climates.get(StringName(site), "anneau_muet"))
	sky.director.hour = float(_options.get("hour", "15"))
	sky.director.state.temperature = sky.director.base_temperature()
	sky.force(str(_options.get("weather", "clear")), true)
	_land.walker.driven = false
	var ground: Node3D = _land.ground
	var start := Vector2(ground.river_x(1.0) + ground.river_half(1.0) + 1.2, 1.0)
	var near := _steepest(start, 25.0, 0.45)
	var side: Vector2 = near.down.orthogonal()
	# Chaque vue : œil, cible, champ, corps du joueur visible.
	var views := {
		"depart":
		[_eye(start + Vector2(0.6, 0.3), 1.1), _eye(start + Vector2(1.6, -3.5), 0.0), 58.0, false],
		"pre":
		[_eye(start + Vector2(3.0, 4.0), 1.6), _eye(start + Vector2(6.0, -12.0), 0.3), 58.0, true],
		"rive":
		[
			_eye(Vector2(ground.river_x(1.0) + ground.river_half(1.0) + 2.2, 1.0), 1.0),
			_eye(Vector2(ground.river_x(-2.5) + ground.river_half(-2.5) + 0.1, -2.5), 0.0),
			58.0,
			false,
		],
		"bord":
		[
			_eye(Vector2(ground.river_x(1.0) + ground.river_half(1.0) + 0.9, 1.0), 0.55),
			_eye(Vector2(ground.river_x(-0.2) + ground.river_half(-0.2) + 0.2, -0.2), 0.0),
			58.0,
			false,
		],
		"versant": _slope_view(near, 3.0, 1.2),
		"travers": [_eye(near.at + side * 3.0, 1.0), _eye(near.at - side * 2.0, 0.0), 58.0, false],
		"rocher":
		[
			_eye(start + Vector2(3.5, 5.5), 2.4),
			_eye(start + Vector2(-4.5, -14.0), 0.2),
			62.0,
			false
		],
	}
	# Planche des textures : le regard se pose à 2 m, 20 m et 200 m, toujours au même endroit.
	views["m2"] = _look_at_distance(start + Vector2(0.4, 0.0), Vector2(0.35, -1.0), 2.0, 1.1, 50.0)
	views["m20"] = _look_at_distance(
		start + Vector2(0.4, 0.0), Vector2(0.35, -1.0), 20.0, 1.8, 50.0
	)
	views["m200"] = _look_at_distance(
		start + Vector2(0.4, 0.0), Vector2(0.1, -1.0), 200.0, 7.0, 50.0
	)
	var wanted: PackedStringArray = str(_options.get("view", "depart")).split(",", false)
	if "ruine" in wanted:
		var ruin: Vector3 = _land._remains.ruin_spot
		var spot := Vector2(ruin.x, ruin.z)
		views["ruine"] = [
			_eye(spot + Vector2(0.2, 3.6), 1.3), _eye(spot + Vector2(1.6, -2.0), 0.7), 58.0, false
		]
	if "gite" in wanted or "voute" in wanted:
		var den: Node3D = load("res://shore/den.gd").new()
		_land.add_child(den)
		den.build(_land)
		den.daylight(0.0)
		var out_way := Vector3(den.mouth.x, 0.0, den.mouth.y)
		var at: Vector3 = den.position
		views["gite"] = [
			at + out_way * 1.5 + Vector3.UP * 0.8,
			at - out_way * 1.5 + Vector3.UP * 0.85,
			75.0,
			false
		]
		views["voute"] = [
			at + out_way * 0.6 + Vector3.UP * 0.5,
			at - out_way * 0.9 + Vector3.UP * 1.9,
			75.0,
			false
		]
	for one in wanted:
		if not views.has(one):
			push_error("viewpoint: unknown view '%s' (known: %s)" % [one, ", ".join(views.keys())])
			quit(1)
			return
	# La lumière du vrai jeu (exposition, balance des blancs, nuit) : `day_light.gd`, que seule la rive pose.
	if _options.get("light", "0") != "off":
		for i in 40:
			await process_frame
		_light = load("res://shore/day_light.gd").new(_land)
		_light.take_day()
		_light.apply(float(_options.get("light", "0")))
	for one in wanted:
		var out: String = _options.get("out", "")
		if _options.has("dir"):
			out = "%s/%s-%s.png" % [_options["dir"], site, one]
		await _take(one, views[one], out)
	quit()


func _take(wanted: String, view: Array, out: String) -> void:
	_land.walker._body.visible = view[3]
	var camera: Camera3D = _land.walker.camera
	camera.global_transform = Transform3D(Basis.IDENTITY, view[0]).looking_at(view[1])
	camera.fov = view[2]
	camera.make_current()
	for i in int(_options.get("frames", "90")):
		await process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(out.get_base_dir())
	var code := root.get_texture().get_image().save_png(out)
	print(
		(
			"VIEW: %s site %s hour %s weather %s quality %s -> %s (%s)"
			% [
				wanted,
				_options.get("site", "brine"),
				_options.get("hour", "15"),
				_options.get("weather", "clear"),
				_options.get("quality", "2"),
				out,
				"saved" if code == OK else "error %d" % code,
			]
		)
	)


## Œil à `up` m du sol, regard posé sur le sol à `reach` m de l'œil (distance vraie, pas au sol).
func _look_at_distance(from: Vector2, way: Vector2, reach: float, up: float, fov: float) -> Array:
	var eye := _eye(from, up)
	var target := _eye(from + way.normalized() * sqrt(maxf(reach * reach - up * up, 0.01)), 0.0)
	return [eye, target, fov, false]


func _steepest(from: Vector2, reach: float, limit: float) -> Dictionary:
	var ground: Node3D = _land.ground
	var best := {"slope": 0.0, "at": from, "down": Vector2.RIGHT}
	for i in range(-90, 91):
		for j in range(-90, 91):
			var at := from + Vector2(i, j) * reach / 90.0
			if ground.height(at.x, at.y) < ground.water_y(at.y) + 0.8:
				continue
			if ground.sample(at.x, at.y).w > limit:
				continue
			var extra: Vector4 = ground.sample_extra(at.x, at.y)
			var slope := Vector2(extra.x, extra.y)
			if slope.length() > best.slope and slope.length() < 1.3:
				best = {"slope": slope.length(), "at": at, "down": -slope.normalized()}
	return best


func _slope_view(spot: Dictionary, back: float, up: float) -> Array:
	var top: Vector2 = spot.at
	var down: Vector2 = spot.down
	var eye := _eye(top + down * back + down.orthogonal() * back * 0.25, 0.3)
	var target := _eye(top, 0.0)
	eye.y = maxf(eye.y, target.y + up * 0.3)
	return [eye, target, 55.0, false]


func _eye(at: Vector2, up: float) -> Vector3:
	return Vector3(at.x, maxf(_land.ground.height(at.x, at.y), _land.water_level(at.y)) + up, at.y)
