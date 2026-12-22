extends Node2D
## Scène de la preuve 001 : lit l'état d'une source (pont Rust ou faux monde), le dessine
## comme sous un microscope, et n'envoie qu'une direction. Aucune règle de jeu ici.
##
## Arguments après `--` : `--mock`, `--seed=N`, `--tier=N`, `--demo` (direction automatique,
## contrôles ignorés, pour les captures), `--crowd=N` (faux monde rempli, pour la mesure),
## `--off=a,b` (coupe des effets : field, split, glow, grain, lens, giants, grains, membrane,
## vacuoles, contacts, engulf, debris, current, sparks, shake, slowmo).

const MockWorld := preload("res://scripts/mock_world.gd")
const RecipeAtlas := preload("res://scripts/recipe_atlas.gd")
const CELL_SHADER := preload("res://shaders/cell.gdshader")
const BACKDROP_SHADER := preload("res://shaders/backdrop.gdshader")
const PARTICLE_SHADER := preload("res://shaders/particles.gdshader")
const FOOD_SHADER := preload("res://shaders/food.gdshader")
const LENS_SHADER := preload("res://shaders/lens.gdshader")

## Hauteur de la vue, en rayons du joueur, juste après un palier.
const VIEW_IN_RADII := 7.4
const ZOOM_SECONDS := 2.0
## Au palier : l'onde passe d'abord, au ralenti, puis seulement le monde recule.
const ZOOM_DELAY := 0.45
const TIER_SECONDS := 1.7
const SLOW_SECONDS := 1.0
const SLOWEST := 0.25
const SHAKE_OF_VIEW := 0.009
const STICK_DEADZONE := 0.18
## Demi-côté du rectangle d'une cellule, en rayons : laisse la place aux battants.
const CELL_EXTENT := 2.45
## Taille dessinée seulement : le pont ne donne que les positions (2 µm côté simulation).
const FOOD_RADIUS_UM := 2.0
## Genres dessinés par `food.gdshader` : quatre nourritures, puis les effets.
const KIND_DROPLET := 0
const KIND_ALGAE := 1
const KIND_DIATOM := 2
const KIND_CRYSTAL := 3
const KIND_MOTE := 4
const KIND_RING := 5
const KIND_SPILL := 6
const KIND_SHRED := 7
const KIND_CLOUD := 8
## Dépouilles : lambeaux et nuage d'une cellule morte, que les voisines viennent brouter.
const MAX_REMAINS := 220
const REMAINS_SECONDS := 9.0
const SWARMS := 7
const RODS_PER_SWARM := 20
const VESTIGES := 4
const MAX_SPARKS := 260
const MEAL_SECONDS := 2.4
## Deux prises à moins de ce délai s'enchaînent : chaque effet monte d'un cran.
const CHAIN_SECONDS := 2.2
const CHAIN_MAX := 6
const FAR_GRAINS := 2700
const NEAR_GRAINS := 900
const GRAIN_OCTAVES := 1.6
const DEBRIS := 120
## Texture des déformations : une ligne par cellule dessinée (voir `cell.gdshader`).
const MAX_CONTACTS := 4
const MAX_MEALS := 3
const DEFORM_COLUMNS := MAX_CONTACTS + MAX_MEALS + 2
const DEFORM_ROWS := 256
## Une membrane ne cède jamais plus que cette part de son rayon.
const MAX_SQUASH := 0.40
const GIANTS := 9
## Les géants sont trop loin pour garder leur couleur : une ombre bleutée, comme en vrai.
const GIANT_PIGMENT := Color(0.95, 0.72, 0.58)
const GIANT_OCTAVES := 1.5

## Pigments absorbés (et non couleurs) : ambre pour le joueur, puis une teinte par espèce.
const PLAYER_PIGMENT := Color(0.03, 0.31, 1.05)
const PIGMENTS: Array[Color] = [
	Color(0.10, 0.42, 0.62),
	Color(0.85, 0.42, 0.32),
	Color(0.36, 0.95, 0.55),
	Color(0.62, 0.20, 0.55),
]

## Seul interrupteur entre le faux monde et le pont : rien d'autre ne change.
var use_mock := false

var _source: Object
var _atlas := RecipeAtlas.new()
var _options := {}
var _clock := 0.0
var _shown := {}
var _camera := Vector2.ZERO
var _view_um := 100.0
var _zoom_from := 100.0
var _zoom_to := 100.0
var _zoom_time := ZOOM_SECONDS
var _tier := -1
var _giant_recipes: Array[PackedByteArray] = []
var _giant_seeds := PackedVector4Array()
var _contacts := {}
var _meals: Array[Dictionary] = []
var _sparks: Array[Dictionary] = []
var _food_seen := {}
var _off := {}
var _remains: Array[Dictionary] = []
var _player_id := 0
## Réserve montrée par la cellule du joueur : -1 affamée, 0 ordinaire, 1 repue.
var _vigor := 0.0
var _shake := 0.0
var _tier_time := TIER_SECONDS
var _rng := RandomNumberGenerator.new()
var _deform := PackedFloat32Array()
var _deform_image := Image.create_empty(DEFORM_COLUMNS, DEFORM_ROWS, false, Image.FORMAT_RGBAF)
var _deform_texture := ImageTexture.create_from_image(_deform_image)

var _backdrop := ColorRect.new()
var _giants := MultiMeshInstance2D.new()
var _far_grains := MultiMeshInstance2D.new()
var _debris := MultiMeshInstance2D.new()
var _world := Node2D.new()
var _food := MultiMeshInstance2D.new()
var _cells := MultiMeshInstance2D.new()
var _glints := MultiMeshInstance2D.new()
var _near_grains := MultiMeshInstance2D.new()
var _vestiges := MultiMeshInstance2D.new()
var _rods := MultiMeshInstance2D.new()
var _corpses := MultiMeshInstance2D.new()
var _lens := ColorRect.new()


func _ready() -> void:
	_read_options()
	use_mock = _options.has("mock") or not _bridge_is_ready()
	_open_source()
	_build_layers()
	_update_view(0.0)


func _process(delta: float) -> void:
	# Ralenti du palier : le monde local reçoit moins de temps, ses règles ne changent pas.
	# À plusieurs, le serveur ne ralentit pas : couper avec `--off=slowmo`.
	var pace := 1.0
	if _tier_time < SLOW_SECONDS and not _off.has("slowmo"):
		pace = lerpf(SLOWEST, 1.0, smoothstep(0.45, 1.0, _tier_time / SLOW_SECONDS))
	_clock += delta * pace
	_source.call("send_move", _wanted_direction())
	_source.call("tick", delta * pace)
	_update_view(delta)


## Cellules réellement dans le cadre, pour la mesure.
func count_visible_cells() -> int:
	var half := get_viewport_rect().size * _um_per_px() * 0.5
	var count := 0
	for state: Dictionary in _shown.values():
		var gap: Vector2 = (state["pos"] - _camera).abs()
		if gap.x < half.x + state["radius"] and gap.y < half.y + state["radius"]:
			count += 1
	return count


## Même calcul que `particles.gdshader` : particules dont le centre est dans le cadre.
func count_visible_grains() -> int:
	var count := 0
	for layer: MultiMeshInstance2D in [_far_grains, _near_grains]:
		for i in layer.multimesh.instance_count:
			var seeds := layer.multimesh.get_instance_custom_data(i)
			var level := seeds.b - log(_view_um / 100.0) / log(2.0) / GRAIN_OCTAVES
			var zoom := pow(2.0, fposmod(level, 1.0) * GRAIN_OCTAVES)
			var at := Vector2(seeds.r, seeds.g) - Vector2(0.5, 0.5)
			if absf(at.x) * zoom * 1.15 < 0.5 and absf(at.y) * zoom * 1.15 < 0.5:
				count += 1
	return count


func _read_options() -> void:
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=")
		_options[parts[0]] = parts[1] if parts.size() > 1 else ""


func _bridge_is_ready() -> bool:
	return (
		ClassDB.class_exists("PropaguleBridge")
		and ClassDB.class_has_method("PropaguleBridge", "start_solo")
	)


func _open_source() -> void:
	_source = MockWorld.new() if use_mock else ClassDB.instantiate("PropaguleBridge")
	if _source is Node:
		add_child(_source)
	_source.call("start_solo", int(_options.get("seed", "7")))
	print("CELL_PROOF: source ", "mock" if use_mock else "bridge")
	if _options.has("tier"):
		if _source.has_method("force_tier"):
			_source.call("force_tier", int(_options["tier"]))
		else:
			push_error("CELL_PROOF: this source cannot force a tier")
	if _options.has("crowd") and _source.has_method("crowd"):
		_source.call("crowd", int(_options["crowd"]))


func _wanted_direction() -> Vector2:
	if _options.has("demo"):
		return Vector2.from_angle(-0.35 + 0.5 * sin(_clock * 0.6)) * 0.9
	var wish := Vector2.ZERO
	# Touches physiques : W A S D sur la carte, donc Z Q S D sur un clavier français.
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		wish.x -= 1.0
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		wish.x += 1.0
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
		wish.y -= 1.0
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
		wish.y += 1.0
	for pad in Input.get_connected_joypads():
		var x := Input.get_joy_axis(pad, JOY_AXIS_LEFT_X)
		var stick := Vector2(x, Input.get_joy_axis(pad, JOY_AXIS_LEFT_Y))
		var strength := inverse_lerp(STICK_DEADZONE, 1.0, minf(stick.length(), 1.0))
		if strength > 0.0:
			wish += stick.normalized() * strength
	return wish.limit_length(1.0)


func _build_layers() -> void:
	_backdrop.material = _material(BACKDROP_SHADER)
	add_child(_backdrop)
	_setup_cells(_giants)
	_giants.material.set_shader_parameter("distant", true)
	_giants.material.set_shader_parameter("gain", 0.75)
	add_child(_giants)
	_setup_grains(_far_grains, FAR_GRAINS, -1.0)
	add_child(_far_grains)
	_setup_grains(_debris, DEBRIS, -1.0)
	_debris.material.set_shader_parameter("debris", true)
	add_child(_debris)
	_setup_grains(_vestiges, VESTIGES, -0.45)
	_vestiges.material.set_shader_parameter("debris", true)
	_vestiges.material.set_shader_parameter("vestige", true)
	add_child(_vestiges)
	_setup_rods()
	add_child(_rods)
	add_child(_world)
	_food.multimesh = _multimesh(1.7, true)
	_food.material = _material(FOOD_SHADER)
	_world.add_child(_food)
	_corpses.multimesh = _multimesh(1.7, true)
	_corpses.multimesh.instance_count = MAX_REMAINS
	_corpses.multimesh.visible_instance_count = 0
	_corpses.material = _food.material
	_world.add_child(_corpses)
	_setup_cells(_cells)
	_world.add_child(_cells)
	_glints.multimesh = _multimesh(1.7, true)
	_glints.multimesh.instance_count = MAX_SPARKS
	_glints.material = _food.material
	_world.add_child(_glints)
	_setup_grains(_near_grains, NEAR_GRAINS, 1.0)
	add_child(_near_grains)
	var glass := CanvasLayer.new()
	add_child(glass)
	_lens.material = _material(LENS_SHADER)
	glass.add_child(_lens)

	_switch_off(str(_options.get("off", "")).split(",", false))

	var rng := RandomNumberGenerator.new()
	rng.seed = 20
	for i in GIANTS:
		var octave := (float(i) + rng.randf() * 0.6) / GIANTS
		_giant_seeds.append(Vector4(rng.randf(), rng.randf(), octave, rng.randf() * TAU))


func _switch_off(names: PackedStringArray) -> void:
	for effect in names:
		_off[effect] = true
		match effect:
			"field", "split", "glow", "grain":
				_lens.material.set_shader_parameter(effect + "_on", false)
			"lens":
				_lens.hide()
			"giants":
				_giants.hide()
			"grains":
				_far_grains.hide()
				_near_grains.hide()
			"debris":
				_debris.hide()
				_vestiges.hide()
				_rods.hide()
			"current":
				for node: CanvasItem in [_backdrop, _far_grains, _debris, _vestiges, _near_grains]:
					node.material.set_shader_parameter("current_on", false)
			"membrane", "vacuoles":
				_cells.material.set_shader_parameter(effect + "_on", false)
			"sparks":
				_glints.hide()
			"contacts", "engulf", "shake", "slowmo":
				pass
			_:
				push_error("CELL_PROOF: unknown effect %s" % effect)


func _setup_cells(node: MultiMeshInstance2D) -> void:
	node.multimesh = _multimesh(CELL_EXTENT, true)
	node.material = _material(CELL_SHADER)
	node.material.set_shader_parameter("outline_tex", _atlas.outline_texture)
	node.material.set_shader_parameter("organelle_tex", _atlas.organelle_texture)
	node.material.set_shader_parameter("deform_tex", _deform_texture)


func _setup_grains(node: MultiMeshInstance2D, count: int, side: float) -> void:
	node.multimesh = _multimesh(1.0, true)
	node.multimesh.instance_count = count
	node.material = _material(PARTICLE_SHADER)
	node.material.set_shader_parameter("octaves", GRAIN_OCTAVES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11 + count
	for i in count:
		# Beaucoup de grains presque nets, peu de très flous.
		var depth := side * pow(rng.randf(), 1.7)
		node.multimesh.set_instance_transform_2d(i, Transform2D.IDENTITY)
		node.multimesh.set_instance_color(i, Color.WHITE)
		var seeds := Color(rng.randf(), rng.randf(), rng.randf(), depth)
		node.multimesh.set_instance_custom_data(i, seeds)
	# La position se calcule dans le shader : sans ce cadre, Godot écarterait la couche.
	var everywhere := Rect2(-1e5, -1e5, 2e5, 2e5)
	RenderingServer.canvas_item_set_custom_rect(node.get_canvas_item(), true, everywhere)


## Bancs de bâtonnets : tous les membres d'un banc partagent sa graine et sa profondeur.
func _setup_rods() -> void:
	_setup_grains(_rods, SWARMS * RODS_PER_SWARM, -0.4)
	_rods.material.set_shader_parameter("rods", true)
	var rng := RandomNumberGenerator.new()
	rng.seed = 41
	for swarm in SWARMS:
		var octave := (swarm + rng.randf() * 0.5) / SWARMS
		var shared := Color(rng.randf(), rng.randf(), octave, -0.5 * rng.randf() * rng.randf())
		for k in RODS_PER_SWARM:
			var i := swarm * RODS_PER_SWARM + k
			# Plus serrés au coeur qu'au bord.
			var at := Vector2.from_angle(rng.randf() * TAU) * 0.5 * pow(rng.randf(), 0.8)
			var member := Color(at.x + 0.5, at.y + 0.5, rng.randf(), rng.randf())
			_rods.multimesh.set_instance_color(i, member)
			_rods.multimesh.set_instance_custom_data(i, shared)


func _multimesh(half: float, with_data: bool) -> MultiMesh:
	var corners := PackedVector2Array(
		[Vector2(-half, -half), Vector2(half, -half), Vector2(half, half), Vector2(-half, half)]
	)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = corners
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var quad := ArrayMesh.new()
	quad.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_2D
	multimesh.use_colors = with_data
	multimesh.use_custom_data = with_data
	multimesh.mesh = quad
	return multimesh


func _material(shader: Shader) -> ShaderMaterial:
	var made := ShaderMaterial.new()
	made.shader = shader
	return made


func _um_per_px() -> float:
	return _view_um / get_viewport_rect().size.y


func _update_view(delta: float) -> void:
	var player: Dictionary = _source.call("player")
	var cells: Array = _source.call("cells")
	_player_id = player["id"] if player["id"] != 0 else _player_id
	_feel(player, delta)
	_track_cells(cells, delta)
	if _shown.has(player["id"]):
		_camera = _shown[player["id"]]["pos"]
	else:
		_camera = player["pos"]
	_read_hits(player["id"])
	_shake *= exp(-7.0 * delta)
	if not _off.has("shake"):
		var jolt := Vector2(sin(_clock * 71.0), cos(_clock * 59.0)) * _shake * _shake
		_camera += jolt * _view_um * SHAKE_OF_VIEW
	_update_zoom(player, delta)

	var screen := get_viewport_rect().size
	_world.position = screen * 0.5 - _camera / _um_per_px()
	_world.scale = Vector2.ONE / _um_per_px()
	_track_meals(_source.call("food"), player["id"], delta)
	_find_contacts()
	_draw_cells(player["id"])
	_draw_food()
	_draw_sparks(delta)
	_draw_remains(delta)
	_draw_giants(cells, screen)
	_atlas.flush()

	_backdrop.size = screen
	_lens.size = screen
	_backdrop.material.set_shader_parameter("drift", _camera / _view_um)
	_backdrop.material.set_shader_parameter("aspect", screen.x / screen.y)
	var blink := sin(PI * clampf(_zoom_time / ZOOM_SECONDS, 0.0, 1.0))
	_lens.material.set_shader_parameter("defocus", blink * blink * 0.12)
	_tier_time = minf(_tier_time + delta, TIER_SECONDS)
	_lens.material.set_shader_parameter("burst", _tier_time / TIER_SECONDS)
	for node in _animated_layers():
		node.material.set_shader_parameter("clock", _clock)
	_rods.material.set_shader_parameter("player_px", player["radius"] / _um_per_px())
	for node: CanvasItem in [_far_grains, _debris, _vestiges, _rods, _near_grains]:
		node.material.set_shader_parameter("screen", screen)
		node.material.set_shader_parameter("camera_um", _camera)
		node.material.set_shader_parameter("um_per_px", _um_per_px())


func _animated_layers() -> Array[CanvasItem]:
	return [
		_backdrop,
		_giants,
		_far_grains,
		_debris,
		_vestiges,
		_rods,
		_food,
		_cells,
		_near_grains,
		_lens
	]


## La vue ne bouge que lorsqu'un palier change : entre deux paliers, on se voit grossir.
func _update_zoom(player: Dictionary, delta: float) -> void:
	var goal: float = player["radius"] * VIEW_IN_RADII
	if _tier < 0:
		_tier = player["tier"]
		_view_um = goal
		_zoom_to = goal
		return
	if player["tier"] != _tier:
		_tier = player["tier"]
		_zoom_from = _view_um
		_zoom_time = -ZOOM_DELAY
		_celebrate(player["id"])
	if _zoom_time >= ZOOM_SECONDS:
		return
	# Le rayon peut encore monter pendant le recul : on vise sa valeur du moment.
	_zoom_to = goal
	_zoom_time = minf(_zoom_time + delta, ZOOM_SECONDS)
	var t := smoothstep(0.0, 1.0, _zoom_time / ZOOM_SECONDS)
	_view_um = exp(lerpf(log(_zoom_from), log(_zoom_to), t))


## Lisse les pas fixes du serveur et déduit l'effort de nage de la vitesse affichée.
func _track_cells(cells: Array, delta: float) -> void:
	var alive := {}
	var follow := 1.0 - exp(-24.0 * delta)
	for cell: Dictionary in cells:
		var id: int = cell["id"]
		var at: Vector2 = cell["pos"]
		var radius: float = cell["radius"]
		var state: Dictionary = _shown.get(id, {})
		# Nouvelle cellule, ou saut (renaissance) : on la pose sans glisser.
		if state.is_empty() or state["pos"].distance_to(at) > radius * 4.0:
			state = {"pos": at, "heading": cell["heading"], "radius": radius}
			state["effort"] = 0.0
			state["beat"] = fmod(id * 1.93, TAU)
			state["seed"] = fmod(id * 7.31, 61.0)
			state["pulse"] = 0.0
			state["pulse_speed"] = 0.0
			state["glow"] = 0.0
			state["hurt"] = 0.0
			state["hurt_angle"] = 0.0
			state["chain"] = 0
			state["last_meal"] = -100.0
		var before: Vector2 = state["pos"]
		state["pos"] = before.lerp(at, follow)
		state["heading"] = lerp_angle(state["heading"], cell["heading"], follow)
		state["radius"] = lerpf(state["radius"], radius, follow)
		if delta > 0.0:
			var speed: float = before.distance_to(state["pos"]) / delta
			var effort := clampf(speed / (radius * 1.8), 0.0, 1.0)
			state["effort"] = lerpf(state["effort"], effort, 1.0 - exp(-4.0 * delta))
		state["beat"] = fmod(state["beat"] + delta * (1.5 + 15.0 * state["effort"]), TAU)
		_settle(state, delta)
		state["id"] = id
		state["species"] = cell["species"]
		state["row"] = _atlas.row(cell["recipe"], _source)
		alive[id] = state
	_mourn(alive)
	_shown = alive


## La faim et la satiété se lisent sur le corps : l'énergie et la panse que donne la source.
func _feel(player: Dictionary, delta: float) -> void:
	var energy: float = player.get("energy", 0.7)
	var full := maxf(player.get("gut", 0.0) * 1.6, (energy - 0.75) * 4.0)
	var goal := clampf(full, 0.0, 1.0) - clampf((0.5 - energy) / 0.35, 0.0, 1.0)
	if _options.has("vigor"):
		goal = float(_options["vigor"])
	_vigor = lerpf(_vigor, goal, 1.0 - exp(-2.0 * delta))


## Une cellule qui disparaît en plein cadre est morte : elle se défait en lambeaux et en nuage.
func _mourn(alive: Dictionary) -> void:
	var half := get_viewport_rect().size * _um_per_px() * 0.5
	for id: int in _shown:
		if alive.has(id):
			continue
		var state: Dictionary = _shown[id]
		var gap: Vector2 = (state["pos"] - _camera).abs()
		if gap.x > half.x * 0.9 or gap.y > half.y * 0.9:
			continue
		var pigment := PLAYER_PIGMENT if id == _player_id else _pigment_of(state)
		# Le pigment est ce qui est absorbé : la couleur vue est ce qui passe.
		var tone := Color(exp(-pigment.r), exp(-pigment.g), exp(-pigment.b)) * 0.55
		var radius: float = state["radius"]
		for i in 42:
			if _remains.size() >= MAX_REMAINS:
				return
			var cloud := i < 7
			var way := Vector2.from_angle(_rng.randf() * TAU)
			var reach := _rng.randf_range(0.0, 0.9)
			var piece := {"kind": KIND_CLOUD if cloud else KIND_SHRED, "tone": tone}
			piece["pos"] = state["pos"] + way * radius * reach * (0.6 if cloud else 1.0)
			piece["push"] = way * radius * _rng.randf_range(0.1, 0.9 if not cloud else 0.3)
			piece["size"] = radius * _rng.randf_range(0.07, 0.20)
			if cloud:
				piece["size"] = radius * _rng.randf_range(0.45, 0.75)
			piece["age"] = 0.0
			piece["life"] = REMAINS_SECONDS * _rng.randf_range(0.55, 1.0)
			piece["seed"] = _rng.randf()
			_remains.append(piece)


## Les débris dérivent, puis les voisines les attirent et les avalent (effet visuel seul).
func _draw_remains(delta: float) -> void:
	var drag := exp(-1.6 * delta)
	var kept: Array[Dictionary] = []
	for piece in _remains:
		piece["age"] += delta
		var at: Vector2 = piece["pos"] + piece["push"] * delta
		piece["push"] *= drag
		var eaten := false
		if piece["kind"] == KIND_SHRED and piece["age"] > 1.6:
			for state: Dictionary in _shown.values():
				var toward: Vector2 = state["pos"] - at
				var room: float = toward.length() - state["radius"] * 0.85
				if room > state["radius"] * 3.0:
					continue
				eaten = room < 0.0
				var pull: float = (
					state["radius"] * 1.4 * (1.0 - clampf(room / state["radius"] / 3.0, 0.0, 1.0))
				)
				at += toward.normalized() * pull * delta
				break
		piece["pos"] = at
		if not eaten and piece["age"] < piece["life"]:
			kept.append(piece)
	_remains = kept
	var mesh := _corpses.multimesh
	mesh.visible_instance_count = _remains.size()
	for i in _remains.size():
		var piece := _remains[i]
		var t: float = piece["age"] / piece["life"]
		var cloud: bool = piece["kind"] == KIND_CLOUD
		var size: float = piece["size"] * (1.0 + 1.6 * t if cloud else 1.0 - 0.35 * t)
		var spin: float = piece["seed"] * TAU + piece["age"] * (piece["seed"] - 0.5)
		# Le second nombre est ici l'opacité : pleine au début, diluée à la fin.
		var opacity := smoothstep(0.0, 0.05, t) * (1.0 - smoothstep(0.55, 1.0, t))
		var data := Color(piece["seed"], opacity, piece["kind"], 0.0)
		_put_speck(mesh, i, piece["pos"], spin, size, data)
		mesh.set_instance_color(i, piece["tone"])


## Ressort de la pulsation, et extinction des éclats.
func _settle(state: Dictionary, delta: float) -> void:
	var step := minf(delta, 0.03)
	state["pulse_speed"] += (-190.0 * state["pulse"] - 9.0 * state["pulse_speed"]) * step
	state["pulse"] = clampf(state["pulse"] + state["pulse_speed"] * step, -0.12, 0.16)
	state["glow"] *= exp(-1.7 * delta)
	state["hurt"] *= exp(-4.5 * delta)


## Nouveau palier, LE moment de récompense : onde, éclat, gerbe, ralenti, puis recul du monde.
func _celebrate(player_id: int) -> void:
	_tier_time = 0.0
	if not _shown.has(player_id):
		return
	var state: Dictionary = _shown[player_id]
	state["pulse_speed"] = 1.3
	state["glow"] = 1.0
	for i in 54:
		var angle := TAU * (i + _rng.randf()) / 54.0
		var way := Vector2.from_angle(angle)
		var speed: float = state["radius"] * _rng.randf_range(0.7, 2.6)
		var from: Vector2 = state["pos"] + way * state["radius"]
		_spark(KIND_MOTE, -1, from, way * speed, _rng.randf_range(0.9, 1.9), 0.0065)


## Coups reçus, si la source sait les dire. `strike` peut aussi être appelée de l'extérieur.
func _read_hits(player_id: int) -> void:
	if not _source.has_method("take_hits"):
		return
	for hit: Dictionary in _source.call("take_hits"):
		strike(hit["id"], hit["angle"], hit["strength"], hit["id"] == player_id)


## Flash et creux de la membrane, matière qui s'échappe, secousse légère si c'est le joueur.
func strike(id: int, angle: float, strength: float, shake: bool) -> void:
	if not _shown.has(id):
		return
	var state: Dictionary = _shown[id]
	state["hurt"] = clampf(strength, 0.0, 1.0)
	state["hurt_angle"] = angle - state["heading"]
	state["pulse_speed"] = -0.9 * strength
	if shake:
		_shake = maxf(_shake, strength)
	var from: Vector2 = state["pos"] + Vector2.from_angle(angle) * state["radius"] * 0.95
	for i in roundi(16.0 * strength):
		# La matière file le long de la membrane, de part et d'autre du choc.
		var side := 1.0 if i % 2 == 0 else -1.0
		var way := Vector2.from_angle(angle + side * _rng.randf_range(0.7, 1.7))
		var push: Vector2 = way * state["radius"] * _rng.randf_range(0.5, 1.7)
		_spark(KIND_SPILL, -1, from, push, _rng.randf_range(0.9, 1.8), 0.008)


## `place` et `push` : en micromètres, ou en rayons dans le repère de la cellule `cell`.
## `size` : part de la hauteur de la vue.
func _spark(kind: int, cell: int, place: Vector2, push: Vector2, life: float, size: float) -> void:
	if _sparks.size() >= MAX_SPARKS:
		return
	var spark := {"kind": kind, "cell": cell, "place": place, "push": push, "life": life}
	spark["size"] = size * _rng.randf_range(0.6, 1.4)
	spark["age"] = 0.0
	spark["seed"] = _rng.randf()
	_sparks.append(spark)


## Repère la nourriture qui vient d'être avalée : elle a disparu contre une cellule.
## `_food_seen` ne garde que le cadre, donc le coût ne dépend pas de la taille du monde.
func _track_meals(points: PackedVector2Array, player_id: int, delta: float) -> void:
	var half := get_viewport_rect().size * _um_per_px() * 0.5 + Vector2.ONE * FOOD_RADIUS_UM * 3.0
	var seen := {}
	for at in points:
		if absf(at.x - _camera.x) < half.x and absf(at.y - _camera.y) < half.y:
			seen[Vector2i((at * 8.0).round())] = at
	if not _off.has("engulf"):
		for key: Vector2i in _food_seen:
			var gap: Vector2 = (_food_seen[key] - _camera).abs() + Vector2.ONE * FOOD_RADIUS_UM
			# Sortie du cadre n'est pas mangée.
			if not seen.has(key) and gap.x < half.x and gap.y < half.y:
				_start_meal(_food_seen[key], _food_seed(key), player_id)
	_food_seen = seen
	for meal in _meals:
		meal["time"] += delta
		if _shown.has(meal["cell"]):
			_dissolve(meal)
	_meals = _meals.filter(
		func(meal: Dictionary) -> bool:
			return meal["time"] < MEAL_SECONDS and _shown.has(meal["cell"])
	)


func _start_meal(at: Vector2, luck: float, player_id: int) -> void:
	var eater := -1
	var best := 1.45
	for id: int in _shown:
		var gap: float = at.distance_to(_shown[id]["pos"]) - FOOD_RADIUS_UM
		if gap / _shown[id]["radius"] < best:
			best = gap / _shown[id]["radius"]
			eater = id
	if eater < 0:
		return
	var state: Dictionary = _shown[eater]
	var place: Vector2 = (at - state["pos"]).rotated(-state["heading"]) / state["radius"]
	var chained: bool = _clock - state["last_meal"] < CHAIN_SECONDS
	state["chain"] = mini(state["chain"] + 1, CHAIN_MAX) if chained else 1
	state["last_meal"] = _clock
	var joy: float = float(state["chain"]) / CHAIN_MAX
	var meal := {"cell": eater, "from": place, "seed": luck, "time": 0.0, "shed": 0}
	meal["motes"] = roundi(lerpf(7.0, 22.0, joy)) if eater == player_id else 4
	_meals.append(meal)
	state["pulse_speed"] += lerpf(0.45, 0.95, joy)
	state["glow"] = minf(state["glow"] + lerpf(0.35, 0.65, joy), 1.0)
	if eater == player_id:
		_spark(KIND_RING, eater, place, Vector2.ZERO, 0.55, lerpf(0.045, 0.10, joy))


## La proie se défait en grains de lumière qui se répandent dans la cellule.
func _dissolve(meal: Dictionary) -> void:
	var t: float = meal["time"] / MEAL_SECONDS
	var due := floori(clampf((t - 0.34) / 0.45, 0.0, 1.0) * meal["motes"])
	while meal["shed"] < due:
		meal["shed"] += 1
		var way := Vector2.from_angle(_rng.randf() * TAU)
		var from := _meal_place(meal) + way * _meal_size(meal) * 0.4
		var push := way * _rng.randf_range(0.10, 0.34) - from * 0.15
		_spark(KIND_MOTE, meal["cell"], from, push, _rng.randf_range(0.7, 1.3), 0.0045)


## Position de la proie dans sa cellule (en rayons) : d'abord au bord, puis vers l'intérieur.
func _meal_place(meal: Dictionary) -> Vector2:
	var from: Vector2 = meal["from"]
	var t: float = meal["time"] / MEAL_SECONDS
	var depth := lerpf(from.length(), minf(from.length(), 0.52), smoothstep(0.10, 0.62, t))
	return from.normalized().rotated(0.45 * smoothstep(0.2, 1.0, t)) * depth


func _meal_size(meal: Dictionary) -> float:
	var radius: float = _shown[meal["cell"]]["radius"]
	return minf(_food_size(meal["seed"]) / radius, 0.24)


func _food_seed(key: Vector2i) -> float:
	return float(hash(key) % 1009) / 1009.0


## Le pont ne donne pas encore de genre : il est tiré de la position, donc stable.
func _food_kind(luck: float) -> int:
	if luck < 0.40:
		return KIND_DROPLET
	if luck < 0.64:
		return KIND_ALGAE
	return KIND_DIATOM if luck < 0.86 else KIND_CRYSTAL


## Jamais sous cinq pixels : la nourriture doit rester lisible à tous les paliers.
func _food_size(luck: float) -> float:
	return maxf(FOOD_RADIUS_UM, _um_per_px() * 5.0) * (1.0 + 0.4 * fmod(luck * 17.0, 1.0))


## Paires de membranes qui se touchent : chacune reçoit le même plan, la petite cède le plus.
func _find_contacts() -> void:
	_contacts.clear()
	if _off.has("contacts"):
		return
	var half := get_viewport_rect().size * _um_per_px() * 0.5
	var near: Array[Dictionary] = []
	var widest := 0.0
	for state: Dictionary in _shown.values():
		var gap: Vector2 = (state["pos"] - _camera).abs()
		var margin: float = state["radius"] * 1.4
		if gap.x < half.x + margin and gap.y < half.y + margin:
			near.append(state)
			widest = maxf(widest, state["radius"])
	near.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["pos"].x < b["pos"].x)
	for i in near.size():
		var a := near[i]
		var at: Vector2 = a["pos"]
		var radius: float = a["radius"]
		for j in range(i + 1, near.size()):
			var b := near[j]
			var gap: Vector2 = b["pos"] - at
			if gap.x > (radius + widest) * 1.4:
				break
			var reach: float = (radius + b["radius"]) * 1.4
			if gap.length_squared() < reach * reach and gap != Vector2.ZERO:
				_press(a, b, gap)


func _press(a: Dictionary, b: Dictionary, gap: Vector2) -> void:
	var angle := gap.angle()
	var reach_a: float = _atlas.extent(a["row"], angle - a["heading"]) * a["radius"]
	var reach_b: float = _atlas.extent(b["row"], angle + PI - b["heading"]) * b["radius"]
	var overlap := reach_a + reach_b - gap.length()
	if overlap <= 0.0:
		return
	# L'une est presque entièrement sur l'autre : ce n'est plus un contact, on relâche.
	overlap *= 1.0 - smoothstep(1.1, 1.7, overlap / minf(reach_a, reach_b))
	var share := reach_b / (reach_a + reach_b)
	_add_contact(a, angle, reach_a, overlap * share)
	_add_contact(b, angle + PI, reach_b, overlap * (1.0 - share))


func _add_contact(state: Dictionary, angle: float, reach: float, cut: float) -> void:
	var radius: float = state["radius"]
	var depth := minf(cut, reach * MAX_SQUASH) / radius
	if depth < 0.002:
		return
	var normal := Vector2.from_angle(angle - state["heading"])
	var list: Array = _contacts.get_or_add(state["id"], [])
	list.append(Vector4(normal.x, normal.y, reach / radius - depth, minf(depth, 0.35)))


## Remplit la ligne `i` de la texture des déformations.
func _write_deform(i: int, state: Dictionary, is_player: bool) -> void:
	if i >= DEFORM_ROWS:
		return
	var start := i * DEFORM_COLUMNS * 4
	var bulge := 0.0
	var list: Array = _contacts.get(state["id"], [])
	if list.size() > MAX_CONTACTS:
		list.sort_custom(func(a: Vector4, b: Vector4) -> bool: return a.w > b.w)
	for k in mini(list.size(), MAX_CONTACTS):
		var contact: Vector4 = list[k]
		for axis in 4:
			_deform[start + k * 4 + axis] = contact[axis]
		bulge += contact.w * 0.22
	var own := start + MAX_CONTACTS * 4
	_deform[own] = state["seed"]
	_deform[own + 1] = minf(bulge, 0.07)
	_deform[own + 2] = state["glow"]
	_deform[own + 3] = state["hurt"]
	var wave := own + (1 + MAX_MEALS) * 4
	if is_player and _tier_time < TIER_SECONDS:
		_deform[wave] = maxf(_tier_time / TIER_SECONDS, 0.001)
	_deform[wave + 2] = state["hurt_angle"]
	_deform[wave + 3] = _vigor if is_player else 0.0


func _write_meals(row_of: Dictionary) -> void:
	var used := {}
	# Les plus récentes d'abord : ce sont elles qui ouvrent la membrane.
	for k in range(_meals.size() - 1, -1, -1):
		var meal := _meals[k]
		var i: int = row_of[meal["cell"]]
		var slot: int = used.get(i, 0)
		if i >= DEFORM_ROWS or slot >= MAX_MEALS:
			continue
		used[i] = slot + 1
		var start := (i * DEFORM_COLUMNS + MAX_CONTACTS + 1 + slot) * 4
		var place := _meal_place(meal)
		_deform[start] = place.x
		_deform[start + 1] = place.y
		_deform[start + 2] = _meal_size(meal)
		_deform[start + 3] = meal["time"] / MEAL_SECONDS


func _draw_cells(player_id: int) -> void:
	var ids := _shown.keys()
	# Les grandes d'abord : une petite cellule passe toujours devant.
	ids.sort_custom(func(a: int, b: int) -> bool: return _shown[a]["radius"] > _shown[b]["radius"])
	var mesh := _cells.multimesh
	if mesh.instance_count < ids.size():
		mesh.instance_count = ids.size() + 32
	mesh.visible_instance_count = ids.size()
	_deform.resize(DEFORM_COLUMNS * DEFORM_ROWS * 4)
	_deform.fill(0.0)
	var row_of := {}
	for i in ids.size():
		row_of[ids[i]] = i
		var state: Dictionary = _shown[ids[i]]
		var pigment := PLAYER_PIGMENT if ids[i] == player_id else _pigment_of(state)
		var blur := 0.0
		if ids[i] != player_id:
			# Un corps bien plus gros que la profondeur de champ n'est jamais tout à fait net.
			blur = clampf((state["radius"] / (_view_um / VIEW_IN_RADII) - 1.6) * 0.003, 0.0, 0.006)
		var radius: float = state["radius"] * (1.0 + state["pulse"])
		_put_cell(mesh, i, state["pos"], state["heading"], radius)
		mesh.set_instance_color(i, Color(pigment, state["radius"]))
		var data := Color(state["row"], state["effort"], state["beat"], blur)
		mesh.set_instance_custom_data(i, data)
		_write_deform(i, state, ids[i] == player_id)
	_write_meals(row_of)
	var bytes := _deform.to_byte_array()
	_deform_image.set_data(DEFORM_COLUMNS, DEFORM_ROWS, false, Image.FORMAT_RGBAF, bytes)
	_deform_texture.update(_deform_image)


## Teinte des autres cellules, par espèce. La partie la remplace pour les lignées rivales.
func _pigment_of(state: Dictionary) -> Color:
	return PIGMENTS[posmod(state["species"], PIGMENTS.size())]


func _put_cell(mesh: MultiMesh, i: int, at: Vector2, heading: float, radius: float) -> void:
	mesh.set_instance_transform_2d(i, Transform2D(heading, Vector2.ONE * radius, 0.0, at))


func _draw_food() -> void:
	var mesh := _food.multimesh
	var count := _food_seen.size() + _meals.size()
	if mesh.instance_count < count:
		mesh.instance_count = count + 64
	mesh.visible_instance_count = count
	var i := 0
	var tempting := _view_um / VIEW_IN_RADII * 2.6
	for key: Vector2i in _food_seen:
		var luck := _food_seed(key)
		var size := _food_size(luck)
		var phase := luck * 40.0
		# Dérive douce autour de la vraie position, sans jamais s'en éloigner.
		var drift := Vector2(sin(_clock * 0.7 + phase), cos(_clock * 0.55 + phase * 1.7))
		var at: Vector2 = _food_seen[key] + drift * size * 0.22
		# À portée du joueur, elle s'illumine : l'envie avant la prise.
		var shine := 1.0 - smoothstep(tempting * 0.4, tempting, at.distance_to(_camera))
		var angle := luck * TAU + 0.35 * sin(_clock * 0.4 + phase)
		# Chaque sorte a son allure : la miette tressaute, la fibre tourne, la perle tangue.
		match _food_kind(luck):
			KIND_ALGAE:
				at += (
					Vector2(sin(_clock * 9.0 + phase * 3.0), cos(_clock * 11.0 + phase))
					* size
					* 0.07
				)
				angle += _clock * (0.6 if luck > 0.12 else -0.6)
			KIND_DIATOM:
				angle += sin(_clock * 0.3 + phase) * 1.2
				at += Vector2.from_angle(angle) * sin(_clock * 1.4 + phase) * size * 0.25
			KIND_CRYSTAL:
				at.y += sin(_clock * 1.7 + phase) * size * 0.18
				size *= 1.0 + 0.05 * sin(_clock * 2.4 + phase)
				angle = 0.0
		_put_speck(mesh, i, at, angle, size, Color(luck, 0.0, _food_kind(luck), shine))
		i += 1
	for meal in _meals:
		var state: Dictionary = _shown[meal["cell"]]
		var t: float = meal["time"] / MEAL_SECONDS
		var offset := _meal_place(meal).rotated(state["heading"])
		var size: float = _meal_size(meal) * state["radius"] * (1.0 - 0.6 * smoothstep(0.3, 1.0, t))
		var luck: float = meal["seed"]
		var at: Vector2 = state["pos"] + offset * state["radius"]
		var data := Color(luck, t, _food_kind(luck), 1.0 - t)
		_put_speck(mesh, i, at, luck * TAU + t * 1.5, size, data)
		i += 1


func _draw_sparks(delta: float) -> void:
	for spark in _sparks:
		spark["age"] += delta
		spark["place"] += spark["push"] * delta
		spark["push"] *= exp(-1.9 * delta)
	_sparks = _sparks.filter(
		func(spark: Dictionary) -> bool:
			return spark["age"] < spark["life"] and (spark["cell"] < 0 or _shown.has(spark["cell"]))
	)
	var mesh := _glints.multimesh
	mesh.visible_instance_count = _sparks.size()
	for i in _sparks.size():
		var spark := _sparks[i]
		var at: Vector2 = spark["place"]
		if spark["cell"] >= 0:
			var state: Dictionary = _shown[spark["cell"]]
			at = state["pos"] + at.rotated(state["heading"]) * state["radius"]
		var data := Color(spark["seed"], spark["age"] / spark["life"], spark["kind"], 0.0)
		_put_speck(mesh, i, at, spark["seed"] * TAU, spark["size"] * _view_um, data)


func _put_speck(
	mesh: MultiMesh, i: int, at: Vector2, angle: float, size: float, data: Color
) -> void:
	mesh.set_instance_transform_2d(i, Transform2D(angle, Vector2.ONE * size, 0.0, at))
	mesh.set_instance_color(i, Color.WHITE)
	mesh.set_instance_custom_data(i, data)


## Silhouettes de l'échelle suivante : floues, lentes, loin sous le plan de jeu.
## Même principe d'octaves que les particules, donc il y en a toujours une plus grande.
func _draw_giants(cells: Array, screen: Vector2) -> void:
	if _giant_recipes.is_empty():
		var by_size := cells.duplicate()
		by_size.sort_custom(
			func(a: Dictionary, b: Dictionary) -> bool: return a["radius"] > b["radius"]
		)
		for cell: Dictionary in by_size:
			if not _giant_recipes.has(cell["recipe"]) and _giant_recipes.size() < 4:
				_giant_recipes.append(cell["recipe"])
	if _giant_recipes.is_empty():
		return
	var mesh := _giants.multimesh
	if mesh.instance_count != GIANTS:
		mesh.instance_count = GIANTS
	for i in GIANTS:
		var seeds := _giant_seeds[i]
		var level := seeds.z - log(_view_um / 100.0) / log(2.0) / GIANT_OCTAVES
		var rank := floorf(level)
		var s := level - rank
		var zoom := pow(2.0, s * GIANT_OCTAVES)
		var span := screen * 1.9 * zoom
		var drift := Vector2(sin(seeds.w), cos(seeds.w)) * _clock * 0.8 - _camera * 0.35
		var lattice := Vector2(seeds.x + rank * 0.37, seeds.y + rank * 0.61)
		lattice += drift / _um_per_px() / span
		lattice = lattice.posmod(1.0) - Vector2(0.5, 0.5)
		var heading := seeds.w + 0.03 * _clock
		var fade := smoothstep(0.0, 0.3, s) * (1.0 - smoothstep(0.7, 1.0, s))
		_put_cell(mesh, i, screen * 0.5 + lattice * span, heading, screen.y * 0.42 * zoom)
		mesh.set_instance_color(i, Color(GIANT_PIGMENT, 12.0))
		var row := _atlas.row(_giant_recipes[i % _giant_recipes.size()], _source)
		var data := Color(row, fade * 0.8, fmod(_clock * 0.8 + i, TAU), 0.055 + 0.02 * (i % 3))
		mesh.set_instance_custom_data(i, data)
