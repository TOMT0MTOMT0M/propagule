extends "res://game/world_passage_proof.gd"
## Preuve de ce que la cellule garde et de ce qui l'arrête, sans affichage, par de vraies touches :
##
##   godot --headless --path godot --script res://game/cell_keep_proof.gd -- --out=<dossier>
##
## `pause` : ouvrir la pause écrit la partie, une fois, et la relire rend le même état ; `death` :
## la même chose après une mort. `window` : la fenêtre quittée met la cellule en pause.
## `files` : réglages et mémoire abîmés, tenus par un autre programme, ou d'un autre genre.
## `planet` : une planète qui ne vient pas ramène au menu, sans figer le jeu ni rien écrire.
##
## `APPDATA` doit être un dossier d'essai dont le nom contient `essai` : la preuve y écrit et y
## efface des parties. `--only=<cas>,<cas>` ne joue que ceux-là. Rend `KEEP: PASS`.

const Autopilot := preload("res://game/autopilot.gd")
const Settings := preload("res://ui/settings.gd")
const Video := preload("res://bake/video.gd")
const WindowWatch := preload("res://game/window_watch.gd")
const SETTINGS := "user://settings.cfg"
const MEMORY := "user://memory.cfg"
const GOOD := """[comfort]

text=1.2

[video]

preset="ultra"
max_fps=60

[keys]

divide=75

[sound]

volume=0.5
"""
## Chaque valeur est d'un autre genre que prévu.
const ODD := """[comfort]

text="grand"
contrast=[1]
look_mouse_x=true
cell_cursor=nan

[video]

preset=3
scale="nette"
max_fps=[60]
vsync="oui"
fullscreen={}

[keys]

divide="K"
burst=[]

[pads]

divide=12
burst=["button"]
cyst=["axis", 4]

[sound]

volume="fort"
music=[]

[guide]

enabled="oui"
"""
## Durée d'un calcul bloqué (s).
const STUCK := 12
const TOLD := "Tes réglages étaient abîmés"
const FORGOT := "Le jeu a oublié quelle lignée"


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=")
		_options[parts[0]] = parts[1] if parts.size() > 1 else ""
	_out = _options.get("out", "user://")
	if not OS.get_environment("APPDATA").replace("\\", "/").get_file().contains("essai"):
		print("KEEP: REFUSED (APPDATA n'est pas un dossier d'essai)")
		quit(1)
		return
	_play.call_deferred()


func _play() -> void:
	_first = CreatureBody.heir(Lineages.recipe("darter"))
	_last = _first
	var cases := {
		"pause": _pause_keeps,
		"death": _death_is_whole,
		"window": _window_left,
		"files": _damaged_files,
		"planet": _no_planet,
	}
	_block(DARTER, false)
	for name: String in cases:
		if name in str(_options.get("only", name)).split(","):
			print("KEEP: --- %s" % name)
			await cases[name].call()
	_clean()
	print("KEEP: %d s" % (Time.get_ticks_msec() / 1000))
	print("KEEP: %s" % ("PASS" if _missed.is_empty() else "FAIL " + ", ".join(_missed)))
	quit()


# --- La pause écrit ---


func _pause_keeps() -> void:
	var game := await _into_the_water()
	var menu: Control = game._ui.pause_menu()
	_check("nothing is kept yet", not _kept().has("report"))
	await _press(KEY_ESCAPE)
	_check("the pause is open", game._ui.screen == &"pause")
	_check("it keeps the game", _kept().has("report"))
	_check("and has nothing to say", not menu.lost and not menu._note.visible)
	# Revenir des options n'écrit pas : l'allure, changée ici, le montrerait.
	game._temper = 2
	game._ui.open(&"options")
	await _press(KEY_ESCAPE)
	_check("back from the options", game._ui.screen == &"pause")
	_check("which writes nothing more", int(_kept()["temper"]) == 1)
	await _press(KEY_ESCAPE)
	await _press(KEY_ESCAPE)
	_check("a new pause does", int(_kept()["temper"]) == 2)
	await _press(KEY_ESCAPE)
	# Un palier atteint et pas transmis n'est pas gagné par la pause.
	var tier: int = game._world.me["lineage_tier"]
	game._world.force_tier(tier + 1)
	await _until(func() -> bool: return game._world.me["tier"] == tier + 1)
	await _press(KEY_ESCAPE)
	_check("a tier not handed down is not kept", int(_kept()["tier"]) == tier)
	await _press(KEY_ESCAPE)
	# Entre la division et le choix : le palier sans l'organite serait une partie fausse.
	game._world.divide()
	await _until(func() -> bool: return game._world.me["drafts_open"] > 0)
	await _press(KEY_ESCAPE)
	_check("an open choice is not half kept", int(_kept()["tier"]) == tier)
	await _press(KEY_ESCAPE)
	game._world.choose(0)
	await _until(func() -> bool: return game._world.me["drafts_open"] == 0)
	await _wait(0.3)
	_check("the choice is", int(_kept()["tier"]) == tier + 1)
	await _press(KEY_ESCAPE)
	var left := _state(game)
	# Le jeu tombe ici, sans rien écrire de plus.
	game = await _again_into_the_water()
	_check("the same game after a crash in the pause", _state(game) == left)
	_check("with the same count of deeds", _past_is_kept(game))
	menu = game._ui.pause_menu()
	_block(DARTER, true)
	print("KEEP: expecting errors: GAME: the game could not be saved")
	await _press(KEY_ESCAPE)
	_check("a pause that cannot keep says so", _shows(menu, game.LOST) and menu.lost)
	await _press(KEY_ESCAPE)
	_check("the water does not repeat it", not _notice_begins(game, game.LOST))
	await _press(KEY_ESCAPE)
	_check("the next pause starts afresh", _shows(menu, game.LOST))
	_block(DARTER, false)
	await _press(KEY_ESCAPE)
	await _press(KEY_ESCAPE)
	_check("and says nothing once it is kept", not menu.lost and not menu._note.visible)
	await _press(KEY_ESCAPE)
	_block(DARTER, true)
	root.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	await _wait(0.3)
	_check("the cross is held back, told once", _shows(menu, game.LOST) and game._warned)
	_block(DARTER, false)


## Mort, puis pause : la partie gardée a la mort comptée et le palier de la lignée.
func _death_is_whole() -> void:
	var game := await _into_the_water()
	var tier: int = game._world.me["lineage_tier"]
	game._world._pilot = Autopilot.new()
	game._world.set_reckless(true)
	var since := Time.get_ticks_msec()
	while not game._tally.has(World.DIED) and Time.get_ticks_msec() - since < 90000:
		await process_frame
	_check("the cell has died", game._tally.has(World.DIED))
	await _press(KEY_ESCAPE)
	_check("paused behind the veil", game._ui.screen == &"pause" and game._world.me["id"] == 0)
	_check("the death is counted", int(_kept()["report"]["deaths"]) == 1)
	_check("the lineage keeps its tier", int(_kept()["tier"]) == tier)
	var left := _state(game)
	game = await _again_into_the_water()
	_check("the same lineage after a crash", _state(game) == left)
	_check("alive", game._world.me["id"] != 0 and game._world.me["tier"] == tier)


# --- La fenêtre quittée ---


func _window_left() -> void:
	var game := await _into_the_water()
	var watch := _watch(game)
	_check("nobody watches a proof", watch == null or not watch.watched)
	await _focus_window(false)
	_check("so nothing stops it", game._ui.screen == &"hud")
	_sit_down(game)
	await _focus_window(true)
	await _focus_window(false)
	_check("the window is left: the pause", game._ui.screen == &"pause")
	_check("which keeps the game", _kept().has("report"))
	_check("and the water waits", not game._world.can_process())
	# À la manette, la fenêtre peut rester derrière : reprendre reprend.
	await _press(KEY_ESCAPE)
	await _wait(0.3)
	_check("the player may still play on", game._ui.screen == &"hud")
	await _focus_window(true)
	# Le Kyste et les options attendent déjà.
	await _press(KEY_E)
	_check("the Kyste is formed", game._kyste != null)
	await _focus_window(false)
	_check("left in the Kyste: nothing more", game._kyste != null and game._ui.screen == &"none")
	_check("the water waited already", not game._world.can_process())
	await _focus_window(true)
	game._kyste.closed.emit()
	await _wait(0.3)
	_check("back in time: no pause", game._ui.screen == &"hud")
	await _press(KEY_E)
	await _focus_window(false)
	game._kyste.closed.emit()
	await _wait(0.3)
	_check("still away when the Kyste opens: the pause", game._ui.screen == &"pause")
	await _focus_window(true)
	game._ui.open(&"options")
	await _focus_window(false)
	_check("left in the options: they stay", game._ui.screen == &"options")
	_check("and the water waits there", not game._world.can_process())
	await _focus_window(true)
	game._ui.open(&"pause")
	game._progress.open_screen()
	await _focus_window(false)
	_check("left in the Strate: it stays", game._progress._screen.visible)
	await _focus_window(true)
	game._progress._screen.close()
	await _press(KEY_ESCAPE)
	_check("back in the water", game._ui.screen == &"hud")
	# Une carte : rien, puis la pause au retour dans l'eau.
	game._show_report()
	await _wait(0.3)
	await _focus_window(false)
	_check("left before a card: it stays", game._ui.screen == &"result")
	game._on_report_choice(&"stay")
	await _wait(0.3)
	_check("back in the water, still away: the pause", game._ui.screen == &"pause")
	# Pendant le chargement.
	game = await _home()
	_sit_down(game)
	await _press(KEY_ENTER)
	await _until(func() -> bool: return game._changing)
	await _focus_window(false)
	_check("left in the wait: nothing breaks", game._world == null)
	await _until(func() -> bool: return game._ui.screen in [&"hud", &"pause"])
	await _wait(1.0)
	_check("the pause at the first moment of play", game._ui.screen == &"pause")
	game = await _home()
	_sit_down(game)
	await _press(KEY_ENTER)
	await _until(func() -> bool: return game._changing)
	await _focus_window(false)
	await _focus_window(true)
	await _until(func() -> bool: return game._ui.screen == &"hud" and not game._changing)
	await _wait(0.5)
	_check("back before the end of the wait: no pause", game._ui.screen == &"hud")


func _watch(game: Node) -> WindowWatch:
	for child in game.get_children():
		if child is WindowWatch:
			return child
	return null


## Un joueur est devant l'écran.
func _sit_down(game: Node) -> void:
	if _watch(game) != null:
		_watch(game).watched = true


## Ce que Windows dit au jeu quand la fenêtre perd ou reprend la main.
func _focus_window(here: bool) -> void:
	var what := Node.NOTIFICATION_APPLICATION_FOCUS_IN
	root.propagate_notification(what if here else Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	await _wait(0.2)


# --- Réglages et mémoire ---


func _damaged_files() -> void:
	_clean()
	_no_prefs()
	var game := await _home()
	_check("no settings yet: not a word", not _notice_begins(game, TOLD))
	_check("nor a file aside", _asides().is_empty())
	_lay(SETTINGS, GOOD)
	game = await _home()
	_check("sound settings are read", Settings.value("text") == 1.2)
	_check("the keys too", Bindings.key_of("divide") == KEY_K)
	_check("not a word", not _notice_begins(game, TOLD))
	Settings.put("contrast", true)
	Video.put("max_fps", 90)
	var file := ConfigFile.new()
	file.load(SETTINGS)
	var whole: bool = file.get_value("sound", "volume", 0.0) == 0.5
	whole = whole and file.get_value("video", "preset", "") == "ultra"
	whole = whole and file.get_value("video", "max_fps", 0) == 90
	_check("a change keeps all the rest", whole and file.get_value("comfort", "contrast", false))
	Settings.put("contrast", false)
	_check("nothing is left beside", _beside().is_empty())
	print("KEEP: expecting errors: ConfigFile parse error")
	await _broken_settings()
	await _forgotten_lineage()
	await _odd_values()
	await _held_file()
	_no_prefs()
	_read_afresh()


## Coupé en plein mot, puis rempli de zéros comme après une coupure de courant.
func _broken_settings() -> void:
	var torn := GOOD.left(GOOD.find("ultra") + 3)
	_lay(SETTINGS, torn)
	var game := await _home()
	_check("damaged settings: back to the first ones", Settings.value("text") == 1.0)
	_check("the menu says so", _notice_begins(game, TOLD))
	Settings.put("text", 1.1)
	_check(
		"the damaged file is kept", _asides() == {"settings.cfg.illisible": torn.to_utf8_buffer()}
	)
	_check("the new one is written", ConfigFile.new().load(SETTINGS) == OK)
	game = await _home()
	_check("told once", not _notice_begins(game, TOLD))
	var zeros := PackedByteArray()
	zeros.resize(200)
	var raw := FileAccess.open(SETTINGS, FileAccess.WRITE)
	raw.store_buffer(zeros)
	raw.close()
	game = await _home()
	_check("a second one is told", _notice_begins(game, TOLD))
	Settings.put("text", 1.1)
	var kept := _asides()
	var both: bool = kept.get("settings.cfg.illisible") == torn.to_utf8_buffer()
	_check("and does not cover the first", both and kept.get("settings.cfg.illisible-2") == zeros)
	# Le jeu coupé entre les deux renommages d'une écriture.
	_no_prefs()
	_lay(SETTINGS + ".bak", GOOD)
	_read_afresh()
	_check("cut in the middle of a change: read", Settings.value("text") == 1.2)
	Settings.put("text", 1.1)
	_check("then whole again", FileAccess.file_exists(SETTINGS) and _beside().is_empty())
	# Rien ne s'écrit à côté : le fichier d'avant reste.
	_block(SETTINGS, true)
	var before := FileAccess.get_file_as_bytes(SETTINGS)
	Settings.put("text", 1.3)
	_check("a change that fails harms nothing", FileAccess.get_file_as_bytes(SETTINGS) == before)
	_block(SETTINGS, false)


## La mémoire perdue, une partie sur le disque : « Continuer » la retrouve, sans première ouverture.
func _forgotten_lineage() -> void:
	_no_prefs()
	SaveFile.new(GLEANER).write(_cell({"seed": "9"}))
	_lay(MEMORY, '[lineage]\n\nlast="glea')
	change_scene_to_file(GAME)
	await process_frame
	await _menu()
	var game := current_scene
	_check("a forgotten lineage is found again", game._lineage == "gleaner")
	_check("the menu says it", _notice_begins(game, FORGOT))
	await _choose("Continuer")
	await _until(func() -> bool: return game._world != null and not game._changing)
	_check("and « Continuer » opens it", game._world.seed_text() == "9")
	_check("the damaged memory is kept", _asides().has("memory.cfg.illisible"))
	_clean()


func _odd_values() -> void:
	_no_prefs()
	_lay(SETTINGS, ODD)
	Bindings.apply()
	var divide := Bindings.key_of("divide")
	var game := await _home()
	_check("odd values: the usual ones", Settings.value("text") == 1.0)
	_check("for the mouse too", Settings.value("look_mouse_x") == 1.0)
	_check("and a number that is not one", Settings.value("cell_cursor") == 1.0)
	_check("and the picture", Video.value("scale") == 1.0 and Video.preset_index() == 2)
	_check("the keys are there", divide > 0 and Bindings.pad_name("burst") != "—")
	_check("the guide speaks", game._guide.enabled)
	for page: StringName in [&"options", &"comfort", &"keys", &"controls", &"image"]:
		game._ui.open(page)
		await _wait(0.2)
		_check("the page %s opens" % page, game._ui._menus[page].is_visible_in_tree())
	_check("this file is not damaged", _asides().is_empty())


## Un vrai programme tient le fichier, sans partage, pendant quelques secondes.
func _held_file() -> void:
	_no_prefs()
	_lay(SETTINGS, GOOD)
	var where := ProjectSettings.globalize_path(SETTINGS)
	var held := ProjectSettings.globalize_path("user://tenu.txt")
	var orders := "$f=[IO.File]::Open('%s','Open','Read','None');" % where
	orders += "Set-Content '%s' 1; Start-Sleep 20; $f.Close(); Remove-Item '%s'" % [held, held]
	OS.create_process("powershell", ["-NoProfile", "-Command", orders])
	await _until(func() -> bool: return FileAccess.file_exists(held))
	_check("the file is really held", FileAccess.open(SETTINGS, FileAccess.READ) == null)
	_read_afresh()
	_check("held settings: the usual ones", Settings.value("text") == 1.0)
	Settings.put("text", 1.3)
	Bindings.apply()
	Settings.apply()
	await _until(func() -> bool: return not FileAccess.file_exists(held))
	_check("not put aside", _asides().is_empty())
	_check("nor written over", FileAccess.get_file_as_string(SETTINGS) == GOOD)
	Settings.put("text", 1.3)
	var file := ConfigFile.new()
	file.load(SETTINGS)
	_check("later changes keep the rest", file.get_value("video", "preset", "") == "ultra")


func _home() -> Node:
	_read_afresh()
	return await super()


## Comme un jeu qui se lance : ce qui a été lu avant est oublié.
func _read_afresh() -> void:
	Settings._values.clear()
	Video._values.clear()
	Video._loaded = false


func _lay(path: String, words: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(words)
	file.close()


func _no_prefs() -> void:
	for name: String in DirAccess.get_files_at("user://"):
		if name.begins_with("settings.cfg") or name.begins_with("memory.cfg"):
			DirAccess.remove_absolute("user://" + name)


func _asides() -> Dictionary:
	var found := {}
	for name: String in _beside():
		if name.contains(".illisible"):
			found[name] = FileAccess.get_file_as_bytes("user://" + name)
	return found


## Ce qui traîne à côté des deux fichiers.
func _beside() -> Array:
	return Array(DirAccess.get_files_at("user://")).filter(
		func(name: String) -> bool:
			var ours := name.begins_with("settings.cfg.") or name.begins_with("memory.cfg.")
			return ours
	)


# --- La planète qui ne vient pas ---


## Deux fois : la carte se calcule encore, puis un calcul bloqué. Le temps du globe est avancé.
func _no_planet() -> void:
	_lay_all()
	var before := _all()
	var game := await _home()
	await _choose("Monde ouvert")
	var globe := await _waiting_globe(game)
	_check("the map is not there yet", not globe.is_planet_ready())
	globe._since -= 1000 * 1000
	await _back_at_the_menu(game, globe, before)
	_check("no life without a lineage was begun", not game._to_open)
	await _again_with_no_wait(game)
	globe = await _waiting_globe(game)
	var stuck := WorkerThreadPool.add_task(func() -> void: OS.delay_msec(STUCK * 1000))
	globe._weather._task = stuck
	globe._since -= 1000 * 1000
	await _back_at_the_menu(game, globe, before)
	_check(
		"the last lineage played is still the one", game._lineage == "darter" and not game._fresh
	)
	_check("the stuck screen waits aside", is_instance_valid(globe) and not globe.visible)
	var gone: WeakRef = weakref(globe)
	await _soon(func() -> bool: return gone.get_ref() == null, STUCK + 40.0)
	_check("and goes when it can", not is_instance_valid(globe))
	# Le globe suivant marche comme avant.
	await _choose("Monde ouvert")
	await _on_the_globe(game)
	_check("then a planet comes", game._stage.has_planet() and game._to_open)


func _back_at_the_menu(game: Node, globe: Node, before: Dictionary) -> void:
	var longest := 0
	var last := Time.get_ticks_msec()
	var since := last
	while not (game._ui.screen == &"home" and not game._changing) and last - since < 30000:
		await process_frame
		longest = maxi(longest, Time.get_ticks_msec() - last)
		last = Time.get_ticks_msec()
	print("KEEP: longest frame on the way back %d ms" % longest)
	_check("back to the menu", game._ui.screen == &"home" and not game._changing)
	_check("without a freeze", longest < 4000)
	_check("which says why", _notice_begins(game, "La planète n'a pas pu se former"))
	_check("the globe is not the stage", game._stage != globe)
	_check("nothing was written", _all() == before)


func _waiting_globe(game: Node) -> Node:
	await _until(func() -> bool: return game._stage != null and "world_seed" in game._stage)
	return game._stage


func _again_with_no_wait(game: Node) -> void:
	await _open("gleaner")
	await _tap(KEY_RIGHT)
	await _tap(KEY_ENTER)
	await _settle()
	await _tap(KEY_ENTER)
	await _until(func() -> bool: return game._changing)


func _soon(done: Callable, seconds: float) -> void:
	var since := Time.get_ticks_msec()
	while not done.call() and Time.get_ticks_msec() - since < seconds * 1000.0:
		await process_frame


func _kept() -> Dictionary:
	return SaveFile.new(DARTER).read()


## Le jeu relancé sans que rien n'ait été gardé en partant.
func _again_into_the_water() -> Node:
	var game := await _home()
	await _choose("Continuer")
	await _until(func() -> bool: return game._world != null and not game._changing)
	await _until(func() -> bool: return game._world.me.get("id", 0) != 0)
	await _wait(0.5)
	return game


func _state(game: Node) -> Dictionary:
	var lineage: Dictionary = game._world.source().call("lineage")
	return {
		"recipe": lineage["recipe"],
		"tier": lineage["tier"],
		"seed": game._world.seed_text(),
		"site": str(game._site),
		"temper": game._temper,
		"kyste": game._kyste_tier,
		"pocket": game._pocket,
	}


func _past_is_kept(game: Node) -> bool:
	return game._past == _kept()["report"] and int(game._past["divisions"]) == 1


func _check(what: String, good: bool) -> void:
	print("KEEP: %s: %s" % [what, "yes" if good else "NO"])
	if not good:
		_missed.append(what)
