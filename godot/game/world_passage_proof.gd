extends "res://game/lineage_proof_tools.gd"
## Preuve du passage des lignées vers le monde ouvert, par de vraies touches, menu compris :
##
##   godot --path godot --script res://game/world_passage_proof.gd -- --passage=… --out=<dossier>
##
## `resume` : « Continuer » mène au monde ouvert ; marche, note où elle est, revient au menu par
## la pause, y retourne et compare. `shore` : « Ancienne rive », puis retour au menu. `again` : la
## lignée en cours est recommencée. `menu` : l'image du menu. `refused` : une rive d'avant, le
## disque refuse la vie, la porte reste fermée, puis s'ouvre. `unsaved` : une cellule qui ne s'écrit plus
## retient la croix de la fenêtre, une fois. Rend `PASSAGE: PASS`.
##
## `bare` : sans affichage (`--headless`), sur des parties qu'il écrit lui-même, donc dans un
## dossier `APPDATA` dont le nom contient `essai` ; il s'arrête où il faudrait dessiner.
## `--only=<cas>` ne joue qu'un cas (`_bare`).
##
## `APPDATA` doit être un dossier d'essai : ce sont les fichiers d'un joueur qui servent.
## `--expect=<étiquette>` compare la faune et le corps à ceux d'un passage noté sous ce nom.

const GAME := "res://scenes/game.tscn"
const LifeCards := preload("res://game/life_cards.gd")
const Bindings := preload("res://ui/bindings.gd")
const World := preload("res://game/game_world.gd")
const OpenLand := preload("res://world/open_land.gd")
## Le monde ouvert met longtemps à venir (s).
const LONG := 260.0

var _options := {}
var _out := ""
var _missed: Array[String] = []


## Un sol dont la carte n'arrive jamais, comme si son fil était mort.
class DeadSource:
	extends RefCounted

	func is_ready() -> bool:
		return false


class DeadLand:
	extends OpenLand

	func _init() -> void:
		ground = OpenGround.new()
		ground.source = DeadSource.new()

	func _ready() -> void:
		add_child(ground)

	func _process(_delta: float) -> void:
		pass

	func _exit_tree() -> void:
		pass


## Le vrai monde, sa vraie attente, sur ce sol-là.
class DeadWorld:
	extends OpenWorld

	func _ready() -> void:
		options = launch
		launch = {}
		land = DeadLand.new()
		add_child(land)
		await _wake({})


## Le vrai monde, et un corps de joueur que rien ne sait bâtir.
class BodilessWorld:
	extends OpenWorld

	func _grow_player() -> void:
		player.grow(PackedByteArray(), {})


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=")
		_options[parts[0]] = parts[1] if parts.size() > 1 else ""
	_out = _options["out"]
	var home := OS.get_environment("APPDATA").replace("\\", "/").get_file()
	if _options["passage"] == "bare" and not home.contains("essai"):
		print("PASSAGE: REFUSED (APPDATA n'est pas un dossier d'essai)")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(_out)
	if _options["passage"] == "bare":
		_bare.call_deferred()
		return
	change_scene_to_file(GAME)
	_run.call_deferred()


func _run() -> void:
	await _menu()
	match _options["passage"]:
		"resume":
			await _resume()
		"shore":
			await _shore()
		"again":
			await _again()
		"refused":
			await _refused()
		"unsaved":
			await _unsaved()
		_:
			await _shot("menu")
	_verdict()


func _verdict() -> void:
	print("PASSAGE: %s" % ("PASS" if _missed.is_empty() else "FAIL " + ", ".join(_missed)))
	quit()


# --- Sans affichage ---


## Chaque cas pose ses parties, puis part d'un menu neuf.
func _bare() -> void:
	_first = CreatureBody.heir(Lineages.recipe("darter"))
	_last = _first
	var cases := {
		"kyste": _kyste_stops,
		"spoiled": _spoiled_life,
		"spoiled-world": _spoiled_world,
		"older": _older_copy,
		"unkept": _unkept_cell,
		"closed": _closed_world,
		"late": _late_world,
		"replaced": _replaced_world,
		"globe": _back_from_the_globe,
		"held": _held_elsewhere,
		"newer": _newer_version,
	}
	# Un passage coupé en route a pu laisser le disque bouché.
	_block(DARTER, false)
	for name: String in cases:
		if str(_options.get("only", name)) == name:
			print("PASSAGE: --- %s" % name)
			await cases[name].call()
	_clean()
	_verdict()


## Le menu, comme au lancement, sur les parties du moment.
func _home() -> Node:
	var memory := ConfigFile.new()
	memory.set_value("lineage", "last", "darter")
	memory.save("user://memory.cfg")
	change_scene_to_file(GAME)
	await process_frame
	await _menu()
	return current_scene


## « Continuer » dans la partie de cellule de la lignée.
func _into_the_water() -> Node:
	_clean()
	SaveFile.new(DARTER).write(_cell())
	var game := await _home()
	await _choose("Continuer")
	await _until(func() -> bool: return game._world != null and not game._changing)
	await _until(func() -> bool: return game._world.me.get("id", 0) != 0)
	await _wait(1.0)
	return game


## Dans le Kyste, l'eau et le guide attendent ; ils repartent quand il s'ouvre.
func _kyste_stops() -> void:
	var game := await _into_the_water()
	var alive: bool = game._world.can_process() and game._guide.can_process()
	_check("the water lives", alive)
	await _pad(JOY_BUTTON_PADDLE1)
	game._on_event({"type": World.DRAFTED})
	var named := Bindings.pad_name("cyst") + " : former un Kyste"
	_check("after the pad, its button is named", _notice_begins(game, named))
	await _press(KEY_F9)
	game._on_event({"type": World.DRAFTED})
	named = Bindings.key_name("cyst") + " : former un Kyste"
	_check("after the keyboard, its key is named", _notice_begins(game, named))
	await _press(KEY_E)
	_check("the Kyste is formed", game._kyste != null)
	if game._kyste == null:
		return
	var asleep: bool = not game._world.can_process() and not game._guide.can_process()
	_check("the water and the guide wait for it", asleep)
	var before: Vector2 = game._world.me["pos"]
	await _hold("swim_up", 1.0)
	_check("a push of an organelle does not swim", game._world.me["pos"] == before)
	game._kyste.closed.emit()
	await _wait(0.3)
	var back: bool = game._world.can_process() and game._guide.can_process()
	_check("the water lives again", back and game._ui.screen == &"hud")


func _resume() -> void:
	await _shot("menu")
	var first := await _through("Continuer")
	var label := str(_options.get("expect", ""))
	if not label.is_empty():
		_compare(label, first)
	await _shot("monde")
	await _hold("swim_up", 5.0)
	await _wait(1.0)
	var left := _told(current_scene)
	if Vector2(left["at"] - first["at"]).length() < 1000.0:
		# Au fond de son gîte, il a un mur devant lui.
		await _hold("swim_down", 5.0)
		await _wait(1.0)
		left = _told(current_scene)
	print("PASSAGE: walked %.1f m" % (Vector2(left["at"] - first["at"]).length() / 1000.0))
	_check("it walks", Vector2(left["at"] - first["at"]).length() > 1000.0)
	await _press(KEY_ESCAPE)
	await _choose("Menu principal")
	await _menu()
	await _shot("menu-apres")
	var back := await _through("Continuer")
	_check("same planet", back["seed"] == left["seed"] and back["site"] == left["site"])
	_check("same bodies", back["body"] == left["body"] and back["born"] == left["born"])
	_check("same species", back["species"] == left["species"] and back["species"] != 0)
	_check("same day", back["day"] == left["day"])
	var gap := Vector2(back["at"] - left["at"]).length() / 1000.0
	_check("same place (%.2f m off)" % gap, gap < 2.0)
	_check("same hunger", absf(back["hunger"] - left["hunger"]) < 0.02)
	_check("same thirst", absf(back["thirst"] - left["thirst"]) < 0.02)
	await _shot("monde-repris")


## Par le menu jusqu'au monde ouvert, jouable.
func _through(words: String) -> Dictionary:
	await _choose(words)
	await _until(
		func() -> bool: return current_scene != null and current_scene.get("is_open") == true
	)
	await _wait(3.0)
	var told := _told(current_scene)
	print("PASSAGE: in the world %s" % told)
	return told


func _told(world: Node) -> Dictionary:
	var record: Dictionary = world._record
	var herds: RefCounted = world._herds._sim
	var species := []
	if herds != null:
		for number: int in herds.call("species_count"):
			var body: Dictionary = herds.call("body", number)
			species.append([number, body.get("mass_g", 0), body.get("legs", 0), body.get("gap", 0)])
	var now: Dictionary = world._life.now
	return {
		"seed": world._seed,
		"site": world._site,
		"at": world.place_mm(),
		"body": hash(world.player._recipe),
		"born": hash(record["born"]),
		"species": hash(species) if not species.is_empty() else 0,
		"day": now["day"],
		"hunger": now["hunger"],
		"thirst": now["thirst"],
		"build": hash(world.build),
	}


## Ce qui ne doit pas dépendre du lancement du jeu : noté la première fois, comparé ensuite.
func _compare(label: String, told: Dictionary) -> void:
	var path := _out.path_join("vu-%s.txt" % label)
	var kept := {}
	for key: String in ["seed", "site", "body", "born", "species", "build", "at", "day"]:
		kept[key] = told[key]
	if FileAccess.file_exists(path):
		var before: Dictionary = str_to_var(FileAccess.get_file_as_string(path))
		for key: String in ["seed", "site", "body", "born", "species", "build"]:
			_check("%s as in the run before" % key, before[key] == kept[key])
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(var_to_str(kept))


func _shore() -> void:
	await _choose("Ancienne rive")
	var game := current_scene
	await _until(
		func() -> bool:
			return game._shore != null and game._shore._ready_to_play and not game._changing
	)
	await _wait(4.0)
	var shore: Node = game._shore
	print(
		(
			"PASSAGE: shore seed %s, site %s, day %d, body %d"
			% [shore.state["seed"], shore.state["site"], shore._day, hash(shore.player._recipe)]
		)
	)
	var life: Dictionary = game.OpenDoor.life(game._save.path)
	if not life.is_empty():
		var worn: PackedByteArray = Marshalls.base64_to_raw(life["born"])
		_check("the body of the lineage", shore.player._recipe == worn)
		_check("its planet", int(shore.state["seed"]) == int(life["seed"]))
	await _shot("rive")
	game._go_home()
	await _wait(1.0)
	await _menu()
	await _shot("menu-apres-rive")


func _again() -> void:
	await _choose("Nouvelle lignée")
	await _wait(1.0)
	await _shot("lignees")
	await _choose("Recommencer")
	await _choose("Laisser vivre sans toi")
	await _wait(1.0)
	await _choose("Vive")
	var game := current_scene
	await _until(func() -> bool: return game._stage != null and "world_seed" in game._stage)
	await _wait(2.0)
	await _until(func() -> bool: return game._stage.is_planet_ready() and not game._changing)
	await _wait(3.0)
	await _press(KEY_ENTER)
	await _until(func() -> bool: return game._world != null)
	await _wait(3.0)
	print("PASSAGE: new life, seed %s" % game._world.seed_text())
	game._go_home()
	await _wait(1.0)
	await _menu()
	await _shot("menu-recommence")


## Une vie de lignée dont rien ne se lit plus : le menu et les cartes le disent, « Continuer »
## n'ouvre pas la cellule d'avant à sa place, et la rouvre si le joueur le demande.
func _spoiled_life() -> void:
	_lay_spoiled()
	var before := _all()
	var game := await _home()
	_check("the menu says it", _shows(game._ui.home(), "Sauvegarde abîmée"))
	var first := root.gui_get_focus_owner()
	_check("a fresh start is held", first != null and _words(first).begins_with("Nouvelle"))
	await _choose("Continuer")
	await _wait(0.3)
	_check("a card, and no water", game._ui.screen == &"result" and game._world == null)
	_check("it is told", _shows(game._ui.root(), "Sauvegarde abîmée"))
	var on := root.gui_get_focus_owner()
	_check("the way that costs nothing is held", on != null and _words(on).begins_with("Menu"))
	_check("nothing has moved", _all() == before)
	await _shot("vie-abimee")
	await _choose("Menu principal")
	await _wait(0.3)
	_check("back to the menu", game._ui.screen == &"home" and not game._changing)
	_check("which still says it", _shows(game._ui.home(), "Sauvegarde abîmée"))
	await _choose("Continuer")
	await _wait(0.3)
	await _choose("Reprendre la cellule")
	await _until(func() -> bool: return game._world != null and not game._changing)
	_check("the cell, when asked for", game._world.seed_text() == "5")
	for name: String in before:
		_check("%s is kept" % name, _all().values().has(before[name]))
	_check("and is no longer in the way", not game.OpenDoor.is_spoiled(DARTER))
	# Sans cellule non plus : rien à reprendre, et la place se laisse.
	_lay_spoiled()
	_halve(DARTER)
	game = await _home()
	await _choose("Continuer")
	await _wait(0.3)
	var there := _buttons()
	_check("nothing before: only the menu, among %s" % [there], there == ["Menu principal"])


func _lay_spoiled() -> void:
	_clean()
	_write(_life(), DARTER)
	_write(_life({"day": 13}), DARTER, false)
	_halve(OpenDoor.beside(DARTER))
	_halve(OpenDoor.beside(DARTER) + ".bak")


## La même chose pour la vie sans lignée : son bouton reste, et dit pourquoi il n'ouvre rien.
func _spoiled_world() -> void:
	_clean()
	var file := OpenWorld.plain(OpenWorld.SAVE)
	for day in [11, 12]:
		file.write(OpenWorld.OpenSave.parted(_life({"day": day, "id": "a"})))
	for end: String in ["", ".bak"]:
		_halve(OpenWorld.SAVE + end)
	var before := _all()
	var game := await _home()
	await _choose("Reprendre le monde ouvert")
	await _wait(0.3)
	_check("a card, and no door", current_scene == game and game._ui.screen == &"result")
	_check("it is told", _shows(game._ui.root(), "Sauvegarde abîmée"))
	await _choose("Menu principal")
	await _wait(0.3)
	_check("back to the menu", game._ui.screen == &"home" and not game._changing)
	_check("nothing has moved", _all() == before)


## La copie d'avant prend le relais : une phrase le dit au menu, et s'en va avec lui.
func _older_copy() -> void:
	_clean()
	_write(_life({"day": 11}), DARTER)
	_write(_life(), DARTER, false)
	var game := await _home()
	_check("a sound life: nothing to say", not _notice_begins(game, "Ta dernière"))
	_halve(OpenDoor.beside(DARTER))
	game = await _home()
	_check("the day before", _shows(game._ui.home(), "Monde ouvert, jour 11, La Saumure"))
	_check("the player knows why", _notice_begins(game, "Ta dernière sauvegarde est abîmée"))


## Une cellule qui ne s'écrit pas : la pause le dit, « Réessayer de garder » ne part jamais, et seul
## le bouton qui l'annonce part sans garder. Devant une carte, la croix est retenue une fois.
func _unkept_cell() -> void:
	var game := await _into_the_water()
	var menu: Control = game._ui.pause_menu()
	var before := FileAccess.get_file_as_bytes(DARTER)
	_block(DARTER, true)
	print("PASSAGE: expecting errors: GAME: the game could not be saved")
	game._temper = 2
	await _press(KEY_ESCAPE)
	_check("the pause keeps, and says it could not", _shows(menu, game.LOST) and menu.lost)
	var there := _buttons()
	for words: String in ["Réessayer de garder", "Menu principal, sans garder"]:
		_check("« %s » is there" % words, there.has(words))
	_check("the retry has the hand", root.gui_get_focus_owner() == menu.retry)
	await _press(KEY_ENTER)
	await _wait(0.5)
	_check("a failed retry does not leave", game._world != null and not game._changing)
	_check("and counts", _shows(menu, game.LOST + " Essai 2."))
	await _press(KEY_ESCAPE)
	_check("back in the water", game._ui.screen == &"hud" and game._world.can_process())
	await _press(KEY_ESCAPE)
	_check("the pause still offers the retry", menu.retry.is_visible_in_tree())
	_check("the game before is there", FileAccess.get_file_as_bytes(DARTER) == before)
	_block(DARTER, false)
	await _choose("Réessayer de garder")
	await _wait(0.5)
	_check("a good retry says so, and stays", _shows(menu, menu.KEPT) and game._world != null)
	_check("it is written", SaveFile.new(DARTER).read()["temper"] == 2)
	_check("the usual buttons again", not menu.lost and _buttons().has("Menu principal"))
	_block(DARTER, true)
	game._temper = 1
	await _choose("Menu principal")
	await _wait(0.5)
	_check("held back, in the pause", game._world != null and game._ui.screen == &"pause")
	_check("which says why", _shows(menu, game.LOST))
	_block(DARTER, false)
	game._temper = 2
	await _choose("Réessayer de garder")
	await _wait(0.5)
	await _press(KEY_ESCAPE)
	_block(DARTER, true)
	game._store()
	await _wait(game.UNSAVED_MS / 2000.0)
	game._store()
	await _wait(game.UNSAVED_MS / 2000.0 + 1.0)
	_check("a second notice lives its own time", _notice_begins(game, game.UNSAVED))
	await _wait(game.UNSAVED_MS / 2000.0)
	_check("then goes", not _notice_begins(game, game.UNSAVED))
	game._temper = 0
	game._show_report()
	await _wait(0.5)
	root.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	await _wait(0.5)
	_check("the cross is held back before a card", game._ui.screen == &"result" and game._warned)
	_check("and says what the next one does", _notice_begins(game, game.UNSAVED_HERE))
	game._on_report_choice(&"stay")
	await _wait(0.3)
	await _press(KEY_ESCAPE)
	await _choose("Menu principal, sans garder")
	await _until(func() -> bool: return game._ui.screen == &"home" and not game._changing)
	_check("the button that says so leaves without keeping", game._world == null)
	_check("nothing was written", SaveFile.new(DARTER).read()["temper"] == 2)
	_check("the pause starts afresh", not menu.lost and not game._warned)
	_block(DARTER, false)


## Le monde rend la place au menu : une vie abîmée depuis qu'on l'a choisie, puis une machine qui ne
## peut pas le dessiner, avec et sans lignée. Le menu dit pourquoi, une fois.
func _closed_world() -> void:
	_lay_spoiled()
	await _home()
	print("PASSAGE: expecting errors: OPEN WORLD: no life to read, this machine cannot draw")
	OpenDoor.step_through(self, DARTER)
	await _refusal_told("a damaged life", LifeCards.REFUSALS[&"spoiled"])
	if DisplayServer.get_name() != "headless":
		return
	var blind: String = LifeCards.REFUSALS[&"blind"]
	_clean()
	_write(_life(), DARTER)
	await _home()
	var before := _all()
	await _choose("Continuer")
	await _refusal_told("no picture for a lineage", blind)
	_check("its life is untouched", _all() == before)
	OpenDoor.pass_through(self, {"seed": "5", "site": "brine", "fresh": ""})
	await _refusal_told("no picture without a lineage", blind)
	change_scene_to_file(GAME)
	await process_frame
	await _menu()
	_check("told once", current_scene._ui.screen == &"home")


## Le monde ne répond plus : passé la limite, le menu revient et le dit, sans rien écrire. Sans menu
## (`--world=open`), la carte vient seule, et le jeu ne rouvre pas ce monde.
func _late_world() -> void:
	var late: String = LifeCards.REFUSALS.get(&"late", "?")
	print("PASSAGE: expecting errors: OPEN WORLD: giving up; Creature: invalid recipe")
	_clean()
	_write(_life(), DARTER)
	var before := _all()
	await _home()
	await _choose("Continuer")
	await _until(func() -> bool: return current_scene is OpenWorld)
	# Tout de suite : sans carte graphique, le vrai monde rend la place un instant plus tard.
	_run_out(current_scene, 0.0)
	await _refusal_told("through the door", late)
	await _wait(1.0)
	_check("the curtain is gone", not root.get_children().any(_is_door))
	_check("its life is untouched", _all() == before)
	OpenWorld.launch = {"menu": "", "fresh": ""}
	var world := _dead_world()
	await _wait(1.0)
	_check("it waits before the limit", current_scene == world and not world.is_open)
	_run_out(world)
	await _refusal_told("ground that never comes", late)
	_check("nothing is written", _all() == before)
	OpenWorld.launch = {"menu": "", "fresh": ""}
	_stand_in(BodilessWorld.new())
	await _refusal_told("a player without a body", LifeCards.REFUSALS[&"bodiless"])
	_check("nothing is written either", _all() == before)
	world = _dead_world()
	_run_out(world)
	var id := world.get_instance_id()
	await _until(func() -> bool: return not is_instance_id_valid(id), 10.0)
	await _wait(1.0)
	_check("without a menu: the world is gone", not is_instance_id_valid(id))
	_check("and does not come back", current_scene == null)
	_check("the card says why", _shows_anywhere(late))
	var there := _buttons()
	_check("one way out, among %s" % [there], there == ["Quitter"])
	var on := root.gui_get_focus_owner()
	_check("which has the hand", on is Button and _words(on) == "Quitter")
	for child in root.get_children():
		if child is CanvasLayer:
			child.queue_free()


func _dead_world() -> OpenWorld:
	return _stand_in(DeadWorld.new())


## Ce monde d'essai prend la place de la scène.
func _stand_in(world: OpenWorld) -> OpenWorld:
	if current_scene != null:
		current_scene.free()
	root.add_child(world)
	current_scene = world
	return world


## La limite, sans l'attendre : il n'en reste que `left` secondes.
func _run_out(world: Node, left := 0.5) -> void:
	var script: GDScript = OpenWorld
	world.set("_shut_for", float(script.get_script_constant_map().get("PATIENCE", 0.0)) - left)


func _is_door(node: Node) -> bool:
	return node is OpenDoor and not node.is_queued_for_deletion()


func _shows_anywhere(words: String) -> bool:
	return root.find_children("*", "Label", true, false).any(
		func(label: Label) -> bool: return label.is_visible_in_tree() and label.text == words
	)


## Une partie d'une version plus récente du jeu, par son format puis par sa `version` : le menu le
## dit, rien ne l'ouvre, ne la recommence ni ne la remplace, et ses fichiers ne bougent pas d'un octet.
func _newer_version() -> void:
	var ahead := {"version": OpenWorld.SAVE_VERSION + 1}
	for format: int in [2, 1]:
		_clean()
		_write(_life(), DARTER)
		_lay_raw(OpenDoor.beside(DARTER), format, _life(ahead))
		var before := _all()
		var game := await _home()
		_check("newer %d: the menu says so" % format, _offers("Continuer " + LifeCards.NEWER_TITLE))
		var first := root.gui_get_focus_owner()
		_check("a fresh start is held", first != null and _words(first).begins_with("Nouvelle"))
		await _choose("Continuer")
		await _wait(0.5)
		_check("a card, and no water", _shows_anywhere(LifeCards.NEWER) and game._world == null)
		await _choose("Menu principal")
		await _wait(0.5)
		game._on_lineage("darter", false)
		await _wait(0.5)
		_check("no fresh start over it", _shows_anywhere(LifeCards.NEWER) and not game._changing)
		await _choose("Menu principal")
		await _wait(0.5)
		_check("no write over it", not OpenWorld.book(OpenDoor.beside(DARTER)).write(_life()))
		_check("the files to the byte", _all() == before)
		_clean()
		_lay_raw(OpenWorld.SAVE, format, OpenWorld.OpenSave.parted(_life(ahead)))
		before = _all()
		game = await _home()
		for way: String in ["Reprendre le monde ouvert", "Monde ouvert"]:
			await _choose(way)
			await _wait(0.5)
			var told := current_scene == game and _shows_anywhere(LifeCards.NEWER)
			_check("newer %d: %s is refused" % [format, way], told and not game._to_open)
			await _choose("Menu principal")
			await _wait(0.5)
		_check("the world to the byte", _all() == before)
	# La partie elle-même, et le refus que le monde ouvert rend au menu.
	_clean()
	_lay_raw(DARTER, 2, _cell())
	var cell := _all()
	var game := await _home()
	_check("newer game: the menu says so", _offers("Continuer " + LifeCards.NEWER_TITLE))
	OpenWorld.refusal = &"newer"
	game = await _home_with_card()
	_check("refused by the open world: a card", _shows_anywhere(LifeCards.NEWER))
	await _choose("Menu principal")
	await _wait(0.5)
	_check("back to the menu, with the hand", game._ui.screen == &"home" and _holds("Nouvelle"))
	_check("the game to the byte", _all() == cell)
	_clean()


## Le menu s'ouvre derrière une carte.
func _home_with_card() -> Node:
	change_scene_to_file(GAME)
	await process_frame
	await _until(
		func() -> bool:
			var ui: Variant = current_scene.get("_ui") if current_scene != null else null
			return ui != null and ui.screen == &"result"
	)
	await _wait(0.5)
	return current_scene


## Un autre jeu tient la lignée : sans rien avoir écrit, puis à la première ouverture, puis entre le
## menu et le clic sur l'ancienne rive. Toujours le menu ou une carte, jamais un rideau qui reste baissé.
func _held_elsewhere() -> void:
	if not ClassDB.class_exists("SaveLock"):
		_check("this bridge has locks", false)
		return
	_clean()
	var other := _take_as_another(DARTER)
	var game := await _home()
	_check("held: open elsewhere", _offers("Continuer " + LifeCards.BUSY_HERE))
	await _choose("Continuer")
	await _wait(0.5)
	_check("held: the card says so", _shows_anywhere(LifeCards.BUSY))
	other = null
	await _choose("Réessayer")
	await _wait(1.5)
	_check("given back empty: the menu", game._ui.screen == &"home" and not game._changing)
	_check("with nothing to resume", not _offers("Continuer"))
	_check("the menu has the hand", _holds("Nouvelle"))
	_clean()
	DirAccess.remove_absolute("user://memory.cfg")
	other = _take_as_another("user://partie-%s.sav" % Lineages.ALL[0]["id"])
	change_scene_to_file(GAME)
	await process_frame
	await _menu()
	game = current_scene
	_check("first run twice: the menu", game._world == null and not game._changing)
	_check("nothing is remembered", not ConfigFile.new().load("user://memory.cfg") == OK)
	other = null
	_clean()
	_write(_life(), DARTER)
	var before := _all()
	game = await _home()
	other = _take_as_another(DARTER)
	await _choose("Ancienne rive")
	await _wait(0.5)
	_check("the shore taken meanwhile: a card", _shows_anywhere(LifeCards.BUSY))
	_check("no shore is open", game._shore == null)
	await _choose("Menu principal")
	await _wait(0.5)
	_check("the files to the byte", _all() == before)
	# La dernière lignée choisie n'a rien écrit : « Continuer » garde celle qui a une vie.
	other = null
	_clean()
	_write(_life(), "user://partie-%s.sav" % Lineages.ALL[1]["id"])
	game = await _home()
	_check("another lineage is offered", _offers("Continuer Monde ouvert, jour 12"))
	other = _take_as_another("user://partie-%s.sav" % Lineages.ALL[2]["id"])
	game._on_lineage(Lineages.ALL[2]["id"], false)
	await _wait(0.5)
	_check("a fresh start elsewhere: a card", _shows_anywhere(LifeCards.BUSY))
	await _choose("Menu principal")
	await _wait(0.5)
	_check("it is still offered", _offers("Continuer Monde ouvert, jour 12"))
	_check("and nothing hangs", game._ui.screen == &"home" and not game._changing)
	other = null


## Le verrou d'une partie, pris hors de `SaveFile` : pour le jeu, c'est un autre programme.
func _take_as_another(slot: String) -> RefCounted:
	DirAccess.make_dir_absolute("user://verrous")
	var place := "user://verrous/%s.verrou" % slot.get_file()
	var lock: RefCounted = ClassDB.instantiate("SaveLock")
	var found: int = lock.call("take", ProjectSettings.globalize_path(place))
	_check(
		"another game holds %s" % slot.get_file(),
		found == ClassDB.class_get_integer_constant("SaveLock", "TAKEN")
	)
	return lock


func _holds(words: String) -> bool:
	var on := root.gui_get_focus_owner()
	return on is Button and _words(on).begins_with(words)


func _offers(words: String) -> bool:
	return _buttons().any(func(name: String) -> bool: return name.begins_with(words))


## « Monde ouvert » quand une vie y attend : rien ne la remplace sans un avis.
func _replaced_world() -> void:
	_clean()
	OpenWorld.plain(OpenWorld.SAVE).write(OpenWorld.OpenSave.parted(_life({"id": "a"})))
	var before := _all()
	var game := await _home()
	await _choose("Monde ouvert")
	await _wait(0.5)
	_check("a card before the globe", game._ui.screen == &"result" and not game._to_open)
	_check("it is told", _shows(game._ui.root(), "Une vie t'attend déjà"))
	var on := root.gui_get_focus_owner()
	_check("the way back has the hand", on is Button and _words(on) == "Retour")
	await _press(KEY_ENTER)
	await _wait(0.5)
	_check("back to the menu", game._ui.screen == &"home" and not game._changing)
	await _choose("Monde ouvert")
	await _wait(0.5)
	await _choose("Commencer une autre vie")
	await _on_the_globe(game)
	_check("then the globe", game._to_open)
	_check("nothing has moved yet", _all() == before)
	_clean()
	game = await _home()
	await _choose("Monde ouvert")
	await _on_the_globe(game)
	_check("no life waits: straight to the globe", game._to_open)


## Échap ou B, sans fiche ouverte, ramène au menu tel qu'il était ; un lieu choisi compte.
func _back_from_the_globe() -> void:
	_lay_all()
	var before := _all()
	var game := await _home()
	await _again_with(game, "gleaner")
	await _press(KEY_RIGHT)
	_check("a place is shown", game._stage._picked >= 0)
	await _press(KEY_ESCAPE)
	await _wait(0.3)
	_check("Escape closes it first", game._stage._picked < 0 and not game._changing)
	await _press(KEY_ESCAPE)
	await _until(func() -> bool: return game._ui.screen == &"home" and not game._changing)
	_check("then goes back to the menu", game._stage != null and not "world_seed" in game._stage)
	_check("which offers the last lineage played", game._lineage == "darter" and not game._fresh)
	await _choose("Monde ouvert")
	await _on_the_globe(game)
	_check("for a life without a lineage", game._to_open)
	await _pad(JOY_BUTTON_B)
	await _until(func() -> bool: return game._ui.screen == &"home" and not game._changing)
	_check("B goes back too, and forgets it", not game._to_open)
	_check("nothing has moved", _all() == before)
	await _again_with(game, "gleaner")
	await _press(KEY_RIGHT)
	await _press(KEY_ENTER)
	await _until(func() -> bool: return game._stage != null and "cell_scene" in game._stage)
	_check("a place chosen leads to the opening, not to the open world", current_scene == game)
	var memory := ConfigFile.new()
	memory.load("user://memory.cfg")
	_check("and is the last lineage", memory.get_value("lineage", "last") == "gleaner")


## Recommence cette lignée, jusqu'au globe.
func _again_with(game: Node, id: String) -> void:
	await _open(id)
	await _tap(KEY_RIGHT)
	await _tap(KEY_ENTER)
	await _settle()
	await _tap(KEY_ENTER)
	await _on_the_globe(game)


func _on_the_globe(game: Node) -> void:
	await _until(func() -> bool: return game._stage != null and "world_seed" in game._stage)
	await _until(func() -> bool: return game._stage.is_planet_ready() and not game._changing)
	await _wait(1.0)


func _refusal_told(what: String, words: String) -> void:
	var old := current_scene.get_instance_id()
	await _until(
		func() -> bool:
			var ui: Variant = current_scene.get("_ui") if current_scene != null else null
			return ui != null and current_scene.get_instance_id() != old and ui.screen == &"result"
	)
	var ui: Node = current_scene._ui
	var title: String = LifeCards.TITLES[LifeCards.REFUSALS.find_key(words)]
	_check("%s: told" % what, _shows(ui.root(), title))
	_check("%s: why" % what, _shows(ui.root(), words))
	await _wait(1.0)
	await _choose("Menu principal")
	await _wait(0.3)
	_check("%s: then the menu" % what, ui.screen == &"home" and not current_scene._changing)


func _notice_begins(game: Node, words: String) -> bool:
	for label: Label in game._ui._notice.find_children("*", "Label", true, false):
		if label.is_visible_in_tree() and label.text.begins_with(words):
			return true
	return false


## Un dossier au nom du fichier temporaire : plus rien ne s'écrit, comme sur un disque plein.
func _block(path: String, on: bool) -> void:
	if on:
		DirAccess.make_dir_absolute(path + ".tmp")
	else:
		DirAccess.remove_absolute(path + ".tmp")


func _refused() -> void:
	var game := current_scene
	var slot: String = game._save.path
	var before := FileAccess.get_file_as_bytes(slot)
	_block(slot + ".monde", true)
	await _choose("Continuer")
	await _until(func() -> bool: return game._ui.screen == &"result")
	await _wait(1.5)
	await _shot("porte-fermee")
	_check("the game stays", current_scene == game and game.OpenDoor.life(slot).is_empty())
	_check("the shore game to the byte", FileAccess.get_file_as_bytes(slot) == before)
	_block(slot + ".monde", false)
	await _choose("Réessayer")
	await _until(
		func() -> bool: return current_scene != null and current_scene.get("is_open") == true
	)
	_check("then the door opens", current_scene.get("is_open") == true)
	_check("mouse taken", Input.mouse_mode == Input.MOUSE_MODE_CAPTURED)
	_check("the shore game still", FileAccess.get_file_as_bytes(slot) == before)


func _unsaved() -> void:
	await _choose("Continuer")
	var game := current_scene
	await _until(func() -> bool: return game._world != null and not game._changing)
	await _wait(3.0)
	var slot: String = game._save.path
	var before := FileAccess.get_file_as_bytes(slot)
	game._world.source().call("lineage")
	_block(slot, true)
	game._temper = 2 if game._temper != 2 else 1
	root.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	await _wait(1.0)
	_check("held back once", game._warned and game._ui.screen == &"pause")
	_check("it says so", _shows(game._ui.pause_menu(), game.LOST))
	await _shot("pas-gardee")
	_check("the game before", FileAccess.get_file_as_bytes(slot) == before)
	_block(slot, false)
	_check("then it writes", game._store() and not game._warned)


# --- Mains ---


func _menu() -> void:
	await _until(
		func() -> bool:
			var ui: Variant = current_scene.get("_ui") if current_scene != null else null
			return ui != null and ui.screen == &"home"
	)
	await _wait(2.5)
	print("PASSAGE: menu, %s" % [_buttons()])


func _buttons() -> Array:
	var found := []
	for button: Button in root.find_children("*", "Button", true, false):
		if button.is_visible_in_tree():
			found.append(_words(button))
	return found


func _shows(where: Control, words: String) -> bool:
	for label: Label in where.find_children("*", "Label", true, false):
		if label.is_visible_in_tree() and label.text == words:
			return true
	return false


func _words(button: Button) -> String:
	var parts := [button.text]
	for label: Label in button.find_children("*", "Label", true, false):
		parts.append(label.text)
	return " ".join(parts).strip_edges()


## Descend jusqu'au bouton avec les flèches, puis le presse.
func _choose(words: String) -> void:
	for key: Key in [KEY_DOWN, KEY_UP, KEY_RIGHT, KEY_DOWN]:
		for i in 14:
			var on := root.gui_get_focus_owner()
			if on is Button and _words(on).begins_with(words):
				await _press(KEY_ENTER)
				return
			await _press(key)
	_check("a button named %s, among %s" % [words, _buttons()], false)


func _hold(action: String, seconds: float) -> void:
	var event: InputEvent
	for bound: InputEvent in InputMap.action_get_events(action):
		if bound is InputEventKey:
			event = bound.duplicate()
	event.pressed = true
	Input.parse_input_event(event)
	await _wait(seconds)
	var up: InputEventKey = event.duplicate()
	up.pressed = false
	Input.parse_input_event(up)


func _press(code: Key) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		Input.parse_input_event(event)
		await _wait(0.12)


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func _until(done: Callable, most := LONG) -> void:
	var since := Time.get_ticks_msec()
	while not done.call():
		if Time.get_ticks_msec() - since > most * 1000.0:
			_check("in time", false)
			return
		await process_frame


func _shot(title: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_out.path_join(title + ".png"))


func _check(what: String, good: bool) -> void:
	print("PASSAGE: %s: %s" % [what, "yes" if good else "NO"])
	if not good:
		_missed.append(what)
