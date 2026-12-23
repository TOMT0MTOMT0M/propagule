extends Node3D
## Les névés des lieux froids : de vieilles plaques de neige en relief, aux bords arrondis et
## amincis, ourlées de terre mouillée, blotties dans les creux et à l'ombre. Affichage seul.
## Ils remplacent le givre peint sur les plantes rases, qui dessinait des taches en dents de scie.

const Place := preload("res://landscape/place.gd")
const SHADER := preload("neve.gdshader")
## Côté d'un pavé, rayon bâti autour du joueur (en pavés), distance d'affichage.
const CHUNK := 24.0
const REACH := 3
const SEEN := 75.0
## Une plaque candidate tous les `CELL` mètres.
const CELL := 2.4
const SECTORS := 40
## Anneaux (part du rayon) ; la terre mouillée en ajoute deux au-delà du bord.
const RINGS := [0.14, 0.28, 0.42, 0.55, 0.66, 0.76, 0.84, 0.91, 0.96, 1.0]

var _stage: Node
var _land: Node3D
var _frost := 0.0
var _material := ShaderMaterial.new()
var _chunks := {}
var _noise := FastNoiseLite.new()
var _banks := FastNoiseLite.new()


func _init(stage: Node) -> void:
	_stage = stage
	_land = stage.land


func _ready() -> void:
	_frost = float(Place.get_value("frost"))
	if _frost <= 0.0:
		set_process(false)
		return
	_noise.seed = 21
	_noise.frequency = 1.0
	_banks.seed = 22
	_banks.frequency = 0.09
	_material.shader = SHADER
	_land.ground.bind(_material)
	_land.trail.bind(_material)
	_unfrost(_land)
	# Le sol non plus : il blanchissait d'un tenant sous les névés, mares comprises.
	_land.ground.near_material.set_shader_parameter("site_frost", 0.0)
	_land.ground.far_material.set_shader_parameter("site_frost", 0.0)
	var here := _cell()
	for offset in _around():
		if offset.length() <= 1.5:
			_build(here + offset)


## Un pavé par image, le plus proche d'abord.
func _process(_delta: float) -> void:
	var here := _cell()
	for offset in _around():
		if not _chunks.has(here + offset):
			_build(here + offset)
			return


func _cell() -> Vector2i:
	var at: Vector2 = _stage.player.motor.position
	return Vector2i((at / CHUNK).floor())


func _around() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y in range(-REACH, REACH + 1):
		for x in range(-REACH, REACH + 1):
			out.append(Vector2i(x, y))
	out.sort_custom(
		func(a: Vector2i, b: Vector2i) -> bool: return a.length_squared() < b.length_squared()
	)
	return out


## Les plantes et l'herbe ne se givrent plus : le blanc est celui des névés.
func _unfrost(node: Node) -> void:
	var materials: Array = []
	if node is GeometryInstance3D:
		materials.append(node.material_override)
		var mesh: Mesh = null
		if node is MeshInstance3D:
			mesh = node.mesh
		elif node is MultiMeshInstance3D and node.multimesh != null:
			mesh = node.multimesh.mesh
		if mesh != null:
			for i in mesh.get_surface_count():
				materials.append(mesh.surface_get_material(i))
	for material in materials:
		if material is ShaderMaterial and material.shader != null:
			var file: String = material.shader.resource_path.get_file()
			if file == "foliage.gdshader" or file == "grass.gdshader":
				material.set_shader_parameter("site_frost", 0.0)
	for child in node.get_children():
		_unfrost(child)


func _build(key: Vector2i) -> void:
	var vertices := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var random := RandomNumberGenerator.new()
	random.seed = hash(key) + 7919
	var origin := Vector2(key) * CHUNK
	var count := int(CHUNK / CELL)
	var half: float = _land.ground.NEAR_SIZE * 0.5 - 4.0
	for j in count:
		for i in count:
			var at := origin + Vector2(i + random.randf(), j + random.randf()) * CELL
			var chance := random.randf()
			var size := random.randf()
			var turn := random.randf()
			if absf(at.x) > half or absf(at.y) > half:
				continue
			var score := _shelter(at) + _banks.get_noise_2d(at.x, at.y) * 1.3 + chance * 0.5
			if score < 1.05 - _frost * 0.92:
				continue
			_patch(
				at,
				0.35 + size * size * 0.8 + clampf(score - 0.8, 0.0, 0.3),
				turn,
				vertices,
				colors,
				indices
			)
	var node := MeshInstance3D.new()
	_chunks[key] = node
	add_child(node)
	if indices.is_empty():
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = _normals(vertices, indices)
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	node.mesh = mesh
	node.material_override = _material
	node.visibility_range_end = SEEN
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Positif dans un creux ou sur un versant à l'ombre, négatif sur une bosse exposée.
func _shelter(at: Vector2) -> float:
	var ground: Node3D = _land.ground
	var here: float = ground.height(at.x, at.y)
	var around := 0.0
	for way: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
		around += ground.height(at.x + way.x * 2.5, at.y + way.y * 2.5)
	var fall: float = ground.height(at.x, at.y + 1.0) - ground.height(at.x, at.y - 1.0)
	return clampf((around * 0.25 - here) * 3.0, -0.7, 0.7) + clampf(fall * 0.5, -0.25, 0.35)


## Une lentille allongée en travers du vent, au contour en lobes, qui épouse le sol.
func _patch(
	at: Vector2,
	radius: float,
	turn: float,
	vertices: PackedVector3Array,
	colors: PackedColorArray,
	indices: PackedInt32Array
) -> void:
	var ground: Node3D = _land.ground
	var water: float = _land.water_level(at.y)
	# Ni dans l'eau, ni sur la grève, ni accrochée à une pente raide.
	if ground.height(at.x, at.y) - water < 0.25:
		return
	var steep := Vector2(
		ground.height(at.x + radius, at.y) - ground.height(at.x - radius, at.y),
		ground.height(at.x, at.y + radius) - ground.height(at.x, at.y - radius)
	)
	if steep.length() / (2.0 * radius) > 0.3:
		return
	var long := Vector2.from_angle(0.5 + (turn - 0.5) * 1.2)
	var stretch := 1.25 + absf(turn - 0.5) * 1.4
	var thick := 0.06 + minf(radius, 1.2) * 0.07
	var first := vertices.size()
	var rings := RINGS.size() + 2
	vertices.append(Vector3(at.x, ground.height(at.x, at.y) + thick, at.y))
	colors.append(Color(1.0, 1.0, 1.0))
	for k in rings:
		for s in SECTORS:
			var round := Vector2.from_angle(TAU * s / SECTORS)
			var lobes := 1.0 + _noise.get_noise_3d(round.x * 1.1 + at.x, round.y * 1.1, at.y) * 0.5
			lobes += _noise.get_noise_3d(round.x * 3.5, round.y * 3.5 + at.x, at.y) * 0.07
			var wet := maxi(k - RINGS.size() + 1, 0)
			var part: float = RINGS[mini(k, RINGS.size() - 1)]
			var out := radius * lobes * part + wet * (0.07 + radius * 0.07)
			var flat := at + (long * round.x * stretch + long.orthogonal() * round.y) * out
			var rise := sqrt(1.0 - part * part * 0.985) - 0.12 * part
			var bumps := 1.0 + _noise.get_noise_2d(flat.x * 1.7, flat.y * 1.7) * 0.45
			var height: float = ground.height(flat.x, flat.y)
			# Sur la grève, la plaque s'efface dans le sol.
			var dry := smoothstep(0.08, 0.25, height - water)
			var y := height + 0.018 - 0.005 * wet + thick * rise * bumps * dry - 0.06 * (1.0 - dry)
			vertices.append(Vector3(flat.x, y, flat.y))
			# r : neige ; g : humidité de l'ourlet ; b : épaisseur restante.
			var damp := 1.0 if wet == 0 else (0.75 if wet == 1 else 0.0)
			colors.append(Color(1.0 if wet == 0 else 0.0, damp, maxf(rise, 0.0) * dry))
	for s in SECTORS:
		var t := (s + 1) % SECTORS
		indices.append_array([first, first + 1 + s, first + 1 + t])
		for k in rings - 1:
			var a := first + 1 + k * SECTORS
			var b := a + SECTORS
			indices.append_array([a + s, b + s, b + t, a + s, b + t, a + t])


func _normals(vertices: PackedVector3Array, indices: PackedInt32Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	out.resize(vertices.size())
	for i in range(0, indices.size(), 3):
		var a := vertices[indices[i]]
		var face := (vertices[indices[i + 2]] - a).cross(vertices[indices[i + 1]] - a)
		if face.y < 0.0:
			face = -face
		for k in 3:
			out[indices[i + k]] += face
	for i in out.size():
		out[i] = out[i].normalized()
	return out
