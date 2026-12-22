extends Node
## Essai des panneaux d'options par-dessus la scène de démonstration ; n'enregistre rien.
## `godot --path godot --windowed --resolution 1920x1080 res://ui/options_proof.tscn --
## --out=<dossier> --demo [--night]`

const Video := preload("res://bake/video.gd")
const HUD_PROOF := "res://scenes/hud_proof.tscn"
## [nom, écran, préparation]
const SHOTS: Array = [
	["options", &"options", ""],
	["commandes-souris", &"controls", "page0"],
	["commandes-manette", &"controls", "page1"],
	["commandes-jeu", &"controls", "page2"],
	["image", &"image", ""],
	["image-personnalise", &"image", "custom"],
	["image-confirmation", &"image", "ask"],
]

var _out := ""
var _proof: Node
var _night := false


func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			_out = argument.trim_prefix("--out=")
		_night = _night or argument == "--night"
	var window := get_window()
	window.borderless = true
	window.size = Vector2i(1920, 1080)
	window.position = DisplayServer.screen_get_position()
	_proof = load(HUD_PROOF).instantiate()
	add_child(_proof)
	_run()


func _run() -> void:
	await _wait(90)
	for shot: Array in SHOTS:
		var ui: CanvasLayer = _proof.ui
		ui.open(&"none")
		await _wait(20)
		# En mémoire seulement : le fichier du joueur n'est pas touché.
		Video.value("preset")
		Video._values.clear()
		if shot[2] == "custom":
			Video._values["grass"] = 0
		ui.open(shot[1])
		var menu: Control = ui._menus[shot[1]]
		if shot[2].begins_with("page"):
			menu.show_page(int(shot[2].right(1)))
			menu._tabs[int(shot[2].right(1))].grab_focus()
		if shot[2] == "custom":
			menu._levels["grass"].grab_focus()
		if shot[2] == "ask":
			menu.ask(false)
		await _wait(40)
		await RenderingServer.frame_post_draw
		var file := "%s%s.png" % [shot[0], "-nuit" if _night else ""]
		get_viewport().get_texture().get_image().save_png(_out.path_join(file))
		print("OPTIONS_PROOF: ", file)
		if shot[2] == "ask":
			# Sinon la fermeture annulerait en enregistrant.
			menu._left = 0.0
			menu._swap(false)
	get_tree().quit()


func _wait(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame
