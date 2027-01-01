extends "res://world/open_drink_proof.gd"
## Mordre et manger une carcasse, côté écran, sans affichage et sans monde (spec 054, morceau C) :
## une vie (`open_life.gd`), sa bouche, sa chair et sa morsure vraies, de vrais corps, sur un sol,
## des bêtes et une règle d'essai. La règle se prouve en Rust et par `open_carcass_proof.gd` ; le
## geste seul, par `mouthful_proof.gd` et `open_jaws_proof.gd`.
##
##   godot --headless --path godot --script res://world/open_flesh_proof.gd
##
## `--pair=3:4` : ce mangeur sur cette morte (numéros de `CreatureBody.sample`).
## Rend `FLESH: PASS` ou `FLESH: FAIL …`.

const Bench := preload("res://locomotion/mouthful_proof.gd")
const BiteSound := preload("res://audio/ambience/bite_sound.gd")
const Drink := preload("res://world/open_drink_proof.gd")
const Flaws := preload("res://locomotion/carcass_bites_bench.gd")
const OpenBite := preload("res://world/open_bite.gd")
const OpenFlesh := preload("res://world/open_flesh.gd")
const Settings := preload("res://ui/settings.gd")

## La morte d'essai : son numéro, son jour et ce qu'elle pèse (g).
const DEAD := 11
const DAY := 1
const WEIGHT := 40000
## Mangeur et morte, du premier essayé au dernier : le premier couple où la gueule trouve la peau.
const PAIRS: Array[Vector2i] = [Vector2i(3, 4), Vector2i(4, 3), Vector2i(6, 4), Vector2i(3, 6)]
## Une prise commence en moins de tant de secondes, et finit, mâchée, en moins de tant.
const SOON_HELD := 25.0
const DONE := 12.0
## De la touche relâchée à la tête libre (s).
const FREED := 1.5

var _body: Creature
var _dead: Creature
var _life: Life
var _field: Field
var _jaws: Jaws
var _teeth: Teeth
var _steps: Array[StringName] = []
var _errors := Flaws.Errors.new()


## Ce que `HerdSim` répond, en petit : trois à-coups, puis la chair cède.
class Jaws:
	extends Bench.Rule

	## Une carcasse à portée ; aucune place où mordre.
	var here := true
	var closed := false

	func set_player_body(_body: CreatureBody) -> bool:
		return true

	func body(_species: int) -> Dictionary:
		return {"mass_g": WEIGHT}

	func aim(id: int, day: int, place: Dictionary) -> Dictionary:
		return {"why": 8} if closed else super(id, day, place)

	func grip(id: int, day: int, place: Dictionary) -> int:
		var no := super(id, day, place)
		row.merge({"carcass_g": WEIGHT, "thick": false, "layer": 0, "species": 0})
		return no

	func flesh_count() -> int:
		return bites.size()

	func carcasses() -> Array[Dictionary]:
		var left := 1000 - 20 * bites.size()
		var line := {"id": DEAD, "day": DAY, "species": 0, "carcass_g": WEIGHT, "left_pm": left}
		line.merge({"count": bites.size(), "bites": bites.duplicate()})
		return [line] as Array[Dictionary]

	func nearest_flesh(_within: float) -> Dictionary:
		return {"id": DEAD, "day": DAY, "in_reach": true} if here else {}


class Belly:
	extends Drink.Rule

	var allowed := true

	func follow_herds(_herds: RefCounted) -> void:
		pass

	func may_bite() -> bool:
		return allowed

	func provoke() -> bool:
		return allowed


## Les bêtes du monde : une morte, et une vivante devant la gueule si `ahead` le dit.
class Pack:
	extends Node3D

	signal bitten(outcome: int, species: int, id: int)

	var _sim: RefCounted
	var _beasts := {}
	var dead: Creature
	var ahead := -1
	var asked := 0

	func can_bite() -> bool:
		return _sim != null

	func bite() -> bool:
		asked += 1
		_sim.call("let_go")
		return true

	func nearest_ahead(_within: float) -> int:
		return ahead

	func carcass(_id: int) -> Dictionary:
		return {"day": DAY} if dead != null else {}

	func lying_body(_id: int) -> Creature:
		return dead

	func tell(outcome: int, id: int) -> void:
		bitten.emit(outcome, 0 if id >= 0 else -1, id)


## Ce que la gueule fait entendre, dans l'ordre.
class Teeth:
	extends BiteSound

	var played: Array[StringName] = []

	func lunge(_by: int, _kg: float, _at: Vector3) -> void:
		played.append(&"lunge")

	func bite(
		outcome: StringName,
		_by: int,
		_on: int,
		_by_kg: float,
		_on_kg: float,
		_at: Vector3,
		_force := 0.6,
		_hide := 0.0
	) -> void:
		played.append(outcome)

	func grip(
		_by: int,
		_kg: float,
		_on_kg: float,
		_at: Vector3,
		_matter: StringName,
		_hide := 0.0,
		_force := 0.6
	) -> void:
		played.append(&"grip")

	func tug(
		_by: int,
		_kg: float,
		_on_kg: float,
		_at: Vector3,
		_matter: StringName,
		_index: int,
		_tugs: int,
		_hide := 0.0,
		_pull_pm := 0
	) -> void:
		played.append(&"tug")

	func gave(
		_by: int,
		_kg: float,
		_on_kg: float,
		_at: Vector3,
		_matter: StringName,
		_hide := 0.0,
		_tear_mm := -1
	) -> void:
		played.append(&"gave")

	func let_go(_by: int, _kg: float, _on_kg: float, _at: Vector3, _matter: StringName) -> void:
		played.append(&"let_go")

	func gulp(_by: int, _kg: float, _at: Vector3) -> void:
		played.append(&"gulp")

	func hush(_by: int) -> void:
		played.append(&"hush")


## Le nœud des sons du monde, et la bouche de la rive.
class Ears:
	extends Node

	var bites := Teeth.new()


class Maw:
	extends Drink.Mouth

	var heard: Array[StringName] = []

	func chew(kind: StringName, _mass := 20.0) -> void:
		heard.append(StringName("chew_" + kind))

	func bite(kind: StringName, _mass := 20.0) -> void:
		heard.append(StringName("bite_" + kind))


class Arm:
	var reach := 5.0


class Beast:
	var body: Creature


class Field:
	extends Drink.World

	var _herds := Pack.new()
	var _sound := Ears.new()
	var _camera := Arm.new()

	func hears(_action: String) -> bool:
		return true


func _run() -> void:
	OS.add_logger(_errors)
	await process_frame
	for action in ["creature_act", "creature_crouch", "creature_bite"]:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
	# Avant le sol solide : un nageur s'y poserait.
	await _drinks()
	_ground()
	await physics_frame
	await physics_frame
	if await _set_table():
		await _eats()
		await _is_refused()
		await _lets_go()
		await _bites_while_eating()
		await _finds_no_place()
		await _eats_a_plant()
		await _has_no_fauna()
	if not _errors.found.is_empty():
		_bad.append("%d engine errors, first: %s" % [_errors.found.size(), _errors.found[0]])
	print("FLESH: %s" % ("PASS" if _bad.is_empty() else "FAIL " + ", ".join(_bad)))
	quit(0 if _bad.is_empty() else 1)


func _ground() -> void:
	var slab := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	slab.add_child(shape)
	root.add_child(slab)


## La vie de l'eau, avec en plus la chair et la morsure, comme `open_life.gd` les crée.
func _alive(body: Creature) -> Life:
	_field = Field.new()
	root.add_child(_field)
	_jaws = Jaws.new()
	_jaws.number = BiteSound.PLAYER
	_field._herds._sim = _jaws
	_teeth = _field._sound.bites
	var life := Life.new()
	life.player = body
	life._world = _field
	life._sim = Belly.new()
	life._site = {"at": Vector2i.ZERO, "mouth": 0.0}
	life.land = Life.Scene.new(_field.land, _field._lakes)
	life._den = OpenDen.new(_field.land, OpenDen.Den.new())
	life._ambience = Maw.new()
	life.now = {"target": 0, "meal": -1, "water": 0, "thirst": 0.3, "hunger": 0.3, "hour": 0.2}
	life.now.merge({"over": false, "sheltered": false, "pace": 1.0})
	life._table = OpenTable.new(life)
	life._flesh = OpenFlesh.new(life)
	life._bite = OpenBite.new(life)
	_steps.clear()
	body.fed.connect(func(step: StringName, _at: Vector3) -> void: _steps.append(step))
	_teeth.played.clear()
	return life


# --- L'eau et les plantes, comme avant ---


## Une gorgée à la nage va à son bout, par les mêmes appels que le monde.
func _drinks() -> void:
	var body := await _grown(4)
	var life := _alive(body)
	_jaws.here = false
	_field._herds.ahead = -1
	_field.land.ground.pools = [[Vector2.ZERO, 2.6, 3.0]]
	for i in 300:
		_go(body, 3.0)
	life.now["target"] = OpenTable.DRINK
	life.now["water"] = FRESH
	life.held = true
	for i in 480:
		life._time += STEP
		body.wish = Vector2.ZERO
		body.wish_speed = 0.0
		life.drive(STEP)
		life.lunge(STEP)
		_go(body, 3.0, false)
		life.unlunge()
		life.dine(STEP)
	_check("drinking is not cut (%s)" % [_steps], &"lap" in _steps or &"swallow" in _steps)
	_check("and makes no sound of flesh", _teeth.played.is_empty())
	_bury(life)


func _eats_a_plant() -> void:
	await _release()
	_jaws.here = false
	var node := MeshInstance3D.new()
	var stem := CylinderMesh.new()
	stem.height = 0.3
	stem.top_radius = 0.08
	stem.bottom_radius = 0.08
	node.mesh = stem
	# À l'écart de la morte.
	_body.move_to(Vector2(20.0, 20.0), 0.0)
	for i in 30:
		_frame()
	var spot: Vector2 = _life._table._ideal()
	node.position = Vector3(spot.x, 0.15, spot.y)
	_life._plants[1] = node
	_life._sim.reach = 3.0
	_life.now["target"] = OpenTable.EAT
	_life.now["meal"] = 1
	_steps.clear()
	_teeth.played.clear()
	_life.held = true
	var ate := await _until(func() -> bool: return &"swallow" in _steps, DONE, false)
	_check("a plant is eaten to the end (%s)" % [_steps], ate and &"chew" in _steps)
	_check("with the sounds of a plant", &"chew_tendre" in _life._ambience.heard)
	_check("and none of flesh", _teeth.played.is_empty())
	_life._plants.clear()
	node.free()


# --- La carcasse ---


## Une morte couchée, et le mangeur à son flanc.
func _set_table() -> bool:
	var pairs := PAIRS.duplicate()
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--pair="):
			var cut := argument.trim_prefix("--pair=").split(":")
			pairs = [Vector2i(int(cut[0]), int(cut[1]))] as Array[Vector2i]
	for pair: Vector2i in pairs:
		_dead = await _grown_dead(pair.y)
		_body = await _grown(pair.x)
		if _stand_beside():
			print("FLESH: body %d eats body %d" % [pair.x, pair.y])
			_life = _alive(_body)
			_field._herds.dead = _dead
			var slit: float = _body._skin.mouth_shape().z
			_jaws.size = Vector2i(
				clampi(roundi(slit * 900), 20, 180), clampi(roundi(slit * 1000), 20, 200)
			)
			return true
		_body.queue_free()
		_dead.queue_free()
		await process_frame
	_check("a body that reaches a dead one", false)
	return false


func _grown_dead(number: int) -> Creature:
	var look: Dictionary = Looks.walker(number)
	if look.has("pattern"):
		look["pattern"]["levels"] = true
	var body := Creature.new()
	_check("the dead body %d is built" % number, body.grow(CreatureBody.sample(number), look))
	while not body.is_grown():
		await process_frame
	root.add_child(body)
	body.setup(Vector2.ZERO, PI * 0.5)
	body.lie_dead(1, 54)
	return body


## Le museau presque sur la peau, d'un côté ou de l'autre (`mouthful_proof.gd`, `_meal`).
func _stand_beside() -> bool:
	if not _dead.is_settled():
		return false
	var trunk := _dead.plan.trunk
	var middle: Vector3 = _dead.rig.shown[trunk[trunk.size() / 2]].origin
	for side: Vector3 in [Vector3.BACK, Vector3.FORWARD]:
		var at := _skin_from(middle, side)
		if not at.is_finite():
			continue
		var start := at + side * (_body._length() * 0.6 + 0.2 * _body.plan.hip_height)
		_body.move_to(Vector2(start.x, start.z), atan2(-side.x, -side.z))
		for i in 30:
			_body.advance(STEP)
		return true
	return false


func _skin_from(middle: Vector3, side: Vector3) -> Vector3:
	var space: PhysicsDirectSpaceState3D = root.get_world_3d().direct_space_state
	var tall: float = _dead.lying_frame()["tall"]
	var crowned := _body.is_crowned()
	var high := tall * 0.75
	if crowned:
		high = clampf(_body.rig.mouth_at.y, 0.3 * tall, 0.75 * tall)
	var ahead := (-side - Vector3.UP * (0.1 if crowned else 0.9)).normalized()
	var from := Vector3(middle.x, high, middle.z) + side * tall
	var up := ahead.cross(Vector3.RIGHT).abs()
	var place: Dictionary = _dead.carcass().place_under(from, ahead, up, space)
	return place.get("point", Vector3.INF)


## Une image, dans l'ordre d'`open_world.gd`. `flesh` : la règle propose ce qu'elle a de chair.
func _frame(push := Vector2.ZERO, flesh := true) -> void:
	_body.wish = push
	_body.wish_speed = _body.motor.walk_speed if push != Vector2.ZERO else 0.0
	if flesh:
		_life.now["target"] = OpenTable.EAT if _jaws.here else 0
		_life.now["meal"] = OpenFlesh.FLESH if _jaws.here else -1
	_life._time += STEP
	_life.drive(STEP)
	_life.lunge(STEP)
	_body.advance(STEP)
	_life.unlunge()
	_jaws.step(STEP)
	_dead.advance(STEP)
	_life.dine(STEP)


func _until(done: Callable, seconds: float, flesh := true) -> bool:
	for i in ceili(seconds / STEP):
		_frame(Vector2.ZERO, flesh)
		if done.call():
			return true
		if i % 30 == 29:
			await process_frame
	return false


func _count(what: StringName) -> int:
	return _teeth.played.count(what)


## Touche relâchée, tête libre, gueule prête : l'essai suivant part de rien.
func _release() -> void:
	_life.held = false
	var free := func() -> bool: return not _body.is_feeding() and _jaws.can_grip()
	await _until(free, 8.0)
	_steps.clear()
	_teeth.played.clear()


func _eats() -> void:
	_frame()
	_check("« Manger » is offered", _life.offered() == OpenTable.EAT)
	_life.held = true
	var held := await _until(func() -> bool: return _count(&"grip") > 0, SOON_HELD)
	_check("holding the key starts a grip", held)
	if not held:
		return
	_check("not before the teeth touch", &"touch" in _steps)
	var down := await _until(func() -> bool: return _count(&"gulp") > 0, DONE)
	_check("the flesh gives, and goes down (%s)" % [_teeth.played], down)
	_check("one bite on the body", _dead.carcass().bites().size() == 1)
	var order: Array[StringName] = [&"grip", &"tug", &"tug", &"tug", &"gave", &"gulp"]
	_check("each sound once, in order", _teeth.played == order)
	_check("the chewing of flesh, not its old bite", _life._ambience.heard.has(&"chew_chair"))
	_check("no second sound of a bite", not _life._ambience.heard.has(&"bite_chair"))
	var again := await _until(func() -> bool: return _jaws.bites.size() > 1, SOON_HELD)
	_check("the key still held, a second bite", again)
	# Assez de temps pour la mâcher.
	await _until(func() -> bool: return _count(&"gulp") > 1, DONE)


func _is_refused() -> void:
	await _release()
	_jaws.refuses = true
	_life.held = true
	var asked := await _until(func() -> bool: return not _jaws.refuses, SOON_HELD)
	_check("a grip is asked", asked)
	_frame()
	_frame()
	_check("a refusal is not heard (%s)" % [_teeth.played], _teeth.played.is_empty())
	_check("nor does it hold", _jaws.grips().is_empty())


func _lets_go() -> void:
	await _release()
	_life.held = true
	var held := await _until(func() -> bool: return _count(&"tug") > 1, SOON_HELD)
	_check("it pulls", held)
	_life.held = false
	_frame()
	_check("released: the grip ends in the frame", _jaws.grips().is_empty())
	_check("and is heard once", _count(&"let_go") == 1 and not _life._flesh.is_on())
	var free := await _until(func() -> bool: return not _body.is_feeding(), FREED)
	_check("the head comes back up", free and _count(&"let_go") == 1)
	# Le manche, touche tenue : il part à l'image même.
	await _release()
	_life.held = true
	if not await _until(func() -> bool: return _count(&"tug") > 0, SOON_HELD):
		_check("it pulls once more", false)
		return
	_frame(Vector2(0.0, -1.0))
	_check("pushing the stick lets go", _jaws.grips().is_empty())
	_check("and the body is free to leave", _body.wish == Vector2(0.0, -1.0))


# --- Mordre ---


func _bites_while_eating() -> void:
	await _release()
	_life.held = true
	var held := await _until(func() -> bool: return _count(&"tug") > 0, SOON_HELD)
	_check("it pulls before the bite", held)
	var pack := _field._herds
	await _press()
	_check("the key asks for one bite", pack.asked == 1 and _count(&"lunge") == 1)
	_check("the bite lets go of the flesh", _jaws.grips().is_empty() and not _body.is_feeding())
	_life.held = false
	await _wait(0.28)
	pack.tell(OpenBite.MISSED, -1)
	await _wait(0.5)
	_check("a miss clacks once", _count(BiteSound.MISSED) == 1)
	# Les dents se touchent avant que l'issue soit lue.
	await _press()
	await _wait(0.4)
	_check("not before the outcome", _count(BiteSound.MISSED) == 1)
	pack.tell(OpenBite.MISSED, -1)
	await _wait(0.3)
	_check("then once more", _count(BiteSound.MISSED) == 2)
	pack.ahead = 5
	var beast := Beast.new()
	beast.body = _dead
	pack._beasts[5] = beast
	_check("« Mordre » is taught", _life._bite._can_teach())
	await _feel()
	for i in OpenBite.LEARNT - 1:
		await _press()
		await _wait(0.1)
		pack.tell(OpenBite.WOUNDED, 5)
		await _wait(0.6)
	_check("a hit sounds once", _count(BiteSound.WOUNDED) == OpenBite.LEARNT)
	_check("and never clacks", _count(BiteSound.MISSED) == 2)
	_check("three hits, and it is learnt", not _life._bite._can_teach())
	_life._sim.allowed = false
	var before := pack.asked
	await _press()
	_check("the rule says no: nothing happens", pack.asked == before and not _life.is_biting())
	_life._sim.allowed = true
	pack.ahead = -1


## Une morsure qui porte, vue de la caméra : elle part, s'arrête, revient, et n'en garde rien.
func _feel() -> void:
	var eye := Camera3D.new()
	root.add_child(eye)
	var most := 0.0
	var last := INF
	await _press()
	for i in 60:
		if i == 6:
			_field._herds.tell(OpenBite.WOUNDED, 5)
		_frame()
		eye.global_transform = Transform3D.IDENTITY
		_life.jolt(eye, STEP)
		last = eye.global_position.length()
		most = maxf(most, last)
	_check("the camera goes with the bite (%.2f m)" % most, most > 0.2)
	_check("and keeps nothing of it", last < 0.0001)
	await process_frame
	Settings.value("calm_shake")
	Settings._values["calm_shake"] = true
	_life._bite._kick = 0.0
	_life._bite._outcome = -1
	eye.global_transform = Transform3D.IDENTITY
	_life.jolt(eye, 0.1)
	_check("calm: it does not move", eye.global_position == Vector3.ZERO)
	Settings._values["calm_shake"] = false
	_life._bite.forget()
	eye.free()


## Un appui, sur une image.
func _press() -> void:
	await process_frame
	Input.action_press("creature_bite")
	_frame()
	Input.action_release("creature_bite")
	await process_frame


func _wait(seconds: float) -> void:
	await _until(func() -> bool: return false, seconds)


# --- Se taire ---


func _finds_no_place() -> void:
	await _release()
	_jaws.closed = true
	_life.held = true
	var silent := await _until(func() -> bool: return _life._flesh._barren, 10.0)
	_check("no place at all: it gives up", silent)
	_frame()
	_check("the head never went down", not &"touch" in _steps and _teeth.played.is_empty())
	_check("« Manger » is no longer offered", _life.offered() == 0)
	_life.held = false
	_frame()
	_check("the key released, it is again", _life.offered() == OpenTable.EAT)
	_jaws.closed = false


func _has_no_fauna() -> void:
	await _release()
	_field._herds._sim = null
	_life.held = true
	_life.now["target"] = 0
	for i in 30:
		_life.drive(STEP)
		_body.advance(STEP)
		_life.dine(STEP)
	await process_frame
	Input.action_press("creature_bite")
	_life.drive(STEP)
	Input.action_release("creature_bite")
	var still := not _life.is_biting() and _teeth.played.is_empty()
	_check("without fauna, nothing bites nor eats", still)


func _check(what: String, good: bool) -> void:
	print("FLESH: %s: %s" % [what, "yes" if good else "NO"])
	if not good:
		_bad.append(what)
