extends RefCounted
## Peau de preuve : tubes à profil musclé, pondérés sur deux ou trois os. Le jeu habillera les
## mêmes os avec le maillage de `creature_mesh` ; ici, il faut seulement lire le mouvement.

const Plan := preload("body_plan.gd")
const SIDES := 22

var _plan: Plan
var _tool: SurfaceTool
var _count := 0
## Os dont le tonus gonfle ce sommet, et gonflement en mètres à plein effort.
var _muscle := Vector2.ZERO


static func build(plan: Plan) -> ArrayMesh:
	var skin := new()
	return skin._build(plan)


func _build(plan: Plan) -> ArrayMesh:
	_plan = plan
	_tool = SurfaceTool.new()
	_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	_tool.set_custom_format(0, SurfaceTool.CUSTOM_RGB_FLOAT)
	_axis_tube()
	for leg in plan.legs:
		_limb_tube(leg.bones, true)
		_toes(leg)
	for arm in plan.arms:
		_limb_tube(arm, false)
	_tool.generate_normals()
	var mesh := _tool.commit()
	_tool = SurfaceTool.new()
	_count = 0
	_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	_eyes()
	_tool.commit(mesh)
	return mesh


## Une rangée : centre, demi-axes largeur et hauteur, repère, os et poids.
func _ring(
	at: Vector3, wide: Vector3, tall: Vector3, belly: float, link: Array, coat: Color
) -> void:
	for s in SIDES + 1:
		var angle := TAU * s / SIDES
		var c := cos(angle)
		var up := sin(angle)
		var offset := wide * c + tall * up * (1.0 if up > 0.0 else belly)
		_vertex(at + offset, link, coat, Vector2(float(s) / SIDES, up))


func _vertex(at: Vector3, link: Array, coat: Color, uv: Vector2) -> void:
	_tool.set_smooth_group(0)
	_tool.set_uv(uv)
	_tool.set_uv2(_muscle)
	_tool.set_color(coat)
	_tool.set_custom(0, Color(at.x, at.y, at.z))
	_count += 1
	_tool.set_bones(link[0])
	_tool.set_weights(link[1])
	_tool.add_vertex(at)


func _stitch(first: int, rings: int) -> void:
	var row := SIDES + 1
	for r in rings - 1:
		for s in SIDES:
			var a := first + r * row + s
			for corner: int in [a, a + row, a + 1, a + 1, a + row, a + row + 1]:
				_tool.add_index(corner)


func _axis_tube() -> void:
	# De la pointe de la queue au museau, en un seul tube continu.
	var chain := _plan.tail.duplicate()
	chain.reverse()
	var backwards := chain.size()
	chain.append_array(_plan.trunk)
	chain.append_array(_plan.neck)
	var knots: Array[Dictionary] = []
	for k in chain.size():
		var bone := _plan.bones[chain[k]]
		var reverse := k < backwards
		(
			knots
			. append(
				{
					"from": bone.tail if reverse else bone.head,
					"to": bone.head if reverse else bone.tail,
					"r0": bone.radius_tail if reverse else bone.radius_head,
					"r1": bone.radius_head if reverse else bone.radius_tail,
					"bone": chain[k],
				}
			)
		)
	# La queue prolonge la croupe au lieu d'y être plantée.
	if backwards > 1:
		var rump: float = _plan.bones[_plan.trunk[0]].radius_head * 0.97
		knots[backwards - 1].r1 = rump
		for j in mini(3, backwards - 1):
			var size: float = lerpf(knots[backwards - 1 - j].r0, rump, [0.62, 0.30, 0.10][j])
			knots[backwards - 1 - j].r0 = size
			knots[backwards - 2 - j].r1 = size
	var skull := _plan.bones[_plan.head]
	knots.append(
		{
			"from": skull.head,
			"to": skull.tail,
			"r0": skull.radius_head,
			"r1": skull.radius_tail,
			"bone": _plan.head
		}
	)
	var rings := 0
	for k in knots.size():
		var parts := 16 if k == knots.size() - 1 else 6
		for p in parts + (1 if k == knots.size() - 1 else 0):
			_axis_ring(knots, k, float(p) / parts, backwards)
			rings += 1
	_stitch(0, rings)


func _axis_ring(knots: Array[Dictionary], k: int, t: float, tail_count: int) -> void:
	var knot := knots[k]
	var before: Vector3 = knots[k - 1].from if k > 0 else knot.from * 2.0 - knot.to
	var after: Vector3 = knots[k + 1].to if k < knots.size() - 1 else knot.to * 2.0 - knot.from
	var at: Vector3 = knot.from.cubic_interpolate(knot.to, before, after, t)
	var next: Vector3 = knot.from.cubic_interpolate(knot.to, before, after, minf(t + 0.05, 1.05))
	var along: Vector3 = (next - at).normalized()
	# Rayon en courbe continue, pour que le cou ne montre pas de cran à chaque vertèbre.
	var r0_before: float = knots[k - 1].r0 if k > 0 else knot.r0
	var r1_after: float = knots[k + 1].r1 if k < knots.size() - 1 else knot.r1
	var r: float = lerpf(knot.r0, knot.r1, t)
	if k > 0 and k < knots.size() - 2:
		r = cubic_interpolate(knot.r0, knot.r1, r0_before, r1_after, t)
	var is_head := k == knots.size() - 1
	var in_trunk := k >= tail_count and k < tail_count + _plan.trunk.size()
	var wide := r * 0.86
	var tall := r
	var belly := 1.0
	var chest := 0.0
	if in_trunk:
		var span := (k - tail_count + t) / _plan.trunk.size()
		chest = sin(PI * span)
		belly = lerpf(1.0, 1.16, smoothstep(0.35, 0.8, span) * (1.0 - smoothstep(0.85, 1.0, span)))
	elif is_head:
		# Crâne large, pommettes, puis museau.
		var brow := exp(-pow((t - 0.24) / 0.17, 2.0))
		var jaw := exp(-pow((t - 0.40) / 0.26, 2.0))
		# La nuque reprend la section du cou avant de s'élargir en crâne.
		var join := smoothstep(0.0, 0.22, t)
		wide = r * lerpf(0.86, 0.86 + 0.24 * brow, join) * sqrt(maxf(1.0 - pow(t, 7.0), 0.0))
		tall = r * lerpf(1.0, 0.92 + 0.16 * brow, join) * sqrt(maxf(1.0 - pow(t, 7.0), 0.0))
		belly = lerpf(1.0, 0.86 + 0.22 * jaw, join)
	if k == 0:
		var tip := sqrt(minf(t * 4.0, 1.0))
		wide *= tip
		tall *= tip
	var up := (Vector3.UP - along * along.y).normalized()
	var link := _blend(knots, k, t)
	var coat := Color(chest, clampf(at.z * 0.2 + 0.5, 0.0, 1.0), 0.0, 1.0 if is_head else 0.0)
	_ring(at, Vector3.RIGHT * wide, up * tall, belly, link, coat)


func _blend(knots: Array, k: int, t: float) -> Array:
	var other := k
	var weight := 0.0
	if t < 0.5 and k > 0:
		other = k - 1
		weight = 0.5 * (1.0 - smoothstep(0.0, 0.5, t))
	elif t >= 0.5 and k < knots.size() - 1:
		other = k + 1
		weight = 0.5 * smoothstep(0.5, 1.0, t)
	return _pair(knots[k].bone, knots[other].bone, weight)


func _pair(a: int, b: int, weight: float) -> Array:
	return [PackedInt32Array([a, b, 0, 0]), PackedFloat32Array([1.0 - weight, weight, 0.0, 0.0])]


func _limb_tube(chain: PackedInt32Array, standing: bool) -> void:
	var first := _count
	var rings := 0
	var parts := 10
	for k in chain.size():
		var bone := _plan.bones[chain[k]]
		var tip := k == chain.size() - 1
		for p in parts + (1 if tip else 0):
			var t := float(p) / parts
			_limb_ring(chain, k, t, bone, tip, standing)
			rings += 1
	_stitch(first, rings)


func _limb_ring(
	chain: PackedInt32Array, k: int, t: float, bone: Plan.Bone, tip: bool, standing: bool
) -> void:
	var r := lerpf(bone.radius_head, bone.radius_tail, t)
	var deep := r
	var wide := r * 0.82
	if k == 0:
		# Masse de la cuisse : large contre le corps, aplatie, elle se fond dans le flanc.
		deep *= 1.0 + 0.34 * sin(PI * clampf(t * 1.5, 0.0, 1.0))
		wide *= 0.72 + 0.22 * t
		var root := lerpf(0.60, 1.0, smoothstep(0.0, 0.30, t))
		deep *= root
		wide *= root
	elif k == 1:
		deep *= 1.0 + 0.30 * exp(-pow((t - 0.25) / 0.17, 2.0))
	if not tip:
		var next := _plan.bones[chain[k + 1]]
		# Articulation : l'os affleure, un peu plus épais que le fût.
		var bump := 1.0 + 0.13 * exp(-pow((1.0 - t) / 0.10, 2.0))
		deep = lerpf(deep, next.radius_head, smoothstep(0.8, 1.0, t)) * bump
		wide *= bump
	if tip and standing:
		wide = r * lerpf(1.0, 1.35, sin(PI * t))
		deep = r * 0.72
	if tip:
		var close := sqrt(maxf(1.0 - pow(t, 5.0), 0.0))
		deep *= close
		wide *= close
	var along := bone.direction()
	var before := _plan.bones[chain[k - 1]].direction() if k > 0 else along
	along = before.lerp(along, 0.5 + 0.5 * smoothstep(0.0, 0.3, t)).normalized()
	if not tip:
		var after := _plan.bones[chain[k + 1]].direction()
		along = along.lerp(after, 0.5 * smoothstep(0.7, 1.0, t)).normalized()
	var side := Vector3.RIGHT
	side = (side - along * side.dot(along)).normalized()
	var front := along.cross(side).normalized()
	var other := k
	var weight := 0.0
	if t < 0.35 and k > 0:
		other = k - 1
		weight = 0.5 * (1.0 - smoothstep(0.0, 0.35, t))
	elif t > 0.65 and not tip:
		other = k + 1
		weight = 0.5 * smoothstep(0.65, 1.0, t)
	var link := _pair(chain[k], chain[other], weight)
	if k == 0 and t < 0.5:
		link = _pair(chain[0], bone.parent, 0.85 * (1.0 - smoothstep(0.0, 0.5, t)))
	var dark := clampf((k + t) / chain.size(), 0.0, 1.0)
	var at := bone.head.lerp(bone.tail, t)
	var belly := exp(-pow((t - [0.42, 0.27][mini(k, 1)]) / 0.20, 2.0)) if k < 2 else 0.0
	_muscle = Vector2(chain[k], belly * r * 0.20)
	if k == 0:
		# Le haut du membre naît sous la peau du flanc.
		at.x -= bone.side * r * 0.70 * (1.0 - smoothstep(0.0, 0.50, t))
	_ring(at, side * wide, front * deep, 1.0, link, Color(0, 0.5, dark, 0))


func _toes(leg: Plan.Leg) -> void:
	_muscle = Vector2.ZERO
	var paw := _plan.bones[leg.paw]
	var r := paw.radius_head
	for spread: float in [-0.52, 0.0, 0.52]:
		var dir := Basis(Vector3.UP, spread) * paw.direction()
		var from := paw.head + dir * r * 0.4 + Vector3.DOWN * r * 0.15
		var length := paw.length() * (1.08 if spread == 0.0 else 0.92)
		var first := _count
		var side := Vector3.UP.cross(dir).normalized()
		for p in 8:
			var t := p / 7.0
			var size := r * lerpf(0.52, 0.30, t) * sqrt(maxf(1.0 - pow(t, 4.0), 0.0))
			var at := from + dir * length * t + Vector3.DOWN * r * 0.30 * t
			_ring(
				at,
				side * size,
				Vector3.UP * size,
				1.0,
				_pair(leg.paw, leg.paw, 0.0),
				Color(0, 0.5, 1.0, 0)
			)
		_stitch(first, 8)


func _eyes() -> void:
	var skull := _plan.bones[_plan.head]
	var along := skull.direction()
	var up := (Vector3.UP - along * along.y).normalized()
	var size := skull.radius_head * 0.22
	for side: float in [-1.0, 1.0]:
		var r := lerpf(skull.radius_head, skull.radius_tail, 0.36)
		var at := skull.head + along * skull.length() * 0.36
		at += Vector3(side, 0, 0) * r * 0.80 + up * r * 0.50
		var first := _count
		for i in 9:
			var polar := PI * i / 8.0
			for s in SIDES + 1:
				var angle := TAU * s / SIDES
				var dir := Vector3(cos(polar), sin(polar) * cos(angle), sin(polar) * sin(angle))
				_tool.set_normal(dir)
				_tool.set_uv(Vector2(dir.x * side, dir.z))
				_tool.set_bones(PackedInt32Array([_plan.head, 0, 0, 0]))
				_tool.set_weights(PackedFloat32Array([1.0, 0.0, 0.0, 0.0]))
				_tool.add_vertex(at + dir * size)
		for i in 8:
			for s in SIDES:
				var a := first + i * (SIDES + 1) + s
				for corner: int in [a, a + 1, a + SIDES + 1, a + 1, a + SIDES + 2, a + SIDES + 1]:
					_tool.add_index(corner)
		_count += 9 * (SIDES + 1)
