extends SceneTree
## Preuve du vol et de la plongée dans le monde ouvert, par de vraies touches :
##
##   godot --path godot --script res://world/open_moves_proof.gd -- --moves=… --out=<dossier>
##
## `wings` : un corps à voiles décolle, plane, se pose, pique au sol, et sa vie est quittée puis
## reprise en l'air. `bare` : un corps sans voiles ne vole pas et n'en voit pas la touche ; il
## plonge, sa vie est quittée puis reprise sous l'eau, il se noie presque. `far` : la toile
## à travers un recentrage. Rend `MOVES: PASS` ; un contrôle qui n'a pas pu se faire est un échec,
## avec sa raison. La vie d'essai est `RECORD`, jamais une partie de joueur.

const Tour := preload("res://world/open_tour.gd")
const WORLD := "res://world/open_world.tscn"
const RECORD := "user://essai-vol.sav.monde"
## Leçons réservées aux corps à voiles.
const AIR_LESSONS: Array[String] = ["wings", "sail", "flap", "glide", "stoop", "spent"]
## Événements de la vie : mort, mort rattrapée, chute qui blesse.
const HARM: Array[int] = [9, 11, 12]
const PATIENCE := 200.0
## Profondeur cherchée pour plonger (m).
const DEEP := 5.0
## Eau assez large pour y tourner : profondeur gardée (m) à ce rayon (m).
const WIDE := 3.0
const ROOM := 35.0
## Relevés de la toile demandés avant puis après le recentrage.
const READINGS := 30
## Sol sec et uni demandé sous ce vol, la limite de recentrage au milieu (m).
const FLIGHT := 200.0

var _open_world: Variant
var _options := {}
var _out := ""
var _bad: Array[String] = []
var _held := {}
## Relevé à chaque image.
var _lessons := {}
var _flew := false
var _airborne := false
## Souffle à l'instant de l'envol.
var _breath_off := 0.0
var _highest := 0.0
var _least_lungs := 1.0
var _pressed_by := {}


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=")
		_options[parts[0]] = parts[1] if parts.size() > 1 else ""
	_out = _options.get("out", "")
	if _out.is_empty():
		print("MOVES: FAIL no --out=<folder>")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(_out)
	_open_world = load("res://world/open_world.gd")
	process_frame.connect(_watch)
	_run.call_deferred()


func _run() -> void:
	var asked := str(_options.get("moves", ""))
	match asked:
		"wings":
			await _wings()
		"bare":
			await _bare()
		"far":
			await _far()
		_:
			_check("unknown mode '%s', nothing was tried" % asked, false)
	_let_go()
	print("MOVES: %s" % ("PASS" if _bad.is_empty() else "FAIL " + ", ".join(_bad)))
	quit()


# --- Un corps à voiles ---


func _wings() -> void:
	_new_life(CreatureBody.sample(3))
	var world := await _enter()
	_check("this body has sails", _motor().flight != "None")
	# Il a déjà mangé : tant que le repère montre une plante, l'envol ne s'apprend pas.
	world._life._lead = &""
	await _runway(world)
	await _until(func() -> bool: return _lessons.has("wings") or _lessons.has("sail"), 20.0)
	_check("the take-off key is shown", _lessons.has("wings") or _lessons.has("sail"))
	await _shot("touche-envol")
	await _take_off(12.0)
	_check("it flies (%.1f m up)" % _highest, _flew and _highest > 3.0)
	var least: float = _motor().breath
	if _able_to("flapping costs breath", _motor().flying, "it is not flying"):
		var told := "flapping costs breath (%.2f, %.2f at take-off)" % [least, _breath_off]
		_check(told, least < _breath_off - 0.01)
	await _shot("vol")
	_let_go()
	least = _motor().breath
	await _wait(2.5)
	if _able_to("gliding gives it back", _motor().flying, "it has already landed"):
		_check(
			"gliding gives it back (%.2f to %.2f)" % [least, _motor().breath],
			_motor().breath > least
		)
	var heard := _harm(world)
	await _until(func() -> bool: return not _motor().flying, 60.0)
	await _wait(1.0)
	_check("left alone, it lands unhurt", not _motor().flying and _harm(world) == heard)
	await _stoop(world)
	world._life._sim.call("refill")
	await _runway(world)
	await _wait(1.0)
	await _take_off(9.0)
	_check("left in the air (%.1f m)" % _motor().altitude, _motor().flying)
	await _leave_and_return(world, 80.0)
	print("MOVES: (not a check) beasts pressing a flying body: %s" % _pressed_by)


## Pique jusqu'au sol.
func _stoop(world: Node3D) -> void:
	var what := "a stoop into the ground hurts"
	await _runway(world)
	await _take_off(18.0)
	if not _able_to(what, _motor().flying, "it did not take off again"):
		return
	var heard := _harm(world)
	var from: float = _motor().altitude
	_up("creature_jump")
	_down("creature_crouch")
	await _until(func() -> bool: return not _motor().flying, 30.0)
	var wet: bool = _motor().swimming or _motor().under
	_let_go()
	if not _able_to(what, not _motor().flying, "still in the air after 30 s"):
		return
	await _wait(1.0)
	print("MOVES: after the stoop %s, wounded %s" % [world._life.heard, world._life.now["wounded"]])
	if _able_to(what, not wet, "it ended in water"):
		_check("%s (from %.1f m)" % [what, from], _harm(world) > heard)


## Court, bondit, bat des ailes jusqu'à cette hauteur.
func _take_off(most: float) -> void:
	_highest = 0.0
	_flew = false
	for attempt in 3:
		_down("swim_up")
		_down("creature_run")
		await _wait(2.0)
		_down("creature_jump")
		await _until(func() -> bool: return _motor().altitude > most, 9.0)
		if _motor().flying:
			return
		_let_go()
		await _wait(1.0)


# --- Un corps sans voiles ---


func _bare() -> void:
	_new_life(CreatureBody.sample(4))
	var world := await _enter()
	_check("this body has no sails", _motor().flight == "None")
	await _runway(world)
	await _wait(12.0)
	_down("swim_up")
	_down("creature_run")
	await _wait(2.0)
	_down("creature_jump")
	await _wait(3.0)
	_let_go()
	_check("it never flies", not _flew)
	var shown := AIR_LESSONS.filter(func(lesson: String) -> bool: return _lessons.has(lesson))
	_check("and never sees the key", shown.is_empty())
	# Assoiffé, l'invite dirait « Boire » avant « Plonger ».
	world._life._sim.call("refill")
	world._life._lead = &""
	if not await _to_deep_water(world):
		_check("deep water on this map", false)
		return
	await _until(func() -> bool: return _lessons.has("dive"), 15.0)
	_check("the diving key is shown", _motor().swimming and _lessons.has("dive"))
	await _shot("touche-plonger")
	_down("creature_crouch")
	_down("swim_up")
	await _wait(3.0)
	_check("it dives", _motor().under)
	_check("its air goes down (%.2f)" % _least_lungs, _least_lungs < 1.0)
	_check("the way up is shown", _lessons.has("under"))
	var eye: Vector3 = world.land.walker.camera.global_position
	var top := _level(world)
	_check("the eye is in the water (%.1f m under)" % (top - eye.y), eye.y < top)
	await _shot("sous-l-eau")
	world = await _leave_and_return(world, 10.0)
	_check("back at the surface", _motor().swimming and not _motor().under)
	var gap := absf(_motor().height + _motor().draft - _level(world))
	_check("at its level (%.2f m off)" % gap, gap < 0.3)
	_check("with air", _motor().lungs > 0.9 and _motor().breath > 0.5)
	# La première mort est offerte : seul le mal compté la montre.
	var heard := _harm(world)
	var drowning := await _swim_round(world, 100.0)
	_let_go()
	if not _able_to("it recovers", drowning, "it never began to drown"):
		return
	_check("it began to drown unhurt", _harm(world) == heard)
	await _shot("noyade")
	await _until(func() -> bool: return float(world._life.now["drowning"]) <= 0.0, 30.0)
	var saved: bool = world._life.now["drowning"] <= 0.0 and not world._life.now["over"]
	_check("still, it recovers", saved and _harm(world) == heard)


## Nage en carré, une touche après l'autre, jusqu'à se noyer pour un cinquième. Vrai s'il en est là.
func _swim_round(world: Node3D, patience: float) -> bool:
	const SIDES: Array[String] = ["swim_up", "swim_left", "swim_down", "swim_right"]
	var from: Vector2i = world.place_mm()
	var since := Time.get_ticks_msec()
	var widest := 0.0
	var side := 0
	_down("creature_run")
	while Time.get_ticks_msec() - since < patience * 1000.0:
		_down(SIDES[side])
		var turn := Time.get_ticks_msec()
		while Time.get_ticks_msec() - turn < 3000:
			await process_frame
			widest = maxf(widest, Vector2(world.place_mm() - from).length() / 1000.0)
			if not _motor().swimming:
				_check("it stays in deep water (left it %.0f m away)" % widest, false)
				return false
			if float(world._life.now["drowning"]) > 0.2:
				print("MOVES: swam round within %.0f m" % widest)
				_check("out of breath, it drowns", true)
				return true
		_up(SIDES[side])
		side = (side + 1) % SIDES.size()
	_check("out of breath, it drowns (breath %.2f)" % _motor().breath, false)
	return false


## Profonde tout autour, à la moitié du rayon comme au bord.
func _is_wide(source: RefCounted, at: Vector2i, level: float) -> bool:
	for reach: float in [ROOM * 0.5, ROOM]:
		for k in 12:
			var spot := at + Vector2i(Vector2.from_angle(TAU * k / 12.0) * reach * 1000.0)
			if level - source.call("height_mm", spot.x, spot.y) / 1000.0 < WIDE:
				return false
	return true


## Pose le corps sur le lac profond et large le plus proche de la naissance.
func _to_deep_water(world: Node3D) -> bool:
	var source: RefCounted = world.land.ground.source
	var home: Vector2i = source.call("home_mm", world._site)
	var found: Array = []
	for lake: Dictionary in source.call("lakes"):
		var step := Vector2i.ONE * maxi(1, maxi(lake["size"].x, lake["size"].y) / 14)
		var best := DEEP
		var spot := Vector2i.MAX
		for y in range(0, lake["size"].y, step.y):
			for x in range(0, lake["size"].x, step.x):
				var at: Vector2i = (Vector2i(lake["corner"]) + Vector2i(x, y)) * 48000
				var depth: float = lake["level"] - source.call("height_mm", at.x, at.y) / 1000.0
				if depth > best and _is_wide(source, at, lake["level"]):
					best = depth
					spot = at
		if spot != Vector2i.MAX:
			found.append([Vector2(spot - home).length() / 1000.0, spot, best])
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for place: Array in found.slice(0, 5):
		print("MOVES: water %.0f m away, %.1f m deep" % [place[0], place[2]])
		await world.travel(Vector2(place[1]) / 1000.0, 0.0)
		await _wait(1.0)
		if _motor().swimming and _level(world) - _bed(world) > 3.0:
			return true
	return false


func _level(world: Node3D) -> float:
	var at: Vector2 = _motor().position
	return maxf(world.land.water_level(at.y), world._lakes.level_at(at))


func _bed(world: Node3D) -> float:
	return world.land.ground.height(_motor().position.x, _motor().position.y)


# --- La toile à travers un recentrage ---


func _far() -> void:
	_new_life(CreatureBody.sample(3))
	var world := await _enter()
	var room := await _near_the_edge(world)
	var close := room > 45.0 and room < 160.0
	if not _able_to("the sail through a move", close, "the edge is %.0f m away" % room):
		return
	await _wait(2.0)
	var began: int = world.moves
	await _take_off(6.0)
	if not _able_to("the sail through a move of the origin", _motor().flying, "no take-off"):
		return
	var worst := {}
	var after := {}
	# Relevés de vraie toile : sans elle, `veil_faults` rend des zéros.
	var real := [0, 0]
	var since := Time.get_ticks_msec()
	var left := 40
	var height: float = _motor().height
	var flew := true
	var told := 0
	while left > 0 and Time.get_ticks_msec() - since < 220000:
		# Il bat jusqu'au tiers du souffle, puis plane jusqu'à l'avoir refait, sans se poser.
		if _motor().breath < 0.3 and _motor().altitude > 12.0:
			_up("creature_jump")
		elif _motor().breath > 0.7 or _motor().altitude < 9.0:
			_down("creature_jump")
		var moved: bool = world.moves > began
		var seen := after if moved else worst
		if _has_sail(world):
			real[int(moved)] += 1
			var faults: Dictionary = world.player.veil_faults()
			for key: String in faults:
				seen[key] = maxf(seen.get(key, 0.0), faults[key])
		if moved:
			if left == 40:
				# Posé avant, c'est ce pilote ; posé par le recentrage, c'est le jeu.
				_able_to("in flight when the origin moves", flew, "it had landed before")
				_check("the move leaves it in flight", _motor().flying)
				_tell("just after the move")
				var jump := absf(_motor().height - height)
				_check("at the same height (%.2f m)" % jump, jump < 1.5)
				# Un saut de plus de 1,5 m, et la toile renaît à plat (`VeilCloth.aim`).
				var leap := 0.0
				for one: RefCounted in world.player._veils.cloths:
					leap = maxf(leap, one._jump.length())
				_check("the sail is not reborn (%.2f m)" % leap, leap < 1.5)
				await _shot("toile-apres")
			left -= 1
		elif Time.get_ticks_msec() - since > told * 1000 or _motor().flying != flew:
			told += int(_motor().flying == flew)
			_tell("%d s" % ((Time.get_ticks_msec() - since) / 1000))
		height = _motor().height
		flew = _motor().flying
		await process_frame
	_check("in flight 40 frames later (%.1f m up)" % _motor().altitude, _motor().flying)
	print("MOVES: sail faults before %s, after %s, readings %s" % [worst, after, real])
	if not _able_to("the sail holds", world.moves > began, "the origin never moved"):
		return
	_check("a real sail before (%d readings)" % real[0], real[0] >= READINGS)
	_check("and after (%d of 40)" % real[1], real[1] >= READINGS)
	for key: String in after:
		var usual: float = worst.get(key, 0.0)
		_check("sail, %s" % key, after[key] <= usual * 1.5 + 0.02)


## Pose le corps devant une limite de recentrage, face à elle, et compte l'origine un pas derrière :
## c'est ensuite le jeu, et lui seul, qui la bouge. Un vol ne dure pas les centaines de mètres qu'il
## faudrait depuis un plat pris au hasard. Rend la distance à cette limite (m) ; `INF` si aucun sol
## sec et uni n'y mène.
func _near_the_edge(world: Node3D) -> float:
	var source: RefCounted = world.land.ground.source
	var here := Vector2(world.place_mm()) / 1000.0
	var line: Dictionary = Tour.crossing(source, here, world.STEP, world.LEASH, FLIGHT)
	if line.is_empty():
		return INF
	var way: Vector2 = line["way"]
	await world.travel(line["at"], atan2(way.x, way.y))
	world.shift_origin(Vector2i(-way))
	var room: float = world.LEASH - (_motor().position as Vector2).dot(way)
	print("MOVES: from %s towards %s, the edge is %.0f m away" % [line["at"], way, room])
	return room


func _tell(when: String) -> void:
	var able := _motor()
	print(
		(
			"MOVES: %s: at %s, %.1f m up, breath %.2f, flying %s"
			% [when, current_scene.place_mm(), able.altitude, able.breath, able.flying]
		)
	)


# --- Une vie d'essai ---


func _new_life(recipe: PackedByteArray) -> void:
	# Le monde qu'on quitte s'écrit en partant : il passerait par-dessus la vie neuve.
	if current_scene != null and current_scene.get("is_open") == true:
		current_scene.is_open = false
	for end: String in ["", ".bak", ".bak2"]:
		if FileAccess.file_exists(RECORD + end):
			DirAccess.remove_absolute(RECORD + end)
	var body := Marshalls.raw_to_base64(recipe)
	(
		_open_world
		. book(RECORD)
		. write(
			{
				"age": _open_world.AGE,
				"version": _open_world.SAVE_VERSION,
				"seed": str(_options.get("seed", "1")),
				"site": str(_options.get("site", _open_world.HOME)),
				"lineage": 0,
				"temper": 1,
				"cell": "",
				"born": body,
				"body": body,
				"trame": {},
			}
		)
	)


func _enter() -> Node3D:
	# Le numéro, pas le nœud : la scène quittée est libérée pendant l'attente.
	var before := current_scene.get_instance_id() if current_scene != null else 0
	_open_world.launch = {"record": RECORD}
	change_scene_to_file(WORLD)
	await _until(
		func() -> bool:
			return (
				current_scene != null
				and current_scene.get_instance_id() != before
				and current_scene.get("is_open") == true
			),
		PATIENCE
	)
	print("MOVES: in the world at %s" % current_scene.place_mm())
	return current_scene


## Quitte la partie sans prévenir, comme par Échap, et la reprend.
func _leave_and_return(world: Node3D, near: float) -> Node3D:
	var left: Vector2i = world.place_mm()
	var hunger: float = world._life.now["hunger"]
	_let_go()
	var back := await _enter()
	for i in 10:
		await _wait(0.5)
	var gap := Vector2(back.place_mm() - left).length() / 1000.0
	_check("back near there (%.1f m)" % gap, gap < near)
	_check("alive and unhurt", _harm(back) == 0 and not back._life.now["over"])
	_check("not in the air", _motor().air == 0)
	_check("as hungry", absf(back._life.now["hunger"] - hunger) < 0.05)
	await _shot("reprise-" + str(_options["moves"]))
	return back


## Un plat de 120 m, le corps reposé.
func _runway(world: Node3D) -> void:
	var places: Dictionary = world.land.ground.source.call("slope_places", 1500.0)
	if not _able_to("a flat runway", places.has("flat"), "none within 1500 m"):
		return
	var flat: Dictionary = places["flat"]
	var course := Vector2.from_angle(flat["course"])
	await world.travel(flat["at"], atan2(course.x, course.y))


## Toutes les étoffes sont calculées.
func _has_sail(world: Node3D) -> bool:
	var cloths: Array = world.player._veils.cloths
	return not cloths.is_empty() and cloths.all(func(one: RefCounted) -> bool: return one._born)


func _harm(world: Node3D) -> int:
	var sum := 0
	for kind in HARM:
		sum += world._life.heard.get(kind, 0)
	return sum


func _motor() -> RefCounted:
	return current_scene.player.motor


func _watch() -> void:
	var world := current_scene
	if world == null or world.get("is_open") != true:
		return
	# Seulement celles qui ont été vues ou dites.
	for lesson: String in world._moves.taught:
		_lessons[lesson] = true
	var able := _motor()
	if able.flying and not _airborne:
		_breath_off = able.breath
	_airborne = able.flying
	_least_lungs = minf(_least_lungs, able.lungs)
	if not able.flying:
		return
	_flew = true
	_highest = maxf(_highest, able.altitude)
	for id: int in world._herds._beasts:
		var beast: RefCounted = world._herds._beasts[id]
		if int(beast.told.get("posture", 0)) >= 5:
			_pressed_by[id] = snappedf(able.altitude, 0.1)


# --- Mains ---


func _down(action: String) -> void:
	if not _held.has(action):
		_held[action] = true
		_send(action, true)


func _up(action: String) -> void:
	if _held.erase(action):
		_send(action, false)


func _let_go() -> void:
	for action: String in _held.keys():
		_up(action)


func _send(action: String, down: bool) -> void:
	for bound: InputEvent in InputMap.action_get_events(action):
		if bound is InputEventKey:
			var event: InputEventKey = bound.duplicate()
			event.pressed = down
			Input.parse_input_event(event)
			return


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func _until(done: Callable, patience: float) -> void:
	var since := Time.get_ticks_msec()
	while not done.call() and Time.get_ticks_msec() - since < patience * 1000.0:
		await process_frame


func _shot(title: String) -> void:
	if DisplayServer.get_name() == "headless":
		print("MOVES: no picture '%s' without a window" % title)
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_out.path_join(title + ".png"))


## Faux, et un échec avec sa raison, quand ce contrôle ne peut pas se faire.
func _able_to(what: String, possible: bool, reason: String) -> bool:
	if not possible:
		_check("%s: could not be tried, %s" % [what, reason], false)
	return possible


func _check(what: String, good: bool) -> void:
	print("MOVES: %s: %s" % [what, "yes" if good else "NO"])
	if not good:
		_bad.append(what)
