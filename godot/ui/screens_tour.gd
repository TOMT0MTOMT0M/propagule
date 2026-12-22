extends Node
## Parcours des écrans du jeu réel, une capture chacun, et contrôle que chaque bouton mène
## quelque part. À lancer sur un dossier utilisateur d'essai (`APPDATA` détourné) :
## `godot --path godot --windowed --resolution 1920x1080 res://ui/screens_tour.tscn --
## --out=<dossier>`

const GAME := "res://scenes/game.tscn"
const CellReport := preload("res://game/cell_report.gd")
const Kyste := preload("res://editor/kyste.gd")
const Lineages := preload("res://editor/lineages.gd")

var _out := ""
var _game: Node


func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			_out = argument.trim_prefix("--out=")
	var window := get_window()
	window.borderless = true
	window.size = Vector2i(1920, 1080)
	window.position = DisplayServer.screen_get_position()
	_game = load(GAME).instantiate()
	add_child(_game)
	_run()


func _run() -> void:
	var ui: CanvasLayer = _game._ui
	while ui.screen != &"home":
		await get_tree().process_frame
	await _wait(3.0)
	await _shot("menu")
	_press("Crédits")
	await _wait(1.0)
	await _shot("credits")
	Input.action_press("ui_down")
	await _wait(1.0)
	Input.action_release("ui_down")
	print("TOUR: credits scrolled to ", ui._credits._scroll.scroll_vertical)
	await _wait(0.3)
	await _shot("credits-defile")
	await _cancel()
	print("TOUR: after cancel ", ui.screen)
	for entry: Array in [["options", &"options"], ["confort", &"comfort"], ["touches", &"keys"]]:
		ui.open(entry[1])
		await _wait(1.0)
		await _shot(entry[0])
	for entry: Array in [["commandes", &"controls"], ["image", &"image"]]:
		ui.open(&"options")
		ui.open(entry[1])
		await _wait(1.0)
		await _shot(entry[0])
	ui.open(&"home")
	await _wait(0.8)
	_press("Strate")
	await _wait(1.2)
	await _shot("strate")
	var page := InputEventKey.new()
	page.keycode = KEY_PAGEDOWN
	page.pressed = true
	Input.parse_input_event(page)
	await _wait(0.6)
	await _shot("strate-couche")
	await _cancel()
	await _wait(0.5)
	_press("Nouvelle lignée")
	await _wait(2.0)
	await _shot("lignees")
	var pick: Control = ui.root().get_child(ui.root().get_child_count() - 1)
	pick.ask_temper("darter")
	await _wait(0.8)
	await _shot("allure")
	await _cancel()
	await _cancel()
	print("TOUR: after lineage cancel ", ui.screen)
	await _wait(0.8)
	ui.open(&"none")
	var recipe: PackedByteArray = Lineages.recipe("darter")
	var kyste := Kyste.new(_game._stage, recipe, [])
	ui.root().add_child(kyste)
	await _wait(1.5)
	await _shot("kyste")
	kyste.queue_free()
	await _wait(0.3)
	ui.open(&"pause")
	await _wait(1.0)
	await _shot("pause")
	var food := [41, 12, 6, 2]
	var all := {
		"food": food,
		"seconds": 754,
		"organelles": [0, 0, 1, 2],
		"deaths": 1,
		"lost": 2,
		"grazed": 9,
		"prey": 4,
		"divisions": 7,
	}
	var ranking := [
		{"owner": 1, "points": 320}, {"owner": 2, "points": 260}, {"owner": 3, "points": 90}
	]
	ui.present(CellReport.card(all, ranking))
	await _wait(1.4)
	await _shot("bilan")
	get_tree().quit()


func _press(words: String) -> void:
	for button: BaseButton in _game._ui.buttons():
		if button is Button and button.text == words and button.is_visible_in_tree():
			button.pressed.emit()
			return
	push_error("TOUR: no button %s" % words)


func _cancel() -> void:
	for down: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = "ui_cancel"
		event.pressed = down
		Input.parse_input_event(event)
		await _wait(0.2)


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _shot(title: String) -> void:
	var dead: Array[String] = []
	for button: BaseButton in _game.find_children("*", "BaseButton", true, false):
		if not button.is_visible_in_tree() or button.disabled:
			continue
		var wired := button.pressed.get_connections().size()
		wired += button.toggled.get_connections().size()
		if wired == 0:
			dead.append(str(button.text if button is Button else button.name))
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_out.path_join(title + ".png"))
	print("TOUR: %s, boutons sans effet %s" % [title, dead])
