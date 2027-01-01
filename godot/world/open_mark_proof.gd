extends "res://world/open_drink_proof.gd"
## Le repère du monde ouvert à travers un recentrage, sans affichage et sans monde : une vie
## (`open_life.gd`) et son écran vrais, sur le sol de `open_drink_proof.gd`. Le monde essayé
## suit l'ordre de `open_world.gd` : l'origine, la vie, puis la caméra. Puis la flèche d'un but hors
## champ tout autour de l'œil, la rive pendant la noyade, l'anneau de l'eau, la phrase d'une leçon
## quand l'appareil change, et le bas de l'écran centré.
##
##   godot --headless --path godot --script res://world/open_mark_proof.gd
##
## Rend `MARK: PASS` ou `MARK: FAIL …`.

const Lines := preload("res://shore/shore_lines.gd")
const Moves := preload("res://world/open_moves.gd")
const PACE := 1536.0
const SHIFTS := 6
## Ce dont le repère peut bouger d'une image à l'autre, le corps immobile (px).
const STILL := 4.0
## L'eau montrée, à tant du corps (m).
const AWAY := Vector2(3.0, -20.0)
## Le pas de la flèche pour trois degrés tournés (px), et sa place : au bord, près de la mi-hauteur.
const GLIDE := 150.0
const EDGE := 91.0
const MIDDLE := 240.0
const CALM := {
	"target": 0,
	"water": 0,
	"thirst": 0.3,
	"hunger": 0.9,
	"need": 1,
	"heat": 1.0,
	"stew": 0.0,
	"hour": 0.2,
	"drowning": 0.0,
	"wounded": false,
	"limping": false,
	"sick": false,
	"sheltered": false,
	"resting": false,
	"safe": false,
	"night": false,
	"over": false,
}


class Herds:
	extends Node3D

	var night := 0.0
	var _sim: RefCounted = null


class Tale:
	extends "res://world/open_drink_proof.gd".Rule

	var told := CALM.duplicate()
	## Ce que la recherche d'une rive rendra, une réponse par question ; la dernière se répète.
	var shores: Array = [{}]
	var sought := 0

	func tick(_told: Dictionary, _delta: float) -> Dictionary:
		return told.duplicate()

	func seek_shore(_around: Vector2i, _limit: float) -> bool:
		sought += 1
		return true

	func shore() -> Variant:
		return shores.pop_front() if shores.size() > 1 else shores[0]

	func events() -> Array:
		return []


class Moving:
	extends "res://world/open_drink_proof.gd".World

	var life: Node3D
	var body: Node3D
	## Les noms que `open_moves.gd` lit : `player`, `_life`.
	var player: Node3D
	var walker := Node3D.new()
	var camera := Camera3D.new()
	var due := Vector2i.ZERO
	## Le décor emmène la caméra dès le recentrage (`open_land.gd`), ou elle attend `follow`.
	var carried := true
	## De combien l'œil est tourné vers la gauche (degrés).
	var turn := 0.0
	var _life: Node3D
	var _herds := Herds.new()

	func _ready() -> void:
		add_child(walker)
		walker.add_child(camera)
		camera.top_level = true
		camera.make_current()

	func place_mm() -> Vector2i:
		var at: Vector2 = body.motor.position
		return land.ground.anchor * int(PACE) * 1000 + Vector2i((at * 1000.0).round())

	func _process(_delta: float) -> void:
		if due != Vector2i.ZERO:
			_shift(due)
			due = Vector2i.ZERO
		life.follow(STEP)
		_look()

	func _shift(by: Vector2i) -> void:
		var shift := Vector3(by.x, 0.0, by.y) * PACE
		body.motor.position -= Vector2(shift.x, shift.z)
		land.ground.anchor += by
		if carried:
			walker.global_position -= shift
			camera.global_position -= shift
		life.recentre()

	func _look() -> void:
		var at := Vector3(body.motor.position.x, 1.0, body.motor.position.y)
		walker.global_position = at
		var eye := at + Vector3(0.0, 2.0, 6.0)
		camera.global_transform = Transform3D(Basis.IDENTITY, eye).looking_at(at)
		camera.global_basis = Basis(Vector3.UP, deg_to_rad(turn)) * camera.global_basis


func _run() -> void:
	await process_frame
	root.size = Vector2i(1920, 1080)
	for action in ["creature_act", "creature_crouch"]:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
	var body := await _grown(4)
	body.motor.position = Vector2(100.0, 40.0)
	var world := _staged(body)
	for carried: bool in [true, false]:
		world.carried = carried
		await _through(world, "camera carried" if carried else "camera late")
	await _around(world)
	await _beneath(world)
	await _drowning(world)
	await _thirst(world)
	await _device(world)
	await _centred(world)
	await _evening(world)
	_check("the mark is not called blue", not "bleu" in Life.CAUSES[2])
	print("MARK: %s" % ("PASS" if _bad.is_empty() else "FAIL " + ", ".join(_bad)))
	quit(0 if _bad.is_empty() else 1)


func _staged(body: Creature) -> Moving:
	var world := Moving.new()
	var life := Life.new()
	world.body = body
	world.life = life
	world.player = body
	world._life = life
	life.player = body
	life._world = world
	life._sim = Tale.new()
	life._site = {"at": Vector2i.ZERO, "mouth": 0.0}
	life.land = Life.Scene.new(world.land, world._lakes)
	life._den = OpenDen.new(world.land, OpenDen.Den.new())
	life._den._walled = true
	life._ambience = Mouth.new()
	life._table = OpenTable.new(life)
	life.now = CALM.duplicate()
	life._since_look = -INF
	life._lead = Life.DRINK
	life._sought = Life.WATER
	life._water_sought = true
	life._water = world.place_mm() + Vector2i(AWAY * 1000.0)
	life._water_gap = AWAY.length()
	root.add_child(world)
	world.add_child(life)
	life._show_layer()
	return world


func _through(world: Moving, what: String) -> void:
	for i in 10:
		await process_frame
	var quiet := await _farthest(world, 10)
	var most := 0.0
	for i in SHIFTS:
		world.due = [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP][i % 4]
		most = maxf(most, await _farthest(world, 5))
	var hud: Control = world.life._hud
	print("MARK: %s: mark at %s of %s, '%s'" % [what, hud._goal, hud.size, hud._goal_words])
	_check("%s: a mark is shown, off the edges" % what, hud._goal_way == Vector2.ZERO)
	_check("%s: still before (%.1f px)" % [what, quiet], quiet < STILL)
	_check("%s: still through the shifts (%.1f px)" % [what, most], most < STILL)


# --- La flèche d'un but hors champ ---


## Tourne l'œil jusqu'à voir l'eau à cet angle (degrés, à droite), à tant de lui, et rend l'écran.
func _look_from(world: Moving, turn: float, far := 20.0) -> Control:
	var eye := world.camera.global_position
	var off: Vector2 = Vector2(eye.x, eye.z - far) - world.body.motor.position
	world.turn = turn
	world.life._water = world.place_mm() + Vector2i(off * 1000.0)
	await process_frame
	await process_frame
	return world.life._hud


## Un tour de l'œil, par petits pas : à droite jusqu'à bien après le plein arrière, puis de même
## par la gauche. La flèche ne saute qu'une fois, en changeant de bord.
func _around(world: Moving) -> void:
	var hud := await _look_from(world, 0.0)
	_check("ahead: a ring, no arrow", hud.is_ringed() and hud._goal.is_finite())
	for turn: float in [100.0, 175.0, -100.0, -175.0]:
		await _look_from(world, signf(turn) * 90.0)
		await _look_from(world, turn)
		var told := [turn, hud._goal_way, hud._goal]
		_check("%.0f degrees: an arrow on that side, %s at %s" % told, _at_edge(hud, signf(turn)))
		_check("%.0f degrees: no ring" % turn, not hud.is_ringed())
	for hand: float in [1.0, -1.0]:
		await _look_from(world, hand * 90.0)
		var was: Vector2 = hud._goal
		var most := 0.0
		var turned: Array[int] = []
		for step in range(91, 270, 3):
			await _look_from(world, hand * step)
			if signf(hud._goal_way.x) != signf(was.x - hud.size.x * 0.5):
				turned.append(step)
			else:
				most = maxf(most, hud._goal.distance_to(was))
			was = hud._goal
		var side := "right" if hand > 0.0 else "left"
		var late := turned.size() == 1 and turned[0] >= 200
		_check("round by the %s: one change of side, late (at %s)" % [side, turned], late)
		_check("round by the %s: no other jump (%.0f px)" % [side, most], most < GLIDE)
	await _look_from(world, 170.0)
	var before := signf(hud._goal_way.x)
	var changes := 0
	for step in 12:
		await _look_from(world, 180.0 + (8.0 if step % 2 == 0 else -8.0))
		changes += int(signf(hud._goal_way.x) != before)
	_check("right behind, swaying: it keeps its side (%d changes)" % changes, changes == 0)


## Contre ce bord, à mi-hauteur ou presque, et tournée vers lui.
func _at_edge(hud: Control, side: float) -> bool:
	var gap: float = hud._goal.x if side < 0.0 else hud.size.x - hud._goal.x
	var high: float = absf(hud._goal.y - hud.size.y * 0.5)
	return gap < EDGE and high < MIDDLE and hud._goal_way.x * side > 0.9


## À l'aplomb, la flèche vers le bas dit vrai.
func _beneath(world: Moving) -> void:
	var hud := await _look_from(world, 180.0, 0.5)
	_check("right beneath: it points down %s" % hud._goal_way, hud._goal_way.y > 0.9)
	await _look_from(world, 0.0)


# --- La noyade, la soif, les leçons ---


## Rien tant que la noyade monte ; la rive seule dès qu'elle redescend ; puis le reste.
func _drowning(world: Moving) -> void:
	var life: Node3D = world.life
	var hud: Control = life._hud
	var rule: Tale = life._sim
	var here := world.place_mm()
	var able: Creature.Motor = world.body.motor
	var near := {"at": here + Vector2i(0, -30000), "gap": 30.0}
	able.swimming = true
	life._say_words("Va manger et boire.")
	rule.told.merge({"target": OpenTable.DRINK, "water": FRESH}, true)
	await _frames(5)
	_check(
		"swimming: the words and « Boire » show", _said(life) == ["Va manger et boire.", "Boire"]
	)
	rule.shores = [null, near]
	var loud := 0
	for i in 60:
		rule.told["drowning"] = 0.1 + i * 0.005
		if i == 30:
			life._say_words("Le soir tombe.")
		await process_frame
		loud += int(_mark_of(hud) != "" or _said(life) != ["", ""])
	_check("sinking: nothing but the panel (%d frames with more)" % loud, loud == 0)
	rule.told["drowning"] = 0.3
	await _frames(2)
	_check("breath back: the shore ('%s')" % _mark_of(hud), _mark_of(hud) == "Rive, 30 m")
	_check("and still no other gesture asked (%s)" % [_said(life)], _said(life) == ["", ""])
	rule.told["target"] = 0
	rule.told["drowning"] = 0.0
	rule.shores = [{"at": here + Vector2i(29000, 0), "gap": 29.0}]
	await _frames(3)
	_check("the danger over, the news held back is told", _said(life)[0] == "Le soir tombe.")
	await _frames(150)
	_check("afloat, another as close: the same shore", _mark_of(hud) == "Rive, 30 m")
	rule.shores = [false, {"at": here + Vector2i(8000, 0), "gap": 8.0}]
	await _until_said(hud, "Rive, 8 m")
	_check("a dead search starts again ('%s')" % _mark_of(hud), _mark_of(hud) == "Rive, 8 m")
	able.swimming = false
	await _frames(3)
	_check("on its feet: the water again", _mark_of(hud).begins_with("Eau"))
	# Aucune rive à portée : silence.
	able.swimming = true
	rule.shores = [{}]
	rule.told["drowning"] = 0.3
	await _frames(10)
	rule.told["drowning"] = 0.2
	await _frames(10)
	_check("no shore known: silent ('%s')" % _mark_of(hud), _mark_of(hud) == "")
	able.swimming = false
	rule.told = CALM.duplicate()
	life.unsay(life._told)
	await _frames(3)


## La phrase et l'invite affichées ; vides s'il n'y en a pas.
func _said(life: Node3D) -> Array:
	var out := []
	for label: Label in [life._notice._labels[&"notice"], life._hud._prompt._labels[&"act"]]:
		out.append(label.text if label.is_visible_in_tree() else "")
	return out


func _thirst(world: Moving) -> void:
	var life: Node3D = world.life
	var hud: Control = life._hud
	var rule: Tale = life._sim
	var ring: Control = hud._bubbles[&"thirst"]
	rule.told["thirst"] = 0.6
	life._lead = Life.DRINK
	life._sought = Life.WATER
	await create_timer(1.2).timeout
	_check("thirst at 60 %, the mark on water: its ring shows", ring.visible)
	# La règle annonce la gorgée à son début : le repère s'en va, l'anneau reste.
	rule.told.merge({"target": OpenTable.DRINK, "water": FRESH}, true)
	life._lead = &""
	life.held = true
	var missed := 0
	for i in 90:
		rule.told["thirst"] = minf(rule.told["thirst"] + 0.004, 1.0)
		await create_timer(0.015).timeout
		missed += int(not ring.visible or _mark_of(hud) != "")
	var shown: float = hud._state["thirst"]
	_check("the whole sip: the ring stays (%d frames without)" % missed, missed == 0)
	_check("and rises (%.2f)" % shown, shown > 0.9)
	life.held = false
	rule.told.merge({"target": 0, "water": 0}, true)
	await _frames(20)
	_check("just after, it still shows", ring.visible)
	life._time += 10.0
	await create_timer(1.5).timeout
	_check("then it leaves", not ring.visible)
	rule.told = CALM.duplicate()


## La phrase d'une leçon suit l'appareil en main, qu'elle soit affichée ou qu'elle attende.
func _device(world: Moving) -> void:
	var life: Node3D = world.life
	for action: String in Lines.ACTIONS.values():
		if not InputMap.has_action(action):
			InputMap.add_action(action)
	var moves := Moves.new(world)
	for pad: bool in [false, true, false]:
		moves.showing = "wings"
		moves._pad = not pad
		moves._text = Lines.text("wings", not pad)
		moves._words = ""
		moves._spoken = moves._text
		life._told = ""
		life._told_until = -INF
		life._queue = [moves._text] as Array[String]
		moves._pad = pad
		moves._teach(STEP, "wings")
		var due := Lines.text("wings", pad)
		_check("waiting, the words name the %s" % ("pad" if pad else "keys"), life._queue == [due])
		await _frames(3)
		moves._pad = not pad
		moves._teach(STEP, "wings")
		var label: Label = life._notice._labels[&"notice"]
		_check("shown, they change at once", label.text == Lines.text("wings", not pad))
		moves._hush()
		await _frames(2)
	moves.free()


## Les touches et le verbe, ensemble, au milieu de l'écran.
func _centred(world: Moving) -> void:
	var hud: Control = world.life._hud
	for lesson: String in ["wings", "dive", ""]:
		for pad: bool in [false, true]:
			hud.coach(lesson, pad)
			world.life._sim.told["target"] = int(lesson.is_empty())
			await _frames(4)
			var from: float = hud._caps.position.x
			var to: float = hud._prompt.position.x + hud._prompt.size.x
			var off := (from + to - hud.size.x) * 0.5
			var what := "%s, %s" % [lesson if lesson != "" else "eat", "pad" if pad else "keys"]
			_check("%s: centred (%.1f px off)" % [what, off], hud._caps.visible and absf(off) < 2.0)
	hud.coach("", false)
	world.life._sim.told = CALM.duplicate()


## Le soir, le repère mène au gîte, sauf trop loin pour rentrer (`home` à 2 ; `night_out_proof.gd`).
## Dehors et si tard, 0 veut dire que la règle n'a pas encore jugé : rien d'ici là.
func _evening(world: Moving) -> void:
	var life: Node3D = world.life
	life._lead = &""
	for case: Array in [[1, "Gîte"], [2, ""], [0, ""]]:
		var state := {"hour": 0.8, "late": true, "home": case[0], "thirst": 0.9}
		life._sim.told = CALM.merged(state, true)
		await _frames(3)
		var mark := _mark_of(life._hud).get_slice(",", 0)
		_check("evening, home %d: mark '%s'" % [case[0], mark], mark == case[1])
	life._sim.told = CALM.duplicate()


func _mark_of(hud: Control) -> String:
	return hud._goal_words if hud._goal.is_finite() else ""


func _until_said(hud: Control, words: String) -> void:
	for i in 300:
		if _mark_of(hud) == words:
			return
		await process_frame


func _frames(count: int) -> void:
	for i in count:
		await process_frame


## Le plus grand pas du repère entre deux images ; `INF` s'il manque.
func _farthest(world: Moving, frames: int) -> float:
	var most := 0.0
	var was: Vector2 = world.life._hud._goal
	for i in frames:
		await process_frame
		var spot: Vector2 = world.life._hud._goal
		most = maxf(most, spot.distance_to(was)) if spot.is_finite() and was.is_finite() else INF
		was = spot
	return most


func _check(what: String, good: bool) -> void:
	print("MARK: %s: %s" % [what, "yes" if good else "NO"])
	if not good:
		_bad.append(what)
