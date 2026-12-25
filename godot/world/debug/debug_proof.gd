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


func extra() -> void:
	pass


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
