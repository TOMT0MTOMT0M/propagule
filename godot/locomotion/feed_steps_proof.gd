extends "carcass_bites_bench.gd"
## Preuve des petits pas du repas (`Creature._feed_walk`) : un corps à une vingtaine de centimètres de sa place y va
## seul, sans raté, et ne la dépasse jamais, quelle que soit la cadence des images.
##
##   godot --headless --path godot --script res://locomotion/feed_steps_proof.gd
##
## Personne d'autre n'est là : un corps arrêté par un autre se prouve dans `world/open_herd_meal_proof.gd`.
## Rend `FEED STEPS: PASS`.

const Creature := preload("creature.gd")

const SAMPLES := {"fan": 3, "slab": 4, "stilts": 5, "string": 6}
const RATES: Array[int] = [60, 20, 10]
## Départs, en centimètres de sa place ; ce qu'il peut la dépasser (m) ; secondes au plus.
const FROM := 16
const TO := 24
const BEYOND := 0.0001
const SOON := 6.0
## Hauteurs essayées pour la prise, en hanches.
const HIGH: Array[float] = [0.3, 0.5, 0.7, 0.9]
## Distances essayées devant la bouche, en hanches : un corps haut et court ne va pas si loin.
const AHEAD: Array[float] = [1.0, 0.6, 0.3]

var _missed := false


func _run() -> void:
	_ground()
	await physics_frame
	await physics_frame
	for title: String in SAMPLES:
		var number: int = SAMPLES[title]
		var body: Creature = _creature.new()
		body.grow(CreatureBody.sample(number), _looks.walker(number))
		while not body.is_grown():
			await process_frame
		root.add_child(body)
		body.setup(Vector2.ZERO, 0.0)
		body.fed.connect(_hear)
		for rate in RATES:
			await _arrivals(title, body, rate)
		body.queue_free()
	if not _errors.found.is_empty():
		_bad.append("%d engine errors, first: %s" % [_errors.found.size(), _errors.found[0]])
	print("FEED STEPS: %s" % ("PASS" if _bad.is_empty() else "FAIL " + ", ".join(_bad)))
	quit(0 if _bad.is_empty() else 1)


func _hear(step: StringName, _at: Vector3) -> void:
	if step == &"miss":
		_missed = true


func _arrivals(title: String, body: Creature, rate: int) -> void:
	var worst := 0.0
	var longest := 0.0
	for far in range(FROM, TO + 1):
		var told := _arrive(body, 1.0 / rate, far * 0.01)
		worst = maxf(worst, told.x)
		longest = maxf(longest, told.y)
		await process_frame
	print("FEED STEPS: %s, hip %.2f m, %d fps: %.2f mm beyond her place, %.2f s at most" % [
		title, body.plan.hip_height, rate, worst * 1000.0, longest
	])
	if not is_finite(longest):
		_bad.append("%s at %d fps never gets there" % [title, rate])
	elif worst > BEYOND:
		_bad.append("%s at %d fps goes %.2f mm too far" % [title, rate, worst * 1000.0])


## Ce qu'il dépasse sa place (m), et les secondes pour y être ; `INF` : il n'y arrive pas.
func _arrive(body: Creature, delta: float, far: float) -> Vector2:
	body.move_to(Vector2.ZERO, 0.0)
	_missed = false
	for k in 30:
		body.advance(FRAME)
	var at := _spot(body)
	if not at.is_finite():
		print("FEED STEPS: no flesh within reach of this body")
		return Vector2(0.0, INF)
	body.feed_flesh(at)
	var took := 0.0
	while not (body._feeding.placing() and body._feed_for == at):
		body.advance(delta)
		took += delta
		if took > SOON:
			return Vector2(0.0, INF)
	# Sa place est choisie : on l'en met à `far`, sans élan.
	var place := body._feed_place
	var way := body.motor.forward()
	body.motor.position = place - way * far
	body.body.shift_to(body.motor.position)
	body._feed_flow = Vector2.ZERO
	var beyond := 0.0
	took = 0.0
	while body._feeding.placing():
		body.advance(delta)
		took += delta
		beyond = maxf(beyond, (body.motor.position - place).dot(way))
		if took > SOON:
			return Vector2(beyond, INF)
	return Vector2(beyond, INF if _missed else took)


## Une prise devant lui, un peu hors d'atteinte, à une hauteur que sa bouche atteint ; `INF` : aucune.
func _spot(body: Creature) -> Vector3:
	var hip := body.plan.hip_height
	var mouth := body.rig.mouth_at
	for ahead in AHEAD:
		for high in HIGH:
			var at := Vector3(mouth.x, body.motor.floor_height + high * hip, mouth.z + ahead * hip)
			if is_finite(body.flesh_away(at)):
				return at
	return Vector3.INF
