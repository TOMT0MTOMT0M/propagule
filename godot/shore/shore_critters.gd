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
## Hauteur de hanche d'une petite bête, en part de sa taille.
const LEGGY := 0.45
const HOP_SECONDS := 0.32
const FLEE_SPEED: Array[float] = [2.6, 3.4]
## Taille entendue de la fuite (0 minuscule, 1 lapin) : le sauteur, puis le fileur.
const SCURRY_SIZE: Array[float] = [0.5, 0.25]
## La Coureuse les dérange aussi (m).
const HUNTER_REACH := 5.0

const Shapes := preload("res://landscape/shapes.gd")
const HideShader := preload("res://shore/shore_critters.gdshader")
## L'ombre de contact : un disque doux qui reste au sol pendant le bond.
const CONTACT := """
shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled;
void vertex() {
	VERTEX.y -= INSTANCE_CUSTOM.z / max(length(MODEL_MATRIX[1].xyz), 0.001);
}
void fragment() {
	ALBEDO = vec3(0.0);
	ALPHA = 0.5 * (1.0 - smoothstep(0.2, 1.0, length(UV)));
}
"""
## Matières (UV2.x), lues par le shader.
const HIDE := 0.0
const EYE := 1.0
const SAIL := 2.0
const LEG := 3.0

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
	var material := ShaderMaterial.new()
	material.shader = HideShader
	var contact := Shader.new()
	contact.code = CONTACT
	var shade := ShaderMaterial.new()
	shade.shader = contact
	for kind in COUNTS.size():
		var mesh := _hopper() if kind == HOPPER else _darter()
		mesh.surface_set_material(0, material)
		mesh.surface_set_material(1, shade)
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
		# La promenade est courte : on la choisit libre d'un bout à l'autre.
		for tries in 4:
			_way[i] = Vector2.from_angle(_rng.randf() * TAU)
			if _wall(i, _way[i], 0.25) == null and _wall(i, _way[i], 0.5) == null:
				return
		_state[i] = IDLE


## Ce qui arrêterait cette bête à `far` mètres d'ici : la même règle que pour les grands corps.
func _wall(i: int, way: Vector2, far: float) -> RefCounted:
	var spot := _at[i] + way * far
	var stand: float = _shore.land.ground.height(spot.x, spot.y)
	return _shore.solids.stopper(spot, _size * 0.3, _size * LEGGY, _size, stand, way)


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
	_scurry(i)


## La fuite s'entend, du côté où elle part vue de la caméra.
func _scurry(i: int) -> void:
	var cam: Camera3D = _shore.land.walker.camera
	var side := cam.to_local(Vector3(_at[i].x, cam.global_position.y, _at[i].y))
	var far := _at[i].distance_to(_shore.player.motor.position)
	var pan := side.x / maxf(side.length(), 0.1)
	_shore._ambience.scurry(far, pan, SCURRY_SIZE[_kind[i]])
	_shore._contact.note(&"scurry", pan)


func _flee(i: int, delta: float) -> void:
	var kind := _kind[i]
	_left[i] -= delta
	if (i + _frame) % PACKET == 0:
		var wall := _wall(i, _way[i], FLEE_SPEED[kind] * delta * PACKET + _size * 0.5)
		if wall != null:
			# Elle file le long, du côté où elle allait déjà.
			var out: Vector2 = (_at[i] - wall.at).normalized()
			var side := out.orthogonal()
			_way[i] = (side * (1.0 if side.dot(_way[i]) >= 0.0 else -1.0) + out * 0.3).normalized()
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
	if land.depth_at(at) > 0.0 or not land.is_free(at, _size * 0.5):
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
	_show(i, Transform3D(basis, Vector3(at.x, height + lift, at.y)), moving, lift)


func _show(i: int, where: Transform3D, moving: float, lift := 0.0) -> void:
	var kind := _kind[i]
	var rank := i if kind == HOPPER else i - COUNTS[HOPPER]
	_meshes[kind].set_instance_transform(rank, where)
	_meshes[kind].set_instance_custom_data(rank, Color(moving, i * 1.7, lift, 0.0))


# --- Formes : longueur 1, tête vers +Z. UV.x : ondulation ; UV.y : battement. ---


## Le sauteur : une seule peau du museau à la croupe, cuisses repliées, ressort fourchu.
static func _hopper() -> ArrayMesh:
	var b := Shapes.Builder.new()
	var back := Color(0.36, 0.28, 0.16)
	var belly := Color(0.74, 0.68, 0.49)
	var pale := Color(0.55, 0.45, 0.27)
	# Stations (z, hauteur de l'axe, demi-largeur, demi-hauteur) : dos bombé, tête fondue.
	var body: Array[Vector4] = [
		Vector4(-0.41, 0.23, 0.01, 0.01),
		Vector4(-0.36, 0.24, 0.10, 0.08),
		Vector4(-0.26, 0.27, 0.18, 0.15),
		Vector4(-0.14, 0.31, 0.23, 0.20),
		Vector4(0.00, 0.32, 0.245, 0.22),
		Vector4(0.12, 0.31, 0.215, 0.19),
		Vector4(0.21, 0.30, 0.175, 0.145),
		Vector4(0.31, 0.32, 0.19, 0.15),
		Vector4(0.40, 0.30, 0.155, 0.11),
		Vector4(0.47, 0.27, 0.085, 0.06),
		Vector4(0.50, 0.26, 0.005, 0.005)
	]
	const SIDES := 16
	for k in body.size():
		var at := body[k]
		var before := body[maxi(k - 1, 0)]
		var after := body[mini(k + 1, body.size() - 1)]
		for side in SIDES:
			var turn := TAU * side / SIDES
			var c := cos(turn)
			var n := sin(turn)
			# Ventre aplati, échine marquée d'une raie claire.
			var tall := at.w * (1.0 if n > 0.0 else 0.75)
			var spot := Vector3(c * at.z, at.y + n * tall, at.x)
			var slope := (after.w + after.y - before.w - before.y) / maxf(after.x - before.x, 0.01)
			var normal := Vector3(c / at.z, n / tall, 0.0).normalized()
			normal = (normal + Vector3(0.0, 0.0, -slope * maxf(n, 0.0))).normalized()
			var tone := belly.lerp(back, smoothstep(-0.45, 0.15, n))
			if n > 0.97:
				tone = back.lightened(0.18)
			if k >= 7 and side % (SIDES / 2) == 0:
				tone = back.darkened(0.55)  # la fente de la bouche
			_vertex(b, spot, normal, tone, Vector2.ZERO, Vector2(HIDE, 0.0))
	_bridge(b, b.vertices.size() - body.size() * SIDES, body.size(), SIDES)
	for side: float in [-1.0, 1.0]:
		var m := Vector3(side, 1.0, 1.0)
		# Cuisse ramenée vers l'avant, jambe repliée dessous, long pied à deux doigts.
		var hip := Vector3(0.15, 0.25, -0.20) * m
		var knee := Vector3(0.31, 0.29, 0.07) * m
		var ankle := Vector3(0.28, 0.07, -0.25) * m
		_tube(
			b,
			[hip, hip.lerp(knee, 0.45), knee],
			[0.07, 0.095, 0.035],
			6,
			back,
			LEG,
			[0.0, 0.1, 0.2]
		)
		_tube(
			b,
			[knee, knee.lerp(ankle, 0.5), ankle],
			[0.045, 0.038, 0.022],
			5,
			back,
			LEG,
			[0.2, 0.5, 0.8]
		)
		var sole := Vector3(0.33, 0.025, -0.12) * m
		for toe: float in [0.27, 0.45]:
			var end := Vector3(toe, 0.01, 0.06) * m
			_tube(b, [ankle, sole, end], [0.022, 0.018, 0.006], 4, pale, LEG, [0.8, 0.9, 1.0])
		# Petites pattes avant.
		var shoulder := Vector3(0.14, 0.23, 0.22) * m
		var elbow := Vector3(0.25, 0.14, 0.18) * m
		var hand := Vector3(0.23, 0.02, 0.30) * m
		_tube(b, [shoulder, elbow, hand], [0.045, 0.028, 0.016], 5, back, LEG, [0.0, 0.4, 0.8])
		for toe: float in [0.18, 0.31]:
			var end := Vector3(toe, 0.008, 0.41) * m
			_tube(
				b,
				[hand, hand.lerp(end, 0.5), end],
				[0.015, 0.011, 0.004],
				3,
				pale,
				LEG,
				[0.8, 0.9, 1.0]
			)
		# Œil sombre sous une paupière.
		_ball(b, Vector3(0.135, 0.425, 0.315) * m, Vector3.ONE * 0.068, 5, 8, Color.BLACK, EYE)
		var brow := [Vector3(0.09, 0.47, 0.25) * m, Vector3(0.155, 0.495, 0.31) * m]
		brow.append(Vector3(0.15, 0.45, 0.39) * m)
		_tube(b, brow, [0.012, 0.030, 0.010], 5, back, HIDE, [0.0, 0.0, 0.0])
		# Le ressort : deux brins fins sous la croupe.
		var root := Vector3(0.035, 0.18, -0.34) * m
		var bend := Vector3(0.075, 0.09, -0.50) * m
		var tip := Vector3(0.13, 0.11, -0.66) * m
		_tube(b, [root, bend, tip], [0.022, 0.014, 0.003], 4, pale, HIDE, [0.0, 0.0, 0.0], 0.0, 0.6)
	return _finish(b, Vector2(0.38, 0.52))


## La filante : corps bas sous des plaques qui se chevauchent, six paires de pattes, tête à part.
static func _darter() -> ArrayMesh:
	var b := Shapes.Builder.new()
	var shell := Color(0.34, 0.28, 0.10)
	var under := Color(0.58, 0.50, 0.30)
	var limb := Color(0.30, 0.20, 0.09)
	var wave := func(z: float) -> float: return clampf((0.3 - z) / 0.85, 0.0, 1.0)
	var spine: Array[Vector3] = []
	var girth: Array[float] = []
	var sway: Array[float] = []
	for k in 8:
		var part := k / 7.0
		var z := 0.30 - 0.82 * part
		spine.append(Vector3(0.0, 0.11 - 0.02 * part, z))
		girth.append(lerpf(0.085, 0.015, part * part))
		sway.append(wave.call(z))
	_tube(b, spine, girth, 8, under, HIDE, [], sway, 0.0, 0.7)
	# Plaques : l'arrière de chacune se soulève au-dessus de la suivante.
	for k in 6:
		var front := 0.28 - 0.12 * k
		var wide := 0.125 - 0.0145 * k
		var first := b.vertices.size()
		for row in 3:
			var z := front - 0.075 * row
			var grow: float = [0.78, 1.0, 1.16][row]
			var tone: Color = [shell.darkened(0.45), shell, shell.lightened(0.28)][row]
			for i in 9:
				var turn := lerpf(-0.25, PI + 0.25, i / 8.0)
				var out := Vector3(cos(turn) * wide * grow, sin(turn) * wide * 0.66 * grow, 0.0)
				var normal := Vector3(cos(turn) * 0.66, sin(turn), 0.25 - 0.2 * row).normalized()
				var spot := Vector3(0.0, 0.11 - 0.004 * k, z) + out
				_vertex(b, spot, normal, tone, Vector2(wave.call(z), 0.0), Vector2(HIDE, 0.0))
		_bridge(b, first, 3, 9, false)
	# La tête : plus large que le cou, deux yeux, deux antennes.
	var head: Array[Vector3] = [
		Vector3(0.0, 0.11, 0.27), Vector3(0.0, 0.12, 0.32), Vector3(0.0, 0.13, 0.40)
	]
	head.append_array([Vector3(0.0, 0.11, 0.47), Vector3(0.0, 0.09, 0.51)])
	var skull := [0.04, 0.095, 0.115, 0.075, 0.004]
	_tube(b, head, skull, 10, shell.darkened(0.2), HIDE, [], 0.0, 0.0, 0.68)
	for side: float in [-1.0, 1.0]:
		var m := Vector3(side, 1.0, 1.0)
		_ball(b, Vector3(0.086, 0.165, 0.43) * m, Vector3.ONE * 0.042, 4, 8, Color.BLACK, EYE)
		var feeler := [Vector3(0.04, 0.15, 0.49) * m, Vector3(0.11, 0.23, 0.60) * m]
		feeler.append(Vector3(0.22, 0.17, 0.72) * m)
		_tube(b, feeler, [0.010, 0.006, 0.002], 3, limb, HIDE, [])
		var fang := [Vector3(0.06, 0.07, 0.47) * m, Vector3(0.06, 0.05, 0.54) * m]
		fang.append(Vector3(0.015, 0.045, 0.56) * m)
		_tube(b, fang, [0.018, 0.012, 0.002], 3, limb, HIDE, [])
		var tail := [Vector3(0.015, 0.09, -0.50) * m, Vector3(0.05, 0.10, -0.60) * m]
		tail.append(Vector3(0.10, 0.07, -0.69) * m)
		_tube(b, tail, [0.012, 0.008, 0.002], 3, limb, HIDE, [], 1.0)
		for k in 6:
			var z := 0.23 - 0.115 * k
			var lean := 0.07 - 0.028 * k
			var hip := Vector3(side * 0.07, 0.09, z)
			var knee := Vector3(side * 0.19, 0.14, z + lean * 0.5)
			var foot := Vector3(side * 0.25, 0.006, z + lean)
			var weight: float = wave.call(z)
			_tube(
				b, [hip, knee, foot], [0.019, 0.014, 0.004], 3, limb, LEG, [0.0, 0.4, 1.0], weight
			)
	# La crête : une voile basse, festonnée, qui laisse passer la lumière.
	var first := b.vertices.size()
	const STEPS := 18
	for i in STEPS + 1:
		var part := float(i) / STEPS
		var z := 0.24 - 0.66 * part
		var base := 0.11 + lerpf(0.125, 0.04, part) * 0.66
		var high := (
			0.075 * pow(sin(PI * (0.08 + 0.88 * part)), 0.6) * (0.7 + 0.3 * absf(sin(part * 19.0)))
		)
		var uv := Vector2(wave.call(z), 0.0)
		_vertex(
			b, Vector3(0.0, base, z), Vector3.RIGHT, shell.lightened(0.2), uv, Vector2(SAIL, 0.0)
		)
		uv.y = 0.12
		var top := Vector3(0.0, base + high, z - 0.025)
		_vertex(b, top, Vector3.RIGHT, Color(0.80, 0.62, 0.22), uv, Vector2(SAIL, 0.0))
	_bridge(b, first, STEPS + 1, 2, false)
	return _finish(b, Vector2(0.27, 0.56))


static func _vertex(
	b: Shapes.Builder, at: Vector3, normal: Vector3, tone: Color, uv: Vector2, kind: Vector2
) -> void:
	b.point(at, normal, uv, tone)
	b.sides_.append(kind)


## Coud `rows` anneaux consécutifs de `sides` sommets.
static func _bridge(b: Shapes.Builder, first: int, rows: int, sides: int, closed := true) -> void:
	for row in rows - 1:
		for side in sides if closed else sides - 1:
			var a := first + row * sides + side
			var c := first + row * sides + (side + 1) % sides
			b.triangle(a, a + sides, c + sides)
			b.triangle(a, c + sides, c)


## Un membre ou un corps le long d'une ligne brisée. `reach` : course de patte par station ;
## `wave`/`beat` : ondulation (un nombre, ou un par station) et battement.
static func _tube(
	b: Shapes.Builder,
	path: Array,
	radii: Array,
	sides: int,
	tone: Color,
	kind: float,
	reach: Array,
	wave: Variant = 0.0,
	beat := 0.0,
	flat := 1.0
) -> void:
	var first := b.vertices.size()
	for k in path.size():
		var along: Vector3 = path[mini(k + 1, path.size() - 1)] - path[maxi(k - 1, 0)]
		along = along.normalized()
		var side := along.cross(Vector3.UP if absf(along.y) < 0.9 else Vector3.BACK).normalized()
		var up := side.cross(along)
		var bend: float = wave[k] if wave is Array else wave
		var uv := Vector2(bend, beat * k / (path.size() - 1))
		var swing: float = reach[k] if not reach.is_empty() else 0.0
		for i in sides:
			var turn := TAU * i / sides
			var out := side * cos(turn) + up * sin(turn) * flat
			var normal := (side * cos(turn) + up * sin(turn) / flat).normalized()
			_vertex(b, path[k] + out * radii[k], normal, tone, uv, Vector2(kind, swing))
	_bridge(b, first, path.size(), sides)


static func _ball(
	b: Shapes.Builder, at: Vector3, radii: Vector3, rings: int, sides: int, tone: Color, kind: float
) -> void:
	var first := b.vertices.size()
	for ring in rings + 1:
		var lat := -PI * 0.5 + PI * ring / rings
		for side in sides:
			var lon := TAU * side / sides
			var out := Vector3(cos(lat) * cos(lon), sin(lat), cos(lat) * sin(lon))
			var normal := (out / radii).normalized()
			_vertex(b, at + out * radii, normal, tone, Vector2.ZERO, Vector2(kind, 0.0))
	_bridge(b, first, rings + 1, sides)


## Le maillage, et en seconde surface l'ombre de contact (`half` : demi-largeur, demi-longueur).
static func _finish(b: Shapes.Builder, half: Vector2) -> ArrayMesh:
	var mesh := b.commit(ArrayMesh.new())
	var shade := Shapes.Builder.new()
	shade.point(Vector3(0.0, 0.015, 0.0), Vector3.UP, Vector2.ZERO)
	for i in 12:
		var way := Vector2.from_angle(TAU * i / 12.0)
		shade.point(Vector3(way.x * half.x, 0.015, way.y * half.y), Vector3.UP, way)
	for i in 12:
		shade.triangle(0, 1 + i, 1 + (i + 1) % 12)
	return shade.commit(mesh)
