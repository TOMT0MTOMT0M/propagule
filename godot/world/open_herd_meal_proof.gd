extends "res://world/open_herd_death_stage.gd"
## Preuve du repas d'une bête sur une carcasse, à l'écran (spec 054, D2), sans affichage.
##
##   godot --headless --path godot --script res://world/open_herd_meal_proof.gd -- --unseen=all
##
## Vrais : le relief, `open_herds.gd`, `herd_table.gd`, `herd_meal.gd`, deux corps de la faune et
## leur geste. D'essai : la mort, l'ordre de se mettre à table, et ce que dit la règle (`meal`,
## `serve`, `grips`, et la fin d'une prise), qu'un relais rend à la place du pont.
## Rend `HERD MEAL: PASS` ou `HERD MEAL: FAIL …`. `--only=0,2` : ces morts-là de `BEASTS` (1 sans
## lui), chacune avec sa mangeuse (`AGAINST`).

## Douze secondes sans place, et la règle renonce (`hunt/grip.rs`, `GIVE_UP`).
const PATIENCE_AT_TABLE := 12.0
## Dérangée, sa gueule est relevée en moins de tant (s), et ne saute pas de plus que cette part de
## sa hauteur de hanche en une image.
const RAISED := 1.5
const JUMP := 0.25
## Une prise d'essai : tant d'à-coups, de tant de secondes, comme la règle (`hunt/grip.rs`, `TUG`).
const TUGS := 3
## Arrêtée à tant de la place que veut son geste (m), comme par une voisine ou par la morte.
const SHORT := 0.03
const TUG := 0.9


## Le relais qui sait aussi tenir une table.
class Table:
	extends Relay
	var plate := {}
	## Chaque réponse reçue : bête, dents au contact, place.
	var answers: Array[Array] = []
	## La prise en cours, une ligne de `grips` ; vide sans elle.
	var row := {}

	func _init(sim: RefCounted) -> void:
		super(sim)

	func meal(_id: int) -> Dictionary:
		return plate.duplicate()

	func serve(id: int, touched: bool, place: Dictionary) -> int:
		answers.append([id, touched, place])
		plate["asks"] = false
		plate["grips"] = touched
		if touched and not place.is_empty():
			row = place.duplicate()
			row.merge({"eater": id, "grip_no": answers.size(), "id": plate["id"]})
			row.merge({"day": plate["day"], "tug": 0, "tugs": TUGS, "pull_pm": 0})
		return answers.size()

	func grips() -> Array[Dictionary]:
		var rows: Array[Dictionary] = []
		if not row.is_empty():
			rows.append(row)
		return rows

	## Où en est la prise, `since` secondes après son début.
	func pull(since: float) -> void:
		row["tug"] = mini(int(since / TUG), TUGS - 1)
		row["pull_pm"] = roundi(1000.0 * sin(PI * clampf(fposmod(since, TUG) / TUG, 0.0, 1.0)))

	## La prise finit, cédée ou non : sa ligne de `ends`.
	func finish(gave: bool) -> Dictionary:
		var last := row.duplicate()
		last.merge({"gave": gave, "refused": false, "torn_mm": 0, "rank": -1})
		row = {}
		plate["grips"] = false
		return last


var _dining: Table


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	await _build()
	await _open()
	_land.trail = Tracks.new()
	_sweep()
	_only = PackedStringArray(["1"])
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--only="):
			_only = argument.trim_prefix("--only=").split(",")
	for k in BEASTS.size():
		if str(k) in _only:
			await _dine(k)
	print("HERD MEAL: %s" % ("PASS" if _bad.is_empty() else "FAIL " + ", ".join(_bad)))
	quit()


func _dine(k: int) -> void:
	_kept.clear()
	_target = Vector2.INF
	_populate(BEASTS[k][0])
	_dining = Table.new(_relay.real)
	_relay = _dining
	_herds._sim = _dining
	var killed := await _bring_one(_pick(BEASTS[k][1]), GENTLE, 5.0)
	if killed == null:
		return
	var dead := killed.body
	var dead_id: int = killed.told["id"]
	var rest := _kill(killed, 1, 3)
	_turn()
	if not is_instance_valid(dead):
		_check("meal: the carcass falls in sight", false)
		return
	await _until_settled(dead)
	var eater := await _join(_pick(AGAINST[k]), rest)
	if eater == null or not is_instance_valid(dead):
		_check("meal: both there: %s" % _absent, false)
		return
	_spot = rest
	var id: int = eater.told["id"]
	_kept.append(id)
	var title := "meal, %.1f kg on %.1f kg" % [eater.body.motor.mass, dead.motor.mass]
	await _sit(eater, dead, MOUTHFUL)
	_dining.plate = {"id": dead_id, "day": 3, "asks": true, "grips": false}
	await _bites(eater, dead, title)
	await _tugs(eater, title)
	# Avalé : elle redemande, et recommence.
	await _pause(4.0)
	_check("%s: does not eat unasked" % title, _dining.answers.size() == 1)
	_dining.plate["asks"] = true
	_dining.plate["grips"] = false
	await _bites(eater, dead, title + ", again")
	await _disturb(eater, dead, title)
	await _stopped(eater, dead, title)
	await _far_off(eater, dead, title)
	await _unseen(eater, killed, title)
	_orders.erase(id)
	_kept.clear()


## La pose de flanc, tournée vers elle, son museau à `gap` mètres de son bord.
func _sit(eater: OpenHerds.Beast, dead: Creature, gap: float) -> void:
	var way := dead.motor.forward().orthogonal()
	var away: float = dead.lying_frame()["girth"] + eater.frame.front + gap
	var heading := atan2(-way.x, -way.y)
	_orders[eater.told["id"]] = {
		"posture": OpenHerds.HerdTable.FEED, "pace": 0.0, "strikes": false, "heading": heading
	}
	await _put(_hero, dead.motor.position - way * (away + 12.0), way)
	eater.body.move_to(dead.motor.position + way * away, heading)
	eater.stance.fit(eater.body)


func _pause(seconds: float) -> void:
	for i in int(seconds / FRAME):
		_turn()
		if i % 10 == 0:
			await process_frame


## Attend une réponse de plus ; rend le temps que cela prend, `INF` sans elle.
func _await_answer(most: float) -> float:
	var had := _dining.answers.size()
	var took := 0.0
	while took < most:
		_turn()
		took += FRAME
		if _dining.answers.size() > had:
			return took
		if roundi(took / FRAME) % 10 == 0:
			await process_frame
	return INF


func _bites(eater: OpenHerds.Beast, dead: Creature, title: String) -> void:
	var took: float = await _await_answer(PATIENCE_AT_TABLE)
	_check("%s: her mouth answers in %.1f s" % [title, took], took < PATIENCE_AT_TABLE)
	if not is_finite(took):
		return
	var id: int = eater.told["id"]
	var said: Array = _dining.answers[-1]
	var place: Dictionary = said[2]
	var told: bool = said[0] == id and said[1] and place.has("bone")
	_check("%s: her teeth touch, and she says where: %s" % [title, place], told)
	var mouth := eater.body.rig.mouth_at
	var gap := _from_trunk(Vector2(mouth.x, mouth.z), dead)
	_check("%s: her mouth %.1f cm from the trunk shown" % [title, gap * 100.0], gap < MOUTHFUL)


## La règle tient : la gueule reste à la peau jusqu'au bout, puis part avec le morceau.
func _tugs(eater: OpenHerds.Beast, title: String) -> void:
	var body := eater.body
	var lost := 0
	var far := 0.0
	var frames := int(TUGS * TUG / FRAME)
	for i in frames:
		_dining.pull(i * FRAME)
		_turn()
		lost += int(not body.jaws_on_skin())
		far = maxf(far, body.rig.mouth_gap)
		if i % 10 == 0:
			await process_frame
	_check("%s: held, off the skin %d frames of %d" % [title, lost, frames], lost == 0)
	print("  held, her mouth at most %.1f cm from the skin it pinches" % [far * 100.0])
	_herds._table.end(_dining.finish(true))
	_turn()
	_check("%s: it gives, she has it in her mouth" % title, body.jaws_full())


## Dérangée en pleine prise : elle lâche à l'image même, et sa tête remonte sans saut.
func _disturb(eater: OpenHerds.Beast, _dead: Creature, title: String) -> void:
	var body := eater.body
	for i in int(0.5 * TUG / FRAME):
		_dining.pull(i * FRAME)
		_turn()
	_check("%s: about to be disturbed, she holds" % title, body.jaws_on_skin())
	var had := _dining.answers.size()
	var plate := _dining.plate
	_dining.plate = {}
	_orders[eater.told["id"]]["posture"] = WALK
	var hip: float = body.plan.hip_height
	var before := body.rig.mouth_at
	var jump := 0.0
	for i in int(RAISED / FRAME):
		_turn()
		jump = maxf(jump, body.rig.mouth_at.distance_to(before))
		before = body.rig.mouth_at
	_check("%s: disturbed, %.3f m in a frame" % [title, jump], jump < JUMP * hip)
	_check("%s: disturbed, her head is up" % title, body.rig.mouth_weight <= 0.0)
	_check("%s: disturbed, nothing more answered" % title, _dining.answers.size() == had)
	_orders[eater.told["id"]]["posture"] = OpenHerds.HerdTable.FEED
	_dining.plate = plate
	_dining.finish(false)


## Un corps l'arrête à `SHORT` de sa place : elle mange d'où elle est, ou à côté, sans raté. Sans
## `HerdMeal._get_by`, elle y piétine jusqu'à renoncer (`miss`).
func _stopped(eater: OpenHerds.Beast, dead: Creature, title: String) -> void:
	await _pause(3.0)
	await _sit(eater, dead, MOUTHFUL + 0.1)
	var body := eater.body
	var missed: Array[StringName] = []
	var hear := func(step: StringName, _at: Vector3) -> void:
		if step == &"miss":
			missed.append(step)
	body.fed.connect(hear)
	_dining.plate["asks"] = true
	_dining.plate["grips"] = false
	var had := _dining.answers.size()
	var held := 0
	for i in int(PATIENCE_AT_TABLE / FRAME):
		_turn()
		if _dining.answers.size() > had:
			break
		# Ce que fait la règle des corps : ce qui dépasse le contact est rendu.
		var off := body.motor.position - body._feed_place
		if body._feeding != null and body._feeding.placing() and off.length() < SHORT:
			var way := off.normalized() if off.length() > 0.001 else -body.motor.forward()
			body.motor.position = body._feed_place + way * SHORT
			body.body.shift_to(body.motor.position)
			held += 1
		if i % 10 == 0:
			await process_frame
	body.fed.disconnect(hear)
	print("  stopped short of her place for %d frames" % held)
	_check("%s: a body did stop her" % title, held > 0)
	var ate: bool = _dining.answers.size() > had and _dining.answers[-1][1]
	_check("%s: stopped, she bites all the same" % title, ate)
	_check("%s: stopped, she never misses, %d times" % [title, missed.size()], missed.is_empty())
	_dining.finish(false)


## Trop loin : elle ne mord pas dans le vide, et le dit une fois.
func _far_off(eater: OpenHerds.Beast, dead: Creature, title: String) -> void:
	await _sit(eater, dead, eater.body._length() * 2.0 + 2.0)
	_dining.plate["asks"] = true
	_dining.plate["grips"] = false
	var had := _dining.answers.size()
	await _pause(PATIENCE_AT_TABLE)
	var more := _dining.answers.slice(had)
	_check(
		"%s: too far, missed once: %s" % [title, more],
		more.size() == 1 and more[0] == [eater.told["id"], false, {}]
	)


## Une carcasse qui ne se voit pas : la règle choisit la place, sans geste.
func _unseen(eater: OpenHerds.Beast, killed: OpenHerds.Beast, title: String) -> void:
	await _pause(3.0)
	killed.shapeless = true
	_turn()
	_dining.plate["asks"] = true
	_dining.plate["grips"] = false
	var took: float = await _await_answer(1.0)
	_check("%s: unseen, answered in %.2f s" % [title, took], took < 0.1)
	_check("%s: unseen, any place" % title, _dining.answers[-1] == [eater.told["id"], true, {}])
	killed.shapeless = false
