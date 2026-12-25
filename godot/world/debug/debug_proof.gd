extends Node
## Preuve du menu de debug, avec `--debug-shots=<dossier>` : ouvre les onglets, se pose à plusieurs
## endroits, change de corps, écrit une image à chaque étape, puis quitte. Rend `DEBUG SHOTS: DONE`.
## Avec `--debug-keys` : les touches et la souris, comme un joueur ; rend `DEBUG KEYS: PASS`.

const Creature := preload("res://locomotion/creature.gd")

var _menu: CanvasLayer
var _out := ""


func _init(menu: CanvasLayer, out: String) -> void:
	_menu = menu
	_out = out


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(_out)
	_run.call_deferred()


func _run() -> void:
	var map: Control = _menu.map
	var creatures: Control = _menu.creatures
	var world: Node3D = _menu.world
	if world.options.has("fresh"):
		await _wait(3.0)
		await _shot("18-nouvelle-planete")
		print("DEBUG SHOTS: DONE, seed %d" % world._seed)
		get_tree().quit()
		return
	if world.options.has("debug-keys"):
		await _keys()
		return
	if world.options.has("debug-flight"):
		await _flight()
		return
	await _shot("00-jeu")
	_menu.open_menu(0)
	await _until(func() -> bool: return map._ready_map)
	await _shot("01-carte")
	map.focus(6.0)
	await _shot("02-carte-zoom")
	# Un clic sur la carte, à 3 km à l'est.
	var goal: Vector2 = map._me() + Vector2(3000.0, 300.0)
	await _menu.go(goal, "clic d'essai")
	print("DEBUG SHOTS: asked %s, at %s" % [goal, map._me()])
	_menu.close_menu()
	await _shot("03-apres-clic")
	await map.go_to_biome(2)
	print("DEBUG SHOTS: biome %s" % map.biome_at(map._me()))
	await _shot("04-biome-taiga")
	for kind: int in [6, 1, 10]:
		await map.go_to_soil(kind)
		var under: int = world.land.ground.soil.kind_at(world.player.motor.position)
		print("DEBUG SHOTS: soil wanted %d, under %d" % [kind, under])
		await _shot("05-sol-%02d" % kind)
	_menu.open_menu(1)
	await _until(
		func() -> bool:
			return (
				creatures._sim() == null
				or creatures._next_species >= int(creatures._sim().call("species_count"))
			)
	)
	await _shot("06-creature")
	for filter in 4:
		creatures._filter.selected = filter
		creatures._fill()
		print("DEBUG SHOTS: filter %s: %d" % [creatures.FILTERS[filter], creatures._shown.size()])
	creatures._filter.selected = 0
	creatures._fill()
	_menu.close_menu()
	# L'éventail (il vole), une espèce de la faune, puis la même deux fois plus grande.
	await _wear(3, 0.0)
	await _shot("07-eventail")
	world.player.jump()
	Input.action_press("creature_jump")
	await _wait(4.0)
	print(
		(
			"DEBUG SHOTS: flying %s, altitude %.1f"
			% [world.player.motor.flying, world.player.motor.altitude]
		)
	)
	await _shot("08-vol")
	Input.action_release("creature_jump")
	await _menu.go(map._me(), "retour au sol")
	if creatures._rows.size() > 8:
		await _wear(8, 0.0)
		await _shot("09-espece")
		await _wear(8, 1.0)
		await _shot("10-espece-x2")
		await _wear(8, -2.0)
		await _shot("11-espece-x025")
	await _wear(creatures.START, 0.0)
	await extra()
	print("DEBUG SHOTS: DONE")
	get_tree().quit()


var _bad: Array[String] = []


## Tout passe par `Input.parse_input_event` : le même chemin que le clavier et la souris.
func _keys() -> void:
	var world: Node3D = _menu.world
	var map: Control = _menu.map
	await _wait(2.0)
	await _press(KEY_F1)
	_check("F1 opens", _menu.is_menu_open())
	await _press(KEY_F1)
	_check("F1 closes", not _menu.is_menu_open())
	await _press(KEY_F5)
	_check("F5 opens the map", _menu.is_menu_open() and _menu._tabs.current_tab == 0)
	await _until(func() -> bool: return map._ready_map)
	map.focus(12.0)
	await _wait(0.5)
	# À terre, et sur la carte affichée : dans l'eau, aucun coup ne porterait.
	var goal := Vector2.INF
	for k in 400:
		var at: Vector2 = map._me() + Vector2.from_angle(k * 0.6) * (300.0 + 6.0 * k)
		var seen := Rect2(Vector2.ZERO, map._view.size).grow(-10.0).has_point(map._on_screen(at))
		if seen and not map.biome_at(at).contains("("):
			goal = at
			break
	_check("dry land in view", goal != Vector2.INF)
	var spot: Vector2 = map._view.get_global_rect().position + map._on_screen(goal)
	await _click(spot)
	await _wait(0.5)
	_check("a click on the map leaves", _menu.busy)
	await _until(func() -> bool: return not _menu.busy)
	var gap: float = map._me().distance_to(goal)
	_check("and lands there (%.0f m off)" % gap, gap < 60.0)
	await _wait(2.5)
	_check("landing is not a fall", not world._life.now["wounded"])
	_check("on dry land", world.land.depth_at(world.player.motor.position) < 0.1)
	await _shot("30-carte-clic")
	await _press(KEY_ESCAPE)
	_check("Escape closes", not _menu.is_menu_open())
	await _needs(world)
	await _group(world)
	await _hours(world)
	var before: Creature = world.player
	await _press(KEY_F6)
	await _until(func() -> bool: return world.player != before and _menu.creatures._growing == null)
	await _wait(2.0)
	_check("F6 changes the body", world.player != before and world._life.player == world.player)
	await _shot("33-autre-corps")
	await _press(KEY_F3)
	_check("F3 flies", _menu.tools.flying())
	Input.parse_input_event(_key(KEY_SPACE, true))
	await _wait(2.0)
	Input.parse_input_event(_key(KEY_SPACE, false))
	await _shot("34-vol")
	await _press(KEY_F3)
	await _until(func() -> bool: return not _menu.busy and world.is_open)
	await _wait(2.5)
	_check("F3 lands", not _menu.tools.flying() and world.player.visible)
	_check("alive after it all", not world._life.now["over"])
	await _shot("35-pose")
	print("DEBUG KEYS: %s" % ("PASS" if _bad.is_empty() else "FAIL " + ", ".join(_bad)))
	get_tree().quit()


func _needs(world: Node3D) -> void:
	_menu.open_menu(3)
	await _wait(0.5)
	var page: Control = _menu._tabs.get_node("Joueur")
	var full: Button = page.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.text.begins_with("Remettre"))[0]
	await _click(full.get_global_rect().get_center())
	var now: Dictionary = world._life.now
	_check("needs are full", now["hunger"] > 0.99 and now["thirst"] > 0.99)
	var spare: CheckBox = page.find_children("*", "CheckBox", true, false)[0]
	await _click(spare.get_global_rect().position + Vector2(12.0, 12.0))
	_check("the box is ticked", spare.button_pressed)
	for i in 4:
		world._life._on_struck(0, 0)
		await _wait(2.5)
	now = world._life.now
	_check("four blows do nothing", not now["wounded"] and not now["over"])
	await _shot("31-joueur")
	await _click(spare.get_global_rect().position + Vector2(12.0, 12.0))
	world._life._on_struck(0, 0)
	await _wait(0.5)
	_check("mortal again", world._life.now["wounded"])
	await _click(full.get_global_rect().get_center())
	_check("healed", not world._life.now["wounded"])
	_menu.close_menu()


## Un groupe demandé se voit : posé, dessiné, à peu près devant.
func _group(world: Node3D) -> void:
	var asked: int = _menu.tools._kind_list.get_selected_id()
	_menu.tools.summon()
	var seen := 0
	for k in 25:
		await _wait(1.0)
		var told := []
		seen = 0
		for id: int in world._herds._beasts:
			var beast: RefCounted = world._herds._beasts[id]
			if not beast.placed or int(beast.told.get("species", -1)) != asked:
				continue
			var at: Vector3 = beast.body.global_position
			var gap: float = Vector2(at.x, at.z).distance_to(world.player.motor.position)
			told.append(
				"%d %.0f m %s" % [id, gap, "drawn" if beast.body.is_visible_in_tree() else "hidden"]
			)
			seen += int(gap < 40.0 and beast.body.is_visible_in_tree())
		if k % 4 == 0:
			print("DEBUG KEYS: group %s" % ", ".join(told))
		if seen > 0 and k > 6:
			break
	_check("a summoned group is there", seen > 0)
	await _shot("36-groupe")


func _hours(world: Node3D) -> void:
	_menu.tools._hour_slider.value = 2.3
	await _wait(2.0)
	_check("the slider brings the night", world._life.now["night"] and world._light.night > 0.9)
	await _shot("32-nuit")
	var day: int = world._life._sim.call("day")
	_menu.tools.set_pace(3)
	await _wait(5.0)
	_check("dawn at x60", world._life._sim.call("day") > day)
	_menu.tools._hour_slider.value = 0.3
	_menu.tools.set_pace(0)
	var held: float = world._life.hour()
	await _wait(3.0)
	_check("a stopped clock", absf(world._life.hour() - held) < 0.01)
	_menu.tools.set_pace(1)


func _check(what: String, good: bool) -> void:
	print("DEBUG KEYS: %s: %s" % [what, "yes" if good else "NO"])
	if not good:
		_bad.append(what)


func _key(code: Key, down: bool) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	return event


func _press(code: Key) -> void:
	Input.parse_input_event(_key(code, true))
	await _wait(0.1)
	Input.parse_input_event(_key(code, false))
	await _wait(0.4)


func _click(at: Vector2) -> void:
	for down: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		event.position = get_viewport().get_final_transform() * at
		event.global_position = event.position
		Input.parse_input_event(event)
		await _wait(0.1)
	await _wait(0.3)


## Le vol : l'éventail court, saute, puis bat des ailes tant qu'Espace est tenu ; puis le groupe.
func _flight() -> void:
	var world: Node3D = _menu.world
	await _wear(3, 0.0)
	Input.action_press("swim_up")
	Input.action_press("creature_run")
	await _wait(3.0)
	var jumped: bool = world.player.motor.jump()
	Input.action_press("creature_jump")
	var highest := 0.0
	var flew := false
	for k in 60:
		await _wait(0.1)
		highest = maxf(highest, world.player.motor.altitude)
		flew = flew or world.player.motor.flying
	print(
		(
			"DEBUG SHOTS: jumped %s, flew %s, altitude max %.1f m, mode %s"
			% [jumped, flew, highest, world.player.motor.flight]
		)
	)
	await _shot("19-vol")
	Input.action_release("creature_jump")
	Input.action_release("swim_up")
	Input.action_release("creature_run")
	await _wait(8.0)
	await _menu.go(Vector2(world.place_mm()) / 1000.0, "au sol")
	_menu.tools.summon()
	await _wait(20.0)
	await _shot("20-groupe-devant")
	print("DEBUG SHOTS: DONE")
	get_tree().quit()


func extra() -> void:
	var tools: Node = _menu.tools
	var world: Node3D = _menu.world
	for tab in [2, 3, 4, 5, 6]:
		_menu.open_menu(tab)
		await _shot("12-onglet-%d" % tab)
	_menu.close_menu()
	tools.summon()
	await _wait(25.0)
	var placed := 0
	for beast: RefCounted in world._herds._beasts.values():
		placed += int(beast.placed)
	print("DEBUG SHOTS: beasts placed %d" % placed)
	await _shot("13-groupe")
	for hour: float in [0.0, 0.5, 1.5, 2.4]:
		tools._hour_slider.value = hour
		await _shot("14-heure-%02d" % int(hour * 10.0))
	tools._hour_slider.value = 0.2
	tools.speed = 10.0
	var from: Vector2i = world.place_mm()
	Input.action_press("swim_up")
	await _wait(5.0)
	Input.action_release("swim_up")
	print(
		"DEBUG SHOTS: fast run %.0f m in 5 s" % (Vector2(world.place_mm() - from).length() / 1000.0)
	)
	tools.speed = 1.0
	tools.set_fly(true)
	Input.action_press("creature_jump")
	await _wait(3.0)
	Input.action_release("creature_jump")
	Input.action_press("swim_up")
	Input.action_press("creature_run")
	await _wait(8.0)
	Input.action_release("swim_up")
	Input.action_release("creature_run")
	await _shot("15-vol-libre")
	tools.set_fly(false)
	await _until(func() -> bool: return not _menu.busy)
	print("DEBUG SHOTS: landed at %s" % world.place_mm())
	await _shot("16-pose")
	await tools.capture()
	for box: CheckBox in _menu._tabs.get_node("Affichage").find_children(
		"*", "CheckBox", true, false
	):
		box.button_pressed = false
	for box: CheckBox in _menu._tabs.get_node("Faune").find_children("*", "CheckBox", true, false):
		box.button_pressed = true
	(
		_menu
		. _tabs
		. get_node("Affichage")
		. find_children("*", "OptionButton", true, false)[0]
		. item_selected
		. emit(0)
	)
	await _shot("17-tout-eteint")
	if world.options.has("debug-seed"):
		print("DEBUG SHOTS: new planet")
		tools._new_planet(7)
		await _wait(600.0)


func _wear(row: int, power: float) -> void:
	var creatures: Control = _menu.creatures
	creatures._size.value = power
	creatures.wear(creatures._rows[row])
	await _until(func() -> bool: return creatures._growing == null)
	await _wait(1.5)


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _until(done: Callable) -> void:
	var since := Time.get_ticks_msec()
	while not done.call() and Time.get_ticks_msec() - since < 60000:
		await get_tree().process_frame


func _shot(name_shot: String) -> void:
	await _wait(1.0)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_out, name_shot])
	print("DEBUG SHOTS: %s" % name_shot)
