extends "carcass_bites_bench.gd"
## Preuve d'une bouchée de carcasse, du pincement à la déglutition (spec 054, morceau E ; `mouthful.gd`).
##
##   godot --headless --path godot --script res://locomotion/mouthful_proof.gd -- --bodies=<dossier> --meals=15:31,slab:7
##   godot --path godot --windowed --script res://locomotion/mouthful_proof.gd -- --bodies=<dossier> --meals=… --shots=<dossier>
##
## `--meals` : mangeur:carcasse ; un mangeur est un numéro de `species.json`, ou `slab`, `fan` (corps de départ).
## `--from=back` : du côté du dos. `--cuts=+tug` : les images de ces essais-là (ici le repas entier et le lâcher).
## La règle est jouée ici (`Rule`) : trois à-coups de 0,9 s, puis la chair cède. Rend `MOUTHFUL: PASS`.

const Creature := preload("creature.gd")
const Mouthful := preload("mouthful.gd")

const EATER := 7
const TUG := 0.9
const SAMPLES := {"fan": 3, "slab": 4, "stilts": 5, "string": 6}
## La peau pincée et les dents, au pire, une fois la prise assise (m) ; l'élan du corps, en hanches ; ce que glisse
## un pied posé pendant toute la prise (m) ; la bouche d'une image à l'autre, quand on lâche (m/s).
const GLUED := 0.03
const LEANS := 0.1405
const SLIDES := 0.02
const FLICK := 4.0
## Un organe de la couronne ne se rapproche pas du tronc de plus que tant (hanches).
const FOLDED := 0.12
## Une prise commence en moins de tant de secondes.
const SOON := 25.0
## La bouchée suivante est à côté : d'au moins tant de largeurs d'empreinte.
const BESIDE := 0.5


## Ce que `HerdSim` répond au joueur, en petit.
class Rule:
	extends RefCounted
	var number := 0
	var size := Vector2i(100, 100)
	var refuses := false
	var bites: Array[Dictionary] = []
	var row := {}
	var told: Array[Dictionary] = []
	var _no := 0
	var _since := -1.0
	var _rest := 0.0

	func aim(_id: int, _day: int, place: Dictionary) -> Dictionary:
		return place.merged({"why": -1})

	func any_place(_id: int, _day: int) -> Dictionary:
		return {"why": 3}

	func can_grip() -> bool:
		return _since < 0.0 and _rest <= 0.0

	func grip(id: int, day: int, place: Dictionary) -> int:
		_no += 1
		row = place.merged({"eater": number, "grip_no": _no, "id": id, "day": day, "tug": 0, "tugs": 3, "pull_pm": 0})
		row.merge({"wide_mm": size.x, "long_mm": size.y})
		if refuses:
			refuses = false
			told.append(row.merged({"refused": true, "gave": false, "rank": -1, "why": 2, "torn_mm": 0}))
		else:
			_since = 0.0
		return _no

	func let_go() -> bool:
		if _since < 0.0:
			return false
		_since = -1.0
		_rest = 3.0
		told.append(row.merged({"refused": false, "gave": false, "rank": -1, "why": 0, "torn_mm": 0}))
		return true

	## Vrai si la chair vient de céder : la liste a changé.
	func step(delta: float) -> bool:
		_rest -= delta
		if _since < 0.0:
			return false
		_since += delta
		var tug := int(_since / 0.9)
		if tug < 3:
			row["tug"] = tug
			row["pull_pm"] = int(fmod(_since, 0.9) / 0.9 * 1000.0)
			return false
		_since = -1.0
		_rest = 3.0
		var bite := row.duplicate()
		bite.merge({"tear_mm": size.y, "deep_mm": roundi(size.x * 0.35), "mouth": 4, "layer": 1})
		bites.append(bite)
		told.append(row.merged({"refused": false, "gave": true, "rank": bites.size() - 1, "why": -1, "torn_mm": size.y}))
		return true

	func grips() -> Array[Dictionary]:
		var now: Array[Dictionary] = []
		if _since >= 0.0:
			now.append(row)
		return now

	func ends() -> Array[Dictionary]:
		var now: Array[Dictionary] = told.duplicate()
		told.clear()
		return now


var _clock := 0.0
var _steps := []


func _run() -> void:
	for argument in OS.get_cmdline_user_args():
		var cut := argument.trim_prefix("--").split("=", true, 1)
		_options[cut[0]] = cut[1] if cut.size() > 1 else ""
	var sheet: Variant = JSON.parse_string(FileAccess.get_file_as_string(_options["bodies"].path_join("species.json")))
	for entry: Dictionary in sheet["species"]:
		_species[int(entry["number"])] = entry
	_ground()
	await physics_frame
	await physics_frame
	if _options.has("shots"):
		_light()
		while not _skin_script.down_ready():
			await process_frame
	for pair: String in _options["meals"].split(","):
		var cut := pair.split(":")
		await _meal(cut[0], int(cut[1]))
	if not _errors.found.is_empty():
		_bad.append("%d engine errors, first: %s" % [_errors.found.size(), _errors.found[0]])
	print("MOUTHFUL: %s" % ("PASS" if _bad.is_empty() else "FAIL " + ", ".join(_bad)))
	quit(0 if _bad.is_empty() else 1)


func _check(what: String, good: bool) -> void:
	if not good:
		_bad.append(what)


func _eater(title: String) -> Creature:
	if not SAMPLES.has(title):
		return (await _raise(int(title)))["body"]
	var body: Creature = _creature.new()
	body.grow(CreatureBody.sample(SAMPLES[title]), _looks.walker(SAMPLES[title]))
	while not body.is_grown():
		await process_frame
	root.add_child(body)
	body.setup(Vector2.ZERO, 0.0)
	return body


func _meal(title: String, number: int) -> void:
	var name := "%s on S%02d" % [title, number]
	var dead: Creature = (await _raise(number))["body"]
	dead.lie_dead(1, SEED)
	_check(name + ": no carcass", dead.is_settled())
	var eater := await _eater(title)
	var hip := eater.plan.hip_height
	# Il arrive du côté du ventre ou du dos, le plus dégagé : là où la peau monte le moins haut.
	var middle: Vector3 = dead.rig.shown[dead.plan.trunk[dead.plan.trunk.size() / 2]].origin
	var side := Vector3(0, 0, 1.0 if _options.get("from", "belly") == "belly" else -1.0)
	var at := _skin_from(dead, eater, middle, side)
	_check(name + ": no place", at.is_finite())
	if not at.is_finite():
		return
	# Le museau presque sur la peau, comme un joueur qui s'est approché.
	var start := at + side * (eater._length() * 0.6 + 0.2 * hip)
	eater.move_to(Vector2(start.x, start.z), atan2(-side.x, -side.z))
	for k in 30:
		eater.advance(FRAME)
	print("MOUTHFUL: %s, %.0f kg, hip %.2f m, mouth %.2f m up, slit %.0f mm, skin %.2f m up, crowned %s" % [
		name, eater.motor.mass, hip, eater.rig.mouth_at.y, eater._skin.mouth_shape().z * 1000, at.y, eater.is_crowned()
	])
	eater.fed.connect(func(step: StringName, _at: Vector3) -> void: _steps.append([step, _clock]))
	var meal := Mouthful.new()
	meal.setup(eater, EATER)
	var rule := Rule.new()
	rule.number = EATER
	var slit := eater._skin.mouth_shape().z
	rule.size = Vector2i(clampi(roundi(slit * 900), 20, 180), clampi(roundi(slit * 1000), 20, 200))
	await _mouthful(name, meal, rule, eater, dead, "")
	await _mouthful(name + ", refused once", meal, rule, eater, dead, "refused")
	await _mouthful(name + ", dropped mid-tug", meal, rule, eater, dead, "tug")
	await _mouthful(name + ", dropped full", meal, rule, eater, dead, "full")
	if rule.bites.size() > 1:
		var first: Vector3 = dead.carcass().place_shown(rule.bites[0])["point"]
		var second: Vector3 = dead.carcass().place_shown(rule.bites[1])["point"]
		var apart := first.distance_to(second) * 1000.0
		_check("%s: the next bite lands %.0f mm away" % [name, apart], apart > BESIDE * rule.size.x)
	_check(name + ": a bitten body lives again", not dead.move_to(Vector2(9, 9), 0.0) and dead.is_settled())
	eater.queue_free()
	dead.queue_free()
	await process_frame


## La peau qu'une gueule de ce côté trouve, à sa hauteur ; `INF` sans place.
func _skin_from(dead: Creature, eater: Creature, middle: Vector3, side: Vector3) -> Vector3:
	var space: PhysicsDirectSpaceState3D = root.get_world_3d().direct_space_state
	var tall: float = dead.lying_frame()["tall"]
	var high := clampf(eater.rig.mouth_at.y, 0.3 * tall, 0.75 * tall) if eater.is_crowned() else tall * 0.75
	var ahead := (-side - Vector3.UP * (0.1 if eater.is_crowned() else 0.9)).normalized()
	var from := Vector3(middle.x, high, middle.z) + side * tall
	var place := dead.carcass().place_under(from, ahead, ahead.cross(Vector3.RIGHT).abs(), space)
	return place.get("point", Vector3.INF)


## Une touche tenue jusqu'à une bouchée avalée, ou coupée : l'ordre des appels est celui d'un appelant.
func _mouthful(name: String, meal: Mouthful, rule: Rule, eater: Creature, dead: Creature, cut: String) -> void:
	var hip := eater.plan.hip_height
	_steps.clear()
	_clock = 0.0
	rule.refuses = cut == "refused"
	var began := -1.0
	var ended := -1.0
	var dropped := -1.0
	var early := false
	var worst := 0.0
	var lean := 0.0
	var feet := _feet(eater)
	var slid := PackedFloat32Array()
	slid.resize(feet.size())
	var crown := _crown(eater)
	var folded := 0.0
	var flick := 0.0
	var was := eater.rig.mouth_at
	var shown := {}
	while _clock < SOON + 12.0:
		_clock += FRAME
		if ended < 0.0 and dropped < 0.0:
			if rule.can_grip() and meal.wants_place():
				meal.seek(dead, rule, 11, 1)
			if meal.touches():
				meal.grip(rule)
		if cut == "tug" and dropped < 0.0 and began >= 0.0 and _clock > began + TUG * 1.7:
			dropped = _clock
			meal.drop()
			rule.let_go()
		elif cut == "full" and dropped < 0.0 and _seen(&"chew"):
			dropped = _clock
			meal.drop()
			meal.drop()
		eater.wish = eater.feed_step()
		eater.wish_speed = eater.motor.walk_speed * 0.6
		if rule.step(FRAME):
			dead.show_bites({"id": 11, "bites": rule.bites, "left_pm": 980})
		for row: Dictionary in rule.grips():
			early = early or not _seen(&"touch")
			if began < 0.0:
				began = _clock
				feet = _feet(eater)
			meal.pull(dead, row)
		for row: Dictionary in rule.ends():
			var gave: bool = row["gave"]
			if gave:
				ended = _clock
			meal.end(row)
		dead.advance(FRAME)
		eater.advance(FRAME)
		meal.show(FRAME)
		var mouth := eater.rig.mouth_at
		if began >= 0.0 and ended < 0.0 and dropped < 0.0 and _clock > began + 0.2:
			worst = maxf(worst, mouth.distance_to(eater._feeding.mouth_target))
		if dropped >= 0.0:
			flick = maxf(flick, mouth.distance_to(was) / FRAME)
		was = mouth
		lean = maxf(lean, eater._feed_lent.length() / hip)
		if began >= 0.0:
			var now := _feet(eater)
			for k in now.size():
				if now[k].y < feet[k].y + 0.01 * hip:
					slid[k] += Vector2(now[k].x - feet[k].x, now[k].z - feet[k].z).length()
			feet = now
		for k in crown.size():
			folded = maxf(folded, crown[k] - _crown(eater)[k])
		if _options.has("shots") and cut in _options.get("cuts", "").split("+"):
			await _look(name, eater, dead, shown, began, ended, dropped)
		if not eater.is_feeding() and (ended >= 0.0 or dropped >= 0.0) and _clock > maxf(ended, dropped) + 1.5:
			break
		if began < 0.0 and _clock > SOON:
			break
	var told := PackedStringArray()
	for step: Array in _steps:
		told.append("%s %.2f" % step)
	print("MOUTHFUL: %s | %s | off the skin %.0f mm, lean %.3f hip, feet slide %.0f mm, crown folds %.3f, flick %.1f m/s, lasts %.2f s" % [
		name, ", ".join(told), worst * 1000, lean, _most(slid) * 1000, folded / hip, flick, _clock
	])
	_check("%s: never bites" % name, began >= 0.0)
	_check("%s: the grip starts before the teeth touch" % name, not early)
	_check("%s: teeth %.3f m off the skin" % [name, worst], worst < GLUED)
	_check("%s: leans %.3f hips" % [name, lean], lean <= LEANS)
	_check("%s: a planted foot slides %.3f m" % [name, _most(slid)], _most(slid) < SLIDES)
	_check("%s: the crown folds into the body" % name, folded < FOLDED * hip or not eater.is_crowned())
	_check("%s: still eating" % name, not eater.is_feeding())
	_check("%s: the body still pulled" % name, not dead.carcass().is_tugged())
	_check("%s: a morsel stays in the jaws" % name, meal._morsel == null)
	if cut == "" or cut == "refused":
		_check("%s: nothing swallowed" % name, _seen(&"chew") and _seen(&"swallow"))
	else:
		_check("%s: head flicks at %.1f m/s" % [name, flick], flick < FLICK)
		_check("%s: swallows what it dropped" % name, not _seen(&"swallow"))


func _seen(what: StringName) -> bool:
	return _steps.any(func(step: Array) -> bool: return step[0] == what)


func _most(all: PackedFloat32Array) -> float:
	var most := 0.0
	for one in all:
		most = maxf(most, one)
	return most


func _feet(eater: Creature) -> PackedVector3Array:
	var out := PackedVector3Array()
	for leg: RefCounted in eater.plan.legs:
		out.append(eater.rig.shown[leg.paw].origin)
	return out


## Du bout de chaque organe de la couronne au tronc.
func _crown(eater: Creature) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var heart := eater.rig.shown[eater.plan.trunk[eater.plan.trunk.size() / 2]].origin
	for i: int in eater.plan.carried:
		var bone: RefCounted = eater.plan.bones[i]
		if bone.petal:
			var tip: Vector3 = eater.rig.shown[i] * (bone.rest.affine_inverse() * bone.tail)
			out.append(tip.distance_to(heart))
	return out


# --- Images ---


func _look(name: String, eater: Creature, _dead: Creature, shown: Dictionary, began: float, ended: float, dropped: float) -> void:
	var wanted := {}
	if began >= 0.0:
		wanted["1-pinch"] = began + 0.15
		wanted["2-stretch"] = began + TUG * 2.93
	if ended >= 0.0:
		wanted["3-break"] = ended + 0.05
		wanted["4-rise"] = ended + 0.35
		for step: Array in _steps:
			if step[0] == &"chew" and not wanted.has("5-chew"):
				wanted["5-chew"] = step[1] - 0.15
				wanted["6-chew"] = step[1] + 0.2
			if step[0] == &"swallow":
				wanted["7-swallow"] = step[1] + 0.1
				wanted["8-gone"] = step[1] + 0.6
	if dropped >= 0.0:
		wanted["d1"] = dropped + 0.03
		wanted["d2"] = dropped + 0.25
		wanted["d3"] = dropped + 1.2
	var near := eater.plan.bones[eater.plan.head].length() * 1.0 + eater._skin.mouth_shape().z
	var way := Vector3(0.85, 0.30, 0.35).normalized()
	_camera.fov = 32.0
	_camera.position = eater.rig.mouth_at + way * maxf(near * 4.2, 0.9) * float(_options.get("far", "1"))
	_camera.look_at(eater.rig.mouth_at)
	for k: String in wanted:
		if shown.has(k) or _clock < wanted[k]:
			continue
		shown[k] = true
		# L'image se pose sur place : FSR 2 a besoin de quelques trames.
		for n in 24:
			await process_frame
		await _grab("%s-%s" % [name.replace(" ", "-").replace(",", ""), k])
	await process_frame
