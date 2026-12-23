extends Node3D
## Les os seuls d'une recette, montés tout de suite : ni peau, ni attente. Les mêmes pièces que
## l'étape des os de `BodyBuild` (`bone_view.gd`), à la même place : on passe de l'un à l'autre
## sans que rien ne bouge. D'un choix à l'autre, les os glissent de l'ancienne taille à la nouvelle.

const BoneView := preload("res://creature/build/bone_view.gd")
const Plan := preload("res://locomotion/body_plan.gd")
const WingPose := preload("res://locomotion/wing_pose.gd")
const Motor := preload("res://locomotion/motor.gd")
const Flesh := preload("res://locomotion/flesh.gd")
const Membrane := preload("res://ui/membrane.gd")
## Durée du passage d'une taille à l'autre, en secondes.
const SLIDE := 0.22

var recipe := PackedByteArray()
var plan: Plan

var _skeleton := Skeleton3D.new()
var _view := BoneView.new()
## La place locale de chaque os, ailes repliées.
var _rest: Array[Transform3D] = []
## Où chaque os commence le passage : place locale, longueur en part de la nouvelle.
var _from: Array[Transform3D] = []
var _ratio := PackedFloat32Array()
var _share := 1.0


## `skull` : le crâne d'un corps de la même lignée (`skull_of`), dont on reprend les orbites et la
## gueule ; vide : un crâne sans orbites. Faux si la recette est refusée. À appeler dans l'arbre.
func setup(wanted: PackedByteArray, skull: Dictionary) -> bool:
	var body := CreatureBody.new()
	if not body.load(wanted):
		return false
	recipe = wanted
	plan = Plan.read(body)
	# Comme la construction et le corps vivant : le milieu des appuis au centre.
	position.z = -plan.center.z
	add_child(_skeleton)
	_rest = locals(plan)
	for i in plan.bones.size():
		_skeleton.add_bone("os_%d" % i)
		if plan.bones[i].parent >= 0:
			_skeleton.set_bone_parent(i, plan.bones[i].parent)
		_skeleton.set_bone_rest(i, _local(plan, i))
		_skeleton.set_bone_pose(i, _rest[i])
	var face := _face_on(plan.bones[plan.head], skull)
	_view.shape(plan, face["eyes"], face["mouth"])
	_view.attach(_skeleton)
	_view.grow(1.0)
	return true


## Vrai si ces deux corps ont les mêmes os.
static func alike(a: PackedByteArray, b: PackedByteArray) -> bool:
	if a == b:
		return true
	var one := CreatureBody.new()
	var two := CreatureBody.new()
	return one.load(a) and two.load(b) and one.bones().hash() == two.bones().hash()


## Ce qu'il faut garder d'une construction pour redonner son crâne à une autre taille.
static func skull_of(built: Plan, view: BoneView) -> Dictionary:
	return {"bone": built.bones[built.head], "eyes": view._eyes, "mouth": view._mouth}


## Part de l'état d'un autre squelette (`state`, `state_of`) et glisse vers le sien.
func slide_from(state: Dictionary) -> void:
	var lengths: PackedFloat32Array = state["lengths"]
	if Membrane.reduced or lengths.size() != plan.bones.size():
		return
	_from.assign(state["locals"])
	_from[0].origin.z += plan.center.z - float(state["center"])
	_ratio.resize(lengths.size())
	for i in lengths.size():
		_ratio[i] = lengths[i] / maxf(plan.bones[i].length(), 0.001)
	_share = 0.0
	_pose()


func is_sliding() -> bool:
	return _share < 1.0


## Où en sont les os, pour que les suivants partent de là.
func state() -> Dictionary:
	if _share >= 1.0:
		return state_of(plan)
	var locals: Array[Transform3D] = []
	var lengths := PackedFloat32Array()
	for i in plan.bones.size():
		locals.append(_skeleton.get_bone_pose(i))
		lengths.append(plan.bones[i].length() * lerpf(_ratio[i], 1.0, _eased()))
	return {"locals": locals, "lengths": lengths, "center": plan.center.z}


static func state_of(built: Plan) -> Dictionary:
	var lengths := PackedFloat32Array()
	for i in built.bones.size():
		lengths.append(built.bones[i].length())
	return {"locals": locals(built), "lengths": lengths, "center": built.center.z}


## La place de chaque os dans le repère du corps au repos, ailes repliées comme le corps vivant
## les porte au sol (`wing_pose.gd`) : elles ne sortent ni du cadre ni derrière les cartes.
static func folded(built: Plan) -> Array[Transform3D]:
	var placed: Array[Transform3D] = []
	var turned: Array[Basis] = []
	for bone in built.bones:
		placed.append(bone.rest)
		turned.append(Basis.IDENTITY)
	var wings := WingPose.new()
	wings.setup(built)
	if wings.folds.is_empty():
		return placed
	var flesh := Flesh.new()
	flesh.setup(built, {})
	flesh.follow(placed)
	wings.pose(Motor.new(), turned, placed, flesh, 1.0 / 60.0)
	var posed := {}
	for wing in built.wings:
		for i in wing.spar:
			posed[i] = true
		for ray: Variant in wing.rays:
			for i: int in ray:
				posed[i] = true
	# Ce qu'un os d'aile porte le suit.
	for i in built.bones.size():
		var parent := built.bones[i].parent
		if parent >= 0 and not posed.has(i):
			placed[i] = placed[parent] * _local(built, i)
	return placed


## Les places de `folded`, chacune dans le repère de son os porteur.
static func locals(built: Plan) -> Array[Transform3D]:
	var placed := folded(built)
	var out: Array[Transform3D] = []
	for i in built.bones.size():
		var parent := built.bones[i].parent
		out.append(placed[i] if parent < 0 else placed[parent].affine_inverse() * placed[i])
	return out


func _process(delta: float) -> void:
	if _share < 1.0:
		_share = minf(_share + delta / SLIDE, 1.0)
		_pose()


func _pose() -> void:
	var share := _eased()
	for i in plan.bones.size():
		_skeleton.set_bone_pose(i, _from[i].interpolate_with(_rest[i], share))
	for piece in _view.pieces:
		var wide := lerpf(_ratio[piece.bone], 1.0, share)
		piece.node.transform = Transform3D(
			piece.basis * Basis.from_scale(Vector3.ONE * wide), piece.origin * wide
		)


func _eased() -> float:
	return 1.0 - pow(1.0 - _share, 3.0)


static func _local(built: Plan, i: int) -> Transform3D:
	var bone := built.bones[i]
	if bone.parent < 0:
		return bone.rest
	return built.bones[bone.parent].rest.affine_inverse() * bone.rest


## Les orbites et la gueule de `skull`, portées sur cette tête : elle ne change que de taille et de
## place d'un choix à l'autre.
static func _face_on(head: Plan.Bone, skull: Dictionary) -> Dictionary:
	if skull.is_empty():
		return {"eyes": [], "mouth": Vector4.ZERO}
	var old: Plan.Bone = skull["bone"]
	var wide := head.length() / maxf(old.length(), 0.001)
	var move := func(point: Vector3) -> Vector3: return head.head + (point - old.head) * wide
	var eyes: Array = []
	for eye: Dictionary in skull["eyes"]:
		var moved := eye.duplicate()
		moved["center"] = move.call(eye["center"])
		moved["radius"] = float(eye["radius"]) * wide
		eyes.append(moved)
	var mouth: Vector4 = skull["mouth"]
	if mouth.z > 0.0:
		var slit: Vector3 = move.call(Vector3(0.0, mouth.y, mouth.x))
		mouth = Vector4(slit.z, slit.y, mouth.z * wide, mouth.w)
	return {"eyes": eyes, "mouth": mouth}
