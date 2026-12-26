extends RefCounted
## Toutes les ailes d'un corps : une nappe par aile (`veil_cloth.gd`), l'air et l'eau qu'elles
## sentent, et les os de rendu qui font ployer les rayons dans la peau.

const Plan := preload("body_plan.gd")
const Motor := preload("motor.gd")
const Rig := preload("rig.gd")
const Cloth := preload("veil_cloth.gd")
## Rangs où un rayon peut ployer : quatre os de rendu, dont un joint au pli transversal.
const JOINTS := [0, 3, 5, 7, 9]
## Peaux d'ailées gardées, la plus anciennement servie sort la première.
const KEPT := 12

## Os de la peau une fois les rayons servis, par espèce : le calcul fige l'image, et deux bêtes de
## la même recette ont le même résultat. La clé est faite de tout ce qu'il lit (`_key`).
static var _kept := {}
static var _closing := false
static var _watched_exit := false

var cloths: Array[Cloth] = []
## Premier os de rendu de chaque rayon, par aile.
var first_bone := 0
var origin := Vector3.ZERO
## Eau retenue par les voiles, de 0 à 1.
var soak := 0.0
## Durée de la dernière résolution de toutes les nappes, en millisecondes.
var cost := 0.0
var _plan: Plan
var _travel := Vector3.ZERO
var _push := Vector3.ZERO
## Un seul rayon physique, réutilisé par tous les rayons d'aile.
var _ray := PhysicsRayQueryParameters3D.new()


func setup(plan: Plan, rig: Rig, blocks: Array) -> void:
	_plan = plan
	first_bone = plan.bones.size()
	for state in rig.wings.folds:
		var mine: Array = []
		for r in state.wing.rays.size() - 1:
			for block: Dictionary in blocks:
				if (
					block["start"] in state.wing.rays[r]
					and block["end_pin"] in state.wing.rays[r + 1]
				):
					mine.append(block)
		for block: Dictionary in blocks:
			if block["start"] == state.wing.spar[0]:
				mine.append(block)
		if mine.size() != state.wing.rays.size():
			push_error("VeilRig: wing sheet does not match its rays")
			continue
		var cloth := Cloth.new()
		cloth.setup(plan, rig.flesh, state, mine)
		for other in cloths:
			# `folds` va de l'avant vers l'arrière : l'aile de devant se couche sur celle-ci.
			if (
				other.fold.wing.side == state.wing.side
				and other.fold.wing.pair == state.wing.pair - 1
			):
				other.below = cloth
		cloths.append(cloth)


## Après un déplacement forcé, le squelette de calcul est neuf : on le relit.
func rebind(rig: Rig) -> void:
	for i in cloths.size():
		cloths[i].rebind(rig.flesh, rig.wings.folds[i])


func panels() -> int:
	var sum := 0
	for cloth in cloths:
		sum += cloth.panels
	return sum


func advance(
	rig: Rig,
	motor: Motor,
	wind: Vector3,
	rain: float,
	bed: float,
	space: PhysicsDirectSpaceState3D,
	delta: float
) -> void:
	if cloths.is_empty():
		return
	var center := rig.shown[_plan.trunk[-1]].origin
	var jump := center - origin
	var speed := jump / maxf(delta, 0.001)
	if jump.length() > 1.5:
		speed = _travel
	# Le corps freine ou saute : la toile, elle, continue.
	_push = _push.lerp(((_travel - speed) / maxf(delta, 0.001)).limit_length(28.0), 0.45)
	_travel = speed
	origin = center
	var afloat := motor.swimming or motor.under
	soak = move_toward(soak, 1.0 if afloat else rain, delta * (3.0 if afloat else 0.06))
	var fluid := wind - speed
	if afloat:
		fluid = -speed * 2.5
	for i in cloths.size():
		var cloth := cloths[i]
		cloth.air = fluid * lerpf(1.0, 0.35, cloth.fold.fan)
		cloth.push = _push * 0.6
		cloth.soak = soak
		# Freiner gonfle la toile comme une charge de plus.
		cloth.load = motor.load + 0.9 * motor.brake if motor.flying else 0.0
		cloth.speed = motor.airspeed if motor.flying else 0.0
		cloth.aim(rig.shown, center, jump)
		if afloat:
			# La surface de l'eau arrête les rayons de collision : dans l'eau, seul le fond compte.
			cloth.floors.fill(bed)
		else:
			_feel_ground(cloth, space)
	var start := Time.get_ticks_usec()
	if cloths.any(func(cloth: Cloth) -> bool: return cloth.on_rust()):
		# Le pont ne répond qu'au fil principal : une aile après l'autre, l'arrière d'abord.
		for i in range(cloths.size() - 1, -1, -1):
			cloths[i].solve(delta)
	else:
		_solve_apart(delta)
	cost = (Time.get_ticks_usec() - start) * 0.001


## Un côté du corps par tâche, de l'arrière vers l'avant : l'aile du dessous d'abord.
func _solve_apart(delta: float) -> void:
	var step := func(side: int) -> void:
		for i in range(cloths.size() - 1, -1, -1):
			if (cloths[i].fold.wing.side > 0) == (side == 1):
				cloths[i].solve(delta)
	var task := WorkerThreadPool.add_group_task(step, 2, -1, true)
	WorkerThreadPool.wait_for_group_task_completion(task)


## Le sol sous le pli et sous le bout de chaque rayon.
func _feel_ground(cloth: Cloth, space: PhysicsDirectSpaceState3D) -> void:
	for k in cloth.rays * 2:
		var row := (k / 2) * Cloth.ROWS + (Cloth.HINGE if k % 2 == 0 else Cloth.ROWS - 1)
		var tip := cloth._aim[row] + cloth.origin
		# D'au-dessus du relief (voir `Rig.CAST_REACH`) : le bout visé peut être déjà dessous.
		_ray.from = tip + Vector3.UP * Rig.CAST_REACH
		_ray.to = tip + Vector3.DOWN * 2.0
		var hit := space.intersect_ray(_ray)
		cloth.floors[k] = hit.position.y if hit else -INF


func texels() -> PackedVector4Array:
	var places := PackedVector4Array()
	var pleats := PackedVector4Array()
	for cloth in cloths:
		var half := cloth.sheet.size() / 2
		places.append_array(cloth.sheet.slice(0, half))
		pleats.append_array(cloth.sheet.slice(half))
	places.append_array(pleats)
	return places


func faults() -> Dictionary:
	var worst := {}
	for cloth in cloths:
		var own := cloth.faults()
		for key: String in own:
			worst[key] = maxf(worst.get(key, 0.0), own[key])
	return worst


## Croisements entre deux ailes : combien de tronçons de rayon percent l'étoffe d'une autre.
## Lent, réservé aux essais.
func crossings() -> int:
	var found := 0
	for a in cloths:
		for b in cloths:
			if a != b:
				found += _pierced(a, b)
	return found


func _pierced(a: Cloth, b: Cloth) -> int:
	var found := 0
	for k in a.rays:
		for i in Cloth.ROWS - 1:
			var from := a.ray[k * Cloth.ROWS + i]
			var to := a.ray[k * Cloth.ROWS + i + 1]
			var hit := false
			for p in b.panels:
				for r in Cloth.ROWS - 1:
					for c in Cloth.COLS - 1:
						var n := (p * Cloth.ROWS + r) * Cloth.COLS + c
						var q := [
							b._at[n], b._at[n + 1], b._at[n + Cloth.COLS], b._at[n + Cloth.COLS + 1]
						]
						if from.distance_squared_to(q[0]) > 0.16:
							continue
						hit = (
							hit
							or (
								Geometry3D.segment_intersects_triangle(from, to, q[0], q[1], q[2])
								!= null
							)
						)
						hit = (
							hit
							or (
								Geometry3D.segment_intersects_triangle(from, to, q[1], q[3], q[2])
								!= null
							)
						)
			found += 1 if hit else 0
	return found


# --- Rayons dans la peau ---


## Ajoute quatre os de rendu par rayon et leur confie la peau du rayon.
func add_bones(skeleton: Skeleton3D, skin: Dictionary) -> void:
	var rays: Array[PackedInt32Array] = []
	var firsts := PackedInt32Array()
	var lengths := PackedFloat32Array()
	for w in cloths.size():
		var wing := cloths[w].fold.wing
		for r in wing.rays.size():
			var chain := wing.rays[r]
			var base := skeleton.get_bone_count()
			rays.append(chain)
			firsts.append(base)
			lengths.append(cloths[w].fold.length[r])
			for k in JOINTS.size() - 1:
				skeleton.add_bone("rayon_%d_%d_%d" % [w, r, k])
				var from := _rest_point(
					chain, float(JOINTS[k]) / (Cloth.ROWS - 1), cloths[w].fold.length[r]
				)
				var way := _plan.bones[chain[0 if k < 2 else -1]]
				skeleton.set_bone_rest(base + k, Transform3D(way.rest.basis, from))
	if rays.is_empty() or skin.is_empty():
		return
	var heads := PackedVector3Array()
	var tails := PackedVector3Array()
	for bone in _plan.bones:
		heads.append(bone.head)
		tails.append(bone.tail)
	# Tout ce que lit le calcul : la peau (donc la recette, aperçu ou cuit), le plan, les rayons.
	var given := [
		skin["vertices"], skin["bones"], skin["weights"], heads, tails, rays, firsts, lengths
	]
	var key := given.map(func(part: Variant) -> int: return hash(part))
	var bones := PackedInt32Array()
	if _kept.has(key):
		bones = _kept[key]
	else:
		bones = _seat_skin.callv(given)
	_keep(key, bones)
	# Une copie : le tableau gardé n'est jamais donné.
	skin["bones"] = bones.duplicate()


static func _keep(key: Array, bones: PackedInt32Array) -> void:
	if _closing:
		return
	if not _watched_exit:
		_watched_exit = true
		(Engine.get_main_loop() as SceneTree).root.tree_exiting.connect(_close)
	_kept.erase(key)
	while _kept.size() >= KEPT:
		_kept.erase(_kept.keys()[0])
	_kept[key] = bones


static func _close() -> void:
	_closing = true
	_kept.clear()


## Os de la peau, chaque sommet d'un rayon confié à son os de rendu, dans un tableau neuf. `heads`
## et `tails` : tous les os du plan. Par rayon : ses os, son premier os de rendu, sa longueur. Le
## pont calcule s'il porte `wing_bones` et accepte ces entrées ; sinon, le même calcul ici.
static func _seat_skin(
	points: PackedVector3Array,
	bones: PackedInt32Array,
	weights: PackedFloat32Array,
	heads: PackedVector3Array,
	tails: PackedVector3Array,
	rays: Array[PackedInt32Array],
	firsts: PackedInt32Array,
	lengths: PackedFloat32Array
) -> PackedInt32Array:
	if ClassDB.class_has_method("CreatureBody", "wing_bones"):
		var made: PackedInt32Array = ClassDB.class_call_static(
			"CreatureBody",
			"wing_bones",
			points,
			bones,
			weights,
			heads,
			tails,
			rays,
			firsts,
			lengths,
			PackedInt32Array(JOINTS)
		)
		if not made.is_empty():
			return made
		push_warning("VeilRig: the bridge refused the wing bones, GDScript seats them")
	return _seat_here(points, bones.duplicate(), weights, heads, tails, rays, firsts, lengths)


## Le repli de `_seat_skin` ; écrit dans `bones` et le rend.
static func _seat_here(
	points: PackedVector3Array,
	bones: PackedInt32Array,
	weights: PackedFloat32Array,
	heads: PackedVector3Array,
	tails: PackedVector3Array,
	rays: Array[PackedInt32Array],
	firsts: PackedInt32Array,
	lengths: PackedFloat32Array
) -> PackedInt32Array:
	# Par os du corps : son rayon (-1, aucun), son sens, sa longueur.
	var owner := PackedInt32Array()
	owner.resize(heads.size())
	owner.fill(-1)
	var ways := PackedVector3Array()
	var longs := PackedFloat32Array()
	for i in heads.size():
		ways.append((tails[i] - heads[i]).normalized())
		longs.append(heads[i].distance_to(tails[i]))
	for r in rays.size():
		for i in rays[r]:
			owner[i] = r
	for v in points.size():
		var last := -1
		var seated := 0
		for slot in range(v * 4, v * 4 + 4):
			if weights[slot] <= 0.0 or bones[slot] >= owner.size():
				continue
			var r := owner[bones[slot]]
			if r < 0:
				continue
			# Deux os du même rayon : le sommet a la même place le long de ce rayon.
			if r != last:
				last = r
				var seat := _seat(rays[r], points[v], lengths[r], heads, ways, longs)
				seat *= Cloth.ROWS - 1
				var k := 0
				while k < JOINTS.size() - 2 and seat > JOINTS[k + 1]:
					k += 1
				seated = firsts[r] + k
			bones[slot] = seated
	return bones


static func _seat(
	chain: PackedInt32Array,
	point: Vector3,
	length: float,
	heads: PackedVector3Array,
	ways: PackedVector3Array,
	longs: PackedFloat32Array
) -> float:
	var best := 0.0
	var gap := INF
	var before := 0.0
	for i in chain:
		var t := clampf((point - heads[i]).dot(ways[i]), 0.0, longs[i])
		var away := point.distance_squared_to(heads[i] + ways[i] * t)
		if away < gap:
			gap = away
			best = before + t
		before += longs[i]
	return best / length


func _rest_point(chain: PackedInt32Array, s: float, length: float) -> Vector3:
	var left := s * length
	for i in chain:
		var bone := _plan.bones[i]
		if left <= bone.length() + 0.0001:
			return bone.head + bone.direction() * left
		left -= bone.length()
	return _plan.bones[chain[-1]].tail


func write_bones(skeleton: Skeleton3D, rig: Rig, at: Vector3) -> void:
	var bone := first_bone
	for cloth in cloths:
		if not cloth._born:
			bone += cloth.rays * (JOINTS.size() - 1)
			continue
		for r in cloth.rays:
			var guide := rig.shown[cloth.fold.wing.rays[r][0]].basis
			for k in JOINTS.size() - 1:
				var a := cloth.ray[r * Cloth.ROWS + JOINTS[k]]
				var b := cloth.ray[r * Cloth.ROWS + JOINTS[k + 1]]
				var way := (b - a).normalized()
				if guide.y.dot(way) < -0.999:
					way = (way + guide.x * 0.05).normalized()
				guide = Basis(Quaternion(guide.y.normalized(), way)) * guide
				skeleton.set_bone_pose_position(bone, a + cloth.origin - at)
				skeleton.set_bone_pose_rotation(bone, guide.get_rotation_quaternion())
				# Aile fermée, le rayon se ramasse et s'affine : sa peau suit, rien ne dépasse.
				var rest: float = (
					cloth.fold.length[r] * (JOINTS[k + 1] - JOINTS[k]) / (Cloth.ROWS - 1)
				)
				var thin := lerpf(1.0, 0.55, cloth.fold.fan)
				skeleton.set_bone_pose_scale(
					bone, Vector3(thin, clampf(a.distance_to(b) / rest, 0.3, 1.1), thin)
				)
				bone += 1
