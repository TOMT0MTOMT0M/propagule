# gdlint: disable=max-file-lines
extends Node3D
## Organes étranges posés sur un corps déjà habillé : crêtes, voile, barbillons, antennes,
## branchies, poche vocale, bulbes, yeux en plus, paupières. Tout se déduit de la peau (sommets et
## poids) : aucun corps n'est supposé. Purement visuel.

const APPENDAGE := preload("res://creature/shaders/appendage.gdshader")
const SAC := preload("res://creature/shaders/sac.gdshader")
const STEPS := 7
## Cases de la grille des sommets, en nombre sur la plus grande dimension du corps.
const GRID := 14.0

var _points: PackedVector3Array
var _normals: PackedVector3Array
var _bones: PackedInt32Array
var _weights: PackedFloat32Array
var _skeleton: Skeleton3D
var _binds: Skin
var _random := RandomNumberGenerator.new()

## Mailles en cours de construction, par nom de matière.
var _mesh := {}
var _appendages: Array[ShaderMaterial] = []
var _sails: Array[ShaderMaterial] = []
var _sacs: Array[Dictionary] = []
var _eyes: Array[Dictionary] = []
var _call := 0.0
## Lueurs propres aux poches et lampes, à pleine vigueur.
var _lights: Array[Array] = []
var _vigor := 1.0
var _clock := 0.0
## Traîne des appendices : elle retarde, dépasse, revient.
var _trail := Vector3.ZERO
var _trail_pace := Vector3.ZERO
var _nape := Vector3.ZERO
## Sommets rangés par case : coin bas de chaque case occupée, et ses sommets.
var _cell_side := 1.0
var _cell_low := PackedVector3Array()
var _cell_items: Array[PackedInt32Array] = []


func setup(data: Dictionary, skeleton: Skeleton3D, binds: Skin) -> void:
	_points = data["vertices"]
	_normals = data["normals"]
	_bones = data["bones"]
	_weights = data["weights"]
	_skeleton = skeleton
	_binds = binds
	_random.seed = 29
	_sort_points()


func _sort_points() -> void:
	_cell_low.clear()
	_cell_items.clear()
	if _points.is_empty():
		return
	var box := AABB(_points[0], Vector3.ZERO)
	for p in _points:
		box = box.expand(p)
	_cell_side = maxf(box.get_longest_axis_size() / GRID, 0.001)
	var cells := {}
	for i in _points.size():
		var key := Vector3i((_points[i] / _cell_side).floor())
		if not cells.has(key):
			cells[key] = []
		cells[key].append(i)
	for key: Vector3i in cells:
		_cell_low.append(Vector3(key) * _cell_side)
		_cell_items.append(PackedInt32Array(cells[key]))


## Sommet de peau le plus proche d'un point du repos ; à égalité, le premier.
func nearest(at: Vector3) -> int:
	var far := PackedFloat32Array()
	far.resize(_cell_low.size())
	var closest := 0
	var side := Vector3.ONE * _cell_side
	for c in _cell_low.size():
		far[c] = at.distance_squared_to(at.clamp(_cell_low[c], _cell_low[c] + side))
		if far[c] < far[closest]:
			closest = c
	var best := 0
	var away := INF
	# La case la plus proche d'abord : elle écarte presque toutes les autres.
	for k in _cell_low.size() + 1:
		var c := closest if k == 0 else k - 1
		if far[c] > away * 1.0001 + 1e-9:
			continue
		for i in _cell_items[c]:
			var d := _points[i].distance_squared_to(at)
			if d < away or (d == away and i < best):
				away = d
				best = i
	return best


## Ligne du dos : `count` sommets de `from` à `to` (cotes z), le plus haut de chaque tranche.
func ridge_line(from: float, to: float, count: int, width: float) -> PackedInt32Array:
	var best := PackedInt32Array()
	best.resize(count)
	best.fill(-1)
	var span := to - from
	for i in _points.size():
		var p := _points[i]
		if absf(p.x) > width:
			continue
		var k := int((p.z - from) / span * count)
		if k < 0 or k >= count:
			continue
		if best[k] < 0 or p.y > _points[best[k]].y:
			best[k] = i
	var line := PackedInt32Array()
	for i in best:
		if i >= 0:
			line.append(i)
	return line


func point(i: int) -> Vector3:
	return _points[i]


func normal(i: int) -> Vector3:
	return _normals[i]


## Une matière d'appendice : les brins qui la nomment partagent une maille.
func material(name: String, values: Dictionary, sail := false) -> void:
	var made := ShaderMaterial.new()
	made.shader = APPENDAGE
	for key: String in values:
		made.set_shader_parameter(key, values[key])
	_mesh[name] = {
		"material": made,
		"v": PackedVector3Array(),
		"n": PackedVector3Array(),
		"uv": PackedVector2Array(),
		"uv2": PackedVector2Array(),
		"b": PackedInt32Array(),
		"w": PackedFloat32Array(),
		"i": PackedInt32Array()
	}
	_appendages.append(made)
	if sail:
		_sails.append(made)


## Un brin ou une feuille plantée au sommet `at`. `leaf` : élargie au milieu, sinon effilée.
func strand(
	name: String, at: int, way: Vector3, side: Vector3, length: float, width: float, leaf := false
) -> void:
	var m: Dictionary = _mesh[name]
	var first: int = m.v.size()
	var phase := _random.randf() * TAU
	way = way.normalized()
	side = (side - way * side.dot(way)).normalized()
	var root := _points[at] - _normals[at] * width * 0.3
	for k in STEPS + 1:
		var s := float(k) / STEPS
		var w := width * (sin(PI * clampf(s * 0.86 + 0.1, 0.0, 1.0)) if leaf else 1.0 - 0.8 * s)
		for side_index in 2:
			_vertex(
				m,
				at,
				root + side * w * (side_index - 0.5),
				way,
				Vector2(side_index, s),
				Vector2(length, phase)
			)
		if k < STEPS:
			var a := first + k * 2
			m.i.append_array([a, a + 1, a + 2, a + 1, a + 3, a + 2])


## Une vibrisse : tube fin, effilé jusqu'au rien, courbé par `bend` (en longueurs) et planté dans
## la peau. Vue de n'importe où, elle reste ronde, jamais en planche.
func whisker(
	name: String, at: int, way: Vector3, bend: Vector3, length: float, width: float
) -> void:
	var m: Dictionary = _mesh[name]
	var first: int = m.v.size()
	var phase := _random.randf() * TAU
	way = way.normalized()
	var side := way.cross(Vector3.UP if absf(way.y) < 0.9 else Vector3.RIGHT).normalized()
	var other := way.cross(side)
	var root := _points[at] - _normals[at] * width
	const RINGS := 12
	const SIDES := 5
	for k in RINGS + 1:
		var s := float(k) / RINGS
		var w := width * 0.5 * (1.0 - 0.9 * s)
		for e in SIDES + 1:
			var turn := TAU * e / SIDES
			var round := (side * cos(turn) + other * sin(turn)) * w
			_vertex(
				m,
				at,
				root + round + bend * length * s * s,
				way,
				Vector2(float(e) / SIDES, s),
				Vector2(length, phase)
			)
		if k == RINGS:
			continue
		for e in SIDES:
			var a := first + k * (SIDES + 1) + e
			var b := a + SIDES + 1
			m.i.append_array([a, a + 1, b, a + 1, b + 1, b])


## Membrane tendue d'un bout à l'autre d'une ligne de sommets ; `heights` en mètres.
func sail(name: String, line: PackedInt32Array, heights: PackedFloat32Array, way: Vector3) -> void:
	var m: Dictionary = _mesh[name]
	for k in line.size() - 1:
		var first: int = m.v.size()
		for r in STEPS + 1:
			var s := float(r) / STEPS
			for e in 2:
				var at := line[k + e]
				# Le bord libre se creuse entre deux rayons.
				_vertex(
					m,
					at,
					_points[at] - _normals[at] * 0.01,
					way.normalized(),
					Vector2(k + e, s),
					Vector2(heights[k + e], k * 0.4)
				)
			if r < STEPS:
				var a := first + r * 2
				m.i.append_array([a, a + 1, a + 2, a + 1, a + 3, a + 2])


func _vertex(
	m: Dictionary, at: int, place: Vector3, way: Vector3, uv: Vector2, uv2: Vector2
) -> void:
	m.v.append(place)
	m.n.append(way)
	m.uv.append(uv)
	m.uv2.append(uv2)
	m.b.append_array(_bones.slice(at * 4, at * 4 + 4))
	m.w.append_array(_weights.slice(at * 4, at * 4 + 4))


## Construit les mailles des brins ; à appeler une fois, après le dernier.
func finish() -> void:
	for name: String in _mesh:
		var m: Dictionary = _mesh[name]
		if m.i.is_empty():
			continue
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = m.v
		arrays[Mesh.ARRAY_NORMAL] = m.n
		arrays[Mesh.ARRAY_TEX_UV] = m.uv
		arrays[Mesh.ARRAY_TEX_UV2] = m.uv2
		arrays[Mesh.ARRAY_BONES] = m.b
		arrays[Mesh.ARRAY_WEIGHTS] = m.w
		arrays[Mesh.ARRAY_INDEX] = m.i
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var node := MeshInstance3D.new()
		node.mesh = mesh
		node.material_override = m.material
		node.custom_aabb = AABB(Vector3(-5, -3, -5), Vector3(10, 8, 10))
		_skeleton.add_child(node)
		node.skin = _binds
		node.skeleton = node.get_path_to(_skeleton)
	_mesh.clear()


## Attache un nœud à un os, à une place donnée dans la pose de repos.
func pin(node: Node3D, bone: int, place: Transform3D) -> void:
	var holder := BoneAttachment3D.new()
	_skeleton.add_child(holder)
	holder.bone_name = _skeleton.get_bone_name(bone)
	node.transform = _skeleton.get_bone_global_rest(bone).affine_inverse() * place
	holder.add_child(node)


## L'os qui pèse le plus sur un sommet.
func bone_of(at: int) -> int:
	var best := at * 4
	for k in range(at * 4 + 1, at * 4 + 4):
		if _weights[k] > _weights[best]:
			best = k
	return _bones[best]


## Poche molle. `voice` : elle gonfle au cri ; `beat` : part qui suit le souffle.
func sac(
	at: int, radii: Vector3, sink: float, values: Dictionary, voice: float, beat: float
) -> void:
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = 24
	ball.rings = 14
	var skin := ShaderMaterial.new()
	skin.shader = SAC
	for key: String in values:
		skin.set_shader_parameter(key, values[key])
	skin.set_shader_parameter("phase", _random.randf() * 10.0)
	_lights.append([skin, float(values.get("glow", 0.0))])
	var node := MeshInstance3D.new()
	node.mesh = ball
	node.material_override = skin
	var place := _points[at] - _normals[at] * sink
	pin(node, bone_of(at), Transform3D(Basis(), place))
	_sacs.append(
		{
			"node": node,
			"size": radii,
			"voice": voice,
			"beat": beat,
			"phase": _random.randf() * TAU,
			"rest": node.position,
			"was": Vector3.INF,
			"went": Vector3.ZERO,
			"off": Vector3.ZERO,
			"pace": Vector3.ZERO
		}
	)


## Un œil qui cligne : sa matière est à lui seul.
## `still` : un œil secondaire, qui ne cligne pas.
func eye(mat: ShaderMaterial, lids: ShaderMaterial, still := false) -> void:
	var wait := INF if still else _random.randf_range(1.0, 5.0)
	_eyes.append({"mats": [mat, lids], "wait": wait, "blink": 1.0, "lid": 0.0})


## La nuit, de 0 à 1 : le tapis des yeux se met à répondre.
func night(value: float) -> void:
	for e: Dictionary in _eyes:
		(e.mats[0] as ShaderMaterial).set_shader_parameter("night", value)


## Les bulbes et le leurre pâlissent avec la faim.
func vigor(value: float) -> void:
	if absf(value - _vigor) < 0.02:
		return
	_vigor = value
	for light: Array in _lights:
		if light[0] is ShaderMaterial:
			(light[0] as ShaderMaterial).set_shader_parameter("glow", light[1] * value)
		else:
			(light[0] as Light3D).light_energy = light[1] * value


func call_out() -> void:
	_call = 1.6


## `effort` de 0 à 1, `breath` phase du souffle, `alarm` de 0 à 1, `drift` vitesse du corps.
## `nape` : vitesse vraie de la tête ; `wind` : le vent, en m/s.
func live(
	delta: float,
	effort: float,
	breath: float,
	alarm: float,
	drift: Vector3,
	nape := Vector3.ZERO,
	wind := Vector3.ZERO
) -> void:
	_clock += delta
	_call = maxf(_call - delta, 0.0)
	var dt := clampf(delta, 0.002, 0.034)
	var jolt := ((nape - _nape) / maxf(delta, 0.001)).limit_length(50.0)
	_nape = nape
	var goal := ((wind - drift) * 0.05).limit_length(0.55)
	_trail_pace += ((goal - _trail) * 110.0 - _trail_pace * 6.0 - jolt * 0.22) * dt
	_trail += _trail_pace * dt
	var lag := _trail.limit_length(0.75)
	for m in _appendages:
		m.set_shader_parameter("lag", lag)
	# La voile dort couchée au repos, se dresse à l'alerte, à l'effort (elle évacue la chaleur).
	var up := clampf(
		0.72 + alarm * 0.3 + effort * 0.35 + sin(_clock * 0.6) * 0.06 - drift.length() * 0.03,
		0.2,
		1.0
	)
	for m in _sails:
		m.set_shader_parameter("raise", up)
	var cry := sin(PI * clampf(1.0 - _call / 1.6, 0.0, 1.0)) if _call > 0.0 else 0.0
	for s: Dictionary in _sacs:
		var swell: float = 1.0 + s.voice * cry * (1.0 + 0.08 * sin(_clock * 31.0))
		swell += s.beat * sin(breath + s.phase * 0.15) * (0.5 + effort)
		(s.node as Node3D).scale = s.size * swell
		_swing_sac(s, dt, delta)
	for e: Dictionary in _eyes:
		e.wait -= delta
		if e.wait < 0.0:
			# Irrégulier : parfois deux coups de suite, parfois un long regard.
			var twice := _random.randf() < 0.18
			e.wait = 0.3 if twice else _random.randf_range(1.8, 8.0) * (1.0 - 0.6 * alarm)
			e.blink = 0.0
		if e.blink >= 1.0:
			continue
		e.blink = minf(e.blink + delta / 0.22, 1.0)
		var lid: float = sin(PI * e.blink) if e.blink < 1.0 else 0.0
		if lid == e.lid:
			continue
		e.lid = lid
		for m: ShaderMaterial in e.mats:
			m.set_shader_parameter("lid", lid)


## Une poche pend au bout d'un ressort : elle retarde sur l'os qui la porte.
func _swing_sac(s: Dictionary, dt: float, delta: float) -> void:
	var node: Node3D = s.node
	var holder: Node3D = node.get_parent()
	if holder == null or not holder.is_inside_tree():
		return
	var at := holder.global_transform * (s.rest as Vector3)
	var speed: Vector3 = Vector3.ZERO if s.was == Vector3.INF else (at - s.was) / maxf(delta, 0.001)
	if speed.length() > 80.0:
		speed = s.went
	var jolt: Vector3 = ((speed - s.went) / maxf(delta, 0.001)).limit_length(60.0)
	s.was = at
	s.went = speed
	s.pace += (-s.off * 260.0 - s.pace * 7.0 - jolt * 0.5) * dt
	s.off += s.pace * dt
	var most: float = (s.size as Vector3).y * 0.45
	var off: Vector3 = s.off
	off *= most / (most + off.length())
	node.position = s.rest + holder.global_basis.inverse() * off


# --- Héritage de la cellule ---


## Ce que la cellule a gardé de ses organites se lit sur le corps (spec 010). `genes` : la force de
## chaque famille, 1 pour la cellule de départ : battant (voile d'échine, antennes), cornue
## (branchies externes, poche de gorge), grenier (bulbes de réserve), braise (leurre lumineux).
## Un corps ailé garde le dos nu : les voiles repliées s'y couchent.
func grow_heritage(genes: Dictionary, data: Dictionary, plan: RefCounted) -> void:
	var u: float = plan.hip_height
	var skull: RefCounted = plan.bones[plan.head]
	var head: float = skull.length()
	var back: float = plan.bones[plan.trunk[0]].head.z
	var chest: float = plan.bones[plan.trunk[-1]].tail.z
	var winged: bool = not plan.wings.is_empty()
	_antennae(data, head, genes["beater"], Color(0.25, 0.95, 0.80))
	if genes["beater"] > 1.05:
		var rear: float = chest if winged else lerpf(back, chest, 0.05)
		var front: float = skull.head.z - head * 0.25
		var tall: float = u * clampf(0.30 + 0.24 * (genes["beater"] - 1.0), 0.30, 0.60)
		_crest(rear, front, u, tall, Color(0.08, 0.10, 0.20), Color(0.20, 0.50, 0.62))
	_gills(plan, u, genes["retort"])
	_bulbs(plan, u, back, chest, genes["garner"], winged)
	_lure(plan, u, genes["ember"])
	finish()


## La chasseuse porte la sienne : une échine déchirée et des antennes à braises, rouge-orangé.
func _grow_hunter(
	data: Dictionary,
	plan: RefCounted,
	u: float,
	head: float,
	back: float,
	_chest: float,
	skull: RefCounted
) -> void:
	var rear: float = plan.bones[plan.tail[0]].tail.z if not plan.tail.is_empty() else back
	_crest(
		rear,
		skull.head.z - head * 0.3,
		u,
		u * 0.42,
		Color(0.05, 0.015, 0.02),
		Color(0.50, 0.09, 0.03)
	)
	_antennae(data, head, 1.5, Color(1.0, 0.34, 0.10))


func _antennae(data: Dictionary, head: float, force: float, light: Color) -> void:
	var eyes: Array = data["eyes"]
	if eyes.is_empty():
		return
	material(
		"antenna",
		{
			"root_color": Color(0.14, 0.09, 0.06),
			"tip_color": Color(0.55, 0.40, 0.26),
			"sway": 0.12,
			"droop": 0.36,
			"glow": 2.0,
			"glow_color": light
		}
	)
	var long := head * clampf(1.1 + 1.5 * (force - 1.0), 0.8, 2.8)
	for eye_data: Dictionary in eyes:
		var side := signf(eye_data["center"].x)
		var r: float = eye_data["radius"]
		# Plantée derrière et au-dessus de l'œil, couchée vers la nuque : rien devant le regard.
		var i := nearest(eye_data["center"] + Vector3(-side * r * 0.3, r * 2.4, -r * 2.2))
		var way := Vector3(side * 0.75, 0.9, -0.3)
		var bend := Vector3(side * 0.35, -0.30, -0.45)
		whisker("antenna", i, way, bend, long * 0.6, head * 0.015)
		# Deux barbillons sous la joue, pendants et souples.
		for k in 2:
			var j := nearest(eye_data["center"] + Vector3(0, -r * 2.8, -r * (0.6 + k * 1.4)))
			whisker(
				"antenna",
				j,
				Vector3(side * 0.6, -0.6, -0.4),
				Vector3(0, -0.25, -0.45),
				long * 0.12,
				head * 0.008
			)


## Voile en lambeaux sur l'échine, en deux rangs ouverts en V.
func _crest(rear: float, front: float, u: float, tall: float, root: Color, tip: Color) -> void:
	material(
		"sail",
		{
			"root_color": root,
			"tip_color": tip,
			"opacity": 0.78,
			"ribs": 1.0,
			"ragged": 1.0,
			"sway": 0.16,
			"droop": 0.20,
			"glow": 0.22,
			"glow_color": tip
		},
		true
	)
	var line := ridge_line(rear, front, 18, u * 0.06)
	for side in [-1.0, 1.0]:
		var heights := PackedFloat32Array()
		for k in line.size():
			var t := float(k) / maxi(line.size() - 1, 1)
			var lobe := absf(sin(t * 9.0 + (0.0 if side < 0.0 else 1.9)))
			heights.append(
				tall * pow(sin(PI * clampf(t * 0.86 + 0.07, 0.0, 1.0)), 0.6) * (0.35 + 0.65 * lobe)
			)
		if line.size() > 1:
			sail("sail", line, heights, Vector3(side * 0.55, 0.9, -1.0))


## Branchies externes de part et d'autre du cou ; une poche à la gorge si la cornue a grossi.
func _gills(plan: RefCounted, u: float, force: float) -> void:
	material(
		"gill",
		{
			"root_color": Color(0.22, 0.05, 0.10),
			"tip_color": Color(0.72, 0.34, 0.48),
			"sway": 0.20,
			"droop": 0.20,
			"glow": 0.5,
			"glow_color": Color(0.85, 0.35, 0.70)
		}
	)
	var neck: RefCounted = (
		plan.bones[plan.neck[0]] if not plan.neck.is_empty() else plan.bones[plan.trunk[-1]]
	)
	var root: Vector3 = neck.head.lerp(neck.tail, 0.75)
	var r: float = neck.radius_tail
	var long := maxf(u * clampf(0.20 + 0.34 * (force - 1.0), 0.14, 0.55), neck.radius_tail * 1.7)
	for side in [-1.0, 1.0]:
		for stalk in 3:
			var i := nearest(
				root + Vector3(side * r * 1.3, r * (stalk * 0.6 - 0.45), -stalk * r * 0.3)
			)
			# Vers le côté et le bas : les voiles, elles, montent.
			var way := Vector3(side, stalk * 0.38 - 0.42, -0.75).normalized()
			strand("gill", i, way, Vector3.UP, long, u * 0.026)
			for barb in 7:
				var spread := Vector3(
					_random.randf_range(-0.2, 0.2),
					_random.randf_range(-0.6, 0.6),
					_random.randf_range(-0.4, 0.4)
				)
				strand(
					"gill",
					i,
					way + spread * 0.7,
					Vector3.UP,
					long * _random.randf_range(0.3, 0.75),
					u * 0.012,
					true
				)
	if force < 1.15:
		return
	var middle: Vector3 = neck.head.lerp(neck.tail, 0.5)
	sac(
		nearest(middle + Vector3.DOWN * r * 1.4),
		Vector3(r * 0.60, r * 0.58, r * 1.0) * clampf(force * 0.8, 0.9, 1.4),
		r * 0.40,
		{"skin_color": Color(0.36, 0.20, 0.12), "vein_color": Color(0.14, 0.03, 0.05)},
		0.9,
		0.09
	)


## Bulbes de réserve : le long du dos, ou bas sur les flancs quand des voiles couvrent le dos.
func _bulbs(
	_plan: RefCounted, u: float, back: float, chest: float, force: float, winged: bool
) -> void:
	var count := clampi(roundi(3.0 * force), 2, 9)
	var size := u * clampf(0.038 + 0.016 * force, 0.04, 0.08)
	var line := ridge_line(back, chest - u * 0.12, count, u * 0.08)
	for k in line.size():
		var i := line[k]
		var side := 1.0 if k % 2 == 0 else -1.0
		if winged:
			var z := lerpf(back, chest, float(k) / maxi(count - 1, 1))
			i = nearest(Vector3(side * u * 0.6, point(line[k]).y - u * 0.32, z))
		else:
			i = nearest(point(i) + Vector3(side * u * 0.24, 0, 0))
		var own := size * _random.randf_range(0.7, 1.3)
		sac(
			i,
			Vector3(own, own * 0.75, own * 1.45),
			own * 0.30,
			{
				"skin_color": Color(0.20, 0.11, 0.06),
				"vein_color": Color(0.08, 0.03, 0.02),
				"glow": 0.7 + 0.3 * force,
				"glow_color": Color(0.30, 0.92, 0.55),
				"opacity": 0.8
			},
			0.2,
			0.08
		)


## Le leurre : une perle au bout d'une tige dressée devant le front, loin des voiles, avec ses
## filaments et sa lueur sur le sol.
func _lure(plan: RefCounted, u: float, force: float) -> void:
	var skull: RefCounted = plan.bones[plan.head]
	var head: float = skull.length()
	material(
		"stalk",
		{
			"root_color": Color(0.22, 0.12, 0.06),
			"tip_color": Color(0.50, 0.52, 0.40),
			"sway": 0.0,
			"glow": 0.8,
			"glow_color": Color(0.22, 0.92, 0.80)
		}
	)
	# La tige ne traîne pas : la perle doit rester à son bout.
	_appendages.pop_back()
	material(
		"lure",
		{
			"root_color": Color(0.14, 0.07, 0.05),
			"tip_color": Color(0.45, 0.62, 0.55),
			"sway": 0.30,
			"droop": 0.55,
			"glow": 2.0,
			"glow_color": Color(0.22, 0.92, 0.80)
		}
	)
	var brow: Vector3 = skull.head.lerp(skull.tail, 0.42)
	var i := nearest(brow + Vector3.UP * head)
	var way := Vector3(0.0, 1.0, 1.05).normalized()
	var long := minf(head * clampf(1.0 + 0.5 * (force - 1.0), 0.95, 1.4), u * 0.55)
	var width := head * 0.11
	strand("stalk", i, way, Vector3.RIGHT, long, width)
	var tip := point(i) - normal(i) * width * 0.3 + way * long
	var size := head * clampf(0.11 * force, 0.10, 0.20)
	var pearl := SphereMesh.new()
	pearl.radius = 1.0
	pearl.height = 2.0
	pearl.radial_segments = 20
	pearl.rings = 12
	var skin := ShaderMaterial.new()
	skin.shader = SAC
	skin.set_shader_parameter("skin_color", Color(0.20, 0.34, 0.30))
	skin.set_shader_parameter("vein_color", Color(0.05, 0.08, 0.10))
	skin.set_shader_parameter("glow", 2.6 + force)
	skin.set_shader_parameter("glow_color", Color(0.22, 0.92, 0.80))
	_lights.append([skin, 2.6 + force])
	var node := MeshInstance3D.new()
	node.mesh = pearl
	node.material_override = skin
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var bone := bone_of(i)
	pin(node, bone, Transform3D(Basis(), tip))
	node.scale = Vector3(size, size, size)
	for k in 7:
		var around := TAU * k / 7.0
		var out := Vector3(cos(around) * 0.5, -0.8, sin(around) * 0.5)
		_hang("lure", i, tip, out, head * _random.randf_range(0.2, 0.42), head * 0.022)
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(0.22, 0.92, 0.80)
	lamp.light_energy = 0.22 * force
	lamp.omni_range = u * 3.0
	lamp.light_volumetric_fog_energy = 0.2
	pin(lamp, bone, Transform3D(Basis(), tip))
	_lights.append([lamp, lamp.light_energy])


## Un filament pendu à un point en l'air, porté par les os du sommet `at`.
func _hang(name: String, at: int, root: Vector3, way: Vector3, length: float, width: float) -> void:
	var m: Dictionary = _mesh[name]
	var first: int = m.v.size()
	var phase := _random.randf() * TAU
	way = way.normalized()
	var side := way.cross(Vector3.FORWARD).normalized()
	for k in STEPS + 1:
		var s := float(k) / STEPS
		for e in 2:
			_vertex(
				m,
				at,
				root + side * width * (1.0 - 0.8 * s) * (e - 0.5),
				way,
				Vector2(e, s),
				Vector2(length, phase)
			)
		if k < STEPS:
			var a := first + k * 2
			m.i.append_array([a, a + 1, a + 2, a + 1, a + 3, a + 2])


# --- Trois héritages ---


## `kind` : "lichen", "veil" ou "pale". `plan` : `body_plan.gd` du même corps.
func grow(kind: String, data: Dictionary, plan: RefCounted) -> void:
	var u: float = plan.hip_height
	var skull: RefCounted = plan.bones[plan.head]
	var head: float = skull.length()
	var back: float = plan.bones[plan.trunk[0]].head.z
	var chest: float = plan.bones[plan.trunk[-1]].tail.z
	var rear: float = plan.bones[plan.tail[-1]].tail.z if not plan.tail.is_empty() else back - u
	var at: Vector4 = data["mouth"]
	var mouth := [at.x, at.y, at.z]
	match kind:
		"lichen":
			_grow_lichen(plan, u, head, back, chest, mouth)
		"veil":
			_grow_veil(data, u, head, back, rear, skull)
			_grow_tail_fan(plan, u)
		"pale":
			_grow_pale(plan, u, back, chest, mouth, head)
		"hunter":
			_grow_hunter(data, plan, u, head, back, chest, skull)
	finish()


## Porteur de lichen : un jardin de frondes sur le dos, des barbillons, une poche à la gorge.
func _grow_lichen(
	plan: RefCounted, u: float, head: float, back: float, chest: float, mouth: Array
) -> void:
	material(
		"frond",
		{
			"root_color": Color(0.07, 0.09, 0.03),
			"tip_color": Color(0.34, 0.40, 0.16),
			"sway": 0.16,
			"droop": 0.55
		}
	)
	material(
		"bloom",
		{
			"root_color": Color(0.10, 0.08, 0.04),
			"tip_color": Color(0.55, 0.16, 0.10),
			"sway": 0.30,
			"glow": 1.3,
			"glow_color": Color(1.0, 0.55, 0.25)
		}
	)
	material(
		"barbel",
		{
			"root_color": Color(0.30, 0.24, 0.19),
			"tip_color": Color(0.55, 0.38, 0.30),
			"sway": 0.18,
			"droop": 0.45
		}
	)
	for i in ridge_line(back - u * 0.2, chest, 30, u * 0.06):
		for k in 3:
			var way := normal(i) + Vector3(_random.randf_range(-0.9, 0.9), 0.0, -0.7)
			var long := u * _random.randf_range(0.07, 0.24)
			if _random.randf() < 0.35:
				long *= 0.4
			strand(
				"frond",
				i,
				way,
				Vector3(1, 0, _random.randf_range(-0.6, 0.6)),
				long,
				u * 0.040,
				true
			)
		if _random.randf() < 0.22:
			strand(
				"bloom",
				i,
				normal(i) + Vector3(_random.randf_range(-0.3, 0.3), 0.4, -0.2),
				Vector3.RIGHT,
				u * _random.randf_range(0.22, 0.38),
				u * 0.010
			)
	for k in 110:
		var at := Vector3(
			_random.randf_range(-0.3, 0.3) * u, u * 3.0, _random.randf_range(back - u * 0.2, chest)
		)
		var i := nearest(at)
		strand(
			"frond",
			i,
			normal(i) + Vector3(0, 0, -0.5),
			normal(i).cross(Vector3.FORWARD),
			u * _random.randf_range(0.03, 0.08),
			u * 0.022,
			true
		)
	# Des mousses pendent de la gorge, du ventre et sous la queue : la silhouette s'effiloche.
	material(
		"moss",
		{
			"root_color": Color(0.10, 0.12, 0.06),
			"tip_color": Color(0.33, 0.37, 0.22),
			"sway": 0.10,
			"droop": 0.85
		}
	)
	var rear: float = plan.bones[plan.tail[-1]].tail.z if not plan.tail.is_empty() else back - u
	for k in 70:
		var z := _random.randf_range(lerpf(back, rear, 0.75), chest)
		var from_tail := z < back
		var side := _random.randf_range(-1.0, 1.0)
		var i := nearest(
			Vector3(side * u * (0.10 if from_tail else 0.34), u * (0.6 if from_tail else 0.45), z)
		)
		var clump := _random.randf_range(0.10, 0.30) * u
		for j in 3:
			strand(
				"moss",
				i,
				Vector3(side * 0.25, -0.8, -0.45),
				Vector3(0, 0, 1),
				clump * _random.randf_range(0.5, 1.0),
				u * 0.011
			)
	for side in [-1.0, 1.0]:
		for k in 5:
			var z: float = mouth[0] - mouth[2] * (0.15 + 0.17 * k)
			var i := nearest(Vector3(side * head * 0.14, mouth[1] - head * 0.16, z))
			strand(
				"barbel",
				i,
				Vector3(side * 0.35, -1.0, 0.25),
				Vector3.RIGHT,
				head * _random.randf_range(0.28, 0.62),
				head * 0.022
			)
	var throat: RefCounted = (
		plan.bones[plan.neck[-1]] if not plan.neck.is_empty() else plan.bones[plan.head]
	)
	var middle: Vector3 = throat.head.lerp(throat.tail, 0.55)
	var r: float = throat.radius_tail
	sac(
		nearest(middle + Vector3.DOWN * r * 1.4),
		Vector3(r * 0.56, r * 0.55, r * 1.05),
		r * 0.46,
		{
			"skin_color": Color(0.20, 0.13, 0.10),
			"vein_color": Color(0.10, 0.03, 0.03),
			"opacity": 1.0
		},
		0.9,
		0.09
	)


## Veilleur : une voile de peau sur l'échine et deux longues antennes.
func _grow_veil(
	data: Dictionary, u: float, head: float, back: float, rear: float, skull: RefCounted
) -> void:
	material(
		"sail",
		{
			"root_color": Color(0.09, 0.025, 0.05),
			"tip_color": Color(0.62, 0.20, 0.09),
			"opacity": 0.72,
			"ribs": 1.0,
			"ragged": 1.0,
			"sway": 0.12,
			"droop": 0.12,
			"glow": 0.18,
			"glow_color": Color(0.9, 0.35, 0.12)
		},
		true
	)
	material(
		"antenna",
		{
			"root_color": Color(0.10, 0.08, 0.11),
			"tip_color": Color(0.45, 0.36, 0.42),
			"sway": 0.12,
			"droop": 0.42,
			"glow": 1.6,
			"glow_color": Color(0.25, 0.95, 0.75)
		}
	)
	# Deux voiles déchirées, ouvertes en V, en lambeaux de hauteurs inégales : ni l'une ni
	# l'autre ne fait une crête régulière.
	var line := ridge_line(back + (rear - back) * 0.30, skull.head.z - head * 0.3, 30, u * 0.045)
	for side in [-1.0, 1.0]:
		var run := PackedInt32Array()
		var heights := PackedFloat32Array()
		var shift := 0.0 if side < 0.0 else 1.9
		for k in line.size():
			var t := float(k) / maxi(line.size() - 1, 1)
			var lobe := absf(sin(t * 8.5 + shift))
			var envelope := pow(sin(PI * clampf(t * 0.9 + 0.05, 0.0, 1.0)), 0.6) * (1.0 - 0.4 * t)
			var high := (
				u * 0.78 * envelope * (0.15 + 0.85 * lobe * lobe) * (1.0 if k % 3 != 1 else 0.62)
			)
			if lobe > 0.22:
				run.append(line[k])
				heights.append(high * _random.randf_range(0.8, 1.15))
			if (lobe <= 0.22 or k == line.size() - 1) and run.size() > 1:
				sail("sail", run, heights, Vector3(side * 0.75, 1, -0.8))
			if lobe <= 0.22:
				run = PackedInt32Array()
				heights = PackedFloat32Array()
	var eyes: Array = data["eyes"]
	if eyes.is_empty():
		return
	for eye_data: Dictionary in eyes:
		var side := signf(eye_data["center"].x)
		var r: float = eye_data["radius"]
		var i := nearest(eye_data["center"] + Vector3(-side * r * 0.3, r * 1.9, -r * 0.6))
		whisker(
			"antenna",
			i,
			Vector3(side * 0.6, 0.8, -0.35),
			Vector3(side * 0.15, -0.2, -0.5),
			head * 2.6,
			head * 0.024
		)
		for k in 3:
			var j := nearest(eye_data["center"] + Vector3(0, -r * 1.6, -r * (1.0 + k)))
			whisker(
				"antenna",
				j,
				Vector3(side * 0.8, -0.5, -0.4),
				Vector3(0, -0.3, -0.4),
				head * 0.34,
				head * 0.010
			)


## Au bout de la queue, un faisceau de filaments à perles lumineuses : un leurre.
func _grow_tail_fan(plan: RefCounted, u: float) -> void:
	if plan.tail.is_empty():
		return
	material(
		"lure",
		{
			"root_color": Color(0.10, 0.05, 0.08),
			"tip_color": Color(0.55, 0.30, 0.28),
			"sway": 0.30,
			"droop": 0.30,
			"glow": 2.2,
			"glow_color": Color(0.20, 0.90, 0.75)
		}
	)
	var last: RefCounted = plan.bones[plan.tail[-1]]
	var i := nearest(last.tail)
	sac(
		i,
		Vector3(u * 0.045, u * 0.045, u * 0.085),
		0.0,
		{
			"skin_color": Color(0.20, 0.30, 0.28),
			"vein_color": Color(0.05, 0.08, 0.10),
			"glow": 2.6,
			"glow_color": Color(0.20, 0.90, 0.75)
		},
		0.3,
		0.12
	)
	for k in 14:
		var around := TAU * k / 14.0
		var way := Vector3(cos(around) * 0.55, sin(around) * 0.55 + 0.1, -1.0)
		strand(
			"lure", i, way, way.cross(Vector3.UP), u * _random.randf_range(0.22, 0.48), u * 0.009
		)


## Pâle des mares : branchies à vif, bulbes luisants sur le dos.
func _grow_pale(
	plan: RefCounted, u: float, back: float, chest: float, mouth: Array, head: float
) -> void:
	material(
		"gill",
		{
			"root_color": Color(0.24, 0.03, 0.07),
			"tip_color": Color(0.80, 0.20, 0.26),
			"sway": 0.22,
			"droop": 0.18,
			"glow": 0.55,
			"glow_color": Color(1.0, 0.30, 0.35)
		}
	)
	material(
		"feeler",
		{
			"root_color": Color(0.35, 0.27, 0.30),
			"tip_color": Color(0.70, 0.55, 0.55),
			"sway": 0.20,
			"droop": 0.35,
			"glow": 1.2,
			"glow_color": Color(0.2, 0.9, 0.8)
		}
	)
	var neck: RefCounted = (
		plan.bones[plan.neck[0]] if not plan.neck.is_empty() else plan.bones[plan.trunk[-1]]
	)
	var root: Vector3 = neck.head.lerp(neck.tail, 0.75)
	var r: float = neck.radius_tail
	for side in [-1.0, 1.0]:
		for stalk in 3:
			var i := nearest(
				root + Vector3(side * r * 1.3, r * (stalk * 0.65 - 0.35), -stalk * r * 0.35)
			)
			var way := Vector3(side, stalk * 0.55 - 0.15, -0.85).normalized()
			var long := u * (0.70 - 0.10 * absf(stalk - 1))
			strand("gill", i, way, Vector3.UP, long, u * 0.030)
			for barb in 12:
				var spread := Vector3(
					_random.randf_range(-0.2, 0.2),
					_random.randf_range(-0.7, 0.7),
					_random.randf_range(-0.5, 0.5)
				)
				strand(
					"gill",
					i,
					way + spread * 0.7,
					Vector3.UP,
					long * _random.randf_range(0.35, 0.85),
					u * 0.011,
					true
				)
		for k in 3:
			var z: float = mouth[0] - mouth[2] * (0.1 + 0.2 * k)
			var i := nearest(Vector3(side * head * 0.2, mouth[1] - head * 0.1, z))
			strand(
				"feeler",
				i,
				Vector3(side * 0.8, -0.7, 0.5),
				Vector3.UP,
				head * (0.55 - 0.1 * k),
				head * 0.014
			)
	var line := ridge_line(back, chest - u * 0.1, 7, u * 0.08)
	for k in line.size():
		var size := (
			u
			* (0.070 + 0.075 * sin(PI * (k + 0.6) / (line.size() + 0.2)))
			* _random.randf_range(0.8, 1.15)
		)
		var i := line[k]
		if k % 2 == 1:
			i = nearest(point(i) + Vector3(u * 0.14 * (1.0 if k % 4 == 1 else -1.0), 0, 0))
		sac(
			i,
			Vector3(size, size * 0.85, size * 1.25),
			size * 0.22,
			{
				"skin_color": Color(0.30, 0.24, 0.25),
				"vein_color": Color(0.22, 0.04, 0.09),
				"glow": 0.8,
				"glow_color": Color(0.75, 0.85, 0.30),
				"opacity": 0.86
			},
			0.25,
			0.09
		)
