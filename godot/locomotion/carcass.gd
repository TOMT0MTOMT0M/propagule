extends RefCounted
## Un corps qui meurt (spec 034) : la pose et la chute viennent du pont (`BodyCarcass`) ; ici on les
## donne à lire au reste du corps, et on fait taire ce qui vit (règle 7). Aucune place du monde n'est
## gardée ici : `rebase.gd` parcourt ce script, `shift_origin` prévient le pont.
##
## Emploi, depuis `creature.gd` : `docs/systemes/creatures-mort.md`, « Dans le jeu ».

const Motor := preload("motor.gd")
const Rig := preload("rig.gd")
const LivingSkin := preload("../creature/scripts/living_skin.gd")
const Wounds := preload("../creature/scripts/wounds.gd")
const Spill := preload("../creature/scripts/wound_spill.gd")

## Paupières et gueule d'un mort, de 0 à 1 [estimé, à régler sur image]. À 0,45 la fente gardait la moitié
## de l'œil : il paraissait vivant.
const EYES_SHUT := 0.8
const JAW_OPEN := 0.18
## Secondes que les voiles mettent à finir de se poser une fois le corps couché.
const DRAPE := 2.0
## Le morceau a presque la largeur de la bouchée : `wounds.morsel` prend la demi-mesure pour largeur.
const STRIP := 1.7

var _made: RefCounted
var _since := 0.0
var _hushed := false
## La peau du corps (`feet_mesh`), en lecture seule, et si le pont l'a déjà.
var _skin := {}
var _worn := false
## Les bouchées de la règle, telles quelles ; la plaie et ce qui en tombe, nuls tant que rien n'a mordu.
var _bites: Array[Dictionary] = []
var _wounds: Wounds
var _spill: Spill
## Celui dont l'image montre la prise : la peau n'en montre qu'une à la fois. -1 : personne.
var _lifted := -1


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
		_skin = skin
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
	if _lifted >= 0 and not is_tugged():
		# Revenu au calme, ou son mangeur a disparu.
		_lay_flat()
	if is_tugged():
		# Les voiles suivent, puis se reposent.
		_since = 0.0
		_show(rig, _made.call("stir", delta, space))
		return true
	if not is_dead() or _since > DRAPE:
		return false
	if is_settled():
		_since += delta
		return true
	_read(rig, delta, space)
	return true


## La pose du pont, là où le reste du corps la lit d'habitude.
func _read(rig: Rig, delta: float, space: PhysicsDirectSpaceState3D) -> void:
	_show(rig, _made.call("advance", delta, space))


func _show(rig: Rig, pose: Array[Transform3D]) -> void:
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


# --- La carcasse entamée (spec 054) : mordre et tirer. Places et sens sont ceux du monde ; une place a les
# --- clés de `HerdSim`. Le corps est couché, sinon tout rend vide ou faux.


## La place sous une gueule (milieu de la bouche, museau, axe où s'ouvre la mâchoire), à donner à
## `HerdSim.aim` ; plus `point` et `normal`, où elle est. Balaie la peau : au geste, pas à chaque image.
func place_under(at: Vector3, ahead: Vector3, up: Vector3, space: PhysicsDirectSpaceState3D) -> Dictionary:
	return _made.call("under", at, ahead, up, space) if _wear() else {}


## `point`, `normal`, `ahead` d'une place, sur le corps tel qu'il est : la gueule descend là, dans ce sens.
func place_shown(place: Dictionary) -> Dictionary:
	return _made.call("shown", place) if _wear() else {}


## Les `bites` de `HerdSim.carcasses()`, pour `wounds.mark` ; puis leurs rotations, pour `wounds.carry`.
func hollows(bites: Array[Dictionary]) -> Array[Dictionary]:
	var none: Array[Dictionary] = []
	return _made.call("hollows", bites) if _wear() else none


func turns(skeleton: Transform3D) -> Array[Quaternion]:
	var none: Array[Quaternion] = []
	return _made.call("turns", skeleton) if _wear() else none


## La plaie, à la première gueule. Faux si le pont n'a pas cette peau.
func open(skin: LivingSkin, plan: RefCounted, skeleton: Skeleton3D, mesh: Dictionary, number: int, body: RefCounted) -> bool:
	if _wounds == null and _wear():
		_wounds = Wounds.new()
		_wounds.setup(skin, plan, skeleton, mesh, number, body)
		_spill = Spill.new()
		skeleton.get_parent().add_child(_spill)
	return _wounds != null


## Rend la peau entière : une gueule l'a pincée, rien n'a cédé, et le corps va resservir.
func close() -> void:
	if _wounds != null:
		_wounds.close()
		_spill.queue_free()
		_wounds = null
		_spill = null


func is_bitten() -> bool:
	return not _bites.is_empty()


## Le morceau qu'arrachera cette bouchée (une place et ses mesures) ; nul si la peau ne la porte pas.
func morsel(bite: Dictionary) -> MeshInstance3D:
	var hollow := hollow_of(bite)
	if _wounds == null or hollow.is_empty():
		return null
	var wide: float = hollow["wide"]
	hollow["wide"] = wide * STRIP
	return _wounds.morsel(hollow)


func bites() -> Array[Dictionary]:
	return _bites


## Une ligne de `HerdSim.carcasses()` : ses `bites`, ce qui a maigri, ce qui reste.
func mark(row: Dictionary, skeleton: Transform3D, at_once: bool) -> void:
	_bites.assign(row["bites"])
	var lean: PackedInt32Array = row.get("lean_pm", PackedInt32Array())
	var left: int = row.get("left_pm", 1000)
	_wounds.mark(hollows(_bites), lean, left, at_once)
	carry(skeleton)


## Le corps a bougé : les creux le suivent.
func carry(skeleton: Transform3D) -> void:
	if _wounds != null and is_bitten():
		_wounds.carry(turns(skeleton))


## Le creux que fera une bouchée qui n'est pas encore dans la liste ; vide si la peau ne la porte pas.
func hollow_of(bite: Dictionary) -> Dictionary:
	var all: Array[Dictionary] = _bites.duplicate()
	all.append(bite)
	var found := hollows(all)
	# Le pont garde la dernière liste pour `turns` : on lui rend la vraie.
	var known := hollows(_bites).size()
	if found.size() <= known:
		return {}
	return found[-1]


## Ce qui tombe à la rupture, et la tache au pied du corps. `at`, `toward` : la gueule et le mangeur, dans le
## monde ; `wide` : demi-largeur de l'empreinte.
func spill(at: Vector3, toward: Vector3, wide: float, floor_height: float) -> void:
	if _spill != null:
		var foot := _wounds.foot(at, toward)
		_spill.spill(at, Vector3(foot.x, floor_height, foot.z), wide)


## Le ressort : `grip` à la prise acceptée et à chaque reprise, `pull` à chaque image, `let_go` quand la chair
## cède ou que la gueule lâche. `advance` fait le reste, jusqu'au calme. `mass` en kilos, `wide` en mètres.
func grip(eater: int, place: Dictionary, toward: Vector3, mass: float, wide: float) -> bool:
	return _wear() and _made.call("grip", eater, place, toward, mass, wide)


func pull(eater: int, pull_pm: int) -> void:
	if _made != null:
		_made.call("pull", eater, pull_pm)


func let_go(eater: int) -> void:
	if _made != null:
		_made.call("let_go", eater)


## Vrai tant qu'une gueule tient ce corps, ou qu'il revient.
func is_tugged() -> bool:
	return _made != null and not _made.call("is_still")


## `at`, `on`, `by`, `across`, `turn` de `wounds.tug`, dans le repère du squelette ; vide quand la peau est revenue.
func strain(eater: int, skeleton: Transform3D) -> Dictionary:
	return _made.call("strain", eater, skeleton) if _made != null else {}


## La peau pincée, à l'image. `teeth` : où sont les dents, dans le monde ; `part` : à quel point elle les a rejointes, de
## 0 à 1 ; `size` : largeur et longueur de l'empreinte (m). Faux quand elle est revenue.
func stretch(eater: int, skeleton: Transform3D, teeth: Vector3, part: float, size: Vector2) -> bool:
	var told := strain(eater, skeleton)
	if told.is_empty():
		if _lifted == eater:
			_lay_flat()
		return false
	if _wounds == null or (_lifted >= 0 and _lifted != eater):
		return true
	_lifted = eater
	var on: Vector3 = told["on"]
	var by: Vector3 = told["by"]
	var at: Vector3 = told["at"]
	var across: Vector3 = told["across"]
	var turn: Quaternion = told["turn"]
	by = by.lerp(skeleton.affine_inverse() * teeth - on, part)
	_wounds.tug(at, on, by, size.x * 0.5, size.y * 0.5, across, turn)
	return true


func _lay_flat() -> void:
	_lifted = -1
	if _wounds != null:
		_wounds.tug(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, 0.01, 0.01)


## La peau n'est donnée au pont qu'à la première gueule : la plupart des morts ne sont jamais mordus.
func _wear() -> bool:
	if _made == null or _worn or not _skin.has("normals"):
		return _worn
	var own: int = _skin.get("web_from", _skin["vertices"].size())
	var slots: int = _skin["bones"].size() / _skin["vertices"].size()
	_worn = _made.call(
		"wear",
		_skin["vertices"].slice(0, own),
		_skin["normals"],
		_skin["indices"],
		_skin["horn"],
		_skin["bones"].slice(0, own * slots),
		_skin["weights"].slice(0, own * slots)
	)
	return _worn
