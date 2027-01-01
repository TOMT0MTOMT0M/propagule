extends Node3D
## The low storey of the woods of the open world (spec 027): ferns, young trees, fallen trunks,
## stumps,
## root plates and branches, under the trees that `open_woods.gd` holds. See
## docs/monde/arbres/sous-bois.md. `--no-understory` leaves the woods without it, to compare;
## `--clear-view=off` leaves the leaves whole between the eye and the player, `--clear-view=0.6` sets how
## much of them goes.
##
## The world is cut in blocks of 48 m. A block near the eye goes through four steps:
##   1. its trees and its fine ground are there, with those around it: only then, so that the
## order in
##      which the chunks came never shows;
##   2. the main thread reads the kinds of soil, a few points per frame: `soil.gd` looks into
## tables that
##      the ground rewrites, it is not safe elsewhere;
##   3. a worker thread sows: everything comes from the plants, the heights, the soils and draws
## tied to
##      a cell of the world (`understory_sow.gd`);
##   4. the main thread builds its nodes, one block per frame, and frees them out of reach.
## What is only drawn close goes by small squares (`_cut`): the card is not sent a whole block of
## ferns for the few it shows. A square out of its band is hidden (`_sift`): the shaders would fold all
## its plants to nothing.
## Places are written from the corner of the block: a recentre moves nodes, never a plant.
## Layers, by how far they are seen.
enum { TIMBER, SAPLINGS, PLANTS }

const Forms := preload("understory_forms.gd")
const Sower := preload("understory_sow.gd")
const Skins := preload("forest_skins.gd")
const Species := preload("species.gd")
const Soil := preload("res://world/soil.gd")
const Obstacles := preload("res://landscape/obstacles.gd")
const STEP := Sower.STEP
const SIDE := Sower.SIDE
const BLOCKS := Sower.BLOCKS
const FINE := Sower.FINE
const AROUND := Sower.AROUND
const SOIL := Sower.SOIL
const SOILS := Sower.SOILS
## Squares of plants (`tree_pool.gd`), and how many plots of `open_woods.gd` hold them.
const SQUARE := 32.0
const SQUARES := 24
## Reach of each layer: fading starts at x, nothing is left at y (m). Blocks come at y + `EARLY`,
## go at
## y + `LATE`.
const REACH: Array[Vector2] = [Vector2(98, 120), Vector2(58, 74), Vector2(34, 46)]
const EARLY := 6.0
const LATE := 14.0
## Where the simple mesh takes over from the full one, and where shadows stop.
const CLOSE := Vector2(13.0, 17.0)
const SHADE := 52.0
## Side of the squares a block is cut in (m), whole parts of 48 m: the full meshes, seen to 17 m, then
## the simple ferns and the twigs, seen to 46 m. The rest is not cut.
const CUT_FULL := 16.0
const CUT_PLANTS := 24.0
## A square is hidden once it is this much out of its band, and looked at again each time the eye has
## moved as much: nothing that would be drawn is ever hidden.
const SLACK := 0.5
## Floats of one plant in a buffer.
const ROW := 16
## Largest stretch of a plant (`PLACE` of forest_skins.gd), and room for the wind (m).
const BUILD := Vector3(1.12, 1.14, 1.12)
const WIND := 0.4
## Green of each fern: yellow-green in the light, deep in the shade.
const FERN_GREEN := {
	&"fern_young": Vector3(1.34, 1.12, 0.50),
	&"fern_c": Vector3(1.20, 1.04, 0.58),
	&"fern_b": Vector3(1.04, 0.97, 0.66),
	&"fern_a": Vector3(0.92, 0.90, 0.62),
	&"fern_deep": Vector3(0.68, 0.76, 0.56),
	&"fern_old": Vector3(0.74, 0.76, 0.50),
	&"colony": Vector3(1.04, 0.97, 0.66),
}
## Room taken by the big shapes: half length and radius (m).
const ROOM := {
	&"trunk_a": Vector2(4.5, 0.24),
	&"trunk_b": Vector2(2.6, 0.31),
	&"trunk_c": Vector2(3.5, 0.14),
	&"plate": Vector2(4.25, 0.25),
	&"stump_a": Vector2(0.0, 0.35),
	&"stump_b": Vector2(0.0, 0.30),
}
## A lying trunk stops a body by ovals, one per stretch of about this length (m), each going over
## its neighbours: with less, a body that slides along it catches in the notch between two ovals.
const PART := 0.7
## Where the foot of a stump is measured (m).
const ANKLE := Vector2(0.15, 0.5)
## Share of its top where one can stand: a lying trunk as on the shore. The splinters of a stump and
## the edge of a root plate hold nobody.
const BACK := 0.35
## A sown block is forgotten beyond this gap.
const FORGET := 170.0
## Reading of the soils, and building of nodes, per frame (µs).
const BUDGET := 500

## The leaves that thin out in front of the player (`clear_view`, `clear_keep` of this shader).
const LEAVES := "res://landscape/shaders/foliage.gdshader"
## How much of a leaf goes there: a trace of it stays, the body is seen through the wood.
const CLEAR_MOST := 0.85
## What must stay in sight, in standing heights: added to the half width of the trunk (the top of the
## legs), and lowered under the spine.
const CLEAR_LEGS := 0.3
const CLEAR_SAG := 0.15
## How fast the two ends follow the pose of the body (per second): a nod of the head moves nothing.
const CLEAR_EASE := 5.0

## Soils that bear nothing.
const BARREN_KINDS: Array[int] = [
	Soil.NONE,
	Soil.DRY_SAND,
	Soil.WET_SAND,
	Soil.MUD,
	Soil.PEBBLES,
	Soil.GRAVEL,
	Soil.ROCK,
	Soil.CRACKED_EARTH,
	Soil.ASH,
	Soil.SNOW,
	Soil.ICE,
	Soil.WRACK,
]


class Form:
	var layer := TIMBER
	var meshes: Array[Mesh] = []
	## Dead wood: bark, moss, wear. Leaves: a colour that darkens and tints.
	var wooden := true
	## Holds the foot and every mesh.
	var room := AABB()


## One shape at one rank, in one square.
class Lot:
	var form: Form
	var rank := 0
	var buffer := PackedFloat32Array()
	var box := AABB()
	var node: MultiMeshInstance3D


## What a block draws between two distances, in one of its squares: built, hidden and freed together.
class Square:
	var block := Vector2i.ZERO
	var band := Vector2.ZERO
	var timber := false
	## The square, and the feet it holds, from the corner of the block.
	var area := Rect2()
	var feet := Rect2()
	var lots: Array[Lot] = []
	var node: Node3D


var forms := {}  # name -> Form
## Blocks sown, longest reading of soils and longest placement (µs), longest sowing (ms).
var stats := {"blocks": 0, "read": 0, "place": 0, "thread": 0}
var counted := PackedInt32Array()
var prints := {}  # block -> fingerprint of what was sown

var _woods: Node3D
var _ground: Node3D
var _seed := 1
var _anchor := Vector2i.ZERO
var _blocks := {}
var _squares := {}  # block -> its Array[Square], cut by the worker, those seen furthest first
var _built: Array[Square] = []
var _cooking: Array[Sower.Block] = []
var _eye := Vector2.INF
var _sower := Sower.new()
## Nothing was missing within reach at the last full look, from `_slept`: `follow` waits for a move.
var _asleep := false
var _slept := Vector2.INF
## Where the eye was when the squares were last sifted; INF: at the next frame.
var _sifted := Vector2.INF
## `clear_view`: its strength, 0 when off; the body it was told (instance id), its radius (m), and its
## rump and head from the root of its pose.
var _clear := CLEAR_MOST
var _clear_of := 0
var _clear_girth := 0.0
var _clear_rump := Vector3.ZERO
var _clear_head := Vector3.ZERO


func setup(woods: Node3D, ground: Node3D, world_seed: int) -> void:
	_woods = woods
	_ground = ground
	_seed = world_seed
	counted.resize(Sower.KINDS)
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--clear-view="):
			var wanted := argument.get_slice("=", 1)
			_clear = 0.0 if wanted == "off" else clampf(float(wanted), 0.0, 1.0)


## Once, after the species.
func grow() -> void:
	_sower.sizes = ROOM
	_sower.world_seed = _seed
	_sower.read_rows(_woods.stock)
	await grow_shapes()
	for title: StringName in ROOM:
		_sower.outlines[title] = _outline(forms[title].meshes[0], ROOM[title].x > 0.0)


## What a body meets of a big shape, on the mesh that is drawn: a row of ovals along a trunk, one
## for a stump, one for a root plate. Fine wood (broken limbs, roots) and fungi stop nobody.
static func _outline(mesh: Mesh, lying: bool) -> Array[Sower.Lump]:
	var arrays := mesh.surface_get_arrays(0)
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var matters: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	var wood := PackedVector3Array()
	var earth := AABB()
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i in vertices.size():
		if colors[i].b > 0.1 or matters[i].x > 1.5:
			continue
		if matters[i].x < 0.5:
			wood.append(vertices[i])
		elif earth.has_volume():
			earth = earth.expand(vertices[i])
		else:
			earth = AABB(vertices[i], Vector3.ONE * 0.01)
	var out: Array[Sower.Lump] = _back_of(wood) if lying else _foot_of(wood)
	if earth.has_volume():
		var plate := Sower.Lump.new()
		plate.at = Vector2(earth.get_center().x, earth.get_center().z)
		plate.half = Vector2(earth.size.x, earth.size.z) * 0.5
		plate.top = earth.end.y
		out.append(plate)
	return out


static func _back_of(wood: PackedVector3Array) -> Array[Sower.Lump]:
	var from := INF
	var to := -INF
	for p in wood:
		from = minf(from, p.x)
		to = maxf(to, p.x)
	var count := maxi(roundi((to - from) / PART), 1)
	var long := (to - from) / count
	# Per part: least z, largest z, top.
	var sides: Array[Vector3] = []
	sides.resize(count)
	sides.fill(Vector3(INF, -INF, -INF))
	for p in wood:
		var k := clampi(int((p.x - from) / long), 0, count - 1)
		sides[k] = Vector3(minf(sides[k].x, p.z), maxf(sides[k].y, p.z), maxf(sides[k].z, p.y))
	var out: Array[Sower.Lump] = []
	for k in count:
		# Over its neighbours, never beyond the ends of the wood.
		var low := from + maxi(k - 1, 0) * long
		var high := from + mini(k + 2, count) * long
		# As wide as all it covers: a trunk that winds makes no notch either.
		var left := INF
		var right := -INF
		for near in range(maxi(k - 1, 0), mini(k + 2, count)):
			left = minf(left, sides[near].x)
			right = maxf(right, sides[near].y)
		var part := Sower.Lump.new()
		part.at = Vector2(low + high, left + right) * 0.5
		part.half = Vector2(high - low, right - left) * 0.5
		part.top = sides[k].z
		part.flat = BACK
		out.append(part)
	return out


static func _foot_of(wood: PackedVector3Array) -> Array[Sower.Lump]:
	var ring := PackedVector2Array()
	# The torn rim: its mean height, not that of its longest splinter.
	var rim := PackedFloat32Array()
	rim.resize(16)
	for p in wood:
		if p.y > ANKLE.x and p.y < ANKLE.y:
			ring.append(Vector2(p.x, p.z))
		var k := posmod(floori(atan2(p.z, p.x) / TAU * rim.size()), rim.size())
		rim[k] = maxf(rim[k], p.y)
	var oval := Obstacles.oval_around(ring)
	var foot := Sower.Lump.new()
	foot.at = oval[0]
	foot.half = oval[1]
	foot.turn = oval[2]
	for high in rim:
		foot.top += high / rim.size()
	return [foot]


## Shapes on the worker threads, then materials.
func grow_shapes() -> void:
	var work: Array[Array] = [
		[&"fern_a", PLANTS, Forms.fern.bind(Forms.SHIELD, 15, 0.98), 501],
		[&"fern_b", PLANTS, Forms.fern.bind(Forms.SHIELD, 12, 0.80, 2, 1), 502],
		[&"fern_c", PLANTS, Forms.fern.bind(Forms.LADY, 13, 0.72, 1, 1), 503],
		[&"fern_deep", PLANTS, Forms.fern.bind(Forms.SHIELD, 14, 0.92, 2, 0, 0.08), 506],
		[&"fern_old", PLANTS, Forms.fern.bind(Forms.SHIELD, 19, 1.22, 5, 0, 0.18), 507],
		[&"fern_young", PLANTS, Forms.fern.bind(Forms.LADY, 6, 0.42, 0, 3), 508],
		[&"colony", PLANTS, Forms.colony.bind(15, 0.55), 504],
		[&"litter", PLANTS, Forms.litter.bind(9, 0.75), 505],
		[&"trunk_a", TIMBER, Forms.trunk.bind(9.0, 0.24, 9, 4), 511],
		[&"trunk_b", TIMBER, Forms.trunk.bind(5.2, 0.31, 4, 8), 512],
		[&"trunk_c", TIMBER, Forms.trunk.bind(7.0, 0.14, 14, 0), 513],
		[&"stump_a", TIMBER, Forms.stump.bind(0.62, 0.27, 3), 521],
		[&"stump_b", TIMBER, Forms.stump.bind(1.25, 0.23, 6), 522],
		[&"plate", TIMBER, Forms.uprooted.bind(8.5, 0.25), 531],
		[&"branch_a", SAPLINGS, Forms.branch.bind(2.1, 0.032, 7), 541],
		[&"branch_b", SAPLINGS, Forms.branch.bind(1.4, 0.022, 6), 542],
		[&"branch_c", SAPLINGS, Forms.branch.bind(2.9, 0.045, 9), 543],
	]
	for id: String in Forms.SAPLINGS:
		for size in 2:
			var make := func(made: int, rank: int) -> ArrayMesh:
				return Forms.sapling(id, size, rank, made)
			work.append([StringName("%s_%d" % [id, size]), SAPLINGS, make, 551 + size])
	var ranks := func(entry: Array) -> int:
		var title: StringName = entry[0]
		var layer: int = entry[1]
		var leafy := layer == PLANTS and title != &"litter"
		return 2 if leafy or Forms.SAPLINGS.has(_kind(title)) else 1
	var done: Array = []
	done.resize(work.size())
	var shape := func(n: int) -> void:
		var entry: Array = work[n]
		var number: int = entry[3]
		var made := number + 1009 * _seed
		var out: Array[Mesh] = []
		var count: int = ranks.call(entry)
		for rank in count:
			out.append(entry[2].call(made, rank) if count == 2 else entry[2].call(made))
		done[n] = out
	var group := WorkerThreadPool.add_group_task(shape, work.size())
	while not WorkerThreadPool.is_group_task_completed(group):
		await get_tree().process_frame
	WorkerThreadPool.wait_for_group_task_completion(group)
	for n in work.size():
		var form := Form.new()
		form.layer = work[n][1]
		form.meshes = done[n]
		form.wooden = form.meshes.size() == 1
		for mesh in form.meshes:
			form.room = form.room.merge(mesh.get_aabb())
		forms[work[n][0]] = form
	_dress()


static func _kind(title: StringName) -> String:
	return String(title).rsplit("_", true, 1)[0]


## Materials: those of the trees, with the bands of each layer.
func _dress() -> void:
	var skins := {}
	var fern := ShaderMaterial.new()
	fern.shader = load(LEAVES)
	var model: ShaderMaterial = Species.skins("beech")[1]
	for title: String in ["plants", "plant_detail", "reach"]:
		fern.set_shader_parameter(title, model.get_shader_parameter(title))
	fern.set_shader_parameter("layer", 6.0 + Species.NEW_LEAVES.find("fern"))
	fern.set_shader_parameter("variation", 0.6)
	fern.set_shader_parameter("translucency", 1.0)
	fern.set_shader_parameter("sway", 1.4)
	fern.set_shader_parameter("tone_span", Vector2(0.88, 1.12))
	fern.set_shader_parameter("mip_gain", 0.12)
	fern.set_shader_parameter("edge_fade", Vector2(0.01, 0.06))
	var greens := {}
	for title: StringName in FERN_GREEN:
		greens[title] = fern.duplicate()
		greens[title].set_shader_parameter("tint", FERN_GREEN[title])
	var young: ShaderMaterial = Species.skins("spruce")[1].duplicate()
	young.set_shader_parameter("tint", young.get_shader_parameter("tint") * 1.3)
	var dead := ShaderMaterial.new()
	dead.shader = load("res://landscape/trees/deadwood.gdshader")
	var bark: ShaderMaterial = Species.skins("beech")[0]
	for title: String in ["bark_color", "bark_normal"]:
		dead.set_shader_parameter(title, bark.get_shader_parameter(title))
	dead.set_shader_parameter("layer_dead", float(Species.BARKS.find("dead")))
	for title: StringName in forms:
		var form: Form = forms[title]
		var kind := _kind(title)
		var list: Array = [dead] if form.wooden else [greens.get(title)]
		if Forms.SAPLINGS.has(kind):
			list = Species.skins(kind)
			if kind == "spruce":
				# Young needles are paler than those of the old trees above.
				list = [list[0], young]
		for rank in form.meshes.size():
			for surface in list.size():
				var key := [list[surface], form.layer, rank, form.meshes.size()]
				if not skins.has(key):
					skins[key] = _band(list[surface], form, rank)
				form.meshes[rank].surface_set_material(surface, skins[key])


func _band(source: ShaderMaterial, form: Form, rank: int) -> ShaderMaterial:
	var skin := Skins.faded(source)
	var two := form.meshes.size() == 2
	skin.set_shader_parameter("forest_in", CLOSE if rank == 1 else Vector2(-2.0, -1.0))
	skin.set_shader_parameter("forest_out", CLOSE if two and rank == 0 else REACH[form.layer])
	if source.shader.resource_path == LEAVES:
		skin.set_shader_parameter("clear_view", 1.0)
	_ground.bind(skin)
	return skin


# --- Every frame ---------------------------------------------------------------------------------


## `eye` in the frame of Godot, seen from above. `whole`: finish at once, while loading.
func follow(eye: Vector2, whole: bool) -> void:
	_eye = eye
	# Blocks come and go with margins of `EARLY` and `LATE`, far wider than this.
	if _asleep and not whole and _slept.distance_to(eye) < SLACK:
		return
	_slept = eye
	for block: Sower.Block in _cooking.duplicate():
		if WorkerThreadPool.is_task_completed(block.task):
			_finish(block)
	var missing := _look(whole)
	var built := _place_one(whole)
	while built and whole:
		built = _place_one(whole)
	_asleep = not (missing or built) and _cooking.is_empty()


## Everything within reach that can be sown is sown and shown.
func is_settled() -> bool:
	if not _cooking.is_empty():
		return false
	for index: Vector2i in _blocks:
		if not _blocks[index].ready and _gap(index) < REACH[TIMBER].y and _known(index):
			return false
	return _eye.is_finite()


## Leaves thin out between the eye and this body (`creature.gd`), `null`: nowhere. After the body has moved
## and the origin too, before the picture. The eye itself is the camera that draws.
func clear_view(body: Node3D, delta: float) -> void:
	if _clear <= 0.0:
		return
	if body == null or not body.visible or body.rig.pose.is_empty():
		_clear_of = 0
		RenderingServer.global_shader_parameter_set(&"clear_head", Vector4.ZERO)
		return
	var fresh := _clear_of != body.get_instance_id()
	if fresh:
		_clear_of = body.get_instance_id()
		_clear_girth = CLEAR_LEGS * body.plan.hip_height
		var trunk := 0.0
		for i: int in body.plan.trunk:
			trunk = maxf(trunk, maxf(body.plan.bones[i].radius_head, body.plan.bones[i].radius_tail))
		_clear_girth += trunk
	var pose: Array[Transform3D] = body.rig.pose
	var at: Vector2 = body.motor.position
	# From the root of the pose: a body that runs, falls or is moved elsewhere leaves nothing behind.
	var root := Vector3(at.x, pose[0].origin.y, at.y)
	var front: int = body.plan.head
	var length: float = body.plan.bones[front].length()
	var rump: Vector3 = pose[body.plan.trunk[0]].origin - root
	var head := pose[front].origin + pose[front].basis.y * length - root
	var share := 1.0 if fresh else 1.0 - exp(-CLEAR_EASE * delta)
	_clear_rump = _clear_rump.lerp(rump, share)
	_clear_head = _clear_head.lerp(head, share)
	root.y -= CLEAR_SAG * body.plan.hip_height
	var low := root + _clear_rump
	var high := root + _clear_head
	RenderingServer.global_shader_parameter_set(
		&"clear_rump", Vector4(low.x, low.y, low.z, _clear_girth)
	)
	RenderingServer.global_shader_parameter_set(
		&"clear_head", Vector4(high.x, high.y, high.z, _clear)
	)


func recentre(by: Vector2i) -> void:
	_anchor += by
	_asleep = false
	var shift := Vector3(by.x, 0.0, by.y) * STEP
	_eye -= Vector2(by) * STEP
	_sifted = Vector2.INF
	for square in _built:
		square.node.position -= shift


## What a body meets of the fallen trunks, stumps and root plates within `radius` of a point of the
## frame of Godot: `Sower.Lump` -> its place there. A lump stays the same while its block is held.
func obstacles(at: Vector2, radius: float) -> Dictionary:
	var out := {}
	# A trunk goes over the border of the block that holds its middle.
	var room := Vector2.ONE * (radius + 8.0)
	var low := Vector2i(((at - room) / SIDE).floor()) + _anchor * BLOCKS
	var high := Vector2i(((at + room) / SIDE).floor()) + _anchor * BLOCKS
	for z in range(low.y, high.y + 1):
		for x in range(low.x, high.x + 1):
			var block: Sower.Block = _blocks.get(Vector2i(x, z))
			# Until it is ready, its worker writes in it.
			if not is_instance_valid(block) or not block.ready:
				continue
			var from := at - _corner(block.index)
			for lump in block.lumps:
				if lump.at.distance_squared_to(from) < radius * radius:
					out[lump] = at - from + lump.at
	return out


func _exit_tree() -> void:
	RenderingServer.frame_pre_draw.disconnect(_sift)
	clear_view(null, 0.0)
	for block in _cooking:
		WorkerThreadPool.wait_for_task_completion(block.task)
	var area: float = maxf(stats.blocks, 1.0) * SIDE * SIDE / 1.0e4
	var rates := PackedStringArray()
	for n in counted.size():
		rates.append("%.1f" % (counted[n] / area))
	print(
		(
			"UNDERSTORY: %s, per ha (trunks, stumps, plates, branches, ferns, young, colonies) %s"
			% [stats, rates]
		)
	)
	if "--understory-prints" in OS.get_cmdline_user_args():
		for index: Vector2i in prints:
			print("UNDERSTORY PRINT: %d,%d %d" % [index.x, index.y, prints[index]])


func _corner(index: Vector2i) -> Vector2:
	return Vector2(index - _anchor * BLOCKS) * SIDE


func _gap(index: Vector2i) -> float:
	var low := _corner(index)
	return _eye.distance_to(_eye.clamp(low, low + Vector2.ONE * SIDE))


## The same to a rectangle of a block.
func _away(corner: Vector2, area: Rect2) -> float:
	var from := _eye - corner
	return from.distance_to(from.clamp(area.position, area.end))


func _enter_tree() -> void:
	RenderingServer.frame_pre_draw.connect(_sift)


## Shows the squares that have something to draw, hides the others: just before
## the picture, whether `follow` was called or not: the shaders read the eye of this frame.
func _sift() -> void:
	var eye := Vector2(_woods._eye.x, _woods._eye.z)
	if _built.is_empty() or _sifted.distance_to(eye) < SLACK:
		return
	_sifted = eye
	for square in _built:
		var from := eye - _corner(square.block)
		var feet := square.feet
		var close := from.distance_to(from.clamp(feet.position, feet.end))
		var most := ((from - feet.get_center()).abs() + feet.size * 0.5).length()
		var on := close < square.band.y + SLACK and most > square.band.x - SLACK
		if square.node.visible != on:
			square.node.visible = on


# --- Main thread ---------------------------------------------------------------------------------


## Which blocks are wanted; reads the soils of the nearest one that waits for them. True if one within
## reach is not sown yet, even for want of its ground or of its trees.
func _look(whole: bool) -> bool:
	var began := Time.get_ticks_usec()
	for index: Vector2i in _blocks.keys():
		if _gap(index) > FORGET and not _blocks[index] in _cooking:
			_free(index)
			_blocks.erase(index)
	var reach := REACH[TIMBER].y + EARLY
	var mid := Vector2i((_eye / SIDE).floor()) + _anchor * BLOCKS
	var near: Array[Vector2i] = []
	var far := ceili(reach / SIDE)
	for z in range(-far, far + 1):
		for x in range(-far, far + 1):
			var index := mid + Vector2i(x, z)
			var block: Sower.Block = _blocks.get(index)
			if (block == null or block.task < 0 and not block.ready) and _gap(index) < reach:
				near.append(index)
	near.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return _gap(a) < _gap(b))
	for index in near:
		if not _known(index):
			continue
		if not _blocks.has(index):
			_blocks[index] = Sower.Block.new()
			_blocks[index].index = index
			_gather(_blocks[index])
		var block: Sower.Block = _blocks[index]
		if block.ready:
			continue
		while block.soils.size() < SOILS * SOILS:
			var n := block.soils.size()
			var shares: PackedFloat32Array = _ground.soil.weights_at(
				_corner(index) + Vector2(n % SOILS, n / SOILS) * SOIL
			)
			var bad := 0.0
			for kind in BARREN_KINDS:
				bad += shares[kind]
			# Grass follows the eye and pushes the moss: neither may weigh here, or the place of the
			# player would change what grows.
			var rest := 1.0 - shares[Soil.GRASS] - shares[Soil.MOSS]
			block.soils.append(bad / maxf(rest, 1e-4))
			if not whole and Time.get_ticks_usec() - began > BUDGET:
				stats.read = maxi(stats.read, Time.get_ticks_usec() - began)
				return true
		_cooking.append(block)
		var cut: Array[Square] = []
		_squares[index] = cut
		block.task = WorkerThreadPool.add_task(_cook.bind(block, cut), false, "understory block")
		if not whole:
			return true
	return not near.is_empty()


## Its trees, those around it and its fine ground are all there.
func _known(index: Vector2i) -> bool:
	var low := Vector2(index) * SIDE - Vector2.ONE * AROUND
	var high := low + Vector2.ONE * (SIDE + 2.0 * AROUND)
	var side := SQUARE * SQUARES
	for z in range(floori(low.y / side), floori(high.y / side) + 1):
		for x in range(floori(low.x / side), floori(high.x / side) + 1):
			var plot: Variant = _woods.plot(Vector2i(x, z))
			if plot == null or not plot.laid:
				return false
	for cell in _chunks(index):
		var chunk: Dictionary = _ground.chunks[0].get(cell, {})
		if not chunk.get("shown", false):
			return false
	return true


## Fine chunks under a block, and under the ends of the trunks that cross its border.
static func _chunks(index: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var low := Vector2(index) * SIDE - Vector2.ONE * AROUND
	var high := low + Vector2.ONE * (SIDE + 2.0 * AROUND)
	for z in range(floori(low.y / FINE), floori(high.y / FINE) + 1):
		for x in range(floori(low.x / FINE), floori(high.x / FINE) + 1):
			out.append(Vector2i(x, z))
	return out


## References only: the ground and the pool never write again in these arrays.
func _gather(block: Sower.Block) -> void:
	var from := Vector2(block.index) * SIDE
	var low := ((from - Vector2.ONE * AROUND) / SQUARE).floor()
	var high := ((from + Vector2.ONE * (SIDE + AROUND)) / SQUARE).floor()
	for z in range(int(low.y), int(high.y) + 1):
		for x in range(int(low.x), int(high.x) + 1):
			var data: Variant = _woods.pool.buckets.get(Vector2i(x, z))
			if data != null:
				block.plants.append([Vector2(x, z) * SQUARE - from, data])
	for cell in _chunks(block.index):
		block.heights[cell - Vector2i((from / FINE).floor())] = _ground.chunks[0][cell].heights
	if block.plants.is_empty():
		# No tree, no low storey.
		block.ready = true
		stats.blocks += 1


func _finish(block: Sower.Block) -> void:
	WorkerThreadPool.wait_for_task_completion(block.task)
	_cooking.erase(block)
	block.ready = true
	block.plants = []
	block.heights = {}
	stats.blocks += 1
	stats.thread = maxi(stats.thread, block.took)
	for n in counted.size():
		counted[n] += block.counts[n]
	prints[block.index] = hash([block.buffers, block.big])


## Frees what is out of reach, builds nodes of one block. False if there was nothing to build.
func _place_one(whole: bool) -> bool:
	for n in range(_built.size() - 1, -1, -1):
		var square := _built[n]
		if _away(_corner(square.block), square.area) > square.band.y + LATE:
			square.node.queue_free()
			square.node = null
			_built.remove_at(n)
		elif square.timber:
			var was := bool(square.lots[0].node.cast_shadow)
			var casts := _gap(square.block) < (SHADE + 8.0 if was else SHADE)
			if was != casts:
				for lot in square.lots:
					lot.node.cast_shadow = int(casts)
	for index: Vector2i in _squares:
		if not _blocks[index].ready:
			continue
		var gap := _gap(index)
		var corner := _corner(index)
		var began := Time.get_ticks_usec()
		var built := false
		for square: Square in _squares[index]:
			if gap >= square.band.y + EARLY:
				break
			if square.node == null and _away(corner, square.area) < square.band.y + EARLY:
				_build(square, corner, gap)
				built = true
				if not whole and Time.get_ticks_usec() - began > BUDGET:
					break
		if built:
			stats.place = maxi(stats.place, Time.get_ticks_usec() - began)
			return true
	return false


## `gap`: from the eye to the block.
func _build(square: Square, corner: Vector2, gap: float) -> void:
	square.node = Node3D.new()
	square.node.position = Vector3(corner.x, 0.0, corner.y)
	for lot in square.lots:
		var form := lot.form
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.use_colors = not form.wooden
		multimesh.use_custom_data = form.wooden
		multimesh.mesh = form.meshes[lot.rank]
		multimesh.custom_aabb = lot.box
		multimesh.instance_count = lot.buffer.size() / ROW
		multimesh.buffer = lot.buffer
		lot.node = MultiMeshInstance3D.new()
		lot.node.multimesh = multimesh
		lot.node.custom_aabb = lot.box
		lot.node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		# Leaves cast a shadow at their full rank only, twigs always, the rest of the wood up to `SHADE`.
		var casts := lot.rank == 0
		if form.meshes.size() == 1 and form.layer != PLANTS:
			casts = gap < SHADE
		lot.node.cast_shadow = int(casts)
		square.node.add_child(lot.node)
	add_child(square.node)
	_built.append(square)
	_sifted = Vector2.INF


func _free(index: Vector2i) -> void:
	for square: Square in _squares.get(index, []):
		if square.node != null:
			square.node.queue_free()
			_built.erase(square)
	_squares.erase(index)


# --- Worker thread: writes only in the block and in its own squares ------------------------------


func _cook(block: Sower.Block, cut: Array[Square]) -> void:
	_sower.sow(block)
	var began := Time.get_ticks_usec()
	var known := {}
	for title: StringName in block.buffers:
		for rank in forms[title].meshes.size():
			_cut(block, title, rank, known)
	cut.assign(known.values())
	cut.sort_custom(func(a: Square, b: Square) -> bool: return a.band.y > b.band.y)
	block.took += (Time.get_ticks_usec() - began) / 1000


## Same plants, same places: each goes to the square that holds its foot. `known`: the squares so far.
func _cut(block: Sower.Block, title: StringName, rank: int, known: Dictionary) -> void:
	var form: Form = forms[title]
	var buffer: PackedFloat32Array = block.buffers[title]
	var two := form.meshes.size() == 2
	var band := Vector2(-SIDE, REACH[form.layer].y)
	var side := CUT_PLANTS if form.layer == PLANTS else SIDE
	if two and rank == 0:
		band.y = CLOSE.y
		side = CUT_FULL
	elif two:
		band.x = CLOSE.x
	var last := Vector2i.ONE * (roundi(SIDE / side) - 1)
	var lots := {}
	for at in range(0, buffer.size(), ROW):
		var foot := Vector3(buffer[at + 3], buffer[at + 7], buffer[at + 11])
		var flat := Vector2(foot.x, foot.z)
		var spot := Vector2i((flat / side).floor()).clamp(Vector2i.ZERO, last)
		var key := [band, spot]
		var square: Square = known.get(key)
		if not known.has(key):
			square = Square.new()
			square.block = block.index
			square.band = band
			square.timber = form.layer == TIMBER
			square.area = Rect2(Vector2(spot) * side, Vector2.ONE * side)
			square.feet = Rect2(flat, Vector2.ZERO)
			known[key] = square
		var lot: Lot = lots.get(spot)
		if not lots.has(spot):
			lot = Lot.new()
			lot.form = form
			lot.rank = rank
			lot.box = AABB(foot, Vector3.ZERO)
			lots[spot] = lot
			square.lots.append(lot)
		square.feet = square.feet.expand(flat)
		var basis := Basis(
			Vector3(buffer[at], buffer[at + 4], buffer[at + 8]),
			Vector3(buffer[at + 1], buffer[at + 5], buffer[at + 9]),
			Vector3(buffer[at + 2], buffer[at + 6], buffer[at + 10])
		)
		var room := Transform3D(basis, Vector3.ZERO) * form.room
		room = AABB(room.position * BUILD + foot, room.size * BUILD).grow(WIND)
		lot.box = lot.box.merge(room)
		if last != Vector2i.ZERO:
			lot.buffer.append_array(buffer.slice(at, at + ROW))
		else:
			lot.buffer = buffer
