extends Node3D
## The woods of the open world (spec 022): shows the plants sown by `core_sim::woods`, one middle chunk
## (768 m) at a time. Real trees around the eye come from `tree_pool.gd`, silhouettes from
## `tree_stock.gd`, as on the bench; nothing is sown here. See docs/monde/arbres/sur-le-ruban.md.
##
## Host: `setup`, `await grow()`, then `lay` and `drop` as the chunks of the ground come and go, `follow`
## every frame, `recentre` in the same frame as the ground.
##
## Heavy work runs on a worker thread, per chunk; the main thread then places one block per frame.

const Species := preload("species.gd")
const Skins := preload("forest_skins.gd")
const Stock := preload("tree_stock.gd")
const Pool := preload("tree_pool.gd")
const Understory := preload("open_understory.gd")

## Frozen order of `core_sim::woods::Species` and of its ports.
const KINDS: Array[String] = [
	"spruce", "scots", "birch", "beech", "oak", "holm_oak", "aleppo", "juniper", "bilberry", "hazel",
	"holly", "lentisk", "cistus", "arbutus", "heath", "lavender",
]
const PORTS: Array[String] = ["forest", "edge", "young", "dead"]
## For the sound of the wind (`densities`): which leaves rustle how.
const NEEDLES: Array[String] = ["spruce", "scots", "aleppo", "juniper"]
const DRY_LEAVES: Array[String] = ["holm_oak", "lentisk", "arbutus", "heath", "cistus", "lavender"]
## Weight of a shrub beside a tree, and the weight that counts as a full wood within 40 m.
const SHRUB_RUSTLE := 0.12
const FULL_RUSTLE := 80.0
const PLANT := 6 # floats per plant from the bridge: x, y, z, yaw, scale, kind

const STEP := 1536.0
const SIDE := 768.0
const BLOCK := 192.0
const BLOCKS := 4
const SQUARES := 24 # squares of the pool per side of a chunk
## Heights of a middle chunk: 513 points per side.
const POINTS := 513
const PITCH := 1.5
## A chunk closer than x shows its trees by blocks of 192 m, beyond y in one piece.
const SPLIT := Vector2(220.0, 330.0)
## Shrubs exist only near: their blocks come at x and go at y.
const BUSH := Vector2(345.0, 420.0)
## Shrubs without a far picture vanish around this distance.
const SHRUB_LIMIT := 220.0
## A lone shrub taller than this (m) in the open keeps a silhouette far away.
const LONE := 1.2
## Side of the squares of thicket shown by one picture of a clump, at most; 167 per chunk.
const CLUMPS := 167
## Side of the squares of the map of the canopy (m).
const SHADE := 4.0
const SHADES := 192
## Photographs: large trees, then shrubs and clumps, much smaller on the screen when the relay starts.
const CELL := 256
const LOW_CELL := 128
## How deep a trunk goes on a slope, in trunk radii per unit of slope.
const SINK := 1.6
## How high a foot may climb with the slope on its upper side (m, `foot_dive`): beyond, the root goes under.
## The other trees follow the slope to the tip.
const DIVE := {"beech": 0.25, "spruce": 0.25}


## The real trees, each telling its bark how the ground leans under it. The slope along x and z goes in
## the lengths of the last two axes of the tree, 0.4 % per unit of slope: nothing shows, no new data.
## Read back by `bark.gdshader` (LEAN_CODE), only where `foot_sink` is set.
class Rooted:
	extends Pool
	const LEAN_CODE := 0.004
	## Depth of a trunk under its origin (m), doubled by the bark, for the tallest build (`PLACE`), less what
	## the box of the mesh already holds.
	const BURIED := 0.35 * (2.0 * 1.14 - 1.0)
	## Per row: reach of the roots for the stoutest build (m), and `foot_sink`; zero for a shrub.
	var feet := PackedVector2Array()
	## Rise per metre under the tree being placed, set by `foot`; zero if the ground is not known.
	var lean := Vector2.ZERO

	func _place(data: PackedFloat32Array, at: int, from: Vector2) -> Transform3D:
		lean = Vector2.ZERO
		var out := super(data, at, from)
		out.basis.y *= 1.0 + lean.x * LEAN_CODE
		out.basis.z *= 1.0 + lean.y * LEAN_CODE
		return out

	## The bark lays the lower roots under the box of the mesh, which the engine does not know: without this
	## margin, a tree seen by its foot alone is culled, or its shadow. In the frame of the mesh, scaled with it.
	func take(row: int, role: int, data: PackedFloat32Array, at: int, from := Vector2.ZERO) -> MeshInstance3D:
		var node := super(row, role, data, at, from)
		var steep := lean.length()
		var foot_of := feet[row]
		var margin := BURIED + steep * foot_of.x - minf(steep, 1.2) * foot_of.y
		# A thin foot on a steep slope sinks more than its roots reach: no margin, never a negative one.
		node.extra_cull_margin = 0.0 if foot_of.x == 0.0 else maxf(margin, 0.0)
		return node


## One middle chunk.
class Plot:
	var index := Vector2i.ZERO
	var plants := PackedFloat32Array()
	var heights := PackedFloat32Array()
	var task := -1
	var dropped := false
	## Filled by the worker: squares of the pool, buffers per block, the far picture, bounds.
	var squares := {}
	var trees: Array = []
	var bushes: Array = []
	var far := PackedFloat32Array()
	var low := 0.0
	var high := 0.0
	## Nodes.
	var laid := false
	var whole: MultiMeshInstance3D
	var distant: MultiMeshInstance3D
	var fine: Array = []
	var near: Array = []


var stock := Stock.new()
var pool := Rooted.new()
## The low storey (spec 027); `null` with `--no-understory`.
var understory: Understory
## Finish everything at once: while loading.
var whole := false
## Longest single placement and longest call to `follow` (µs), longest work on a thread (ms), plants laid,
## how close the eye was, at worst, when a chunk got its trees (m), and how many real trees stand more
## than 25 cm from the foot of their silhouette, out of how many.
var stats := {"place": 0, "follow": 0, "thread": 0, "plants": 0, "gap": INF, "apart": 0, "stood": 0}

var _ground: Node3D
var _seed := 1
var _tree_skin: ShaderMaterial
var _low_skin: ShaderMaterial
var _far_skin: ShaderMaterial
var _plots := {} # Vector2i -> Plot
var _cooking: Array[Plot] = []
var _anchor := Vector2i.ZERO
var _eye := Vector3.ZERO
## Tables read by the workers, one entry per row or per kind.
var _row_of := PackedInt32Array()
var _shrub := PackedByteArray()
## Per row: 0 needles, 1 broad leaves, 2 dry leaves, -1 dead.
var _rustle := PackedInt32Array()
var _brush := PackedByteArray()
var _dwarf := PackedByteArray()
var _reach := PackedFloat32Array()
var _tall := PackedFloat32Array()
var _foot := PackedFloat32Array()
var _trunk := PackedFloat32Array()
var _clump_of := {} # species -> its two rows of clumps


func setup(ground: Node3D, world_seed: int) -> void:
	Skins.drifting = true
	_ground = ground
	_seed = world_seed
	pool.stock = stock
	pool.from_corner = true
	pool.foot = _stand
	add_child(pool)
	if not "--no-understory" in OS.get_cmdline_user_args():
		understory = Understory.new()
		understory.setup(self, ground, world_seed)
		add_child(understory)


## Meshes, materials and photographs, once. `total` and `done` tell how far it is.
func grow(total := Callable(), done := Callable()) -> void:
	var list: Array[Dictionary] = []
	var known := {}
	for biome: String in Species.BIOMES:
		for s in Species.of_biome(biome):
			known[s.id] = s
	var rows_ahead := 0
	for id in KINDS:
		list.append(known[id])
		rows_ahead += known[id].ports.size()
	if total.is_valid():
		total.call(KINDS.size() + rows_ahead)
	await stock.load_species(list, _seed, Species.BIOMES.maquis.keys(), done)
	var maquis: Array[int] = []
	for id: String in Species.BIOMES.maquis:
		maquis.append(KINDS.find(id))
	stock.load_clumps(maquis)
	var high: Array = []
	var low: Array = []
	for row in stock.rows.size():
		(low if list[stock.rows[row].species].shrub else high).append(row)
	_tree_skin = await stock.photograph(self, high, CELL, done)
	_low_skin = await stock.photograph(self, low, LOW_CELL, done)
	_far_skin = _low_skin.duplicate()
	_far_skin.set_shader_parameter("forest_out", stock.clump_band)
	for row in stock.rows:
		for skin: ShaderMaterial in row.skins:
			_ground.bind(skin)
	for trio: Array in stock.roles:
		for pair: Array in trio:
			for skin: ShaderMaterial in pair:
				_ground.bind(skin)
	_tables()
	if understory != null:
		await understory.grow()


func _tables() -> void:
	for row in stock.rows.size():
		var r := stock.rows[row]
		var s := stock.species[r.species]
		_shrub.append(int(s.shrub))
		_brush.append(int(s.brush and s.shrub))
		_dwarf.append(int(s.tall.y < 1.5))
		_reach.append(r.wide * 0.5)
		_tall.append(r.tall)
		_foot.append(r.foot)
		_trunk.append(s.trunk)
		var leaves := 2 if DRY_LEAVES.has(s.id) else 1
		_rustle.append(-1 if r.port == "dead" else (0 if NEEDLES.has(s.id) else leaves))
	pool.feet.resize(stock.rows.size())
	for row in stock.rows.size() - stock.clumps.size():
		if _shrub[row] == 0:
			var reach := 0.0
			for v: Vector3 in stock.rows[row].meshes[0].surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
				if v.y < 0.0:
					reach = maxf(reach, Vector2(v.x, v.z).length_squared())
			pool.feet[row] = Vector2(sqrt(reach) * 1.12, _trunk[row] * SINK)
			for role: int in stock.roles[row].size():
				var wood: ShaderMaterial = stock.roles[row][role][0]
				var id: String = stock.species[stock.rows[row].species].id
				wood.set_shader_parameter("foot_sink", _trunk[row] * SINK)
				wood.set_shader_parameter("foot_dive", DIVE.get(id, 0.0))
				# The scales of a spruce come out of the soil: a plain band wiped them out.
				wood.set_shader_parameter("soil_scales", 1.0 if id == "spruce" else 0.0)
	for id in KINDS:
		var by_port: Dictionary = stock.species[KINDS.find(id)].rows
		for port in PORTS:
			var choices: Array = by_port.get(port, by_port["edge"])
			for draw in 4:
				_row_of.append(choices[draw % choices.size()])
	for n in stock.clumps.size():
		var row := stock.rows.size() - stock.clumps.size() + n
		_clump_of[stock.clumps[n]] = _clump_of.get(stock.clumps[n], []) + [row]


## A middle chunk arrives. `plants`: six numbers each (`WorldGround.plants`).
func lay(cx: int, cy: int, plants: PackedFloat32Array) -> void:
	var index := Vector2i(cx, cy)
	drop(cx, cy)
	var plot := Plot.new()
	plot.index = index
	plot.plants = plants
	# Shared, not copied: the ground never writes in it again.
	plot.heights = _ground.chunks[1].get(index, {}).get("heights", PackedFloat32Array())
	_plots[index] = plot
	_cooking.append(plot)
	plot.task = WorkerThreadPool.add_task(_prepare.bind(plot), false, "woods chunk")


## It is left: nodes, trees and memory go.
func drop(cx: int, cy: int) -> void:
	var index := Vector2i(cx, cy)
	var plot: Plot = _plots.get(index)
	if plot == null:
		return
	_plots.erase(index)
	plot.dropped = true
	if plot.laid:
		pool.forget(plot.squares.keys())
	for node: Variant in [plot.whole, plot.distant] + plot.fine + plot.near:
		if node != null:
			node.queue_free()


## Every frame, `eye` in the frame of Godot.
func follow(eye: Vector3) -> void:
	var from := Time.get_ticks_usec()
	_eye = eye
	Skins.look(eye)
	_collect()
	var flat := Vector2(eye.x, eye.z)
	var busy := true
	while busy:
		var start := Time.get_ticks_usec()
		busy = _place_one(flat)
		if busy:
			stats.place = maxi(stats.place, Time.get_ticks_usec() - start)
		if not whole:
			break
	# One heavy thing per frame: a block, or the trees around the eye, unless these fall behind.
	var near := flat - Vector2(pool.position.x, pool.position.z)
	if not busy or whole or pool.is_behind(near):
		pool.update(near, whole)
	if not busy or whole:
		if understory != null:
			understory.follow(flat, whole)
	if not whole:
		stats.follow = maxi(stats.follow, Time.get_ticks_usec() - from)


## The origin of Godot moves by `by` steps: same trees, same places in the world.
func recentre(by: Vector2i) -> void:
	_anchor += by
	var shift := Vector3(by.x, 0.0, by.y) * STEP
	pool.position -= shift
	for index: Vector2i in _plots:
		var plot: Plot = _plots[index]
		for node: Variant in [plot.whole, plot.distant] + plot.fine + plot.near:
			if node != null:
				node.position -= shift
	if understory != null:
		understory.recentre(by)
	_eye -= shift
	Skins.settle(Vector2(_anchor) * STEP)
	Skins.look(_eye)


## Everything laid is in place around the last eye.
func is_settled() -> bool:
	return _cooking.is_empty() and pool.is_settled() and (understory == null or understory.is_settled())


## The chunk at `index`, `null` if it is not here.
func plot(index: Vector2i) -> Plot:
	return _plots.get(index)


## Chunks laid but not yet drawn.
func late() -> int:
	var out := 0
	for index: Vector2i in _plots:
		out += int(not _plots[index].laid)
	return out


## Trunks within `radius` of a point of the frame of Godot: (x, z, radius at 1 m). Trees only.
func obstacles(at: Vector2, radius: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	var shift := Vector2(pool.position.x, pool.position.z)
	for key in pool.around(at - shift, radius):
		var data: PackedFloat32Array = pool.buckets[key]
		var corner := pool.corner(key) + shift
		for i in range(0, data.size(), Pool.STRIDE):
			var p := corner + Vector2(data[i], data[i + 2])
			if p.distance_to(at) < radius and _shrub[int(data[i + 5])] == 0:
				out.append(Vector3(p.x, p.y, data[i + 7]))
	return out


## Needles, broad leaves and dry leaves standing within `radius` of a point of the frame of Godot,
## each 0..1. For the ear: a few calls a second.
func densities(at: Vector2, radius := 40.0) -> Vector3:
	var sum := Vector3.ZERO
	var shift := Vector2(pool.position.x, pool.position.z)
	var reach := radius * radius
	for key in pool.around(at - shift, radius):
		var data: PackedFloat32Array = pool.buckets[key]
		var from := pool.corner(key) + shift - at
		for i in range(0, data.size(), Pool.STRIDE):
			var x := from.x + data[i]
			var z := from.y + data[i + 2]
			if x * x + z * z > reach:
				continue
			var row := int(data[i + 5])
			var leaves := _rustle[row]
			if leaves >= 0:
				sum[leaves] += SHRUB_RUSTLE if _shrub[row] == 1 else 1.0
	return (sum / (FULL_RUSTLE * radius * radius / 1600.0)).clamp(Vector3.ZERO, Vector3.ONE)


func _exit_tree() -> void:
	for plot in _cooking:
		WorkerThreadPool.wait_for_task_completion(plot.task)
	_cooking.clear()
	print("WOODS: %d chunks, %d still without trees, %d real tree nodes; %s, near trees %d us" % [
			_plots.size(), late(), pool.live_nodes(), stats, pool.worst_usec])


# --- Main thread: one thing at a time ------------------------------------------------------------

## Chunks whose thread has finished.
func _collect() -> void:
	for plot: Plot in _cooking.duplicate():
		if whole or WorkerThreadPool.is_task_completed(plot.task):
			WorkerThreadPool.wait_for_task_completion(plot.task)
			_cooking.erase(plot)


## Places the next missing block. False if nothing is missing.
func _place_one(eye: Vector2) -> bool:
	for index: Vector2i in _plots:
		var plot: Plot = _plots[index]
		if plot in _cooking:
			continue
		if not plot.laid:
			if not whole:
				stats.gap = minf(stats.gap, _gap(eye, plot, 0, SIDE))
			_show(plot)
			return true
		if plot.far.size() > 0 and plot.distant == null:
			plot.distant = _node(plot, plot.far, _far_skin, 0, SIDE)
			return true
		var gap := _gap(eye, plot, 0, SIDE)
		if _split(plot, gap):
			return true
		if gap < BUSH.y or plot.near.count(null) < plot.near.size():
			for block in BLOCKS * BLOCKS:
				var away := _gap(eye, plot, block, BLOCK)
				if plot.near[block] == null and away < BUSH.x and plot.bushes[block].size() > 0:
					plot.near[block] = _node(plot, plot.bushes[block], _low_skin, block, BLOCK)
					return true
				if plot.near[block] != null and away > BUSH.y:
					plot.near[block].queue_free()
					plot.near[block] = null
	return false


## The silhouettes of a new chunk, in one piece, and its plants for the trees around the eye.
func _show(plot: Plot) -> void:
	plot.laid = true
	plot.fine.resize(BLOCKS * BLOCKS)
	plot.near.resize(BLOCKS * BLOCKS)
	pool.buckets.merge(plot.squares, true)
	pool.wake()
	stats.plants += plot.plants.size() / PLANT
	plot.plants = PackedFloat32Array()
	plot.heights = PackedFloat32Array()
	var all := PackedFloat32Array()
	for block: PackedFloat32Array in plot.trees:
		all.append_array(block)
	if not all.is_empty():
		plot.whole = _node(plot, all, _tree_skin, 0, SIDE)


## Close, the trees go by blocks, which the camera sorts out better; the change is made in one frame.
func _split(plot: Plot, gap: float) -> bool:
	if plot.whole == null:
		return false
	if plot.whole.visible and gap < SPLIT.x:
		for block in BLOCKS * BLOCKS:
			if plot.fine[block] == null and plot.trees[block].size() > 0:
				plot.fine[block] = _node(plot, plot.trees[block], _tree_skin, block, BLOCK)
				plot.fine[block].visible = false
				return true
		plot.whole.visible = false
		for node: Variant in plot.fine:
			if node != null:
				node.visible = true
	elif not plot.whole.visible and gap > SPLIT.y:
		plot.whole.visible = true
		for block in BLOCKS * BLOCKS:
			if plot.fine[block] != null:
				plot.fine[block].queue_free()
				plot.fine[block] = null
	return false


func _node(plot: Plot, buffer: PackedFloat32Array, skin: ShaderMaterial, block: int, side: float) -> MultiMeshInstance3D:
	var from := Vector2(block % BLOCKS, block / BLOCKS) * side
	var box := AABB(Vector3(from.x, plot.low - 2.0, from.y), Vector3(side, plot.high - plot.low + 40.0, side))
	var node := Stock.cards_node(buffer, skin, box.grow(8.0))
	var at := Vector2(plot.index - _anchor * 2) * SIDE
	node.position = Vector3(at.x, 0.0, at.y)
	add_child(node)
	return node


## From the eye to the edge of a block, seen from above.
func _gap(eye: Vector2, plot: Plot, block: int, side: float) -> float:
	var low := Vector2(plot.index - _anchor * 2) * SIDE + Vector2(block % BLOCKS, block / BLOCKS) * side
	return eye.distance_to(eye.clamp(low, low + Vector2.ONE * side))


## Foot of a real tree on the fine ground, sunk like its silhouette. x, z in the frame of the pool.
func _stand(x: float, z: float, sown: float, row: int, size: float) -> float:
	var at := Vector2(x + pool.position.x, z + pool.position.z)
	var cell: Vector2i = Vector2i((at / 192.0).floor()) + _ground.anchor * 8
	if not _ground.chunks[0].has(cell):
		return sown
	var here: float = _ground.height(at.x, at.y)
	# Across the whole foot, roots included.
	var lean := Vector2(_ground.height(at.x + 0.7, at.y) - _ground.height(at.x - 0.7, at.y),
			_ground.height(at.x, at.y + 0.7) - _ground.height(at.x, at.y - 0.7)) / 1.4
	var foot := here - _sink(row, size, lean.length())
	if _shrub[row] == 0:
		pool.lean = lean.limit_length(2.0)
	stats.stood += 1
	stats.apart += int(absf(foot - sown) > 0.25)
	return foot


## How deep a foot goes: on a slope, the lower side of the stem must still be in the ground. For a trunk,
## `bark.gdshader` counts the same depth from `foot_sink` and lays the foot back on the ground.
func _sink(row: int, size: float, lean: float) -> float:
	var wide: float = _foot[row] * 0.4 if _shrub[row] == 1 else _trunk[row] * SINK
	return 0.04 + minf(minf(lean, 1.2) * wide * size, _tall[row] * size * 0.2)


# --- Worker thread: reads the tables, writes only in its own chunk -------------------------------

func _prepare(plot: Plot) -> void:
	var began := Time.get_ticks_usec()
	var plants := plot.plants
	var count := plants.size() / PLANT
	var squares: Array[PackedFloat32Array] = []
	squares.resize(SQUARES * SQUARES)
	var trees: Array[PackedFloat32Array] = []
	var bushes: Array[PackedFloat32Array] = []
	trees.resize(BLOCKS * BLOCKS)
	bushes.resize(BLOCKS * BLOCKS)
	var canopy := _canopy(plants, false)
	var thicket := _canopy(plants, true)
	var clumps := _clumps(plants)
	var crowds: PackedInt32Array = clumps.count
	var far := PackedFloat32Array()
	var card := PackedFloat32Array()
	card.resize(Stock.CARD)
	plot.low = INF
	plot.high = -INF
	for i in count:
		var at := i * PLANT
		var row := _row_of[int(plants[at + 5])]
		var size := plants[at + 4]
		var x := plants[at]
		var z := plants[at + 2]
		var y := plants[at + 1] - _sink(row, size, _lean(plot.heights, x, z))
		plot.low = minf(plot.low, y)
		plot.high = maxf(plot.high, y)
		var spot := clampi(int(z / SHADE), 0, SHADES - 1) * SHADES + clampi(int(x / SHADE), 0, SHADES - 1)
		var crowd := canopy[spot]
		var yaw := plants[at + 3]
		var square := Vector2i(clampi(int(x / 32.0), 0, SQUARES - 1), clampi(int(z / 32.0), 0, SQUARES - 1))
		squares[square.y * SQUARES + square.x].append_array(PackedFloat32Array([
			x - square.x * 32.0, y, z - square.y * 32.0, yaw, size, row, crowd, _trunk[row] * size]))
		var block := mini(int(z / BLOCK), BLOCKS - 1) * BLOCKS + mini(int(x / BLOCK), BLOCKS - 1)
		var origin := Vector3(x, y, z)
		if _shrub[row] == 0:
			stock.write_card(card, 0, origin, row, size, yaw, crowd, 1e5)
			trees[block].append_array(card)
			continue
		var draw := fposmod(yaw * 7.13, 1.0)
		var limit := SHRUB_LIMIT * (0.85 + 0.3 * draw)
		var shade := maxf(crowd, 0.7 * thicket[spot])
		var many: bool = _brush[row] == 1 and crowds[_clump_cell(x, z)] > 1
		var lone: bool = not many and crowd < 0.3 and _tall[row] * size > LONE
		if many or lone:
			limit = lerpf(stock.clump_band.x + 15.0, stock.clump_band.y + 15.0, draw)
		stock.write_card(card, 0, origin, row, size, yaw, shade, limit)
		bushes[block].append_array(card)
		if lone:
			stock.write_card(card, 0, origin, row, size, yaw, shade, 1e5)
			far.append_array(card)
	for cell in CLUMPS * CLUMPS:
		var n := crowds[cell]
		if n < 2:
			continue
		var origin := Vector3(clumps.x[cell], clumps.y[cell], clumps.z[cell]) / n
		var spot := clampi(int(origin.z / SHADE), 0, SHADES - 1) * SHADES + clampi(int(origin.x / SHADE), 0, SHADES - 1)
		var yaw := fposmod(origin.x * 2.3 + origin.z * 3.1, TAU)
		var choices: Array = _clump_of[clumps.main[cell]]
		var size := clampf(0.60 + 0.10 * n, 0.75, 1.15)
		stock.write_card(card, 0, origin, choices[n % choices.size()], size, yaw, 0.7 * thicket[spot], 1e5)
		far.append_array(card)
	if count == 0:
		plot.low = 0.0
		plot.high = 0.0
	var first := plot.index * SQUARES
	for n in squares.size():
		if not squares[n].is_empty():
			plot.squares[first + Vector2i(n % SQUARES, n / SQUARES)] = squares[n]
	plot.trees = trees
	plot.bushes = bushes
	plot.far = far
	stats.thread = maxi(stats.thread, (Time.get_ticks_usec() - began) / 1000)


## Slope of the ground sown on, as a rise per metre.
static func _lean(heights: PackedFloat32Array, x: float, z: float) -> float:
	if heights.is_empty():
		return 0.0
	var at := clampi(int(z / PITCH), 0, POINTS - 2) * POINTS + clampi(int(x / PITCH), 0, POINTS - 2)
	return Vector2(heights[at + 1] - heights[at], heights[at + POINTS] - heights[at]).length() / PITCH


## How closed the wood is around each square of 4 m, 0 to 1: under the trees, or among the shrubs.
func _canopy(plants: PackedFloat32Array, low: bool) -> PackedFloat32Array:
	var cover := PackedFloat32Array()
	cover.resize(SHADES * SHADES)
	for at in range(0, plants.size(), PLANT):
		var row := _row_of[int(plants[at + 5])]
		if (_shrub[row] == 1) != low:
			continue
		var cx := plants[at] / SHADE
		var cz := plants[at + 2] / SHADE
		if low:
			var wide := _foot[row] * plants[at + 4]
			cover[clampi(int(cz), 0, SHADES - 1) * SHADES + clampi(int(cx), 0, SHADES - 1)] += PI * wide * wide / (SHADE * SHADE)
			continue
		var r := _reach[row] * plants[at + 4]
		var reach := ceili(r / SHADE)
		for z in range(maxi(int(cz) - reach, 0), mini(int(cz) + reach + 1, SHADES)):
			for x in range(maxi(int(cx) - reach, 0), mini(int(cx) + reach + 1, SHADES)):
				var away := Vector2(cx - x - 0.5, cz - z - 0.5).length() * SHADE
				cover[z * SHADES + x] += clampf((r + 2.0 - away) / SHADE, 0.0, 1.0) * 0.45
	for i in cover.size():
		cover[i] = minf(cover[i], 1.0)
	# Mean over five squares each way. At the border of the chunk, the last square stands for the next.
	for turn in 2:
		var out := PackedFloat32Array()
		out.resize(cover.size())
		var along := 1 if turn == 0 else SHADES
		var across := SHADES if turn == 0 else 1
		for j in SHADES:
			for i in SHADES:
				var sum := 0.0
				for k in range(i - 2, i + 3):
					sum += cover[clampi(k, 0, SHADES - 1) * along + j * across]
				out[i * along + j * across] = sum * 0.2
		cover = out
	for i in cover.size():
		cover[i] = smoothstep(0.15, 0.8, cover[i])
	return cover


static func _clump_cell(x: float, z: float) -> int:
	var side := SIDE / CLUMPS
	return clampi(int(z / side), 0, CLUMPS - 1) * CLUMPS + clampi(int(x / side), 0, CLUMPS - 1)


## Shrubs of the thickets by squares of 4.6 m: how many, sum of their places, main species.
func _clumps(plants: PackedFloat32Array) -> Dictionary:
	var many := PackedInt32Array()
	var main := PackedInt32Array()
	var sums: Array[PackedFloat32Array] = [PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array()]
	many.resize(CLUMPS * CLUMPS)
	main.resize(CLUMPS * CLUMPS)
	for sum in 3:
		sums[sum].resize(CLUMPS * CLUMPS)
	for at in range(0, plants.size(), PLANT):
		var kind := int(plants[at + 5])
		var row := _row_of[kind]
		if _brush[row] == 0:
			continue
		var cell := _clump_cell(plants[at], plants[at + 2])
		# The tall species lead: the low ones hide at their feet.
		if many[cell] == 0 or _dwarf[row] == 0:
			main[cell] = kind >> 4
		many[cell] += 1
		sums[0][cell] += plants[at]
		sums[1][cell] += plants[at + 1] - 0.05
		sums[2][cell] += plants[at + 2]
	return {"count": many, "main": main, "x": sums[0], "y": sums[1], "z": sums[2]}
