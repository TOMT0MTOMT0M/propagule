extends "res://game/world_passage_proof.gd"
## Preuve de ce que la cellule garde et de ce qui l'arrête, sans affichage, par de vraies touches :
##
##   godot --headless --path godot --script res://game/cell_keep_proof.gd -- --out=<dossier>
##
## `pause` : ouvrir la pause écrit la partie, une fois, et la relire rend le même état ; `death` :
## la même chose après une mort.
##
## `APPDATA` doit être un dossier d'essai dont le nom contient `essai` : la preuve y écrit et y
## efface des parties. `--only=<cas>,<cas>` ne joue que ceux-là. Rend `KEEP: PASS`.

const Autopilot := preload("res://game/autopilot.gd")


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
