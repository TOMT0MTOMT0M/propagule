extends Node3D
## Banc des robes : des corps immobiles sur la vraie rive, photographiés en un seul lancement.
## `godot --path godot --fixed-fps 60 res://locomotion/skin_shot.tscn -- --out=<dossier>
## [--site=brine] [--hour=15] [--weather=clear] [--quality=2] [--only=heir,robe,runner,plunger]`
## Par corps : `<nom>-3m.png`, `<nom>-15m.png`, `<nom>-3m-wet.png`, et pour les mesures
## `<nom>-<3m|15m>-on.png` / `-off.png` (corps sans ombre portée, puis caché : la différence donne
## le masque). La ligne « SKIN: gpu » est le temps GPU de la vue à 3 m.

const Land := preload("res://shore/landscape_stage.gd")
const Stage := preload("res://shore/shore_stage.gd")
const Cast := preload("res://shore/shore_cast.gd")
const LivingSkin := preload("res://creature/scripts/living_skin.gd")
const Creature := preload("res://locomotion/creature.gd")
const Looks := preload("res://creature/scripts/skin_presets.gd")
const Robe := preload("res://editor/trame_robe.gd")

const HEADING_TURN := deg_to_rad(45.0)
## Angle, à l'horizontale, entre le soleil et la ligne corps -> caméra : soleil de côté.
const SUN_SIDE := deg_to_rad(55.0)
const FAUNA_SEEDS := {"runner": 7341, "plunger": 1913}

var options := {}
var land: Node3D
## Le corps montré : désigné comme joueur, il est toujours calculé en plein.
var player: Creature
var _camera: Camera3D
var _spot := Vector2.ZERO
var _toward := Vector2.RIGHT


func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=")
		options[parts[0]] = parts[1] if parts.size() > 1 else ""
	Engine.max_fps = 60
	var window := get_window()
	window.borderless = true
	window.size = Vector2i(1920, 1080)
	window.position = DisplayServer.screen_get_position()
	var bodies := _grow()
	land = Land.new()
	add_child(land)
	while not (land.is_built() and bodies.values().all(func(b: Creature) -> bool: return b.is_grown())):
		await get_tree().process_frame
	if land.has_method("set_quality"):
		land.set_quality(int(options.get("quality", "2")))
	land.settle(0.35, 0.74)
	_sky()
	land.walker.driven = false
	land.walker._body.visible = false
	_camera = land.walker.camera
	_camera.make_current()
	for i in 30:
		await get_tree().process_frame
	var sun := _sun()
	_find_spot(Vector2(sun.x, sun.z).normalized())
	print("SKIN: spot %s sun %s fov %.1f" % [_spot, sun, _camera.fov])
	await get_tree().physics_frame
	DirAccess.make_dir_recursive_absolute(options["out"])
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	var heading := atan2(_toward.x, _toward.y) + HEADING_TURN
	for title: String in bodies:
		await _show(title, bodies[title], heading)
	print("SKIN: done")
	get_tree().quit()


func _grow() -> Dictionary:
	var wanted := (options.get("only", "heir,robe,runner,plunger") as String).split(",")
	var out := {}
	var top := 0.0
	for title in wanted:
		var body := Creature.new()
		var recipe: PackedByteArray
		var look: Dictionary
		if title in ["heir", "robe"]:
			recipe = CreatureBody.sample(3)
			look = _look(3, CreatureBody.heir_size(0))
			look["heritage"] = {"beater": 1.0, "retort": 1.0, "garner": 1.0, "ember": 1.0}
			if title == "robe":
				var robe := {"tint": _rank(Robe.TINTS, "Roux"), "pattern": _rank(Robe.PATTERNS, "Taches")}
				Robe.apply(look, robe, CreatureBody.heir_size(0))
			body.species_seed = 11
		else:
			# Les deux genres comme la rive les fait : tirage, puis robe de `FaunaSim`.
			# L'Affût, tapi à ras de terre, ne se photographie pas ici : l'Aplomb posé au sol.
			var kind := 0 if title == "runner" else Cast.SKY
			var seed_of: int = FAUNA_SEEDS[title]
			if top == 0.0:
				var probe := CreatureBody.new()
				probe.load(CreatureBody.sample(3))
				top = probe.capabilities()["sprint"]
			var bounds: Vector2 = ClassDB.class_call_static("ShoreSim", "speed_bounds", kind, top)
			recipe = ClassDB.class_call_static(
				"FaunaSim", "hunter_body", kind, seed_of, bounds.x, bounds.y
			)
			if kind == 0:
				look = _look(5, Stage.HUNTER_SIZE)
			else:
				look = _look(Cast.BODIES[kind][1], Cast.BODIES[kind][2])
			look = Looks.dyed(look, ClassDB.class_call_static("FaunaSim", "hide", seed_of))
			look["organs"] = "hunter"
			body.species_seed = seed_of
		if body.grow(recipe, look):
			out[title] = body
	return out


## Les mêmes mises à l'échelle que `shore_stage.gd` `_look`.
func _look(index: int, size: float) -> Dictionary:
	var look := Looks.walker(index)
	for key: String in Looks.SIZES:
		if look["skin"].has(key):
			look["skin"][key] *= size
	if look.has("down_length"):
		look["down_length"] *= size
	return look


func _rank(list: Array, title: String) -> int:
	for i in list.size():
		if list[i]["name"] == title:
			return i + 1
	return 0


func _sky() -> void:
	var sky: Node3D = land.weather.sky
	sky.director.day = 195.0
	sky.set_site(Stage.CLIMATES.get(StringName(options.get("site", "brine")), "anneau_muet"))
	sky.director.hour = float(options.get("hour", "15"))
	sky.director.state.temperature = sky.director.base_temperature()
	sky.force(str(options.get("weather", "clear")), true)


## Vers le soleil : la lumière dirigée la plus forte.
func _sun() -> Vector3:
	var best := Vector3(1.0, 1.0, 0.0)
	var strength := 0.0
	for light: DirectionalLight3D in get_tree().root.find_children("*", "DirectionalLight3D", true, false):
		if light.visible and light.light_energy > strength:
			strength = light.light_energy
			best = light.global_basis.z
	return best.normalized()


## Un terrain plat, sec et dégagé, d'où l'on voit à 15 m, soleil de côté. `_toward` : du corps
## vers la caméra.
func _find_spot(sun: Vector2) -> void:
	var ground: Node3D = land.ground
	var home := Vector2(ground.river_x(1.0) + ground.river_half(1.0) + 3.0, 1.0)
	var best := INF
	for ring in range(0, 30):
		for spoke in 24:
			var at := home + Vector2.from_angle(TAU * spoke / 24.0) * ring * 1.5
			for side: float in [1.0, -1.0]:
				var way := sun.rotated(SUN_SIDE * side)
				var cost := _rough(at, way) + ring * 0.004
				if cost < best:
					best = cost
					_spot = at
					_toward = way
		if best < 0.12:
			break


func _rough(at: Vector2, way: Vector2) -> float:
	var ground: Node3D = land.ground
	var level: float = ground.height(at.x, at.y)
	if level < ground.water_y(at.y) + 0.15:
		return INF
	var cost := 0.0
	for i in range(-3, 16):
		var on := at + way * i
		if land.clear_of(on, 1.0 if i < 4 else 3.0) != on or ground.height(on.x, on.y) < ground.water_y(on.y):
			return INF
		var rise: float = ground.height(on.x, on.y) - level
		cost = maxf(cost, absf(rise) * (1.0 if i < 4 else 0.15))
	for turn in 8:
		var near := at + Vector2.from_angle(TAU * turn / 8.0) * 1.2
		cost = maxf(cost, absf(ground.height(near.x, near.y) - level))
	return cost


func _show(title: String, body: Creature, heading: float) -> void:
	add_child(body)
	body.setup(_spot, heading)
	player = body
	body.set_rain(0.0)
	_aim(body, 3.0)
	for i in 120:
		_step(body)
		await get_tree().process_frame
	var size := maxf(body.span(), 0.5)
	for far: float in [3.0, 15.0]:
		var tag := "%s-%dm" % [title, int(far)]
		_aim(body, far)
		await _wait(70)
		await _save(tag)
		if far == 3.0:
			await _gpu(title)
		_shadows(body, false)
		# Temps arrêté : l'herbe ne bouge plus entre la vue avec et la vue sans corps.
		Engine.time_scale = 0.0
		await _wait(30)
		await _save(tag + "-on")
		body.visible = false
		await _wait(30)
		await _save(tag + "-off")
		body.visible = true
		Engine.time_scale = 1.0
		_shadows(body, true)
	# Trempé tout de suite : la mouillure est posée, la pluie donnée la retient.
	body.soak = 1.0
	body.set_rain(1.0)
	_step(body)
	_aim(body, 3.0)
	await _wait(70)
	await _save(title + "-3m-wet")
	print("SKIN: %s at %s ground %.2f eye %s" % [title, body.global_position, land.ground.height(_spot.x, _spot.y), body.eye_point()])
	print("SKIN: %s span %.2f soak %.2f" % [title, size, body.soak])
	player = null
	remove_child(body)
	body.queue_free()


func _step(body: Creature) -> void:
	var at := body.motor.position
	body.wish = Vector2.ZERO
	body.wish_speed = 0.0
	body.water_level = land.water_level(at.y)
	body.bed_level = land.ground.height(at.x, at.y)
	body.advance(1.0 / 60.0)


## Caméra à `far` mètres du milieu du corps, un peu au-dessus, comme en jeu.
func _aim(body: Creature, far: float) -> void:
	var at := body.motor.position
	var middle := Vector3(at.x, land.ground.height(at.x, at.y) + body.plan.hip_height, at.y)
	var lift := deg_to_rad(14.0 if far < 5.0 else 9.0)
	var eye := middle + Vector3(_toward.x * cos(lift), sin(lift), _toward.y * cos(lift)) * far
	eye.y = maxf(eye.y, land.ground.height(eye.x, eye.z) + 0.4)
	_camera.global_transform = Transform3D(Basis.IDENTITY, eye).looking_at(middle)
	land.walker.global_position = Vector3(at.x, land.ground.height(at.x, at.y), at.y)


func _shadows(body: Node, cast: bool) -> void:
	for part: GeometryInstance3D in body.find_children("*", "GeometryInstance3D", true, false):
		if not cast:
			part.set_meta("shadow", part.cast_shadow)
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif part.has_meta("shadow"):
			part.cast_shadow = part.get_meta("shadow")


func _gpu(title: String) -> void:
	var rid := get_viewport().get_viewport_rid()
	var spent: Array[float] = []
	for i in 90:
		await get_tree().process_frame
		spent.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
	spent.sort()
	print("SKIN: gpu %s median %.3f ms" % [title, spent[spent.size() / 2]])


func _wait(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame
	# Le duvet se sème à part : jamais de photo d'un corps encore nu.
	while not LivingSkin.down_ready():
		await get_tree().process_frame


func _save(title: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [options["out"], title])
