extends Node
## Preuve du menu de debug, avec `--debug-shots=<dossier>` : ouvre les onglets, se pose à plusieurs
## endroits, change de corps, écrit une image à chaque étape, puis quitte. Rend `DEBUG SHOTS: DONE`.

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
	await _until(func() -> bool: return creatures._sim() == null or creatures._next_species >= int(creatures._sim().call("species_count")))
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
	print("DEBUG SHOTS: flying %s, altitude %.1f" % [world.player.motor.flying, world.player.motor.altitude])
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
	print("DEBUG SHOTS: jumped %s, flew %s, altitude max %.1f m, mode %s" % [jumped, flew, highest, world.player.motor.flight])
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
	tools.set_pace(0)
	for hour: float in [0.0, 12.0, 18.0]:
		tools._hour_slider.value = hour
		await _shot("14-heure-%02d" % int(hour))
	tools._start_light.button_pressed = true
	tools.speed = 10.0
	var from: Vector2i = world.place_mm()
	Input.action_press("swim_up")
	await _wait(5.0)
	Input.action_release("swim_up")
	print("DEBUG SHOTS: fast run %.0f m in 5 s" % (Vector2(world.place_mm() - from).length() / 1000.0))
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
	for box: CheckBox in _menu._tabs.get_node("Affichage").find_children("*", "CheckBox", true, false):
		box.button_pressed = false
	for box: CheckBox in _menu._tabs.get_node("Faune").find_children("*", "CheckBox", true, false):
		box.button_pressed = true
	_menu._tabs.get_node("Affichage").find_children("*", "OptionButton", true, false)[0].item_selected.emit(0)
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
