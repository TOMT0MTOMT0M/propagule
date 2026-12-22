extends SceneTree
## Captures de la rive d'un lieu, sans créature :
## `godot --path godot --script res://landscape/tools/sites_shot.gd -- --site=<id> --out=<dossier>
## [--views=rive,large,gite,pres]`

var _land: Node3D
var _den: Node3D
var _options := {}


func _init() -> void:
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=")
		_options[parts[0]] = parts[1] if parts.size() > 1 else ""
	_run.call_deferred()


func _run() -> void:
	var site: String = _options.get("site", "low_streets")
	_land = load("res://shore/landscape_stage.gd").new()
	root.add_child(_land)
	while not _land.is_built():
		await process_frame
	_land.settle(float(_options.get("time", "0.35")), 0.74)
	_den = load("res://shore/den.gd").new()
	root.add_child(_den)
	_den.build(_land)
	var climates: Dictionary = load("res://shore/shore_stage.gd").CLIMATES
	var sky: Node3D = _land.weather.sky
	sky.director.day = 195.0
	sky.set_site(climates.get(StringName(site), "anneau_muet"))
	sky.director.hour = float(_options.get("hour", "15"))
	sky.director.state.temperature = sky.director.base_temperature()
	sky.force(_options.get("sky", "clear"), true)
	var ground: Node3D = _land.ground
	var start := Vector2(ground.river_x(1.0) + ground.river_half(1.0) + 1.2, 1.0)
	var mouth: Vector2 = _den.mouth
	var den_eye: Vector2 = _den.place + mouth * 6.5 + mouth.orthogonal() * 3.0
	var views := {
		# Au départ, à hauteur d'animal un peu relevée, vers l'aval.
		"rive": [_eye(start + Vector2(3.5, 5.5), 2.4), _at(start + Vector2(-4.5, -14.0), 0.2), 62.0],
		"terre": [_eye(start + Vector2(-2.5, 2.0), 1.7), _at(start + Vector2(12.0, -6.0), 0.8), 62.0],
		"large": [_eye(start + Vector2(12.0, 36.0), 19.0), _at(start + Vector2(-8.0, -40.0), 0.0), 60.0],
		"gite": [Vector3(den_eye.x, _den.position.y + 1.9, den_eye.y), _den.position + Vector3.UP * 0.9, 58.0],
		"pres": [_eye(start + Vector2(-0.2, 0.3), 0.55), _at(start + Vector2(1.2, -2.6), 0.1), 52.0],
	}
	if _options.has("eye"):
		var e: PackedFloat64Array = (_options["eye"] as String).split_floats(",")
		views["libre"] = [_eye(Vector2(e[0], e[1]), e[2]), _at(Vector2(e[3], e[4]), e[5]), 60.0]
	var out: String = _options.get("out", "")
	DirAccess.make_dir_recursive_absolute(out)
	var camera: Camera3D = _land.walker.camera
	for name: String in (_options.get("views", "rive,large,gite") as String).split(","):
		var view: Array = views[name]
		camera.global_transform = Transform3D(Basis.IDENTITY, view[0]).looking_at(view[1])
		camera.fov = view[2]
		camera.make_current()
		for i in 110:
			await process_frame
		await RenderingServer.frame_post_draw
		var path := "%s/%s-%s.png" % [out, site, name]
		root.get_texture().get_image().save_png(path)
		print("SITES: saved " + path)
	quit()


## Point à `up` mètres au-dessus du sol ou de l'eau.
func _eye(at: Vector2, up: float) -> Vector3:
	var floor_: float = maxf(_land.ground.height(at.x, at.y), _land.water_level(at.y))
	return Vector3(at.x, floor_ + up, at.y)


func _at(at: Vector2, up: float) -> Vector3:
	return _eye(at, up)
