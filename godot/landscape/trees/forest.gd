extends Node3D
## A dense wood on any ground: deterministic sowing, real trees from a reused pool close to the eye,
## one photographed silhouette per tree beyond, dithered relay between them. The host gives the
## ground (`height`) and how open each spot is (`open`: 0 wood, 1 meadow). The seed of the game draws
## both the places and the shapes of the trees.

const Species := preload("species.gd")
const Skins := preload("forest_skins.gd")
const Shots := preload("tree_shots.gd")
const FAR := preload("tree_far.gdshader")

## Trees, shrubs per hectare (spec 017 floor).
const DENSITY := {"taiga": Vector2(200, 150), "temperate": Vector2(200, 150), "maquis": Vector2(40, 1200)}
## World chunk (ADR 0005); the near pool looks at it in squares of BUCKET metres.
const CHUNK := 192.0
const BUCKET := 32.0
## Silhouettes: one MultiMesh per chunk, per block of 4 x 4 chunks beyond FAR_SPLIT.
const FAR_SPLIT := 384.0
const RADIUS := 1300.0
## In a closed wood the shrubs vanish under the canopy: no silhouette past this.
const SHRUB_LIMIT := 220.0
## Maquis (docs/monde/arbres/semis.md): shrubs are sown one by one up to THICKET metres from the middle;
## the eye must stay within THICKET - clump_band.y of it, or a bare ring shows.
## Seen from further than `clump_band`, one card shows a photographed clump of several shrubs (CLUMP_CELL m).
const THICKET := 470.0
const CLUMP_CELL := 4.6
## Mean width of a room of thicket between two paths (m).
const ROOM := 36.0
const STRIDE := 8 # x, y, z, yaw, scale, row, crowd, trunk radius
const ROLE_CLOSE := 0 # rank 0, under 20 m
const ROLE_MID := 1 # rank 1, 20 m to the relay
const ROLE_SHADE := 2 # rank 1, shadows only

var near_switch := Vector2(18.0, 23.0)
var clump_band := Vector2(225.0, 300.0)
var relay := Vector2(70.0, 94.0)
## Shadows of real trees stop here (m).
var shade_reach := 94.0
## Per-tree nodes from a pool, or one MultiMesh per bucket and variant.
var use_multimesh := false
var near_on := true
var far_on := true
var shade_on := true
## Only plants inside this rectangle are drawn (cost of one hectare, of one square kilometre).
var clip := Rect2()
var budget_usec := 2000
var canopy: ImageTexture
var canopy_span := RADIUS * 2.0
var stats := {}
var worst_update_usec := 0

var _biome := "taiga"
var _height: Callable
var _open: Callable
var _seed := 6200
var _species: Array[Dictionary] = []
var _rows: Array[Dictionary] = []
var _buckets := {} # Vector2i -> PackedFloat32Array
var _roles: Array = [] # per row, per role: [wood, leaves]
var _faded: Array[ShaderMaterial] = []
var _far_skin: ShaderMaterial
var _far_nodes: Array[MultiMeshInstance3D] = []
var _live := {} # tree id -> Array of 3 nodes (or null)
var _free := {} # row * 3 + role -> Array of hidden nodes
var _multi := {} # bucket -> Array of [node, role, wanted]
var _held := {} # bucket -> true while it owns nodes
var _role_meshes := {}
var _queue: Array[Vector2i] = []
var _scan_at := Vector3.INF
var _noise := FastNoiseLite.new()
var _edge := FastNoiseLite.new() # tears the border of the woods
var _paths := FastNoiseLite.new() # borders of large cells: a network of paths
var _clumps: Array = [] # per row of the clump photographs: main species
var _clump_spots := {} # block -> PackedFloat32Array: x, y, z, yaw, scale, row, crowd, 0
var _clump_skin: ShaderMaterial


func setup(biome: String, height: Callable, open: Callable, seed_value := 6200) -> void:
	_biome = biome
	_height = height
	_open = open
	_seed = seed_value
	_noise.seed = seed_value
	_noise.frequency = 1.0 / 42.0
	_edge.seed = seed_value + 77
	_edge.frequency = 1.0 / 46.0
	_edge.fractal_octaves = 3
	_paths.seed = seed_value + 154
	_paths.noise_type = FastNoiseLite.TYPE_CELLULAR
	_paths.fractal_type = FastNoiseLite.FRACTAL_NONE
	_paths.frequency = 1.0 / ROOM
	_paths.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	_paths.cellular_distance_function = FastNoiseLite.DISTANCE_EUCLIDEAN
	_paths.domain_warp_enabled = true
	_paths.domain_warp_fractal_type = FastNoiseLite.DOMAIN_WARP_FRACTAL_NONE
	_paths.domain_warp_frequency = 1.0 / 34.0
	_paths.domain_warp_amplitude = 16.0
	_species = Species.of_biome(biome)
	if biome == "maquis":
		# The eye looks over the bushes, not under them: their simple rank waits a little further.
		near_switch = Vector2(28.0, 36.0)


## Meshes, materials, sowing, photographs. Awaits a few frames.
func build() -> void:
	var t := Time.get_ticks_msec()
	_load_species()
	if _biome == "maquis":
		_load_clumps()
	stats.meshes_ms = Time.get_ticks_msec() - t
	t = Time.get_ticks_msec()
	_sow()
	_crowd()
	stats.sow_ms = Time.get_ticks_msec() - t
	t = Time.get_ticks_msec()
	var camera := Shots.new()
	add_child(camera)
	await camera.bake(_rows)
	_far_skin = ShaderMaterial.new()
	_far_skin.shader = FAR
	_far_skin.set_shader_parameter("shots", camera.shots)
	_far_skin.set_shader_parameter("shot_normals", camera.normals)
	_far_skin.set_shader_parameter("grid", Vector2(Shots.VIEWS, _rows.size()))
	_far_skin.set_shader_parameter("forest_out", relay)
	_clump_skin = _far_skin.duplicate()
	_clump_skin.set_shader_parameter("forest_out", clump_band)
	camera.queue_free()
	stats.shots_ms = Time.get_ticks_msec() - t
	t = Time.get_ticks_msec()
	_far_woods()
	stats.far_ms = Time.get_ticks_msec() - t


func far_material() -> ShaderMaterial:
	return _far_skin


func _load_species() -> void:
	for index in _species.size():
		var s := _species[index]
		var skins: Array = Species.skins(s.id)
		s.rows = {}
		for variant in Species.variants(s.id):
			var port: String = s.ports[variant]
			var meshes: Array = [Species.mesh(s.id, variant, 0, _seed), Species.mesh(s.id, variant, 1, _seed)]
			var pair: Array = skins.duplicate()
			var table: GDScript = Species
			if port == "dead" and table.get_script_method_list().any(func(m: Dictionary) -> bool: return m.name == "dead_skin"):
				pair[0] = table.call("dead_skin", s.id)
			var radius := 0.1
			var tall := 0.1
			for surface in meshes[0].get_surface_count():
				for v: Vector3 in meshes[0].surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]:
					radius = maxf(radius, Vector2(v.x, v.z).length())
					tall = maxf(tall, v.y)
			var tris := [_triangles(meshes[0]), _triangles(meshes[1])]
			var foot := _footprint(meshes[0])
			if not s.rows.has(port):
				s.rows[port] = []
			s.rows[port].append(_rows.size())
			_rows.append({"species": index, "port": port, "meshes": meshes, "mesh": meshes[1], "skins": pair,
					"wide": radius * 2.04, "tall": tall * 1.03, "tris": tris, "foot": foot})
			var roles: Array = []
			for role in 3:
				var mats: Array = []
				for skin: ShaderMaterial in pair:
					var m := Skins.faded(skin)
					_faded.append(m)
					mats.append(m)
				roles.append(mats)
			_roles.append(roles)
	_bands()


## Mean reach of the leaves around the stem (m), over 24 directions: what the plant covers of the ground.
static func _footprint(mesh: ArrayMesh) -> float:
	var reach := PackedFloat32Array()
	reach.resize(24)
	for v: Vector3 in mesh.surface_get_arrays(1)[Mesh.ARRAY_VERTEX]:
		var way := int(fposmod(atan2(v.z, v.x) / TAU, 1.0) * 24.0) % 24
		reach[way] = maxf(reach[way], Vector2(v.x, v.z).length())
	var sum := 0.0
	for r in reach:
		sum += r
	# The corners of the cards are transparent.
	return sum / 24.0 * 0.88


## Clumps of four to six shrubs around a main species, photographed like a single plant. They have no
## near mesh in the wood: only the silhouettes use these rows.
func _load_clumps() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed
	for main in _species.size():
		if not _species[main].shrub:
			continue
		for turn in 2:
			var parts := {} # species index -> [SurfaceTool wood, SurfaceTool leaves]
			var count := rng.randi_range(5, 6)
			var start := rng.randf() * TAU
			for k in count:
				var index := main
				if k % 2 == 1:
					while index == main or not _species[index].shrub:
						index = rng.randi_range(0, _species.size() - 1)
				var s := _species[index]
				var rows: Array = s.rows["edge" if k > 2 else "forest"]
				var mesh: ArrayMesh = _rows[rows[rng.randi_range(0, rows.size() - 1)]].meshes[1]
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
					skins.append(Species.skins(_species[index].id)[surface])
			var radius := 0.1
			var tall := 0.1
			for surface in whole.get_surface_count():
				for v: Vector3 in whole.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]:
					radius = maxf(radius, Vector2(v.x, v.z).length())
					tall = maxf(tall, v.y)
			_clumps.append(main)
			_rows.append({"species": main, "port": "clump", "meshes": [whole, whole], "mesh": whole, "skins": skins,
					"wide": radius * 2.04, "tall": tall * 1.03, "tris": [0, _triangles(whole)], "foot": _footprint(whole)})


static func _triangles(mesh: ArrayMesh) -> int:
	var total := 0
	for surface in mesh.get_surface_count():
		total += mesh.surface_get_array_index_len(surface) / 3
	return total


func rows_table() -> Array:
	var out := []
	for row in _rows:
		out.append("%s/%s %d|%d" % [_species[row.species].id, row.port, row.tris[0], row.tris[1]])
	return out


## Pushes the relay and near-rank bands into every material.
func _bands() -> void:
	for row in _roles.size():
		for role in 3:
			var inner := Vector2(-2.0, -1.0)
			var outer := near_switch
			if role == ROLE_MID:
				inner = near_switch
				outer = relay
			elif role == ROLE_SHADE:
				outer = Vector2(minf(relay.x, shade_reach - 8.0), minf(relay.y, shade_reach))
			for m: ShaderMaterial in _roles[row][role]:
				m.set_shader_parameter("forest_in", inner)
				m.set_shader_parameter("forest_out", outer)
	if _far_skin != null:
		_far_skin.set_shader_parameter("forest_out", relay)


# --- Sowing --------------------------------------------------------------------------------------

func _hash(x: int, z: int, salt: int) -> float:
	var h := (x * 374761393 + z * 668265263 + salt * 1442695041 + _seed * 2246822519) & 0xffffffff
	h = ((h ^ (h >> 13)) * 1274126177) & 0xffffffff
	h = h ^ (h >> 16)
	return float(h & 0xffffff) / 16777216.0


func _sow() -> void:
	var floor_: Vector2 = DENSITY[_biome]
	var trees: Array[Dictionary] = []
	var shrubs: Array[Dictionary] = []
	for s in _species:
		(shrubs if s.shrub else trees).append(s)
	if _biome == "maquis":
		_thicket(trees, shrubs)
	else:
		# Gaps thin the wood: the base density is raised so that the floor holds on average.
		_grid(trees, floor_.x * 1.075, RADIUS, 0)
		_grid(shrubs, floor_.y, SHRUB_LIMIT + 20.0, 50)
		_grid(shrubs, 2200.0, SHRUB_LIMIT + 20.0, 90, true)
	stats.print = hash(_buckets)
	var count := [0, 0]
	var inner := [0.0, 0.0]
	for key: Vector2i in _buckets:
		var data: PackedFloat32Array = _buckets[key]
		for i in data.size() / STRIDE:
			var shrub: int = 1 if _species[_rows[int(data[i * STRIDE + 5])].species].shrub else 0
			count[shrub] += 1
			var at := Vector2(data[i * STRIDE], data[i * STRIDE + 2])
			if at.length() < 200.0 and _clear(at.x, at.y) < 0.01:
				inner[shrub] += 1.0
	var wood := 0.0
	for x in range(-200, 200, 4):
		for z in range(-200, 200, 4):
			if Vector2(x + 2, z + 2).length() < 200.0 and _clear(x + 2.0, z + 2.0) < 0.01:
				wood += 16.0
	stats.trees = count[0]
	stats.shrubs = count[1]
	stats.trees_per_ha = inner[0] / maxf(wood / 10000.0, 0.01)
	stats.shrubs_per_ha = inner[1] / maxf(wood / 10000.0, 0.01)


## Openness of a spot, with the border of the wood torn: it advances and draws back by 5 to 20 m.
func _clear(x: float, z: float) -> float:
	var push := _edge.get_noise_2d(x, z)
	var fine := _edge.get_noise_2d(x * 3.1 + 700.0, z * 3.1)
	var pull := _edge.get_noise_2d(x + 5000.0, z - 3000.0)
	return _open.call(x + pull * 48.0 + fine * 10.0, z + push * 48.0 + fine * 10.0)


## How close the wood is to an open spot: 1 within 7 m, 0.4 within 22 m, 0 beyond.
func _fringe(x: float, z: float) -> float:
	for ring: Vector2 in [Vector2(7.0, 1.0), Vector2(22.0, 0.4)]:
		for k in 6:
			if _clear(x + cos(k * 1.047) * ring.x, z + sin(k * 1.047) * ring.x) < 0.3:
				return ring.y
	return 0.0


## One jittered world grid (the same spot gives the same tree, whatever chunk is built first); the
## jitter margin keeps the least distance between neighbours.
func _grid(list: Array[Dictionary], per_ha: float, radius: float, salt: int, hem := false) -> void:
	if list.is_empty():
		return
	var cell := sqrt(10000.0 / per_ha)
	var span := ceili(radius / cell)
	var shares := PackedFloat32Array()
	var total := 0.0
	var gap := 0.0
	for s in list:
		total += s.share
		shares.append(total)
		gap += s.gap * s.share
	var margin := minf(gap / total * 0.5 / cell, 0.35)
	for gz in range(-span, span):
		for gx in range(-span, span):
			var x := (gx + margin + _hash(gx, gz, salt + 1) * (1.0 - 2.0 * margin)) * cell
			var z := (gz + margin + _hash(gx, gz, salt + 2) * (1.0 - 2.0 * margin)) * cell
			if x * x + z * z > radius * radius:
				continue
			var open := _clear(x, z)
			# Ahead of the wood: lone and young trees, and a hem of shrubs at its foot.
			var ahead := _hash(gx, gz, salt + 3) < open
			if ahead or hem:
				if not ahead and _clear(x, z - 6.0) < 0.3 and _clear(x, z + 6.0) < 0.3 and _clear(x - 6.0, z) < 0.3 and _clear(x + 6.0, z) < 0.3:
					continue
				var close := _fringe(x, z)
				var chance := 0.0
				if hem:
					chance = close * close * 0.6 * smoothstep(-0.25, 0.2, _edge.get_noise_2d(x * 2.0, z * 2.0 + 90.0))
				elif salt == 0:
					chance = 0.30 if close > 0.9 else close * 0.6
				if _hash(gx, gz, salt + 10) >= chance:
					continue
			var hole := _noise.get_noise_2d(x, z)
			var gapped := hole > 0.36
			if gapped and salt == 0 and _hash(gx, gz, salt + 4) < 0.45:
				continue
			# Species come in patches, not salt and pepper.
			var pick := fposmod(_hash(gx, gz, salt + 5) * 0.55 + _noise.get_noise_2d(x * 0.6 + 900.0 + salt, z * 0.6) * 0.9 + 0.22, 1.0) * total
			var k := 0
			while k < shares.size() - 1 and pick > shares[k]:
				k += 1
			var s: Dictionary = list[k]
			var alone: bool = hole > 0.27 or open > 0.02 or _clear(x + 9.0, z) > 0.3 or _clear(x - 9.0, z) > 0.3 or _clear(x, z + 9.0) > 0.3 or _clear(x, z - 9.0) > 0.3
			var port := "edge" if alone else "forest"
			var age := _hash(gx, gz, salt + 6)
			if salt == 0 and age < 1.0 / 15.0:
				port = "dead"
			elif age > (0.40 if ahead else (0.55 if gapped else 0.86)):
				port = "young"
			if not s.rows.has(port):
				port = s.ports[0]
			_put(s, port, x, z, gx, gz, salt, 0.0)


func _put(s: Dictionary, port: String, x: float, z: float, gx: int, gz: int, salt: int, crowd: float) -> void:
	var choices: Array = s.rows[port]
	var row: int = choices[int(_hash(gx, gz, salt + 7) * choices.size()) % choices.size()]
	var key := Vector2i(floori(x / BUCKET), floori(z / BUCKET))
	if not _buckets.has(key):
		_buckets[key] = PackedFloat32Array()
	var size := 0.85 + 0.30 * _hash(gx, gz, salt + 8)
	_buckets[key].append_array(PackedFloat32Array([x, _height.call(x, z) - 0.04, z, _hash(gx, gz, salt + 9) * TAU, size, row, crowd, s.trunk * size]))


# --- Maquis --------------------------------------------------------------------------------------

## Metres inside the thicket; negative on a path, below -3 in the middle of a glade. The paths run
## along the borders of large warped cells, so they meet; they are 1.5 to 5 m wide, a few are shut.
func room(x: float, z: float) -> float:
	var half := clampf(1.5 + 2.6 * _noise.get_noise_2d(x + 300.0, z), 0.0, 2.4)
	var side := (_paths.get_noise_2d(x, z) + 1.0) * 0.5 * ROOM - (half if half > 0.7 else -2.0)
	return minf(side, (0.40 - _noise.get_noise_2d(x * 1.5 - 500.0, z * 1.5)) * 30.0)


## Index in `list` of the species of a spot: patches of one species, not salt and pepper.
func _patch(list: Array[Dictionary], x: float, z: float, draw: float) -> int:
	var total := 0.0
	for s in list:
		total += s.share
	var pick := fposmod(draw * 0.6 + _noise.get_noise_2d(x * 1.3 + 900.0, z * 1.3) * 1.1 + 0.2, 1.0) * total
	for k in list.size():
		pick -= list[k].share
		if pick < 0.0:
			return k
	return list.size() - 1


## Thickets of tall shrubs cut by paths and glades, a hem of low grey ones, small groups of trees.
func _thicket(trees: Array[Dictionary], shrubs: Array[Dictionary]) -> void:
	var high: Array[Dictionary] = []
	var low: Array[Dictionary] = []
	for s in shrubs:
		(low if s.tall.y < 1.5 else high).append(s)
	_scatter(2.35, 0.4, THICKET, func(x: float, z: float, gx: int, gz: int) -> void:
		var inside := room(x, z)
		if inside < 0.8:
			return
		var open := _clear(x, z)
		# The clearing of the bench is a low garrigue: islands of tall shrubs, grey cushions, stones.
		if open > 0.0 and _hash(gx, gz, 203) < open - 0.75 * smoothstep(0.02, 0.22, _noise.get_noise_2d(x * 2.2 + 60.0, z * 2.2)):
			return
		var s := high[_patch(high, x, z, _hash(gx, gz, 205))]
		var port := "edge" if inside < 2.6 or open > 0.02 else "forest"
		if _hash(gx, gz, 206) > (0.6 if open > 0.02 else 0.88):
			port = "young"
		_put(s, port, x, z, gx, gz, 200, smoothstep(0.0, 4.0, inside) * 0.7 * (1.0 - open)))
	_scatter(1.7, 1.0, THICKET, func(x: float, z: float, gx: int, gz: int) -> void:
		var inside := room(x, z)
		var open := _clear(x, z)
		var chance := 0.0
		if open > 0.5:
			chance = 0.04 + 0.5 * smoothstep(-0.15, 0.3, _noise.get_noise_2d(x * 3.0, z * 3.0 + 40.0))
		elif inside > 0.0:
			chance = 0.6 * (1.0 - smoothstep(1.4, 2.6, inside)) + 0.05
		elif inside < -2.6:
			chance = 0.16
		if _hash(gx, gz, 253) >= chance:
			return
		var s := low[_patch(low, x, z, _hash(gx, gz, 255))]
		_put(s, "young" if _hash(gx, gz, 256) > 0.8 else "edge", x, z, gx, gz, 250, 0.0))
	_scatter(23.0, 0.2, RADIUS, func(x: float, z: float, gx: int, gz: int) -> void:
		var count := int(_hash(gx, gz, 303) * 7.8)
		for k in count:
			var turn := _hash(gx, gz, 304) * TAU + k * 2.4
			var far := 1.7 * k * (0.8 + 0.4 * _hash(gx, gz, 310 + k))
			var at := Vector2(x + cos(turn) * far, z + sin(turn) * far)
			if room(at.x, at.y) < 0.3 or _hash(gx, gz, 320 + k) < _clear(at.x, at.y) * 0.9:
				continue
			var s := trees[_patch(trees, x, z, _hash(gx, gz, 330 + k) * 0.6)]
			var age := _hash(gx, gz, 340 + k)
			var port := "edge" if age < 0.55 else "forest"
			if age > 0.78:
				port = "young" if age < 0.96 else "dead"
			_put(s, port, at.x, at.y, gx * 7 + k, gz * 7 - k, 300, 0.35))
	# Far clumps: same rooms, same patches of species, one card for four to six shrubs.
	var of_species := {}
	for n in _clumps.size():
		var id: String = _species[_clumps[n]].id
		of_species[id] = of_species.get(id, []) + [_rows.size() - _clumps.size() + n]
	_scatter(CLUMP_CELL, 0.4, RADIUS, func(x: float, z: float, gx: int, gz: int) -> void:
		var inside := room(x, z)
		if inside < 0.1 or _hash(gx, gz, 403) < _clear(x, z) - 0.55 * smoothstep(0.02, 0.22, _noise.get_noise_2d(x * 2.2 + 60.0, z * 2.2)):
			return
		var rim := inside < 1.6
		var list := low if rim and _hash(gx, gz, 404) < 0.5 else high
		var rows: Array = of_species[list[_patch(list, x, z, _hash(gx, gz, 405))].id]
		var row: int = rows[int(_hash(gx, gz, 407) * rows.size()) % rows.size()]
		var size := (0.68 if rim else 0.95) + 0.25 * _hash(gx, gz, 408)
		var block := Vector2i(floori(x / CHUNK / 2.0), floori(z / CHUNK / 2.0))
		if not _clump_spots.has(block):
			_clump_spots[block] = PackedFloat32Array()
		_clump_spots[block].append_array(PackedFloat32Array([x, _height.call(x, z) - 0.05, z, _hash(gx, gz, 409), size, row, smoothstep(0.0, 4.0, inside) * 0.7, 0.0])))


## Calls `at(x, z, gx, gz)` once per cell of a turned, jittered grid.
func _scatter(cell: float, turn: float, radius: float, at: Callable) -> void:
	var span := ceili(radius / cell)
	var across := Vector2(cos(turn), sin(turn)) * cell
	for gz in range(-span, span + 1):
		for gx in range(-span, span + 1):
			var u := gx + 0.05 + 0.9 * _hash(gx, gz, int(cell * 100.0) + 1)
			var v := gz + 0.05 + 0.9 * _hash(gx, gz, int(cell * 100.0) + 2)
			var x := u * across.x - v * across.y
			var z := u * across.y + v * across.x
			if x * x + z * z < radius * radius:
				at.call(x, z, gx, gz)


## Share of the ground under leaves: x in the heart of the thickets, y everywhere in the wood,
## z share of that wood taken by paths and glades. Half-metre raster on a square of 200 m.
func coverage() -> Vector3:
	var side := 400
	var map := PackedByteArray()
	map.resize(side * side)
	for key in _around(Vector2.ZERO, 150.0):
		var data: PackedFloat32Array = _buckets[key]
		for i in data.size() / STRIDE:
			var r: float = _rows[int(data[i * STRIDE + 5])].foot * data[i * STRIDE + 4] * 2.0
			var at := Vector2(data[i * STRIDE], data[i * STRIDE + 2]) * 2.0 + Vector2.ONE * side * 0.5
			for z in range(maxi(int(at.y - r), 0), mini(int(at.y + r) + 1, side)):
				for x in range(maxi(int(at.x - r), 0), mini(int(at.x + r) + 1, side)):
					if at.distance_squared_to(Vector2(x + 0.5, z + 0.5)) < r * r:
						map[z * side + x] = 1
	var heart := Vector2.ZERO
	var whole := Vector2.ZERO
	var bare := 0.0
	for z in range(0, side, 2):
		for x in range(0, side, 2):
			var at := Vector2(x + 0.5 - side * 0.5, z + 0.5 - side * 0.5) * 0.5
			if _clear(at.x, at.y) > 0.01:
				continue
			var under := float(map[z * side + x])
			var inside := room(at.x, at.y)
			whole += Vector2(under, 1.0)
			if inside > 1.5:
				heart += Vector2(under, 1.0)
			elif inside < 0.0:
				bare += 1.0
	return Vector3(heart.x / maxf(heart.y, 1.0), whole.x / maxf(whole.y, 1.0), bare / maxf(whole.y, 1.0))


## Canopy cover on a 4 m map: shades the far floor and the foot of the silhouettes.
func _crowd() -> void:
	if _biome == "maquis":
		_crowd_low()
		return
	var side := int(canopy_span / 4.0)
	var cover := PackedFloat32Array()
	cover.resize(side * side)
	for key: Vector2i in _buckets:
		var data: PackedFloat32Array = _buckets[key]
		for i in data.size() / STRIDE:
			var row := int(data[i * STRIDE + 5])
			if _species[_rows[row].species].shrub:
				continue
			var r: float = _rows[row].wide * 0.5 * data[i * STRIDE + 4]
			var at := Vector2(data[i * STRIDE], data[i * STRIDE + 2])
			var centre := (at + Vector2.ONE * canopy_span * 0.5) / 4.0
			var reach := ceili(r / 4.0)
			for z in range(int(centre.y) - reach, int(centre.y) + reach + 1):
				for x in range(int(centre.x) - reach, int(centre.x) + reach + 1):
					if x >= 0 and z >= 0 and x < side and z < side:
						var inside := clampf((r + 2.0 - centre.distance_to(Vector2(x + 0.5, z + 0.5)) * 4.0) / 4.0, 0.0, 1.0)
						cover[z * side + x] += inside * 0.45
	var bytes := PackedByteArray()
	bytes.resize(side * side)
	for i in side * side:
		bytes[i] = int(minf(cover[i], 1.0) * 255.0)
	var image := Image.create_from_data(side, side, false, Image.FORMAT_R8, bytes)
	canopy = ImageTexture.create_from_image(image)
	for key: Vector2i in _buckets:
		var data: PackedFloat32Array = _buckets[key]
		for i in data.size() / STRIDE:
			var at := (Vector2(data[i * STRIDE], data[i * STRIDE + 2]) + Vector2.ONE * canopy_span * 0.5) / 4.0
			var sum := 0.0
			for dz in range(-2, 3):
				for dx in range(-2, 3):
					sum += minf(cover[clampi(int(at.y) + dz, 0, side - 1) * side + clampi(int(at.x) + dx, 0, side - 1)], 1.0)
			data[i * STRIDE + 6] = smoothstep(0.15, 0.8, sum / 25.0)
		_buckets[key] = data


## Maquis: the shrubs make the shade, on a 2 m map fine enough for the paths. The crowding of each
## plant was set while sowing.
func _crowd_low() -> void:
	var side := int(canopy_span / 2.0)
	var bytes := PackedByteArray()
	bytes.resize(side * side)
	var lists: Array = [[_buckets, 0.0]]
	lists.append([_clump_spots, THICKET - 10.0])
	for pair: Array in lists:
		for key: Vector2i in pair[0]:
			var data: PackedFloat32Array = pair[0][key]
			for i in data.size() / STRIDE:
				var at := Vector2(data[i * STRIDE], data[i * STRIDE + 2])
				if pair[1] > 0.0 and at.length() < pair[1]:
					continue
				var r: float = _rows[int(data[i * STRIDE + 5])].foot * data[i * STRIDE + 4] * 0.5
				var centre := (at + Vector2.ONE * canopy_span * 0.5) * 0.5
				for z in range(maxi(int(centre.y - r), 0), mini(int(centre.y + r) + 1, side)):
					for x in range(maxi(int(centre.x - r), 0), mini(int(centre.x + r) + 1, side)):
						var inside := clampf(r + 0.5 - centre.distance_to(Vector2(x + 0.5, z + 0.5)), 0.0, 1.0)
						var spot := z * side + x
						bytes[spot] = mini(bytes[spot] + int(inside * 190.0), 255)
	canopy = ImageTexture.create_from_image(Image.create_from_data(side, side, false, Image.FORMAT_R8, bytes))


## Trunks within `radius` of a point: (x, z, radius at 1 m), as data for a later collision.
func obstacles(at: Vector2, radius: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	for key in _around(at, radius):
		var data: PackedFloat32Array = _buckets[key]
		for i in data.size() / STRIDE:
			var p := Vector2(data[i * STRIDE], data[i * STRIDE + 2])
			if p.distance_to(at) < radius:
				out.append(Vector3(p.x, p.y, data[i * STRIDE + 7]))
	return out


## A grown tree of the closed wood nearest to `at`: {at, tall, id, trunk}.
func tree_near(at: Vector2, species_id := "") -> Dictionary:
	var best := {}
	var far := 1e9
	for key in _around(at, 60.0):
		var data: PackedFloat32Array = _buckets[key]
		for i in data.size() / STRIDE:
			var row: Dictionary = _rows[int(data[i * STRIDE + 5])]
			var s: Dictionary = _species[row.species]
			var p := Vector3(data[i * STRIDE], data[i * STRIDE + 1], data[i * STRIDE + 2])
			var d := Vector2(p.x, p.z).distance_to(at)
			if d < far and not s.shrub and row.port != "dead" and row.port != "young" and (species_id == "" or s.id == species_id):
				far = d
				best = {"at": p, "tall": row.tall * data[i * STRIDE + 4], "id": s.id, "trunk": data[i * STRIDE + 7]}
	return best


# --- Silhouettes ---------------------------------------------------------------------------------

func _far_woods() -> void:
	var groups := {}
	for key: Vector2i in _buckets:
		var chunk := Vector2i(((Vector2(key) + Vector2.ONE * 0.5) * BUCKET / CHUNK).floor())
		var centre := (Vector2(chunk) + Vector2.ONE * 0.5) * CHUNK
		var group := Vector3i(chunk.x, chunk.y, 1)
		if centre.length() > FAR_SPLIT:
			group = Vector3i(floori(chunk.x / 4.0), floori(chunk.y / 4.0), 4)
		if not groups.has(group):
			groups[group] = []
		groups[group].append(key)
	var open_biome := _biome == "maquis"
	for block: Vector2i in _clump_spots:
		var node := _clump_cards(_clump_spots[block])
		if node != null:
			node.visible = far_on
			_far_nodes.append(node)
	for group: Vector3i in groups:
		var spots: Array = []
		for key: Vector2i in groups[group]:
			var data: PackedFloat32Array = _buckets[key]
			for i in data.size() / STRIDE:
				if clip.has_area() and not clip.has_point(Vector2(data[i * STRIDE], data[i * STRIDE + 2])):
					continue
				spots.append([data, i * STRIDE])
		if not spots.is_empty():
			var node := _cards(spots, open_biome)
			node.visible = far_on
			_far_nodes.append(node)
	stats.far_nodes = _far_nodes.size()


func _cards(spots: Array, open_biome: bool) -> MultiMeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = quad
	multimesh.instance_count = spots.size()
	var box := AABB(_origin(spots[0][0], spots[0][1]), Vector3.ZERO)
	for n in spots.size():
		var data: PackedFloat32Array = spots[n][0]
		var at: int = spots[n][1]
		var row := int(data[at + 5])
		var t: Dictionary = _rows[row]
		var origin := _origin(data, at)
		multimesh.set_instance_transform(n, Transform3D(Basis.from_scale(Vector3(t.wide, t.tall, t.wide) * data[at + 4]), origin))
		var limit := 1e5
		if _species[t.species].shrub and not open_biome:
			limit = SHRUB_LIMIT
		elif _species[t.species].shrub:
			# Each shrub leaves at its own distance while the clumps come in.
			limit = lerpf(clump_band.x + 15.0, clump_band.y + 15.0, fposmod(data[at + 3] * 7.13, 1.0))
		multimesh.set_instance_custom_data(n, Color(data[at + 3] / TAU, row, data[at + 6], limit))
		box = box.expand(origin)
	var node := MultiMeshInstance3D.new()
	node.multimesh = multimesh
	node.material_override = _far_skin
	node.custom_aabb = box.grow(35.0)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(node)
	return node


## All the clumps of one block, written straight into the buffer: there are far too many for one call each.
func _clump_cards(data: PackedFloat32Array) -> MultiMeshInstance3D:
	var buffer := PackedFloat32Array()
	buffer.resize(data.size() / STRIDE * 16)
	var n := 0
	var box := AABB(_origin(data, 0), Vector3.ZERO)
	for i in data.size() / STRIDE:
		var at := i * STRIDE
		if clip.has_area() and not clip.has_point(Vector2(data[at], data[at + 2])):
			continue
		var t: Dictionary = _rows[int(data[at + 5])]
		buffer[n] = t.wide * data[at + 4]
		buffer[n + 3] = data[at]
		buffer[n + 5] = t.tall * data[at + 4]
		buffer[n + 7] = data[at + 1]
		buffer[n + 10] = t.wide * data[at + 4]
		buffer[n + 11] = data[at + 2]
		buffer[n + 12] = data[at + 3]
		buffer[n + 13] = data[at + 5]
		buffer[n + 14] = data[at + 6]
		buffer[n + 15] = 1e5
		box = box.expand(_origin(data, at))
		n += 16
	if n == 0:
		return null
	buffer.resize(n)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = quad
	multimesh.instance_count = n / 16
	multimesh.buffer = buffer
	var node := MultiMeshInstance3D.new()
	node.multimesh = multimesh
	node.material_override = _clump_skin
	node.custom_aabb = box.grow(12.0)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(node)
	return node


static func _origin(data: PackedFloat32Array, at: int) -> Vector3:
	return Vector3(data[at], data[at + 1], data[at + 2])


static func _place(data: PackedFloat32Array, at: int) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, data[at + 3]).scaled(Vector3.ONE * data[at + 4]), _origin(data, at))


## Drops every silhouette and near tree, and builds them again (after changing `clip` or the mode).
func rebuild() -> void:
	for node in _far_nodes:
		node.queue_free()
	_far_nodes.clear()
	_clump_skin.set_shader_parameter("forest_out", clump_band)
	_far_woods()
	_drop_near()


func _drop_near() -> void:
	for key: Variant in _live:
		for node: Variant in _live[key]:
			if node != null:
				node.queue_free()
	_live.clear()
	for key: Variant in _free:
		for node: Node in _free[key]:
			node.queue_free()
	_free.clear()
	for key: Variant in _multi:
		for entry: Array in _multi[key]:
			entry[0].queue_free()
	_multi.clear()
	_held.clear()
	_queue.clear()
	_scan_at = Vector3.INF


func show_parts(near: bool, far: bool, shade: bool) -> void:
	near_on = near
	far_on = far
	shade_on = shade
	for node in _far_nodes:
		node.visible = far
	for key: Variant in _live:
		var trio: Array = _live[key]
		for role in 3:
			if trio[role] != null:
				trio[role].visible = shade if role == ROLE_SHADE else near
	for key: Variant in _multi:
		for entry: Array in _multi[key]:
			entry[0].visible = (shade if entry[1] == ROLE_SHADE else near) and entry[2]


func live_nodes() -> int:
	var total := 0
	for key: Variant in _live:
		for node: Variant in _live[key]:
			total += 1 if node != null else 0
	for key: Variant in _multi:
		total += _multi[key].size()
	return total


# --- Near trees ----------------------------------------------------------------------------------

func _around(at: Vector2, radius: float) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var reach := ceili(radius / BUCKET) + 1
	var mid := Vector2i((at / BUCKET).floor())
	for z in range(mid.y - reach, mid.y + reach + 1):
		for x in range(mid.x - reach, mid.x + reach + 1):
			var key := Vector2i(x, z)
			if _buckets.has(key) and _gap(at, key) <= radius:
				out.append(key)
	return out


func _gap(at: Vector2, key: Vector2i) -> float:
	var low := Vector2(key) * BUCKET
	return at.distance_to(at.clamp(low, low + Vector2.ONE * BUCKET))


## Every frame. `whole` finishes all pending work at once (still shots).
func update(eye: Vector3, whole := false) -> void:
	for m in _faded:
		m.set_shader_parameter("forest_eye", eye)
	_far_skin.set_shader_parameter("forest_eye", eye)
	_clump_skin.set_shader_parameter("forest_eye", eye)
	var began := Time.get_ticks_usec()
	var flat := Vector2(eye.x, eye.z)
	if _queue.is_empty() and (_scan_at == Vector3.INF or Vector2(_scan_at.x, _scan_at.z).distance_to(flat) > 1.0):
		_scan_at = eye
		var wanted := {}
		for key in _around(flat, relay.y + 4.0):
			wanted[key] = true
		for key: Vector2i in _held:
			wanted[key] = true
		_queue.assign(wanted.keys())
		# Nearest last: it is popped first.
		_queue.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return _gap(flat, a) > _gap(flat, b))
	while not _queue.is_empty():
		var key: Vector2i = _queue.pop_back()
		if use_multimesh:
			_bucket_multi(key, flat)
		else:
			_bucket_nodes(key, flat)
		if not whole and Time.get_ticks_usec() - began > budget_usec:
			break
	if not whole:
		worst_update_usec = maxi(worst_update_usec, Time.get_ticks_usec() - began)


func _bucket_nodes(key: Vector2i, eye: Vector2) -> void:
	var data: PackedFloat32Array = _buckets[key]
	var owns := false
	for i in data.size() / STRIDE:
		var at := i * STRIDE
		var p := Vector2(data[at], data[at + 2])
		var d := p.distance_to(eye)
		var row := int(data[at + 5])
		var inside := not clip.has_area() or clip.has_point(p)
		# Margins cover what the eye travels before this square is looked at again.
		var want := [inside and d < near_switch.y + 2.5,
				inside and d > near_switch.x - 2.5 and d < relay.y + 2.5,
				inside and d < minf(relay.y, shade_reach) + 2.5]
		var id := Vector3i(key.x, key.y, i)
		var trio: Variant = _live.get(id)
		if trio == null:
			if not (want[0] or want[1] or want[2]):
				continue
			trio = [null, null, null]
			_live[id] = trio
		var any := false
		for role in 3:
			if want[role] and trio[role] == null:
				trio[role] = _take(row, role, data, at)
			elif not want[role] and trio[role] != null:
				var node: MeshInstance3D = trio[role]
				node.visible = false
				_free[row * 3 + role].append(node)
				trio[role] = null
			any = any or trio[role] != null
		if any:
			owns = true
		else:
			_live.erase(id)
	if owns:
		_held[key] = true
	else:
		_held.erase(key)


func _take(row: int, role: int, data: PackedFloat32Array, at: int) -> MeshInstance3D:
	var slot := row * 3 + role
	if not _free.has(slot):
		_free[slot] = []
	var node: MeshInstance3D
	if _free[slot].is_empty():
		node = MeshInstance3D.new()
		node.mesh = _rows[row].meshes[0 if role == ROLE_CLOSE else 1]
		for surface in node.mesh.get_surface_count():
			node.set_surface_override_material(surface, _roles[row][role][surface])
		node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if role == ROLE_SHADE else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
	else:
		node = _free[slot].pop_back()
	node.transform = _place(data, at)
	node.visible = shade_on if role == ROLE_SHADE else near_on
	return node


## MultiMesh variant: one per square, variant and role, built on first use and kept while close.
func _bucket_multi(key: Vector2i, eye: Vector2) -> void:
	var low := Vector2(key) * BUCKET
	var near_d := _gap(eye, key)
	var far_d := 0.0
	for corner: Vector2 in [low, low + Vector2(BUCKET, 0), low + Vector2(0, BUCKET), low + Vector2(BUCKET, BUCKET)]:
		far_d = maxf(far_d, corner.distance_to(eye))
	var want := [near_d < near_switch.y + 2.5, far_d > near_switch.x - 2.5 and near_d < relay.y + 2.5, near_d < minf(relay.y, shade_reach) + 2.5]
	if not (want[0] or want[1] or want[2]):
		for entry: Array in _multi.get(key, []):
			entry[0].queue_free()
		_multi.erase(key)
		_held.erase(key)
		return
	if not _multi.has(key):
		var data: PackedFloat32Array = _buckets[key]
		var by_row := {}
		for i in data.size() / STRIDE:
			var at := i * STRIDE
			if clip.has_area() and not clip.has_point(Vector2(data[at], data[at + 2])):
				continue
			var row := int(data[at + 5])
			if not by_row.has(row):
				by_row[row] = []
			by_row[row].append(_place(data, at))
		var made: Array = []
		for row: int in by_row:
			for role in 3:
				var multimesh := MultiMesh.new()
				multimesh.transform_format = MultiMesh.TRANSFORM_3D
				multimesh.mesh = _role_mesh(row, role)
				multimesh.instance_count = by_row[row].size()
				for n in by_row[row].size():
					multimesh.set_instance_transform(n, by_row[row][n])
				var node := MultiMeshInstance3D.new()
				node.multimesh = multimesh
				node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
				node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if role == ROLE_SHADE else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				add_child(node)
				made.append([node, role, true])
		_multi[key] = made
		_held[key] = true
	for entry: Array in _multi[key]:
		entry[2] = want[entry[1]]
		entry[0].visible = (shade_on if entry[1] == ROLE_SHADE else near_on) and entry[2]


## MultiMesh nodes have no per-surface override: each role needs its own mesh copy.
func _role_mesh(row: int, role: int) -> ArrayMesh:
	var slot := row * 3 + role
	if not _role_meshes.has(slot):
		var mesh := _rows[row].meshes[0 if role == ROLE_CLOSE else 1].duplicate() as ArrayMesh
		for surface in mesh.get_surface_count():
			mesh.surface_set_material(surface, _roles[row][role][surface])
		_role_meshes[slot] = mesh
	return _role_meshes[slot]


# --- Relay check ---------------------------------------------------------------------------------

## Only the trees between `from` and `to` metres of `eye`, all as real rank 1 meshes (`cards` false)
## or all as silhouettes, so that the two can be compared pixel for pixel. Undo with `restore()`.
func isolate(eye: Vector3, from: float, to: float, cards: bool) -> int:
	_drop_near()
	for node in _far_nodes:
		node.visible = false
	near_switch = Vector2(-4.0, -3.0)
	relay = Vector2(-2.0, -1.0) if cards else Vector2(90000.0, 90001.0)
	shade_reach = 902.0
	_bands()
	_clump_skin.set_shader_parameter("forest_out", Vector2(90000.0, 90001.0))
	for m in _faded:
		m.set_shader_parameter("forest_eye", eye)
	_far_skin.set_shader_parameter("forest_eye", eye)
	var picked: Array = []
	for key in _around(Vector2(eye.x, eye.z), to):
		var data: PackedFloat32Array = _buckets[key]
		for i in data.size() / STRIDE:
			var at := i * STRIDE
			var d := Vector2(data[at], data[at + 2]).distance_to(Vector2(eye.x, eye.z))
			if d >= from and d < to and not _species[_rows[int(data[at + 5])].species].shrub:
				picked.append([data, at])
	if picked.is_empty():
		return 0
	if cards:
		_live[Vector3i.ZERO] = [null, _cards(picked, true), null]
	else:
		for n in picked.size():
			var data: PackedFloat32Array = picked[n][0]
			var at: int = picked[n][1]
			var row := int(data[at + 5])
			_live[Vector3i(0, 0, n)] = [null, _take(row, ROLE_MID, data, at), _take(row, ROLE_SHADE, data, at)]
	return picked.size()


## Back to the normal relay after `isolate`.
func restore(switch_: Vector2, band: Vector2, shade: float) -> void:
	near_switch = switch_
	relay = band
	shade_reach = shade
	_bands()
	rebuild()
