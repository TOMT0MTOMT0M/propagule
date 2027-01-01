extends Node3D
## The real trees around the eye: every plant of the squares within the relay, in three roles (full
## mesh, simple mesh, shadow), taken from a reserve of nodes and given back. Used by the bench
## (`forest.gd`) and by the open world (`open_woods.gd`), which moves this node when the origin moves:
## its own frame is then the world itself, and no tree is touched.

const Stock := preload("tree_stock.gd")
## Side of a square (m), and floats per plant: x, y, z, yaw, scale, row, crowd, trunk radius.
const BUCKET := 32.0
const STRIDE := 8
## A shadow takes the screen of the relay at least this far before its band (m): the eye moves on before its square is
## looked at again. More when it moves fast (`_margin`).
const SMOOTH := 3.0

var stock: Stock
## Square (Vector2i) -> PackedFloat32Array.
var buckets := {}
## True: x and z count from the corner of the square, not from this node.
var from_corner := false
## Height of the ground under a real tree: called with (x, z, height sown), all in this frame.
var foot := Callable()
## Per-tree nodes from the reserve, or one MultiMesh per square and variant.
var use_multimesh := false
var near_on := true
var shade_on := true
var clip := Rect2()
var budget_usec := 2000
var worst_usec := 0

var _live := {} # tree id -> Array of 3 nodes (or null)
var _free := {} # row * 3 + role -> Array of hidden nodes
var _multi := {} # square -> Array of [node, role, wanted]
var _held := {} # square -> true while it owns nodes
var _role_meshes := {}
var _queue: Array[Vector2i] = []
var _scan_at := Vector2.INF
var _seen_from := Vector2.INF # where the eye was at the last look around
var _stride := 0.0 # what it travels from one look around to the next (m), forgotten little by little
var _margin := SMOOTH # twice that: a square seen first in one round may be last in the next


## Every frame; `eye` in the frame of this node, seen from above. `whole` finishes all pending work.
func update(eye: Vector2, whole := false) -> void:
	var began := Time.get_ticks_usec()
	if _queue.is_empty() and (_scan_at == Vector2.INF or _scan_at.distance_to(eye) > 1.0):
		_scan_at = eye
		_stride = 0.0 if whole else clampf(_seen_from.distance_to(eye), _stride * 0.7, stock.relay.x)
		_seen_from = eye
		var wanted := {}
		for key in around(eye, stock.relay.y + 4.0):
			wanted[key] = true
		for key: Vector2i in _held:
			wanted[key] = true
		_queue.assign(wanted.keys())
		# Nearest last: it is popped first.
		_queue.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return _gap(eye, a) > _gap(eye, b))
	_margin = maxf(SMOOTH, 2.0 * maxf(_stride, _seen_from.distance_to(eye)))
	while not _queue.is_empty():
		var key: Vector2i = _queue.pop_back()
		if not buckets.has(key):
			continue
		if use_multimesh:
			_bucket_multi(key, eye)
		else:
			_bucket_nodes(key, eye)
		if not whole and Time.get_ticks_usec() - began > budget_usec:
			break
	if not whole:
		worst_usec = maxi(worst_usec, Time.get_ticks_usec() - began)


## Nothing left to place around the last eye.
func is_settled() -> bool:
	return _queue.is_empty() and _scan_at != Vector2.INF


## The eye has gone half as far as the margin allows for since the last look around: the squares can wait no more. Any later,
## the end of the round comes too late.
func is_behind(eye: Vector2) -> bool:
	return _seen_from != Vector2.INF and _seen_from.distance_to(eye) * 4.0 > _margin


## Looks around again at the next frame: squares have come.
func wake() -> void:
	_scan_at = Vector2.INF


## Squares that leave: their trees go back to the reserve.
func forget(keys: Array) -> void:
	for key: Vector2i in keys:
		if not buckets.has(key):
			continue
		if _held.has(key):
			for i in buckets[key].size() / STRIDE:
				var id := Vector3i(key.x, key.y, i)
				var trio: Variant = _live.get(id)
				if trio == null:
					continue
				for role in 3:
					if trio[role] != null:
						_give(int(buckets[key][i * STRIDE + 5]), role, trio[role])
				_live.erase(id)
			for entry: Array in _multi.get(key, []):
				entry[0].queue_free()
			_multi.erase(key)
			_held.erase(key)
		buckets.erase(key)


func clear() -> void:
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
	_scan_at = Vector2.INF


func show_parts(near: bool, shade: bool) -> void:
	near_on = near
	shade_on = shade
	for key: Variant in _live:
		var trio: Array = _live[key]
		for role in 3:
			if trio[role] != null:
				trio[role].visible = shade if role == Stock.ROLE_SHADE else near
	for key: Variant in _multi:
		for entry: Array in _multi[key]:
			entry[0].visible = (shade if entry[1] == Stock.ROLE_SHADE else near) and entry[2]


func live_nodes() -> int:
	var total := 0
	for key: Variant in _live:
		for node: Variant in _live[key]:
			total += 1 if node != null else 0
	for key: Variant in _multi:
		total += _multi[key].size()
	return total


## Squares closer than `radius`.
func around(at: Vector2, radius: float) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var reach := ceili(radius / BUCKET) + 1
	var mid := Vector2i((at / BUCKET).floor())
	for z in range(mid.y - reach, mid.y + reach + 1):
		for x in range(mid.x - reach, mid.x + reach + 1):
			var key := Vector2i(x, z)
			if buckets.has(key) and _gap(at, key) <= radius:
				out.append(key)
	return out


func _gap(at: Vector2, key: Vector2i) -> float:
	var low := Vector2(key) * BUCKET
	return at.distance_to(at.clamp(low, low + Vector2.ONE * BUCKET))


## Holds one plant outside any square (relay check of the bench).
func hold(id: Vector3i, nodes: Array) -> void:
	_live[id] = nodes


func corner(key: Vector2i) -> Vector2:
	return Vector2(key) * BUCKET if from_corner else Vector2.ZERO


func _bucket_nodes(key: Vector2i, eye: Vector2) -> void:
	var data: PackedFloat32Array = buckets[key]
	var from := corner(key)
	var owns := false
	var reach := stock.relay.y + 2.5
	var shade := minf(stock.relay.y, stock.shade_reach) + 2.5
	for i in data.size() / STRIDE:
		var at := i * STRIDE
		var p := from + Vector2(data[at], data[at + 2])
		var d := p.distance_to(eye)
		var id := Vector3i(key.x, key.y, i)
		var trio: Variant = _live.get(id)
		if trio == null and d >= reach:
			continue
		var row := int(data[at + 5])
		var inside := not clip.has_area() or clip.has_point(p)
		var switch_ := stock.switch_of(row)
		# Margins cover what the eye travels before this square is looked at again.
		var want := [inside and d < switch_.y + 2.5,
				inside and d > switch_.x - 2.5 and d < reach,
				inside and d < shade]
		if trio == null:
			if not (want[0] or want[1] or want[2]):
				continue
			trio = [null, null, null]
			_live[id] = trio
		var any := false
		for role in 3:
			if want[role] and trio[role] == null:
				trio[role] = take(row, role, data, at, from)
			elif not want[role] and trio[role] != null:
				_give(row, role, trio[role])
				trio[role] = null
			any = any or trio[role] != null
		if stock.roles[row].size() > Stock.ROLE_SMOOTH:
			_dress(row, trio[Stock.ROLE_SHADE], d)
		if any:
			owns = true
		else:
			_live.erase(id)
	if owns:
		_held[key] = true
	else:
		_held.erase(key)


## A shadow nearer than the relay does without its screen. Nodes in the reserve wear any of the two.
func _dress(row: int, node: MeshInstance3D, d: float) -> void:
	if node == null:
		return
	var smooth: Array = stock.roles[row][Stock.ROLE_SMOOTH]
	var worn: bool = node.get_surface_override_material(1) == smooth[1]
	var end := minf(stock.relay.x, stock.shade_reach - 8.0) - _margin
	# Two metres between the two: an eye that comes and goes does not change them each time.
	var wanted := d < (end if worn else end - 2.0)
	if wanted != worn:
		var skins: Array = smooth if wanted else stock.roles[row][Stock.ROLE_SHADE]
		for surface in 2:
			node.set_surface_override_material(surface, skins[surface])


func _give(row: int, role: int, node: MeshInstance3D) -> void:
	node.visible = false
	_free[row * 3 + role].append(node)


func take(row: int, role: int, data: PackedFloat32Array, at: int, from := Vector2.ZERO) -> MeshInstance3D:
	var slot := row * 3 + role
	if not _free.has(slot):
		_free[slot] = []
	var node: MeshInstance3D
	if _free[slot].is_empty():
		node = MeshInstance3D.new()
		node.mesh = stock.mesh_of(row, role)
		for surface in node.mesh.get_surface_count():
			node.set_surface_override_material(surface, stock.roles[row][role][surface])
		node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if role == Stock.ROLE_SHADE else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
	else:
		node = _free[slot].pop_back()
	node.transform = _place(data, at, from)
	# It did not travel from its last tree: no motion vector.
	RenderingServer.instance_teleport(node.get_instance())
	node.visible = shade_on if role == Stock.ROLE_SHADE else near_on
	return node


func _place(data: PackedFloat32Array, at: int, from: Vector2) -> Transform3D:
	var origin := Vector3(from.x + data[at], data[at + 1], from.y + data[at + 2])
	if foot.is_valid():
		origin.y = foot.call(origin.x, origin.z, origin.y, int(data[at + 5]), data[at + 4])
	return Transform3D(Basis(Vector3.UP, data[at + 3]).scaled(Vector3.ONE * data[at + 4]), origin)


## MultiMesh variant: one per square, variant and role, built on first use and kept while close.
func _bucket_multi(key: Vector2i, eye: Vector2) -> void:
	var low := Vector2(key) * BUCKET
	var near_d := _gap(eye, key)
	var far_d := 0.0
	for spot: Vector2 in [low, low + Vector2(BUCKET, 0), low + Vector2(0, BUCKET), low + Vector2(BUCKET, BUCKET)]:
		far_d = maxf(far_d, spot.distance_to(eye))
	var switch_ := stock.near_switch.max(stock.brush_switch) if _brushy() else stock.near_switch
	var want := [near_d < switch_.y + 2.5, far_d > stock.near_switch.x - 2.5 and near_d < stock.relay.y + 2.5, near_d < minf(stock.relay.y, stock.shade_reach) + 2.5]
	if not (want[0] or want[1] or want[2]):
		for entry: Array in _multi.get(key, []):
			entry[0].queue_free()
		_multi.erase(key)
		_held.erase(key)
		return
	if not _multi.has(key):
		var data: PackedFloat32Array = buckets[key]
		var from := corner(key)
		var by_row := {}
		for i in data.size() / STRIDE:
			var at := i * STRIDE
			if clip.has_area() and not clip.has_point(from + Vector2(data[at], data[at + 2])):
				continue
			var row := int(data[at + 5])
			if not by_row.has(row):
				by_row[row] = []
			by_row[row].append(_place(data, at, from))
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
				node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if role == Stock.ROLE_SHADE else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				add_child(node)
				made.append([node, role, true])
		_multi[key] = made
		_held[key] = true
	for entry: Array in _multi[key]:
		entry[2] = want[entry[1]]
		entry[0].visible = (shade_on if entry[1] == Stock.ROLE_SHADE else near_on) and entry[2]


func _brushy() -> bool:
	return stock.species.any(func(s: Dictionary) -> bool: return s.brush)


## MultiMesh nodes have no per-surface override: each role needs its own mesh copy.
func _role_mesh(row: int, role: int) -> ArrayMesh:
	var slot := row * 3 + role
	if not _role_meshes.has(slot):
		var mesh := stock.mesh_of(row, role).duplicate() as ArrayMesh
		for surface in mesh.get_surface_count():
			mesh.surface_set_material(surface, stock.roles[row][role][surface])
		_role_meshes[slot] = mesh
	return _role_meshes[slot]
