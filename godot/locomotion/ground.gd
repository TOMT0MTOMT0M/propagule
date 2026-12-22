extends Node3D
## Terrain bosselé de preuve : maillage et collision identiques, pierres basses sur lesquelles
## les pieds doivent se poser, touffes d'herbe rase.

const SOIL := preload("shaders/soil.gdshader")
const SIZE := 200.0
const CELL := 0.5
## Mare d'essai pour nager et plonger, à l'écart du centre : milieu (x, z), rayon, profondeur.
const POND := Vector2(40.0, -46.0)
const POND_RADIUS := 17.0
const POND_DEPTH := 6.5
const WATER := 0.0

var _hills := FastNoiseLite.new()
var _lumps := FastNoiseLite.new()


func build(random_seed: int) -> void:
	_hills.seed = random_seed
	_hills.frequency = 0.028
	_hills.fractal_octaves = 2
	_lumps.seed = random_seed + 1
	_lumps.frequency = 0.24
	_lumps.fractal_octaves = 2
	var random := RandomNumberGenerator.new()
	random.seed = random_seed
	_build_soil()
	_build_stones(random)
	_build_tufts(random)
	_build_water()


func _build_water() -> void:
	var disc := CylinderMesh.new()
	disc.top_radius = POND_RADIUS * 1.12
	disc.bottom_radius = disc.top_radius
	disc.height = 0.02
	disc.cap_bottom = false
	disc.radial_segments = 96
	var ripples := FastNoiseLite.new()
	ripples.frequency = 0.02
	var bumps := NoiseTexture2D.new()
	bumps.seamless = true
	bumps.as_normal_map = true
	bumps.bump_strength = 3.0
	bumps.noise = ripples
	var material := StandardMaterial3D.new()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.albedo_color = Color(0.06, 0.13, 0.13, 0.55)
	material.roughness = 0.06
	material.normal_enabled = true
	material.normal_texture = bumps
	material.normal_scale = 0.35
	material.uv1_scale = Vector3.ONE * 5.0
	disc.material = material
	var view := MeshInstance3D.new()
	view.mesh = disc
	view.position = Vector3(POND.x, WATER, POND.y)
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(view)


func height_at(x: float, z: float) -> float:
	var land := _hills.get_noise_2d(x, z) * 2.6 + _lumps.get_noise_2d(x, z) * 0.26
	var away := Vector2(x, z).distance_to(POND) / POND_RADIUS
	if away > 1.6:
		return land
	# Le bord rejoint le niveau de l'eau, puis le fond se creuse en cuvette.
	land = lerpf(land, WATER + 0.25 + land * 0.12, 1.0 - smoothstep(1.0, 1.6, away))
	return land - (POND_DEPTH + 0.25) * smoothstep(1.02, 0.35, away)


## Surface de l'eau à cet endroit, `-INF` à sec.
func water_at(at: Vector2) -> float:
	return WATER if at.distance_to(POND) < POND_RADIUS * 1.1 else -INF


func _build_soil() -> void:
	var count := int(SIZE / CELL) + 1
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for iz in count:
		for ix in count:
			var x := ix * CELL - SIZE * 0.5
			var z := iz * CELL - SIZE * 0.5
			points.append(Vector3(x, height_at(x, z), z))
			var dx := height_at(x + 0.2, z) - height_at(x - 0.2, z)
			var dz := height_at(x, z + 0.2) - height_at(x, z - 0.2)
			normals.append(Vector3(-dx, 0.4, -dz).normalized())
			if ix < count - 1 and iz < count - 1:
				var a := iz * count + ix
				indices.append_array([a, a + 1, a + count, a + 1, a + count + 1, a + count])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, _soil_material())
	var view := MeshInstance3D.new()
	view.mesh = mesh
	add_child(view)
	_add_body(mesh.create_trimesh_shape(), Transform3D.IDENTITY)


func _soil_material() -> ShaderMaterial:
	var noise := FastNoiseLite.new()
	noise.frequency = 0.012
	noise.fractal_octaves = 6
	var texture := NoiseTexture2D.new()
	texture.width = 512
	texture.height = 512
	texture.seamless = true
	texture.noise = noise
	var material := ShaderMaterial.new()
	material.shader = SOIL
	material.set_shader_parameter("grain", texture)
	return material


func _build_stones(random: RandomNumberGenerator) -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.30, 0.275, 0.24)
	material.roughness = 0.92
	var shapes: Array[ArrayMesh] = []
	for i in 6:
		shapes.append(_stone(random, material))
	for i in 900:
		var size := random.randf_range(0.10, 0.24) * (2.4 if random.randf() < 0.14 else 1.0)
		var x := random.randf_range(-46.0, 46.0)
		var z := random.randf_range(-46.0, 46.0)
		var turn := Basis(Vector3.UP, random.randf() * TAU).scaled(Vector3.ONE * size)
		var at := Transform3D(turn, Vector3(x, height_at(x, z) - size * 0.12, z))
		var mesh := shapes[i % shapes.size()]
		var view := MeshInstance3D.new()
		view.mesh = mesh
		view.transform = at
		add_child(view)
		_add_body(mesh.create_convex_shape(), at)


func _stone(random: RandomNumberGenerator, material: Material) -> ArrayMesh:
	var sphere := SphereMesh.new()
	sphere.radial_segments = 14
	sphere.rings = 8
	sphere.radius = 1.0
	sphere.height = 2.0
	var arrays := sphere.get_mesh_arrays()
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var planes := PackedVector3Array()
	for i in 13:
		var dir := Vector3(random.randfn(), random.randfn(), random.randfn()).normalized()
		planes.append(dir * random.randf_range(0.62, 0.9))
	for i in points.size():
		var p := points[i]
		for plane in planes:
			var limit := plane.length()
			var over := p.dot(plane / limit) - limit
			if over > 0.0:
				p -= plane / limit * over
		points[i] = p * Vector3(1.15, 0.55, 0.9)
	var tool := SurfaceTool.new()
	arrays[Mesh.ARRAY_VERTEX] = points
	var raw := ArrayMesh.new()
	raw.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	tool.create_from(raw, 0)
	tool.generate_normals()
	tool.set_material(material)
	return tool.commit()


func _add_body(shape: Shape3D, at: Transform3D) -> void:
	var body := StaticBody3D.new()
	var holder := CollisionShape3D.new()
	holder.shape = shape
	body.add_child(holder)
	add_child(body)
	body.transform = Transform3D(at.basis.orthonormalized(), at.origin)
	holder.scale = at.basis.get_scale()


func _build_tufts(random: RandomNumberGenerator) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 9:
		var turn := Basis(Vector3.UP, random.randf() * TAU)
		var root := turn * Vector3(0, 0, random.randf() * 0.05)
		var tip := root + turn * Vector3(0, random.randf_range(0.06, 0.15), 0.06)
		var side := turn * Vector3(0.005, 0, 0)
		for p: Vector3 in [root - side, root + side, tip]:
			tool.set_normal(Vector3.UP)
			tool.add_vertex(p)
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.24, 0.22, 0.10)
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.roughness = 1.0
	tool.set_material(material)
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = tool.commit()
	many.instance_count = 42000
	for i in many.instance_count:
		var x := random.randf_range(-60.0, 60.0)
		var z := random.randf_range(-60.0, 60.0)
		var dense := _hills.get_noise_2d(x * 5.0, z * 5.0)
		var size := random.randf_range(0.6, 1.3) if dense > -0.05 else 0.0
		if Vector2(x, z).distance_to(POND) < POND_RADIUS:
			size = 0.0
		var turn := Basis(Vector3.UP, random.randf() * TAU).scaled(Vector3.ONE * size)
		many.set_instance_transform(i, Transform3D(turn, Vector3(x, height_at(x, z) - 0.01, z)))
	var view := MultiMeshInstance3D.new()
	view.multimesh = many
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(view)
