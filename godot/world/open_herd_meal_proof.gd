extends "res://world/open_herd_death_stage.gd"
## Preuve du repas d'une bête sur une carcasse, à l'écran (spec 054, D2), sans affichage.
##
##   godot --headless --path godot --script res://world/open_herd_meal_proof.gd -- --unseen=all
##
## Vrais : le relief, `open_herds.gd`, `herd_table.gd`, `herd_meal.gd`, deux corps de la faune et
## leur geste. D'essai : la mort, l'ordre de se mettre à table, et les réponses de la règle (`meal`,
## `serve`), qu'un relais rend à la place du pont.
## Rend `HERD MEAL: PASS` ou `HERD MEAL: FAIL …`. `--only=0,2` : ces morts-là de `BEASTS` (1 sans
## lui), chacune avec sa mangeuse (`AGAINST`).

## Douze secondes sans place, et la règle renonce (`hunt/grip.rs`, `GIVE_UP`).
const PATIENCE_AT_TABLE := 12.0
## Dérangée, sa gueule est relevée en moins de tant (s), et ne saute pas de plus que cette part de
## sa hauteur de hanche en une image.
const RAISED := 1.5
const JUMP := 0.25


## Le relais qui sait aussi tenir une table.
class Table:
	extends Relay
	var plate := {}
	## Chaque réponse reçue : bête, dents au contact, place.
	var answers: Array[Array] = []

	func _init(sim: RefCounted) -> void:
		super(sim)

	func meal(_id: int) -> Dictionary:
		return plate.duplicate()

	func serve(id: int, touched: bool, place: Dictionary) -> int:
		answers.append([id, touched, place])
		plate["asks"] = false
		plate["grips"] = touched
		return answers.size()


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
	# Avalé : elle redemande, et recommence.
	await _pause(4.0)
	_check("%s: does not eat unasked" % title, _dining.answers.size() == 1)
	_dining.plate["asks"] = true
	_dining.plate["grips"] = false
	await _bites(eater, dead, title + ", again")
	await _disturb(eater, dead, title)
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
	_check("%s: her teeth touch" % title, _dining.answers[-1] == [id, true, {}])
	var mouth := eater.body.rig.mouth_at
	var gap := _from_trunk(Vector2(mouth.x, mouth.z), dead)
	_check("%s: her mouth %.1f cm from the trunk shown" % [title, gap * 100.0], gap < MOUTHFUL)


## Dérangée en pleine prise : elle lâche à l'image même, et sa tête remonte sans saut.
func _disturb(eater: OpenHerds.Beast, _dead: Creature, title: String) -> void:
	var body := eater.body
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
