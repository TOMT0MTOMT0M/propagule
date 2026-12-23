extends Node3D
## Banc d'essai de la construction du corps : fond sombre, lumière douce, caméra qui tourne.
## Touches : 1 à 5 corps, Espace rejoue, R recule, P pause, F rejoue en 2 s, flèches : glisser.
## Arguments après `--` : `--body=n`, `--sheet=dossier` (douze vignettes puis quitte), `--film`
## (une construction en images
## `film_0000.jpg`… à 30 par seconde dans `--out=dossier`, puis quitte), `--at=t,t` (images
## pleines à ces instants dans `--out=dossier`), `--zoom=f`, `--views=azimut` (degrés).
## Os seuls : `--bones` (suite de choix de squelette sur les quatre familles, temps imprimés ; sans
## affichage admis), `--bones-sheet=dossier` (planche), `--bones-film=dossier` (images d'une suite
## de changements puis de la peau qui se referme).

const BodyBuild := preload("res://creature/build/body_build.gd")
const Looks := preload("res://creature/scripts/skin_presets.gd")
const HELP := "1-5 corps   Espace rejouer   F en 2 s   R reculer   P pause   fleches glisser"
const SOUND := "res://audio/trame/trame_sound.gd"
const Membrane := preload("res://ui/membrane.gd")
const CellRecipe := preload("res://editor/recipe.gd")

const MOMENTS: Array[float] = [
	0.06, 0.15, 0.28, 0.36, 0.43, 0.54, 0.66, 0.705, 0.76, 0.82, 0.90, 1.0
]
const FAMILIES: Array[String] = ["eventail", "dalle", "echasses", "chapelet"]
## Choix de squelette (D1) : 1 petit ou court, 2 moyen, 3 grand ou long.
const SHAPES: Array[Dictionary] = [
	{},
	{"size": 1},
	{"size": 3},
	{"legs": 1},
	{"legs": 3},
	{"size": 3, "legs": 3},
	{},
]
const NAMES: Array[String] = ["heiress", "hunter", "fauna_aplomb", "fauna_species", "fan"]

var _build: BodyBuild
var _sound: Node
var _camera := Camera3D.new()
var _label := Label.new()
var _which := 0
var _sheet := ""
var _out := ""
var _film := false
var _at := PackedStringArray()
var _azimuth := 58.0
var _zoom := 1.0
var _turning := true
var _busy := false
var _counts := {"bones": 0, "mouth": 0, "eye": 0}
var _bones_mode := ""
var _worst := 0.0


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--body="):
			_which = arg.trim_prefix("--body=").to_int()
		elif arg.begins_with("--sheet="):
			_sheet = arg.trim_prefix("--sheet=")
		elif arg == "--bones" or arg.begins_with("--bones-"):
			_bones_mode = arg.trim_prefix("--bones").get_slice("=", 0)
			_out = arg.get_slice("=", 1) if arg.contains("=") else _out
			_turning = false
			_busy = true
		elif arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
		elif arg == "--film":
			_film = true
			_turning = false
		elif arg.begins_with("--at="):
			_at = arg.trim_prefix("--at=").split(",")
		elif arg.begins_with("--zoom="):
			_zoom = arg.trim_prefix("--zoom=").to_float()
		elif arg.begins_with("--views="):
			_azimuth = arg.trim_prefix("--views=").to_float()
	_studio()
	# Le son est à un autre : s'il ne compile pas, on s'en passe.
	var voices: GDScript = load("res://audio/trame/trame_voices.gd")
	var script: GDScript = load(SOUND) if voices != null and voices.can_instantiate() else null
	if script != null and script.can_instantiate():
		_sound = script.new()
		add_child(_sound)
	else:
		print("BUILD: no sound node")
	if _busy:
		_camera.fov = 30.0
		match _bones_mode:
			"-sheet":
				_bones_sheet()
			"-film":
				_bones_film()
			_:
				_bones_times()
		return
	_grow(_which)


func _studio() -> void:
	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.022, 0.027, 0.036)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.36, 0.42, 0.55)
	env.ambient_light_energy = 0.45
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.25
	env.ssao_enabled = true
	env.ssao_radius = 0.18
	env.ssao_intensity = 2.0
	env.glow_enabled = true
	env.glow_intensity = 0.15
	env.glow_hdr_threshold = 1.1
	world.environment = env
	add_child(world)
	# Clé chaude, contre froid, remplissage.
	_sun(Vector3(-48, 36, 0), Color(1.0, 0.92, 0.82), 2.2, true)
	_sun(Vector3(-38, -160, 0), Color(0.80, 0.82, 1.0), 0.9, false)
	_sun(Vector3(-8, -55, 0), Color(0.70, 0.66, 0.72), 0.55, false)
	var floor := MeshInstance3D.new()
	var disc := PlaneMesh.new()
	disc.size = Vector2(40, 40)
	floor.mesh = disc
	var shade := Shader.new()
	shade.code = """shader_type spatial;
varying vec3 at;
void vertex() { at = VERTEX; }
void fragment() {
	float near = exp(-dot(at.xz, at.xz) * 0.22);
	ALBEDO = mix(vec3(0.008, 0.010, 0.014), vec3(0.045, 0.049, 0.058), near);
	ROUGHNESS = 0.9;
	SPECULAR = 0.1;
	ALPHA = smoothstep(12.0, 3.0, length(at.xz));
}
"""
	var paint := ShaderMaterial.new()
	paint.shader = shade
	floor.material_override = paint
	floor.position.y = -0.01
	add_child(floor)
	_camera.fov = 30.0
	add_child(_camera)
	_camera.make_current()
	var layer := CanvasLayer.new()
	add_child(layer)
	_label.position = Vector2(28, 22)
	_label.modulate = Color(1, 1, 1, 0.55)
	layer.add_child(_label)
	layer.visible = not _busy and _sheet.is_empty() and _at.is_empty() and not _film


func _sun(angles: Vector3, color: Color, energy: float, shadows: bool) -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = angles
	sun.light_color = color
	sun.light_energy = energy
	sun.shadow_enabled = shadows
	sun.shadow_blur = 2.0
	sun.directional_shadow_max_distance = 20.0
	add_child(sun)


## Recette et apparence du corps d'essai `i`.
func _specimen(i: int) -> Array:
	var recipe: PackedByteArray
	var look: Dictionary
	match i:
		1:
			recipe = CreatureBody.hunter()
			look = _look(5, 0.52)
			look["organs"] = "hunter"
		2:
			recipe = FaunaSim.hunter_body(2, 41, 8.0, 13.0)
			look = _dyed(_look(3, 1.0), 41)
		3:
			var traits := {
				"size": 20, "speed": 34, "defence": 30, "tempo": 12, "flesh": 8, "light": 55
			}
			recipe = FaunaSim.species_body(traits, 7)
			look = _dyed(_look(4, 0.6), 7)
		4:
			recipe = CreatureBody.sample(3)
			look = _look(3, 1.0)
		_:
			var cell := PackedByteArray()
			var family := CreatureBody.heir_family(cell)
			recipe = CreatureBody.heir(cell)
			look = _look(3 + family, [1.0, 0.44, 0.42, 0.62][family])
			look["heritage"] = {"beater": 1.0, "retort": 1.0, "garner": 1.0, "ember": 1.0}
	return [recipe, look]


func _look(index: int, size: float) -> Dictionary:
	var look := Looks.walker(index)
	for key: String in Looks.SIZES:
		if look["skin"].has(key):
			look["skin"][key] *= size
	if look.has("down_length"):
		look["down_length"] *= size
	return look


func _dyed(look: Dictionary, seed_of: int) -> Dictionary:
	var hide: Dictionary = FaunaSim.hide(seed_of)
	look.erase("organs")
	look.erase("heritage")
	look["skin"]["color_base"] = hide["base"]
	look["skin"]["color_mark"] = hide["accent"]
	look["pattern"] = hide["pattern"]
	return look


func _grow(i: int) -> void:
	_which = wrapi(i, 0, NAMES.size())
	if _build != null:
		_build.queue_free()
	_build = BodyBuild.new()
	_build.auto = false
	_build.duration = 7.0
	add_child(_build)
	var specimen := _specimen(_which)
	if not _build.setup(specimen[0], specimen[1]):
		return
	_build.bone_set.connect(func(_l: float, _p: Vector3) -> void: _counts["bones"] += 1)
	_build.part_set.connect(func(kind: StringName) -> void: _counts[String(kind)] += 1)
	if _sound != null:
		for signal_name: String in [
			"stage_started", "stage", "stage_finished", "bone_set", "part_set"
		]:
			_build.connect(signal_name, Callable(_sound, signal_name))
	_build.built.connect(_on_built)


func _on_built() -> void:
	_frame()
	if not _sheet.is_empty():
		_make_sheet()
	elif not _at.is_empty():
		_make_stills()
	elif _film:
		_make_film()


## Le corps entier dans le cadre ; une grande voilure peut en sortir un peu.
func _frame() -> void:
	var box := _build.bounds(true)
	var whole := _build.bounds()
	var centre := box.get_center()
	var angle := deg_to_rad(_azimuth)
	var back := Vector3(sin(angle), 0.30, cos(angle)).normalized()
	var right := Vector3.UP.cross(back).normalized()
	var up := back.cross(right)
	var tall := tan(deg_to_rad(_camera.fov) * 0.5)
	var wide := tall * 16.0 / 9.0
	var distance := whole.size.length() * 0.40 / wide
	for i in 8:
		var corner := box.get_endpoint(i) - centre
		var near := corner.dot(back)
		distance = maxf(distance, near + absf(corner.dot(up)) / (tall * 0.86))
		distance = maxf(distance, near + absf(corner.dot(right)) / (wide * 0.80))
	_camera.position = centre + back * distance * _zoom
	_camera.look_at(centre)


func _process(delta: float) -> void:
	if _build == null or not _build.is_ready() or _busy:
		return
	if not _sheet.is_empty() or not _at.is_empty() or _film:
		return
	_build.advance(delta)
	if _turning:
		_azimuth += delta * 9.0
		_frame()
	_label.text = (
		("%s   %s   t = %.2f   vitesse %+.0f\n" + HELP)
		% [NAMES[_which], _build.current_stage(), _build.t, _build.rate]
	)


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or _build == null:
		return
	match key.keycode:
		KEY_SPACE:
			_build.replay(7.0)
		KEY_F:
			_build.replay(2.0)
		KEY_R:
			_build.rate = -1.0
		KEY_P:
			_build.rate = 0.0 if _build.rate != 0.0 else 1.0
		KEY_LEFT:
			_build.seek(_build.t - 0.02)
			_build.rate = 0.0
		KEY_RIGHT:
			_build.seek(_build.t + 0.02)
			_build.rate = 0.0
		_:
			if key.keycode >= KEY_1 and key.keycode <= KEY_5:
				_grow(key.keycode - KEY_1)


func _shoot(at: float) -> Image:
	_build.seek(at)
	for i in 4:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	return get_viewport().get_texture().get_image()


func _make_sheet() -> void:
	DirAccess.make_dir_recursive_absolute(_sheet)
	# Les textures et les shaders finissent de se compiler.
	for i in 20:
		await get_tree().process_frame
	var board: Image
	for k in MOMENTS.size():
		var shot := await _shoot(MOMENTS[k])
		shot.convert(Image.FORMAT_RGB8)
		shot.resize(640, 360, Image.INTERPOLATE_LANCZOS)
		if board == null:
			board = Image.create(1920, 1440, false, Image.FORMAT_RGB8)
		board.blit_rect(shot, Rect2i(0, 0, 640, 360), Vector2i(k % 3 * 640, k / 3 * 360))
	board.save_png(_sheet.path_join("planche_%s.png" % NAMES[_which]))
	# Deux passages pour les signaux : avant, puis recul et reprise.
	_build.seek(0.0)
	_counts = {"bones": 0, "mouth": 0, "eye": 0}
	for i in 420:
		_build.advance(1.0 / 60.0)
	var first := str(_counts)
	_build.rate = -1.0
	for i in 210:
		_build.advance(1.0 / 60.0)
	_build.rate = 1.0
	for i in 420:
		_build.advance(1.0 / 60.0)
	print(
		(
			"BUILD: %s bones %d, signals %s then %s"
			% [NAMES[_which], _build.plan.bones.size(), first, str(_counts)]
		)
	)
	get_tree().quit()


func _make_stills() -> void:
	for i in 20:
		await get_tree().process_frame
	DirAccess.make_dir_recursive_absolute(_out)
	for text in _at:
		var shot := await _shoot(text.to_float())
		shot.save_png(
			_out.path_join("%s_%03d.png" % [NAMES[_which], roundi(text.to_float() * 100)])
		)
	get_tree().quit()


## Une construction image par image, à 30 par seconde, plus une seconde de pose finale.
func _make_film() -> void:
	DirAccess.make_dir_recursive_absolute(_out)
	for i in 20:
		await get_tree().process_frame
	_build.seek(0.0)
	for k in 250:
		_build.advance(1.0 / 30.0)
		_azimuth -= 3.0 / 30.0
		_frame()
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var shot := get_viewport().get_texture().get_image()
		shot.save_jpg(_out.path_join("film_%04d.jpg" % k), 0.93)
	print("BUILD: film done %s" % str(_counts))
	get_tree().quit()


# --- Os seuls ---


## Une cellule qui mène à cette famille, comme dans `trame_proof.gd`.
func _cell_of(family: int) -> PackedByteArray:
	var bridge: RefCounted = ClassDB.instantiate("PropaguleBridge")
	bridge.start_game({})
	var start: PackedByteArray = bridge.lineage()["recipe"]
	var kind: int = [0, 2, 3, -1][family]
	for size: int in [110, 100, 90, 80, 70]:
		for other: int in [20, 28, 36]:
			for side: int in [110, 130, 150]:
				var cell := CellRecipe.unpack(start)
				var rim: PackedByteArray = cell["rim"]
				if kind < 0:
					for i in rim.size():
						var turn := TAU * i / rim.size()
						rim[i] = roundi(1.0 / Vector2(cos(turn) / 255.0, sin(turn) / side).length())
				else:
					for item: Dictionary in cell["organelles"]:
						item["size"] = size if item["kind"] == kind else other
				var made := CellRecipe.pack(rim, cell["organelles"])
				if CreatureBody.heir_family(made) == family:
					return made
	push_error("BONES: no cell for family %d" % family)
	return start


func _composed(cell: PackedByteArray, shape: Dictionary) -> Dictionary:
	var sim := TrameSim.new()
	return sim.compose(cell, sim.choice_bytes(shape))


func _heir_look(family: int) -> Dictionary:
	var look := _look(3 + family, [1.0, 0.44, 0.42, 0.62][family])
	look["heritage"] = {"beater": 1.0, "retort": 1.0, "garner": 1.0, "ember": 1.0}
	return look


func _fresh_build() -> void:
	if _build != null:
		_build.queue_free()
	_build = BodyBuild.new()
	_build.auto = false
	add_child(_build)
	# C'est ce banc qui bat la mesure, pour chronométrer chaque image.
	_build.set_process(false)


func _tick(delta: float) -> void:
	var from := Time.get_ticks_usec()
	_build._process(delta)
	_worst = maxf(_worst, (Time.get_ticks_usec() - from) * 0.001)
	await get_tree().process_frame


## Change de squelette et attend qu'il soit montré : [appel, total, pire image], millisecondes.
func _change(made: Dictionary, look: Dictionary) -> Array[float]:
	var shown := [false]
	_build.bones_shown.connect(func() -> void: shown[0] = true, CONNECT_ONE_SHOT)
	_worst = 0.0
	var from := Time.get_ticks_usec()
	var ok := _build.setup_bones(made["recipe"], look, made["parts"])
	var call_ms := (Time.get_ticks_usec() - from) * 0.001
	assert(ok)
	while not shown[0]:
		await _tick(1.0 / 60.0)
	return [call_ms, (Time.get_ticks_usec() - from) * 0.001, _worst]


func _bones_times() -> void:
	var slowest := 0.0
	var faults := 0
	for family in FAMILIES.size():
		var cell := _cell_of(family)
		var look := _heir_look(family)
		_fresh_build()
		for k in SHAPES.size():
			var made := _composed(cell, SHAPES[k])
			var ms := await _change(made, look)
			if k == 0:
				_build.seek(BodyBuild.EDGES[1])
			slowest = maxf(slowest, ms[1])
			# Le glissement, puis chacun à sa place.
			_worst = 0.0
			for i in 20:
				await _tick(1.0 / 60.0)
			var low := INF
			for piece in _build._bones.pieces:
				var box: AABB = piece.node.global_transform * piece.mesh.get_aabb()
				low = minf(low, box.position.y)
				if not piece.node.is_visible_in_tree():
					faults += 1
			if _build._bones.is_gliding() or not _build._bones._leavers.is_empty():
				faults += 1
			print(
				(
					"BONES: %s %s bones %d pieces %d | call %.1f shown %.1f worst frame %.1f glide %.1f ms | low %.3f m"
					% [
						FAMILIES[family], SHAPES[k], _build.plan.bones.size(),
						_build._bones.pieces.size(), ms[0], ms[1], ms[2], _worst, low
					]
				)
			)
		# Trois choix coup sur coup : seul le dernier compte.
		var last := {}
		for shape: Dictionary in [{"size": 1}, {"legs": 1}, {"size": 3}]:
			last = _composed(cell, shape)
			_build.setup_bones(last["recipe"], look, last["parts"])
			await _tick(1.0 / 60.0)
		for i in 60:
			await _tick(1.0 / 60.0)
		faults += 0 if _build._recipe == last["recipe"] else 1
		faults += await _flesh_after_bones(family)
		faults += await _across(family)
	print("BONES: %s, slowest %.1f ms, %d faults" % ["PASS" if faults == 0 and slowest < 300.0 else "FAIL", slowest, faults])
	_build.queue_free()
	await get_tree().process_frame
	get_tree().quit()


## Vers la famille suivante, depuis un corps en chair : des os partent, d'autres arrivent. Puis retour
## avec les animations réduites : aucun glissement.
func _across(family: int) -> int:
	var faults := 0
	var other := (family + 1) % FAMILIES.size()
	var ms := await _change(_composed(_cell_of(other), {}), _heir_look(other))
	if _build.has_flesh() or _build.t != BodyBuild.EDGES[1] or not _build._bones.is_gliding():
		faults += 1
	var gone: int = _build._bones._leavers.size()
	for i in 20:
		await _tick(1.0 / 60.0)
	if _build._bones.is_gliding() or not _build._bones._leavers.is_empty():
		faults += 1
	Membrane.reduced = true
	await _change(_composed(_cell_of(family), {}), _heir_look(family))
	if _build._bones.is_gliding():
		faults += 1
	Membrane.reduced = false
	print("BONES: %s to %s, shown %.1f ms, %d pieces gone, %d faults" % [FAMILIES[family], FAMILIES[other], ms[1], gone, faults])
	return faults


## La peau sur les os montrés : rien ne bouge pendant l'attente, `t` reste à la fin des os, puis la
## construction va au bout. Rend le nombre de fautes.
func _flesh_after_bones(family: int) -> int:
	var faults := 0
	var guessed := {}
	for piece in _build._bones.pieces:
		guessed[piece.key] = piece.node.global_position
	var from := Time.get_ticks_msec()
	_build.grow_flesh()
	_worst = 0.0
	while not _build.has_flesh():
		await _tick(1.0 / 60.0)
		_build.advance(1.0 / 60.0)
		if _build.t != BodyBuild.EDGES[1] and not _build.has_flesh():
			faults += 1
	var wait := Time.get_ticks_msec() - from
	var mount := _worst
	for i in 20:
		await _tick(1.0 / 60.0)
	var moved := 0.0
	var which := ""
	for piece in _build._bones.pieces:
		var gap: float = piece.node.global_position.distance_to(guessed.get(piece.key, Vector3.INF))
		if gap > moved:
			moved = gap
			which = piece.key
	_build.duration = 1.0
	for i in 80:
		_build.advance(1.0 / 60.0)
	faults += 0 if _build.t == 1.0 and _build._skin.visible else 1
	print(
		(
			"BONES: %s flesh after %d ms, worst frame %.1f ms, head guess off by %.3f m (%s)"
			% [FAMILIES[family], wait, mount, moved, which]
		)
	)
	return faults


## Cadre fixe : assez large pour le plus grand des corps donnés.
func _hold_frame(box: AABB) -> void:
	var centre := box.get_center()
	var angle := deg_to_rad(_azimuth)
	var back := Vector3(sin(angle), 0.22, cos(angle)).normalized()
	var right := Vector3.UP.cross(back).normalized()
	var up := back.cross(right)
	var tall := tan(deg_to_rad(_camera.fov) * 0.5)
	var distance := 0.0
	for i in 8:
		var corner := box.get_endpoint(i) - centre
		var near := corner.dot(back)
		distance = maxf(distance, near + absf(corner.dot(up)) / (tall * 0.86))
		distance = maxf(distance, near + absf(corner.dot(right)) / (tall * 16.0 / 9.0 * 0.86))
	_camera.position = centre + back * distance * _zoom
	_camera.look_at(centre)


func _picture() -> Image:
	for i in 3:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var shot := get_viewport().get_texture().get_image()
	shot.convert(Image.FORMAT_RGB8)
	return shot


## Une famille par rangée : hérité, petit, grand, pattes longues ; même cadre dans une rangée.
func _bones_sheet() -> void:
	DirAccess.make_dir_recursive_absolute(_out)
	var board := Image.create(3840, 2160, false, Image.FORMAT_RGB8)
	for family in FAMILIES.size():
		var cell := _cell_of(family)
		_fresh_build()
		var shots: Array[Dictionary] = [{}, {"size": 1}, {"size": 3}, {"legs": 3}]
		await _change(_composed(cell, {"size": 3}), _heir_look(family))
		_build.seek(BodyBuild.EDGES[1])
		var frame := _build.bounds(true)
		await _change(_composed(cell, {"legs": 3}), _heir_look(family))
		_hold_frame(frame.merge(_build.bounds(true)))
		for k in shots.size():
			await _change(_composed(cell, shots[k]), _heir_look(family))
			for i in 24:
				await _tick(1.0 / 60.0)
			var shot := await _picture()
			if k == 0:
				shot.save_png(_out.path_join("os-%s.png" % FAMILIES[family]))
			shot.resize(960, 540, Image.INTERPOLATE_LANCZOS)
			board.blit_rect(shot, Rect2i(0, 0, 960, 540), Vector2i(k * 960, family * 540))
	board.save_png(_out.path_join("planche-os.png"))
	await _across_strip()
	print("BONES: sheet done")
	get_tree().quit()


## Le passage des échasses à la dalle en quatre instants : os qui se résorbent et os qui poussent.
func _across_strip() -> void:
	var strip := Image.create(3840, 540, false, Image.FORMAT_RGB8)
	await _change(_composed(_cell_of(2), {}), _heir_look(2))
	for i in 24:
		await _tick(1.0 / 60.0)
	var frame := _build.bounds(true)
	await _change(_composed(_cell_of(1), {}), _heir_look(1))
	_hold_frame(frame.merge(_build.bounds(true)))
	for k in 4:
		_build._bones.glide(minf(k * 0.33, 0.99))
		var shot := await _picture()
		shot.resize(960, 540, Image.INTERPOLATE_LANCZOS)
		strip.blit_rect(shot, Rect2i(0, 0, 960, 540), Vector2i(k * 960, 0))
	strip.save_png(_out.path_join("planche-passage.png"))


## Une suite de changements, à 30 images par seconde, puis la peau de la dernière forme.
func _bones_film() -> void:
	DirAccess.make_dir_recursive_absolute(_out)
	var cell := _cell_of(_which)
	var look := _heir_look(_which)
	_fresh_build()
	await _change(_composed(cell, {"size": 3, "legs": 3}), look)
	_build.seek(BodyBuild.EDGES[1])
	_hold_frame(_build.bounds(true))
	var image := 0
	for shape: Dictionary in SHAPES:
		await _change(_composed(cell, shape), look)
		for i in 21:
			image = await _film_image(image)
	_build.grow_flesh()
	while not _build.has_flesh():
		await _tick(0.0)
	_build.duration = 6.0
	while _build.t < 1.0:
		_build.advance(1.0 / 30.0)
		image = await _film_image(image)
	for i in 20:
		image = await _film_image(image)
	print("BONES: film done, %d images" % image)
	get_tree().quit()


func _film_image(image: int) -> int:
	await _tick(1.0 / 30.0)
	await RenderingServer.frame_post_draw
	var shot := get_viewport().get_texture().get_image()
	shot.save_jpg(_out.path_join("os_%04d.jpg" % image), 0.93)
	return image + 1
