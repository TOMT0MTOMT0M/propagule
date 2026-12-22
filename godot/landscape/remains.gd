extends Node3D
## Rochers et vestiges : formes sorties de champs de distance, enfoncées dans le sol et envahies.
## À la date du jeu l'acier exposé a disparu : il n'en reste que des vides et de la rouille dans le béton.

const Shapes := preload("shapes.gd")
const SolidGlsl := preload("glsl_solids.gd")
const Ground := preload("ground.gd")
const Place := preload("place.gd")
const RUIN_Z := -9.0

## Obstacles pour la doublure de créature : x, z, rayon.
var blockers: Array[Vector3] = []
var ruin_spot := Vector3.ZERO

var SOLID: Shader = load("res://landscape/shaders/solid.gdshader")
var FOLIAGE: Shader = load("res://landscape/shaders/foliage.gdshader")
## Formes de roche, réutilisées dans le lit de la rivière.
var rocks: Array[ArrayMesh] = []
## Dalle, socle, mur : pour bâtir d'autres ruines.
var pieces: Array[ArrayMesh] = []

var _ground: Node3D
var _layers: Texture2DArray
var _detail: Texture2DArray
var _ivy: ShaderMaterial
var _concrete: Array[ShaderMaterial] = []
var _rng := RandomNumberGenerator.new()
var _fields: Array = []
var _built: Array = []


func material(layer: int, tiles: float, moss: float, stains: float, bury: float, relief: float) -> ShaderMaterial:
	var out := ShaderMaterial.new()
	out.shader = SOLID
	_ground.bind(out)
	out.set_shader_parameter("layers", _layers)
	out.set_shader_parameter("layer_detail", _detail)
	out.set_shader_parameter("layer", layer)
	out.set_shader_parameter("tiles", tiles)
	out.set_shader_parameter("moss", moss)
	out.set_shader_parameter("stains", stains)
	out.set_shader_parameter("bury", bury)
	out.set_shader_parameter("relief", relief)
	return out


func setup(ground: Node3D, layers: Texture2DArray, detail: Texture2DArray) -> void:
	_ground = ground
	_layers = layers
	_detail = detail
	_rng.seed = 6200


## Pied des vestiges, à remonter en terre avant de cuire le terrain : x, z, rayon, hauteur.
static func mounds() -> Array[Vector4]:
	if not Place.get_value("ruins"):
		return []
	var o := _origin()
	return [
		Vector4(o.x + 2.6, o.y - 2.1, 3.4, 0.42),
		Vector4(o.x - 0.4, o.y - 0.4, 2.2, 0.22),
		Vector4(o.x + 7.5, o.y - 9.0, 3.6, 0.40),
		Vector4(o.x + 10.5, o.y - 4.5, 3.0, 0.55),
	]


static func _origin() -> Vector2:
	return Vector2(Ground.river_x(RUIN_Z) + Ground.river_half(RUIN_Z) + 3.6, RUIN_Z)


func build(bake: RefCounted, plants: Texture2DArray, plant_detail: Texture2DArray) -> void:
	_ivy = ShaderMaterial.new()
	_ivy.shader = FOLIAGE
	_ground.bind(_ivy)
	_ivy.set_shader_parameter("plants", plants)
	_ivy.set_shader_parameter("plant_detail", plant_detail)
	_ivy.set_shader_parameter("layer", 2.0)
	_ivy.set_shader_parameter("sway", 0.35)
	_ivy.set_shader_parameter("translucency", 0.7)
	_ivy.set_shader_parameter("variation", 0.5)
	_ivy.set_shader_parameter("reach", Vector2(1e5, 2e5))
	for imprint in [1, 2, 3]:
		var skin := material(5, 0.62, 0.74, 0.8, 0.26, 0.8)
		skin.set_shader_parameter("imprint", imprint)
		skin.set_shader_parameter("facets", 0.6)
		_concrete.append(skin)
	var plan := [
		[0, 1.0, Vector3i(64, 56, 64), Vector3.ONE * 0.036],
		[0, 2.0, Vector3i(64, 56, 64), Vector3.ONE * 0.036],
		[0, 3.0, Vector3i(64, 56, 64), Vector3.ONE * 0.036],
		[0, 4.0, Vector3i(64, 56, 64), Vector3.ONE * 0.036],
		[1, 1.0, Vector3i(192, 28, 138), Vector3(0.0225, 0.0165, 0.0225)],
		[2, 1.0, Vector3i(140, 52, 52), Vector3(0.0190, 0.0190, 0.0190)],
		[3, 1.0, Vector3i(196, 144, 28), Vector3(0.0225, 0.0225, 0.0165)],
	]
	var mark := (SolidGlsl.SOURCE + str(plan) + "v2").md5_text().left(10)
	var path := "user://landscape_%s_solids.bin" % mark
	var kept: Variant = null
	if FileAccess.file_exists(path):
		kept = FileAccess.open(path, FileAccess.READ).get_var()
	if kept is Array and kept.size() == plan.size():
		for arrays: Array in kept:
			var builder := Shapes.Builder.new()
			builder.vertices = arrays[0]
			builder.normals = arrays[1]
			builder.colors = arrays[2]
			builder.indices = arrays[3]
			builder.uvs.resize(builder.vertices.size())
			_built.append(builder)
	else:
		for item: Array in plan:
			_fields.append([bake.solid(item[0], item[1], item[2], item[3]), item[2], item[3]])
			_built.append(null)
		var task := WorkerThreadPool.add_group_task(_extract, plan.size())
		WorkerThreadPool.wait_for_group_task_completion(task)
		var store := []
		for builder: Shapes.Builder in _built:
			store.append([builder.vertices, builder.normals, builder.colors, builder.indices])
		for old in DirAccess.get_files_at("user://"):
			if old.begins_with("landscape_") and old.ends_with("_solids.bin"):
				DirAccess.remove_absolute("user://" + old)
		var file := FileAccess.open(path, FileAccess.WRITE)
		if file != null:
			file.store_var(store)
	_fields.clear()
	var meshes: Array[ArrayMesh] = []
	for index in plan.size():
		meshes.append(_with_lods(_built[index]))
	_built.clear()
	pieces.assign(meshes.slice(4, 7))
	_place_ruins(meshes[4], meshes[5], meshes[6])
	rocks.assign(meshes.slice(0, 4))
	_scatter_rocks(rocks)
	_scatter_rubble(meshes.slice(0, 4))


func _extract(index: int) -> void:
	_built[index] = Shapes.surface(_fields[index][0], _fields[index][1], _fields[index][2])[0]


func _with_lods(builder: Shapes.Builder) -> ArrayMesh:
	var raw := builder.commit(ArrayMesh.new())
	var importer := ImporterMesh.new()
	importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, raw.surface_get_arrays(0))
	importer.generate_lods(60.0, 0.0, [])
	return importer.get_mesh()


func _scatter_rocks(rocks: Array[ArrayMesh]) -> void:
	var stone := material(2, 0.5, 0.50, 0.35, 0.10, 0.9)
	var spots: Array = [[], [], [], []]
	for i in int(2600.0 * float(Place.get_value("rocks"))):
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
		size *= float(Place.get_value("rock_size"))
		if size > 0.22 and Vector2(x, z).distance_to(Vector2(ruin_spot.x, ruin_spot.z)) < 6.0:
			size *= 0.3
		var basis := Basis.from_euler(Vector3(_rng.randf_range(-0.35, 0.35), _rng.randf() * TAU, _rng.randf_range(-0.35, 0.35)))
		basis = basis.scaled(Vector3(1.0, _rng.randf_range(0.65, 1.0), 1.0) * size)
		var low := a.x
		for off: Vector2 in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
			low = minf(low, _ground.height(x + off.x * size * 1.3, z + off.y * size * 1.3))
		spots[i % 4].append(Transform3D(basis, Vector3(x, low + size * _rng.randf_range(0.0, 0.3), z)))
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


## Débris de béton au pied des pièces : ce qui est tombé en dernier.
func _scatter_rubble(rocks: Array[ArrayMesh]) -> void:
	var skin := material(5, 0.9, 0.6, 0.3, 0.05, 0.9)
	skin.set_shader_parameter("facets", 0.8)
	for mound in mounds():
		for i in 46:
			var turn := _rng.randf() * TAU
			var far := sqrt(_rng.randf()) * mound.z * 1.05
			var x := mound.x + cos(turn) * far
			var z := mound.y + sin(turn) * far
			var size := 0.022 + 0.05 * -log(maxf(_rng.randf(), 0.01)) * 0.6
			var node := MeshInstance3D.new()
			node.mesh = rocks[i % 4]
			node.material_override = skin
			node.basis = Basis.from_euler(Vector3(_rng.randf() * TAU, _rng.randf() * TAU, 0.0)).scaled(Vector3(size, size * 0.7, size * 1.1))
			node.position = Vector3(x, _ground.height(x, z) + size * 0.15, z)
			node.lod_bias = 0.4
			node.visibility_range_end = 26.0
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(node)


func _place_ruins(slab: ArrayMesh, footing: ArrayMesh, wall: ArrayMesh) -> void:
	# Un ancien angle de bâtiment, au bord de l'eau : les pièces gardent un reste d'alignement.
	var origin := _origin()
	ruin_spot = Vector3(origin.x, _ground.height(origin.x, origin.y), origin.y)
	if not Place.get_value("ruins"):
		return
	_piece(wall, 2, origin + Vector2(2.6, -2.1), Vector3(-0.10, -0.95, 0.06), 0.62, 1.0, 5200)
	_piece(slab, 0, origin + Vector2(-1.4, 1.0), Vector3(0.13, 0.35, 0.20), -0.06, 1.0, 1500)
	_piece(footing, 1, origin + Vector2(0.9, 0.9), Vector3(0.10, 0.55, 0.10), 0.16, 1.0, 150)
	# Les mêmes formes, plus loin et plus enfouies.
	_piece(slab, 0, origin + Vector2(7.5, -9.0), Vector3(-0.32, 1.9, 0.12), 0.0, 1.15, 2600)
	_piece(wall, 2, origin + Vector2(10.5, -4.5), Vector3(0.55, 0.95, -0.12), -0.15, 0.95, 4200)
	_piece(slab, 0, Vector2(_ground.river_x(-31.0) - _ground.river_half(-31.0) + 0.6, -31.0), Vector3(0.12, 0.5, -0.42), 0.05, 1.2, 160)


func _piece(mesh: ArrayMesh, skin: int, at: Vector2, tilt: Vector3, lift: float, size: float, leaves: int) -> void:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = _concrete[skin]
	node.basis = Basis.from_euler(tilt).scaled(Vector3.ONE * size)
	node.position = Vector3(at.x, _ground.height(at.x, at.y) + lift, at.y)
	add_child(node)
	blockers.append(Vector3(at.x, at.y, (0.75 if skin == 1 else 1.5) * size))
	_creepers(node, mesh, leaves)


## Lierre : des tiges partent du pied et montent de proche en proche. Les pousses anciennes portent un
## matelas de feuilles sur plusieurs couches, les jeunes restent plaquées : le volume suit l'âge.
func _creepers(node: MeshInstance3D, mesh: ArrayMesh, count: int) -> void:
	var arrays := mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var cells := {}
	for i in points.size():
		var key := Vector3i((points[i] / 0.10).floor())
		if not cells.has(key):
			cells[key] = i
	var b := Shapes.Builder.new()
	var stems := Shapes.Builder.new()
	var up := node.basis.inverse() * Vector3.UP
	var made := 0
	var guard := 0
	# Quelques souches seulement : le lierre vient par nappes, pas en semis.
	var roots: Array[int] = []
	while roots.size() < 5 and guard < 4000:
		guard += 1
		var i := _rng.randi_range(0, points.size() - 1)
		var world := node.transform * points[i]
		if absf(world.y - _ground.height(world.x, world.z)) < 0.25:
			roots.append(i)
	guard = 0
	while made < count and guard < 700 and not roots.is_empty():
		guard += 1
		var i: int = roots[guard % roots.size()]
		var heading := (up + Vector3(_rng.randfn(), _rng.randfn() * 0.4, _rng.randfn()) * 0.9).normalized()
		var path := PackedVector3Array()
		var radii := PackedFloat32Array()
		var steps := _rng.randi_range(10, 42)
		for step in steps:
			var n := normals[i]
			var here := points[i] + n * 0.010
			var world := node.transform * here
			path.append(here)
			radii.append(0.0075 * (1.0 - float(step) / 46.0))
			var age := 1.0 - float(step) / steps
			if world.y > _ground.height(world.x, world.z) - 0.03:
				for _leaf in (3 if step > 1 else 1):
					if made >= count:
						break
					var layer := _rng.randf() * age
					var face := (n * 0.9 + up * 0.35 + Vector3(_rng.randfn(), _rng.randfn(), _rng.randfn()) * 0.34).normalized()
					var side := face.cross(up).normalized().rotated(face, _rng.randfn() * 0.7)
					var down := side.cross(face).normalized()
					if down.dot(up) > 0.0:
						down = -down
						side = -side
					var size := _rng.randf_range(0.030, 0.062) * (0.75 + 0.5 * age)
					var center := here + n * (0.012 + 0.13 * layer) + side * _rng.randfn() * 0.055 + down * _rng.randfn() * 0.05
					_ivy_leaf(b, center, side * size, down * size, face, Color(clampf(0.25 + layer * 1.1, 0.2, 1.0), 0.6, _rng.randf(), _rng.randf()))
					made += 1
			heading = (heading + up * 0.18 + Vector3(_rng.randfn(), _rng.randfn(), _rng.randfn()) * 0.34).normalized()
			var next := Vector3i(((points[i] + (heading - n * heading.dot(n)).normalized() * 0.11) / 0.10).floor())
			if not cells.has(next) or cells[next] == i:
				break
			i = cells[next]
		if path.size() > 2:
			Shapes.tube(stems, path, radii, 4)
			if guard % 4 == 0 and roots.size() < 14:
				roots.append(i)
	if made == 0:
		return
	var leaves := MeshInstance3D.new()
	leaves.mesh = b.commit(ArrayMesh.new())
	leaves.material_override = _ivy
	leaves.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	leaves.visibility_range_end = 90.0
	node.add_child(leaves)
	if stems.vertices.size() > 0:
		var wood := MeshInstance3D.new()
		wood.mesh = stems.commit(ArrayMesh.new())
		wood.material_override = material(7, 2.0, 0.0, 0.0, 0.05, 0.4)
		wood.visibility_range_end = 40.0
		node.add_child(wood)


## Une vraie feuille par carte (six scans), pliée sur sa nervure.
func _ivy_leaf(b: Shapes.Builder, center: Vector3, side: Vector3, down: Vector3, face: Vector3, color: Color) -> void:
	var cell := _rng.randi_range(0, 5)
	var corner := Vector2(cell % 3, cell / 3) / Vector2(3, 2)
	var first := b.vertices.size()
	for j in 2:
		for i in 3:
			var u := i / 2.0
			var at := center + side * (i - 1.0) + down * (j * 2.0 - 1.0) * 1.05 + face * side.length() * (0.30 if i == 1 else 0.0)
			var n := (face + side.normalized() * (i - 1.0) * 0.35).normalized()
			b.point(at, n, corner + Vector2(lerpf(0.02, 0.98, u) / 3.0, lerpf(0.02, 0.99, j) / 2.0), color)
	for i in 2:
		b.triangle(first + i, first + i + 1, first + i + 3)
		b.triangle(first + i + 1, first + i + 4, first + i + 3)
