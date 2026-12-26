extends Node3D
## Les lacs du monde ouvert : une nappe par lac de la carte, à son niveau, posée à une place fixe du
## monde. Les nappes viennent du pont (`WorldGround.lakes`, `request_lake`, `poll_lake`), qui les
## bâtit sur les hauteurs vraies ; chacune n'est demandée qu'une fois, puis gardée.
##
## Le corps et la caméra lisent le même niveau que l'image : `level_at`.

const SHADER := preload("res://world/shaders/open_lake.gdshader")
const OpenGround := preload("res://world/open_ground.gd")
const CELL := 48
## Tour du monde, en mètres : la carte s'y referme d'est en ouest.
const TURN := 64512
## Un lac est demandé quand le joueur est à cette distance de son bord : le sol dessiné, et de quoi
## bâtir la nappe avant qu'il n'y entre (m).
const ASK := 3000.0
## Le plus loin que l'on voie le sol, donc un lac (m).
const SEEN := 1600.0
const NONE := -10000.0


class Lake:
	var number := 0
	var level := 0.0
	## Coin nord-ouest dans le monde et étendue (m).
	var corner := Vector2i.ZERO
	var size := Vector2.ZERO
	var asked := false
	var pitch := 1.0
	var wide := 0
	var surface := PackedFloat32Array()
	var node: MeshInstance3D
	## Coin dans le repère de Godot, au tour du monde le plus proche du joueur.
	var at := Vector2.INF


var lakes: Array[Lake] = []
var _ground: OpenGround
## Celles de la mer et du ciel : la lumière du jour et la météo n'écrivent que là.
var _sources: Array[ShaderMaterial] = []
var _matter := ShaderMaterial.new()
var _shared := PackedStringArray()
var _window := PackedInt32Array()
var _corner := Vector2.INF
## Le corps, pour son onde : sa place d'avant, et sa vitesse lissée (m/s).
var _body := Vector2.INF
var _speed := Vector2.ZERO


func _init(ground: OpenGround, sources: Array[ShaderMaterial]) -> void:
	_ground = ground
	_sources = sources
	_matter.shader = SHADER
	for uniform: Dictionary in SHADER.get_shader_uniform_list():
		if not uniform.name.begins_with("drawn_"):
			_shared.append(uniform.name)


## Une image, après le sol. `eye` : le joueur vu de dessus, dans le repère de Godot.
func follow(eye: Vector2) -> void:
	if lakes.is_empty():
		_read()
	place(eye)
	for lake in lakes:
		var gap := _gap(lake, eye)
		if gap < ASK and not lake.asked:
			lake.asked = true
			_ground.source.call("request_lake", lake.number)
		if lake.node != null and lake.node.visible != (gap < SEEN):
			lake.node.visible = gap < SEEN
	_take()
	_tell_body(eye)
	for key in _shared:
		var value: Variant = null
		for source in _sources:
			if value == null:
				value = source.get_shader_parameter(key)
		if value != null and value != _matter.get_shader_parameter(key):
			_matter.set_shader_parameter(key, value)


## Repose chaque nappe dans le repère de Godot, au tour du monde le plus proche. À appeler dans
## l'image même d'un recentrage.
func place(eye: Vector2) -> void:
	for lake in lakes:
		var origin := lake.corner - _ground.anchor * int(OpenGround.STEP)
		var turns := roundi((eye.x - origin.x - lake.size.x * 0.5) / TURN)
		var at := Vector2(origin + Vector2i(turns * TURN, 0))
		if at == lake.at:
			continue
		lake.at = at
		if lake.node != null:
			lake.node.position = Vector3(at.x, lake.level, at.y)
	_tell_window()


## Les lacs à portée de vue sont tous là.
func is_settled(eye: Vector2) -> bool:
	for lake in lakes:
		if lake.node == null and _gap(lake, eye) < SEEN:
			return false
	return not lakes.is_empty()


## Surface de l'eau d'un lac à cette place, sur le triangle dessiné ; `-INF` sans nappe.
func level_at(at: Vector2) -> float:
	var out := -INF
	for lake in lakes:
		if lake.node == null:
			continue
		var cell := (at - lake.at) / lake.pitch
		var tall := lake.surface.size() / lake.wide
		var i := floori(cell.x)
		var j := floori(cell.y)
		if i < 0 or j < 0 or i >= lake.wide - 1 or j >= tall - 1:
			continue
		var u := cell.x - i
		var v := cell.y - j
		var from := j * lake.wide + i
		var right := lake.surface[from + 1]
		var down := lake.surface[from + lake.wide]
		var tip := lake.surface[from]
		var over := tip + (right - tip) * u + (down - tip) * v
		if u + v > 1.0:
			tip = lake.surface[from + lake.wide + 1]
			over = tip + (down - tip) * (1.0 - u) + (right - tip) * (1.0 - v)
		if minf(tip, minf(right, down)) > NONE:
			out = maxf(out, lake.level + over)
	return out


## Du joueur au bord de l'étendue du lac, vu de dessus.
func _gap(lake: Lake, eye: Vector2) -> float:
	var half := lake.size * 0.5
	return ((eye - lake.at - half).abs() - half).max(Vector2.ZERO).length()


func _read() -> void:
	for found: Dictionary in _ground.source.call("lakes"):
		var lake := Lake.new()
		lake.number = lakes.size()
		lake.level = found.level
		lake.corner = found.corner * CELL
		lake.size = Vector2(found.size * CELL)
		lakes.append(lake)


func _take() -> void:
	var made: Dictionary = _ground.source.call("poll_lake")
	if made.is_empty():
		return
	var lake := lakes[made.number]
	lake.pitch = made.pitch
	lake.wide = made.wide
	lake.surface = made.surface
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = made.vertices
	arrays[Mesh.ARRAY_INDEX] = made.indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	lake.node = MeshInstance3D.new()
	lake.node.mesh = mesh
	lake.node.material_override = _matter
	lake.node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lake.node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(lake.node)
	lake.node.position = Vector3(lake.at.x, lake.level, lake.at.y)


## L'eau s'ouvre autour du corps : sa place, sa vitesse, et ce qu'il a d'eau sous lui.
func _tell_body(at: Vector2) -> void:
	var delta := get_process_delta_time()
	var gone := at - _body
	_body = at
	# Un saut est un recentrage ou un voyage, pas une nage.
	if delta > 0.0 and gone.length() < 1.0:
		_speed = _speed.lerp(gone / delta, 1.0 - exp(-delta * 6.0))
	var deep := maxf(level_at(at) - _ground.height(at.x, at.y), 0.0)
	_matter.set_shader_parameter("drawn_body", at)
	_matter.set_shader_parameter("drawn_body_speed", _speed)
	var stir := lerpf(0.2, 1.0, smoothstep(0.1, 1.5, _speed.length()))
	_matter.set_shader_parameter("drawn_body_wave", smoothstep(0.05, 0.4, deep) * stir)


## Une nappe s'arrête où s'arrête le sol dessiné : sans fond, elle flotterait dans le vide.
func _tell_window() -> void:
	var ring := OpenGround.WIDE
	var kept := OpenGround.KEPT[ring]
	var first: Vector2i = _ground._middle[ring] - Vector2i.ONE * (kept >> 1)
	var table := PackedInt32Array()
	for y in kept:
		for x in kept:
			table.append(int(_ground._shown(ring, first + Vector2i(x, y))))
	var corner := (
		Vector2(first - _ground.anchor * OpenGround.PER_STEP[ring]) * OpenGround.SIDE[ring]
	)
	if table != _window or corner != _corner:
		_window = table
		_corner = corner
		_matter.set_shader_parameter("drawn_at", table)
		_matter.set_shader_parameter("drawn_corner", corner)
