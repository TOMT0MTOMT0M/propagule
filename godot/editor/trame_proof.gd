extends Node
## La Trame seule, pour les captures et les essais. Arguments après `--` :
## `--case=open|side|front|one|mouth|refuse|wait|input|perf|time|lines|setup|build|steps`,
## `stranger` (une clé inconnue, refusée et dite ; rend PASS ou FAIL),
## `head` (choisir sa tête, spec 052 ; rend PASS ou FAIL), `crowns` (l'onglet « Tête », une image par
## tête de chaque régime, dans `--out`),
## `gape` (une bouche ne se paie que jusqu'où la tête la montre ; rend PASS ou FAIL),
## `heads`, `frame` (os et chair : temps et images), `choices` (touches des deux premiers temps),
## `coats` (planches de robes), `flesh` (délai d'une chair neuve ; `--noahead` : sans préparation),
## `--family=0..3` (lignée héritée),
## `--nointro`, `--out=<dossier>`, `--budget=<n>`, `--site=<clé>`,
## `--pad` (indications de manette). Sans `--case`, l'écran se joue.

## Ne vient jamais : ce qui l'attend s'arrête là.
signal stopped

const Trame := preload("res://editor/trame.gd")
const CellRecipe := preload("res://editor/recipe.gd")
const Steps := preload("res://editor/trame_steps.gd")
const Words := preload("res://editor/trame_words.gd")
const Rules := preload("res://editor/trame_rules.gd")
## Au-delà, ce qu'on attend ne viendra plus (ms, à l'horloge) : la preuve échoue et dit quoi.
const WAIT_MS := 300000
## Une étoffe où de grands yeux, une grande bouche et l'autre régime ne tiennent pas ensemble.
const TIGHT := 100

var _screen := Trame.new()
var _case := ""
var _out := ""
var _tag := ""
var _padded := false
var _ahead := true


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
	_screen.intro = not options.has("nointro")
	_ahead = not options.has("noahead")
	_out = options.get("out", "")
	if _out != "" and get_window().size.x > 1900:
		get_window().borderless = true
		get_window().size = Vector2i(1920, 1080)
	_tag = options.get("family", "")
	_padded = options.has("pad")
	if options.has("family"):
		life["cell"] = _cell_of(int(options["family"]))
	print("TRAME: case %s, window %s" % [_case, get_window().size])
	add_child(_screen)
	_screen.composed.connect(_on_composed)
	_screen.cancelled.connect(get_tree().quit)
	var opened := Time.get_ticks_msec()
	_screen.get("_stage").ahead = _ahead
	_screen.open(life, options.get("site", ""))
	if _case == "build" or _case == "steps":
		if options.has("pad"):
			_screen.set("_pad", true)
		await _film(opened)
		get_tree().quit()
		return
	if _case == "time":
		var stage: Node = _screen.get("_stage")
		# La construction d'ouverture, ou sinon le premier corps posé (l'ébauche).
		await _until("a first image", func() -> bool: return stage.player or stage.shows_build())
		print("TIME: premiere image du corps %d ms" % (Time.get_ticks_msec() - opened))
		await _settled()
		print("TIME: ouverture %d ms" % (Time.get_ticks_msec() - opened))
	if options.has("pad"):
		_screen.set("_pad", true)
	print("TRAME: screen open after %d ms" % (Time.get_ticks_msec() - opened))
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
		await _frames(300)
		var stage: Node = _screen.get("_stage")
		var camera: Camera3D = stage.camera
		var points: PackedVector3Array = stage.call("_outline", false, false)
		var box := Rect2(camera.unproject_position(points[0]), Vector2.ZERO)
		for i in points.size():
			var at := camera.unproject_position(points[i])
			box = box.expand(at)
			if at.x < 700.0 or at.x > 1350.0 or at.y < 250.0:
				print("FRAME: point %d of %d at %s world %s" % [i, points.size(), at, points[i]])
		print("FRAME: box %s far %.2f span %.2f" % [box, stage.get("_far"), stage.get("_span")])
	if _case == "setup":
		await _setup_parts()
		get_tree().quit()
		return
	if _case == "input":
		await _commands()
		return
	if (
		_case
		in [
			"perf",
			"heads",
			"frame",
			"choices",
			"coats",
			"flesh",
			"stranger",
			"head",
			"crowns",
			"gape"
		]
	):
		await _measured_or_shown()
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
		_screen.try_choices({"eyes_size": 130})
		_screen.get("_stage").process_mode = Node.PROCESS_MODE_DISABLED
		return
	var start := Time.get_ticks_msec()
	if _case == "one":
		# Le cran le plus en avant de la ligne du dos : un œil unique, en plus de la paire.
		_screen.select_gesture(Trame.EYES)
		var line: Dictionary = _screen.get("_lines")[0]
		var last: int = line["positions"].size() - 1
		var place := {}
		for key: String in ["segment", "attach", "angle"]:
			place[key] = line[key][last]
		_screen.try_choices({"eye_pairs": 2, "eyes": place, "eyes_size": 120})
	elif _case == "side":
		_screen.select_gesture(Trame.EYES)
		_place_eyes("field")
	elif _case == "front":
		_screen.try_choices({"diet": 2})
		_screen.select_gesture(Trame.EYES)
		_place_eyes("overlap")
		_screen.try_choices({"eyes_size": 120})
	elif _case == "mouth":
		_screen.select_gesture(Trame.MOUTH)
		_screen.try_choices({"mouth_size": 140})
		await _frames(60)
		_walk(Vector2.DOWN, 6)
	elif _case == "refuse":
		_screen.select_gesture(Trame.EYES)
		_screen.try_choices({"eyes_size": 130, "mouth_size": 160})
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


## `build` : les os à l'ouverture ; `steps` : les quatre temps, le retour, puis « Inspirer » tenu.
## Images dans `--out=<dossier>`.
func _film(opened: int) -> void:
	var stage: Node = _screen.get("_stage")
	DirAccess.make_dir_recursive_absolute(_out)
	var built := func() -> bool: return stage.building != null and stage.building.visible
	await _until("the opening build", built)
	print("FILM: first body image after %d ms" % (Time.get_ticks_msec() - opened))
	if _case == "build":
		var begun := Time.get_ticks_msec()
		for i in 5:
			await _seconds(i * 0.35 - (Time.get_ticks_msec() - begun) / 1000.0)
			print("FILM: image %d, t %.2f" % [i, stage.building.t])
			await _snap("os_%d" % i)
		return
	for step: int in [Steps.SKELETON, Steps.FLESH, Steps.FACE, Steps.COAT, Steps.FACE]:
		await _shoot_step(step)
	for step: int in [Steps.FLESH, Steps.SKELETON]:
		_screen.go_to(step)
		await _seconds(0.3)
		await _snap("retour_%d_en_cours" % (step + 1))
		await _shoot_step(step)
	_screen.go_to(Steps.COAT)
	await _seconds(1.0)
	_screen.composed.disconnect(_on_composed)
	var done := [false]
	_screen.composed.connect(func(_c: Dictionary) -> void: done[0] = true)
	_screen.call("_begin", "button")
	var start := Time.get_ticks_msec()
	await _seconds(1.5)
	await _snap("tenu")
	await _until("the composed body", func() -> bool: return done[0])
	print("FILM: composed after %d ms" % (Time.get_ticks_msec() - start))


func _shoot_step(step: int) -> void:
	_screen.go_to(step)
	await _still()
	await _settled()
	await _seconds(1.0)
	await _snap("temps_%d" % (step + 1))


func _seconds(time: float) -> void:
	await get_tree().create_timer(maxf(time, 0.01)).timeout


func _snap(title: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_out.path_join(title + ".png"))


func _measured_or_shown() -> void:
	if _case == "perf":
		await _perf()
		return
	if _case == "heads":
		await _heads()
	elif _case == "frame":
		await _frame_choices()
	elif _case == "coats":
		await _coats()
	elif _case == "flesh":
		await _new_flesh()
	elif _case == "stranger":
		await _stranger()
	elif _case == "head":
		await _head()
	elif _case == "crowns":
		await _crowns()
	elif _case == "gape":
		await _mouth_cap()
	else:
		await _frame_keys()
	get_tree().quit()


## Une image par teinte, puis par motif sur le même sable : même corps, même lumière.
func _coats() -> void:
	DirAccess.make_dir_recursive_absolute(_out)
	for step in [Steps.FLESH, Steps.FACE, Steps.COAT]:
		_screen.go_to(step)
		await _still()
		await _settled()
	var panel: Node = _screen.get("_coat")
	_screen.set("_spun", true)
	# Le corps seul : les cartes le cacheraient dans une petite fenêtre.
	for card: String in ["_left", "_right", "_bottom", "_strip", "_caption"]:
		(_screen.get(card) as CanvasItem).visible = false
	for row: Array in [["tint", {}], ["pattern", {"tint": 1}]]:
		for value: int in range(1, panel.Robe.count(row[0]) + 1):
			var robe: Dictionary = row[1].duplicate()
			robe[row[0]] = value
			panel.try_robe(panel.Robe.clean(robe))
			await _settled()
			await _seconds(1.0)
			print("COAT: %s %d" % [row[0], value])
			await _snap("%s_%d" % [row[0], value])


## Une chair neuve à la pose, comme un joueur qui lit avant de cliquer : le délai jusqu'au corps
## vivant et la plus longue image.
func _new_flesh() -> void:
	_screen.go_to(Steps.FLESH)
	await _still()
	await _settled()
	for wanted: Dictionary in [{"brawn": 1}, {"flesh": 1}, {"brawn": 3}]:
		await _seconds(14.0)
		await _timed("chair %s" % wanted, wanted)


## Rejoue les commandes comme un joueur et dit ce qu'elles ont changé.
func _commands() -> void:
	for i in 2:
		await _tap_pad(JOY_BUTTON_RIGHT_SHOULDER)
		print("INPUT: RB -> temps %d" % _screen.step)
	while _screen.gesture != Trame.MOUTH:
		await _tap_pad(JOY_BUTTON_Y)
		print("INPUT: Y -> geste %d" % _screen.gesture)
	await _tap_pad(JOY_BUTTON_DPAD_RIGHT)
	print("INPUT: croix droite -> bouche %d" % _screen.choices["mouth_size"])
	await _aids("aide_manette")
	await _tap_key(KEY_LEFT)
	print("INPUT: fleche gauche -> bouche %d" % _screen.choices["mouth_size"])
	await _aids("aide_clavier")
	await _tap_key(KEY_E)
	print("INPUT: E -> temps %d" % _screen.step)
	await _tap_key(KEY_Q)
	print("INPUT: A (azerty) -> temps %d" % _screen.step)
	await _tap_key(KEY_ESCAPE)
	print("INPUT: Echap -> temps %d" % _screen.step)
	await _tap_pad(JOY_BUTTON_RIGHT_SHOULDER)
	_screen.select_gesture(Trame.MOUTH)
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
	await _pad_places()
	await _tap_pad(JOY_BUTTON_X)
	print("INPUT: X bref -> %s" % _screen.choices)
	_screen.go_to(Steps.COAT)
	var breathe: Button = _screen.get("_breathe")
	await _frames(2)
	breathe.grab_focus()
	await _frames(2)
	_key(KEY_ENTER, true)
	await _frames(60)
	_key(KEY_ENTER, false)
	print("INPUT: Entree relachee a 1 s, sans sortir")
	await _frames(5)
	# Avec `--pad`, on sort à la manette ; sinon au clavier.
	if _padded:
		await _pad_breathes()
		return
	_key(KEY_E, true)
	await _frames(200)
	_key(KEY_E, false)
	print("INPUT: E tenu sans effet (l'ecran aurait du se fermer)")
	await _pad_breathes()


## Les os et la chair : chaque choix chronométré, puis les paires à comparer en image.
func _frame_choices() -> void:
	DirAccess.make_dir_recursive_absolute(_out)
	await _seconds(2.5)
	await _snap("os_herite")
	for wanted: Dictionary in [
		{"size": 1}, {"legs": 1}, {"size": 3, "legs": 0}, {"legs": 3}, {"size": 0}, {"legs": 0}
	]:
		await _timed_bones(wanted)
	for shape: Array in [["os_petit_court", 1, 1], ["os_grand_long", 3, 3]]:
		_press("legs", shape[2])
		_press("size", shape[1])
		await _seconds(2.5)
		await _snap(shape[0])
	_screen.revert()
	_screen.go_to(Steps.FLESH)
	await _still()
	await _settled()
	await _seconds(1.0)
	await _snap("chair_heritee")
	for shape: Array in [["chair_fine_seche", 1, 1], ["chair_forte_ronde", 3, 3]]:
		await _timed(shape[0], {"brawn": shape[1], "flesh": shape[2]})
		_press("brawn", shape[1])
		await _seconds(1.0)
		await _snap(shape[0])
	_screen.try_choices({"size": 3})
	var chip: Button = _screen.get("_frames")[1].get("_chips")["brawn"][3]
	_screen.revert()
	await _settled()
	# Grand et longues : il ne reste pas de quoi payer des muscles forts.
	_screen.go_to(Steps.SKELETON)
	await _seconds(1.0)
	_screen.try_choices({"size": 3, "legs": 3})
	_screen.go_to(Steps.FLESH)
	await _still()
	await _settled()
	await _seconds(1.0)
	chip.grab_focus()
	print("FRAME: refuse -> accepte %s" % _screen.try_choices({"brawn": 3}))
	await _seconds(0.5)
	await _snap("refus")
	_screen.go_to(Steps.SKELETON)
	await _seconds(1.5)
	await _snap("os_retour")
	print("FRAME: choix %s" % _screen.choices)


## Comme un clic : la pastille prend le focus, puis le choix.
func _press(key: String, code: int) -> void:
	for panel: Node in _screen.get("_frames"):
		var chips: Dictionary = panel.get("_chips")
		if chips.has(key):
			(chips[key][code] as Button).grab_focus()
			(chips[key][code] as Button).pressed.emit()


## Du geste aux os à l'écran, et la plus longue image de la seconde et demie qui suit.
func _timed_bones(wanted: Dictionary) -> void:
	var stage: Node = _screen.get("_stage")
	var start := Time.get_ticks_usec()
	_screen.try_choices(wanted)
	var called := Time.get_ticks_usec() - start
	var slid := func() -> bool:
		return not stage.get("_quick") or not stage.get("_quick").is_sliding()
	await _until("the sliding bones", slid)
	var there := Time.get_ticks_usec() - start
	var last := Time.get_ticks_usec()
	var longest := 0
	while Time.get_ticks_usec() - start < 2500000:
		await get_tree().process_frame
		longest = maxi(longest, Time.get_ticks_usec() - last)
		last = Time.get_ticks_usec()
	print(
		(
			"FRAME: os %s appel %d ms, en place %d ms, image la plus longue ensuite %d ms"
			% [wanted, called / 1000, there / 1000, longest / 1000]
		)
	)


## Les deux premiers temps au clavier et à la manette.
func _frame_keys() -> void:
	var said := func(title: String) -> void:
		var at := get_viewport().gui_get_focus_owner() as Button
		var word := at.text.replace("\n", " / ") if at != null else "rien"
		var picked := {}
		for key: String in ["size", "legs", "brawn", "flesh"]:
			picked[key] = _screen.choices[key]
		print("KEYS: %s -> temps %d, focus « %s », %s" % [title, _screen.step + 1, word, picked])
	said.call("ouverture")
	for key: Array in [["D", KEY_D], ["S", KEY_S], ["Entree", KEY_ENTER], ["Z", KEY_W]]:
		await _tap_key(key[1])
		said.call(key[0])
	await _tap_pad(JOY_BUTTON_DPAD_RIGHT)
	await _tap_pad(JOY_BUTTON_DPAD_RIGHT)
	await _tap_pad(JOY_BUTTON_A)
	said.call("croix droite x2, A")
	await _tap_pad(JOY_BUTTON_RIGHT_SHOULDER)
	await _tap_pad(JOY_BUTTON_DPAD_DOWN)
	await _tap_pad(JOY_BUTTON_DPAD_RIGHT)
	await _tap_pad(JOY_BUTTON_A)
	said.call("RB, bas, droite, A")
	await _tap_pad(JOY_BUTTON_X)
	said.call("X bref au temps 2")
	await _tap_pad(JOY_BUTTON_B)
	said.call("B")
	await _tap_key(KEY_R)
	said.call("R au temps 1")
	_screen.try_choices({"legs": 3})
	_screen.go_to(Steps.FACE)
	_screen.try_choices({"eyes_size": 120})
	await _tap_key(KEY_R)
	said.call("R au temps 3 (yeux %d)" % _screen.choices["eyes_size"])
	# Une place que ce corps n'a pas : elle revient à l'héritée, et l'écran le dit.
	_screen.try_choices({"eye_pairs": 2})
	_screen.choices["eyes"] = {"segment": 60, "attach": 0, "angle": 0}
	_screen.go_to(Steps.SKELETON)
	_screen.try_choices({"size": 1})
	print("KEYS: place perdue -> %s, dit « %s »" % [_screen.choices["eyes"], _screen.get("_said")])
	_screen.go_to(Steps.COAT)
	_screen.get("_coat").try_robe({"tint": 2})
	await _tap_pad(JOY_BUTTON_X)
	said.call("X bref au temps 4, robe %s" % _screen.get("_coat").robe)


## Une cellule qui mène à cette lignée : un trait poussé, ou une membrane allongée. On essaie des
## variantes de la cellule de départ jusqu'à ce que le pont en accepte une.
func _cell_of(family: int) -> PackedByteArray:
	var bridge: RefCounted = ClassDB.instantiate("PropaguleBridge")
	bridge.start_game({})
	var start: PackedByteArray = bridge.lineage()["recipe"]
	var kind: int = [0, 2, 3, -1][family]
	# Tailles admises : 20 à 110. Membrane : rayon 90 à 255, normalisée.
	for size: int in [110, 100, 90, 80, 70]:
		for other: int in [20, 28, 36]:
			for side: int in [110, 130, 150]:
				var parts := CellRecipe.unpack(start)
				var rim: PackedByteArray = parts["rim"]
				for item: Dictionary in parts["organelles"]:
					if kind >= 0:
						item["size"] = size if item["kind"] == kind else other
				if kind < 0:
					for i in rim.size():
						var turn := TAU * i / rim.size()
						var long := Vector2(cos(turn) / 255.0, sin(turn) / side)
						rim[i] = roundi(1.0 / long.length())
				var cell := CellRecipe.pack(rim, parts["organelles"])
				if bridge.cell_traits(cell, 1.0).is_empty():
					continue
				if CreatureBody.heir_family(cell) == family:
					print(
						"CELL: family %d, size %d, other %d, side %d" % [family, size, other, side]
					)
					return cell
	print("CELL: no cell found for family %d" % family)
	return start


## La lignée héritée : au repos, au geste des yeux, puis les yeux placés au mieux devant.
func _heads() -> void:
	await _seconds(2.0)
	var own: int = _screen.call("_eyes_of", _screen.get("_body"))
	print("HEADS: eyes %d, said %s" % [own, _screen.get("_said")])
	print("HEADS: senses %s" % [_screen.get("_inherited")])
	_screen.select_gesture(Trame.DIET)
	await _seconds(1.0)
	await _snap("tete%s_repos" % _tag)
	_screen.select_gesture(Trame.MOUTH)
	await _seconds(1.5)
	await _snap("tete%s_bouche" % _tag)
	_screen.select_gesture(Trame.EYES)
	await _seconds(1.5)
	print("HEADS: said %s" % _screen.get("_said"))
	await _snap("tete%s_yeux" % _tag)
	_place_eyes("overlap")
	await _settled()
	await _seconds(1.5)
	print("HEADS: said %s" % _screen.get("_said"))
	await _snap("tete%s_devant" % _tag)


## Quelles aides sont à l'écran après le dernier appui, et leur image avec `--out`.
func _aids(title: String) -> void:
	print("INPUT: aides manette %s (%s)" % [_screen.get("_pad"), title])
	if _out != "":
		await _frames(60)
		await _snap(title)


## Manette : placer au stick (les quatre sens), régler la taille, puis sortir en tenant X.
func _pad_places() -> void:
	for part: String in ["mouth", "eyes"]:
		_screen.select_gesture(Trame.MOUTH if part == "mouth" else Trame.EYES)
		if part == "eyes":
			_screen.try_choices({"eye_pairs": 2})
		await _frames(60)
		var moved := 0
		for way: Array in [[0, 1.0], [1, 1.0], [0, -1.0], [1, -1.0]]:
			var before: Dictionary = _screen.choices[part]
			_stick(way[0], way[1])
			await _frames(4)
			_stick(way[0], 0.0)
			await _frames(20)
			moved += 1 if _screen.choices[part] != before else 0
		print(
			"INPUT: stick, %s deplacee %d fois sur 4 -> %s" % [part, moved, _screen.choices[part]]
		)
	await _tap_pad(JOY_BUTTON_DPAD_RIGHT)
	print("INPUT: croix droite -> yeux %d" % _screen.choices["eyes_size"])
	await _aids("manette_yeux")


func _stick(axis: int, value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.axis = axis as JoyAxis
	event.axis_value = value
	Input.parse_input_event(event)


## « X » tenu jusqu'au bout : l'écran doit rendre le corps.
func _pad_breathes() -> void:
	_screen.go_to(Steps.COAT)
	var done := [false]
	_screen.composed.disconnect(_on_composed)
	_screen.composed.connect(func(_c: Dictionary) -> void: done[0] = true)
	var event := InputEventJoypadButton.new()
	event.button_index = JOY_BUTTON_X
	event.pressed = true
	var start := Time.get_ticks_msec()
	Input.parse_input_event(event)
	while not done[0] and Time.get_ticks_msec() - start < 9000:
		await get_tree().process_frame
	print("INPUT: X tenu -> composed %s apres %d ms" % [done[0], Time.get_ticks_msec() - start])
	get_tree().quit()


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


## Ce que coûte chaque morceau de `Creature.setup` (l'image figée), rejoué ici pas à pas.
func _setup_parts() -> void:
	var Creature := load("res://locomotion/creature.gd")
	var Skin := load("res://creature/scripts/living_skin.gd")
	var Sheet := load("res://creature/scripts/veil_sheet.gd")
	var stage: Node = _screen.get("_stage")
	for turn in 3:
		var made: Node3D = Creature.new()
		made.grow(_screen.get("_body")["recipe"], stage.call("_coat"))
		await _until("a grown skin", made.is_grown)
		stage.add_child(made)
		var mark := [Time.get_ticks_usec()]
		var said: Array[String] = []
		var lap := func(title: String) -> void:
			var now := Time.get_ticks_usec()
			said.append("%s %d" % [title, (now - mark[0]) / 1000])
			mark[0] = now
		var plan: RefCounted = made.plan
		made.motor.float_with(plan, made.rig.flesh)
		made.motor.setup(made.body, Vector2.ZERO, 0.0)
		# `is_grown` a déjà pris la peau.
		var skin: Dictionary = made.get("_taken")
		lap.call("take_skin")
		made.rig.flesh.setup(plan, skin)
		made.rig.setup(plan, made.motor, made.get_world_3d().direct_space_state)
		lap.call("rig")
		var veils: Dictionary = made.body.veils()
		var cloths: Object = made.get("_veils")
		if not made.rig.wings.folds.is_empty() and not veils.is_empty():
			var wings: Array = Sheet.blocks(veils).filter(
				(
					made.get("_is_wing")
					if false
					else (func(block: Dictionary) -> bool: return block["wing"])
				)
			)
			cloths.setup(plan, made.rig, wings)
		lap.call("toile")
		made.call("_build_skeleton")
		var skeleton: Skeleton3D = made.get("_skeleton")
		lap.call("squelette")
		cloths.add_bones(skeleton, skin)
		lap.call("poids des voiles (add_bones)")
		var hide: MeshInstance3D = Skin.new()
		skeleton.add_child(hide)
		var look: Dictionary = stage.call("_coat")
		var bare := look.duplicate()
		bare.erase("heritage")
		bare["down"] = 0
		hide.dress(skin.duplicate(true), skeleton, bare, plan)
		lap.call("peau et yeux")
		var full: MeshInstance3D = Skin.new()
		skeleton.add_child(full)
		full.dress(skin.duplicate(true), skeleton, look, plan)
		lap.call("peau, organes et duvet")
		if not veils.is_empty():
			var sheet: Node3D = Sheet.new()
			skeleton.add_child(sheet)
			sheet.dress(veils, skeleton, look, cloths.cloths)
		lap.call("voiles")
		print("SETUP: %s (ms), duvet %s brins" % [", ".join(said), look["down"]])
		made.queue_free()
		await _frames(10)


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
	await _timed("premier choix", {"eyes_size": 130})
	await _timed("retour au corps vu", {"eyes_size": 100})
	await _timed("choix deja vu", {"eyes_size": 130})
	if _screen.has_method("prepare"):
		_screen.prepare({"mouth_size": 140})
		await _frames(360)
	await _timed("choix survole", {"mouth_size": 140})
	await _wheeled()


## Cinq crans de molette d'affilée, un toutes les trois images : aucun ne doit retenir l'image
## plus de 50 ms.
func _wheeled() -> void:
	_screen.go_to(Steps.FACE)
	_screen.select_gesture(Trame.EYES)
	await _settled()
	_screen.try_choices({"eyes_size": 80})
	await _settled()
	var called := 0
	var longest := 0
	for i in 5:
		var start := Time.get_ticks_usec()
		_screen.call("_take_step", 1)
		called = maxi(called, Time.get_ticks_usec() - start)
		for k in 3:
			var last := Time.get_ticks_usec()
			await get_tree().process_frame
			longest = maxi(longest, Time.get_ticks_usec() - last)
	var begun := Time.get_ticks_msec()
	while not _screen.get("_stage").is_settled():
		if _overdue(begun, "the body after the wheel"):
			await stopped
		var last := Time.get_ticks_usec()
		await get_tree().process_frame
		longest = maxi(longest, Time.get_ticks_usec() - last)
	print(
		(
			"TIME: cinq crans, yeux %d %%, appel %d ms, image la plus longue %d ms"
			% [_screen.choices["eyes_size"], called / 1000, longest / 1000]
		)
	)


func _timed(title: String, wanted: Dictionary) -> void:
	var stage: Node = _screen.get("_stage")
	var start := Time.get_ticks_usec()
	_screen.try_choices(wanted)
	var called := Time.get_ticks_usec() - start
	var last := Time.get_ticks_usec()
	var longest := 0
	var frames := 0
	var sketched := 0
	while not stage.is_settled():
		if _overdue(start / 1000, title):
			await stopped
		await get_tree().process_frame
		if sketched == 0 and stage.shows_build() and not _screen.get("_breath").opening:
			sketched = (Time.get_ticks_usec() - start) / 1000
		frames += 1
		var now := Time.get_ticks_usec()
		longest = maxi(longest, now - last)
		last = now
	var all := (Time.get_ticks_usec() - start) / 1000
	print(
		(
			"TIME: %s ebauche %d ms, vivant %d ms (%d images, appel %d ms, la plus longue %d ms)"
			% [title, sketched, all, frames, called / 1000, longest / 1000]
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
			wanted["eye_pairs"] = 2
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
			wanted["eye_pairs"] = 2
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
	_screen.try_choices({"eye_pairs": 2, "eyes": best})


## Une grande bouche sur le cou se paie entière ; ramenée sur la tête, elle rétrécit à ce qui s'y
## montre, et le prix suit. « + » s'arrête là.
func _mouth_cap() -> void:
	var wrong: Array[String] = []
	var rules: RefCounted = _screen.get("_rules")
	_screen.go_to(Steps.FACE)
	_screen.select_gesture(Trame.MOUTH)
	var neck := {}
	for line: Dictionary in _screen.get("_lines"):
		if line["mouth"]:
			for key: String in ["segment", "attach", "angle"]:
				neck[key] = line[key][0]
	var head_price: int = rules.price(_screen.choices)
	for step: Array in [[{"mouth": neck, "mouth_size": 160}, 160], [{"mouth": {}}, 140]]:
		var wanted: Dictionary = step[0]
		if not _screen.try_choices(wanted):
			wrong.append("refused %s" % wanted)
		if step[1] == 140 and _screen.get("_said") != Words.LOST["mouth_size"]:
			wrong.append("said « %s »" % _screen.get("_said"))
		for i in 3:
			_screen.call("_take_step", 1)
		var size: int = _screen.choices["mouth_size"]
		var due: int = rules.price(_screen.choices) - head_price
		var least: int = (size - 100) * 16 / 60
		print(
			(
				"GAPE: %s -> %d %%, %d d'étoffe, faim %d"
				% [wanted, size, due, rules.upkeep(_screen.choices)]
			)
		)
		if size != step[1] or due < least or due > least + 1:
			wrong.append("%d %% for %d, %d due" % [size, step[1], due])
	wrong.append_array(_mouth_steps())
	# Un prix demandé sans passer par l'écran compte de même.
	var loose: Dictionary = _screen.choices.merged({"mouth_size": 160}, true)
	if rules.price(loose) != rules.price(_screen.choices):
		wrong.append("160 % on the head is paid")
	if _screen.get("_said") != Words.SIZE_ENDS[1]:
		wrong.append("at the top, said « %s »" % _screen.get("_said"))
	# Cinquante choix jamais vus : un prix déjà demandé ne coûte rien.
	var fresh: Array = range(50).map(
		func(i: int) -> Dictionary: return _screen.choices.merged({"eyes_size": 80 + i}, true)
	)
	var start := Time.get_ticks_usec()
	for asked: Dictionary in fresh:
		rules.price(asked)
	var each := (Time.get_ticks_usec() - start) / 50
	# Un clic demande une quarantaine de prix : il ne doit pas dépasser 50 ms.
	print("GAPE: %d us per price, %d ms per click" % [each, each * 40 / 1000])
	await _settled()
	print("GAPE: %s" % ("PASS" if wrong.is_empty() else "FAIL " + ", ".join(wrong)))


## Les touches « + » et « − » seules, sous des têtes de tous les plafonds : elles passent par les
## dizaines rondes, dont 100, et « + » rend la bouche héritée sous une petite gueule.
func _mouth_steps() -> Array[String]:
	var wrong: Array[String] = []
	var face: Node = _screen.get("_face")
	var kept: Array = [face.get("_choices"), face.get("_mouth_most")]
	# Plafond, taille de départ, sens, suite attendue.
	for row: Array in [
		[145, 145, -1, [140, 130, 120, 110, 100, 90, 80, 70, 60, 60]],
		[145, 60, 1, [70, 80, 90, 100, 110, 120, 130, 140, 145, 145]],
		[113, 160, -1, [110, 100, 90]],
		[113, 100, 1, [110, 113, 113]],
		[95, 100, -1, [90, 80]],
		[95, 80, 1, [90, 100, 100]],
		[95, 130, 1, [130]],
	]:
		var walked: Array = []
		var size: int = row[1]
		face.set("_mouth_most", row[0])
		for i in (row[3] as Array).size():
			face.set("_choices", (kept[0] as Dictionary).merged({"mouth_size": size}, true))
			size = face.call("sized_to", Trame.MOUTH, row[2])
			walked.append(size)
		if walked != row[3]:
			wrong.append("under %d %%, %s" % [row[0], walked])
	face.set("_choices", kept[0])
	face.set("_mouth_most", kept[1])
	return wrong


## Une clé que le pont ne connaît pas : rien ne change, une phrase le dit, et le choix d'après
## passe.
## Le journal garde une ligne `TRAME: unknown choice`, attendue ici et nulle part ailleurs.
func _stranger() -> void:
	var before: Dictionary = _screen.choices.duplicate(true)
	var wrong: Array[String] = []
	_screen.prepare({"third_eye": 1})
	if _screen.try_choices({"third_eye": 1}):
		wrong.append("accepted")
	if _screen.choices != before:
		wrong.append("choices changed")
	if _screen.get("_said") != Words.NOT_UNDERSTOOD:
		wrong.append("said « %s »" % _screen.get("_said"))
	_screen.go_to(Steps.FACE)
	_screen.select_gesture(Trame.EYES)
	for wanted: Dictionary in [{"eyes_size": 120}, {"eye_pairs": 2}, {"eye_pairs": 1}]:
		if not _screen.try_choices(wanted):
			wrong.append("then refused %s" % wanted)
	await _settled()
	# Un corps d'avant le crâne : des yeux à 200 % et une place pour eux, au format d'alors.
	var old := PackedByteArray([1, 1, 255, 0, 0, 100, 4, 200, 40, 200, 1])
	old.resize(32)
	var back: Dictionary = ClassDB.class_call_static("TrameSim", "choices", old)
	if back.is_empty() or int(back["eyes_size"]) != 130 or not back["eyes"].is_empty():
		wrong.append("old eyes came back as %s" % back)
	elif (_screen.call("_compose", back) as Dictionary).is_empty():
		wrong.append("an old body does not open")
	print("STRANGER: %s" % ("PASS" if wrong.is_empty() else "FAIL " + ", ".join(wrong)))


## Choisir sa tête (spec 052), règle par règle.
func _head() -> void:
	var wrong: Array[String] = []
	_screen.go_to(Steps.FACE)
	_screen.select_gesture(Trame.DIET + 1)
	if _screen.gesture != Trame.HEAD or not _tab_shown(_screen):
		wrong.append("a skull without its tab")
	for diet: int in [1, 2]:
		await _turn_heads(diet, wrong)
		_bound_mouths(diet, wrong)
	_change_diets(wrong)
	_give_back(wrong)
	_keep_head(wrong)
	await _step_heads(wrong)
	await _lesser_skull(wrong)
	await _tight_cloth(wrong)
	await _no_skull(wrong)
	await _settled()
	print("HEAD: %s" % ("PASS" if wrong.is_empty() else "FAIL " + ", ".join(wrong)))


## L'onglet tenu, chaque tête portée : ce que le joueur voit en les parcourant.
func _crowns() -> void:
	DirAccess.make_dir_recursive_absolute(_out)
	_tell_state()
	# Temps par temps : la peau ne pousse qu'une fois la chair ouverte.
	for step in [Steps.FLESH, Steps.FACE]:
		_screen.go_to(step)
		while _screen.get("_breath").opening:
			await get_tree().process_frame
		await _settled()
		print("TRAME: step %d ready" % step)
	_screen.select_gesture(Trame.HEAD)
	for diet: int in [1, 2]:
		for code: int in [0] + Rules.HEADS[diet]:
			_screen.try_choices({"diet": diet, "head": code})
			await _settled()
			await _seconds(1.2)
			await _snap("tete_%d_%02d" % [diet, code])
			print("TRAME: head %d shown" % code)
	print("TRAME: crowns shown")


## Où en est l'écran, toutes les cinq secondes : une planche qui n'avance pas dit pourquoi.
func _tell_state() -> void:
	while is_inside_tree():
		var stage: Node = _screen.get("_stage")
		var breath: RefCounted = _screen.get("_breath")
		print(
			(
				"TRAME: step %d, opening %s, settled %s, body %s"
				% [_screen.step, breath.opening, stage.is_settled(), stage.player != null]
			)
		)
		await _seconds(5.0)


## Le tour des têtes d'un régime, par pas : chacune donne son corps et son nom, au même prix.
func _turn_heads(diet: int, wrong: Array[String]) -> void:
	_screen.try_choices({"diet": diet, "head": 0})
	var rules: Rules = _screen.get("_rules")
	var name_label: Label = _screen.get("_face").get("_step_words")[Trame.HEAD]
	var due := [rules.price(_screen.choices), rules.upkeep(_screen.choices)]
	var heads: Array = [0] + Rules.HEADS[diet]
	var names := {}
	var slowest := 0
	for code: int in heads:
		var worn := int(_screen.get("_body")["head"])
		if int(_screen.choices["head"]) != code or (worn != code if code > 0 else worn == 0):
			wrong.append("diet %d: head %d worn as %d" % [diet, code, worn])
		if [rules.price(_screen.choices), rules.upkeep(_screen.choices)] != due:
			wrong.append("head %d changes the price or the hunger" % code)
		names[name_label.text] = code
		var start := Time.get_ticks_usec()
		_screen.call("_take_step", 1)
		slowest = maxi(slowest, Time.get_ticks_usec() - start)
		await _frames(1)
	if int(_screen.choices["head"]) != 0:
		wrong.append("diet %d does not come round" % diet)
	_screen.call("_take_step", -1)
	if int(_screen.choices["head"]) != heads[-1]:
		wrong.append("diet %d does not turn back" % diet)
	# Des repères dans la liste des noms : un nom décalé d'un rang se verrait ici.
	var known: Array = [["Tête de lièvre", 1], ["Tête de bœuf", 9]]
	if diet == 2:
		known = [["Tête de chat", 10], ["Tête de loup", 14], ["Tête de varan", 17]]
	for pair: Array in known + [["Héritée", 0]]:
		if names.get(pair[0]) != pair[1]:
			wrong.append("« %s » is not head %d" % pair)
	if names.size() != heads.size():
		wrong.append("diet %d: two heads share a name" % diet)
	# La table de l'écran contre le pont : il prend ces têtes-là, et aucune autre.
	for code in range(1, Words.HEADS.size()):
		var asked: Dictionary = _screen.choices.duplicate(true)
		asked["head"] = code
		var worn := code in heads or (diet == 2 and code == Rules.HEIR)
		if (_screen.call("_compose", asked) as Dictionary).is_empty() == worn:
			wrong.append("diet %d: the bridge disagrees on head %d" % [diet, code])
	print("HEAD: diet %d, %d steps, slowest call %d ms" % [diet, heads.size(), slowest / 1000])


## La limite du pont : chaque tête dit la plus grande bouche qu'elle montre ; l'écran l'écrit, et ne
## fait payer rien au-delà.
func _bound_mouths(diet: int, wrong: Array[String]) -> void:
	var told := {}
	for code: int in [0] + Rules.HEADS[diet]:
		_screen.try_choices({"diet": diet, "head": code, "mouth_size": 160})
		var body: Dictionary = _screen.get("_body")
		if not body.has("mouth_most"):
			wrong.append("head %d: the bridge tells no widest mouth" % code)
			return
		var most := maxi(Rules.mouth_most(body), 100)
		told[code] = int(body["mouth_most"])
		if int(_screen.choices["mouth_size"]) != mini(most, 160):
			wrong.append("head %d: pays %d for %d" % [code, _screen.choices["mouth_size"], most])
		var read: String = _screen.get("_face").get("_step_words")[Trame.MOUTH].text
		if not read.begins_with("Taille %d %%" % mini(told[code], 160)):
			wrong.append("head %d: reads « %s », wears %d" % [code, read, told[code]])
		if _screen.get("_face").get("_widest").text != Words.WIDEST % told[code]:
			wrong.append("head %d: its tab does not tell %d %%" % [code, told[code]])
	_screen.try_choices({"head": 0, "mouth_size": 100})
	print("HEAD: diet %d, widest mouths %s" % [diet, told])


## Un autre régime rend la tête héritée, dans le même choix ; y revenir rend la tête.
func _change_diets(wrong: Array[String]) -> void:
	var diets: Array = _screen.get("_face").get("_diets")
	var said: String = Words.LOST["head"]
	_screen.try_choices({"diet": 1, "head": 3})
	# [régime demandé, tête attendue, la phrase est dite]
	for row: Array in [[2, 0, true], [1, 3, false], [2, 0, true]]:
		(diets[row[0] - 1] as Button).pressed.emit()
		_expect_head("diet button", row[0], row[1], wrong)
		if (_screen.get("_said") == said) != row[2]:
			wrong.append("diet %d: said « %s »" % [row[0], _screen.get("_said")])
	# Chaque régime retient sa tête, et la phrase ne parle que d'un retour à l'héritée.
	_screen.try_choices({"head": 14})
	for row: Array in [[1, 3], [2, 14]]:
		(diets[row[0] - 1] as Button).pressed.emit()
		_expect_head("its own head", row[0], row[1], wrong)
		if said in _screen.get("_said"):
			wrong.append("diet %d: speaks of the inherited head" % row[0])


## De vraies têtes : feuilleter les têtes ou les régimes ne fait rien perdre de ce qui est réglé.
func _give_back(wrong: Array[String]) -> void:
	var rules: Rules = _screen.get("_rules")
	var lost: String = Words.LOST["mouth_size"]
	_screen.try_choices({"diet": 1, "head": 0, "mouth_size": 140})
	var due := rules.price(_screen.choices)
	# Lièvre, marmotte et gerbille réduisent la bouche ; le cheval de trait la rend, au même prix.
	for code: int in [1, 2, 3, 4]:
		_screen.try_choices({"head": code})
		var narrow := code < 4
		var paid := rules.price(_screen.choices)
		if (int(_screen.choices["mouth_size"]) < 140) != narrow or (paid < due) != narrow:
			wrong.append("head %d: %s for %d, due %d" % [code, _screen.choices, paid, due])
	if rules.price(_screen.choices) != due:
		wrong.append("the mouth comes back at another price")
	# [choix, taille attendue, la perte est dite]
	var narrowed := mini(_compose_most(1), 140)
	for row: Array in [
		[{"head": 1}, narrowed, true],
		[{"diet": 2}, 140, false],
		[{"diet": 1}, narrowed, true],
		[{"head": 0}, 140, false],
		[{"head": 1, "mouth_size": 100}, 100, false],
		[{"diet": 2}, 100, false],
		[{"mouth_size": 140}, 140, false],
		[{"diet": 1}, narrowed, true],
		[{"head": 4}, 140, false],
	]:
		_screen.try_choices(row[0])
		if int(_screen.choices["mouth_size"]) != row[1]:
			wrong.append("%s gives a mouth of %d" % [row[0], _screen.choices["mouth_size"]])
		if (lost in _screen.get("_said")) != row[2]:
			wrong.append("%s: said « %s »" % [row[0], _screen.get("_said")])


## La plus grande bouche sous cette tête de brouteur.
func _compose_most(head: int) -> int:
	var asked: Dictionary = _screen.choices.merged(
		{"diet": 1, "head": head, "mouth_size": 100}, true
	)
	return Rules.mouth_most(_screen.call("_compose", asked))


## La tête gardée avec le corps se rouvre ; « R » rend l'héritée.
func _keep_head(wrong: Array[String]) -> void:
	_screen.try_choices({"diet": 2, "head": 14})
	var kept: Dictionary = _screen.get("_body")
	_screen.revert()
	_expect_head("R", int(_screen.get("_rules").leanings()["diet"]), 0, wrong)
	var back: Dictionary = ClassDB.class_call_static("TrameSim", "choices", kept["bytes"])
	_screen.try_choices(back)
	_expect_head("reopened", 2, 14, wrong)
	if _screen.get("_body")["recipe"] != kept["recipe"]:
		wrong.append("reopened as another body")


func _expect_head(title: String, diet: int, head: int, wrong: Array[String]) -> void:
	var now := [int(_screen.choices["diet"]), int(_screen.choices["head"])]
	if now != [diet, head] or int(_screen.get("_body")["diet"]) != diet:
		wrong.append("%s: diet and head %s, not %s" % [title, now, [diet, head]])


## Flèche, croix, molette et bouton : un pas chacun.
func _step_heads(wrong: Array[String]) -> void:
	_screen.select_gesture(Trame.HEAD)
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	var more: Button = _screen.get("_face").get("_more")[Trame.HEAD]
	var ways := {
		"arrow": func() -> void: await _tap_key(KEY_RIGHT),
		"pad": func() -> void: await _tap_pad(JOY_BUTTON_DPAD_RIGHT),
		"wheel": func() -> void: _screen._gui_input(wheel),
		"button": func() -> void: more.pressed.emit(),
	}
	for way: String in ways:
		var due := Rules.next_head(_screen.choices, 1)
		await ways[way].call()
		if int(_screen.choices["head"]) != due:
			wrong.append("no step by the %s" % way)


## Une tête qui porte moins : la bouche payée rétrécit, une place choisie se perd, et c'est dit.
func _lesser_skull(wrong: Array[String]) -> void:
	var narrow := _another(Narrow.new(), PackedByteArray())
	var rules: Rules = narrow.get("_rules")
	narrow.try_choices({"mouth_size": 160})
	var dear := rules.price(narrow.choices)
	narrow.select_gesture(Trame.HEAD)
	narrow.call("_take_step", 1)
	if int(narrow.choices["mouth_size"]) != 120 or rules.price(narrow.choices) >= dear:
		wrong.append("a mouth this head cannot show is paid")
	if narrow.get("_said") != Words.LOST["mouth_size"]:
		wrong.append("smaller mouth: said « %s »" % narrow.get("_said"))
	if narrow.get("_face").step_of(Trame.MOUTH, 1) != {"mouth_size": 120}:
		wrong.append("« + » offers more than this head carries")
	narrow.call("_take_step", 1)
	if int(narrow.choices["mouth_size"]) != 120 or narrow.get("_said") != Words.HEAD:
		wrong.append("the same loss is told twice")
	narrow.call("_take_step", 1)
	# La taille seule : le prix, lui, suit la vraie tête (`gape`), pas celle du théâtre.
	if int(narrow.choices["mouth_size"]) != 160:
		wrong.append("a wider head does not give the mouth back")
	narrow.try_choices({"head": 0, "mouth_size": 100, "eye_pairs": 2})
	for key: String in ["mouth", "eyes"]:
		if not _take_place(narrow, key):
			wrong.append("no place taken for the %s" % key)
	var placed: Dictionary = narrow.choices
	narrow.call("_take_step", 1)
	for key: String in ["mouth", "eyes"]:
		var due: String = Words.LOST["second_eyes" if key == "eyes" else key]
		if not narrow.choices[key].is_empty() or not due in narrow.get("_said"):
			wrong.append("the place of the %s is lost in silence" % key)
	narrow.call("_take_step", 1)
	narrow.call("_take_step", 1)
	for key: String in ["mouth", "eyes"]:
		if narrow.choices[key] != placed[key]:
			wrong.append("a wider head does not give the %s back" % key)
	# Régler la bouche sous une tête étroite, c'est accepter ce qu'elle montre.
	narrow.call("_take_step", -1)
	narrow.try_choices({"mouth_size": 110})
	narrow.call("_take_step", 1)
	var left: Array = [narrow.choices["mouth"], narrow.choices["eyes"]]
	if int(narrow.choices["mouth_size"]) != 110 or left != [{}, {}]:
		wrong.append("what the player accepted comes back: %s" % narrow.choices)
	var kept: Array = []
	narrow.composed.connect(func(choices: Dictionary) -> void: kept.append(choices))
	(narrow.get("_keep") as Button).pressed.emit()
	var heir: Dictionary = narrow.call("_compose", narrow.call("_fresh"))
	if kept.size() != 1 or int(kept[0]["head"]) != 0 or kept[0]["recipe"] != heir["recipe"]:
		wrong.append("the inherited body keeps a chosen head")
	narrow.queue_free()
	await _frames(2)


## Une étoffe serrée : un bouton de régime dit ce que l'appui fait payer, et aucune tête n'est
## refusée ; la bouche s'arrête à ce que l'étoffe permet, et la grande revient avec la place.
func _tight_cloth(wrong: Array[String]) -> void:
	var tight := _another(Trame.new(), PackedByteArray(), TIGHT)
	for wanted: Dictionary in [{"eyes_size": 130}, {"mouth_size": 140}]:
		if not tight.try_choices(wanted):
			wrong.append("the tight body refuses %s" % wanted)
	# Tout porté, l'autre régime est trop cher, et le bouton le disait.
	_press_diet(tight, 2, false, wrong)
	tight.try_choices({"head": 1})
	_press_diet(tight, 2, true, wrong)
	if not Words.LOST["cloth"] in tight.get("_said"):
		wrong.append("a mouth cut by the cloth: said « %s »" % tight.get("_said"))
	_expect_widest(tight, wrong)
	_press_diet(tight, 1, true, wrong)
	_press_diet(tight, 2, true, wrong)
	tight.select_gesture(Trame.HEAD)
	for way: int in [1, -1]:
		for i in Rules.HEADS[2].size() + 1:
			var due := Rules.next_head(tight.choices, way)
			tight.call("_take_step", way)
			if int(tight.choices["head"]) != due:
				wrong.append("tight cloth: head %d is out of reach" % due)
			_expect_widest(tight, wrong)
		if int(tight.choices["head"]) != 0:
			wrong.append("tight cloth: the heads do not come round")
	# Des yeux plus petits font de la place : la bouche réglée revient au pas de tête suivant.
	tight.try_choices({"eyes_size": 100})
	tight.try_choices({"head": 11})
	if int(tight.choices["mouth_size"]) != 140:
		wrong.append("with room again, the mouth stays at %d" % tight.choices["mouth_size"])
	tight.queue_free()
	await _frames(2)


## Appuie sur un régime : le prix écrit avant est celui payé, ou celui qui le fait refuser.
func _press_diet(screen: Trame, diet: int, taken: bool, wrong: Array[String]) -> void:
	var rules: Rules = screen.get("_rules")
	var button: Button = screen.get("_face").get("_diets")[diet - 1]
	var words := button.text.replace("\n", " ")
	var told := words.get_slice("étoffe ", 1).to_int() if "étoffe " in words else 0
	var before := rules.price(screen.choices)
	button.pressed.emit()
	var paid := rules.price(screen.choices) - before
	if (int(screen.choices["diet"]) == diet) != taken:
		wrong.append("diet %d: taken is not %s" % [diet, taken])
	elif taken and told != maxi(paid, 0):
		wrong.append("« %s » pays %d" % [words, paid])
	elif not taken and told <= TIGHT - before:
		wrong.append("« %s » is refused with %d left" % [words, TIGHT - before])


## La bouche portée, sur les 140 % réglés, est la plus grande que la tête et l'étoffe permettent.
func _expect_widest(screen: Trame, wrong: Array[String]) -> void:
	var rules: Rules = screen.get("_rules")
	var size := int(screen.choices["mouth_size"])
	var most := mini(maxi(Rules.mouth_most(screen.get("_body")), 100), 140)
	var wider: Dictionary = screen.choices.merged({"mouth_size": size + 1}, true)
	if rules.price(screen.choices) > TIGHT:
		wrong.append("tight cloth: %s is over the budget" % screen.choices)
	if size > most or (size < most and rules.price(wider) <= TIGHT):
		wrong.append("tight cloth: a mouth of %d under %d" % [size, most])


## Un corps hérité sans crâne : trois onglets, et aucune tête ne passe.
func _no_skull(wrong: Array[String]) -> void:
	var plain := _another(Trame.new(), _cell_of(1))
	if int(plain.get("_body")["head"]) != 0:
		wrong.append("the slab has a skull now: this proof needs a body without one")
	if _tab_shown(plain):
		wrong.append("a tab without a skull")
	plain.select_gesture(Trame.DIET + 1)
	if plain.gesture != Trame.MOUTH:
		wrong.append("without a skull, gesture %d follows the diet" % plain.gesture)
	plain.try_choices({"head": 3})
	if int(plain.choices["head"]) != 0:
		wrong.append("a head without a skull")
	plain.queue_free()
	await _frames(2)


func _tab_shown(screen: Trame) -> bool:
	return (screen.get("_face").tabs[Trame.HEAD] as Button).visible


## Un second écran, au temps du visage, avec l'étoffe la plus grande, ou `budget`.
func _another(screen: Trame, cell: PackedByteArray, budget := -1) -> Trame:
	screen.intro = false
	add_child(screen)
	var life := {"tier": 8, "reserves": 100, "surplus": true, "cell": cell, "budget": budget}
	screen.open(life, "")
	screen.go_to(Steps.FACE)
	return screen


## Prend la première place permise des lignes `key` (`mouth` ou `eyes`).
func _take_place(screen: Trame, key: String) -> bool:
	for line: Dictionary in screen.get("_lines"):
		if not line[key]:
			continue
		for i in line["positions"].size():
			var place := {}
			for part: String in ["segment", "attach", "angle"]:
				place[part] = line[part][i]
			screen.try_choices({key: place})
			if screen.choices[key] == place:
				return true
	return false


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
	var big := {"diet": 2, "mouth_size": 160, "eyes_size": 130, "eye_pairs": 2}
	var paid := big.merged({"cell": _screen.get("_cell")})
	var price: int = ClassDB.class_call_static("TrameSim", "price", lean, "brine", paid)
	var upkeep: int = ClassDB.class_call_static("TrameSim", "upkeep", lean, paid)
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
## Sans fenêtre, aucune peau ne vient : les cas qui ne lisent que les choix s'en passent.
func _settled() -> void:
	var stage: Node = _screen.get("_stage")
	if DisplayServer.get_name() == "headless":
		return
	# Les os seuls, sans construction en marche (`--nointro`) : l'écran retient le corps.
	var breath: RefCounted = _screen.get("_breath")
	var there := func() -> bool:
		return stage.is_settled() or (stage.hold_pose and not breath.opening)
	await _until("the body", there)


func _still() -> void:
	await _until("the end of the build", func() -> bool: return not _screen.get("_breath").opening)


## Attend que `ready` rende vrai, et dit une attente lente. Passé `WAIT_MS`, la preuve s'arrête là.
func _until(what: String, ready: Callable) -> void:
	var begun := Time.get_ticks_msec()
	while not ready.call():
		if _overdue(begun, what):
			await stopped
		await get_tree().process_frame
	if Time.get_ticks_msec() - begun >= 1000:
		print("TRAME: waited %.1f s for %s" % [(Time.get_ticks_msec() - begun) / 1000.0, what])


## Vrai quand l'attente commencée à `begun` (ms) a trop duré : le dit, et quitte avec le code 1.
func _overdue(begun: int, what: String) -> bool:
	if Time.get_ticks_msec() - begun < WAIT_MS:
		return false
	var stage: Node = _screen.get("_stage")
	var state := [_screen.get("_breath").opening, stage.hold_pose, stage.player != null]
	var waited := [_case, (Time.get_ticks_msec() - begun) / 1000, what, state]
	print("TRAME: FAIL, %s: waited %d s for %s; building, held, body: %s" % waited)
	get_tree().quit(1)
	return true


## L'écran devant un corps de théâtre : les têtes de lièvre et de marmotte (1 et 2) n'y portent
## qu'une bouche de 120 %, et aucune place choisie ; les autres, 160 % et les places que le vrai
## crâne admet. Les vraies limites : `_bound_mouths`.
class Narrow:
	extends "res://editor/trame.gd"

	func _compose(wanted: Dictionary) -> Dictionary:
		var made := super(wanted)
		if made.is_empty():
			return made
		if int(wanted["head"]) not in [1, 2]:
			made["mouth_most"] = 160
			return made
		if not (wanted["mouth"].is_empty() and wanted["eyes"].is_empty()):
			return {}
		made["mouth_most"] = 120
		return made
