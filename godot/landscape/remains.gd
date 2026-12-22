extends Node3D
## Rochers et vestiges : formes sorties de champs de distance, enfoncées dans le sol et envahies.

const Shapes := preload("shapes.gd")
const SOLID := preload("shaders/solid.gdshader")
const FOLIAGE := preload("shaders/foliage.gdshader")

## Obstacles pour la doublure de créature : x, z, rayon.
var blockers: Array[Vector3] = []
var ruin_spot := Vector3.ZERO

var _ground: Node3D
var _layers: Texture2DArray
var _detail: Texture2DArray
var _ivy: ShaderMaterial
var _rng := RandomNumberGenerator.new()
var _fields: Array = []
var _built: Array = []


func material(layer: int, tiles: float, moss: float, stains: float, bleed: float, bury: float, relief: float) -> ShaderMaterial:
	var out := ShaderMaterial.new()
	out.shader = SOLID
	_ground.bind(out)
	out.set_shader_parameter("layers", _layers)
	out.set_shader_parameter("layer_detail", _detail)
	out.set_shader_parameter("layer", layer)
	out.set_shader_parameter("tiles", tiles)
	out.set_shader_parameter("moss", moss)
	out.set_shader_parameter("stains", stains)
	out.set_shader_parameter("rust_bleed", bleed)
	out.set_shader_parameter("bury", bury)
	out.set_shader_parameter("relief", relief)
	return out


func setup(ground: Node3D, layers: Texture2DArray, detail: Texture2DArray) -> void:
	_ground = ground
	_layers = layers
	_detail = detail
	_rng.seed = 6200


func build(bake: RefCounted, plants: Texture2DArray, plant_detail: Texture2DArray) -> void:
	_ivy = ShaderMaterial.new()
	_ivy.shader = FOLIAGE
	_ground.bind(_ivy)
	_ivy.set_shader_parameter("plants", plants)
	_ivy.set_shader_parameter("plant_detail", plant_detail)
	_ivy.set_shader_parameter("layer", 2.0)
	_ivy.set_shader_parameter("sway", 0.25)
	_ivy.set_shader_parameter("translucency", 0.5)
	_ivy.set_shader_parameter("variation", 0.6)
	var plan := [
		[0, 1.0, Vector3i(64, 56, 64), Vector3.ONE * 0.036],
		[0, 2.0, Vector3i(64, 56, 64), Vector3.ONE * 0.036],
		[0, 3.0, Vector3i(64, 56, 64), Vector3.ONE * 0.036],
		[0, 4.0, Vector3i(64, 56, 64), Vector3.ONE * 0.036],
		[1, 1.0, Vector3i(144, 28, 104), Vector3(0.032, 0.022, 0.032)],
		[2, 1.0, Vector3i(140, 60, 44), Vector3(0.031, 0.011, 0.0095)],
		[3, 1.0, Vector3i(152, 104, 26), Vector3(0.032, 0.031, 0.02)],
	]
	for item: Array in plan:
		_fields.append([bake.solid(item[0], item[1], item[2], item[3]), item[2], item[3]])
		_built.append(null)
	var task := WorkerThreadPool.add_group_task(_extract, plan.size())
	WorkerThreadPool.wait_for_group_task_completion(task)
	var meshes: Array[ArrayMesh] = []
	for index in plan.size():
		meshes.append(_with_lods(_built[index]))
	_place_ruins(meshes[4], meshes[5], meshes[6])
	_scatter_rocks(meshes.slice(0, 4))


func _extract(index: int) -> void:
	_built[index] = Shapes.surface(_fields[index][0], _fields[index][1], _fields[index][2])[0]


func _with_lods(builder: Shapes.Builder) -> ArrayMesh:
	var raw := builder.commit(ArrayMesh.new())
	var importer := ImporterMesh.new()
	importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, raw.surface_get_arrays(0))
	importer.generate_lods(60.0, 0.0, [])
	return importer.get_mesh()


func _scatter_rocks(rocks: Array[ArrayMesh]) -> void:
	var stone := material(2, 0.5, 0.62, 0.35, 0.0, 0.10, 0.9)
	var spots: Array = [[], [], [], []]
	for i in 2600:
		var z := _rng.randf_range(-180, 180)
		var side := -1.0 if _rng.randf() < 0.5 else 1.0
		var e := _rng.randfn(0.6, 3.2) if i % 5 else _rng.randf_range(4.0, 90.0)
		var x: float = _ground.river_x(z) + side * (_ground.river_half(z) + e)
		if absf(x) > 185.0:
			continue
		var a: Vector4 = _ground.sample(x, z)
		var patch: float = _ground.sample_extra(x, z).w
		if _rng.randf() > smoothstep(0.35, 0.6, patch) + a.w:
			continue
		var size := 0.05 + 0.13 * -log(maxf(_rng.randf(), 0.002)) * (1.0 + 1.4 * a.w)
		if i % 71 == 0:
			size = _rng.randf_range(0.8, 1.6)
		if size > 0.22 and Vector2(x, z).distance_to(Vector2(ruin_spot.x, ruin_spot.z)) < 6.0:
			size *= 0.3
		var basis := Basis.from_euler(Vector3(_rng.randf_range(-0.35, 0.35), _rng.randf() * TAU, _rng.randf_range(-0.35, 0.35)))
		basis = basis.scaled(Vector3(1.0, _rng.randf_range(0.65, 1.0), 1.0) * size)
		spots[i % 4].append(Transform3D(basis, Vector3(x, a.x + size * _rng.randf_range(-0.05, 0.28), z)))
		if size > 0.3:
			blockers.append(Vector3(x, z, size * 0.9))
	# Un nœud par pierre : chacune garde son niveau de détail et disparaît quand elle devient minuscule.
	for k in 4:
		for spot: Transform3D in spots[k]:
			var node := MeshInstance3D.new()
			node.mesh = rocks[k]
			node.material_override = stone
			node.transform = spot
			var size := spot.basis.x.length()
			node.lod_bias = 0.6
			node.visibility_range_end = clampf(size * 260.0, 18.0, 400.0)
			if size < 0.12:
				node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(node)


func _place_ruins(slab: ArrayMesh, beam: ArrayMesh, wall: ArrayMesh) -> void:
	var concrete := material(5, 0.55, 0.80, 0.8, 0.35, 0.22, 0.55)
	var steel := material(6, 0.9, 0.30, 0.25, 0.0, 0.14, 0.7)
	# Un ancien angle de bâtiment, au bord de l'eau : les pièces gardent un reste d'alignement.
	var z := -9.0
	var bank: float = _ground.river_x(z) + _ground.river_half(z)
	var origin := Vector2(bank + 3.6, z)
	ruin_spot = Vector3(origin.x, _ground.height(origin.x, origin.y), origin.y)
	_piece(wall, concrete, origin + Vector2(2.4, -1.6), Vector3(-0.07, -0.95, 0.05), 0.95, 1.0, 4200, true)
	_piece(slab, concrete, origin + Vector2(-1.4, 1.0), Vector3(0.13, 0.35, 0.20), -0.06, 1.0, 1500, true)
	_piece(beam, steel, origin + Vector2(0.3, 1.5), Vector3(0.10, 0.45, 0.33), 0.50, 1.0, 420, true)
	# Les mêmes formes, plus loin et plus enfouies.
	_piece(slab, concrete, origin + Vector2(7.5, -9.0), Vector3(-0.32, 1.9, 0.12), 0.10, 1.15, 1500, false)
	_piece(wall, concrete, origin + Vector2(10.5, -4.5), Vector3(0.55, 0.95, -0.12), 0.15, 0.95, 3000, false)
	_piece(slab, concrete, Vector2(_ground.river_x(-31.0) - _ground.river_half(-31.0) + 0.6, -31.0), Vector3(0.12, 0.5, -0.42), 0.05, 1.2, 160, false)
	_piece(beam, steel, Vector2(_ground.river_x(-24.0) + 2.0, -24.0), Vector3(0.0, 2.2, 0.42), 0.5, 1.1, 0, false)


func _piece(mesh: ArrayMesh, skin: ShaderMaterial, at: Vector2, tilt: Vector3, lift: float, size: float, leaves: int, bars: bool) -> void:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = skin
	node.basis = Basis.from_euler(tilt).scaled(Vector3.ONE * size)
	node.position = Vector3(at.x, _ground.height(at.x, at.y) + lift, at.y)
	add_child(node)
	blockers.append(Vector3(at.x, at.y, 1.5 * size))
	var concrete: bool = skin.get_shader_parameter("layer") == 5
	if bars and concrete:
		_rebar(node, mesh.get_aabb())
	if leaves > 0:
		_creepers(node, mesh, leaves)


## Fers à béton qui sortent des cassures, tordus.
func _rebar(node: MeshInstance3D, box: AABB) -> void:
	var b := Shapes.Builder.new()
	var upright := box.size.y > 1.0
	for i in 9:
		var path := PackedVector3Array()
		var radii := PackedFloat32Array()
		var at := Vector3(lerpf(-1.5, 1.6, i / 8.0), 0.0, 0.9)
		var way := Vector3(_rng.randf_range(-0.2, 0.2), 0.05, 1.0)
		if upright:
			at = Vector3(lerpf(-1.8, 1.7, i / 8.0), 0.55 - 0.42 * lerpf(-1.8, 1.7, i / 8.0) - 0.35, 0.0)
			way = Vector3(_rng.randf_range(-0.15, 0.15), 1.0, _rng.randf_range(-0.1, 0.1))
		var length := _rng.randf_range(0.6, 1.15)
		for s in 9:
			path.append(at)
			radii.append(0.0085 * _rng.randf_range(0.75, 1.2))
			at += way.normalized() * length / 8.0
			if s > 2:
				way += Vector3(_rng.randf_range(-0.35, 0.35), _rng.randf_range(-0.45, 0.15), _rng.randf_range(-0.35, 0.35))
		Shapes.tube(b, path, radii, 6)
	var bars := MeshInstance3D.new()
	bars.mesh = b.commit(ArrayMesh.new())
	bars.material_override = material(6, 1.6, 0.0, 0.0, 0.0, 0.05, 0.4)
	node.add_child(bars)


## Lierre : des tiges partent du pied et montent de proche en proche ; les feuilles suivent.
func _creepers(node: MeshInstance3D, mesh: ArrayMesh, count: int) -> void:
	var arrays := mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var cells := {}
	for i in points.size():
		var key := Vector3i((points[i] / 0.12).floor())
		if not cells.has(key):
			cells[key] = i
	var b := Shapes.Builder.new()
	var stems := Shapes.Builder.new()
	var made := 0
	var guard := 0
	while made < count and guard < 900:
		guard += 1
		var i := _rng.randi_range(0, points.size() - 1)
		var world := node.transform * points[i]
		if world.y - _ground.height(world.x, world.z) > 0.55 and _rng.randf() > 0.12:
			continue
		var heading := Vector3(_rng.randf_range(-1, 1), 0.7, _rng.randf_range(-1, 1))
		var path := PackedVector3Array()
		var radii := PackedFloat32Array()
		for step in _rng.randi_range(8, 30):
			var n := normals[i]
			var here := points[i] + n * 0.012
			path.append(here)
			radii.append(0.006 * (1.0 - step / 34.0))
			for _leaf in 2:
				if made >= count or (node.transform * here).y < _ground.height((node.transform * here).x, (node.transform * here).z):
					continue
				var face := (n + Vector3(_rng.randfn(), _rng.randfn(), _rng.randfn()) * 0.28).normalized()
				var side := face.cross(Vector3.UP.rotated(Vector3.RIGHT, _rng.randf_range(-0.8, 0.8)) + Vector3.ONE * 0.01).normalized()
				var down := face.cross(side).normalized().rotated(face, _rng.randfn() * 0.8)
				side = down.cross(face).normalized()
				var size := _rng.randf_range(0.045, 0.09)
				Shapes._card(b, here + n * _rng.randf_range(0.01, 0.05) + side * _rng.randfn() * 0.05, side * size, down * size, face, Color(_rng.randf_range(0.5, 1.0), 0.4, 0.0))
				made += 1
			heading = (heading + Vector3(_rng.randfn(), _rng.randfn() + 0.25, _rng.randfn()) * 0.35).normalized()
			var next := Vector3i(((points[i] + (heading - n * heading.dot(n)).normalized() * 0.13) / 0.12).floor())
			if not cells.has(next) or cells[next] == i:
				break
			i = cells[next]
		if path.size() > 2:
			Shapes.tube(stems, path, radii, 4)
	if made == 0:
		return
	var leaves := MeshInstance3D.new()
	leaves.mesh = b.commit(ArrayMesh.new())
	leaves.material_override = _ivy
	leaves.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	node.add_child(leaves)
	if stems.vertices.size() > 0:
		var wood := MeshInstance3D.new()
		wood.mesh = stems.commit(ArrayMesh.new())
		wood.material_override = material(7, 2.0, 0.0, 0.0, 0.0, 0.05, 0.4)
		node.add_child(wood)
