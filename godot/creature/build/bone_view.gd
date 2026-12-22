extends RefCounted
## Squelette visible de la construction : vertèbres, côtes, crâne, os longs, doigts. Chaque pièce
## est un petit maillage propre, posé sur son os (`BoneAttachment3D`), qui pousse quand son
## moment vient. Tout est déduit de la géométrie des os de la recette.

const BONE := preload("res://creature/build/build_bone.gdshader")
const Plan := preload("res://locomotion/body_plan.gd")


class Piece:
	var node: MeshInstance3D
	var bone := 0
	## Moment où la pièce commence à pousser et durée, en unités de la pousse (0 à 1).
	var start := 0.0
	var dur := 0.1
	## Côtes : se tracent le long d'elles-mêmes au lieu de grossir.
	var drawn := false
	var basis := Basis()
	var origin := Vector3.ZERO


var pieces: Array[Piece] = []
## Instant (0 à 1) où chaque os est posé, sa longueur et son milieu au repos.
var done := PackedFloat32Array()
var lengths := PackedFloat32Array()
var middles := PackedVector3Array()
var jaws: Array[Piece] = []

var _plan: Plan
var _skeleton: Skeleton3D
var _start := PackedFloat32Array()
var _span := PackedFloat32Array()
var _eyes: Array = []
var _mouth := Vector4.ZERO
var _material := ShaderMaterial.new()
var _verts := PackedVector3Array()
var _norms := PackedVector3Array()
var _uvs := PackedVector2Array()
var _index := PackedInt32Array()


## `eyes` et `mouth` : ceux de `take_skin()`.
func build(plan: Plan, skeleton: Skeleton3D, eyes: Array, mouth: Vector4) -> void:
	_plan = plan
	_skeleton = skeleton
	_eyes = eyes
	_mouth = mouth
	_material.shader = BONE
	_schedule()
	var trunk := {}
	for i in plan.trunk:
		trunk[i] = true
	for i in plan.bones.size():
		var bone := plan.bones[i]
		if i == plan.head:
			_skull(i)
		elif bone.kind == Plan.Kind.AXIS:
			_vertebrae(i, trunk.has(i))
		elif bone.fused:
			_blade(i)
		else:
			_long_bone(i)


## `t` : avancement de la pousse, 0 à 1.
func grow(t: float) -> void:
	for piece in pieces:
		var u := clampf((t - piece.start) / piece.dur, 0.0, 1.0)
		piece.node.visible = u > 0.0
		if u <= 0.0:
			continue
		if piece.drawn:
			piece.node.set_instance_shader_parameter("grow", _ease(u))
			piece.node.transform = Transform3D(piece.basis, piece.origin)
		else:
			# Une pièce s'allonge d'abord, puis s'étoffe, avec un petit rebond à la pose.
			var long := _back(u)
			var wide := lerpf(0.45, 1.0, smoothstep(0.0, 0.8, u)) * (1.0 + 0.16 * sin(u * PI) * u)
			piece.node.transform = Transform3D(
				piece.basis * Basis.from_scale(Vector3(wide, maxf(long, 0.02), wide)), piece.origin
			)
		piece.node.set_instance_shader_parameter(
			"fresh",
			1.0 - smoothstep(piece.start + piece.dur * 0.6, piece.start + piece.dur + 0.12, t)
		)


## Ouvre la mâchoire, en radians.
func open_jaw(angle: float) -> void:
	for piece in jaws:
		if piece.node.visible:
			piece.node.transform = Transform3D(
				Basis(Vector3.RIGHT, angle) * piece.basis, piece.origin
			)


func _ease(u: float) -> float:
	return 1.0 - pow(1.0 - u, 2.2)


func _back(u: float) -> float:
	var v := u - 1.0
	return 1.0 + 2.6 * v * v * v + 1.6 * v * v


## Parents d'abord : un membre bourgeonne quand l'os qui le porte est arrivé à son attache. La
## durée de chaque os suit sa longueur.
func _schedule() -> void:
	var count := _plan.bones.size()
	_start.resize(count)
	_span.resize(count)
	var end := 0.001
	for i in count:
		var bone := _plan.bones[i]
		_span[i] = 0.2 + bone.length() * 1.15
		_start[i] = 0.0
		if bone.parent >= 0:
			var parent := _plan.bones[bone.parent]
			var along := clampf(
				(bone.head - parent.head).dot(parent.direction()) / maxf(parent.length(), 0.001),
				0.0,
				1.0
			)
			_start[i] = _start[bone.parent] + _span[bone.parent] * lerpf(0.3, 0.85, along)
			# Les côtés ne poussent pas à l'unisson.
			if bone.side < 0:
				_start[i] += 0.07
		end = maxf(end, _start[i] + _span[i])
	done.resize(count)
	lengths.resize(count)
	middles.resize(count)
	for i in count:
		_start[i] *= 0.9 / end
		_span[i] *= 0.9 / end
		done[i] = minf(_start[i] + _span[i], 0.97)
		lengths[i] = _plan.bones[i].length()
		middles[i] = _plan.bones[i].head.lerp(_plan.bones[i].tail, 0.5)


# --- Pièces ---


## Une file de vertèbres, et sur le tronc une paire de côtes par vertèbre.
func _vertebrae(i: int, ribbed: bool) -> void:
	var bone := _plan.bones[i]
	var dir := bone.direction()
	var up := Vector3.UP - dir * dir.y
	if up.length() < 0.35:
		up = Vector3(0.0, 0.0, -1.0) - dir * -dir.z
	up = up.normalized()
	var side := up.cross(dir).normalized()
	var mean := (bone.radius_head + bone.radius_tail) * 0.5
	var count := clampi(roundi(bone.length() / (mean * 0.34)), 2, 7)
	for k in count:
		var s := (k + 0.5) / count
		var r := lerpf(bone.radius_head, bone.radius_tail, s)
		var at := bone.head.lerp(bone.tail, s) + up * r * 0.34
		var thick := bone.length() / count
		var core := minf(r * 0.20, thick * 0.55)
		var basis := Basis(side, dir, side.cross(dir))
		var start := _start[i] + _span[i] * 0.78 * s
		var dur := _span[i] * 0.3
		_begin()
		# Corps en sablier, apophyse épineuse couchée vers l'arrière, deux transverses.
		_tube(
			[Vector3(0, -thick * 0.38, 0), Vector3(0, 0, 0), Vector3(0, thick * 0.38, 0)],
			[core * 1.15, core * 0.8, core * 1.15],
			10
		)
		var back := up * r * 0.36 - dir * thick * 0.45
		var top := basis.inverse() * (up * core * 0.6)
		var tip := basis.inverse() * back
		_tube([top, top.lerp(tip, 0.6), tip], [core * 0.42, core * 0.24, core * 0.36], 7)
		for flank: float in [-1.0, 1.0]:
			var out := basis.inverse() * (side * flank * r * 0.33 + up * r * 0.06)
			_tube([out * 0.2, out], [core * 0.36, core * 0.2], 6)
		_add(i, at, basis, start, dur)
		if ribbed and count > 0:
			_ribs(i, at, r, dir, up, side, start + dur * 0.55, thick)


func _ribs(
	i: int,
	at: Vector3,
	r: float,
	dir: Vector3,
	up: Vector3,
	side: Vector3,
	start: float,
	thick: float
) -> void:
	# Le cercle des côtes est centré sur l'os (la vertèbre est plus haut).
	var centre := at - up * r * 0.34
	for flank: float in [-1.0, 1.0]:
		var path: Array = []
		var radii: Array = []
		var wide := minf(r * 0.050, thick * 0.2)
		for k in 9:
			var s := k / 8.0
			var angle := lerpf(1.32, -0.9, s)
			var reach := r * lerpf(0.46, 0.62, sin(s * PI * 0.75))
			if k == 0:
				reach = r * 0.36
			var p := centre + side * flank * cos(angle) * reach + up * sin(angle) * reach
			p -= dir * s * s * r * 0.30
			path.append(p - at)
			radii.append(wide * lerpf(1.15, 0.45, s))
		_begin()
		_tube(path, radii, 7)
		var piece := _add(i, at, Basis(), start, _span[i] * 0.42)
		piece.drawn = true


## Os long : diaphyse fine et un peu arquée, têtes renflées à condyles. Les voiles ont des rayons
## grêles ; un bout de membre porte trois doigts.
func _long_bone(i: int) -> void:
	var bone := _plan.bones[i]
	var length := bone.length()
	var leaf := true
	for other in _plan.bones:
		if other.parent == i:
			leaf = false
	var mean := (bone.radius_head + bone.radius_tail) * 0.5
	var shaft := minf(mean * 0.22, length * 0.11)
	var head_r := minf(bone.radius_head * 0.46, length * 0.2)
	var tail_r := minf(bone.radius_tail * 0.46, length * 0.2)
	if bone.veil > 0:
		shaft *= 0.6
		head_r *= 0.6
		tail_r *= 0.45
	var basis := Basis(Quaternion(Vector3.UP, bone.direction()))
	var bow := basis.inverse() * Vector3(0.0, 0.0, -1.0)
	bow.y = 0.0
	bow = bow.normalized() * length * 0.045
	var path: Array = []
	var radii: Array = []
	var shape := [
		[0.0, 0.25],
		[0.035, 0.82],
		[0.09, 1.0],
		[0.16, 0.72],
		[0.26, -1.0],
		[0.40, -0.94],
		[0.55, -0.90],
		[0.70, -0.96],
		[0.80, -1.14],
		[0.87, 0.78],
		[0.93, 1.0],
		[0.975, 0.78],
		[1.0, 0.22]
	]
	for key: Array in shape:
		var s: float = key[0]
		var end_r := head_r if s < 0.5 else tail_r
		var radius: float = shaft * -key[1] if key[1] < 0.0 else maxf(end_r * key[1], shaft * 0.5)
		var p := Vector3(0.0, lerpf(0.012, 0.988, s) * length, 0.0) + bow * sin(s * PI)
		path.append(p)
		radii.append(radius)
	_begin()
	_tube(path, radii, 14, 0.82)
	# Condyles : deux bosses jumelles au bout distal, une tête ronde au bout proximal.
	if bone.veil == 0 and not leaf:
		for flank: float in [-1.0, 1.0]:
			_ball(Vector3(flank * tail_r * 0.45, length * 0.955, 0.0), tail_r * 0.62)
		_ball(Vector3(0.0, length * 0.965, tail_r * 0.95), tail_r * 0.34)
	_add(i, bone.head, basis, _start[i], _span[i])
	if leaf and bone.veil == 0:
		_digits(i)


func _digits(i: int) -> void:
	var bone := _plan.bones[i]
	var dir := bone.direction()
	var flat := Vector3(dir.x, 0.0, dir.z)
	flat = flat.normalized() if flat.length() > 0.25 else Vector3(0, 0, 1)
	var side := Vector3.UP.cross(flat).normalized()
	var r := bone.radius_tail
	for k in 3:
		var spread := (k - 1) * 0.55
		var way := (flat + side * spread).normalized()
		var reach := r * (1.35 if k == 1 else 1.1)
		var mid := way * reach * 0.55 + Vector3(0, -r * 0.18, 0)
		var tip := way * reach + Vector3(0, -r * 0.42, 0)
		_begin()
		_tube(
			[Vector3.ZERO, mid * 0.5, mid, mid.lerp(tip, 0.55), tip],
			[r * 0.13, r * 0.085, r * 0.12, r * 0.07, r * 0.015],
			8
		)
		_add(i, bone.tail, Basis(), _start[i] + _span[i] * (0.75 + 0.08 * k), _span[i] * 0.4)


## Ceinture soudée (omoplate, bassin) : une lame évasée bordée d'un bourrelet.
func _blade(i: int) -> void:
	var bone := _plan.bones[i]
	var length := bone.length()
	var basis := Basis(Quaternion(Vector3.UP, bone.direction()))
	var r := maxf(bone.radius_head, bone.radius_tail)
	var path: Array = []
	var radii: Array = []
	for k in 8:
		var s := k / 7.0
		path.append(Vector3(0.0, s * length, 0.0))
		radii.append(
			r * lerpf(0.52, 0.2, smoothstep(0.0, 0.62, s)) + r * 0.12 * smoothstep(0.7, 1.0, s)
		)
	radii[0] = r * 0.14
	radii[7] = r * 0.1
	_begin()
	_tube(path, radii, 14, 0.34)
	_add(i, bone.head, basis, _start[i], _span[i])


## Boîte crânienne, museau, cercles orbitaires à la place exacte des yeux et deux mandibules.
func _skull(i: int) -> void:
	var bone := _plan.bones[i]
	var dir := bone.direction()
	var up := (Vector3.UP - dir * dir.y).normalized()
	var side := up.cross(dir).normalized()
	var r0 := bone.radius_head
	var r1 := bone.radius_tail
	var front := bone.length() + r1 * 0.55
	if _mouth.z > 0.0:
		front = maxf(
			(Vector3(0, _mouth.y, _mouth.x) - bone.head).dot(dir) - r1 * 0.18, bone.length()
		)
	var path: Array = []
	var radii: Array = []
	var keys := [
		[-0.45, 0.06],
		[-0.34, 0.40],
		[-0.08, 0.60],
		[0.22, 0.58],
		[0.42, 0.40],
		[0.58, 0.31],
		[0.78, 0.25],
		[0.93, 0.20],
		[1.0, 0.06]
	]
	for key: Array in keys:
		var s: float = key[0]
		var along := s * front if s >= 0.0 else s * r0
		var r := lerpf(r0, r1, clampf(along / maxf(front, 0.001), 0.0, 1.0))
		path.append(dir * along + up * r * lerpf(0.14, 0.05, maxf(s, 0.0)))
		radii.append(r * key[1])
	_begin()
	_tube(path, radii, 20, 0.78, up)
	_add(i, bone.head, Basis(), _start[i], _span[i] * 0.8)
	# Orbites : un anneau d'os autour de chaque œil porté par la tête, relié au crâne.
	for eye: Dictionary in _eyes:
		if int(eye.get("bone", i)) != i:
			continue
		var out: Vector3 = eye["out"]
		var rad := float(eye["radius"]) * 1.12
		var centre: Vector3 = eye["center"] - out * float(eye["radius"]) * 0.7
		var across := out.cross(Vector3.UP).normalized()
		var tall := across.cross(out).normalized()
		var ring: Array = []
		var wide: Array = []
		for k in 17:
			var a := k * TAU / 16.0
			ring.append((across * cos(a) + tall * sin(a)) * rad)
			wide.append(rad * (0.17 + 0.07 * maxf(sin(a), 0.0)))
		_begin()
		_tube(ring, wide, 8)
		var on_axis := dir * clampf((centre - bone.head).dot(dir), 0.0, front * 0.7)
		var inward := bone.head + on_axis - centre
		_tube([-out * rad * 0.2 - tall * rad, inward * 0.6], [rad * 0.2, rad * 0.14], 7)
		_add(i, centre, Basis(), _start[i] + _span[i] * 0.55, _span[i] * 0.45)
	_jaw(i, dir, up, side, front, r0, r1)


func _jaw(
	i: int, dir: Vector3, up: Vector3, side: Vector3, front: float, r0: float, r1: float
) -> void:
	var bone := _plan.bones[i]
	var hinge := bone.head + dir * r0 * 0.08 - up * r0 * 0.12
	var low := r1 * 0.30
	if _mouth.z > 0.0:
		var slit := Vector3(0.0, _mouth.y, _mouth.x) - bone.head
		low = clampf(-slit.dot(up) + r1 * 0.14, r1 * 0.1, r1 * 0.5)
	var chin := bone.head + dir * front * 0.95 - up * low
	for flank: float in [-1.0, 1.0]:
		var path: Array = []
		var radii: Array = []
		for k in 9:
			var s := k / 8.0
			var p := hinge.lerp(chin, s)
			p += side * flank * sin((1.0 - s) * PI * 0.62) * lerpf(r0, r1, s) * 0.46
			p -= up * sin(s * PI) * r0 * 0.14
			path.append(p - hinge)
			radii.append(lerpf(r0 * 0.105, r1 * 0.065, s) * (1.0 + 0.5 * pow(1.0 - s, 4.0)))
		_begin()
		_tube(path, radii, 9)
		# La branche montante, qui fait la charnière.
		_tube([path[1], path[0] + up * r0 * 0.24 - dir * r0 * 0.05], [r0 * 0.11, r0 * 0.055], 8)
		jaws.append(_add(i, hinge, Basis(), _start[i] + _span[i] * 0.65, _span[i] * 0.45))


# --- Maillage ---


func _begin() -> void:
	_verts = PackedVector3Array()
	_norms = PackedVector3Array()
	_uvs = PackedVector2Array()
	_index = PackedInt32Array()


func _add(bone: int, origin: Vector3, basis: Basis, start: float, dur: float) -> Piece:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _verts
	arrays[Mesh.ARRAY_NORMAL] = _norms
	arrays[Mesh.ARRAY_TEX_UV] = _uvs
	arrays[Mesh.ARRAY_INDEX] = _index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var piece := Piece.new()
	piece.node = MeshInstance3D.new()
	piece.node.mesh = mesh
	piece.node.material_override = _material
	piece.node.visible = false
	piece.bone = bone
	piece.start = start
	piece.dur = maxf(dur, 0.01)
	var holder := BoneAttachment3D.new()
	_skeleton.add_child(holder)
	holder.bone_name = _skeleton.get_bone_name(bone)
	var inverse := _skeleton.get_bone_global_rest(bone).affine_inverse()
	piece.basis = inverse.basis * basis
	piece.origin = inverse * origin
	piece.node.transform = Transform3D(piece.basis, piece.origin)
	holder.add_child(piece.node)
	pieces.append(piece)
	return piece


func _ball(at: Vector3, radius: float) -> void:
	var path: Array = []
	var radii: Array = []
	for k in 6:
		var a := PI * k / 5.0
		path.append(at - Vector3(0, cos(a) * radius, 0))
		radii.append(maxf(sin(a), 0.04) * radius)
	_tube(path, radii, 10)


## Tube à section elliptique le long d'un chemin, bouts fermés. `flat` écrase la section sur la
## direction `up` (ou le second axe du repère).
func _tube(path: Array, radii: Array, sides: int, flat := 1.0, up := Vector3.ZERO) -> void:
	var count := path.size()
	var first := _verts.size()
	var normal := up
	for k in count:
		var tangent: Vector3 = path[mini(k + 1, count - 1)] - path[maxi(k - 1, 0)]
		tangent = tangent.normalized() if tangent.length() > 0.00001 else Vector3.UP
		if normal == Vector3.ZERO or absf(normal.dot(tangent)) > 0.98:
			normal = Vector3.FORWARD if absf(tangent.z) < 0.9 else Vector3.RIGHT
		normal = (normal - tangent * normal.dot(tangent)).normalized()
		var across := tangent.cross(normal)
		# La pente du rayon penche la normale.
		var step: float = maxf(
			path[mini(k + 1, count - 1)].distance_to(path[maxi(k - 1, 0)]), 0.0001
		)
		var slope: float = (radii[mini(k + 1, count - 1)] - radii[maxi(k - 1, 0)]) / step
		for j in sides + 1:
			var a := TAU * j / sides
			var out := normal * cos(a) * flat + across * sin(a)
			var face := (normal * cos(a) / flat + across * sin(a)).normalized()
			_verts.append(path[k] + out * radii[k])
			_norms.append((face - tangent * slope).normalized())
			_uvs.append(Vector2(float(j) / sides, float(k) / (count - 1)))
	for k in count - 1:
		for j in sides:
			var a := first + k * (sides + 1) + j
			var b := a + sides + 1
			_index.append_array([a, b, a + 1, a + 1, b, b + 1])
	# Bouchons.
	for end: int in [0, count - 1]:
		var next := 1 if end == 0 else count - 2
		var way: Vector3 = (path[end] - path[next]).normalized()
		var hub := _verts.size()
		_verts.append(path[end] + way * radii[end] * 0.5)
		_norms.append(way)
		_uvs.append(Vector2(0.0, 0.0 if end == 0 else 1.0))
		var ring := first + end * (sides + 1)
		for j in sides:
			_index.append_array([hub, ring + j, ring + j + 1])
