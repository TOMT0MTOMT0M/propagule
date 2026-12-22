extends Node3D
## Terrain d'essai de la preuve : creux à flaques, bras d'eau, dalle-abri, rochers, herbes, arbres.
## Il n'existe que pour montrer la météo ; le paysage du jeu lira les mêmes globaux.

const Globals := preload("globals.gd")
const SIZE := 64.0
const CELLS := 420
## x, z, rayon, profondeur
const HOLLOWS := [Vector4(1.3, 1.6, 2.0, 0.16), Vector4(-2.6, -2.5, 1.5, 0.12), Vector4(3.6, -4.5, 2.4, 0.2), Vector4(-0.8, 6.0, 1.2, 0.1), Vector4(-6.5, 2.0, 1.8, 0.14), Vector4(6.5, 3.5, 1.3, 0.1)]
const SLAB := Vector3(-5.2, 0.0, -3.0)

var ground_material := ShaderMaterial.new()
var crater_materials: Array[ShaderMaterial] = []  # à prévenir quand un cratère se forme
var _noise := FastNoiseLite.new()
var _rng := RandomNumberGenerator.new()


func build() -> void:
	Globals.ensure()
	_noise.seed = 5
	_noise.frequency = 0.07
	_rng.seed = 2200
	var materials := {"grass": _pair(0), "mud": _pair(4), "stone": _pair(3), "rock": _pair(2), "bark": _pair(7)}
	ground_material.shader = load("res://weather/shaders/ground.gdshader")
	for key: String in ["grass", "mud", "stone"]:
		ground_material.set_shader_parameter(key + "_c", materials[key][0])
		ground_material.set_shader_parameter(key + "_d", materials[key][1])
	_terrain()
	_heights()
	var water := PlaneMesh.new()
	water.size = Vector2(SIZE, SIZE)
	water.subdivide_depth = 4
	water.subdivide_width = 4
	var river := ShaderMaterial.new()
	river.shader = load("res://weather/shaders/river.gdshader")
	_node(water, river, Vector3(0, -0.45, 0))
	crater_materials.assign([ground_material, river])
	_slab(_solid(materials.rock, 0.7, Color(0.85, 0.83, 0.8)))
	_rocks(_solid(materials.rock, 0.8, Color(0.8, 0.8, 0.78)))
	_trees(_solid(materials.bark, 0.9, Color.WHITE, 1.0))
	_grass()


func _pair(layer: int) -> Array:
	var out := []
	for part: String in ["c", "d"]:
		var image := Image.new()
		var path := "res://landscape/textures/mat_%d_%s.webp" % [layer, part]
		if image.load_webp_from_buffer(FileAccess.get_file_as_bytes(path)) != OK:
			push_error("WEATHER: cannot read " + path)
			image = Image.create_empty(4, 4, false, Image.FORMAT_RGBA8)
		image.generate_mipmaps()
		out.append(ImageTexture.create_from_image(image))
	return out


func height(x: float, z: float) -> float:
	var y := 0.55 * _noise.get_noise_2d(x, z) + 0.12 * _noise.get_noise_2d(x * 4.0, z * 4.0)
	y += 0.025 * _noise.get_noise_2d(x * 17.0, z * 17.0)
	# Bras d'eau à droite, collines au loin.
	var bed := x - (9.0 + 2.5 * sin(z * 0.11))
	y -= 1.1 * exp(-bed * bed / 9.0)
	var far := smoothstep(14.0, 31.0, Vector2(x, z).length())
	y += far * far * (3.0 + 2.5 * _noise.get_noise_2d(x * 0.8 + 40.0, z * 0.8)) * smoothstep(8.0, -6.0, z)
	for hollow: Vector4 in HOLLOWS:
		var d := Vector2(x - hollow.x, z - hollow.y).length() / hollow.z
		if d < 1.6:
			var flat := 0.55 * _noise.get_noise_2d(hollow.x, hollow.y)
			y = lerpf(y, flat, smoothstep(1.6, 0.7, d))
			y -= hollow.w * smoothstep(1.0, 0.0, d + _noise.get_noise_2d(x * 9.0, z * 9.0) * 0.5)
	return y


func _basin(x: float, z: float) -> float:
	var best := 0.0
	for hollow: Vector4 in HOLLOWS:
		var d := Vector2(x - hollow.x, z - hollow.y).length() / hollow.z
		d += _noise.get_noise_2d(x * 9.0, z * 9.0) * 0.5
		best = maxf(best, smoothstep(1.0, 0.0, d))
	return best


func basins() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for hollow: Vector4 in HOLLOWS:
		out.append({"position": Vector3(hollow.x, height(hollow.x, hollow.y), hollow.y), "radius": hollow.z * 0.6, "depth": hollow.w, "wet": false})
	return out


func _terrain() -> void:
	var side := CELLS + 1
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	verts.resize(side * side)
	normals.resize(side * side)
	colors.resize(side * side)
	for j in side:
		for i in side:
			# Maille resserrée au centre : les traces et les flaques s'y voient de près.
			var u := i / float(CELLS) * 2.0 - 1.0
			var v := j / float(CELLS) * 2.0 - 1.0
			var x := signf(u) * pow(absf(u), 1.6) * SIZE * 0.5
			var z := signf(v) * pow(absf(v), 1.6) * SIZE * 0.5
			var at := j * side + i
			verts[at] = Vector3(x, height(x, z), z)
			normals[at] = Vector3(height(x - 0.1, z) - height(x + 0.1, z), 0.2, height(x, z - 0.1) - height(x, z + 0.1)).normalized()
			colors[at] = Color(_basin(x, z), 0, 0)
	for j in CELLS:
		for i in CELLS:
			var a := j * side + i
			indices.append_array([a, a + 1, a + side, a + 1, a + side + 1, a + side])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_node(mesh, ground_material, Vector3.ZERO)


func _heights() -> void:
	var res := 384
	var data := PackedFloat32Array()
	data.resize(res * res * 2)
	for j in res:
		for i in res:
			var x := (i + 0.5) / res * SIZE - SIZE * 0.5
			var z := (j + 0.5) / res * SIZE - SIZE * 0.5
			var y := height(x, z)
			var roof := y
			if absf(x - SLAB.x) < 1.7 and absf(z - SLAB.z) < 1.3:
				roof = 2.0
			data[(j * res + i) * 2] = y
			data[(j * res + i) * 2 + 1] = roof
	var image := Image.create_from_data(res, res, false, Image.FORMAT_RGF, data.to_byte_array())
	Globals.put(&"wx_height_map", ImageTexture.create_from_image(image))
	Globals.put(&"wx_frame", Vector3(0.0, 0.0, SIZE))


func _node(mesh: Mesh, material: Material, at: Vector3, turn := Vector3.ZERO) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = at
	node.rotation = turn
	add_child(node)
	return node


func _solid(pair: Array, tiles: float, tint: Color, bend := 0.0) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = load("res://weather/shaders/solid.gdshader")
	material.set_shader_parameter("albedo_map", pair[0])
	material.set_shader_parameter("detail_map", pair[1])
	material.set_shader_parameter("tiles", tiles)
	material.set_shader_parameter("tint", Vector3(tint.r, tint.g, tint.b))
	material.set_shader_parameter("bend", bend)
	return material


## Pierre ou béton cassé : une grille sphérique poussée par du bruit, à facettes adoucies.
func _lump(size: Vector3, rough: float, boxy: float) -> ArrayMesh:
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 48
	sphere.rings = 28
	var arrays := sphere.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var offset := _rng.randf() * 100.0
	for i in verts.size():
		var v := verts[i]
		var shaped := Vector3(signf(v.x) * pow(absf(v.x), boxy), signf(v.y) * pow(absf(v.y), boxy), signf(v.z) * pow(absf(v.z), boxy))
		var n := _noise.get_noise_3dv(v * 14.0 + Vector3.ONE * offset) + 0.4 * _noise.get_noise_3dv(v * 45.0)
		verts[i] = shaped * size * (1.0 + n * rough)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for index: int in arrays[Mesh.ARRAY_INDEX]:
		tool.add_vertex(verts[index])
	tool.index()
	tool.generate_normals()
	return tool.commit()


func _slab(material: ShaderMaterial) -> void:
	var y := height(SLAB.x, SLAB.z)
	_node(_lump(Vector3(1.9, 0.17, 1.45), 0.12, 0.25), material, Vector3(SLAB.x, y + 1.25, SLAB.z), Vector3(0.05, 0.25, -0.03))
	for dx: float in [-1.3, 1.25]:
		_node(_lump(Vector3(0.32, 0.72, 0.6), 0.22, 0.4), material, Vector3(SLAB.x + dx, y + 0.5, SLAB.z - dx * 0.2), Vector3(0, _rng.randf(), 0))


func _rocks(material: ShaderMaterial) -> void:
	var spots := [Vector3(3.9, 0.55, 1.0), Vector3(2.9, 0.3, 2.4), Vector3(-3.2, 0.35, 3.0), Vector3(5.6, 0.8, -8.0), Vector3(-9.0, 1.2, -9.0), Vector3(0.0, 0.25, -7.0)]
	for i in 40:
		spots.append(Vector3(_rng.randf_range(-16, 16), _rng.randf_range(0.06, 0.2), _rng.randf_range(-18, 9)))
	for spot: Vector3 in spots:
		var size := Vector3(spot.y, spot.y * 0.65, spot.y * _rng.randf_range(0.7, 1.2))
		_node(_lump(size, 0.35, 0.7), material, Vector3(spot.x, height(spot.x, spot.z) + size.y * 0.35, spot.z), Vector3(0.1, _rng.randf() * TAU, 0.1))


func _limb(tool: SurfaceTool, from: Vector3, to: Vector3, a: float, b: float) -> void:
	var axis := (to - from).normalized()
	var side := axis.cross(Vector3(0.3, 0.1, 1.0)).normalized()
	for i in 10:
		var u := side.rotated(axis, i / 10.0 * TAU)
		var v := side.rotated(axis, (i + 1) / 10.0 * TAU)
		for point: Array in [[from + u * a, u], [to + v * b, v], [to + u * b, u], [from + u * a, u], [from + v * a, v], [to + v * b, v]]:
			tool.set_normal(point[1])
			tool.add_vertex(point[0])


func _trees(bark: ShaderMaterial) -> void:
	var wood := SurfaceTool.new()
	wood.begin(Mesh.PRIMITIVE_TRIANGLES)
	var clumps: Array[Vector3] = []
	for at: Vector2 in [Vector2(-8.5, -8.0), Vector2(1.5, -13.0), Vector2(6.0, -12.0), Vector2(-13.0, 0.0), Vector2(14.0, -6.0), Vector2(-4.0, -17.0), Vector2(17.0, -17.0)]:
		var base := Vector3(at.x, height(at.x, at.y) - 0.1, at.y)
		var high := _rng.randf_range(3.6, 5.6)
		var top := base + Vector3(_rng.randf_range(-0.5, 0.5), high, _rng.randf_range(-0.5, 0.5))
		_limb(wood, base, top, 0.24, 0.09)
		clumps.append(top)
		for i in 7:
			var from := base.lerp(top, _rng.randf_range(0.45, 0.92))
			var angle := i * 2.4
			var to := from + Vector3(cos(angle) * 1.3, _rng.randf_range(0.4, 1.1), sin(angle) * 1.3)
			_limb(wood, from, to, 0.08, 0.025)
			clumps.append(to)
	_node(wood.commit(), bark, Vector3.ZERO)
	var image := Image.new()
	if image.load_webp_from_buffer(FileAccess.get_file_as_bytes("res://landscape/textures/leaf_1_c.webp")) != OK:
		push_error("WEATHER: cannot read leaf texture")
		return
	image.generate_mipmaps()
	var material := ShaderMaterial.new()
	material.shader = load("res://weather/shaders/foliage.gdshader")
	material.set_shader_parameter("leaf", ImageTexture.create_from_image(image))
	material.set_shader_parameter("tint", Color(0.82, 0.88, 0.7))
	var quad := QuadMesh.new()
	quad.size = Vector2(0.75, 0.75)
	var cards: Array[Transform3D] = []
	for clump in clumps:
		for i in 34:
			var offset := Vector3(_rng.randfn(), _rng.randfn() * 0.6, _rng.randfn()) * 0.38
			var basis := Basis.from_euler(Vector3(_rng.randf_range(-1.1, 0.6), _rng.randf() * TAU, _rng.randf_range(-0.6, 0.6)))
			cards.append(Transform3D(basis.scaled(Vector3.ONE * _rng.randf_range(0.6, 1.1)), clump + offset))
	_multi(quad, material, cards)


func _multi(mesh: Mesh, material: Material, transforms: Array[Transform3D]) -> void:
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = mesh
	multi.instance_count = transforms.size()
	for i in transforms.size():
		multi.set_instance_transform(i, transforms[i])
	var node := MultiMeshInstance3D.new()
	node.multimesh = multi
	node.material_override = material
	add_child(node)


func _grass() -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for blade in 11:
		var root := Vector3(_rng.randf_range(-0.07, 0.07), 0, _rng.randf_range(-0.07, 0.07))
		var lean := Vector3(_rng.randf_range(-0.12, 0.12), 0, _rng.randf_range(-0.12, 0.12))
		var tall := _rng.randf_range(0.1, 0.27)
		var side := Vector3(1, 0, 0).rotated(Vector3.UP, _rng.randf() * TAU) * 0.0055
		var points: Array = []
		for k in 4:
			var t := k / 3.0
			var mid := root + Vector3(0, tall * t, 0) + lean * t * t
			points.append([mid - side * (1.0 - t * 0.9), mid + side * (1.0 - t * 0.9), t])
		for k in 3:
			var a: Array = points[k]
			var b: Array = points[k + 1]
			for v: Array in [[a[0], a[2]], [a[1], a[2]], [b[1], b[2]], [a[0], a[2]], [b[1], b[2]], [b[0], b[2]]]:
				tool.set_normal(Vector3(0, 0.8, 0.6))
				tool.set_uv(Vector2(0, v[1]))
				tool.add_vertex(v[0])
	var material := ShaderMaterial.new()
	material.shader = load("res://weather/shaders/foliage.gdshader")
	material.set_shader_parameter("textured", 0.0)
	material.set_shader_parameter("tint", Color(0.36, 0.41, 0.2))
	crater_materials.append(material)
	var spots: Array[Transform3D] = []
	while spots.size() < 11000:
		var x := _rng.randf_range(-18.0, 16.0)
		var z := _rng.randf_range(-20.0, 11.0)
		if _noise.get_noise_2d(x * 3.0 + 90.0, z * 3.0) < 0.02 or _basin(x, z) > 0.02:
			continue
		var y := height(x, z)
		if y < -0.35:
			continue
		spots.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * _rng.randf_range(0.6, 1.25)), Vector3(x, y - 0.01, z)))
	_multi(tool.commit(), material, spots)
