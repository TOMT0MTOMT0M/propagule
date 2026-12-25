extends Node2D
## Essai des vésicules de légende devant un fond noir étoilé, puis devant une image claire.
## `godot --path godot --windowed --resolution 1920x1080 res://ui/glass_dark_proof.tscn --
## --out=<png> [--quality=0|1|2]`

const Caption := preload("res://ui/caption.gd")
const Membrane := preload("res://ui/membrane.gd")

var _out := ""
var _dice := RandomNumberGenerator.new()


func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			_out = argument.trim_prefix("--out=")
		if argument.begins_with("--quality="):
			Membrane.set_quality(int(argument.trim_prefix("--quality=")) as Membrane.Quality)
	var window := get_window()
	window.borderless = true
	window.size = Vector2i(1920, 1080)
	window.position = DisplayServer.screen_get_position()
	var layer := CanvasLayer.new()
	add_child(layer)
	_place(layer, Vector2(330, 60), ["Où naître ?", "Une planète, longtemps après ses bâtisseurs"], -1.0, false)
	var help := "Glisser ou stick : tourner     ◄ ► : site suivant     N ou Y : jour et nuit"
	_place(layer, Vector2(520, 930), [help], 0.42, false)
	_place(layer, Vector2(330, 360), ["Absorbée", "Fond noir, variante forcée"], -1.0, true)
	_place(layer, Vector2(1450, 360), ["Absorbée", "Par une chasseuse, plus large"], -1.0, true)
	_place(layer, Vector2(1450, 660), ["L’Étiage", "Fond clair, verre ordinaire"], -1.0, false)
	_run()


func _draw() -> void:
	_dice.seed = 4
	draw_rect(Rect2(0, 0, 1920, 1080), Color.BLACK)
	for i in 260:
		var at := Vector2(_dice.randf() * 1100.0, _dice.randf() * 1080.0)
		draw_circle(at, _dice.randf_range(0.6, 1.6), Color(1, 1, 1, _dice.randf_range(0.3, 0.9)))
	draw_rect(Rect2(1100, 0, 820, 1080), Color(0.74, 0.76, 0.66))
	for i in 60:
		var at := Vector2(1150.0 + _dice.randf() * 720.0, _dice.randf() * 1080.0)
		var hue := Color.from_hsv(_dice.randf_range(0.08, 0.5), 0.45, _dice.randf_range(0.5, 1.0))
		draw_circle(at, _dice.randf_range(14.0, 70.0), hue)


func _place(layer: Node, at: Vector2, words: Array, density: float, dark: bool) -> void:
	var card := Caption.new()
	card.position = at
	for i in words.size():
		var label := Label.new()
		label.text = words[i]
		label.theme_type_variation = &"ScreenTitle" if i == 0 and words.size() > 1 else &"Detail"
		card.add_line(label)
	layer.add_child(card)
	if density >= 0.0:
		card.set_density(density)
	if dark and card.has_method(&"set_dark"):
		card.call(&"set_dark", true)


func _run() -> void:
	for i in 40:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_out)
	print("GLASS_DARK_PROOF: ", _out)
	get_tree().quit()
