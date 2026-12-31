extends Node3D
## La construction du corps dans l'éditeur : os, chair, bouche et yeux, peau, premier souffle.
## Tout est calculé sur le vrai corps (recette → `CreatureBody`), sans remailler : l'image ne
## dépend que de l'avancement `t` (0 à 1), qui peut avancer, s'arrêter et reculer.
##
## Usage : `add_child`, `setup(recette, apparence)` (même apparence que pour `LivingSkin`),
## attendre `built`, puis laisser `auto` ou appeler `advance(delta)` / `seek(t)`.
##
## Os seuls : `setup_bones(recette, apparence, pièces)`, prêt en quelques images, sans calculer de
## peau. Rappelé avec une autre recette, il garde les os montrés jusqu'à ce que les suivants soient
## prêts, puis les os glissent de l'un à l'autre. `t` s'arrête alors à la fin de l'étape des os ;
## `grow_flesh()` demande la chair et la peau, et la suite se joue dès que `has_flesh()` est vrai.

## Le corps est prêt à être construit.
signal built
## Os seuls : le squelette demandé est à l'écran (il glisse encore depuis le précédent).
signal bones_shown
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
## La peau tant qu'elle gagne le corps ; finie, elle reprend `LivingSkin.SKIN`, sans `discard`.
const SKIN_BUILD := preload("res://creature/shaders/skin_build.gdshader")
const MUSCLE := preload("res://creature/build/build_muscle.gdshader")
const BoneView := preload("res://creature/build/bone_view.gd")
const Job := preload("res://creature/build/body_job.gd")
const Membrane := preload("res://ui/membrane.gd")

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
## Os seuls : durée du passage d'un squelette au suivant, secondes. Animations réduites : aucune.
var glide_seconds := 0.25
## Point regardé par les yeux (monde) ; `INF` : la caméra.
var gaze_target := Vector3.INF
## Avancement, 0 à 1 (lecture seule : passer par `seek`).
var t := 0.0

var body := CreatureBody.new()
var plan: Plan

var _look := {}
var _recipe := PackedByteArray()
var _ready_to_build := false
## Vrai après `setup_bones` : prêt dès les os.
var _bones_only := false
var _fleshed := false
## La chair est demandée ; `_growing` : sa peau est en calcul dans `body`.
var _flesh_wanted := false
var _growing := false
## Le travail en cours dans un fil (-1 : aucun) et ce qui se monte quand il finit.
var _task := -1
var _job: Job
## Le squelette demandé, qui attend son tour.
var _next: Job
## Étapes de montage de la peau, une par image.
var _steps: Array[Callable] = []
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
	_recipe = recipe
	plan = Plan.read(body)
	body.grow_skin(look["pattern"])
	_growing = true
	return true


## Les os seuls de `recipe`, sans calculer de peau. `parts` : `TrameSim.compose()["parts"]`, pour
## des orbites et une mâchoire à leur place ; sans elles, celles d'office. Rappeler avec une autre
## recette change de squelette sans rien rejouer : `t` reste où il est, ramené à la fin de l'étape
## des os. Faux si la recette est invalide ; ce qui est montré ne bouge alors pas.
func setup_bones(recipe: PackedByteArray, look: Dictionary, parts: Array = []) -> bool:
	# Ce qui sera à l'écran si on ne fait rien : le squelette qui se prépare, sinon celui qui est là.
	var coming := _next if _next != null else _job
	if coming != null and coming.data.is_empty():
		if coming.recipe == recipe and coming.look == look:
			return true
	elif _bones_only and recipe == _recipe and look == _look:
		return true
	var job := Job.new()
	job.body = CreatureBody.new()
	if not job.body.load(recipe):
		push_error("BodyBuild: invalid recipe")
		return false
	job.recipe = recipe
	job.look = look
	job.parts = parts
	job.plan = Plan.read(job.body)
	_bones_only = true
	_flesh_wanted = false
	_growing = false
	_next = job
	_work()
	return true


## Demande la chair et la peau du dernier squelette demandé. Elles se posent sur les os montrés ;
## `advance` dépasse alors l'étape des os. Sans effet après `setup`.
func grow_flesh() -> void:
	if not _bones_only or _fleshed or _flesh_wanted:
		return
	_flesh_wanted = true
	_ask_skin()


## La chair et la peau sont montées : `t` peut aller jusqu'à 1.
func has_flesh() -> bool:
	return _fleshed


## Prêt à être montré : les os après `setup_bones`, le corps entier après `setup`.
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
	_move_to(clampf(t + delta * rate / maxf(duration, 0.01), 0.0, _end()), true)


## Saute à `to` (0 à 1) : pas de `bone_set` ni de `part_set` pour ce qui est franchi.
func seek(to: float) -> void:
	if _ready_to_build:
		_move_to(clampf(to, 0.0, _end()), false)


## Jusqu'où `t` peut aller : la fin des os tant qu'il n'y a pas de chair.
func _end() -> float:
	return 1.0 if _fleshed else EDGES[1]


## Repart de zéro, en `seconds` pour la construction entière.
func replay(seconds := 2.0) -> void:
	duration = seconds
	rate = 1.0
	seek(0.0)


## Nom de l'étape courante.
func current_stage() -> StringName:
	return STAGES[maxi(_stage, 0)]


func _process(delta: float) -> void:
	_work()
	if not _ready_to_build:
		return
	if auto:
		advance(delta)
	if _bones.is_gliding():
		_bones.glide(1.0 if _still() else _bones.slid() + delta / glide_seconds)


func _still() -> bool:
	return Membrane.reduced or glide_seconds <= 0.0


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		# Le fil lit encore le corps : on ne le libère pas sous ses pieds.
		if _task >= 0:
			WorkerThreadPool.wait_for_task_completion(_task)
		for node: Node in [_skeleton, _muscle]:
			if is_instance_valid(node) and node.get_parent() == null:
				node.free()


# --- Montage ---


## Fait avancer ce qui se prépare, une étape au plus par appel.
func _work() -> void:
	if _task >= 0:
		if not WorkerThreadPool.is_task_completed(_task):
			return
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		var done := _job
		_job = null
		# Un squelette plus récent est demandé : celui-ci ne sera jamais vu.
		if _next == null:
			_mount(done)
			return
	if _next != null:
		_steps.clear()
		var job := _next
		_next = null
		_start(job)
	elif not _steps.is_empty():
		(_steps.pop_front() as Callable).call()
	elif _growing and body.skin_ready():
		_growing = false
		_take_skin()


func _start(job: Job) -> void:
	_job = job
	_task = WorkerThreadPool.add_task(job.run, true, "BodyBuild")


func _ask_skin() -> void:
	if _flesh_wanted and _job == null and _next == null and not _growing:
		body.grow_skin(_look["pattern"])
		_growing = true


func _take_skin() -> void:
	var job := Job.new()
	job.data = body.take_skin()
	if job.data.is_empty():
		push_error("BodyBuild: no skin")
		_flesh_wanted = false
		return
	job.recipe = _recipe
	job.look = _look
	job.body = body
	job.plan = plan
	_start(job)


## Les os d'abord, puis la peau, une étape par image.
func _mount(job: Job) -> void:
	if job.data.is_empty():
		_ready_to_build = true
		t = minf(t, EDGES[1])
	_show_bones(job)
	if job.data.is_empty():
		_move_to(t, false)
		bones_shown.emit()
		_ask_skin()
		return
	_steps = [
		_dress_skin.bind(job.data),
		_dress_veils,
		_dress_flesh.bind(job.data, job.foci),
	]


## Remplace le squelette montré par celui de `job`, dans la même image.
func _show_bones(job: Job) -> void:
	var old := _skeleton
	var old_bones := _bones
	if old.get_parent() != null:
		_skeleton = Skeleton3D.new()
	_strip()
	body = job.body
	plan = job.plan
	_recipe = job.recipe
	_look = job.look
	_bounds = job.bounds
	_core = job.core
	_size = maxf(_core.size.x, maxf(_core.size.y, _core.size.z))
	for i in plan.bones.size():
		var bone := plan.bones[i]
		_skeleton.add_bone("os_%d" % i)
		var local := bone.rest
		if bone.parent >= 0:
			_skeleton.set_bone_parent(i, bone.parent)
			local = plan.bones[bone.parent].rest.affine_inverse() * bone.rest
		_skeleton.set_bone_rest(i, local)
		_skeleton.set_bone_pose(i, local)
	_bones = job.view
	_bones.attach(_skeleton)
	add_child(_skeleton)
	_bone_said.resize(plan.bones.size())
	_bone_due.clear()
	if _ready_to_build:
		_announce(false)
		_pose()
	if old_bones != null:
		if _part(t, 0) >= 1.0 and not _still():
			_bones.glide_from(old_bones, self)
		else:
			old_bones.settle()
		old.visible = false
		old.queue_free()


## La peau montée, s'il y en a une, part avec l'ancien squelette.
func _strip() -> void:
	if _muscle.get_parent() != null:
		_muscle = MeshInstance3D.new()
	_skin = null
	_paint = null
	_fleshed = false
	_extras.clear()
	_globes.clear()
	_lids.clear()
	_eye_rest.clear()
	_eye_said.clear()


func _dress_skin(data: Dictionary) -> void:
	_tone.resize(BONES)
	_skin = LivingSkin.new()
	_skin.visible = false
	var first := _skeleton.get_child_count()
	_skeleton.add_child(_skin)
	_skin.dress(data, _skeleton, _look, plan)
	_paint = _skin.material_override
	_sort_from(first)


func _dress_veils() -> void:
	var veils := body.veils()
	if not veils.is_empty():
		var first := _skeleton.get_child_count()
		var sheet := VeilSheet.new()
		_skeleton.add_child(sheet)
		sheet.dress(veils, _skeleton, _look, [])
		_sort_from(first)


func _dress_flesh(data: Dictionary, foci: PackedVector3Array) -> void:
	_dress_muscles(data)
	_paint.set_shader_parameter("build_foci", foci)
	_paint.set_shader_parameter("build_span", _size)
	_eye_said.resize(_globes.size())
	_fleshed = true
	_ready_to_build = true
	_pose()
	built.emit()


## Range et cache ce qui vient d'être posé sur le squelette : tant que le montage n'est pas fini, on
## ne voit que les os.
func _sort_from(first: int) -> void:
	for i in range(first, _skeleton.get_child_count()):
		_sort_part(_skeleton.get_child(i))
	for parts: Array in [_extras, _globes, _lids]:
		for node: GeometryInstance3D in parts:
			node.visible = false


## Yeux d'un côté, tout ce qui n'arrive qu'avec la peau de l'autre (duvet, organes, voiles).
func _sort_part(node: Node) -> void:
	for child in node.get_children():
		_sort_part(child)
	if not node is GeometryInstance3D or node == _skin or node is CPUParticles3D:
		return
	var painted := (node as GeometryInstance3D).material_override as ShaderMaterial
	if painted == null or painted.shader != EYE:
		_extras.append(node)
	elif painted.get_shader_parameter("shell") == 1.0:
		_lids.append(node)
	else:
		_globes.append(node)
		_eye_rest.append((node as Node3D).transform)


func _dress_muscles(data: Dictionary) -> void:
	_flesh.shader = MUSCLE
	var heads := PackedVector3Array()
	var tails := PackedVector3Array()
	var rays := PackedFloat32Array()
	rays.resize(BONES)
	var of_ray := Job.ray_bones(plan)
	heads.resize(BONES)
	tails.resize(BONES)
	for i in mini(plan.bones.size(), BONES):
		heads[i] = plan.bones[i].head
		tails[i] = plan.bones[i].tail
		rays[i] = 1.0 if of_ray.has(i) else 0.0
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
	_muscle.lod_bias = _skin.lod_bias
	_skeleton.add_child(_muscle)
	_muscle.skeleton = _muscle.get_path_to(_skeleton)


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
	var covered := skin >= 1.0
	if bones < 1.0 or parts > 0.0:
		_bones.settle()
	if covered:
		_bones.hide()
	else:
		_bones.grow(bones)
	if not _fleshed:
		return

	_muscle.visible = muscles > 0.0 and not covered
	_flesh.set_shader_parameter("muscle_front", lerpf(-0.08, 1.15, _soft(muscles / 0.82)))
	var open := smoothstep(0.02, 0.35, parts) * (1.0 - 0.8 * smoothstep(0.6, 1.0, parts))
	open *= 1.0 - smoothstep(0.0, 0.3, skin)
	_flesh.set_shader_parameter("mouth_open", open)
	if not _bones.is_gliding():
		_bones.open_jaw(open * 0.34)

	var front := -0.3
	if skin > 0.0:
		front = lerpf(-0.2, 1.4, smoothstep(0.0, 0.8, skin))
	_skin.visible = skin > 0.0
	_paint.set_shader_parameter("build_front", 2.0 if covered else front)
	var reveal := smoothstep(0.3, 1.0, skin) * 0.7 + smoothstep(0.0, 0.5, breath) * 0.45
	_paint.set_shader_parameter("build_reveal", 1.0 if reveal >= 1.0 else reveal / 1.15)
	# Au passage seulement : la matière garde ses réglages d'un shader à l'autre.
	var worn := LivingSkin.SKIN if covered and reveal >= 1.0 else SKIN_BUILD
	if _paint.shader != worn:
		_paint.shader = worn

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
