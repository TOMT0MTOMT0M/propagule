extends "res://game/world_passage_proof.gd"
## Preuve de ce que la cellule garde et de ce qui l'arrête, sans affichage, par de vraies touches :
##
##   godot --headless --path godot --script res://game/cell_keep_proof.gd -- --out=<dossier>
##
## `pause` : ouvrir la pause écrit la partie, une fois, et la relire rend le même état ; `death` :
## la même chose après une mort. `window` : la fenêtre quittée met la cellule en pause.
##
## `APPDATA` doit être un dossier d'essai dont le nom contient `essai` : la preuve y écrit et y
## efface des parties. `--only=<cas>,<cas>` ne joue que ceux-là. Rend `KEEP: PASS`.

const Autopilot := preload("res://game/autopilot.gd")
const WindowWatch := preload("res://game/window_watch.gd")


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
