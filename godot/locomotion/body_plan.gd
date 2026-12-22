extends RefCounted
## Description de corps proche d'une recette de `creature_core` (segments en arbre, longueurs en
## millimètres, attache de 0 à 255, membres dédoublés par symétrie), puis lecture de cette
## description : colonne, cou, tête, queue, pattes, bras. Rien n'est nommé dans la recette, tout
## est déduit de la géométrie, comme le fera le vrai squelette de `creature_mesh`.
##
## Repère : +Z vers l'avant, +Y vers le haut, +X vers la gauche. L'axe Y de chaque os le suit.

enum Kind { AXIS, LIMB }


class Bone:
	var parent := -1
	var kind := Kind.AXIS
	var source := 0
	## 0 sur l'axe, 1 à gauche (+X), -1 pour la copie reflétée.
	var side := 0
	var head := Vector3.ZERO
	var tail := Vector3.ZERO
	var radius_head := 0.1
	var radius_tail := 0.1
	var rest := Transform3D.IDENTITY

	func length() -> float:
		return head.distance_to(tail)

	func direction() -> Vector3:
		return (tail - head).normalized()


class Leg:
	var bones := PackedInt32Array()
	var upper := -1
	var lower := -1
	## -1 quand la patte n'a pas de métapode (patte étalée d'arthropode).
	var metapod := -1
	var paw := -1
	var side := 1
	var girdle := 0
	## Point d'appui au repos : l'articulation des doigts.
	var contact := Vector3.ZERO
	var pole := Vector3.ZERO
	var reach := 1.0
	## Portée utile : os longs presque tendus, métapode encore incliné.
	var safe_reach := 1.0


class Girdle:
	## Os de l'axe qui porte la paire, et point d'attache au repos.
	var bone := 0
	var point := Vector3.ZERO
	## Hauteur debout : celle de la recette, abaissée si les pattes seraient tendues.
	var stand := 1.0
	var legs := PackedInt32Array()


var title := ""
var bones: Array[Bone] = []
var trunk := PackedInt32Array()
var neck := PackedInt32Array()
var head := -1
var tail := PackedInt32Array()
var legs: Array[Leg] = []
var arms: Array[PackedInt32Array] = []
var girdles: Array[Girdle] = []
## Milieu des ceintures au repos : c'est lui que suit la position donnée par la simulation.
var center := Vector3.ZERO
var hip_height := 1.0
var tint_back := Color.DIM_GRAY
var tint_belly := Color.GRAY
var tint_mark := Color.BLACK

var _segments: Array[Dictionary] = []


static func biped() -> RefCounted:
	var plan := new()
	plan.title = "deux pattes"
	plan.tint_back = Color(0.20, 0.15, 0.10)
	plan.tint_belly = Color(0.52, 0.42, 0.30)
	plan.tint_mark = Color(0.06, 0.05, 0.045)
	var hips: int = plan._axis(-1, 0, Vector3(0, 0.10, 1), 420, 215, 235)
	var back: int = plan._axis(hips, 255, Vector3(0, 0.22, 1), 360, 235, 225)
	var chest: int = plan._axis(back, 255, Vector3(0, 0.42, 1), 340, 225, 165)
	var nape := chest
	for step: Array in [[1.1, 205, 150, 118], [1.7, 200, 118, 98], [1.5, 190, 98, 88]]:
		nape = plan._axis(nape, 255, Vector3(0, step[0], 1), step[1], step[2], step[3])
	plan._axis(nape, 255, Vector3(0, -0.16, 1), 400, 118, 48)
	plan._tail(hips, 8, 235, 180, 14, 0.06)
	var thigh: int = plan._limb(hips, 110, Vector3(0.10, -1, 0.42), 520, 170, 88)
	var shin: int = plan._limb(thigh, 255, Vector3(-0.02, -1, -0.62), 540, 92, 50)
	var meta: int = plan._limb(shin, 255, Vector3(-0.04, -1, 0.34), 360, 50, 44)
	plan._limb(meta, 255, Vector3(0.04, -0.04, 1), 215, 48, 26)
	var arm: int = plan._limb(chest, 130, Vector3(0.18, -1, -0.10), 230, 62, 40)
	var fore: int = plan._limb(arm, 255, Vector3(-0.05, -0.55, 1), 210, 40, 24)
	plan._limb(fore, 255, Vector3(-0.1, -0.7, 0.8), 90, 25, 12)
	plan._build()
	return plan


static func quadruped() -> RefCounted:
	var plan := new()
	plan.title = "quatre pattes"
	plan.tint_back = Color(0.24, 0.20, 0.15)
	plan.tint_belly = Color(0.58, 0.50, 0.38)
	plan.tint_mark = Color(0.10, 0.075, 0.055)
	var hips: int = plan._axis(-1, 0, Vector3(0, 0.30, 1), 330, 205, 232)
	var loin: int = plan._axis(hips, 255, Vector3(0, 0.10, 1), 300, 232, 228)
	var ribs: int = plan._axis(loin, 255, Vector3(0, -0.08, 1), 330, 228, 278)
	var chest: int = plan._axis(ribs, 255, Vector3(0, 0.02, 1), 330, 278, 222)
	var nape := chest
	for step: Array in [[0.36, 200, 214, 166], [0.8, 200, 166, 134], [0.75, 190, 132, 118]]:
		nape = plan._axis(nape, 255, Vector3(0, step[0], 1), step[1], step[2], step[3])
	plan._axis(nape, 255, Vector3(0, -0.34, 1), 430, 142, 62)
	plan._tail(hips, 7, 165, 105, 14, -0.08)
	# Derrière : le genou pointe vers l'avant sous le ventre, le jarret vers l'arrière. Devant :
	# le coude pointe vers l'arrière, haut contre la poitrine, et l'avant-bras tombe droit.
	var thigh: int = plan._limb(hips, 90, Vector3(0.10, -1, 0.72), 440, 165, 84)
	var shin: int = plan._limb(thigh, 255, Vector3(0.0, -1, -0.78), 460, 84, 46)
	var meta: int = plan._limb(shin, 255, Vector3(-0.02, -1, 0.10), 280, 47, 42)
	plan._limb(meta, 255, Vector3(0.03, -0.05, 1), 130, 50, 34)
	var shoulder: int = plan._limb(chest, 120, Vector3(0.10, -1, -0.68), 390, 145, 74)
	var fore: int = plan._limb(shoulder, 255, Vector3(-0.02, -1, 0.16), 540, 72, 46)
	var wrist: int = plan._limb(fore, 255, Vector3(-0.02, -1, 0.30), 170, 46, 42)
	plan._limb(wrist, 255, Vector3(0.03, -0.05, 1), 135, 52, 34)
	plan._build()
	return plan


static func hexapod() -> RefCounted:
	var plan := new()
	plan.title = "six pattes"
	plan.tint_back = Color(0.11, 0.15, 0.14)
	plan.tint_belly = Color(0.38, 0.40, 0.32)
	plan.tint_mark = Color(0.30, 0.20, 0.09)
	var last: int = plan._axis(-1, 0, Vector3(0, 0.05, 1), 330, 190, 235)
	var first := last
	var ribs := PackedInt32Array([last])
	for step: Array in [[0.04, 330, 235, 250], [0.02, 330, 250, 235], [0.0, 320, 235, 180]]:
		last = plan._axis(last, 255, Vector3(0, step[0], 1), step[1], step[2], step[3])
		ribs.append(last)
	last = plan._axis(last, 255, Vector3(0, 0.22, 1), 170, 175, 140)
	last = plan._axis(last, 255, Vector3(0, 0.12, 1), 160, 140, 130)
	plan._axis(last, 255, Vector3(0, -0.12, 1), 400, 165, 78)
	plan._tail(first, 9, 180, 155, 12, 0.12)
	for pair: Array in [[ribs[0], 100, -0.42], [ribs[2], 0, 0.0], [ribs[3], 130, 0.42]]:
		var upper: int = plan._limb(pair[0], pair[1], Vector3(1, 0.40, pair[2]), 430, 105, 62)
		var lower: int = plan._limb(upper, 255, Vector3(0.42, -1, pair[2] * 0.4), 740, 66, 34)
		plan._limb(lower, 255, Vector3(0.75, -0.05, 0.55 + pair[2]), 125, 38, 20)
	plan._build()
	return plan


func _axis(parent: int, attach: int, dir: Vector3, length: int, r0: int, r1: int) -> int:
	return _add(Kind.AXIS, parent, attach, dir, length, r0, r1)


func _limb(parent: int, attach: int, dir: Vector3, length: int, r0: int, r1: int) -> int:
	return _add(Kind.LIMB, parent, attach, dir, length, r0, r1)


func _tail(parent: int, count: int, length: int, r0: int, r1: int, rise: float) -> void:
	var last := parent
	for i in count:
		var a := int(lerpf(r0, r1, pow(float(i) / count, 0.8)))
		var b := int(lerpf(r0, r1, pow(float(i + 1) / count, 0.8)))
		var droop := rise - 0.008 * i
		last = _axis(last, 0 if i == 0 else 255, Vector3(0, droop, -1), length, a, b)


func _add(kind: Kind, parent: int, attach: int, dir: Vector3, length: int, r0: int, r1: int) -> int:
	(
		_segments
		. append(
			{
				"kind": kind,
				"parent": parent,
				"attach": attach / 255.0,
				"dir": dir.normalized(),
				"length": length * 0.001,
				"r0": r0 * 0.001,
				"r1": r1 * 0.001,
			}
		)
	)
	return _segments.size() - 1


func _build() -> void:
	_place()
	_settle_on_ground()
	_read_axis()
	_read_limbs()


func _place() -> void:
	# copies[segment] = os original, puis os reflété s'il existe.
	var copies: Array[PackedInt32Array] = []
	for i in _segments.size():
		var s := _segments[i]
		var own := PackedInt32Array()
		var from_axis: bool = s.parent >= 0 and _segments[s.parent].kind == Kind.AXIS
		for side: int in [0] if s.kind == Kind.AXIS else [1, -1]:
			var bone := Bone.new()
			bone.kind = s.kind
			bone.source = i
			bone.side = side
			bone.radius_head = s.r0
			bone.radius_tail = s.r1
			var dir: Vector3 = s.dir
			if side < 0:
				dir.x = -dir.x
			if s.parent >= 0:
				var parents := copies[s.parent]
				bone.parent = parents[1] if side < 0 and parents.size() > 1 else parents[0]
				var p := bones[bone.parent]
				bone.head = p.head.lerp(p.tail, s.attach)
				if side != 0 and from_axis:
					# Un membre naît sur le flanc, pas au centre du corps.
					var flank := lerpf(p.radius_head, p.radius_tail, s.attach)
					bone.head += Vector3(side * maxf(flank - s.r0 * 0.30, flank * 0.60), 0, 0)
					bone.head.y -= flank * 0.12
			bone.tail = bone.head + dir * s.length
			own.append(bones.size())
			bones.append(bone)
		copies.append(own)


func _settle_on_ground() -> void:
	var lowest := INF
	for bone in bones:
		if bone.kind == Kind.LIMB:
			lowest = minf(lowest, bone.head.y - bone.radius_head)
	for bone in bones:
		bone.head.y -= lowest
		bone.tail.y -= lowest
		bone.rest = Transform3D(Basis(Quaternion(Vector3.UP, bone.direction())), bone.head)


func _read_axis() -> void:
	# La tête est le bout d'axe le plus en avant, la queue le plus en arrière.
	var front := 0
	var rear := 0
	for i in bones.size():
		if bones[i].kind == Kind.AXIS:
			if bones[i].tail.z > bones[front].tail.z:
				front = i
			if bones[i].tail.z < bones[rear].tail.z:
				rear = i
	var spine := _path_from_root(front)
	var last_loaded := 0
	for bone in bones:
		if bone.kind == Kind.LIMB and bones[bone.parent].kind == Kind.AXIS:
			last_loaded = maxi(last_loaded, spine.find(bone.parent))
	head = front
	for i in spine.size() - 1:
		if i <= last_loaded:
			trunk.append(spine[i])
		else:
			neck.append(spine[i])
	if rear != 0:
		tail = _path_from_root(rear).slice(1)


func _path_from_root(at: int) -> PackedInt32Array:
	var path := PackedInt32Array()
	while at >= 0:
		path.append(at)
		at = bones[at].parent
	path.reverse()
	return path


func _read_limbs() -> void:
	var chains: Array[PackedInt32Array] = []
	for i in bones.size():
		if bones[i].kind == Kind.LIMB and bones[bones[i].parent].kind == Kind.AXIS:
			var chain := PackedInt32Array([i])
			var at := i
			while at >= 0:
				at = _limb_child(at)
				if at >= 0:
					chain.append(at)
			chains.append(chain)
	var standing := chains.filter(
		func(chain: PackedInt32Array) -> bool:
			var tip := bones[chain[-1]]
			return tip.head.y - tip.radius_head < 0.1
	)
	for chain in chains:
		if not standing.has(chain):
			arms.append(chain)
	# De l'arrière vers l'avant : l'ordre des paires fait la vague de l'allure.
	standing.sort_custom(
		func(a: PackedInt32Array, b: PackedInt32Array) -> bool:
			var za := bones[a[0]].head.z
			var zb := bones[b[0]].head.z
			return (
				za < zb - 0.001 or (absf(za - zb) <= 0.001 and bones[a[0]].side > bones[b[0]].side)
			)
	)
	for chain: PackedInt32Array in standing:
		_add_leg(chain)
	hip_height = 0.0
	for leg in legs:
		hip_height += bones[leg.upper].head.y / legs.size()
	for girdle in girdles:
		center += girdle.point / girdles.size()


func _add_leg(chain: PackedInt32Array) -> void:
	var leg := Leg.new()
	leg.bones = chain
	leg.upper = chain[0]
	leg.lower = chain[1]
	leg.paw = chain[-1]
	leg.metapod = chain[2] if chain.size() > 3 else -1
	leg.side = bones[leg.upper].side
	leg.contact = bones[leg.paw].head
	var hip := bones[leg.upper].head
	var knee := bones[leg.upper].tail
	var ankle := bones[leg.lower].tail
	var line := (ankle - hip).normalized()
	leg.pole = ((knee - hip) - line * (knee - hip).dot(line)).normalized()
	leg.reach = bones[leg.upper].length() + bones[leg.lower].length()
	leg.safe_reach = leg.reach * 0.97
	if leg.metapod >= 0:
		leg.reach += bones[leg.metapod].length()
		leg.safe_reach += bones[leg.metapod].length() * 0.8
	if girdles.is_empty() or legs[girdles[-1].legs[0]].side == leg.side:
		var girdle := Girdle.new()
		girdle.bone = bones[leg.upper].parent
		girdle.point = Vector3(0, hip.y, hip.z)
		var bent := (bones[leg.upper].length() + bones[leg.lower].length()) * 0.93
		var side_step := Vector2(ankle.x - hip.x, ankle.z - hip.z).length()
		var below := ankle.y - leg.contact.y + bones[leg.paw].radius_head
		girdle.stand = minf(hip.y, sqrt(maxf(bent * bent - side_step * side_step, 0.01)) + below)
		girdles.append(girdle)
	leg.girdle = girdles.size() - 1
	girdles[-1].legs.append(legs.size())
	legs.append(leg)


func _limb_child(at: int) -> int:
	for i in range(at + 1, bones.size()):
		if bones[i].parent == at:
			return i
	return -1
