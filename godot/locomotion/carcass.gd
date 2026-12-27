extends RefCounted
## Un corps qui meurt (spec 034) : la pose et la chute viennent du pont (`BodyCarcass`) ; ici on les
## donne à lire au reste du corps, et on fait taire ce qui vit (règle 7). Aucune place du monde n'est
## gardée ici : `rebase.gd` parcourt ce script, `shift_origin` prévient le pont.
##
## Emploi, depuis `creature.gd` : `docs/systemes/creatures-mort.md`, « Dans le jeu ».

const Motor := preload("motor.gd")
const Rig := preload("rig.gd")
const LivingSkin := preload("../creature/scripts/living_skin.gd")

## Paupières et gueule d'un mort, de 0 à 1 [estimé, à régler sur image]. À 0,45 la fente gardait la moitié
## de l'œil : il paraissait vivant.
const EYES_SHUT := 0.8
const JAW_OPEN := 0.18
## Secondes que les voiles mettent à finir de se poser une fois le corps couché.
const DRAPE := 2.0

var _made: RefCounted
var _since := 0.0
var _hushed := false


static func possible() -> bool:
	return ClassDB.class_exists("BodyCarcass")


## `skin` : `feet_mesh` de `creature.gd`. Faux si le pont ne sait pas, ou refuse ce corps.
func setup(body: RefCounted, rig: Rig, skin: Dictionary) -> bool:
	if not possible():
		return false
	var made: RefCounted = ClassDB.instantiate("BodyCarcass")
	var points: PackedVector3Array = skin.get("vertices", PackedVector3Array())
	var bones: PackedInt32Array = skin.get("bones", PackedInt32Array())
	var weights: PackedFloat32Array = skin.get("weights", PackedFloat32Array())
	# La peau seule : les voiles la suivent, et leur toile cousue au dos porterait le corps.
	var own: int = skin.get("web_from", points.size())
	if own > 0 and own < points.size():
		var slots := roundi(float(bones.size()) / points.size())
		points = points.slice(0, own)
		bones = bones.slice(0, own * slots)
		weights = weights.slice(0, own * slots)
	if made.call("setup", body, rig.flesh.thick, rig.flesh.taper, points, bones, weights):
		_made = made
	return _made != null


## La chute, depuis la pose montrée. `side` : flanc au sol, −1 le gauche, 1 le droit ; `rest` : place
## finale, au sol, milieu du corps.
func die(
	rig: Rig, motor: Motor, side: int, rest: Vector3, seed: int, space: PhysicsDirectSpaceState3D
) -> void:
	if is_dead():
		return
	var folds: Array[Dictionary] = []
	for fold in rig.wings.folds:
		folds.append({"open": fold.open, "fan": fold.fan, "arm": fold.arm})
	var pace := motor.forward() * motor.speed
	_made.call("die", rig.shown, folds, pace, rest, motor.heading, side, seed, space)


## Couché tout de suite, à la place du corps.
func lie_dead(
	rig: Rig, motor: Motor, side: int, seed: int, space: PhysicsDirectSpaceState3D
) -> void:
	if is_dead():
		return
	var at := Vector3(motor.position.x, motor.floor_height, motor.position.y)
	_made.call("lie_dead", at, motor.heading, side, seed, space)
	_since = DRAPE
	_read(rig, 0.0, space)


## Une image. Vrai tant que le corps ou ses voiles bougent : après, il n'y a plus rien à poser.
func advance(rig: Rig, delta: float, space: PhysicsDirectSpaceState3D) -> bool:
	if not is_dead() or _since > DRAPE:
		return false
	if is_settled():
		_since += delta
		return true
	_read(rig, delta, space)
	return true


## La pose du pont, là où le reste du corps la lit d'habitude.
func _read(rig: Rig, delta: float, space: PhysicsDirectSpaceState3D) -> void:
	var pose: Array[Transform3D] = _made.call("advance", delta, space)
	if pose.is_empty():
		return
	# `_write_pose` écrit `shown` quand la pose ne vient pas de `BodyRig`.
	rig.rust = null
	rig.pose = pose
	rig.shown = pose
	rig.drive.tone.fill(0.0)
	var folds: Array = _made.call("folds")
	for i in mini(folds.size(), rig.wings.folds.size()):
		for key: String in folds[i]:
			rig.wings.folds[i].set(key, folds[i][key])
	rig.flesh.follow(pose)


## Règle 7 : plus de souffle, de regard, de clignement, de sac qui bat ni de voix. À appeler après avoir
## écrit la pose : la mâchoire suit l'os de la tête.
func hush(skin: LivingSkin, voice: Node) -> void:
	skin.jaw(JAW_OPEN, 0.0)
	if _hushed:
		return
	_hushed = true
	skin.lie_still(EYES_SHUT)
	if voice.has_method("stop"):
		voice.call("stop")


func shift_origin(by: Vector3) -> void:
	if _made != null:
		_made.call("shift", by)


func is_dead() -> bool:
	return _made != null and _made.call("is_dead")


func is_settled() -> bool:
	return _made != null and _made.call("is_settled")


func feeding_point(from: Vector3) -> Vector3:
	return _made.call("feeding_point", from) if _made != null else Vector3.INF


func lying_frame() -> Dictionary:
	return _made.call("lying_frame") if _made != null else {}
