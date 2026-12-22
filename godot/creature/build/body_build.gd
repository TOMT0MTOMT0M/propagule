extends Node3D
## La construction du corps dans l'éditeur : os, chair, bouche et yeux, peau, premier souffle.
## Tout est calculé sur le vrai corps (recette → `CreatureBody`), sans remailler : l'image ne
## dépend que de l'avancement `t` (0 à 1), qui peut avancer, s'arrêter et reculer.
##
## Usage : `add_child`, `setup(recette, apparence)` (même apparence que pour `LivingSkin`),
## attendre `built`, puis laisser `auto` ou appeler `advance(delta)` / `seek(t)`.

## Le corps est prêt à être construit.
signal built
signal stage_started(stage_name: StringName)
## À chaque image pendant l'étape ; `progress` peut reculer.
signal stage(stage_name: StringName, progress: float)
signal stage_finished(stage_name: StringName)
## Un os se pose (une fois par os et par passage vers l'avant), dans le repère du corps.
signal bone_set(length_m: float, position: Vector3)
## `&"mouth"` ou `&"eye"`.
signal part_set(kind: StringName)

const Plan := preload("res://locomotion/body_plan.gd")
const LivingSkin := preload("res://creature/scripts/living_skin.gd")
const VeilSheet := preload("res://creature/scripts/veil_sheet.gd")
const EYE := preload("res://creature/shaders/eye.gdshader")
const MUSCLE := preload("res://creature/build/build_muscle.gdshader")
const BoneView := preload("res://creature/build/bone_view.gd")

const STAGES: Array[StringName] = [&"bones", &"muscles", &"parts", &"skin", &"breath"]
## Bornes des étapes sur `t`.
const EDGES: Array[float] = [0.0, 0.30, 0.60, 0.71, 0.91, 1.0]
const BONES := 80
## Écart minimal entre deux `bone_set`, pour que chaque os s'entende.
const BONE_GAP_MS := 60

## Durée d'une construction complète à `rate` = 1, secondes.
var duration := 7.0
## Vitesse et sens : 1 normal, 0 arrêt, négatif recul.
var rate := 1.0
## Avance tout seul ; sinon l'appelant appelle `advance(delta)` ou `seek(t)`.
var auto := true
## Point regardé par les yeux (monde) ; `INF` : la caméra.
var gaze_target := Vector3.INF
## Avancement, 0 à 1 (lecture seule : passer par `seek`).
var t := 0.0

var body := CreatureBody.new()
var plan: Plan

var _look := {}
var _ready_to_build := false
var _skeleton := Skeleton3D.new()
var _skin: LivingSkin
var _paint: ShaderMaterial
var _muscle := MeshInstance3D.new()
var _flesh := ShaderMaterial.new()
var _bones: BoneView
var _extras: Array[GeometryInstance3D] = []
var _globes: Array[MeshInstance3D] = []
var _lids: Array[MeshInstance3D] = []
var _eye_rest: Array[Transform3D] = []
## Longueur du corps sans les rayons d'aile : elle donne la taille des détails.
var _size := 1.0
var _bounds := AABB()
var _core := AABB()
var _tone := PackedFloat32Array()
var _stage := -1
var _done := false
var _bone_said: Array[bool] = []
var _mouth_said := false
var _eye_said: Array[bool] = []
var _clock := 0.0
var _bone_due: Array[int] = []
var _bone_last := 0


## Lit la recette et lance le calcul de la peau. `look` : une entrée de `SkinPresets`, avec
## `organs` ou `heritage` comme sur la rive. Faux si la recette est invalide.
func setup(recipe: PackedByteArray, look: Dictionary) -> bool:
	if not body.load(recipe):
		push_error("BodyBuild: invalid recipe")
		return false
	_look = look
	plan = Plan.read(body)
	body.grow_skin(look["pattern"])
	return true


func is_ready() -> bool:
	return _ready_to_build


## Boîte du corps au repos ; `core` : sans les rayons des voiles, pour cadrer le corps.
func bounds(core := false) -> AABB:
	return _core if core else _bounds


## Un tic de `delta` secondes à la vitesse `rate`.
func advance(delta: float) -> void:
	if not _ready_to_build:
		return
	_clock += delta
	_move_to(clampf(t + delta * rate / maxf(duration, 0.01), 0.0, 1.0), true)


## Saute à `to` (0 à 1) : pas de `bone_set` ni de `part_set` pour ce qui est franchi.
func seek(to: float) -> void:
	if _ready_to_build:
		_move_to(clampf(to, 0.0, 1.0), false)


## Repart de zéro, en `seconds` pour la construction entière.
func replay(seconds := 2.0) -> void:
	duration = seconds
	rate = 1.0
	seek(0.0)


## Nom de l'étape courante.
func current_stage() -> StringName:
	return STAGES[maxi(_stage, 0)]


func _process(delta: float) -> void:
	if not _ready_to_build:
		if plan != null and body.skin_ready():
			_assemble()
		return
	if auto:
		advance(delta)


# --- Montage ---


func _assemble() -> void:
	var data := body.take_skin()
	if data.is_empty():
		push_error("BodyBuild: no skin")
		plan = null
		return
	_growth(data)
	add_child(_skeleton)
	for i in plan.bones.size():
		var bone := plan.bones[i]
		_skeleton.add_bone("os_%d" % i)
		var local := bone.rest
		if bone.parent >= 0:
			_skeleton.set_bone_parent(i, bone.parent)
			local = plan.bones[bone.parent].rest.affine_inverse() * bone.rest
		_skeleton.set_bone_rest(i, local)
		_skeleton.set_bone_pose(i, local)
	var vertices: PackedVector3Array = data["vertices"]
	_bounds = AABB(vertices[0], Vector3.ZERO)
	for v in vertices:
		_bounds = _bounds.expand(v)
	_core = _core_of(data)
	_size = maxf(_core.size.x, maxf(_core.size.y, _core.size.z))
	_tone.resize(BONES)
	_skin = LivingSkin.new()
	_skeleton.add_child(_skin)
	_skin.dress(data, _skeleton, _look, plan)
	_paint = _skin.material_override
	var veils := body.veils()
	if not veils.is_empty():
		var sheet := VeilSheet.new()
		_skeleton.add_child(sheet)
		sheet.dress(veils, _skeleton, _look, [])
	_sort_parts(_skeleton)
	_dress_muscles(data)
	_foci(data)
	_bones = BoneView.new()
	_bones.build(plan, _skeleton, data["eyes"], data["mouth"])
	_bone_said.resize(plan.bones.size())
	_eye_said.resize(_globes.size())
	_ready_to_build = true
	_pose()
	built.emit()


func _core_of(data: Dictionary) -> AABB:
	var held: PackedInt32Array = data["bones"]
	var vertices: PackedVector3Array = data["vertices"]
	var box := AABB(plan.bones[0].head, Vector3.ZERO)
	for v in vertices.size():
		var b := held[v * 4]
		if b < plan.bones.size() and not _ray_bones().has(b):
			box = box.expand(vertices[v])
	return box


## Les rayons d'aile : ni chair, ni place dans la taille du corps.
func _ray_bones() -> Dictionary:
	var rays := {}
	for wing in plan.wings:
		for ray in wing.rays:
			for b in ray:
				rays[b] = true
	return rays


## Yeux d'un côté, tout ce qui n'arrive qu'avec la peau de l'autre (duvet, organes, voiles).
func _sort_parts(node: Node) -> void:
	for child in node.get_children():
		_sort_parts(child)
		if not child is GeometryInstance3D or child == _skin or child is CPUParticles3D:
			continue
		var painted := (child as GeometryInstance3D).material_override as ShaderMaterial
		if painted == null or painted.shader != EYE:
			_extras.append(child)
		elif painted.get_shader_parameter("shell") == 1.0:
			_lids.append(child)
		else:
			_globes.append(child)
			_eye_rest.append(child.transform)


## La place de chaque sommet dans la pousse : distance à la racine le long de l'arbre des os, les
## gros os en avance. Rangée dans UV.y (le shader de peau ne lit que UV.x).
func _growth(data: Dictionary) -> void:
	var count := plan.bones.size()
	var from := PackedFloat32Array()
	from.resize(count)
	var thick := 0.001
	for i in count:
		var bone := plan.bones[i]
		thick = maxf(thick, maxf(bone.radius_head, bone.radius_tail))
		if bone.parent >= 0:
			from[i] = from[bone.parent] + bone.head.distance_to(plan.bones[bone.parent].head)
	var vertices: PackedVector3Array = data["vertices"]
	var held: PackedInt32Array = data["bones"]
	var pull: PackedFloat32Array = data["weights"]
	var far := PackedFloat32Array()
	var bulk := PackedFloat32Array()
	far.resize(vertices.size())
	bulk.resize(vertices.size())
	var reach := 0.001
	for v in vertices.size():
		var total := 0.0
		for k in 4:
			var w := pull[v * 4 + k]
			var b := held[v * 4 + k]
			if w <= 0.0 or b >= count:
				continue
			var bone := plan.bones[b]
			var dir := bone.direction()
			var s := clampf((vertices[v] - bone.head).dot(dir), 0.0, bone.length())
			var out := (vertices[v] - bone.head - dir * s).length()
			far[v] += w * (from[b] + s + out * 0.35)
			bulk[v] += w * maxf(bone.radius_head, bone.radius_tail) / thick
			total += w
		far[v] /= maxf(total, 0.001)
		bulk[v] /= maxf(total, 0.001)
		reach = maxf(reach, far[v])
	var life: PackedVector2Array = data["life"]
	var rays := _ray_bones()
	for v in vertices.size():
		life[v].y = far[v] / reach * 0.74 + (1.0 - bulk[v]) * 0.26
		# Négatif : un rayon d'aile, que la peau couvre de la racine vers le bout.
		if rays.has(held[v * 4]):
			life[v].y = -(0.25 + 0.75 * far[v] / reach)
	data["life"] = life


func _dress_muscles(data: Dictionary) -> void:
	_flesh.shader = MUSCLE
	var heads := PackedVector3Array()
	var tails := PackedVector3Array()
	var rays := PackedFloat32Array()
	rays.resize(BONES)
	heads.resize(BONES)
	tails.resize(BONES)
	for i in mini(plan.bones.size(), BONES):
		heads[i] = plan.bones[i].head
		tails[i] = plan.bones[i].tail
		rays[i] = 1.0 if _ray_bones().has(i) else 0.0
	_flesh.set_shader_parameter("bone_ray", rays)
	_flesh.set_shader_parameter("bone_head", heads)
	_flesh.set_shader_parameter("bone_tail", tails)
	_flesh.set_shader_parameter("size", _size)
	_flesh.set_shader_parameter("mouth", data["mouth"])
	var orbits := PackedVector4Array()
	for eye: Dictionary in data["eyes"]:
		var at: Vector3 = eye["center"]
		orbits.append(Vector4(at.x, at.y, at.z, eye["radius"]))
	_flesh.set_shader_parameter("orbit_count", mini(orbits.size(), 8))
	orbits.resize(8)
	_flesh.set_shader_parameter("orbits", orbits)
	_muscle.mesh = _skin.mesh
	_muscle.skin = _skin.skin
	_muscle.material_override = _flesh
	_muscle.custom_aabb = _skin.custom_aabb
	_skeleton.add_child(_muscle)
	_muscle.skeleton = _muscle.get_path_to(_skeleton)


## Cinq foyers de pigment, écartés les uns des autres.
func _foci(data: Dictionary) -> void:
	var vertices: PackedVector3Array = data["vertices"]
	var step := maxi(vertices.size() / 1500, 1)
	var foci := PackedVector3Array([vertices[vertices.size() / 3]])
	while foci.size() < 5:
		var best := foci[0]
		var apart := 0.0
		for v in range(0, vertices.size(), step):
			var near := INF
			for f in foci:
				near = minf(near, vertices[v].distance_to(f))
			if near > apart:
				apart = near
				best = vertices[v]
		foci.append(best)
	_paint.set_shader_parameter("build_foci", foci)
	_paint.set_shader_parameter("build_span", _size)


# --- Avancement ---


func _stage_of(at: float) -> int:
	for i in STAGES.size():
		if at < EDGES[i + 1]:
			return i
	return STAGES.size() - 1


func _part(at: float, i: int) -> float:
	return clampf(inverse_lerp(EDGES[i], EDGES[i + 1], at), 0.0, 1.0)


func _move_to(to: float, heard: bool) -> void:
	var was := t
	t = to
	var now := _stage_of(t)
	if _stage < 0:
		_stage = now
		stage_started.emit(STAGES[now])
	elif now > _stage:
		while _stage < now:
			stage.emit(STAGES[_stage], 1.0)
			stage_finished.emit(STAGES[_stage])
			_stage += 1
			stage_started.emit(STAGES[_stage])
	elif now < _stage:
		_stage = now
		stage_started.emit(STAGES[now])
	stage.emit(STAGES[now], _part(t, now))
	if t < 1.0:
		_done = false
	elif not _done:
		_done = true
		stage_finished.emit(STAGES[now])
	_announce(heard and t > was)
	_pose()


func _announce(heard: bool) -> void:
	var grown := _part(t, 0)
	for i in _bone_said.size():
		var there := grown >= _bones.done[i]
		if there and not _bone_said[i] and heard:
			_bone_due.append(i)
		_bone_said[i] = there
	if not heard:
		_bone_due.clear()
	# Un os à la fois, espacés : en rafale, l'oreille n'en distingue qu'un sur trois.
	var clock := Time.get_ticks_msec()
	# La file se vide plus vite quand elle s'allonge, pour finir avec l'étape des os.
	var waiting := _bone_due.size()
	var gap := BONE_GAP_MS if waiting <= 3 else (45 if waiting <= 8 else 30)
	if waiting > 0 and clock - _bone_last >= gap:
		var due: int = _bone_due.pop_front()
		_bone_last = clock
		bone_set.emit(_bones.lengths[due], _bones.middles[due])
	var parts := _part(t, 2)
	var open := parts > 0.08
	if open and not _mouth_said and heard:
		part_set.emit(&"mouth")
	_mouth_said = open
	for i in _eye_said.size():
		var there := parts >= _eye_start(i) + 0.08
		if there and not _eye_said[i] and heard:
			part_set.emit(&"eye")
		_eye_said[i] = there


func _eye_start(i: int) -> float:
	return 0.3 + 0.4 * float(i) / maxf(_globes.size() - 1.0, 1.0)


# --- Image ---


## Tout l'aspect à l'instant `t` : rien n'est retenu d'une image à l'autre.
func _pose() -> void:
	var bones := _part(t, 0)
	var muscles := _part(t, 1)
	var parts := _part(t, 2)
	var skin := _part(t, 3)
	var breath := _part(t, 4)

	# Les os, couverts puis inutiles une fois la peau close.
	_bones.grow(bones)
	var covered := skin >= 1.0
	if covered:
		for piece in _bones.pieces:
			piece.node.visible = false

	_muscle.visible = muscles > 0.0 and not covered
	_flesh.set_shader_parameter("muscle_front", lerpf(-0.08, 1.15, _soft(muscles / 0.82)))
	var open := smoothstep(0.02, 0.35, parts) * (1.0 - 0.8 * smoothstep(0.6, 1.0, parts))
	open *= 1.0 - smoothstep(0.0, 0.3, skin)
	_flesh.set_shader_parameter("mouth_open", open)
	_bones.open_jaw(open * 0.34)

	var front := -0.3
	if skin > 0.0:
		front = lerpf(-0.2, 1.4, smoothstep(0.0, 0.8, skin))
	_skin.visible = skin > 0.0
	_paint.set_shader_parameter("build_front", 2.0 if covered else front)
	var reveal := smoothstep(0.3, 1.0, skin) * 0.7 + smoothstep(0.0, 0.5, breath) * 0.45
	_paint.set_shader_parameter("build_reveal", 1.0 if reveal >= 1.0 else reveal / 1.15)

	# Duvet, organes et voiles en dernier.
	var late := smoothstep(0.7, 1.0, skin) * 0.4 + smoothstep(0.0, 0.5, breath) * 0.6
	for node in _extras:
		node.visible = late > 0.01
		node.transparency = 1.0 - late

	# Les organes (poches, voiles, crins) prennent leur taille en vivant.
	_skin.stir(1.0 / 60.0, 0.0, breath * TAU, Vector3.ZERO)
	_eyes(parts, front, breath)
	_move_body(muscles, breath)


func _soft(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x) * 0.6 + x * 0.4


func _eyes(parts: float, front: float, breath: float) -> void:
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	var target := gaze_target
	if target == Vector3.INF and camera != null:
		target = camera.global_position
	# Deux clignements au premier souffle.
	var shut := maxf(1.0 - absf(breath - 0.55) / 0.07, 1.0 - absf(breath - 0.74) / 0.06)
	shut = clampf(shut, 0.0, 1.0)
	for i in _globes.size():
		var globe := _globes[i]
		var u := clampf((parts - _eye_start(i)) / 0.22, 0.0, 1.0)
		globe.visible = u > 0.0
		if u <= 0.0:
			continue
		var rest := _eye_rest[i]
		var pop := 1.0 + 2.2 * pow(u - 1.0, 3.0) + 1.2 * pow(u - 1.0, 2.0)
		var basis := rest.basis
		if target != Vector3.INF and globe.is_inside_tree():
			# Le regard cherche la caméra, sans sortir de l'orbite.
			var holder := globe.get_parent() as Node3D
			var want := (holder.to_local(target) - rest.origin).normalized()
			var look := basis.z.normalized()
			var turn := Quaternion(look, want)
			var angle := turn.get_angle()
			var most := 0.5 if angle < 1.7 else 0.0
			var share := minf(most / maxf(angle, 0.001), 1.0) * smoothstep(0.35, 0.9, parts)
			basis = Basis(Quaternion.IDENTITY.slerp(turn, share)) * basis
		globe.transform = Transform3D(
			basis * Basis.from_scale(Vector3.ONE * maxf(pop, 0.01)), rest.origin
		)
		for m: ShaderMaterial in [globe.material_override]:
			m.set_shader_parameter("lid", shut)
	for lids in _lids:
		lids.visible = front > 0.75
		(lids.material_override as ShaderMaterial).set_shader_parameter("lid", shut)


## Essai des muscles (les pattes se replient l'une après l'autre, ou les ailes battent), puis
## souffle : la cage se soulève et le corps se tasse sur ses pattes.
func _move_body(muscles: float, breath: float) -> void:
	for i in plan.bones.size():
		var bone := plan.bones[i]
		var local := bone.rest
		if bone.parent >= 0:
			local = plan.bones[bone.parent].rest.affine_inverse() * bone.rest
		_skeleton.set_bone_pose(i, local)
	_tone.fill(0.0)
	var trial := clampf((muscles - 0.62) / 0.38, 0.0, 1.0)
	if trial > 0.0 and trial < 1.0:
		var legs := plan.legs.size()
		for k in legs:
			var leg := plan.legs[k]
			var u := clampf(trial * 1.7 - 0.7 * k / maxf(legs - 1.0, 1.0), 0.0, 1.0)
			var lift := pow(sin(u * PI), 2.0)
			_turn(leg.upper, Basis(Vector3.RIGHT, -0.34 * lift))
			_turn(leg.lower, Basis(Vector3.RIGHT, 0.62 * lift))
			for b in leg.bones:
				_tone[b] = lift * 1.6
		for wing in plan.wings:
			var beat := sin(trial * TAU * 1.5) * sin(trial * PI)
			_turn(wing.spar[0], Basis(Vector3.BACK, 0.45 * beat * wing.side))
			for b in wing.spar:
				_tone[b] = absf(beat)

	var chest := 0.0
	if breath > 0.0:
		chest = sin(clampf(breath / 0.9, 0.0, 1.0) * PI) * (1.0 - 0.3 * breath)
		var sink := sin(clampf(breath * 1.25 - 0.2, 0.0, 1.0) * PI) * plan.hip_height * 0.075
		if sink > 0.0001 and not plan.legs.is_empty():
			_settle(sink)
	var fill := chest * _size * 0.016
	_skin.live(fill, _tone)
	_flesh.set_shader_parameter("breath", fill)
	_flesh.set_shader_parameter("tone", _tone)


## Tourne l'os `bone` de `by`, dans le repère du corps.
func _turn(bone: int, by: Basis) -> void:
	var whole := _skeleton.get_bone_global_pose(bone)
	whole.basis = by * whole.basis
	var parent := _skeleton.get_bone_parent(bone)
	if parent >= 0:
		whole = _skeleton.get_bone_global_pose(parent).affine_inverse() * whole
	_skeleton.set_bone_pose(bone, whole)


## Le corps descend de `by` mètres ; les pieds restent où ils sont.
func _settle(by: float) -> void:
	var feet: Array[Vector3] = []
	for leg in plan.legs:
		feet.append(_skeleton.get_bone_global_pose(leg.paw).origin)
	var root := _skeleton.get_bone_pose(0)
	root.origin.y -= by
	_skeleton.set_bone_pose(0, root)
	for k in plan.legs.size():
		var leg := plan.legs[k]
		for turn in 6:
			for joint: int in [leg.lower, leg.upper]:
				var pivot := _skeleton.get_bone_global_pose(joint).origin
				var tip := _skeleton.get_bone_global_pose(leg.paw).origin - pivot
				var goal := feet[k] - pivot
				if tip.length() > 0.001 and goal.length() > 0.001:
					_turn(joint, Basis(Quaternion(tip.normalized(), goal.normalized())))
