extends Node3D
## Preuve météo. Touches : 1 clair, 2 nuageux, 3 couvert, 4 pluie, 5 tempête, 6 orage, 7 neige, 8 brouillard,
## 9 brume du matin, 0 éclaircie après la pluie. A aurore, E étoile filante, P pluie d'étoiles, M météorite,
## H halo, R arc-en-ciel, F fonte, N jour ou nuit, T une heure de plus, V temps libre (climat du site),
## C site suivant, Espace éclair. Flèches : tourner et avancer. Échap : quitter.
## Arguments après `--` : `--tour`, `--shots=dossier` (captures et coûts puis sortie), `--only=nom`.

const Weather := preload("weather_director.gd")
const Ground := preload("test_ground.gd")
const Tracks := preload("tracks.gd")
const Climate := preload("climate.gd")
const Globals := preload("globals.gd")

const VIEW := [Vector3(1.0, 1.9, 8.6), Vector3(-0.3, 0.55, 0.0), 62.0]
const SKY := [Vector3(1.0, 1.7, 9.0), Vector3(0.2, 4.6, 0.0), 75.0]

## nom, site, jour, heure, temps, vue, événement
const SCENES := [
	["clair", "rues_basses", 120.0, 16.2, "clear", VIEW, ""],
	["pluie", "rues_basses", 120.0, 15.0, "precip", VIEW, ""],
	["pluie-flaques", "rues_basses", 120.0, 15.0, "precip", [Vector3(2.2, 0.75, 4.6), Vector3(0.8, -0.15, 1.0), 50.0], ""],
	["tempete", "rues_basses", 300.0, 15.0, "storm", VIEW, ""],
	["orage", "marais_affaisse", 200.0, 18.0, "thunder", [Vector3(1.0, 1.7, 9.0), Vector3(0.0, 2.6, 0.0), 70.0], "bolt"],
	["neige-chute", "mare_de_fonte", 330.0, 11.0, "precip", VIEW, ""],
	["neige-tempete", "mare_de_fonte", 330.0, 11.0, "storm", VIEW, ""],
	["neige-traces", "anneau_muet", 20.0, 9.5, "clear", [Vector3(2.6, 1.25, 5.4), Vector3(0.2, -0.1, 1.8), 52.0], "tracks"],
	["neige-fonte", "anneau_muet", 75.0, 13.0, "clear", VIEW, "melt"],
	["brouillard", "nappe_irisee", 290.0, 11.0, "fog", VIEW, ""],
	["brume-matin", "rues_basses", 120.0, 6.4, "fog", [Vector3(-3.0, 3.4, 11.0), Vector3(5.0, 0.0, -4.0), 62.0], "morning"],
	["arc-en-ciel", "rues_basses", 100.0, 17.2, "cloudy", SKY, "rainbow"],
	["halo", "mare_de_fonte", 100.0, 9.0, "clear", SKY, "halo"],
	["aurore", "mare_de_fonte", 340.0, 23.5, "clear", SKY, "aurora"],
	["etoile-filante", "rues_basses", 224.0, 23.0, "clear", SKY, "shooting_star"],
	["pluie-etoiles", "rues_basses", 224.0, 0.5, "clear", SKY, "meteor_shower"],
	["meteorite-chute", "rues_basses", 150.0, 20.0, "clear", [Vector3(1.0, 2.2, 11.0), Vector3(-0.5, 2.6, -3.0), 68.0], "meteorite"],
	["meteorite-impact", "rues_basses", 150.0, 20.0, "clear", VIEW, "impact"],
	["meteorite-cratere", "rues_basses", 150.0, 17.0, "clear", [Vector3(2.0, 2.6, 5.0), Vector3(-0.5, 0.2, -2.0), 55.0], "crater"],
]

var weather: Node3D = Weather.new()
var director: Node
var renderer: Node3D
var ground := Ground.new()
var tracks := Tracks.new()
var camera := Camera3D.new()
var _label := Label.new()
var _walk := 0.0
var _left_foot := false
var _walking := true
var _heading := 0.0


func _ready() -> void:
	Globals.ensure()
	add_child(ground)
	ground.build()
	tracks.setup(Vector3(0, 0, Ground.SIZE))
	add_child(camera)
	camera.current = true
	camera.far = 900.0
	# Même anticrénelage que le paysage.
	get_viewport().scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2
	get_viewport().scaling_3d_scale = 0.77
	weather.automatic = false
	weather.hour = 16.2
	weather.day = 120.0
	add_child(weather)
	director = weather.director
	renderer = weather.renderer
	renderer.ground_height = ground.height
	director.basins = ground.basins()
	renderer.crater_formed.connect(_on_crater)
	director.puddle_formed.connect(func(at: Vector3, liters: float) -> void: print("WEATHER: puddle_formed %v %.0f L" % [at, liters]))
	director.thunder.connect(func(distance: float, _l: float) -> void: print("WEATHER: thunder %.0f m" % distance))
	director.storm_started.connect(func(kind: String) -> void: print("WEATHER: storm_started " + kind))
	director.rare_event.connect(func(id: StringName, _d: Dictionary) -> void: print("WEATHER: rare_event " + id))
	_aim(VIEW)
	director.force("clear", true)
	var ui := CanvasLayer.new()
	add_child(ui)
	ui.add_child(_label)
	_label.position = Vector2(24, 20)
	_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	var shots := ""
	var only := ""
	var tour := false
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--shots="):
			shots = argument.trim_prefix("--shots=")
		elif argument.begins_with("--only="):
			only = argument.trim_prefix("--only=")
		elif argument == "--tour":
			tour = true
	if not shots.is_empty():
		_capture(shots, only)
	elif tour:
		_tour()


func _aim(view: Array) -> void:
	camera.position = view[0]
	camera.look_at(view[1])
	camera.fov = view[2]


func _on_crater(at: Vector3, radius: float) -> void:
	var crater := Vector4(at.x, at.z, radius, 1.0 if radius > 0.0 else 0.0)
	for material: ShaderMaterial in ground.crater_materials:
		material.set_shader_parameter("crater", crater)
	_heat = 1.0 if radius > 0.0 else 0.0


func _process(delta: float) -> void:
	var s: RefCounted = director.state
	# Les braises s'éteignent en une minute.
	_heat = maxf(_heat - delta / 60.0, 0.0)
	ground.ground_material.set_shader_parameter("crater_heat", _heat)
	ground.ground_material.set_shader_parameter("snow_sun", renderer.snow_tint())
	if _walking and (s.snow_depth > 0.02 or s.wetness > 0.6):
		_walk += delta
		if _walk > 0.45:
			_walk = 0.0
			_step()
	tracks.refill(delta, s.snowfall * 0.02 + (0.03 if s.rain > 0.3 else 0.001))
	var move := Input.get_axis("ui_down", "ui_up")
	var turn := Input.get_axis("ui_right", "ui_left")
	if move != 0.0 or turn != 0.0:
		camera.rotate_y(turn * delta)
		camera.position += -camera.global_basis.z * Vector3(1, 0, 1) * move * delta * 4.0
		camera.position.y = ground.height(camera.position.x, camera.position.z) + 1.7
	if _label.visible:
		var play: Dictionary = director.gameplay()
		_label.text = "%s  |  %s  |  %02d h %02d  |  %.0f °C  |  vent %.0f m/s\nneige %.0f cm  flaques %.0f %%  sol glissant %.0f %%  vue %.0f m  coût du froid x%.2f  eaux à boire %d" % [director.site, director.kind, int(director.hour), int(fposmod(director.hour, 1.0) * 60.0), s.temperature, s.wind_speed, s.snow_depth * 100.0, s.puddle * 100.0, play.slippery * 100.0, play.visibility_m, play.energy_cost, play.drinkable.size()]


## Un marcheur invisible à quatre pattes : ses empreintes traversent le premier plan.
var _paw := 0.0
var _heat := 0.0


func _step() -> void:
	_paw = fposmod(_paw + 0.34, 9.0)
	_left_foot = not _left_foot
	_print_at(_paw)


func _print_at(along: float) -> void:
	var at := Vector2(3.8 - along * 0.62, 4.6 - along * 0.6 - sin(along * 0.7) * 0.5)
	var way := Vector2(-0.62, -0.6).normalized()
	var side := way.orthogonal() * (0.16 if int(along / 0.34) % 2 == 0 else -0.16)
	tracks.stamp(at + side, way.angle(), Vector2(0.14, 0.095))


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		return
	var key := event as InputEventKey
	var digit := key.physical_keycode - KEY_0
	if digit >= 0 and digit <= 9:
		_weather(["after", "clear", "cloudy", "overcast", "precip", "storm", "thunder", "snow", "fog", "mist"][digit])
		return
	match key.keycode:
		KEY_A:
			director.hour = 23.5
			director.site = "mare_de_fonte"
			director.force("clear", true)
			_aim(SKY)
			director.rare_event.emit(&"aurora", {})
		KEY_E:
			director.rare_event.emit(&"shooting_star", {})
		KEY_P:
			director.hour = 0.5
			director.force("clear", true)
			_aim(SKY)
			director.rare_event.emit(&"meteor_shower", {})
		KEY_M:
			renderer.clear_crater()
			director.rare_event.emit(&"meteorite", {"at": Vector3(-0.5, ground.height(-0.5, -2.0), -2.0)})
		KEY_H:
			director.hour = 9.0
			director.site = "mare_de_fonte"
			director.force("clear", true)
			_face(1.0)
			director.rare_event.emit(&"halo", {})
		KEY_R:
			_weather("after")
		KEY_F:
			director.state.temperature = 6.0
			director.minutes_per_second = 0.0 if director.minutes_per_second > 0.0 else 30.0
		KEY_N:
			director.hour = 15.0 if director.sun_direction().y < 0.0 else 23.0
		KEY_T:
			director.hour = fposmod(director.hour + 1.0, 24.0)
		KEY_V:
			director.automatic = not director.automatic
			director.minutes_per_second = 2.0 if director.automatic else 0.0
		KEY_C:
			var sites: Array = Climate.SITES.keys()
			director.site = sites[(sites.find(director.site) + 1) % sites.size()]
			director.force(director.kind, true)
		KEY_SPACE:
			director.strike(director.listener + Vector3(-300, 0, -900))
		KEY_ESCAPE:
			get_tree().quit()


func _weather(wanted: String) -> void:
	_aim(VIEW)
	match wanted:
		"snow":
			director.site = "mare_de_fonte"
			director.force("precip", true)
		"mist":
			director.hour = 6.4
			director.force("fog", true)
		"after":
			director.site = "rues_basses"
			director.hour = 17.2
			director.force("precip", true)
			director.force("cloudy", true)
			director.state.rain = 0.0
			_face(-1.0)
			director.rare_event.emit(&"rainbow", {})
		_:
			if director.site in ["mare_de_fonte", "anneau_muet"]:
				director.site = "rues_basses"
			director.force(wanted, true)


func _wait(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame


## Met en place une scène de la liste, sans transition.
func _stage(entry: Array) -> void:
	renderer.clear_events()
	renderer.clear_crater()
	var s: RefCounted = director.state
	s.wetness = 0.0
	s.puddle = 0.0
	s.snow_depth = 0.0
	s.ice = 0.0
	s.river_rise = 0.0
	director.flash = 0.0
	director.site = entry[1]
	director.day = entry[2]
	director.hour = entry[3]
	director.force(entry[4], true)
	_aim(entry[5])
	tracks.setup(Vector3(0, 0, Ground.SIZE))
	_walking = false
	match entry[6]:
		"tracks":
			s.snow_depth = 0.11
			s.temperature = -8.0
			for i in 26:
				_print_at(i * 0.34)
		"melt":
			s.snow_depth = 0.045
			s.temperature = 4.0
			s.wetness = 0.9
			s.puddle = 0.45
		"morning":
			s.wetness = 0.5
			s.puddle = 0.4
			s.cloud = 0.25
		"rainbow":
			_face(-1.0)
			s.wetness = 0.9
			s.puddle = 0.7
			director.rare_event.emit(&"rainbow", {})
		"halo":
			_face(1.0)
			s.cloud = 0.3
			s.snow_depth = 0.1
			director.rare_event.emit(&"halo", {})
		"aurora":
			s.snow_depth = 0.12
			s.cloud = 0.1
			director.rare_event.emit(&"aurora", {})
		"meteor_shower":
			s.cloud = 0.05
			director.rare_event.emit(&"meteor_shower", {})
		"shooting_star":
			s.cloud = 0.05


## Tourne la caméra vers le soleil (1) ou à l'opposé (-1) : halo et arc-en-ciel en dépendent.
func _face(side: float) -> void:
	var sun: Vector3 = director.sun_direction()
	var flat := Vector3(sun.x, 0.0, sun.z).normalized() * side
	camera.position = Vector3(0.0, 1.9, 0.0) - flat * 9.0
	camera.position.y = ground.height(camera.position.x, camera.position.z) + 1.8
	camera.look_at(camera.position + flat * 10.0 + Vector3(0.0, 3.2, 0.0))
	camera.fov = 78.0


func _tour() -> void:
	while true:
		for entry: Array in SCENES:
			if entry[6] in ["impact", "crater"]:
				continue
			_stage(entry)
			_walking = true
			print("WEATHER: tour " + entry[0])
			match entry[6]:
				"shooting_star":
					for i in 5:
						director.rare_event.emit(&"shooting_star", {})
						await get_tree().create_timer(1.6).timeout
				"meteorite":
					director.rare_event.emit(&"meteorite", {"at": Vector3(-0.5, ground.height(-0.5, -2.0), -2.0)})
					await get_tree().create_timer(10.0).timeout
				"bolt":
					for i in 3:
						director.strike(director.listener + Vector3(-60.0 + i * 90.0, 0, -300.0 - i * 400.0))
						await get_tree().create_timer(3.0).timeout
				_:
					await get_tree().create_timer(9.0).timeout


func _capture(folder: String, only: String) -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	_label.visible = false
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var window := get_window()
	window.borderless = true
	window.size = Vector2i(1920, 1080)
	window.position = DisplayServer.screen_get_position()
	var view := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(view, true)
	for entry: Array in SCENES:
		if not only.is_empty() and not entry[0] in only.split(","):
			continue
		_stage(entry)
		await _wait(150)
		var spot := Vector3(-0.5, ground.height(-0.5, -2.0), -2.0)
		match entry[6]:
			"bolt":
				director.strike(director.listener + Vector3(-70, 0, -520))
				await _wait(1)
				director.flash = 0.75
			"shooting_star":
				director.rare_event.emit(&"shooting_star", {})
				await get_tree().create_timer(0.7).timeout
			"meteorite":
				director.rare_event.emit(&"meteorite", {"at": spot})
				await get_tree().create_timer(1.9).timeout
			"impact":
				director.rare_event.emit(&"meteorite", {"at": spot})
				await get_tree().create_timer(3.1).timeout
			"crater":
				director.rare_event.emit(&"meteorite", {"at": spot})
				await get_tree().create_timer(9.0).timeout
		await RenderingServer.frame_post_draw
		var image := get_viewport().get_texture().get_image()
		var path := "%s/%s.png" % [folder, entry[0]]
		if image.save_png(path) != OK:
			push_error("WEATHER: cannot write " + path)
		print("WEATHER: saved %s gpu %.2f ms" % [path, await _gpu(view)])
	if only.is_empty() or "bench" in only.split(","):
		await _bench(view)
	get_tree().quit()


func _gpu(view: RID) -> float:
	var times: Array[float] = []
	for i in 90:
		await RenderingServer.frame_post_draw
		times.append(RenderingServer.viewport_get_measured_render_time_gpu(view))
	times.sort()
	return times[times.size() / 2]


## Coût d'un effet : temps GPU avec, puis sans, dans la même scène (médiane de 90 images).
func _bench(view: RID) -> void:
	var cases := [
		["pluie : traits", "pluie", func(on: bool) -> void: renderer.rain_node.visible = on],
		["pluie : impacts", "pluie", func(on: bool) -> void: renderer.splash_node.visible = on],
		["rideaux", "pluie", func(on: bool) -> void:
			for node in renderer.curtains:
				node.visible = on],
		["gouttes objectif", "pluie", func(on: bool) -> void: renderer.lens.visible = on],
		["neige : 3 couches", "neige-chute", func(on: bool) -> void:
			for node in renderer.snow_nodes:
				node.visible = on],
		["brouillard volumétrique", "brouillard", func(on: bool) -> void: renderer.environment.volumetric_fog_enabled = on],
	]
	for case: Array in cases:
		for entry: Array in SCENES:
			if entry[0] == case[1]:
				_stage(entry)
		await _wait(120)
		var with_it := await _gpu(view)
		# Le rendu remet la visibilité à chaque image : on le fige le temps de la mesure.
		renderer.set_process(false)
		case[2].call(false)
		await _wait(10)
		var without := await _gpu(view)
		renderer.set_process(true)
		print("WEATHER: cost %s : %.2f ms (%.2f avec, %.2f sans)" % [case[0], with_it - without, with_it, without])
	# Effets de matière : même scène, même vue, les globaux remis à zéro pour la mesure « sans ».
	for pair: Array in [["sol mouillé, flaques, ronds", "pluie", ["wx_wetness", "wx_puddle", "wx_rain"]], ["couche de neige et traces", "neige-traces", ["wx_snow", "wx_snow_depth"]], ["aurore", "aurore", []]]:
		for entry: Array in SCENES:
			if entry[0] == pair[1]:
				_stage(entry)
		await _wait(150)
		director.set_process(false)
		renderer.set_process(false)
		renderer.rain_node.visible = false
		renderer.splash_node.visible = false
		renderer.lens.visible = false
		for node in renderer.curtains:
			node.visible = false
		await _wait(10)
		var with_it := await _gpu(view)
		for global: String in pair[2]:
			Globals.put(global, 0.0)
		if pair[2].is_empty():
			renderer.sky_material.set_shader_parameter("aurora", 0.0)
		await _wait(30)
		var without := await _gpu(view)
		director.set_process(true)
		renderer.set_process(true)
		print("WEATHER: cost %s : %.2f ms (%.2f avec, %.2f sans)" % [pair[0], with_it - without, with_it, without])
