extends Node3D
## Les petites bêtes de la rive : des sauteurs sur la berge, des filantes dans l'herbe. Décor seul,
## aucune règle : elles lisent le rayon de bruit du joueur (`now["noise"]`), détalent quand elles
## l'entendent et reviennent quand le calme revient. Rien n'est sauvegardé.

enum { GONE, IDLE, WANDER, FLEE }

const HOPPER := 0
const DARTER := 1
const COUNTS: Array[int] = [18, 22]

## Hauteurs de hanche du joueur entre lesquelles des bêtes de cette taille se voient (m).
const HIP_RANGE := Vector2(0.05, 1.3)
## Places neuves entre NEAR et FAR autour du joueur ; au-delà de LOST, la bête est reprise (m).
const NEAR := 3.0
const FAR := 22.0
const LOST := 28.0
## Une image ne revoit qu'une bête sur PACKET, sauf celles en fuite.
const PACKET := 4
const FLEE_SECONDS := 1.6
const HOP_SECONDS := 0.32
const FLEE_SPEED: Array[float] = [2.6, 3.4]
## La Coureuse les dérange aussi (m).
const HUNTER_REACH := 5.0

const SHADER := """
shader_type spatial;
render_mode cull_disabled;
void vertex() {
	float moving = INSTANCE_CUSTOM.x;
	float t = TIME * (2.5 + 17.0 * moving) + INSTANCE_CUSTOM.y;
	VERTEX.x += sin(t - VERTEX.z * 7.0) * UV.x * (0.03 + 0.14 * moving);
	VERTEX.y += abs(sin(t * 0.7)) * UV.y * (0.03 + 0.22 * moving);
}
void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.45;
}
"""

var _shore: Node
var _meshes: Array[MultiMesh] = []
var _rng := RandomNumberGenerator.new()
var _kind := PackedByteArray()
var _state := PackedByteArray()
var _at := PackedVector2Array()
var _way := PackedVector2Array()
## Temps restant dans l'état (s).
var _left := PackedFloat32Array()
var _grow := PackedFloat32Array()
var _size := 0.2
var _frame := 0
var _flushed := false


func _init(shore: Node) -> void:
	_shore = shore
	var shader := Shader.new()
	shader.code = SHADER
	var material := ShaderMaterial.new()
	material.shader = shader
	for kind in COUNTS.size():
		var mesh := _hopper() if kind == HOPPER else _darter()
		mesh.surface_set_material(0, material)
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.use_custom_data = true
		many.mesh = mesh
		many.instance_count = COUNTS[kind]
		var node := MultiMeshInstance3D.new()
		node.multimesh = many
		# Les bêtes se déplacent : une boîte fixe évite de la recalculer à chaque image.
		node.custom_aabb = AABB(Vector3(-200.0, -60.0, -200.0), Vector3(400.0, 200.0, 400.0))
		add_child(node)
		_meshes.append(many)
		for i in COUNTS[kind]:
			_kind.append(kind)
	_state.resize(_kind.size())
	_at.resize(_kind.size())
	_way.resize(_kind.size())
	_left.resize(_kind.size())
	_grow.resize(_kind.size())
	visible = false
	process_mode = Node.PROCESS_MODE_DISABLED


## Une journée s'ouvre : la couche n'existe que pour un corps à la bonne taille.
func morning() -> void:
	var hip: float = _shore.player.plan.hip_height
	var seen := hip >= HIP_RANGE.x and hip <= HIP_RANGE.y
	_size = clampf(hip * 0.5, 0.09, 0.34)
	_rng.seed = hash("critters|%s|%d" % [_shore.state.get("seed", "1"), _shore._day])
	_flushed = false
	visible = seen
	process_mode = Node.PROCESS_MODE_INHERIT if seen else Node.PROCESS_MODE_DISABLED
	for i in _kind.size():
		_state[i] = GONE
		_left[i] = 0.0
		_show(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO), 0.0)
	print("SHORE: critters %d" % (_kind.size() if seen else 0))


func _process(delta: float) -> void:
	if not _shore._ready_to_play or _shore.now.is_empty():
		return
	var step := minf(delta, 1.0 / 25.0)
	_frame += 1
	var player: Vector2 = _shore.player.motor.position
	var hunter: Vector2 = _shore.hunter.motor.position
	var reach := maxf(float(_shore.now.get("noise", 4.0)), 1.5)
	for i in _kind.size():
		var mine := (i + _frame) % PACKET == 0
		match _state[i]:
			FLEE:
				_flee(i, step)
			GONE:
				if mine:
					_left[i] -= step * PACKET
					if _left[i] <= 0.0:
						_spawn(i, player, reach)
			_:
				if mine:
					_watch(i, step * PACKET, player, hunter, reach)
				if _state[i] == WANDER:
					_wander(i, step)
				elif _grow[i] < 1.0:
					_grow[i] = minf(_grow[i] + step * 2.0, 1.0)
					_place(i, 0.0, 0.0)


func _watch(i: int, passed: float, player: Vector2, hunter: Vector2, reach: float) -> void:
	var from := player
	var gap := _at[i].distance_to(player)
	if gap > LOST:
		_drop(i, 0.0)
		return
	var heard := gap < reach
	if not heard and _at[i].distance_to(hunter) < HUNTER_REACH:
		heard = true
		from = hunter
	if heard:
		_startle(i, from)
		return
	_left[i] -= passed
	if _left[i] > 0.0:
		return
	if _state[i] == WANDER:
		_state[i] = IDLE
		_left[i] = _rng.randf_range(0.8, 3.5)
		_place(i, 0.0, 0.0)
	else:
		_state[i] = WANDER
		_left[i] = _rng.randf_range(0.5, 1.4)
		_way[i] = Vector2.from_angle(_rng.randf() * TAU)


func _wander(i: int, delta: float) -> void:
	var next := _at[i] + _way[i] * delta * 0.35
	if _shore.land.shore_gap(next) > 0.0:
		_at[i] = next
	_grow[i] = minf(_grow[i] + delta * 2.0, 1.0)
	_place(i, 0.25, 0.0)


func _startle(i: int, from: Vector2) -> void:
	var away := (_at[i] - from).normalized().rotated(_rng.randf_range(-0.5, 0.5))
	if _kind[i] == HOPPER:
		# Vers l'eau, même s'il faut passer un peu de biais.
		var river: float = _shore.land.ground.river_x(_at[i].y)
		away = (away * 0.5 + Vector2(signf(river - _at[i].x), 0.0)).normalized()
	_way[i] = away
	_state[i] = FLEE
	_left[i] = FLEE_SECONDS * _rng.randf_range(0.8, 1.3)
	_grow[i] = 1.0
	if not _flushed:
		_flushed = true
		print("SHORE: critters flushed")


func _flee(i: int, delta: float) -> void:
	var kind := _kind[i]
	_left[i] -= delta
	var way := _way[i]
	if kind == DARTER:
		way = way.rotated(sin(_left[i] * 13.0 + i) * 0.55)
	_at[i] += way * FLEE_SPEED[kind] * delta
	var lift := 0.0
	if kind == HOPPER:
		lift = absf(sin(_left[i] / HOP_SECONDS * PI)) * _size * 1.6
		if _shore.land.depth_at(_at[i]) > 0.03:
			_shore.land.trail.ripple(_at[i], _size * 0.7, -0.45)
			_drop(i, _rng.randf_range(4.0, 9.0))
			return
	elif (i + _frame) % PACKET == 0:
		# L'herbe se couche sur son passage.
		var heading := atan2(way.x, way.y) + PI
		_shore.land.trail.body(_at[i], heading, _size * 0.45, 0.5)
	if _left[i] <= 0.0:
		_drop(i, _rng.randf_range(3.0, 8.0))
		return
	_place(i, 1.0, lift, way)


func _drop(i: int, wait: float) -> void:
	_state[i] = GONE
	_left[i] = wait
	_show(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO), 0.0)


## Une place neuve hors de portée d'oreille ; au galop, il n'y en a pas : la rive reste vide.
func _spawn(i: int, player: Vector2, reach: float) -> void:
	var inner := maxf(reach + 0.8, NEAR)
	_left[i] = _rng.randf_range(0.3, 1.0)
	if inner >= FAR:
		return
	var land: Node3D = _shore.land
	var at := player + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(inner, FAR)
	if _kind[i] == HOPPER:
		var z := player.y + _rng.randf_range(-16.0, 16.0)
		var side := signf(player.x - land.ground.river_x(z))
		if _rng.randf() < 0.3:
			side = -side
		var bank: float = land.ground.river_half(z) + _rng.randf_range(0.15, 1.4)
		at = Vector2(land.ground.river_x(z) + side * bank, z)
		var gap := at.distance_to(player)
		if gap < inner or gap > FAR:
			return
	elif land.shore_gap(at) < 1.2:
		return
	if land.depth_at(at) > 0.0:
		return
	_at[i] = at
	_way[i] = Vector2.from_angle(_rng.randf() * TAU)
	_state[i] = IDLE
	_left[i] = _rng.randf_range(0.5, 3.0)
	_grow[i] = 0.05
	_place(i, 0.0, 0.0)


func _place(i: int, moving: float, lift: float, facing := Vector2.ZERO) -> void:
	var at := _at[i]
	var way := facing if facing != Vector2.ZERO else _way[i]
	var height: float = _shore.land.ground.height(at.x, at.y)
	var size := _size * _grow[i] * (0.85 + 0.3 * fposmod(i * 0.37, 1.0))
	var basis := Basis(Vector3.UP, atan2(way.x, way.y)).scaled_local(Vector3.ONE * size)
	_show(i, Transform3D(basis, Vector3(at.x, height + lift, at.y)), moving)


func _show(i: int, where: Transform3D, moving: float) -> void:
	var kind := _kind[i]
	var rank := i if kind == HOPPER else i - COUNTS[HOPPER]
	_meshes[kind].set_instance_transform(rank, where)
	_meshes[kind].set_instance_custom_data(rank, Color(moving, i * 1.7, 0.0, 0.0))


# --- Formes : longueur 1, tête vers +Z. UV.x : ondulation ; UV.y : battement. ---


## Le sauteur : une goutte ronde sur deux pattes repliées, deux yeux sur tiges, un ressort fourchu.
static func _hopper() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var back := Color(0.16, 0.20, 0.13)
	var belly := Color(0.55, 0.46, 0.24)
	_blob(tool, Vector3(0.0, 0.36, 0.0), Vector3(0.28, 0.24, 0.38), back, Vector2.ZERO)
	_blob(tool, Vector3(0.0, 0.27, 0.06), Vector3(0.23, 0.17, 0.30), belly, Vector2.ZERO)
	for side: float in [-1.0, 1.0]:
		_blob(
			tool, Vector3(side * 0.27, 0.19, -0.14), Vector3(0.08, 0.19, 0.16), back, Vector2.ZERO
		)
		_blob(
			tool, Vector3(side * 0.30, 0.03, -0.02), Vector3(0.07, 0.04, 0.20), belly, Vector2.ZERO
		)
		_blob(
			tool,
			Vector3(side * 0.12, 0.62, 0.24),
			Vector3(0.025, 0.12, 0.025),
			back,
			Vector2(0.2, 0)
		)
		var eye := Color(0.85, 0.72, 0.20)
		_blob(tool, Vector3(side * 0.13, 0.74, 0.26), Vector3.ONE * 0.07, eye, Vector2(0.2, 0))
		var fork := Vector3(side * 0.10, 0.30, -0.52)
		_blob(tool, fork, Vector3(0.035, 0.035, 0.22), belly, Vector2(0.3, 1.0))
	return tool.commit()


## La filante : un chapelet qui s'effile, une crête de voiles claires.
static func _darter() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hide := Color(0.30, 0.13, 0.08)
	var crest := Color(0.72, 0.50, 0.22)
	for k in 6:
		var part := k / 5.0
		var z := 0.45 - 0.95 * part
		var thick := lerpf(0.14, 0.04, part)
		var centre := Vector3(0.0, thick + 0.05, z)
		var radii := Vector3(thick, thick * 0.8, 0.13)
		_blob(tool, centre, radii, hide, Vector2(part, 0.0))
		if k > 0 and k < 5:
			var sail := centre + Vector3.UP * (thick + 0.06)
			_blob(tool, sail, Vector3(0.012, 0.09, 0.07), crest, Vector2(part, 0.25))
	for side: float in [-1.0, 1.0]:
		var eye := Vector3(side * 0.09, 0.27, 0.53)
		_blob(tool, eye, Vector3.ONE * 0.045, crest, Vector2.ZERO)
	return tool.commit()


## Un ellipsoïde à facettes douces, ajouté à l'outil.
static func _blob(
	tool: SurfaceTool, at: Vector3, radii: Vector3, tint: Color, wave: Vector2
) -> void:
	const RINGS := 4
	const SIDES := 6
	for ring in RINGS:
		for side in SIDES:
			for corner: Vector2i in [
				Vector2i(0, 0),
				Vector2i(1, 0),
				Vector2i(1, 1),
				Vector2i(0, 0),
				Vector2i(1, 1),
				Vector2i(0, 1)
			]:
				var lat := -PI * 0.5 + PI * (ring + corner.y) / RINGS
				var lon := TAU * (side + corner.x) / SIDES
				var out := Vector3(cos(lat) * cos(lon), sin(lat), cos(lat) * sin(lon))
				tool.set_color(tint)
				tool.set_uv(wave)
				tool.set_normal((out / radii).normalized())
				tool.add_vertex(at + out * radii)
