extends Node3D
## Les mottes à tubercule, à l'écran : terre soulevée coiffée d'une touffe, la terre qui gicle
## pendant qu'on creuse, le tubercule qui sort. La règle dit tout (`ShoreSim.dug`, `digging`) :
## ici on affiche.

## Jusqu'où la terre qui gicle se rattache à une motte (m).
const REACH := 2.5
const TUBER_SECONDS := 1.8
const EARTH := Color(0.17, 0.11, 0.07)

var places := PackedVector2Array()
## Mottes creusées aujourd'hui, d'après la règle.
var done := PackedInt32Array()

var _shore: Node
var _heaps: MultiMesh
var _tufts: MultiMesh
var _dirt := CPUParticles3D.new()
var _tuber := MeshInstance3D.new()
var _busy := -1
var _out := 0.0
var _base := 0.0
var _thud := 0.0


func _init(shore: Node) -> void:
	_shore = shore
	_heaps = _many(_heap_mesh())
	_tufts = _many(_tuft_mesh())
	var clod := SphereMesh.new()
	clod.radius = 0.03
	clod.height = 0.06
	clod.radial_segments = 5
	clod.rings = 3
	clod.material = _matte(EARTH)
	_dirt.mesh = clod
	_dirt.emitting = false
	_dirt.amount = 24
	_dirt.lifetime = 0.6
	_dirt.direction = Vector3.UP
	_dirt.spread = 55.0
	_dirt.initial_velocity_min = 1.0
	_dirt.initial_velocity_max = 2.4
	_dirt.gravity = Vector3.DOWN * 9.8
	_dirt.scale_amount_min = 0.5
	_dirt.scale_amount_max = 1.4
	add_child(_dirt)
	_tuber.mesh = _tuber_mesh()
	_tuber.hide()
	add_child(_tuber)


## Une journée s'ouvre, ou reprend : les mottes à leur place, celles déjà creusées aplaties.
func morning(spots: PackedVector2Array) -> void:
	places = spots
	_busy = -1
	_out = 0.0
	_tuber.hide()
	_dirt.emitting = false
	done = _shore._sim.dug()
	for many: MultiMesh in [_heaps, _tufts]:
		many.instance_count = places.size()
	for i in places.size():
		_put(i, 0.0)
	print("SHORE: mounds %d" % places.size())


## La motte encore pleine la plus proche ; `at` s'il n'y en a plus.
func nearest(at: Vector2) -> Vector2:
	var rank := _nearest(at, INF)
	return places[rank] if rank >= 0 else at


## L'événement « creusé » : le trou reste, le tubercule sort.
func dug_now() -> void:
	var before := done
	done = _shore._sim.dug()
	for i in done:
		if not before.has(i):
			_put(i, 0.0)
			_tuber.position = _ground(places[i])
			_base = _tuber.position.y
			_tuber.show()
			_out = TUBER_SECONDS
			_dirt.position = _tuber.position
			_dirt.restart()
			print("SHORE: dug %d" % i)


func _process(delta: float) -> void:
	if _out > 0.0:
		_rise(delta)
	if _shore.now.is_empty() or places.is_empty():
		return
	var part: float = _shore.now.get("digging", 0.0)
	var at: Vector2 = _shore.player.motor.position
	var active: bool = part > 0.0 and _shore._acting() and _shore.now.get("target", 0) == 4
	if active and _busy < 0:
		_busy = _nearest(at, REACH)
	if _busy < 0:
		return
	if done.has(_busy):
		_busy = -1
		return
	_put(_busy, part)
	if _out <= 0.0:
		_dirt.position = _ground(places[_busy])
		_dirt.emitting = active
	if active:
		_thud -= delta
		if _thud <= 0.0:
			_thud = 0.35
			_shore._ambience.footstep("boue", _shore.player.motor.mass)
	elif part <= 0.0:
		_busy = -1


## Il se dégage de la terre, couché dans son trou, puis il est mangé.
func _rise(delta: float) -> void:
	_out -= delta
	var t := 1.0 - _out / TUBER_SECONDS
	var up := sin(minf(t * 2.0, 1.0) * PI * 0.5)
	_tuber.position.y = _base - 0.08 + 0.15 * up
	_tuber.rotation = Vector3(1.25 + 0.12 * sin(t * 26.0) * (1.0 - t), 0.6, 0.0)
	_tuber.scale = Vector3.ONE * (1.0 - smoothstep(0.75, 1.0, t))
	if _out <= 0.0:
		_tuber.hide()
		_dirt.emitting = false


func _nearest(at: Vector2, reach: float) -> int:
	var best := -1
	var gap := reach
	for i in places.size():
		if not done.has(i) and at.distance_to(places[i]) < gap:
			gap = at.distance_to(places[i])
			best = i
	return best


## `part` : avancement du trou, de 0 à 1. Une motte creusée reste en cratère bas, sans touffe.
func _put(i: int, part: float) -> void:
	var empty := done.has(i)
	var at := _ground(places[i])
	var turn := Basis(Vector3.UP, i * 2.4)
	var heap := Vector3(1.25, 0.25, 1.25) if empty else Vector3(1.0, 1.0 - 0.6 * part, 1.0)
	_heaps.set_instance_transform(i, Transform3D(turn.scaled_local(heap), at))
	var tuft := 0.0 if empty else 1.0 - 0.35 * part
	var lean := turn * Basis(Vector3.RIGHT, sin(part * 40.0) * 0.3 * part)
	var top := at + Vector3.UP * 0.17 * heap.y
	_tufts.set_instance_transform(i, Transform3D(lean.scaled_local(Vector3.ONE * tuft), top))


func _ground(at: Vector2) -> Vector3:
	return Vector3(at.x, _shore.land.ground.height(at.x, at.y), at.y)


func _many(mesh: Mesh) -> MultiMesh:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = mesh
	var node := MultiMeshInstance3D.new()
	node.multimesh = many
	add_child(node)
	return many


static func _matte(tint: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = tint
	material.roughness = 0.95
	return material


## Un dôme bosselé d'un demi-mètre, et ses mottes autour.
static func _heap_mesh() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SIDES := 14
	const RINGS := 4
	var point := func(ring: int, side: int) -> Vector3:
		var out := float(ring) / RINGS
		var turn := TAU * (side % SIDES) / SIDES
		var bump := 1.0 + 0.22 * sin(side % SIDES * 2.7 + ring * 1.9)
		var radius := 0.5 * out * bump
		var height := 0.19 * (1.0 - out * out) * bump - 0.03 * out
		return Vector3(cos(turn) * radius, height, sin(turn) * radius)
	for ring in RINGS:
		for side in SIDES:
			var a: Vector3 = point.call(ring, side)
			var b: Vector3 = point.call(ring + 1, side)
			var c: Vector3 = point.call(ring + 1, side + 1)
			var d: Vector3 = point.call(ring, side + 1)
			for vertex: Vector3 in [a, b, c, a, c, d]:
				if vertex.is_equal_approx(a) and ring == 0:
					vertex = Vector3(0.0, 0.19, 0.0)
				tool.add_vertex(vertex)
	tool.generate_normals()
	tool.set_material(_matte(EARTH))
	return tool.commit()


## La touffe qui trahit le tubercule : des feuilles arquées et pâles, trois boutons clairs.
static func _tuft_mesh() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var leaf := Color(0.30, 0.46, 0.22)
	for k in 7:
		var turn := TAU * k / 7.0
		var out := Vector3(cos(turn), 0.0, sin(turn))
		var side := Vector3(-out.z, 0.0, out.x) * 0.045
		var middle := out * 0.11 + Vector3.UP * (0.22 + 0.04 * (k % 3))
		var tip := out * 0.30 + Vector3.UP * 0.17
		for vertex: Vector3 in [
			Vector3.ZERO, middle - side, middle + side, middle - side, tip, middle + side
		]:
			tool.set_color(leaf.lerp(Color(0.60, 0.68, 0.34), vertex.length() * 2.5))
			tool.set_normal(Vector3.UP)
			tool.add_vertex(vertex)
	for k in 3:
		var turn := TAU * k / 3.0 + 0.5
		var head := Vector3(cos(turn) * 0.07, 0.34 + 0.03 * k, sin(turn) * 0.07)
		var w := 0.04
		for axis: Vector3 in [Vector3.RIGHT, Vector3.BACK]:
			for vertex: Vector3 in [
				head + Vector3.UP * w,
				head - axis * w,
				head + axis * w,
				head - axis * w,
				head - Vector3.UP * w,
				head + axis * w
			]:
				tool.set_color(Color(0.80, 0.66, 0.86))
				tool.set_normal(Vector3.UP)
				tool.add_vertex(vertex)
	var material := _matte(Color.WHITE)
	material.vertex_color_use_as_albedo = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	tool.set_material(material)
	return tool.commit()


## Un tubercule de vingt centimètres : renflé, tordu, crevassé, la terre restée dans les creux et
## trois radicelles au bout.
static func _tuber_mesh() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SIDES := 16
	const RINGS := 14
	var skin := Color(0.36, 0.23, 0.13)
	var point := func(ring: int, side: int) -> Array:
		var t := float(ring) / RINGS
		var turn := TAU * (side % SIDES) / SIDES
		var lump := 0.16 * sin(turn * 2.0 + t * 7.0) + 0.10 * sin(turn * 3.0 - t * 13.0)
		var crease := 0.07 * sin(t * 38.0 + sin(turn * 2.0))
		var radius := 0.048 * pow(sin(PI * pow(t, 0.8)), 0.6) * (1.0 + lump + crease)
		var bend := Vector3(0.018 * sin(t * PI * 1.4), 0.0, 0.012 * sin(t * PI * 2.2))
		var spot := bend + Vector3(cos(turn) * radius, (t - 0.5) * 0.2, sin(turn) * radius)
		return [spot, skin.lerp(EARTH, clampf(0.45 - lump * 2.0 - crease * 5.0, 0.0, 1.0))]
	for ring in RINGS:
		for side in SIDES:
			var a: Array = point.call(ring, side)
			var b: Array = point.call(ring + 1, side)
			var c: Array = point.call(ring + 1, side + 1)
			var d: Array = point.call(ring, side + 1)
			for corner: Array in [a, c, b, a, d, c]:
				tool.set_color(corner[1])
				tool.add_vertex(corner[0])
	for k in 3:
		var turn := TAU * k / 3.0
		var out := Vector3(cos(turn), 0.0, sin(turn))
		var from := Vector3(0.0, 0.094, 0.0)
		var side := Vector3(-out.z, 0.0, out.x) * 0.003
		tool.set_color(EARTH)
		for vertex: Vector3 in [from - side, from + side, from + out * 0.05 + Vector3.UP * 0.05]:
			tool.add_vertex(vertex)
	tool.index()
	tool.generate_normals()
	var material := _matte(Color.WHITE)
	material.vertex_color_use_as_albedo = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	tool.set_material(material)
	return tool.commit()
