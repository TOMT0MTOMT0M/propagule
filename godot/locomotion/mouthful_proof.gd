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
const Feeding := preload("feeding.gd")

const EATER := 7
const TUG := 0.9
const SAMPLES := {"fan": 3, "slab": 4, "stilts": 5, "string": 6}
## La peau pincée et les dents, au pire, une fois la prise assise (m) ; l'élan du corps, en hanches ; ce que glisse
## un pied posé pendant toute la prise (m) ; la bouche d'une image à l'autre, quand on lâche (m/s).
const GLUED := 0.03
const LEANS := 0.1405
const SLIDES := 0.02
const FLICK := 4.0
## Un organe de la couronne ne se rapproche pas du tronc de plus que tant (hanches), par rapport à la place où la tête
## le porterait d'un bloc ; et cette tête ne se tourne pas plus que tant (radians), à peine plus qu'au repos (0,55).
const FOLDED := 0.12
const TURNED := 0.75
## Ratés avant la première prise, au plus.
const MISSED := 1
## La peau vient avec les dents : d'au moins tant de largeurs d'empreinte, au plus fort.
const DRAWN := 0.15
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
	eater.fed.connect(func(step: StringName, where: Vector3) -> void:
		_steps.append([step, _clock])
		if step == &"miss":
			_tell_miss(eater, where)
	)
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
	# Un corps que personne n'a entamé a le droit de resservir.
	if not rule.bites.is_empty():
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
	# La touche avait été relâchée depuis l'essai d'avant.
	meal.drop()
	rule.refuses = cut == "refused"
	var began := -1.0
	var ended := -1.0
	var dropped := -1.0
	var early := false
	var worst := 0.0
	var drawn := 0.0
	var hangs := 0.0
	var strays := 0.0
	var held_off := 0.0
	var lean := 0.0
	var feet := _feet(eater)
	var planted := _planted(eater)
	var steps := 0
	var slid := PackedFloat32Array()
	slid.resize(feet.size())
	var folded := 0.0
	var turned := 0.0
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
		elif cut == "full" and dropped < 0.0 and ended >= 0.0 and eater._feeding.state == Feeding.State.CHEW:
			# Pendant qu'il mâche : le signal `chew` vient à la fin, parfois avec la gorgée.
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
				planted = _planted(eater)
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
			# Et la peau telle qu'elle est montrée : `wounds.tug` ne la laisse pas venir plus loin.
			var skeleton := dead._skeleton.global_transform
			var told_by := dead.carcass().strain(EATER, skeleton)
			if not told_by.is_empty():
				var on: Vector3 = told_by["on"]
				var far := (skeleton.affine_inverse() * mouth).distance_to(on)
				drawn = maxf(drawn, far)
				worst = maxf(worst, far - (rule.size.x + rule.size.y) * 0.00025)
		if meal._morsel != null and meal._morsel.visible:
			hangs = maxf(hangs, meal._morsel.hangs())
		if dropped >= 0.0:
			flick = maxf(flick, mouth.distance_to(was) / FRAME)
		was = mouth
		lean = maxf(lean, eater._feed_lent.length() / hip)
		if began >= 0.0:
			# Un pied qui se lève et se repose fait un pas ; seul un pied resté posé glisse.
			var now := _feet(eater)
			var down := _planted(eater)
			for k in now.size():
				if down[k] == 1 and planted[k] == 1:
					slid[k] += Vector2(now[k].x - feet[k].x, now[k].z - feet[k].z).length()
				elif planted[k] == 1:
					steps += 1
			feet = now
			planted = down
		if eater.is_crowned():
			strays = maxf(strays, _stray(eater))
			if began >= 0.0 and ended < 0.0 and dropped < 0.0:
				held_off = maxf(held_off, _stray(eater))
			folded = maxf(folded, _folds(eater))
			turned = maxf(turned, _head_turn(eater))
		if _options.has("shots") and cut in _options.get("cuts", "").split("+"):
			await _look(name, eater, dead, shown, began, ended, dropped)
		if not eater.is_feeding() and (ended >= 0.0 or dropped >= 0.0) and _clock > maxf(ended, dropped) + 1.5:
			break
		if began < 0.0 and _clock > SOON:
			break
	var told := PackedStringArray()
	for step: Array in _steps:
		told.append("%s %.2f" % step)
	print("MOUTHFUL: %s | %s | off the skin %.0f mm, skin drawn %.0f mm, strip %.0f mm, lean %.3f hip, feet slide %.0f mm, %d steps, crown folds %.3f, head turns %.2f, neck strays %.0f mm (%.0f while it holds), flick %.1f m/s, lasts %.2f s" % [
		name, ", ".join(told), worst * 1000, drawn * 1000, hangs * 1000, lean, _most(slid) * 1000, steps, folded / hip, turned, strays * 1000, held_off * 1000, flick, _clock
	])
	_check("%s: never bites" % name, began >= 0.0)
	_check("%s: the grip starts before the teeth touch" % name, not early)
	_check("%s: teeth %.3f m off the skin" % [name, worst], worst < GLUED)
	_check("%s: the skin comes %.3f m" % [name, drawn], drawn * 1000.0 > DRAWN * rule.size.x)
	if ended >= 0.0:
		_check("%s: a strip of %.3f m hangs" % [name, hangs], hangs * 1000.0 > 0.5 * rule.size.x)
	_check("%s: leans %.3f hips" % [name, lean], lean <= LEANS)
	_check("%s: a planted foot slides %.3f m" % [name, _most(slid)], _most(slid) < SLIDES)
	_check("%s: the crown folds into the body" % name, folded < FOLDED * hip or not eater.is_crowned())
	_check("%s: the head turns %.2f rad" % [name, turned], turned <= TURNED)
	var missed := _steps.filter(func(step: Array) -> bool: return step[0] == &"miss").size()
	_check("%s: misses %d times" % [name, missed], missed <= MISSED)
	_check("%s: still eating" % name, not eater.is_feeding())
	_check("%s: the body still pulled" % name, not dead.carcass().is_tugged())
	_check("%s: a morsel stays in the jaws" % name, meal._morsel == null)
	if cut == "" or cut == "refused":
		_check("%s: nothing swallowed" % name, _seen(&"chew") and _seen(&"swallow"))
	else:
		_check("%s: head flicks at %.1f m/s" % [name, flick], flick < FLICK)
		_check("%s: swallows what it dropped" % name, not _seen(&"swallow"))


## Un raté : ce qui l'a fait renoncer. `place` : le corps n'a pas gagné sa place ; `contact` : la bouche n'arrive pas.
func _tell_miss(eater: Creature, where: Vector3) -> void:
	var hip := eater.plan.hip_height
	var off := where - eater.rig.mouth_at
	var shift := eater._feed_shift(where)
	print("MOUTHFUL: miss at %.2f | gave up on %s, %.0f mm short | teeth %.0f mm off the skin (%.0f mm up) | body still %.0f mm from its place, lent %.3f hip, flow %.2f m/s, head turns %.2f, neck strays %.0f mm, turning %s, led %s" % [
		_clock, eater._feeding.lost_at, eater._feeding.lost_by * 1000, off.length() * 1000, off.y * 1000, shift.length() * 1000,
		eater._feed_lent.length() / hip, eater._feed_flow.length(), _head_turn(eater), _stray(eater) * 1000, eater._feed_turning, eater._feed_left != Vector2.ZERO
	])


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


func _planted(eater: Creature) -> PackedByteArray:
	var out := PackedByteArray()
	for foot: RefCounted in eater.rig.feet:
		out.append(1 if foot.planted else 0)
	return out


## De combien un organe de la couronne est plus près du tronc que si la tête le portait d'un bloc, au pire (m).
func _folds(eater: Creature) -> float:
	var most := 0.0
	var skull := eater.plan.head
	var carry: Transform3D = eater.rig.shown[skull] * eater.plan.bones[skull].rest.affine_inverse()
	var heart := eater.rig.shown[eater.plan.trunk[eater.plan.trunk.size() / 2]].origin
	for i: int in eater.plan.carried:
		var bone := eater.plan.bones[i]
		if bone.petal and bone.parent == skull:
			var tip: Vector3 = eater.rig.shown[i] * (bone.rest.affine_inverse() * bone.tail)
			most = maxf(most, (carry * bone.tail).distance_to(heart) - tip.distance_to(heart))
	return most


## De combien l'articulation de la tête est à côté de sa place, corps d'aplomb, sans l'élan prêté (m, à plat).
func _stray(eater: Creature) -> float:
	var plan := eater.plan
	var neck := eater.rig.shown[plan.head].origin
	var straight := eater.motor.position + eater.motor.forward() * (plan.bones[plan.head].head.z - plan.center.z)
	return (Vector2(neck.x, neck.z) - eater._feed_lent - straight).length()


## De combien la tête est tournée depuis l'avant du corps (radians).
func _head_turn(eater: Creature) -> float:
	var skull := eater.plan.head
	var turn: Basis = eater.rig.shown[skull].basis * eater.plan.bones[skull].rest.basis.inverse()
	var way := eater.motor.forward()
	return (turn * Vector3(0.0, 0.0, 1.0)).angle_to(Vector3(way.x, 0.0, way.y))


# --- Images ---


func _look(name: String, eater: Creature, _dead: Creature, shown: Dictionary, began: float, ended: float, dropped: float) -> void:
	var wanted := {}
	if began >= 0.0:
		wanted["1-pinch"] = began + 0.15
		wanted["2-stretch"] = began + TUG * 2.93
	if ended >= 0.0:
		wanted["3-break"] = ended + 0.05
		wanted["4-rise"] = ended + 0.35
		if eater.jaws_chew() and not shown.has("chew_at"):
			shown["chew_at"] = _clock
		if shown.has("chew_at"):
			# Avant le signal `chew`, qui ne vient qu'au bout de la mastication.
			var from: float = shown["chew_at"]
			wanted["5-chew"] = from + 0.05
			wanted["6-chew"] = from + 0.45
		for step: Array in _steps:
			if step[0] == &"swallow":
				wanted["7-swallow"] = step[1] + 0.1
				wanted["8-gone"] = step[1] + 0.6
	if dropped >= 0.0:
		wanted["d1"] = dropped + 0.03
		wanted["d2"] = dropped + 0.25
		wanted["d3"] = dropped + 1.2
	var near := eater.plan.bones[eater.plan.head].length() * 1.0 + eater._skin.mouth_shape().z
	var flat := eater.motor.forward()
	var ahead := Vector3(flat.x, 0.0, flat.y)
	var right := ahead.cross(Vector3.UP)
	# De profil, puis de face et d'en haut, par-dessus la carcasse : ce qui pend est souvent caché d'un côté.
	var views := {"side": right + Vector3.UP * 0.18, "front": ahead * 0.75 + Vector3.UP * 0.6 + right * 0.45}
	_camera.fov = 32.0
	for k: String in wanted:
		if shown.has(k) or _clock < wanted[k]:
			continue
		shown[k] = true
		for view: String in views:
			var way: Vector3 = views[view]
			var at := eater.rig.mouth_at + Vector3.DOWN * near * 0.15
			_camera.position = at + way.normalized() * maxf(near * 3.0, 0.7) * float(_options.get("far", "1"))
			_camera.look_at(at)
			# L'image se pose sur place : FSR 2 a besoin de quelques trames.
			for n in 24:
				await process_frame
			await _grab("%s-%s-%s" % [name.replace(" ", "-").replace(",", ""), k, view])
	await process_frame
