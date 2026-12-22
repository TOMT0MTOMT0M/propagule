extends Node2D
## Scène de la preuve 001 : lit l'état d'une source (pont Rust ou faux monde), le dessine
## comme sous un microscope, et n'envoie qu'une direction. Aucune règle de jeu ici.
##
## Arguments après `--` : `--mock`, `--seed=N`, `--tier=N`, `--demo` (direction automatique,
## contrôles ignorés, pour les captures), `--crowd=N` (faux monde rempli, pour la mesure),
## `--off=a,b` (coupe des effets : field, split, glow, grain, lens, giants, grains).

const MockWorld := preload("res://scripts/mock_world.gd")
const RecipeAtlas := preload("res://scripts/recipe_atlas.gd")
const CELL_SHADER := preload("res://shaders/cell.gdshader")
const BACKDROP_SHADER := preload("res://shaders/backdrop.gdshader")
const PARTICLE_SHADER := preload("res://shaders/particles.gdshader")
const FOOD_SHADER := preload("res://shaders/food.gdshader")
const LENS_SHADER := preload("res://shaders/lens.gdshader")

## Hauteur de la vue, en rayons du joueur, juste après un palier.
const VIEW_IN_RADII := 7.4
const ZOOM_SECONDS := 1.6
const STICK_DEADZONE := 0.18
## Demi-côté du rectangle d'une cellule, en rayons : laisse la place aux battants.
const CELL_EXTENT := 2.2
## Taille dessinée seulement : le pont ne donne que les positions (2 µm côté simulation).
const FOOD_RADIUS_UM := 2.0
const FAR_GRAINS := 2700
const NEAR_GRAINS := 900
const GRAIN_OCTAVES := 1.6
const GIANTS := 9
## Les géants sont trop loin pour garder leur couleur : une ombre bleutée, comme en vrai.
const GIANT_PIGMENT := Color(0.95, 0.72, 0.58)
const GIANT_OCTAVES := 1.5

## Pigments absorbés (et non couleurs) : ambre pour le joueur, puis une teinte par espèce.
const PLAYER_PIGMENT := Color(0.08, 0.40, 1.05)
const PIGMENTS: Array[Color] = [
	Color(0.10, 0.42, 0.62),
	Color(0.85, 0.42, 0.32),
	Color(0.42, 0.72, 0.52),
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

var _backdrop := ColorRect.new()
var _giants := MultiMeshInstance2D.new()
var _far_grains := MultiMeshInstance2D.new()
var _world := Node2D.new()
var _food := MultiMeshInstance2D.new()
var _cells := MultiMeshInstance2D.new()
var _near_grains := MultiMeshInstance2D.new()
var _lens := ColorRect.new()


func _ready() -> void:
	_read_options()
	use_mock = _options.has("mock") or not _bridge_is_ready()
	_open_source()
	_build_layers()
	_update_view(0.0)


func _process(delta: float) -> void:
	_clock += delta
	_source.call("send_move", _wanted_direction())
	_source.call("tick", delta)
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
	add_child(_world)
	_food.multimesh = _multimesh(1.6, false)
	_food.material = _material(FOOD_SHADER)
	_world.add_child(_food)
	_setup_cells(_cells)
	_world.add_child(_cells)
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
			_:
				push_error("CELL_PROOF: unknown effect %s" % effect)


func _setup_cells(node: MultiMeshInstance2D) -> void:
	node.multimesh = _multimesh(CELL_EXTENT, true)
	node.material = _material(CELL_SHADER)
	node.material.set_shader_parameter("outline_tex", _atlas.outline_texture)
	node.material.set_shader_parameter("organelle_tex", _atlas.organelle_texture)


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
	_track_cells(cells, delta)
	if _shown.has(player["id"]):
		_camera = _shown[player["id"]]["pos"]
	else:
		_camera = player["pos"]
	_update_zoom(player, delta)

	var screen := get_viewport_rect().size
	_world.position = screen * 0.5 - _camera / _um_per_px()
	_world.scale = Vector2.ONE / _um_per_px()
	_draw_cells(player["id"])
	_draw_food(_source.call("food"))
	_draw_giants(cells, screen)
	_atlas.flush()

	_backdrop.size = screen
	_lens.size = screen
	_backdrop.material.set_shader_parameter("drift", _camera / _view_um)
	_backdrop.material.set_shader_parameter("aspect", screen.x / screen.y)
	var blink := sin(PI * clampf(_zoom_time / ZOOM_SECONDS, 0.0, 1.0))
	_lens.material.set_shader_parameter("defocus", blink * blink * 0.7)
	for node: CanvasItem in [_backdrop, _giants, _far_grains, _cells, _near_grains, _lens]:
		node.material.set_shader_parameter("clock", _clock)
	for node: CanvasItem in [_far_grains, _near_grains]:
		node.material.set_shader_parameter("screen", screen)
		node.material.set_shader_parameter("camera_um", _camera)
		node.material.set_shader_parameter("um_per_px", _um_per_px())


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
		_zoom_time = 0.0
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
		var before: Vector2 = state["pos"]
		state["pos"] = before.lerp(at, follow)
		state["heading"] = lerp_angle(state["heading"], cell["heading"], follow)
		state["radius"] = lerpf(state["radius"], radius, follow)
		if delta > 0.0:
			var speed: float = before.distance_to(state["pos"]) / delta
			var effort := clampf(speed / (radius * 1.8), 0.0, 1.0)
			state["effort"] = lerpf(state["effort"], effort, 1.0 - exp(-4.0 * delta))
		state["beat"] = fmod(state["beat"] + delta * (1.5 + 15.0 * state["effort"]), TAU)
		state["species"] = cell["species"]
		state["row"] = _atlas.row(cell["recipe"], _source)
		alive[id] = state
	_shown = alive


func _draw_cells(player_id: int) -> void:
	var ids := _shown.keys()
	# Les grandes d'abord : une petite cellule passe toujours devant.
	ids.sort_custom(func(a: int, b: int) -> bool: return _shown[a]["radius"] > _shown[b]["radius"])
	var mesh := _cells.multimesh
	if mesh.instance_count < ids.size():
		mesh.instance_count = ids.size() + 32
	mesh.visible_instance_count = ids.size()
	for i in ids.size():
		var state: Dictionary = _shown[ids[i]]
		var pigment := PIGMENTS[posmod(state["species"], PIGMENTS.size())]
		var blur := 0.0
		if ids[i] == player_id:
			pigment = PLAYER_PIGMENT
		else:
			# Un corps bien plus gros que la profondeur de champ n'est jamais tout à fait net.
			blur = clampf((state["radius"] / (_view_um / VIEW_IN_RADII) - 1.2) * 0.008, 0.0, 0.02)
		_put_cell(mesh, i, state["pos"], state["heading"], state["radius"])
		mesh.set_instance_color(i, Color(pigment, state["radius"]))
		var data := Color(state["row"], state["effort"], state["beat"], blur)
		mesh.set_instance_custom_data(i, data)


func _put_cell(mesh: MultiMesh, i: int, at: Vector2, heading: float, radius: float) -> void:
	mesh.set_instance_transform_2d(i, Transform2D(heading, Vector2.ONE * radius, 0.0, at))


func _draw_food(points: PackedVector2Array) -> void:
	var mesh := _food.multimesh
	if mesh.instance_count < points.size():
		mesh.instance_count = points.size() + 64
	mesh.visible_instance_count = points.size()
	# Jamais sous quatre pixels : la nourriture doit rester lisible à tous les paliers.
	var radius := maxf(FOOD_RADIUS_UM, _um_per_px() * 4.0)
	for i in points.size():
		var at := points[i]
		# Variation continue selon la position : rien ne saute quand la liste se décale.
		var size := radius * (1.0 + 0.3 * sin(at.x * 0.31 + at.y * 0.17))
		var angle := at.x * 0.05 + at.y * 0.07
		mesh.set_instance_transform_2d(i, Transform2D(angle, Vector2.ONE * size, 0.0, at))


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
