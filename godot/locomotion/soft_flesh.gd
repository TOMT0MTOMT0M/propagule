extends RefCounted
## Chairs molles : chaque os porteur traîne une masse amortie qui retarde sur lui (ventre, gorge,
## cuisses), et chaque articulation pliée fronce la peau autour d'elle. Le résultat est donné au
## shader de peau, os par os.
##
## Calculé en Rust dès que le pont porte `BodySoftFlesh` (`creature_mesh/src/rig/soft.rs`) ; le
## calcul d'ici reste le repli, et `--soft=gdscript` le garde pour comparer. Même résultat, à un
## arrondi près : changer un réglage ici oblige à le changer là-bas.

const Plan := preload("body_plan.gd")
const Rig := preload("rig.gd")
## Taille des tableaux du shader.
const SLOTS := 80

static var _asked := false
static var _on_rust := true

## xyz : retard de la chair, en mètres.
var lag := PackedVector4Array()
## Articulation de tête, puis de queue, de chaque os : place au repos, w : flexion en radians.
var near := PackedVector4Array()
var far := PackedVector4Array()
var _plan: Plan
var _soft := PackedFloat32Array()
var _mass := PackedVector3Array()
var _pace := PackedVector3Array()
var _was := PackedVector3Array()
var _went := PackedVector3Array()
var _angle := PackedFloat32Array()
var _born := false
## Le même calcul dans le pont, ou nul.
var _rust: RefCounted


func setup(plan: Plan, body: CreatureBody) -> void:
	_plan = plan
	if not _asked:
		_asked = true
		_on_rust = not OS.get_cmdline_user_args().has("--soft=gdscript")
	if _on_rust and ClassDB.class_exists("BodySoftFlesh"):
		var made: RefCounted = ClassDB.instantiate("BodySoftFlesh")
		if made.call("setup", body):
			_rust = made
	for slots in [lag, near, far]:
		slots.resize(SLOTS)
	var count := mini(plan.bones.size(), SLOTS)
	_soft.resize(count)
	_mass.resize(count)
	_pace.resize(count)
	_was.resize(count)
	_went.resize(count)
	_angle.resize(count)
	for i in count:
		var bone := plan.bones[i]
		near[i] = Vector4(bone.head.x, bone.head.y, bone.head.z, 0.0)
		far[i] = Vector4(bone.tail.x, bone.tail.y, bone.tail.z, 0.0)
		if bone.parent >= 0:
			_angle[i] = plan.bones[bone.parent].direction().angle_to(bone.direction())
	# Débattement permis, en part du rayon local.
	for i in plan.trunk:
		_soft[i] = 0.55 * plan.bones[i].radius_tail
	for i in plan.neck:
		_soft[i] = 0.50 * plan.bones[i].radius_head
	for leg in plan.legs:
		_soft[leg.upper] = 0.32 * plan.bones[leg.upper].radius_head


## Réception d'un saut ou d'un vol, `speed` en m/s vers le bas : les chairs continuent de
## descendre, butent et remontent.
func impact(speed: float) -> void:
	if _rust != null:
		_rust.call(&"impact", speed)
		return
	for i in _soft.size():
		if _soft[i] > 0.0:
			_pace[i] += Vector3(0.0, -minf(speed, 7.0) * 1.6, 0.0)


## Le corps n'a pas été suivi un moment : la prochaine image n'y lit ni vitesse ni secousse.
func skip() -> void:
	_born = false
	if _rust != null:
		_rust.call(&"skip")


## L'origine du monde a bougé de `by`. Les places d'ici sont déplacées par `rebase.gd`.
func shift_origin(by: Vector3) -> void:
	if _rust != null:
		_rust.call(&"shift", by)


## Une image, après la pose.
func follow(rig: Rig, delta: float) -> void:
	if _rust == null:
		_follow_here(rig.shown, delta)
		return
	var bridge := rig.bridge()
	var made: Array[PackedVector4Array] = (
		_rust.call(&"follow", bridge, delta)
		if bridge != null
		else _rust.call(&"follow_pose", rig.shown, delta)
	)
	if made.size() == 3:
		lag = made[0]
		near = made[1]
		far = made[2]


func _follow_here(shown: Array[Transform3D], delta: float) -> void:
	var dt := clampf(delta, 0.002, 0.034)
	var w := 20.0 / sqrt(_plan.hip_height / 0.4)
	for i in _soft.size():
		var bone := _plan.bones[i]
		if bone.parent >= 0:
			var bend := shown[bone.parent].basis.y.angle_to(shown[i].basis.y)
			near[i].w = absf(bend - _angle[i])
			if bone.kind == Plan.Kind.LIMB or not bone.parent in _plan.trunk:
				far[bone.parent].w = near[i].w
			else:
				far[bone.parent].w = maxf(far[bone.parent].w * 0.9, near[i].w)
		if _soft[i] <= 0.0:
			continue
		var at := shown[i].origin + shown[i].basis.y * bone.length() * 0.5
		var speed := (at - _was[i]) / maxf(delta, 0.001)
		if not _born or speed.length() > 80.0:
			speed = _went[i]
		var jolt := ((speed - _went[i]) / maxf(delta, 0.001)).limit_length(60.0)
		_was[i] = at
		_went[i] = speed
		_pace[i] += (-w * w * _mass[i] - 0.28 * w * _pace[i] - jolt * 0.75) * dt
		_mass[i] += _pace[i] * dt
		# Plus la chair s'étire, plus elle résiste.
		var out := _mass[i]
		out *= _soft[i] / (_soft[i] + out.length())
		lag[i] = Vector4(out.x, out.y, out.z, 0.0)
	_born = true
