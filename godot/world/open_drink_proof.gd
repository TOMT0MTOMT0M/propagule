extends SceneTree
## L'eau du monde ouvert, côté écran, sans affichage et sans monde : le repère, la recherche, le
## geste, la nage. Une vie (`open_life.gd`) et sa bouche (`open_table.gd`) vraies, sur un sol et une règle
## d'essai ; les corps sont vrais aussi. La règle elle-même se prouve en Rust, et le tout en jeu par
## `--life`.
##
##   godot --headless --path godot --script res://world/open_drink_proof.gd
##
## Rend `DRINK: PASS` ou `DRINK: FAIL …`.

const Creature := preload("res://locomotion/creature.gd")
const Life := preload("res://world/open_life.gd")
const Looks := preload("res://creature/scripts/skin_presets.gd")
const Obstacles := preload("res://landscape/obstacles.gd")
const OpenDen := preload("res://world/open_den.gd")
const OpenTable := preload("res://world/open_table.gd")
const STEP := 1.0 / 60.0
## Ce que la bouche atteint (`now.water`).
const FRESH := 1
const FOUL := 2
const SALT := 3
const FILM := 0.02
## Des corps d'essai, du trapu aux échasses, qui nagent tous dans trois mètres d'eau.
const BODIES := [3, 4, 5, 6]
## De l'appui à la première lampée d'un nageur, au plus (s).
const SOON := 2.5
## Le seul qui flotte trop haut pour toucher l'eau.
const STILTS := 5

var _bad: Array[String] = []


## Un pré à 50 cm au-dessus de l'eau, et des bassins ronds : [milieu, rayon, profondeur].
class Ground:
	extends Node3D

	var source := Source.new()
	var anchor := Vector2i.ZERO
	var pools: Array = []

	func height(x: float, z: float) -> float:
		for pool: Array in pools:
			if pool[0].distance_to(Vector2(x, z)) <= pool[1]:
				return -pool[2]
		return 0.5

	func _under(_x: float, _z: float) -> Dictionary:
		return {}


class Source:
	extends RefCounted

	func height_mm(_x: int, _y: int) -> int:
		return 500


class Lakes:
	extends Node3D

	func level_at(_at: Vector2) -> float:
		return 0.0


## Ce que le gîte demande au paysage à sa création.
class Stones:
	var obstacles := Obstacles.new()


class Weather:
	var sky: Node = null


class Land:
	extends Node3D

	var ground := Ground.new()
	var trail := Trail.new()
	var weather := Weather.new()
	var woods: Node3D = null
	var _solids := [null, null]
	var _remains := Stones.new()

	func water_level(_z: float) -> float:
		return -INF


class Trail:
	extends Node

	func ripple(_at: Vector2, _size: float, _push: float) -> void:
		pass


class Glow:
	var night := 0.0


class World:
	extends Node3D

	var land := Land.new()
	var _lakes := Lakes.new()
	var _light := Glow.new()
	var _trunks: Node3D = null

	func place_mm() -> Vector2i:
		return Vector2i.ZERO


class Mouth:
	extends Node

	func lap(_mass: float) -> void:
		pass

	func swallow(_mass: float) -> void:
		pass

	func drip_from_mouth(_mass: float) -> void:
		pass

	func drink() -> void:
		pass


## La règle d'essai : elle rend les réponses de `answers`, une par question, `null` ensuite.
class Rule:
	extends RefCounted

	var answers: Array = []
	var asked := 0
	var film_depth := 0.02
	var reach := 1.5

	func seek_water(_here: Vector2i, _far: float) -> bool:
		asked += 1
		return true

	func spring() -> Variant:
		return answers.pop_front()

	func film() -> float:
		return film_depth

	func mouth_reach() -> float:
		return reach

	func squares(_here: Vector2i, _far: float) -> PackedInt32Array:
		return PackedInt32Array()

	func sow(_squares: PackedInt32Array) -> void:
		pass


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	for action in ["creature_act", "creature_crouch"]:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
	var body := await _grown(4)
	var life := _alive(body)
	_mark(life)
	_steady(life)
	_dead_thread(life)
	_sea(life)
	_heading(life)
	_film(life)
	_bury(life)
	for number: int in BODIES:
		for deep: float in [0.4, 3.0]:
			await _float(number, deep)
	print("DRINK: %s" % ("PASS" if _bad.is_empty() else "FAIL " + ", ".join(_bad)))
	quit()


func _grown(number: int) -> Creature:
	var body := Creature.new()
	_check("body %d is built" % number, body.grow(CreatureBody.sample(number), Looks.walker(4)))
	while not body.is_grown():
		await process_frame
	root.add_child(body)
	body.setup(Vector2.ZERO, 0.0)
	return body


## Une vie sans affichage, autour de ce corps, à l'origine du monde.
func _alive(body: Creature) -> Life:
	var world := World.new()
	root.add_child(world)
	var life := Life.new()
	life.player = body
	life._world = world
	life._sim = Rule.new()
	life._site = {"at": Vector2i.ZERO, "mouth": 0.0}
	life.land = Life.Scene.new(world.land, world._lakes)
	life._den = OpenDen.new(world.land, OpenDen.Den.new())
	life._ambience = Mouth.new()
	life._table = OpenTable.new(life)
	life.now = {"target": 0, "water": 0, "thirst": 0.3, "hunger": 0.9, "hour": 0.2}
	return life


func _bury(life: Life) -> void:
	root.remove_child(life.player)
	life.player.free()
	life._world.free()


## Il ne s'efface que là où « Boire » est proposé, dans l'eau douce.
func _mark(life: Life) -> void:
	life._water = Vector2i(50000, 0)
	life._water_gap = 50.0
	life._water_sought = true
	life._lead = Life.DRINK
	life._sought = Life.WATER
	for case: Array in [
		["nothing at hand", 0, 0, true],
		["flying over a lake", 0, FRESH, true],
		["foul water", OpenTable.DRINK, FOUL, true],
		["the sea", 0, SALT, true],
		["fresh water, a plant first", OpenTable.EAT, FRESH, true],
		["fresh water to drink", OpenTable.DRINK, FRESH, false],
	]:
		life.now["target"] = case[1]
		life.now["water"] = case[2]
		var sight: Array = life._sight()
		var shown: bool = not sight.is_empty() and sight[0] == life._water and sight[1] == "Eau"
		_check("mark, %s" % case[0], shown == case[3])
	life.now["target"] = OpenTable.DRINK
	life.now["water"] = FOUL
	life.now["thirst"] = 0.1
	_check("foul water is not told as drinkable", "repère" in life._need_words(Life.DRINK))
	life.now["water"] = FRESH
	_check("fresh water is", "Tiens" in life._need_words(Life.DRINK))


## Entre deux eaux qui se valent, le repère garde la sienne ; une bien plus proche la remplace.
func _steady(life: Life) -> void:
	var rule: Rule = life._sim
	var first := {"at": Vector2i(60000, 0), "gap": 60.0}
	life._water_gap = INF
	_answer(life, first)
	var turns := 0
	for k in 10:
		var other := {"at": Vector2i(-50000, 100 * k), "gap": 50.0}
		_answer(life, other if k % 2 == 0 else first)
		turns += int(life._water != first["at"])
	_check("the mark keeps its water (%d turns)" % turns, turns == 0)
	_check("and its distance", is_equal_approx(life._water_gap, 60.0))
	_answer(life, {"at": Vector2i(0, 20000), "gap": 20.0})
	_check("a much closer water takes the mark", life._water == Vector2i(0, 20000))
	_check("no answer left", rule.answers.is_empty() and not life._seeking)
	# D'une rive à l'autre d'un lac de 120 m : la plus proche change au milieu, le repère une fois au plus.
	var body: Creature = life.player
	var home := body.motor.position
	life._water_gap = INF
	var shores := [Vector2i(-60000, 0), Vector2i(60000, 0)]
	var changes := -1
	var shown := Vector2i.ZERO
	for x in range(-59, 60):
		body.motor.position = Vector2(x, 0.0)
		var near: Vector2i = shores[0] if x < 0 else shores[1]
		_answer(life, {"at": near, "gap": absf(near.x / 1000.0 - x)})
		changes += int(life._water != shown)
		shown = life._water
	body.motor.position = home
	_check("across a lake, the mark changes shore once (%d)" % changes, changes == 1)
	_check("and ends on the near one", shown == shores[1])


func _answer(life: Life, told: Variant) -> bool:
	life._sim.answers = [null, told]
	life._seeking = true
	var early := life._hear_spring()
	_check_quiet("not heard too early", not early and life._seeking)
	return life._hear_spring()


## La recherche morte avec son fil repart à la seconde suivante.
func _dead_thread(life: Life) -> void:
	var rule: Rule = life._sim
	life._water_sought = false
	life._seeking = false
	var before := rule.asked
	life._look_around()
	life._look_around()
	_check("one search at a time", rule.asked == before + 1 and life._seeking)
	rule.answers = [false]
	_check("a dead thread is no answer", not life._hear_spring() and not life._water_sought)
	life._look_around()
	_check("the search starts again", rule.asked == before + 2 and life._seeking)
	rule.answers = [{"at": Vector2i(9000, 0), "gap": 9.0}]
	_check("and answers", life._hear_spring() and life._water_sought)


## Ce que la règle sait de l'eau douce ne dépend pas de l'instant où le fil répond : la dernière
## réponse tient jusqu'à la suivante, et avant la première on ne propose pas la mer.
func _sea(life: Life) -> void:
	life._water_sought = false
	life._water_gap = INF
	life._seeking = true
	_check("before any answer, the sea waits", life._senses()["spring"])
	_answer(life, {})
	_check("no fresh water known", not life._senses()["spring"])
	life._seeking = true
	_check("nor while looking again", not life._senses()["spring"])
	_answer(life, {"at": Vector2i(9000, 0), "gap": 9.0})
	_check("fresh water known", life._senses()["spring"])
	life.settle()
	life._seeking = true
	_check("still, put down elsewhere", life._senses()["spring"])


## À distance égale, la bouche va du côté du repère ; loin d'un grand corps, elle ne passe pas à
## côté d'une petite eau.
func _heading(life: Life) -> void:
	var ground: Ground = life._world.land.ground
	for turn in 8:
		var side := Vector2.from_angle(turn * TAU / 8.0 + 0.2)
		ground.pools = [[side * 1.6, 0.5, 0.4], [side * -1.6, 0.5, 0.4]]
		for aimed: Vector2 in [side, -side]:
			life._water = Vector2i(aimed * 1600.0)
			life._water_gap = 1.6
			var at: Vector3 = life._table._water_around(Vector2.ZERO, 0.6, 1.5)
			var there := at != Vector3.INF and Vector2(at.x, at.z).dot(aimed) > 0.0
			_check_quiet("the mouth goes to the water of the mark, cap %d" % turn, there)
	life._water_gap = INF
	for turn in 24:
		ground.pools = [[Vector2.from_angle(turn * TAU / 24.0 + 0.13) * 5.9, 0.4, 0.4]]
		var at: Vector3 = life._table._water_around(Vector2.ZERO, 0.6, 6.1)
		_check_quiet("a small water six metres away, cap %d" % turn, at != Vector3.INF)
	_check("the mouth looks the right way", true)


## Le seuil du geste est celui de la règle, demandé au pont.
func _film(life: Life) -> void:
	var ground: Ground = life._world.land.ground
	for film: float in [FILM, 0.1]:
		life._sim.film_depth = film
		for deep: float in [film - 0.005, film + 0.005]:
			ground.pools = [[Vector2.ZERO, 3.0, deep]]
			var found: bool = life._table._water() != Vector3.INF
			_check("%.3f m of water, film %.2f" % [deep, film], found == (deep > film))
	life._sim.film_depth = FILM


## Un corps qui nage au milieu d'une vasque : il ne bouge pas, la touche tenue le fait boire du bout
## du museau, et il ne coule pas.
func _float(number: int, deep: float) -> void:
	var body := await _grown(number)
	var life := _alive(body)
	life._world.land.ground.pools = [[Vector2.ZERO, 2.6, deep]]
	for i in 300:
		_go(body, deep)
	var able: Creature.Motor = body.motor
	var title := "body %d, %.1f m of water" % [number, deep]
	if not able.swimming:
		print("DRINK: %s: it stands" % title)
		_check_quiet("%s: it swims" % title, deep < 1.0)
		_bury(life)
		return
	var steps := {}
	body.fed.connect(func(step: StringName, _at: Vector3) -> void: steps[step] = true)
	life.now["target"] = OpenTable.DRINK
	life.now["water"] = FRESH
	var height := able.height
	var place := able.position
	var sunk := 0.0
	var gap := INF
	var began := INF
	for i in 480:
		life._time += STEP
		body.wish = Vector2.ZERO
		body.wish_speed = 0.0
		life._table.drive(STEP, true, Vector2.ZERO)
		_go(body, deep, false)
		sunk = maxf(sunk, height - able.height)
		if body._feeding != null and body._feeding.mouth_weight > 0.5:
			gap = minf(gap, body.rig.mouth_gap)
		if began == INF and (steps.has(&"lap") or steps.has(&"swallow")):
			began = i * STEP
	var drinks := steps.has(&"lap") or steps.has(&"swallow")
	print(
		(
			"DRINK: %s: %s, mouth %.3f m from the water, %.3f m lower, moved %.2f m"
			% [title, steps.keys(), gap, sunk, able.position.distance_to(place)]
		)
	)
	if number == STILTS:
		_check("%s: no vain gesture" % title, steps.is_empty())
	else:
		_check("%s: the gesture" % title, drinks)
		_check("%s: it drinks after %.2f s" % [title, began], began < SOON)
	_check("%s: it does not sink" % title, sunk < 0.02)
	_check("%s: it does not slide" % title, able.position.distance_to(place) < 0.05)
	_bury(life)


func _go(body: Creature, deep: float, still := true) -> void:
	body.body.set_water(deep)
	body.water_level = 0.0
	body.bed_level = -deep
	if still:
		body.wish = Vector2.ZERO
		body.wish_speed = 0.0
	body.advance(STEP)


func _check(what: String, good: bool) -> void:
	print("DRINK: %s: %s" % [what, "yes" if good else "NO"])
	if not good:
		_bad.append(what)


## Ne parle que si c'est faux.
func _check_quiet(what: String, good: bool) -> void:
	if not good:
		_check(what, false)
