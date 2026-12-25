extends RefCounted
## What every wood shares, whoever sows it: one row per variant of each species (two meshes, sizes,
## materials of the three near roles), the photographs of the rows, and the bands of the relay.
## Used by the bench (`forest.gd`) and by the open world (`open_woods.gd`).

const Species := preload("species.gd")
const Skins := preload("forest_skins.gd")
const Shots := preload("tree_shots.gd")

const ROLE_CLOSE := 0 # rank 0, under 20 m
const ROLE_MID := 1 # rank 1, 20 m to the relay
const ROLE_SHADE := 2 # rank 1, shadows only
## Floats of one instance of a silhouette in its MultiMesh.
const CARD := 16

## Closed wood, then low open bush: the eye looks over the bushes, not under them, so their simple rank
## waits a little further.
var near_switch := Vector2(18.0, 23.0)
var brush_switch := Vector2(28.0, 36.0)
var relay := Vector2(70.0, 94.0)
## Shadows of real trees stop here (m).
var shade_reach := 94.0
## Seen from further than this, one card shows a photographed clump of several shrubs.
var clump_band := Vector2(225.0, 300.0)

var species: Array[Dictionary] = []
## {species, port, meshes, mesh, skins, wide, tall, tris, foot, line}: `line` is its line in its atlas.
var rows: Array[Dictionary] = []
## Per row of the clump photographs: main species. They are the last rows.
var clumps: Array = []
## Per row, per role: [wood, leaves].
var roles: Array = []

var _seed := 0
var _faded := {} # [skin, role] -> material
var _sheets: Array[ShaderMaterial] = []


## Meshes on the worker threads, materials here; await it. The main thread must keep running: the
## rendering server answers the workers from it, and blocking here would hang for ever. `list`: entries of `Species.of_biome`; `brush`: ids of
## the species of the open bush. `done` is called after each species.
func load_species(list: Array[Dictionary], rng_seed: int, brush: Array, done := Callable()) -> void:
	species = list
	_seed = rng_seed
	for index in species.size():
		var s := species[index]
		var skins: Array = Species.skins(s.id)
		var table: GDScript = Species
		var dead := table.get_script_method_list().any(func(m: Dictionary) -> bool: return m.name == "dead_skin")
		s.rows = {}
		s.brush = s.id in brush
		var count := Species.variants(s.id)
		var made: Array = []
		made.resize(count)
		await _spread(func(variant: int) -> void: made[variant] = _grow(s.id, variant), count)
		var parts: Array = made.map(func(meshes: Array) -> Array: return _arrays(meshes[0]))
		await _spread(func(variant: int) -> void: made[variant] = _measured(made[variant], parts[variant]), count)
		for variant in count:
			var port: String = s.ports[variant]
			var pair: Array = skins.duplicate()
			if port == "dead" and dead:
				pair[0] = table.call("dead_skin", s.id)
			if not s.rows.has(port):
				s.rows[port] = []
			s.rows[port].append(rows.size())
			var row: Dictionary = made[variant]
			row.merge({"species": index, "port": port, "skins": pair, "line": rows.size(), "tris": row.meshes.map(triangles)})
			rows.append(row)
			var mats: Array = []
			for role in 3:
				mats.append(pair.map(func(skin: ShaderMaterial) -> ShaderMaterial: return _skin(skin, role)))
			roles.append(mats)
		if done.is_valid():
			done.call()
	bands()


func _spread(work: Callable, count: int) -> void:
	var group := WorkerThreadPool.add_group_task(work, count)
	while not WorkerThreadPool.is_group_task_completed(group):
		await (Engine.get_main_loop() as SceneTree).process_frame
	WorkerThreadPool.wait_for_group_task_completion(group)


func _grow(id: String, variant: int) -> Array:
	return [Species.mesh(id, variant, 0, _seed), Species.mesh(id, variant, 1, _seed)]


## Vertices of each surface.
static func _arrays(mesh: ArrayMesh) -> Array:
	return range(mesh.get_surface_count()).map(func(n: int) -> PackedVector3Array: return mesh.surface_get_arrays(n)[Mesh.ARRAY_VERTEX])


## `surfaces`: the vertices of the full mesh.
static func _measured(meshes: Array, surfaces: Array) -> Dictionary:
	var radius := 0.1
	var tall := 0.1
	for vertices: PackedVector3Array in surfaces:
		for v in vertices:
			radius = maxf(radius, Vector2(v.x, v.z).length())
			tall = maxf(tall, v.y)
	return {"meshes": meshes, "mesh": meshes[1], "wide": radius * 2.04, "tall": tall * 1.03, "foot": _footprint(surfaces[1])}


## Mean reach of the leaves around the stem (m), over 24 directions: what the plant covers of the ground.
static func _footprint(vertices: PackedVector3Array) -> float:
	var reach := PackedFloat32Array()
	reach.resize(24)
	for v in vertices:
		var way := int(fposmod(atan2(v.z, v.x) / TAU, 1.0) * 24.0) % 24
		reach[way] = maxf(reach[way], Vector2(v.x, v.z).length())
	var sum := 0.0
	for r in reach:
		sum += r
	# The corners of the cards are transparent.
	return sum / 24.0 * 0.88


static func triangles(mesh: ArrayMesh) -> int:
	var total := 0
	for surface in mesh.get_surface_count():
		total += mesh.surface_get_array_index_len(surface) / 3
	return total


## Rows of one species and one role share their material: one band for all.
func _skin(skin: ShaderMaterial, role: int) -> ShaderMaterial:
	var key := [skin, role]
	if not _faded.has(key):
		_faded[key] = Skins.faded(skin)
	return _faded[key]


## Clumps of four to six shrubs around a main species, photographed like a single plant. They have no
## near mesh in the wood: only the silhouettes use these rows. `pool`: indices of all the species of the
## biome, trees included, in the order of the table: the draws, hence the clumps, depend on it.
func load_clumps(pool: Array[int]) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed
	for main in pool:
		if not species[main].shrub:
			continue
		for turn in 2:
			var parts := {} # species index -> [SurfaceTool wood, SurfaceTool leaves]
			var count := rng.randi_range(5, 6)
			var start := rng.randf() * TAU
			for k in count:
				var index := main
				if k % 2 == 1:
					while index == main or not species[index].shrub:
						index = pool[rng.randi_range(0, pool.size() - 1)]
				var s := species[index]
				var choices: Array = s.rows["edge" if k > 2 else "forest"]
				var mesh: ArrayMesh = rows[choices[rng.randi_range(0, choices.size() - 1)]].meshes[1]
				var far := 0.0 if k == 0 else rng.randf_range(1.2, 2.3)
				var at := Vector3(cos(start + k * 2.4) * far, 0.0, sin(start + k * 2.4) * far)
				var place := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.85, 1.12)), at)
				if not parts.has(index):
					parts[index] = [SurfaceTool.new(), SurfaceTool.new()]
				for surface in 2:
					parts[index][surface].append_from(mesh, surface, place)
			var whole := ArrayMesh.new()
			var skins: Array = []
			for index: int in parts:
				for surface in 2:
					parts[index][surface].commit(whole)
					skins.append(Species.skins(species[index].id)[surface])
			var row := _measured([whole, whole], _arrays(whole))
			row.merge({"species": main, "port": "clump", "skins": skins, "line": rows.size(), "tris": [0, triangles(whole)]})
			clumps.append(main)
			rows.append(row)


## Photographs the rows `picked` on one sheet, `cell` pixels a side, and returns its material.
func photograph(host: Node, picked: Array, cell := 256, done := Callable()) -> ShaderMaterial:
	var camera := Shots.new()
	camera.cell = cell
	host.add_child(camera)
	var trees: Array = []
	for row: int in picked:
		rows[row].line = trees.size()
		trees.append(rows[row])
	await camera.bake(trees, done)
	var skin := Skins.far()
	skin.set_shader_parameter("shots", camera.shots)
	skin.set_shader_parameter("shot_normals", camera.normals)
	skin.set_shader_parameter("grid", Vector2(Shots.VIEWS, trees.size()))
	skin.set_shader_parameter("shot_px", float(cell))
	skin.set_shader_parameter("forest_out", relay)
	camera.queue_free()
	_sheets.append(skin)
	return skin


## Pushes the relay and near-rank bands into every material.
func bands() -> void:
	for row in roles.size():
		var switch_ := switch_of(row)
		for role in 3:
			var inner := Vector2(-2.0, -1.0)
			var outer := switch_
			if role == ROLE_MID:
				inner = switch_
				outer = relay
			elif role == ROLE_SHADE:
				outer = Vector2(minf(relay.x, shade_reach - 8.0), minf(relay.y, shade_reach))
			for m: ShaderMaterial in roles[row][role]:
				m.set_shader_parameter("forest_in", inner)
				m.set_shader_parameter("forest_out", outer)
	for sheet in _sheets:
		sheet.set_shader_parameter("forest_out", relay)


## Where the simple rank takes over from the full one, for this row.
func switch_of(row: int) -> Vector2:
	return brush_switch if species[rows[row].species].brush else near_switch


## One silhouette, written in the buffer of a MultiMesh at `n` (a multiple of CARD).
func write_card(buffer: PackedFloat32Array, n: int, at: Vector3, row: int, size: float, yaw: float, crowd: float, limit: float) -> void:
	var t := rows[row]
	buffer[n] = t.wide * size
	buffer[n + 3] = at.x
	buffer[n + 5] = t.tall * size
	buffer[n + 7] = at.y
	buffer[n + 10] = t.wide * size
	buffer[n + 11] = at.z
	buffer[n + 12] = yaw / TAU
	buffer[n + 13] = t.line
	buffer[n + 14] = crowd
	buffer[n + 15] = limit


## The node of a block of silhouettes: `box` holds their feet.
static func cards_node(buffer: PackedFloat32Array, skin: ShaderMaterial, box: AABB) -> MultiMeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = quad
	multimesh.custom_aabb = box
	multimesh.instance_count = buffer.size() / CARD
	multimesh.buffer = buffer
	var node := MultiMeshInstance3D.new()
	node.multimesh = multimesh
	node.material_override = skin
	node.custom_aabb = box
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	return node


func table() -> Array:
	var out := []
	for row in rows:
		out.append("%s/%s %d|%d" % [species[row.species].id, row.port, row.tris[0], row.tris[1]])
	return out
