extends "res://world/open_mark_proof.gd"
## La nuit loin du gîte (spec 050, règles 11 à 14), sans affichage et sans monde : une vie
## (`open_life.gd`) et son écran vrais. D'abord chaque phrase, sur une règle d'essai ; puis le vrai
## `WildSim`, à 5 400 m du gîte du soir à l'aube, enfin à 150 m, où rien ne doit avoir changé.
##
##   godot --headless --path godot --script res://world/night_out_proof.gd [-- --screen]
##
## `--screen` : tout sauf le vrai `WildSim`, pour un pont qui ne connaît pas la halte. Le verdict le
## dit. Rend `NIGHT OUT: PASS`. Ne dit rien de l'image : ni la pose, ni le cadrage ne s'y voient.

const TICK := 1.0 / 30.0
## Attente la plus longue de la carte du monde (ms).
const MAP_WAIT := 200000
const DUSK := 6
const NIGHT := 7
const DAWN := 10
const ROUSED := 26
## Distances au gîte (mm), et ce qu'un lieu sec dépasse de toute eau (mm).
const FAR_OFF := 5_400_000
const CLOSE_BY := 150_000
const DRY_BY := 1000
const HALT := "Te coucher ici"
const ASLEEP := "Tu dors. Relâche pour te lever"
const GET_UP := "Relâche pour te lever"
## Chaleur sous laquelle on se couche pour être réveillé par le froid.
const CHILLY := 0.2
## Recopiées de la spec, pas du code : c'est lui qu'on juge.
const AFTERNOON := "Ton gîte est trop loin pour ce soir. Mange et bois, tu dormiras dehors."
const FROZEN := "Le froid te gagne. Cherche un couvert."
const AFTERNOON_COLD := AFTERNOON + " Couche-toi dès que le soir tombe."
const LIE := " Couche-toi au sec : tiens %s."
const LIE_PLAIN := "Le soir tombe. Couche-toi au sec."
const RISK := " Tu risques d'y rester."
const GO_HOME := "Tu risques d'y rester cette nuit. Rentre à ton gîte."
const COLD := "Tu as froid. Couche-toi au sec, à couvert si tu peux."
const NIGHT_NEWS := "La nuit est là."
const BEAST := "Quelque chose approche. Éloigne-toi, tu te recoucheras plus loin."
const ALONE := "Tu risques d'y rester cette nuit."
const SHADED := "Tu as déjà froid : couche-toi sans attendre."
## Ce que chaque passage doit contrôler : une erreur de script n'en saute aucun en silence.
const SCREEN_CHECKS := 133
const ALL_CHECKS := 219
## Chaleur où la nuit tue déjà à découvert, et pas encore à couvert.
const CHILLED := 0.58
const DANGERS := {
	1: "Tu es trempée : sèche-toi d'abord.",
	2: "Tu as déjà froid : cherche un couvert.",
	3: "Il pleut : couche-toi sous un couvert.",
	4: "La nuit sera froide ici : cherche un couvert.",
	5: "Il est tard : couche-toi sans attendre.",
}
## La règle d'essai, le soir loin du gîte, la halte proposée.
const OUT := {
	"late": true,
	"home": 2,
	"hour": 1.2,
	"thirst": 0.9,
	"camping": false,
	"camping_offered": true,
	"target": 3,
	"outlook": 0,
	"outlook_why": 0,
	"cold_place": false,
}

var _count := 0
## Le corps refroidi de `_cold_wake`, à deux moments : sa vie écrite, et l'heure.
var _kept := {}
var _home_words := RegEx.create_from_string("(?i)\\b(rentre|rejoins|reviens)")


## La règle d'essai, avec des événements à dire et un jour.
class Evening:
	extends "res://world/open_mark_proof.gd".Tale

	var due: Array = []

	func events() -> Array:
		var said := due
		due = []
		return said

	func day() -> int:
		return 2


## Une bouche qui sait aussi mâcher : ici, on mange pour de vrai.
class Chewer:
	extends "res://world/open_drink_proof.gd".Mouth

	func chew(_kind: StringName, _mass := 20.0) -> void:
		pass


## Un couvert partout.
class Shade:
	extends Node3D

	func shelters(_at: Vector2, _reach: float) -> bool:
		return true


## Le monde d'essai avance à la main, et ne garde rien.
class Field:
	extends "res://world/open_mark_proof.gd".Moving

	func _process(_delta: float) -> void:
		pass

	func _write() -> bool:
		return true


func _run() -> void:
	await process_frame
	root.size = Vector2i(1920, 1080)
	for action in ["creature_act", "creature_crouch"]:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
	var world := _field(await _grown(4))
	await process_frame
	_old_bridge(world)
	_evening_words(world)
	_meal_words(world)
	_dangers(world)
	_deadly_near(world)
	_steady_prompt(world)
	_wakes(world)
	_dawns(world)
	_openings(world)
	_read_first(world)
	_lead(world)
	_fresh_body(world)
	_lies_unwarned(world)
	_news_after(world)
	_forgets(world)
	_covered(world)
	var screen := "--screen" in OS.get_cmdline_user_args()
	if not screen:
		await _rule(world)
	var due := SCREEN_CHECKS if screen else ALL_CHECKS
	print("NIGHT OUT: %d checks, %d due" % [_count, due])
	if _count != due:
		_bad.append("%d checks instead of %d" % [_count, due])
	var part := " (screen only, the rule was not tried)" if screen else ""
	print("NIGHT OUT: %s" % ("PASS" + part if _bad.is_empty() else "FAIL " + ", ".join(_bad)))
	quit(0 if _bad.is_empty() else 1)


func _field(body: Creature) -> Field:
	var world := Field.new()
	var life := Life.new()
	world.body = body
	world.life = life
	world.player = body
	world._life = life
	life.player = body
	life._world = world
	life._sim = Evening.new()
	life._site = {"at": Vector2i.ZERO, "mouth": 0.0}
	life.land = Life.Scene.new(world.land, world._lakes)
	life._den = OpenDen.new(world.land, OpenDen.Den.new())
	life._den._walled = true
	life._ambience = Chewer.new()
	life._table = OpenTable.new(life)
	life.now = CALM.duplicate()
	life._since_look = -INF
	life._water_sought = true
	root.add_child(world)
	world.add_child(life)
	life._show_layer()
	return world


# --- Jouer et lire ---


## Une image, dans l'ordre d'`open_world.gd`, le corps avançant pour de vrai ; ce qui s'affiche se
## note quand il change.
func _step(world: Field, seen: Dictionary) -> void:
	var life: Life = world.life
	life.drive(TICK)
	world.body.advance(TICK)
	life.follow(TICK)
	world._look()
	life._mark._process(TICK)
	life._evening._process(TICK)
	var said := _said(life)
	_note(seen, "words", said[0])
	_note(seen, "prompt", said[1])
	_note(seen, "mark", _mark_of(life._hud).get_slice(",", 0))


func _note(seen: Dictionary, key: String, value: String) -> void:
	var all: Array = seen.get_or_add(key, [])
	if all.is_empty() or all[-1] != value:
		all.append(value)


## Les phrases affichées, dans l'ordre, sans les silences.
func _lines(seen: Dictionary) -> Array:
	return seen["words"].filter(func(line: String) -> bool: return not line.is_empty())


func _live(world: Field, seconds: float, seen := {}) -> Dictionary:
	for i in roundi(seconds / TICK):
		_step(world, seen)
	return seen


## Le manche poussé, au pas ; il revient au milieu à la fin.
func _walk(world: Field, seconds: float, seen := {}) -> Dictionary:
	for i in roundi(seconds / TICK):
		world.body.wish = Vector2.RIGHT
		world.body.wish_speed = world.body.motor.walk_speed
		_step(world, seen)
	world.body.wish = Vector2.ZERO
	return seen


## Combien de temps cette phrase reste encore affichée (s), vingt au plus.
func _read(world: Field, words: String) -> float:
	var read := 0.0
	while _said(world.life)[0] == words and read < 20.0:
		_step(world, {})
		read += TICK
	return read


## Le temps qu'il faut pour la lire, à deux images près.
func _due(words: String) -> float:
	return maxf(Life.TOLD, words.length() * Life.PER_LETTER) - 3.0 * TICK


## Joue jusqu'à ce que ce soit vrai, tant de secondes au plus.
func _live_until(world: Field, done: Callable, most: float, seen: Dictionary) -> bool:
	for i in roundi(most / TICK):
		if done.call():
			return true
		_step(world, seen)
	return done.call()


## Un état d'essai neuf, sans rien de l'état d'avant à l'écran.
func _tell(world: Field, state: Dictionary) -> Evening:
	var life: Life = world.life
	var rule: Evening = life._sim
	rule.told = CALM.merged({"thirst": 0.9}, true)
	life.held = false
	_live(world, 0.1)
	life._queue.clear()
	life._told_until = -INF
	life._lead = &""
	rule.told = CALM.merged(state, true)
	return rule


func _event(kind: int, detail := 0) -> Dictionary:
	return {"type": kind, "detail": detail, "by": -1}


func _lie_words(life: Life, news: String) -> String:
	return news + LIE % life._key()


func _sends_home(words: Array) -> Array:
	return words.filter(func(line: String) -> bool: return _home_words.search(line) != null)


# --- Chaque phrase, sur une règle d'essai ---


## Un pont d'avant la halte : le soir d'avant, mot pour mot.
func _old_bridge(world: Field) -> void:
	var rule := _tell(world, {"hour": 0.7, "thirst": 0.9})
	_check("old bridge, 0.70: no mark", _live(world, 0.5)["mark"] == [""])
	rule.told["hour"] = 0.8
	_check("old bridge, 0.80: the den's mark", _live(world, 0.5)["mark"][-1] == "Gîte")
	rule.told["hour"] = 1.0
	rule.due = [_event(DUSK)]
	var said: String = _live(world, 3.0)["words"][-1]
	_check("old bridge, dusk: '%s'" % said, said == "Le soir tombe. Rentre à ton gîte.")
	rule.told.merge({"target": 3, "hour": 1.3}, true)
	_check("old bridge: « Dormir »", _live(world, 1.0)["prompt"][-1] == "Dormir")


func _evening_words(world: Field) -> void:
	var life: Life = world.life
	for cold: bool in [false, true]:
		var away := {"hour": 0.8, "target": 0, "camping_offered": false, "outlook": -1}
		var rule := _tell(world, OUT.merged(away, true).merged({"cold_place": cold}, true))
		var due := AFTERNOON_COLD if cold else AFTERNOON
		var seen := _live(world, 60.0)
		var times: int = seen["words"].count(due)
		_check("afternoon, cold %s: told once (%d)" % [cold, times], times == 1)
		_check("and nothing else %s" % [_lines(seen)], _lines(seen) == [due])
		_check("no mark %s" % [seen["mark"]], seen["mark"] == [""])
		rule.due = [_event(DUSK)]
		rule.told["hour"] = 1.0
		seen = _live(world, 3.0)
		var words := _lie_words(life, "Le soir tombe.")
		_check("dusk: '%s'" % seen["words"][-1], seen["words"][-1] == words)
		# En marche la halte ne se propose pas ; à l'arrêt, si : la phrase reste.
		rule.told.merge({"target": 3, "camping_offered": true, "outlook": 0}, true)
		seen = _live(world, 1.0)
		var both := [seen["words"][-1], seen["prompt"][-1]]
		_check("standing still, %s" % [both], both == [words, HALT])
		rule.told.merge({"target": 1, "camping_offered": false, "outlook": -1}, true)
		seen = _live(world, 0.2)
		_check("a meal first: the words leave", seen["words"][-1] == "")
		rule.told.merge({"target": 0, "hour": 2.0}, true)
		rule.due = [_event(NIGHT)]
		seen = _live(world, 3.0)
		words = _lie_words(life, "La nuit est là.")
		_check("night: '%s'" % seen["words"][-1], seen["words"][-1] == words)
		rule.told.merge({"camping": true, "resting": true, "target": 3}, true)
		_check("lying down: the words leave", _live(world, 0.2)["words"][-1] == "")
	_tell(world, OUT.merged({"home": 1, "hour": 0.8, "target": 0}, true))
	var near := _live(world, 1.0)
	_check("home at hand: the den's mark", near["mark"][-1] == "Gîte")
	_check("and no word of a far den %s" % [near["words"]], near["words"] == [""])


## Le crépuscule, puis la nuit, pendant un repas : la touche mange, aucune phrase ne dit qu'elle
## couche. Le repas fini, la phrase vaut toujours ; une phrase née sans repas s'efface devant un.
func _meal_words(world: Field) -> void:
	var life: Life = world.life
	var eating := {"hour": 0.95, "target": 1, "camping_offered": false, "outlook": -1}
	for turn: Array in [[DUSK, 1.0, "Le soir tombe."], [NIGHT, 2.0, "La nuit est là."]]:
		# La touche tenue, ou lâchée devant un repas dont on a besoin.
		for held: bool in [true, false]:
			var rule := _tell(world, OUT.merged(eating, true))
			life._evening.told_far = true
			life.held = held
			_live(world, 1.0)
			rule.told["hour"] = turn[1]
			rule.due = [_event(turn[0])]
			var seen := _live(world, 3.0)
			var said: String = seen["words"][-1]
			_check("a meal goes on: '%s'" % said, said == turn[2] + " Couche-toi au sec.")
			var keyed: Array = seen["words"].filter(
				func(line: String) -> bool: return life._key() in line
			)
			_check("two uses of one key are never told %s" % [keyed], keyed.is_empty())
			life.held = false
			rule.told.merge({"target": 3, "camping_offered": true, "outlook": 0}, true)
			var after := _live(world, 1.0)
			var both := [after["words"][-1], after["prompt"][-1]]
			_check("the meal over, it still holds %s" % [both], both == [said, HALT])


## Le gîte encore à portée : une nuit mortelle se dit, une nuit rude non.
func _deadly_near(world: Field) -> void:
	var rule := _tell(world, OUT.merged({"home": 1, "outlook": 1, "outlook_why": 2}, true))
	var seen := _live(world, 3.0)
	_check("near, a harsh night: nothing %s" % [seen["words"]], seen["words"] == [""])
	rule.told["outlook"] = 2
	seen = _live(world, 0.2)
	for i in 40:
		var on := i % 2 == 1
		rule.told.merge({"camping_offered": on, "outlook": 2 if on else -1}, true)
		_live(world, 0.5, seen)
	_check("near, a deadly one: told once", seen["words"].count(GO_HOME) == 1)
	_check("and nothing else %s" % [_lines(seen)], _lines(seen) == [GO_HOME])
	_check("near: the den's mark stays", seen["mark"] == ["Gîte"])
	rule = _tell(world, OUT.merged({"home": 1, "outlook": 2, "outlook_why": 2}, true))
	_live(world, 1.0)
	rule.told["outlook"] = 1
	_check("no longer deadly: the words leave", _live(world, 0.2)["words"][-1] == "")
	rule = _tell(world, OUT.merged({"home": 1, "outlook": 2, "outlook_why": 2}, true))
	_live(world, 1.0)
	rule.told["home"] = 2
	var late := _live(world, 3.0)
	_check("now too far %s" % [late["words"]], late["words"][-1] == DANGERS[2] + RISK)
	_check("nothing sends home any more", _sends_home(late["words"]).is_empty())


func _dangers(world: Field) -> void:
	for why: int in DANGERS:
		for grade: int in [1, 2]:
			var bad := {"outlook": grade, "outlook_why": why}
			var rule := _tell(world, OUT)
			rule.told["hour"] = 1.0
			rule.due = [_event(DUSK)]
			_live(world, 1.0)
			rule.told.merge(bad, true)
			var due: String = DANGERS[why] + (RISK if grade == 2 else "")
			var seen := _live(world, 0.2)
			_check("danger %d, grade %d: '%s'" % [why, grade, due], seen["words"][-1] == due)
			# L'invite va et vient pendant vingt secondes : dite une fois, pas à chaque retour.
			for i in 40:
				var on := i % 2 == 1
				rule.told["camping_offered"] = on
				rule.told["outlook"] = grade if on else -1
				_live(world, 0.5, seen)
			_check("told once", seen["words"].count(due) == 1)
	var rule := _tell(world, OUT.merged({"outlook": 1, "outlook_why": 3}, true))
	_live(world, 1.0)
	rule.told["outlook_why"] = 2
	var told: String = _live(world, 2.5)["words"][-1]
	_check("a new cause takes its place ('%s')" % told, told == DANGERS[2])
	rule.told["outlook"] = 2
	told = _live(world, 2.5)["words"][-1]
	_check("a worse night too ('%s')" % told, told == DANGERS[2] + RISK)
	rule.told.merge({"outlook": 0, "outlook_why": 0}, true)
	_check("a quiet night: the words leave", _live(world, 0.2)["words"][-1] == "")


func _steady_prompt(world: Field) -> void:
	var rule := _tell(world, OUT)
	var seen := {}
	for i in 60:
		rule.told["camping_offered"] = i % 2 == 1
		rule.told["target"] = 3 if i % 2 == 1 else 0
		_live(world, 0.1, seen)
	_check("a wavering halt does not blink %s" % [seen["prompt"]], seen["prompt"].size() <= 2)
	_check("nor read as the den", not seen["prompt"].has("Dormir"))


func _wakes(world: Field) -> void:
	var life: Life = world.life
	var hud: Control = life._hud
	var asleep := {"camping": true, "resting": true}
	var rule := _tell(world, OUT.merged(asleep, true))
	_live(world, 1.0)
	_check("asleep out there: lying, not at the den", life.is_lying() and not life.is_denned())
	rule.told.merge(
		{"camping": false, "resting": false, "camping_offered": false, "target": 0}, true
	)
	rule.due = [_event(ROUSED, 0)]
	var said: String = _live(world, 0.1)["words"][-1]
	_check("a beast: '%s', at once" % said, said == BEAST)
	# Sous 50 % de faim, la règle propose de manger pendant l'attente : la phrase reste.
	rule.told["target"] = 1
	_live(world, 1.0)
	_check("a hungry wait offers food", life.offered() == 1 and _said(life)[0] == BEAST)
	rule = _tell(world, OUT.merged(asleep, true))
	_live(world, 1.0)
	_check("the prompt, asleep: « %s »" % _said(life)[1], _said(life)[1] == ASLEEP)
	rule.told.merge({"resting": false, "target": 0, "camping_offered": false}, true)
	rule.due = [_event(ROUSED, 1)]
	hud._hurt = 0.0
	var seen := _live(world, 0.1)
	said = seen["words"][-1]
	_check("the cold: '%s', at once" % said, said == FROZEN)
	_check("the edge of the screen beats", hud._hurt == 1.0)
	hud._hurt = 0.0
	_live(world, 2.0, seen)
	_check("and beats again", hud._hurt == 1.0)
	_check("awake yet lying %s" % [seen["prompt"]], seen["prompt"] == [GET_UP])
	# Debout à cause du froid, mais couchée : la touche la tient, même le manche poussé.
	life.held = true
	life.player.wish = Vector2.RIGHT
	life.drive(TICK)
	_check("shaken, key held: the body stays", life.player.wish == Vector2.ZERO)
	_check("and the rule hears the stick", life._senses()["moving"])
	life.held = false
	life.player.wish = Vector2.RIGHT
	life.drive(TICK)
	_check("key let go: it walks", life.player.wish != Vector2.ZERO)
	life.player.wish = Vector2.ZERO
	_live(world, 0.2)
	_check("no stick, nothing told", not life._senses()["moving"])


func _dawns(world: Field) -> void:
	for case: Array in [
		[2, 0.3, "Jour 2. La nuit t'a refroidie."],
		[2, 0.5, "Jour 2. Les plantes ont repoussé."],
		[1, 0.3, "Jour 2. Les plantes ont repoussé."],
	]:
		var rule := _tell(world, OUT.merged({"home": case[0], "hour": 2.9, "target": 0}, true))
		_live(world, 1.0)
		rule.told = CALM.merged({"hour": 0.0, "late": false, "home": 0, "heat": case[1]}, true)
		rule.due = [_event(DAWN, 2)]
		var said: String = _live(world, 3.0)["words"][-1]
		_check("dawn, home %d, heat %.1f: '%s'" % [case[0], case[1], said], said == case[2])


## La reprise, trop loin : ni la phrase ni le repère n'envoient au gîte ; au gîte proche, si.
func _openings(world: Field) -> void:
	var life: Life = world.life
	for case: Array in [
		[{"hour": 0.8}, AFTERNOON],
		[{"hour": 1.3}, _lie_words(life, "Le soir tombe.")],
		[{"hour": 2.3}, _lie_words(life, "La nuit est là.")],
		[{"hour": 2.3, "heat": 0.3}, COLD],
		[{"hour": 1.3, "outlook": 1, "outlook_why": 4}, DANGERS[4]],
		[{"hour": 0.8, "home": 1}, "Le soir approche. Rentre à ton gîte."],
		[{"hour": 2.3, "home": 1}, "La nuit est là. Rentre dormir à ton gîte."],
	]:
		var rule := _tell(world, OUT.merged(case[0], true))
		# La première image, avant tout pas de la règle : elle n'a pas encore jugé du retour.
		var home: int = rule.told["home"]
		rule.told["home"] = 0
		life._opening = true
		life._newborn = false
		life._back = ""
		var seen := _live(world, 0.1)
		_check("back %s: silent until judged" % case[0], seen["words"] == [""])
		rule.told["home"] = home
		_live(world, 1.0, seen)
		_check("back %s: '%s'" % [case[0], seen["words"][-1]], seen["words"][-1] == case[1])
		var marked: bool = seen["mark"][-1] == "Gîte"
		_check("the den's mark: %s" % marked, marked == (home == 1))


## La phrase d'ouverture se lit en entier, puis seulement la nuit mortelle. À 30 % de chaleur, c'est
## ce que la règle prévoit (`_cold_wake` le vérifie avec la vraie).
func _read_first(world: Field) -> void:
	var life: Life = world.life
	var deadly := {"hour": 2.3, "heat": 0.3, "outlook": 2, "outlook_why": 2}
	for case: Array in [
		[{}, "", COLD],
		[{"thirst": 0.05}, "", "Tu as soif. Cherche de l'eau douce."],
		[{}, Life.DEN_LOST, Life.DEN_LOST],
	]:
		_tell(world, OUT.merged(deadly, true).merged(case[0], true))
		life._opening = true
		life._newborn = false
		life._back = case[1]
		_live(world, 2.0 * TICK)
		_check("back, a deadly night: '%s' first" % _said(life)[0], _said(life)[0] == case[2])
		var read := _read(world, case[2])
		_check("read for %.1f s" % read, read >= _due(case[2]))
		var then: String = _live(world, 0.2)["words"][-1]
		_check("then '%s'" % then, then == DANGERS[2] + RISK)


## Un autre corps, la même vie : jusqu'à son premier pas, la règle ne dit pas si l'on peut rentrer.
## Ni le repère du gîte ne paraît, ni celui de l'eau ne se perd.
func _fresh_body(world: Field) -> void:
	var life: Life = world.life
	var rule := _tell(world, OUT.merged({"hour": 0.8, "thirst": 0.8, "target": 0}, true))
	_live(world, 0.5)
	rule.told["home"] = 0
	var seen := _live(world, 0.1)
	rule.told["home"] = 2
	_live(world, 0.5, seen)
	_check("a fresh body, far: no den's mark %s" % [seen["mark"]], seen["mark"] == [""])
	life._water = world.place_mm() + Vector2i(AWAY * 1000.0)
	life._water_gap = AWAY.length()
	life._lead = Life.DRINK
	life._sought = Life.WATER
	rule.told["home"] = 0
	seen = _live(world, 0.1)
	rule.told["home"] = 2
	_live(world, 0.5, seen)
	_check("and the water's mark holds %s" % [seen["mark"]], seen["mark"] == ["Eau"])
	life._water_gap = INF


## « Mange et bois » : le repère de l'eau tient jusqu'au crépuscule, pas au-delà.
func _lead(world: Field) -> void:
	var life: Life = world.life
	for case: Array in [[2, 0.8, true], [2, 1.2, false], [1, 0.8, false]]:
		var state := {"home": case[0], "hour": case[1], "thirst": 0.8, "target": 0}
		_tell(world, OUT.merged(state, true))
		life._water = world.place_mm() + Vector2i(AWAY * 1000.0)
		life._water_gap = AWAY.length()
		life._lead = Life.DRINK
		life._sought = Life.WATER
		var shown: bool = _live(world, 0.5)["mark"][-1] == "Eau"
		_check("home %d, %.1f: the water's mark %s" % [case[0], case[1], shown], shown == case[2])
	life._water_gap = INF


## Couchée par une touche déjà tenue, ou en obéissant à la phrase d'ouverture : ce qu'on n'a pas lu
## debout se dit couché, une fois, si c'est mortel. La touche ne se nomme pas à qui la tient.
func _lies_unwarned(world: Field) -> void:
	var life: Life = world.life
	for case: Array in [
		[true, 2, 2, [DANGERS[2] + RISK]],
		[false, 2, 2, [DANGERS[2] + RISK]],
		[true, 2, 5, [ALONE]],
		[true, 1, 5, []],
	]:
		var held: bool = case[0]
		var up := {"target": 0, "camping_offered": false, "outlook": -1}
		var rule := _tell(world, OUT.merged(up, true))
		life.held = held
		life._opening = not held
		life._newborn = false
		life._back = ""
		var seen := _live(world, 1.0)
		life.held = true
		rule.told.merge(OUT.merged({"camping": true, "resting": true}, true), true)
		rule.told.merge({"outlook": case[1], "outlook_why": case[2]}, true)
		_live(world, 40.0, seen)
		var first := LIE_PLAIN if held else _lie_words(life, "Le soir tombe.")
		_check("lying unwarned %s: %s" % [case, _lines(seen)], _lines(seen) == [first] + case[3])


## La nuit tombe sur qui est avertie, ou à peine réveillée : la nouvelle seule, sans rien couper. Là
## où l'on s'arrête, l'avertissement se redit.
func _news_after(world: Field) -> void:
	var deadly := {"outlook": 2, "outlook_why": 4}
	var walking := {"target": 0, "camping_offered": false, "outlook": -1}
	var due: String = DANGERS[4] + RISK
	var rule := _tell(world, OUT.merged(deadly, true).merged({"hour": 1.8}, true))
	var seen := _live(world, 11.0)
	_check("warned before the night %s" % [_lines(seen)], _lines(seen) == [due])
	rule.told.merge(walking, true)
	seen = _walk(world, 2.0)
	rule.told["hour"] = 2.0
	rule.due = [_event(NIGHT)]
	_walk(world, 6.0, seen)
	_check("the night falls %s" % [_lines(seen)], _lines(seen) == [NIGHT_NEWS])
	rule.told.merge(OUT.merged(deadly, true).merged({"hour": 2.1}, true), true)
	var again: String = _live(world, 2.5)["words"][-1]
	_check("stopped elsewhere: '%s'" % again, again == due)
	rule = _tell(world, OUT.merged({"camping": true, "resting": true}, true))
	_live(world, 1.0)
	rule.told.merge(walking.merged({"camping": false, "resting": false}), true)
	rule.due = [_event(ROUSED, 0)]
	_live(world, 0.1)
	rule.told["hour"] = 2.0
	rule.due = [_event(NIGHT)]
	var read := _read(world, BEAST)
	_check("the night cuts no wake, %.1f s" % read, read >= _due(BEAST) - 0.1)
	seen = _live(world, 1.0)
	_check("then the news alone %s" % [_lines(seen)], _lines(seen) == [NIGHT_NEWS])


## Effacé, ou coupé avant d'avoir été lu, un avertissement n'est pas tenu pour lu.
func _forgets(world: Field) -> void:
	var due: String = DANGERS[2] + RISK
	var deadly := {"outlook": 2, "outlook_why": 2}
	for grade: int in [1, 2]:
		var bad := {"outlook": grade, "outlook_why": 2}
		var rule := _tell(world, OUT.merged(bad, true))
		_live(world, 9.0)
		rule.told.merge({"outlook": 0, "outlook_why": 0}, true)
		_live(world, 10.0)
		rule.told.merge(bad, true)
		var again: String = _live(world, 0.2)["words"][-1]
		var told: String = due if grade == 2 else DANGERS[2]
		_check("quiet for ten seconds, then told again: '%s'" % again, again == told)
	_tell(world, OUT.merged(deadly, true))
	var seen := _live(world, 0.5)
	world.life._say_words("Autre.")
	_live(world, 14.0, seen)
	_check("cut, then told again %s" % [_lines(seen)], _lines(seen) == [due, "Autre.", due])


## Sous un couvert, aucune phrase n'en cherche un ; à découvert ensuite, si. Et la reprise qui dit
## la soif d'abord dit après que le gîte est trop loin.
func _covered(world: Field) -> void:
	var life: Life = world.life
	var due: String = DANGERS[2] + RISK
	var rule := _tell(world, OUT.merged({"outlook": 2, "outlook_why": 2}, true))
	_live(world, 9.0)
	world._trunks = Shade.new()
	rule.told["outlook"] = 1
	var under := _live(world, 10.0)
	_check("under a cover %s" % [_lines(under)], _lines(under) == [SHADED])
	world._trunks.free()
	world._trunks = null
	rule.told["outlook"] = 2
	var again: String = _live(world, 0.2)["words"][-1]
	_check("in the open again: '%s'" % again, again == due)
	rule = _tell(world, OUT.merged({"camping": true, "resting": true}, true))
	world._trunks = Shade.new()
	_live(world, 1.0)
	rule.told["resting"] = false
	rule.due = [_event(ROUSED, 1)]
	var said: String = _live(world, 0.1)["words"][-1]
	_check("the cold, under a cover: '%s'" % said, said == "Le froid te gagne.")
	world._trunks.free()
	world._trunks = null
	var thirsty := {"hour": 0.8, "thirst": 0.05, "target": 0, "camping_offered": false}
	_tell(world, OUT.merged(thirsty, true).merged({"outlook": -1}, true))
	life._opening = true
	life._newborn = false
	life._back = ""
	var seen := _live(world, 20.0)
	var both := ["Tu as soif. Cherche de l'eau douce.", AFTERNOON]
	_check("back, thirsty: both are told %s" % [_lines(seen)], _lines(seen) == both)


# --- Le vrai `WildSim` ---


func _rule(world: Field) -> void:
	if not ClassDB.class_has_integer_constant("WildSim", "ROUSED"):
		_check("the bridge knows the halt", false)
		return
	var ground: RefCounted = ClassDB.instantiate("WorldGround")
	ground.call("configure", 1)
	var since := Time.get_ticks_msec()
	while not ground.call("is_ready") and Time.get_ticks_msec() - since < MAP_WAIT:
		await process_frame
	_check("the map is there", ground.call("is_ready"))
	if not ground.call("is_ready"):
		return
	var life: Life = world.life
	_tell(world, {})
	var sim: RefCounted = ClassDB.instantiate("WildSim")
	var land: RefCounted = ClassDB.instantiate("CountrySim")
	land.call("open", 1, PackedByteArray(), 1, false)
	life._site = sim.call("den_site", ground, ground.call("home_mm", "meltwater_pool"))
	var place: Dictionary = life._body_told()
	var open: bool = sim.call("open", ground, land, place, PackedByteArray())
	_check("a life opens", open)
	if not open:
		return
	var den: Vector2i = sim.call("den")
	var far := _dry_place(sim, ground, den, FAR_OFF)
	var near := _dry_place(sim, ground, den, CLOSE_BY)
	_check("two dry places", far != Vector2i.MAX and near != Vector2i.MAX)
	if far == Vector2i.MAX or near == Vector2i.MAX:
		return
	life._sim = sim
	life.now = sim.call("state")
	# Cette clé est venue avec le manche poussé, que `_push_up` éprouve.
	_check("the bridge tells a cold place", life.now.has("cold_place"))
	life.heard.clear()
	_far_night(world, sim, far)
	var reopen := func(kept: PackedByteArray) -> void:
		sim.call("open", ground, land, place, kept)
		life.now = sim.call("state")
		# Une partie rouverte a un écran neuf : rien de dit, donc aucun avertissement à taire.
		life._evening.free()
		life._evening = Life.OpenEvening.new(life)
		life.add_child(life._evening)
		life._read.clear()
		for words: String in [life._told, life._key_words]:
			life.unsay(words)
		life._queue.clear()
		life._opening = true
		life._newborn = false
		life._back = ""
	_back_far(world, sim, reopen)
	_cold_wake(world, sim, reopen)
	_deadly_held(world, sim, reopen)
	_deadly_obeyed(world, sim, reopen)
	_deadly_cover(world, sim, reopen)
	_deadly_news(world, sim, reopen)
	# Un jour passe : plus rien de ce soir-là n'est su.
	sim.call("force_hour", 0.5)
	_live(world, 0.2)
	_meal_at_dusk(world, sim, far)
	_near_evening(world, sim, near)


## Un lieu hors de toute eau, à cette distance du gîte ; `MAX` s'il n'y en a pas.
func _dry_place(sim: RefCounted, ground: RefCounted, den: Vector2i, far: int) -> Vector2i:
	for k in 48:
		var at := den + Vector2i(Vector2.from_angle(TAU * k / 48.0) * far)
		var level: int = ground.call("height_mm", at.x, at.y)
		var wet: float = sim.call("fresh_level", at)
		if level > DRY_BY and wet * 1000.0 < level - DRY_BY:
			return at
	return Vector2i.MAX


## Une plante près de ce lieu (mm) ; `MAX` s'il n'y en a pas. Rendue ici, elle se mange.
func _plant_near(sim: RefCounted, at: Vector2i) -> Vector2i:
	for square: int in sim.call("squares", at, 300.0):
		var sown: Variant = sim.call("plants", square)
		for plant: Dictionary in sown if sown != null else []:
			if sim.call("bites_left", plant["id"]) > 0:
				return plant["at"]
	return Vector2i.MAX


## Pose le corps là : l'origine du monde d'essai le suit, comme en voyage.
func _put(world: Field, at: Vector2i) -> void:
	var pace := int(PACE) * 1000
	var anchor := Vector2i((Vector2(at) / pace).round())
	world.land.ground.anchor = anchor
	# Comme un voyage : posé d'un coup, et non traîné jusque-là par ses pattes.
	world.body.move_to(Vector2(at - anchor * pace) / 1000.0, 0.0)
	world.life.recentre()
	_check("put where it should be", (world.place_mm() - at).length() < 20)


## Du soir à l'aube, à 5 400 m : rien n'envoie au gîte, et l'on se couche là.
func _far_night(world: Field, sim: RefCounted, at: Vector2i) -> void:
	var life: Life = world.life
	_put(world, at)
	sim.call("force_hour", 0.7)
	sim.call("refill")
	var seen := _live(world, 1.0)
	_check("far, before the evening: nothing told", not life._far() and seen["mark"] == [""])
	_live_until(world, func() -> bool: return life.hour() >= 0.8, 90.0, seen)
	_check("far, late: the den is too far", life._late() and life._far())
	var cold: bool = life.now.get("cold_place", false)
	var due := AFTERNOON_COLD if cold else AFTERNOON
	_check("far, late: '%s'" % due, seen["words"].count(due) == 1)
	sim.call("refill")
	_live_until(world, func() -> bool: return life.heard.has(DUSK), 90.0, seen)
	_live(world, 2.5, seen)
	var words := _lie_words(life, "Le soir tombe.")
	if life.now["outlook"] > 0:
		words = DANGERS[life.now["outlook_why"]] + (RISK if life.now["outlook"] == 2 else "")
	_check("far, dusk: '%s', due '%s'" % [seen["words"][-1], words], seen["words"][-1] == words)
	_check("far, dusk: « %s »" % seen["prompt"][-1], seen["prompt"][-1] == HALT)
	_walk_press(world)
	_push_up(world)
	life.held = true
	var sleep := _live(world, 3.0)
	_check("lying, not at the den", life.is_lying() and not life.is_denned())
	_check("the night may leap", sim.call("leaps"))
	var rig: Creature.Rig = world.body.rig
	var low: float = rig.mouth_target.y - world.land.ground.height(0.0, 0.0)
	_check("the head is on the ground (%.2f m)" % low, rig.mouth_weight == 1.0 and low < 0.3)
	var dawn := func() -> bool: return life.heard.has(DAWN)
	_check("it sees the dawn", _live_until(world, dawn, 300.0, sleep))
	var heat: float = life.now["heat"]
	life.held = false
	_live(world, 2.5, sleep)
	_check("alive, day %d" % sim.call("day"), not life.now["over"] and sim.call("day") == 2)
	var morning := "La nuit t'a refroidie." if heat < 0.4 else "Les plantes ont repoussé."
	var last: String = sleep["words"][-1]
	_check("dawn at %.2f: '%s'" % [heat, last], last == "Jour 2. " + morning)
	_check("the head is up again", rig.mouth_weight == 0.0 and not rig.mouth_target.is_finite())
	# Au matin, un repas à portée peut déjà se proposer.
	var asked: Array = sleep["prompt"]
	var steady: bool = asked.count(ASLEEP) == 1 and not asked.has("Dormir")
	_check("one prompt all night %s" % [asked], steady)
	_check("never asked to lie down again", not asked.slice(asked.find(ASLEEP)).has(HALT))
	var all: Array = seen["words"] + sleep["words"]
	_check("nothing sends home %s" % [_sends_home(all)], _sends_home(all).is_empty())
	var marks: Array = seen["mark"] + sleep["mark"]
	_check("no den's mark %s" % [marks], not marks.has("Gîte"))


## La touche prise en marchant attend, puis couche dès que le corps s'est arrêté, sans la relâcher.
func _walk_press(world: Field) -> void:
	var life: Life = world.life
	var from := world.place_mm()
	_walk(world, 1.0)
	life.held = true
	var seen := _walk(world, 1.5)
	var gone := (world.place_mm() - from).length() / 1000.0
	_check("the body really walks (%.1f m)" % gone, gone > 0.5)
	_check("walking, key held: not lying", not life.is_lying())
	_check("nor asked to %s" % [seen["prompt"]], not seen["prompt"].has(HALT))
	_check("the same press lays it down", _live_until(world, life.is_lying, 5.0, seen))
	_check("standing still by then", world.body.motor.speed < 0.5 * world.body.motor.walk_speed)
	var before: Array = seen["prompt"].filter(func(line: String) -> bool: return line != ASLEEP)
	_check("one prompt, no meal %s" % [seen["prompt"]], before in [[""], ["", HALT], [HALT]])
	life.held = false
	_live(world, 1.0)
	_check("key let go: up again", not life.is_lying())
	_check("and asked to lie down", _said(life)[1] == HALT)
	life._sim.call("refill")


## Couchée, la touche tenue : pousser le manche la lève, même à 60 images par seconde la nuit, où
## le pas de la règle tombe toujours sur une image de rattrapage.
func _push_up(world: Field) -> void:
	var life: Life = world.life
	life.held = true
	_live(world, 1.0)
	_check("lying for a first time", life.is_lying())
	var half := TICK * 0.5
	for image in 4:
		life.player.wish = Vector2.RIGHT
		for i in 8:
			if life.is_lying():
				life.drive(half)
				world.body.advance(half)
				life.follow(half)
	_check("the stick lifts it", not life.is_lying())
	life.player.wish = Vector2.ZERO
	life.held = false
	_live(world, 1.0)


## La même vie relue le soir, au même endroit : la règle n'a encore rien jugé à la première image.
func _back_far(world: Field, sim: RefCounted, reopen: Callable) -> void:
	for hour: float in [0.85, 1.3, 2.3]:
		sim.call("force_hour", hour)
		sim.call("refill")
		reopen.call(sim.call("save"))
		var seen := _live(world, 3.0)
		var words: Array = seen["words"]
		_check("back at %.2f, far: it speaks %s" % [hour, words], words[-1] != "")
		_check("and sends nobody home", _sends_home(words).is_empty())
		_check("nor does a mark %s" % [seen["mark"]], not seen["mark"].has("Gîte"))


## Debout jusqu'à avoir froid ; la partie se rouvre à 30 % de chaleur, et l'ouverture se lit avant
## ce que la règle prévoit. Puis couchée : le froid réveille, et sa phrase se lit en entier avant
## que la nuit accélère de nouveau.
func _cold_wake(world: Field, sim: RefCounted, reopen: Callable) -> void:
	var life: Life = world.life
	sim.call("force_hour", 1.0)
	sim.call("refill")
	life.heard.erase(ROUSED)
	var chilled := func() -> bool: return life.now["heat"] < CHILLED
	_live_until(world, chilled, 200.0, {})
	_kept["chilled"] = [sim.call("save"), life.hour()]
	var cool := func() -> bool: return life.now["heat"] < 0.3
	_check("standing all evening, it cools", _live_until(world, cool, 200.0, {}))
	_kept["cold"] = [sim.call("save"), life.hour()]
	reopen.call(_kept["cold"][0])
	_live(world, 0.1)
	_check("back at 30 %%: '%s'" % _said(life)[0], _said(life)[0] == COLD)
	var opened := _read(world, COLD)
	_check("read for %.1f s" % opened, opened >= _due(COLD))
	_check("the rule foresees a deadly night", _is_deadly(life))
	var due := _deadly_words(life)
	var then: String = _live(world, 0.2)["words"][-1]
	_check("then '%s', due '%s'" % [then, due], then == due)
	var chilly := func() -> bool: return life.now["heat"] < CHILLY
	_check("still standing, it gets cold", _live_until(world, chilly, 200.0, {}))
	life.held = true
	var woken := func() -> bool: return life.heard.has(ROUSED)
	_check("the cold wakes it", _live_until(world, woken, 60.0, {}))
	_check("still lying", life.is_lying() and not life.is_resting())
	var read := 0.0
	var hasty := false
	while _said(life)[0] == FROZEN and read < 20.0:
		hasty = hasty or sim.call("leaps")
		read += TICK
		_step(world, {})
	_check("its words are read, %.1f s" % read, read >= _due(FROZEN))
	_check("before the night leaps again", not hasty)
	var leaps := func() -> bool: return sim.call("leaps")
	_check("then it sleeps on", _live_until(world, leaps, 10.0, {}) and life.is_lying())
	life.held = false
	_live(world, 0.5)


func _is_deadly(life: Life) -> bool:
	return life.now["outlook"] == 2


func _deadly_words(life: Life) -> String:
	return DANGERS.get(life.now["outlook_why"], "no cause") + RISK


## Cette vie froide, à cette heure, devant un écran neuf.
func _again(world: Field, sim: RefCounted, reopen: Callable, kept: Array, opening: bool) -> void:
	world.life.held = false
	sim.call("force_hour", kept[1])
	reopen.call(kept[0])
	world.life._opening = opening


## La touche tenue avant l'arrêt : couchée et mortelle au même pas, rien n'a pu se dire debout.
func _deadly_held(world: Field, sim: RefCounted, reopen: Callable) -> void:
	var life: Life = world.life
	_again(world, sim, reopen, _kept["chilled"], false)
	life.held = true
	var seen := _walk(world, 1.5)
	var news: String = NIGHT_NEWS if life.hour() >= 2.0 else "Le soir tombe."
	var first := [news + " Couche-toi au sec."]
	_check("held, walking: %s" % [_lines(seen)], _lines(seen) == first)
	_live_until(world, life.is_lying, 5.0, seen)
	_check("held: it lies, a deadly night", life.is_lying() and _is_deadly(life))
	var due := _deadly_words(life)
	var read := _read(world, due)
	_check("held: '%s' read for %.1f s" % [due, read], read >= _due(due))
	_live(world, 3.0, seen)
	# La nuit tombe entre-temps : sa nouvelle vient seule, à la suite.
	var after := [NIGHT_NEWS] if news != NIGHT_NEWS and life.hour() >= 2.0 else []
	_check("held: told once %s" % [_lines(seen)], _lines(seen) == first + [due] + after)


## Elle se couche pendant la phrase d'ouverture, qui le lui demande.
func _deadly_obeyed(world: Field, sim: RefCounted, reopen: Callable) -> void:
	var life: Life = world.life
	_again(world, sim, reopen, _kept["cold"], true)
	var seen := _live(world, 0.1)
	_check("obeyed: '%s' first" % _said(life)[0], _said(life)[0] == COLD)
	life.held = true
	_live_until(world, life.is_lying, 3.0, seen)
	_check("obeyed: it lies, a deadly night", life.is_lying() and _is_deadly(life))
	var due := _deadly_words(life)
	var read := _read(world, due)
	_check("obeyed: '%s' read for %.1f s" % [due, read], read >= _due(due))
	_check("obeyed: told %s" % [_lines(seen)], _lines(seen) == [COLD, due])


## Avertie, puis sous un couvert, puis de nouveau à découvert dix secondes après.
func _deadly_cover(world: Field, sim: RefCounted, reopen: Callable) -> void:
	var life: Life = world.life
	_again(world, sim, reopen, _kept["chilled"], false)
	_live(world, 0.5)
	_check("cover: a deadly night first", _is_deadly(life))
	_read(world, _deadly_words(life))
	world._trunks = Shade.new()
	_live(world, 2.0)
	var grade: int = life.now["outlook"]
	_check("under it, no longer deadly (%d)" % grade, grade in [0, 1])
	_live(world, 8.0)
	world._trunks.free()
	world._trunks = null
	_live(world, 2.5)
	_check("in the open, deadly again", _is_deadly(life))
	var said: String = _said(life)[0]
	_check("and told again: '%s'" % said, said == _deadly_words(life))


## Avertie, elle part ; la nuit tombe en chemin, puis elle s'arrête plus loin.
func _deadly_news(world: Field, sim: RefCounted, reopen: Callable) -> void:
	var life: Life = world.life
	_again(world, sim, reopen, [_kept["chilled"][0], 1.7], false)
	_live(world, 0.5)
	_check("news: a deadly night first", _is_deadly(life))
	var due := _deadly_words(life)
	var read := _read(world, due)
	_check("news: '%s' read for %.1f s" % [due, read], read >= _due(due) - 0.6)
	_live_until(world, func() -> bool: return life.hour() >= 1.9, 30.0, {})
	life.heard.erase(NIGHT)
	var from := world.place_mm()
	var seen := {}
	for i in roundi(20.0 / TICK):
		if life.heard.has(NIGHT):
			break
		_walk(world, TICK, seen)
	_walk(world, 1.0, seen)
	_check("the night falls on the way %s" % [_lines(seen)], _lines(seen) == [NIGHT_NEWS])
	_live(world, 4.0)
	var gone := (world.place_mm() - from).length() / 1000.0
	_check("stopped %.1f m further, still deadly" % gone, gone > 5.0 and _is_deadly(life))
	var said: String = _said(life)[0]
	_check("and told again: '%s'" % said, said == _deadly_words(life))


## Un vrai repas au moment où le soir tombe : l'appui qui mange ne couche pas, et rien ne le dit. Le
## suivant, si. Sans les plantes dessinées, la bouche ne fait pas son geste ; la règle, elle, mange.
func _meal_at_dusk(world: Field, sim: RefCounted, far: Vector2i) -> void:
	var life: Life = world.life
	var spot := _plant_near(sim, far)
	_check("a plant out there", spot != Vector2i.MAX)
	if spot == Vector2i.MAX:
		return
	_put(world, spot)
	# Une seconde avant le crépuscule : une bouchée en dure à peu près autant, et il y en a trois.
	sim.call("force_hour", 0.997)
	sim.call("refill")
	life.heard.clear()
	_live(world, 0.2)
	_check("a meal is offered (%d)" % life.offered(), life.offered() == 1)
	life.held = true
	var seen := {}
	var dusk := func() -> bool: return life.heard.has(DUSK)
	_check("dusk falls on the meal", _live_until(world, dusk, 5.0, seen))
	_check("still at it", life.offered() == 1)
	_live(world, 2.5, seen)
	_check("dusk: '%s'" % seen["words"][-1], seen["words"][-1] == LIE_PLAIN)
	_live(world, 4.0, seen)
	_check("it did eat", life.heard.has(0))
	_check("the press that ate does not lay it down", not life.is_lying())
	_check("nor says so %s" % [seen["prompt"]], not seen["prompt"].has(HALT))
	life.held = false
	_live(world, 1.0)
	life.held = true
	_check("the next one does", _live_until(world, life.is_lying, 2.0, {}))
	life.held = false
	_live(world, 0.5)


## À 150 m, rien n'a changé : le repère et l'appel à rentrer, du soir à la nuit.
func _near_evening(world: Field, sim: RefCounted, at: Vector2i) -> void:
	var life: Life = world.life
	sim.call("force_hour", 0.7)
	_put(world, at)
	sim.call("refill")
	_live(world, 1.0)
	life._queue.clear()
	life._told_until = -INF
	life.heard.clear()
	var seen := _live(world, 1.0)
	_live_until(world, func() -> bool: return life.hour() >= 0.8, 90.0, seen)
	_check("near, late: one can go home", life._late() and not life._far())
	_check("near, late: the den's mark %s" % [seen["mark"]], seen["mark"][-1] == "Gîte")
	for turn: Array in [
		[DUSK, "Le soir tombe. Rentre à ton gîte."],
		[NIGHT, "La nuit est là. Rentre dormir à ton gîte."],
	]:
		var heard := func() -> bool: return life.heard.has(turn[0])
		_live_until(world, heard, 120.0, seen)
		# En pays froid, à force d'attendre debout, la nuit mortelle peut se dire juste avant, et se
		# lit d'abord, ou juste après.
		_live(world, 10.0, seen)
		_check("near: '%s'" % turn[1], seen["words"].has(turn[1]))
		_check("near: the mark stays", seen["mark"][-1] == "Gîte")
	var off: Array = seen["words"].filter(func(line: String) -> bool: return "dehors" in line)
	_check("near: no word of a night out %s" % [off], off.is_empty())


func _check(what: String, good: bool) -> void:
	_count += 1
	print("NIGHT OUT: %s: %s" % [what, "yes" if good else "NO"])
	if not good:
		_bad.append(what)
