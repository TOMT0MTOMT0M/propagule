extends SceneTree
## Le vrai bout du museau (spec 047, règles 13 et 14), lu par le contact et par la nage :
##   godot --headless --path godot --script res://locomotion/muzzle_proof.gd
## Chaque corps est lu deux fois : tel quel, puis le museau ramené au bout de l'os (le calcul d'avant).
## Un corps dont la chair finit avec l'os rend les mêmes nombres, au bit près ; un long museau avance le contact,
## et son nez sort mieux de l'eau. Rend « MUZZLE: PASS » ou « MUZZLE: FAIL ».

const Plan := preload("body_plan.gd")
const Buoyancy := preload("buoyancy.gd")
const Bodies := preload("res://world/open_bodies.gd")
## Corps de départ et d'essai, sans crâne (`CreatureBody.sample`).
const PLAYERS := 7
const HERO := 4
const BREEDS: Array[String] = ["courser", "hound", "badger", "ratite", "tatou", "rooter"]
const EACH := 6
const TRAITS := {"size": 20, "speed": 34, "defence": 30, "tempo": 12, "flesh": 8, "light": 55}
const CLIMATE := {"habitat": 3, "fat": 1, "fur": 1, "limbs": 1}
## Le nez peut tremper d'autant (m) : la règle le pose au ras, à l'arrondi près.
const LEAST := 0.001

var _faults := 0


func _init() -> void:
	for which in PLAYERS:
		var plan := _plan_of(CreatureBody.sample(which))
		_check(plan != null and plan.muzzle == _end(plan), "sample %d ends with its bone" % which)
		if plan != null:
			_read(plan, "sample %d" % which)
	var hero := CreatureBody.sample(HERO)
	var long := 0
	var short := 0
	for breed in BREEDS:
		for k in EACH:
			var entry := FaunaSim.species_of(breed, k * 7 + 1, TRAITS, CLIMATE, 0, hero)
			if entry.is_empty():
				continue
			var plan := _plan_of(entry["recipe"])
			if plan == null:
				continue
			if plan.muzzle == _end(plan):
				short += 1
			elif breed != "rooter":
				long += 1
			_read(plan, "%s %d" % [breed, entry["seed"]])
	print("MUZZLE: %d long muzzles, %d that end with their bone" % [long, short])
	_check(long >= 5 and short >= 5, "both kinds are seen")
	print("MUZZLE: %s" % ("PASS" if _faults == 0 else "FAIL (%d)" % _faults))
	quit(0 if _faults == 0 else 1)


func _plan_of(recipe: PackedByteArray) -> Plan:
	var body := CreatureBody.new()
	return Plan.read(body) if body.load(recipe) else null


func _end(plan: Plan) -> Vector3:
	return plan.bones[plan.head].tail


func _read(plan: Plan, title: String) -> void:
	var nose := plan.muzzle
	var end := _end(plan)
	var front := Bodies.head_front(plan, INF)
	var float_at := Buoyancy.of(plan, null)
	plan.muzzle = end
	var front_was := Bodies.head_front(plan, INF)
	var float_was := Buoyancy.of(plan, null)
	plan.muzzle = nose
	if nose == end:
		_check(front == front_was and float_at == float_was, title + ": nothing moved")
		return
	if nose.z <= end.z:
		# Une trompe courte finit avant son os.
		_check(front <= front_was, title + ": a short nose does not reach further")
		return
	_check(front > front_was, title + ": the contact starts at the muzzle")
	# Le même nez, dans les deux flottaisons.
	var dry := _nose_out(plan, float_at)
	var dry_was := _nose_out(plan, float_was)
	print(
		(
			"MUZZLE: %s: front %.3f, was %.3f; nose out of the water %.3f, was %.3f"
			% [title, front, front_was, dry, dry_was]
		)
	)
	_check(dry >= minf(dry_was, 0.0) - LEAST, title + ": the nose is no deeper than before")
	var soaked := Buoyancy.LEAST_SUNK
	_check(dry >= -LEAST or _share_sunk(plan, float_at) <= soaked + LEAST, title + ": the nose is out")


## De combien l'axe du nez dépasse de l'eau (m), moins ce que la règle lui laisse tremper.
func _nose_out(plan: Plan, float_at: Vector3) -> float:
	var stand := 0.0
	for girdle in plan.girdles:
		stand += girdle.stand / plan.girdles.size()
	var dip := Buoyancy.SKULL_DIP * plan.bones[plan.head].radius_head
	return Buoyancy._face(plan, float_at.y, float_at.z) + dip - (float_at.x - stand)


## La part de l'épaisseur du tronc sous l'eau.
func _share_sunk(plan: Plan, float_at: Vector3) -> float:
	var tilt := Basis(Vector3.RIGHT, -float_at.y)
	var back := -INF
	var belly := INF
	var stand := 0.0
	for girdle in plan.girdles:
		stand += girdle.stand / plan.girdles.size()
	for i in plan.trunk:
		var bone := plan.bones[i]
		for end in 2:
			var at := (tilt * ((bone.tail if end else bone.head) - plan.center)).y
			var girth := Buoyancy._girth(plan, null, i, end)
			back = maxf(back, at + girth)
			belly = minf(belly, at - girth)
	return (float_at.x - stand - belly) / (back - belly)


func _check(good: bool, what: String) -> void:
	if not good:
		_faults += 1
		print("MUZZLE: WRONG: " + what)
