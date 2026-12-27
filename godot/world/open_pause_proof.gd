extends "res://world/open_moves_proof.gd"
## Preuve de la pause du monde ouvert, par de vraies touches :
##
##   godot --path godot --script res://world/open_pause_proof.gd --
##     --pause=… --out=<dossier> --save=user://essai-vol.sav
##
## `menu` : une pause en marchant, la manette, les options, le changement de fenêtre, une vie qui
## ne s'écrit pas. `leave` : le menu principal, « Continuer », puis « Quitter ». `air` : une pause
## en vol, une sous l'eau. `night` : une pause en dormant, puis la mort, qui n'en admet pas. Chaque
## pause dure `STILL` et compare tout ce qui vit avant et après. Rend `PAUSE: PASS` ; un contrôle
## qui n'a pas pu se faire est un échec, avec sa raison. Une ligne `MOVES:` vient de la preuve du
## vol, dont celle-ci reprend les mains et la vie d'essai.

const GAME := "res://scenes/game.tscn"
const STILL := 5.0
## Un dossier qui n'existe pas : rien ne s'y écrit.
const NOWHERE := "user://nulle-part/vie.monde"
const LOST_WORDS := "La partie n'a pas pu être gardée."
## Ce qui doit avoir bougé avant une pause, un par un.
const NEEDS: Array[String] = ["hour", "hunger", "thirst"]
## Réglages poussés à la main pendant la pause (`open_pause.gd`, `_push_picture`).
const PUSHED: Array[String] = ["grain", "vignette", "fringe", "dof", "sky_reflection"]
## Ce qui a le droit de vivre pendant la pause : ses menus, la musique (elle baisse), le rideau, et
## le duvet, qui se pose ou se retire selon la caméra. Tout autre nœud du monde qui tourne est un
## oubli, et la preuve échoue.
const AWAKE: Array[String] = [
	"res://world/open_pause.gd",
	"res://audio/music/conductor.gd",
	"res://bake/curtain.gd",
	"res://creature/scripts/living_skin.gd",
]

## Place attendue dans la vie écrite, une fois « Quitter » pressé.
var _ending := Vector2i.MAX
var _said := false
## L'heure, la faim et la soif au départ du dernier voyage.
var _needs_were := {}


func _run() -> void:
	var asked := str(_options.get("pause", ""))
	if str(_options.get("save", "")) + ".monde" != RECORD:
		_check(
			"--save=%s, so that the menu finds the trial life" % RECORD.trim_suffix(".monde"), false
		)
	else:
		match asked:
			"menu":
				await _walk_and_look()
			"leave":
				await _leave_twice()
			"air":
				await _aloft_and_under()
			"night":
				await _asleep_and_dead()
			_:
				_check("unknown mode '%s', nothing was tried" % asked, false)
	_let_go()
	_verdict()
	quit()


## Après « Quitter », plus aucune image : le verdict tombe ici.
func _finalize() -> void:
	if _ending != Vector2i.MAX and not _said:
		_check("'Quitter' leaves with the life kept", _place_kept() == _ending)
		_verdict()


func _verdict() -> void:
	_said = true
	print("PAUSE: %s" % ("PASS" if _bad.is_empty() else "FAIL " + ", ".join(_bad)))


# --- Les quatre parcours ---


func _walk_and_look() -> void:
	_new_life(CreatureBody.sample(4))
	var world := await _enter()
	if not _ready_for_life(world):
		return
	await _travel(world, _runway)
	await _wait(1.0)
	if not await _goes_by_itself(world):
		return
	_down("swim_up")
	await _wait(1.0)
	var told := await _still(world, "walking")
	if told.is_empty():
		return
	await _shot("pause-jour")
	_let_go()
	await _resume(world, "walking", told)
	await _pad_keys(world)
	await _settings(world)
	await _other_window(world)
	await _unwritten(world)


## À part : le monde s'y ouvre deux fois.
func _leave_twice() -> void:
	_new_life(CreatureBody.sample(4))
	var world := await _enter()
	if not _ready_for_life(world):
		return
	_down("swim_up")
	await _wait(2.0)
	_let_go()
	world = await _home_and_back(world)
	if world != null:
		await _quit_by_menu(world)


func _aloft_and_under() -> void:
	_new_life(CreatureBody.sample(3))
	var world := await _enter()
	if not _ready_for_life(world):
		return
	await _travel(world, _runway)
	await _wait(1.0)
	await _take_off(18.0)
	_let_go()
	await _wait(0.5)
	if _able_to("a pause in flight", _motor().flying, "it did not take off"):
		var height: float = _motor().height
		var aloft := await _still(world, "flying")
		await _shot("pause-en-vol")
		if not aloft.is_empty():
			await _resume(world, "flying", aloft)
			_check("it still flies", _motor().flying)
			var drop := height - float(_motor().height)
			_check("and does not fall (%.2f m)" % drop, absf(drop) < 4.0)
	if not await _travel(world, _to_deep_water):
		_check("a pause under water: could not be tried, no deep water", false)
		return
	_down("creature_crouch")
	_down("swim_up")
	await _wait(3.0)
	if not _able_to("a pause under water", _motor().under, "it did not dive"):
		return
	var fresh: float = _motor().lungs
	await _wait(1.0)
	var air: float = _motor().lungs
	var told := await _still(world, "under water")
	await _shot("pause-sous-l-eau")
	if told.is_empty():
		return
	await _resume(world, "under water", told)
	_check("it is still under water", _motor().under)
	# Deux tiers de seconde ont passé depuis la reprise ; la pause, elle, en a duré plus de cinq.
	var used := air - float(_motor().lungs)
	var usual := fresh - air
	_check("the air goes down by itself (%.3f in 1 s)" % usual, usual > 0.0)
	_check("and not for the pause (%.3f)" % used, used < usual * 2.0 + 0.01)


func _asleep_and_dead() -> void:
	_new_life(CreatureBody.sample(4))
	var world := await _enter()
	if not _ready_for_life(world):
		return
	var life: Node3D = world._life
	life._sim.call("force_hour", 1.95)
	_needs_were = _needs(world)
	# Endormi, ni faim ni soif ne bougent (`vitals.rs`, `tire`) : elles bougent en marchant, avant.
	_down("swim_up")
	await _needs_go(world, "awake")
	_let_go()
	var den := Vector2(life._sim.call("den")) / 1000.0
	await world.travel(den, PI * 0.5 - float(life._site["mouth"]))
	_down("creature_act")
	await _until(func() -> bool: return life.is_resting() and life.hour() > 2.15, 40.0)
	var sleeps: bool = life.is_resting() and life.hour() > 2.15
	if _able_to("a pause asleep", sleeps, "it did not sleep into the night"):
		var told := await _still(world, "asleep")
		await _shot("pause-nuit")
		_let_go()
		_check("it still sleeps behind the menu", life.is_resting())
		if not told.is_empty():
			# Une nuit dormie avance dix fois plus vite : la reprise se juge au sommeil.
			await _press(KEY_ESCAPE)
			await _wait(1.0)
			_check("the menu does not wake it, key let go", life.is_resting() and not paused)
			_down("swim_up")
			await _wait(0.5)
			_check("a step does", not life.is_resting())
	_let_go()
	await _die_and_rise(world, den)


func _die_and_rise(world: Node3D, den: Vector2) -> void:
	var life: Node3D = world._life
	# Au gîte, aucun coup ne porte ; la première mort est rattrapée, puis trente secondes de répit.
	await world.travel(den + Vector2(40.0, 0.0), 0.0)
	for i in 120:
		if life.now["over"]:
			break
		life._on_struck(0, 0)
		await _wait(1.0)
	if not _able_to("no pause while dead", life.now["over"], "it did not die"):
		return
	await _press(KEY_ESCAPE)
	await _pad(JOY_BUTTON_START)
	_check("while dead, the menu opened then closed", not world.in_menu and life._veil.visible)
	await _press(KEY_ESCAPE)
	_check("no pause while dead, only the menu", world.in_menu and not world.paused and not paused)
	await _shot("menu-morte")
	await _press(KEY_ESCAPE)
	await _wait(3.0)
	_down("creature_act")
	await _wait(0.2)
	_let_go()
	await _until(func() -> bool: return world.is_open and not life.now["over"], 60.0)
	_check("the veil kept its key: it rises", world.is_open and not life.now["over"])
	await _wait(1.0)
	await _press(KEY_ESCAPE)
	_check("then the pause opens again", world.paused and paused)
	await _press(KEY_ESCAPE)


# --- Une pause ---


## Intouchable le temps du voyage seulement : la règle remplit alors les besoins à chaque pas, et
## une pause n'aurait plus rien à arrêter.
func _travel(world: Node3D, way: Callable) -> Variant:
	var sim: RefCounted = world._life._sim
	sim.call("set_untouchable", true)
	var there: Variant = await way.call(world)
	sim.call("set_untouchable", false)
	_needs_were = _needs(world)
	return there


func _needs(world: Node3D) -> Dictionary:
	var rule: Dictionary = world._life._sim.call("state")
	var out := {}
	for key in NEEDS:
		out[key] = rule[key]
	return out


## Chacun a bougé depuis le voyage ; sinon les trouver pareils après la pause ne dirait rien.
func _needs_go(world: Node3D, what: String) -> bool:
	var stuck := func() -> Array:
		var now := _needs(world)
		return NEEDS.filter(func(key: String) -> bool: return now[key] == _needs_were[key])
	await _until(func() -> bool: return stuck.call().is_empty(), 20.0)
	var left: Array = stuck.call()
	_check(
		"%s: hour, hunger and thirst each move before (still: %s)" % [what, left], left.is_empty()
	)
	return left.is_empty()


func _ready_for_life(world: Node3D) -> bool:
	var there: bool = world != null and world.get("is_open") == true
	if not _able_to("the open world", there, "it did not open in %d s" % PATIENCE):
		return false
	return (
		_able_to("a pause", world._pause != null, "the open world has no pause menu")
		and _able_to("a life", world._life._sim != null, "WildSim is missing from the bridge")
	)


## Sans pause, tout ce qu'on va comparer bouge : sinon la comparaison ne dirait rien.
func _goes_by_itself(world: Node3D) -> bool:
	var beasts := func() -> bool: return not _told(world)["beasts"].is_empty()
	await _until(beasts, 90.0)
	if not _able_to("beasts stand still", beasts.call(), "none came within 90 s"):
		return false
	var before := _told(world)
	_down("swim_up")
	await _wait(2.0)
	await _until(func() -> bool: return _told(world)["beasts"] != before["beasts"], 30.0)
	_let_go()
	var after := _told(world)
	var stuck := before.keys().filter(func(key: String) -> bool: return before[key] == after[key])
	# Le souffle est plein tant qu'on marche ; il se compare en vol et sous l'eau.
	stuck.erase("breath")
	stuck.erase("lungs")
	_check("without a pause, all of it moves (still: %s)" % [stuck], stuck.is_empty())
	return stuck.is_empty()


## Échap, puis `STILL` secondes : rend ce qui vivait à l'ouverture ; vide si rien ne s'est ouvert.
func _still(world: Node3D, what: String) -> Dictionary:
	if not await _needs_go(world, what):
		return {}
	var loud := _playing(world)
	await _press(KEY_ESCAPE)
	var opened: bool = world.paused and paused and world._pause.screen == &"pause"
	if not _able_to("a pause %s" % what, opened, "Escape did not open it"):
		return {}
	var before := _told(world)
	_check("%s: the opening keeps the life" % what, _place_kept() == before["place"])
	var since := Time.get_ticks_msec()
	var frames := 0
	_check("%s: nothing else runs %s" % [what, _awake(world)], _awake(world).is_empty())
	while Time.get_ticks_msec() - since < STILL * 1000.0:
		await process_frame
		frames += 1
	_check("%s: the menu lives on (%d pictures)" % [what, frames], frames > STILL * 5.0)
	var after := _told(world)
	for key: String in before:
		_check("%s: %s stands still" % [what, key], before[key] == after[key])
	for key in NEEDS:
		var pair := [what, key, before["rule"][key], after["rule"][key]]
		_check("%s: %s is the same (%.4f, %.4f)" % pair, before["rule"][key] == after["rule"][key])
	_check("%s: the mouse is free" % what, Input.mouse_mode == Input.MOUSE_MODE_VISIBLE)
	_check("%s: the life's own display is away" % what, not world._life._layer.visible)
	var on := root.gui_get_focus_owner()
	_check("%s: the focus shows" % what, on is Button and _words(on) == "Reprendre")
	if _able_to("%s: the world is silent" % what, loud > 0, "nothing was playing before"):
		_check("%s: the world is silent" % what, _playing(world) == 0)
	return before


## Échap encore : tout repart d'où il était, sans rattraper le temps passé.
func _resume(world: Node3D, what: String, before: Dictionary) -> void:
	# Écrire l'image a pris plus d'une seconde : ce retard-là s'écoule encore dans la pause.
	for i in 2:
		await process_frame
	var since := Time.get_ticks_msec()
	await _press(KEY_ESCAPE)
	await _wait(0.4)
	var real := (Time.get_ticks_msec() - since) / 1000.0 + 0.1
	var after := _told(world)
	_check("%s: Escape goes back" % what, not world.paused and not paused)
	_check("%s: the camera has the mouse" % what, Input.mouse_mode == Input.MOUSE_MODE_CAPTURED)
	var played: float = after["clock"] - before["clock"]
	var told := "%s: %.2f s lived in %.2f s" % [what, played, real]
	_check(told, played > 0.0 and played <= real)
	var timers := [what, before["timer"], after["timer"]]
	told = "%s: the save timer too (%.2f s, then %.2f s)" % timers
	_check(told, after["timer"] - before["timer"] <= real)
	for key: String in ["hour", "hunger", "thirst", "heat"]:
		var gap := absf(float(after["rule"][key]) - float(before["rule"][key]))
		_check("%s: %s goes on (%.4f)" % [what, key, gap], gap < 0.02)
	var walked := Vector2(after["place"] - before["place"]).length() / 1000.0
	var most: float = maxf(_motor().top_speed, _motor().airspeed) * real + 0.5
	_check("%s: from the same place (%.2f m)" % [what, walked], walked < most)
	var farthest := 0.0
	for id: int in after["beasts"]:
		if before["beasts"].has(id):
			var leap: Vector2 = after["beasts"][id][0] - before["beasts"][id][0]
			farthest = maxf(farthest, leap.length())
	_check("%s: no beast leaps (%.2f m)" % [what, farthest], farthest < 25.0 * real)


func _awake(world: Node3D) -> Array[String]:
	var out: Array[String] = []
	var rows: Array[Node] = [world]
	while not rows.is_empty():
		var node: Node = rows.pop_back()
		var script: Script = node.get_script()
		if script != null and script.resource_path in AWAKE:
			continue
		if node.can_process():
			out.append(str(world.get_path_to(node)))
		rows.append_array(node.get_children())
	return out


## Tout ce que la pause doit arrêter.
func _told(world: Node3D) -> Dictionary:
	var able := _motor()
	var life: Node3D = world._life
	var beasts := {}
	for id: int in world._herds._beasts:
		var beast: RefCounted = world._herds._beasts[id]
		if beast.placed:
			beasts[id] = [beast.body.motor.position, beast.body.motor.heading]
	return {
		# L'heure, la faim, la soif, la chaleur, la noyade ; puis la vie et le pays.
		"rule": life._sim.call("state"),
		"life": life.saved(),
		"country": world.country.call("save"),
		"clock": life._time,
		"timer": world._since_save,
		"breath": able.breath,
		"lungs": able.lungs,
		"place": world.place_mm(),
		"body": [able.height, able.speed, able.rise, able.heading],
		"eye": world.land.walker.camera.global_transform,
		"beasts": beasts,
	}


## Les voix du monde qui sonnent, sans la musique : elle baisse, elle ne se coupe pas.
func _playing(world: Node3D) -> int:
	var count := 0
	for kind: String in ["AudioStreamPlayer", "AudioStreamPlayer2D", "AudioStreamPlayer3D"]:
		for voice: Node in world.find_children("*", kind, true, false):
			if voice.playing and voice.process_mode != Node.PROCESS_MODE_ALWAYS:
				count += int(not _is_music(world, voice))
	return count


func _is_music(world: Node3D, voice: Node) -> bool:
	var up := voice
	while up != world:
		if up.get_script() == world.Conductor:
			return true
		up = up.get_parent()
	return false


func _place_kept() -> Vector2i:
	var kept: Dictionary = _open_world.lineage_life(RECORD)
	return Vector2i(int(kept.get("x_mm", 0)), int(kept.get("y_mm", 0)))


# --- Les menus ---


func _pad_keys(world: Node3D) -> void:
	await _pad(JOY_BUTTON_B)
	_check("B does not pause the game", not world.paused)
	await _pad(JOY_BUTTON_START)
	_check("Start pauses", world.paused)
	await _pad(JOY_BUTTON_START)
	_check("Start goes back", not world.paused)
	await _pad(JOY_BUTTON_START)
	await _pad(JOY_BUTTON_B)
	_check("B closes the menu", not world.paused)
	await _press(KEY_ESCAPE)
	await _choose("Reprendre")
	_check("'Reprendre' goes back", not world.paused and not paused)


func _settings(world: Node3D) -> void:
	var ui: CanvasLayer = world._pause
	await _press(KEY_ESCAPE)
	_check("'Menu principal' is there", _button_shows("Menu principal"))
	_check("'Sortir de l'eau' is not", not _button_shows("Sortir de l'eau"))
	await _choose("Options")
	_check("the options open, the world waits", ui.screen == &"options" and paused)
	# Le menu de pause met 0,18 s à s'effacer derrière.
	await _wait(0.4)
	await _shot("pause-options")
	var before: float = world._life._root.scale.y
	var sizes: Array[Node] = ui._options.find_children("*", "Range", true, false)
	if _able_to("the size of the interface", not sizes.is_empty(), "no slider"):
		sizes[0].grab_focus()
		await _press(KEY_RIGHT)
		_check("the size reaches the display of the life", world._life._root.scale.y > before)
		await _press(KEY_LEFT)
	await _picture_settings(world)
	await _choose("Commandes")
	await _choose("En jeu")
	_check("the pointer of the cell is hidden", not _label_shows("Pointeur, en cellule"))
	_check("the flight setting is there", _label_shows("En vol, pousser en avant fait piquer"))
	await _press(KEY_ESCAPE)
	await _choose("Confort et lisibilité")
	_check("no storm setting", not _label_shows("Réduire les éclairs"))
	_check("the contrast is there", _label_shows("Contraste renforcé"))
	await _press(KEY_ESCAPE)
	await _choose("Touches")
	_check("the keys of the body", _label_shows("Bondir, voler, remonter"))
	_check("not those of the cell", not _button_shows("Dans l’eau"))
	_check("not the call, which nothing hears", not _label_shows("Crier"))
	await _choose("Dans le monde")
	_check("nor once the tab is pressed", not _label_shows("Crier") and _label_shows("Courir"))
	await _shot("pause-touches")
	await _press(KEY_ESCAPE)
	_check("Escape: back to the options", ui.screen == &"options" and paused)
	await _press(KEY_ESCAPE)
	_check("Escape: back to the pause", ui.screen == &"pause" and paused)
	await _press(KEY_ESCAPE)
	_check("Escape: back to the world", not world.paused and not paused)


## Un préréglage choisi se voit sans fermer le menu, herbe comprise.
func _picture_settings(world: Node3D) -> void:
	await _choose("Image")
	var preset: Control = world._pause._image._preset
	var first: String = world.land._profile["name"]
	var grass := _grass(world)
	preset.grab_focus()
	var way := KEY_LEFT if preset.selected > 0 else KEY_RIGHT
	await _press(way)
	await _wait(0.5)
	var second: String = world.land._profile["name"]
	_check("the picture changes at once (%s, %s)" % [first, second], paused and first != second)
	if _able_to("the grass stays", grass > 0, "there was none"):
		_check("the grass stays (%d, %d tiles)" % [grass, _grass(world)], _grass(world) > 0)
	await _shot("pause-image")
	await _press(KEY_RIGHT if way == KEY_LEFT else KEY_LEFT)
	await _wait(0.5)
	await _pushed_settings(world)
	await _press(KEY_ESCAPE)


## Basculés puis remis à la touche : chacun se lit aussitôt là où l'image le prend, et rien ne bouge
## dans le monde.
func _pushed_settings(world: Node3D) -> void:
	var menu: Control = world._pause._image
	var still := _told(world)
	for key in PUSHED:
		var widget: Control = menu._widgets[key]
		for i in menu._pages.size():
			if menu._pages[i].is_ancestor_of(widget) and not menu._pages[i].visible:
				await _choose(_words(menu._tabs[i]))
		if not _able_to("'%s' in pause" % key, widget.is_visible_in_tree(), "it is not on screen"):
			continue
		widget.grab_focus()
		var first: Variant = _read(world, key)
		await _press(KEY_ENTER)
		var second: Variant = _read(world, key)
		await _press(KEY_ENTER)
		var third: Variant = _read(world, key)
		var told := "'%s' reaches the picture in pause (%s, %s, %s)" % [key, first, second, third]
		_check(told, paused and first != second and first == third)
	var after := _told(world)
	for key: String in still:
		_check("the settings leave alone: %s" % key, still[key] == after[key])


func _read(world: Node3D, key: String) -> Variant:
	match key:
		"dof":
			return world.land._lens.dof_blur_far_enabled
		"sky_reflection":
			return world._lakes._matter.get_shader_parameter(key)
	# Sans aucun de ses effets, la passe est cachée et garde ses dernières valeurs.
	var grade: CanvasLayer = world.land._grade
	return grade._paint.get_shader_parameter(key) if grade.visible else 0.0


func _grass(world: Node3D) -> int:
	var count := 0
	for tile: Node3D in world.land._cover.find_children("*", "MultiMeshInstance3D", true, false):
		count += int(tile.visible)
	return count


## Alt+Tab ne se joue pas par une touche : l'annonce que le système envoie au jeu. Sans joueur
## devant (`watched`, faux dans une preuve), la souris seule est rendue.
func _other_window(world: Node3D) -> void:
	world.propagate_notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	var free := Input.mouse_mode == Input.MOUSE_MODE_VISIBLE
	_check("another window: the mouse is free, no pause", free and not world.paused)
	for down: bool in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.position = root.get_visible_rect().get_center()
		click.global_position = click.position
		click.pressed = down
		Input.parse_input_event(click)
		await _wait(0.12)
	_check("a click takes it again", Input.mouse_mode == Input.MOUSE_MODE_CAPTURED)
	world.watched = true
	world.propagate_notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	_check("another window, a player there: the pause", world.in_menu and world.paused and paused)
	world.watched = false
	await _press(KEY_ESCAPE)
	_check("and Escape goes back", not world.in_menu and not paused)


## La vie ne s'écrit pas : le menu le dit à l'ouverture et en partant, un réessai raté se voit, et
## le joueur le lit aussi dès la reprise. Trois écritures ratées, donc trois lignes d'erreur :
## `seance.sh` n'accepte que celles-là.
func _unwritten(world: Node3D) -> void:
	var file: RefCounted = world._file
	world._file = _open_world.book(NOWHERE)
	# La sauvegarde régulière en ajouterait une.
	world._since_save = 0.0
	# Une autre phrase est à l'écran : elle ne doit pas retarder la nouvelle.
	world._life._say_words("Essai.")
	await _until(func() -> bool: return _label_shows("Essai."), 10.0)
	_check("another message is on screen", _label_shows("Essai."))
	print("PAUSE: expecting 3 errors: OPEN WORLD: cannot write %s" % RECORD)
	await _press(KEY_ESCAPE)
	_check("the pause opens all the same", world.paused)
	_check("and says why in the menu", _label_shows(LOST_WORDS))
	await _wait(0.5)
	await _shot("pause-pas-gardee-1")
	await _press(KEY_ENTER)
	_check("a failed retry is told anew", world.paused and _label_shows(LOST_WORDS + " Essai 2."))
	await _wait(0.5)
	await _shot("pause-pas-gardee-2")
	await _press(KEY_ESCAPE)
	await _wait(0.4)
	_check("closed, the reason reads at once", not world.paused and _label_shows(LOST_WORDS))
	world._file = file
	await _press(KEY_ESCAPE)
	_check("written, the menu is the usual one", _button_shows("Quitter"))
	world._file = _open_world.book(NOWHERE)
	await _choose("Menu principal")
	_check("leaving is held back", current_scene == world and world.in_menu and paused)
	_check("the words are there", _label_shows(LOST_WORDS))
	world._file = file
	print("PAUSE: no more errors expected")
	await _press(KEY_ENTER)
	_check("a good retry says so", world.paused and _label_shows("Partie gardée."))
	await _wait(0.5)
	await _shot("pause-gardee")
	await _press(KEY_ESCAPE)


## Par le menu principal et « Continuer » : la même vie, à la même place.
func _home_and_back(world: Node3D) -> Node3D:
	await _press(KEY_ESCAPE)
	var left := _told(world)
	await _choose("Menu principal")
	var home := func() -> bool:
		var ui: Variant = current_scene.get("_ui") if current_scene != null else null
		return ui != null and ui.screen == &"home"
	await _until(home, 60.0)
	if not _able_to("'Menu principal'", home.call(), "the menu did not come"):
		return null
	_check("the menu is not paused", not paused)
	_check("the life is kept", _place_kept() == left["place"])
	await _wait(2.5)
	await _shot("menu-principal")
	await _choose("Continuer")
	var back := func() -> bool:
		return current_scene != null and current_scene.get("is_open") == true
	await _until(back, PATIENCE)
	if not _able_to("'Continuer'", back.call(), "the world did not open"):
		return null
	var after := _told(current_scene)
	var gap := Vector2(after["place"] - left["place"]).length() / 1000.0
	_check("the same place (%.2f m off)" % gap, gap < 2.0)
	for key: String in ["hour", "hunger", "thirst"]:
		var off := absf(float(after["rule"][key]) - float(left["rule"][key]))
		_check("the same %s (%.4f off)" % [key, off], off < 0.02)
	await _wait(2.0)
	return current_scene


func _quit_by_menu(world: Node3D) -> void:
	await _press(KEY_ESCAPE)
	if not _able_to("'Quitter'", world.paused, "the pause did not open"):
		return
	_ending = world.place_mm()
	await _choose("Quitter")
	await _wait(10.0)
	_ending = Vector2i.MAX
	_check("'Quitter' leaves the game", false)


# --- Mains et yeux ---


## La même vie, avec un menu derrière, comme pour un joueur.
func _enter() -> Node3D:
	# Le numéro, pas le nœud : la scène quittée est libérée pendant l'attente.
	var before := current_scene.get_instance_id() if current_scene != null else 0
	_open_world.launch = {"record": RECORD, "menu": ""}
	change_scene_to_file(WORLD)
	var there := func() -> bool:
		var fresh := current_scene != null and current_scene.get_instance_id() != before
		return fresh and current_scene.get("is_open") == true
	await _until(there, PATIENCE)
	await process_frame
	return current_scene


func _press(code: Key) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		Input.parse_input_event(event)
		await _wait(0.12)


func _pad(button: JoyButton) -> void:
	for down: bool in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = down
		Input.parse_input_event(event)
		await _wait(0.12)


## Va jusqu'au bouton avec les flèches, la ligne d'abord, puis le presse : gauche et droite, sur
## une autre ligne, changeraient un réglage.
func _choose(words: String) -> void:
	var goal: Button = null
	for one: Button in root.find_children("*", "Button", true, false):
		if goal == null and one.is_visible_in_tree() and _words(one).begins_with(words):
			goal = one
	for i in 30:
		var on := root.gui_get_focus_owner()
		if goal == null or on == null:
			break
		if on == goal:
			await _press(KEY_ENTER)
			return
		var way := goal.get_global_rect().get_center() - on.get_global_rect().get_center()
		var key := KEY_RIGHT if way.x > 0.0 else KEY_LEFT
		if absf(way.y) > 20.0:
			key = KEY_DOWN if way.y > 0.0 else KEY_UP
		await _press(key)
	_check("a button named '%s' within reach of the arrows" % words, false)


func _words(button: Button) -> String:
	var parts := [button.text]
	for label: Label in button.find_children("*", "Label", true, false):
		parts.append(label.text)
	return " ".join(parts).strip_edges()


func _button_shows(words: String) -> bool:
	return root.find_children("*", "Button", true, false).any(
		func(one: Button) -> bool: return one.is_visible_in_tree() and _words(one) == words
	)


func _label_shows(words: String) -> bool:
	return root.find_children("*", "Label", true, false).any(
		func(one: Label) -> bool: return one.is_visible_in_tree() and one.text == words
	)


func _check(what: String, good: bool) -> void:
	print("PAUSE: %s: %s" % [what, "yes" if good else "NO"])
	if not good:
		_bad.append(what)
