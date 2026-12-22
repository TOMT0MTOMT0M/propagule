extends SceneTree
## Captures du ciel dans l'eau (essai) :
## `godot --path godot --script res://landscape/tools/night_water_shot.gd -- --site=<id> --out=<dossier>
## --views=mare,lune,aurore,jour,soleil,couvert,pluie,nuit-couverte [--boost=1]`
## `--boost=1` : la nuit avec les valeurs de lumière proposées à `shore/day_light.gd`.

const DayLight := preload("res://shore/day_light.gd")

var _land: Node3D
var _options := {}


func _init() -> void:
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=")
		_options[parts[0]] = parts[1] if parts.size() > 1 else ""
	_run.call_deferred()


func _run() -> void:
	root.borderless = true
	root.size = Vector2i(1920, 1080)
	root.position = DisplayServer.screen_get_position()
	var site: String = _options.get("site", "low_streets")
	_land = load("res://shore/landscape_stage.gd").new()
	root.add_child(_land)
	while not _land.is_built():
		await process_frame
	_land.settle(0.35, 0.74)
	_land.walker.visible = true
	var climates: Dictionary = load("res://shore/shore_stage.gd").CLIMATES
	var sky: Node3D = _land.weather.sky
	sky.director.day = 195.0
	sky.set_site(climates.get(StringName(site), "anneau_muet"))
	sky.director.hour = 15.0
	sky.director.state.temperature = 11.0
	var light := DayLight.new(_land)
	var out: String = _options.get("out", "")
	DirAccess.make_dir_recursive_absolute(out)
	var camera: Camera3D = _land.walker.camera
	for name: String in (_options.get("views", "lune") as String).split(","):
		var rainy := name == "pluie"
		_land.weather.apply("pluie" if rainy else "sec")
		if name == "couvert":
			sky.director.state.cloud = 0.92
			RenderingServer.global_shader_parameter_set("wx_cloud", 0.92)
			_land._on_weather({"wx_cloud": 0.92, "wx_rain": 0.0, "wx_snow": 0.0, "wx_river": 0.0})
		light.take_day()
		var night := name in ["mare", "lune", "aurore", "nuit-couverte"]
		var hour := 2.0 if night else 0.0
		if name == "nuit-couverte":
			sky.director.state.cloud = 0.85
			RenderingServer.global_shader_parameter_set("wx_cloud", 0.85)
		light.apply(hour)
		if name == "mare":
			RenderingServer.global_shader_parameter_set("wx_cloud", 0.0)
			RenderingServer.global_shader_parameter_set("wx_wind", Vector3(0.3, 0.0, 0.0))
			sky.director.state.cloud = 0.0
			sky.director.state.wind_speed = 0.3
		if night and _options.has("boost"):
			# Le SDFGI remplace la lumière ambiante de nuit : coupé, les valeurs du jeu suffisent presque.
			var air: Environment = _land._environment
			air.sdfgi_enabled = false
			air.ambient_light_energy = 1.8
			if name == "aurore":
				air.ambient_light_color = DayLight.NIGHT_AIR.lerp(Color(0.30, 0.80, 0.60), 0.5)
		var dome: ShaderMaterial = _land._dome
		var moon := Basis.from_euler(
			Vector3(deg_to_rad(-DayLight.MOON.x), PI + deg_to_rad(DayLight.MOON.y), 0.0)
		).z
		dome.set_shader_parameter("moon_dir", moon)
		dome.set_shader_parameter("night", light.night)
		dome.set_shader_parameter(
			"night_gain", 1.0 / _land._environment.background_energy_multiplier
		)
		dome.set_shader_parameter("aurora", 1.0 if name == "aurore" else 0.0)
		var to_sun: Vector3 = light._way(light.height_at(hour), DayLight.DUSK_TURN)
		var way := Vector3(0.0, 0.0, -1.0)
		var z := 6.0
		var up := 1.5
		var pitch := -0.04
		if name in ["mare", "lune", "nuit-couverte"]:
			way = Vector3(moon.x, 0.0, moon.z).normalized()
			pitch = -0.02 if name != "mare" else -0.035
		elif name in ["soleil", "couvert", "pluie"]:
			way = Vector3(to_sun.x, 0.0, to_sun.z).normalized()
			pitch = -0.12
		elif name == "aurore":
			pitch = 0.04
		var ground: Node3D = _land.ground
		var lake: Vector2 = load("res://landscape/place.gd").get_value("round")
		if lake.x > 0.0:
			z = lake.y
		var centre := Vector3(ground.river_x(z), _land.water_level(z) + up, z)
		var eye := centre - way * 3.0
		camera.global_transform = Transform3D(Basis.IDENTITY, eye).looking_at(
			eye + way * 10.0 + Vector3.UP * pitch * 10.0
		)
		camera.fov = 68.0
		camera.make_current()
		for i in 150:
			await process_frame
		await RenderingServer.frame_post_draw
		var path := "%s/%s-%s%s.png" % [out, site, name, "-eclairci" if _options.has("boost") else ""]
		root.get_texture().get_image().save_png(path)
		print("NIGHTWATER: saved " + path)
		for i in 3:
			await process_frame
		await RenderingServer.frame_post_draw
		if name == "lune":
			root.get_texture().get_image().save_png("%s/%s-%s-b.png" % [out, site, name])
	quit()
