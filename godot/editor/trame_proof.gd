extends Node
## La Trame seule, pour les captures et les essais. Arguments après `--` :
## `--case=open|side|front|one|mouth|refuse|wait|time|lines`, `--budget=<n>`, `--site=<clé>`,
## `--pad` (indications de manette). Sans `--case`, l'écran se joue.

const Trame := preload("res://editor/trame.gd")

var _screen := Trame.new()
var _case := ""


func _ready() -> void:
	var options := {}
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=")
		options[parts[0]] = parts[1] if parts.size() > 1 else ""
	_case = options.get("case", "")
	# Un vécu de cellule : surtout des grains, une Cornue, quelques fuites.
	var life := {"tier": 4, "reserves": 60, "grain_matter": 90, "prey_matter": 10, "retort": true}
	life["fled"] = 3
	if options.has("budget"):
		life["budget"] = int(options["budget"])
	add_child(_screen)
	_screen.composed.connect(_on_composed)
	_screen.cancelled.connect(get_tree().quit)
	var opened := Time.get_ticks_msec()
	_screen.open(life, options.get("site", ""))
	if _case == "time":
		await _settled()
		print("TIME: ouverture %d ms" % (Time.get_ticks_msec() - opened))
	if options.has("pad"):
		_screen.set("_pad", true)
	_play.call_deferred()


func _on_composed(choices: Dictionary) -> void:
	print("TRAME: composed %s" % [choices["bytes"]])
	get_tree().quit()


func _play() -> void:
	if _case == "":
		return
	await _settled()
	if _case == "open":
		_probe()
	if _case == "input":
		await _commands()
		return
	if _case == "perf":
		await _perf()
		return
	if _case == "time" or _case == "lines":
		if _case == "time":
			await _times()
		else:
			await _eye_notches()
		get_tree().quit()
		return
	if _case == "wait":
		# La scène est arrêtée juste après le geste : la goutte d'attente reste à l'écran.
		_screen.select_gesture(Trame.EYES)
		await _frames(120)
		_screen.try_choices({"eyes_size": 160})
		_screen.get("_stage").process_mode = Node.PROCESS_MODE_DISABLED
		return
	var start := Time.get_ticks_msec()
	if _case == "one":
		# Le cran le plus en avant de la ligne du dos : un œil unique.
		_screen.select_gesture(Trame.EYES)
		var line: Dictionary = _screen.get("_lines")[0]
		var last: int = line["positions"].size() - 1
		var place := {}
		for key: String in ["segment", "attach", "angle"]:
			place[key] = line[key][last]
		_screen.try_choices({"eyes": place, "eyes_size": 160})
	elif _case == "side":
		_screen.select_gesture(Trame.EYES)
		_place_eyes("field")
	elif _case == "front":
		_screen.try_choices({"diet": 2})
		_screen.select_gesture(Trame.EYES)
		_place_eyes("overlap")
		_screen.try_choices({"eyes_size": 170})
	elif _case == "mouth":
		_screen.select_gesture(Trame.MOUTH)
		_screen.try_choices({"mouth_size": 140})
		await _frames(60)
		_walk(Vector2.DOWN, 6)
	elif _case == "refuse":
		_screen.select_gesture(Trame.EYES)
		_screen.try_choices({"eyes_size": 140})
		await _settled()
		await _frames(60)
		_screen.try_choices({"eye_pairs": 2})
	await _settled()
	print("TRAME: body ready after %d ms" % (Time.get_ticks_msec() - start))
	print("TRAME: case %s %s, frame %d" % [_case, _screen.choices, Engine.get_process_frames()])
	# Le refus s'efface en quelques secondes : on le redemande pour qu'il soit sur la capture.
	while _case == "refuse":
		await _frames(150)
		_screen.try_choices({"eye_pairs": 2})


## Rejoue les commandes comme un joueur et dit ce qu'elles ont changé.
func _commands() -> void:
	await _tap_pad(JOY_BUTTON_RIGHT_SHOULDER)
	print("INPUT: RB -> geste %d" % _screen.gesture)
	await _tap_pad(JOY_BUTTON_DPAD_RIGHT)
	print("INPUT: croix droite -> bouche %d" % _screen.choices["mouth_size"])
	await _tap_key(KEY_LEFT)
	print("INPUT: fleche gauche -> bouche %d" % _screen.choices["mouth_size"])
	await _tap_key(KEY_E)
	print("INPUT: E bref -> geste %d" % _screen.gesture)
	await _tap_key(KEY_Q)
	print("INPUT: A (azerty) -> geste %d" % _screen.gesture)
	await _frames(90)
	var before: Dictionary = _screen.choices["mouth"]
	await _tap_key(KEY_S)
	print("INPUT: S -> bouche %s -> %s" % [before, _screen.choices["mouth"]])
	await _frames(20)
	before = _screen.choices["mouth"]
	var spots: Array = _screen.call("_spots")
	var here: Vector2 = _screen.call("_placed")
	for spot: Array in spots:
		var gap: float = spot[0].distance_to(here)
		if gap > 30.0 and gap < 70.0:
			_mouse(spot[0], true)
			await _frames(2)
			_mouse(spot[0], false)
			break
	await _frames(2)
	print("INPUT: clic -> bouche %s -> %s" % [before, _screen.choices["mouth"]])
	await _tap_pad(JOY_BUTTON_X)
	print("INPUT: X bref -> %s" % _screen.choices)
	var breathe: Button = _screen.get("_breathe")
	breathe.grab_focus()
	await _frames(2)
	_key(KEY_ENTER, true)
	await _frames(60)
	_key(KEY_ENTER, false)
	print("INPUT: Entree relachee a 1 s, sans sortir")
	await _frames(5)
	_key(KEY_E, true)
	await _frames(200)
	_key(KEY_E, false)
	print("INPUT: E tenu sans effet (l'ecran aurait du se fermer)")


func _tap_pad(button: JoyButton) -> void:
	for down: bool in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = down
		Input.parse_input_event(event)
		await _frames(3)


func _key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = down
	Input.parse_input_event(event)


func _tap_key(code: Key) -> void:
	_key(code, true)
	await _frames(3)
	_key(code, false)
	await _frames(3)


func _mouse(at: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = at
	event.global_position = at
	event.pressed = down
	Input.parse_input_event(event)


## Temps GPU par image, interface affichée puis masquée (le monde seul).
func _perf() -> void:
	var main := get_viewport().get_viewport_rid()
	var world: SubViewport = _screen.get("_stage").get_viewport()
	RenderingServer.viewport_set_measure_render_time(main, true)
	RenderingServer.viewport_set_measure_render_time(world.get_viewport_rid(), true)
	for shown: bool in [true, false, true, false]:
		for child in _screen.get_children():
			if child is Control and not child is SubViewportContainer:
				child.visible = shown
		await _frames(60)
		var ui := 0.0
		var scene := 0.0
		for i in 120:
			await get_tree().process_frame
			ui += RenderingServer.viewport_get_measured_render_time_gpu(main)
			scene += RenderingServer.viewport_get_measured_render_time_gpu(world.get_viewport_rid())
		print("PERF: ui %s, canvas %.2f ms, monde %.2f ms" % [shown, ui / 120.0, scene / 120.0])


## Temps jusqu'au corps à l'écran : premier choix, retour, choix survolé.
func _times() -> void:
	await _frames(30)
	await _timed("premier choix", {"eyes_size": 140})
	await _timed("retour au corps vu", {"eyes_size": 100})
	await _timed("choix deja vu", {"eyes_size": 140})
	if _screen.has_method("prepare"):
		_screen.prepare({"mouth_size": 140})
		await _frames(360)
	await _timed("choix survole", {"mouth_size": 140})


func _timed(title: String, wanted: Dictionary) -> void:
	var stage: Node = _screen.get("_stage")
	var start := Time.get_ticks_usec()
	_screen.try_choices(wanted)
	var called := Time.get_ticks_usec() - start
	var last := Time.get_ticks_usec()
	var longest := 0
	var frames := 0
	while not stage.is_settled():
		await get_tree().process_frame
		frames += 1
		var now := Time.get_ticks_usec()
		longest = maxi(longest, now - last)
		last = now
	var all := (Time.get_ticks_usec() - start) / 1000
	print(
		(
			"TIME: %s %d ms (%d images, appel %d ms, image la plus longue %d ms)"
			% [title, all, frames, called / 1000, longest / 1000]
		)
	)
	await _frames(20)


## Ce que le pont mesure à chaque cran des lignes d'yeux, pour le corps hérité.
func _eye_notches() -> void:
	for line: Dictionary in _screen.get("_lines"):
		if not line["eyes"]:
			continue
		for i in line["positions"].size():
			var place := {}
			for key: String in ["segment", "attach", "angle"]:
				place[key] = line[key][i]
			var wanted: Dictionary = _screen.choices.duplicate()
			wanted["eyes"] = place
			var made: Dictionary = _screen.call("_compose", wanted)
			if made.is_empty():
				continue
			var senses: Dictionary = made["capabilities"]["senses"]
			print(
				(
					"NOTCH: kind %d %s -> champ %d deux %d nuit %.2f"
					% [
						line["kind"],
						place,
						roundi(rad_to_deg(senses["field"])),
						roundi(rad_to_deg(senses["overlap"])),
						senses["night"]
					]
				)
			)


## Essaie tous les crans des lignes d'yeux et garde celui qui donne le plus de `sense`.
func _place_eyes(sense: String) -> void:
	var best := {}
	var most := -1.0
	var tried := 0
	var refused := 0
	for line: Dictionary in _screen.get("_lines"):
		if not line["eyes"]:
			continue
		for i in line["positions"].size():
			var place := {}
			for key: String in ["segment", "attach", "angle"]:
				place[key] = line[key][i]
			var wanted: Dictionary = _screen.choices.duplicate()
			wanted["eyes"] = place
			var made: Dictionary = _screen.call("_compose", wanted)
			tried += 1
			if made.is_empty():
				refused += 1
				continue
			var senses: Dictionary = made["capabilities"]["senses"]
			if senses[sense] > most:
				most = senses[sense]
				best = place
	print("TRAME: %d places, %d refused" % [tried, refused])
	print("TRAME: best %s %.0f deg at %s" % [sense, rad_to_deg(most), best])
	_screen.try_choices({"eyes": best})


## Ce que le pont répond, pour le rapport.
func _probe() -> void:
	var bridge: RefCounted = ClassDB.instantiate("PropaguleBridge")
	bridge.start_game({})
	var life: Dictionary = bridge.call("cell_life")
	print("PROBE: cell_life %s" % life)
	if life.is_empty():
		return
	var budget: int = ClassDB.class_call_static("TrameSim", "budget", life)
	var lean: Dictionary = ClassDB.class_call_static("TrameSim", "leanings", life)
	var big := {"diet": 2, "mouth_size": 160, "eyes_size": 200, "eye_pairs": 2}
	var price: int = ClassDB.class_call_static("TrameSim", "price", lean, "brine", big)
	var upkeep: int = ClassDB.class_call_static("TrameSim", "upkeep", lean, big)
	var fits: bool = ClassDB.class_call_static("TrameSim", "accept", budget, price)
	print("PROBE: budget %d, leanings %s" % [budget, lean])
	var methods: Array[String] = []
	for method in ["budget", "leanings", "price", "upkeep", "accept", "sharpen", "spare"]:
		methods.append("%s %s" % [method, ClassDB.class_has_method("TrameSim", method)])
	print("PROBE: %s" % ", ".join(methods))
	print("PROBE: price %d, upkeep %d, accept %s" % [price, upkeep, fits])
	var made: Dictionary = _screen.call("_compose", big)
	var senses: Dictionary = made["capabilities"]["senses"]
	var sharp: Dictionary = ClassDB.class_call_static("TrameSim", "sharpen", lean, senses)
	print("PROBE: sharpen %s" % sharp)


func _walk(way: Vector2, steps: int) -> void:
	for i in steps:
		_screen.nudge(way)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


## La peau pousse dans un fil : on l'attend avant de poser.
func _settled() -> void:
	var stage: Node = _screen.get("_stage")
	while not stage.is_settled():
		await get_tree().process_frame
