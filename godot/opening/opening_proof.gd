extends Node2D
## Séquence d'ouverture : de la planète de la partie à une cellule, en un seul mouvement,
## puis le joueur prend la main. Rien n'est joué ici : la fin est la scène de la phase cellule.
## Jusqu'à la brume, l'image est la planète du satellite (`planet_stage.gd`) ; dessous, le bord de
## l'eau (`world.gdshader`). Le temps n'avance pas tant que la planète se calcule.
##
## Arguments après `--` : `--at=S` démarre à S secondes, `--seed=`, `--site=<id>`,
## `--profile` écrit le coût par acte.
## Échap, Entrée, Espace ou A (manette) : passer à l'éveil.

signal finished

const WORLD_SHADER := preload("res://opening/world.gdshader")
const DROP_SHADER := preload("res://opening/drop.gdshader")
const WaveGenerator := preload("res://opening/ocean/wave_generator.gd")
const WaveCascade := preload("res://opening/ocean/wave_cascade_parameters.gd")
const DATA := "res://opening/data/%s.res"
const CELL_SCENE := "res://scenes/cell_proof.tscn"
const GAME_FONTS := "res://ui/fonts.gd"
const WORLD_SCRIPT := "res://game/game_world.gd"
const Soundtrack := preload("res://audio/ambience/opening_soundtrack.gd")

## Le point d'arrivée est le site choisi (`place.gd`). On arrive vers -Z ; la terre est vers +X.
const Place := preload("res://landscape/place.gd")
const Sites := preload("res://globe/sites.gd")
const PlanetStage := preload("res://opening/planet_stage.gd")
const Caption := preload("res://ui/caption.gd")
const DURATION := 60.0
const WAKE_AT := 54.5
const HAND_OVER_AT := 57.0
const BEATS: Array[float] = [51.6, 53.2, 54.6]

## Au coeur de la brume, le bord de l'eau prend la place de la planète entre ces deux instants.
## Ensuite, la planète ne sert plus.
const CROSSING := Vector2(34.0, 34.4)
## La brume se forme, puis se défait.
const BANK := [29.0, 32.0, 35.9, 38.0]
## Entre les bancs, une brume égale : venue une fois dedans, elle s'éclaircit sans se reprendre.
const FILL := [33.7, 34.0, 34.5, 35.9]
## Le jour se lève entre ces instants, de la première hauteur du soleil à la seconde (degrés).
const DAWN := Vector2(4.0, 25.0)
const SUN := Vector2(-27.0, 7.5)

## Secondes, altitude (km), piqué, cap (degrés), droite, arrière (km), focale (degrés).
## Un seul vol : la planète et le bord de l'eau le suivent tous les deux, dans le même repère.
const FLIGHT: Array[Array] = [
	[0.0, 17.0, -90.0, 0.0, 0.0, 0.0, 32.0],
	[7.0, 13.6, -85.0, 0.0, 0.0, 1.0, 34.0],
	[13.0, 8.8, -73.0, 0.0, -0.1, 2.6, 38.0],
	[18.0, 5.0, -57.0, 0.0, -0.3, 3.8, 43.0],
	[23.0, 3.1, -40.0, 0.0, -0.5, 4.3, 48.0],
	[27.0, 1.95, -29.0, 0.0, -0.6, 3.6, 51.0],
	[30.0, 1.10, -20.0, 2.0, -0.5, 2.4, 52.0],
	[33.0, 0.50, -12.0, 8.0, -0.32, 1.10, 52.0],
	[36.0, 0.165, -7.0, 8.0, -0.20, 0.32, 50.0],
	[38.5, 0.026, -3.0, 5.0, -0.13, -0.04, 46.0],
	[41.0, 0.0024, 0.0, 4.0, -0.10, -0.19, 42.0],
	[60.0, 0.0019, 2.5, 4.0, -0.10, -0.20, 40.0],
]
## Le film part de la dernière altitude du globe, entre ces bornes (km).
const START := Vector2(15.0, 26.0)
## Début, fin, texte. Trois lignes, pas une de plus.
const LINES: Array[Array] = [
	[4.0, 8.5, "Une planète, longtemps après ses bâtisseurs."],
	[9.4, 17.2, "Plus aucune lumière. L'eau, elle, est restée."],
	[48.6, 53.2, "Dans une seule goutte, quelque chose attend."],
]
## Secondes, distance au centre de la goutte, en rayons : on y entre à 1.
const APPROACH: Array[Array] = [
	[38.5, 350.0],
	[41.5, 11.0],
	[44.0, 2.9],
	[46.6, 1.0],
	[48.2, 0.25],
]
## Trains de vagues : côté du carreau (m), vent (m/s). À garder en phase avec `TILES`.
const SWELLS: Array[Vector2] = [Vector2(97.0, 7.5), Vector2(31.0, 5.5), Vector2(9.7, 4.5)]
## Fin de chaque acte, pour la mesure.
const ACTS := {
	"espace": 13.0,
	"descente": 26.0,
	"nuages": 31.0,
	"surface": 41.0,
	"goutte": 48.1,
	"microscope": 57.0,
	"jeu": 60.0,
}

## Scène montrée dans la goutte : la partie y met la sienne avant d'ajouter l'ouverture.
var cell_scene := CELL_SCENE
var time := 0.0

var _far := SubViewport.new()
var _world := ColorRect.new()
var _drop := ColorRect.new()
var _pond := SubViewport.new()
var _game := TextureRect.new()
var _caption := Label.new()
var _caption_font := FontVariation.new()
var _cell: Node
var _waves: Node
var _wave_list: Array[WaveCascade] = []
var _sea_shift := Texture2DArrayRD.new()
var _sea_slope := Texture2DArrayRD.new()
## La planète, tant qu'on la voit ou qu'on l'attend.
var _stage: PlanetStage
var _flight := FLIGHT.duplicate(true)
var _wait: Caption
var _clock := 0.0
var _done := false
var _profile := false
var _costs := {}


func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--at="):
			time = float(argument.trim_prefix("--at="))
		elif argument == "--profile":
			_profile = true
	_pond.size = Vector2i(get_viewport_rect().size)
	_pond.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_pond)
	_cell = load(cell_scene).instantiate()
	_pond.add_child(_cell)
	# Sa vie dépend de nous jusqu'à l'éveil : voir `_wake_cell`.
	_cell.set_process(false)

	_world.material = _material(WORLD_SHADER)
	add_child(_far)
	_far.add_child(_world)
	_drop.material = _material(DROP_SHADER)
	_drop.material.set_shader_parameter("behind", _far.get_texture())
	_drop.material.set_shader_parameter("cell_view", _pond.get_texture())
	add_child(_drop)
	_setup_planet()
	_game.texture = _pond.get_texture()
	_game.hide()
	add_child(_game)
	_setup_ground()
	_setup_waves()
	_setup_caption()
	if _profile:
		for viewport: Viewport in [get_viewport(), _pond, _far]:
			RenderingServer.viewport_set_measure_render_time(viewport.get_viewport_rid(), true)
	seek(time)
	# La bande son suit `time` toute seule.
	add_child(Soundtrack.new())


func _process(delta: float) -> void:
	if _done:
		return
	_clock += delta
	if _held(delta):
		return
	time += delta
	_wake_cell(delta)
	if _waves != null and time > 26.0 and time < 48.1:
		# Le temps ralentit à l'approche de la goutte : elle reste suspendue.
		_waves.update(delta * lerpf(1.0, 0.12, smoothstep(39.0, 42.5, time)), _wave_list)
	_apply()
	if _profile:
		_measure()
	if time >= DURATION:
		_finish()


func _unhandled_input(event: InputEvent) -> void:
	if _done or time >= WAKE_AT - 1.0:
		return
	if event.is_action_pressed("ui_accept") or event.is_action_pressed("ui_cancel"):
		seek(WAKE_AT - 1.0)
		get_viewport().set_input_as_handled()


## Saute à un instant de la séquence.
func seek(to: float) -> void:
	time = to
	_apply()


## Le temps du film avance : la planète est là, ou il n'en faut pas.
func is_flying() -> bool:
	return _stage == null or _stage.done


func shows_planet() -> bool:
	return _stage != null and _stage.done


## Le sol de la planète est arrivé tout entier (captures).
func is_settled() -> bool:
	return _stage == null or _stage.settled()


func _material(shader: Shader) -> ShaderMaterial:
	var made := ShaderMaterial.new()
	made.shader = shader
	return made


## Le site : `--site=<id>`, sinon celui que la partie a posé (rang dans `sites.gd`), sinon le lieu
## caché s'il vient d'être trouvé sur le globe.
func _site() -> StringName:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--site="):
			return StringName(argument.trim_prefix("--site="))
	if ResourceLoader.exists(WORLD_SCRIPT):
		var number: int = load(WORLD_SCRIPT).launch.get("site", 0)
		if number > 0 and number <= Sites.ALL.size():
			return StringName(Sites.ALL[number - 1]["id"])
	return load("res://globe/globe_proof.gd").last_chosen


func _setup_ground() -> void:
	var there := Place.opening(_site())
	var values := {}
	for title: String in ["sand", "rock", "moss"]:
		values[title + "_map"] = load(DATA % title)
	for key: String in ["ground", "leaf", "sea", "woods", "rocks", "snow", "hills", "lake", "marsh", "shallow", "clouds", "ruins", "round"]:
		values["site_" + key] = there[key]
	_feed(_world, values)
	_feed(_drop, values)


## Graine de la planète : celle de la partie, sinon `--seed=`, sinon celle que l'eau s'est donnée.
func _seed() -> int:
	if ResourceLoader.exists(WORLD_SCRIPT):
		var launch: Dictionary = load(WORLD_SCRIPT).launch
		if launch.has("seed"):
			return int(launch["seed"])
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--seed="):
			return int(argument.trim_prefix("--seed="))
	if cell_scene != CELL_SCENE and _cell.has_method("seed_text"):
		return int(_cell.call("seed_text"))
	return 1


## Reprend la planète du globe, ou en commence une. Le film court n'en veut pas.
func _setup_planet() -> void:
	if time >= CROSSING.y:
		PlanetStage.drop()
		return
	_stage = PlanetStage.take(_seed())
	_stage.size = Vector2i(get_viewport_rect().size)
	add_child(_stage)
	_world.material.set_shader_parameter("planet_view", _stage.get_texture())
	if _stage.done:
		_start_flight()
		return
	_wait = Caption.new()
	var words := Label.new()
	words.text = "La planète se forme…"
	words.theme_type_variation = &"CardTitle"
	words.add_theme_font_size_override("font_size", 26)
	_wait.add_line(words)
	_wait.position = get_viewport_rect().size * 0.5
	add_child(_wait)
	_wait.set_density(0.42)
	_wait.set_dark(true)


## Tant que la planète se calcule, les étoiles tournent et le temps du film attend.
func _held(delta: float) -> bool:
	if _stage == null or _stage.done:
		return false
	_stage.advance(delta)
	_wait.modulate.a = 0.72 + 0.28 * sin(_clock * 2.4)
	_stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_drop.material.set_shader_parameter("fade", smoothstep(0.0, 1.5, _clock))
	if _stage.done:
		_start_flight()
	return not _stage.done


func _start_flight() -> void:
	if _wait != null:
		_wait.queue_free()
		_wait = null
	if not _stage.there:
		return
	_stage.settle_on(_site())
	if _stage.last_look.has("high"):
		_flight[0][1] = clampf(_stage.last_look["high"] / 1000.0, START.x, START.y)


## La planète est passée : sa mémoire est rendue.
func _leave_planet() -> void:
	if _wait != null:
		_wait.queue_free()
		_wait = null
	if _stage != null:
		_stage.queue_free()
		_stage = null
		print("OPENING: planet freed at %.1f s" % time)


## Houle par FFT sur la carte graphique. Sans elle, le shader garde ses vagues simples.
func _setup_waves() -> void:
	if RenderingServer.get_rendering_device() == null:
		return
	for i in SWELLS.size():
		var cascade := WaveCascade.new()
		cascade.tile_length = Vector2.ONE * SWELLS[i].x
		cascade.wind_speed = SWELLS[i].y
		cascade.wind_direction = 65.0 + 14.0 * i
		cascade.fetch_length = 60.0
		cascade.swell = 0.7
		cascade.spread = 0.35
		cascade.whitecap = 0.35
		cascade.foam_amount = 3.0
		cascade.spectrum_seed = Vector2i(2200 + 71 * i, 6200 - 37 * i)
		cascade.time = 120.0 + PI * i
		_wave_list.append(cascade)
	_waves = WaveGenerator.new()
	_waves.map_size = 256
	add_child(_waves)
	_waves.init_gpu(SWELLS.size())
	_waves.update(0.02, _wave_list)
	_sea_shift.texture_rd_rid = _waves.descriptors[&"displacement_map"].rid
	_sea_slope.texture_rd_rid = _waves.descriptors[&"normal_map"].rid
	var values := {"sea_shift": _sea_shift, "sea_slope": _sea_slope, "sea_ready": true}
	_feed(_world, values)
	_feed(_drop, values)


func _setup_caption() -> void:
	_caption_font.base_font = ThemeDB.fallback_font
	# La police des titres du jeu, si l'interface la fournit.
	if ResourceLoader.exists(GAME_FONTS):
		_caption_font.base_font = load(GAME_FONTS).face(&"CardTitle")
	_caption.add_theme_font_override("font", _caption_font)
	_caption.add_theme_color_override("font_color", Color(0.96, 0.97, 0.95))
	# Une ombre diffuse suffit à la lecture : aucun bandeau derrière le texte.
	_caption.add_theme_color_override("font_shadow_color", Color(0.0, 0.02, 0.03, 0.34))
	_caption.add_theme_constant_override("shadow_offset_x", 0)
	_caption.add_theme_constant_override("shadow_offset_y", 2)
	_caption.add_theme_constant_override("shadow_outline_size", 20)
	add_child(_caption)


## Endormie, la cellule vit au ralenti ; au dernier battement, le temps reprend son cours.
func _wake_cell(delta: float) -> void:
	if time < 44.0 or not _cell.has_method("_process"):
		return
	if time >= WAKE_AT + 0.8:
		if not _cell.is_processing():
			_cell.set_process(true)
		return
	var pace := 0.06 + 0.94 * smoothstep(WAKE_AT - 0.2, WAKE_AT + 0.8, time)
	_cell.call("_process", delta * pace)


func _apply() -> void:
	var screen := get_viewport_rect().size
	_size_world(screen)
	_drop.size = screen
	_game.size = screen
	var pose := _pose(time)
	# Au ras de l'eau, le regard flotte un peu, comme porté par la houle.
	var swell := smoothstep(36.0, 41.0, time) * 0.00025 * sin(time * 0.9)
	var altitude := pow(10.0, pose[0]) + swell
	# On part de la nuit ; le jour se lève sur la rive pendant la descente.
	var dawn := deg_to_rad(lerpf(SUN.x, SUN.y, smoothstep(DAWN.x, DAWN.y, time)))
	var shared := {
		"cam": Vector3(pose[3], altitude, pose[4]),
		"view_basis": Basis.from_euler(Vector3(deg_to_rad(pose[1]), deg_to_rad(-pose[2]), 0.0)),
		"sun_dir": Vector3(sin(0.2) * cos(dawn), sin(dawn), -cos(0.2) * cos(dawn)),
		"clock": time,
		"tan_half": tan(deg_to_rad(pose[5]) * 0.5),
		"exposure": 0.46,
		"cloud_volume": 1.0 - smoothstep(0.8, 1.6, altitude),
	}
	_feed(_world, shared)
	_feed(_drop, shared)
	_show_planet(shared, pose[5], smoothstep(-0.07, 0.07, sin(dawn)))
	_feed_drop()
	var seen := time < 48.1
	_far.render_target_update_mode = (
		SubViewport.UPDATE_ALWAYS if seen else SubViewport.UPDATE_DISABLED
	)
	_drop.visible = time < HAND_OVER_AT + 0.3
	_game.visible = not _drop.visible
	# La cellule n'apparaît qu'à 48,2 s : inutile de la dessiner bien avant.
	if time >= 47.6:
		_pond.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_show_caption(screen)


## La planète jusqu'à la brume, puis plus rien d'elle.
func _show_planet(shared: Dictionary, fov: float, day: float) -> void:
	var crossed := smoothstep(CROSSING.x, CROSSING.y, time)
	var mist := smoothstep(BANK[0], BANK[1], time) * (1.0 - smoothstep(BANK[2], BANK[3], time))
	var fill := smoothstep(FILL[0], FILL[1], time) * pow(1.0 - smoothstep(FILL[2], FILL[3], time), 2.0)
	_feed(_world, {"crossed": crossed, "bank_power": mist, "bank_fill": 0.45 * fill})
	_drop.material.set_shader_parameter("untouched", float(crossed <= 0.0))
	if crossed >= 1.0:
		_leave_planet()
	elif _stage != null and _stage.done:
		_stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		_stage.show_film(
			shared["cam"], shared["view_basis"], shared["sun_dir"], day, fov, time,
			get_process_delta_time()
		)


## Nuages et relief coûtent cher : le décor est rendu plus petit, puis agrandi. Les changements
## tombent dans les nuages et sous le flou de mise au point, où ils ne se voient pas.
## La cible garde sa taille : la réallouer en plein vol ferait un à-coup.
func _size_world(screen: Vector2) -> void:
	var part := 1.0
	if time > 41.8:
		part = 0.5
	elif time > CROSSING.y:
		part = 0.67
	var full := Vector2i(screen)
	if _far.size != full:
		_far.size = full
	var used := Vector2(Vector2i(screen * part))
	_world.size = used
	_world.material.set_shader_parameter("pixel", Vector2.ONE / used)
	_drop.material.set_shader_parameter("behind_part", used.y / screen.y)


func _feed_drop() -> void:
	var drop_far := pow(10.0, _track(APPROACH, time, 1))
	var scale_in := smoothstep(47.6, 53.4, time)
	var values := {
		"drop_far": drop_far,
		"drop_aim": Vector2(0.16, 0.05) * (1.0 - smoothstep(41.0, 45.5, time)),
		# Une fois dans la goutte, le point revient sur le paysage.
		"bokeh": 0.030 * smoothstep(40.5, 44.0, time) * (1.0 - smoothstep(44.8, 46.0, time)),
		"micro": smoothstep(46.2, 48.0, time),
		"zoom": 9.0 * smoothstep(43.0, 53.6, time) + 0.12 * (time - 43.0),
		"cell_scale": pow(2.0, -3.4 * (1.0 - scale_in)),
		"cell_seen": smoothstep(48.2, 50.4, time),
		"wake": smoothstep(WAKE_AT, WAKE_AT + 2.2, time),
		"beat": _beat(),
		"fade": smoothstep(0.3, 3.5, time),
	}
	_feed(_drop, values)


func _feed(node: ColorRect, values: Dictionary) -> void:
	for key: String in values:
		node.material.set_shader_parameter(key, values[key])


func _beat() -> float:
	for start in BEATS:
		if time >= start and time < start + 1.3:
			return (time - start) / 1.3
	return 0.0


## La phrase monte doucement en se resserrant, puis s'efface sur place.
func _show_caption(screen: Vector2) -> void:
	var seen := 0.0
	var arrived := 1.0
	for line: Array in LINES:
		var alpha := smoothstep(line[0], line[0] + 1.1, time)
		alpha *= 1.0 - smoothstep(line[1] - 1.0, line[1], time)
		if alpha > seen:
			seen = alpha
			_caption.text = line[2]
			arrived = 1.0 - pow(1.0 - clampf((time - line[0]) / 2.2, 0.0, 1.0), 3.0)
	_caption.modulate.a = seen
	var height := maxi(int(screen.y * 0.047), 22)
	_caption.add_theme_font_size_override("font_size", height)
	_caption_font.spacing_glyph = roundi(height * lerpf(0.13, 0.025, arrived))
	_caption.size = Vector2(screen.x, 0.0)
	_caption.position = Vector2(screen.x * 0.075, screen.y * 0.82 + (1.0 - arrived) * height * 0.45)


func _pose(at: float) -> Array[float]:
	var pose: Array[float] = []
	for axis in range(1, 7):
		pose.append(_track(_flight, at, axis))
	return pose


## Courbe lisse (Hermite) entre des clés `[secondes, ...]`. La première valeur, une distance,
## s'interpole en puissances de dix : la vitesse apparente reste constante.
func _track(keys: Array[Array], at: float, axis: int) -> float:
	var k := 0
	while k < keys.size() - 2 and at >= keys[k + 1][0]:
		k += 1
	var span: float = keys[k + 1][0] - keys[k][0]
	var u := clampf((at - keys[k][0]) / span, 0.0, 1.0)
	var u2 := u * u
	var u3 := u2 * u
	var value := (2.0 * u3 - 3.0 * u2 + 1.0) * _key(keys, k, axis)
	value += (u3 - 2.0 * u2 + u) * _slope(keys, k, axis) * span
	value += (3.0 * u2 - 2.0 * u3) * _key(keys, k + 1, axis)
	value += (u3 - u2) * _slope(keys, k + 1, axis) * span
	return value


func _key(keys: Array[Array], k: int, axis: int) -> float:
	var value: float = keys[k][axis]
	return log(value) / log(10.0) if axis == 1 else value


## Pente nulle aux extrémités et aux sommets : la courbe ne dépasse jamais ses clés.
func _slope(keys: Array[Array], k: int, axis: int) -> float:
	if k == 0 or k == keys.size() - 1:
		return 0.0
	var here := _key(keys, k, axis)
	var before: float = (here - _key(keys, k - 1, axis)) / (keys[k][0] - keys[k - 1][0])
	var after: float = (_key(keys, k + 1, axis) - here) / (keys[k + 1][0] - keys[k][0])
	if before * after <= 0.0:
		return 0.0
	return 2.0 * before * after / (before + after)


func _finish() -> void:
	_done = true
	_leave_planet()
	_free_waves()
	_far.queue_free()
	_drop.queue_free()
	_caption.queue_free()
	for act: String in _costs:
		var list: PackedFloat64Array = _costs[act]
		list.sort()
		var worst := list[int(list.size() * 0.99)]
		print("OPENING: %s gpu %.2f ms median, %.2f p99" % [act, list[list.size() / 2], worst])
	print("OPENING: hand over")
	finished.emit()


func _exit_tree() -> void:
	_free_waves()


func _free_waves() -> void:
	if _waves == null:
		return
	_sea_shift.texture_rd_rid = RID()
	_sea_slope.texture_rd_rid = RID()
	_waves.queue_free()
	_waves = null


func _measure() -> void:
	var spent := 0.0
	for viewport: Viewport in [get_viewport(), _pond, _far]:
		# Une cible à l'arrêt garde sa dernière mesure : ne pas la recompter.
		var target := viewport as SubViewport
		if target != null and target.render_target_update_mode != SubViewport.UPDATE_ALWAYS:
			continue
		spent += RenderingServer.viewport_get_measured_render_time_gpu(viewport.get_viewport_rid())
	for act: String in ACTS:
		if time < ACTS[act]:
			var list: PackedFloat64Array = _costs.get(act, PackedFloat64Array())
			list.append(spent)
			_costs[act] = list
			return
